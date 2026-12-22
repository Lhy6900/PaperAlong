"""One private, serialized CLI conversation per book, runner/model and role."""
import os,json,hashlib,fcntl,tempfile,re,contextlib
from pathlib import Path

class Session:
    def __init__(self,root,paper,exe,model,role='reader',waiting=None):
        self.enabled=exe.name in ('codex','agy')
        if exe.name=='agy':model=re.sub(r'-(?:low|medium|high|xhigh|max|none)$','',model)
        key=json.dumps([str(exe),model,role],ensure_ascii=False)
        self.folder=root/'sessions'/paper/hashlib.sha256(key.encode()).hexdigest()[:24]
        self.path=self.folder/'state.json'
        self.work=self.folder/'work'
        self.data={}
        self.waiting=waiting
        self.resumed=False
    def __enter__(self):
        if not self.enabled:return self
        self.work.mkdir(parents=True,exist_ok=True,mode=0o700)
        self.fd=open(self.folder/'lock','a')
        try:
            try:fcntl.flock(self.fd,fcntl.LOCK_EX|fcntl.LOCK_NB)
            except BlockingIOError:
                if self.waiting:self.waiting()
                fcntl.flock(self.fd,fcntl.LOCK_EX)
            if self.path.exists():
                data=json.loads(self.path.read_text())
                if isinstance(data,dict) and re.fullmatch(r'[A-Za-z0-9_-]{1,150}',str(data.get('id',''))):
                    self.data=data
            return self
        except BaseException:
            self.fd.close();raise
    def __exit__(self,*args):
        if self.enabled:self.fd.close()
    @property
    def id(self):return self.data.get('id')
    def clear(self):
        self.data={};self.resumed=False
        if self.enabled:self.path.unlink(missing_ok=True)
    def remember(self,identity,**updates):
        if not self.enabled or not identity:return
        if self.id!=identity:self.data={'id':identity}
        self.data.update(updates)
        with tempfile.NamedTemporaryFile('w',dir=self.folder,delete=False) as f:
            json.dump(self.data,f);f.flush();os.fsync(f.fileno())
        os.replace(f.name,self.path)
    def question(self,payload,dialog):
        # A new anchor in a paper already supplied in full only needs a locator.
        context=[dialog,payload['selected'],payload.get('insightID'),payload.get('reading'),payload.get('original')]
        key=hashlib.sha256(json.dumps(context,ensure_ascii=False).encode()).hexdigest()
        data=dict(payload,dialog=dialog)
        if self.id and self.data.get('anchor')==key:
            data={k:data[k] for k in ['dialog','selected','question','pagesAttached']}
        elif self.id and self.data.get('paper'):
            if payload['selected'] in ('@paper','@guide'):data.pop('original',None)
            else:data['original']=[[i,t[:140]] for i,t in payload['original']]
            data.pop('nearby',None)
            data['history']=data['history'][-1:]
        return key,data

def missing_session(reason):
    return bool(re.search(r'(?i)(?:thread|conversation|rollout|session).{0,150}(?:not found|does not exist|missing|no such file|unknown|invalid id)|(?:no rollout|no saved|unknown thread|cannot find|could not find|failed to load conversation|conversation_not_found)',reason))
