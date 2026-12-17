// SPDX-License-Identifier: 0BSD
module studio.surface;

import core.math : sqrt;

int periodic(int coordinate,int extent)
{
    const v=coordinate%extent;
    return v<0?v+extent:v;
}

// Physical dimensions are independent of pixel resolution. Heights use
// unsigned 16-bit integers. Values below zeroLevel represent depressions.
enum SurfaceFlag : uint { repeat=1, flipGreen=2 }
struct Material
{
    uint flags, widthMm=1000, reliefUm=10000, zeroLevel=32768, links;
    ushort[6] values=[49151,26214,0,0,65535,0];

    bool valid() const
    {
        return flags<4 && widthMm>=1 && widthMm<=10000000 && reliefUm<=100000000 &&
            zeroLevel<=65535 && links<64;
    }
    bool wraps() const { return (flags&SurfaceFlag.repeat)!=0; }
    double texelsPerMeter(int width) const { return 1000.0*width/widthMm; }
    double heightMm(uint value) const
    {
        return (cast(int)value-cast(int)zeroLevel)*cast(double)reliefUm/65535000;
    }
    double slope(int width) const { return reliefUm*cast(double)width/(2000.0*65535*widthMm); }
}

struct Direction
{
    double x=0,y=0,z=1;

    Direction normalized() const
    {
        const d=sqrt(x*x+y*y+z*z);
        return d>0 ? Direction(x/d,y/d,z/d) : Direction.init;
    }

    // Tangent x points right. Tangent y points up. Texture rows run down.
    // Code zero releases a painted component to the height derivative.
    static Direction fromSlopes(double sx,double sy,uint nx=0,uint ny=0)
    {
        auto n=Direction(-sx,sy,1).normalized;
        if (!nx && !ny) return n;
        if (nx) n.x=(cast(int)nx-32768)/32767.0;
        if (ny) n.y=(cast(int)ny-32768)/32767.0;
        const z2=1-n.x*n.x-n.y*n.y;
        n.z=z2>0?sqrt(z2):0;
        return n.normalized;
    }
    uint encoded(bool greenDown=false) const
    {
        const g=greenDown?-y:y;
        return 0xff000000u|(cast(uint)(128+x*127+.5)<<16)|
               (cast(uint)(128+g*127+.5)<<8)|cast(uint)(128+z*127+.5);
    }
    double dot(Direction v) const { return x*v.x+y*v.y+z*v.z; }
}
Direction lightAt(uint index)
{
    enum double[8] a=[.75,.53,0,-.53,-.75,-.53,0,.53];
    return Direction(a[index&7],a[(index+6)&7],.66).normalized;
}
