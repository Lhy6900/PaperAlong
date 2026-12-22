"""Per-process, per-request usage. Never count a resumed session's lifetime total."""
import threading

def number(obj, *keys):
    for key in keys:
        n=obj.get(key)
        if type(n) is int and n>=0:return n

class Usage:
    def __init__(self):
        self.lock=threading.Lock()
        self.calls=[]
        self.report=None
        self.role='阅读'
    def begin(self,role=None):
        with self.lock:
            self.calls.append([role or self.role,None])
            return len(self.calls)-1
    def update(self,key,raw):
        if not isinstance(raw,dict):return
        inp=number(raw,'inputTokens','input_tokens','promptTokenCount','prompt_tokens')
        out=number(raw,'outputTokens','output_tokens','candidatesTokenCount','completion_tokens')
        total=number(raw,'totalTokens','total_tokens','totalTokenCount')
        if total is None:
            if inp is None or out is None:return
            total=inp+out
        with self.lock:
            # Repeated snapshots describe the same request. Cached inputs and
            # reasoning are subcounts and must not be added to totalTokens.
            self.calls[key][1]=(total,inp,out)
            if self.report:self.report(self._summary())
    def summary(self):
        with self.lock:return self._summary()
    def _summary(self):
        if not self.calls:return {}
        missing=0
        per={}
        for name,row in self.calls:
            counts=per.setdefault(name,[0,0,0,0,0])
            if row is None:
                missing+=1;counts[4]+=1
                continue
            counts[3]+=1
            for i,value in enumerate(row):
                if value is None:counts[i]=None
                elif counts[i] is not None:counts[i]+=value
        total=sum(row[0] for row in per.values())
        title=('用量未返回' if missing==len(self.calls) else
               f'已统计 {total:,} Token，部分用量未返回' if missing else f'共消耗 {total:,} Token')
        rows=[]
        for name,(n,inp,out,known,unknown) in per.items():
            detail=f'{n:,} Token' if known else '用量未返回'
            if known and inp is not None and out is not None:detail+=f'（输入 {inp:,}，输出 {out:,}）'
            if known and unknown:detail+='，部分未返回'
            rows.append(name+' · '+detail)
        return dict(usage=title,usageDetail='\n'.join(rows))

ledger=Usage()
