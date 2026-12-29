function packetize(bits) {
  if (!bits.length || bits.length % 48 || bits.length > 4096*48) throw Error('标签过长')
  const out=[]
  for(let i=0;i<bits.length;i+=240*48){
    const block=bits.slice(i,i+240*48)
    out.push(29,118,48,0,48,0,block.length/48,0,...block)
  }
  return Uint8Array.from(out)
}
function raster(rgba,density){
  const bits=new Uint8Array(rgba.length/32)
  for(let i=0;i<rgba.length/4;i++){
    let black=rgba[i*4]<145
    if(density){
      for(let y=-1;y<=1;y++)for(let x=-1;x<=1;x++){
        const neighbor=rgba[(i+384*y+x)*4]<145
        black=density>0 ? black||neighbor : black&&neighbor
      }
    }
    if(black)bits[i>>3]|=128>>(i%8)
  }
  return bits
}
function activeGridRows(cells,cols,rows,printBorder){
  const out=[]
  for(let r=0;r<rows;r++){
    let need=48,ink=false
    for(let c=0;c<cols;c++){
      const cell=cells[r*cols+c]
      if(!cell)continue
      const text=cell.text.trim()
      if(text||(printBorder&&cell.border!=='dash'&&cell.border!=='none'))ink=true
      let h=cell.size+24
      if(text&&(cell.vertical||cell.rotate%180))h=Math.min(600,Math.ceil(cell.size*Array.from(text).length*.95+24))
      if(h>need)need=h
    }
    if(ink)out.push({row:r,height:Math.ceil(need/8)*8})
  }
  return out
}
if(typeof module!=='undefined')module.exports={packetize,raster,activeGridRows}
