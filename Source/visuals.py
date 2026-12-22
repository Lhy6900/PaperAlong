"""Page-local geometry for 伴读. Coordinates are fractions of the rotated crop box."""
import re
from collections import defaultdict

CAP=re.compile(r'^(Figure|Fig\.?|Table|图|表)\s*([A-Z]?\d+(?:\.\d+)?[a-z]?|[IVX]+|[A-Z])(?=[.：:。\s|]|$)',re.I)
REF=re.compile(r'^(shows?|showcases?|presents?|provides?|demonstrates?|illustrates?|reports?|contains?|indicates?|compares?|summarizes?|outlines?|traces?|turns?|depicts?|in |and |gives?|lists?|also |is |we )\b',re.I)
EQ=re.compile(r'^\(\s*([A-Z]?\d+(?:\.\d+)*[a-z]?)\s*\)$')
NAMES={'figure':'图','table':'表','equation':'公式','algorithm':'算法'}
ALGORITHM=re.compile(r'^(?:Algorithm|Alg\.?|算法)\s*((?:[A-Z]\.?)?\d+(?:\.\d+)*|[IVX]+)(?=[\s.:：。|]|$)',re.I)
STEP=re.compile(r'^\s*(?:\d{1,3}\s*[:：]|\d{1,3}\.\s+|\d{1,3}\s+(?=[a-zA-Z]))')
INPUT=re.compile(r'^(?:Require|Ensure|Inputs?|Outputs?|Parameters?|Data|Result|输入|输出|要求|给定)\s*[:：]',re.I)
CONTROL=re.compile(r'^(?:return|repeat|end\s*(?:for|while|if)|while|for(?:each)?|procedure|function|until)\b|←|:=|^返回',re.I)

def algorithms(rows,rules,dual):
    """Use matching horizontal rules as boundaries; never treat an inline reference as a listing."""
    for header in rows:
        title=' '.join(header['text'].split())
        match=ALGORITHM.match(title)
        if not match:continue
        tail=title[match.end():].strip()
        if REF.match(tail) or tail.startswith(('中','所示','的')):continue
        x,y,x2,bottom=header['rect']
        near=[r for r in rules if abs(r[0]-x)<.035 and y-.016<=r[1]<=y+.006 and r[2]>=x2-.015]
        top=max(near,key=lambda r:r[1],default=None)
        left,right=(top[0],top[2]) if top else ((.5,.98) if dual and x>=.49 else (.02,.5) if dual and x2<.51 else (.02,.98))
        edges=sorted(r[1] for r in rules if abs(r[0]-left)<.018 and abs(r[2]-right)<.018 and r[1]>y+.03)
        floor=edges[0] if edges else .958
        members=[header]
        last=bottom
        inputs=steps=controls=0
        for row in sorted(rows,key=lambda r:(r['rect'][1],r['rect'][0])):
            if row is header:continue
            a,t,c,z=row['rect']
            if t<y+.004 or not left<=(a+c)/2<=right:continue
            if (t+z)/2>=floor or t-last>.031:break
            text=row['text'].strip()
            if ALGORITHM.match(text) or CAP.match(text):break
            numbered=bool(STEP.match(text))
            param=bool(INPUT.match(text))
            control=bool(CONTROL.search(text))
            marker=numbered or param or control
            if not marker and (t-last>.012 or re.match(r'^\d+(?:\.\d+)*\.?\s+[A-Z][a-z]+',text)):break
            if not top and not marker and a<=x+.005 and len(text)>90:break
            members.append(row);last=max(last,z)
            steps+=numbered;inputs+=param;controls+=control
        if len(members)<3 or not (steps>=2 or (inputs and (controls or steps or (top and edges))) or (top and controls>=2)):continue
        if not top:
            if not (steps>=2 or (inputs and controls)):continue
            left=min(r['rect'][0] for r in members)
            right=max(r['rect'][2] for r in members)
        start=top[1] if top else y
        end=max(last,floor) if edges and floor-last<.018 else last
        yield header,match[1],(left-.006,start-.003,right+.006,end+.003),[r['id'] for r in members]

def image_under_title(header,caps,pics,column,left,right):
    """A table title can be followed by a raster chart or a grid of panels."""
    a,y,c,z=header['rect']
    candidates=sorted((r for r in pics if r[1]>=z-.006 and r[3]-r[1]>.033 and r[2]-r[0]>.085
                       and min(right,r[2])-max(left,r[0])>.06),key=lambda r:r[1])
    if not candidates or candidates[0][1]-z>.063:return
    top=candidates[0][1]
    # A wrapped heading is allowed, but not separate body text or table rows.
    between=[l for l in column if z-.001<=l[1]<top-.002]
    if len(between)>2 or any(len(l[4])>28 or CAP.match(l[4]) for l in between):return
    panels=[];bottom=top
    for box in candidates:
        x,t,w,h=box
        if t-bottom>.031 or h-y>.72:break
        if panels and any(bottom<=l[1]<t-.001 and len(l[4])>18 for l in column):break
        if any(r is not header and z-.002<=r['rect'][1]<h and
               r['rect'][0]<w and x<r['rect'][2] for r,_,_ in caps):break
        panels.append(box);bottom=max(bottom,h)
    if not panels:return
    lo=min(r[0] for r in panels);hi=max(r[2] for r in panels)
    if hi-lo<.16 or bottom-top<.048 or hi<=a or lo>=c:return
    # A nearby explicit caption *below* the image owns it.
    if any(kind=='figure' and bottom-.005<=r['rect'][1]<bottom+.036 and
           r['rect'][0]<hi and lo<r['rect'][2] for r,kind,_ in caps):return
    return min(a,lo)-.008,y-.003,max(c,hi)+.008,bottom+.004

def stale_crop(item,old):
    if not item.get('raster') or not old:return False
    left,top,right,bottom=item['rect'];a,y,c,z=old['rect']
    area=max(0,min(right,c)-max(left,a))*max(0,min(bottom,z)-max(top,y))
    return area<.80*(right-left)*(bottom-top)

def detect(doc,blocks,fitz):
    pages=defaultdict(list)
    for row in blocks:pages[row['page']].append(row)
    result=[]
    for n,rows in pages.items():
        caps=[]
        for r in rows:
            t=r['text'].strip()
            m=CAP.match(t)
            if not m or REF.match(t[m.end():].strip()) or t[m.end():].lstrip().startswith(('中','所示','的')):continue
            kind='table' if m[1].lower() in ('table','表') else 'figure'
            caps.append((r,kind,m[2]))
        has_algorithm=any(ALGORITHM.match(r['text'].strip()) for r in rows)
        if not has_algorithm and not caps and not any(re.search(r'\([A-Z]?\d+(?:\.\d+)*[a-z]?\)',r['text']) for r in rows):continue
        p=doc[n-1];w=p.rect.width;h=p.rect.height
        def rect(bb):
            b=fitz.Rect(bb)*p.rotation_matrix
            return (b.x0/w,b.y0/h,b.x1/w,b.y1/h)
        lines=[];sizes={}
        for b in p.get_text('dict',flags=fitz.TEXT_PRESERVE_WHITESPACE)['blocks']:
            for l in b.get('lines',[]):
                text=''.join(s['text'] for s in l['spans']).strip()
                if text:
                    lines.append((*rect(l['bbox']),text))
                    sizes[lines[-1]]=max(s['size'] for s in l['spans'])
        boxes=[]
        body=[l for l in lines if len(l[4])>30 and sizes[l]>=8 and len(re.findall(r'[A-Za-z]{3,}',l[4]))>=4]
        dual=sum(1 for l in body if l[2]<.51)>=3 and sum(1 for l in body if l[0]>.49)>=3
        pics=[rect(info['bbox']) for info in p.get_image_info()] if caps else []
        def add(row,kind,num,bounds,members=None):
            a,y,c,z=bounds
            box=[round(max(0,min(1,v)),6) for v in (a,y,c,z)]
            if box[2]<=box[0] or box[3]<=box[1]:return
            key=kind+'-'+row['id']+'-'+num
            if any(q['id']==key for q in boxes):return
            boxes.append(dict(id=key,kind=kind,label=NAMES[kind]+' '+num,page=n,rect=box,anchor=row['id'],caption=row['text'][:420] if kind!='equation' else ''))
            if members:boxes[-1]['members']=members
        if has_algorithm:
            rules=[rect(d['rect']) for d in p.get_drawings()]
            rules=[r for r in rules if r[2]-r[0]>.21 and 0<=r[3]-r[1]<.004]
            for header,num,bounds,members in algorithms(rows,rules,dual):
                add(header,'algorithm',num,bounds,members)
        # A caption may span the page or just one of two adjacent columns.
        for r,kind,num in caps:
            a,y,c,z=r['rect']
            left,right=(.045,.498) if c<.504 and a<.29 else ((.502,.955) if a>.496 else (.045,.955))
            column=[l for l in lines if left<(l[0]+l[2])/2<right or l[0]<.27 and l[2]>.72]
            def prose(l):
                t=l[4]
                return sizes[l]>=7.9 and (len(re.findall(r'[A-Za-z]{2,}',t))>=6 and len(t)>36 or len(re.findall('[一-龥]',t))>=16 or
                        re.match(r'^\d+(?:\.\d+)*\s+[A-Z][a-z]{2,}',t) or CAP.match(t))
            above=max([l[3] for l in column if l[3]<=y+.001 and prose(l)]+[.035])
            below=min([l[1] for l in column if l[1]>=z-.001 and prose(l)]+[.956])
            if kind=='table':
                def density(start,end):
                    return sum(1 for l in column if start<(l[1]+l[3])/2<end and l[2]-l[0]<.18)
                # Tables normally have titles above, but some venues place them below.
                up=density(above,y)>max(4,2*density(z,below)) and (below-z<.07 or density(z,below)<3)
            else:up=True
            for other,okind,onum in caps:
                if other is r:continue
                oa,oy,oc,oz=other['rect']
                if oa>=right or oc<=left:continue
                if oz<=y:above=max(above,oz)
                if oy>=z:below=min(below,oy)
            if kind=='table':
                raster=image_under_title(r,caps,pics,column,left,right)
                if raster:
                    add(r,kind,num,raster)
                    boxes[-1]['raster']=True
                    continue
            if kind=='table' and not up:
                starts=[iy for ia,iy,ic,iz in pics if z+.03<iy<below and left<(ia+ic)/2<right and iz-iy>.022]
                if starts:below=min(starts)-.003
            if kind=='figure' and up:
                starts=[iy for ia,iy,ic,iz in pics if above<iy<y and left<(ia+ic)/2<right and iz-iy>.022]
                if starts and any(kk=='table' and rr['rect'][3]<y and rr['rect'][3]>=above-.01 for rr,kk,_ in caps):
                    above=max(above,min(starts)-.012)
            low,high=(above+.002,z+.003) if up else (y-.003,below-.002)
            for item in boxes:
                if item['kind']!='algorithm':continue
                ax,ay,bx,by=item['rect']
                if ax>=right or bx<=left:continue
                if by<y:low=max(low,by)
                if ay>z:high=min(high,ay)
            if high-low>.68 or high-low<z-y:low,high=y,z
            add(r,kind,num,(left,low,right,high))
        for a,y,c,z,t in lines:
            m=EQ.fullmatch(t)
            if not m or not (.398<c<.508 or .75<c<.96):continue
            mid=(z+y)/2
            if any(v['kind']!='equation' and v['rect'][0]<=a<=v['rect'][2] and v['rect'][1]<mid<v['rect'][3] for v in boxes):continue
            left=.045
            if dual and c>.75 and any(l[2]<.5 and l[0]<.28 and abs(l[1]-y)<.075 and len(l[4])>30 for l in lines):left=.501
            nearby=[l for l in lines if l[0]>=left-.008 and l[2]<c+.02 and l[1]<.932 and abs((l[1]+l[3])/2-mid)<.092]
            def stop(l):
                return len(re.findall(r'[A-Za-z]{3,}',l[4]))>=4 or EQ.fullmatch(l[4])
            top=max([l[3] for l in nearby if l[3]<y+.001 and stop(l)]+[mid-.087])
            bottom=min([l[1] for l in nearby if l[1]>z-.001 and stop(l)]+[mid+.061])
            # Adjacent numbered equations can have overlapping font boxes.
            tags=[(l[1]+l[3])/2 for l in nearby if EQ.fullmatch(l[4]) and abs(l[2]-c)<.03]
            top=max([top]+[v+.006 for v in tags if v<mid-.006])
            bottom=min([bottom,mid+.014]+[v-.006 for v in tags if v>mid+.006])
            formula=[l for l in nearby if top<(l[1]+l[3])/2<bottom and not stop(l) and not (l[1]>.9 and l[4].isdigit())]
            if not formula:continue
            if not re.search('[=∫∆∇×−+≈≤≥∑∂∈α-ω]|[A-Za-z]\\s*[(]|[0-9][A-Za-z]', ''.join(l[4] for l in formula)) and len(formula)<3:continue
            target=min(rows,key=lambda r:abs(max(r['rect'][1]-mid,mid-r['rect'][3],0))+abs(r['rect'][2]-c))
            add(target,'equation',m[1],(min(l[0] for l in formula)-.009,min(y,min(l[1] for l in formula))-.003,c+.01,max(z,max(l[3] for l in formula))+.003))
        result.extend(sorted(boxes,key=lambda q:(round(q['rect'][1],2),q['rect'][0])))
    return result

def manual(key,pages):
    if not re.fullmatch(r'crop-\d{1,6}(?:-\d{1,5}){4}',key):raise ValueError('未找到图表或公式，请重新选择。')
    p,a,b,c,d=map(int,key.split('-')[1:])
    if not (1<=p<=pages and 0<=a<c<=10000 and 0<=b<d<=10000):raise ValueError('框选区域无效。')
    return dict(id=key,kind='crop',label='自选区域',page=p,rect=[v/10000 for v in (a,b,c,d)],caption='',anchor='')
