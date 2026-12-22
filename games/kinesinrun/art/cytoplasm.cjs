// Rebuild from this directory with node cytoplasm.cjs | magick ppm:- -quality 93 ../cytoplasm.jpg
// Procedural equirectangular painting. Every elliptical patch is projected
// onto the viewing sphere in its own tangent plane, including across the seam.
const {sin,cos,sqrt,exp,PI,ceil,floor,abs,min,max}=Math
const W=3072,H=W/2,K=H/PI,pixels=Buffer.alloc(W*H*3)
let seed=71827
function rand(){seed=(Math.imul(1664525,seed)+1013904223)>>>0;return seed/4294967296}
const lon=Array.from({length:W},(_,i)=>(i+.5)/K-PI)
const lat=Array.from({length:H},(_,i)=>PI/2-(i+.5)/K)
const X=lon.map(cos),Y=lon.map(sin),Z=lat.map(sin),R=lat.map(cos)
for(let j=0;j<H;j++)for(let i=0;i<W;i++){
  let x=X[i]*R[j],y=Y[i]*R[j],z=Z[j]
  let t=sin(5*x+4*z+2*cos(5*y))+cos(9*y-3*z+3*sin(4*x))+.5*sin(16*x+9*y+6*z)
  let p=(i+j*W)*3
  pixels[p]=8+2*t+4*z;pixels[p+1]=19+4*t-6*z;pixels[p+2]=41+6*t+4*z
}
function patch(l,b,w,h,angle,col,opacity,kind){
  let rad=max(w,h),left=K*(PI+l),top=K*(PI/2-b)
  let reach=min(W/2,K*rad/max(.001,cos(min(PI/2,abs(b)+rad))))
  let c=cos(angle),s=sin(angle),u=sin(l),v=cos(l),a=sin(b),f=cos(b)
  for(let j=max(0,floor(top-K*rad));j<min(H,ceil(top+K*rad));j++){
    for(let q=floor(left-reach);q<left+reach;q++){
      let i=(q+W*2)%W,d=R[j]*(X[i]*v+Y[i]*u)
      if(d*f+Z[j]*a<=0)continue
      let A=R[j]*(Y[i]*v-X[i]*u),B=Z[j]*f-d*a
      let x=(A*c+B*s)/w,y=(B*c-A*s)/h
      if(kind==='mito')y-=.20*sin(4*x)
      let r=x*x+y*y
      if(r>1)continue
      let depth=sqrt(1-r),light=.32+.6*depth+.24*y-.14*x+.48*exp(-27*depth*depth)
      let alpha=opacity*min(1,depth*6)
      if(kind==='haze'){alpha*=exp(-5*r);light=1}
      if(kind==='vesicle'){
        light=.23+.95*exp(-6*depth*depth)+1.35*exp(-20*((x+.35)**2+(y-.65)**2))
      }
      if(kind==='mito'){
        let ridge=sin(33*x+1.9*sin(4*y+4*x))
        if(r<.76)light*=.4+.73*exp(-6*ridge*ridge)
        else light*=1.1
      }
      let p=(i+j*W)*3
      for(let k=0;k<3;k++)pixels[p+k]=min(255,pixels[p+k]*(1-alpha)+alpha*light*col[k])
    }
  }
}
const blue=[44,142,175],violet=[124,87,178],coral=[211,97,76],mint=[45,168,148]
for(let i=0;i<3400;i++){
  let r=.003+.083*rand()**4
  patch(6.28*rand()-PI,Math.asin(rand()*2-1),r,r,0,i%2?blue:violet,.12+rand()*.29,'haze')
}
// Stacked membranes edged with ribosome-sized nodules.
for(let i=0;i<11;i++){
  let l=-3+i*.59,b=(i%2?1:-1)*(.26+rand()*.83),tilt=rand()-.5
  for(let j=0;j<5;j++)for(let n=0;n<=85;n++){
    let t=n/85-.5,phi=b+t*tilt+.046*sin(t*8+i)+j*.039
    patch(l+t*.55,.99*phi,.022,.016,tilt,violet,.5,'bead')
    if(n%4===0)patch(l+t*.55,phi+.017,.009,.009,0,blue,.73,'bead')
  }
}
for(let i=0;i<16;i++){
  let l=-3+i*.4,b=(i%2?1:-1)*(.18+.8*rand())
  patch(l,b,.22,.084,rand()*2.8,coral,.59,'mito')
}
for(let n=0;n<12;n++){
  let t=n*1.3,base=rand()*2.1-1.05
  for(let j=0;j<450;j++){
    let l=-PI+2*PI*j/450,b=base+.28*sin(2*l+t)+.1*sin(5*l+3*t)
    for(let side of [-1,1]){
      let z=side*sin(j*.34)
      patch(l,b+side*.012*cos(j*.34),.009,.009,0,n%2?blue:mint,.32+.14*z,'bead')
    }
  }
}
for(let i=0;i<1900;i++){
  let l=rand()*2*PI-PI,b=Math.asin(rand()*2-1),r=.002+.055*rand()**7
  patch(l,b,r,r,0,[blue,coral,violet,mint][i%4],.25+.36*rand(),r>.012?'vesicle':'bead')
}
process.stdout.write('P6\n'+W+' '+H+'\n255\n')
process.stdout.write(pixels)
