const test=require('node:test')
const assert=require('node:assert/strict')
const fs=require('node:fs')
const vm=require('node:vm')
const {packetize,raster}=require('../web/print')
const fflate=require('../web/vendor/fflate')
const env={fflate,TextDecoder,ctx:{measureText:s=>({width:26})}}
vm.createContext(env)
vm.runInContext(fs.readFileSync(require.resolve('../web/files.js'),'utf8'),env)
test('white stays white and black stays black for every density and mode',()=>{
  for(const level of [-1,0,1])for(const dots of [true,false]){
    const pixels=new Uint8ClampedArray(4*384*2).fill(255)
    pixels.fill(0,0,384*4)
    env.mono(pixels,dots,level)
    const bits=raster(pixels,0)
    assert(bits.slice(0,48).every(b=>b===255))
    assert(bits.slice(48).every(b=>b===0))
  }
})
test('photo mode dithers middle gray and density changes coverage',()=>{
  const counts=[-1,0,1].map(d=>{
    const pixels=new Uint8ClampedArray(384*4*4).fill(128)
    env.mono(pixels,true,d)
    return pixels.filter(v=>v===0).length
  })
  assert(counts[0]>0 && counts[0]<counts[1] && counts[1]<counts[2] && counts[2]<384*4)
})
test('Word wraps long text and paginates after twenty lines',()=>{
  vm.runInContext("bodyText='字'.repeat(14*20+1);wrapWord(26)",env)
  assert.equal(vm.runInContext('total',env),2)
  assert.equal(vm.runInContext('lines[20]',env),'字')
})
test('missing and invalid Word content is rejected',()=>{
  assert.throws(()=>env.wordText(fflate.zipSync({'other.xml':new Uint8Array(1)})),/DOCX/)
  assert.throws(()=>env.wordText(new Uint8Array(20)),/DOCX/)
})
test('longest photo plus maximum margins fits native payload limits',()=>{
  const data=packetize(new Uint8Array(48*(3600+320)))
  assert(Buffer.from(data).toString('base64').length<270000)
})
test('custom text preserves manual line breaks and starts on the first page',()=>{
  vm.runInContext("bodyText='口袋打印\\n\\nM3×6';pageNo=2;wrapWord(26)",env)
  assert.equal(vm.runInContext('lines.join("|")',env),'口袋打印||M3×6')
  assert.equal(vm.runInContext('pageNo',env),1)
})
