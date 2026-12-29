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
if(typeof module!=='undefined')module.exports={packetize,raster}
