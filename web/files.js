// Local files only. Native PDF renderers send one page at a time.
let mode='grid', pageNo=1, total=1, revision=0, picture=null, bodyText='', lines=[], wordSize=0
const types={
  photo:['选择照片','按纸宽等比例缩放。支持 JPG、PNG 等系统可解码图片。','image/*'],
  pdf:['选择 PDF','按原版式缩至纸宽。每次仅打印当前页。','application/pdf'],
  word:['选择 Word 文档','DOCX 正文和表格文字按纸宽重排。图片、原版式或旧版 DOC 请先转成 PDF。','.docx,application/vnd.openxmlformats-officedocument.wordprocessingml.document']
}
const categories={
  docs:['文档打印','pdf','word'],
  photos:['照片打印','photo'],
  templates:['打印模板','text','grid']
}
function changeMode(next){
  if(busy)return
  if(mode==='pdf')pdfRequest(-1)
  mode=next
  revision++;picture=null;bodyText='';wordSize=0;lines=[];total=pageNo=1
  for(const b of document.querySelectorAll('[data-mode]'))b.setAttribute('aria-pressed',String(b.dataset.mode===mode))
  el('grid').hidden=mode!=='grid'
  el('densityRow').hidden=mode==='grid'
  el('densityHint').hidden=mode==='grid'
  el('textBox').hidden=mode!=='text'
  el('files').hidden=mode==='grid'
  el('fontRow').hidden=!['word','text'].includes(mode)
  el('toneRow').hidden=!['photo','pdf'].includes(mode)
  el('tone').value=mode==='photo'?'dots':'ink'
  el('filename').textContent=el('notice').textContent=el('status').textContent=''
  for(const id of ['choose','fileHelp'])el(id).hidden=mode==='text'
  if(types[mode]){
    const [caption,hint,accept]=types[mode]
    el('choose').textContent=caption
    el('fileHelp').textContent=hint
    el('picker').accept=accept
  }
  render()
}
function showCategory(key){
  if(busy)return
  const group=categories[key]
  el('home').hidden=el('brand').hidden=!!group
  el('editor').hidden=el('back').hidden=!group
  el('diagnostic').textContent=''
  if(group){
    el('back').querySelector('span').textContent=group[0]
    el('modes').hidden=group.length===2
    for(const b of document.querySelectorAll('[data-mode]'))b.hidden=!group.includes(b.dataset.mode)
    changeMode(group[1])
  }else changeMode('grid')
  window.scrollTo(0,0)
}
function setupFiles(){
  for(const b of document.querySelectorAll('[data-open]'))b.onclick=()=>showCategory(b.dataset.open)
  for(const b of document.querySelectorAll('[data-mode]'))b.onclick=()=>{
    if(b.dataset.mode!==mode)changeMode(b.dataset.mode)
  }
  el('back').onclick=()=>showCategory(null)
  el('choose').onclick=()=>{
    if(mode==='pdf'){
      resetFile()
      pdfRequest(0)
    }else{
      el('picker').value=''
      el('picker').click()
    }
  }
  el('picker').onchange=()=>loadFile(el('picker').files[0])
  el('page').oninput=()=>{armed=false;go.disabled=true;packet=null;go.textContent='连接并打印'}
  el('page').onchange=()=>turn(Number(el('page').value))
  el('prev').onclick=()=>turn(pageNo-1)
  el('next').onclick=()=>turn(pageNo+1)
}
function resetFile(){
  revision++
  total=pageNo=1
  picture=null;bodyText='';wordSize=0;lines=[]
  el('filename').textContent=el('status').textContent=''
  el('notice').textContent='正在读取…'
  render()
}
function turn(n){
  if(busy)return
  pageNo=Number.isInteger(n)&&n>=1&&n<=total?n:pageNo
  if(mode==='pdf'){
    revision++;picture=null
    el('notice').textContent='正在读取页面…'
    pdfRequest(pageNo)
  }
  render()
}
function pdfRequest(page){
  const args=[page,revision]
  if(window.Android)window.Android.pdf(...args)
  else if(window.webkit?.messageHandlers?.pdf)window.webkit.messageHandlers.pdf.postMessage(args)
  else el('notice').textContent='请使用手机应用打开 PDF'
}
async function pdfResult(id,count,base64){
  if(id!==revision||mode!=='pdf')return
  if(!count){
    el('notice').textContent=count===0?'无法读取 PDF，请确认文件未损坏、未加密。':''
    render();return
  }
  try{
    const img=await decodeImage('data:image/png;base64,'+base64)
    if(id!==revision)return
    total=count;picture=img
    el('filename').textContent='PDF · 共 '+count+' 页'
    el('notice').textContent=''
    render()
  }catch(e){if(id===revision)el('notice').textContent='页面解码失败'}
}
function decodeImage(url){
  return new Promise((resolve,reject)=>{
    const img=new Image()
    img.onload=()=>resolve(img)
    img.onerror=()=>reject(Error('图片格式无法识别，请选择 JPG 或 PNG'))
    img.src=url
  })
}
async function loadFile(file){
  if(!file)return
  resetFile()
  const id=revision
  try{
    if(file.size>25*1024*1024)throw Error('请选择 25 MB 以内的文件')
    if(mode==='word'){
      const data=await file.arrayBuffer()
      if(id!==revision)return
      bodyText=wordText(new Uint8Array(data))
    }else{
      const url=URL.createObjectURL(file)
      try{
        const img=await decodeImage(url)
        if(id!==revision)return
        picture=img
      }finally{URL.revokeObjectURL(url)}
    }
    el('filename').textContent=file.name
    el('notice').textContent=''
    render()
  }catch(e){if(id===revision)el('notice').textContent=e.message||'文件读取失败'}
}
function wordText(data){
  const limit=8*1024*1024
  let documentXml
  try{
    const files=fflate.unzipSync(data,{filter:f=>f.name==='word/document.xml'&&f.originalSize<=limit})
    documentXml=files['word/document.xml']
  }catch(e){}
  if(!documentXml||documentXml.length>limit)throw Error('请选择未加密 DOCX，正文 XML 不超过 8 MB')
  const xml=new TextDecoder().decode(documentXml)
  if(/<!DOCTYPE/i.test(xml))throw Error('不支持此文档格式')
  const doc=new DOMParser().parseFromString(xml,'application/xml')
  const body=doc.getElementsByTagNameNS('*','body')[0]
  if(!body||doc.querySelector('parsererror'))throw Error('无法解析 DOCX')
  let text=''
  for(const node of body.getElementsByTagName('*')){
    switch(node.localName){
      case 'p':text+='\n';break
      case 't':text+=node.textContent;break
      case 'tab':text+='  ';break
      case 'br':case 'cr':text+='\n';break
    }
    if(text.length>60000)throw Error('正文超过 6 万字，请拆分文档')
  }
  if(!text.trim())throw Error('没有可打印的正文，请先转为 PDF')
  return text.trim()
}
function wrapWord(size){
  ctx.font=size+'px sans-serif'
  lines=[]
  let line='',width=0
  const widths=new Map()
  for(const char of bodyText){
    if(char==='\n'){lines.push(line);line='';width=0;continue}
    if(!widths.has(char))widths.set(char,ctx.measureText(char).width)
    const advance=widths.get(char)
    if(width+advance>364){lines.push(line);line='';width=0}
    line+=char;width+=advance
  }
  lines.push(line)
  wordSize=size
  pageNo=1
  total=Math.ceil(lines.length/20)
}
function renderFile(){
  go.disabled=true
  paper.height=0
  el('summary').textContent=''
  el('paging').hidden=total<=1
  const isText=mode==='text'||mode==='word'
  if(mode==='text'){
    const value=el('freeText').value
    el('counter').textContent=value.length+' / 3000'
    if(value!==bodyText){bodyText=value;wordSize=0}
    if(!value.trim()){el('paging').hidden=true;return}
  }
  const size=Number(el('bodySize').value)
  if(['top','bottom',...(isText?['bodySize']:[])].some(k=>!el(k).value||!el(k).checkValidity())){
    el('summary').textContent='请检查字号和留白';return
  }
  const top=Number(el('top').value)*8,bottom=Number(el('bottom').value)*8
  let height,width=384,rows
  const lineHeight=Math.ceil(size*1.4)
  if(isText){
    if(!bodyText)return
    if(wordSize!==size)wrapWord(size)
    rows=lines.slice((pageNo-1)*20,pageNo*20)
    height=rows.length*lineHeight+12
  }else{
    if(!picture)return
    const ratio=picture.height/picture.width
    height=Math.max(1,Math.min(3600,Math.round(384*ratio)))
    width=Math.min(384,height/ratio)
  }
  el('paging').hidden=total<=1
  el('pages').textContent=total
  el('page').value=pageNo
  el('page').max=total
  el('prev').disabled=busy||pageNo<=1
  el('next').disabled=busy||pageNo>=total
  paper.height=height+top+bottom
  ctx.fillStyle='white';ctx.fillRect(0,0,384,paper.height)
  if(rows){
    ctx.fillStyle='black';ctx.font=size+'px sans-serif';ctx.textBaseline='middle'
    ctx.textAlign=mode==='text'?el('align').value:'left'
    const x={left:10,center:192,right:374}[ctx.textAlign]
    rows.forEach((line,i)=>ctx.fillText(line,x,top+6+(i+.5)*lineHeight,364))
  }else{
    ctx.imageSmoothingQuality='high'
    ctx.drawImage(picture,(384-width)/2,top,width,height)
  }
  const image=ctx.getImageData(0,0,384,paper.height)
  const level=Number(el('density').value)
  if(!rows)mono(image.data,el('tone').value==='dots',level)
  previewBits(image,raster(image.data,rows?level:0))
  el('sheet').scrollTop=0
}
function mono(data,dots,level){
  // Ordered dithering avoids diffusion across blank margins.
  const bayer=[0,8,2,10,12,4,14,6,3,11,1,9,15,7,13,5]
  for(let p=0;p<data.length/4;p++){
    const i=4*p
    const gray=.299*data[i]+.587*data[i+1]+.114*data[i+2]
    const threshold=dots?(bayer[((p/384|0)%4)*4+p%4]+.5)*16:166
    data[i]=gray<Math.min(254,Math.max(1,threshold+level*24))?0:255
  }
}
