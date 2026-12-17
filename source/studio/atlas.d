// SPDX-License-Identifier: 0BSD
module studio.atlas;

import studio.surface : Direction;
import core.math : sqrt;

enum Shape : uint { flat, islands, block, sphere }
enum wstring[6] faceNames=["Front"w,"Right"w,"Back"w,"Left"w,"Top"w,"Bottom"w];

private double abs(double v) { return v<0?-v:v; }
private double clamp(double v,double lo,double hi){ return v<lo?lo:v>hi?hi:v; }

struct Island
{
    int left,top,right,bottom,pad;
    bool valid() const { return pad>=0 && left+2*pad<right && top+2*pad<bottom; }
    bool overlaps(Island b) const
    {
        return left<b.right && b.left<right && top<b.bottom && b.top<bottom;
    }
    int w() const { return right-left-2*pad; }
    int h() const { return bottom-top-2*pad; }
    int u(double f) const { return left+pad+cast(int)clamp(f*w,0,w-1); }
    int v(double f) const { return top+pad+cast(int)clamp(f*h,0,h-1); }
}

struct Layout
{
    Island[6] cells;
    bool valid(int w,int h) const
    {
        foreach(i,a;cells)
        {
            if (!a.valid || a.left<0 || a.top<0 || a.right>w || a.bottom>h) return false;
            foreach(b;cells[0..i]) if (a.overlaps(b)) return false;
        }
        return true;
    }
    static Layout standard(int w,int h)
    {
        Layout q;
        const pad=w>=192 && h>=128?4:1;
        foreach(i;0..6)
            q.cells[i]=Island(i%3*w/3,i/3*h/2,(i%3+1)*w/3,(i/3+1)*h/2,pad);
        return q;
    }
}
struct Frame
{
    Direction right,up,normal;
    Direction transform(Direction n) const
    {
        return Direction(n.x*right.x+n.y*up.x+n.z*normal.x,
                         n.x*right.y+n.y*up.y+n.z*normal.y,
                         n.x*right.z+n.y*up.z+n.z*normal.z);
    }
    Direction local(Direction n) const { return Direction(right.dot(n),up.dot(n),normal.dot(n)); }
}

private enum X=Direction(1,0,0),Y=Direction(0,1,0),Z=Direction(0,0,1);
private enum NX=Direction(-1,0,0),NY=Direction(0,-1,0),NZ=Direction(0,0,-1);
// The right face deliberately mirrors U. Its tangent is positive Z so
// the correct sign cannot be inferred by a universal right-handed cross.
enum Frame[6] faces=[Frame(X,Y,Z),Frame(Z,Y,X),Frame(NX,Y,NZ),
                    Frame(Z,Y,NX),Frame(X,NZ,Y),Frame(X,Z,NY)];

struct Hit
{
    bool shown;
    int x,y;
    uint face;
    Frame local;
}

struct FaceView
{
    Island cell;
    Frame basis;
    double ox=0,oy=0,ax=0,ay=0,bx=0,by=0,det=0;
    bool visible() const {return basis.normal.z>0 && abs(det)>1e-8;}
    void uv(double x,double y,out double u,out double v) const
    {
        const a=x-ox,b=y-oy;
        u=.5+(a*by-b*bx)/det;
        v=.5+(b*ax-a*ay)/det;
    }
    void position(int x,int y,out double px,out double py) const
    {
        const u=clamp(x+.5-cell.left-cell.pad,.5,cell.w-.5)/cell.w-.5;
        const v=clamp(y+.5-cell.top-cell.pad,.5,cell.h-.5)/cell.h-.5;
        px=ox+ax*u+bx*v; py=oy+ay*u+by*v;
    }
    Island bounds(double x,double y,double radius) const
    {
        double u,v;
        uv(x,y,u,v);
        const du=radius*(abs(by)+abs(bx))/abs(det);
        const dv=radius*(abs(ay)+abs(ax))/abs(det);
        if (u+du<0 || u-du>1 || v+dv<0 || v-dv>1) return Island.init;
        const a=cell.u(u-du)-1,b=cell.u(u+du)+2,c=cell.v(v-dv)-1,d=cell.v(v+dv)+2;
        return Island(a<=cell.left+cell.pad?cell.left:a,c<=cell.top+cell.pad?cell.top:c,
                      b>=cell.right-cell.pad?cell.right:b,d>=cell.bottom-cell.pad?cell.bottom:d,0);
    }
}

// Bounded approximation in radians for the diagnostic sphere's UVs.
private double polar(double y,double x)
{
    enum pi=3.141592653589793;
    const a=abs(x),b=abs(y);
    if (!a && !b) return 0;
    const ratio=a>=b?b/a:a/b;
    const t=ratio/(1+sqrt(1+ratio*ratio));
    const t2=t*t;
    double r=2*t*(1-t2*(1.0/3-t2*(1.0/5-t2*(1.0/7-t2*(1.0/9-t2*(1.0/11-t2/13))))));
    if (b>a) r=pi/2-r;
    if (x<0) r=pi-r;
    return y<0?-r:r;
}

struct Camera
{
    Frame view;
    FaceView[6] sides;
    int width,height;
    double size=0;
    bool setup(int w,int h,uint angle)
    {
        if (angle>7 || w<12 || h<8) return false;
        const layout=Layout.standard(w,h);
        if (!layout.valid(w,h)) return false;
        width=w;height=h;
        size=w<h?w:h;
        const sx=angle&2?-.7071067811865475:.7071067811865475;
        const cz=(angle+1)&2?-.7071067811865475:.7071067811865475;
        const tilt=angle&4?-.5:.5,level=.8660254037844386;
        view=Frame(Direction(cz,0,-sx),Direction(-sx*tilt,level,-cz*tilt),
                   Direction(sx*level,tilt,cz*level));
        const radius=size*.278;
        foreach(i,ref side;sides)
        {
            side.cell=layout.cells[i];
            side.basis=Frame(view.local(faces[i].right),view.local(faces[i].up),view.local(faces[i].normal));
            const b=side.basis;
            side.ox=w*.5+radius*b.normal.x;
            side.oy=h*.5-radius*b.normal.y;
            side.ax=2*radius*b.right.x;side.ay=-2*radius*b.right.y;
            side.bx=-2*radius*b.up.x;side.by=2*radius*b.up.y;
            side.det=side.ax*side.by-side.ay*side.bx;
        }
        return true;
    }
    Hit block(double x,double y) const
    {
        foreach(i,ref side;sides)
        {
            if (!side.visible) continue;
            double u,v;
            side.uv(x,y,u,v);
            if (u>=-1e-9 && v>=-1e-9 && u<=1+1e-9 && v<=1+1e-9)
                return Hit(true,side.cell.u(u),side.cell.v(v),cast(uint)i,side.basis);
        }
        return Hit.init;
    }
    Hit sphere(double x,double y) const
    {
        enum pi=3.141592653589793;
        const a=(x-width*.5)/(size*.454),b=(height*.5-y)/(size*.454);
        if (a*a+b*b>1) return Hit.init;
        const n=Direction(a,b,sqrt(1-a*a-b*b));
        const p=view.transform(n);
        const length=sqrt(p.x*p.x+p.z*p.z);
        const t=length>1e-8?Direction(p.z/length,0,-p.x/length):X;
        const up=Direction(p.y*t.z,length,-p.y*t.x);
        const u=periodicColumn(.5+polar(p.x,p.z)/(2*pi),width);
        const v=cast(int)clamp((.5-polar(p.y,length)/pi)*height,0,height-1);
        return Hit(true,u,v,6,Frame(view.local(t),view.local(up),n));
    }
    private static int periodicColumn(double u,int width)
    {
        const x=cast(int)(u*width);
        return x<0?width-1:x>=width?0:x;
    }
}
