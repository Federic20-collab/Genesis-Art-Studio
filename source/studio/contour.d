// SPDX-License-Identifier: 0BSD
module studio.contour;

import studio.view : Point, Page;

// Only the isolated detail test host receives the wider layout.
version (DetailProfileWide)
{
    version (DetailProfileTests) enum maxNodes = 32;
    else static assert(0, "Wide contours require the isolated detail profile.");
}
else enum maxNodes = 16;

struct Node
{
    Point anchor, incoming, outgoing;

    void shift(Point d)
    {
        anchor.x += d.x; anchor.y += d.y;
        incoming.x += d.x; incoming.y += d.y;
        outgoing.x += d.x; outgoing.y += d.y;
    }
}

private Point third(Point a, Point b)
{
    return Point((2*a.x+b.x)/3, (2*a.y+b.y)/3);
}

private double dist2(Point p, Point a, Point b)
{
    const x = b.x-a.x, y = b.y-a.y;
    const den = x*x+y*y;
    double t = den > 0 ? ((p.x-a.x)*x+(p.y-a.y)*y)/den : 0;
    t = t < 0 ? 0 : (t > 1 ? 1 : t);
    const dx = a.x+t*x-p.x, dy = a.y+t*y-p.y;
    return dx*dx+dy*dy;
}

// Absolute coordinates keep the two handles independently addressable.
struct Contour
{
    Node[maxNodes] nodes;
    int count;

    int next(int i) const nothrow { return i+1 == count ? 0 : i+1; }

    bool add(Point p)
    {
        if (count >= maxNodes) return false;
        nodes[count++] = Node(p,p,p);
        return true;
    }

    void tangent(Point p)
    {
        auto n = &nodes[count-1];
        n.outgoing = p;
        n.incoming = Point(2*n.anchor.x-p.x,2*n.anchor.y-p.y);
    }

    // Give straight edges draggable controls without changing the polygon.
    void finishCorners()
    {
        foreach (i; 0 .. count)
        {
            auto a = &nodes[i], b = &nodes[next(i)];
            if (a.outgoing == a.anchor && b.incoming == b.anchor)
            {
                a.outgoing = third(a.anchor,b.anchor);
                b.incoming = third(b.anchor,a.anchor);
            }
        }
    }

    void box(Point a, Point b, bool oval)
    {
        const x = (a.x+b.x)/2, y = (a.y+b.y)/2;
        const rx = (b.x-a.x)/2, ry = (b.y-a.y)/2;
        count = 0;
        if (!oval)
        {
            add(a);
            add(Point(b.x,a.y));
            add(b);
            add(Point(a.x,b.y));
            finishCorners();
            return;
        }
        // Four cubic quarters with axis-aligned tangents.
        enum k = 0.5522847498307936;
        count = 4;
        nodes[0] = Node(Point(x,a.y), Point(x-k*rx,a.y), Point(x+k*rx,a.y));
        nodes[1] = Node(Point(b.x,y), Point(b.x,y-k*ry), Point(b.x,y+k*ry));
        nodes[2] = Node(Point(x,b.y), Point(x+k*rx,b.y), Point(x-k*rx,b.y));
        nodes[3] = Node(Point(a.x,y), Point(a.x,y+k*ry), Point(a.x,y-k*ry));
    }

    // The radius is a percentage of the shorter side. Keep a straight
    // segment between successive quarter arcs, even on a square.
    void roundedBox(Point a, Point b, int percent)
    {
        if (percent <= 0 || percent >= 50) { box(a,b,false); return; }
        const l = a.x < b.x ? a.x : b.x, r = a.x < b.x ? b.x : a.x;
        const t = a.y < b.y ? a.y : b.y, d = a.y < b.y ? b.y : a.y;
        const radius = (r-l < d-t ? r-l : d-t)*percent/100;
        const k = radius*0.5522847498307936;
        count = 0;
        add(Point(l+radius,t)); add(Point(r-radius,t));
        add(Point(r,t+radius)); add(Point(r,d-radius));
        add(Point(r-radius,d)); add(Point(l+radius,d));
        add(Point(l,d-radius)); add(Point(l,t+radius));
        nodes[0].incoming.x -= k;
        nodes[1].outgoing.x += k;
        nodes[2].incoming.y -= k;
        nodes[3].outgoing.y += k;
        nodes[4].incoming.x += k;
        nodes[5].outgoing.x -= k;
        nodes[6].incoming.y += k;
        nodes[7].outgoing.y -= k;
        finishCorners();
    }

    // Even angles on the ellipse inscribed in the drag box. Keep the
    // cardinal vertices exact for paths that touch a page edge.
    void polygon(Point a, Point b, int sides, int inner = 100)
    {
        import core.math : sin, cos;
        count = 0;
        if (sides < 3 || sides > maxNodes || inner < 1 || inner > 100 ||
            (inner != 100 && (sides < 6 || (sides & 1)))) return;
        const x = (a.x+b.x)/2, y = (a.y+b.y)/2;
        const rx = (a.x < b.x ? b.x-a.x : a.x-b.x)/2;
        const ry = (a.y < b.y ? b.y-a.y : a.y-b.y)/2;
        foreach (i; 0 .. sides)
        {
            const angle = 6.28318530717958647692L*i/sides;
            const scale = (i & 1) ? inner/100.0 : 1.0;
            const dx = (2*i)%sides == 0 ? 0.0 : scale*cast(double)sin(angle);
            const dy = (4*i)%sides == 0 && (2*i)%sides != 0 ? 0.0 : -scale*cast(double)cos(angle);
            double px = x+rx*dx, py = y+ry*dy;
            if (dx == 1 || dx == -1) px = (dx > 0) == (a.x > b.x) ? a.x : b.x;
            if (dy == 1 || dy == -1) py = (dy > 0) == (a.y > b.y) ? a.y : b.y;
            add(Point(px,py));
        }
        finishCorners();
    }

    void closeCurve(Point a, Point h1, Point h2, Point b)
    {
        count = 2;
        nodes[0] = Node(a,third(a,b),h1);
        nodes[1] = Node(b,h2,third(b,a));
    }

    Point at(int i, double t) const
    {
        const a = &nodes[i], b = &nodes[next(i)];
        const u = 1-t;
        const w0 = u*u*u, w1 = 3*u*u*t, w2 = 3*u*t*t, w3 = t*t*t;
        return Point(w0*a.anchor.x+w1*a.outgoing.x+w2*b.incoming.x+w3*b.anchor.x,
                     w0*a.anchor.y+w1*a.outgoing.y+w2*b.incoming.y+w3*b.anchor.y);
    }

    // Keep every anchor on the sheet when translating a selected object.
    Point translation(Point d, Page page = Page.init) const
    {
        foreach (i; 0 .. count)
        {
            const p = nodes[i].anchor;
            if (p.x+d.x < 0) d.x = -p.x;
            if (p.x+d.x > page.width) d.x = page.width-p.x;
            if (p.y+d.y < 0) d.y = -p.y;
            if (p.y+d.y > page.height) d.y = page.height-p.y;
        }
        return d;
    }

    bool hit(Point point, double radius, bool solid, double zoom) const
    {
        if (count < 2) return false;
        double l = double.max, r = -double.max, top = double.max, bottom = -double.max;
        foreach (i; 0 .. count)
        {
            const n = &nodes[i];
            foreach (p; [n.anchor,n.incoming,n.outgoing])
            {
                if (p.x < l) l = p.x;
                if (p.x > r) r = p.x;
                if (p.y < top) top = p.y;
                if (p.y > bottom) bottom = p.y;
            }
        }
        if (point.x < l-radius || point.x > r+radius ||
            point.y < top-radius || point.y > bottom+radius) return false;

        // Adaptive sampling for picking only. Rendering uses exact cubic segments.
        const span = (r-l)+(bottom-top);
        int pieces = 8;
        while (pieces < 1024 && pieces*pieces < span*zoom*6) pieces *= 2;
        // The entire cubic and every sampled segment lie in its control hull.
        // Leave a small roundoff margin even for zero-radius mask tests.
        const margin = radius + 1e-8;
        const left = point.x-margin, right = point.x+margin;
        const above = point.y-margin, below = point.y+margin;
        bool inside;
        foreach (i; 0 .. count)
        {
            const a = &nodes[i], b = &nodes[next(i)];
            const p0 = a.anchor, p1 = a.outgoing, p2 = b.incoming, p3 = b.anchor;
            if ((p0.y < above && p1.y < above && p2.y < above && p3.y < above) ||
                (p0.y > below && p1.y > below && p2.y > below && p3.y > below) ||
                (p0.x < left && p1.x < left && p2.x < left && p3.x < left)) continue;
            if (p0.x > right && p1.x > right && p2.x > right && p3.x > right)
            {
                // All crossings lie on the rightward ray. Intermediate
                // crossings cancel in pairs, so only the end sides matter.
                if (solid && (p0.y > point.y) != (p3.y > point.y)) inside = !inside;
                continue;
            }
            Point prev = p0;
            foreach (j; 1 .. pieces+1)
            {
                auto p = at(i,cast(double)j/pieces);
                if (dist2(point,prev,p) <= radius*radius) return true;
                if ((prev.y > point.y) != (p.y > point.y) &&
                    point.x < prev.x+(point.y-prev.y)*(p.x-prev.x)/(p.y-prev.y))
                    inside = !inside;
                prev = p;
            }
        }
        return solid && inside;
    }
}
