// Everything is drawn in "stage" px: a 1920×1080 space, y down, fitted to the window.
const HEAD = `#version 300 es
precision highp float;
uniform vec2 uRes; uniform float uScale, uTime, uBusy; uniform vec2 uC; uniform float uR;`;
const toClip = `vec4 clip(vec2 p){ vec2 q=(p-vec2(960.,540.))*uScale/(uRes*.5); return vec4(q.x,-q.y,0.,1.); }`;
const noise = `float h(vec2 p){ vec3 q=fract(vec3(p.xyx)*.1031); q+=dot(q,q.yzx+33.33); return fract((q.x+q.y)*q.z); }
float n(vec2 p){ vec2 i=floor(p),f=fract(p); f=f*f*(3.-2.*f); return mix(mix(h(i),h(i+vec2(1,0)),f.x),mix(h(i+vec2(0,1)),h(i+vec2(1,1)),f.x),f.y); }`;

export const QUAD_VS = `${HEAD} ${toClip}
uniform vec2 uHalf; out vec2 vP;
void main(){ vec2 c=vec2(gl_VertexID&1,gl_VertexID>>1)*2.-1.; vP=c*uHalf; gl_Position=clip(uC+vP); }`;
export const FULL_VS = `${HEAD} out vec2 vP;
void main(){ vec2 c=vec2(gl_VertexID&1,gl_VertexID>>1)*2.-1.; vP=c; gl_Position=vec4(c,0.,1.); }`;

// the room behind: the current memory, far out of focus
export const BACK_FS = `${HEAD} ${noise}
in vec2 vP; out vec4 o; uniform sampler2D uA,uB; uniform float uMix; uniform vec2 uMouse;
vec3 soft(sampler2D t, vec2 u){ vec3 s=vec3(0); for(int y=-1;y<=1;y++)for(int x=-1;x<=1;x++) s+=texture(t,u+vec2(x,y)*vec2(.016,.028)).rgb; return s/9.; }
vec3 both(vec2 u){ return mix(soft(uA,u),soft(uB,u),uMix); }
void main(){
  vec2 u=vec2(vP.x,-vP.y)*.5+.5; u=(u-.5)*(.86-.05*uBusy)+.5+uMouse*.012+vec2(sin(uTime*.11),cos(uTime*.09))*.012;
  float d=.004+.016*uBusy; vec3 m=both(u+vec2(d,0)),g=both(u-vec2(d,0)); vec3 c=vec3(m.r,g.g,m.b);
  c=mix(vec3(dot(c,vec3(.3,.59,.11))),c,.7)*.5*(1.-.35*uBusy)+vec3(.006,.010,.012);
  c*=mix(.16,1.,smoothstep(-.75,.35,vP.x)); c*=1.-.8*smoothstep(.5,1.35,length(vP*vec2(.95,.85)-vec2(.12,0)));
  c+=(h(gl_FragCoord.xy+floor(fract(uTime)*24.)*37.)-.5)*.035; o=vec4(max(c,0.),1.);
}`;

// the memory threads of the iris: thin arcs that drift in and out of circle
export const THREAD_VS = `${HEAD} ${toClip}
layout(location=0) in vec4 a; layout(location=1) in vec2 b; uniform float uSpin,uShift; out float vA;
void main(){
  float s=float(gl_VertexID>>1)/15., side=float(gl_VertexID&1)*2.-1., k=a.z;
  float dir=mod(k,2.)<.5?1.:-1.; float len=a.y*(1.+3.2*uBusy*fract(a.x*7.3));
  float t=a.x+uTime*.012*dir*(1.+.25*k)+uSpin*dir*(.5+.11*k)+(s-.5)*len;
  float ph=k*.55, r=uR*(.705+k*.0182)+(5.+2.2*sin(k*1.3))*sin(t+ph+uTime*.13)+3.*sin(2.*t-ph*1.7);
  r+=uBusy*(10.*sin(3.*t+uTime*3.+k));
  vec2 d=vec2(cos(t),sin(t)); float w=max(a.w,1.1/uScale)*.5; vA=b.x*(.85+.35*uBusy)*smoothstep(0.,.12,s)*smoothstep(1.,.88,s);
  gl_Position=clip(uC+d*(r+side*w)+vec2(uShift,0)); }`;
export const THREAD_FS = `${HEAD} in float vA; out vec4 o; uniform vec3 uCol; void main(){ o=vec4(uCol*vA,0.); }`;

// rims, the six-part track and the arc that counts down to the next memory
export const RING_FS = `${HEAD}
in vec2 vP; out vec4 o; uniform float uProg,uSpark; uniform vec3 uGlow;
float line(float d,float w){ float p=.75/uScale; return 1.-smoothstep(w-p,w+p,abs(d)); }
vec2 rings(vec2 p){ // x: light, y: glow
  float r=length(p), a=atan(p.x,-p.y); a=a<0.?a+6.28318:a; // 0 at the top, clockwise
  float v=line(r-uR,1.2)*.62+line(r-uR*.668,.9)*.5;
  float seg=abs(fract(a/1.0472+.5)-.5)*1.0472*uR*.64, tr=line(r-uR*.64,3.6)*smoothstep(1.5,3.,seg); v+=tr*.26;
  float on=step(a,uProg*6.28318); v+=line(r-uR*.64,4.4)*on;
  float g=exp(-abs(r-uR*.64)*.11)*on*.5; 
  vec2 q=p-vec2(cos(uSpark),sin(uSpark))*uR*.862; q=mat2(cos(uSpark),-sin(uSpark),sin(uSpark),cos(uSpark))*q;
  v+=step(abs(q.x),4.5)*step(abs(q.y),8.); g+=exp(-length(q)*.11)*.8; return vec2(v,g); }
void main(){ float d=.9+4.*uBusy; vec2 m=rings(vP-vec2(d,0)),g=rings(vP+vec2(d,0));
  vec3 c=vec3(m.x,g.x,m.x)+mix(vec3(1),uGlow,.6)*(m.y+g.y)*.5; o=vec4(c*.95,0.); }`;

// the pupil: a lens that opens onto the memory, and real iris fibres when it closes
export const LENS_FS = `${HEAD} ${noise}
in vec2 vP; out vec4 o; uniform sampler2D uT; uniform float uL,uAp,uPhoto,uZoom; uniform vec2 uMouse; uniform vec3 uGlow;
vec3 pic(vec2 u){ return texture(uT,u).rgb; }
void main(){
  vec2 p=vP/uL; float r=length(p), px=1./(uL*uScale); if(r>1.+px*2.) discard;
  vec2 dir=p/max(r,1e-4); float ap=uAp*(1.+.02*n(dir*9.)*(1.-uAp)*4.);
  vec2 u=p*(.93+.07*r*r)/uZoom*.5+.5; float l=dot(textureLod(uT,u,4.).rgb,vec3(.33)); u+=(uMouse*.028+vec2(sin(uTime*.5),cos(uTime*.37))*.006)*(l-.35);
  float s=.0016+.006*r*r*r*r+.02*uBusy; vec3 c=vec3(pic(u+vec2(s,0)).r,pic(u-vec2(s,0)).g,pic(u+vec2(s,0)).b);
  c*=1.-.55*smoothstep(.5,1.,r); c=mix(vec3(.006,.008,.010),c,uPhoto);
  float k=n(dir*26.+r*1.3)*.55+n(dir*61.+r*2.1)*.45, deep=smoothstep(ap,1.,r);
  float fib=pow(k,1.7)*(.35+.65*(1.-deep))+.18*pow(n(dir*14.-r*2.),3.); vec3 iris=mix(vec3(.50,.62,.64),uGlow,.45)*fib*(.75+.5*(1.-deep));
  iris*=smoothstep(1.,.86,r)*.9+.1; iris+=vec3(.75,.9,.9)*exp(-abs(r-ap)*38.)*.28;
  c=mix(c,iris,smoothstep(ap-px*1.5,ap+px*1.5+.012,r)*step(uAp,.995));
  float rim=exp(-(1.-r)*26.); c+=rim*(.10+.34*smoothstep(.2,1.,dot(dir,normalize(vec2(-.6,-.8)))))*vec3(.85,1.,1.);
  o=vec4(c,1.)*(1.-smoothstep(1.-px,1.+px,r));
}`;

// the memory coming apart and back together. uQ 0 = the picture, 1 = gone
export const DUST_VS = `${HEAD} ${toClip}
uniform sampler2D uT; uniform float uL,uAp,uPhase,uIn,uDpr,uZoom; uniform int uN; out vec4 vC;
float h1(float n){ return fract(sin(n*12.9898)*43758.5453); }
void main(){
  int i=gl_VertexID; vec2 g=(vec2(i%uN,i/uN)+.5)/float(uN)*2.-1.; float r=length(g);
  if(r>.985){ gl_Position=vec4(2,2,2,1); gl_PointSize=0.; vC=vec4(0); return; }
  float a=h1(float(i)*.731), b=h1(float(i)*.417+3.1), c=h1(float(i)*.193+7.7);
  float lead=mix(r,a,.6); float q=clamp(uPhase*1.7-lead*.7,0.,1.); q=uIn>.5?q*q*q:q*q*(3.-2.*q);
  float th=atan(g.y,g.x), away=step(.62,b); float far=uR*(.70+.23*c);
  float rr=mix(r*uL, away>.5?far:r*uL*max(uAp,.05)*.92, q); float tw=(away>.5?1.9+1.6*a:2.8*(1.2-r))*(uIn>.5?-1.:1.);
  th+=tw*q*q; vec2 p=vec2(cos(th),sin(th))*rr; p+=vec2(h1(a*91.)-.5,h1(c*57.)-.5)*34.*q*(1.-q)*4.*a;
  vec2 u=g*(.93+.07*r*r)/uZoom*.5+.5; vec3 col=texture(uT,u).rgb*(1.-.55*smoothstep(.5,1.,r));
  float m=smoothstep(.02,.5,q); col=mix(col,col*1.5+vec3(.10,.15,.16),m);
  vC=vec4(col,m); float keep=1.-smoothstep(.8,1.,q); vC.rgb*=keep; vC.a=keep*(1.-m*.85);
  gl_Position=clip(uC+p); gl_PointSize=max(1.,(2.*uL/float(uN))*uScale*mix(1.5,.75+1.1*c*c,m)); }`;
export const DUST_FS = `${HEAD} in vec4 vC; out vec4 o; void main(){ o=vC; }`;

// the strip of memories turning past the eye
export const TILE_VS = `${HEAD} ${toClip}
uniform float uD; out vec2 vU; out vec3 vI;
void main(){
  float s=float(gl_VertexID>>1)/23., e=float(gl_VertexID&1), ad=abs(uD), on=1.-smoothstep(0.,1.,ad);
  float mid=uD*.236+sign(uD)*min(ad,1.)*.112, half_=mix(.106,.196,on);
  float t=mid+(s*2.-1.)*half_, r1=uR+18.-4.*on, r2=uR+mix(212.,276.,on), r=mix(r1,r2,e); t+=uBusy*.05*sin(uTime*9.+uD)*e*.3;
  float asp=(r2-r1)/(2.*half_*(r1+r2)*.5); vU=vec2(e,s)-.5; vU*=asp>1.?vec2(1.,1./asp):vec2(asp,1.); vU+=.5;
  vI=vec3(on,1.-smoothstep(2.35,3.35,ad),e); gl_Position=clip(uC+vec2(cos(t),sin(t))*r); }`;
export const TILE_FS = `${HEAD} in vec2 vU; in vec3 vI; out vec4 o; uniform sampler2D uT; uniform float uFade;
void main(){ float s=.004+.02*uBusy; vec3 c=vec3(texture(uT,vU+vec2(s,0)).r,texture(uT,vU-vec2(s,0)).g,texture(uT,vU+vec2(s,0)).b);
  float g=dot(c,vec3(.3,.59,.11)); c=mix(mix(vec3(g),c,.22)*vec3(.50,.56,.58),c*1.12,vI.x); float a=vI.y*uFade; o=vec4(c*a,a); }`;
