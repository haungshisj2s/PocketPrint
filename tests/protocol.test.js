const test=require('node:test')
const assert=require('node:assert/strict')
const {packetize,raster,activeGridRows}=require('../web/print.js')
test('384 dots, MSB first, black = 1',()=>{
 const pixels=new Uint8Array(384*4).fill(255)
 for(const n of [0,1,7,8,383]) pixels[n*4]=0
 const bits=raster(pixels,0)
 assert.deepEqual([...bits.slice(0,2)],[193,128])
 assert.equal(bits[47],1)
})
test('reproduce 88 rows plus 10 mm feed',()=>{
 const p=packetize(new Uint8Array(48*168))
 assert.deepEqual([...p.slice(0,8)],[29,118,48,0,48,0,168,0])
 assert.equal(p.length,8072)
})
test('split without duplicate paper feed',()=>{
 const raw=new Uint8Array(48*481).fill(85)
 const p=packetize(raw)
 assert.equal(p.length,raw.length+24)
 assert.equal(p[2*(240*48+8)+6],1)
 assert.equal(p.at(-1),85)
 assert.throws(()=>packetize(new Uint8Array(47)))
})
test('software density erodes and expands strokes',()=>{
 const rgba=new Uint8Array(384*5*4).fill(255)
 for(let y=1;y<=3;y++)for(let x=9;x<=11;x++)rgba[(384*y+x)*4]=0
 const count=d=>Array.from(raster(rgba,d)).reduce((a,b)=>a+b.toString(2).split('1').length-1,0)
 assert.deepEqual([-1,0,1].map(count),[1,9,25])
})
const makeCells=(n,override={})=>
 Array.from({length:n},()=>({text:'',size:64,spacing:4,align:'center',density:0,bold:true,border:'dash',vertical:false,rotate:0,...override}))
test('grid skips rows without label text under cut dashes',()=>{
 const cells=makeCells(22);cells[0].text='M3×6';cells[1].text='M3×8'
 assert.deepEqual(activeGridRows(cells,2,11,true),[{row:0,height:88}])
})
test('grid with no content has no printable rows',()=>{
 assert.deepEqual(activeGridRows(makeCells(22),2,11,true),[])
})
test('borders that draw blank cells keep those rows',()=>{
 const cells=makeCells(6,{border:'thin'})
 assert.equal(activeGridRows(cells,2,3,true).length,3)
 assert.deepEqual(activeGridRows(cells,2,3,false),[])
})
test('vertical text grows its row height',()=>{
 const cells=makeCells(2);cells[0].text='ABC';cells[0].vertical=true
 assert.ok(activeGridRows(cells,2,1,true)[0].height>88)
})
