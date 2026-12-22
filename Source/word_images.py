"""Preserve inline raster illustrations the native macOS Word reader skips."""
import json, uuid, zipfile
from xml.dom import minidom

def prepare(source, work, checkpoint):
    if source.suffix.lower()!='.docx':return source,[]
    with zipfile.ZipFile(source) as archive:
        if sum(i.file_size for i in archive.infolist())>512*1024*1024:
            raise ValueError('Word 文档解压后超过 512 MB，请另存为 PDF 后导入。')
        xml=archive.read('word/document.xml')
        if b'drawing' not in xml and b'pict' not in xml:return source,[]
        if 'word/_rels/document.xml.rels' not in archive.namelist():return source,[]
        rels=minidom.parseString(archive.read('word/_rels/document.xml.rels'))
        paths={r.getAttribute('Id'):'word/'+r.getAttribute('Target') for r in rels.getElementsByTagNameNS('*','Relationship')
               if r.getAttribute('Type').endswith('/image') and r.getAttribute('TargetMode')!='External'}
        if not paths:return source,[]
        document=minidom.parseString(xml)
        images=[]
        for node in document.getElementsByTagNameNS('*','drawing')+document.getElementsByTagNameNS('*','pict'):
            checkpoint()
            refs=node.getElementsByTagNameNS('*','blip') or node.getElementsByTagNameNS('*','imagedata')
            if not refs:continue
            key=refs[0].getAttribute('r:embed') or refs[0].getAttribute('r:id')
            name=paths.get(key)
            if name not in archive.namelist():continue
            token='PA'+uuid.uuid4().hex
            (work/token).write_bytes(archive.read(name))
            ext=node.getElementsByTagNameNS('*','extent')
            width=ext[0].getAttribute('cx') if ext else ''
            images.append(dict(token=token,width=int(width)/12700 if width.isdigit() else 0))
            text=document.createElementNS(node.namespaceURI,(node.prefix+':' if node.prefix else '')+'t')
            text.appendChild(document.createTextNode(token))
            node.parentNode.replaceChild(text,node)
        if not images:return source,[]
        path=work/'body.docx'
        with zipfile.ZipFile(path,'w',compression=zipfile.ZIP_DEFLATED) as rebuilt:
            for item in archive.infolist():
                checkpoint()
                name=item.filename
                if name.startswith('word/media/'):continue
                rebuilt.writestr(name,document.toxml(encoding='UTF-8') if name=='word/document.xml' else archive.read(item))
        manifest=work/'images.json'
        manifest.write_text(json.dumps(images))
        return path,[manifest]
