// SPDX-License-Identifier: 0BSD
module studio.finish;

import core.math : sqrt;

// Color math uses linear-light sRGB primaries. Storage is premultiplied.
// Material data and mask values are independent unsigned normalized scalars.
struct Pixel { ushort r, g, b, a; }
static assert(Pixel.sizeof==8);
enum Mode : uint { normal, multiply, screen, overlay, softLight, add, color }
enum wstring[7] modeNames = ["Normal"w,"Multiply"w,"Screen"w,"Overlay"w,"Soft light"w,"Add"w,"Color"w];

enum Effect : uint
{
    keepAlpha=1, clipped=2, mask=4, invert=8, grade=16, adjustment=32, protectMask=64
}
struct Finish
{
    Mode mode;
    uint opacity=100, flags;
    int light, contrast, saturation;

    bool valid(uint layer) const
    {
        return layer<16 && mode<=Mode.max && opacity<=100 && flags<128 &&
            (layer || !(flags&(Effect.clipped|Effect.adjustment))) &&
            (!(flags&Effect.adjustment) || !(flags&Effect.clipped)) &&
            light>=-100 && light<=100 && contrast>=-100 && contrast<=100 &&
            saturation>=-100 && saturation<=100;
    }
    bool has(Effect f) const { return (flags&f)!=0; }
}
uint straight(uint c,uint a) { return !a ? 0 : c>=a ? 65535u : (c*65535u+a/2)/a; }
uint mul(uint a,uint b) { return (a*b+32767u)/65535u; }
ushort mix(uint a,uint b,uint t)
{
    return cast(ushort)((a*(65535u-t)+b*t+32767u)/65535u);
}

Pixel over(Pixel top,Pixel bottom)
{
    const k=65535u-top.a;
    return Pixel(cast(ushort)(top.r+mul(k,bottom.r)),cast(ushort)(top.g+mul(k,bottom.g)),
                 cast(ushort)(top.b+mul(k,bottom.b)),cast(ushort)(top.a+mul(k,bottom.a)));
}
Pixel attenuate(Pixel p,uint amount)
{
    if (amount==65535) return p;
    return Pixel(cast(ushort)mul(p.r,amount),cast(ushort)mul(p.g,amount),
                 cast(ushort)mul(p.b,amount),cast(ushort)mul(p.a,amount));
}
private double unit(double v){ return v<0?0:v>1?1:v; }
private ushort code(double v,uint a){ return cast(ushort)(unit(v)*a+.5); }
private struct RGB
{
    double r,g,b;
    double luma() const { return .2126*r+.7152*g+.0722*b; }
    void setLuma(double target)
    {
        const d=target-luma();
        r+=d; g+=d; b+=d;
        const low=r<g?(r<b?r:b):(g<b?g:b);
        const high=r>g?(r>b?r:b):(g>b?g:b);
        double t=1;
        if (low<0) t=target/(target-low);
        if (high>1 && (1-target)/(high-target)<t) t=(1-target)/(high-target);
        r=target+(r-target)*t; g=target+(g-target)*t; b=target+(b-target)*t;
    }
}
private RGB channels(Pixel p)
{
    if (!p.a) return RGB(0,0,0);
    const k=1.0/p.a;
    return RGB(p.r*k,p.g*k,p.b*k);
}
private double combine(double b,double s,Mode m)
{
    final switch (m)
    {
        case Mode.normal: return s;
        case Mode.multiply: return b*s;
        case Mode.screen: return b+s-b*s;
        case Mode.overlay: return b<=.5 ? 2*b*s : 1-2*(1-b)*(1-s);
        case Mode.softLight:
            if (s<=.5) return b-(1-2*s)*b*(1-b);
            const d=b<=.25 ? ((16*b-12)*b+4)*b : sqrt(b);
            return b+(2*s-1)*(d-b);
        case Mode.add: return unit(b+s);
        case Mode.color: return s;
    }
}
private ushort blendChannel(double b,double s,double overlap,double onlyB,double onlyS,double both,uint a)
{
    const sum=onlyB*b+onlyS*s+both*overlap;
    return cast(ushort)(sum>=a?a:sum+.5);
}
// An isolated clip chain retains the base alpha, including antialiased edges.
Pixel compositePair(Pixel top,Pixel bottom,Mode m,bool clip=false)
{
    if (!top.a) return bottom;
    if (!bottom.a) return clip ? bottom : top;
    if (!clip && m==Mode.normal) return over(top,bottom);
    auto s=channels(top);
    const b=channels(bottom);
    if (m==Mode.color) s.setLuma(b.luma());
    const both=top.a*cast(double)bottom.a/65535.0;
    const onlyB=bottom.a-both, onlyS=clip ? 0.0 : top.a-both;
    const a=cast(ushort)(bottom.a+onlyS+.5);
    const u=channels(top);
    return Pixel(blendChannel(b.r,u.r,combine(b.r,s.r,m),onlyB,onlyS,both,a),
                 blendChannel(b.g,u.g,combine(b.g,s.g,m),onlyB,onlyS,both,a),
                 blendChannel(b.b,u.b,combine(b.b,s.b,m),onlyB,onlyS,both,a),a);
}
Pixel grade(Pixel p,ref const Finish f,uint amount=65535)
{
    if (!p.a || !amount || !f.has(Effect.grade) || (!f.light && !f.contrast && !f.saturation)) return p;
    const c=channels(p);
    const lum=c.luma(), gain=1+f.contrast*.01, sat=1+f.saturation*.01;
    const mean=(lum-.18)*gain+.18+f.light*.005;
    const x=code(mean+(c.r-lum)*sat*gain,p.a);
    const y=code(mean+(c.g-lum)*sat*gain,p.a);
    const z=code(mean+(c.b-lum)*sat*gain,p.a);
    return Pixel(mix(p.r,x,amount),mix(p.g,y,amount),mix(p.b,z,amount),p.a);
}
