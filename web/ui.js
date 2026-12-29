const segmenter=typeof Intl.Segmenter==='function' ? new Intl.Segmenter(undefined,{granularity:'grapheme'}) : null
const el=id=>document.getElementById(id)
const paper=el('paper'),ctx=paper.getContext('2d'),go=el('go')
let packet,armed=false,busy=false,testing=false
const MIN_FONT=8,MAX_LINES=4096
const linkStates={off:'未连接',connecting:'连接中',connected:'已连接'}
function setLinkState(state){
  const b=el('probe')
  b.dataset.state=state
  el('probeText').textContent=linkStates[state]
  b.disabled=state==='connecting'
}

const BORDER_STYLES={dash:'裁切虚线',thin:'细实线',bold:'粗实线',double:'双线框',dotted:'点线框',round:'圆角框',corner:'四角定位',none:'无边框'}
const cellDefaults=()=>({text:'',size:64,spacing:4,align:'center',density:0,bold:true,border:'dash',vertical:false,rotate:0})
const styleInputs=['cellSize','cellSpacing','cellAlign','cellDensity','cellWeight','cellBorder','cellLayout','cellRotate']
const off=document.createElement('canvas'),octx=off.getContext('2d')
let gridCols=2,gridRows=5,cells=[],sel=new Set([0]),multi=false,activeRows=0
let printBorder=true,borderStyle='dash'

function buildGridDOM(){
  const host=el('gridCells')
  host.style.setProperty('--cols',gridCols)
  host.innerHTML=''
  cells.forEach((_,i)=>{
    const b=document.createElement('button')
    b.type='button'
    b.className='gcell'
    b.innerHTML='<em></em><span></span>'
    b.onclick=()=>pickCell(i)
    host.appendChild(b)
  })
  el('gridSize').textContent=gridCols+' × '+gridRows
  updateCellDOM()
}
function updateCellDOM(){
  const nodes=el('gridCells').children
  for(let i=0;i<cells.length;i++){
    const b=nodes[i],c=cells[i]
    b.setAttribute('aria-selected',String(sel.has(i)))
    b.dataset.filled=String(!!c.text.trim())
    b.querySelector('em').textContent=String(i+1)
    b.querySelector('span').textContent=c.text.trim()||'空白'
  }
}
function syncPanel(){
  const list=[...sel].filter(i=>i<cells.length)
  el('gridMulti').setAttribute('aria-pressed',String(multi))
  el('cellFill').hidden=!multi||!list.length
  if(!list.length){
    el('cellTitle').textContent='未选中格子'
    el('cellHint').textContent='点选格子，或开启多选'
    el('cellText').value=''
    return
  }
  const first=cells[list[0]]
  el('cellTitle').textContent=multi?'已选 '+list.length+' 格':'第 '+(list[0]+1)+' 枚'
  el('cellHint').textContent=multi?'改样式即批量生效；文字需点批量填入':'修改文字与样式即时生效'
  el('cellText').value=multi?(list.length===1?first.text:''):first.text
  el('cellSize').value=first.size
  el('cellSpacing').value=first.spacing
  el('cellAlign').value=first.align
  el('cellDensity').value=first.density
  el('cellWeight').value=first.bold?'bold':'normal'
  el('cellBorder').value=first.border
  el('cellLayout').value=first.vertical?'vertical':'horizontal'
  el('cellRotate').value=first.rotate
}
function syncBorderBar(){
  const styles=new Set(cells.map(c=>c.border))
  const style=styles.size===1?[...styles][0]:''
  el('borderStyleName').textContent=printBorder?(style?BORDER_STYLES[style]:'多种风格'):'已关闭'
  el('printBorder').checked=printBorder
  el('borderStyleBtn').disabled=!printBorder
  for(const r of el('borderMenu').querySelectorAll('input[name=borderStyle]')){
    r.checked=r.value===style
    if(r.parentElement)r.parentElement.dataset.checked=String(r.checked)
  }
}
function pickCell(i){
  if(multi){
    if(sel.has(i))sel.delete(i)
    else sel.add(i)
  }else sel=new Set([i])
  syncPanel()
  updateCellDOM()
}
function applyStyleFromForm(c){
  if(el('cellSize').value&&el('cellSize').checkValidity())c.size=Math.min(100,Math.max(MIN_FONT,Math.round(Number(el('cellSize').value))))
  if(el('cellSpacing').value&&el('cellSpacing').checkValidity())c.spacing=Math.min(16,Math.max(0,Math.round(Number(el('cellSpacing').value))))
  c.align=el('cellAlign').value
  c.density=Number(el('cellDensity').value)
  c.bold=el('cellWeight').value==='bold'
  c.border=el('cellBorder').value
  c.vertical=el('cellLayout').value==='vertical'
  c.rotate=Number(el('cellRotate').value)
}
function fillTexts(list,clearRest){
  if(clearRest)for(const c of cells)c.text=''
  list.forEach((t,i)=>{if(cells[i])cells[i].text=t})
  updateCellDOM()
  syncPanel()
  render()
}
function kitLabels(){
  return [[4,6,8,10],[3,4,5,6,8,10,12],[6,8,10,12,14,16,18,20,22],[8]]
    .flatMap((row,i)=>row.map(n=>'M'+(i+2)+'×'+n))
    .concat(['M2螺母','M3螺母','M4螺母'])
}
function setupGrid(){
  cells=Array.from({length:gridCols*gridRows},cellDefaults)
  cells[0].text='M3×6'
  cells[1].text='M3×8'
  buildGridDOM()
  syncPanel()
  syncBorderBar()
  el('printBorder').onchange=()=>{
    printBorder=el('printBorder').checked
    if(printBorder&&borderStyle==='none'){
      borderStyle='dash'
      for(const c of cells)c.border='dash'
      el('cellBorder').value='dash'
    }
    el('borderMenu').hidden=true
    el('borderStyleBtn').setAttribute('aria-expanded','false')
    syncBorderBar()
    render()
  }
  el('borderStyleBtn').onclick=()=>{
    if(!printBorder)return
    const open=el('borderMenu').hidden
    el('borderMenu').hidden=!open
    el('borderStyleBtn').setAttribute('aria-expanded',String(open))
  }
  for(const r of el('borderMenu').querySelectorAll('input[name=borderStyle]')){
    r.addEventListener('change',()=>{
      borderStyle=r.value
      printBorder=borderStyle!=='none'
      for(const c of cells)c.border=borderStyle
      el('cellBorder').value=borderStyle
      el('borderMenu').hidden=true
      el('borderStyleBtn').setAttribute('aria-expanded','false')
      syncBorderBar()
      render()
    })
  }
  const resize=()=>{
    const c=Math.round(Number(el('gridCols').value)),r=Math.round(Number(el('gridRows').value))
    if(!Number.isInteger(c)||c<1||c>8||!Number.isInteger(r)||r<1){
      el('gridCols').value=gridCols;el('gridRows').value=gridRows
      el('cellHint').textContent=el('status').textContent='每行 1–8 枚，行数至少 1'
      return
    }
    if(c*r>1000){
      el('gridCols').value=gridCols;el('gridRows').value=gridRows
      el('cellHint').textContent=el('status').textContent='单批最多 1000 格，请减少行数'
      return
    }
    const oldCols=gridCols,next=[]
    for(let y=0;y<r;y++)for(let x=0;x<c;x++){
      const idx=y*oldCols+x
      if(cells[idx])next.push({...cells[idx]})
      else{const fresh=cellDefaults();fresh.border=borderStyle;next.push(fresh)}
    }
    gridCols=c;gridRows=r;cells=next
    sel=new Set([...sel].filter(i=>i<cells.length))
    if(!sel.size)sel.add(0)
    buildGridDOM()
    syncPanel()
    render()
  }
  el('gridCols').onchange=resize
  el('gridRows').onchange=resize
  for(const btn of el('gridSetup').querySelectorAll('[data-step]')){
    btn.onclick=()=>{
      const [key,delta]=btn.dataset.step.split(':')
      const inp=el(key==='cols'?'gridCols':'gridRows')
      const max=key==='cols'?8:Math.max(1,Math.floor(1000/gridCols))
      const next=(Math.round(Number(inp.value))||(key==='cols'?gridCols:gridRows))+Number(delta)
      inp.value=String(Math.min(max,Math.max(1,next)))
      resize()
    }
  }
  el('gridMulti').onclick=()=>{
    multi=!multi
    if(!multi&&sel.size>1)sel=new Set([Math.min(...sel)])
    if(multi&&!sel.size)sel.add(0)
    syncPanel()
    updateCellDOM()
  }
  el('gridAll').onclick=()=>{multi=true;sel=new Set(cells.map((_,i)=>i));syncPanel();updateCellDOM()}
  el('gridNone').onclick=()=>{sel.clear();syncPanel();updateCellDOM()}
  el('gridSample').onclick=()=>fillTexts(['M3×6','M3×8'],true)
  el('gridKit').onclick=()=>{
    const list=kitLabels()
    fillTexts(list,true)
    el('status').textContent='螺丝套装共 '+list.length+' 枚，已填入前 '+Math.min(cells.length,list.length)+' 枚；行数调到 12 可全部显示'
  }
  el('gridClear').onclick=()=>fillTexts([],true)
  el('cellText').oninput=()=>{
    if(!multi&&sel.size===1){
      cells[[...sel][0]].text=el('cellText').value
      updateCellDOM()
      render()
    }
  }
  el('cellFill').onclick=()=>{
    const text=el('cellText').value
    for(const i of sel)cells[i].text=text
    updateCellDOM()
    render()
  }
  for(const id of styleInputs){
    const handler=()=>{
      for(const i of sel)if(cells[i])applyStyleFromForm(cells[i])
      syncBorderBar()
      updateCellDOM()
      render()
    }
    el(id).addEventListener('input',handler)
    el(id).addEventListener('change',handler)
  }
}
function roundRectPath(c,x,y,w,h,r){
  r=Math.min(r,w/2,h/2)
  c.beginPath()
  c.moveTo(x+r,y)
  c.arcTo(x+w,y,x+w,y+h,r)
  c.arcTo(x+w,y+h,x,y+h,r)
  c.arcTo(x,y+h,x,y,r)
  c.arcTo(x,y,x+w,y,r)
  c.closePath()
}
function drawBorder(c,cell,x,y,w,h){
  if(!printBorder||cell.border==='none')return
  const style=cell.border
  c.strokeStyle='black';c.fillStyle='black';c.lineJoin='round'
  if(style==='dash'){
    for(let j=0;j<h;j+=10)c.fillRect(x-1,y+j,3,4)
    for(let j=0;j<w;j+=10)c.fillRect(x+j,y-1,4,3)
    return
  }
  if(style==='corner'){
    c.lineWidth=2
    const k=Math.min(12,Math.floor(Math.min(w,h)*.25))
    for(const [cx,cy,dx,dy] of [[x+3,y+3,1,1],[x+w-3,y+3,-1,1],[x+3,y+h-3,1,-1],[x+w-3,y+h-3,-1,-1]]){
      c.beginPath();c.moveTo(cx+dx*k,cy);c.lineTo(cx,cy);c.lineTo(cx,cy+dy*k);c.stroke()
    }
    return
  }
  c.lineWidth=style==='bold'?3:1
  if(style==='round'){roundRectPath(c,x+2,y+2,w-4,h-4,8);c.stroke();return}
  c.strokeRect(x+2,y+2,w-4,h-4)
  if(style==='double'){
    c.lineWidth=1
    c.strokeRect(x+6,y+6,w-12,h-12)
  }else if(style==='dotted'){
    c.save();c.setLineDash([2,3]);c.lineWidth=2
    c.strokeRect(x+2,y+2,w-4,h-4)
    c.restore()
  }
}
function drawCellText(c,cell,x,y,w,h){
  const text=cell.text.replace(/\s+/g,' ').trim()
  const glyphs=segmenter?Array.from(segmenter.segment(text),part=>part.segment):Array.from(text)
  if(!glyphs.length)return false
  const pad=Math.max(3,Math.min(6,Math.floor(w*.08)))
  const boxW=w-pad*2,boxH=h-pad*2
  const rot=((cell.rotate%360)+360)%360
  const swapped=rot===90||rot===270
  const limitW=swapped?boxH:boxW,limitH=swapped?boxW:boxH
  const calc=px=>{
    c.font=(cell.bold?'bold ':'')+px+'px Arial,sans-serif'
    const widths=glyphs.map(g=>c.measureText(g).width)
    const gap=Math.min(cell.spacing*(px/cell.size),Math.min(limitW,limitH)*.4/Math.max(1,glyphs.length-1))
    const m=c.measureText(text)
    const ascent=Number.isFinite(m.actualBoundingBoxAscent)?m.actualBoundingBoxAscent:px*.72
    const descent=Number.isFinite(m.actualBoundingBoxDescent)?m.actualBoundingBoxDescent:px*.16
    const main=widths.reduce((sum,v)=>sum+v,0)+gap*(glyphs.length-1)
    const cross=cell.vertical?Math.max(...widths):ascent+descent
    return {widths,gap,main,cross,ascent,descent,
      needW:cell.vertical?cross:main,needH:cell.vertical?main:cross}
  }
  let fontSize=cell.size,m=calc(fontSize),scale=1
  if(m.needW>limitW||m.needH>limitH){
    fontSize=Math.max(MIN_FONT,Math.floor(fontSize*Math.min(limitW/m.needW,limitH/m.needH)))
    m=calc(fontSize)
    scale=Math.min(1,limitW/m.needW,limitH/m.needH)
  }
  const offset=(m.ascent-m.descent)/2
  const start=cell.align==='left'?-limitW/2:cell.align==='right'?limitW/2-m.main:-m.main/2
  c.save()
  c.translate(x+w/2,y+h/2)
  c.rotate(rot*Math.PI/180)
  c.scale(scale,scale)
  c.fillStyle='black';c.textAlign='center';c.textBaseline='alphabetic'
  c.font=(cell.bold?'bold ':'')+fontSize+'px Arial,sans-serif'
  if(cell.vertical){
    let yy=-m.main/2
    glyphs.forEach((glyph,j)=>{
      c.fillText(glyph,0,yy+m.widths[j]/2+offset)
      yy+=m.widths[j]+m.gap
    })
  }else{
    let xx=start
    glyphs.forEach((glyph,j)=>{
      c.fillText(glyph,xx+m.widths[j]/2,offset)
      xx+=m.widths[j]+m.gap
    })
  }
  c.restore()
  return fontSize<cell.size||scale<1
}
function renderGrid(){
  armed=false
  packet=null
  if(!busy)go.textContent='连接并打印'
  const cols=gridCols,rows=gridRows
  const top=Number(el('top').value),bottom=Number(el('bottom').value)
  if(!el('top').value||!el('bottom').value||!el('top').checkValidity()||!el('bottom').checkValidity()){
    paper.height=0
    el('summary').textContent='请检查上下留白'
    go.disabled=true
    return
  }
  const edges=Array.from({length:cols+1},(_,k)=>Math.round(k*48/cols))
  const colBytes=edges.slice(1).map((v,k)=>v-edges[k])
  const active=activeGridRows(cells,cols,rows,printBorder)
  activeRows=active.length
  if(!activeRows){
    paper.height=0
    el('summary').textContent='没有可打印内容，请填写标签，或选择会印出空白格的边框'
    go.disabled=true
    return
  }
  const totalH=top*8+active.reduce((a,b)=>a+b.height,0)+bottom*8
  if(totalH<8||totalH>MAX_LINES){
    paper.height=0
    el('summary').textContent='超出单批打印长度上限（'+MAX_LINES+' 点），请减少行数或字号'
    go.disabled=true
    return
  }
  paper.height=totalH
  ctx.fillStyle='white';ctx.fillRect(0,0,384,totalH)
  const pageBits=new Uint8Array(totalH*48)
  let shrunk=0,y0=top*8
  for(const {row:r,height:rowH} of active){
    for(let c=0;c<cols;c++){
      const cell=cells[r*cols+c]
      const startByte=edges[c],byteW=colBytes[c]
      if(!cell.text.trim()&&(!printBorder||cell.border==='dash'||cell.border==='none'))continue
      const startX=startByte*8,cellW=byteW*8
      off.width=384;off.height=rowH
      octx.fillStyle='white';octx.fillRect(0,0,384,rowH)
      octx.save()
      octx.beginPath();octx.rect(startX,0,cellW,rowH);octx.clip()
      drawBorder(octx,cell,startX,0,cellW,rowH)
      if(cell.text.trim()&&drawCellText(octx,cell,startX,0,cellW,rowH))shrunk++
      octx.restore()
      const img=octx.getImageData(0,0,384,rowH)
      const cb=raster(img.data,cell.density)
      for(let y=0;y<rowH;y++){
        const s=y*48+startByte,d=(y+y0)*48+startByte
        for(let b=0;b<byteW;b++)pageBits[d+b]|=cb[s+b]
      }
    }
    y0+=rowH
  }
  const image=ctx.createImageData(384,totalH)
  image.data.fill(255)
  previewBits(image,pageBits,shrunk?shrunk+' 格自动缩小':'')
}
function render(){
  armed=false
  packet=null
  if(!busy)go.textContent='连接并打印'
  if(mode==='grid'){renderGrid();return}
  renderFile()
}
function previewBits(image,bits,extra){
  for(let i=0;i<bits.length*8;i++){
    const color=bits[i>>3]&(128>>(i%8))?0:255
    image.data.fill(color,i*4,i*4+3)
  }
  ctx.putImageData(image,0,0)
  packet=packetize(bits)
  const label=mode==='grid'
    ?gridCols+' 列 × '+activeRows+' 行'+(activeRows<gridRows?'（忽略 '+(gridRows-activeRows)+' 空白行）':'')
    :'当前第 '+pageNo+' 页'
  el('summary').textContent=label+' · 预计走纸 '+Number((paper.height/8).toFixed(1))+' mm'+(extra?' · '+extra:'')
  go.disabled=busy
}
function report(msg,done){
  el(testing?'diagnostic':'status').textContent=msg
  if(done){
    const passed=testing&&msg.startsWith('测试通过')
    testing=false
    busy=false
    document.querySelectorAll('input,select,textarea,button').forEach(e=>e.disabled=false)
    setLinkState(passed?'connected':'off')
    render()
  }
}
go.onclick=()=>{
  if(!packet||busy)return
  if(!armed){armed=true;go.textContent='确认打印 · '+el('summary').textContent;report('请关闭纸仓，并确保附近只有一台开启的蓝牙打印机。');return}
  busy=true
  document.querySelectorAll('input,select,textarea,button').forEach(e=>e.disabled=true)
  setLinkState('connecting')
  report('连接中，请保持应用在前台…')
  let data=''
  for(const b of packet)data+=String.fromCharCode(b)
  try{
    if(window.Android)window.Android.send(btoa(data))
    else window.webkit.messageHandlers.printJob.postMessage(btoa(data))
  }catch(e){report('当前环境仅支持预览',true)}
}
setupFiles()
setupGrid()
changeMode('grid')
setLinkState('off')
document.addEventListener('input',e=>{
  if(e.target===el('picker')||e.target===el('page'))return
  if(mode==='grid'&&el('grid').contains(e.target))return
  render()
})

el('probe').onclick=()=>{
  if(busy)return
  testing=busy=true
  armed=false
  setLinkState('connecting')
  document.querySelectorAll('input,select,textarea,button').forEach(e=>e.disabled=true)
  report('正在检测蓝牙打印机，不会走纸…')
  try{
    if(window.Android)window.Android.send('probe')
    else window.webkit.messageHandlers.printJob.postMessage('probe')
  }catch(e){report('请在手机应用中测试蓝牙连接',true)}
}

const quitButton=el('quit')
const iosQuit=window.webkit?.messageHandlers?.quit
if(typeof window.Android?.quit==='function'||iosQuit){
  quitButton.hidden=false
  quitButton.onclick=()=>{
    if(busy)return
    if(iosQuit)iosQuit.postMessage('quit')
    else window.Android.quit()
  }
}
