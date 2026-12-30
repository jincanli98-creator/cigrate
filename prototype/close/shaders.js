// 近景画面的全部着色器。网页（WebGL2）直接用；App 里的 Metal 那一份由 app/gen_shaders.py 照这里翻译，改这里就行。
// 为了两边都认，写的时候守几条规矩：
//   一段一段用 @ 开头的行隔开：@lib 公用的函数；@part 名字 会被 %名字% 引用；@frag 名字 贴图… 是铺满画面的一遍；
//   @sprite 名字 贴图… 是一批小方片（l、e、m 是每片的十二个数，@vert 里的 place 摆位置，@pix 里的 shade 上色）；@mesh 是现成的三角形。
//   坐标一律用 p：x 从画面正中算起，y 从上往下 0…844。U(p) 是同样大小的画布上的位置，UC(p) 是那幅 620 宽的城。
//   平方写 sq()，不写 pow(x,2.)：负数的 pow 在 Metal 里不一定对。atan2(y,x) 两边都有。
//   noi、skin、mat 这三张贴图平铺、带多级；别的都夹边。
//   stuff、relief 这两段算出来的图是给别的着色器当贴图用的：横竖都照 uv 来（上面在前），不看 p。
window.SHADERS = String.raw`
@lib
const float H=844.; const float F=900.; const float TAU=6.2831853;
float sq(float x){ return x*x; }
float hash(vec2 p){ vec3 q=fract(vec3(p.x,p.y,p.x)*.1031); q+=dot(q,q.yzx+33.33); return fract((q.x+q.y)*q.z); }
vec3 lin(vec3 c){ return mix(c/12.92,pow((c+.055)/1.055,vec3(2.4)),step(vec3(.04045),c)); }
float rbox(vec2 p,vec2 b,float r){ vec2 q=abs(p)-b+r; return length(max(q,vec2(0.)))+min(max(q.x,q.y),0.)-r; }
float g2(vec2 d){ return exp(-dot(d,d)); }

@mesh wall
uniform float uDawn,uSnow; uniform vec3 uHz;
vary vec3 c; vary float z; flat float kind;
@vert
vec2 place(){ c=e.rgb; z=l.z; kind=l.w; return l.xy; }
@pix
vec4 shade(){ if(kind>1.5&&kind<2.5) return vec4(0.); if(kind>2.5) return vec4(c*(1.+uDawn*1.4)+uHz*uDawn*.25*exp(-z*.02),1.);
  vec3 a=c; if(kind>.5) a+=uSnow*vec3(.020,.024,.034)*(.6+.4*hash(floor(vec2(z,c.r*4e4)))); a+=uDawn*vec3(.017,.015,.026)*(kind>.5?1.9:1.);
  return vec4(mix(a,uHz,1.-exp(-z/2900.)),1.); }

@frag base pic noi
// 天和水：城把云底照亮，水把天边那一道光接过来。uDawn 天亮了几成，uSun 太阳出来几成
uniform float uDawn,uMoon,uCloud,uSun; uniform vec3 uHz;
vec4 shade(vec2 p){ float h=max(392.-p.y,0.), side=.5+.9*exp(-sq((p.x+34.)/175.));
  vec3 c=vec3(.0022,.0034,.0082)+vec3(.0072,.0082,.0160)*exp(-h/210.)+vec3(.044,.026,.022)*exp(-h/58.);
  vec3 day=vec3(.74,.27,.095)*exp(-h/36.)*uDawn*side+vec3(.26,.115,.125)*exp(-h/104.)*side+vec3(.036,.052,.108)*(.45+.55*exp(-h/260.)); c+=day*uDawn;
  vec2 q=vec2(p.x*.00085+.13,p.y*.0021); float n=texture(noi,q).r*.62+texture(noi,q*2.3+.4).r*.26+texture(noi,q*1.9+.7).g*.12;
  float cl=smoothstep(.47-.16*uCloud,.74-.10*uCloud,n)*smoothstep(-10.,90.,h);
  c+=cl*(vec3(.030,.020,.019)*exp(-h/190.)+vec3(.0030,.0036,.0056)+uCloud*vec3(.010,.0085,.0095)*exp(-h/300.)+uDawn*(vec3(.50,.17,.10)*exp(-h/120.)*side*uDawn+vec3(.035,.026,.040)));
  float st=hash(floor(p*2.)); c+=smoothstep(.99955,1.,st)*vec3(.30,.33,.40)*(1.-cl)*smoothstep(90.,300.,h)*(1.-uDawn)*(1.-uCloud);
  vec2 m=p-vec2(112.,96.); float r=length(m), all=smoothstep(9.0,8.2,r), lit=all*smoothstep(7.8,9.2,length(m-vec2(-4.0,-2.8)));
  float mare=.80+.3*texture(noi,m*.012+.2).r-.2*texture(noi,m*.03+.6).r;
  c+=uMoon*(vec3(1.,.93,.80)*2.3*mare*lit+vec3(.010,.012,.018)*all+vec3(.030,.030,.032)*exp(-r/15.)+vec3(.007,.008,.011)*exp(-r/70.))*(1.-.7*cl);
  if(uSun>.01){ vec2 s=p-vec2(-34.,398.-15.*uSun); r=length(s); c+=vec3(11.,4.6,1.5)*smoothstep(12.5,11.3,r)+uSun*(vec3(1.5,.52,.16)*exp(-r/20.)+vec3(.42,.16,.07)*exp(-r/80.)); }
  vec4 t=texture(pic,UC(p)); float wet=1.-t.a;   // 透明那一路：没有楼挡着的地方，天上是天，底下是水
  if(p.y>392.){ float z=132.*900./(p.y-392.); vec2 g=vec2(p.x*z/900.,z);
    float k=texture(noi,g*vec2(.0055,.0095)).g*.6+texture(noi,g*vec2(.0050,.0110)+.3).b*.4;
    c=mix(vec3(.0026,.0040,.0072),vec3(.030,.021,.022),smoothstep(260.,2600.,z))*(.35+1.3*smoothstep(.34,.70,k));
    c+=uDawn*mix(vec3(.030,.026,.038),vec3(.36,.150,.085)*uDawn,smoothstep(200.,2600.,z))*(.45+1.1*smoothstep(.34,.70,k));
    c+=uSun*vec3(2.6,1.0,.32)*exp(-sq((p.x+34.)/(9.+.10*(p.y-392.))))*smoothstep(.50,.66,k); }
  return vec4(c*(1.-t.a)+t.rgb,wet); }

@sprite small
vary vec2 q; vary vec3 c; flat float s;
@vert
vec2 place(vec2 a){ q=a*(e.w>.5?1.5:1.); c=e.rgb; s=e.w; return l.xy+q*l.zw*.5; }
@pix
vec4 shade(){ return vec4(c*(s>.5?exp(-dot(q,q)*3.2):1.),0.); }

@sprite streak pic noi
// 江面上的倒影：一盏灯在水里拖成一道
vary vec2 q,sp; vary vec3 c; flat float dry;
@vert
vec2 place(vec2 a){ q=a; c=e.rgb; dry=e.w; sp=vec2(l.x+a.x*l.z,l.y+(a.y*.5+.5)*l.w); return sp; }
@pix
vec4 shade(){ float w=1.-texture(pic,UC(sp)).a, z=132.*900./max(sp.y-392.,1.), v=q.y*.5+.5; vec2 g=vec2(sp.x*z/900.,z);
  if(dry>.5) w=1.-w;   // 下雨天湿了的街面也映灯
  float n=texture(noi,g*vec2(.0062,.0105)).g*.62+texture(noi,g*vec2(.0055,.0120)+.4).b*.38;
  return vec4(c*smoothstep(0.,.05,v)*exp(-v*2.9)*exp(-q.x*q.x*3.2)*smoothstep(.40,.64,n+.07*(1.-v))*w*step(392.,sp.y),0.); }

@frag disc src
// 镜头虚掉的样子：每个点摊成一个圆片
uniform float uR,uN;
vec4 shade(vec2 p){ vec3 s=vec3(0.); float a0=hash(FC)*TAU*.12;
  for(float i=0.;i<uN;i++){ float a=i*2.399963+a0,r=sqrt((i+.5)/uN)*uR; s+=texture(src,U(p+r*vec2(cos(a),sin(a)))).rgb; } return vec4(s/uN,1.); }

@frag bgTown b0 b1 b2 b3 noi
// 那座城。uFlash：烟花照亮天的那一下；uBolt：一道闪电（上头在哪、下头的 x、这一刻多亮）
uniform float uC,uT,uG,uFlash; uniform vec2 uS; uniform vec3 uZ,uMine; uniform vec4 uBolt;
vec4 shade(vec2 p){ p=(p-uS-uZ.xy)/uZ.z+uZ.xy; vec2 q=UC(p); vec3 c; float m=texture(b0,q).a;
  if(uC<9.&&p.y>394.){ if(m>.02){ float z=132.*900./(p.y-392.); vec2 g=vec2(p.x*z/900.,z);
    vec2 d=vec2(texture(noi,g*vec2(.0060,.0090)+vec2(uT*.006,uT*.021)).g,texture(noi,g*vec2(.0052,.0110)-vec2(uT*.005,-uT*.017)).b)-.5;
    q+=d*m*(1.-uC/9.)*vec2(15.,8.)*clamp(700./z,.35,1.8)/vec2(620.,H); } }
  if(uC<4.5) c=mix(texture(b0,q).rgb,texture(b1,q).rgb,smoothstep(0.,4.5,uC));
  else if(uC<11.) c=mix(texture(b1,q).rgb,texture(b2,q).rgb,(uC-4.5)/6.5);
  else c=mix(texture(b2,q).rgb,texture(b3,q).rgb,min((uC-11.)/11.,1.));
  float wr=length(p-uMine.xy); c=c*uG*(1.-.30*uMine.z*smoothstep(20.,150.,wr))+vec3(1.,.50,.16)*uMine.z*(.55*exp(-wr*wr/26.)+.16*exp(-wr/9.)+.035*exp(-wr/38.));
  c+=uFlash*(vec3(.13,.15,.22)*smoothstep(560.,60.,p.y)*(.4+texture(noi,p*vec2(.0009,.0021)).r)+c*.6);
  if(uBolt.w>.002){   // 只有它跟前的云亮，楼是一片剪影
    float far=clamp((392.-uBolt.y)/350.,.34,1.),n=texture(noi,p*vec2(.0011,.0021)+.13).r*.64+texture(noi,p*vec2(.0027,.0046)+.3).r*.28+texture(noi,p*vec2(.0070,.0110)).g*.08,X=mix(uBolt.x,uBolt.z,clamp((p.y-uBolt.y)/(392.-uBolt.y),0.,1.));
    vec2 o=(p-vec2(uBolt.x,uBolt.y+8.))/(vec2(150.,74.)*far); float sky=p.y<393.?m:0.,wide=exp(-length(o)*.62);
    c+=uBolt.w*sky*(vec3(.20,.21,.36)*exp(-dot(o,o))*(.22+1.6*smoothstep(.36,.68,n))+vec3(.055,.060,.112)*wide*(.35+1.3*smoothstep(.38,.66,n))+vec3(.030,.032,.058)*exp(-abs(p.x-X)/(74.*far))*smoothstep(uBolt.y-20.,uBolt.y+90.,p.y));
    c+=uBolt.w*(c*.55*wide+(p.y>394.?m*vec3(.060,.064,.105)*exp(-abs(p.x-uBolt.z)/(26.+.20*(p.y-392.)))*exp(-(p.y-392.)/170.)*(.4+1.2*smoothstep(.40,.66,texture(noi,vec2(p.x*.004,p.y*.021-uT*.05)).g)):vec3(0.))); }
  return vec4(c,1.); }

@sprite lamp
// 单独画的灯：对得上焦是一个亮点，虚了是一个光斑（边上亮一点，跟真镜头一样）。l：位置、大小（负的是方的）、横着拖多长；e：颜色、多亮
uniform float uC,uG; uniform vec2 uS; uniform vec3 uZ;
vary vec2 q; vary vec3 c; flat vec2 cat; flat float R,qd,sh,st;
@vert
vec2 place(vec2 a){ float z=abs(l.z); R=sqrt(z*z*uZ.z*uZ.z+uC*uC); qd=l.z<0.?smoothstep(5.,1.5,uC):0.; sh=smoothstep(3.,9.,uC); st=l.w*uZ.z; q=a*(R+1.5)+vec2(sign(a.x)*st,0.);
  c=e.rgb*uG*min(e.w*uZ.z*uZ.z/pow(3.1416*R*R+4.*R*st,.86),6.5);
  vec2 p=(l.xy-uZ.xy)*uZ.z+uZ.xy+uS; cat=(p-vec2(0.,422.))/422.*R*.62*sh; return p+q; }
@pix
vec4 shade(){ vec2 k=vec2(max(abs(q.x)-st,0.),abs(q.y)); float d=mix(length(k),max(k.x*1.1,k.y*.9)*1.15,qd); d=max(d,length(vec2(k.x*sign(q.x),q.y)+cat)-R*.12*sh);
  float g=smoothstep(R+.7,R-.7,d), ring=mix(1.,mix(.80,1.22,smoothstep(.45,.96,d/R)),sh); return vec4(c*g*ring*(st>1.?1.-.75*sq(q.x/(st+R)):1.),0.); }

@sprite ink
// 黑影和光线：一头粗一头细的一笔。l：两头；e：颜色、盖住几成（0 是只加光）；m：两头多粗、边上多虚
uniform vec2 uS; uniform vec3 uZ; uniform float uC;
vary vec2 q; flat vec2 pa,pb; flat vec4 c; flat vec3 w;
@vert
vec2 place(vec2 a){ pa=(l.xy-uZ.xy)*uZ.z+uZ.xy+uS; pb=(l.zw-uZ.xy)*uZ.z+uZ.xy+uS; c=e; w=vec3(m.x*uZ.z,m.y*uZ.z,.6+m.z+uC); vec2 d=pb-pa; float n=length(d)+1e-4; d/=n; float r=max(w.x,w.y)+w.z+.5;
  q=(pa+pb)*.5+d*a.x*(n*.5+r)+vec2(-d.y,d.x)*a.y*r; return q; }
@pix
vec4 shade(){ vec2 d=pb-pa; float h=clamp(dot(q-pa,d)/max(dot(d,d),1e-4),0.,1.),r=mix(w.x,w.y,h),k=smoothstep(r+w.z,r-w.z,length(q-pa-d*h))*min(1.,1.25*r/w.z+.08);
  return vec4(c.rgb*k,c.a*k); }

@frag bgTrain noi
// 高铁窗外：天、一层一层往后退的山和树、地里的反光。uD 走了多少米
uniform float uC,uT,uG,uD,uGlow,uSnow,uWater; uniform vec2 uS;
float rise(float x,float y){ return texture(noi,vec2(x,y)).r*.7+texture(noi,vec2(x*2.7,y+.37)).g*.3; }
vec4 shade(vec2 p){ p-=uS; float s=1.+uC*.9,h=446.-p.y,up=max(h,0.);
  vec3 c=vec3(.0024,.0040,.0100)+vec3(.0090,.0125,.0250)*exp(-up/180.)+vec3(.060,.036,.027)*exp(-up/44.)*(.40+.9*uGlow*(.4+rise(p.x*.0011+uD*1.1e-5,.71)));
  vec2 q=vec2(p.x*.0011+uD*3e-6,p.y*.0034); float n=texture(noi,q).r*.65+texture(noi,q*2.4+.3).r*.35; float cl=smoothstep(.46,.72,n)*smoothstep(4.,80.,up);
  c+=cl*(vec3(.016,.012,.013)*exp(-up/130.)+vec3(.0022,.0028,.0046));
  c+=smoothstep(.9994,1.,hash(floor(p*2.)))*vec3(.34,.37,.44)*(1.-cl)*smoothstep(60.,240.,up)*smoothstep(5.,.5,uC);
  float a=8.+34.*smoothstep(.36,.70,texture(noi,vec2(p.x*.00090+uD*9.0e-6,.13)).r)+5.*texture(noi,vec2(p.x*.0031+uD*3.1e-5,.52)).r; c=mix(c,vec3(.0074,.0088,.0145)+vec3(.012,.008,.007)*uGlow*exp(-max(a-up,0.)/16.),smoothstep(-s,s,a-h));
  a=2.+17.*smoothstep(.36,.70,texture(noi,vec2(p.x*.0019+uD*4.2e-5,.44)).r)+4.*texture(noi,vec2(p.x*.0100+uD*2.2e-4,.31)).g; c=mix(c,vec3(.0036,.0044,.0074),smoothstep(-s,s,a-h));
  a=1.+13.*smoothstep(.42,.64,texture(noi,vec2(p.x*.0060+uD*2.7e-4,.83)).r)+5.*texture(noi,vec2(p.x*.0170+uD*7.7e-4,.21)).b; c=mix(c,vec3(.0017,.0021,.0032),smoothstep(-s,s,a-h));
  if(h<0.){ float z=15.*900./(1.-h); vec2 g=vec2(p.x*z/900.+uD,z); float f=texture(noi,g*vec2(.0011,.0030)).r*.6+texture(noi,g*vec2(.0041,.0110)).g*.4;
    vec3 k=vec3(.0021,.0025,.0033)+vec3(.0085,.0098,.0150)*smoothstep(.56,.70,f)*smoothstep(0.,-26.,h)+uSnow*vec3(.018,.021,.030)*(.5+f);
    if(uWater>.003){ float r=texture(noi,g*vec2(.0095,.030)+vec2(0.,uT*.05)).g*.55+texture(noi,g*vec2(.031,.075)-vec2(uT*.03,0.)).b*.45; k=mix(k,vec3(.0030,.0044,.0085)+vec3(.030,.026,.030)*exp(h/46.)*(.4+uGlow)+vec3(.014,.018,.028)*smoothstep(.44,.66,r),uWater); }
    c=mix(c,k,smoothstep(0.,-3.-s,h)); }
  return vec4(c*uG,1.); }

@part heaven
// 万米高空的天：星星、极光、月亮、远处的雷暴云。靠窗和驾驶舱共用
  vec3 sky=vec3(.0026,.0050,.0140)+vec3(.0085,.0150,.0350)*exp(-up/190.),low=vec3(.030,.040,.068); vec3 c=sky+low*exp(-up/36.);
  c+=smoothstep(.9988,1.,hash(floor(p*2.)))*vec3(.42,.46,.55)*smoothstep(30.,170.,up)*smoothstep(4.,.4,uC);
  if(uAu>.003){ float x=p.x+20.*sin(p.y*.012+uT*.17),f=34.*sin(x*.017+uT*.21)+12.*sin(x*.041-uT*.33),y=(p.y-(286.+f))/(88.+34.*sin(x*.023+uT*.4));
    float ray=texture(noi,vec2(x*.0085+uT*.004,.31)).g*.6+texture(noi,vec2(x*.031-uT*.009,.62)).b*.4,v=smoothstep(.07,-.15,y)*exp(-max(-y,0.)*2.1);
    c+=uAu*(vec3(.040,.33,.155)*v*smoothstep(.26,.78,ray)+vec3(.14,.045,.30)*exp(-sq((y+1.05)/.55))*smoothstep(.4,.7,ray)*.5)*smoothstep(0.,60.,up); }
  vec2 m=p-uMo.xy; float r=length(m),R=uMo.z+uC; c+=vec3(1.,.95,.86)*3.4*sq(uMo.z/R)*smoothstep(R+.8,R-.8-uC*.3,r)+vec3(.075,.085,.110)*exp(-r/26.)+vec3(.012,.015,.024)*exp(-r/110.);
  if(uSt.w>.003){ vec2 q=p-uSt.xy; float n=texture(noi,q*vec2(.0013,.0019)+.2).r*.68+texture(noi,q*vec2(.0036,.0048)+.5).g*.32,hh=-q.y,m1=(n-.5)*2.;   // 底下连着云海，顶上摊开成一片
    float w=60.+40.*smoothstep(40.,72.,hh)+34.*smoothstep(18.,-4.,hh)+34.*m1,tp=76.+22.*m1,k=smoothstep(w+9.+uC,w-15.-uC,abs(q.x))*smoothstep(tp+4.+uC,tp-10.-uC,hh)*uSt.w;
    vec3 cb=mix(vec3(.0125,.0175,.0330),vec3(.0070,.0100,.0200),smoothstep(70.,0.,hh))+vec3(.050,.060,.088)*smoothstep(.44,.72,n+.14*q.x/w)*(.35+.65*smoothstep(10.,70.,hh));
    vec2 o=(q-vec2(14.*sin(uSt.x*3.1+floor(uT*2.)),-34.))/vec2(44.,30.); cb+=uSt.z*(vec3(.62,.58,.98)*exp(-dot(o,o))*(.34+.95*smoothstep(.26,.80,n))+vec3(.045,.045,.085)); c=mix(c,cb,k); c+=uSt.z*uSt.w*vec3(.040,.044,.085)*exp(-length(q)/90.); }

@frag bgPlane noi
// 舷窗外：云海、月亮、云底下透上来的城。uD 飞了多少米；uSt 雷暴云（在哪、这一刻多亮、有没有）；uAu 极光
uniform float uC,uT,uG,uD,uK,uAu; uniform vec2 uS; uniform vec3 uMo; uniform vec4 uSt;
vec4 shade(vec2 p){ p-=uS; float hz=452.,h=hz-p.y,up=max(h,0.),b=max(log2(1.+uC*.35),0.);
%heaven%
  float gl=.45+1.15*exp(-sq((p.x-uMo.x)/92.)),town=0.;
  for(float i=0.;i<7.;i++){   // 一层一层的云头：近的大、远的小，月光照着顶上，底下是暗的
    float k=i/6.,y0=hz+1.+118.*k*k*k+26.*k*k+7.*k,amp=2.2+30.*k*k+8.*k,sc=.0150-.0112*sqrt(k),z=2100.*900./(y0-hz+7.),x=p.x+uD*900./z+i*317.;
    float n=textureB(noi,vec2(x*sc*.34,i*.137+.05),b*.6).r*.62+textureB(noi,vec2(x*sc*.52+.3,i*.171+.4),b).g*.38,top=y0-amp*2.1*(n-.36),d=p.y-top,soft=.8+uC*.55+2.2*k; if(d<-soft*2.) continue;
    float puff=textureB(noi,vec2(x*sc*.75,p.y*sc*1.5+i*.23),b).g*.6+textureB(noi,vec2(x*sc*.95+.2,p.y*sc*1.9+i*.31),b).b*.4;
    float lit=exp(-max(d,0.)/(3.+17.*k))*(.45+1.1*puff)+.34*smoothstep(.50,.72,puff)*exp(-max(d,0.)/(12.+70.*k));
    vec3 cl=mix(vec3(.0072,.0110,.0245),vec3(.0052,.0078,.0165),k)+vec3(.118,.140,.190)*gl*lit*(1.-.25*k);
    town=smoothstep(.52,.70,textureB(noi,vec2(x*sc*.16,i*.21+.6),b).r)*exp(-max(d,0.)/(7.+30.*k)*.5)*smoothstep(0.,6.+16.*k,d); cl+=vec3(.30,.125,.042)*town*(.20+.8*uK)*(.5+puff);
    float gap=uK*smoothstep(.54,.40,puff)*smoothstep(4.,14.,d); cl=mix(cl,vec3(.0040,.0048,.0085)+vec3(.050,.026,.012)*uK,gap*.9);
    if(uSt.w>.003) cl+=uSt.z*uSt.w*vec3(.10,.11,.20)*exp(-sq((p.x-uSt.x)/110.))*(1.-k); if(uAu>.003) cl+=uAu*vec3(.006,.045,.022)*lit;
    cl=mix(cl,sky+low*.95,(1.-k)*(1.-k)*.62); c=mix(c,cl,smoothstep(-soft,soft,d)); }
  return vec4(c*uG,1.); }

@frag bgAhead noi
// 驾驶舱：贴着云顶往前飞，云头一排一排迎面过来。uD 飞了多少米；uK 云散开了几成（快到的时候，底下是一片灯）
uniform float uC,uT,uG,uD,uK,uAu; uniform vec2 uS; uniform vec3 uMo; uniform vec4 uSt;
vec4 shade(vec2 p){ p-=uS; float hz=452.,h=hz-p.y,up=max(h,0.),b=max(log2(1.+uC*.35),0.),vx=p.x+66.;
%heaven%
  if(h<1.){ float y=1.-h,z=900.*900./y; vec2 g=vec2(vx*z/900.,z+uD*.5); float f=textureB(noi,g*vec2(.00021,.00012),b).r*.6+textureB(noi,g*vec2(.0009,.0005),b).g*.4;   // 云底下的地
    c=mix(c,vec3(.0024,.0030,.0052)+vec3(.0050,.0060,.0090)*smoothstep(.45,.70,f)+vec3(.026,.0125,.0052)*smoothstep(.40,.74,f)*uK+(sky+low*.95)*exp(-y/mix(60.,20.,uK))+vec3(.030,.016,.010)*uK*exp(-y/26.),smoothstep(0.,2.5,y)); }
  float gl=.45+1.1*exp(-sq((p.x-uMo.x)/110.)),row=floor(uD/520.);
  vec3 all=vec3(0.); float left=1.;
  for(float i=0.;i<15.;i++){   // 从近往远，挡严了就不用再往后算；近的一排一排过来，最远的四排不动
    float n0=i<11.?row+2.+i:(14.-i)*7.+.5,z=i<11.?n0*520.-uD+420.:60000./(1.+(14.-i)*1.9),q=900./z,y0=hz+430.*q,x=vx/q+n0*1731.; if(z<900.||p.y<y0-190.*q-3.) continue;
    float n=textureB(noi,vec2(x*.00023,n0*.137+.05),b*.6).r*.70+.46*abs(textureB(noi,vec2(x*.00014+.3,n0*.171+.4),b).g-.5)+.20*abs(textureB(noi,vec2(x*.00036+.1,n0*.191+.7),b).g-.5)+.09,top=y0-205.*q*2.1*(n-.36),d=(p.y-top)/q,soft=(.8+uC*.55)/q+9.; if(d<-soft*2.) continue;
    float hh=(p.y-y0)/q,puff=textureB(noi,vec2(x*.00062,hh*.00125+n0*.23),b).g*.6+textureB(noi,vec2(x*.00088+.2,hh*.0017+n0*.31),b).b*.4,m=max(d,0.);
    float lit=exp(-m/42.)*(.45+1.1*puff)+.40*smoothstep(.50,.72,puff)*exp(-m/190.);
    vec3 cl=mix(vec3(.0050,.0076,.0165),vec3(.0072,.0110,.0245),exp(-m/160.))+vec3(.118,.140,.190)*gl*lit;
    if(uSt.w>.003) cl+=uSt.z*uSt.w*vec3(.10,.11,.20)*exp(-sq((p.x-uSt.x)/110.))*smoothstep(3000.,9000.,z); if(uAu>.003) cl+=uAu*vec3(.006,.045,.022)*lit;
    cl=mix(cl,sky+low*.95,1.-exp(-z/11000.)); float a=smoothstep(-soft,soft,d)*(i<11.?smoothstep(6900.,6000.,z):1.)*(1.-smoothstep(.34,.66,uK+.55*(puff-.5))); all+=cl*a*left; left*=1.-a; if(left<.01) break; }
  c=all+c*left;
  return vec4(c*uG,1.); }

@frag bgBelow noi
// 往下看：万米底下的田、河、路和一片一片的灯火往后退，薄云从中间飘过去。uD 退了多少点（一点十一米）；uK 底下有多热闹；uSt 云里打闪（在哪、多亮、有没有）
uniform float uC,uT,uG,uD,uK; uniform vec2 uS; uniform vec4 uSt;
vec4 shade(vec2 p){ p-=uS; vec2 g=vec2(p.x,p.y-uD); float b=max(log2(1.+uC*.5),0.),sharp=1./(1.+uC*.55);
  float t0=textureB(noi,g*.00046,b*.4).r*.64+textureB(noi,g*.0013+.31,b).r*.36,t=smoothstep(.62-.24*uK,.80-.20*uK,t0),core=smoothstep(.74-.22*uK,.90-.20*uK,t0);
  vec2 f=vec2(g.x*.94+g.y*.34,g.y*.94-g.x*.34),fc=floor(f/vec2(31.,47.)); float plot=hash(fc),far=textureB(noi,g*.0021+.7,b).g;   // 一块一块的田
  vec3 c=vec3(.0026,.0031,.0046)*(.62+.55*far)+vec3(.0016,.0018,.0022)*(plot-.4)*(1.-.8*t)*sharp;
  float rv=170.*sin(g.y*.0031+.6)+58.*sin(g.y*.0083+2.1)+15.*sin(g.y*.0231)-30.,rw=6.+4.*sin(g.y*.0057+1.)+5.*texture(noi,vec2(.31,g.y*.0011)).g,rd=abs(g.x-rv)*.80-rw,wet=smoothstep(1.4+uC,-1.4-uC,rd);   // 一条河，月光在水面上晃过去
  c=mix(c,vec3(.0032,.0046,.0082)+vec3(.115,.120,.130)*exp(-dot(p-vec2(-80.,270.),(p-vec2(-80.,270.))/vec2(5200.,17000.)))*(.62+.6*texture(noi,g*vec2(.021,.013)+uT*.008).g),wet); t*=1.-wet; core*=1.-wet;
  vec2 cell=floor(g/290.+.5*texture(noi,g*.0009).rg); float a=hash(cell+7.3)*1.57,ca=cos(a),sa=sin(a); vec2 q=vec2(g.x*ca+g.y*sa,g.y*ca-g.x*sa);   // 街：每一片朝向不一样，灯一盏一盏排在路上
  vec2 st=vec2(13.,8.5),l1=vec2(floor(q.y/st.x),floor(q.x/st.y)); float e1=abs(fract(q.y/st.x)-.5)*st.x,e2=abs(fract(q.x/st.y)-.5)*st.y,u1=q.x/3.2+hash(vec2(l1.x,1.7)),u2=q.y/3.2+hash(vec2(l1.y,5.1));
  float k1=hash(vec2(floor(u1),l1.x)),k2=hash(vec2(l1.y,floor(u2)+91.)),on1=step(.30,hash(vec2(l1.x,3.3))),on2=step(.42,hash(vec2(l1.y,8.8)));
  float w1=smoothstep(1.35,.25,length(vec2((fract(u1)-.5)*3.2,e1)))*on1*k1*k1,w2=smoothstep(1.35,.25,length(vec2((fract(u2)-.5)*3.2,e2)))*on2*k2*k2;
  vec2 av=vec2(abs(fract(q.y/78.)-.5)*78.,abs(fract(q.x/104.)-.5)*104.); float main1=smoothstep(1.7,.5,av.x)+smoothstep(1.7,.5,av.y);   // 大路
  vec2 h1=floor(g/2.6); float room=step(.90,hash(h1))*smoothstep(1.2,.3,length(fract(g/2.6)*2.6-1.3))*hash(h1+3.1);   // 一户一户的窗
  vec3 amber=vec3(1.,.50,.15),pale=vec3(.92,.90,.80); float warm=step(.26,hash(cell+2.2));
  c+=mix(pale,amber,warm)*(w1+w2)*(.85*t+1.1*core)*sharp+amber*main1*(.10+.55*texture(noi,q*.09).b)*t*sharp+mix(amber,pale,hash(h1+9.7))*room*(.05*far+.55*t+.5*core)*sharp;
  c+=vec3(.030,.0135,.0046)*t*(.45+far)+vec3(.052,.027,.012)*core*(.5+far)+(vec3(.10,.050,.018)*t+vec3(.12,.07,.03)*core)*(1.-sharp);
  vec2 y=vec2(p.x,p.y-uD*2.1); float n=textureB(noi,y*vec2(.00072,.00088)+.2,b*.4).r*.70+textureB(noi,y*vec2(.0011,.0013)+.5,b).g*.22+textureB(noi,y*.0024,b).b*.08,cl=smoothstep(.50,.72,n)*.78;   // 薄云
  c=c*(1.-cl)+cl*(vec3(.034,.041,.060)*smoothstep(.36,.78,n)+vec3(.0050,.0060,.0090)+vec3(.034,.016,.007)*t);
  if(uSt.w>.003){ vec2 o=(p-uSt.xy)/vec2(128.,150.); float m=textureB(noi,(p-uSt.xy)*.0021+uSt.x*.01,b).r*.60+textureB(noi,(p-uSt.xy)*.0024,b).g*.32+textureB(noi,(p-uSt.xy)*.0036,b).b*.08,body=smoothstep(1.12,.50,length(o)+1.5*(.5-m))*uSt.w;   // 底下一团雷雨云，从里头亮起来
    vec2 o2=o*1.5-vec2(.3*sin(uSt.x+floor(uT*2.)),.2); c=mix(c,vec3(.018,.023,.036)*(.4+1.5*smoothstep(.38,.68,m)),body*.97)+body*uSt.z*(vec3(.46,.44,.80)*exp(-dot(o2,o2)*1.9)*(.18+1.25*smoothstep(.34,.70,m))+vec3(.04,.04,.075)); }
  return vec4(c*uG,1.); }

@frag bgRails noi
// 高铁的司机位和车尾：高架桥上的两条线路，正对着眼睛。uD 走了多少米（车尾往回看，是负的）；uLead 1 是车头，自己的大灯照着路，0 是车尾，两盏红灯照着；
// uTr 自己这条、旁边那条、左右两道矮墙各在哪（米）；uTu 隧道从多远到多远；uHill 洞口的山露出来几成
uniform float uC,uT,uG,uD,uGlow,uSnow,uWater,uLead,uHill; uniform vec2 uS,uTu; uniform vec4 uTr;
vec4 shade(vec2 p){ p-=uS; vec2 v=p-vec2(-66.,436.); float s=1.+uC*.9,h=-v.y,up=max(h,0.),near=1e9,cx=(uTr.x+uTr.y)*.5;
  vec3 c=vec3(.0024,.0040,.0100)+vec3(.0090,.0125,.0250)*exp(-up/180.)+vec3(.060,.036,.027)*exp(-up/44.)*(.26+1.5*uGlow*exp(-sq(v.x/170.)));
  vec2 q=vec2(v.x*.0011+uT*.00006,p.y*.0034); float n=texture(noi,q).r*.65+texture(noi,q*2.4+.3).r*.35,cl=smoothstep(.46,.72,n)*smoothstep(4.,80.,up);
  c+=cl*(vec3(.016,.012,.013)*exp(-up/130.)+vec3(.0022,.0028,.0046)); c+=smoothstep(.9994,1.,hash(floor(p*2.)))*vec3(.34,.37,.44)*(1.-cl)*smoothstep(60.,240.,up)*smoothstep(5.,.5,uC);
  float a=5.+24.*smoothstep(.36,.70,texture(noi,vec2(v.x*.00105+.21+uD*2e-6,.13)).r)+5.*texture(noi,vec2(v.x*.0034,.52)).r; c=mix(c,vec3(.0074,.0088,.0145)+vec3(.012,.008,.007)*uGlow*exp(-max(a-up,0.)/16.),smoothstep(-s,s,a-h));
  a=1.+11.*smoothstep(.36,.70,texture(noi,vec2(v.x*.0024+.6+uD*6e-6,.44)).r)+4.*texture(noi,vec2(v.x*.0120,.31)).g; c=mix(c,vec3(.0032,.0040,.0066),smoothstep(-s,s,a-h));
  if(h<0.){ float z=15.*900./(1.-h); vec2 g=vec2(v.x*z/900.,z+uD); float f=texture(noi,g*vec2(.0036,.0011)).r*.6+texture(noi,g*vec2(.0130,.0034)).g*.4;   // 桥底下的地，或者江面
    vec3 k=vec3(.0020,.0024,.0032)+vec3(.0070,.0082,.0128)*smoothstep(.54,.70,f)*smoothstep(0.,-26.,h)+uSnow*vec3(.018,.021,.030)*(.5+f);
    if(uWater>.003){ float r=texture(noi,g*vec2(.0095,.0060)+vec2(uT*.02,0.)).g*.55+texture(noi,g*vec2(.034,.018)-vec2(uT*.03,0.)).b*.45; k=mix(k,vec3(.0030,.0044,.0085)+vec3(.030,.026,.030)*exp(h/46.)*(.4+uGlow)+vec3(.016,.020,.030)*smoothstep(.44,.66,r),uWater); }
    c=mix(c,k,smoothstep(0.,-3.-s,h));
    float zd=3.5*900./max(v.y,.5),X=v.x*zd/900.,m=zd+uD,wl=v.x<0.?-uTr.z:uTr.w,zw=wl*900./max(abs(v.x),.02),hw=3.1-v.y*zw/900.,px=zd/900.*(.6+uC*.8),dark=step(uTu.x,zd)*step(zd,uTu.y),in2=step(uTu.x,zw)*step(zw,uTu.y);
    float beam=uLead*smoothstep(3.,20.,zd)*exp(-zd/72.)*exp(-sq((X-uTr.x)/(1.9+zd*.060))),red=(1.-uLead)*.30*exp(-zd/19.)*exp(-sq((X-uTr.x)/2.4));
    if(hw<-.4||dark*in2>.5){   // 桥面：两条水泥的道床，上面的钢轨
      float bed=smoothstep(1.34+px,1.24-px,min(abs(X-uTr.x),abs(X-uTr.y))),r1=abs(abs(X-uTr.x)-.72),r2=abs(abs(X-uTr.y)-.72),w=.036,rail=min(1.,w/px)*smoothstep(w+px,max(w-px,0.),min(r1,r2)),own=step(r1,r2);
      float st=texture(noi,vec2(X*.13+.2,m*.0019)).r*.55+texture(noi,vec2(X*.55,m*.0052)).g*.45,jn=1.-.45*smoothstep(1.7+px,.15,abs(fract(m/32.)-.5)*32.);   // 糊成一道道往后拉的纹路，三十多米一道接缝
      vec3 al=vec3(.0105,.0110,.0128)*(.45+.75*bed)*(.62+.8*st)*jn,k2=al*(.24+.10*uSnow)+al*vec3(1.,.93,.78)*8.5*beam+al*vec3(9.,.7,.4)*red;
      if(dark>.5){ float lp=abs(fract(m/25.)-.5)*25.; k2=al*vec3(1.,.80,.52)*(.42+1.25*exp(-lp/5.))*(.55+.45*exp(-zd/160.))+al*vec3(1.,.93,.78)*7.*beam+al*vec3(6.,.5,.3)*red; }
      k2=mix(k2,vec3(.0120,.0135,.0185)+vec3(.95,.90,.78)*.26*uLead*own*smoothstep(4.,26.,zd)*exp(-zd/130.)+vec3(.060,.040,.028)*uGlow*exp(-zd/900.)*smoothstep(60.,400.,zd)+vec3(.55,.05,.03)*red*own+vec3(.05,.040,.026)*dark,rail); c=k2; near=zd; }
    else if(hw<1.05&&zw>0.&&in2<.5){   // 两边的矮墙，顶上一道亮边
      float st=texture(noi,vec2((zw+uD)*.0026,hw*.21+.3)).g,cap2=smoothstep(.90,.98,hw),jn=1.-.4*smoothstep(1.8,.2,abs(fract((zw+uD)/32.)-.5)*32.); vec3 al=vec3(.0100,.0104,.0120)*(.6+.7*st)*jn;
      c=al*(.20+.55*cap2)+al*vec3(1.,.93,.78)*uLead*(3.2+3.*cap2)*smoothstep(6.,30.,zw)*exp(-zw/78.)+al*vec3(1.7,.14,.08)*(1.-uLead)*exp(-zw/15.); near=zw; } }
  if(uTu.y>0.){ vec2 d=vec2(v.x,-v.y)/900.,o=vec2(-cx,1.0); float R=6.9,A=dot(d,d)+1e-7,B=dot(o,d),C=dot(o,o)-R*R,zc=(-B+sqrt(max(B*B-A*C,0.)))/A;
    if(uTu.x>0.&&near>uTu.x&&zc<uTu.x&&uHill>.003){   // 洞口：一圈水泥，外头是山
      vec2 w=o+d*uTu.x; float r=length(w),lamp=uLead*exp(-uTu.x/70.)*exp(-dot(w,w)/190.)+(1.-uLead)*.10*exp(-uTu.x/40.),tp=(27.+12.*texture(noi,vec2(w.x*.0036+.2,.4)).r+3.*texture(noi,vec2(w.x*.021,.7)).g)*uHill,pz=uTu.x/900.*(1.+uC);
      float hill=smoothstep(pz,-pz,w.y-tp),ring=smoothstep(R+1.5+pz,R+1.5-pz,r); vec3 k=mix(vec3(.0013,.0016,.0022)+vec3(.030,.034,.026)*lamp*(.4+texture(noi,w*.03).g),vec3(.0052,.0054,.0062)+vec3(.115,.105,.085)*lamp,ring); c=mix(c,k,max(hill,ring)*smoothstep(0.,.15,uHill)); }
    else if(near>zc&&zc>uTu.x&&zc<uTu.y){   // 洞壁：两边一盏一盏的灯照出一圈一圈
      vec2 w=o+d*zc; float an=atan2(w.y-1.2,abs(w.x)),lp=abs(fract((zc+uD)/25.)-.5)*25.,st=texture(noi,vec2(an*.35,(zc+uD)*.0021)).g,rib=1.-.35*smoothstep(1.6,.2,abs(fract((zc+uD)/25.+.5)-.5)*25.);
      c=vec3(.0105,.0102,.0100)*(.55+.8*st)*rib*(vec3(1.,.80,.52)*(.40+2.3*exp(-lp/3.4)*exp(-sq(an/.55))+.8*exp(-lp/7.))*(.45+.55*exp(-zc/170.))+vec3(1.,.93,.78)*2.6*uLead*exp(-zc/46.)*smoothstep(3.,18.,zc)+vec3(1.1,.10,.06)*(1.-uLead)*exp(-zc/9.)); } }
  return vec4(c*uG,1.); }

@frag bgSea noi
// 海边：没有城的地方，银河从海面上斜着升起来，一弯细月，黑黑的岬角上一座灯塔；浪一排一排推过来，碎开的时候整道亮起蓝光（荧光海，
// 海水里的小东西一搅就亮）。2026-12-30 第二回重画：头一回是灰蓝的一片，浪是几道平平的白线，用户说「还想让它更好看」。
// 眼睛离水两米八。浪十一秒一排，同时看得见三排，从远到近：鼓起来、从一头往另一头碎开、推到跟前，冲上沙滩，留下一地亮晶晶的点。
// uWash 冲上沙滩的水到哪了（0 退到底，1 冲到最高，跟着同样的十一秒走）；uMo 月亮；uLh 灯塔的灯：在哪、转到哪了（弧度，0 是正对着这边）
uniform float uC,uT,uG,uWash,uCloud; uniform vec2 uS; uniform vec3 uMo,uLh;
// 荧光：e 是搅得多厉害。弱的是深蓝，强的发青，最强的那一点发白
vec3 lume(float e){ return vec3(.000,.028,.100)*e+vec3(.012,.215,.430)*e*e+vec3(.13,.40,.36)*e*e*e*e; }
// 天边往上的那一片光（up 是比天边高多少）：海里映的也是它
vec3 dome(float x,float up){ return vec3(.0014,.0024,.0078)+vec3(.0036,.0125,.0215)*exp(-up/125.)+vec3(.010,.029,.039)*exp(-up/24.)+vec3(.060,.027,.010)*exp(-up/15.-sq((x+150.)/75.)); }
// 离银河当中那条线多远；a 是顺着它走了多远（天边是 0）
float along(vec2 s,out float a){ vec2 d=s-vec2(64.,430.); a=dot(d,vec2(-.390,-.921)); return d.x*.921-d.y*.390; }
vec3 galaxy(vec2 s,out float dens){ float a,b=along(s,a); b+=(texture(noi,vec2(a*.0006+.13,.41)).r-.5)*80.; float w=mix(58.,36.,smoothstep(0.,430.,a)),band=exp(-sq(b/w));
  float n=texture(noi,vec2(a*.0015+.2,b*.0030+.6)).r,m=texture(noi,vec2(a*.0020,b*.0044)).g,f=texture(noi,vec2(a*.0027+.3,b*.0060+.1)).b,k=n*.50+m*.32+f*.18;
  float rift=smoothstep(.47,.60,texture(noi,vec2(a*.0012+.55,b*.0044+.27)).r*.62+m*.24+f*.14+.09*exp(-sq((b+3.)/12.)))*exp(-sq(b/(w*.85)))*smoothstep(50.,210.,a); dens=band*(1.-.8*rift)*(.3+1.4*k);
  return (vec3(.026,.034,.058)*band+vec3(.080,.050,.040)*exp(-sq(b/(w*.60))-a/200.))*(.18+2.6*sq(k))*(1.-.86*rift); }
// 星星：三层，密的暗、疏的亮；银河里多一些。soft 是虚了多少
vec3 stars(vec2 s,float dens,float soft){ vec3 c=vec3(0.); for(float i=0.;i<3.;i++){ float z=i<.5?4.4:i<1.5?12.:44.,many=i<.5?.10+.85*dens:i<1.5?.26+.30*dens:.40; vec2 q=s/z,id=floor(q)+i*37.; float h=hash(id); if(h>many) continue;
    vec2 o=vec2(hash(id+5.1),hash(id+9.7)); float e=hash(id+3.3),r=z*length(q+i*37.-id-.5-(o-.5)*.7),R=(i<.5?.50:i<1.5?.62:.80)+soft*.5,g=i<.5?.03+.22*e*e*e:i<1.5?.08+.75*sq(sq(e)):.5+2.6*e*e*e;
    g*=1.-.45*step(.5,i)*(.5+.5*sin(uT*(1.3+3.*o.x)+o.y*40.)); c+=mix(vec3(1.,.80,.60),vec3(.70,.84,1.),smoothstep(.1,.7,o.y))*g*sq((R-soft*.5)/R)*exp(-sq(r/R)); } return c; }
vec4 shade(vec2 p){ p-=uS; float y=p.y-430.,ph=fract(uT/11.),n0=floor(uT/11.),dim=1./(1.+uC*.10); vec3 c=vec3(0.);
  if(y<1.){ float up=max(-y,0.),dens; vec3 g=galaxy(p,dens); float low=smoothstep(2.,95.,up),veil=smoothstep(.52,.74,texture(noi,vec2(p.x*.0011+uT*.0003,p.y*.0075+.2)).r*.7+texture(noi,vec2(p.x*.0024,p.y*.013)).g*.3)*smoothstep(0.,26.,up)*smoothstep(150.,40.,up);
    c=dome(p.x,up)+(g*low+stars(p,dens,uC)*smoothstep(3.,60.,up))*(1.-.8*uCloud)*(1.-.7*veil)-dome(p.x,up)*veil*.35;
    // 一弯细月，暗的那半边也隐隐看得见
    vec2 m=p-uMo.xy; float r=length(m),R=uMo.z,e=.7+uC*.35,lit=smoothstep(R+e,R-e,r)*mix(smoothstep(R*.96-e,R*.96+e,length(m-vec2(.42,-.34)*R)),.45,smoothstep(1.5,9.,uC)); c+=vec3(1.,.80,.55)*(3.2*lit*dim+.010*smoothstep(R+e,R-e,r)+.050*exp(-r/13.)+.0085*exp(-r/75.));
    // 灯塔的光从一边扫到另一边
    float sn=sin(uLh.z),dx=(p.x-uLh.x)*sign(sn),dy=p.y-uLh.y; if(dx>0.) c+=vec3(1.,.90,.70)*.030*smoothstep(0.,3.,dx)*exp(-dx/(20.+190.*abs(sn))-sq(dy/(1.2+uC*.3+dx*.040)))*(.3+.7*abs(sn));
    // 岬角和灯塔，黑的
    float top=(34.*smoothstep(-66.,-128.,p.x)+16.*smoothstep(-150.,-200.,p.x))*(.86+.30*texture(noi,vec2(p.x*.0042,.7)).g)+2.5*(texture(noi,vec2(p.x*.017,.3)).b-.5)*smoothstep(-66.,-90.,p.x),s=.8+uC,land=smoothstep(-s,s,y+top)*smoothstep(-62.+s,-68.-s,p.x);
    land=max(land,smoothstep(1.7+s*.5,1.7-s*.5,abs(p.x-uLh.x))*smoothstep(uLh.y-s*.5,uLh.y+s*.5,p.y)*step(p.y,uLh.y+40.)); c=mix(c,vec3(.0012,.0020,.0036)+vec3(.0035,.0060,.0078)*exp(-up/7.),land); }
  if(y>-1.){ float yy=max(y,.5),z=2520./yy; vec2 w=vec2(p.x*z/900.,z);
    // 水面：小波纹把天映得一道一道的；斜着看才映得出来，跟前的看得见水里
    vec2 s1=texture(noi,w*vec2(.030,.075)+vec2(uT*.006,uT*.012)).rg-.5,s2=texture(noi,w*vec2(.110,.260)+vec2(-uT*.013,uT*.018)).gb-.5,sl=s1*.075+s2*.055; float cv=yy/sqrt(yy*yy+81e4),fr=.02+.98*pow(1.-clamp(cv+sl.y*.8,0.,1.),5.),upr=abs(yy+sl.y*1500.),a,b=along(vec2(p.x+sl.x*500.,430.-upr),a);
    vec3 sky=dome(p.x,upr)+vec3(.015,.017,.027)*exp(-sq(b/58.))*smoothstep(0.,60.,upr),wat=vec3(.0006,.0026,.0050)+sky*fr*1.15;
    // 月亮在水里的一溜碎金
    float mk=smoothstep(.52,.72,texture(noi,w*vec2(.13,.62)+vec2(uT*.010,uT*.030)).g*.6+texture(noi,w*vec2(.30,1.1)-vec2(uT*.02,0.)).b*.4); wat+=vec3(1.,.74,.45)*exp(-sq((p.x-uMo.x+sl.x*300.)/(9.+yy*.15)))*(.040*exp(-yy/22.)+.62*mk*smoothstep(4.,34.,yy)*exp(-yy/170.))*dim;
    float far=smoothstep(.57,.72,texture(noi,vec2(w.x*.026+uT*.0010,w.y*.0085+uT*.0030)).g*.7+texture(noi,vec2(w.x*.011-uT*.0016,w.y*.0036)).b*.3)*smoothstep(8.,20.,yy)*smoothstep(56.,34.,yy); wat+=lume(far*.55)*dim;
    c=mix(c,wat,smoothstep(-1.,1.,y));
    // 冲上沙滩的水边，每回形状不一样
    float ze=mix(10.7,7.7,uWash)+1.0*(texture(noi,vec2(w.x*.050+.4,n0*.17)).r-.5)+.62*(texture(noi,vec2(w.x*.042+n0*.31,.6)).g-.5);
    // 三排浪，从远到近
    for(float j=0.;j<3.;j++){ float t=ph+j,sd=fract((n0-j)*.381),zc=exp(4.70-t*(.53+.085*t)),k=900./zc,X=p.x/k; vec4 q=texture(noi,vec2(X*.016+sd,sd*.7+.1)); float zw=zc*(1.+.10*(q.r-.5)); k=900./zw; X=p.x/k;
      float yb=2.8*k,rise=smoothstep(-.2,1.6,t)*smoothstep(3.02,1.9,t)*.95+.22*smoothstep(3.08,2.7,t)*smoothstep(1.6,2.,t),hp=rise*(.70+.45*q.r+.20*q.g)*1.25*k; if(y<yb-hp*1.6-60.||y>yb+120.) continue;
      // 从哪儿先碎：一头先碎，一路碎过去
      float on=t-1.52-.75*(texture(noi,vec2(X*.0085+sd*1.7,.83)).r-.30),br=smoothstep(0.,.12,on),age=max(on,0.),live=br*exp(-age*.78)*smoothstep(3.05,2.75,t),e=.6+uC*.7;
      vec4 a1=texture(noi,vec2(X*.13+sd,uT*.030+sd)),a2=texture(noi,vec2(X*.050-uT*.006,.5+sd)); float yc=yb-hp*(1.+br*((a1.r-.5)*.40+(a2.g-.5)*.34)),se=e+br*hp*.075;
      // 身后拖着的一片
      float dz=z-zw; if(dz>0.&&y<yb) { float tx=texture(noi,vec2(w.x*.060+sd,w.y*.10)).g*.6+texture(noi,vec2(w.x*.12,w.y*.17+sd)).b*.4; c+=lume(live*.95*smoothstep(.40,.64,tx)*exp(-dz/(1.4+age*7.)))*dim; }
      // 迎面的那一堵：没碎的时候是黑的，顶上勾着一道天光；碎了从顶上往下翻，一团团滚着，脚下最乱
      float v=(yb-y)/max(hp,.01),vv=clamp(v,0.,1.),face=smoothstep(-se,se,y-yc)*smoothstep(e,-e,y-yb)*smoothstep(.6,2.5,hp); vec3 f=vec3(.0004,.0026,.0056)*(.6+.8*vv)*(.7+.6*a1.g)+dome(p.x,220.)*.35+dome(p.x,12.)*.50*exp(-sq((y-yc)/(1.0+uC)))*(1.-br);
      vec2 m=vec2(X,(yb-y)/k); vec4 g1=texture(noi,m*vec2(.150,.260)+vec2(sd,uT*.050)),g2=texture(noi,m*vec2(.33,.30)+vec2(sd-uT*.012,-uT*.028)); float lump=smoothstep(.30,.74,g1.r*.36+g1.g*.42+g2.g*.22),down=smoothstep(-.22,.24,v-1.02+age*2.8+(a2.r-.5)*.9);
      float lip=exp(-sq((y-yc-hp*.05)/(hp*.11+e)))*(.35+1.1*a2.g)*(1.-.45*smoothstep(.2,.9,age)),foot=exp(-sq((v-.02)/.20))*smoothstep(.12,.50,age)*(.25+1.1*a1.g),pre=smoothstep(-.42,0.,on)*(1.-br)*.32*vv*vv*vv,fine=texture(noi,m*vec2(.80,1.05)+vec2(sd,-uT*.045)).b;
      f+=lume(pre+live*(down*(.10+1.05*lump*lump*(.45+1.1*fine))+.75*lip*(.7+.6*fine)+.62*foot*(.5+fine)))*dim; c+=lume(live*.55)*exp(-max(yc-y,0.)/(1.5+hp*.11))*step(y,yb)*(.25+.5*a2.g)*dim;
      // 水面上映着它的光：往这边拖下来一道道，再往四周散一点
      float un=max(y-yb,0.); c+=(lume(live*.42)*exp(-un/(2.+hp*.10))*(.3+a1.g)*dim+lume(live*.66)*exp(-un/(hp*.9+6.))*(.25+1.5*smoothstep(.40,.62,s2.y+.5+.3*s1.y))*(.25+fr))*smoothstep(-e,e,y-yb);
      c=mix(c,f,face); c+=vec3(.000,.0065,.0170)*live*exp(-abs(y-yb+hp*.5)/(26.+hp)); }
    // 沙滩：湿的映着天，干的发暗；水边一道蓝的花边，退下去以后留一地亮点
    float d=z-ze,sh=smoothstep(-.03,.03,d),wet=smoothstep(7.0,8.2,z),grain=.75+.5*texture(noi,p*.023).b,rip=texture(noi,w*vec2(.10,.62)+vec2(.1,.3)).g*.6+texture(noi,w*vec2(.23,1.45)).b*.4; vec3 sand=vec3(.0062,.0060,.0066)*grain*(.45+1.1*rip)*mix(1.,.5,wet)+(dome(p.x,yy)*.80+vec3(.022,.022,.033)*exp(-sq(b/70.)))*wet*(.14+fr)*(.55+.9*rip);
    if(z<14.){ float net=texture(noi,w*vec2(.115,.20)+vec2(uT*.002,uT*.006)).g*.62+texture(noi,w*vec2(.085,.150)+vec2(-uT*.003,.3)).b*.38,wide=1.+uC*.25,lace=smoothstep(.050*wide,.0,abs(net-.5))*(.35+.9*smoothstep(.35,.65,texture(noi,w*vec2(.05,.09)+.7).r)),go=ph<.42?1.:exp(-(ph-.42)*4.),bit=smoothstep(.30,.65,texture(noi,w*vec2(.30,.1)+.3).g);
      float edge=exp(-sq(d/(.060+.02*uC)))*(.72+.50*bit)+.55*exp(-max(d,0.)/.38)*sh*(.3+.9*bit)*smoothstep(.36,.62,net+.10);
      c=mix(sand,mix(sand,c,smoothstep(0.,2.2,d)),sh); c+=lume(go*(edge*1.05+sh*lace*.80*exp(-max(d,0.)/1.7)))*dim+(lume(go*.46)*exp(-max(-d,0.)/.32)*wet+vec3(.000,.0085,.0200)*go*exp(-max(-d,0.)/1.5)*(.15+1.7*smoothstep(.38,.66,rip)))*(1.-sh);
      vec2 cell=w*vec2(6.5,5.2),id=floor(cell); float h=hash(id),r=length(cell-id-.5-(vec2(hash(id+3.),hash(id+7.))-.5)*.6)*900./(z*6.5),tw=smoothstep(.55,1.,sin(uT*(.8+1.7*h)+h*50.));
      c+=lume(.55+.65*hash(id+11.))*step(.70,h)*tw*exp(-sq(r/(.75+.7*hash(id+17.)+min(uC*.4,3.))))/(1.+uC*.35)*smoothstep(6.5,7.8,z)*smoothstep(13.,10.,z)*dim*(.45+.55*go); }
  }
  return vec4(max(c,vec3(0.))*uG,1.); }

@frag bgDark noi
// 暗处：几乎什么都看不见，火头和火照到哪算哪
uniform float uT,uG,uFI; uniform vec4 uE; uniform vec3 uFc; uniform vec2 uS,uFp;
vec4 shade(vec2 p){ p-=uS; vec3 c=vec3(.0021,.0019,.0022)*(.55+.9*texture(noi,p*vec2(.0011,.0016)).r)+vec3(.0060,.0036,.0022)*exp(-sq(length((p-vec2(150.,620.))/vec2(230.,320.))));
  float w=.75+.5*texture(noi,p*vec2(.0024,.0019)+.3).g; c+=uFc*uFI*.050*exp(-length(p-uFp)/170.)*w+vec3(1.,.30,.07)*uE.z*.020*exp(-length(p-uE.xy)/120.)*w; return vec4(c*uG,1.); }

@frag frame noi
// 近处的窗框：1 高铁靠窗，2 飞机靠窗，3 车头车尾的大玻璃，4 驾驶舱，5 贴着舷窗往下看。uB 虚多少，uIn 里头多亮，uPass 外头掠过去的灯照进来的光；
// uDash 台子上的仪表多亮，uSp 速度表的针指到几成；uLean 眼睛往下看了多少（抽完找远处那盏灯的时候）
uniform float uKd,uB,uIn,uFI,uShut,uDash,uSp; uniform vec3 uPass,uFc; uniform vec2 uFp,uLean; uniform vec4 uE;
vec4 shade(vec2 p){ vec3 fire=uFc*uFI*.060*exp(-length(p-uFp)/190.)+vec3(1.,.30,.07)*uE.z*.030*exp(-length(p-uE.xy)/130.),c; p-=uLean; float a,g=.85+.3*texture(noi,p*.004).r;
  if(uKd<1.5){ vec2 b=vec2(uW*.5-20.,330.); float d=rbox(p-vec2(0.,384.),b,62.); a=smoothstep(-uB,uB,d);
    float gas=smoothstep(12.+uB*.7,6.-uB*.7,d),bev=smoothstep(6.,16.+uB,d)*smoothstep(46.+uB,26.,d),low=smoothstep(690.,740.,p.y),side=smoothstep(uW*.5-60.,uW*.5,abs(p.x));
    c=vec3(.0118,.0110,.0112)*uIn*(1.+.6*smoothstep(60.,-10.,p.y)); c+=bev*(vec3(.0125,.0120,.0125)*uIn+uPass*(.055+.10*low+.035*side))+low*vec3(.0035,.0030,.0030); c=mix(c,vec3(.0022),gas*.92); c+=uPass*.012*low*exp(-max(p.y-740.,0.)/60.); }
  else if(uKd>2.5&&uKd<3.5){   // 两边的柱子往里斜，底下一溜台子，两块屏：速度表、线路图
    vec2 k=vec2(p.x/(1.+.050*(p.y-370.)/320.),p.y-368.); float d=rbox(k,vec2(uW*.5-13.,316.),74.),low=smoothstep(682.,692.,p.y),e=.8+uB*.6; a=smoothstep(-uB,uB,d);
    float gas=smoothstep(15.+uB*.7,8.-uB*.7,d); c=vec3(.0088,.0088,.0102)*uIn*g*(1.-.5*smoothstep(60.,0.,p.y)); c+=smoothstep(10.,24.,d)*smoothstep(60.,30.,d)*(vec3(.0060,.0060,.0068)*uIn+uPass*.05); c=mix(c,vec3(.0018,.0018,.0022),gas*.92);
    c=mix(c,(vec3(.0046,.0047,.0056)+vec3(.0085,.0088,.0105)*exp(-max(p.y-688.,0.)/9.))*uIn*g+uPass*.07*exp(-max(p.y-688.,0.)/26.),low*smoothstep(4.,12.,d));
    vec2 m=p-vec2(-124.,733.); float on=smoothstep(e,-e,rbox(m,vec2(55.,27.),5.))*uDash; m.y-=16.; float r=length(m),an=atan2(-m.y,m.x),nd=mix(2.75,.40,uSp),ring=exp(-sq((r-30.)/(1.0+uB*.42)))*smoothstep(-.12,.05,-m.y/30.),tick=.35+.65*smoothstep(.36,.12,abs(fract(an*3.6)-.5));
    c+=on*(vec3(.0026,.0054,.0072)+vec3(.060,.180,.205)*ring*tick*(an>nd?1.35:.35)+vec3(.36,.35,.30)*exp(-sq(r*sin(an-nd)/(1.0+uB*.42)))*smoothstep(4.,9.,r)*smoothstep(29.,24.,r)*step(0.,cos(an-nd)));
    m=p-vec2(120.,733.); on=smoothstep(e,-e,rbox(m,vec2(55.,27.),5.))*uDash; float ln=exp(-sq((m.y-2.)/(.9+uB*.4)))*smoothstep(48.,44.,abs(m.x)); c+=on*(vec3(.0034,.0070,.0062)+vec3(.06,.26,.13)*ln+vec3(.70,.55,.22)*exp(-dot(m-vec2(-44.+80.*uSp,2.),m-vec2(-44.+80.*uSp,2.))/(7.+uB*uB*.5))+vec3(.05,.10,.11)*exp(-sq((abs(m.y-2.)-12.)/(1.+uB*.4)))*step(.4,fract(m.x*.11))*smoothstep(46.,42.,abs(m.x)));
    c+=uDash*vec3(.36,.15,.03)*exp(-dot(p-vec2(-52.,722.),p-vec2(-52.,722.))/(5.+uB*uB*.7)); }
  else if(uKd>3.5&&uKd<4.5){   // 两块风挡，中间一根柱子；底下是遮光板，仪表在它下面
    float sl=(p.y-352.)*.045; vec2 l1=vec2(p.x+sl+(uW*.5-27.)*.5+15.,p.y-352.),l2=vec2(p.x+sl-(uW*.5+100.)*.5-22.,p.y-352.); float d=min(rbox(l1,vec2((uW*.5+87.)*.5,298.),44.),rbox(l2,vec2((uW*.5-56.)*.5+30.,298.),44.)),bow=652.+p.x*p.x*.00026,e=.8+uB*.6; d=max(d,p.y-bow+6.); a=smoothstep(-uB,uB,d);
    float gas=smoothstep(9.+uB*.7,4.-uB*.7,d); c=vec3(.0078,.0080,.0094)*uIn*g*(1.-.55*smoothstep(80.,0.,p.y)); c+=smoothstep(3.,9.,d)*vec3(.0040,.0044,.0058)*uIn; c=mix(c,vec3(.0016,.0017,.0022),gas*.9);
    float y=p.y-bow; c=mix(c,vec3(.0030,.0032,.0040)*uIn+vec3(.0150,.0170,.0230)*uIn*exp(-max(y,0.)/5.)+uPass*.05*exp(-max(y,0.)/16.),smoothstep(-2.,4.,y));
    float pan=smoothstep(30.,33.,y); vec2 w=vec2(fract((p.x+6.)/33.)*33.-16.5,y-18.); float strip=smoothstep(e,-e,rbox(w,vec2(10.,4.2),1.5)); c+=uDash*strip*vec3(.20,.100,.027)*(.18+.5*step(.35,fract(w.x*.21))*smoothstep(3.2,1.8,abs(w.y)));   // 遮光板上那一排小数字
    c=mix(c,vec3(.0052,.0054,.0064)*uIn,pan);
    vec2 m=vec2(p.x+129.,y-73.); float on=smoothstep(e,-e,rbox(m,vec2(48.,38.),4.))*uDash,sg=m.y-.06*m.x-2.; vec3 k=mix(vec3(.0075,.030,.062),vec3(.026,.0145,.0055),smoothstep(-e,e,sg))+vec3(.13,.13,.12)*(exp(-sq(sg/(.7+uB*.35)))+.6*exp(-sq((abs(fract(sg/9.)-.5)*9.-4.5)/(.7+uB*.3)))*smoothstep(13.,10.,abs(m.x))*smoothstep(24.,20.,abs(sg))); k=mix(k,vec3(.0050,.0060,.0070)+vec3(.055,.060,.060)*step(.5,fract(m.y*.16+uSp*3.))*smoothstep(44.,42.,abs(m.x)),smoothstep(32.,34.,abs(m.x))); c=mix(c,k*uDash,on);   // 地平仪：天蓝地褐，两边的刻度
    m=vec2(p.x+24.,y-73.); on=smoothstep(e,-e,rbox(m,vec2(48.,38.),4.))*uDash; vec2 u=m-vec2(0.,30.); float r=length(u),arc=exp(-sq((r-52.)/(.8+uB*.35)))+.5*exp(-sq((r-27.)/(.8+uB*.35))); k=vec3(.0026,.0040,.0050)+vec3(.11,.13,.125)*arc*step(.35,fract(atan2(u.y,u.x)*5.5))+vec3(.20,.035,.18)*exp(-sq((u.x+.16*u.y)/(.8+uB*.35)))*step(u.y,0.); c=mix(c,k,on);   // 航线图
    m=vec2(p.x-104.,y-73.); on=smoothstep(e,-e,rbox(m,vec2(58.,38.),4.))*uDash; u=vec2(abs(m.x)-27.,m.y+12.); r=length(u); k=vec3(.0026,.0044,.0042)+vec3(.045,.19,.085)*exp(-sq((r-15.)/(.9+uB*.35)))*step(-.4,-u.y/15.)+vec3(.12,.135,.125)*exp(-sq((abs(m.y-18.)-5.)/(.8+uB*.3)))*step(.45,fract(m.x*.09)); c=mix(c,k,on);   // 发动机
    vec2 ov=vec2(fract(p.x/19.)-.5,fract(p.y/17.)-.5),oc=vec2(floor(p.x/19.),floor(p.y/17.)); float hv=hash(oc+4.); c+=uDash*smoothstep(56.,44.,p.y)*step(.52,hv)*(hv>.86?vec3(.10,.34,.16):hv>.72?vec3(.42,.20,.04):vec3(.22,.23,.21))*exp(-dot(ov,ov)*(60./(1.+uB*.25)))*.6; }
  else { float dn=step(4.5,uKd); vec2 k=p-vec2(0.,mix(356.,404.,dn)),b=mix(vec2(min(140.,uW*.5-50.),206.),vec2(uW*.5-13.,366.),dn); float d=rbox(k,b,min(mix(126.,150.,dn),b.x)); a=smoothstep(-uB,uB,d);
    vec2 n=normalize(k/b); float l=dot(n,vec2(-.45,-.62)); float well=smoothstep(3.,14.,d)*smoothstep(54.+uB,38.,d),lip=exp(-sq((d-54.)/(5.+uB*.6)));
    c=vec3(.0122,.0122,.0138)*uIn*g*(1.-.40*smoothstep(300.,844.,p.y)); c=mix(c,vec3(.0100,.0105,.0130)*uIn*(1.+.9*max(-l,0.)*1.4)+uPass*max(-l+.35,0.)*.12,well); c+=lip*vec3(.0120,.0118,.0130)*uIn*(.45+max(l,0.)); c=mix(c,vec3(.0018,.0019,.0024),smoothstep(8.+uB*.4,2.,d));
    float y=356.-b.y+uShut,cut=smoothstep(uB*.7,-uB*.7,p.y-y),rim=exp(-sq((p.y-y+5.)/(4.+uB*.5))); vec3 sh=vec3(.0150,.0148,.0165)*uIn*g+rim*vec3(.012,.0125,.0150)*uIn; float in1=(1.-a)*(1.-dn); c=c*a+sh*in1*cut; a=a+in1*cut; return vec4(c+fire*a,a); }
  return vec4((c+fire)*a,a); }

@frag film wet noi
// 窗玻璃上那层水和雾（一直留着的一张图）：红的是外面有多少水，绿的是里面起了多少雾。雾从窗底下和两边起，中间是清楚的；对着玻璃吐一口，那儿就蒙一片
uniform float uDt,uT,uRain,uCap,uFog,uPuff; uniform vec2 uPc;
vec4 shade(vec2 p){ vec4 w=texture(wet,uv); float n=texture(noi,p*vec2(.0070,.0052)).g*.6+texture(noi,p*.021).b*.4;
  w.r+=min(uDt*uRain*(.055+.10*n),1.)*(uCap*(.35+1.3*n)-w.r);
  float low=smoothstep(570.,836.,p.y+90.*(n-.5)),side=smoothstep(uW*.5-86.,uW*.5+20.,abs(p.x)+50.*(n-.5))*smoothstep(60.,460.,p.y),room=uFog*min((.42+.34*n)*low+(.20+.26*n)*side,.72);
  w.g+=(room-w.g)*min(uDt*(w.g<room?.045:.11),1.); vec2 d=(p-uPc)/vec2(140.,150.); w.g=min(w.g+uPuff*uDt*.55*exp(-dot(d,d))*(.6+.8*n),1.); return w; }

@sprite wipe
// 在那张图上擦一下：l：从哪到哪；e：多粗、擦哪一层（x 水，y 雾）
vary vec2 q; flat vec2 pa,pb; flat vec4 k;
@vert
vec2 place(vec2 a){ pa=l.xy; pb=l.zw; k=e; vec2 d=pb-pa; float n=length(d)+1e-4; d/=n; q=(pa+pb)*.5+d*a.x*(n*.5+e.x)+vec2(-d.y,d.x)*a.y*e.x; return q; }
@pix
vec4 shade(){ vec2 d=pb-pa; float h=clamp(dot(q-pa,d)/max(dot(d,d),1e-4),0.,1.),v=smoothstep(k.x,k.x*.62,length(q-pa-d*h))*k.w; return vec4(v*k.y,v*k.z,0.,0.); }

@sprite drop
// 玻璃上的水珠：红绿是往哪折、折多少，蓝是边上暗多少，透明那一路是有没有
vary vec2 q; flat vec4 k;
@vert
vec2 place(vec2 a){ q=a; k=e; vec2 s=vec2(l.z,l.z*l.w); return l.xy+a*s; }
@pix
vec4 shade(){ float w=1.+.16*sin(atan2(q.y,q.x)*3.+k.x*6.)+.08*sin(atan2(q.y,q.x)*5.+k.x*17.); vec2 n=q*vec2(1.,1.-.18*q.y)*w; float r=length(n); if(r>1.) return vec4(0.);
  float a=smoothstep(1.,.86,r); return vec4(n*a,r*r*a,a); }

@frag glass src bl1 bl2 wet drp noi
// 隔着湿玻璃看出去：水多的地方化开，雾上是一片毛玻璃，每颗水珠里是颠倒的窗外
uniform float uC,uFlash; uniform vec3 uFog;
vec4 shade(vec2 p){ vec4 w=texture(wet,uv),d=texture(drp,uv); float r=clamp(w.r,0.,1.),f=clamp(w.g,0.,1.);
  vec2 run=(vec2(texture(noi,p*vec2(.0060,.0026)).g,texture(noi,p*vec2(.0052,.0030)+.4).g)-.5)*r*26.; vec2 q=U(p+run);
  vec3 a=texture(src,q).rgb,b=texture(bl1,q).rgb,c=texture(bl2,q).rgb; vec3 o=mix(a,b,smoothstep(.02,.45,r)); o=mix(o,c,smoothstep(.30,1.,r)*.65);
  o=mix(o,c*.92+b*.10,smoothstep(.05,.55,f)); o+=(uFog*(1.+5.*uFlash)+c*.35)*f*(.75+.4*texture(noi,p*.0090).r);
  if(d.a>.02){ vec2 n=d.rg/max(d.a,.05); vec3 t=texture(bl1,U(clamp(p-n*vec2(118.,150.)-vec2(0.,26.),vec2(-uW*.5,20.),vec2(uW*.5,824.)))).rgb*1.25; float e=d.b/max(d.a,.05); t*=1.-.72*smoothstep(.45,1.,e); t+=vec3(.60,.55,.52)*smoothstep(.34,.10,length(n-vec2(-.34,-.40)))*.10+c*.9*smoothstep(.55,.92,e)*smoothstep(.2,.9,n.y); o=mix(o,t,d.a); }
  return vec4(o,1.); }

@part carry
uniform vec4 uG; uniform float uDt,uT;
vec2 cub(vec2 st){ vec2 n=uG.xy,x=st*n-.5,f=fract(x); x-=f; vec2 w0=(1.-f)*(1.-f)*(1.-f)/6.,w1=(4.-6.*f*f+3.*f*f*f)/6.,w3=f*f*f/6.,w2=1.-w0-w1-w3,g0=w0+w1,g1=w2+w3,h0=(x-.5+w1/g0)/n,h1=(x+1.5+w3/g1)/n;
  return (texture(air,vec2(h0.x,h0.y)).xy*g0.x+texture(air,vec2(h1.x,h0.y)).xy*g1.x)*g0.y+(texture(air,vec2(h0.x,h1.y)).xy*g0.x+texture(air,vec2(h1.x,h1.y)).xy*g1.x)*g1.y; }
float psi(vec2 z){ return texture(noi,z*.0019+vec2(uT*.012,0.)).r*2100.+texture(noi,z*.0015-vec2(uT*.008,uT*.013)).g*560.; }
vec2 vel(vec2 p){ vec2 v=cub((p-uG.zw)/(uG.xy*8.)); float k=clamp(length(v)/90.,0.,1.),e=2.; vec2 q=p+vec2(0.,uT*30.);
  float a=psi(q+vec2(e,0.)),b=psi(q-vec2(e,0.)),c=psi(q+vec2(0.,e)),d=psi(q-vec2(0.,e));
  return v+vec2(c-d,b-a)*(1.+3.2*k)/(2.*e)+vec2(7.+9.*sin(uT*.23),-24.); }

@frag go src air noi
%carry%
vec4 shade(vec2 p){ vec2 q=U(p-vel(p)*uDt); return (q.y<0.||q.y>1.||q.x<0.||q.x>1.)?vec4(0.):texture(src,q); }

@frag fix src fwd bak air noi
// 吐出来的烟：一张跟着气流走的浓淡图。来回各走一遍，把走糊的那一点补回来
%carry%
uniform vec4 uM; uniform float uK; uniform vec2 uRes;
vec4 shade(vec2 p){ vec2 v=vel(p),q=U(p-v*uDt),t=1./uRes; float c=texture(fwd,uv).r+.5*(texture(src,uv).r-texture(bak,uv).r);
  vec2 b=(floor(q*uRes-.5)+.5)*t; float a0=texture(src,b).r,a1=texture(src,b+vec2(t.x,0.)).r,a2=texture(src,b+vec2(0.,t.y)).r,a3=texture(src,b+t).r;
  c=clamp(c,min(min(a0,a1),min(a2,a3)),max(max(a0,a1),max(a2,a3)));
  float s=smoothstep(82.,108.,uM.z);   // 吐得宽的那一口慢慢漫开：边上化得快，不然顶上是一条撕开的硬边
  vec2 h=t*(1.5+1.3*s); float av=.25*(texture(fwd,uv+vec2(h.x,0.)).r+texture(fwd,uv-vec2(h.x,0.)).r+texture(fwd,uv+vec2(0.,h.y)).r+texture(fwd,uv-vec2(0.,h.y)).r); c=mix(c,av,.22+.6*s);
  if(q.y<0.||q.y>1.||q.x<0.||q.x>1.) c=0.;
  c*=uK*(1.-min(1.,uDt*(2.2*smoothstep(150.,0.,p.y)+1.6*smoothstep(uW*.5-46.,uW*.5,abs(p.x)))));   // 靠近上头和两边的化得快：外头飘进来的干净空气才不会撕出一块块黑口子
  vec2 d=(p-uM.xy)/uM.z; float n=texture(noi,vec2(p.x*.0030+uT*.11,p.y*.0022+uT*.19)).r;
  c=max(c-.018*uDt,0.)+uM.w*exp(-dot(d,d)*1.6)*(.45+1.2*smoothstep(.30,.70,n))*uDt; return vec4(c,0.,0.,1.); }

@frag lit den bgs
// 把烟照亮：烟头从里头照，窗外的灯从后头透过来，天光从左上来；浓的地方自己挡自己
uniform vec4 uE,uFl; uniform vec3 uFc,uSm,uSky; uniform float uRb,uT;
float D(vec2 p){ return texture(den,U(p)).r; }
float march(vec2 p,vec2 to,float n){ vec2 s=to/n; float a=0.; for(float i=.6;i<n;i++) a+=D(p+s*i); return a*length(s); }
vec4 shade(vec2 p){ float d=D(p); if(d<.0015) return vec4(0.);
  vec2 g=vec2(D(p+vec2(3.,0.))-D(p-vec2(3.,0.)),D(p+vec2(0.,3.))-D(p-vec2(0.,3.)));
  float a=1.-exp(-d*1.7);
  vec3 L=uSky*exp(-march(p,vec2(-46.,-62.),6.)*.022)*(1.+clamp(dot(g,vec2(.6,.8))*1.5,-.4,.5));
  L+=texture(bgs,U(p)).rgb*.95+uSky*vec3(.61,.43,.31)+vec3(.020,.012,.006)*smoothstep(250.,520.,p.y);
  vec2 e=uE.xy-p; float r=length(e); L+=vec3(1.,.36,.10)*uE.z*exp(-march(p,e*min(1.,80./r),6.)*.030)/(1.+r*r/(uE.w*uE.w));
  e=uFl.xy-p; r=length(e); L+=uFc*uFl.z*exp(-march(p,e*min(1.,90./r),5.)*.026)/(1.+r*r/9000.);
  vec3 tint=uSm; if(uRb>.01) tint=mix(tint,1.35*(.58+.42*cos(TAU*(p.y*.0024+p.x*.0007-uT*.07)+vec3(0.,2.1,4.2))),uRb);
  return vec4(L*tint*a*.92,a*.90); }

@mesh wisp
// 烟头那缕细烟：一根一根的细丝，挤在一起的地方自然就亮；越老越粗越淡
vary vec2 q;
@vert
vec2 place(){ q=l.zw; return l.xy; }
@pix
vec4 shade(){ float d=q.x*q.x; return vec4(q.y*max(exp(-d*3.)-.05,0.),0.,0.,0.); }

@sprite puff noi
// 吐的烟：一团一团各自翻着、慢慢撑大，叠在一起就有了厚薄
vary vec2 q,r; flat vec4 f;
@vert
vec2 place(vec2 a){ q=a; float c=cos(l.w),s=sin(l.w); r=vec2(a.x*c-a.y*s,a.x*s+a.y*c); f=e; return l.xy+a*l.z; }
@pix
vec4 shade(){ float d=length(q); if(d>1.) return vec4(0.);
  float n=texture(noi,r*.080+f.yz+f.w*.0075).r*.52+texture(noi,r*.058+f.zy*1.7-f.w*.005).g*.32+texture(noi,r*.047+f.yz*2.3+f.w*.004).b*.16;
  return vec4(smoothstep(.22,1.10,(1.-d)*1.20+(n-.5)*2.1*smoothstep(1.,.55,d))*f.x,0.,0.,0.); }

@frag copy src
uniform float uK;
vec4 shade(vec2 p){ return vec4(texture(src,uv).r*uK,0.,0.,0.); }

@frag cig noi skin mat
// 烟：光线一步一步走到纸面上，看碰上的是纸、焦边、火还是灰。uR 多粗，uLen 整根多长，uCut 嘴那头再往外画多长（平常伸到画面外头去），uPx 画面上一个点多大（打火机那边正好反过来：一个单位多少个点）；uKi：x 茄衣，y 手卷；uFill：屋里从身后来的一点光，没点着、整根摆在眼前的时候靠它看得清；uCap：爆珠离嘴多远，捏破了几成
uniform vec3 uTip,uAx,uU,uV,uFl,uFc,uRim,uKey,uFill,uKi; uniform vec2 uCap; uniform float uR,uLen,uAsh,uDraw,uHeat,uLit,uBase,uFI,uT,uPx,uWm,uCut;
float LD;
vec4 nz(vec2 c,float k){ return textureLod(noi,c,max(LD+log2(k),0.)); }
float ashR(float u,float s){ float g=uR/.40; vec4 a=textureLod(noi,vec2(u,s*.42),0.),b=textureLod(noi,vec2(u*2.,s*.8+.3),0.);
  float k=(a.r-.5)*.10+(a.g-.5)*.085+(b.b-.5)*.03, t=smoothstep(uAsh-.42,uAsh+.05,s);
  return uR*.95+g*(k*smoothstep(-.02,.16,s)+sin(s*31.+a.r*7.)*.005-t*t*.22); }
float map(vec3 p,out float s,out float u){ vec3 q=p-uTip; s=dot(q,uAx); vec3 r=q-s*uAx;
  r-=uV*.05*uAsh*smoothstep(.3,2.,max(s,0.)); float x=dot(r,uU),y=dot(r,uV),h=length(vec2(x,y)); u=atan2(y,x)/TAU;
  s-=((textureLod(noi,vec2(u,.37),0.).r-.5)*.24+(textureLod(noi,vec2(u,.77),0.).g-.5)*.10)*uLit*uR/.40;
  float R=uR; if(uKi.x+uKi.y>.5) R+=((textureLod(noi,vec2(u*2.,s*.10),0.).g-.5)*.035*uKi.x+(textureLod(noi,vec2(u,s*.16+.4),0.).r-.5)*.06*uKi.y)*smoothstep(-.1,-.5,s);
  float d=h-(s<0.?R:min(uR*1.02,ashR(u,s))); return max(d,s-max(uAsh,.012)); }
vec3 bb(float x){ x=max(x,0.); return vec3(x,.27*pow(x,1.32),.030*pow(x,1.75)); }
vec4 shade(vec2 p){ vec3 d=normalize(vec3(p.x,p.y-422.,F)); LD=0.;
  float dv=dot(d,uAx),mv=-dot(uTip,uAx); vec3 dp=d-uAx*dv,mp=-uTip-uAx*mv; float A=dot(dp,dp),B=dot(dp,mp),Rb=uR*1.10,C=dot(mp,mp)-Rb*Rb,q=B*B-A*C,edge=B*B-A*(dot(mp,mp)-uR*uR),fe=max(fwidth(edge),1e-7);   // 相邻两点的差要在头一个 return 之前算好
  if(q<0.) return vec4(0.); q=sqrt(q); float t=(-B-q)/A,t1=(-B+q)/A,s=0.,u=0.,m=1.,mc=1e3,tm=t,cov=1.;
  for(int i=0;i<36;i++){ m=map(d*t,s,u); if(m<mc*t){ mc=m/t; tm=t; } if(m<.0022||t>t1) break; t+=m*.8; }
  if(m>.02||t>t1){ cov=1.-mc*F/uPx; if(cov<.02) return vec4(0.); t=tm; m=map(d*t,s,u); }   // 擦着边过去的：照离得多近算盖住几成
  float end=(dot(d*t-uTip,uAx)+uBase+uCut)/(t/F*uPx); if(t<2.||end<-.5) return vec4(0.);
  vec3 x=d*t,n,q0=x-uTip; float s0=dot(q0,uAx); n=normalize(q0-s0*uAx); float fr=max(1.+dot(n,d),0.);
  if(s<0.&&uKi.x+uKi.y<.5) cov=clamp(edge/fe+.5,0.,1.);
  cov*=clamp(end+.5,0.,1.);   // 整根露着的时候，滤嘴那头切齐，边上不起锯齿
  if(s>0.||uKi.x+uKi.y>.5){ float a,b,k=.012,m0=map(x,a,b); n=normalize(vec3(map(x+vec3(k,0.,0.),a,b),map(x+vec3(0.,k,0.),a,b),map(x+vec3(0.,0.,k),a,b))-m0+1e-6); if(dot(n,d)>0.) n=normalize(n-d*dot(n,d)*1.02); if(s>0.){ float nv=max(-dot(n,d),0.); fr=1.3*(1.-nv)*smoothstep(0.,.42,nv); } }   // 灰的褶子快要背过去的那一线不勾边：不到一个点宽，看着像刻出来的白线
  LD=log2(max(256.*t/F*uPx/max(sqrt(1.-dv*dv),.25),1e-3)); fr=fr*fr*fr;
  float lap=s0+uBase; // 从嘴那头量过来
  vec2 sk=vec2(.75-u,clamp(lap/uLen,.003,.997)); vec4 mt=textureLod(mat,sk,LD); vec3 ink=lin(textureLod(skin,sk,LD).rgb);
  vec4 k=nz(vec2(u*2.,s0*.55),.55); float line=.5+.5*cos(s0*TAU/.088)*smoothstep(1.5,.2,LD-3.);
  vec3 alb=ink*(.90+.10*k.b+.05*k.g)*mix(1.,.972+.028*line,1.-uKi.x);
  if(uKi.x>.5){ vec4 f=nz(vec2(u*1.5+s0*.16,s0*.24-u*.5),.24),g=nz(vec2(u*4.+s0*.4,s0*.10),.4); float v=1.-abs(2.*f.g-1.); alb=mix(alb,ink,mt.b)*mix(.62+.62*f.r+.25*(g.b-.5)+.20*smoothstep(.90,1.,v),1.,mt.b); }   // 茄衣：一根根的叶脉
  if(uKi.y>.5){ vec4 f=nz(vec2(u*5.,s0*.8),1.2); alb=mix(alb,alb*vec3(.72,.58,.40),smoothstep(.48,.68,f.g)*.42*(1.-mt.b)*step(-uBase+2.0,s0)); }   // 手卷的薄纸透出烟丝
  if(mt.g>.01){ vec4 f=nz(vec2(u*3.,s0*.9),.9); vec3 ck=ink*mix(.80,1.30,smoothstep(.52,.66,f.b)); ck*=.9+.2*f.g; alb=mix(alb,ck,mt.g); }   // 水松纸的斑
  if(uCap.y>.001){ vec2 w=vec2((u-.25)*TAU*uR,lap-uCap.x); float q=length(w*vec2(1.,.45))+(k.g-.5)*.20+(k.r-.5)*.14; vec3 wt=vec3(.055,.21,.135)+alb*vec3(.10,.34,.24); alb=mix(alb,wt,smoothstep(.10+.30*uCap.y,.04,q)*.92*uCap.y); }   // 爆珠破了：洇开一小片
  vec3 em=vec3(0.); float glow=uHeat;
  if(s<0.){ float c1=smoothstep(-.42,-.08,s+(k.r-.5)*.16)*uLit,c2=smoothstep(-.13,-.015,s+(k.g-.5)*.08)*uLit;
    alb*=mix(vec3(1.),vec3(.40,.21,.095),c1*c1); alb*=1.-.94*c2;
    em+=vec3(1.,.25,.040)*exp(vec3(s)/vec3(.62,.30,.16))*glow*(.34+.62*uDraw)*(1.-.75*c2)*(.8+.4*k.g)*uLit*clamp(dot(ink,vec3(.45,.45,.1))*2.2,.12,1.);
    float ed=exp(-sq(s/(.024+.03*uDraw))); em+=bb(ed*(.5+1.2*k.b)*(1.0+1.5*uDraw)*glow)*uLit;
  } else { vec4 a=nz(vec2(u,s*.42),.42),b=nz(vec2(u*2.,s*.8+.3),.8),c=nz(vec2(u*3.,s*1.6+.6),1.6);
    float h=clamp((a.r-.3)*.8+(a.g-.5)*.9+(b.b-.5)*.8+.25,0.,1.), old=smoothstep(.02,.55,s);
    alb=mix(vec3(.045,.042,.040),mix(vec3(.22,.21,.205),vec3(.66,.645,.62),h),.18+.82*old);
    float rg=1.-abs(2.*a.g-1.),r2=1.-abs(2.*c.g-1.); float cr=smoothstep(.80,.985,rg)*.8+smoothstep(.84,.99,r2)*.55;
    alb*=1.-.5*cr*(1.-.4*old);
    float reach=.11+.15*uDraw, hot=exp(-s/reach);
    float fl=.86+.14*sin(uT*9.+a.r*30.)+.10*sin(uT*23.+a.g*40.);
    em+=bb(hot*(.10+1.05*cr+.80*smoothstep(.42,.72,b.g)*(.4+.6*a.g)+uDraw*.16)*(1.0+1.35*uDraw)*glow*fl)*uLit; mt=vec4(0.); }
  if(uLit<.5){ float c=smoothstep(-.02,.0,s); alb=mix(alb,vec3(.30,.17,.07)*(.5+k.b),c*step(.0,s)); }
  // 光：背后的窗外勾边，左上一点天光，屋里几乎没有光；火和烟头是两盏真的灯
  float up=-n.y*.5+.5; vec3 L=mix(vec3(.006,.005,.006),vec3(.012,.0135,.020),up)+uKey*max(dot(n,normalize(vec3(-.74,-.60,-.28))),0.)+uFill*max(dot(n,normalize(vec3(-.66,-.20,-.72))),0.);
  L+=uRim*fr*.95;
  vec3 l=uFl-x; float ll=dot(l,l),nl=max(dot(n,l/sqrt(ll)),0.); L+=uFc*uFI*(nl*.85+.15)/(.35+ll*.42)*2.6;
  vec3 h2=normalize(l/sqrt(ll)-d); float sp=uFI*pow(max(dot(n,h2),0.),24.)/(.35+ll*.42)*2.2;
  l=uTip+uAx*.35-x; ll=dot(l,l); if(s<0.) L+=vec3(1.,.34,.09)*glow*(.10+.75*uDraw)*uLit/(.12+ll*1.1)*.34;
  vec3 c=alb*L*mix(.62,1.,max(uLit,min(uFI,1.)));
  if(mt.r>.01){ vec3 r=reflect(d,n); float sh=exp(-sq((r.y+.25)/.22))*.42+exp(-sq((r.x-.35)/.16))*.30; c=mix(c,ink*(uRim*(sh+fr)+uKey*(.5+sh)*1.6+L*.35)+uFc*ink*sp*1.4,mt.r); }   // 烫金：反光，不是颜色
  else c+=uFc*sp*.05*uWm;
  cov*=cov;   // 纸比画面最亮的还亮，照盖住几成来淡的话，边上还是一格一格的
  return vec4((c+em)*cov,cov); }

@frag soft src
// 只虚近处：离焦点越远越虚，嘴边那一截最虚
uniform vec3 uA,uB; uniform float uFz,uK,uNear,uR;
vec4 shade(vec2 p){ vec2 b=uB.xy-uA.xy; float t=dot(p-uA.xy,b)/dot(b,b),z=mix(uA.z,uB.z,t),r=clamp(abs(z-uFz)*uK+uNear,0.,30.);
  if(abs((p.x-uA.x)*b.y-(p.y-uA.y)*b.x)/length(b)>uR*1.18*z*F+r||t<-.75) return vec4(0.);
  if(r<.8) return texture(src,uv); vec4 s=vec4(0.); float a0=hash(FC)*TAU;
  for(float i=0.;i<44.;i++){ float a=i*2.399963+a0,q=sqrt((i+.5)/44.)*r; s+=texture(src,U(p+q*vec2(cos(a),sin(a)))); } return s/44.; }

@frag stuff noi skin mat
// 打火机的料子，换款的时候算一遍存着。uWay 0：颜色和高低（厘米）；1：金属几成、糙几成。uKd 哪一种，uSz 绕一圈多长、多高，uC0、uC1、uC2 它的三样颜色，uTop 盖子多高。
// skin、mat 是外皮上画的（颜色、花纹、字、照片）：光面的整张都是它，别的料子只在印了东西的地方盖上去
uniform float uKd,uWay,uTop; uniform vec2 uSz; uniform vec3 uC0,uC1,uC2;
vec3 gC; float gH,gK,gR;
float wr(float x,float n){ return x-n*floor(x/n); }
vec2 two(vec2 p){ return vec2(hash(p+3.1),hash(p.yx+vec2(41.7,9.2))); }
// 横着每 n 格接上的噪声；几层叠起来的（k 层）
float vn(vec2 p,float n){ vec2 i=floor(p),f=p-i; f=f*f*f*(f*(f*6.-15.)+10.); float a=hash(vec2(wr(i.x,n),i.y)),b=hash(vec2(wr(i.x+1.,n),i.y)),c=hash(vec2(wr(i.x,n),i.y+1.)),d=hash(vec2(wr(i.x+1.,n),i.y+1.)); return mix(mix(a,b,f.x),mix(c,d,f.x),f.y); }
float fb(vec2 p,float n,int k){ float s=0.,a=.5,m=0.; for(int i=0;i<k;i++){ s+=a*vn(p,n); m+=a; p=p*2.+vec2(0.,7.3); n*=2.; a*=.5; } return s/m; }
// 一格一粒的碎块：x 离最近的那一粒多远，y 离块的边多远；id 是哪一粒，at 从那一粒指过来
vec2 cell(vec2 p,float n,float j,out vec2 id,out vec2 at){ vec2 i=floor(p),f=p-i,w=vec2(0.),o=vec2(0.); float a=9.,b=9.; id=vec2(0.);
  for(int y=-1;y<2;y++) for(int x=-1;x<2;x++){ vec2 g=vec2(float(x),float(y)),c=vec2(wr(i.x+g.x,n),i.y+g.y),r=g+.5+(two(c)-.5)*j-f; float d=dot(r,r); if(d<a){ a=d; w=r; o=g; id=c; } }
  for(int y=-2;y<3;y++) for(int x=-2;x<3;x++){ vec2 g=o+vec2(float(x),float(y)),c=vec2(wr(i.x+g.x,n),i.y+g.y),r=g+.5+(two(c)-.5)*j-f,e=r-w; if(dot(e,e)>1e-5) b=min(b,dot(.5*(w+r),normalize(e))); }
  at=-w; return vec2(sqrt(a),b); }
// 一道道划痕
float hair(vec2 q,float a,float k,float s){ vec2 d=vec2(cos(a),sin(a)); float u=dot(q,d),v=dot(q,vec2(-d.y,d.x))*k+3.*vn(vec2(u*.6,s),64.),i=floor(v),h=hash(vec2(i,s)),c=(hash(vec2(i,s+5.))-.5)*7.; return step(.84,h)*smoothstep(.5,.1,abs(v-i-.5))*smoothstep(1.6*h,.2,abs(u-c)); }
// 离正面那块板的边多远（盖子一块、机身一块），里头是负的
float panel(vec2 q,float in1){ float h1=(uSz.y-uTop)*.5; return min(rbox(vec2(q.x,q.y-uTop*.5),vec2(1.9-in1,uTop*.5-in1*.8),.20),rbox(vec2(q.x,q.y-uTop-h1),vec2(1.9-in1,h1-in1*.8),.20)); }

void steel(vec2 q,vec2 t){ float s=fb(t*vec2(5.,6.)+1.3,5.,5),k=fb(vec2(t.x*46.,t.y*9.)+5.1,46.,4),w=fb(t*vec2(3.,2.6)+9.,3.,6),g=vn(vec2(t.x*520.,q.y*1.3),520.);
  float worn=smoothstep(.46,.60,w*.7+k*.3),scuff=smoothstep(.50,.66,s*.6+k*.4); gK=1.; gC=mix(uC0,uC1,.55*worn+.25*scuff)*(.86+.22*k+.10*g); gR=.17+.10*g+.17*worn+.20*scuff;
  gH=-.0007*(hair(q,.5,22.,1.)+hair(q,1.1,30.,2.)+hair(q,-.7,19.,3.)+hair(q,1.7,38.,4.))+.0004*g; }
void film(vec2 q,vec2 t){ float e=panel(q,.15),i=smoothstep(.03,-.05,e); gK=1.; gC=mix(uC1,uC0,i); gR=mix(.12,.30,i); gH=-.035*i+i*(.0010*vn(vec2(t.x*760.,q.y*1.6),760.)); }
// 一片鳞：d 从根上量起，y 往尖那头，像屋顶一样两边斜下去。x：高出多少（负的是不在这一片里）；y：离边多近
vec2 plate(vec2 d,float L,float W,float up){ float v=d.y/L; if(v<0.||v>1.) return vec2(-1.,0.); float w=W*min(.55+v*1.1,pow(1.-v,.82)*1.62),x=abs(d.x)/max(w,.001); if(x>1.) return vec2(-1.,0.);
  return vec2(.010+up*(.18+.82*v)*(1.-.66*x)-up*.10*sq(1.-v),min((1.-x)*w,(1.-v)*L*.6)); }
void dragon(vec2 q,vec2 t){ float X=abs(q.x),h=0.,edge=0.,g=0.,tone=.5; vec2 at=vec2(0.); float a=.70,b=.47; vec2 i0=floor(vec2(X/a,(q.y+.34*X)/b));
  for(int j=-4;j<2;j++) for(int i=-1;i<3;i++){ float r=i0.y+float(j),c=i0.x+float(i)+.5*wr(r,2.); if(c<.4) continue; vec2 k=two(vec2(c,r)*1.7+.3),o=vec2(c*a+(k.x-.5)*.12,r*b+(k.y-.5)*.12); vec2 d=vec2(X,q.y+.34*o.x)-o; float th=.20+.22*o.x+(k.x-.5)*.30,cs=cos(th),sn=sin(th); d=vec2(cs*d.x-sn*d.y,sn*d.x+cs*d.y);
    float z=.84+.34*k.y; vec2 m=plate(d,1.06*z,.41*z,.150+.05*k.x); if(m.x>h){ h=m.x; edge=m.y; at=d; tone=k.x; g=d.x/z; } }
  for(int j=-2;j<1;j++){ float s=.86,r=floor(q.y/s)+float(j); vec2 d=vec2(q.x,q.y-r*s+.30),m=plate(d,1.36,.44,.215); if(m.x>h){ h=m.x; edge=m.y; at=d; tone=.62; g=d.x; } }
  float line=.5*vn(vec2(g*34.+20.,at.y*2.2+tone*30.),4096.)+.5*vn(vec2(g*90.+70.,at.y*3.+tone*60.),4096.),wear=smoothstep(.045,.0,edge),mid=exp(-abs(at.x)*38.);
  gH=h+.0075*(line-.5)+.004*(fb(t*vec2(40.,48.),40.,3)-.5); gC=mix(uC0*(.45+.55*tone),uC1,clamp(wear*.55+mid*.75,0.,1.)*(.4+.6*line))*(.62+.62*line); gK=.35+.35*wear; gR=.46+.16*(1.-line)-.14*wear; }
// 一丛：中间高，往外岔开几瓣；v 是这一丛的号
float tuft(vec2 p,float n,float j,out float v){ vec2 id,at,c=cell(p,n,j,id,at); v=hash(id+7.7); float a=atan2(at.y,at.x)+v*6.28,m=5.+floor(v*5.); return max(1.-c.x*1.15,0.)*(.55+.45*(.5+.5*cos(a*m)))+.10*smoothstep(.0,.3,c.y); }
void moss(vec2 q,vec2 t){ float big=fb(t*vec2(6.,7.3)+2.2,6.,4),k=fb(t*vec2(13.,16.)+4.,13.,3),v1,v2,v3; vec2 s=t+.006*vec2(vn(t*vec2(60.,72.),60.),vn(t*vec2(60.,72.)+31.,60.));
  float a=tuft(s*vec2(19.,23.),19.,.95,v1),b=tuft(s*vec2(43.,52.)+.4,43.,.95,v2),c=tuft(s*vec2(97.,118.)+.2,97.,.95,v3),kind=smoothstep(.47,.60,k*.6+big*.4);
  float hill=smoothstep(.28,.72,big); gH=.13*hill+mix(.018*a+.040*b+.024*c,.085*a+.030*b+.012*c,kind); float lit=clamp(mix(b*.55+c*.55,a*.75+b*.40,kind),0.,1.);
  vec3 deep=uC1*.10,leaf=mix(uC1,uC0,kind*.75+.25*v2),tip=mix(uC0*1.2,uC2,kind*(.4+.6*v1)); gC=mix(deep,leaf,smoothstep(.08,.46,lit)); gC=mix(gC,tip,smoothstep(.46,.98,lit)*(.20+.70*hill)); gC*=.42+.50*hill; gC=mix(gC,vec3(.10,.055,.025),smoothstep(.93,.98,v3)*.6); gK=0.; gR=.92; }
void resin(vec2 q,vec2 t){ vec2 p=vec2(t.x*3.,t.y*3.4),a=vec2(vn(p+1.7,3.),vn(p+vec2(8.3,2.9),3.)),b=vec2(vn(p+2.9*a+vec2(0.,4.),3.),vn(p+2.9*a+vec2(5.1,9.),3.)),c=p+2.5*b; float f=vn(c+3.,3.),g=vn(c*2.+vec2(1.,6.),6.),w=vn(p*2.+3.6*b+7.,6.);
  float u=t.y*.55+(f-.5)*1.25+(a.x-.5)*.55+.22,k=smoothstep(.40,.62,b.y+.25*(g-.5)); vec3 col=mix(uC0*(.45+.9*w),uC2*(.60+.55*w),smoothstep(.40,.60,u)); col=mix(col,uC1*(.55+.65*g),k*smoothstep(.95,.60,abs(u-.5)*2.)); col=mix(col,uC0*uC0*.6,smoothstep(.62,.86,g)*smoothstep(.62,.40,u)*.7);
  float s=exp(-sq((f-.50)/(.012+.050*sq(a.y))))*.8+exp(-sq((w-.57)/(.010+.050*sq(a.x))))*.5; col=mix(col*(.45+.75*w),vec3(.95,.93,.88),clamp(s*.62,0.,.80)*smoothstep(.30,.62,a.y)); gC=col*.80; gH=.150*f+.075*g+.055*w-.10; gK=0.; gR=.05; }
void lava(vec2 q,vec2 t){ vec2 id,at,i2,a2,s=t+.020*vec2(fb(t*vec2(14.,17.),14.,3)-.5,fb(t*vec2(14.,17.)+9.,14.,3)-.5); vec2 c=cell(s*vec2(6.,7.3),6.,.95,id,at),e=cell(s*vec2(17.,20.6)+.3,17.,.9,i2,a2); float r=fb(t*vec2(26.,32.),26.,5),k=hash(id+2.);
  float big=smoothstep(.02*k,.13+.14*k*k,c.y+.05*(r-.5)),fine=mix(1.,smoothstep(.0,.12,e.y),.55*step(.45,hash(id+9.))); gH=.085*pow(big,.6)*(.7+.5*k)+.030*(r-.5)*big+.016*fine*big-.018; gC=mix(uC0,uC1,smoothstep(.46,.74,r)*.8)*(.6+.8*r); gK=0.; gR=.80-.25*smoothstep(.55,.75,r); }
void hammer(vec2 q,vec2 t){ vec2 p=t*vec2(8.,9.8),i=floor(p),f=p-i; float o=0.; for(int y=-2;y<3;y++) for(int x=-2;x<3;x++){ vec2 g=vec2(float(x),float(y)),c=vec2(wr(i.x+g.x,8.),i.y+g.y),k=two(c),r=g+.5+(k-.5)*.95-f; o+=exp(-22.*(dot(r,r)*(.75+.5*hash(c+5.))+.10*k.x)); }
  float k=fb(t*vec2(9.,11.),9.,4); gH=-log(o)/22.*.115+.02; gK=1.; gC=mix(uC0,uC1,smoothstep(.44,.72,k)*.45+.30*smoothstep(.055,.085,gH)); gR=.12+.20*smoothstep(.40,.68,k); gH+=.0007*vn(t*vec2(300.,366.),300.); }
void folded(vec2 q,vec2 t){ vec2 p=vec2(t.x*2.,t.y*4.4),a=vec2(fb(p,2.,3),fb(p+vec2(3.3,7.7),2.,3)); float f=fb(p+2.1*(a-.5),2.,3)*17.+q.y*.8,s=.5+.5*sin(f*TAU),n=vn(vec2(t.x*180.,q.y*9.),180.); s=smoothstep(.12,.88,s+(n-.5)*.25); gK=1.; gC=mix(uC1,uC0,s); gR=mix(.40,.20,s); gH=.0055*s+.0008*n; }
void ice(vec2 q,vec2 t){ vec2 id,at,i2,a2,c=cell(t*vec2(6.,7.3),6.,.98,id,at),e=cell(t*vec2(3.,3.66)+.37,3.,.98,i2,a2); vec2 tl=two(id+4.)-.5,t2=two(i2+8.)-.5; float n=fb(t*vec2(11.,13.4),11.,5),d=fb(t*vec2(4.,5.)+3.,4.,4);
  gH=.07+dot(at,tl)*.20+dot(a2,t2)*.16+.002*n; float vein=exp(-sq(c.y/.010))*.40+exp(-sq(e.y/.011))*.65+.14*exp(-sq(e.y/.07)),tone=clamp(.42+.75*(tl.x-tl.y)+.55*(t2.x-t2.y)+.9*(d-.5),0.,1.); gC=mix(uC1*(.35+.65*n),uC0,tone*tone*(3.-2.*tone)); gC=mix(gC,uC2,clamp(vein*(.35+.65*n)+smoothstep(.62,.82,n)*.35*tone,0.,.9)); gK=0.; gR=.05+.22*clamp(vein,0.,1.); }
void mended(vec2 q,vec2 t){ vec2 id,at,s=t+.035*vec2(fb(t*vec2(7.,8.5),7.,4)-.5,fb(t*vec2(7.,8.5)+5.,7.,4)-.5); vec2 c=cell(s*vec2(4.,4.6)+vec2(.2,.35),4.,.98,id,at); float n=fb(t*vec2(12.,14.6),12.,4),w=(.014+.075*n*n)*smoothstep(.26,.44,vn(t*vec2(7.,8.5)+3.,7.))+.001,e=c.y,v=smoothstep(w,w*.72,e),k=fb(t*vec2(30.,36.),30.,4);
  gH=v*.040*sqrt(max(1.-sq(e/w),0.)); gK=v; gC=mix(uC0*(.75+.5*n),uC1*(.80+.40*k),v); gR=mix(.05,.20+.12*k,v); }
void dew(vec2 q,vec2 t){ float h=0.; vec3 col=uC0*(.7+.6*fb(t*vec2(4.,5.),4.,4)); for(int l=0;l<4;l++){ float n=l==0?5.:l==1?9.:l==2?19.:41.,z=n/uSz.x,k0=float(l); vec2 p=t*vec2(n,uSz.y*z)+vec2(.0,3.7*k0),i=floor(p),f=p-i;
    for(int y=-1;y<2;y++) for(int x=-1;x<2;x++){ vec2 g=vec2(float(x),float(y)),c=vec2(wr(i.x+g.x,n),i.y+g.y),at=f-g-.5-(two(c+k0*5.)-.5)*.70; float r=(.13+.31*sq(hash(c+k0*13.+2.)))*step(hash(c+k0*7.+.5),l<1?.80:l<2?.66:l<3?.52:.40); if(r<.05) continue; at.y*=.90+.20*hash(c+6.); float d=length(at)/r; if(d>1.) continue;
      float k=r/z*.62*sqrt(1.-d*d)*(1.-.12*at.y/r); if(k<h) continue; h=k; vec2 e=at/r; vec3 in1=mix(uC0*.35,uC1,smoothstep(-.5,.95,e.y))+uC2*exp(-dot(e-vec2(.25,.42),e-vec2(.25,.42))*9.)*1.2; col=mix(in1,uC0*.25,smoothstep(.80,1.,d)*.8); } }
  gH=h; gC=col; gK=0.; gR=.035; }
// 一层压一层的海浪纹：金的线鼓起来，中间是漆
void waves(vec2 q,vec2 t){ float n=4.,w=uSz.x/n,X=q.x/w,best=0.,tone=0.; float R=.5,row=.25; vec2 p=vec2(X,q.y/w); float r0=floor(p.y/row); float d=9.; for(int j=0;j<4;j++){ float r=r0+float(j)+1.; float x0=floor(p.x+.5*wr(r,2.)+.5)-.5*wr(r,2.); float l=length(p-vec2(x0,r*row)); if(l<R){ d=l; tone=hash(vec2(wr(x0,n),r)); best=1.; break; } }
  float k=d/R*5.,f=abs(k-floor(k)-.5)*2.,line=smoothstep(.62,.80,f),g=fb(t*vec2(14.,17.),14.,4); line=best>.5?line:1.; gH=.034*line*(.8+.4*g)+.050*(1.-d/R)*best; gK=line; gC=mix(uC0*(.55+.9*tone)*(.8+.4*g),uC1*(.70+.55*g),line); gR=mix(.07,.24,line); }
vec4 shade(vec2 p){ vec2 t=uv,q=vec2(t.x*uSz.x-1.9,t.y*uSz.y); if(q.x>uSz.x*.5) q.x-=uSz.x; vec4 m=textureLod(mat,t,0.); vec3 ink=lin(textureLod(skin,t,0.).rgb); float up=textureLod(mat,t,1.6).b,kd=uKd;
  gC=ink; gH=0.; gK=m.r; gR=mix(.16,.62,m.g);
  if(kd<.5){ float n=vn(vec2(t.x*700.,q.y*2.),700.),k=fb(t*vec2(5.,6.),5.,4); gH=.0008*n*gK*(1.-m.b); gR+=.10*(k-.5)*gK; gH+=.010*up; }
  else { if(kd<1.5) steel(q,t); else if(kd<2.5) film(q,t); else if(kd<3.5) dragon(q,t); else if(kd<4.5) moss(q,t); else if(kd<5.5) resin(q,t); else if(kd<6.5) lava(q,t); else if(kd<7.5) hammer(q,t); else if(kd<8.5) folded(q,t); else if(kd<9.5) ice(q,t); else if(kd<10.5) mended(q,t); else if(kd<11.5) dew(q,t); else waves(q,t);
    gC=mix(gC,ink,m.b); gK=mix(gK,m.r,m.b); gR=mix(gR,mix(.16,.62,m.g),m.b); gH=mix(gH,gH*.35+.02,up); }
  return uWay<.5?vec4(gC,gH):vec4(clamp(gK,0.,1.),clamp(gR,.03,1.),0.,1.); }

@frag relief src two
// 把高低摊成斜的（往右、往下各斜多少），把凹的地方压暗。uWay 0：颜色和高低；1：两个斜率、金属、糙
uniform float uWay; uniform vec2 uSz,uRes;
float up(vec2 t){ return texture(src,vec2(fract(t.x),clamp(t.y,.0005,.9995))).a; }
vec4 shade(vec2 p){ vec2 e=1./uRes,c=uSz*e; if(uWay>.5){ float a=up(uv+vec2(e.x,0.))-up(uv-vec2(e.x,0.)),b=up(uv+vec2(0.,e.y))-up(uv-vec2(0.,e.y)); vec4 m=texture(two,uv); return vec4(-a/(2.*c.x),-b/(2.*c.y),m.r,m.g); }
  vec4 s=texture(src,uv); float o=0.; for(float i=0.;i<40.;i++){ float a=i*2.399963,r=.30*sqrt((i+.5)/40.); vec2 d=r*vec2(cos(a),sin(a)); o+=clamp((up(uv+d/uSz)-s.a)/(r+.015),0.,1.6); } o=1./(1.+1.9*sq(o/40.*2.2)+.9*o/40.); return vec4(s.rgb*mix(.25,1.,o),s.a); }

@part room
// 屋里的两块亮板，就挂在跟前：同一面上这头照得见、那头照不见，反光才从亮淡到暗。a 是这一点在机身上哪里；料越糙边越虚。右边那块是一扇窗，有窗棂
float pane(vec3 r,vec2 v,vec2 c,vec2 s,float w){ vec2 d=abs(v-c)-s; return smoothstep(w,-w,d.x)*smoothstep(w,-w,d.y)*smoothstep(.05,-.12,r.z); }
float bars(vec2 v,vec2 c,vec2 s,float w){ vec2 d=abs(v-c); return mix(1.,smoothstep(.016-w,.016+w,min(d.x,min(d.y,abs(d.y-s.y*.66)))),smoothstep(.26,.02,w)*.92); }
vec3 env(vec3 r,float w,vec2 a){ float s=.02+w*.95,y=r.y; vec2 v=r.xy/max(-r.z,.22)+a,c=vec2(.52,-.44),h=vec2(.21,.62); vec3 e=uFill*(vec3(.028,.032,.042)*(1.+3.5*w)+vec3(.13,.14,.165)*smoothstep(.60,-.9,v.y)+vec3(.26,.22,.19)*smoothstep(.42,1.05,v.y));
  e+=uFill*(vec3(2.2,2.35,2.6)*pane(r,v,vec2(-.66,-.46),vec2(.26,.62),s)/(1.+w*.9)+vec3(2.9,2.62,2.34)*pane(r,v,c,h,s)*bars(v,c,h,s)*(.40+.60*smoothstep(c.y+h.y,c.y-h.y,v.y))/(1.+w*.6)+vec3(.62,.34,.16)*pane(r,v,vec2(.20,.42),vec2(.42,.05),s*1.3));
  float n=texture(noi,vec2(r.x*.55,.31)).g; e+=smoothstep(-.05,.3,r.z)*exp(-sq((y-.06)/(.13+w*.25)))*vec3(.30,.19,.11)*uEnv*(.35+1.8*smoothstep(.45,.8,n)); e+=vec3(.17,.22,.33)*uEnv*exp(-sq((r.x+.62)/(.16+w*.2)))*exp(-sq(y+.2))*smoothstep(.1,.4,r.z);
  return e+uFc*uFI*.30*smoothstep(.10,-.45,r.z)*exp(-sq((r.x+.10)/.62))*exp(-sq((y-.42)/.40)); }

@frag flip noi skin mat
// 翻盖打火机。skin：颜色和高低；mat：两个斜率、金属、糙（stuff、relief 算好的）。uSk：外皮对着机身哪一块（左、上、宽、高）；uRel：起伏最高多少，uGr：外皮一厘米几个点，光一步一步走上去，边上真的有凹凸；
// uFin：x 幻彩，y 上面罩一层清漆，z 缝里透着火光，w 毛茸茸的。uFill：屋里的光（两块亮板照着它），uEnv：窗外的灯
uniform vec3 uO,uFl,uFc,uEnv,uFill; uniform vec4 uSk,uBx,uFin; uniform mat3 uM; uniform float uLid,uFI,uT,uWheel,uSc,uPx,uRel,uGr;
float LD,bare; vec3 mA,mE; float mR,mK,mH;
float box(vec3 p,vec3 b,float r){ vec3 q=abs(p)-b+r; return length(max(q,vec3(0.)))+min(max(q.x,max(q.y,q.z)),0.)-r; }
vec2 mn(vec2 a,vec2 b){ return a.x<b.x?a:b; }
float cut(float a,float b){ float k=.035,h=max(k-abs(a-b),0.)/k; return max(a,b)+h*h*k*.25; }
float tube(vec2 p,float h,float r,float b){ vec2 q=vec2(length(p),abs(h))-vec2(r,b); return min(max(q.x,q.y),0.)+length(max(q,vec2(0.))); }
vec3 turn(vec3 p,float a){ float c=cos(a),s=sin(a); return vec3(c*p.x+s*p.y,-s*p.x+c*p.y,p.z); }
vec3 lidside(vec3 p){ return turn(p-vec3(-1.9,0.,0.),uLid)+vec3(-1.9,0.,0.); }
float crown(float x){ return .13*sq(x/1.9); }
// 合上的时候整个的外形：四角是圆的，顶上微微拱起，前后微微鼓着
float shell(vec3 p){ float m=uSk.y-uSk.w*.5; p.y+=crown(p.x)*smoothstep(-.4,uSk.y,p.y); vec2 w=vec2(rbox(vec2(p.x,p.y-m),vec2(1.9,uSk.w*.5),.36),abs(p.z)-.66+.045*sq(p.x/1.9)+.020*sq((p.y-m)/3.))+.24; return min(max(w.x,w.y),0.)+length(max(w,vec2(0.)))-.24; }
// 外皮的哪一处：正面、右侧、背面、左侧绕一圈都接得上（背面是翻过来贴的，字不会反）；顶上、底下从边上折过去
vec2 skinAt(vec3 p){ float X=abs(p.x),Z=abs(p.z),a=max(X-1.66,0.),b=max(Z-.42,0.),s=min(X,1.66),e=uSk.y-crown(p.x)-p.y,f=p.y-uSk.y+uSk.w,v=uSk.y-p.y,z=max(.66-Z,0.); if(a>0.) s+=.24*atan2(a,max(b,1e-5))+max(.42-Z,0.);
  v+=z*(smoothstep(.12,.0,e)-smoothstep(.12,.0,f)); return vec2((1.9+(p.x*p.z<0.?-s:s))/(uSk.z+1.114),v/uSk.w); }
float skinned(vec3 p,float d){ if(uRel<.001||bare>.5) return d; if(d>uRel+.04) return d-uRel; return d-textureLod(skin,skinAt(p),LD+1.).a*mix(.42,1.,smoothstep(1.90,1.55,abs(p.x))*smoothstep(uSk.y-crown(p.x),uSk.y-crown(p.x)-.35,p.y)*smoothstep(uSk.y-uSk.w,uSk.y-uSk.w+.35,p.y)); }
// 合着的时候身子和盖子是同一个外形，算一遍就够；开着的，离得远的那几样只算到它有多远（往少里算，走得慢一点不会穿过去）
vec2 map(vec3 p){ if(uLid<=.01){ float b=skinned(p,shell(p)); return mn(vec2(cut(b,p.y+.012),1.),vec2(cut(b,.012-p.y),1.5)); }
  vec2 o=vec2(p.y+.012,1.); if(p.y<.4) o.x=cut(skinned(p,shell(p)),o.x); vec3 k=lidside(p); float l=.012-k.y; if(l<.4){ l=cut(skinned(k,shell(k)),l); l=max(l,-box(k-vec3(0.,uSk.y*.5-.30,0.),vec3(1.78,uSk.y*.5+.18,.54),.16)); }
  float g=length(max(abs(p-vec3(0.,.70,0.))-vec3(1.74,.79,.50),vec3(0.))); if(g>.3) o=mn(o,vec2(g,2.)); else { o=mn(o,vec2(box(p-vec3(0.,.03,0.),vec3(1.74,.12,.50),.06),2.));
    vec3 c=p-vec3(-.12,.72,0.); float s=box(c,vec3(.95,.66,.42),.16); s=max(s,-box(c-vec3(0.,.30,0.),vec3(.88,.80,.35),.12)); vec2 h=c.xy-vec2(0.,-.06); h.y=abs(h.y)-.20; h.x=abs(abs(h.x)-.27); h.x=min(h.x,abs(abs(c.x)-.62)); s=max(s,-(length(h)-.115)); o=mn(o,vec2(s,2.));
    vec3 w=p-vec3(1.24,.92,0.); float a=atan2(w.y,w.x)+uWheel; o=mn(o,vec2(tube(w.xy,w.z,.40+.016*cos(a*38.),.21),3.)); o=mn(o,vec2(box(p-vec3(1.28,.36,0.),vec3(.20,.34,.24),.05),2.)); o=mn(o,vec2(length(vec2(length(c.xz),max(abs(c.y-.25)-.42,0.)))-.10,4.)); }
  return mn(o,vec2(l,1.5)); }
%room%
vec3 rainbow(float x){ vec3 c=.64+.38*cos(TAU*(x+vec3(.0,.35,.68))); return c*c*1.05+vec3(.05,.05,.07); }
// 外皮：颜色、反光、斜面。高低投下来的影子，朝着左上那块亮板走几步看有没有挡住
float hide(vec3 x,vec3 n,vec2 q){ if(uRel<.03) return 1.; vec3 k=uM*normalize(vec3(-.52,-.50,-.70)),s=normalize(cross(vec3(0.,1.,0.),n)+vec3(1e-4,0.,0.)),d=cross(s,n); float z=max(dot(k,n),.18); vec2 g=vec2(dot(k,s),dot(k,d))/z/vec2(uSk.z+1.114,uSk.w); float o=0.; for(float i=1.;i<7.;i++){ float a=uRel*.22*i; o=max(o,(textureLod(skin,q+g*a,LD).a-mH-a)/(.012+.05*a)); } return 1.-.80*clamp(o,0.,1.); }
float dark;
void face(vec3 x,inout vec3 n){ vec2 q=skinAt(x); vec4 a=textureLod(skin,q,LD),b=textureLod(mat,q,LD); mA=a.rgb; mH=a.a; mK=b.z; mR=b.w; dark=hide(x,n,q); vec3 s=normalize(cross(vec3(0.,1.,0.),n)+vec3(1e-4,0.,0.)),d=cross(s,n); n=normalize(n+s*b.x+d*b.y); }
vec4 ray(vec2 p){ vec3 rd=normalize(vec3(p.x,p.y-422.,F)),ro=uM*(-uO)/uSc,d=uM*rd,iv=1./d,n0=iv*(vec3(uBx.x,uBx.y,0.)-ro),a1=abs(iv)*vec3(uBx.z,uBx.w,.86),tA=n0-a1,tB=n0+a1; float t=max(max(tA.x,tA.y),tA.z),te=min(min(tB.x,tB.y),tB.z); if(t>te) return vec4(0.);
  bare=0.; LD=max(log2(max(uGr*.8*t/F/uPx,1e-3)),0.); vec2 h=vec2(1.); bool hit=false; float mc=1e3,tm=t,cov=1.,go=uRel>.001?.70:.94;
  for(int i=0;i<72;i++){ h=map(ro+d*t); if(h.x<.003){ hit=true; break; } if(h.x/t<mc){ mc=h.x/t; tm=t; } t+=h.x*go; if(t>te) break; }
  if(!hit){ cov=1.-mc*F*uPx; if(cov<.02) return vec4(0.); t=tm; }
  vec3 x=ro+d*t; if(!hit) h=map(x); bare=1.; vec2 k=vec2(.006,-.006); vec3 n=normalize(k.xyy*map(x+k.xyy).x+k.yyx*map(x+k.yyx).x+k.yxy*map(x+k.yxy).x+k.xxx*map(x+k.xxx).x+1e-9);
  float ao=clamp(map(x+n*.16).x/.16,0.,1.)*.6+.4; mA=vec3(.5); mR=.35; mK=1.; mE=vec3(0.); mH=0.; dark=1.; float id=h.y; vec3 s0=n;
  if(id<1.8){ bool on=id>1.2; vec3 y=on?lidside(x):x,m=on?turn(n,uLid):n; float in1=step(.07,-shell(y)); if(on&&in1>.5){ mA=vec3(.34,.335,.33); mR=.42; } else { vec3 m2=m; face(y,m2); n=on?turn(m2,-uLid):m2;
      if(uFin.x>.01){ float a=max(dot(m2,-(on?turn(d,uLid):d)),0.); mA=mix(mA,mA*rainbow(.86+y.x*.225-y.y*.030+(1.-a)*1.30+.22*texture(noi,y.xy*vec2(.05,.03)).r),uFin.x); }
      if(uFin.z>.01){ float g=smoothstep(.012,-.016,mH),f=.85+.15*sin(uT*1.3+texture(noi,y.xy*.09).r*18.); mE=uFin.z*f*(vec3(1.9,.46,.052)*g*g+vec3(.30,.030,.003)*smoothstep(.045,.0,mH)*.30); } } }
  else if(id<2.5){ mA=vec3(.50,.495,.48); mR=.42; float b=texture(noi,x.xy*.9).b-.5; n=normalize(n+vec3(b,b,0.)*.06); } else if(id<3.5){ mA=vec3(.30,.29,.28); mR=.6; } else { mA=vec3(.11,.095,.08); mK=0.; mR=1.; mE=vec3(1.4,.42,.06)*uFI*smoothstep(1.0,1.35,x.y); }
  vec3 N=n*uM,S=s0*uM,X=rd*t*uSc,l=uFl-X; float nv=dot(N,-rd); if(nv<.02){ N=normalize(N-rd*(.02-nv)*1.02); nv=.02; } vec3 r=reflect(rd,N); r.z=min(r.z,mix(r.z,.25,step(dot(r,S),0.))); float ll=dot(l,l); l/=sqrt(ll); float fall=1./(.18+ll*.17),df=max(dot(N,l),0.),sp=pow(max(dot(r,l),0.),mix(90.,8.,mR))*(1.4-mR),fz=pow(1.-nv,5.);
  vec3 f0=mix(vec3(.045),mA,mK),fr=f0+(max(vec3(1.-mR),f0)-f0)*fz, K=normalize(vec3(-.52,-.50,-.70)); float kn=dot(N,K);
  vec3 soft=uFill*(vec3(.105,.115,.140)*(.55-.45*N.y)+vec3(1.02,1.05,1.12)*max(mix(kn,kn*.72+.28,uFin.w),0.)*dark*.92+vec3(.30,.22,.15)*max(dot(N,normalize(vec3(.90,-.05,-.42))),0.))+uEnv*vec3(.030,.025,.024)*(.6+.4*N.x)+uFc*uFI*(df*.50+.04)*fall;
  vec2 at=((x-vec3(0.,uSk.y-uSk.w*.5,0.))*uM).xy*.19; vec3 c=mA*(1.-mK)*soft+env(r,mR,at)*fr*mix(1.,dark,.72)+uFc*uFI*sp*fr*fall*1.5; if(uFin.y>.01){ vec3 r2=reflect(rd,normalize(mix(S,N,.35))); c+=uFin.y*env(r2,.02,at)*(.05+.95*fz)*1.5; } c+=mA*uFill*(uFin.w*.55*sq(1.-nv)+uFin.x*.20);
  c=c*ao+mE; return vec4(c*cov,cov); }
// 边上不到一个点宽的亮线，一个点里只走一条光线会断成一截一截的：走四条；画得细的三条就够（手机上都是：最粗的一档一格也有一个半点）。
// 合起来之前先把特别亮的压一压，合好再放开：不然碰巧照到亮线的那一条说了算，线还是一粒一粒的
vec4 calm(vec4 c){ return vec4(c.rgb/(1.+max(c.r,max(c.g,c.b))),c.a); }
vec4 shade(vec2 p){ float k=1./uPx; vec4 s; if(uPx>1.4) s=(calm(ray(p+k*vec2(.0,-.333)))+calm(ray(p+k*vec2(.333,.0)))+calm(ray(p+k*vec2(-.333,.333))))/3.;
  else s=.25*(calm(ray(p+k*vec2(.125,.375)))+calm(ray(p+k*vec2(-.375,.125)))+calm(ray(p+k*vec2(-.125,-.375)))+calm(ray(p+k*vec2(.375,-.125)))); return vec4(s.rgb/(1.-min(max(s.r,max(s.g,s.b)),.97)),s.a); }

@part paper
// 纸盒、木杆共用的：走一条光线，再打光。map 给外形和是哪一样；look 给颜色 mA、金属 mK、糙 mR、自己发的光 mE、被挡住剩几成 mO
vec4 ray(vec2 p){ vec3 rd=normalize(vec3(p.x,p.y-422.,F)),ro=uM*(-uO)/uSc,d=uM*rd,iv=1./d,n0=iv*(uMid-ro),a1=abs(iv)*uHalf,tA=n0-a1,tB=n0+a1; float t=max(max(tA.x,tA.y),tA.z),te=min(min(tB.x,tB.y),tB.z); if(t>te) return vec4(0.);
  vec2 h=vec2(1.); bool hit=false; float mc=1e3,tm=t,cov=1.; for(int i=0;i<80;i++){ h=map(ro+d*t); if(h.x<.002){ hit=true; break; } if(h.x/t<mc){ mc=h.x/t; tm=t; } t+=h.x*.86; if(t>te) break; }
  if(!hit){ cov=1.-mc*F*uPx; if(cov<.02) return vec4(0.); t=tm; }
  vec3 x=ro+d*t; if(!hit) h=map(x); vec2 k=vec2(.004,-.004); vec3 n=normalize(k.xyy*map(x+k.xyy).x+k.yyx*map(x+k.yyx).x+k.yxy*map(x+k.yxy).x+k.xxx*map(x+k.xxx).x+1e-9);
  float ao=(clamp(map(x+n*.10).x/.10,0.,1.)*.5+.5)*(clamp(map(x+n*.30).x/.30,0.,1.)*.4+.6); mA=vec3(.5); mR=.9; mK=0.; mE=vec3(0.); mO=1.; look(h.y,x,n);
  vec3 N=n*uM,X=rd*t*uSc,l=uFl-X; float nv=dot(N,-rd); if(nv<.02){ N=normalize(N-rd*(.02-nv)*1.02); nv=.02; } vec3 r=reflect(rd,N); float ll=dot(l,l); l/=sqrt(ll); float fall=1./(.18+ll*.17),df=max(dot(N,l),0.),sp=pow(max(dot(r,l),0.),mix(90.,8.,mR))*(1.4-mR),fz=pow(1.-nv,5.);
  vec3 f0=mix(vec3(.035),mA,mK),fr=f0+(max(vec3(1.-mR),f0)-f0)*fz,K=normalize(vec3(-.52,-.50,-.70));
  vec3 soft=uFill*(vec3(.125,.135,.160)*(.55-.45*N.y)+vec3(1.02,1.05,1.12)*max(dot(N,K),0.)*.92+vec3(.34,.27,.20)*max(dot(N,normalize(vec3(.90,-.05,-.42))),0.))+uEnv*vec3(.030,.025,.024)*(.6+.4*N.x)+uFc*uFI*(df*.62+.05)*fall;
  vec2 at=((x-uMid)*uM).xy*.19; vec3 c=mA*(1.-mK*.62)*soft+env(r,mR,at)*fr*mix(1.,.25,step(.8,mR))+uFc*uFI*sp*fr*fall*1.5; c=c*ao*mO+mE; return vec4(c*cov,cov); }
vec4 calm(vec4 c){ return vec4(c.rgb/(1.+max(c.r,max(c.g,c.b))),c.a); }
vec4 shade(vec2 p){ float k=1./uPx; vec4 s; if(uPx>1.4) s=(calm(ray(p+k*vec2(.0,-.333)))+calm(ray(p+k*vec2(.333,.0)))+calm(ray(p+k*vec2(-.333,.333))))/3.;
  else s=.25*(calm(ray(p+k*vec2(.125,.375)))+calm(ray(p+k*vec2(-.375,.125)))+calm(ray(p+k*vec2(-.125,-.375)))+calm(ray(p+k*vec2(.375,-.125)))); return vec4(s.rgb/(1.-min(max(s.r,max(s.g,s.b)),.97)),s.a); }

@frag box noi skin mat
// 立着的火柴盒：外面一个套子，包着印好的纸（skin 是颜色，mat 是什么料；左边正面，右边一条侧面）；里头一个抽屉往上推得开，两排火柴站在里面。
// uBx：套子的半宽、半高、半厚，抽屉推出来几厘米；uGap：前排抽走了第几根（-9 是一根没抽）。uMid、uHalf：整个装得下的盒子
uniform vec3 uO,uFl,uFc,uEnv,uFill,uMid,uHalf; uniform vec4 uBx; uniform mat3 uM; uniform float uGap,uFI,uT,uSc,uPx;
float mK,mR,mO; vec3 mA,mE;
%room%
float bx(vec3 p,vec3 b,float r){ vec3 q=abs(p)-b+r; return length(max(q,vec3(0.)))+min(max(q.x,max(q.y,q.z)),0.)-r; }
vec2 mn(vec2 a,vec2 b){ return a.x<b.x?a:b; }
// 一排火柴：z 离正中多深，off 错开几格。每根长短、歪斜不大一样。一根是方的杆加一个长圆的头（id 3 杆、4 头）
vec2 row(vec3 q,float z,float off,float sd,float gap){ vec2 r=vec2(9.,3.); float k0=floor(q.x/.355-off); for(float i=0.;i<2.;i+=1.){ float k=clamp(k0+i,-4.,4.-off*2.); if(abs(k-gap)<.1) continue; float a=hash(vec2(k*7.3+sd,3.)),b=hash(vec2(k*3.1+sd,8.)),y=uBx.y-.46+.26*(a-.5);
    vec3 c=vec3(q.x-(k+off)*.355-(b-.5)*.05-(q.y-y)*(b-.5)*.03,q.y-y,q.z-z-(a-.5)*.06); vec2 w=abs(c.xz)-.088; r=mn(r,vec2(max(length(max(w,vec2(0.)))+min(max(w.x,w.y),0.)-.014,c.y),c.y>-.215+(a-.5)*.05?4.:3.)); vec3 e=c/vec3(.162,.255,.162); r=mn(r,vec2((length(e)-1.)*.150,4.)); } return r; }
vec2 map(vec3 p){ vec3 b=uBx.xyz; float o=bx(p,b,.045),i=bx(p,vec3(b.x-.05,b.y+1.,b.z-.05),.03); vec2 r=vec2(max(o,-i),1.); if(p.y<b.y-.12) return r;
  vec3 q=p-vec3(0.,uBx.w,0.); float t=bx(q,b-vec3(.065,.02,.065),.03); r=mn(r,vec2(max(t,-bx(q-vec3(0.,-.02,1.),vec3(b.x-.135,b.y-.09,b.z+.87),.03)),2.)); if(uBx.w<.05) return r;
  float g=bx(q-vec3(0.,b.y-1.2,-.12),vec3(1.62,1.05,.52),0.); if(g>.25) return mn(r,vec2(g,3.)); return mn(r,mn(row(q,.20,0.,1.,uGap),row(q,-.20,.5,5.,-9.))); }
void look(float id,vec3 x,inout vec3 n){ vec3 b=uBx.xyz; float f=texture(noi,x.xy*.9+x.z*.5).b-.5;
  if(id<1.5){ bool side=abs(n.x)>.75; float in1=max(abs(x.x)-b.x,abs(x.z)-b.z); if(in1>-.03&&abs(n.y)<.6){
      vec2 q=side?vec2(b.x*2.+b.z-x.z*sign(x.x),b.y-x.y):vec2(b.x+x.x*sign(x.z),b.y-x.y); q/=vec2((b.x+b.z)*2.,b.y*2.); vec3 m=texture(mat,q).rgb; mA=lin(texture(skin,q).rgb); mK=m.r; mR=m.g;
      float w=min(b.x-abs(x.x),b.y-abs(x.y)); if(side) w=min(b.z-abs(x.z),b.y-abs(x.y)); float worn=smoothstep(.045,.0,w+f*.03)*smoothstep(.46,.70,texture(noi,vec2(x.x+x.z*.7,x.y)*.075+.2).r); mA=mix(mA,vec3(.20,.22,.29),worn*.7*(1.-mK)); mA*=1.+f*.16*(1.-mK); if(side&&m.b>.5) mA*=.75+.9*texture(noi,vec2(x.y,x.z)*2.3).a; n=normalize(n+vec3(f,-f,f)*mix(.10,.045,mK)); }
    else { mA=vec3(.50,.46,.38)*(.9+f*.3); mO=.8; } }
  else if(id<2.5){ vec3 q=x-vec3(0.,uBx.w,0.); mA=vec3(.80,.745,.635)*(.95+f*.22); mO=1.15*mix(1.,smoothstep(-1.5,.9,q.z+.35*(q.y-b.y+.6)),step(abs(q.x),b.x-.13)*step(q.y,b.y-.1)); n=normalize(n+vec3(f,f,0.)*.10); }
  else if(id<3.5){ vec3 q=x-vec3(0.,uBx.w,0.); float g=texture(noi,vec2(x.x*1.3+x.z,x.y*.16)).b; mA=vec3(.80,.62,.39)*(.74+.5*g); mO=smoothstep(-1.0,.35,q.z)*smoothstep(-1.4,.2,q.y-b.y+1.35); }
  else { vec3 q=x-vec3(0.,uBx.w,0.); float g=texture(noi,x.xy*1.9+x.z).b; mA=vec3(.46,.030,.022)*(.72+.6*g); mR=.72; mO=smoothstep(-.85,.25,q.z); n=normalize(n+vec3(g-.5,texture(noi,x.xy*1.9+.4).b-.5,0.)*.45); }
  mO=mix(mO,1.,.12); }
%paper%

@frag stick noi
// 捏着的一根火柴：方的木杆、长圆的头。从头的正中量起，y 往头的那一边。uBurn 从头往下烧掉几厘米：烧过的一截发黑、往一边弯，边上一圈火星；
// uGlow 头上正红着几成；uLong 多长。uMid、uHalf：整个装得下的盒子
uniform vec3 uO,uFl,uFc,uEnv,uFill,uMid,uHalf; uniform mat3 uM; uniform float uBurn,uGlow,uLong,uFI,uT,uSc,uPx;
float mK,mR,mO; vec3 mA,mE;
%room%
vec3 bent(vec3 p){ float k=max(p.y+uBurn,0.); return p+vec3(.11*k*k*min(uBurn,1.4),0.,.03*k*k*uBurn); }
vec2 map(vec3 p){ vec3 q=bent(p); float c=smoothstep(-uBurn-.25,-uBurn+.25,q.y)*step(.03,uBurn),w=.090*(1.-.34*c),r=.020*c*(texture(noi,vec2(q.y*.21+q.x*.3,.3+q.z*.4)).g-.5)*2.; vec2 a=abs(q.xz)-w-r; float s=max(length(max(a,vec2(0.)))+min(max(a.x,a.y),0.)-.014,max(q.y,-q.y-uLong));
  vec3 e=q/(vec3(.165,.262,.165)*(1.-.22*c*min(uBurn*2.,1.))); float g=(texture(noi,q.xy*.7+q.z*.5).b-.5)*.10; return s<(length(e)-1.-g)*.155?vec2(s*.95,q.y>-.215?2.:1.):vec2((length(e)-1.-g)*.155,2.); }
void look(float id,vec3 x,inout vec3 n){ vec3 q=bent(x); float c=smoothstep(-uBurn-.22,-uBurn+.02,q.y)*step(.03,uBurn),g=texture(noi,vec2(q.x*1.6+q.z*.9,q.y*.15)).b,f=texture(noi,q.xy*2.1+q.z).b;
  if(id<1.5){ mA=vec3(.80,.62,.39)*(.66+.62*g)*mix(1.,.80,smoothstep(-1.5,-.4,q.y)); mR=.85; n=normalize(n+vec3(g-.5,0.,g-.5)*.22); mA*=mix(vec3(1.),vec3(.42,.24,.12),smoothstep(-uBurn-.55,-uBurn-.12,q.y)*step(.03,uBurn)); }
  else { mA=vec3(.46,.030,.022)*(.70+.62*f); mR=.72; n=normalize(n+vec3(f-.5,texture(noi,q.xy*2.1+.4).b-.5,0.)*.5); }
  mA=mix(mA,vec3(.020,.018,.018)*(.5+1.6*f),c); mR=mix(mR,.95,c); float e=smoothstep(-uBurn-.16,-uBurn-.02,q.y)*smoothstep(-uBurn+.34,-uBurn+.04,q.y)*step(.03,uBurn);
  mE=vec3(2.6,.62,.09)*e*(.15+.85*min(uFI,1.))*smoothstep(.30,.75,texture(noi,vec2(q.x*2.+uT*.06,q.y*2.3+q.z)).b+.12*sin(uT*9.+q.x*30.))+vec3(5.2,1.9,.42)*uGlow*(.35+.9*f)*smoothstep(-.42,-.05,q.y); }
%paper%

@part flame
// 火苗。uF0 外焰，uF1 里头，uF2 根上那点蓝；uFoot 是 1 的时候根上往下化开（火柴的火裹在杆上，底下没有东西挡着）
uniform vec4 uFs; uniform float uBend,uFI,uFt,uFoot; uniform vec3 uF0,uF1,uF2;
vec3 flame(vec2 p){ float t=uFt; vec2 q=(p-uFs.xy)/uFs.z; q.y=-q.y; float y=q.y; if(y<-.12||y>1.25||abs(q.x)>.6) return vec3(0.);
  float n=texture(noi,vec2(.13+t*.05,y*.16-t*.42)).r-.5,n2=texture(noi,vec2(.6-t*.03,y*.30-t*.72)).g-.5,k=max(y,0.);
  float x=q.x-(n*.30*k*k+n2*.09*k)-uBend*k*k, top=.93+.14*(texture(noi,vec2(t*.21,.5)).r-.5)*2.; float v=clamp(y/top,0.,1.);
  float w=.262*pow(v+.05,.50)*pow(1.-v,.78)*(1.+.22*n2)+.0001, d=abs(x)/w;
  float b=smoothstep(1.06,.30,d), core=smoothstep(.82,.0,d), up=smoothstep(.03,.40,v);
  vec3 c=mix(uF0,uF1,core)*b*(.22+1.5*core)*up*(1.15-.55*v)*6.2;
  c*=smoothstep(1.,.90,v); c+=uF0*vec3(1.,1.7,2.7)*b*.22*(1.-up);
  c+=uF2*smoothstep(1.25,.55,d)*smoothstep(.16,.62,d+.25)*exp(-sq((v-.05)/.11))*mix(1.,smoothstep(-.09,.03,y),uFoot);
  return c*uFI*step(y,1.2); }

@frag mix noi bg bgs smk wsp litr obj
// 合到一起：窗外、玻璃上的倒影、远处的烟、细烟、打火机、火、烟、近处的烟。
// 透明度那一格平常是 1；打火机盖住的地方小一些：那儿少蒙一层泛光（黑的才黑得下去，料子才看得清），自己也少往外泛（白漆的不像灯管）
uniform vec4 uE; uniform vec3 uTipS,uFc,uSm,uSky,uGl; uniform float uT,uLt,uRf,uRb; uniform vec2 uTx;
%flame%
float lu(vec4 v){ return dot(v.rgb/(1.+v.rgb),vec3(.3,.59,.11))+v.a*.35; }
// 打火机的边是直的，锯齿看得见：顺着边的方向抹一下（FXAA 那个公开的做法）
vec4 fine(){ vec4 m=texture(litr,uv); float A=lu(texture(litr,uv-uTx)),B=lu(texture(litr,uv+uTx*vec2(1.,-1.))),C=lu(texture(litr,uv+uTx*vec2(-1.,1.))),D=lu(texture(litr,uv+uTx)),M=lu(m),lo=min(M,min(min(A,B),min(C,D))),hi=max(M,max(max(A,B),max(C,D)));
  if(hi-lo<.015) return m; vec2 g=vec2(C+D-A-B,A+C-B-D); g=clamp(g/(min(abs(g.x),abs(g.y))+max((A+B+C+D)*.03,.008)),vec2(-8.),vec2(8.))*uTx;
  vec4 s=.5*(texture(litr,uv-g/6.)+texture(litr,uv+g/6.)),t=s*.5+.25*(texture(litr,uv-g*.5)+texture(litr,uv+g*.5)); float q=lu(t); return q<lo||q>hi?s:t; }
vec4 shade(vec2 p){ vec3 c=texture(bg,uv).rgb;
  // 窗玻璃：火和烟头各映一个小小的影子，两层玻璃所以是重影
  if(uRf>.01){ vec2 fq=vec2(uFs.x*.34-74.,344.+(uFs.y-uFs.z*.45-422.)*.34),gd=p-fq;
    c+=uRf*uFc*uFI*(.34*g2(gd/vec2(6.,20.))+.15*g2((gd-vec2(7.,-4.))/vec2(7.,21.))+.030*g2(gd/vec2(44.,64.)));
    gd=p-vec2(uE.x*.34-74.,344.+(uE.y-422.)*.34); c+=uRf*vec3(1.,.24,.045)*uE.z*(.34*g2(gd/6.)+.15*g2((gd-vec2(7.,-4.))/7.)+.022*g2(gd/36.)); }
  c+=uGl*(exp(-sq((p.y-(150.+p.x*.10))/5.))*smoothstep(-190.,-60.,p.x)*.6+exp(-sq((p.y-(196.+p.x*.17))/9.))*smoothstep(150.,-40.,p.x)*.4);   // 车厢顶上的灯映在玻璃上
  vec4 s=texture(smk,uv); float f=smoothstep(520.,850.,p.y); vec3 sc=s.rgb/max(s.a,1e-4); float a1=1.-pow(1.-s.a,1.-f),a2=1.-pow(1.-s.a,f);
  c=mix(c,sc,a1);
  float w=texture(wsp,uv).r; vec2 e=p-uE.xy; float r2=dot(e,e); vec3 tint=uSm; if(uRb>.01) tint=mix(tint,1.35*(.58+.42*cos(TAU*(p.y*.0024+p.x*.0007-uT*.07)+vec3(0.,2.1,4.2))),uRb);
  vec3 wl=(uSky*vec3(2.7,2.64,2.43)+texture(bgs,uv).rgb*.8)*tint+vec3(1.,.34,.09)*uE.z*1.3/(1.+r2/2600.)+uFc*uFI*.9/(1.+dot(p-uFs.xy,p-uFs.xy)/14000.);
  w=1.-exp(-w*1.15); c=c*(1.-w*.55)+wl*w;
  float hush=0.; if(uLt>.5){ vec4 l=fine(); c=c*(1.-l.a)+l.rgb; hush=.72*l.a*smoothstep(2.4,1.,max(l.r,max(l.g,l.b))); }
  vec3 fl=uFI>.003?flame(p):vec3(0.); c+=fl; hush*=smoothstep(.8,.0,fl.r+fl.g+fl.b);
  vec4 b=texture(obj,uv); c=c*(1.-b.a)+b.rgb; hush*=1.-b.a;
  float near=exp(-dot(p-uTipS.xy,p-uTipS.xy)/900.); c+=fl*b.a*.42*near;
  return vec4(mix(c,sc,a2),1.-hush*(1.-a2)); }

@sprite spark
vary vec2 q; vary vec4 c;
@vert
vec2 place(vec2 a){ q=a; c=vec4(e.rgb,m.x); vec2 v=l.zw; float n=length(v)+1e-4; v/=n; return l.xy+v*a.x*(n+e.w)+vec2(-v.y,v.x)*a.y*e.w; }
@pix
vec4 shade(){ float k=smoothstep(1.,.1,length(q)); return vec4(c.rgb*k,c.a*k); }

@frag still src
// 单独摆出来看的一张（选款的小样）：透明底，曝光和颜色跟收尾那一遍一样。uZm：只要正中那一块，放大几倍（离得远、又占得满，看着才不变形）
uniform float uExp,uZm;
vec4 shade(vec2 p){ vec4 s=texture(src,(uv-.5)/uZm+.5); if(s.a<.002) return vec4(0.); vec3 c=s.rgb/s.a*uExp; c=(c*(2.51*c+.03))/(c*(2.43*c+.59)+.14); c=pow(clamp(c,vec3(0.),vec3(1.)),vec3(1./2.2));
  float l=dot(c,vec3(.3,.6,.1)); c=mix(c,c*vec3(.96,1.,1.06),smoothstep(.45,.0,l)*.7); return vec4(c*s.a,s.a); }

@frag down src
uniform vec2 uTx;
vec4 shade(vec2 p){ vec3 s=vec3(0.); for(int j=-1;j<=1;j++) for(int i=-1;i<=1;i++){ float w=(i==0?2.:1.)*(j==0?2.:1.); vec4 v=texture(src,uv+vec2(float(i),float(j))*uTx); s+=min(v.rgb*v.a,vec3(14.))*w; } return vec4(s/16.,1.); }

@frag up src
uniform vec2 uTx;
vec4 shade(vec2 p){ vec3 s=vec3(0.); for(int j=-1;j<=1;j++) for(int i=-1;i<=1;i++){ float w=(i==0?2.:1.)*(j==0?2.:1.); s+=texture(src,uv+vec2(float(i),float(j))*uTx).rgb*w; } return vec4(s/16.,1.); }

@frag out src blm noi
// 收尾：曝光、胶片的曲线、暗角、颗粒
uniform float uExp,uT,uVig,uBlm; uniform vec3 uE2;
vec4 shade(vec2 p){ vec4 s=texture(src,uv); vec3 c=s.rgb+texture(blm,uv).rgb*uBlm*s.a; vec2 q=uv-.5; c*=uExp*mix(1.,smoothstep(1.02,.22,length(q*vec2(.86,1.))),uVig);
  if(uE2.z>0.){ float r=length(p-uE2.xy); c*=1.-uE2.z*smoothstep(30.,150.,r); }   // 隧道里灯全灭了：只剩火头照着的那一圈
  c=(c*(2.51*c+.03))/(c*(2.43*c+.59)+.14); c=pow(clamp(c,vec3(0.),vec3(1.)),vec3(1./2.2));
  float l=dot(c,vec3(.3,.6,.1)); c=mix(c,c*vec3(.96,1.,1.06),smoothstep(.45,.0,l)*.7);
  float n=texture(noi,FC/256.+vec2(fract(uT*7.13),fract(uT*3.77))).a-.5; c+=n*mix(.030,.014,l); return vec4(c,1.); }
`;
