// 由 app/gen_shaders.py 照 prototype/close/shaders.js 生成，别手改：改那边，再跑一遍脚本。
#include <metal_stdlib>
using namespace metal;

constexpr sampler tiled(filter::linear, mip_filter::linear, address::repeat);
constexpr sampler edged(filter::linear, address::clamp_to_edge);
static float4 atTiled(texture2d<float> t, float2 p) { return t.sample(tiled, p); }
static float4 atTiledLod(texture2d<float> t, float2 p, float l) { return t.sample(tiled, p, level(l)); }
static float4 atTiledBias(texture2d<float> t, float2 p, float b) { return t.sample(tiled, p, bias(b)); }
static float4 atEdged(texture2d<float> t, float2 p) { return t.sample(edged, p); }
// 很多地方是反着写的（前一个数比后一个大），系统自带的那个不保证这样写也对
static float sstep(float a, float b, float x) { float t = saturate((x - a) / (b - a)); return t * t * (3. - 2. * t); }

struct ScreenOut { float4 at [[position]]; float2 uv; };
// 铺满画面的一个大三角形。uv 从左上角算起
vertex ScreenOut screenVertex(uint id [[vertex_id]]) {
    float2 a = float2(id == 1 ? 3. : -1., id == 2 ? 3. : -1.);
    return { float4(a, 0., 1.), float2(a.x * .5 + .5, .5 - a.y * .5) };
}

constant float H=844.; constant float F=900.; constant float TAU=6.2831853;
static float sq(float x){ return x*x; }
static float hash(float2 p){ float3 q=fract(float3(p.x,p.y,p.x)*.1031); q+=dot(q,q.yzx+33.33); return fract((q.x+q.y)*q.z); }
static float3 lin(float3 c){ return mix(c/12.92,pow((c+.055)/1.055,float3(2.4)),step(float3(.04045),c)); }
static float rbox(float2 p,float2 b,float r){ float2 q=abs(p)-b+r; return length(max(q,float2(0.)))+min(max(q.x,q.y),0.)-r; }
static float g2(float2 d){ return exp(-dot(d,d)); }

// ---- wall
struct U_wall { float uDawn; float uSnow; float3 uHz; float uW; };
struct V_wall { float4 at [[position]]; float3 c; float z; float kind [[flat]]; };
#define uDawn (U_->uDawn)
#define uSnow (U_->uSnow)
#define uHz (U_->uHz)
#define uW (U_->uW)
struct A_wall {
    constant U_wall *U_;
    float4 l;
    float4 e;
    float4 m;
    float3 c;
    float z;
    float kind;
float2 U(float2 p){ return float2(p.x/uW+.5,p.y/H); }
float2 UC(float2 p){ return float2(p.x/620.+.5,p.y/H); }
float2 place(){ c=e.rgb; z=l.z; kind=l.w; return l.xy; }
};
struct P_wall {
    constant U_wall *U_;
    float2 FC;
    float3 c;
    float z;
    float kind;
float2 U(float2 p){ return float2(p.x/uW+.5,p.y/H); }
float2 UC(float2 p){ return float2(p.x/620.+.5,p.y/H); }
float4 shade(){ if(kind>1.5&&kind<2.5) return float4(0.); if(kind>2.5) return float4(c*(1.+uDawn*1.4)+uHz*uDawn*.25*exp(-z*.02),1.);
  float3 a=c; if(kind>.5) a+=uSnow*float3(.020,.024,.034)*(.6+.4*hash(floor(float2(z,c.r*4e4)))); a+=uDawn*float3(.017,.015,.026)*(kind>.5?1.9:1.);
  return float4(mix(a,uHz,1.-exp(-z/2900.)),1.); }
};
#undef uDawn
#undef uSnow
#undef uHz
#undef uW
vertex V_wall wallVertex(uint id [[vertex_id]], constant U_wall &u [[buffer(0)]], const device float4 *quads [[buffer(1)]]) {
    A_wall s = { &u, quads[id * 2], quads[id * 2 + 1], float4(0.) };
    float2 p = s.place();
    return { float4(p.x / u.uW * 2., 1. - p.y / H * 2., 0., 1.), s.c, s.z, s.kind };
}
fragment float4 wallPixel(V_wall in [[stage_in]], constant U_wall &u [[buffer(0)]]) {
    P_wall s = { &u, in.at.xy, in.c, in.z, in.kind };
    return s.shade();
}

// ---- base
struct U_base { float uDawn; float uMoon; float uCloud; float uSun; float3 uHz; float uW; };
// 天和水：城把云底照亮，水把天边那一道光接过来。uDawn 天亮了几成，uSun 太阳出来几成
#define uDawn (U_->uDawn)
#define uMoon (U_->uMoon)
#define uCloud (U_->uCloud)
#define uSun (U_->uSun)
#define uHz (U_->uHz)
#define uW (U_->uW)
struct P_base {
    constant U_base *U_;
    texture2d<float> pic;
    texture2d<float> noi;
    float2 uv;
    float2 FC;
float2 U(float2 p){ return float2(p.x/uW+.5,p.y/H); }
float2 UC(float2 p){ return float2(p.x/620.+.5,p.y/H); }
float4 shade(float2 p){ float h=max(392.-p.y,0.), side=.5+.9*exp(-sq((p.x+34.)/175.));
  float3 c=float3(.0022,.0034,.0082)+float3(.0072,.0082,.0160)*exp(-h/210.)+float3(.044,.026,.022)*exp(-h/58.);
  float3 day=float3(.74,.27,.095)*exp(-h/36.)*uDawn*side+float3(.26,.115,.125)*exp(-h/104.)*side+float3(.036,.052,.108)*(.45+.55*exp(-h/260.)); c+=day*uDawn;
  float2 q=float2(p.x*.00085+.13,p.y*.0021); float n=atTiled(noi,q).r*.62+atTiled(noi,q*2.3+.4).r*.26+atTiled(noi,q*1.9+.7).g*.12;
  float cl=sstep(.47-.16*uCloud,.74-.10*uCloud,n)*sstep(-10.,90.,h);
  c+=cl*(float3(.030,.020,.019)*exp(-h/190.)+float3(.0030,.0036,.0056)+uCloud*float3(.010,.0085,.0095)*exp(-h/300.)+uDawn*(float3(.50,.17,.10)*exp(-h/120.)*side*uDawn+float3(.035,.026,.040)));
  float st=hash(floor(p*2.)); c+=sstep(.99955,1.,st)*float3(.30,.33,.40)*(1.-cl)*sstep(90.,300.,h)*(1.-uDawn)*(1.-uCloud);
  float2 m=p-float2(112.,96.); float r=length(m), all=sstep(9.0,8.2,r), lit=all*sstep(7.8,9.2,length(m-float2(-4.0,-2.8)));
  float mare=.80+.3*atTiled(noi,m*.012+.2).r-.2*atTiled(noi,m*.03+.6).r;
  c+=uMoon*(float3(1.,.93,.80)*2.3*mare*lit+float3(.010,.012,.018)*all+float3(.030,.030,.032)*exp(-r/15.)+float3(.007,.008,.011)*exp(-r/70.))*(1.-.7*cl);
  if(uSun>.01){ float2 s=p-float2(-34.,398.-15.*uSun); r=length(s); c+=float3(11.,4.6,1.5)*sstep(12.5,11.3,r)+uSun*(float3(1.5,.52,.16)*exp(-r/20.)+float3(.42,.16,.07)*exp(-r/80.)); }
  float4 t=atEdged(pic,UC(p)); float wet=1.-t.a;   // 透明那一路：没有楼挡着的地方，天上是天，底下是水
  if(p.y>392.){ float z=132.*900./(p.y-392.); float2 g=float2(p.x*z/900.,z);
    float k=atTiled(noi,g*float2(.0055,.0095)).g*.6+atTiled(noi,g*float2(.0050,.0110)+.3).b*.4;
    c=mix(float3(.0026,.0040,.0072),float3(.030,.021,.022),sstep(260.,2600.,z))*(.35+1.3*sstep(.34,.70,k));
    c+=uDawn*mix(float3(.030,.026,.038),float3(.36,.150,.085)*uDawn,sstep(200.,2600.,z))*(.45+1.1*sstep(.34,.70,k));
    c+=uSun*float3(2.6,1.0,.32)*exp(-sq((p.x+34.)/(9.+.10*(p.y-392.))))*sstep(.50,.66,k); }
  return float4(c*(1.-t.a)+t.rgb,wet); }
};
#undef uDawn
#undef uMoon
#undef uCloud
#undef uSun
#undef uHz
#undef uW
fragment float4 basePixel(ScreenOut in [[stage_in]], constant U_base &u [[buffer(0)]], texture2d<float> pic [[texture(0)]], texture2d<float> noi [[texture(1)]]) {
    P_base s = { &u, pic, noi, in.uv, in.at.xy };
    return s.shade(float2((in.uv.x - .5) * u.uW, in.uv.y * H));
}

// ---- small
struct U_small { float uW; };
struct V_small { float4 at [[position]]; float2 q; float3 c; float s [[flat]]; };
#define uW (U_->uW)
struct A_small {
    constant U_small *U_;
    float4 l;
    float4 e;
    float4 m;
    float2 q;
    float3 c;
    float s;
float2 U(float2 p){ return float2(p.x/uW+.5,p.y/H); }
float2 UC(float2 p){ return float2(p.x/620.+.5,p.y/H); }
float2 place(float2 a){ q=a*(e.w>.5?1.5:1.); c=e.rgb; s=e.w; return l.xy+q*l.zw*.5; }
};
struct P_small {
    constant U_small *U_;
    float2 FC;
    float2 q;
    float3 c;
    float s;
float2 U(float2 p){ return float2(p.x/uW+.5,p.y/H); }
float2 UC(float2 p){ return float2(p.x/620.+.5,p.y/H); }
float4 shade(){ return float4(c*(s>.5?exp(-dot(q,q)*3.2):1.),0.); }
};
#undef uW
vertex V_small smallVertex(uint id [[vertex_id]], uint n [[instance_id]], constant U_small &u [[buffer(0)]], const device float4 *quads [[buffer(1)]]) {
    A_small s = { &u, quads[n * 3], quads[n * 3 + 1], quads[n * 3 + 2] };
    float2 p = s.place(float2(id & 1 ? 1. : -1., id & 2 ? 1. : -1.));
    return { float4(p.x / u.uW * 2., 1. - p.y / H * 2., 0., 1.), s.q, s.c, s.s };
}
fragment float4 smallPixel(V_small in [[stage_in]], constant U_small &u [[buffer(0)]]) {
    P_small s = { &u, in.at.xy, in.q, in.c, in.s };
    return s.shade();
}

// ---- streak
struct U_streak { float uW; };
// 江面上的倒影：一盏灯在水里拖成一道
struct V_streak { float4 at [[position]]; float2 q; float2 sp; float3 c; float dry [[flat]]; };
#define uW (U_->uW)
struct A_streak {
    constant U_streak *U_;
    float4 l;
    float4 e;
    float4 m;
    float2 q;
    float2 sp;
    float3 c;
    float dry;
float2 U(float2 p){ return float2(p.x/uW+.5,p.y/H); }
float2 UC(float2 p){ return float2(p.x/620.+.5,p.y/H); }
float2 place(float2 a){ q=a; c=e.rgb; dry=e.w; sp=float2(l.x+a.x*l.z,l.y+(a.y*.5+.5)*l.w); return sp; }
};
struct P_streak {
    constant U_streak *U_;
    texture2d<float> pic;
    texture2d<float> noi;
    float2 FC;
    float2 q;
    float2 sp;
    float3 c;
    float dry;
float2 U(float2 p){ return float2(p.x/uW+.5,p.y/H); }
float2 UC(float2 p){ return float2(p.x/620.+.5,p.y/H); }
float4 shade(){ float w=1.-atEdged(pic,UC(sp)).a, z=132.*900./max(sp.y-392.,1.), v=q.y*.5+.5; float2 g=float2(sp.x*z/900.,z);
  if(dry>.5) w=1.-w;   // 下雨天湿了的街面也映灯
  float n=atTiled(noi,g*float2(.0062,.0105)).g*.62+atTiled(noi,g*float2(.0055,.0120)+.4).b*.38;
  return float4(c*sstep(0.,.05,v)*exp(-v*2.9)*exp(-q.x*q.x*3.2)*sstep(.40,.64,n+.07*(1.-v))*w*step(392.,sp.y),0.); }
};
#undef uW
vertex V_streak streakVertex(uint id [[vertex_id]], uint n [[instance_id]], constant U_streak &u [[buffer(0)]], const device float4 *quads [[buffer(1)]]) {
    A_streak s = { &u, quads[n * 3], quads[n * 3 + 1], quads[n * 3 + 2] };
    float2 p = s.place(float2(id & 1 ? 1. : -1., id & 2 ? 1. : -1.));
    return { float4(p.x / u.uW * 2., 1. - p.y / H * 2., 0., 1.), s.q, s.sp, s.c, s.dry };
}
fragment float4 streakPixel(V_streak in [[stage_in]], constant U_streak &u [[buffer(0)]], texture2d<float> pic [[texture(0)]], texture2d<float> noi [[texture(1)]]) {
    P_streak s = { &u, pic, noi, in.at.xy, in.q, in.sp, in.c, in.dry };
    return s.shade();
}

// ---- disc
struct U_disc { float uR; float uN; float uW; };
// 镜头虚掉的样子：每个点摊成一个圆片
#define uR (U_->uR)
#define uN (U_->uN)
#define uW (U_->uW)
struct P_disc {
    constant U_disc *U_;
    texture2d<float> src;
    float2 uv;
    float2 FC;
float2 U(float2 p){ return float2(p.x/uW+.5,p.y/H); }
float2 UC(float2 p){ return float2(p.x/620.+.5,p.y/H); }
float4 shade(float2 p){ float3 s=float3(0.); float a0=hash(FC)*TAU*.12;
  for(float i=0.;i<uN;i++){ float a=i*2.399963+a0,r=sqrt((i+.5)/uN)*uR; s+=atEdged(src,U(p+r*float2(cos(a),sin(a)))).rgb; } return float4(s/uN,1.); }
};
#undef uR
#undef uN
#undef uW
fragment float4 discPixel(ScreenOut in [[stage_in]], constant U_disc &u [[buffer(0)]], texture2d<float> src [[texture(0)]]) {
    P_disc s = { &u, src, in.uv, in.at.xy };
    return s.shade(float2((in.uv.x - .5) * u.uW, in.uv.y * H));
}

// ---- bgTown
struct U_bgTown { float uC; float uT; float uG; float uFlash; float2 uS; float3 uZ; float3 uMine; float4 uBolt; float uW; };
// 那座城。uFlash：烟花照亮天的那一下；uBolt：一道闪电（上头在哪、下头的 x、这一刻多亮）
#define uC (U_->uC)
#define uT (U_->uT)
#define uG (U_->uG)
#define uFlash (U_->uFlash)
#define uS (U_->uS)
#define uZ (U_->uZ)
#define uMine (U_->uMine)
#define uBolt (U_->uBolt)
#define uW (U_->uW)
struct P_bgTown {
    constant U_bgTown *U_;
    texture2d<float> b0;
    texture2d<float> b1;
    texture2d<float> b2;
    texture2d<float> b3;
    texture2d<float> noi;
    float2 uv;
    float2 FC;
float2 U(float2 p){ return float2(p.x/uW+.5,p.y/H); }
float2 UC(float2 p){ return float2(p.x/620.+.5,p.y/H); }
float4 shade(float2 p){ p=(p-uS-uZ.xy)/uZ.z+uZ.xy; float2 q=UC(p); float3 c; float m=atEdged(b0,q).a;
  if(uC<9.&&p.y>394.){ if(m>.02){ float z=132.*900./(p.y-392.); float2 g=float2(p.x*z/900.,z);
    float2 d=float2(atTiled(noi,g*float2(.0060,.0090)+float2(uT*.006,uT*.021)).g,atTiled(noi,g*float2(.0052,.0110)-float2(uT*.005,-uT*.017)).b)-.5;
    q+=d*m*(1.-uC/9.)*float2(15.,8.)*clamp(700./z,.35,1.8)/float2(620.,H); } }
  if(uC<4.5) c=mix(atEdged(b0,q).rgb,atEdged(b1,q).rgb,sstep(0.,4.5,uC));
  else if(uC<11.) c=mix(atEdged(b1,q).rgb,atEdged(b2,q).rgb,(uC-4.5)/6.5);
  else c=mix(atEdged(b2,q).rgb,atEdged(b3,q).rgb,min((uC-11.)/11.,1.));
  float wr=length(p-uMine.xy); c=c*uG*(1.-.30*uMine.z*sstep(20.,150.,wr))+float3(1.,.50,.16)*uMine.z*(.55*exp(-wr*wr/26.)+.16*exp(-wr/9.)+.035*exp(-wr/38.));
  c+=uFlash*(float3(.13,.15,.22)*sstep(560.,60.,p.y)*(.4+atTiled(noi,p*float2(.0009,.0021)).r)+c*.6);
  if(uBolt.w>.002){   // 只有它跟前的云亮，楼是一片剪影
    float far=clamp((392.-uBolt.y)/350.,.34,1.),n=atTiled(noi,p*float2(.0011,.0021)+.13).r*.64+atTiled(noi,p*float2(.0027,.0046)+.3).r*.28+atTiled(noi,p*float2(.0070,.0110)).g*.08,X=mix(uBolt.x,uBolt.z,clamp((p.y-uBolt.y)/(392.-uBolt.y),0.,1.));
    float2 o=(p-float2(uBolt.x,uBolt.y+8.))/(float2(150.,74.)*far); float sky=p.y<393.?m:0.,wide=exp(-length(o)*.62);
    c+=uBolt.w*sky*(float3(.20,.21,.36)*exp(-dot(o,o))*(.22+1.6*sstep(.36,.68,n))+float3(.055,.060,.112)*wide*(.35+1.3*sstep(.38,.66,n))+float3(.030,.032,.058)*exp(-abs(p.x-X)/(74.*far))*sstep(uBolt.y-20.,uBolt.y+90.,p.y));
    c+=uBolt.w*(c*.55*wide+(p.y>394.?m*float3(.060,.064,.105)*exp(-abs(p.x-uBolt.z)/(26.+.20*(p.y-392.)))*exp(-(p.y-392.)/170.)*(.4+1.2*sstep(.40,.66,atTiled(noi,float2(p.x*.004,p.y*.021-uT*.05)).g)):float3(0.))); }
  return float4(c,1.); }
};
#undef uC
#undef uT
#undef uG
#undef uFlash
#undef uS
#undef uZ
#undef uMine
#undef uBolt
#undef uW
fragment float4 bgTownPixel(ScreenOut in [[stage_in]], constant U_bgTown &u [[buffer(0)]], texture2d<float> b0 [[texture(0)]], texture2d<float> b1 [[texture(1)]], texture2d<float> b2 [[texture(2)]], texture2d<float> b3 [[texture(3)]], texture2d<float> noi [[texture(4)]]) {
    P_bgTown s = { &u, b0, b1, b2, b3, noi, in.uv, in.at.xy };
    return s.shade(float2((in.uv.x - .5) * u.uW, in.uv.y * H));
}

// ---- lamp
struct U_lamp { float uC; float uG; float2 uS; float3 uZ; float uW; };
// 单独画的灯：对得上焦是一个亮点，虚了是一个光斑（边上亮一点，跟真镜头一样）。l：位置、大小（负的是方的）、横着拖多长；e：颜色、多亮
struct V_lamp { float4 at [[position]]; float2 q; float3 c; float2 cat [[flat]]; float R [[flat]]; float qd [[flat]]; float sh [[flat]]; float st [[flat]]; };
#define uC (U_->uC)
#define uG (U_->uG)
#define uS (U_->uS)
#define uZ (U_->uZ)
#define uW (U_->uW)
struct A_lamp {
    constant U_lamp *U_;
    float4 l;
    float4 e;
    float4 m;
    float2 q;
    float3 c;
    float2 cat;
    float R;
    float qd;
    float sh;
    float st;
float2 U(float2 p){ return float2(p.x/uW+.5,p.y/H); }
float2 UC(float2 p){ return float2(p.x/620.+.5,p.y/H); }
float2 place(float2 a){ float z=abs(l.z); R=sqrt(z*z*uZ.z*uZ.z+uC*uC); qd=l.z<0.?sstep(5.,1.5,uC):0.; sh=sstep(3.,9.,uC); st=l.w*uZ.z; q=a*(R+1.5)+float2(sign(a.x)*st,0.);
  c=e.rgb*uG*min(e.w*uZ.z*uZ.z/pow(3.1416*R*R+4.*R*st,.86),6.5);
  float2 p=(l.xy-uZ.xy)*uZ.z+uZ.xy+uS; cat=(p-float2(0.,422.))/422.*R*.62*sh; return p+q; }
};
struct P_lamp {
    constant U_lamp *U_;
    float2 FC;
    float2 q;
    float3 c;
    float2 cat;
    float R;
    float qd;
    float sh;
    float st;
float2 U(float2 p){ return float2(p.x/uW+.5,p.y/H); }
float2 UC(float2 p){ return float2(p.x/620.+.5,p.y/H); }
float4 shade(){ float2 k=float2(max(abs(q.x)-st,0.),abs(q.y)); float d=mix(length(k),max(k.x*1.1,k.y*.9)*1.15,qd); d=max(d,length(float2(k.x*sign(q.x),q.y)+cat)-R*.12*sh);
  float g=sstep(R+.7,R-.7,d), ring=mix(1.,mix(.80,1.22,sstep(.45,.96,d/R)),sh); return float4(c*g*ring*(st>1.?1.-.75*sq(q.x/(st+R)):1.),0.); }
};
#undef uC
#undef uG
#undef uS
#undef uZ
#undef uW
vertex V_lamp lampVertex(uint id [[vertex_id]], uint n [[instance_id]], constant U_lamp &u [[buffer(0)]], const device float4 *quads [[buffer(1)]]) {
    A_lamp s = { &u, quads[n * 3], quads[n * 3 + 1], quads[n * 3 + 2] };
    float2 p = s.place(float2(id & 1 ? 1. : -1., id & 2 ? 1. : -1.));
    return { float4(p.x / u.uW * 2., 1. - p.y / H * 2., 0., 1.), s.q, s.c, s.cat, s.R, s.qd, s.sh, s.st };
}
fragment float4 lampPixel(V_lamp in [[stage_in]], constant U_lamp &u [[buffer(0)]]) {
    P_lamp s = { &u, in.at.xy, in.q, in.c, in.cat, in.R, in.qd, in.sh, in.st };
    return s.shade();
}

// ---- ink
struct U_ink { float2 uS; float3 uZ; float uC; float uW; };
// 黑影和光线：一头粗一头细的一笔。l：两头；e：颜色、盖住几成（0 是只加光）；m：两头多粗、边上多虚
struct V_ink { float4 at [[position]]; float2 q; float2 pa [[flat]]; float2 pb [[flat]]; float4 c [[flat]]; float3 w [[flat]]; };
#define uS (U_->uS)
#define uZ (U_->uZ)
#define uC (U_->uC)
#define uW (U_->uW)
struct A_ink {
    constant U_ink *U_;
    float4 l;
    float4 e;
    float4 m;
    float2 q;
    float2 pa;
    float2 pb;
    float4 c;
    float3 w;
float2 U(float2 p){ return float2(p.x/uW+.5,p.y/H); }
float2 UC(float2 p){ return float2(p.x/620.+.5,p.y/H); }
float2 place(float2 a){ pa=(l.xy-uZ.xy)*uZ.z+uZ.xy+uS; pb=(l.zw-uZ.xy)*uZ.z+uZ.xy+uS; c=e; w=float3(m.x*uZ.z,m.y*uZ.z,.6+m.z+uC); float2 d=pb-pa; float n=length(d)+1e-4; d/=n; float r=max(w.x,w.y)+w.z+.5;
  q=(pa+pb)*.5+d*a.x*(n*.5+r)+float2(-d.y,d.x)*a.y*r; return q; }
};
struct P_ink {
    constant U_ink *U_;
    float2 FC;
    float2 q;
    float2 pa;
    float2 pb;
    float4 c;
    float3 w;
float2 U(float2 p){ return float2(p.x/uW+.5,p.y/H); }
float2 UC(float2 p){ return float2(p.x/620.+.5,p.y/H); }
float4 shade(){ float2 d=pb-pa; float h=clamp(dot(q-pa,d)/max(dot(d,d),1e-4),0.,1.),r=mix(w.x,w.y,h),k=sstep(r+w.z,r-w.z,length(q-pa-d*h))*min(1.,1.25*r/w.z+.08);
  return float4(c.rgb*k,c.a*k); }
};
#undef uS
#undef uZ
#undef uC
#undef uW
vertex V_ink inkVertex(uint id [[vertex_id]], uint n [[instance_id]], constant U_ink &u [[buffer(0)]], const device float4 *quads [[buffer(1)]]) {
    A_ink s = { &u, quads[n * 3], quads[n * 3 + 1], quads[n * 3 + 2] };
    float2 p = s.place(float2(id & 1 ? 1. : -1., id & 2 ? 1. : -1.));
    return { float4(p.x / u.uW * 2., 1. - p.y / H * 2., 0., 1.), s.q, s.pa, s.pb, s.c, s.w };
}
fragment float4 inkPixel(V_ink in [[stage_in]], constant U_ink &u [[buffer(0)]]) {
    P_ink s = { &u, in.at.xy, in.q, in.pa, in.pb, in.c, in.w };
    return s.shade();
}

// ---- bgTrain
struct U_bgTrain { float uC; float uT; float uG; float uD; float uGlow; float uSnow; float uWater; float2 uS; float uW; };
// 高铁窗外：天、一层一层往后退的山和树、地里的反光。uD 走了多少米
#define uC (U_->uC)
#define uT (U_->uT)
#define uG (U_->uG)
#define uD (U_->uD)
#define uGlow (U_->uGlow)
#define uSnow (U_->uSnow)
#define uWater (U_->uWater)
#define uS (U_->uS)
#define uW (U_->uW)
struct P_bgTrain {
    constant U_bgTrain *U_;
    texture2d<float> noi;
    float2 uv;
    float2 FC;
float2 U(float2 p){ return float2(p.x/uW+.5,p.y/H); }
float2 UC(float2 p){ return float2(p.x/620.+.5,p.y/H); }
float rise(float x,float y){ return atTiled(noi,float2(x,y)).r*.7+atTiled(noi,float2(x*2.7,y+.37)).g*.3; }
float4 shade(float2 p){ p-=uS; float s=1.+uC*.9,h=446.-p.y,up=max(h,0.);
  float3 c=float3(.0024,.0040,.0100)+float3(.0090,.0125,.0250)*exp(-up/180.)+float3(.060,.036,.027)*exp(-up/44.)*(.40+.9*uGlow*(.4+rise(p.x*.0011+uD*1.1e-5,.71)));
  float2 q=float2(p.x*.0011+uD*3e-6,p.y*.0034); float n=atTiled(noi,q).r*.65+atTiled(noi,q*2.4+.3).r*.35; float cl=sstep(.46,.72,n)*sstep(4.,80.,up);
  c+=cl*(float3(.016,.012,.013)*exp(-up/130.)+float3(.0022,.0028,.0046));
  c+=sstep(.9994,1.,hash(floor(p*2.)))*float3(.34,.37,.44)*(1.-cl)*sstep(60.,240.,up)*sstep(5.,.5,uC);
  float a=8.+34.*sstep(.36,.70,atTiled(noi,float2(p.x*.00090+uD*9.0e-6,.13)).r)+5.*atTiled(noi,float2(p.x*.0031+uD*3.1e-5,.52)).r; c=mix(c,float3(.0074,.0088,.0145)+float3(.012,.008,.007)*uGlow*exp(-max(a-up,0.)/16.),sstep(-s,s,a-h));
  a=2.+17.*sstep(.36,.70,atTiled(noi,float2(p.x*.0019+uD*4.2e-5,.44)).r)+4.*atTiled(noi,float2(p.x*.0100+uD*2.2e-4,.31)).g; c=mix(c,float3(.0036,.0044,.0074),sstep(-s,s,a-h));
  a=1.+13.*sstep(.42,.64,atTiled(noi,float2(p.x*.0060+uD*2.7e-4,.83)).r)+5.*atTiled(noi,float2(p.x*.0170+uD*7.7e-4,.21)).b; c=mix(c,float3(.0017,.0021,.0032),sstep(-s,s,a-h));
  if(h<0.){ float z=15.*900./(1.-h); float2 g=float2(p.x*z/900.+uD,z); float f=atTiled(noi,g*float2(.0011,.0030)).r*.6+atTiled(noi,g*float2(.0041,.0110)).g*.4;
    float3 k=float3(.0021,.0025,.0033)+float3(.0085,.0098,.0150)*sstep(.56,.70,f)*sstep(0.,-26.,h)+uSnow*float3(.018,.021,.030)*(.5+f);
    if(uWater>.003){ float r=atTiled(noi,g*float2(.0095,.030)+float2(0.,uT*.05)).g*.55+atTiled(noi,g*float2(.031,.075)-float2(uT*.03,0.)).b*.45; k=mix(k,float3(.0030,.0044,.0085)+float3(.030,.026,.030)*exp(h/46.)*(.4+uGlow)+float3(.014,.018,.028)*sstep(.44,.66,r),uWater); }
    c=mix(c,k,sstep(0.,-3.-s,h)); }
  return float4(c*uG,1.); }
};
#undef uC
#undef uT
#undef uG
#undef uD
#undef uGlow
#undef uSnow
#undef uWater
#undef uS
#undef uW
fragment float4 bgTrainPixel(ScreenOut in [[stage_in]], constant U_bgTrain &u [[buffer(0)]], texture2d<float> noi [[texture(0)]]) {
    P_bgTrain s = { &u, noi, in.uv, in.at.xy };
    return s.shade(float2((in.uv.x - .5) * u.uW, in.uv.y * H));
}

// ---- bgPlane
struct U_bgPlane { float uC; float uT; float uG; float uD; float uK; float uAu; float2 uS; float3 uMo; float4 uSt; float uW; };
// 舷窗外：云海、月亮、云底下透上来的城。uD 飞了多少米；uSt 雷暴云（在哪、这一刻多亮、有没有）；uAu 极光
#define uC (U_->uC)
#define uT (U_->uT)
#define uG (U_->uG)
#define uD (U_->uD)
#define uK (U_->uK)
#define uAu (U_->uAu)
#define uS (U_->uS)
#define uMo (U_->uMo)
#define uSt (U_->uSt)
#define uW (U_->uW)
struct P_bgPlane {
    constant U_bgPlane *U_;
    texture2d<float> noi;
    float2 uv;
    float2 FC;
float2 U(float2 p){ return float2(p.x/uW+.5,p.y/H); }
float2 UC(float2 p){ return float2(p.x/620.+.5,p.y/H); }
float4 shade(float2 p){ p-=uS; float hz=452.,h=hz-p.y,up=max(h,0.),b=max(log2(1.+uC*.35),0.);
// 万米高空的天：星星、极光、月亮、远处的雷暴云。靠窗和驾驶舱共用
  float3 sky=float3(.0026,.0050,.0140)+float3(.0085,.0150,.0350)*exp(-up/190.),low=float3(.030,.040,.068); float3 c=sky+low*exp(-up/36.);
  c+=sstep(.9988,1.,hash(floor(p*2.)))*float3(.42,.46,.55)*sstep(30.,170.,up)*sstep(4.,.4,uC);
  if(uAu>.003){ float x=p.x+20.*sin(p.y*.012+uT*.17),f=34.*sin(x*.017+uT*.21)+12.*sin(x*.041-uT*.33),y=(p.y-(286.+f))/(88.+34.*sin(x*.023+uT*.4));
    float ray=atTiled(noi,float2(x*.0085+uT*.004,.31)).g*.6+atTiled(noi,float2(x*.031-uT*.009,.62)).b*.4,v=sstep(.07,-.15,y)*exp(-max(-y,0.)*2.1);
    c+=uAu*(float3(.040,.33,.155)*v*sstep(.26,.78,ray)+float3(.14,.045,.30)*exp(-sq((y+1.05)/.55))*sstep(.4,.7,ray)*.5)*sstep(0.,60.,up); }
  float2 m=p-uMo.xy; float r=length(m),R=uMo.z+uC; c+=float3(1.,.95,.86)*3.4*sq(uMo.z/R)*sstep(R+.8,R-.8-uC*.3,r)+float3(.075,.085,.110)*exp(-r/26.)+float3(.012,.015,.024)*exp(-r/110.);
  if(uSt.w>.003){ float2 q=p-uSt.xy; float n=atTiled(noi,q*float2(.0013,.0019)+.2).r*.68+atTiled(noi,q*float2(.0036,.0048)+.5).g*.32,hh=-q.y,m1=(n-.5)*2.;   // 底下连着云海，顶上摊开成一片
    float w=60.+40.*sstep(40.,72.,hh)+34.*sstep(18.,-4.,hh)+34.*m1,tp=76.+22.*m1,k=sstep(w+9.+uC,w-15.-uC,abs(q.x))*sstep(tp+4.+uC,tp-10.-uC,hh)*uSt.w;
    float3 cb=mix(float3(.0125,.0175,.0330),float3(.0070,.0100,.0200),sstep(70.,0.,hh))+float3(.050,.060,.088)*sstep(.44,.72,n+.14*q.x/w)*(.35+.65*sstep(10.,70.,hh));
    float2 o=(q-float2(14.*sin(uSt.x*3.1+floor(uT*2.)),-34.))/float2(44.,30.); cb+=uSt.z*(float3(.62,.58,.98)*exp(-dot(o,o))*(.34+.95*sstep(.26,.80,n))+float3(.045,.045,.085)); c=mix(c,cb,k); c+=uSt.z*uSt.w*float3(.040,.044,.085)*exp(-length(q)/90.); }
  float gl=.45+1.15*exp(-sq((p.x-uMo.x)/92.)),town=0.;
  for(float i=0.;i<7.;i++){   // 一层一层的云头：近的大、远的小，月光照着顶上，底下是暗的
    float k=i/6.,y0=hz+1.+118.*k*k*k+26.*k*k+7.*k,amp=2.2+30.*k*k+8.*k,sc=.0150-.0112*sqrt(k),z=2100.*900./(y0-hz+7.),x=p.x+uD*900./z+i*317.;
    float n=atTiledBias(noi,float2(x*sc*.34,i*.137+.05),b*.6).r*.62+atTiledBias(noi,float2(x*sc*.52+.3,i*.171+.4),b).g*.38,top=y0-amp*2.1*(n-.36),d=p.y-top,soft=.8+uC*.55+2.2*k; if(d<-soft*2.) continue;
    float puff=atTiledBias(noi,float2(x*sc*.75,p.y*sc*1.5+i*.23),b).g*.6+atTiledBias(noi,float2(x*sc*.95+.2,p.y*sc*1.9+i*.31),b).b*.4;
    float lit=exp(-max(d,0.)/(3.+17.*k))*(.45+1.1*puff)+.34*sstep(.50,.72,puff)*exp(-max(d,0.)/(12.+70.*k));
    float3 cl=mix(float3(.0072,.0110,.0245),float3(.0052,.0078,.0165),k)+float3(.118,.140,.190)*gl*lit*(1.-.25*k);
    town=sstep(.52,.70,atTiledBias(noi,float2(x*sc*.16,i*.21+.6),b).r)*exp(-max(d,0.)/(7.+30.*k)*.5)*sstep(0.,6.+16.*k,d); cl+=float3(.30,.125,.042)*town*(.20+.8*uK)*(.5+puff);
    float gap=uK*sstep(.54,.40,puff)*sstep(4.,14.,d); cl=mix(cl,float3(.0040,.0048,.0085)+float3(.050,.026,.012)*uK,gap*.9);
    if(uSt.w>.003) cl+=uSt.z*uSt.w*float3(.10,.11,.20)*exp(-sq((p.x-uSt.x)/110.))*(1.-k); if(uAu>.003) cl+=uAu*float3(.006,.045,.022)*lit;
    cl=mix(cl,sky+low*.95,(1.-k)*(1.-k)*.62); c=mix(c,cl,sstep(-soft,soft,d)); }
  return float4(c*uG,1.); }
};
#undef uC
#undef uT
#undef uG
#undef uD
#undef uK
#undef uAu
#undef uS
#undef uMo
#undef uSt
#undef uW
fragment float4 bgPlanePixel(ScreenOut in [[stage_in]], constant U_bgPlane &u [[buffer(0)]], texture2d<float> noi [[texture(0)]]) {
    P_bgPlane s = { &u, noi, in.uv, in.at.xy };
    return s.shade(float2((in.uv.x - .5) * u.uW, in.uv.y * H));
}

// ---- bgAhead
struct U_bgAhead { float uC; float uT; float uG; float uD; float uK; float uAu; float2 uS; float3 uMo; float4 uSt; float uW; };
// 驾驶舱：贴着云顶往前飞，云头一排一排迎面过来。uD 飞了多少米；uK 云散开了几成（快到的时候，底下是一片灯）
#define uC (U_->uC)
#define uT (U_->uT)
#define uG (U_->uG)
#define uD (U_->uD)
#define uK (U_->uK)
#define uAu (U_->uAu)
#define uS (U_->uS)
#define uMo (U_->uMo)
#define uSt (U_->uSt)
#define uW (U_->uW)
struct P_bgAhead {
    constant U_bgAhead *U_;
    texture2d<float> noi;
    float2 uv;
    float2 FC;
float2 U(float2 p){ return float2(p.x/uW+.5,p.y/H); }
float2 UC(float2 p){ return float2(p.x/620.+.5,p.y/H); }
float4 shade(float2 p){ p-=uS; float hz=452.,h=hz-p.y,up=max(h,0.),b=max(log2(1.+uC*.35),0.),vx=p.x+66.;
// 万米高空的天：星星、极光、月亮、远处的雷暴云。靠窗和驾驶舱共用
  float3 sky=float3(.0026,.0050,.0140)+float3(.0085,.0150,.0350)*exp(-up/190.),low=float3(.030,.040,.068); float3 c=sky+low*exp(-up/36.);
  c+=sstep(.9988,1.,hash(floor(p*2.)))*float3(.42,.46,.55)*sstep(30.,170.,up)*sstep(4.,.4,uC);
  if(uAu>.003){ float x=p.x+20.*sin(p.y*.012+uT*.17),f=34.*sin(x*.017+uT*.21)+12.*sin(x*.041-uT*.33),y=(p.y-(286.+f))/(88.+34.*sin(x*.023+uT*.4));
    float ray=atTiled(noi,float2(x*.0085+uT*.004,.31)).g*.6+atTiled(noi,float2(x*.031-uT*.009,.62)).b*.4,v=sstep(.07,-.15,y)*exp(-max(-y,0.)*2.1);
    c+=uAu*(float3(.040,.33,.155)*v*sstep(.26,.78,ray)+float3(.14,.045,.30)*exp(-sq((y+1.05)/.55))*sstep(.4,.7,ray)*.5)*sstep(0.,60.,up); }
  float2 m=p-uMo.xy; float r=length(m),R=uMo.z+uC; c+=float3(1.,.95,.86)*3.4*sq(uMo.z/R)*sstep(R+.8,R-.8-uC*.3,r)+float3(.075,.085,.110)*exp(-r/26.)+float3(.012,.015,.024)*exp(-r/110.);
  if(uSt.w>.003){ float2 q=p-uSt.xy; float n=atTiled(noi,q*float2(.0013,.0019)+.2).r*.68+atTiled(noi,q*float2(.0036,.0048)+.5).g*.32,hh=-q.y,m1=(n-.5)*2.;   // 底下连着云海，顶上摊开成一片
    float w=60.+40.*sstep(40.,72.,hh)+34.*sstep(18.,-4.,hh)+34.*m1,tp=76.+22.*m1,k=sstep(w+9.+uC,w-15.-uC,abs(q.x))*sstep(tp+4.+uC,tp-10.-uC,hh)*uSt.w;
    float3 cb=mix(float3(.0125,.0175,.0330),float3(.0070,.0100,.0200),sstep(70.,0.,hh))+float3(.050,.060,.088)*sstep(.44,.72,n+.14*q.x/w)*(.35+.65*sstep(10.,70.,hh));
    float2 o=(q-float2(14.*sin(uSt.x*3.1+floor(uT*2.)),-34.))/float2(44.,30.); cb+=uSt.z*(float3(.62,.58,.98)*exp(-dot(o,o))*(.34+.95*sstep(.26,.80,n))+float3(.045,.045,.085)); c=mix(c,cb,k); c+=uSt.z*uSt.w*float3(.040,.044,.085)*exp(-length(q)/90.); }
  if(h<1.){ float y=1.-h,z=900.*900./y; float2 g=float2(vx*z/900.,z+uD*.5); float f=atTiledBias(noi,g*float2(.00021,.00012),b).r*.6+atTiledBias(noi,g*float2(.0009,.0005),b).g*.4;   // 云底下的地
    c=mix(c,float3(.0024,.0030,.0052)+float3(.0050,.0060,.0090)*sstep(.45,.70,f)+float3(.026,.0125,.0052)*sstep(.40,.74,f)*uK+(sky+low*.95)*exp(-y/mix(60.,20.,uK))+float3(.030,.016,.010)*uK*exp(-y/26.),sstep(0.,2.5,y)); }
  float gl=.45+1.1*exp(-sq((p.x-uMo.x)/110.)),row=floor(uD/520.);
  float3 all=float3(0.); float left=1.;
  for(float i=0.;i<15.;i++){   // 从近往远，挡严了就不用再往后算；近的一排一排过来，最远的四排不动
    float n0=i<11.?row+2.+i:(14.-i)*7.+.5,z=i<11.?n0*520.-uD+420.:60000./(1.+(14.-i)*1.9),q=900./z,y0=hz+430.*q,x=vx/q+n0*1731.; if(z<900.||p.y<y0-190.*q-3.) continue;
    float n=atTiledBias(noi,float2(x*.00023,n0*.137+.05),b*.6).r*.70+.46*abs(atTiledBias(noi,float2(x*.00014+.3,n0*.171+.4),b).g-.5)+.20*abs(atTiledBias(noi,float2(x*.00036+.1,n0*.191+.7),b).g-.5)+.09,top=y0-205.*q*2.1*(n-.36),d=(p.y-top)/q,soft=(.8+uC*.55)/q+9.; if(d<-soft*2.) continue;
    float hh=(p.y-y0)/q,puff=atTiledBias(noi,float2(x*.00062,hh*.00125+n0*.23),b).g*.6+atTiledBias(noi,float2(x*.00088+.2,hh*.0017+n0*.31),b).b*.4,m=max(d,0.);
    float lit=exp(-m/42.)*(.45+1.1*puff)+.40*sstep(.50,.72,puff)*exp(-m/190.);
    float3 cl=mix(float3(.0050,.0076,.0165),float3(.0072,.0110,.0245),exp(-m/160.))+float3(.118,.140,.190)*gl*lit;
    if(uSt.w>.003) cl+=uSt.z*uSt.w*float3(.10,.11,.20)*exp(-sq((p.x-uSt.x)/110.))*sstep(3000.,9000.,z); if(uAu>.003) cl+=uAu*float3(.006,.045,.022)*lit;
    cl=mix(cl,sky+low*.95,1.-exp(-z/11000.)); float a=sstep(-soft,soft,d)*(i<11.?sstep(6900.,6000.,z):1.)*(1.-sstep(.34,.66,uK+.55*(puff-.5))); all+=cl*a*left; left*=1.-a; if(left<.01) break; }
  c=all+c*left;
  return float4(c*uG,1.); }
};
#undef uC
#undef uT
#undef uG
#undef uD
#undef uK
#undef uAu
#undef uS
#undef uMo
#undef uSt
#undef uW
fragment float4 bgAheadPixel(ScreenOut in [[stage_in]], constant U_bgAhead &u [[buffer(0)]], texture2d<float> noi [[texture(0)]]) {
    P_bgAhead s = { &u, noi, in.uv, in.at.xy };
    return s.shade(float2((in.uv.x - .5) * u.uW, in.uv.y * H));
}

// ---- bgBelow
struct U_bgBelow { float uC; float uT; float uG; float uD; float uK; float2 uS; float4 uSt; float uW; };
// 往下看：万米底下的田、河、路和一片一片的灯火往后退，薄云从中间飘过去。uD 退了多少点（一点十一米）；uK 底下有多热闹；uSt 云里打闪（在哪、多亮、有没有）
#define uC (U_->uC)
#define uT (U_->uT)
#define uG (U_->uG)
#define uD (U_->uD)
#define uK (U_->uK)
#define uS (U_->uS)
#define uSt (U_->uSt)
#define uW (U_->uW)
struct P_bgBelow {
    constant U_bgBelow *U_;
    texture2d<float> noi;
    float2 uv;
    float2 FC;
float2 U(float2 p){ return float2(p.x/uW+.5,p.y/H); }
float2 UC(float2 p){ return float2(p.x/620.+.5,p.y/H); }
float4 shade(float2 p){ p-=uS; float2 g=float2(p.x,p.y-uD); float b=max(log2(1.+uC*.5),0.),sharp=1./(1.+uC*.55);
  float t0=atTiledBias(noi,g*.00046,b*.4).r*.64+atTiledBias(noi,g*.0013+.31,b).r*.36,t=sstep(.62-.24*uK,.80-.20*uK,t0),core=sstep(.74-.22*uK,.90-.20*uK,t0);
  float2 f=float2(g.x*.94+g.y*.34,g.y*.94-g.x*.34),fc=floor(f/float2(31.,47.)); float plot=hash(fc),far=atTiledBias(noi,g*.0021+.7,b).g;   // 一块一块的田
  float3 c=float3(.0026,.0031,.0046)*(.62+.55*far)+float3(.0016,.0018,.0022)*(plot-.4)*(1.-.8*t)*sharp;
  float rv=170.*sin(g.y*.0031+.6)+58.*sin(g.y*.0083+2.1)+15.*sin(g.y*.0231)-30.,rw=6.+4.*sin(g.y*.0057+1.)+5.*atTiled(noi,float2(.31,g.y*.0011)).g,rd=abs(g.x-rv)*.80-rw,wet=sstep(1.4+uC,-1.4-uC,rd);   // 一条河，月光在水面上晃过去
  c=mix(c,float3(.0032,.0046,.0082)+float3(.115,.120,.130)*exp(-dot(p-float2(-80.,270.),(p-float2(-80.,270.))/float2(5200.,17000.)))*(.62+.6*atTiled(noi,g*float2(.021,.013)+uT*.008).g),wet); t*=1.-wet; core*=1.-wet;
  float2 cell=floor(g/290.+.5*atTiled(noi,g*.0009).rg); float a=hash(cell+7.3)*1.57,ca=cos(a),sa=sin(a); float2 q=float2(g.x*ca+g.y*sa,g.y*ca-g.x*sa);   // 街：每一片朝向不一样，灯一盏一盏排在路上
  float2 st=float2(13.,8.5),l1=float2(floor(q.y/st.x),floor(q.x/st.y)); float e1=abs(fract(q.y/st.x)-.5)*st.x,e2=abs(fract(q.x/st.y)-.5)*st.y,u1=q.x/3.2+hash(float2(l1.x,1.7)),u2=q.y/3.2+hash(float2(l1.y,5.1));
  float k1=hash(float2(floor(u1),l1.x)),k2=hash(float2(l1.y,floor(u2)+91.)),on1=step(.30,hash(float2(l1.x,3.3))),on2=step(.42,hash(float2(l1.y,8.8)));
  float w1=sstep(1.35,.25,length(float2((fract(u1)-.5)*3.2,e1)))*on1*k1*k1,w2=sstep(1.35,.25,length(float2((fract(u2)-.5)*3.2,e2)))*on2*k2*k2;
  float2 av=float2(abs(fract(q.y/78.)-.5)*78.,abs(fract(q.x/104.)-.5)*104.); float main1=sstep(1.7,.5,av.x)+sstep(1.7,.5,av.y);   // 大路
  float2 h1=floor(g/2.6); float room=step(.90,hash(h1))*sstep(1.2,.3,length(fract(g/2.6)*2.6-1.3))*hash(h1+3.1);   // 一户一户的窗
  float3 amber=float3(1.,.50,.15),pale=float3(.92,.90,.80); float warm=step(.26,hash(cell+2.2));
  c+=mix(pale,amber,warm)*(w1+w2)*(.85*t+1.1*core)*sharp+amber*main1*(.10+.55*atTiled(noi,q*.09).b)*t*sharp+mix(amber,pale,hash(h1+9.7))*room*(.05*far+.55*t+.5*core)*sharp;
  c+=float3(.030,.0135,.0046)*t*(.45+far)+float3(.052,.027,.012)*core*(.5+far)+(float3(.10,.050,.018)*t+float3(.12,.07,.03)*core)*(1.-sharp);
  float2 y=float2(p.x,p.y-uD*2.1); float n=atTiledBias(noi,y*float2(.00072,.00088)+.2,b*.4).r*.70+atTiledBias(noi,y*float2(.0011,.0013)+.5,b).g*.22+atTiledBias(noi,y*.0024,b).b*.08,cl=sstep(.50,.72,n)*.78;   // 薄云
  c=c*(1.-cl)+cl*(float3(.034,.041,.060)*sstep(.36,.78,n)+float3(.0050,.0060,.0090)+float3(.034,.016,.007)*t);
  if(uSt.w>.003){ float2 o=(p-uSt.xy)/float2(128.,150.); float m=atTiledBias(noi,(p-uSt.xy)*.0021+uSt.x*.01,b).r*.60+atTiledBias(noi,(p-uSt.xy)*.0024,b).g*.32+atTiledBias(noi,(p-uSt.xy)*.0036,b).b*.08,body=sstep(1.12,.50,length(o)+1.5*(.5-m))*uSt.w;   // 底下一团雷雨云，从里头亮起来
    float2 o2=o*1.5-float2(.3*sin(uSt.x+floor(uT*2.)),.2); c=mix(c,float3(.018,.023,.036)*(.4+1.5*sstep(.38,.68,m)),body*.97)+body*uSt.z*(float3(.46,.44,.80)*exp(-dot(o2,o2)*1.9)*(.18+1.25*sstep(.34,.70,m))+float3(.04,.04,.075)); }
  return float4(c*uG,1.); }
};
#undef uC
#undef uT
#undef uG
#undef uD
#undef uK
#undef uS
#undef uSt
#undef uW
fragment float4 bgBelowPixel(ScreenOut in [[stage_in]], constant U_bgBelow &u [[buffer(0)]], texture2d<float> noi [[texture(0)]]) {
    P_bgBelow s = { &u, noi, in.uv, in.at.xy };
    return s.shade(float2((in.uv.x - .5) * u.uW, in.uv.y * H));
}

// ---- bgRails
struct U_bgRails { float uC; float uT; float uG; float uD; float uGlow; float uSnow; float uWater; float uLead; float uHill; float2 uS; float2 uTu; float4 uTr; float uW; };
// 高铁的司机位和车尾：高架桥上的两条线路，正对着眼睛。uD 走了多少米（车尾往回看，是负的）；uLead 1 是车头，自己的大灯照着路，0 是车尾，两盏红灯照着；
// uTr 自己这条、旁边那条、左右两道矮墙各在哪（米）；uTu 隧道从多远到多远；uHill 洞口的山露出来几成
#define uC (U_->uC)
#define uT (U_->uT)
#define uG (U_->uG)
#define uD (U_->uD)
#define uGlow (U_->uGlow)
#define uSnow (U_->uSnow)
#define uWater (U_->uWater)
#define uLead (U_->uLead)
#define uHill (U_->uHill)
#define uS (U_->uS)
#define uTu (U_->uTu)
#define uTr (U_->uTr)
#define uW (U_->uW)
struct P_bgRails {
    constant U_bgRails *U_;
    texture2d<float> noi;
    float2 uv;
    float2 FC;
float2 U(float2 p){ return float2(p.x/uW+.5,p.y/H); }
float2 UC(float2 p){ return float2(p.x/620.+.5,p.y/H); }
float4 shade(float2 p){ p-=uS; float2 v=p-float2(-66.,436.); float s=1.+uC*.9,h=-v.y,up=max(h,0.),near=1e9,cx=(uTr.x+uTr.y)*.5;
  float3 c=float3(.0024,.0040,.0100)+float3(.0090,.0125,.0250)*exp(-up/180.)+float3(.060,.036,.027)*exp(-up/44.)*(.26+1.5*uGlow*exp(-sq(v.x/170.)));
  float2 q=float2(v.x*.0011+uT*.00006,p.y*.0034); float n=atTiled(noi,q).r*.65+atTiled(noi,q*2.4+.3).r*.35,cl=sstep(.46,.72,n)*sstep(4.,80.,up);
  c+=cl*(float3(.016,.012,.013)*exp(-up/130.)+float3(.0022,.0028,.0046)); c+=sstep(.9994,1.,hash(floor(p*2.)))*float3(.34,.37,.44)*(1.-cl)*sstep(60.,240.,up)*sstep(5.,.5,uC);
  float a=5.+24.*sstep(.36,.70,atTiled(noi,float2(v.x*.00105+.21+uD*2e-6,.13)).r)+5.*atTiled(noi,float2(v.x*.0034,.52)).r; c=mix(c,float3(.0074,.0088,.0145)+float3(.012,.008,.007)*uGlow*exp(-max(a-up,0.)/16.),sstep(-s,s,a-h));
  a=1.+11.*sstep(.36,.70,atTiled(noi,float2(v.x*.0024+.6+uD*6e-6,.44)).r)+4.*atTiled(noi,float2(v.x*.0120,.31)).g; c=mix(c,float3(.0032,.0040,.0066),sstep(-s,s,a-h));
  if(h<0.){ float z=15.*900./(1.-h); float2 g=float2(v.x*z/900.,z+uD); float f=atTiled(noi,g*float2(.0036,.0011)).r*.6+atTiled(noi,g*float2(.0130,.0034)).g*.4;   // 桥底下的地，或者江面
    float3 k=float3(.0020,.0024,.0032)+float3(.0070,.0082,.0128)*sstep(.54,.70,f)*sstep(0.,-26.,h)+uSnow*float3(.018,.021,.030)*(.5+f);
    if(uWater>.003){ float r=atTiled(noi,g*float2(.0095,.0060)+float2(uT*.02,0.)).g*.55+atTiled(noi,g*float2(.034,.018)-float2(uT*.03,0.)).b*.45; k=mix(k,float3(.0030,.0044,.0085)+float3(.030,.026,.030)*exp(h/46.)*(.4+uGlow)+float3(.016,.020,.030)*sstep(.44,.66,r),uWater); }
    c=mix(c,k,sstep(0.,-3.-s,h));
    float zd=3.5*900./max(v.y,.5),X=v.x*zd/900.,m=zd+uD,wl=v.x<0.?-uTr.z:uTr.w,zw=wl*900./max(abs(v.x),.02),hw=3.1-v.y*zw/900.,px=zd/900.*(.6+uC*.8),dark=step(uTu.x,zd)*step(zd,uTu.y),in2=step(uTu.x,zw)*step(zw,uTu.y);
    float beam=uLead*sstep(3.,20.,zd)*exp(-zd/72.)*exp(-sq((X-uTr.x)/(1.9+zd*.060))),red=(1.-uLead)*.30*exp(-zd/19.)*exp(-sq((X-uTr.x)/2.4));
    if(hw<-.4||dark*in2>.5){   // 桥面：两条水泥的道床，上面的钢轨
      float bed=sstep(1.34+px,1.24-px,min(abs(X-uTr.x),abs(X-uTr.y))),r1=abs(abs(X-uTr.x)-.72),r2=abs(abs(X-uTr.y)-.72),w=.036,rail=min(1.,w/px)*sstep(w+px,max(w-px,0.),min(r1,r2)),own=step(r1,r2);
      float st=atTiled(noi,float2(X*.13+.2,m*.0019)).r*.55+atTiled(noi,float2(X*.55,m*.0052)).g*.45,jn=1.-.45*sstep(1.7+px,.15,abs(fract(m/32.)-.5)*32.);   // 糊成一道道往后拉的纹路，三十多米一道接缝
      float3 al=float3(.0105,.0110,.0128)*(.45+.75*bed)*(.62+.8*st)*jn,k2=al*(.24+.10*uSnow)+al*float3(1.,.93,.78)*8.5*beam+al*float3(9.,.7,.4)*red;
      if(dark>.5){ float lp=abs(fract(m/25.)-.5)*25.; k2=al*float3(1.,.80,.52)*(.42+1.25*exp(-lp/5.))*(.55+.45*exp(-zd/160.))+al*float3(1.,.93,.78)*7.*beam+al*float3(6.,.5,.3)*red; }
      k2=mix(k2,float3(.0120,.0135,.0185)+float3(.95,.90,.78)*.26*uLead*own*sstep(4.,26.,zd)*exp(-zd/130.)+float3(.060,.040,.028)*uGlow*exp(-zd/900.)*sstep(60.,400.,zd)+float3(.55,.05,.03)*red*own+float3(.05,.040,.026)*dark,rail); c=k2; near=zd; }
    else if(hw<1.05&&zw>0.&&in2<.5){   // 两边的矮墙，顶上一道亮边
      float st=atTiled(noi,float2((zw+uD)*.0026,hw*.21+.3)).g,cap2=sstep(.90,.98,hw),jn=1.-.4*sstep(1.8,.2,abs(fract((zw+uD)/32.)-.5)*32.); float3 al=float3(.0100,.0104,.0120)*(.6+.7*st)*jn;
      c=al*(.20+.55*cap2)+al*float3(1.,.93,.78)*uLead*(3.2+3.*cap2)*sstep(6.,30.,zw)*exp(-zw/78.)+al*float3(1.7,.14,.08)*(1.-uLead)*exp(-zw/15.); near=zw; } }
  if(uTu.y>0.){ float2 d=float2(v.x,-v.y)/900.,o=float2(-cx,1.0); float R=6.9,A=dot(d,d)+1e-7,B=dot(o,d),C=dot(o,o)-R*R,zc=(-B+sqrt(max(B*B-A*C,0.)))/A;
    if(uTu.x>0.&&near>uTu.x&&zc<uTu.x&&uHill>.003){   // 洞口：一圈水泥，外头是山
      float2 w=o+d*uTu.x; float r=length(w),lamp=uLead*exp(-uTu.x/70.)*exp(-dot(w,w)/190.)+(1.-uLead)*.10*exp(-uTu.x/40.),tp=(27.+12.*atTiled(noi,float2(w.x*.0036+.2,.4)).r+3.*atTiled(noi,float2(w.x*.021,.7)).g)*uHill,pz=uTu.x/900.*(1.+uC);
      float hill=sstep(pz,-pz,w.y-tp),ring=sstep(R+1.5+pz,R+1.5-pz,r); float3 k=mix(float3(.0013,.0016,.0022)+float3(.030,.034,.026)*lamp*(.4+atTiled(noi,w*.03).g),float3(.0052,.0054,.0062)+float3(.115,.105,.085)*lamp,ring); c=mix(c,k,max(hill,ring)*sstep(0.,.15,uHill)); }
    else if(near>zc&&zc>uTu.x&&zc<uTu.y){   // 洞壁：两边一盏一盏的灯照出一圈一圈
      float2 w=o+d*zc; float an=atan2(w.y-1.2,abs(w.x)),lp=abs(fract((zc+uD)/25.)-.5)*25.,st=atTiled(noi,float2(an*.35,(zc+uD)*.0021)).g,rib=1.-.35*sstep(1.6,.2,abs(fract((zc+uD)/25.+.5)-.5)*25.);
      c=float3(.0105,.0102,.0100)*(.55+.8*st)*rib*(float3(1.,.80,.52)*(.40+2.3*exp(-lp/3.4)*exp(-sq(an/.55))+.8*exp(-lp/7.))*(.45+.55*exp(-zc/170.))+float3(1.,.93,.78)*2.6*uLead*exp(-zc/46.)*sstep(3.,18.,zc)+float3(1.1,.10,.06)*(1.-uLead)*exp(-zc/9.)); } }
  return float4(c*uG,1.); }
};
#undef uC
#undef uT
#undef uG
#undef uD
#undef uGlow
#undef uSnow
#undef uWater
#undef uLead
#undef uHill
#undef uS
#undef uTu
#undef uTr
#undef uW
fragment float4 bgRailsPixel(ScreenOut in [[stage_in]], constant U_bgRails &u [[buffer(0)]], texture2d<float> noi [[texture(0)]]) {
    P_bgRails s = { &u, noi, in.uv, in.at.xy };
    return s.shade(float2((in.uv.x - .5) * u.uW, in.uv.y * H));
}

// ---- bgSea
struct U_bgSea { float uC; float uT; float uG; float uWash; float uCloud; float2 uS; float3 uMo; float uW; };
// 海边：月亮、海、一排排推上来的浪、冲上沙滩的水（2026-12-30 重画：早先月光是一颗颗白点，浪是几团灰影，看着假）。
// 海面照真的算：几道长短不一的浪叠在一起，每一点歪向哪就映哪一片天、对不对得上月亮。远处看不清的小浪算成「糙」，
// 月光在那儿化成一整道光柱；近处的浪看得清，月光碎成一闪一闪的亮片。浪十一秒一排推上来，碎成白沫，冲上沙滩，退下去留一片湿沙映着月亮。
// uWash 冲上沙滩的水到哪了（0 退到底，1 冲到最高，跟着同样的十一秒走）
#define uC (U_->uC)
#define uT (U_->uT)
#define uG (U_->uG)
#define uWash (U_->uWash)
#define uCloud (U_->uCloud)
#define uS (U_->uS)
#define uMo (U_->uMo)
#define uW (U_->uW)
struct P_bgSea {
    constant U_bgSea *U_;
    texture2d<float> noi;
    float2 uv;
    float2 FC;
float2 U(float2 p){ return float2(p.x/uW+.5,p.y/H); }
float2 UC(float2 p){ return float2(p.x/620.+.5,p.y/H); }
// 天：s 是画面上的位置，up 比天边高多少；带云和月亮的光晕，不带星星和月亮本身。cl 是那儿有几成云
float3 heaven(float2 s,float up,thread float &cl){ float2 m=s-uMo.xy; float r=length(m),near=exp(-r/90.);
  float3 c=float3(.0021,.0037,.0096)+float3(.0066,.0110,.0225)*exp(-up/170.)+float3(.014,.018,.027)*exp(-up/30.);
  float2 q=float2(s.x*.0010+uT*.0004,s.y*.0030); float n=atTiled(noi,q).r*.62+atTiled(noi,q*2.3+.4).r*.38; cl=sstep(.50-.14*uCloud,.76-.10*uCloud,n)*sstep(0.,70.,up);
  c+=cl*(float3(.0060,.0078,.0120)+float3(.075,.078,.085)*near);
  return c+(float3(.085,.086,.090)*exp(-r/22.)+float3(.016,.019,.026)*exp(-r/110.))*(1.-.75*cl); }
// 一道浪在水面 w（米：x 往右，z 往远）处的斜率；d 往哪走（朝岸是 -z），L 多长，A 多高。fp 是一个点在水面上管多长，看不清的那一份算进 z（糙）
float3 swell(float2 w,float2 d,float L,float A,float fp,float ph){ float k=TAU/L,s=A*k,r=1.-sstep(L*.20,L*.55,fp);
  return float3(d*(s*r*cos(dot(d,w)*k-sqrt(9.8*k)*uT+ph)),s*s*.5*(1.-r)); }
// 月亮照在一块朝 n 的水面上，从眼睛（v）看过去的那一份（l 朝月亮，m2 是糙）
float glint(float3 n,float3 v,float3 l,float m2){ float3 h=normalize(l+v); float c=max(dot(n,h),.05),t=(1.-c*c)/(c*c);
  return exp(-t/m2)/(3.1416*m2*c*c*c*c); }
float4 shade(float2 p){ p-=uS; float hz=430.,y=p.y-hz,s=1.+uC,cl=0.,ph=fract(uT/11.); float3 c=float3(0.);
  if(y<1.){ float up=max(-y,0.); c=heaven(p,up,cl);
    c+=sstep(.9992,1.,hash(floor(p*2.)))*float3(.40,.44,.54)*(1.-cl)*sstep(20.,160.,up)*sstep(4.,.4,uC);
    float2 m=p-uMo.xy; float r=length(m),R=uMo.z+uC,mare=.82+.28*atTiled(noi,m*.011+.2).r-.2*atTiled(noi,m*.028+.6).r;
    c+=float3(1.,.94,.82)*3.0*mare*sq(uMo.z/R)*sstep(R+.8,R-.8-uC*.3,r)*(1.-.75*cl);
    c+=float3(.007,.009,.014)*exp(-up/5.); }   // 天边贴着海的那一道亮
  if(y>-1.){ float yy=max(y,.4),z=6300./yy,fp=s*z*z/6300.; float2 w=float2(p.x*z/900.,z);
    // 海面：两道长涌往岸上推，三道风浪斜着走，再加一层碎碎的小波纹
    float3 a=swell(w,float2(.119,-.993),17.,.16,fp,0.)+swell(w,float2(-.455,-.890),10.5,.09,fp,1.7)+swell(w,float2(.707,-.707),4.6,.045,fp,4.1)
      +swell(w,float2(-.80,-.60),2.7,.026,fp,2.3)+swell(w,float2(.38,-.925),1.55,.014,fp,5.2)+swell(w,float2(-.30,-.954),.95,.008,fp,3.3);
    float rr=1.-sstep(.18,.7,fp); float2 rp=(atTiled(noi,w*float2(.050,.070)+float2(uT*.010,uT*.017)).rg+atTiled(noi,w*float2(.105,.150)-float2(uT*.016,-uT*.012)).gb-1.)*.15;
    float un=(a.z+.0025*(1.-rr))*(.45+1.1*atTiled(noi,float2(w.x*.0035+.2,z*.022+uT*.004)).r); float2 sl=a.xy+rp*rr; float vv=un+.0007+.0005*uC;
    // 冲上沙滩的水边：十一秒一回，每回形状不一样
    float ze=mix(23.8,19.2,uWash)+1.8*(atTiled(noi,float2(w.x*.035+.4,floor(uT/11.)*.17)).r-.5)+.25*sin(w.x*.5+uT*.7),d=z-ze,up2=ph<.42?1.:.45;
    // 一排排的浪：远处鼓起来，到跟前碎成一道白，白沫往岸上冲；后两排小一点，碎了就散
    float foam=0.;
    if(z<120.) for(float i=0.;i<3.;i++){ float u=fract(ph+.55+i*.37),big=i<.5?1.:.5,zb=i<.5?36.:(i<1.5?45.:54.),ub=.30,zend=i<.5?ze+.3:zb-11.;
      float wob=6.*(atTiled(noi,float2(w.x*.012+i*.31,.37)).r-.5),go=min((u-ub)/.28,1.);
      float zc=(u<ub?mix(95.,zb,pow(u/ub,1.2)):mix(zb,zend,1.-sq(1.-max(go,0.))))+wob*(1.-.5*sstep(ub,ub+.28,u)),dz=z-zc;
      float pre=big*(1.-sstep(ub-.02,ub+.06,u))*sstep(0.,.12,u)*(1.-sstep(1.,3.,fp)),wd=dz<0.?1.6:3.6;
      sl.y+=pre*(-2.*dz/(wd*wd))*exp(-sq(dz/wd))*.55;
      float on=sstep(ub-.03,ub+.05,u+.08*(atTiled(noi,float2(w.x*.02+i*.7,.81)).g-.5)),age=max(u-ub,0.);
      float tex=sstep(.35,.75,atTiled(noi,w*float2(.09,.30)+float2(i*.3,uT*.01)).g*.6+atTiled(noi,w*float2(.22,.55)-i*.2).b*.4);
      float brk=sstep(.22,.62,atTiled(noi,float2(w.x*.045+i*.53,age*.6+i)).r),lip=on*mix(.45,1.,brk)*exp(-sq(dz/(1.3+.3*fp)))*(1.-sstep(.20,.50,age)),trail=on*sstep(-.8,.3,dz)*exp(-max(dz,0.)/(2.+age*24.))*(1.-sstep(.15,.62,age));
      foam+=big*(lip*1.5+trail*mix(.2,1.1,tex)*mix(.55,1.,brk)); sl.y+=big*on*.35*exp(-sq((dz+1.8)/1.4))*(1.-sstep(.1,.4,age)); }
    // 碎浪留在水上的一条条白沫，慢慢漂
    float drift=atTiled(noi,w*float2(.040,.22)+float2(uT*.004,0.)).g*.6+atTiled(noi,w*float2(.13,.45)+float2(0.,uT*.006)).b*.4;
    foam+=.30*sstep(.56,.80,drift)*sstep(50.,32.,z)*sstep(ze,ze+2.,z);
    foam=min(foam/(1.+uC*.12),1.)*sstep(ze,ze+.4,z);
    // 越靠岸浪越平，水越浅；沙上只剩一点点起伏
    float sheet=sstep(-.06*s,.06*s,d),calm=sstep(3.5,.3,d);
    sl=mix(sl,rp*.35,calm); vv=mix(vv,.0016,calm); float2 sd=rp*.18;
    float3 n=normalize(float3(-mix(sd.x,sl.x,sheet),1.,-mix(sd.y,sl.y,sheet))),v=-normalize(float3(p.x,-yy,900.)),rd=reflect(-v,n);
    rd.y=max(rd.y,.003); float lx=length(rd.xz),upr=900.*rd.y/lx,clr=0.,sp=1300.*sqrt(un)*sheet,sx=900.*rd.x/max(rd.z,.05); float3 sk=heaven(float2(sx,hz-upr),upr,clr);
    if(sp>2.) sk=.5*sk+.25*heaven(float2(sx,hz-max(upr-sp,0.)),max(upr-sp,0.),clr)+.25*heaven(float2(sx,hz-upr-sp),upr+sp,clr);   // 看不清的小浪朝哪歪的都有，映出来的天是一片糊着的
    float cv=max(dot(n,v),0.),fr=.02+.98*pow(1.-cv,5.),m2=2.*mix(.016,vv,sheet);
    float3 l=normalize(float3(uMo.x,hz-uMo.y,900.)),moon=float3(1.,.94,.82)*.011*(1.-.6*uCloud)*glint(n,v,l,m2)*fr/(4.*max(cv,.08));
    // 沙：干的发灰，湿的暗、会反光；水边往上一截是刚退下去的湿沙
    float grain=.82+.36*atTiled(noi,p*.023).b-.12*atTiled(noi,w*float2(.30,1.2)).g/(1.+uC*.2),wet=max(exp(min(d,0.)/1.6)*.75,.35*sstep(18.4,19.6,z));
    float3 sand=float3(.0058,.0053,.0052)*grain*mix(1.,.55,wet)*(.75+.25*sstep(844.,700.,p.y));
    float3 body=mix(float3(.0011,.0022,.0042)*(.8+.5*sstep(.45,.70,rp.x+.5)),sand*.75+float3(.0005,.0012,.0016),calm*.85);
    float refl=mix(wet,1.,sheet); float3 wc=mix(sand,body,sheet)*(1.-fr*refl)+(sk*fr+moon)*refl;
    wc+=(float3(.010,.014,.022)*exp(-y/16.)+float3(.003,.004,.0065)*exp(-y/60.))*sheet;   // 远处的海面接着天边那一道光
    // 白沫：浪头上那一道最亮；冲上来的水边是一道细细的花边，后面拖着一片小泡泡
    float edge=exp(-sq(d/(.16+.03*s)))*(.75+.5*sstep(.35,.75,atTiled(noi,w*float2(.6,2.2)+float2(uT*.02,0.)).g))*up2;
    float bub=sstep(.45,.72,atTiled(noi,w*float2(.40,1.4)+float2(-uT*.012,0.)).b*.6+atTiled(noi,w*float2(.9,3.)).g*.4)*exp(-max(d,0.)/1.3)*sheet*up2;
    float wh=min(foam+(edge+bub*.8)/(1.+uC*.12),1.);
    wc=mix(wc,float3(.17,.185,.215)*(.85+.3*sstep(80.,0.,abs(p.x-uMo.x)*z/900.))*(.6+.4*exp(-z/90.)),wh*.92);
    c=mix(c,wc,sstep(-1.,1.,y)); }
  return float4(c*uG,1.); }
};
#undef uC
#undef uT
#undef uG
#undef uWash
#undef uCloud
#undef uS
#undef uMo
#undef uW
fragment float4 bgSeaPixel(ScreenOut in [[stage_in]], constant U_bgSea &u [[buffer(0)]], texture2d<float> noi [[texture(0)]]) {
    P_bgSea s = { &u, noi, in.uv, in.at.xy };
    return s.shade(float2((in.uv.x - .5) * u.uW, in.uv.y * H));
}

// ---- bgDark
struct U_bgDark { float uT; float uG; float uFI; float4 uE; float3 uFc; float2 uS; float2 uFp; float uW; };
// 暗处：几乎什么都看不见，火头和火照到哪算哪
#define uT (U_->uT)
#define uG (U_->uG)
#define uFI (U_->uFI)
#define uE (U_->uE)
#define uFc (U_->uFc)
#define uS (U_->uS)
#define uFp (U_->uFp)
#define uW (U_->uW)
struct P_bgDark {
    constant U_bgDark *U_;
    texture2d<float> noi;
    float2 uv;
    float2 FC;
float2 U(float2 p){ return float2(p.x/uW+.5,p.y/H); }
float2 UC(float2 p){ return float2(p.x/620.+.5,p.y/H); }
float4 shade(float2 p){ p-=uS; float3 c=float3(.0021,.0019,.0022)*(.55+.9*atTiled(noi,p*float2(.0011,.0016)).r)+float3(.0060,.0036,.0022)*exp(-sq(length((p-float2(150.,620.))/float2(230.,320.))));
  float w=.75+.5*atTiled(noi,p*float2(.0024,.0019)+.3).g; c+=uFc*uFI*.050*exp(-length(p-uFp)/170.)*w+float3(1.,.30,.07)*uE.z*.020*exp(-length(p-uE.xy)/120.)*w; return float4(c*uG,1.); }
};
#undef uT
#undef uG
#undef uFI
#undef uE
#undef uFc
#undef uS
#undef uFp
#undef uW
fragment float4 bgDarkPixel(ScreenOut in [[stage_in]], constant U_bgDark &u [[buffer(0)]], texture2d<float> noi [[texture(0)]]) {
    P_bgDark s = { &u, noi, in.uv, in.at.xy };
    return s.shade(float2((in.uv.x - .5) * u.uW, in.uv.y * H));
}

// ---- frame
struct U_frame { float uKd; float uB; float uIn; float uFI; float uShut; float uDash; float uSp; float3 uPass; float3 uFc; float2 uFp; float2 uLean; float4 uE; float uW; };
// 近处的窗框：1 高铁靠窗，2 飞机靠窗，3 车头车尾的大玻璃，4 驾驶舱，5 贴着舷窗往下看。uB 虚多少，uIn 里头多亮，uPass 外头掠过去的灯照进来的光；
// uDash 台子上的仪表多亮，uSp 速度表的针指到几成；uLean 眼睛往下看了多少（抽完找远处那盏灯的时候）
#define uKd (U_->uKd)
#define uB (U_->uB)
#define uIn (U_->uIn)
#define uFI (U_->uFI)
#define uShut (U_->uShut)
#define uDash (U_->uDash)
#define uSp (U_->uSp)
#define uPass (U_->uPass)
#define uFc (U_->uFc)
#define uFp (U_->uFp)
#define uLean (U_->uLean)
#define uE (U_->uE)
#define uW (U_->uW)
struct P_frame {
    constant U_frame *U_;
    texture2d<float> noi;
    float2 uv;
    float2 FC;
float2 U(float2 p){ return float2(p.x/uW+.5,p.y/H); }
float2 UC(float2 p){ return float2(p.x/620.+.5,p.y/H); }
float4 shade(float2 p){ float3 fire=uFc*uFI*.060*exp(-length(p-uFp)/190.)+float3(1.,.30,.07)*uE.z*.030*exp(-length(p-uE.xy)/130.),c; p-=uLean; float a,g=.85+.3*atTiled(noi,p*.004).r;
  if(uKd<1.5){ float2 b=float2(uW*.5-20.,330.); float d=rbox(p-float2(0.,384.),b,62.); a=sstep(-uB,uB,d);
    float gas=sstep(12.+uB*.7,6.-uB*.7,d),bev=sstep(6.,16.+uB,d)*sstep(46.+uB,26.,d),low=sstep(690.,740.,p.y),side=sstep(uW*.5-60.,uW*.5,abs(p.x));
    c=float3(.0118,.0110,.0112)*uIn*(1.+.6*sstep(60.,-10.,p.y)); c+=bev*(float3(.0125,.0120,.0125)*uIn+uPass*(.055+.10*low+.035*side))+low*float3(.0035,.0030,.0030); c=mix(c,float3(.0022),gas*.92); c+=uPass*.012*low*exp(-max(p.y-740.,0.)/60.); }
  else if(uKd>2.5&&uKd<3.5){   // 两边的柱子往里斜，底下一溜台子，两块屏：速度表、线路图
    float2 k=float2(p.x/(1.+.050*(p.y-370.)/320.),p.y-368.); float d=rbox(k,float2(uW*.5-13.,316.),74.),low=sstep(682.,692.,p.y),e=.8+uB*.6; a=sstep(-uB,uB,d);
    float gas=sstep(15.+uB*.7,8.-uB*.7,d); c=float3(.0088,.0088,.0102)*uIn*g*(1.-.5*sstep(60.,0.,p.y)); c+=sstep(10.,24.,d)*sstep(60.,30.,d)*(float3(.0060,.0060,.0068)*uIn+uPass*.05); c=mix(c,float3(.0018,.0018,.0022),gas*.92);
    c=mix(c,(float3(.0046,.0047,.0056)+float3(.0085,.0088,.0105)*exp(-max(p.y-688.,0.)/9.))*uIn*g+uPass*.07*exp(-max(p.y-688.,0.)/26.),low*sstep(4.,12.,d));
    float2 m=p-float2(-124.,733.); float on=sstep(e,-e,rbox(m,float2(55.,27.),5.))*uDash; m.y-=16.; float r=length(m),an=atan2(-m.y,m.x),nd=mix(2.75,.40,uSp),ring=exp(-sq((r-30.)/(1.0+uB*.42)))*sstep(-.12,.05,-m.y/30.),tick=.35+.65*sstep(.36,.12,abs(fract(an*3.6)-.5));
    c+=on*(float3(.0026,.0054,.0072)+float3(.060,.180,.205)*ring*tick*(an>nd?1.35:.35)+float3(.36,.35,.30)*exp(-sq(r*sin(an-nd)/(1.0+uB*.42)))*sstep(4.,9.,r)*sstep(29.,24.,r)*step(0.,cos(an-nd)));
    m=p-float2(120.,733.); on=sstep(e,-e,rbox(m,float2(55.,27.),5.))*uDash; float ln=exp(-sq((m.y-2.)/(.9+uB*.4)))*sstep(48.,44.,abs(m.x)); c+=on*(float3(.0034,.0070,.0062)+float3(.06,.26,.13)*ln+float3(.70,.55,.22)*exp(-dot(m-float2(-44.+80.*uSp,2.),m-float2(-44.+80.*uSp,2.))/(7.+uB*uB*.5))+float3(.05,.10,.11)*exp(-sq((abs(m.y-2.)-12.)/(1.+uB*.4)))*step(.4,fract(m.x*.11))*sstep(46.,42.,abs(m.x)));
    c+=uDash*float3(.36,.15,.03)*exp(-dot(p-float2(-52.,722.),p-float2(-52.,722.))/(5.+uB*uB*.7)); }
  else if(uKd>3.5&&uKd<4.5){   // 两块风挡，中间一根柱子；底下是遮光板，仪表在它下面
    float sl=(p.y-352.)*.045; float2 l1=float2(p.x+sl+(uW*.5-27.)*.5+15.,p.y-352.),l2=float2(p.x+sl-(uW*.5+100.)*.5-22.,p.y-352.); float d=min(rbox(l1,float2((uW*.5+87.)*.5,298.),44.),rbox(l2,float2((uW*.5-56.)*.5+30.,298.),44.)),bow=652.+p.x*p.x*.00026,e=.8+uB*.6; d=max(d,p.y-bow+6.); a=sstep(-uB,uB,d);
    float gas=sstep(9.+uB*.7,4.-uB*.7,d); c=float3(.0078,.0080,.0094)*uIn*g*(1.-.55*sstep(80.,0.,p.y)); c+=sstep(3.,9.,d)*float3(.0040,.0044,.0058)*uIn; c=mix(c,float3(.0016,.0017,.0022),gas*.9);
    float y=p.y-bow; c=mix(c,float3(.0030,.0032,.0040)*uIn+float3(.0150,.0170,.0230)*uIn*exp(-max(y,0.)/5.)+uPass*.05*exp(-max(y,0.)/16.),sstep(-2.,4.,y));
    float pan=sstep(30.,33.,y); float2 w=float2(fract((p.x+6.)/33.)*33.-16.5,y-18.); float strip=sstep(e,-e,rbox(w,float2(10.,4.2),1.5)); c+=uDash*strip*float3(.20,.100,.027)*(.18+.5*step(.35,fract(w.x*.21))*sstep(3.2,1.8,abs(w.y)));   // 遮光板上那一排小数字
    c=mix(c,float3(.0052,.0054,.0064)*uIn,pan);
    float2 m=float2(p.x+129.,y-73.); float on=sstep(e,-e,rbox(m,float2(48.,38.),4.))*uDash,sg=m.y-.06*m.x-2.; float3 k=mix(float3(.0075,.030,.062),float3(.026,.0145,.0055),sstep(-e,e,sg))+float3(.13,.13,.12)*(exp(-sq(sg/(.7+uB*.35)))+.6*exp(-sq((abs(fract(sg/9.)-.5)*9.-4.5)/(.7+uB*.3)))*sstep(13.,10.,abs(m.x))*sstep(24.,20.,abs(sg))); k=mix(k,float3(.0050,.0060,.0070)+float3(.055,.060,.060)*step(.5,fract(m.y*.16+uSp*3.))*sstep(44.,42.,abs(m.x)),sstep(32.,34.,abs(m.x))); c=mix(c,k*uDash,on);   // 地平仪：天蓝地褐，两边的刻度
    m=float2(p.x+24.,y-73.); on=sstep(e,-e,rbox(m,float2(48.,38.),4.))*uDash; float2 u=m-float2(0.,30.); float r=length(u),arc=exp(-sq((r-52.)/(.8+uB*.35)))+.5*exp(-sq((r-27.)/(.8+uB*.35))); k=float3(.0026,.0040,.0050)+float3(.11,.13,.125)*arc*step(.35,fract(atan2(u.y,u.x)*5.5))+float3(.20,.035,.18)*exp(-sq((u.x+.16*u.y)/(.8+uB*.35)))*step(u.y,0.); c=mix(c,k,on);   // 航线图
    m=float2(p.x-104.,y-73.); on=sstep(e,-e,rbox(m,float2(58.,38.),4.))*uDash; u=float2(abs(m.x)-27.,m.y+12.); r=length(u); k=float3(.0026,.0044,.0042)+float3(.045,.19,.085)*exp(-sq((r-15.)/(.9+uB*.35)))*step(-.4,-u.y/15.)+float3(.12,.135,.125)*exp(-sq((abs(m.y-18.)-5.)/(.8+uB*.3)))*step(.45,fract(m.x*.09)); c=mix(c,k,on);   // 发动机
    float2 ov=float2(fract(p.x/19.)-.5,fract(p.y/17.)-.5),oc=float2(floor(p.x/19.),floor(p.y/17.)); float hv=hash(oc+4.); c+=uDash*sstep(56.,44.,p.y)*step(.52,hv)*(hv>.86?float3(.10,.34,.16):hv>.72?float3(.42,.20,.04):float3(.22,.23,.21))*exp(-dot(ov,ov)*(60./(1.+uB*.25)))*.6; }
  else { float dn=step(4.5,uKd); float2 k=p-float2(0.,mix(356.,404.,dn)),b=mix(float2(min(140.,uW*.5-50.),206.),float2(uW*.5-13.,366.),dn); float d=rbox(k,b,min(mix(126.,150.,dn),b.x)); a=sstep(-uB,uB,d);
    float2 n=normalize(k/b); float l=dot(n,float2(-.45,-.62)); float well=sstep(3.,14.,d)*sstep(54.+uB,38.,d),lip=exp(-sq((d-54.)/(5.+uB*.6)));
    c=float3(.0122,.0122,.0138)*uIn*g*(1.-.40*sstep(300.,844.,p.y)); c=mix(c,float3(.0100,.0105,.0130)*uIn*(1.+.9*max(-l,0.)*1.4)+uPass*max(-l+.35,0.)*.12,well); c+=lip*float3(.0120,.0118,.0130)*uIn*(.45+max(l,0.)); c=mix(c,float3(.0018,.0019,.0024),sstep(8.+uB*.4,2.,d));
    float y=356.-b.y+uShut,cut=sstep(uB*.7,-uB*.7,p.y-y),rim=exp(-sq((p.y-y+5.)/(4.+uB*.5))); float3 sh=float3(.0150,.0148,.0165)*uIn*g+rim*float3(.012,.0125,.0150)*uIn; float in1=(1.-a)*(1.-dn); c=c*a+sh*in1*cut; a=a+in1*cut; return float4(c+fire*a,a); }
  return float4((c+fire)*a,a); }
};
#undef uKd
#undef uB
#undef uIn
#undef uFI
#undef uShut
#undef uDash
#undef uSp
#undef uPass
#undef uFc
#undef uFp
#undef uLean
#undef uE
#undef uW
fragment float4 framePixel(ScreenOut in [[stage_in]], constant U_frame &u [[buffer(0)]], texture2d<float> noi [[texture(0)]]) {
    P_frame s = { &u, noi, in.uv, in.at.xy };
    return s.shade(float2((in.uv.x - .5) * u.uW, in.uv.y * H));
}

// ---- film
struct U_film { float uDt; float uT; float uRain; float uCap; float uFog; float uPuff; float2 uPc; float uW; };
// 窗玻璃上那层水和雾（一直留着的一张图）：红的是外面有多少水，绿的是里面起了多少雾。雾从窗底下和两边起，中间是清楚的；对着玻璃吐一口，那儿就蒙一片
#define uDt (U_->uDt)
#define uT (U_->uT)
#define uRain (U_->uRain)
#define uCap (U_->uCap)
#define uFog (U_->uFog)
#define uPuff (U_->uPuff)
#define uPc (U_->uPc)
#define uW (U_->uW)
struct P_film {
    constant U_film *U_;
    texture2d<float> wet;
    texture2d<float> noi;
    float2 uv;
    float2 FC;
float2 U(float2 p){ return float2(p.x/uW+.5,p.y/H); }
float2 UC(float2 p){ return float2(p.x/620.+.5,p.y/H); }
float4 shade(float2 p){ float4 w=atEdged(wet,uv); float n=atTiled(noi,p*float2(.0070,.0052)).g*.6+atTiled(noi,p*.021).b*.4;
  w.r+=min(uDt*uRain*(.055+.10*n),1.)*(uCap*(.35+1.3*n)-w.r);
  float low=sstep(570.,836.,p.y+90.*(n-.5)),side=sstep(uW*.5-86.,uW*.5+20.,abs(p.x)+50.*(n-.5))*sstep(60.,460.,p.y),room=uFog*min((.42+.34*n)*low+(.20+.26*n)*side,.72);
  w.g+=(room-w.g)*min(uDt*(w.g<room?.045:.11),1.); float2 d=(p-uPc)/float2(140.,150.); w.g=min(w.g+uPuff*uDt*.55*exp(-dot(d,d))*(.6+.8*n),1.); return w; }
};
#undef uDt
#undef uT
#undef uRain
#undef uCap
#undef uFog
#undef uPuff
#undef uPc
#undef uW
fragment float4 filmPixel(ScreenOut in [[stage_in]], constant U_film &u [[buffer(0)]], texture2d<float> wet [[texture(0)]], texture2d<float> noi [[texture(1)]]) {
    P_film s = { &u, wet, noi, in.uv, in.at.xy };
    return s.shade(float2((in.uv.x - .5) * u.uW, in.uv.y * H));
}

// ---- wipe
struct U_wipe { float uW; };
// 在那张图上擦一下：l：从哪到哪；e：多粗、擦哪一层（x 水，y 雾）
struct V_wipe { float4 at [[position]]; float2 q; float2 pa [[flat]]; float2 pb [[flat]]; float4 k [[flat]]; };
#define uW (U_->uW)
struct A_wipe {
    constant U_wipe *U_;
    float4 l;
    float4 e;
    float4 m;
    float2 q;
    float2 pa;
    float2 pb;
    float4 k;
float2 U(float2 p){ return float2(p.x/uW+.5,p.y/H); }
float2 UC(float2 p){ return float2(p.x/620.+.5,p.y/H); }
float2 place(float2 a){ pa=l.xy; pb=l.zw; k=e; float2 d=pb-pa; float n=length(d)+1e-4; d/=n; q=(pa+pb)*.5+d*a.x*(n*.5+e.x)+float2(-d.y,d.x)*a.y*e.x; return q; }
};
struct P_wipe {
    constant U_wipe *U_;
    float2 FC;
    float2 q;
    float2 pa;
    float2 pb;
    float4 k;
float2 U(float2 p){ return float2(p.x/uW+.5,p.y/H); }
float2 UC(float2 p){ return float2(p.x/620.+.5,p.y/H); }
float4 shade(){ float2 d=pb-pa; float h=clamp(dot(q-pa,d)/max(dot(d,d),1e-4),0.,1.),v=sstep(k.x,k.x*.62,length(q-pa-d*h))*k.w; return float4(v*k.y,v*k.z,0.,0.); }
};
#undef uW
vertex V_wipe wipeVertex(uint id [[vertex_id]], uint n [[instance_id]], constant U_wipe &u [[buffer(0)]], const device float4 *quads [[buffer(1)]]) {
    A_wipe s = { &u, quads[n * 3], quads[n * 3 + 1], quads[n * 3 + 2] };
    float2 p = s.place(float2(id & 1 ? 1. : -1., id & 2 ? 1. : -1.));
    return { float4(p.x / u.uW * 2., 1. - p.y / H * 2., 0., 1.), s.q, s.pa, s.pb, s.k };
}
fragment float4 wipePixel(V_wipe in [[stage_in]], constant U_wipe &u [[buffer(0)]]) {
    P_wipe s = { &u, in.at.xy, in.q, in.pa, in.pb, in.k };
    return s.shade();
}

// ---- drop
struct U_drop { float uW; };
// 玻璃上的水珠：红绿是往哪折、折多少，蓝是边上暗多少，透明那一路是有没有
struct V_drop { float4 at [[position]]; float2 q; float4 k [[flat]]; };
#define uW (U_->uW)
struct A_drop {
    constant U_drop *U_;
    float4 l;
    float4 e;
    float4 m;
    float2 q;
    float4 k;
float2 U(float2 p){ return float2(p.x/uW+.5,p.y/H); }
float2 UC(float2 p){ return float2(p.x/620.+.5,p.y/H); }
float2 place(float2 a){ q=a; k=e; float2 s=float2(l.z,l.z*l.w); return l.xy+a*s; }
};
struct P_drop {
    constant U_drop *U_;
    float2 FC;
    float2 q;
    float4 k;
float2 U(float2 p){ return float2(p.x/uW+.5,p.y/H); }
float2 UC(float2 p){ return float2(p.x/620.+.5,p.y/H); }
float4 shade(){ float w=1.+.16*sin(atan2(q.y,q.x)*3.+k.x*6.)+.08*sin(atan2(q.y,q.x)*5.+k.x*17.); float2 n=q*float2(1.,1.-.18*q.y)*w; float r=length(n); if(r>1.) return float4(0.);
  float a=sstep(1.,.86,r); return float4(n*a,r*r*a,a); }
};
#undef uW
vertex V_drop dropVertex(uint id [[vertex_id]], uint n [[instance_id]], constant U_drop &u [[buffer(0)]], const device float4 *quads [[buffer(1)]]) {
    A_drop s = { &u, quads[n * 3], quads[n * 3 + 1], quads[n * 3 + 2] };
    float2 p = s.place(float2(id & 1 ? 1. : -1., id & 2 ? 1. : -1.));
    return { float4(p.x / u.uW * 2., 1. - p.y / H * 2., 0., 1.), s.q, s.k };
}
fragment float4 dropPixel(V_drop in [[stage_in]], constant U_drop &u [[buffer(0)]]) {
    P_drop s = { &u, in.at.xy, in.q, in.k };
    return s.shade();
}

// ---- glass
struct U_glass { float uC; float uFlash; float3 uFog; float uW; };
// 隔着湿玻璃看出去：水多的地方化开，雾上是一片毛玻璃，每颗水珠里是颠倒的窗外
#define uC (U_->uC)
#define uFlash (U_->uFlash)
#define uFog (U_->uFog)
#define uW (U_->uW)
struct P_glass {
    constant U_glass *U_;
    texture2d<float> src;
    texture2d<float> bl1;
    texture2d<float> bl2;
    texture2d<float> wet;
    texture2d<float> drp;
    texture2d<float> noi;
    float2 uv;
    float2 FC;
float2 U(float2 p){ return float2(p.x/uW+.5,p.y/H); }
float2 UC(float2 p){ return float2(p.x/620.+.5,p.y/H); }
float4 shade(float2 p){ float4 w=atEdged(wet,uv),d=atEdged(drp,uv); float r=clamp(w.r,0.,1.),f=clamp(w.g,0.,1.);
  float2 run=(float2(atTiled(noi,p*float2(.0060,.0026)).g,atTiled(noi,p*float2(.0052,.0030)+.4).g)-.5)*r*26.; float2 q=U(p+run);
  float3 a=atEdged(src,q).rgb,b=atEdged(bl1,q).rgb,c=atEdged(bl2,q).rgb; float3 o=mix(a,b,sstep(.02,.45,r)); o=mix(o,c,sstep(.30,1.,r)*.65);
  o=mix(o,c*.92+b*.10,sstep(.05,.55,f)); o+=(uFog*(1.+5.*uFlash)+c*.35)*f*(.75+.4*atTiled(noi,p*.0090).r);
  if(d.a>.02){ float2 n=d.rg/max(d.a,.05); float3 t=atEdged(bl1,U(clamp(p-n*float2(118.,150.)-float2(0.,26.),float2(-uW*.5,20.),float2(uW*.5,824.)))).rgb*1.25; float e=d.b/max(d.a,.05); t*=1.-.72*sstep(.45,1.,e); t+=float3(.60,.55,.52)*sstep(.34,.10,length(n-float2(-.34,-.40)))*.10+c*.9*sstep(.55,.92,e)*sstep(.2,.9,n.y); o=mix(o,t,d.a); }
  return float4(o,1.); }
};
#undef uC
#undef uFlash
#undef uFog
#undef uW
fragment float4 glassPixel(ScreenOut in [[stage_in]], constant U_glass &u [[buffer(0)]], texture2d<float> src [[texture(0)]], texture2d<float> bl1 [[texture(1)]], texture2d<float> bl2 [[texture(2)]], texture2d<float> wet [[texture(3)]], texture2d<float> drp [[texture(4)]], texture2d<float> noi [[texture(5)]]) {
    P_glass s = { &u, src, bl1, bl2, wet, drp, noi, in.uv, in.at.xy };
    return s.shade(float2((in.uv.x - .5) * u.uW, in.uv.y * H));
}

// ---- go
struct U_go { float4 uG; float uDt; float uT; float uW; };
#define uG (U_->uG)
#define uDt (U_->uDt)
#define uT (U_->uT)
#define uW (U_->uW)
struct P_go {
    constant U_go *U_;
    texture2d<float> src;
    texture2d<float> air;
    texture2d<float> noi;
    float2 uv;
    float2 FC;
float2 U(float2 p){ return float2(p.x/uW+.5,p.y/H); }
float2 UC(float2 p){ return float2(p.x/620.+.5,p.y/H); }
float2 cub(float2 st){ float2 n=uG.xy,x=st*n-.5,f=fract(x); x-=f; float2 w0=(1.-f)*(1.-f)*(1.-f)/6.,w1=(4.-6.*f*f+3.*f*f*f)/6.,w3=f*f*f/6.,w2=1.-w0-w1-w3,g0=w0+w1,g1=w2+w3,h0=(x-.5+w1/g0)/n,h1=(x+1.5+w3/g1)/n;
  return (atEdged(air,float2(h0.x,h0.y)).xy*g0.x+atEdged(air,float2(h1.x,h0.y)).xy*g1.x)*g0.y+(atEdged(air,float2(h0.x,h1.y)).xy*g0.x+atEdged(air,float2(h1.x,h1.y)).xy*g1.x)*g1.y; }
float psi(float2 z){ return atTiled(noi,z*.0019+float2(uT*.012,0.)).r*2100.+atTiled(noi,z*.0015-float2(uT*.008,uT*.013)).g*560.; }
float2 vel(float2 p){ float2 v=cub((p-uG.zw)/(uG.xy*8.)); float k=clamp(length(v)/90.,0.,1.),e=2.; float2 q=p+float2(0.,uT*30.);
  float a=psi(q+float2(e,0.)),b=psi(q-float2(e,0.)),c=psi(q+float2(0.,e)),d=psi(q-float2(0.,e));
  return v+float2(c-d,b-a)*(1.+3.2*k)/(2.*e)+float2(7.+9.*sin(uT*.23),-24.); }
float4 shade(float2 p){ float2 q=U(p-vel(p)*uDt); return (q.y<0.||q.y>1.||q.x<0.||q.x>1.)?float4(0.):atEdged(src,q); }
};
#undef uG
#undef uDt
#undef uT
#undef uW
fragment float4 goPixel(ScreenOut in [[stage_in]], constant U_go &u [[buffer(0)]], texture2d<float> src [[texture(0)]], texture2d<float> air [[texture(1)]], texture2d<float> noi [[texture(2)]]) {
    P_go s = { &u, src, air, noi, in.uv, in.at.xy };
    return s.shade(float2((in.uv.x - .5) * u.uW, in.uv.y * H));
}

// ---- fix
struct U_fix { float4 uG; float uDt; float uT; float4 uM; float uK; float2 uRes; float uW; };
// 吐出来的烟：一张跟着气流走的浓淡图。来回各走一遍，把走糊的那一点补回来
#define uG (U_->uG)
#define uDt (U_->uDt)
#define uT (U_->uT)
#define uM (U_->uM)
#define uK (U_->uK)
#define uRes (U_->uRes)
#define uW (U_->uW)
struct P_fix {
    constant U_fix *U_;
    texture2d<float> src;
    texture2d<float> fwd;
    texture2d<float> bak;
    texture2d<float> air;
    texture2d<float> noi;
    float2 uv;
    float2 FC;
float2 U(float2 p){ return float2(p.x/uW+.5,p.y/H); }
float2 UC(float2 p){ return float2(p.x/620.+.5,p.y/H); }
float2 cub(float2 st){ float2 n=uG.xy,x=st*n-.5,f=fract(x); x-=f; float2 w0=(1.-f)*(1.-f)*(1.-f)/6.,w1=(4.-6.*f*f+3.*f*f*f)/6.,w3=f*f*f/6.,w2=1.-w0-w1-w3,g0=w0+w1,g1=w2+w3,h0=(x-.5+w1/g0)/n,h1=(x+1.5+w3/g1)/n;
  return (atEdged(air,float2(h0.x,h0.y)).xy*g0.x+atEdged(air,float2(h1.x,h0.y)).xy*g1.x)*g0.y+(atEdged(air,float2(h0.x,h1.y)).xy*g0.x+atEdged(air,float2(h1.x,h1.y)).xy*g1.x)*g1.y; }
float psi(float2 z){ return atTiled(noi,z*.0019+float2(uT*.012,0.)).r*2100.+atTiled(noi,z*.0015-float2(uT*.008,uT*.013)).g*560.; }
float2 vel(float2 p){ float2 v=cub((p-uG.zw)/(uG.xy*8.)); float k=clamp(length(v)/90.,0.,1.),e=2.; float2 q=p+float2(0.,uT*30.);
  float a=psi(q+float2(e,0.)),b=psi(q-float2(e,0.)),c=psi(q+float2(0.,e)),d=psi(q-float2(0.,e));
  return v+float2(c-d,b-a)*(1.+3.2*k)/(2.*e)+float2(7.+9.*sin(uT*.23),-24.); }
float4 shade(float2 p){ float2 v=vel(p),q=U(p-v*uDt),t=1./uRes; float c=atEdged(fwd,uv).r+.5*(atEdged(src,uv).r-atEdged(bak,uv).r);
  float2 b=(floor(q*uRes-.5)+.5)*t; float a0=atEdged(src,b).r,a1=atEdged(src,b+float2(t.x,0.)).r,a2=atEdged(src,b+float2(0.,t.y)).r,a3=atEdged(src,b+t).r;
  c=clamp(c,min(min(a0,a1),min(a2,a3)),max(max(a0,a1),max(a2,a3)));
  float s=sstep(82.,108.,uM.z);   // 吐得宽的那一口慢慢漫开：边上化得快，不然顶上是一条撕开的硬边
  float2 h=t*(1.5+1.3*s); float av=.25*(atEdged(fwd,uv+float2(h.x,0.)).r+atEdged(fwd,uv-float2(h.x,0.)).r+atEdged(fwd,uv+float2(0.,h.y)).r+atEdged(fwd,uv-float2(0.,h.y)).r); c=mix(c,av,.22+.6*s);
  if(q.y<0.||q.y>1.||q.x<0.||q.x>1.) c=0.;
  c*=uK*(1.-min(1.,uDt*(2.2*sstep(150.,0.,p.y)+1.6*sstep(uW*.5-46.,uW*.5,abs(p.x)))));   // 靠近上头和两边的化得快：外头飘进来的干净空气才不会撕出一块块黑口子
  float2 d=(p-uM.xy)/uM.z; float n=atTiled(noi,float2(p.x*.0030+uT*.11,p.y*.0022+uT*.19)).r;
  c=max(c-.018*uDt,0.)+uM.w*exp(-dot(d,d)*1.6)*(.45+1.2*sstep(.30,.70,n))*uDt; return float4(c,0.,0.,1.); }
};
#undef uG
#undef uDt
#undef uT
#undef uM
#undef uK
#undef uRes
#undef uW
fragment float4 fixPixel(ScreenOut in [[stage_in]], constant U_fix &u [[buffer(0)]], texture2d<float> src [[texture(0)]], texture2d<float> fwd [[texture(1)]], texture2d<float> bak [[texture(2)]], texture2d<float> air [[texture(3)]], texture2d<float> noi [[texture(4)]]) {
    P_fix s = { &u, src, fwd, bak, air, noi, in.uv, in.at.xy };
    return s.shade(float2((in.uv.x - .5) * u.uW, in.uv.y * H));
}

// ---- lit
struct U_lit { float4 uE; float4 uFl; float3 uFc; float3 uSm; float3 uSky; float uRb; float uT; float uW; };
// 把烟照亮：烟头从里头照，窗外的灯从后头透过来，天光从左上来；浓的地方自己挡自己
#define uE (U_->uE)
#define uFl (U_->uFl)
#define uFc (U_->uFc)
#define uSm (U_->uSm)
#define uSky (U_->uSky)
#define uRb (U_->uRb)
#define uT (U_->uT)
#define uW (U_->uW)
struct P_lit {
    constant U_lit *U_;
    texture2d<float> den;
    texture2d<float> bgs;
    float2 uv;
    float2 FC;
float2 U(float2 p){ return float2(p.x/uW+.5,p.y/H); }
float2 UC(float2 p){ return float2(p.x/620.+.5,p.y/H); }
float D(float2 p){ return atEdged(den,U(p)).r; }
float march(float2 p,float2 to,float n){ float2 s=to/n; float a=0.; for(float i=.6;i<n;i++) a+=D(p+s*i); return a*length(s); }
float4 shade(float2 p){ float d=D(p); if(d<.0015) return float4(0.);
  float2 g=float2(D(p+float2(3.,0.))-D(p-float2(3.,0.)),D(p+float2(0.,3.))-D(p-float2(0.,3.)));
  float a=1.-exp(-d*1.7);
  float3 L=uSky*exp(-march(p,float2(-46.,-62.),6.)*.022)*(1.+clamp(dot(g,float2(.6,.8))*1.5,-.4,.5));
  L+=atEdged(bgs,U(p)).rgb*.95+uSky*float3(.61,.43,.31)+float3(.020,.012,.006)*sstep(250.,520.,p.y);
  float2 e=uE.xy-p; float r=length(e); L+=float3(1.,.36,.10)*uE.z*exp(-march(p,e*min(1.,80./r),6.)*.030)/(1.+r*r/(uE.w*uE.w));
  e=uFl.xy-p; r=length(e); L+=uFc*uFl.z*exp(-march(p,e*min(1.,90./r),5.)*.026)/(1.+r*r/9000.);
  float3 tint=uSm; if(uRb>.01) tint=mix(tint,1.35*(.58+.42*cos(TAU*(p.y*.0024+p.x*.0007-uT*.07)+float3(0.,2.1,4.2))),uRb);
  return float4(L*tint*a*.92,a*.90); }
};
#undef uE
#undef uFl
#undef uFc
#undef uSm
#undef uSky
#undef uRb
#undef uT
#undef uW
fragment float4 litPixel(ScreenOut in [[stage_in]], constant U_lit &u [[buffer(0)]], texture2d<float> den [[texture(0)]], texture2d<float> bgs [[texture(1)]]) {
    P_lit s = { &u, den, bgs, in.uv, in.at.xy };
    return s.shade(float2((in.uv.x - .5) * u.uW, in.uv.y * H));
}

// ---- wisp
struct U_wisp { float uW; };
// 烟头那缕细烟：一根一根的细丝，挤在一起的地方自然就亮；越老越粗越淡
struct V_wisp { float4 at [[position]]; float2 q; };
#define uW (U_->uW)
struct A_wisp {
    constant U_wisp *U_;
    float4 l;
    float4 e;
    float4 m;
    float2 q;
float2 U(float2 p){ return float2(p.x/uW+.5,p.y/H); }
float2 UC(float2 p){ return float2(p.x/620.+.5,p.y/H); }
float2 place(){ q=l.zw; return l.xy; }
};
struct P_wisp {
    constant U_wisp *U_;
    float2 FC;
    float2 q;
float2 U(float2 p){ return float2(p.x/uW+.5,p.y/H); }
float2 UC(float2 p){ return float2(p.x/620.+.5,p.y/H); }
float4 shade(){ float d=q.x*q.x; return float4(q.y*max(exp(-d*3.)-.05,0.),0.,0.,0.); }
};
#undef uW
vertex V_wisp wispVertex(uint id [[vertex_id]], constant U_wisp &u [[buffer(0)]], const device float4 *quads [[buffer(1)]]) {
    A_wisp s = { &u, quads[id], float4(0.), float4(0.) };
    float2 p = s.place();
    return { float4(p.x / u.uW * 2., 1. - p.y / H * 2., 0., 1.), s.q };
}
fragment float4 wispPixel(V_wisp in [[stage_in]], constant U_wisp &u [[buffer(0)]]) {
    P_wisp s = { &u, in.at.xy, in.q };
    return s.shade();
}

// ---- puff
struct U_puff { float uW; };
// 吐的烟：一团一团各自翻着、慢慢撑大，叠在一起就有了厚薄
struct V_puff { float4 at [[position]]; float2 q; float2 r; float4 f [[flat]]; };
#define uW (U_->uW)
struct A_puff {
    constant U_puff *U_;
    float4 l;
    float4 e;
    float4 m;
    float2 q;
    float2 r;
    float4 f;
float2 U(float2 p){ return float2(p.x/uW+.5,p.y/H); }
float2 UC(float2 p){ return float2(p.x/620.+.5,p.y/H); }
float2 place(float2 a){ q=a; float c=cos(l.w),s=sin(l.w); r=float2(a.x*c-a.y*s,a.x*s+a.y*c); f=e; return l.xy+a*l.z; }
};
struct P_puff {
    constant U_puff *U_;
    texture2d<float> noi;
    float2 FC;
    float2 q;
    float2 r;
    float4 f;
float2 U(float2 p){ return float2(p.x/uW+.5,p.y/H); }
float2 UC(float2 p){ return float2(p.x/620.+.5,p.y/H); }
float4 shade(){ float d=length(q); if(d>1.) return float4(0.);
  float n=atTiled(noi,r*.080+f.yz+f.w*.0075).r*.52+atTiled(noi,r*.058+f.zy*1.7-f.w*.005).g*.32+atTiled(noi,r*.047+f.yz*2.3+f.w*.004).b*.16;
  return float4(sstep(.22,1.10,(1.-d)*1.20+(n-.5)*2.1*sstep(1.,.55,d))*f.x,0.,0.,0.); }
};
#undef uW
vertex V_puff puffVertex(uint id [[vertex_id]], uint n [[instance_id]], constant U_puff &u [[buffer(0)]], const device float4 *quads [[buffer(1)]]) {
    A_puff s = { &u, quads[n * 3], quads[n * 3 + 1], quads[n * 3 + 2] };
    float2 p = s.place(float2(id & 1 ? 1. : -1., id & 2 ? 1. : -1.));
    return { float4(p.x / u.uW * 2., 1. - p.y / H * 2., 0., 1.), s.q, s.r, s.f };
}
fragment float4 puffPixel(V_puff in [[stage_in]], constant U_puff &u [[buffer(0)]], texture2d<float> noi [[texture(0)]]) {
    P_puff s = { &u, noi, in.at.xy, in.q, in.r, in.f };
    return s.shade();
}

// ---- copy
struct U_copy { float uK; float uW; };
#define uK (U_->uK)
#define uW (U_->uW)
struct P_copy {
    constant U_copy *U_;
    texture2d<float> src;
    float2 uv;
    float2 FC;
float2 U(float2 p){ return float2(p.x/uW+.5,p.y/H); }
float2 UC(float2 p){ return float2(p.x/620.+.5,p.y/H); }
float4 shade(float2 p){ return float4(atEdged(src,uv).r*uK,0.,0.,0.); }
};
#undef uK
#undef uW
fragment float4 copyPixel(ScreenOut in [[stage_in]], constant U_copy &u [[buffer(0)]], texture2d<float> src [[texture(0)]]) {
    P_copy s = { &u, src, in.uv, in.at.xy };
    return s.shade(float2((in.uv.x - .5) * u.uW, in.uv.y * H));
}

// ---- cig
struct U_cig { float3 uTip; float3 uAx; float3 uU; float3 uV; float3 uFl; float3 uFc; float3 uRim; float3 uKey; float3 uFill; float3 uKi; float2 uCap; float uR; float uLen; float uAsh; float uDraw; float uHeat; float uLit; float uBase; float uFI; float uT; float uPx; float uWm; float uCut; float uW; };
// 烟：光线一步一步走到纸面上，看碰上的是纸、焦边、火还是灰。uR 多粗，uLen 整根多长，uCut 嘴那头再往外画多长（平常伸到画面外头去），uPx 画面上一个点多大（打火机那边正好反过来：一个单位多少个点）；uKi：x 茄衣，y 手卷；uFill：屋里从身后来的一点光，没点着、整根摆在眼前的时候靠它看得清；uCap：爆珠离嘴多远，捏破了几成
#define uTip (U_->uTip)
#define uAx (U_->uAx)
#define uU (U_->uU)
#define uV (U_->uV)
#define uFl (U_->uFl)
#define uFc (U_->uFc)
#define uRim (U_->uRim)
#define uKey (U_->uKey)
#define uFill (U_->uFill)
#define uKi (U_->uKi)
#define uCap (U_->uCap)
#define uR (U_->uR)
#define uLen (U_->uLen)
#define uAsh (U_->uAsh)
#define uDraw (U_->uDraw)
#define uHeat (U_->uHeat)
#define uLit (U_->uLit)
#define uBase (U_->uBase)
#define uFI (U_->uFI)
#define uT (U_->uT)
#define uPx (U_->uPx)
#define uWm (U_->uWm)
#define uCut (U_->uCut)
#define uW (U_->uW)
struct P_cig {
    constant U_cig *U_;
    texture2d<float> noi;
    texture2d<float> skin;
    texture2d<float> mat;
    float2 uv;
    float2 FC;
float2 U(float2 p){ return float2(p.x/uW+.5,p.y/H); }
float2 UC(float2 p){ return float2(p.x/620.+.5,p.y/H); }
float LD;
float4 nz(float2 c,float k){ return atTiledLod(noi,c,max(LD+log2(k),0.)); }
float ashR(float u,float s){ float g=uR/.40; float4 a=atTiledLod(noi,float2(u,s*.42),0.),b=atTiledLod(noi,float2(u*2.,s*.8+.3),0.);
  float k=(a.r-.5)*.10+(a.g-.5)*.085+(b.b-.5)*.03, t=sstep(uAsh-.42,uAsh+.05,s);
  return uR*.95+g*(k*sstep(-.02,.16,s)+sin(s*31.+a.r*7.)*.005-t*t*.22); }
float map(float3 p,thread float &s,thread float &u){ float3 q=p-uTip; s=dot(q,uAx); float3 r=q-s*uAx;
  r-=uV*.05*uAsh*sstep(.3,2.,max(s,0.)); float x=dot(r,uU),y=dot(r,uV),h=length(float2(x,y)); u=atan2(y,x)/TAU;
  s-=((atTiledLod(noi,float2(u,.37),0.).r-.5)*.24+(atTiledLod(noi,float2(u,.77),0.).g-.5)*.10)*uLit*uR/.40;
  float R=uR; if(uKi.x+uKi.y>.5) R+=((atTiledLod(noi,float2(u*2.,s*.10),0.).g-.5)*.035*uKi.x+(atTiledLod(noi,float2(u,s*.16+.4),0.).r-.5)*.06*uKi.y)*sstep(-.1,-.5,s);
  float d=h-(s<0.?R:min(uR*1.02,ashR(u,s))); return max(d,s-max(uAsh,.012)); }
float3 bb(float x){ x=max(x,0.); return float3(x,.27*pow(x,1.32),.030*pow(x,1.75)); }
float4 shade(float2 p){ float3 d=normalize(float3(p.x,p.y-422.,F)); LD=0.;
  float dv=dot(d,uAx),mv=-dot(uTip,uAx); float3 dp=d-uAx*dv,mp=-uTip-uAx*mv; float A=dot(dp,dp),B=dot(dp,mp),Rb=uR*1.10,C=dot(mp,mp)-Rb*Rb,q=B*B-A*C,edge=B*B-A*(dot(mp,mp)-uR*uR),fe=max(fwidth(edge),1e-7);   // 相邻两点的差要在头一个 return 之前算好
  if(q<0.) return float4(0.); q=sqrt(q); float t=(-B-q)/A,t1=(-B+q)/A,s=0.,u=0.,m=1.,mc=1e3,tm=t,cov=1.;
  for(int i=0;i<36;i++){ m=map(d*t,s,u); if(m<mc*t){ mc=m/t; tm=t; } if(m<.0022||t>t1) break; t+=m*.8; }
  if(m>.02||t>t1){ cov=1.-mc*F/uPx; if(cov<.02) return float4(0.); t=tm; m=map(d*t,s,u); }   // 擦着边过去的：照离得多近算盖住几成
  float end=(dot(d*t-uTip,uAx)+uBase+uCut)/(t/F*uPx); if(t<2.||end<-.5) return float4(0.);
  float3 x=d*t,n,q0=x-uTip; float s0=dot(q0,uAx); n=normalize(q0-s0*uAx); float fr=max(1.+dot(n,d),0.);
  if(s<0.&&uKi.x+uKi.y<.5) cov=clamp(edge/fe+.5,0.,1.);
  cov*=clamp(end+.5,0.,1.);   // 整根露着的时候，滤嘴那头切齐，边上不起锯齿
  if(s>0.||uKi.x+uKi.y>.5){ float a,b,k=.012,m0=map(x,a,b); n=normalize(float3(map(x+float3(k,0.,0.),a,b),map(x+float3(0.,k,0.),a,b),map(x+float3(0.,0.,k),a,b))-m0+1e-6); if(dot(n,d)>0.) n=normalize(n-d*dot(n,d)*1.02); if(s>0.){ float nv=max(-dot(n,d),0.); fr=1.3*(1.-nv)*sstep(0.,.42,nv); } }   // 灰的褶子快要背过去的那一线不勾边：不到一个点宽，看着像刻出来的白线
  LD=log2(max(256.*t/F*uPx/max(sqrt(1.-dv*dv),.25),1e-3)); fr=fr*fr*fr;
  float lap=s0+uBase; // 从嘴那头量过来
  float2 sk=float2(.75-u,clamp(lap/uLen,.003,.997)); float4 mt=atTiledLod(mat,sk,LD); float3 ink=lin(atTiledLod(skin,sk,LD).rgb);
  float4 k=nz(float2(u*2.,s0*.55),.55); float line=.5+.5*cos(s0*TAU/.088)*sstep(1.5,.2,LD-3.);
  float3 alb=ink*(.90+.10*k.b+.05*k.g)*mix(1.,.972+.028*line,1.-uKi.x);
  if(uKi.x>.5){ float4 f=nz(float2(u*1.5+s0*.16,s0*.24-u*.5),.24),g=nz(float2(u*4.+s0*.4,s0*.10),.4); float v=1.-abs(2.*f.g-1.); alb=mix(alb,ink,mt.b)*mix(.62+.62*f.r+.25*(g.b-.5)+.20*sstep(.90,1.,v),1.,mt.b); }   // 茄衣：一根根的叶脉
  if(uKi.y>.5){ float4 f=nz(float2(u*5.,s0*.8),1.2); alb=mix(alb,alb*float3(.72,.58,.40),sstep(.48,.68,f.g)*.42*(1.-mt.b)*step(-uBase+2.0,s0)); }   // 手卷的薄纸透出烟丝
  if(mt.g>.01){ float4 f=nz(float2(u*3.,s0*.9),.9); float3 ck=ink*mix(.80,1.30,sstep(.52,.66,f.b)); ck*=.9+.2*f.g; alb=mix(alb,ck,mt.g); }   // 水松纸的斑
  if(uCap.y>.001){ float2 w=float2((u-.25)*TAU*uR,lap-uCap.x); float q=length(w*float2(1.,.45))+(k.g-.5)*.20+(k.r-.5)*.14; float3 wt=float3(.055,.21,.135)+alb*float3(.10,.34,.24); alb=mix(alb,wt,sstep(.10+.30*uCap.y,.04,q)*.92*uCap.y); }   // 爆珠破了：洇开一小片
  float3 em=float3(0.); float glow=uHeat;
  if(s<0.){ float c1=sstep(-.42,-.08,s+(k.r-.5)*.16)*uLit,c2=sstep(-.13,-.015,s+(k.g-.5)*.08)*uLit;
    alb*=mix(float3(1.),float3(.40,.21,.095),c1*c1); alb*=1.-.94*c2;
    em+=float3(1.,.25,.040)*exp(float3(s)/float3(.62,.30,.16))*glow*(.34+.62*uDraw)*(1.-.75*c2)*(.8+.4*k.g)*uLit*clamp(dot(ink,float3(.45,.45,.1))*2.2,.12,1.);
    float ed=exp(-sq(s/(.024+.03*uDraw))); em+=bb(ed*(.5+1.2*k.b)*(1.0+1.5*uDraw)*glow)*uLit;
  } else { float4 a=nz(float2(u,s*.42),.42),b=nz(float2(u*2.,s*.8+.3),.8),c=nz(float2(u*3.,s*1.6+.6),1.6);
    float h=clamp((a.r-.3)*.8+(a.g-.5)*.9+(b.b-.5)*.8+.25,0.,1.), old=sstep(.02,.55,s);
    alb=mix(float3(.045,.042,.040),mix(float3(.22,.21,.205),float3(.66,.645,.62),h),.18+.82*old);
    float rg=1.-abs(2.*a.g-1.),r2=1.-abs(2.*c.g-1.); float cr=sstep(.80,.985,rg)*.8+sstep(.84,.99,r2)*.55;
    alb*=1.-.5*cr*(1.-.4*old);
    float reach=.11+.15*uDraw, hot=exp(-s/reach);
    float fl=.86+.14*sin(uT*9.+a.r*30.)+.10*sin(uT*23.+a.g*40.);
    em+=bb(hot*(.10+1.05*cr+.80*sstep(.42,.72,b.g)*(.4+.6*a.g)+uDraw*.16)*(1.0+1.35*uDraw)*glow*fl)*uLit; mt=float4(0.); }
  if(uLit<.5){ float c=sstep(-.02,.0,s); alb=mix(alb,float3(.30,.17,.07)*(.5+k.b),c*step(.0,s)); }
  // 光：背后的窗外勾边，左上一点天光，屋里几乎没有光；火和烟头是两盏真的灯
  float up=-n.y*.5+.5; float3 L=mix(float3(.006,.005,.006),float3(.012,.0135,.020),up)+uKey*max(dot(n,normalize(float3(-.74,-.60,-.28))),0.)+uFill*max(dot(n,normalize(float3(-.66,-.20,-.72))),0.);
  L+=uRim*fr*.95;
  float3 l=uFl-x; float ll=dot(l,l),nl=max(dot(n,l/sqrt(ll)),0.); L+=uFc*uFI*(nl*.85+.15)/(.35+ll*.42)*2.6;
  float3 h2=normalize(l/sqrt(ll)-d); float sp=uFI*pow(max(dot(n,h2),0.),24.)/(.35+ll*.42)*2.2;
  l=uTip+uAx*.35-x; ll=dot(l,l); if(s<0.) L+=float3(1.,.34,.09)*glow*(.10+.75*uDraw)*uLit/(.12+ll*1.1)*.34;
  float3 c=alb*L*mix(.62,1.,max(uLit,min(uFI,1.)));
  if(mt.r>.01){ float3 r=reflect(d,n); float sh=exp(-sq((r.y+.25)/.22))*.42+exp(-sq((r.x-.35)/.16))*.30; c=mix(c,ink*(uRim*(sh+fr)+uKey*(.5+sh)*1.6+L*.35)+uFc*ink*sp*1.4,mt.r); }   // 烫金：反光，不是颜色
  else c+=uFc*sp*.05*uWm;
  cov*=cov;   // 纸比画面最亮的还亮，照盖住几成来淡的话，边上还是一格一格的
  return float4((c+em)*cov,cov); }
};
#undef uTip
#undef uAx
#undef uU
#undef uV
#undef uFl
#undef uFc
#undef uRim
#undef uKey
#undef uFill
#undef uKi
#undef uCap
#undef uR
#undef uLen
#undef uAsh
#undef uDraw
#undef uHeat
#undef uLit
#undef uBase
#undef uFI
#undef uT
#undef uPx
#undef uWm
#undef uCut
#undef uW
fragment float4 cigPixel(ScreenOut in [[stage_in]], constant U_cig &u [[buffer(0)]], texture2d<float> noi [[texture(0)]], texture2d<float> skin [[texture(1)]], texture2d<float> mat [[texture(2)]]) {
    P_cig s = { &u, noi, skin, mat, in.uv, in.at.xy };
    return s.shade(float2((in.uv.x - .5) * u.uW, in.uv.y * H));
}

// ---- soft
struct U_soft { float3 uA; float3 uB; float uFz; float uK; float uNear; float uR; float uW; };
// 只虚近处：离焦点越远越虚，嘴边那一截最虚
#define uA (U_->uA)
#define uB (U_->uB)
#define uFz (U_->uFz)
#define uK (U_->uK)
#define uNear (U_->uNear)
#define uR (U_->uR)
#define uW (U_->uW)
struct P_soft {
    constant U_soft *U_;
    texture2d<float> src;
    float2 uv;
    float2 FC;
float2 U(float2 p){ return float2(p.x/uW+.5,p.y/H); }
float2 UC(float2 p){ return float2(p.x/620.+.5,p.y/H); }
float4 shade(float2 p){ float2 b=uB.xy-uA.xy; float t=dot(p-uA.xy,b)/dot(b,b),z=mix(uA.z,uB.z,t),r=clamp(abs(z-uFz)*uK+uNear,0.,30.);
  if(abs((p.x-uA.x)*b.y-(p.y-uA.y)*b.x)/length(b)>uR*1.18*z*F+r||t<-.75) return float4(0.);
  if(r<.8) return atEdged(src,uv); float4 s=float4(0.); float a0=hash(FC)*TAU;
  for(float i=0.;i<44.;i++){ float a=i*2.399963+a0,q=sqrt((i+.5)/44.)*r; s+=atEdged(src,U(p+q*float2(cos(a),sin(a)))); } return s/44.; }
};
#undef uA
#undef uB
#undef uFz
#undef uK
#undef uNear
#undef uR
#undef uW
fragment float4 softPixel(ScreenOut in [[stage_in]], constant U_soft &u [[buffer(0)]], texture2d<float> src [[texture(0)]]) {
    P_soft s = { &u, src, in.uv, in.at.xy };
    return s.shade(float2((in.uv.x - .5) * u.uW, in.uv.y * H));
}

// ---- flip
struct U_flip { float3 uO; float3 uFl; float3 uFc; float3 uEnv; float3 uFill; float3 uL0; float3 uL1; float3 uL2; float4 uSk; float4 uBx; float3x3 uM; float uLid; float uFI; float uT; float uWheel; float uSc; float uPx; float uBurn; float uWrap; float uW; };
// 打火机都用的：没有牌子，反的是窗外的灯和自己的火。uFill：屋里从身后来的一点光，不反光的壳靠它看得清。uSk：外壳那张图对着机身的哪一块；uWrap：花纹铺满的，顶上也接着折过去
#define uO (U_->uO)
#define uFl (U_->uFl)
#define uFc (U_->uFc)
#define uEnv (U_->uEnv)
#define uFill (U_->uFill)
#define uL0 (U_->uL0)
#define uL1 (U_->uL1)
#define uL2 (U_->uL2)
#define uSk (U_->uSk)
#define uBx (U_->uBx)
#define uM (U_->uM)
#define uLid (U_->uLid)
#define uFI (U_->uFI)
#define uT (U_->uT)
#define uWheel (U_->uWheel)
#define uSc (U_->uSc)
#define uPx (U_->uPx)
#define uBurn (U_->uBurn)
#define uWrap (U_->uWrap)
#define uW (U_->uW)
struct P_flip {
    constant U_flip *U_;
    texture2d<float> noi;
    texture2d<float> skin;
    texture2d<float> mat;
    float2 uv;
    float2 FC;
float2 U(float2 p){ return float2(p.x/uW+.5,p.y/H); }
float2 UC(float2 p){ return float2(p.x/620.+.5,p.y/H); }
float warm; float3 mA; float mR,mK,mE;
float box(float3 p,float3 b,float r){ float3 q=abs(p)-b+r; return length(max(q,float3(0.)))+min(max(q.x,max(q.y,q.z)),0.)-r; }
float2 mn(float2 a,float2 b){ return a.x<b.x?a:b; }
float tube(float2 p,float h,float r,float b){ float2 q=float2(length(p),abs(h))-float2(r,b); return min(max(q.x,q.y),0.)+length(max(q,float2(0.))); }
float3 turn(float3 p,float a){ float c=cos(a),s=sin(a); return float3(c*p.x+s*p.y,-s*p.x+c*p.y,p.z); }
float3 env(float3 r,float w){ float y=r.y; float3 c=mix(float3(.010,.012,.020),float3(.012,.009,.008),sstep(-.3,.4,y));
  float band=exp(-sq((y-.06)/(.13+w*.25))); float n=atTiled(noi,float2(r.x*.55,.31)).g; if(r.z>0.) c+=band*float3(.30,.19,.11)*uEnv*(.35+1.8*sstep(.45,.8,n));
  c+=float3(.36,.27,.20)*uEnv*exp(-sq((r.x-.42)/(.10+w*.2)))*exp(-y*y*2.2)*step(r.z,.25);
  c+=float3(.17,.22,.33)*(.35+.65*uEnv)*exp(-sq((r.x+.55)/(.16+w*.2)))*exp(-sq((y+.2)*1.1));
  float me=sstep(.10,-.45,r.z)*exp(-sq((r.x+.10)/.62)); c+=me*(uFc*.46*uFI*warm*exp(-sq((y-.42)/.40))+float3(.012,.0145,.021)); return c; }
// 外壳那张图：左边是正面（背面也是它，翻过来贴，字不会反），右边多出来的一条是侧面。正面、右侧、背面、左侧绕一圈都接得上。
// e：圆角多大、半边多厚；w：顺着圆角量，离正面的边还有多远，过了边是负的；c：侧面一条有多宽
float2 onSkin(float3 x,float3 n,float2 e){ float3 a=abs(n); float t=atan2(max(a.x,a.y),a.z),w=e.x*(1.-t)-max(e.y-e.x-abs(x.z),0.),f=e.x*(1.-sin(t)),c=2.*e.y-.8584*e.x; bool back=x.z<0.;
  if(a.x>a.y){ if(w<0.) return float2((uSk.z+((x.x>0.)!=back?-w:c+w))/(uSk.z+c),(uSk.y-x.y)/uSk.w); x.x+=(f-w)*sign(x.x); }
  else if(uWrap>0.){ x.y+=(f-abs(w))*sign(n.y); back=back&&w>0.; }   // 顶上、底下：从正面的边接着折过去
  float u=x.x-uSk.x; return float2((back?uSk.z-u:u)/(uSk.z+c),(uSk.y-x.y)/uSk.w); }
void swell(float3 x,thread float3 &n){ if(abs(n.z)>.9) n=normalize(n+float3(x.x*.085,(x.y-uSk.y+uSk.w*.5)*.030,0.)); }   // 机身微微鼓着：反光从一边滑到另一边，不然一整面一个颜色，像纸板
void face(float3 x,float3 n,float2 e,float lod){ float2 q=onSkin(x,n,e); mA=lin(atTiledLod(skin,q,lod).rgb); float4 m=atTiledLod(mat,q,lod); mK=m.r; mR=mix(.30,.62,m.g); mE=m.b; }
float3 lidside(float3 p){ return turn(p-float3(-1.87,0.,0.),uLid)+float3(-1.87,0.,0.); }
float2 map(float3 p){ float hl=(uSk.w-uSk.y-.05)*.5; float2 d=float2(box(p-float3(0.,-.01-hl,0.),float3(1.88,hl-.01,.64),.22),1.);   // 机身多长看外壳那张图
  d=mn(d,float2(box(p-float3(0.,.03,0.),float3(1.74,.12,.50),.06),2.));
  float3 c=p-float3(-.12,.72,0.); float s=box(c,float3(.95,.66,.42),.16); s=max(s,-box(c-float3(0.,.30,0.),float3(.88,.80,.35),.12));
  float2 h=c.xy-float2(0.,-.06); h.y=abs(h.y)-.20; h.x=abs(abs(h.x)-.27); h.x=min(h.x,abs(abs(c.x)-.62)); s=max(s,-(length(h)-.115));
  d=mn(d,float2(s,2.));
  float3 w=p-float3(1.24,.92,0.); float a=atan2(w.y,w.x)+uWheel; d=mn(d,float2(tube(w.xy,w.z,.40+.016*cos(a*38.),.21),3.));
  d=mn(d,float2(box(p-float3(1.28,.36,0.),float3(.20,.34,.24),.05),2.));
  d=mn(d,float2(length(float2(length(c.xz),max(abs(c.y-.25)-.42,0.)))-.10,4.));
  float3 k=lidside(p)-float3(0.,.98,0.);
  float l=box(k,float3(1.88,.95,.64),.22); l=max(l,-box(k+float3(0.,.35,0.),float3(1.78,1.15,.55),.16)); d=mn(d,float2(l,1.5));
  return d; }
void stuff(float id,float3 x,thread float3 &n,float lod){
  if(id<1.8){ face(id<1.2?x:lidside(x),id<1.2?n:turn(n,uLid),float2(.22,.64),lod); if(id<1.2) swell(x,n); if(mK>.5){ float b=atTiled(noi,float2(x.y*1.9,x.x*.045)).b+atTiled(noi,float2(x.y*3.1+.3,x.x*.06)).b-1.; n=normalize(n+float3(0.,b*.16*(1.-mE),0.)); mA*=1.+b*.5; } mE=0.; }
  else if(id<2.5){ mA=float3(.50,.495,.48); mR=.45; float b=atTiled(noi,x.xy*.9).b-.5; n=normalize(n+float3(b,b,0.)*.07); }
  else if(id<3.5){ mA=float3(.30,.29,.28); mR=.6; }
  else { mA=float3(.11,.095,.08); mK=0.; mR=1.; } }
float3 glint(float id,float3 x,float3 n,float3 rd,float3 N,float lit){ return id>3.5?float3(1.4,.42,.06)*uFI*sstep(1.0,1.35,x.y):float3(0.); }
// 一束光线进去碰上什么；擦着边过去的按擦得多近给一点，边上就不起锯齿
float4 ray(float2 p){ float3 rd=normalize(float3(p.x,p.y-422.,F)); float3 ro=uM*(-uO)/uSc, d=uM*rd;
  float3 iv=1./d,n0=iv*(float3(uBx.x,uBx.y,0.)-ro),a1=abs(iv)*float3(uBx.z,uBx.w,.95),tA=n0-a1,tB=n0+a1; float t=max(max(tA.x,tA.y),tA.z),te=min(min(tB.x,tB.y),tB.z); if(t>te) return float4(0.);
  float2 h=float2(1.); bool hit=false; float mc=1e3,tm=t,cov=1.;
  for(int i=0;i<64;i++){ h=map(ro+d*t); if(h.x<.003){ hit=true; break; } if(h.x/t<mc){ mc=h.x/t; tm=t; } t+=h.x*.92; if(t>te) break; }
  if(!hit){ cov=1.-mc*F*uPx; if(cov<.02) return float4(0.); t=tm; }
  float3 x=ro+d*t; if(!hit) h=map(x); float k=.007; float3 n=normalize(float3(map(x+float3(k,0.,0.)).x-map(x-float3(k,0.,0.)).x,map(x+float3(0.,k,0.)).x-map(x-float3(0.,k,0.)).x,map(x+float3(0.,0.,k)).x-map(x-float3(0.,0.,k)).x));
  float ao=clamp(map(x+n*.16).x/.16,0.,1.)*.6+.4; mA=float3(.5); mR=.35; mK=1.; mE=0.; stuff(h.y,x,n,log2(max(max(512./uSk.z,1024./uSk.w)*.7*t/F/uPx,1e-3)));   // 外皮的一个点在画面上有多大，就取哪一级
  float3 N=n*uM, r=reflect(rd,N), X=rd*t*uSc, l=uFl-X; float ll=dot(l,l); l/=sqrt(ll); warm=1.5/(1.+ll*.30)*(.55+.45*exp(-sq((x.x+.1)/1.3))); float sp=pow(max(dot(r,l),0.),mix(60.,9.,mR)),df=max(dot(N,l),0.),nv=-dot(N,rd),fr=pow(clamp(1.-nv,0.,1.),4.),fall=1./(.18+ll*.17);
  float3 me=env(r,mR)*mix(mA,float3(1.),fr*.6)*ao+uFc*uFI*(sp*1.5+df*.11+.012)*mA*ao*fall;
  float3 pa=mA*ao*(uEnv*float3(.030,.025,.024)*(.6+.4*N.x)+float3(.020,.024,.036)*max(dot(N,normalize(float3(-.6,-.6,-.5))),0.)+uFill*max(dot(N,normalize(float3(-.45,-.50,-.74))),0.)+uFc*uFI*(df*.50+.04)*fall)+env(r,mR)*(.045+.75*fr)*ao+uFc*uFI*sp*.30*(1.-mR)*fall;
  float3 c=mix(pa,me,mK)+mA*mE; c+=glint(h.y,x,n,rd,N,df*fall); c*=.12+.88*sstep(.02,.30,nv);   // 快要背过去的那一线反光不到一个点宽，留着就是一串虚点
  return float4(c*cov,cov); }
// 上沿那几道亮边不到一个点宽，一个点里走四条光线，边才是连着的
float4 shade(float2 p){ warm=0.; float k=1./uPx; return .25*(ray(p+k*float2(.125,.375))+ray(p+k*float2(-.375,.125))+ray(p+k*float2(-.125,-.375))+ray(p+k*float2(.375,-.125))); }
};
#undef uO
#undef uFl
#undef uFc
#undef uEnv
#undef uFill
#undef uL0
#undef uL1
#undef uL2
#undef uSk
#undef uBx
#undef uM
#undef uLid
#undef uFI
#undef uT
#undef uWheel
#undef uSc
#undef uPx
#undef uBurn
#undef uWrap
#undef uW
fragment float4 flipPixel(ScreenOut in [[stage_in]], constant U_flip &u [[buffer(0)]], texture2d<float> noi [[texture(0)]], texture2d<float> skin [[texture(1)]], texture2d<float> mat [[texture(2)]]) {
    P_flip s = { &u, noi, skin, mat, in.uv, in.at.xy };
    return s.shade(float2((in.uv.x - .5) * u.uW, in.uv.y * H));
}

// ---- plastic
struct U_plastic { float3 uO; float3 uFl; float3 uFc; float3 uEnv; float3 uFill; float3 uL0; float3 uL1; float3 uL2; float4 uSk; float4 uBx; float3x3 uM; float uLid; float uFI; float uT; float uWheel; float uSc; float uPx; float uBurn; float uWrap; float uW; };
// 塑料的一次性打火机：壳是透的，看得见里头的液面；外壳那张图印在前面
// 打火机都用的：没有牌子，反的是窗外的灯和自己的火。uFill：屋里从身后来的一点光，不反光的壳靠它看得清。uSk：外壳那张图对着机身的哪一块；uWrap：花纹铺满的，顶上也接着折过去
#define uO (U_->uO)
#define uFl (U_->uFl)
#define uFc (U_->uFc)
#define uEnv (U_->uEnv)
#define uFill (U_->uFill)
#define uL0 (U_->uL0)
#define uL1 (U_->uL1)
#define uL2 (U_->uL2)
#define uSk (U_->uSk)
#define uBx (U_->uBx)
#define uM (U_->uM)
#define uLid (U_->uLid)
#define uFI (U_->uFI)
#define uT (U_->uT)
#define uWheel (U_->uWheel)
#define uSc (U_->uSc)
#define uPx (U_->uPx)
#define uBurn (U_->uBurn)
#define uWrap (U_->uWrap)
#define uW (U_->uW)
struct P_plastic {
    constant U_plastic *U_;
    texture2d<float> noi;
    texture2d<float> skin;
    texture2d<float> mat;
    texture2d<float> bgs;
    float2 uv;
    float2 FC;
float2 U(float2 p){ return float2(p.x/uW+.5,p.y/H); }
float2 UC(float2 p){ return float2(p.x/620.+.5,p.y/H); }
float warm; float3 mA; float mR,mK,mE;
float box(float3 p,float3 b,float r){ float3 q=abs(p)-b+r; return length(max(q,float3(0.)))+min(max(q.x,max(q.y,q.z)),0.)-r; }
float2 mn(float2 a,float2 b){ return a.x<b.x?a:b; }
float tube(float2 p,float h,float r,float b){ float2 q=float2(length(p),abs(h))-float2(r,b); return min(max(q.x,q.y),0.)+length(max(q,float2(0.))); }
float3 turn(float3 p,float a){ float c=cos(a),s=sin(a); return float3(c*p.x+s*p.y,-s*p.x+c*p.y,p.z); }
float3 env(float3 r,float w){ float y=r.y; float3 c=mix(float3(.010,.012,.020),float3(.012,.009,.008),sstep(-.3,.4,y));
  float band=exp(-sq((y-.06)/(.13+w*.25))); float n=atTiled(noi,float2(r.x*.55,.31)).g; if(r.z>0.) c+=band*float3(.30,.19,.11)*uEnv*(.35+1.8*sstep(.45,.8,n));
  c+=float3(.36,.27,.20)*uEnv*exp(-sq((r.x-.42)/(.10+w*.2)))*exp(-y*y*2.2)*step(r.z,.25);
  c+=float3(.17,.22,.33)*(.35+.65*uEnv)*exp(-sq((r.x+.55)/(.16+w*.2)))*exp(-sq((y+.2)*1.1));
  float me=sstep(.10,-.45,r.z)*exp(-sq((r.x+.10)/.62)); c+=me*(uFc*.46*uFI*warm*exp(-sq((y-.42)/.40))+float3(.012,.0145,.021)); return c; }
// 外壳那张图：左边是正面（背面也是它，翻过来贴，字不会反），右边多出来的一条是侧面。正面、右侧、背面、左侧绕一圈都接得上。
// e：圆角多大、半边多厚；w：顺着圆角量，离正面的边还有多远，过了边是负的；c：侧面一条有多宽
float2 onSkin(float3 x,float3 n,float2 e){ float3 a=abs(n); float t=atan2(max(a.x,a.y),a.z),w=e.x*(1.-t)-max(e.y-e.x-abs(x.z),0.),f=e.x*(1.-sin(t)),c=2.*e.y-.8584*e.x; bool back=x.z<0.;
  if(a.x>a.y){ if(w<0.) return float2((uSk.z+((x.x>0.)!=back?-w:c+w))/(uSk.z+c),(uSk.y-x.y)/uSk.w); x.x+=(f-w)*sign(x.x); }
  else if(uWrap>0.){ x.y+=(f-abs(w))*sign(n.y); back=back&&w>0.; }   // 顶上、底下：从正面的边接着折过去
  float u=x.x-uSk.x; return float2((back?uSk.z-u:u)/(uSk.z+c),(uSk.y-x.y)/uSk.w); }
void swell(float3 x,thread float3 &n){ if(abs(n.z)>.9) n=normalize(n+float3(x.x*.085,(x.y-uSk.y+uSk.w*.5)*.030,0.)); }   // 机身微微鼓着：反光从一边滑到另一边，不然一整面一个颜色，像纸板
void face(float3 x,float3 n,float2 e,float lod){ float2 q=onSkin(x,n,e); mA=lin(atTiledLod(skin,q,lod).rgb); float4 m=atTiledLod(mat,q,lod); mK=m.r; mR=mix(.30,.62,m.g); mE=m.b; }
float2 map(float3 p){ float2 d=float2(box(p-float3(0.,-3.12,0.),float3(1.24,3.06,.62),.56),1.);
  d=mn(d,float2(box(p-float3(0.,.02,0.),float3(1.13,.14,.52),.10),2.));
  float3 c=p-float3(-.34,.56,0.); float s=box(c,float3(.68,.48,.45),.12); s=max(s,-box(c-float3(0.,.25,0.),float3(.60,.70,.37),.10)); s=max(s,-tube(float2(c.x,c.y+.04)*float2(.55,1.),0.,.12,9.)); d=mn(d,float2(s,3.));
  float3 w=p-float3(.64,.56,0.); float a=atan2(w.y,w.x)+uWheel; d=mn(d,float2(tube(w.xy,w.z,.33+.014*cos(a*30.),.15),4.)); d=mn(d,float2(tube(w.xy,abs(w.z)-.21,.36,.045),3.));
  float3 b=turn(p-float3(1.02,.26,0.),-.35); d=mn(d,float2(box(b,float3(.30,.10,.34),.08),5.)); return d; }
void stuff(float id,float3 x,thread float3 &n,float lod){ mE=0.;
  if(id<1.5){ face(x,n,float2(.56,.62),lod); mA*=mix(.55,1.,mE); mE=0.; mK=0.; mR=.10; } else if(id<2.5){ mA=uL1; mK=0.; mR=.4; } else if(id<3.5){ mA=float3(.60,.59,.57); mR=.32; } else if(id<4.5){ mA=float3(.26,.25,.24); mR=.6; } else { mA=uL2; mK=0.; mR=.35; } }
float3 glint(float id,float3 x,float3 n,float3 rd,float3 N,float lit){ if(id>1.5) return float3(0.);
  float2 q=onSkin(x,n,float2(.56,.62)); float in2=1.-atTiledLod(mat,q,3.).b; float3 t=mix(float3(1.),uL0,.86);   // 印了东西的地方不透
  float2 s=float2(uO.x,uO.y)/uO.z*F+float2(0.,422.)+(float2(dot(float2(x.x,x.y),float2(uM[0][0],uM[0][1])),dot(float2(x.x,x.y),float2(uM[1][0],uM[1][1]))))*uSc*F/uO.z;
  float lv=-1.75+x.x*uWheel*.0+x.x*uLid+.05*sin(x.x*5.+uT*3.)*abs(uLid)*3.,liq=sstep(.03,-.03,x.y-lv),line=exp(-sq((x.y-lv)/.045));
  float3 b=atEdged(bgs,U(clamp(s-N.xy*(liq>.5?150.:62.),float2(-uW*.5,0.),float2(uW*.5,H)))).rgb; float3 c=b*t*(.62+.30*liq)*in2+(1.-in2)*mA*(dot(b,float3(.42))+.014+uFc*uFI*.05*lit);
  float wall=sstep(.95,1.10,abs(x.x))+sstep(-5.7,-6.0,x.y); c*=1.-.45*wall; c+=t*in2*(uFc*uFI*.16*exp(-sq((x.y+.2)/1.7))*lit+uFc*uFI*.030+float3(.0035,.0038,.0046)); c+=line*in2*(b*.8+uFc*uFI*.05+float3(.012));
  c*=1.-.55*sstep(.07,.03,abs(x.x+.30))*step(x.y,-.1)*step(-5.6,x.y)*in2; return c; }
// 一束光线进去碰上什么；擦着边过去的按擦得多近给一点，边上就不起锯齿
float4 ray(float2 p){ float3 rd=normalize(float3(p.x,p.y-422.,F)); float3 ro=uM*(-uO)/uSc, d=uM*rd;
  float3 iv=1./d,n0=iv*(float3(uBx.x,uBx.y,0.)-ro),a1=abs(iv)*float3(uBx.z,uBx.w,.95),tA=n0-a1,tB=n0+a1; float t=max(max(tA.x,tA.y),tA.z),te=min(min(tB.x,tB.y),tB.z); if(t>te) return float4(0.);
  float2 h=float2(1.); bool hit=false; float mc=1e3,tm=t,cov=1.;
  for(int i=0;i<64;i++){ h=map(ro+d*t); if(h.x<.003){ hit=true; break; } if(h.x/t<mc){ mc=h.x/t; tm=t; } t+=h.x*.92; if(t>te) break; }
  if(!hit){ cov=1.-mc*F*uPx; if(cov<.02) return float4(0.); t=tm; }
  float3 x=ro+d*t; if(!hit) h=map(x); float k=.007; float3 n=normalize(float3(map(x+float3(k,0.,0.)).x-map(x-float3(k,0.,0.)).x,map(x+float3(0.,k,0.)).x-map(x-float3(0.,k,0.)).x,map(x+float3(0.,0.,k)).x-map(x-float3(0.,0.,k)).x));
  float ao=clamp(map(x+n*.16).x/.16,0.,1.)*.6+.4; mA=float3(.5); mR=.35; mK=1.; mE=0.; stuff(h.y,x,n,log2(max(max(512./uSk.z,1024./uSk.w)*.7*t/F/uPx,1e-3)));   // 外皮的一个点在画面上有多大，就取哪一级
  float3 N=n*uM, r=reflect(rd,N), X=rd*t*uSc, l=uFl-X; float ll=dot(l,l); l/=sqrt(ll); warm=1.5/(1.+ll*.30)*(.55+.45*exp(-sq((x.x+.1)/1.3))); float sp=pow(max(dot(r,l),0.),mix(60.,9.,mR)),df=max(dot(N,l),0.),nv=-dot(N,rd),fr=pow(clamp(1.-nv,0.,1.),4.),fall=1./(.18+ll*.17);
  float3 me=env(r,mR)*mix(mA,float3(1.),fr*.6)*ao+uFc*uFI*(sp*1.5+df*.11+.012)*mA*ao*fall;
  float3 pa=mA*ao*(uEnv*float3(.030,.025,.024)*(.6+.4*N.x)+float3(.020,.024,.036)*max(dot(N,normalize(float3(-.6,-.6,-.5))),0.)+uFill*max(dot(N,normalize(float3(-.45,-.50,-.74))),0.)+uFc*uFI*(df*.50+.04)*fall)+env(r,mR)*(.045+.75*fr)*ao+uFc*uFI*sp*.30*(1.-mR)*fall;
  float3 c=mix(pa,me,mK)+mA*mE; c+=glint(h.y,x,n,rd,N,df*fall); c*=.12+.88*sstep(.02,.30,nv);   // 快要背过去的那一线反光不到一个点宽，留着就是一串虚点
  return float4(c*cov,cov); }
// 上沿那几道亮边不到一个点宽，一个点里走四条光线，边才是连着的
float4 shade(float2 p){ warm=0.; float k=1./uPx; return .25*(ray(p+k*float2(.125,.375))+ray(p+k*float2(-.375,.125))+ray(p+k*float2(-.125,-.375))+ray(p+k*float2(.375,-.125))); }
};
#undef uO
#undef uFl
#undef uFc
#undef uEnv
#undef uFill
#undef uL0
#undef uL1
#undef uL2
#undef uSk
#undef uBx
#undef uM
#undef uLid
#undef uFI
#undef uT
#undef uWheel
#undef uSc
#undef uPx
#undef uBurn
#undef uWrap
#undef uW
fragment float4 plasticPixel(ScreenOut in [[stage_in]], constant U_plastic &u [[buffer(0)]], texture2d<float> noi [[texture(0)]], texture2d<float> skin [[texture(1)]], texture2d<float> mat [[texture(2)]], texture2d<float> bgs [[texture(3)]]) {
    P_plastic s = { &u, noi, skin, mat, bgs, in.uv, in.at.xy };
    return s.shade(float2((in.uv.x - .5) * u.uW, in.uv.y * H));
}

// ---- torch
struct U_torch { float3 uO; float3 uFl; float3 uFc; float3 uEnv; float3 uFill; float3 uL0; float3 uL1; float3 uL2; float4 uSk; float4 uBx; float3x3 uM; float uLid; float uFI; float uT; float uWheel; float uSc; float uPx; float uBurn; float uWrap; float uW; };
// 防风的：一整块金属，顶上一个喷口，侧面一个按钮
// 打火机都用的：没有牌子，反的是窗外的灯和自己的火。uFill：屋里从身后来的一点光，不反光的壳靠它看得清。uSk：外壳那张图对着机身的哪一块；uWrap：花纹铺满的，顶上也接着折过去
#define uO (U_->uO)
#define uFl (U_->uFl)
#define uFc (U_->uFc)
#define uEnv (U_->uEnv)
#define uFill (U_->uFill)
#define uL0 (U_->uL0)
#define uL1 (U_->uL1)
#define uL2 (U_->uL2)
#define uSk (U_->uSk)
#define uBx (U_->uBx)
#define uM (U_->uM)
#define uLid (U_->uLid)
#define uFI (U_->uFI)
#define uT (U_->uT)
#define uWheel (U_->uWheel)
#define uSc (U_->uSc)
#define uPx (U_->uPx)
#define uBurn (U_->uBurn)
#define uWrap (U_->uWrap)
#define uW (U_->uW)
struct P_torch {
    constant U_torch *U_;
    texture2d<float> noi;
    texture2d<float> skin;
    texture2d<float> mat;
    float2 uv;
    float2 FC;
float2 U(float2 p){ return float2(p.x/uW+.5,p.y/H); }
float2 UC(float2 p){ return float2(p.x/620.+.5,p.y/H); }
float warm; float3 mA; float mR,mK,mE;
float box(float3 p,float3 b,float r){ float3 q=abs(p)-b+r; return length(max(q,float3(0.)))+min(max(q.x,max(q.y,q.z)),0.)-r; }
float2 mn(float2 a,float2 b){ return a.x<b.x?a:b; }
float tube(float2 p,float h,float r,float b){ float2 q=float2(length(p),abs(h))-float2(r,b); return min(max(q.x,q.y),0.)+length(max(q,float2(0.))); }
float3 turn(float3 p,float a){ float c=cos(a),s=sin(a); return float3(c*p.x+s*p.y,-s*p.x+c*p.y,p.z); }
float3 env(float3 r,float w){ float y=r.y; float3 c=mix(float3(.010,.012,.020),float3(.012,.009,.008),sstep(-.3,.4,y));
  float band=exp(-sq((y-.06)/(.13+w*.25))); float n=atTiled(noi,float2(r.x*.55,.31)).g; if(r.z>0.) c+=band*float3(.30,.19,.11)*uEnv*(.35+1.8*sstep(.45,.8,n));
  c+=float3(.36,.27,.20)*uEnv*exp(-sq((r.x-.42)/(.10+w*.2)))*exp(-y*y*2.2)*step(r.z,.25);
  c+=float3(.17,.22,.33)*(.35+.65*uEnv)*exp(-sq((r.x+.55)/(.16+w*.2)))*exp(-sq((y+.2)*1.1));
  float me=sstep(.10,-.45,r.z)*exp(-sq((r.x+.10)/.62)); c+=me*(uFc*.46*uFI*warm*exp(-sq((y-.42)/.40))+float3(.012,.0145,.021)); return c; }
// 外壳那张图：左边是正面（背面也是它，翻过来贴，字不会反），右边多出来的一条是侧面。正面、右侧、背面、左侧绕一圈都接得上。
// e：圆角多大、半边多厚；w：顺着圆角量，离正面的边还有多远，过了边是负的；c：侧面一条有多宽
float2 onSkin(float3 x,float3 n,float2 e){ float3 a=abs(n); float t=atan2(max(a.x,a.y),a.z),w=e.x*(1.-t)-max(e.y-e.x-abs(x.z),0.),f=e.x*(1.-sin(t)),c=2.*e.y-.8584*e.x; bool back=x.z<0.;
  if(a.x>a.y){ if(w<0.) return float2((uSk.z+((x.x>0.)!=back?-w:c+w))/(uSk.z+c),(uSk.y-x.y)/uSk.w); x.x+=(f-w)*sign(x.x); }
  else if(uWrap>0.){ x.y+=(f-abs(w))*sign(n.y); back=back&&w>0.; }   // 顶上、底下：从正面的边接着折过去
  float u=x.x-uSk.x; return float2((back?uSk.z-u:u)/(uSk.z+c),(uSk.y-x.y)/uSk.w); }
void swell(float3 x,thread float3 &n){ if(abs(n.z)>.9) n=normalize(n+float3(x.x*.085,(x.y-uSk.y+uSk.w*.5)*.030,0.)); }   // 机身微微鼓着：反光从一边滑到另一边，不然一整面一个颜色，像纸板
void face(float3 x,float3 n,float2 e,float lod){ float2 q=onSkin(x,n,e); mA=lin(atTiledLod(skin,q,lod).rgb); float4 m=atTiledLod(mat,q,lod); mK=m.r; mR=mix(.30,.62,m.g); mE=m.b; }
float2 map(float3 p){ float b=box(p-float3(0.,-3.22,0.),float3(1.52,3.26,.76),.24); b=max(b,dot(p.xy-float2(1.52,-.42),normalize(float2(.62,1.)))); float2 d=float2(b,1.);
  float s=tube(p.xz-float2(-.22,0.),p.y-.30,.50,.40); s=max(s,-tube(p.xz-float2(-.22,0.),p.y-.62,.34,.50)); d=mn(d,float2(s-.02,2.));
  d=mn(d,float2(length(float2(length(p.xz-float2(-.22,0.))-.44,p.y-.70))-.055,5.)); d=mn(d,float2(tube(p.xz-float2(-.22,0.),p.y-.42,.10,.12),4.));
  d=mn(d,float2(box(p-float3(1.50-uWheel*.10,-1.45,0.),float3(.17,.60,.36),.12),5.));
  d=mn(d,float2(box(p-float3(-.95,-5.35,.72),float3(.17,.62,.07),.06),3.)); return d; }
void stuff(float id,float3 x,thread float3 &n,float lod){
  if(id<1.5){ face(x,n,float2(.24,.76),lod); swell(x,n); if(mK>.5){ float b=atTiled(noi,x.xy*float2(1.3,1.3)).b+atTiled(noi,x.xy*2.9+.3).b-1.; n=normalize(n+float3(b,b,0.)*.05); mR=max(mR,.40); } mE=0.; }
  else if(id<2.5){ mA=mix(float3(.42),uL0,.5); mR=.38; } else if(id<3.5){ mA=float3(.10,.10,.09); mK=0.; mR=.08; } else if(id<4.5){ mA=float3(.55,.42,.20); mR=.5; } else { mA=uL2; mR=.34; mK=.65; } }
float3 glint(float id,float3 x,float3 n,float3 rd,float3 N,float lit){ if(id>2.5&&id<3.5) return float3(.05,.045,.03)*sstep(-5.2,-5.9,x.y); return id>3.5&&id<4.5?uFc*uFI*1.4:float3(0.); }
// 一束光线进去碰上什么；擦着边过去的按擦得多近给一点，边上就不起锯齿
float4 ray(float2 p){ float3 rd=normalize(float3(p.x,p.y-422.,F)); float3 ro=uM*(-uO)/uSc, d=uM*rd;
  float3 iv=1./d,n0=iv*(float3(uBx.x,uBx.y,0.)-ro),a1=abs(iv)*float3(uBx.z,uBx.w,.95),tA=n0-a1,tB=n0+a1; float t=max(max(tA.x,tA.y),tA.z),te=min(min(tB.x,tB.y),tB.z); if(t>te) return float4(0.);
  float2 h=float2(1.); bool hit=false; float mc=1e3,tm=t,cov=1.;
  for(int i=0;i<64;i++){ h=map(ro+d*t); if(h.x<.003){ hit=true; break; } if(h.x/t<mc){ mc=h.x/t; tm=t; } t+=h.x*.92; if(t>te) break; }
  if(!hit){ cov=1.-mc*F*uPx; if(cov<.02) return float4(0.); t=tm; }
  float3 x=ro+d*t; if(!hit) h=map(x); float k=.007; float3 n=normalize(float3(map(x+float3(k,0.,0.)).x-map(x-float3(k,0.,0.)).x,map(x+float3(0.,k,0.)).x-map(x-float3(0.,k,0.)).x,map(x+float3(0.,0.,k)).x-map(x-float3(0.,0.,k)).x));
  float ao=clamp(map(x+n*.16).x/.16,0.,1.)*.6+.4; mA=float3(.5); mR=.35; mK=1.; mE=0.; stuff(h.y,x,n,log2(max(max(512./uSk.z,1024./uSk.w)*.7*t/F/uPx,1e-3)));   // 外皮的一个点在画面上有多大，就取哪一级
  float3 N=n*uM, r=reflect(rd,N), X=rd*t*uSc, l=uFl-X; float ll=dot(l,l); l/=sqrt(ll); warm=1.5/(1.+ll*.30)*(.55+.45*exp(-sq((x.x+.1)/1.3))); float sp=pow(max(dot(r,l),0.),mix(60.,9.,mR)),df=max(dot(N,l),0.),nv=-dot(N,rd),fr=pow(clamp(1.-nv,0.,1.),4.),fall=1./(.18+ll*.17);
  float3 me=env(r,mR)*mix(mA,float3(1.),fr*.6)*ao+uFc*uFI*(sp*1.5+df*.11+.012)*mA*ao*fall;
  float3 pa=mA*ao*(uEnv*float3(.030,.025,.024)*(.6+.4*N.x)+float3(.020,.024,.036)*max(dot(N,normalize(float3(-.6,-.6,-.5))),0.)+uFill*max(dot(N,normalize(float3(-.45,-.50,-.74))),0.)+uFc*uFI*(df*.50+.04)*fall)+env(r,mR)*(.045+.75*fr)*ao+uFc*uFI*sp*.30*(1.-mR)*fall;
  float3 c=mix(pa,me,mK)+mA*mE; c+=glint(h.y,x,n,rd,N,df*fall); c*=.12+.88*sstep(.02,.30,nv);   // 快要背过去的那一线反光不到一个点宽，留着就是一串虚点
  return float4(c*cov,cov); }
// 上沿那几道亮边不到一个点宽，一个点里走四条光线，边才是连着的
float4 shade(float2 p){ warm=0.; float k=1./uPx; return .25*(ray(p+k*float2(.125,.375))+ray(p+k*float2(-.375,.125))+ray(p+k*float2(-.125,-.375))+ray(p+k*float2(.375,-.125))); }
};
#undef uO
#undef uFl
#undef uFc
#undef uEnv
#undef uFill
#undef uL0
#undef uL1
#undef uL2
#undef uSk
#undef uBx
#undef uM
#undef uLid
#undef uFI
#undef uT
#undef uWheel
#undef uSc
#undef uPx
#undef uBurn
#undef uWrap
#undef uW
fragment float4 torchPixel(ScreenOut in [[stage_in]], constant U_torch &u [[buffer(0)]], texture2d<float> noi [[texture(0)]], texture2d<float> skin [[texture(1)]], texture2d<float> mat [[texture(2)]]) {
    P_torch s = { &u, noi, skin, mat, in.uv, in.at.xy };
    return s.shade(float2((in.uv.x - .5) * u.uW, in.uv.y * H));
}

// ---- arc
struct U_arc { float3 uO; float3 uFl; float3 uFc; float3 uEnv; float3 uFill; float3 uL0; float3 uL1; float3 uL2; float4 uSk; float4 uBx; float3x3 uM; float uLid; float uFI; float uT; float uWheel; float uSc; float uPx; float uBurn; float uWrap; float uW; };
// 电弧的：一条长长的机身，开盖，四个电极，正面一个亮圈的按钮
// 打火机都用的：没有牌子，反的是窗外的灯和自己的火。uFill：屋里从身后来的一点光，不反光的壳靠它看得清。uSk：外壳那张图对着机身的哪一块；uWrap：花纹铺满的，顶上也接着折过去
#define uO (U_->uO)
#define uFl (U_->uFl)
#define uFc (U_->uFc)
#define uEnv (U_->uEnv)
#define uFill (U_->uFill)
#define uL0 (U_->uL0)
#define uL1 (U_->uL1)
#define uL2 (U_->uL2)
#define uSk (U_->uSk)
#define uBx (U_->uBx)
#define uM (U_->uM)
#define uLid (U_->uLid)
#define uFI (U_->uFI)
#define uT (U_->uT)
#define uWheel (U_->uWheel)
#define uSc (U_->uSc)
#define uPx (U_->uPx)
#define uBurn (U_->uBurn)
#define uWrap (U_->uWrap)
#define uW (U_->uW)
struct P_arc {
    constant U_arc *U_;
    texture2d<float> noi;
    texture2d<float> skin;
    texture2d<float> mat;
    float2 uv;
    float2 FC;
float2 U(float2 p){ return float2(p.x/uW+.5,p.y/H); }
float2 UC(float2 p){ return float2(p.x/620.+.5,p.y/H); }
float warm; float3 mA; float mR,mK,mE;
float box(float3 p,float3 b,float r){ float3 q=abs(p)-b+r; return length(max(q,float3(0.)))+min(max(q.x,max(q.y,q.z)),0.)-r; }
float2 mn(float2 a,float2 b){ return a.x<b.x?a:b; }
float tube(float2 p,float h,float r,float b){ float2 q=float2(length(p),abs(h))-float2(r,b); return min(max(q.x,q.y),0.)+length(max(q,float2(0.))); }
float3 turn(float3 p,float a){ float c=cos(a),s=sin(a); return float3(c*p.x+s*p.y,-s*p.x+c*p.y,p.z); }
float3 env(float3 r,float w){ float y=r.y; float3 c=mix(float3(.010,.012,.020),float3(.012,.009,.008),sstep(-.3,.4,y));
  float band=exp(-sq((y-.06)/(.13+w*.25))); float n=atTiled(noi,float2(r.x*.55,.31)).g; if(r.z>0.) c+=band*float3(.30,.19,.11)*uEnv*(.35+1.8*sstep(.45,.8,n));
  c+=float3(.36,.27,.20)*uEnv*exp(-sq((r.x-.42)/(.10+w*.2)))*exp(-y*y*2.2)*step(r.z,.25);
  c+=float3(.17,.22,.33)*(.35+.65*uEnv)*exp(-sq((r.x+.55)/(.16+w*.2)))*exp(-sq((y+.2)*1.1));
  float me=sstep(.10,-.45,r.z)*exp(-sq((r.x+.10)/.62)); c+=me*(uFc*.46*uFI*warm*exp(-sq((y-.42)/.40))+float3(.012,.0145,.021)); return c; }
// 外壳那张图：左边是正面（背面也是它，翻过来贴，字不会反），右边多出来的一条是侧面。正面、右侧、背面、左侧绕一圈都接得上。
// e：圆角多大、半边多厚；w：顺着圆角量，离正面的边还有多远，过了边是负的；c：侧面一条有多宽
float2 onSkin(float3 x,float3 n,float2 e){ float3 a=abs(n); float t=atan2(max(a.x,a.y),a.z),w=e.x*(1.-t)-max(e.y-e.x-abs(x.z),0.),f=e.x*(1.-sin(t)),c=2.*e.y-.8584*e.x; bool back=x.z<0.;
  if(a.x>a.y){ if(w<0.) return float2((uSk.z+((x.x>0.)!=back?-w:c+w))/(uSk.z+c),(uSk.y-x.y)/uSk.w); x.x+=(f-w)*sign(x.x); }
  else if(uWrap>0.){ x.y+=(f-abs(w))*sign(n.y); back=back&&w>0.; }   // 顶上、底下：从正面的边接着折过去
  float u=x.x-uSk.x; return float2((back?uSk.z-u:u)/(uSk.z+c),(uSk.y-x.y)/uSk.w); }
void swell(float3 x,thread float3 &n){ if(abs(n.z)>.9) n=normalize(n+float3(x.x*.085,(x.y-uSk.y+uSk.w*.5)*.030,0.)); }   // 机身微微鼓着：反光从一边滑到另一边，不然一整面一个颜色，像纸板
void face(float3 x,float3 n,float2 e,float lod){ float2 q=onSkin(x,n,e); mA=lin(atTiledLod(skin,q,lod).rgb); float4 m=atTiledLod(mat,q,lod); mK=m.r; mR=mix(.30,.62,m.g); mE=m.b; }
float3 lidside(float3 p){ return turn(p-float3(-1.09,0.,0.),uLid)+float3(-1.09,0.,0.); }
float2 map(float3 p){ float hl=(uSk.w-uSk.y-.01)*.5; float2 d=float2(box(p-float3(0.,-.01-hl,0.),float3(1.10,hl-.01,.58),.17),1.);
  d=mn(d,float2(box(p-float3(0.,.12,0.),float3(.95,.20,.44),.05),2.)); float3 c=float3(abs(p.x),p.y-.40,abs(p.z)); d=mn(d,float2(tube(c.xz-float2(.46,.17),c.y,.055,.20),3.));
  float2 b=float2(length(p.xy-float2(0.,-1.45)),p.z-.58); d=mn(d,float2(length(max(abs(b)-float2(.36,.03),float2(0.)))-.02,5.));
  float3 k=lidside(p)-float3(0.,.72,0.); float l=box(k,float3(1.10,.70,.58),.17); l=max(l,-box(k+float3(0.,.30,0.),float3(1.00,.86,.49),.12)); d=mn(d,float2(l,1.5)); return d; }
void stuff(float id,float3 x,thread float3 &n,float lod){
  if(id<1.8){ face(id<1.2?x:lidside(x),id<1.2?n:turn(n,uLid),float2(.17,.58),lod); if(id<1.2) swell(x,n); if(mK>.5){ float b=atTiled(noi,float2(x.y*2.4,x.x*.05)).b-.5; n=normalize(n+float3(0.,b*.10,0.)); } mE=0.; }
  else if(id<2.5){ mA=float3(.55,.53,.50); mK=0.; mR=.7; } else if(id<3.5){ mA=float3(.58,.57,.55); mR=.3; } else { mA=mix(uL0,float3(.3),.3); mR=.4; } }
float3 glint(float id,float3 x,float3 n,float3 rd,float3 N,float lit){ if(id<4.5) return id>2.5&&id<3.5?uFc*uFI*.5:float3(0.); float r=length(x.xy-float2(0.,-1.45)); return uL2*(.10+.55*uFI)*exp(-sq((r-.27)/.045)); }
// 一束光线进去碰上什么；擦着边过去的按擦得多近给一点，边上就不起锯齿
float4 ray(float2 p){ float3 rd=normalize(float3(p.x,p.y-422.,F)); float3 ro=uM*(-uO)/uSc, d=uM*rd;
  float3 iv=1./d,n0=iv*(float3(uBx.x,uBx.y,0.)-ro),a1=abs(iv)*float3(uBx.z,uBx.w,.95),tA=n0-a1,tB=n0+a1; float t=max(max(tA.x,tA.y),tA.z),te=min(min(tB.x,tB.y),tB.z); if(t>te) return float4(0.);
  float2 h=float2(1.); bool hit=false; float mc=1e3,tm=t,cov=1.;
  for(int i=0;i<64;i++){ h=map(ro+d*t); if(h.x<.003){ hit=true; break; } if(h.x/t<mc){ mc=h.x/t; tm=t; } t+=h.x*.92; if(t>te) break; }
  if(!hit){ cov=1.-mc*F*uPx; if(cov<.02) return float4(0.); t=tm; }
  float3 x=ro+d*t; if(!hit) h=map(x); float k=.007; float3 n=normalize(float3(map(x+float3(k,0.,0.)).x-map(x-float3(k,0.,0.)).x,map(x+float3(0.,k,0.)).x-map(x-float3(0.,k,0.)).x,map(x+float3(0.,0.,k)).x-map(x-float3(0.,0.,k)).x));
  float ao=clamp(map(x+n*.16).x/.16,0.,1.)*.6+.4; mA=float3(.5); mR=.35; mK=1.; mE=0.; stuff(h.y,x,n,log2(max(max(512./uSk.z,1024./uSk.w)*.7*t/F/uPx,1e-3)));   // 外皮的一个点在画面上有多大，就取哪一级
  float3 N=n*uM, r=reflect(rd,N), X=rd*t*uSc, l=uFl-X; float ll=dot(l,l); l/=sqrt(ll); warm=1.5/(1.+ll*.30)*(.55+.45*exp(-sq((x.x+.1)/1.3))); float sp=pow(max(dot(r,l),0.),mix(60.,9.,mR)),df=max(dot(N,l),0.),nv=-dot(N,rd),fr=pow(clamp(1.-nv,0.,1.),4.),fall=1./(.18+ll*.17);
  float3 me=env(r,mR)*mix(mA,float3(1.),fr*.6)*ao+uFc*uFI*(sp*1.5+df*.11+.012)*mA*ao*fall;
  float3 pa=mA*ao*(uEnv*float3(.030,.025,.024)*(.6+.4*N.x)+float3(.020,.024,.036)*max(dot(N,normalize(float3(-.6,-.6,-.5))),0.)+uFill*max(dot(N,normalize(float3(-.45,-.50,-.74))),0.)+uFc*uFI*(df*.50+.04)*fall)+env(r,mR)*(.045+.75*fr)*ao+uFc*uFI*sp*.30*(1.-mR)*fall;
  float3 c=mix(pa,me,mK)+mA*mE; c+=glint(h.y,x,n,rd,N,df*fall); c*=.12+.88*sstep(.02,.30,nv);   // 快要背过去的那一线反光不到一个点宽，留着就是一串虚点
  return float4(c*cov,cov); }
// 上沿那几道亮边不到一个点宽，一个点里走四条光线，边才是连着的
float4 shade(float2 p){ warm=0.; float k=1./uPx; return .25*(ray(p+k*float2(.125,.375))+ray(p+k*float2(-.375,.125))+ray(p+k*float2(-.125,-.375))+ray(p+k*float2(.375,-.125))); }
};
#undef uO
#undef uFl
#undef uFc
#undef uEnv
#undef uFill
#undef uL0
#undef uL1
#undef uL2
#undef uSk
#undef uBx
#undef uM
#undef uLid
#undef uFI
#undef uT
#undef uWheel
#undef uSc
#undef uPx
#undef uBurn
#undef uWrap
#undef uW
fragment float4 arcPixel(ScreenOut in [[stage_in]], constant U_arc &u [[buffer(0)]], texture2d<float> noi [[texture(0)]], texture2d<float> skin [[texture(1)]], texture2d<float> mat [[texture(2)]]) {
    P_arc s = { &u, noi, skin, mat, in.uv, in.at.xy };
    return s.shade(float2((in.uv.x - .5) * u.uW, in.uv.y * H));
}

// ---- match
struct U_match { float3 uO; float3 uFl; float3 uFc; float3 uEnv; float3 uFill; float3 uL0; float3 uL1; float3 uL2; float4 uSk; float4 uBx; float3x3 uM; float uLid; float uFI; float uT; float uWheel; float uSc; float uPx; float uBurn; float uWrap; float uW; };
// 捏着的一根火柴：木杆、火柴头；烧过的那一截发黑、弯一点。uBurn 烧到杆上多长
// 打火机都用的：没有牌子，反的是窗外的灯和自己的火。uFill：屋里从身后来的一点光，不反光的壳靠它看得清。uSk：外壳那张图对着机身的哪一块；uWrap：花纹铺满的，顶上也接着折过去
#define uO (U_->uO)
#define uFl (U_->uFl)
#define uFc (U_->uFc)
#define uEnv (U_->uEnv)
#define uFill (U_->uFill)
#define uL0 (U_->uL0)
#define uL1 (U_->uL1)
#define uL2 (U_->uL2)
#define uSk (U_->uSk)
#define uBx (U_->uBx)
#define uM (U_->uM)
#define uLid (U_->uLid)
#define uFI (U_->uFI)
#define uT (U_->uT)
#define uWheel (U_->uWheel)
#define uSc (U_->uSc)
#define uPx (U_->uPx)
#define uBurn (U_->uBurn)
#define uWrap (U_->uWrap)
#define uW (U_->uW)
struct P_match {
    constant U_match *U_;
    texture2d<float> noi;
    texture2d<float> skin;
    texture2d<float> mat;
    float2 uv;
    float2 FC;
float2 U(float2 p){ return float2(p.x/uW+.5,p.y/H); }
float2 UC(float2 p){ return float2(p.x/620.+.5,p.y/H); }
float warm; float3 mA; float mR,mK,mE;
float box(float3 p,float3 b,float r){ float3 q=abs(p)-b+r; return length(max(q,float3(0.)))+min(max(q.x,max(q.y,q.z)),0.)-r; }
float2 mn(float2 a,float2 b){ return a.x<b.x?a:b; }
float tube(float2 p,float h,float r,float b){ float2 q=float2(length(p),abs(h))-float2(r,b); return min(max(q.x,q.y),0.)+length(max(q,float2(0.))); }
float3 turn(float3 p,float a){ float c=cos(a),s=sin(a); return float3(c*p.x+s*p.y,-s*p.x+c*p.y,p.z); }
float3 env(float3 r,float w){ float y=r.y; float3 c=mix(float3(.010,.012,.020),float3(.012,.009,.008),sstep(-.3,.4,y));
  float band=exp(-sq((y-.06)/(.13+w*.25))); float n=atTiled(noi,float2(r.x*.55,.31)).g; if(r.z>0.) c+=band*float3(.30,.19,.11)*uEnv*(.35+1.8*sstep(.45,.8,n));
  c+=float3(.36,.27,.20)*uEnv*exp(-sq((r.x-.42)/(.10+w*.2)))*exp(-y*y*2.2)*step(r.z,.25);
  c+=float3(.17,.22,.33)*(.35+.65*uEnv)*exp(-sq((r.x+.55)/(.16+w*.2)))*exp(-sq((y+.2)*1.1));
  float me=sstep(.10,-.45,r.z)*exp(-sq((r.x+.10)/.62)); c+=me*(uFc*.46*uFI*warm*exp(-sq((y-.42)/.40))+float3(.012,.0145,.021)); return c; }
// 外壳那张图：左边是正面（背面也是它，翻过来贴，字不会反），右边多出来的一条是侧面。正面、右侧、背面、左侧绕一圈都接得上。
// e：圆角多大、半边多厚；w：顺着圆角量，离正面的边还有多远，过了边是负的；c：侧面一条有多宽
float2 onSkin(float3 x,float3 n,float2 e){ float3 a=abs(n); float t=atan2(max(a.x,a.y),a.z),w=e.x*(1.-t)-max(e.y-e.x-abs(x.z),0.),f=e.x*(1.-sin(t)),c=2.*e.y-.8584*e.x; bool back=x.z<0.;
  if(a.x>a.y){ if(w<0.) return float2((uSk.z+((x.x>0.)!=back?-w:c+w))/(uSk.z+c),(uSk.y-x.y)/uSk.w); x.x+=(f-w)*sign(x.x); }
  else if(uWrap>0.){ x.y+=(f-abs(w))*sign(n.y); back=back&&w>0.; }   // 顶上、底下：从正面的边接着折过去
  float u=x.x-uSk.x; return float2((back?uSk.z-u:u)/(uSk.z+c),(uSk.y-x.y)/uSk.w); }
void swell(float3 x,thread float3 &n){ if(abs(n.z)>.9) n=normalize(n+float3(x.x*.085,(x.y-uSk.y+uSk.w*.5)*.030,0.)); }   // 机身微微鼓着：反光从一边滑到另一边，不然一整面一个颜色，像纸板
void face(float3 x,float3 n,float2 e,float lod){ float2 q=onSkin(x,n,e); mA=lin(atTiledLod(skin,q,lod).rgb); float4 m=atTiledLod(mat,q,lod); mK=m.r; mR=mix(.30,.62,m.g); mE=m.b; }
float2 map(float3 p){ float bend=.030*uBurn*sq(max(p.y+uBurn+.2,0.)); float3 q=p-float3(bend,0.,0.); float thin=1.-.35*sstep(-uBurn-.1,-uBurn+.5,q.y)*step(.02,uBurn);
  float2 d=float2(box(q-float3(0.,-2.47,0.),float3(.105*thin,2.4,.105*thin),.02),1.); float3 h=q/float3(.17,.27,.17); d=mn(d,float2((length(h)-1.)*.16*(1.-.0*uBurn),2.)); return d; }
void stuff(float id,float3 x,thread float3 &n,float lod){ float b=atTiled(noi,float2(x.x*1.2+x.z,x.y*.22)).b,char1=sstep(-uBurn-.30,-uBurn-.02,x.y)*step(.01,uBurn);
  if(id<1.5){ mA=mix(float3(.60,.42,.22)*(.72+.56*b),float3(.018,.015,.013),char1); mK=0.; mR=.85; } else { float g=atTiled(noi,x.xy*1.7).b; mA=mix(uL2*(.7+.6*g),float3(.022,.019,.018),step(.01,uBurn)); mK=0.; mR=.95; n=normalize(n+float3(g-.5,atTiled(noi,x.xy*1.7+.4).b-.5,0.)*.35); }
  mE=0.; }
float3 glint(float id,float3 x,float3 n,float3 rd,float3 N,float lit){ float e=sstep(-uBurn-.22,-uBurn+.02,x.y)*step(.01,uBurn); return float3(1.2,.24,.03)*e*(.25+.75*uFI)*(.4+.9*atTiled(noi,x.xy*2.1+float2(uT*.05,0.)).g)*sstep(.45,.0,x.y+uBurn); }
// 一束光线进去碰上什么；擦着边过去的按擦得多近给一点，边上就不起锯齿
float4 ray(float2 p){ float3 rd=normalize(float3(p.x,p.y-422.,F)); float3 ro=uM*(-uO)/uSc, d=uM*rd;
  float3 iv=1./d,n0=iv*(float3(uBx.x,uBx.y,0.)-ro),a1=abs(iv)*float3(uBx.z,uBx.w,.95),tA=n0-a1,tB=n0+a1; float t=max(max(tA.x,tA.y),tA.z),te=min(min(tB.x,tB.y),tB.z); if(t>te) return float4(0.);
  float2 h=float2(1.); bool hit=false; float mc=1e3,tm=t,cov=1.;
  for(int i=0;i<64;i++){ h=map(ro+d*t); if(h.x<.003){ hit=true; break; } if(h.x/t<mc){ mc=h.x/t; tm=t; } t+=h.x*.92; if(t>te) break; }
  if(!hit){ cov=1.-mc*F*uPx; if(cov<.02) return float4(0.); t=tm; }
  float3 x=ro+d*t; if(!hit) h=map(x); float k=.007; float3 n=normalize(float3(map(x+float3(k,0.,0.)).x-map(x-float3(k,0.,0.)).x,map(x+float3(0.,k,0.)).x-map(x-float3(0.,k,0.)).x,map(x+float3(0.,0.,k)).x-map(x-float3(0.,0.,k)).x));
  float ao=clamp(map(x+n*.16).x/.16,0.,1.)*.6+.4; mA=float3(.5); mR=.35; mK=1.; mE=0.; stuff(h.y,x,n,log2(max(max(512./uSk.z,1024./uSk.w)*.7*t/F/uPx,1e-3)));   // 外皮的一个点在画面上有多大，就取哪一级
  float3 N=n*uM, r=reflect(rd,N), X=rd*t*uSc, l=uFl-X; float ll=dot(l,l); l/=sqrt(ll); warm=1.5/(1.+ll*.30)*(.55+.45*exp(-sq((x.x+.1)/1.3))); float sp=pow(max(dot(r,l),0.),mix(60.,9.,mR)),df=max(dot(N,l),0.),nv=-dot(N,rd),fr=pow(clamp(1.-nv,0.,1.),4.),fall=1./(.18+ll*.17);
  float3 me=env(r,mR)*mix(mA,float3(1.),fr*.6)*ao+uFc*uFI*(sp*1.5+df*.11+.012)*mA*ao*fall;
  float3 pa=mA*ao*(uEnv*float3(.030,.025,.024)*(.6+.4*N.x)+float3(.020,.024,.036)*max(dot(N,normalize(float3(-.6,-.6,-.5))),0.)+uFill*max(dot(N,normalize(float3(-.45,-.50,-.74))),0.)+uFc*uFI*(df*.50+.04)*fall)+env(r,mR)*(.045+.75*fr)*ao+uFc*uFI*sp*.30*(1.-mR)*fall;
  float3 c=mix(pa,me,mK)+mA*mE; c+=glint(h.y,x,n,rd,N,df*fall); c*=.12+.88*sstep(.02,.30,nv);   // 快要背过去的那一线反光不到一个点宽，留着就是一串虚点
  return float4(c*cov,cov); }
// 上沿那几道亮边不到一个点宽，一个点里走四条光线，边才是连着的
float4 shade(float2 p){ warm=0.; float k=1./uPx; return .25*(ray(p+k*float2(.125,.375))+ray(p+k*float2(-.375,.125))+ray(p+k*float2(-.125,-.375))+ray(p+k*float2(.375,-.125))); }
};
#undef uO
#undef uFl
#undef uFc
#undef uEnv
#undef uFill
#undef uL0
#undef uL1
#undef uL2
#undef uSk
#undef uBx
#undef uM
#undef uLid
#undef uFI
#undef uT
#undef uWheel
#undef uSc
#undef uPx
#undef uBurn
#undef uWrap
#undef uW
fragment float4 matchPixel(ScreenOut in [[stage_in]], constant U_match &u [[buffer(0)]], texture2d<float> noi [[texture(0)]], texture2d<float> skin [[texture(1)]], texture2d<float> mat [[texture(2)]]) {
    P_match s = { &u, noi, skin, mat, in.uv, in.at.xy };
    return s.shade(float2((in.uv.x - .5) * u.uW, in.uv.y * H));
}

// ---- matchbox
struct U_matchbox { float3 uO; float3 uFl; float3 uFc; float3 uEnv; float3 uFill; float3 uL0; float3 uL1; float3 uL2; float4 uSk; float4 uBx; float3x3 uM; float uLid; float uFI; float uT; float uWheel; float uSc; float uPx; float uBurn; float uWrap; float uW; };
// 火柴盒：正面是外壳那张图，侧面一条擦皮
// 打火机都用的：没有牌子，反的是窗外的灯和自己的火。uFill：屋里从身后来的一点光，不反光的壳靠它看得清。uSk：外壳那张图对着机身的哪一块；uWrap：花纹铺满的，顶上也接着折过去
#define uO (U_->uO)
#define uFl (U_->uFl)
#define uFc (U_->uFc)
#define uEnv (U_->uEnv)
#define uFill (U_->uFill)
#define uL0 (U_->uL0)
#define uL1 (U_->uL1)
#define uL2 (U_->uL2)
#define uSk (U_->uSk)
#define uBx (U_->uBx)
#define uM (U_->uM)
#define uLid (U_->uLid)
#define uFI (U_->uFI)
#define uT (U_->uT)
#define uWheel (U_->uWheel)
#define uSc (U_->uSc)
#define uPx (U_->uPx)
#define uBurn (U_->uBurn)
#define uWrap (U_->uWrap)
#define uW (U_->uW)
struct P_matchbox {
    constant U_matchbox *U_;
    texture2d<float> noi;
    texture2d<float> skin;
    texture2d<float> mat;
    float2 uv;
    float2 FC;
float2 U(float2 p){ return float2(p.x/uW+.5,p.y/H); }
float2 UC(float2 p){ return float2(p.x/620.+.5,p.y/H); }
float warm; float3 mA; float mR,mK,mE;
float box(float3 p,float3 b,float r){ float3 q=abs(p)-b+r; return length(max(q,float3(0.)))+min(max(q.x,max(q.y,q.z)),0.)-r; }
float2 mn(float2 a,float2 b){ return a.x<b.x?a:b; }
float tube(float2 p,float h,float r,float b){ float2 q=float2(length(p),abs(h))-float2(r,b); return min(max(q.x,q.y),0.)+length(max(q,float2(0.))); }
float3 turn(float3 p,float a){ float c=cos(a),s=sin(a); return float3(c*p.x+s*p.y,-s*p.x+c*p.y,p.z); }
float3 env(float3 r,float w){ float y=r.y; float3 c=mix(float3(.010,.012,.020),float3(.012,.009,.008),sstep(-.3,.4,y));
  float band=exp(-sq((y-.06)/(.13+w*.25))); float n=atTiled(noi,float2(r.x*.55,.31)).g; if(r.z>0.) c+=band*float3(.30,.19,.11)*uEnv*(.35+1.8*sstep(.45,.8,n));
  c+=float3(.36,.27,.20)*uEnv*exp(-sq((r.x-.42)/(.10+w*.2)))*exp(-y*y*2.2)*step(r.z,.25);
  c+=float3(.17,.22,.33)*(.35+.65*uEnv)*exp(-sq((r.x+.55)/(.16+w*.2)))*exp(-sq((y+.2)*1.1));
  float me=sstep(.10,-.45,r.z)*exp(-sq((r.x+.10)/.62)); c+=me*(uFc*.46*uFI*warm*exp(-sq((y-.42)/.40))+float3(.012,.0145,.021)); return c; }
// 外壳那张图：左边是正面（背面也是它，翻过来贴，字不会反），右边多出来的一条是侧面。正面、右侧、背面、左侧绕一圈都接得上。
// e：圆角多大、半边多厚；w：顺着圆角量，离正面的边还有多远，过了边是负的；c：侧面一条有多宽
float2 onSkin(float3 x,float3 n,float2 e){ float3 a=abs(n); float t=atan2(max(a.x,a.y),a.z),w=e.x*(1.-t)-max(e.y-e.x-abs(x.z),0.),f=e.x*(1.-sin(t)),c=2.*e.y-.8584*e.x; bool back=x.z<0.;
  if(a.x>a.y){ if(w<0.) return float2((uSk.z+((x.x>0.)!=back?-w:c+w))/(uSk.z+c),(uSk.y-x.y)/uSk.w); x.x+=(f-w)*sign(x.x); }
  else if(uWrap>0.){ x.y+=(f-abs(w))*sign(n.y); back=back&&w>0.; }   // 顶上、底下：从正面的边接着折过去
  float u=x.x-uSk.x; return float2((back?uSk.z-u:u)/(uSk.z+c),(uSk.y-x.y)/uSk.w); }
void swell(float3 x,thread float3 &n){ if(abs(n.z)>.9) n=normalize(n+float3(x.x*.085,(x.y-uSk.y+uSk.w*.5)*.030,0.)); }   // 机身微微鼓着：反光从一边滑到另一边，不然一整面一个颜色，像纸板
void face(float3 x,float3 n,float2 e,float lod){ float2 q=onSkin(x,n,e); mA=lin(atTiledLod(skin,q,lod).rgb); float4 m=atTiledLod(mat,q,lod); mK=m.r; mR=mix(.30,.62,m.g); mE=m.b; }
float2 map(float3 p){ return float2(box(p-float3(0.,0.,0.),float3(2.55,1.72,.62),.05),abs(p.y)>1.66?3.:1.); }
void stuff(float id,float3 x,thread float3 &n,float lod){ if(id<1.5){ face(x,n,float2(.05,.62),lod); mR=.7; float b=atTiled(noi,x.xy*.7).b-.5; n=normalize(n+float3(b,-b,0.)*.05); } else { float g=atTiled(noi,x.xz*2.3).b; mA=float3(.085,.050,.042)*(.6+.9*g); mK=0.; mR=.95; } mE=0.; }
float3 glint(float id,float3 x,float3 n,float3 rd,float3 N,float lit){ return float3(0.); }
// 一束光线进去碰上什么；擦着边过去的按擦得多近给一点，边上就不起锯齿
float4 ray(float2 p){ float3 rd=normalize(float3(p.x,p.y-422.,F)); float3 ro=uM*(-uO)/uSc, d=uM*rd;
  float3 iv=1./d,n0=iv*(float3(uBx.x,uBx.y,0.)-ro),a1=abs(iv)*float3(uBx.z,uBx.w,.95),tA=n0-a1,tB=n0+a1; float t=max(max(tA.x,tA.y),tA.z),te=min(min(tB.x,tB.y),tB.z); if(t>te) return float4(0.);
  float2 h=float2(1.); bool hit=false; float mc=1e3,tm=t,cov=1.;
  for(int i=0;i<64;i++){ h=map(ro+d*t); if(h.x<.003){ hit=true; break; } if(h.x/t<mc){ mc=h.x/t; tm=t; } t+=h.x*.92; if(t>te) break; }
  if(!hit){ cov=1.-mc*F*uPx; if(cov<.02) return float4(0.); t=tm; }
  float3 x=ro+d*t; if(!hit) h=map(x); float k=.007; float3 n=normalize(float3(map(x+float3(k,0.,0.)).x-map(x-float3(k,0.,0.)).x,map(x+float3(0.,k,0.)).x-map(x-float3(0.,k,0.)).x,map(x+float3(0.,0.,k)).x-map(x-float3(0.,0.,k)).x));
  float ao=clamp(map(x+n*.16).x/.16,0.,1.)*.6+.4; mA=float3(.5); mR=.35; mK=1.; mE=0.; stuff(h.y,x,n,log2(max(max(512./uSk.z,1024./uSk.w)*.7*t/F/uPx,1e-3)));   // 外皮的一个点在画面上有多大，就取哪一级
  float3 N=n*uM, r=reflect(rd,N), X=rd*t*uSc, l=uFl-X; float ll=dot(l,l); l/=sqrt(ll); warm=1.5/(1.+ll*.30)*(.55+.45*exp(-sq((x.x+.1)/1.3))); float sp=pow(max(dot(r,l),0.),mix(60.,9.,mR)),df=max(dot(N,l),0.),nv=-dot(N,rd),fr=pow(clamp(1.-nv,0.,1.),4.),fall=1./(.18+ll*.17);
  float3 me=env(r,mR)*mix(mA,float3(1.),fr*.6)*ao+uFc*uFI*(sp*1.5+df*.11+.012)*mA*ao*fall;
  float3 pa=mA*ao*(uEnv*float3(.030,.025,.024)*(.6+.4*N.x)+float3(.020,.024,.036)*max(dot(N,normalize(float3(-.6,-.6,-.5))),0.)+uFill*max(dot(N,normalize(float3(-.45,-.50,-.74))),0.)+uFc*uFI*(df*.50+.04)*fall)+env(r,mR)*(.045+.75*fr)*ao+uFc*uFI*sp*.30*(1.-mR)*fall;
  float3 c=mix(pa,me,mK)+mA*mE; c+=glint(h.y,x,n,rd,N,df*fall); c*=.12+.88*sstep(.02,.30,nv);   // 快要背过去的那一线反光不到一个点宽，留着就是一串虚点
  return float4(c*cov,cov); }
// 上沿那几道亮边不到一个点宽，一个点里走四条光线，边才是连着的
float4 shade(float2 p){ warm=0.; float k=1./uPx; return .25*(ray(p+k*float2(.125,.375))+ray(p+k*float2(-.375,.125))+ray(p+k*float2(-.125,-.375))+ray(p+k*float2(.375,-.125))); }
};
#undef uO
#undef uFl
#undef uFc
#undef uEnv
#undef uFill
#undef uL0
#undef uL1
#undef uL2
#undef uSk
#undef uBx
#undef uM
#undef uLid
#undef uFI
#undef uT
#undef uWheel
#undef uSc
#undef uPx
#undef uBurn
#undef uWrap
#undef uW
fragment float4 matchboxPixel(ScreenOut in [[stage_in]], constant U_matchbox &u [[buffer(0)]], texture2d<float> noi [[texture(0)]], texture2d<float> skin [[texture(1)]], texture2d<float> mat [[texture(2)]]) {
    P_matchbox s = { &u, noi, skin, mat, in.uv, in.at.xy };
    return s.shade(float2((in.uv.x - .5) * u.uW, in.uv.y * H));
}

// ---- mix
struct U_mix { float4 uE; float3 uTipS; float3 uFc; float3 uSm; float3 uSky; float3 uGl; float uT; float uLt; float uRf; float uRb; float2 uTx; float4 uFs; float uBend; float uFI; float uFk; float uFt; float3 uF0; float3 uF1; float3 uF2; float4 uAr; float uW; };
// 合到一起：窗外、玻璃上的倒影、远处的烟、细烟、打火机、火、烟、近处的烟
#define uE (U_->uE)
#define uTipS (U_->uTipS)
#define uFc (U_->uFc)
#define uSm (U_->uSm)
#define uSky (U_->uSky)
#define uGl (U_->uGl)
#define uT (U_->uT)
#define uLt (U_->uLt)
#define uRf (U_->uRf)
#define uRb (U_->uRb)
#define uTx (U_->uTx)
#define uFs (U_->uFs)
#define uBend (U_->uBend)
#define uFI (U_->uFI)
#define uFk (U_->uFk)
#define uFt (U_->uFt)
#define uF0 (U_->uF0)
#define uF1 (U_->uF1)
#define uF2 (U_->uF2)
#define uAr (U_->uAr)
#define uW (U_->uW)
struct P_mix {
    constant U_mix *U_;
    texture2d<float> noi;
    texture2d<float> bg;
    texture2d<float> bgs;
    texture2d<float> smk;
    texture2d<float> wsp;
    texture2d<float> litr;
    texture2d<float> obj;
    float2 uv;
    float2 FC;
float2 U(float2 p){ return float2(p.x/uW+.5,p.y/H); }
float2 UC(float2 p){ return float2(p.x/620.+.5,p.y/H); }
// 三种火：软的（烛火、火柴）、直火、电弧。uF0 外焰，uF1 里头，uF2 根上那点蓝
float3 flame(float2 p){ float t=uFt; float2 q=(p-uFs.xy)/uFs.z; float cs=cos(uFs.w),sn=sin(uFs.w); q=float2(cs*q.x-sn*q.y,sn*q.x+cs*q.y); q.y=-q.y; float y=q.y; if(y<-.12||y>1.25||abs(q.x)>.6) return float3(0.);
  float n=atTiled(noi,float2(.13+t*.05,y*.16-t*.42)).r-.5,n2=atTiled(noi,float2(.6-t*.03,y*.30-t*.72)).g-.5,k=max(y,0.);
  float x=q.x-(n*.30*k*k+n2*.09*k)-uBend*k*k, top=.93+.14*(atTiled(noi,float2(t*.21,.5)).r-.5)*2.; float v=clamp(y/top,0.,1.);
  float w=.262*pow(v+.05,.50)*pow(1.-v,.78)*(1.+.22*n2)+.0001, d=abs(x)/w;
  float b=sstep(1.06,.30,d), core=sstep(.82,.0,d), up=sstep(.03,.40,v);
  float3 c=mix(uF0,uF1,core)*b*(.22+1.5*core)*up*(1.15-.55*v)*6.2;
  c*=sstep(1.,.90,v); c+=uF0*float3(1.,1.7,2.7)*b*.22*(1.-up);
  c+=uF2*sstep(1.25,.55,d)*sstep(.16,.62,d+.25)*exp(-sq((v-.05)/.11));
  return c*uFI*step(y,1.2); }
float3 jet(float2 p){ float2 q=(p-uFs.xy)/uFs.z; float cs=cos(uFs.w),sn=sin(uFs.w); q=float2(cs*q.x-sn*q.y,sn*q.x+cs*q.y); float y=-q.y,x=q.x+uBend*.2*y*y; if(y<-.06||y>1.2||abs(x)>.4) return float3(0.);
  float n=atTiled(noi,float2(.4,y*.5-uFt*2.6)).b-.5,v=clamp(y/(1.+.05*n),0.,1.),w=.070*(1.-.35*v)*pow(1.-v,.55)*(1.+.25*n)+.0004,d=abs(x)/w,a=abs(x)/(w*.42*pow(max(1.-v*1.75,0.),.6)+.0004);
  float di=.72+.42*sq(sin(v*22.-1.))*(1.-v);
  return (uF0*1.5*exp(-d*d*1.6)*(1.-v*v)+uF1*4.6*exp(-a*a*1.4)*sstep(.60,.35,v)*di+uF0*.16*exp(-d*.55)*(1.-v))*uFI*sstep(-.03,.02,y); }
float bolt(float2 p,float2 a,float2 b,float k){ float2 d=b-a; float n=length(d),h=dot(p-a,d)/(n*n); if(h<-.02||h>1.02) return 0.; float w=4.*h*(1.-h)*min(n/56.,1.),t=floor(uFt*24.),j=(atTiled(noi,float2(h*.30+hash(float2(t,k)),k*.37)).g-.5)*24.*w+(atTiled(noi,float2(h*1.1+hash(float2(t,k+2.)),.6)).b-.5)*9.*w-9.*w; float e=dot(p-a,float2(-d.y,d.x)/n)-j; return exp(-e*e/2.6)+.16*exp(-abs(e)/5.)+.035*exp(-abs(e)/18.); }
float3 fire(float2 p){ if(uFk<.5) return flame(p); if(uFk<1.5) return jet(p); float f=.8+.4*hash(float2(floor(uFt*30.),3.)); float2 a=uAr.xy,b=uAr.zw,o=float2(0.,min(length(b-a)*.125,7.)); return (mix(uF0,uF1,.35)*2.4*(bolt(p,a-o*.5,b+o*.5,1.)+bolt(p,a+o*.5,b-o*.5,5.)))*f*uFI; }
float lu(float4 v){ return dot(v.rgb/(1.+v.rgb),float3(.3,.59,.11))+v.a*.35; }
// 打火机的边是直的，锯齿看得见：顺着边的方向抹一下（FXAA 那个公开的做法）
float4 fine(){ float4 m=atEdged(litr,uv); float A=lu(atEdged(litr,uv-uTx)),B=lu(atEdged(litr,uv+uTx*float2(1.,-1.))),C=lu(atEdged(litr,uv+uTx*float2(-1.,1.))),D=lu(atEdged(litr,uv+uTx)),M=lu(m),lo=min(M,min(min(A,B),min(C,D))),hi=max(M,max(max(A,B),max(C,D)));
  if(hi-lo<.015) return m; float2 g=float2(C+D-A-B,A+C-B-D); g=clamp(g/(min(abs(g.x),abs(g.y))+max((A+B+C+D)*.03,.008)),float2(-8.),float2(8.))*uTx;
  float4 s=.5*(atEdged(litr,uv-g/6.)+atEdged(litr,uv+g/6.)),t=s*.5+.25*(atEdged(litr,uv-g*.5)+atEdged(litr,uv+g*.5)); float q=lu(t); return q<lo||q>hi?s:t; }
float4 shade(float2 p){ float3 c=atEdged(bg,uv).rgb;
  // 窗玻璃：火和烟头各映一个小小的影子，两层玻璃所以是重影
  if(uRf>.01){ float2 fq=float2(uFs.x*.34-74.,344.+(uFs.y-uFs.z*.45-422.)*.34),gd=p-fq;
    c+=uRf*uFc*uFI*(.34*g2(gd/float2(6.,20.))+.15*g2((gd-float2(7.,-4.))/float2(7.,21.))+.030*g2(gd/float2(44.,64.)));
    gd=p-float2(uE.x*.34-74.,344.+(uE.y-422.)*.34); c+=uRf*float3(1.,.24,.045)*uE.z*(.34*g2(gd/6.)+.15*g2((gd-float2(7.,-4.))/7.)+.022*g2(gd/36.)); }
  c+=uGl*(exp(-sq((p.y-(150.+p.x*.10))/5.))*sstep(-190.,-60.,p.x)*.6+exp(-sq((p.y-(196.+p.x*.17))/9.))*sstep(150.,-40.,p.x)*.4);   // 车厢顶上的灯映在玻璃上
  float4 s=atEdged(smk,uv); float f=sstep(520.,850.,p.y); float3 sc=s.rgb/max(s.a,1e-4); float a1=1.-pow(1.-s.a,1.-f),a2=1.-pow(1.-s.a,f);
  c=mix(c,sc,a1);
  float w=atEdged(wsp,uv).r; float2 e=p-uE.xy; float r2=dot(e,e); float3 tint=uSm; if(uRb>.01) tint=mix(tint,1.35*(.58+.42*cos(TAU*(p.y*.0024+p.x*.0007-uT*.07)+float3(0.,2.1,4.2))),uRb);
  float3 wl=(uSky*float3(2.7,2.64,2.43)+atEdged(bgs,uv).rgb*.8)*tint+float3(1.,.34,.09)*uE.z*1.3/(1.+r2/2600.)+uFc*uFI*.9/(1.+dot(p-uFs.xy,p-uFs.xy)/14000.);
  w=1.-exp(-w*1.15); c=c*(1.-w*.55)+wl*w;
  if(uLt>.5){ float4 l=fine(); c=c*(1.-l.a)+l.rgb; }
  float3 fl=uFI>.003?fire(p):float3(0.); c+=fl;
  float4 b=atEdged(obj,uv); c=c*(1.-b.a)+b.rgb;
  float near=exp(-dot(p-uTipS.xy,p-uTipS.xy)/900.); c+=fl*b.a*.42*near;
  return float4(mix(c,sc,a2),1.); }
};
#undef uE
#undef uTipS
#undef uFc
#undef uSm
#undef uSky
#undef uGl
#undef uT
#undef uLt
#undef uRf
#undef uRb
#undef uTx
#undef uFs
#undef uBend
#undef uFI
#undef uFk
#undef uFt
#undef uF0
#undef uF1
#undef uF2
#undef uAr
#undef uW
fragment float4 mixPixel(ScreenOut in [[stage_in]], constant U_mix &u [[buffer(0)]], texture2d<float> noi [[texture(0)]], texture2d<float> bg [[texture(1)]], texture2d<float> bgs [[texture(2)]], texture2d<float> smk [[texture(3)]], texture2d<float> wsp [[texture(4)]], texture2d<float> litr [[texture(5)]], texture2d<float> obj [[texture(6)]]) {
    P_mix s = { &u, noi, bg, bgs, smk, wsp, litr, obj, in.uv, in.at.xy };
    return s.shade(float2((in.uv.x - .5) * u.uW, in.uv.y * H));
}

// ---- spark
struct U_spark { float uW; };
struct V_spark { float4 at [[position]]; float2 q; float4 c; };
#define uW (U_->uW)
struct A_spark {
    constant U_spark *U_;
    float4 l;
    float4 e;
    float4 m;
    float2 q;
    float4 c;
float2 U(float2 p){ return float2(p.x/uW+.5,p.y/H); }
float2 UC(float2 p){ return float2(p.x/620.+.5,p.y/H); }
float2 place(float2 a){ q=a; c=float4(e.rgb,m.x); float2 v=l.zw; float n=length(v)+1e-4; v/=n; return l.xy+v*a.x*(n+e.w)+float2(-v.y,v.x)*a.y*e.w; }
};
struct P_spark {
    constant U_spark *U_;
    float2 FC;
    float2 q;
    float4 c;
float2 U(float2 p){ return float2(p.x/uW+.5,p.y/H); }
float2 UC(float2 p){ return float2(p.x/620.+.5,p.y/H); }
float4 shade(){ float k=sstep(1.,.1,length(q)); return float4(c.rgb*k,c.a*k); }
};
#undef uW
vertex V_spark sparkVertex(uint id [[vertex_id]], uint n [[instance_id]], constant U_spark &u [[buffer(0)]], const device float4 *quads [[buffer(1)]]) {
    A_spark s = { &u, quads[n * 3], quads[n * 3 + 1], quads[n * 3 + 2] };
    float2 p = s.place(float2(id & 1 ? 1. : -1., id & 2 ? 1. : -1.));
    return { float4(p.x / u.uW * 2., 1. - p.y / H * 2., 0., 1.), s.q, s.c };
}
fragment float4 sparkPixel(V_spark in [[stage_in]], constant U_spark &u [[buffer(0)]]) {
    P_spark s = { &u, in.at.xy, in.q, in.c };
    return s.shade();
}

// ---- still
struct U_still { float uExp; float uW; };
// 单独摆出来看的一张（选款的小样）：透明底，曝光和颜色跟收尾那一遍一样
#define uExp (U_->uExp)
#define uW (U_->uW)
struct P_still {
    constant U_still *U_;
    texture2d<float> src;
    float2 uv;
    float2 FC;
float2 U(float2 p){ return float2(p.x/uW+.5,p.y/H); }
float2 UC(float2 p){ return float2(p.x/620.+.5,p.y/H); }
float4 shade(float2 p){ float4 s=atEdged(src,uv); if(s.a<.002) return float4(0.); float3 c=s.rgb/s.a*uExp; c=(c*(2.51*c+.03))/(c*(2.43*c+.59)+.14); c=pow(clamp(c,float3(0.),float3(1.)),float3(1./2.2));
  float l=dot(c,float3(.3,.6,.1)); c=mix(c,c*float3(.96,1.,1.06),sstep(.45,.0,l)*.7); return float4(c*s.a,s.a); }
};
#undef uExp
#undef uW
fragment float4 stillPixel(ScreenOut in [[stage_in]], constant U_still &u [[buffer(0)]], texture2d<float> src [[texture(0)]]) {
    P_still s = { &u, src, in.uv, in.at.xy };
    return s.shade(float2((in.uv.x - .5) * u.uW, in.uv.y * H));
}

// ---- down
struct U_down { float2 uTx; float uW; };
#define uTx (U_->uTx)
#define uW (U_->uW)
struct P_down {
    constant U_down *U_;
    texture2d<float> src;
    float2 uv;
    float2 FC;
float2 U(float2 p){ return float2(p.x/uW+.5,p.y/H); }
float2 UC(float2 p){ return float2(p.x/620.+.5,p.y/H); }
float4 shade(float2 p){ float3 s=float3(0.); for(int j=-1;j<=1;j++) for(int i=-1;i<=1;i++){ float w=(i==0?2.:1.)*(j==0?2.:1.); s+=min(atEdged(src,uv+float2(float(i),float(j))*uTx).rgb,float3(14.))*w; } return float4(s/16.,1.); }
};
#undef uTx
#undef uW
fragment float4 downPixel(ScreenOut in [[stage_in]], constant U_down &u [[buffer(0)]], texture2d<float> src [[texture(0)]]) {
    P_down s = { &u, src, in.uv, in.at.xy };
    return s.shade(float2((in.uv.x - .5) * u.uW, in.uv.y * H));
}

// ---- up
struct U_up { float2 uTx; float uW; };
#define uTx (U_->uTx)
#define uW (U_->uW)
struct P_up {
    constant U_up *U_;
    texture2d<float> src;
    float2 uv;
    float2 FC;
float2 U(float2 p){ return float2(p.x/uW+.5,p.y/H); }
float2 UC(float2 p){ return float2(p.x/620.+.5,p.y/H); }
float4 shade(float2 p){ float3 s=float3(0.); for(int j=-1;j<=1;j++) for(int i=-1;i<=1;i++){ float w=(i==0?2.:1.)*(j==0?2.:1.); s+=atEdged(src,uv+float2(float(i),float(j))*uTx).rgb*w; } return float4(s/16.,1.); }
};
#undef uTx
#undef uW
fragment float4 upPixel(ScreenOut in [[stage_in]], constant U_up &u [[buffer(0)]], texture2d<float> src [[texture(0)]]) {
    P_up s = { &u, src, in.uv, in.at.xy };
    return s.shade(float2((in.uv.x - .5) * u.uW, in.uv.y * H));
}

// ---- out
struct U_out { float uExp; float uT; float uVig; float uBlm; float3 uE2; float uW; };
// 收尾：曝光、胶片的曲线、暗角、颗粒
#define uExp (U_->uExp)
#define uT (U_->uT)
#define uVig (U_->uVig)
#define uBlm (U_->uBlm)
#define uE2 (U_->uE2)
#define uW (U_->uW)
struct P_out {
    constant U_out *U_;
    texture2d<float> src;
    texture2d<float> blm;
    texture2d<float> noi;
    float2 uv;
    float2 FC;
float2 U(float2 p){ return float2(p.x/uW+.5,p.y/H); }
float2 UC(float2 p){ return float2(p.x/620.+.5,p.y/H); }
float4 shade(float2 p){ float3 c=atEdged(src,uv).rgb+atEdged(blm,uv).rgb*uBlm; float2 q=uv-.5; c*=uExp*mix(1.,sstep(1.02,.22,length(q*float2(.86,1.))),uVig);
  if(uE2.z>0.){ float r=length(p-uE2.xy); c*=1.-uE2.z*sstep(30.,150.,r); }   // 隧道里灯全灭了：只剩火头照着的那一圈
  c=(c*(2.51*c+.03))/(c*(2.43*c+.59)+.14); c=pow(clamp(c,float3(0.),float3(1.)),float3(1./2.2));
  float l=dot(c,float3(.3,.6,.1)); c=mix(c,c*float3(.96,1.,1.06),sstep(.45,.0,l)*.7);
  float n=atTiled(noi,FC/256.+float2(fract(uT*7.13),fract(uT*3.77))).a-.5; c+=n*mix(.030,.014,l); return float4(c,1.); }
};
#undef uExp
#undef uT
#undef uVig
#undef uBlm
#undef uE2
#undef uW
fragment float4 outPixel(ScreenOut in [[stage_in]], constant U_out &u [[buffer(0)]], texture2d<float> src [[texture(0)]], texture2d<float> blm [[texture(1)]], texture2d<float> noi [[texture(2)]]) {
    P_out s = { &u, src, blm, noi, in.uv, in.at.xy };
    return s.shade(float2((in.uv.x - .5) * u.uW, in.uv.y * H));
}
