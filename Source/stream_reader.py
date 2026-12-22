"""Resumable isolated Codex sessions for reading and paragraph alignment."""
import contextlib,json,os,re,select,signal,subprocess,tempfile,time
from pathlib import Path
from flow import SAFETY,MAP_ROLE
from token_usage import ledger
from sessions import missing_session

def probe_args(env):
    """Limit startup work only in the disposable model test, without editing user settings."""
    args=['-c','project_doc_max_bytes=0','-c','model_reasoning_summary="none"']
    for flag in ('remote_plugin','shell_snapshot','image_generation','unbounded_connection_retries'):
        args+=['-c','features.'+flag+'=false']
    # A test does not need to start local tools or wait on third-party MCP connections.
    config=Path(env.get('CODEX_HOME',Path.home()/'.codex'))/'config.toml'
    with contextlib.suppress(OSError):
        with config.open(encoding='utf-8',errors='replace') as f:
            for line in f:
                match=re.match(r"""^\s*\[mcp_servers\.["']?([A-Za-z0-9_-]+)["']?\]""",line)
                if match:args+=['-c','mcp_servers.'+match[1]+'.enabled=false']
    return args

class Reader:
    def __init__(self,exe,model,effort,role,session=None,probe=False):
        self.probe=probe
        self.session=session
        self.exe=exe;self.model=model;self.effort=effort;self.role=role
        self.report=None
        self.thread=None;self.proc=None;self.count=0;self.buf=b''
    def __enter__(self):
        self.tmp=tempfile.TemporaryDirectory(prefix='bandu-thread-')
        self.cwd=self.session.work if self.session else Path(self.tmp.name)
        try:
            env={k:v for k,v in os.environ.items() if not k.startswith('CODEX_') or k=='CODEX_HOME'}
            env['PATH']=str(self.exe.parent)+':/opt/homebrew/bin:/usr/local/bin:'+env.get('PATH','/usr/bin:/bin')
            args=[str(self.exe),'app-server','--stdio','-c','web_search="disabled"']
            if self.probe:args+=probe_args(env)
            for flag in ['shell_tool','apps','multi_agent','plugins','hooks','memories']:
                args+=['-c','features.'+flag+'=false']
            self.proc=subprocess.Popen(args,stdin=subprocess.PIPE,stdout=subprocess.PIPE,stderr=subprocess.DEVNULL,
                 cwd=self.cwd,env=env,start_new_session=True)
            self.deadline=time.monotonic()+25
            self.rpc('initialize',dict(clientInfo=dict(name='bandu',title='伴读',version='1.1')))
            self.send(method='initialized',params={})
            params=dict(cwd=str(self.cwd),sandbox='read-only',approvalPolicy='never',ephemeral=self.session is None,
                baseInstructions=self.role if self.probe else self.role+' '+SAFETY)
            if self.probe:params['developerInstructions']=''
            if self.model:params['model']=self.model
            res=None
            if self.session and self.session.id:
                try:
                    options={k:v for k,v in params.items() if k!='ephemeral'}
                    res=self.rpc('thread/resume',dict(options,threadId=self.session.id,excludeTurns=True))
                    if res['thread']['id']!=self.session.id:raise ValueError('返回的会话编号不匹配。')
                    self.session.resumed=True
                except ValueError as e:
                    if not missing_session(str(e)):raise
                    self.session.clear()
            if res is None:res=self.rpc('thread/start',params)
            self.thread=res['thread']['id'];self.model=res.get('model') or self.model
            self.actual=self.effort if self.effort!='default' else res.get('reasoningEffort') or 'default'
            return self
        except BaseException:
            self.close();raise
    def __exit__(self,*args):self.close()
    def close(self):
        p=self.proc
        self.proc=None
        if p is not None:
            if p.poll() is None:
                with contextlib.suppress(ProcessLookupError):os.killpg(p.pid,signal.SIGTERM)
                try:p.wait(timeout=2)
                except subprocess.TimeoutExpired:
                    with contextlib.suppress(ProcessLookupError):os.killpg(p.pid,signal.SIGKILL)
                    p.wait()
            with contextlib.suppress(OSError):p.stdin.close()
            p.stdout.close()
        self.tmp.cleanup()
    def send(self,**obj):
        self.proc.stdin.write((json.dumps(obj,ensure_ascii=False)+'\n').encode());self.proc.stdin.flush()
    def event(self):
        while True:
            while b'\n' not in self.buf:
                wait=self.deadline-time.monotonic()
                if wait<=0 or not select.select([self.proc.stdout],[],[],wait)[0]:
                    if self.probe:raise ValueError('25 秒内未收到模型回复，请检查网络后重试。')
                    raise ValueError('Codex 响应超时，可继续补充伴读。')
                chunk=os.read(self.proc.stdout.fileno(),65536)
                if not chunk:raise ValueError('Codex 连接已关闭。')
                self.buf+=chunk
            raw,self.buf=self.buf.split(b'\n',1)
            try:ev=json.loads(raw)
            except ValueError:continue
            if 'method' in ev and 'id' in ev:
                self.send(id=ev['id'],error=dict(code=-32601,message='No external tools available'))
                continue
            return ev
    def rpc(self,method,params):
        self.count+=1
        self.send(id=self.count,method=method,params=params)
        while True:
            ev=self.event()
            if ev.get('id')!=self.count:continue
            if 'error' in ev:raise ValueError('Codex 请求失败：'+str(ev['error'].get('message',''))[:160])
            return ev['result']
    def turn(self,question,images=None,schema=None,emit=None,comment=None):
        inputs=[dict(type='text',text=question)]
        for n,image in (images or {}).items():
            path=Path(self.tmp.name)/('page-%s'%n+('.jpg' if image.startswith(b'\xff\xd8') else '.png'));path.write_bytes(image)
            inputs.append(dict(type='localImage',path=str(path)))
        if not self.probe:self.deadline=time.monotonic()+1200
        params=dict(threadId=self.thread,input=inputs)
        if schema is not None:params["outputSchema"]=schema
        if self.effort!='default':params['effort']=self.effort
        if self.report:self.report('sending')
        keyRole='对齐' if self.role==MAP_ROLE else ('拾遗' if self.role.startswith('你是拾遗') else None)
        call=ledger.begin(keyRole)
        turn=self.rpc('turn/start',params)['turn']
        if self.report:self.report('accepted')
        parts={};phases={};final='';streamed='';notices={}
        while True:
            ev=self.event();k=ev.get('method');p=ev.get('params') or {}
            if p.get('threadId')!=self.thread or p.get('turnId',turn['id'])!=turn['id']:continue
            if k=='thread/tokenUsage/updated':
                # 'total' also includes earlier turns when resuming the paper.
                ledger.update(call,(p.get('tokenUsage') or {}).get('last'))
                continue
            if k=='error' and p.get('willRetry') and self.report:
                self.report('retry')
            if k=='item/started' and p['item']['type']=='agentMessage':
                item=p['item'];phases[item['id']]=item.get('phase')
            elif k=='item/agentMessage/delta':
                key=p['itemId']
                if phases.get(key)=='commentary':
                    if comment:
                        if key not in notices and notices:comment('\n')
                        notices[key]=notices.get(key,'')+p['delta']
                        comment(p['delta'])
                    continue
                parts.setdefault(key,[]).append(p['delta'])
                if self.report and phases.get(key)=='final_answer':self.report('output',p['delta'])
                if emit and phases.get(key)=='final_answer':
                    emit(p['delta']);streamed+=p['delta']
            elif k=='item/completed' and p['item']['type']=='agentMessage':
                item=p['item']
                if (item.get('phase') or phases.get(item['id']))=='commentary':
                    if comment:
                        key=item['id']
                        if key not in notices and notices:comment('\n')
                        seen=notices.get(key,'')
                        notices[key]=item.get('text') or ''.join(parts.get(key,[])) or seen
                        if notices[key].startswith(seen):comment(notices[key][len(seen):])
                    parts.pop(item['id'],None)
                else:
                    final=item.get('text') or ''.join(parts.get(item['id'],[]))
            elif k=='turn/completed' and p['turn']['id']==turn['id']:
                result=p['turn']
                if result['status']!='completed':
                    if self.probe:raise ValueError('模型测试失败：'+str((result.get('error') or {}).get('message','未收到回复。'))[:170])
                    raise ValueError('Codex 未完成伴读：'+str((result.get('error') or {}).get('message','可继续补充。'))[:170])
                if not final and parts:final=''.join(list(parts.values())[-1])
                if not final:raise ValueError('模型未返回文字。' if self.probe else 'Codex 没有返回伴读。')
                if emit:
                    if not final.startswith(streamed):
                        if final.strip()!=streamed.strip():raise ValueError('正文流与最终内容不一致，已停止对齐。')
                    else:emit(final[len(streamed):])
                if self.session:self.session.remember(self.thread)
                if self.report:self.report('returned',final)
                return final,self.model
