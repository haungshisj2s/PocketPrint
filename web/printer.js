const binding={id:'',name:'',live:false}
const card=document.querySelector('.device')
let confirmForget=false
function bridge(value){
  if(window.Android?.send)window.Android.send(value)
  else if(window.webkit?.messageHandlers?.printJob)window.webkit.messageHandlers.printJob.postMessage(value)
  else if(value!=='ble:state')printerEvent(['done','请在手机应用内连接打印机'])
}
function paintPrinter(){
  const {id,name,live}=binding
  card.querySelector('strong').textContent=name||'添加打印机'
  card.querySelector('small').textContent=live?'已连接 · 查看详情 ›':id?'未连接 · 点击重连 ›':'点击扫描附近设备 ›'
  setLinkState(live?'connected':'off')
  el('bound').hidden=el('forget').hidden=!id
  el('disconnect').hidden=!live
  el('connectNow').textContent=testing?'取消连接':live?'测试连接':id?'连接打印机':'扫描附近设备'
  el('connectNow').disabled=false
  el('forget').textContent='解除绑定'
  confirmForget=false
}
function printerEvent([type,...args]){
  if(type==='state'){
    const [id,model,alias,time,idle,live]=args
    Object.assign(binding,{id,name:alias||model,live:live==='1'})
    el('alias').value=alias
    el('model').textContent=model
    el('peer').textContent=id
    el('idKind').textContent=id.includes(':')?'蓝牙地址':'设备标识'
    el('lastSeen').textContent=time?new Date(Number(time)*1000).toLocaleString():'—'
    el('idle').value=idle
    if(!busy)paintPrinter()
  }else if(type==='found'&&testing&&!binding.id){
    const [id,name]=args
    const b=document.createElement('button'),note=document.createElement('small')
    b.textContent=name
    note.textContent=id.slice(-8)+' ›'
    b.append(note)
    b.onclick=()=>{
      el('nearby').replaceChildren()
      el('connection').textContent='正在验证打印接口…'
      bridge('ble:pick:'+id)
    }
    el('nearby').append(b)
  }else if(type==='stage'){
    report(args[0])
    if(!testing&&args[0].includes('发送'))setLinkState('printing')
  }else if(type==='done'){
    el('nearby').replaceChildren()
    el('connection').textContent=args[0]
    if(busy)report(args[0],true)
    else paintPrinter()
  }
}
function openManager(start){
  if(busy)return
  armed=false
  go.textContent='连接并打印'
  el('manager').hidden=false
  el('connection').textContent=binding.live?'已连接 · 打印接口可用':binding.id?'已绑定 · 当前未连接':'请打开打印机，扫描后选择要绑定的设备'
  paintPrinter()
  if(start&&!binding.live)el('connectNow').click()
}
function closeManager(){
  if(testing)bridge('ble:cancel')
  el('manager').hidden=true
}
el('probe').onclick=()=>openManager(false)
card.onclick=()=>openManager(true)
card.onkeydown=e=>{if(['Enter',' '].includes(e.key)){e.preventDefault();card.click()}}
el('closeManager').onclick=closeManager
el('connectNow').onclick=()=>{
  if(testing){bridge('ble:cancel');return}
  if(busy)return
  busy=testing=true
  el('nearby').replaceChildren()
  document.querySelectorAll('input,select,textarea,button').forEach(e=>e.disabled=true)
  el('closeManager').disabled=false
  paintPrinter()
  setLinkState('connecting')
  report('正在检测蓝牙，不会走纸…')
  bridge('probe')
}
el('disconnect').onclick=()=>bridge('ble:disconnect')
el('alias').onchange=()=>bridge('ble:alias:'+el('alias').value.trim())
el('idle').onchange=()=>bridge('ble:idle:'+el('idle').value)
el('forget').onclick=()=>{
  if(confirmForget){bridge('ble:forget');return}
  confirmForget=true
  el('forget').textContent='再次点击解除本机绑定'
}
bridge('ble:state')
