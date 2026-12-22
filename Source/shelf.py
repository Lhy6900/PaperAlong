"""Local, preview-first management of the PDF library."""
import hashlib, json, os, re, shutil, unicodedata
from pathlib import Path

def base_folder(root):
    config=root/'library-root.json'
    if config.exists():
        return Path(json.loads(config.read_text())['path'])
    if os.getenv('BANDU_HOME'):return root.resolve()/'Library'
    return Path.home()/'Documents/PaperAlong'

def validate(folder):
    if not folder.is_absolute() or folder.resolve()!=folder or folder==Path('/') or (folder.exists() and not folder.is_dir()):
        raise ValueError('主文件夹无效或已被替换，请重新选择。')
    return folder

def group_dir(folder,category):
    validate(folder)
    path=folder/category
    if path.parent!=folder or path.is_symlink() or (path.exists() and not path.is_dir()):
        raise ValueError('分类目录不可用，请检查同名文件或链接：'+str(path))
    return path

def clip(value,n):
    return value.encode('utf-8')[:n].decode('utf-8','ignore').strip()

def clean(value):
    return re.sub(r'[/\\:\x00-\x1f]+',' - ',value).strip('. ')

def destination(parent,name,used):
    stem=clip(clean(Path(name).stem),220) or 'Paper'
    for i in range(1,100000):
        p=parent/(stem+('' if i==1 else ' ('+str(i)+')')+'.pdf')
        key=unicodedata.normalize('NFC',str(p)).casefold()
        if key not in used and not os.path.lexists(p):
            used.add(key)
            return p
    raise ValueError('同名文件过多')

def stamp(path):
    s=path.stat()
    return str(s.st_size)+'-'+str(s.st_mtime_ns)

def transfer(src,dst,digest,sha,move=False,checkpoint=None):
    """No replacement. A managed move keeps its old link until catalog commit."""
    dst.parent.mkdir(parents=True,exist_ok=True)
    if dst.parent.resolve()!=dst.parent:raise ValueError('目标目录已变化')
    if move:
        try:os.link(src,dst,follow_symlinks=False)
        except FileExistsError:raise
        except OSError:pass
        else:return
    with src.open('rb') as f:
        out=dst.open('xb')
        try:
            with out:
                while True:
                    if checkpoint:checkpoint()
                    chunk=f.read(1024*1024)
                    if not chunk:break
                    out.write(chunk)
                out.flush();os.fsync(out.fileno())
            if sha(dst)!=digest:raise ValueError('复制校验失败')
        except BaseException:
            dst.unlink(missing_ok=True)
            raise

def suggest(b):
    cat=b.get('category')
    if cat and cat!='未分类':return clip(clean(cat),120) or '未分类'
    title=(b['title']+' '+Path(b['path']).stem).replace('_',' ')
    for pattern,name in [
        (r'\b[34]d\b|sceneanything|reconstruction of .*scene|gaussian splatting|三维重建','三维重建与场景生成'),
        (r'super.resolution|video restoration|超分辨','超分与视频修复'),
        (r'tokeniz|autoencoder|\bvae\b|分词器','视觉分词与自编码器'),
        (r'video.*(?:generat|render)|(?:generat|render).*video|视频生成','视频生成与渲染'),
        (r'video.*(?:reason|agent)|agent.*video','智能体与视频推理'),
        (r'segmentat|visual understanding|图像分割','视觉理解与分割'),
        (r'reinforcement learning|distill|强化学习','强化学习与蒸馏'),
        (r'diffusion|flow matching|扩散模型','扩散理论与采样'),
        (r'pre.?training|representation learning|预训练','预训练与表征对齐'),
        (r'language models?|\bllms?\b|大语言模型','语言模型'),
        (r'\bagent(s|ic)?\b|智能体','智能体')]:
        if re.search(pattern,title,re.I):return name
    return '未分类'

def plan(folder,books,categories=None):
    validate(folder)
    rows=[];used=set()
    for b in sorted(books,key=lambda b:b['id']):
        if categories is None:cat=suggest(b)
        else:
            if b['id'] not in categories:continue
            cat=categories[b['id']]
            if not isinstance(cat,str) or not cat or clip(clean(cat),120)!=cat:
                raise ValueError('分类名称无效，请重新整理。')
        src=Path(b['path'])
        item=dict(id=b['id'],title=b['title'],category=cat,oldCategory=b.get('category') or '未分类',oldPath=b['path'],newPath='',action='skip',signature='')
        rows.append(item)
        if not src.is_file() or src.is_symlink() or src.resolve()!=src:continue
        item['signature']=stamp(src)
        target=group_dir(folder,cat)
        inside=folder in src.parents
        if src.parent==target:
            dst=src
            action='keep' if cat==(b.get('category') or '未分类') else 'label'
        else:
            name=src.name
            if re.fullmatch(r'\d{4}\.\d{4,5}(?:v\d+)?',src.stem) and b['title']!=src.stem:
                name=src.stem+' - '+b['title']+'.pdf'
            dst=destination(target,clean(name),used)
            action='move' if inside else 'copy'
        item.update(newPath=str(dst),action=action)
    result=dict(path=str(folder),rows=rows)
    if categories is not None:result['categories']=categories
    result['token']=hashlib.sha256(json.dumps(result,sort_keys=True).encode()).hexdigest()
    return result

def organize(folder,books,token,sha,commit,categories=None):
    preview=plan(folder,books,categories)
    if token is None:return preview
    if token!=preview['token']:raise ValueError('论文库或文件已变化，请重新预览后再整理。')
    catalog={b['id']:b for b in books}
    changes=[r for r in preview['rows'] if r['action'] not in ('skip','keep')]
    created=[];dirs=set();remove=[];retained=[]
    try:
        for row in changes:
            b=catalog[row['id']]
            src,dst=Path(row['oldPath']),Path(row['newPath'])
            if sha(src)!=b['sha256']:raise ValueError('文件内容已变更，请重新导入：'+src.name)
            move=row['action']=='move'
            if src!=dst:
                if not dst.parent.exists():dirs.add(dst.parent)
                transfer(src,dst,b['sha256'],sha,move)
                created.append(dst)
                if move:
                    if stamp(src)!=row['signature']:raise ValueError('文件在整理时发生变化，请重新预览。')
                    remove.append((src,src.stat().st_ino,row['signature']))
            paths=[p for p in b['paths'] if p!=str(dst) and not (move and p==str(src))]
            b.update(path=str(dst),paths=[str(dst)]+paths,group=row['category'],stamp=stamp(dst))
            if row['category']!='未分类':b['category']=row['category']
        if changes:commit(books)
    except BaseException:
        for p in reversed(created):p.unlink(missing_ok=True)
        for d in dirs:
            try:d.rmdir()
            except OSError:pass
        raise
    for p,ino,sig in remove:
        try:
            if p.stat().st_ino==ino and stamp(p)==sig:p.unlink()
            else:retained.append(str(p))
        except OSError:retained.append(str(p))
    return dict(count=len(changes),retained=retained)
