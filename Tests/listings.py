"""Offline program-level checks for algorithm cards, including two-column neighbors."""
import json,os,subprocess,tempfile,sys
from pathlib import Path
import pymupdf as fitz

here=Path(__file__).resolve().parent
cli=Path(sys.argv[1]).resolve()
def call(*args):
    out=subprocess.check_output([cli,*args],env=environment,text=True,timeout=45)
    return json.loads(out.splitlines()[-1])
with tempfile.TemporaryDirectory(prefix='paperalong-test-algorithms-') as work:
    environment=dict(os.environ,BANDU_HOME=work)
    file=Path(work)/'listings.pdf'
    with fitz.open() as doc:
        page=doc.new_page(width=600,height=800)
        page.insert_text((42,65),'Algorithm 1 shows the full sampling procedure in this paper.',fontsize=10)
        for x,n in [(42,1),(320,2)]:
            for y in (100,120,214):page.draw_line((x,y),(x+230,y),width=0.7)
            for y,t in [(115,f'Algorithm {n} Sample'),(136,'Require: a source and a target'),
                (155,'1: Initialize the current candidate.'),(174,'2: Update the target.'),(200,'3: Return the final result.')]:
                page.insert_text((x,y),t,fontsize=10)
            page.insert_text((x,239),'Afterwards the analysis proceeds normally.',fontsize=10)
        page=doc.new_page(width=600,height=800)
        for y,t in [(75,'Algorithm 3: Update'),(92,'Input: a vector'),(109,'1: Choose a new direction.'),
                     (126,'2: Return the new vector.'),(181,'This sentence belongs to the next section and should stay in the text.')]:
            page.insert_text((42,y),t,fontsize=10)
        doc.save(file)
    key=call('add',file)['ids'][0]
    items=call('visuals',key)['items']
    source=call('read',key)['blocks']
    alg=[v for v in items if v['kind']=='algorithm']
    assert [v['label'] for v in alg]==['算法 1','算法 2','算法 3'],(alg,[(v['id'],v['text'])for v in source])
    assert alg[0]['rect'][2]<.5<alg[1]['rect'][0]
    ids=[k for item in alg for k in item['members']]
    assert len(set(ids))==len(ids)==14,[(v['id'],v['text']) for v in source]
    assert not any(v['paragraph'] for v in source if v['id'] in ids)
    assert all(v['id'] not in ids for v in source if v['text'].startswith(('Afterwards','Algorithm 1 shows','This sentence')))
    result=call('generate',key,'--version','','--runner',str(here/'runner.py'))
    records=call('insights',key)['records']
    assert [r['target'] for r in records]==['guide']+[v['id']for v in alg]
    assert all(unit['ids'][0] not in ids for unit in call('read',key)['units'])
    print('Pass inline mention, independent columns, unruled algorithm and one explanation per listing')
