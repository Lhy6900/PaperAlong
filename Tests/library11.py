"""Run with the built Contents/Resources/bandu. Uses only temporary, synthetic files."""
from pathlib import Path
import json, os, subprocess, sys, tempfile, zipfile
import pymupdf as fitz

cli=Path(sys.argv[1]).resolve()
workspace=tempfile.TemporaryDirectory(prefix='paperalong-library11-')
root=Path(workspace.name).resolve()
env=dict(os.environ,BANDU_HOME=str(root/'catalog'),CODEX_HOME=str(root/'mock-codex'),TMPDIR=str(root))

def call(*args,data=None,ok=True):
    result=subprocess.run([str(cli),*args],input=json.dumps(data),text=True,capture_output=True,env=env,timeout=30)
    assert (result.returncode==0)==ok,(result.stdout,result.stderr)
    if ok:return json.loads(result.stdout.splitlines()[-1])

# Native Word helper. Keep both source files, verify pagination, text and a real image.
def word(stem,format):
    src=root/(stem+'.txt')
    src.write_text(''.join(f'{stem} 伴读 {i} in a multi-page native document.\n' for i in range(100)))
    subprocess.run(['/usr/bin/textutil','-convert',format,src],check=True)
    return src.with_suffix('.'+format)

def add_image(src):
    with fitz.open() as doc:
        page=doc.new_page(width=140,height=80)
        page.draw_rect((5,5,55,65),fill=(1,0,0))
        image=page.get_pixmap().tobytes()
    with zipfile.ZipFile(src) as archive:
        data={name:archive.read(name) for name in archive.namelist()}
    key='word/_rels/document.xml.rels'
    data[key]=data[key].replace(b'</Relationships>',b'<Relationship Id="rImg" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/image" Target="media/image.png"/></Relationships>')
    key='[Content_Types].xml'
    data[key]=data[key].replace(b'</Types>',b'<Default Extension="png" ContentType="image/png"/></Types>')
    key='word/document.xml'
    drawing=b'<w:r><w:drawing><wp:inline><wp:extent cx="1778000" cy="1016000"/><a:graphic xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main"><a:blip r:embed="rImg"/></a:graphic></wp:inline></w:drawing></w:r>'
    data[key]=data[key].replace(b'</w:p>',drawing+b'</w:p>',1)
    data['word/media/image.png']=image
    with zipfile.ZipFile(src,'w') as out:
        for key,value in data.items():out.writestr(key,value)

a,b=word('Legacy','doc'),word('Modern','docx')
add_image(b)
before=[a.read_bytes(),b.read_bytes()]
imported=call('add','--progress',a,b)['imported']
assert imported['added']==2 and not imported['errors'],imported
assert call('add',a,b)['duplicates']==2
assert [a.read_bytes(),b.read_bytes()]==before
rows=call('list')
for row in rows:
    with fitz.open(row['file']) as doc:
        assert len(doc)>1 and '伴读' in doc[0].get_text() and '99' in doc[-1].get_text()
        if row['title']=='Modern':assert doc[0].get_images()
    call('prepare',row['id'])
first,second=imported['ids']
call('rename',first,'--','First paper')
call('rename',first,'--','   ',ok=False)
call('classify','-',data=dict(categories={first:'测试分类'}))
print('Pass: Word pagination, DOCX image, preserved originals, deduplication, PDF indexing and rename')

runner=root/'mock-agent'
runner.write_text("""#!/usr/bin/python3
import sys,json
data=json.loads(sys.stdin.read().strip().splitlines()[-1])
assert all(set(p)=={'id','title','category'} for p in data['papers'])
print(json.dumps(dict(categories={p['id']:'文档阅读' for p in data['papers']})))
""")
runner.chmod(0o700)
def preview(*scope):
    result=call('ai-organize','--runner',runner,*scope)
    assert result.get('usage')
    return result['organization']
def apply(plan,ok=True):
    return call('organize','--apply',plan['token'],'--ai-categories',data=plan['categories'],ok=ok)
snapshot=call('list')
plan=preview()
assert list(plan['categories'])==[second]
assert len(preview('--all')['rows'])==2
assert call('list')==snapshot and not Path(plan['rows'][0]['newPath']).exists()
call('rename',second,'--','Updated paper')
apply(plan,ok=False)
assert apply(preview())['organized']['count']==1
assert {b['category'] for b in call('list')}=={'测试分类','文档阅读'}
assert all(Path(b['file']).is_file() for b in call('list'))
print('Pass: AI scope, private inputs, no mutation before confirmation, stale previews and apply')

# Replace both download and conversion processes in an isolated copy. Never connect to arXiv.
source=Path(__file__).resolve().parents[1]/'Source'
sandbox=root/'fake-app'/'Resources'
sandbox.mkdir(parents=True)
(sandbox.parent/'MacOS').mkdir()
(sandbox.parent/'MacOS'/'Bandu').touch()
stub=root/'slow.py'
stub.write_text("""import os,time,pathlib,sys
pathlib.Path(sys.argv[1]).write_text('partial')
print(os.getpid(),file=sys.stderr,flush=True)
time.sleep(60)
""")
script=sandbox/'bandu'
script.write_text((source/'bandu').read_text().replace('    with subprocess.Popen(command,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL) as child:',
'''    destination=command[command.index('-o')+1] if '-o' in command else command[3]
    with subprocess.Popen([sys.executable,os.environ['SLOW_CHILD'],destination]) as child:'''))
assert "SLOW_CHILD" in script.read_text()
env.update(PYTHONPATH=os.pathsep.join([str(source),str(cli.parent),os.getenv("PYTHONPATH","")]),BANDU_HOME=str(root/'cancelled'),SLOW_CHILD=str(stub))
pdf=root/'first.pdf'
with fitz.open() as doc:
    doc.new_page().insert_text((80,80),'Preserve previously imported files.')
    doc.save(pdf)
for item in (a,'1706.03762'):
    child=subprocess.Popen([sys.executable,script,'add','--progress',pdf,item,b],env=env,text=True,stdout=subprocess.PIPE,stderr=subprocess.PIPE)
    import select
    if not select.select([child.stderr],[],[],8)[0]:
        child.terminate();child.wait(timeout=5)
        raise AssertionError('Missing test helper')
    pid=int(child.stderr.readline())
    child.terminate()
    out,err=child.communicate(timeout=5)
    final=json.loads(out.splitlines()[-1])
    assert final['cancelled'] and len(final['imported']['ids'])==1,(out,err)
    try:os.kill(pid,0)
    except ProcessLookupError:pass
    else:raise AssertionError('Leaked subprocess')
    assert len(call('list'))==1 and len(list((root/'cancelled').rglob('*.pdf')))==1
    assert not list(root.glob('tmp*'))
assert call('add',b)['added']==1
print('Pass: mid-batch download and conversion cancellation, child cleanup, preserved first item and retry')
