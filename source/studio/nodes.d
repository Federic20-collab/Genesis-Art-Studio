// SPDX-License-Identifier: 0BSD
module studio.nodes;

import studio.contour;
import studio.curves;
import studio.view;

enum NodeOp { none, split, smooth, corner, straighten, remove }
enum PointKind { anchor, incoming, outgoing }
enum HandleLink { independent, aligned, mirrored }

struct NodeHit
{
    int index = -1;
    double t = 0;
    bool vertex;
    PointKind kind;
}

private bool validControl(Point p) nothrow
{
    return p.x >= -1e8 && p.x <= 1e8 && p.y >= -1e8 && p.y <= 1e8;
}

// Translate the adjacent controls with the anchor. Validate before mutating
// so a legal endpoint cannot leave a handle outside the document format.
bool positionAnchor(ref Stroke s, int index, Point target, Page page) nothrow
{
    if (index < 0 || index >= (s.closed() ? s.loop.count : 2) ||
        !(target.x >= 0 && target.y >= 0 && target.x <= page.width && target.y <= page.height)) return false;
    if (s.closed())
    {
        auto n = &s.loop.nodes[index];
        const delta = minus(target,n.anchor);
        const first = plus(n.incoming,delta), last = plus(n.outgoing,delta);
        if (!validControl(first) || !validControl(last)) return false;
        n.anchor = target;
        n.incoming = first;
        n.outgoing = last;
    }
    else
    {
        auto anchor = index ? &s.b : &s.a;
        auto handle = index ? &s.h2 : &s.h1;
        const next = plus(*handle,minus(target,*anchor));
        if (!validControl(next)) return false;
        *anchor = target;
        *handle = next;
    }
    return true;
}

private Point mix(Point a, Point b, double t)
{
    return plus(times(a,1-t),times(b,t));
}

private struct Cubic
{
    Point a,b,c,d;

    void divide(double t, out Point left, out Node middle, out Point right) const
    {
        left = mix(a,b,t);
        const mid = mix(b,c,t);
        right = mix(c,d,t);
        middle.incoming = mix(left,mid,t);
        middle.outgoing = mix(mid,right,t);
        middle.anchor = mix(middle.incoming,middle.outgoing,t);
    }

    bool outside(Point p, double radius) const
    {
        return (a.x < p.x-radius && b.x < p.x-radius && c.x < p.x-radius && d.x < p.x-radius) ||
               (a.y < p.y-radius && b.y < p.y-radius && c.y < p.y-radius && d.y < p.y-radius) ||
               (a.x > p.x+radius && b.x > p.x+radius && c.x > p.x+radius && d.x > p.x+radius) ||
               (a.y > p.y+radius && b.y > p.y+radius && c.y > p.y+radius && d.y > p.y+radius);
    }
}

private Cubic segment(ref const Contour path, int i)
{
    const a = &path.nodes[i], b = &path.nodes[path.next(i)];
    return Cubic(a.anchor,a.outgoing,b.incoming,b.anchor);
}

// A minimum of squared distance in an edge's interior is a root of
// (B(t)-p) dot B'(t). Subdivide its five-degree Bernstein polynomial,
// discarding intervals where the coefficients are all of one sign.
private struct Search
{
    Point p;
    int index;
    NodeHit best;
    double distance2 = 0;

    void consider(ref const Contour path, double t)
    {
        const d = minus(path.at(index,t),p);
        const v = dot(d,d);
        if (v >= distance2) return;
        best = NodeHit(index,t,false);
        distance2 = v;
    }

    void roots(ref const Contour path, ref const double[6] coeff, double lo, double hi, int depth)
    {
        bool positive, negative;
        foreach (x; coeff)
        {
            if (x > 0) positive = true;
            if (x < 0) negative = true;
        }
        if (!positive || !negative) return;
        const t = (lo+hi)*0.5;
        if (!depth) { consider(path,t); return; }
        double[6] left = void, right = void, row = coeff;
        left[0] = row[0];
        right[5] = row[5];
        foreach (i; 1 .. 6)
        {
            foreach (k; 0 .. 6-i) row[k] = (row[k]+row[k+1])*0.5;
            left[i] = row[0];
            right[5-i] = row[5-i];
        }
        // A root on the subdivision boundary can disappear from both
        // open halves. Compare only settled candidates to avoid rounding
        // ties between the minimum and a nearby intermediate sample.
        if (left[5] == 0) consider(path,t);
        if (distance2 == 0) return;
        roots(path,left,lo,t,depth-1);
        roots(path,right,t,hi,depth-1);
    }

    void edge(ref const Contour path, int i, double radius)
    {
        const s = segment(path,i);
        if (s.outside(p,radius)) return;
        index = i;
        const a = minus(s.a,p), b = minus(s.b,p), c = minus(s.c,p), d = minus(s.d,p);
        const u = minus(s.b,s.a), v = minus(s.c,s.b), w = minus(s.d,s.c);
        const double[6] k = [
            dot(a,u),
            (2*dot(a,v)+3*dot(b,u))/5,
            (dot(a,w)+6*dot(b,v)+3*dot(c,u))/10,
            (3*dot(b,w)+6*dot(c,v)+dot(d,u))/10,
            (3*dot(c,w)+2*dot(d,v))/5,
            dot(d,w)
        ];
        roots(path,k,0,1,39);
    }
}

// Vertices take priority within the same pick radius as the editor grips.
NodeHit locate(ref const Contour path, Point p, double radius)
{
    if (path.count < 2 || !(radius > 0)) return NodeHit.init;
    Search search;
    search.p = p;
    search.distance2 = radius*radius;
    foreach (i; 0 .. path.count)
    {
        const d = minus(path.nodes[i].anchor,p);
        const value = dot(d,d);
        if (value >= search.distance2) continue;
        search.best = NodeHit(i,0,true);
        search.distance2 = value;
    }
    if (!search.best.vertex)
        foreach (i; 0 .. path.count) search.edge(path,i,radius);
    return search.best;
}

// Use the same nearest-point search for a single open cubic, without
// introducing a closing segment that could grab the wrong side of a bend.
NodeHit locateEdge(ref const Stroke s, Point p, double radius)
{
    if (s.closed()) return locate(s.loop,p,radius);
    if (!(radius > 0) || length(minus(p,s.a)) < radius || length(minus(p,s.b)) < radius)
        return NodeHit.init;
    Contour path;
    path.count = 2;
    path.nodes[0] = Node(s.a,s.a,s.h1);
    path.nodes[1] = Node(s.b,s.h2,s.b);
    Search search;
    search.p = p;
    search.distance2 = radius*radius;
    search.edge(path,0,radius);
    return search.best;
}

// Keep the endpoints fixed. Of the control displacements that produce the
// requested offset at t, use the pair with the least total squared movement.
bool bendEdge(ref Stroke s, int index, double t, Point delta)
{
    if (!(t > 0 && t < 1) || index < 0 || index >= (s.closed() ? s.loop.count : 1)) return false;
    auto first = s.closed() ? &s.loop.nodes[index].outgoing : &s.h1;
    auto last = s.closed() ? &s.loop.nodes[s.loop.next(index)].incoming : &s.h2;
    const u = 1-t;
    const a = 3*u*u*t, b = 3*u*t*t;
    const weight = a*a+b*b;
    if (!(weight > 0)) return false;
    const p = plus(*first,times(delta,a/weight)), q = plus(*last,times(delta,b/weight));
    if (!validControl(p) || !validControl(q)) return false;
    *first = p;
    *last = q;
    return true;
}

private bool splitEdge(ref Contour path, int i, double t, Page page)
{
    if (path.count == maxNodes || !(t > 0 && t < 1)) return false;
    const c = segment(path,i);
    Point left,right;
    Node middle;
    c.divide(t,left,middle,right);
    if (!inPage(middle.anchor,page) || length(minus(middle.anchor,c.a)) < 1e-7 ||
        length(minus(middle.anchor,c.d)) < 1e-7) return false;
    path.nodes[i].outgoing = left;
    path.nodes[path.next(i)].incoming = right;
    for (int j = path.count; j > i+1; --j) path.nodes[j] = path.nodes[j-1];
    path.nodes[i+1] = middle;
    ++path.count;
    return true;
}

private bool near(Point a, Point b)
{
    const v = minus(a,b);
    return dot(v,v) <= 1e-12;
}

// If these two edges still describe the same subdivided cubic, recover
// its outer controls. Otherwise just connect the neighbors with their
// current tangents. Undo always restores the full original contour.
private void rejoin(ref Node a, ref const Node n, ref Node b)
{
    const l = length(minus(n.anchor,n.incoming)), r = length(minus(n.outgoing,n.anchor));
    if (l <= 1e-9 || r <= 1e-9) return;
    const t = l/(l+r);
    const first = mix(a.anchor,a.outgoing,1/t);
    const last = mix(b.anchor,b.incoming,1/(1-t));
    if (!validControl(first) || !validControl(last)) return;
    const combined = Cubic(a.anchor,first,last,b.anchor);
    Point x,y;
    Node check;
    combined.divide(t,x,check,y);
    if (near(x,a.outgoing) && near(y,b.incoming) && near(n.anchor,check.anchor) &&
        near(n.incoming,check.incoming) && near(n.outgoing,check.outgoing))
    {
        a.outgoing = first;
        b.incoming = last;
    }
}

bool refine(ref Contour path, NodeOp op, int i, double t = 0, Page page = Page.init)
{
    if (path.count < 2 || i < 0 || i >= path.count) return false;
    auto n = &path.nodes[i], a = &path.nodes[i ? i-1 : path.count-1], b = &path.nodes[path.next(i)];
    final switch (op)
    {
        case NodeOp.none: return false;
        case NodeOp.split: return splitEdge(path,i,t,page);
        case NodeOp.remove:
            if (path.count <= 2) return false;
            rejoin(*a,*n,*b);
            --path.count;
            foreach (k; i .. path.count) path.nodes[k] = path.nodes[k+1];
            path.nodes[path.count] = Node.init;
            break;
        case NodeOp.corner:
            n.incoming = mix(n.anchor,a.anchor,1.0/3);
            n.outgoing = mix(n.anchor,b.anchor,1.0/3);
            break;
        case NodeOp.straighten:
            n.outgoing = mix(n.anchor,b.anchor,1.0/3);
            b.incoming = mix(b.anchor,n.anchor,1.0/3);
            break;
        case NodeOp.smooth:
            auto v = minus(b.anchor,a.anchor);
            if (length(v) < 1e-9) v = minus(n.outgoing,n.incoming);
            const size = length(v);
            if (size < 1e-9) return false;
            const prev = length(minus(n.anchor,a.anchor)), next = length(minus(n.anchor,b.anchor));
            if (prev < 1e-9 || next < 1e-9) return false;
            n.incoming = minus(n.anchor,times(v,prev/(3*size)));
            n.outgoing = plus(n.anchor,times(v,next/(3*size)));
            break;
    }
    return true;
}

// Check the partner on a copy before accepting either handle.
bool positionHandle(ref Stroke s, int index, PointKind kind, Point target, HandleLink link) nothrow
{
    if (!validControl(target) || index < 0 || index >= (s.closed() ? s.loop.count : 2) ||
        (kind != PointKind.incoming && kind != PointKind.outgoing) || link > HandleLink.max) return false;
    const outgoing = kind == PointKind.outgoing;
    if (!s.closed())
    {
        if (link != HandleLink.independent || outgoing != (index == 0)) return false;
        if (outgoing) s.h1 = target;
        else s.h2 = target;
        return true;
    }
    auto n = s.loop.nodes[index];
    if (outgoing) n.outgoing = target;
    else n.incoming = target;
    if (link != HandleLink.independent && !couple(n,outgoing,link == HandleLink.mirrored)) return false;
    s.loop.nodes[index] = n;
    return true;
}

// Coupling lasts for one edit. No implicit constraints enter the file.
bool couple(ref Node n, bool outgoing, bool mirror) nothrow
{
    auto fixedHandle = outgoing ? &n.incoming : &n.outgoing;
    const v = minus(outgoing ? n.outgoing : n.incoming,n.anchor);
    const size = length(v);
    if (!mirror && size < 1e-10) return false;
    const amount = mirror ? 1 : length(minus(*fixedHandle,n.anchor))/size;
    const p = minus(n.anchor,times(v,amount));
    if (!validControl(p)) return false;
    *fixedHandle = p;
    return true;
}
