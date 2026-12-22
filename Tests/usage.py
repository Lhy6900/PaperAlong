from token_usage import Usage
ledger=Usage()
a=ledger.begin('阅读')
assert ledger.summary()['usage']=='用量未返回'
ledger.update(a,dict(inputTokens=1000,outputTokens=20,cachedInputTokens=110))
b=ledger.begin('对齐')
assert ledger.summary()['usage']=='已统计 1,020 Token，部分用量未返回'
ledger.update(b,dict(input_tokens=23,output_tokens=10))
ledger.update(b,dict(input_tokens=23,output_tokens=10))
c=ledger.begin('拾遗')
ledger.update(c,dict(totalTokens=20))
d=ledger.begin('拾遗')
ledger.update(d,dict(totalTokens=10))
assert ledger.summary()['usage']=='共消耗 1,083 Token'
assert '拾遗 · 30 Token' in ledger.summary()['usageDetail']
assert Usage().summary()=={}
print('Pass: partial, retry, cached inputs, recovery usage and separate tasks')
