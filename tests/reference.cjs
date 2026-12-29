// Regenerate native test vectors from the frozen browser implementation.
const fs = require('node:fs'), vm = require('node:vm')
const {packetize,raster}=require('../web/print')
const zip=require('../web/vendor/fflate')
const env={}
vm.createContext(env)
vm.runInContext(fs.readFileSync(require.resolve('../web/files.js'),'utf8'),env)
const write=(name,data)=>fs.writeFileSync(__dirname+'/fixtures/'+name,data)
for(const level of [-1,0,1]) for(const mode of ['text','ink','dots']){
  const pixels=Uint8Array.from({length:384*7*4},(_,i)=>(i*37+(i>>4)*19)%256)
  if(mode!=='text')env.mono(pixels,mode==='dots',level)
  write(mode+level+'.bin',packetize(raster(pixels,mode==='text'?level:0)))
}
function docx(name,body){
  write(name+'.docx',zip.zipSync({'word/document.xml':zip.strToU8(body)}))
}
docx('sample','<w:document xmlns:w="urn:test"><w:body><w:p><w:t>口袋打印</w:t><w:tab/><w:t>A&amp;B</w:t></w:p><w:tbl><w:tc><w:p><w:t>M3×6</w:t></w:p></w:tc></w:tbl></w:body></w:document>')
docx('invalid','<!DOCTYPE test><body><t>invalid</t></body>')
