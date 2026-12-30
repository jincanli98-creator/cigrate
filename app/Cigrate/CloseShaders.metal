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
struct U_bgSea { float uC; float uT; float uG; float uWash; float uCloud; float2 uS; float3 uMo; float3 uLh; float uW; };
// 海边：没有城的地方，银河从海面上斜着升起来，一弯细月，黑黑的岬角上一座灯塔；浪一排一排推过来，碎开的时候整道亮起蓝光（荧光海，
// 海水里的小东西一搅就亮）。2026-12-30 第二回重画：头一回是灰蓝的一片，浪是几道平平的白线，用户说「还想让它更好看」。
// 眼睛离水两米八。浪十一秒一排，同时看得见三排，从远到近：鼓起来、从一头往另一头碎开、推到跟前，冲上沙滩，留下一地亮晶晶的点。
// uWash 冲上沙滩的水到哪了（0 退到底，1 冲到最高，跟着同样的十一秒走）；uMo 月亮；uLh 灯塔的灯：在哪、转到哪了（弧度，0 是正对着这边）
#define uC (U_->uC)
#define uT (U_->uT)
#define uG (U_->uG)
#define uWash (U_->uWash)
#define uCloud (U_->uCloud)
#define uS (U_->uS)
#define uMo (U_->uMo)
#define uLh (U_->uLh)
#define uW (U_->uW)
struct P_bgSea {
    constant U_bgSea *U_;
    texture2d<float> noi;
    float2 uv;
    float2 FC;
float2 U(float2 p){ return float2(p.x/uW+.5,p.y/H); }
float2 UC(float2 p){ return float2(p.x/620.+.5,p.y/H); }
// 荧光：e 是搅得多厉害。弱的是深蓝，强的发青，最强的那一点发白
float3 lume(float e){ return float3(.000,.028,.100)*e+float3(.012,.215,.430)*e*e+float3(.13,.40,.36)*e*e*e*e; }
// 天边往上的那一片光（up 是比天边高多少）：海里映的也是它
float3 dome(float x,float up){ return float3(.0014,.0024,.0078)+float3(.0036,.0125,.0215)*exp(-up/125.)+float3(.010,.029,.039)*exp(-up/24.)+float3(.060,.027,.010)*exp(-up/15.-sq((x+150.)/75.)); }
// 离银河当中那条线多远；a 是顺着它走了多远（天边是 0）
float along(float2 s,thread float &a){ float2 d=s-float2(64.,430.); a=dot(d,float2(-.390,-.921)); return d.x*.921-d.y*.390; }
float3 galaxy(float2 s,thread float &dens){ float a,b=along(s,a); b+=(atTiled(noi,float2(a*.0006+.13,.41)).r-.5)*80.; float w=mix(58.,36.,sstep(0.,430.,a)),band=exp(-sq(b/w));
  float n=atTiled(noi,float2(a*.0015+.2,b*.0030+.6)).r,m=atTiled(noi,float2(a*.0020,b*.0044)).g,f=atTiled(noi,float2(a*.0027+.3,b*.0060+.1)).b,k=n*.50+m*.32+f*.18;
  float rift=sstep(.47,.60,atTiled(noi,float2(a*.0012+.55,b*.0044+.27)).r*.62+m*.24+f*.14+.09*exp(-sq((b+3.)/12.)))*exp(-sq(b/(w*.85)))*sstep(50.,210.,a); dens=band*(1.-.8*rift)*(.3+1.4*k);
  return (float3(.026,.034,.058)*band+float3(.080,.050,.040)*exp(-sq(b/(w*.60))-a/200.))*(.18+2.6*sq(k))*(1.-.86*rift); }
// 星星：三层，密的暗、疏的亮；银河里多一些。soft 是虚了多少
float3 stars(float2 s,float dens,float soft){ float3 c=float3(0.); for(float i=0.;i<3.;i++){ float z=i<.5?4.4:i<1.5?12.:44.,many=i<.5?.10+.85*dens:i<1.5?.26+.30*dens:.40; float2 q=s/z,id=floor(q)+i*37.; float h=hash(id); if(h>many) continue;
    float2 o=float2(hash(id+5.1),hash(id+9.7)); float e=hash(id+3.3),r=z*length(q+i*37.-id-.5-(o-.5)*.7),R=(i<.5?.50:i<1.5?.62:.80)+soft*.5,g=i<.5?.03+.22*e*e*e:i<1.5?.08+.75*sq(sq(e)):.5+2.6*e*e*e;
    g*=1.-.45*step(.5,i)*(.5+.5*sin(uT*(1.3+3.*o.x)+o.y*40.)); c+=mix(float3(1.,.80,.60),float3(.70,.84,1.),sstep(.1,.7,o.y))*g*sq((R-soft*.5)/R)*exp(-sq(r/R)); } return c; }
float4 shade(float2 p){ p-=uS; float y=p.y-430.,ph=fract(uT/11.),n0=floor(uT/11.),dim=1./(1.+uC*.10); float3 c=float3(0.);
  if(y<1.){ float up=max(-y,0.),dens; float3 g=galaxy(p,dens); float low=sstep(2.,95.,up),veil=sstep(.52,.74,atTiled(noi,float2(p.x*.0011+uT*.0003,p.y*.0075+.2)).r*.7+atTiled(noi,float2(p.x*.0024,p.y*.013)).g*.3)*sstep(0.,26.,up)*sstep(150.,40.,up);
    c=dome(p.x,up)+(g*low+stars(p,dens,uC)*sstep(3.,60.,up))*(1.-.8*uCloud)*(1.-.7*veil)-dome(p.x,up)*veil*.35;
    // 一弯细月，暗的那半边也隐隐看得见
    float2 m=p-uMo.xy; float r=length(m),R=uMo.z,e=.7+uC*.35,lit=sstep(R+e,R-e,r)*mix(sstep(R*.96-e,R*.96+e,length(m-float2(.42,-.34)*R)),.45,sstep(1.5,9.,uC)); c+=float3(1.,.80,.55)*(3.2*lit*dim+.010*sstep(R+e,R-e,r)+.050*exp(-r/13.)+.0085*exp(-r/75.));
    // 灯塔的光从一边扫到另一边
    float sn=sin(uLh.z),dx=(p.x-uLh.x)*sign(sn),dy=p.y-uLh.y; if(dx>0.) c+=float3(1.,.90,.70)*.030*sstep(0.,3.,dx)*exp(-dx/(20.+190.*abs(sn))-sq(dy/(1.2+uC*.3+dx*.040)))*(.3+.7*abs(sn));
    // 岬角和灯塔，黑的
    float top=(34.*sstep(-66.,-128.,p.x)+16.*sstep(-150.,-200.,p.x))*(.86+.30*atTiled(noi,float2(p.x*.0042,.7)).g)+2.5*(atTiled(noi,float2(p.x*.017,.3)).b-.5)*sstep(-66.,-90.,p.x),s=.8+uC,land=sstep(-s,s,y+top)*sstep(-62.+s,-68.-s,p.x);
    land=max(land,sstep(1.7+s*.5,1.7-s*.5,abs(p.x-uLh.x))*sstep(uLh.y-s*.5,uLh.y+s*.5,p.y)*step(p.y,uLh.y+40.)); c=mix(c,float3(.0012,.0020,.0036)+float3(.0035,.0060,.0078)*exp(-up/7.),land); }
  if(y>-1.){ float yy=max(y,.5),z=2520./yy; float2 w=float2(p.x*z/900.,z);
    // 水面：小波纹把天映得一道一道的；斜着看才映得出来，跟前的看得见水里
    float2 s1=atTiled(noi,w*float2(.030,.075)+float2(uT*.006,uT*.012)).rg-.5,s2=atTiled(noi,w*float2(.110,.260)+float2(-uT*.013,uT*.018)).gb-.5,sl=s1*.075+s2*.055; float cv=yy/sqrt(yy*yy+81e4),fr=.02+.98*pow(1.-clamp(cv+sl.y*.8,0.,1.),5.),upr=abs(yy+sl.y*1500.),a,b=along(float2(p.x+sl.x*500.,430.-upr),a);
    float3 sky=dome(p.x,upr)+float3(.015,.017,.027)*exp(-sq(b/58.))*sstep(0.,60.,upr),wat=float3(.0006,.0026,.0050)+sky*fr*1.15;
    // 月亮在水里的一溜碎金
    float mk=sstep(.52,.72,atTiled(noi,w*float2(.13,.62)+float2(uT*.010,uT*.030)).g*.6+atTiled(noi,w*float2(.30,1.1)-float2(uT*.02,0.)).b*.4); wat+=float3(1.,.74,.45)*exp(-sq((p.x-uMo.x+sl.x*300.)/(9.+yy*.15)))*(.040*exp(-yy/22.)+.62*mk*sstep(4.,34.,yy)*exp(-yy/170.))*dim;
    float far=sstep(.57,.72,atTiled(noi,float2(w.x*.026+uT*.0010,w.y*.0085+uT*.0030)).g*.7+atTiled(noi,float2(w.x*.011-uT*.0016,w.y*.0036)).b*.3)*sstep(8.,20.,yy)*sstep(56.,34.,yy); wat+=lume(far*.55)*dim;
    c=mix(c,wat,sstep(-1.,1.,y));
    // 冲上沙滩的水边，每回形状不一样
    float ze=mix(10.7,7.7,uWash)+1.0*(atTiled(noi,float2(w.x*.050+.4,n0*.17)).r-.5)+.62*(atTiled(noi,float2(w.x*.042+n0*.31,.6)).g-.5);
    // 三排浪，从远到近
    for(float j=0.;j<3.;j++){ float t=ph+j,sd=fract((n0-j)*.381),zc=exp(4.70-t*(.53+.085*t)),k=900./zc,X=p.x/k; float4 q=atTiled(noi,float2(X*.016+sd,sd*.7+.1)); float zw=zc*(1.+.10*(q.r-.5)); k=900./zw; X=p.x/k;
      float yb=2.8*k,rise=sstep(-.2,1.6,t)*sstep(3.02,1.9,t)*.95+.22*sstep(3.08,2.7,t)*sstep(1.6,2.,t),hp=rise*(.70+.45*q.r+.20*q.g)*1.25*k; if(y<yb-hp*1.6-60.||y>yb+120.) continue;
      // 从哪儿先碎：一头先碎，一路碎过去
      float on=t-1.52-.75*(atTiled(noi,float2(X*.0085+sd*1.7,.83)).r-.30),br=sstep(0.,.12,on),age=max(on,0.),live=br*exp(-age*.78)*sstep(3.05,2.75,t),e=.6+uC*.7;
      float4 a1=atTiled(noi,float2(X*.13+sd,uT*.030+sd)),a2=atTiled(noi,float2(X*.050-uT*.006,.5+sd)); float yc=yb-hp*(1.+br*((a1.r-.5)*.40+(a2.g-.5)*.34)),se=e+br*hp*.075;
      // 身后拖着的一片
      float dz=z-zw; if(dz>0.&&y<yb) { float tx=atTiled(noi,float2(w.x*.060+sd,w.y*.10)).g*.6+atTiled(noi,float2(w.x*.12,w.y*.17+sd)).b*.4; c+=lume(live*.95*sstep(.40,.64,tx)*exp(-dz/(1.4+age*7.)))*dim; }
      // 迎面的那一堵：没碎的时候是黑的，顶上勾着一道天光；碎了从顶上往下翻，一团团滚着，脚下最乱
      float v=(yb-y)/max(hp,.01),vv=clamp(v,0.,1.),face=sstep(-se,se,y-yc)*sstep(e,-e,y-yb)*sstep(.6,2.5,hp); float3 f=float3(.0004,.0026,.0056)*(.6+.8*vv)*(.7+.6*a1.g)+dome(p.x,220.)*.35+dome(p.x,12.)*.50*exp(-sq((y-yc)/(1.0+uC)))*(1.-br);
      float2 m=float2(X,(yb-y)/k); float4 g1=atTiled(noi,m*float2(.150,.260)+float2(sd,uT*.050)),g2=atTiled(noi,m*float2(.33,.30)+float2(sd-uT*.012,-uT*.028)); float lump=sstep(.30,.74,g1.r*.36+g1.g*.42+g2.g*.22),down=sstep(-.22,.24,v-1.02+age*2.8+(a2.r-.5)*.9);
      float lip=exp(-sq((y-yc-hp*.05)/(hp*.11+e)))*(.35+1.1*a2.g)*(1.-.45*sstep(.2,.9,age)),foot=exp(-sq((v-.02)/.20))*sstep(.12,.50,age)*(.25+1.1*a1.g),pre=sstep(-.42,0.,on)*(1.-br)*.32*vv*vv*vv,fine=atTiled(noi,m*float2(.80,1.05)+float2(sd,-uT*.045)).b;
      f+=lume(pre+live*(down*(.10+1.05*lump*lump*(.45+1.1*fine))+.75*lip*(.7+.6*fine)+.62*foot*(.5+fine)))*dim; c+=lume(live*.55)*exp(-max(yc-y,0.)/(1.5+hp*.11))*step(y,yb)*(.25+.5*a2.g)*dim;
      // 水面上映着它的光：往这边拖下来一道道，再往四周散一点
      float un=max(y-yb,0.); c+=(lume(live*.42)*exp(-un/(2.+hp*.10))*(.3+a1.g)*dim+lume(live*.66)*exp(-un/(hp*.9+6.))*(.25+1.5*sstep(.40,.62,s2.y+.5+.3*s1.y))*(.25+fr))*sstep(-e,e,y-yb);
      c=mix(c,f,face); c+=float3(.000,.0065,.0170)*live*exp(-abs(y-yb+hp*.5)/(26.+hp)); }
    // 沙滩：湿的映着天，干的发暗；水边一道蓝的花边，退下去以后留一地亮点
    float d=z-ze,sh=sstep(-.03,.03,d),wet=sstep(7.0,8.2,z),grain=.75+.5*atTiled(noi,p*.023).b,rip=atTiled(noi,w*float2(.10,.62)+float2(.1,.3)).g*.6+atTiled(noi,w*float2(.23,1.45)).b*.4; float3 sand=float3(.0062,.0060,.0066)*grain*(.45+1.1*rip)*mix(1.,.5,wet)+(dome(p.x,yy)*.80+float3(.022,.022,.033)*exp(-sq(b/70.)))*wet*(.14+fr)*(.55+.9*rip);
    if(z<14.){ float net=atTiled(noi,w*float2(.115,.20)+float2(uT*.002,uT*.006)).g*.62+atTiled(noi,w*float2(.085,.150)+float2(-uT*.003,.3)).b*.38,wide=1.+uC*.25,lace=sstep(.050*wide,.0,abs(net-.5))*(.35+.9*sstep(.35,.65,atTiled(noi,w*float2(.05,.09)+.7).r)),go=ph<.42?1.:exp(-(ph-.42)*4.),bit=sstep(.30,.65,atTiled(noi,w*float2(.30,.1)+.3).g);
      float edge=exp(-sq(d/(.060+.02*uC)))*(.72+.50*bit)+.55*exp(-max(d,0.)/.38)*sh*(.3+.9*bit)*sstep(.36,.62,net+.10);
      c=mix(sand,mix(sand,c,sstep(0.,2.2,d)),sh); c+=lume(go*(edge*1.05+sh*lace*.80*exp(-max(d,0.)/1.7)))*dim+(lume(go*.46)*exp(-max(-d,0.)/.32)*wet+float3(.000,.0085,.0200)*go*exp(-max(-d,0.)/1.5)*(.15+1.7*sstep(.38,.66,rip)))*(1.-sh);
      float2 cell=w*float2(6.5,5.2),id=floor(cell); float h=hash(id),r=length(cell-id-.5-(float2(hash(id+3.),hash(id+7.))-.5)*.6)*900./(z*6.5),tw=sstep(.55,1.,sin(uT*(.8+1.7*h)+h*50.));
      c+=lume(.55+.65*hash(id+11.))*step(.70,h)*tw*exp(-sq(r/(.75+.7*hash(id+17.)+min(uC*.4,3.))))/(1.+uC*.35)*sstep(6.5,7.8,z)*sstep(13.,10.,z)*dim*(.45+.55*go); }
  }
  return float4(max(c,float3(0.))*uG,1.); }
};
#undef uC
#undef uT
#undef uG
#undef uWash
#undef uCloud
#undef uS
#undef uMo
#undef uLh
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

// ---- stuff
struct U_stuff { float uKd; float uWay; float uTop; float2 uSz; float3 uC0; float3 uC1; float3 uC2; float uW; };
// 打火机的料子，换款的时候算一遍存着。uWay 0：颜色和高低（厘米）；1：金属几成、糙几成。uKd 哪一种，uSz 绕一圈多长、多高，uC0、uC1、uC2 它的三样颜色，uTop 盖子多高。
// skin、mat 是外皮上画的（颜色、花纹、字、照片）：光面的整张都是它，别的料子只在印了东西的地方盖上去
#define uKd (U_->uKd)
#define uWay (U_->uWay)
#define uTop (U_->uTop)
#define uSz (U_->uSz)
#define uC0 (U_->uC0)
#define uC1 (U_->uC1)
#define uC2 (U_->uC2)
#define uW (U_->uW)
struct P_stuff {
    constant U_stuff *U_;
    texture2d<float> noi;
    texture2d<float> skin;
    texture2d<float> mat;
    float2 uv;
    float2 FC;
float2 U(float2 p){ return float2(p.x/uW+.5,p.y/H); }
float2 UC(float2 p){ return float2(p.x/620.+.5,p.y/H); }
float3 gC; float gH,gK,gR;
float wr(float x,float n){ return x-n*floor(x/n); }
float2 two(float2 p){ return float2(hash(p+3.1),hash(p.yx+float2(41.7,9.2))); }
// 横着每 n 格接上的噪声；几层叠起来的（k 层）
float vn(float2 p,float n){ float2 i=floor(p),f=p-i; f=f*f*f*(f*(f*6.-15.)+10.); float a=hash(float2(wr(i.x,n),i.y)),b=hash(float2(wr(i.x+1.,n),i.y)),c=hash(float2(wr(i.x,n),i.y+1.)),d=hash(float2(wr(i.x+1.,n),i.y+1.)); return mix(mix(a,b,f.x),mix(c,d,f.x),f.y); }
float fb(float2 p,float n,int k){ float s=0.,a=.5,m=0.; for(int i=0;i<k;i++){ s+=a*vn(p,n); m+=a; p=p*2.+float2(0.,7.3); n*=2.; a*=.5; } return s/m; }
// 一格一粒的碎块：x 离最近的那一粒多远，y 离块的边多远；id 是哪一粒，at 从那一粒指过来
float2 cell(float2 p,float n,float j,thread float2 &id,thread float2 &at){ float2 i=floor(p),f=p-i,w=float2(0.),o=float2(0.); float a=9.,b=9.; id=float2(0.);
  for(int y=-1;y<2;y++) for(int x=-1;x<2;x++){ float2 g=float2(float(x),float(y)),c=float2(wr(i.x+g.x,n),i.y+g.y),r=g+.5+(two(c)-.5)*j-f; float d=dot(r,r); if(d<a){ a=d; w=r; o=g; id=c; } }
  for(int y=-2;y<3;y++) for(int x=-2;x<3;x++){ float2 g=o+float2(float(x),float(y)),c=float2(wr(i.x+g.x,n),i.y+g.y),r=g+.5+(two(c)-.5)*j-f,e=r-w; if(dot(e,e)>1e-5) b=min(b,dot(.5*(w+r),normalize(e))); }
  at=-w; return float2(sqrt(a),b); }
// 一道道划痕
float hair(float2 q,float a,float k,float s){ float2 d=float2(cos(a),sin(a)); float u=dot(q,d),v=dot(q,float2(-d.y,d.x))*k+3.*vn(float2(u*.6,s),64.),i=floor(v),h=hash(float2(i,s)),c=(hash(float2(i,s+5.))-.5)*7.; return step(.84,h)*sstep(.5,.1,abs(v-i-.5))*sstep(1.6*h,.2,abs(u-c)); }
// 离正面那块板的边多远（盖子一块、机身一块），里头是负的
float panel(float2 q,float in1){ float h1=(uSz.y-uTop)*.5; return min(rbox(float2(q.x,q.y-uTop*.5),float2(1.9-in1,uTop*.5-in1*.8),.20),rbox(float2(q.x,q.y-uTop-h1),float2(1.9-in1,h1-in1*.8),.20)); }
void steel(float2 q,float2 t){ float s=fb(t*float2(5.,6.)+1.3,5.,5),k=fb(float2(t.x*46.,t.y*9.)+5.1,46.,4),w=fb(t*float2(3.,2.6)+9.,3.,6),g=vn(float2(t.x*520.,q.y*1.3),520.);
  float worn=sstep(.46,.60,w*.7+k*.3),scuff=sstep(.50,.66,s*.6+k*.4); gK=1.; gC=mix(uC0,uC1,.55*worn+.25*scuff)*(.86+.22*k+.10*g); gR=.17+.10*g+.17*worn+.20*scuff;
  gH=-.0007*(hair(q,.5,22.,1.)+hair(q,1.1,30.,2.)+hair(q,-.7,19.,3.)+hair(q,1.7,38.,4.))+.0004*g; }
void film(float2 q,float2 t){ float e=panel(q,.15),i=sstep(.03,-.05,e); gK=1.; gC=mix(uC1,uC0,i); gR=mix(.12,.30,i); gH=-.035*i+i*(.0010*vn(float2(t.x*760.,q.y*1.6),760.)); }
// 一片鳞：d 从根上量起，y 往尖那头，像屋顶一样两边斜下去。x：高出多少（负的是不在这一片里）；y：离边多近
float2 plate(float2 d,float L,float W,float up){ float v=d.y/L; if(v<0.||v>1.) return float2(-1.,0.); float w=W*min(.55+v*1.1,pow(1.-v,.82)*1.62),x=abs(d.x)/max(w,.001); if(x>1.) return float2(-1.,0.);
  return float2(.010+up*(.18+.82*v)*(1.-.66*x)-up*.10*sq(1.-v),min((1.-x)*w,(1.-v)*L*.6)); }
void dragon(float2 q,float2 t){ float X=abs(q.x),h=0.,edge=0.,g=0.,tone=.5; float2 at=float2(0.); float a=.70,b=.47; float2 i0=floor(float2(X/a,(q.y+.34*X)/b));
  for(int j=-4;j<2;j++) for(int i=-1;i<3;i++){ float r=i0.y+float(j),c=i0.x+float(i)+.5*wr(r,2.); if(c<.4) continue; float2 k=two(float2(c,r)*1.7+.3),o=float2(c*a+(k.x-.5)*.12,r*b+(k.y-.5)*.12); float2 d=float2(X,q.y+.34*o.x)-o; float th=.20+.22*o.x+(k.x-.5)*.30,cs=cos(th),sn=sin(th); d=float2(cs*d.x-sn*d.y,sn*d.x+cs*d.y);
    float z=.84+.34*k.y; float2 m=plate(d,1.06*z,.41*z,.150+.05*k.x); if(m.x>h){ h=m.x; edge=m.y; at=d; tone=k.x; g=d.x/z; } }
  for(int j=-2;j<1;j++){ float s=.86,r=floor(q.y/s)+float(j); float2 d=float2(q.x,q.y-r*s+.30),m=plate(d,1.36,.44,.215); if(m.x>h){ h=m.x; edge=m.y; at=d; tone=.62; g=d.x; } }
  float line=.5*vn(float2(g*34.+20.,at.y*2.2+tone*30.),4096.)+.5*vn(float2(g*90.+70.,at.y*3.+tone*60.),4096.),wear=sstep(.045,.0,edge),mid=exp(-abs(at.x)*38.);
  gH=h+.0075*(line-.5)+.004*(fb(t*float2(40.,48.),40.,3)-.5); gC=mix(uC0*(.45+.55*tone),uC1,clamp(wear*.55+mid*.75,0.,1.)*(.4+.6*line))*(.62+.62*line); gK=.35+.35*wear; gR=.46+.16*(1.-line)-.14*wear; }
// 一丛：中间高，往外岔开几瓣；v 是这一丛的号
float tuft(float2 p,float n,float j,thread float &v){ float2 id,at,c=cell(p,n,j,id,at); v=hash(id+7.7); float a=atan2(at.y,at.x)+v*6.28,m=5.+floor(v*5.); return max(1.-c.x*1.15,0.)*(.55+.45*(.5+.5*cos(a*m)))+.10*sstep(.0,.3,c.y); }
void moss(float2 q,float2 t){ float big=fb(t*float2(6.,7.3)+2.2,6.,4),k=fb(t*float2(13.,16.)+4.,13.,3),v1,v2,v3; float2 s=t+.006*float2(vn(t*float2(60.,72.),60.),vn(t*float2(60.,72.)+31.,60.));
  float a=tuft(s*float2(19.,23.),19.,.95,v1),b=tuft(s*float2(43.,52.)+.4,43.,.95,v2),c=tuft(s*float2(97.,118.)+.2,97.,.95,v3),kind=sstep(.47,.60,k*.6+big*.4);
  float hill=sstep(.28,.72,big); gH=.13*hill+mix(.018*a+.040*b+.024*c,.085*a+.030*b+.012*c,kind); float lit=clamp(mix(b*.55+c*.55,a*.75+b*.40,kind),0.,1.);
  float3 deep=uC1*.10,leaf=mix(uC1,uC0,kind*.75+.25*v2),tip=mix(uC0*1.2,uC2,kind*(.4+.6*v1)); gC=mix(deep,leaf,sstep(.08,.46,lit)); gC=mix(gC,tip,sstep(.46,.98,lit)*(.20+.70*hill)); gC*=.42+.50*hill; gC=mix(gC,float3(.10,.055,.025),sstep(.93,.98,v3)*.6); gK=0.; gR=.92; }
void resin(float2 q,float2 t){ float2 p=float2(t.x*3.,t.y*3.4),a=float2(vn(p+1.7,3.),vn(p+float2(8.3,2.9),3.)),b=float2(vn(p+2.9*a+float2(0.,4.),3.),vn(p+2.9*a+float2(5.1,9.),3.)),c=p+2.5*b; float f=vn(c+3.,3.),g=vn(c*2.+float2(1.,6.),6.),w=vn(p*2.+3.6*b+7.,6.);
  float u=t.y*.55+(f-.5)*1.25+(a.x-.5)*.55+.22,k=sstep(.40,.62,b.y+.25*(g-.5)); float3 col=mix(uC0*(.45+.9*w),uC2*(.60+.55*w),sstep(.40,.60,u)); col=mix(col,uC1*(.55+.65*g),k*sstep(.95,.60,abs(u-.5)*2.)); col=mix(col,uC0*uC0*.6,sstep(.62,.86,g)*sstep(.62,.40,u)*.7);
  float s=exp(-sq((f-.50)/(.012+.050*sq(a.y))))*.8+exp(-sq((w-.57)/(.010+.050*sq(a.x))))*.5; col=mix(col*(.45+.75*w),float3(.95,.93,.88),clamp(s*.62,0.,.80)*sstep(.30,.62,a.y)); gC=col*.80; gH=.150*f+.075*g+.055*w-.10; gK=0.; gR=.05; }
void lava(float2 q,float2 t){ float2 id,at,i2,a2,s=t+.020*float2(fb(t*float2(14.,17.),14.,3)-.5,fb(t*float2(14.,17.)+9.,14.,3)-.5); float2 c=cell(s*float2(6.,7.3),6.,.95,id,at),e=cell(s*float2(17.,20.6)+.3,17.,.9,i2,a2); float r=fb(t*float2(26.,32.),26.,5),k=hash(id+2.);
  float big=sstep(.02*k,.13+.14*k*k,c.y+.05*(r-.5)),fine=mix(1.,sstep(.0,.12,e.y),.55*step(.45,hash(id+9.))); gH=.085*pow(big,.6)*(.7+.5*k)+.030*(r-.5)*big+.016*fine*big-.018; gC=mix(uC0,uC1,sstep(.46,.74,r)*.8)*(.6+.8*r); gK=0.; gR=.80-.25*sstep(.55,.75,r); }
void hammer(float2 q,float2 t){ float2 p=t*float2(8.,9.8),i=floor(p),f=p-i; float o=0.; for(int y=-2;y<3;y++) for(int x=-2;x<3;x++){ float2 g=float2(float(x),float(y)),c=float2(wr(i.x+g.x,8.),i.y+g.y),k=two(c),r=g+.5+(k-.5)*.95-f; o+=exp(-22.*(dot(r,r)*(.75+.5*hash(c+5.))+.10*k.x)); }
  float k=fb(t*float2(9.,11.),9.,4); gH=-log(o)/22.*.115+.02; gK=1.; gC=mix(uC0,uC1,sstep(.44,.72,k)*.45+.30*sstep(.055,.085,gH)); gR=.12+.20*sstep(.40,.68,k); gH+=.0007*vn(t*float2(300.,366.),300.); }
void folded(float2 q,float2 t){ float2 p=float2(t.x*2.,t.y*4.4),a=float2(fb(p,2.,3),fb(p+float2(3.3,7.7),2.,3)); float f=fb(p+2.1*(a-.5),2.,3)*17.+q.y*.8,s=.5+.5*sin(f*TAU),n=vn(float2(t.x*180.,q.y*9.),180.); s=sstep(.12,.88,s+(n-.5)*.25); gK=1.; gC=mix(uC1,uC0,s); gR=mix(.40,.20,s); gH=.0055*s+.0008*n; }
void ice(float2 q,float2 t){ float2 id,at,i2,a2,c=cell(t*float2(6.,7.3),6.,.98,id,at),e=cell(t*float2(3.,3.66)+.37,3.,.98,i2,a2); float2 tl=two(id+4.)-.5,t2=two(i2+8.)-.5; float n=fb(t*float2(11.,13.4),11.,5),d=fb(t*float2(4.,5.)+3.,4.,4);
  gH=.07+dot(at,tl)*.20+dot(a2,t2)*.16+.002*n; float vein=exp(-sq(c.y/.010))*.40+exp(-sq(e.y/.011))*.65+.14*exp(-sq(e.y/.07)),tone=clamp(.42+.75*(tl.x-tl.y)+.55*(t2.x-t2.y)+.9*(d-.5),0.,1.); gC=mix(uC1*(.35+.65*n),uC0,tone*tone*(3.-2.*tone)); gC=mix(gC,uC2,clamp(vein*(.35+.65*n)+sstep(.62,.82,n)*.35*tone,0.,.9)); gK=0.; gR=.05+.22*clamp(vein,0.,1.); }
void mended(float2 q,float2 t){ float2 id,at,s=t+.035*float2(fb(t*float2(7.,8.5),7.,4)-.5,fb(t*float2(7.,8.5)+5.,7.,4)-.5); float2 c=cell(s*float2(4.,4.6)+float2(.2,.35),4.,.98,id,at); float n=fb(t*float2(12.,14.6),12.,4),w=(.014+.075*n*n)*sstep(.26,.44,vn(t*float2(7.,8.5)+3.,7.))+.001,e=c.y,v=sstep(w,w*.72,e),k=fb(t*float2(30.,36.),30.,4);
  gH=v*.040*sqrt(max(1.-sq(e/w),0.)); gK=v; gC=mix(uC0*(.75+.5*n),uC1*(.80+.40*k),v); gR=mix(.05,.20+.12*k,v); }
void dew(float2 q,float2 t){ float h=0.; float3 col=uC0*(.7+.6*fb(t*float2(4.,5.),4.,4)); for(int l=0;l<4;l++){ float n=l==0?5.:l==1?9.:l==2?19.:41.,z=n/uSz.x,k0=float(l); float2 p=t*float2(n,uSz.y*z)+float2(.0,3.7*k0),i=floor(p),f=p-i;
    for(int y=-1;y<2;y++) for(int x=-1;x<2;x++){ float2 g=float2(float(x),float(y)),c=float2(wr(i.x+g.x,n),i.y+g.y),at=f-g-.5-(two(c+k0*5.)-.5)*.70; float r=(.13+.31*sq(hash(c+k0*13.+2.)))*step(hash(c+k0*7.+.5),l<1?.80:l<2?.66:l<3?.52:.40); if(r<.05) continue; at.y*=.90+.20*hash(c+6.); float d=length(at)/r; if(d>1.) continue;
      float k=r/z*.62*sqrt(1.-d*d)*(1.-.12*at.y/r); if(k<h) continue; h=k; float2 e=at/r; float3 in1=mix(uC0*.35,uC1,sstep(-.5,.95,e.y))+uC2*exp(-dot(e-float2(.25,.42),e-float2(.25,.42))*9.)*1.2; col=mix(in1,uC0*.25,sstep(.80,1.,d)*.8); } }
  gH=h; gC=col; gK=0.; gR=.035; }
// 一层压一层的海浪纹：金的线鼓起来，中间是漆
void waves(float2 q,float2 t){ float n=4.,w=uSz.x/n,X=q.x/w,best=0.,tone=0.; float R=.5,row=.25; float2 p=float2(X,q.y/w); float r0=floor(p.y/row); float d=9.; for(int j=0;j<4;j++){ float r=r0+float(j)+1.; float x0=floor(p.x+.5*wr(r,2.)+.5)-.5*wr(r,2.); float l=length(p-float2(x0,r*row)); if(l<R){ d=l; tone=hash(float2(wr(x0,n),r)); best=1.; break; } }
  float k=d/R*5.,f=abs(k-floor(k)-.5)*2.,line=sstep(.62,.80,f),g=fb(t*float2(14.,17.),14.,4); line=best>.5?line:1.; gH=.034*line*(.8+.4*g)+.050*(1.-d/R)*best; gK=line; gC=mix(uC0*(.55+.9*tone)*(.8+.4*g),uC1*(.70+.55*g),line); gR=mix(.07,.24,line); }
float4 shade(float2 p){ float2 t=uv,q=float2(t.x*uSz.x-1.9,t.y*uSz.y); if(q.x>uSz.x*.5) q.x-=uSz.x; float4 m=atTiledLod(mat,t,0.); float3 ink=lin(atTiledLod(skin,t,0.).rgb); float up=atTiledLod(mat,t,1.6).b,kd=uKd;
  gC=ink; gH=0.; gK=m.r; gR=mix(.16,.62,m.g);
  if(kd<.5){ float n=vn(float2(t.x*700.,q.y*2.),700.),k=fb(t*float2(5.,6.),5.,4); gH=.0008*n*gK*(1.-m.b); gR+=.10*(k-.5)*gK; gH+=.010*up; }
  else { if(kd<1.5) steel(q,t); else if(kd<2.5) film(q,t); else if(kd<3.5) dragon(q,t); else if(kd<4.5) moss(q,t); else if(kd<5.5) resin(q,t); else if(kd<6.5) lava(q,t); else if(kd<7.5) hammer(q,t); else if(kd<8.5) folded(q,t); else if(kd<9.5) ice(q,t); else if(kd<10.5) mended(q,t); else if(kd<11.5) dew(q,t); else waves(q,t);
    gC=mix(gC,ink,m.b); gK=mix(gK,m.r,m.b); gR=mix(gR,mix(.16,.62,m.g),m.b); gH=mix(gH,gH*.35+.02,up); }
  return uWay<.5?float4(gC,gH):float4(clamp(gK,0.,1.),clamp(gR,.03,1.),0.,1.); }
};
#undef uKd
#undef uWay
#undef uTop
#undef uSz
#undef uC0
#undef uC1
#undef uC2
#undef uW
fragment float4 stuffPixel(ScreenOut in [[stage_in]], constant U_stuff &u [[buffer(0)]], texture2d<float> noi [[texture(0)]], texture2d<float> skin [[texture(1)]], texture2d<float> mat [[texture(2)]]) {
    P_stuff s = { &u, noi, skin, mat, in.uv, in.at.xy };
    return s.shade(float2((in.uv.x - .5) * u.uW, in.uv.y * H));
}

// ---- relief
struct U_relief { float uWay; float2 uSz; float2 uRes; float uW; };
// 把高低摊成斜的（往右、往下各斜多少），把凹的地方压暗。uWay 0：颜色和高低；1：两个斜率、金属、糙
#define uWay (U_->uWay)
#define uSz (U_->uSz)
#define uRes (U_->uRes)
#define uW (U_->uW)
struct P_relief {
    constant U_relief *U_;
    texture2d<float> src;
    texture2d<float> two;
    float2 uv;
    float2 FC;
float2 U(float2 p){ return float2(p.x/uW+.5,p.y/H); }
float2 UC(float2 p){ return float2(p.x/620.+.5,p.y/H); }
float up(float2 t){ return atEdged(src,float2(fract(t.x),clamp(t.y,.0005,.9995))).a; }
float4 shade(float2 p){ float2 e=1./uRes,c=uSz*e; if(uWay>.5){ float a=up(uv+float2(e.x,0.))-up(uv-float2(e.x,0.)),b=up(uv+float2(0.,e.y))-up(uv-float2(0.,e.y)); float4 m=atEdged(two,uv); return float4(-a/(2.*c.x),-b/(2.*c.y),m.r,m.g); }
  float4 s=atEdged(src,uv); float o=0.; for(float i=0.;i<40.;i++){ float a=i*2.399963,r=.30*sqrt((i+.5)/40.); float2 d=r*float2(cos(a),sin(a)); o+=clamp((up(uv+d/uSz)-s.a)/(r+.015),0.,1.6); } o=1./(1.+1.9*sq(o/40.*2.2)+.9*o/40.); return float4(s.rgb*mix(.25,1.,o),s.a); }
};
#undef uWay
#undef uSz
#undef uRes
#undef uW
fragment float4 reliefPixel(ScreenOut in [[stage_in]], constant U_relief &u [[buffer(0)]], texture2d<float> src [[texture(0)]], texture2d<float> two [[texture(1)]]) {
    P_relief s = { &u, src, two, in.uv, in.at.xy };
    return s.shade(float2((in.uv.x - .5) * u.uW, in.uv.y * H));
}

// ---- flip
struct U_flip { float3 uO; float3 uFl; float3 uFc; float3 uEnv; float3 uFill; float4 uSk; float4 uBx; float4 uFin; float3x3 uM; float uLid; float uFI; float uT; float uWheel; float uSc; float uPx; float uRel; float uGr; float uW; };
// 翻盖打火机。skin：颜色和高低；mat：两个斜率、金属、糙（stuff、relief 算好的）。uSk：外皮对着机身哪一块（左、上、宽、高）；uRel：起伏最高多少，uGr：外皮一厘米几个点，光一步一步走上去，边上真的有凹凸；
// uFin：x 幻彩，y 上面罩一层清漆，z 缝里透着火光，w 毛茸茸的。uFill：屋里的光（两块亮板照着它），uEnv：窗外的灯
#define uO (U_->uO)
#define uFl (U_->uFl)
#define uFc (U_->uFc)
#define uEnv (U_->uEnv)
#define uFill (U_->uFill)
#define uSk (U_->uSk)
#define uBx (U_->uBx)
#define uFin (U_->uFin)
#define uM (U_->uM)
#define uLid (U_->uLid)
#define uFI (U_->uFI)
#define uT (U_->uT)
#define uWheel (U_->uWheel)
#define uSc (U_->uSc)
#define uPx (U_->uPx)
#define uRel (U_->uRel)
#define uGr (U_->uGr)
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
float LD,bare; float3 mA,mE; float mR,mK,mH;
float box(float3 p,float3 b,float r){ float3 q=abs(p)-b+r; return length(max(q,float3(0.)))+min(max(q.x,max(q.y,q.z)),0.)-r; }
float2 mn(float2 a,float2 b){ return a.x<b.x?a:b; }
float cut(float a,float b){ float k=.035,h=max(k-abs(a-b),0.)/k; return max(a,b)+h*h*k*.25; }
float tube(float2 p,float h,float r,float b){ float2 q=float2(length(p),abs(h))-float2(r,b); return min(max(q.x,q.y),0.)+length(max(q,float2(0.))); }
float3 turn(float3 p,float a){ float c=cos(a),s=sin(a); return float3(c*p.x+s*p.y,-s*p.x+c*p.y,p.z); }
float3 lidside(float3 p){ return turn(p-float3(-1.9,0.,0.),uLid)+float3(-1.9,0.,0.); }
float crown(float x){ return .13*sq(x/1.9); }
// 合上的时候整个的外形：四角是圆的，顶上微微拱起，前后微微鼓着
float shell(float3 p){ float m=uSk.y-uSk.w*.5; p.y+=crown(p.x)*sstep(-.4,uSk.y,p.y); float2 w=float2(rbox(float2(p.x,p.y-m),float2(1.9,uSk.w*.5),.36),abs(p.z)-.66+.045*sq(p.x/1.9)+.020*sq((p.y-m)/3.))+.24; return min(max(w.x,w.y),0.)+length(max(w,float2(0.)))-.24; }
// 外皮的哪一处：正面、右侧、背面、左侧绕一圈都接得上（背面是翻过来贴的，字不会反）；顶上、底下从边上折过去
float2 skinAt(float3 p){ float X=abs(p.x),Z=abs(p.z),a=max(X-1.66,0.),b=max(Z-.42,0.),s=min(X,1.66),e=uSk.y-crown(p.x)-p.y,f=p.y-uSk.y+uSk.w,v=uSk.y-p.y,z=max(.66-Z,0.); if(a>0.) s+=.24*atan2(a,max(b,1e-5))+max(.42-Z,0.);
  v+=z*(sstep(.12,.0,e)-sstep(.12,.0,f)); return float2((1.9+(p.x*p.z<0.?-s:s))/(uSk.z+1.114),v/uSk.w); }
float skinned(float3 p,float d){ if(uRel<.001||bare>.5) return d; if(d>uRel+.04) return d-uRel; return d-atTiledLod(skin,skinAt(p),LD+1.).a*mix(.42,1.,sstep(1.90,1.55,abs(p.x))*sstep(uSk.y-crown(p.x),uSk.y-crown(p.x)-.35,p.y)*sstep(uSk.y-uSk.w,uSk.y-uSk.w+.35,p.y)); }
// 合着的时候身子和盖子是同一个外形，算一遍就够；开着的，离得远的那几样只算到它有多远（往少里算，走得慢一点不会穿过去）
float2 map(float3 p){ if(uLid<=.01){ float b=skinned(p,shell(p)); return mn(float2(cut(b,p.y+.012),1.),float2(cut(b,.012-p.y),1.5)); }
  float2 o=float2(p.y+.012,1.); if(p.y<.4) o.x=cut(skinned(p,shell(p)),o.x); float3 k=lidside(p); float l=.012-k.y; if(l<.4){ l=cut(skinned(k,shell(k)),l); l=max(l,-box(k-float3(0.,uSk.y*.5-.30,0.),float3(1.78,uSk.y*.5+.18,.54),.16)); }
  float g=length(max(abs(p-float3(0.,.70,0.))-float3(1.74,.79,.50),float3(0.))); if(g>.3) o=mn(o,float2(g,2.)); else { o=mn(o,float2(box(p-float3(0.,.03,0.),float3(1.74,.12,.50),.06),2.));
    float3 c=p-float3(-.12,.72,0.); float s=box(c,float3(.95,.66,.42),.16); s=max(s,-box(c-float3(0.,.30,0.),float3(.88,.80,.35),.12)); float2 h=c.xy-float2(0.,-.06); h.y=abs(h.y)-.20; h.x=abs(abs(h.x)-.27); h.x=min(h.x,abs(abs(c.x)-.62)); s=max(s,-(length(h)-.115)); o=mn(o,float2(s,2.));
    float3 w=p-float3(1.24,.92,0.); float a=atan2(w.y,w.x)+uWheel; o=mn(o,float2(tube(w.xy,w.z,.40+.016*cos(a*38.),.21),3.)); o=mn(o,float2(box(p-float3(1.28,.36,0.),float3(.20,.34,.24),.05),2.)); o=mn(o,float2(length(float2(length(c.xz),max(abs(c.y-.25)-.42,0.)))-.10,4.)); }
  return mn(o,float2(l,1.5)); }
// 屋里的两块亮板，就挂在跟前：同一面上这头照得见、那头照不见，反光才从亮淡到暗。a 是这一点在机身上哪里；料越糙边越虚。右边那块是一扇窗，有窗棂
float pane(float3 r,float2 v,float2 c,float2 s,float w){ float2 d=abs(v-c)-s; return sstep(w,-w,d.x)*sstep(w,-w,d.y)*sstep(.05,-.12,r.z); }
float bars(float2 v,float2 c,float2 s,float w){ float2 d=abs(v-c); return mix(1.,sstep(.016-w,.016+w,min(d.x,min(d.y,abs(d.y-s.y*.66)))),sstep(.26,.02,w)*.92); }
float3 env(float3 r,float w,float2 a){ float s=.02+w*.95,y=r.y; float2 v=r.xy/max(-r.z,.22)+a,c=float2(.52,-.44),h=float2(.21,.62); float3 e=uFill*(float3(.028,.032,.042)*(1.+3.5*w)+float3(.13,.14,.165)*sstep(.60,-.9,v.y)+float3(.26,.22,.19)*sstep(.42,1.05,v.y));
  e+=uFill*(float3(2.2,2.35,2.6)*pane(r,v,float2(-.66,-.46),float2(.26,.62),s)/(1.+w*.9)+float3(2.9,2.62,2.34)*pane(r,v,c,h,s)*bars(v,c,h,s)*(.40+.60*sstep(c.y+h.y,c.y-h.y,v.y))/(1.+w*.6)+float3(.62,.34,.16)*pane(r,v,float2(.20,.42),float2(.42,.05),s*1.3));
  float n=atTiled(noi,float2(r.x*.55,.31)).g; e+=sstep(-.05,.3,r.z)*exp(-sq((y-.06)/(.13+w*.25)))*float3(.30,.19,.11)*uEnv*(.35+1.8*sstep(.45,.8,n)); e+=float3(.17,.22,.33)*uEnv*exp(-sq((r.x+.62)/(.16+w*.2)))*exp(-sq(y+.2))*sstep(.1,.4,r.z);
  return e+uFc*uFI*.30*sstep(.10,-.45,r.z)*exp(-sq((r.x+.10)/.62))*exp(-sq((y-.42)/.40)); }
float3 rainbow(float x){ float3 c=.64+.38*cos(TAU*(x+float3(.0,.35,.68))); return c*c*1.05+float3(.05,.05,.07); }
// 外皮：颜色、反光、斜面。高低投下来的影子，朝着左上那块亮板走几步看有没有挡住
float hide(float3 x,float3 n,float2 q){ if(uRel<.03) return 1.; float3 k=uM*normalize(float3(-.52,-.50,-.70)),s=normalize(cross(float3(0.,1.,0.),n)+float3(1e-4,0.,0.)),d=cross(s,n); float z=max(dot(k,n),.18); float2 g=float2(dot(k,s),dot(k,d))/z/float2(uSk.z+1.114,uSk.w); float o=0.; for(float i=1.;i<7.;i++){ float a=uRel*.22*i; o=max(o,(atTiledLod(skin,q+g*a,LD).a-mH-a)/(.012+.05*a)); } return 1.-.80*clamp(o,0.,1.); }
float dark;
void face(float3 x,thread float3 &n){ float2 q=skinAt(x); float4 a=atTiledLod(skin,q,LD),b=atTiledLod(mat,q,LD); mA=a.rgb; mH=a.a; mK=b.z; mR=b.w; dark=hide(x,n,q); float3 s=normalize(cross(float3(0.,1.,0.),n)+float3(1e-4,0.,0.)),d=cross(s,n); n=normalize(n+s*b.x+d*b.y); }
float4 ray(float2 p){ float3 rd=normalize(float3(p.x,p.y-422.,F)),ro=uM*(-uO)/uSc,d=uM*rd,iv=1./d,n0=iv*(float3(uBx.x,uBx.y,0.)-ro),a1=abs(iv)*float3(uBx.z,uBx.w,.86),tA=n0-a1,tB=n0+a1; float t=max(max(tA.x,tA.y),tA.z),te=min(min(tB.x,tB.y),tB.z); if(t>te) return float4(0.);
  bare=0.; LD=max(log2(max(uGr*.8*t/F/uPx,1e-3)),0.); float2 h=float2(1.); bool hit=false; float mc=1e3,tm=t,cov=1.,go=uRel>.001?.70:.94;
  for(int i=0;i<72;i++){ h=map(ro+d*t); if(h.x<.003){ hit=true; break; } if(h.x/t<mc){ mc=h.x/t; tm=t; } t+=h.x*go; if(t>te) break; }
  if(!hit){ cov=1.-mc*F*uPx; if(cov<.02) return float4(0.); t=tm; }
  float3 x=ro+d*t; if(!hit) h=map(x); bare=1.; float2 k=float2(.006,-.006); float3 n=normalize(k.xyy*map(x+k.xyy).x+k.yyx*map(x+k.yyx).x+k.yxy*map(x+k.yxy).x+k.xxx*map(x+k.xxx).x+1e-9);
  float ao=clamp(map(x+n*.16).x/.16,0.,1.)*.6+.4; mA=float3(.5); mR=.35; mK=1.; mE=float3(0.); mH=0.; dark=1.; float id=h.y; float3 s0=n;
  if(id<1.8){ bool on=id>1.2; float3 y=on?lidside(x):x,m=on?turn(n,uLid):n; float in1=step(.07,-shell(y)); if(on&&in1>.5){ mA=float3(.34,.335,.33); mR=.42; } else { float3 m2=m; face(y,m2); n=on?turn(m2,-uLid):m2;
      if(uFin.x>.01){ float a=max(dot(m2,-(on?turn(d,uLid):d)),0.); mA=mix(mA,mA*rainbow(.86+y.x*.225-y.y*.030+(1.-a)*1.30+.22*atTiled(noi,y.xy*float2(.05,.03)).r),uFin.x); }
      if(uFin.z>.01){ float g=sstep(.012,-.016,mH),f=.85+.15*sin(uT*1.3+atTiled(noi,y.xy*.09).r*18.); mE=uFin.z*f*(float3(1.9,.46,.052)*g*g+float3(.30,.030,.003)*sstep(.045,.0,mH)*.30); } } }
  else if(id<2.5){ mA=float3(.50,.495,.48); mR=.42; float b=atTiled(noi,x.xy*.9).b-.5; n=normalize(n+float3(b,b,0.)*.06); } else if(id<3.5){ mA=float3(.30,.29,.28); mR=.6; } else { mA=float3(.11,.095,.08); mK=0.; mR=1.; mE=float3(1.4,.42,.06)*uFI*sstep(1.0,1.35,x.y); }
  float3 N=n*uM,S=s0*uM,X=rd*t*uSc,l=uFl-X; float nv=dot(N,-rd); if(nv<.02){ N=normalize(N-rd*(.02-nv)*1.02); nv=.02; } float3 r=reflect(rd,N); r.z=min(r.z,mix(r.z,.25,step(dot(r,S),0.))); float ll=dot(l,l); l/=sqrt(ll); float fall=1./(.18+ll*.17),df=max(dot(N,l),0.),sp=pow(max(dot(r,l),0.),mix(90.,8.,mR))*(1.4-mR),fz=pow(1.-nv,5.);
  float3 f0=mix(float3(.045),mA,mK),fr=f0+(max(float3(1.-mR),f0)-f0)*fz, K=normalize(float3(-.52,-.50,-.70)); float kn=dot(N,K);
  float3 soft=uFill*(float3(.105,.115,.140)*(.55-.45*N.y)+float3(1.02,1.05,1.12)*max(mix(kn,kn*.72+.28,uFin.w),0.)*dark*.92+float3(.30,.22,.15)*max(dot(N,normalize(float3(.90,-.05,-.42))),0.))+uEnv*float3(.030,.025,.024)*(.6+.4*N.x)+uFc*uFI*(df*.50+.04)*fall;
  float2 at=((x-float3(0.,uSk.y-uSk.w*.5,0.))*uM).xy*.19; float3 c=mA*(1.-mK)*soft+env(r,mR,at)*fr*mix(1.,dark,.72)+uFc*uFI*sp*fr*fall*1.5; if(uFin.y>.01){ float3 r2=reflect(rd,normalize(mix(S,N,.35))); c+=uFin.y*env(r2,.02,at)*(.05+.95*fz)*1.5; } c+=mA*uFill*(uFin.w*.55*sq(1.-nv)+uFin.x*.20);
  c=c*ao+mE; return float4(c*cov,cov); }
// 边上不到一个点宽的亮线，一个点里只走一条光线会断成一截一截的：走四条；画得细的三条就够（手机上都是：最粗的一档一格也有一个半点）。
// 合起来之前先把特别亮的压一压，合好再放开：不然碰巧照到亮线的那一条说了算，线还是一粒一粒的
float4 calm(float4 c){ return float4(c.rgb/(1.+max(c.r,max(c.g,c.b))),c.a); }
float4 shade(float2 p){ float k=1./uPx; float4 s; if(uPx>1.4) s=(calm(ray(p+k*float2(.0,-.333)))+calm(ray(p+k*float2(.333,.0)))+calm(ray(p+k*float2(-.333,.333))))/3.;
  else s=.25*(calm(ray(p+k*float2(.125,.375)))+calm(ray(p+k*float2(-.375,.125)))+calm(ray(p+k*float2(-.125,-.375)))+calm(ray(p+k*float2(.375,-.125)))); return float4(s.rgb/(1.-min(max(s.r,max(s.g,s.b)),.97)),s.a); }
};
#undef uO
#undef uFl
#undef uFc
#undef uEnv
#undef uFill
#undef uSk
#undef uBx
#undef uFin
#undef uM
#undef uLid
#undef uFI
#undef uT
#undef uWheel
#undef uSc
#undef uPx
#undef uRel
#undef uGr
#undef uW
fragment float4 flipPixel(ScreenOut in [[stage_in]], constant U_flip &u [[buffer(0)]], texture2d<float> noi [[texture(0)]], texture2d<float> skin [[texture(1)]], texture2d<float> mat [[texture(2)]]) {
    P_flip s = { &u, noi, skin, mat, in.uv, in.at.xy };
    return s.shade(float2((in.uv.x - .5) * u.uW, in.uv.y * H));
}

// ---- box
struct U_box { float3 uO; float3 uFl; float3 uFc; float3 uEnv; float3 uFill; float3 uMid; float3 uHalf; float4 uBx; float3x3 uM; float uGap; float uFI; float uT; float uSc; float uPx; float uW; };
// 立着的火柴盒：外面一个套子，包着印好的纸（skin 是颜色，mat 是什么料；左边正面，右边一条侧面）；里头一个抽屉往上推得开，两排火柴站在里面。
// uBx：套子的半宽、半高、半厚，抽屉推出来几厘米；uGap：前排抽走了第几根（-9 是一根没抽）。uMid、uHalf：整个装得下的盒子
#define uO (U_->uO)
#define uFl (U_->uFl)
#define uFc (U_->uFc)
#define uEnv (U_->uEnv)
#define uFill (U_->uFill)
#define uMid (U_->uMid)
#define uHalf (U_->uHalf)
#define uBx (U_->uBx)
#define uM (U_->uM)
#define uGap (U_->uGap)
#define uFI (U_->uFI)
#define uT (U_->uT)
#define uSc (U_->uSc)
#define uPx (U_->uPx)
#define uW (U_->uW)
struct P_box {
    constant U_box *U_;
    texture2d<float> noi;
    texture2d<float> skin;
    texture2d<float> mat;
    float2 uv;
    float2 FC;
float2 U(float2 p){ return float2(p.x/uW+.5,p.y/H); }
float2 UC(float2 p){ return float2(p.x/620.+.5,p.y/H); }
float mK,mR,mO; float3 mA,mE;
// 屋里的两块亮板，就挂在跟前：同一面上这头照得见、那头照不见，反光才从亮淡到暗。a 是这一点在机身上哪里；料越糙边越虚。右边那块是一扇窗，有窗棂
float pane(float3 r,float2 v,float2 c,float2 s,float w){ float2 d=abs(v-c)-s; return sstep(w,-w,d.x)*sstep(w,-w,d.y)*sstep(.05,-.12,r.z); }
float bars(float2 v,float2 c,float2 s,float w){ float2 d=abs(v-c); return mix(1.,sstep(.016-w,.016+w,min(d.x,min(d.y,abs(d.y-s.y*.66)))),sstep(.26,.02,w)*.92); }
float3 env(float3 r,float w,float2 a){ float s=.02+w*.95,y=r.y; float2 v=r.xy/max(-r.z,.22)+a,c=float2(.52,-.44),h=float2(.21,.62); float3 e=uFill*(float3(.028,.032,.042)*(1.+3.5*w)+float3(.13,.14,.165)*sstep(.60,-.9,v.y)+float3(.26,.22,.19)*sstep(.42,1.05,v.y));
  e+=uFill*(float3(2.2,2.35,2.6)*pane(r,v,float2(-.66,-.46),float2(.26,.62),s)/(1.+w*.9)+float3(2.9,2.62,2.34)*pane(r,v,c,h,s)*bars(v,c,h,s)*(.40+.60*sstep(c.y+h.y,c.y-h.y,v.y))/(1.+w*.6)+float3(.62,.34,.16)*pane(r,v,float2(.20,.42),float2(.42,.05),s*1.3));
  float n=atTiled(noi,float2(r.x*.55,.31)).g; e+=sstep(-.05,.3,r.z)*exp(-sq((y-.06)/(.13+w*.25)))*float3(.30,.19,.11)*uEnv*(.35+1.8*sstep(.45,.8,n)); e+=float3(.17,.22,.33)*uEnv*exp(-sq((r.x+.62)/(.16+w*.2)))*exp(-sq(y+.2))*sstep(.1,.4,r.z);
  return e+uFc*uFI*.30*sstep(.10,-.45,r.z)*exp(-sq((r.x+.10)/.62))*exp(-sq((y-.42)/.40)); }
float bx(float3 p,float3 b,float r){ float3 q=abs(p)-b+r; return length(max(q,float3(0.)))+min(max(q.x,max(q.y,q.z)),0.)-r; }
float2 mn(float2 a,float2 b){ return a.x<b.x?a:b; }
// 一排火柴：z 离正中多深，off 错开几格。每根长短、歪斜不大一样。一根是方的杆加一个长圆的头（id 3 杆、4 头）
float2 row(float3 q,float z,float off,float sd,float gap){ float2 r=float2(9.,3.); float k0=floor(q.x/.355-off); for(float i=0.;i<2.;i+=1.){ float k=clamp(k0+i,-4.,4.-off*2.); if(abs(k-gap)<.1) continue; float a=hash(float2(k*7.3+sd,3.)),b=hash(float2(k*3.1+sd,8.)),y=uBx.y-.46+.26*(a-.5);
    float3 c=float3(q.x-(k+off)*.355-(b-.5)*.05-(q.y-y)*(b-.5)*.03,q.y-y,q.z-z-(a-.5)*.06); float2 w=abs(c.xz)-.088; r=mn(r,float2(max(length(max(w,float2(0.)))+min(max(w.x,w.y),0.)-.014,c.y),c.y>-.215+(a-.5)*.05?4.:3.)); float3 e=c/float3(.162,.255,.162); r=mn(r,float2((length(e)-1.)*.150,4.)); } return r; }
float2 map(float3 p){ float3 b=uBx.xyz; float o=bx(p,b,.045),i=bx(p,float3(b.x-.05,b.y+1.,b.z-.05),.03); float2 r=float2(max(o,-i),1.); if(p.y<b.y-.12) return r;
  float3 q=p-float3(0.,uBx.w,0.); float t=bx(q,b-float3(.065,.02,.065),.03); r=mn(r,float2(max(t,-bx(q-float3(0.,-.02,1.),float3(b.x-.135,b.y-.09,b.z+.87),.03)),2.)); if(uBx.w<.05) return r;
  float g=bx(q-float3(0.,b.y-1.2,-.12),float3(1.62,1.05,.52),0.); if(g>.25) return mn(r,float2(g,3.)); return mn(r,mn(row(q,.20,0.,1.,uGap),row(q,-.20,.5,5.,-9.))); }
void look(float id,float3 x,thread float3 &n){ float3 b=uBx.xyz; float f=atTiled(noi,x.xy*.9+x.z*.5).b-.5;
  if(id<1.5){ bool side=abs(n.x)>.75; float in1=max(abs(x.x)-b.x,abs(x.z)-b.z); if(in1>-.03&&abs(n.y)<.6){
      float2 q=side?float2(b.x*2.+b.z-x.z*sign(x.x),b.y-x.y):float2(b.x+x.x*sign(x.z),b.y-x.y); q/=float2((b.x+b.z)*2.,b.y*2.); float3 m=atTiled(mat,q).rgb; mA=lin(atTiled(skin,q).rgb); mK=m.r; mR=m.g;
      float w=min(b.x-abs(x.x),b.y-abs(x.y)); if(side) w=min(b.z-abs(x.z),b.y-abs(x.y)); float worn=sstep(.045,.0,w+f*.03)*sstep(.46,.70,atTiled(noi,float2(x.x+x.z*.7,x.y)*.075+.2).r); mA=mix(mA,float3(.20,.22,.29),worn*.7*(1.-mK)); mA*=1.+f*.16*(1.-mK); if(side&&m.b>.5) mA*=.75+.9*atTiled(noi,float2(x.y,x.z)*2.3).a; n=normalize(n+float3(f,-f,f)*mix(.10,.045,mK)); }
    else { mA=float3(.50,.46,.38)*(.9+f*.3); mO=.8; } }
  else if(id<2.5){ float3 q=x-float3(0.,uBx.w,0.); mA=float3(.80,.745,.635)*(.95+f*.22); mO=1.15*mix(1.,sstep(-1.5,.9,q.z+.35*(q.y-b.y+.6)),step(abs(q.x),b.x-.13)*step(q.y,b.y-.1)); n=normalize(n+float3(f,f,0.)*.10); }
  else if(id<3.5){ float3 q=x-float3(0.,uBx.w,0.); float g=atTiled(noi,float2(x.x*1.3+x.z,x.y*.16)).b; mA=float3(.80,.62,.39)*(.74+.5*g); mO=sstep(-1.0,.35,q.z)*sstep(-1.4,.2,q.y-b.y+1.35); }
  else { float3 q=x-float3(0.,uBx.w,0.); float g=atTiled(noi,x.xy*1.9+x.z).b; mA=float3(.46,.030,.022)*(.72+.6*g); mR=.72; mO=sstep(-.85,.25,q.z); n=normalize(n+float3(g-.5,atTiled(noi,x.xy*1.9+.4).b-.5,0.)*.45); }
  mO=mix(mO,1.,.12); }
// 纸盒、木杆共用的：走一条光线，再打光。map 给外形和是哪一样；look 给颜色 mA、金属 mK、糙 mR、自己发的光 mE、被挡住剩几成 mO
float4 ray(float2 p){ float3 rd=normalize(float3(p.x,p.y-422.,F)),ro=uM*(-uO)/uSc,d=uM*rd,iv=1./d,n0=iv*(uMid-ro),a1=abs(iv)*uHalf,tA=n0-a1,tB=n0+a1; float t=max(max(tA.x,tA.y),tA.z),te=min(min(tB.x,tB.y),tB.z); if(t>te) return float4(0.);
  float2 h=float2(1.); bool hit=false; float mc=1e3,tm=t,cov=1.; for(int i=0;i<80;i++){ h=map(ro+d*t); if(h.x<.002){ hit=true; break; } if(h.x/t<mc){ mc=h.x/t; tm=t; } t+=h.x*.86; if(t>te) break; }
  if(!hit){ cov=1.-mc*F*uPx; if(cov<.02) return float4(0.); t=tm; }
  float3 x=ro+d*t; if(!hit) h=map(x); float2 k=float2(.004,-.004); float3 n=normalize(k.xyy*map(x+k.xyy).x+k.yyx*map(x+k.yyx).x+k.yxy*map(x+k.yxy).x+k.xxx*map(x+k.xxx).x+1e-9);
  float ao=(clamp(map(x+n*.10).x/.10,0.,1.)*.5+.5)*(clamp(map(x+n*.30).x/.30,0.,1.)*.4+.6); mA=float3(.5); mR=.9; mK=0.; mE=float3(0.); mO=1.; look(h.y,x,n);
  float3 N=n*uM,X=rd*t*uSc,l=uFl-X; float nv=dot(N,-rd); if(nv<.02){ N=normalize(N-rd*(.02-nv)*1.02); nv=.02; } float3 r=reflect(rd,N); float ll=dot(l,l); l/=sqrt(ll); float fall=1./(.18+ll*.17),df=max(dot(N,l),0.),sp=pow(max(dot(r,l),0.),mix(90.,8.,mR))*(1.4-mR),fz=pow(1.-nv,5.);
  float3 f0=mix(float3(.035),mA,mK),fr=f0+(max(float3(1.-mR),f0)-f0)*fz,K=normalize(float3(-.52,-.50,-.70));
  float3 soft=uFill*(float3(.125,.135,.160)*(.55-.45*N.y)+float3(1.02,1.05,1.12)*max(dot(N,K),0.)*.92+float3(.34,.27,.20)*max(dot(N,normalize(float3(.90,-.05,-.42))),0.))+uEnv*float3(.030,.025,.024)*(.6+.4*N.x)+uFc*uFI*(df*.62+.05)*fall;
  float2 at=((x-uMid)*uM).xy*.19; float3 c=mA*(1.-mK*.62)*soft+env(r,mR,at)*fr*mix(1.,.25,step(.8,mR))+uFc*uFI*sp*fr*fall*1.5; c=c*ao*mO+mE; return float4(c*cov,cov); }
float4 calm(float4 c){ return float4(c.rgb/(1.+max(c.r,max(c.g,c.b))),c.a); }
float4 shade(float2 p){ float k=1./uPx; float4 s; if(uPx>1.4) s=(calm(ray(p+k*float2(.0,-.333)))+calm(ray(p+k*float2(.333,.0)))+calm(ray(p+k*float2(-.333,.333))))/3.;
  else s=.25*(calm(ray(p+k*float2(.125,.375)))+calm(ray(p+k*float2(-.375,.125)))+calm(ray(p+k*float2(-.125,-.375)))+calm(ray(p+k*float2(.375,-.125)))); return float4(s.rgb/(1.-min(max(s.r,max(s.g,s.b)),.97)),s.a); }
};
#undef uO
#undef uFl
#undef uFc
#undef uEnv
#undef uFill
#undef uMid
#undef uHalf
#undef uBx
#undef uM
#undef uGap
#undef uFI
#undef uT
#undef uSc
#undef uPx
#undef uW
fragment float4 boxPixel(ScreenOut in [[stage_in]], constant U_box &u [[buffer(0)]], texture2d<float> noi [[texture(0)]], texture2d<float> skin [[texture(1)]], texture2d<float> mat [[texture(2)]]) {
    P_box s = { &u, noi, skin, mat, in.uv, in.at.xy };
    return s.shade(float2((in.uv.x - .5) * u.uW, in.uv.y * H));
}

// ---- stick
struct U_stick { float3 uO; float3 uFl; float3 uFc; float3 uEnv; float3 uFill; float3 uMid; float3 uHalf; float3x3 uM; float uBurn; float uGlow; float uLong; float uFI; float uT; float uSc; float uPx; float uW; };
// 捏着的一根火柴：方的木杆、长圆的头。从头的正中量起，y 往头的那一边。uBurn 从头往下烧掉几厘米：烧过的一截发黑、往一边弯，边上一圈火星；
// uGlow 头上正红着几成；uLong 多长。uMid、uHalf：整个装得下的盒子
#define uO (U_->uO)
#define uFl (U_->uFl)
#define uFc (U_->uFc)
#define uEnv (U_->uEnv)
#define uFill (U_->uFill)
#define uMid (U_->uMid)
#define uHalf (U_->uHalf)
#define uM (U_->uM)
#define uBurn (U_->uBurn)
#define uGlow (U_->uGlow)
#define uLong (U_->uLong)
#define uFI (U_->uFI)
#define uT (U_->uT)
#define uSc (U_->uSc)
#define uPx (U_->uPx)
#define uW (U_->uW)
struct P_stick {
    constant U_stick *U_;
    texture2d<float> noi;
    float2 uv;
    float2 FC;
float2 U(float2 p){ return float2(p.x/uW+.5,p.y/H); }
float2 UC(float2 p){ return float2(p.x/620.+.5,p.y/H); }
float mK,mR,mO; float3 mA,mE;
// 屋里的两块亮板，就挂在跟前：同一面上这头照得见、那头照不见，反光才从亮淡到暗。a 是这一点在机身上哪里；料越糙边越虚。右边那块是一扇窗，有窗棂
float pane(float3 r,float2 v,float2 c,float2 s,float w){ float2 d=abs(v-c)-s; return sstep(w,-w,d.x)*sstep(w,-w,d.y)*sstep(.05,-.12,r.z); }
float bars(float2 v,float2 c,float2 s,float w){ float2 d=abs(v-c); return mix(1.,sstep(.016-w,.016+w,min(d.x,min(d.y,abs(d.y-s.y*.66)))),sstep(.26,.02,w)*.92); }
float3 env(float3 r,float w,float2 a){ float s=.02+w*.95,y=r.y; float2 v=r.xy/max(-r.z,.22)+a,c=float2(.52,-.44),h=float2(.21,.62); float3 e=uFill*(float3(.028,.032,.042)*(1.+3.5*w)+float3(.13,.14,.165)*sstep(.60,-.9,v.y)+float3(.26,.22,.19)*sstep(.42,1.05,v.y));
  e+=uFill*(float3(2.2,2.35,2.6)*pane(r,v,float2(-.66,-.46),float2(.26,.62),s)/(1.+w*.9)+float3(2.9,2.62,2.34)*pane(r,v,c,h,s)*bars(v,c,h,s)*(.40+.60*sstep(c.y+h.y,c.y-h.y,v.y))/(1.+w*.6)+float3(.62,.34,.16)*pane(r,v,float2(.20,.42),float2(.42,.05),s*1.3));
  float n=atTiled(noi,float2(r.x*.55,.31)).g; e+=sstep(-.05,.3,r.z)*exp(-sq((y-.06)/(.13+w*.25)))*float3(.30,.19,.11)*uEnv*(.35+1.8*sstep(.45,.8,n)); e+=float3(.17,.22,.33)*uEnv*exp(-sq((r.x+.62)/(.16+w*.2)))*exp(-sq(y+.2))*sstep(.1,.4,r.z);
  return e+uFc*uFI*.30*sstep(.10,-.45,r.z)*exp(-sq((r.x+.10)/.62))*exp(-sq((y-.42)/.40)); }
float3 bent(float3 p){ float k=max(p.y+uBurn,0.); return p+float3(.11*k*k*min(uBurn,1.4),0.,.03*k*k*uBurn); }
float2 map(float3 p){ float3 q=bent(p); float c=sstep(-uBurn-.25,-uBurn+.25,q.y)*step(.03,uBurn),w=.090*(1.-.34*c),r=.020*c*(atTiled(noi,float2(q.y*.21+q.x*.3,.3+q.z*.4)).g-.5)*2.; float2 a=abs(q.xz)-w-r; float s=max(length(max(a,float2(0.)))+min(max(a.x,a.y),0.)-.014,max(q.y,-q.y-uLong));
  float3 e=q/(float3(.165,.262,.165)*(1.-.22*c*min(uBurn*2.,1.))); float g=(atTiled(noi,q.xy*.7+q.z*.5).b-.5)*.10; return s<(length(e)-1.-g)*.155?float2(s*.95,q.y>-.215?2.:1.):float2((length(e)-1.-g)*.155,2.); }
void look(float id,float3 x,thread float3 &n){ float3 q=bent(x); float c=sstep(-uBurn-.22,-uBurn+.02,q.y)*step(.03,uBurn),g=atTiled(noi,float2(q.x*1.6+q.z*.9,q.y*.15)).b,f=atTiled(noi,q.xy*2.1+q.z).b;
  if(id<1.5){ mA=float3(.80,.62,.39)*(.66+.62*g)*mix(1.,.80,sstep(-1.5,-.4,q.y)); mR=.85; n=normalize(n+float3(g-.5,0.,g-.5)*.22); mA*=mix(float3(1.),float3(.42,.24,.12),sstep(-uBurn-.55,-uBurn-.12,q.y)*step(.03,uBurn)); }
  else { mA=float3(.46,.030,.022)*(.70+.62*f); mR=.72; n=normalize(n+float3(f-.5,atTiled(noi,q.xy*2.1+.4).b-.5,0.)*.5); }
  mA=mix(mA,float3(.020,.018,.018)*(.5+1.6*f),c); mR=mix(mR,.95,c); float e=sstep(-uBurn-.16,-uBurn-.02,q.y)*sstep(-uBurn+.34,-uBurn+.04,q.y)*step(.03,uBurn);
  mE=float3(2.6,.62,.09)*e*(.15+.85*min(uFI,1.))*sstep(.30,.75,atTiled(noi,float2(q.x*2.+uT*.06,q.y*2.3+q.z)).b+.12*sin(uT*9.+q.x*30.))+float3(5.2,1.9,.42)*uGlow*(.35+.9*f)*sstep(-.42,-.05,q.y); }
// 纸盒、木杆共用的：走一条光线，再打光。map 给外形和是哪一样；look 给颜色 mA、金属 mK、糙 mR、自己发的光 mE、被挡住剩几成 mO
float4 ray(float2 p){ float3 rd=normalize(float3(p.x,p.y-422.,F)),ro=uM*(-uO)/uSc,d=uM*rd,iv=1./d,n0=iv*(uMid-ro),a1=abs(iv)*uHalf,tA=n0-a1,tB=n0+a1; float t=max(max(tA.x,tA.y),tA.z),te=min(min(tB.x,tB.y),tB.z); if(t>te) return float4(0.);
  float2 h=float2(1.); bool hit=false; float mc=1e3,tm=t,cov=1.; for(int i=0;i<80;i++){ h=map(ro+d*t); if(h.x<.002){ hit=true; break; } if(h.x/t<mc){ mc=h.x/t; tm=t; } t+=h.x*.86; if(t>te) break; }
  if(!hit){ cov=1.-mc*F*uPx; if(cov<.02) return float4(0.); t=tm; }
  float3 x=ro+d*t; if(!hit) h=map(x); float2 k=float2(.004,-.004); float3 n=normalize(k.xyy*map(x+k.xyy).x+k.yyx*map(x+k.yyx).x+k.yxy*map(x+k.yxy).x+k.xxx*map(x+k.xxx).x+1e-9);
  float ao=(clamp(map(x+n*.10).x/.10,0.,1.)*.5+.5)*(clamp(map(x+n*.30).x/.30,0.,1.)*.4+.6); mA=float3(.5); mR=.9; mK=0.; mE=float3(0.); mO=1.; look(h.y,x,n);
  float3 N=n*uM,X=rd*t*uSc,l=uFl-X; float nv=dot(N,-rd); if(nv<.02){ N=normalize(N-rd*(.02-nv)*1.02); nv=.02; } float3 r=reflect(rd,N); float ll=dot(l,l); l/=sqrt(ll); float fall=1./(.18+ll*.17),df=max(dot(N,l),0.),sp=pow(max(dot(r,l),0.),mix(90.,8.,mR))*(1.4-mR),fz=pow(1.-nv,5.);
  float3 f0=mix(float3(.035),mA,mK),fr=f0+(max(float3(1.-mR),f0)-f0)*fz,K=normalize(float3(-.52,-.50,-.70));
  float3 soft=uFill*(float3(.125,.135,.160)*(.55-.45*N.y)+float3(1.02,1.05,1.12)*max(dot(N,K),0.)*.92+float3(.34,.27,.20)*max(dot(N,normalize(float3(.90,-.05,-.42))),0.))+uEnv*float3(.030,.025,.024)*(.6+.4*N.x)+uFc*uFI*(df*.62+.05)*fall;
  float2 at=((x-uMid)*uM).xy*.19; float3 c=mA*(1.-mK*.62)*soft+env(r,mR,at)*fr*mix(1.,.25,step(.8,mR))+uFc*uFI*sp*fr*fall*1.5; c=c*ao*mO+mE; return float4(c*cov,cov); }
float4 calm(float4 c){ return float4(c.rgb/(1.+max(c.r,max(c.g,c.b))),c.a); }
float4 shade(float2 p){ float k=1./uPx; float4 s; if(uPx>1.4) s=(calm(ray(p+k*float2(.0,-.333)))+calm(ray(p+k*float2(.333,.0)))+calm(ray(p+k*float2(-.333,.333))))/3.;
  else s=.25*(calm(ray(p+k*float2(.125,.375)))+calm(ray(p+k*float2(-.375,.125)))+calm(ray(p+k*float2(-.125,-.375)))+calm(ray(p+k*float2(.375,-.125)))); return float4(s.rgb/(1.-min(max(s.r,max(s.g,s.b)),.97)),s.a); }
};
#undef uO
#undef uFl
#undef uFc
#undef uEnv
#undef uFill
#undef uMid
#undef uHalf
#undef uM
#undef uBurn
#undef uGlow
#undef uLong
#undef uFI
#undef uT
#undef uSc
#undef uPx
#undef uW
fragment float4 stickPixel(ScreenOut in [[stage_in]], constant U_stick &u [[buffer(0)]], texture2d<float> noi [[texture(0)]]) {
    P_stick s = { &u, noi, in.uv, in.at.xy };
    return s.shade(float2((in.uv.x - .5) * u.uW, in.uv.y * H));
}

// ---- mix
struct U_mix { float4 uE; float3 uTipS; float3 uFc; float3 uSm; float3 uSky; float3 uGl; float uT; float uLt; float uRf; float uRb; float2 uTx; float4 uFs; float uBend; float uFI; float uFt; float uFoot; float3 uF0; float3 uF1; float3 uF2; float uW; };
// 合到一起：窗外、玻璃上的倒影、远处的烟、细烟、打火机、火、烟、近处的烟。
// 透明度那一格平常是 1；打火机盖住的地方小一些：那儿少蒙一层泛光（黑的才黑得下去，料子才看得清），自己也少往外泛（白漆的不像灯管）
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
#define uFt (U_->uFt)
#define uFoot (U_->uFoot)
#define uF0 (U_->uF0)
#define uF1 (U_->uF1)
#define uF2 (U_->uF2)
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
// 火苗。uF0 外焰，uF1 里头，uF2 根上那点蓝；uFoot 是 1 的时候根上往下化开（火柴的火裹在杆上，底下没有东西挡着）
float3 flame(float2 p){ float t=uFt; float2 q=(p-uFs.xy)/uFs.z; q.y=-q.y; float y=q.y; if(y<-.12||y>1.25||abs(q.x)>.6) return float3(0.);
  float n=atTiled(noi,float2(.13+t*.05,y*.16-t*.42)).r-.5,n2=atTiled(noi,float2(.6-t*.03,y*.30-t*.72)).g-.5,k=max(y,0.);
  float x=q.x-(n*.30*k*k+n2*.09*k)-uBend*k*k, top=.93+.14*(atTiled(noi,float2(t*.21,.5)).r-.5)*2.; float v=clamp(y/top,0.,1.);
  float w=.262*pow(v+.05,.50)*pow(1.-v,.78)*(1.+.22*n2)+.0001, d=abs(x)/w;
  float b=sstep(1.06,.30,d), core=sstep(.82,.0,d), up=sstep(.03,.40,v);
  float3 c=mix(uF0,uF1,core)*b*(.22+1.5*core)*up*(1.15-.55*v)*6.2;
  c*=sstep(1.,.90,v); c+=uF0*float3(1.,1.7,2.7)*b*.22*(1.-up);
  c+=uF2*sstep(1.25,.55,d)*sstep(.16,.62,d+.25)*exp(-sq((v-.05)/.11))*mix(1.,sstep(-.09,.03,y),uFoot);
  return c*uFI*step(y,1.2); }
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
  float hush=0.; if(uLt>.5){ float4 l=fine(); c=c*(1.-l.a)+l.rgb; hush=.72*l.a*sstep(2.4,1.,max(l.r,max(l.g,l.b))); }
  float3 fl=uFI>.003?flame(p):float3(0.); c+=fl; hush*=sstep(.8,.0,fl.r+fl.g+fl.b);
  float4 b=atEdged(obj,uv); c=c*(1.-b.a)+b.rgb; hush*=1.-b.a;
  float near=exp(-dot(p-uTipS.xy,p-uTipS.xy)/900.); c+=fl*b.a*.42*near;
  return float4(mix(c,sc,a2),1.-hush*(1.-a2)); }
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
#undef uFt
#undef uFoot
#undef uF0
#undef uF1
#undef uF2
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
struct U_still { float uExp; float uZm; float uW; };
// 单独摆出来看的一张（选款的小样）：透明底，曝光和颜色跟收尾那一遍一样。uZm：只要正中那一块，放大几倍（离得远、又占得满，看着才不变形）
#define uExp (U_->uExp)
#define uZm (U_->uZm)
#define uW (U_->uW)
struct P_still {
    constant U_still *U_;
    texture2d<float> src;
    float2 uv;
    float2 FC;
float2 U(float2 p){ return float2(p.x/uW+.5,p.y/H); }
float2 UC(float2 p){ return float2(p.x/620.+.5,p.y/H); }
float4 shade(float2 p){ float4 s=atEdged(src,(uv-.5)/uZm+.5); if(s.a<.002) return float4(0.); float3 c=s.rgb/s.a*uExp; c=(c*(2.51*c+.03))/(c*(2.43*c+.59)+.14); c=pow(clamp(c,float3(0.),float3(1.)),float3(1./2.2));
  float l=dot(c,float3(.3,.6,.1)); c=mix(c,c*float3(.96,1.,1.06),sstep(.45,.0,l)*.7); return float4(c*s.a,s.a); }
};
#undef uExp
#undef uZm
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
float4 shade(float2 p){ float3 s=float3(0.); for(int j=-1;j<=1;j++) for(int i=-1;i<=1;i++){ float w=(i==0?2.:1.)*(j==0?2.:1.); float4 v=atEdged(src,uv+float2(float(i),float(j))*uTx); s+=min(v.rgb*v.a,float3(14.))*w; } return float4(s/16.,1.); }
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
float4 shade(float2 p){ float4 s=atEdged(src,uv); float3 c=s.rgb+atEdged(blm,uv).rgb*uBlm*s.a; float2 q=uv-.5; c*=uExp*mix(1.,sstep(1.02,.22,length(q*float2(.86,1.))),uVig);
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
