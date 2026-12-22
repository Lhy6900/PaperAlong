#!/usr/bin/python3
import os,sys,signal,time,json,pathlib,atexit
P=pathlib.Path
root=P(os.environ['BANDU_HOME']).resolve()
assert root==P.cwd().resolve() and str(root).startswith('/private/tmp/paperalong-stress-')
verb,book=sys.argv[1:3]
assert verb=='ask' and book=='alpha'
def trace(stage):
    with (root/'processes.jsonl').open('a') as f:
        f.write(json.dumps([os.getpid(),stage,verb,book])+'\n')
trace('start');atexit.register(trace,'exit')
def emit(**data):print(json.dumps(data,ensure_ascii=False),flush=True)
request=json.load(sys.stdin)
assert len(request['turns'])==11 and request['anchor']=='@paper'
answer=(root/'expected.txt').read_text()
emit(progress='正在查阅原文')
time.sleep(float(os.environ['BENCH_WAIT']))
emit(channel='commentary',delta='核对原文中表格、代码和符号之间的对应关系。')
for p in range(0,len(answer),75):
    emit(channel='answer',delta=answer[p:p+75])
    time.sleep(.025)
emit(answer=answer,model='synthetic',usage='50 Token')
