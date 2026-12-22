'use strict';
const root=document.getElementById('paper');
const add=(parent,tag,cls='')=>{const e=document.createElement(tag);e.className=cls;parent.append(e);return e};
const key=s=>s.replace(/[\s()（）]/g,'').toUpperCase();
const latex=/\x60\x60\x60[^]*?\x60\x60\x60|\x60[^\x60\n]+\x60|\\\[[^]*?\\\]|\\\([^]*?\\\)|\$\$[^]*?\$\$|\\begin\{(equation\*?|align\*?|gather\*?|alignat\*?|multline\*?|displaymath)\}[^]*?\\end\{\1\}|(?<![\\$])\$(?![\s$])(?:\\.|[^$\n\\])+?(?<!\s)\$(?!\$)/g;
function protect(value){
 const tokens=[];
 const clean=value.replace(/[\uE000\uE001]/g,' ').replace(latex,s=>{
    const id=tokens.push(s)-1;
    return '\uE000'+id+'\uE001'
 });
 return {tokens,clean}
}
function formula(parent,raw){
 if(raw.startsWith('`')){const f=raw.startsWith('```');add(parent,f?'pre':'code').textContent=raw.slice(f?3:1,f?-3:-1);return}
 const env=raw.startsWith('\\begin');
 const display=env||raw.startsWith('$$')||raw.startsWith('\\[');
 const n=display||raw.startsWith('\\(')?2:1;
 const src=(env?raw:raw.slice(n,-n)).trim();
 const dest=add(parent,'span',display?'eq':'math');
 try{
  katex.render(src,dest,{displayMode:display,throwOnError:true,strict:'ignore',trust:false,maxExpand:700,maxSize:16});
  dest.title=src
 }catch(e){dest.className='raw';dest.textContent=raw}
}
const ref=/\uE000\d+\uE001|\*\*[^*\n]+?\*\*|(?:图|表|公式|算法)\s*[（(]?\s*[A-Za-z]?\d+(?:\.\d+)?[a-z]?[)）]?(?![a-zA-Z0-9])/g;
const cue=/^(?:先看|再看|接着看|最后看|首先看|从左到右|从上到下|左图|右图|上图|下图|横轴|纵轴|这张图主要说明|这意味着|需要注意的是|不过|值得注意的是|但要注意|局限在于|换句话说)[^，。：；\uE000]{0,11}(?=[，。：；])/;
const result=/^(?:(?:这|由此|结果|实验|上述结果|对比|这张图|这张表|这说明|这组实验|这个结果)(?:主要|可以|直接|也|能)?(?:表明|说明|意味着|可见|显示)|因此，|总的来说|总体而言|结论是)/;
const limit=/^(?:不过[，、]|但(?:是|要|需|不能|这|仅|并|值得)|需要注意|值得注意|要注意|局限|注意[，：]|这里要注意|这并不意味着|仅凭)/;
function renderText(el,value,tokens,refs){
 let s=value;
 const prefix=s.match(cue);
 if(prefix){add(el,'span','key').textContent=prefix[0];s=s.slice(prefix[0].length)}
 let last=0;
 for(const m of s.matchAll(ref)){
  el.append(s.slice(last,m.index));const raw=m[0];
  if(raw.startsWith('\uE000'))formula(el,tokens[Number(raw.slice(1,-1))]);
  else if(raw.startsWith('**')){renderText(add(el,'strong'),raw.slice(2,-2),tokens,refs)}
  else if(refs.has(key(raw))){
   const a=add(el,'a');a.textContent=raw;a.href='#';a.title='在左侧查看原文';
   a.onclick=ev=>{ev.preventDefault();window.webkit.messageHandlers.jump.postMessage(refs.get(key(raw)))}
  }else el.append(raw);
  last=m.index+raw.length
 }
 el.append(s.slice(last))
}
// Form table rows before prose splitting. TeX and code spans are already protected.
function cells(line){
 if(!line.includes('|'))return null;
 const fields=[''];
 for(let i=0;i<line.length;i++){
  const ch=line[i];
  if(ch==='\\' && line[i+1]==='|'){fields[fields.length-1]+='|';i++}
  else if(ch==='|')fields.push('');
  else fields[fields.length-1]+=ch;
 }
 if(line.startsWith('|'))fields.shift();
 if(line.endsWith('|')&&fields.at(-1)==='')fields.pop();
 return fields.map(x=>x.trim())
}
function readTable(lines,i){
 const headings=cells(lines[i]);
 if(!headings?.length||i+1===lines.length)return;
 const rules=cells(lines[i+1]);
 if(!rules || rules.length!==headings.length || !rules.every(x=>/^:?-{2,}:?$/.test(x)))return;
 const align=rules.map(x=>x.endsWith(':')?(x.startsWith(':')?'center':'right'):'left');
 const body=[];
 let next=i+2;
 for(;next<lines.length;next++){
  const row=cells(lines[next]);
  if(!row?.length || row.length>headings.length ||
      (row.length===1&&!lines[next].startsWith('|')) ||
      (lines[next+1] && cells(lines[next+1])?.every(x=>/^:?-{2,}:?$/.test(x))))break;
  body.push(row)
 }
 return {headings,align,body,next}
}
function renderTable(parent,block,refs){
 const {headings,align,body}=block.table;
 const table=add(parent,'table');
 const columns=headings.length;
 if(columns>3)table.style.minWidth=(columns*7.6)+'em';
 function row(section,values,tag){
  const tr=add(section,'tr');
  headings.forEach((_,j)=>{
   const cell=add(tr,tag);
   if(tag==='th')cell.scope='col';
   cell.style.textAlign=align[j];
   renderText(cell,(values[j]||'').replace(/<br\s*\/?>/gi,'\n'),block.tokens,refs)
  })
 }
 row(add(table,'thead'),headings,'th');
 const tbody=add(table,'tbody');
 for(const values of body)row(tbody,values,'td')
}
// Only local figures returned by the native PDF reader can become images.
const imageLine=/^\[\[\s*((?:图|表)\s*[A-Za-z0-9.]+)\s*(?:[@＠]\s*(\d+))?\s*\]\]$/;
function guideFigure(parent,b,data){
 const matches=data.refs.filter(e=>(e.kind==='figure'||e.kind==='table')&&
    key(e.label)===key(b.label)&&(!b.page||Number(e.page)===Number(b.page)));
 if(matches.length!==1){
    parent.className='missing-figure';
    parent.textContent=b.label+' · 暂无对应原图';
    return
 }
 const item=matches[0];
 const btn=add(parent,'button','jump-figure');
 const title=item.label+' · 第 '+item.page+' 页';
 btn.title='在左侧查看原图';btn.setAttribute('aria-label',title+'，定位到原文');
 btn.onclick=()=>window.webkit.messageHandlers.jump.postMessage(item.id);
 const img=add(btn,'img');img.hidden=true;img.alt=item.label;
 const caption=add(btn,'span');caption.textContent=title+' · 载入中…';
 const fallback=()=>{img.hidden=true;caption.textContent=title+' · 查看原文 ↖'};
 img.onerror=fallback;
 img.onload=()=>{img.hidden=false;caption.textContent=title+'  ↖'};
 const bridge=window.webkit?.messageHandlers?.figure;
 if(!bridge){fallback();return}
 bridge.postMessage(item.id).then(value=>{
   if(!parent.isConnected)return;
   if(value)img.src='data:image/png;base64,'+value;
   else fallback()
 }).catch(fallback)
}
function rows(data){
 const out=[];
 data.parts.forEach((section,index)=>{
  let {clean,tokens}=protect(section.text);
  const label=data.label;
  if(label&&index===0){
   const prefix=clean.match(/^\s*(?:\*\*)?((?:图|表|公式|算法)\s*[（(]?\s*[a-zA-Z]?\d+(?:\.\d+)?[a-z]?[）)]?)(?:\s*[（(]第?\s*\d+\s*页[）)])?(?:\*\*)?\s*(?:[：:。]|(?=\s))\s*/);
   if(prefix&&key(prefix[1])===key(label)&&clean.slice(prefix[0].length).trim())clean=clean.slice(prefix[0].length)
  }
  function push(tag,cls,s){if(s.trim())out.push({tag,cls,s:s.trim(),tokens})}
  if(section.title&&section.title!=='全局导读'&&key(section.title.split(' · ')[0])!==key(label))push('h2','',section.title)
  if(data.mode==='inline'&&!clean.includes('|')){push('p','',clean);return}
  let lead=data.mode==='visual'&&index===0,first=true;
  const lines=clean.split(/\r?\n/).map(v=>v.trim()).filter(Boolean);
  for(let i=0;i<lines.length;i++){
   const line=lines[i];
   const marker=data.mode==='guide'&&line.match(imageLine);
   if(marker){
    out.push({tag:'figure',cls:'guide-figure',label:marker[1],page:marker[2]});first=false;continue
   }
   if(/^\uE000\d+\uE001$/.test(line)){push('p','',line);first=false;continue}
   const table=readTable(lines,i);
   if(table){
    out.push({tag:'div',cls:'table-wrap',table,tokens});
    first=false;lead=false;i=table.next-1;continue;
   }
   if(data.mode==='inline'){push('p','',line);continue}
   if(/^#{1,4}\s+/.test(line)||data.mode==='guide'&&line.length<65&&(/^[一二三四五六七八九十百]+[、.．]/.test(line)||/^\d+(\.\d+)*[.、 ]\s*/.test(line)&&!/[。！]$/.test(line)||first&&!/[。，；！]$/.test(line))){
    push(first&&out.length===0?'h1':'h2','',line.replace(/^#{1,4}\s+/,''));first=false;continue
   }
   first=false;
   if(data.mode==='chat'){push('p','',line);continue}
   const sentences=line.match(/[^。！？]*[。！？]+[”’」』）】]*|[^。！？]+$/gu)||[line];
   let current='',cls='';
   const flush=()=>{if(current)push(cls?'blockquote':'p',cls,current);current='';cls=''};
   for(let sentence of sentences){
    const part=sentence.trim();if(!part)continue;
    if(lead){lead=false;if(part.length<=96){push('p','lead',part);continue}}
    const type=limit.test(part)?'limit':result.test(part)?'result':'';
    if(type||cue.test(part)||current.length>=108||current.length>57&&current.length+part.length>154)flush();
    if(type)cls=type;
    current+=sentence
   }
   flush()
  }
 });
 if(!data.compact||out.length<2)return out;
 const keep=out.filter((b,i)=>i===0||b.tag.startsWith('h')||b.cls||out[i-1]?.tag.startsWith('h'));
 if(data.mode==='guide' && keep.length===1)return out.filter((b,i)=>i===0||i===out.length-1);
 return keep
}
function size(){
 const h=Math.ceil(root.getBoundingClientRect().height);
 if(h>0)window.webkit.messageHandlers.size.postMessage(h)
}
function present(data){
 root.replaceChildren();root.style.fontSize=data.font+'px';root.className=data.mode;
 const refs=new Map(data.refs.map(e=>[key(e.label),e.id]));
 for(const b of rows(data)){const el=add(root,b.tag,b.cls);if(b.tag==='figure')guideFigure(el,b,data);else if(b.table)renderTable(el,b,refs);else renderText(el,b.s,b.tokens,refs)}
 size();document.fonts.ready.then(size)
}
new ResizeObserver(size).observe(root)
