// SPDX-License-Identifier: 0BSD
module studio.pose;

import core.math : sqrt, cos;
import studio.curves : minus, plus, times, dot, length;
import studio.view : Page, Point, View, FigureGuides, Landmarks;

// Left and right refer to the displayed page. Parent slots always precede
// children. Elbows own wrists and knees own ankles, never the opposite limb.
enum Joint : int
{
    pelvis, waist, neck, head,
    leftShoulder, leftElbow, leftWrist, rightShoulder, rightElbow, rightWrist,
    leftHip, leftKnee, leftAnkle, rightHip, rightKnee, rightAnkle
}
enum jointCount = Joint.max+1;
immutable string[jointCount] jointKeys = [
    "pelvis", "waist", "neck", "head",
    "left-shoulder", "left-elbow", "left-wrist", "right-shoulder", "right-elbow", "right-wrist",
    "left-hip", "left-knee", "left-ankle", "right-hip", "right-knee", "right-ankle"
];
immutable wstring[jointCount] jointNames = [
    "Pelvis"w, "Waist"w, "Neck"w, "Head"w,
    "Left shoulder"w, "Left elbow"w, "Left wrist"w, "Right shoulder"w, "Right elbow"w, "Right wrist"w,
    "Left hip"w, "Left knee"w, "Left ankle"w, "Right hip"w, "Right knee"w, "Right ankle"w
];
immutable int[jointCount] parentJoint = [-1,0,1,2, 2,4,5, 2,7,8, 0,10,11, 0,13,14];

bool follows(int child, int root) nothrow
{
    if (root < 0 || child >= jointCount) return false;
    for (int i = child; i >= root; i = parentJoint[i]) if (i == root) return true;
    return false;
}

// Fixed page fractions keep layouts independent of DPI, zoom and canvas
// resolution. Even at 8192 px one unit is less than a hundredth of a pixel.
enum poseUnit = 1_000_000;
struct JointPoint
{
    int x, y;

    static JointPoint fromPage(Page page, Point p)
    {
        return JointPoint(cast(int)(p.x*poseUnit/page.width+0.5),
                          cast(int)(p.y*poseUnit/page.height+0.5));
    }

    Point pixels(Page page) const
    {
        return Point(x*cast(double)page.width/poseUnit,y*cast(double)page.height/poseUnit);
    }

    bool valid() const { return x >= 0 && x <= poseUnit && y >= 0 && y <= poseUnit; }
}

// Keep the legacy 16-point tree intact. Optional guide handles follow it
// in Tab order. The horizontal floor is independent of every ankle.
enum FootAction : int
{
    add, remove, plantLeft, liftLeft, plantRight, liftRight,
    leftHeel, leftToe, rightHeel, rightToe, floor
}
immutable string[FootAction.max+1] footKeys = [
    "add","remove","plant-left","lift-left","plant-right","lift-right",
    "left-heel","left-toe","right-heel","right-toe","floor"
];
enum floorHandle = jointCount+4;
immutable wstring[5] footNames = ["Left heel"w,"Left toe"w,"Right heel"w,"Right toe"w,"Floor"w];
enum Contact : int { air, heel, toe, sole, below }
immutable string[5] contactKeys = ["air","heel","toe","sole","below"];
immutable wstring[5] contactNames = ["air"w,"heel"w,"toe"w,"sole"w,"below"w];

struct Support
{
    Contact[2] feet;
    int first = poseUnit, last = -1;
    bool present() const { return last >= first; }
    bool contains(int x) const { return present && x >= first && x <= last; }
}

struct FootGuide
{
    bool present;
    int floor;
    JointPoint[4] marks;
    Shoes shoes;

    int level(int side) const { return floor+shoes.settings[side][3]*1000; }

    int roll(int side, Page page) const
    {
        const delta = minus(marks[side*2+1].pixels(page),marks[side*2].pixels(page));
        if (!delta.y) return 0;
        const span = length(delta);
        const across = (delta.x < 0 ? -delta.x : delta.x)/span;
        int low, high = 90;
        while (low < high)
        {
            const mid = (low+high)/2;
            if (across >= angleCos(mid+0.5)) high = mid;
            else low = mid+1;
        }
        return delta.y < 0 ? -low : low;
    }

    bool valid() const
    {
        if (!present) return this == FootGuide.init;
        if (floor < 0 || floor > poseUnit || !shoes.valid(floor)) return false;
        foreach (p; marks) if (!p.valid) return false;
        return true;
    }

    Support support() const
    {
        Support result;
        if (!present) return result;
        foreach (side; 0 .. 2)
        {
            const heel = marks[2*side], toe = marks[2*side+1];
            const levelY = level(side);
            // A sole passing through the floor cannot be trusted as support.
            if (heel.y > levelY || toe.y > levelY)
            {
                result.feet[side] = Contact.below;
                continue;
            }
            result.feet[side] = heel.y == levelY ? (toe.y == levelY ? Contact.sole : Contact.heel) :
                                toe.y == levelY ? Contact.toe : Contact.air;
            foreach (p; marks[2*side .. 2*side+2]) if (p.y == levelY)
            {
                if (p.x < result.first) result.first = p.x;
                if (p.x > result.last) result.last = p.x;
            }
        }
        return result;
    }

    // Only called on a temporary pose. Reject the entire edit at an edge.
    bool translate(int side, int dx, int dy)
    {
        foreach (ref p; marks[side*2 .. side*2+2])
        {
            p.x += dx;
            p.y += dy;
            if (!p.valid) return false;
        }
        return true;
    }

    bool place(int index, Page page, Point target, bool pair)
    {
        if (!present || index < 0 || index > 4 || !(target.y >= 0 && target.y <= page.height)) return false;
        if (index == 4)
        {
            const line = JointPoint.fromPage(page,Point(0,target.y)).y;
            if (!shoes.valid(line)) return false;
            floor = line;
            return true;
        }
        if (!(target.x >= 0 && target.x <= page.width)) return false;
        const dest = JointPoint.fromPage(page,target);
        if (pair) return translate(index/2,dest.x-marks[index].x,dest.y-marks[index].y);
        marks[index] = dest;
        return true;
    }
}

enum Measure : int { shoulders, hips, torso }
enum measureCount = Measure.max+1;
immutable string[measureCount] measureKeys = ["shoulders","hips","torso"];
immutable wstring[measureCount] measureNames = ["Shoulders"w,"Hips"w,"Torso"w];
private immutable int[measureCount] starts = [Joint.leftShoulder,Joint.leftHip,Joint.pelvis];
private immutable int[measureCount] ends = [Joint.rightShoulder,Joint.rightHip,Joint.neck];

enum FormField : int { width, height, depth, turn }
enum fieldCount = FormField.max+1;
immutable string[2] formKeys = ["ribs","pelvis"];
immutable string[fieldCount] fieldKeys = ["width","height","depth","turn"];
immutable wstring[fieldCount] fieldNames = ["Width","Height","Depth","Turn"];
immutable int[fieldCount] formMin = [40,10,10,-60], formMax = [160,80,100,60];

enum PalmField : int { angle, width, length, wrist }
enum palmCount = PalmField.max+1;
immutable string[2] palmKeys = ["left","right"];
immutable string[palmCount] palmFields = ["angle","width","length","wrist"];
immutable wstring[palmCount] palmNames = ["Angle","Width","Length","Wrist"];
immutable int[palmCount] palmMin = [-90,15,20,30], palmMax = [90,65,75,100];

enum fingerCount = 4;
enum baseGap = 10;
immutable string[5] baseFields = ["index","middle","ring","little","flip"];
immutable wstring[fingerCount] fingerNames = ["Index","Middle","Ring","Little"];
immutable int[5] baseMin = [5,15,25,35,0], baseMax = [65,75,85,95,1];

immutable string[8] fingerFields = ["indexLength","middleLength","ringLength","littleLength",
                                    "indexSpread","middleSpread","ringSpread","littleSpread"];
immutable int[8] fingerMin = [25,25,25,25,-40,-40,-40,-40];
immutable int[8] fingerMax = [150,150,150,150,40,40,40,40];

immutable string[8] fingerBendFields = ["indexNear","middleNear","ringNear","littleNear",
                                        "indexFar","middleFar","ringFar","littleFar"];
immutable int[8] fingerBendMin = [-90,-90,-90,-90,-65,-65,-65,-65];
immutable int[8] fingerBendMax = [90,90,90,90,65,65,65,65];

private mixin template FingerRows(string marker, alias low, alias high)
{
    void writeTo(W)(ref W w, char separator) const
    {
        w.put(separator); w.add(marker);
        foreach (side, ref row; settings)
        {
            w.put(separator); w.add(palmKeys[side]);
            foreach (n; row)
            {
                w.put(' ');
                if (n < 0) w.put('-');
                w.number(cast(uint)(n < 0 ? -n : n));
            }
        }
    }

    bool readFrom(R)(ref R r)
    {
        if (!r.take(marker)) return false;
        typeof(this) next;
        next.present = true;
        foreach (side, ref row; next.settings)
        {
            if (!r.take(palmKeys[side])) return false;
            foreach (i, ref n; row)
            {
                const v = r.decimal();
                if (r.failed || !(v >= low[i] && v <= high[i]) || cast(int)v != v) return false;
                n = cast(int)v;
            }
        }
        this = next;
        return true;
    }
}

immutable string[5] thumbFields = ["root","length","angle","bend","pinch"];
immutable wstring[4] thumbNames = ["Root","Length","Angle","Bend"];
immutable int[5] thumbMin = [10,40,-100,-90,0], thumbMax = [85,175,60,110,1];

// Hand dimensions are percentages. Store only the controls, never the projected curves.
immutable string[8] shapeFields = ["arc","taper","flare","thumbWidth","indexWidth","middleWidth","ringWidth","littleWidth"];
immutable wstring[4] shapeNames = ["Arc","Taper","Flare","Thumb"];
immutable int[8] shapeMin = [0,40,0,8,8,8,8,8], shapeMax = [30,100,60,38,32,32,32,32];

// Grip and shoe records are optional. A neutral pair collapses back
// to the original layout without changing the enclosing guide.
immutable string[9] contactFields = ["order","tilt","gap","slide","height","toe","sole","depth","roll"];
immutable wstring[9] contactLabels = ["Order","Tilt","Gap","Slide","Height","Toe","Sole","Depth","Roll"];
immutable int[9] contactMin = [0,-80,2,-60,0,8,2,-200,-60];
immutable int[9] contactMax = [2,80,40,60,85,32,12,200,60];

struct ContactEdit
{
    uint mask;
    int[9] values;

    bool put(int field, int value)
    {
        if (field < 0 || field >= 9 || (mask & (1u<<field)) ||
            value < contactMin[field] || value > contactMax[field]) return false;
        mask |= 1u<<field;
        values[field] = value;
        return true;
    }
}

struct CardGrip
{
    bool present;
    int[4][2] settings = [[0,0,12,0],[0,0,12,0]];
    mixin FingerRows!("grip",contactMin,contactMax);
    bool valid() const
    {
        if (present != (settings != CardGrip.init.settings)) return false;
        foreach (row; settings)
            foreach (i,n; row) if (n < contactMin[i] || n > contactMax[i]) return false;
        return true;
    }
}

struct Shoes
{
    bool present;
    int[4][2] settings = [[0,16,5,0],[0,16,5,0]];
    static immutable int[4] low = [0,8,2,-200], high = [85,32,12,200];
    mixin FingerRows!("shoes",low,high);
    bool valid(int floor) const
    {
        if (present != (settings != Shoes.init.settings)) return false;
        foreach (row; settings)
        {
            foreach (i,n; row) if (n < low[i] || n > high[i]) return false;
            if (row[0] && row[0] < 20) return false;
            const y = floor+row[3]*1000;
            if (y < 0 || y > poseUnit) return false;
        }
        return true;
    }
}

struct Card
{
    int order;
    Point index, thumb;
    Point[4] corners;
    // The projected thickness is measured along the rotated palm axis.
    // Leave room beyond both pads so even a short slide remains on the card.
    void project(Point tip, Point forward, bool reverse, double span, ref const int[4] row)
    {
        order = row[0];
        index = tip;
        const sign = reverse ? -1 : 1;
        const c = angleCos(row[1]), s = row[1] ? sign*angleCos(90-row[1]) : 0;
        const normal = Point(-forward.x*c+forward.y*s,-forward.x*s-forward.y*c);
        const along = Point(-normal.y*sign,normal.x*sign);
        const step = times(normal,span*row[2]/100);
        thumb = plus(plus(index,step),times(along,span*row[3]/100));
        // Extend the lip past each target to show the occluded pad.
        const lip = minus(index,times(step,0.35));
        corners[0] = plus(lip,times(along,-0.83*span));
        corners[1] = plus(lip,times(along,1.35*span));
        corners[2] = plus(corners[1],times(step,1.70));
        corners[3] = plus(corners[0],times(step,1.70));
    }

    // Clip a sampled rear contour against the projected card in local
    // coordinates, returning only the interval covered by the prop.
    bool covered(Point a, Point b, out double enter, out double leave) const
    {
        enter = 0;
        leave = 1;
        foreach (i; [1,3])
        {
            const axis = minus(corners[i],corners[0]);
            const extent = dot(axis,axis);
            const start = dot(minus(a,corners[0]),axis);
            const delta = dot(minus(b,a),axis);
            if (delta == 0)
            {
                if (start < 0 || start > extent) return false;
                continue;
            }
            const near = ((delta > 0 ? 0 : extent)-start)/delta;
            const far = ((delta > 0 ? extent : 0)-start)/delta;
            if (near > enter) enter = near;
            if (far < leave) leave = far;
            if (leave <= enter) return false;
        }
        return true;
    }
}

struct ShoeProfile
{
    bool present, inverted;
    double span = 0, clearance = 0;
    Point[10] edge;
    Point[2] welt;
    void project(Point heel, Point toe, Point ankle, ref const int[4] row)
    {
        const d = minus(toe,heel);
        span = length(d);
        if (!row[0] || !span || !d.x) return;
        const sign = d.x < 0 ? -1 : 1;
        const up = Point(d.y*sign,-d.x*sign);
        const offset = minus(ankle,heel);
        clearance = dot(up,offset)/span;
        const x = dot(d,offset)/(span*span);
        inverted = clearance <= 0 || x < -0.1 || x > 0.65;
        const center = x < 0.14 ? 0.14 : x > 0.46 ? 0.46 : x;
        const cuff = row[0]/100.0;
        const rim = row[2]/100.0;
        const cap = row[1]/100.0+rim;
        Point local(double u,double v) { return plus(heel,plus(times(d,u),times(up,v))); }
        // Keep the collar open at the ankle. Keep the sole on its two marks.
        edge = [local(center-0.125,cuff),local(0.01,0.64*cuff),local(-0.02,rim),
                heel,toe,local(1.02,rim),local(0.98,cap*0.83),local(0.82,cap),
                local(center+0.20,cap*0.54+cuff*0.46),local(center+0.125,cuff)];
        welt = [edge[2],edge[5]];
        present = true;
    }
}

struct HandShape
{
    CardGrip grip;
    bool present;
    int[8][2] settings = [[14,68,24,24,20,21,19,16],[14,68,24,24,20,21,19,16]];

    bool valid() const
    {
        if (!present) return this == HandShape.init;
        if (!grip.valid()) return false;
        foreach (row; settings)
            foreach (i,n; row) if (n < shapeMin[i] || n > shapeMax[i]) return false;
        return true;
    }

    // The crown sits at 40% of the bar measured from the index edge.
    double rise(int side, int position, double palmLength) const
    {
        if (!present) return 0;
        const t = (position-40)/60.0;
        return palmLength*settings[side][0]/100.0*(1-t*t);
    }

    mixin FingerRows!("hand-shape",shapeMin,shapeMax);
}

struct ThumbGuides
{
    HandShape shape;
    bool present;
    // Root along the index edge, length relative to palm length, then
    // two free angles and the optional index-tip constraint.
    int[5][2] settings = [[45,105,-55,30,0],[45,105,-55,30,0]];

    bool valid() const
    {
        if (!present) return this == ThumbGuides.init;
        if (!shape.valid()) return false;
        foreach (row; settings)
            foreach (i,n; row) if (n < thumbMin[i] || n > thumbMax[i]) return false;
        return true;
    }

    mixin FingerRows!("thumbs",thumbMin,thumbMax);
}

struct ThumbProjection
{
    bool present, pinching, contact;
    Point root, joint, tip;
    double gap = 0;

    void project(ref const int[5] row, bool reverse, Point start, Point edge,
                 Point forward, double palmLength, Point target)
    {
        present = true;
        pinching = row[4] != 0;
        root = plus(start,times(minus(edge,start),row[0]/100.0));
        const total = palmLength*row[1]/100.0;
        const first = total*0.55, second = total-first;
        const sign = reverse ? -1 : 1;
        if (pinching)
        {
            // Intersect two circles at the joint. Pick the outside
            // solution in hand space, clamping reach without stretching.
            const v = minus(target,root);
            const reach = length(v);
            const axis = reach > 0 ? times(v,1/reach) : forward;
            const minimum = first-second;
            if (reach >= total || reach <= minimum)
            {
                joint = plus(root,times(axis,first));
                tip = plus(root,times(axis,reach >= total ? total : minimum));
            }
            else
            {
                const x = (first*first-second*second+reach*reach)/(2*reach);
                const y2 = first*first-x*x;
                joint = plus(plus(root,times(axis,x)),times(Point(axis.y,-axis.x),sign*sqrt(y2 > 0 ? y2 : 0)));
                tip = target;
            }
        }
        else
        {
            Point segment(int degrees, double span)
            {
                const lateral = Point(-forward.y,forward.x);
                return plus(times(forward,span*angleCos(degrees)),
                            times(lateral,sign*span*(degrees ? angleCos(90-degrees) : 0)));
            }
            joint = plus(root,segment(row[2],first));
            tip = plus(joint,segment(row[2]+row[3],second));
        }
        gap = length(minus(target,tip));
        contact = gap < 1e-8;
        if (contact) { gap = 0; tip = target; }
    }
}

struct FingerBends
{
    bool present;
    int[8][2] settings;

    bool valid() const
    {
        if (!present) return this == FingerBends.init;
        foreach (row; settings)
            foreach (i,n; row) if (n < fingerBendMin[i] || n > fingerBendMax[i]) return false;
        return true;
    }

    mixin FingerRows!("finger-bends",fingerBendMin,fingerBendMax);
}

// Test finite segments, including collinear overlap and endpoint contact.
private bool fingerContact(Point a, Point b, Point c, Point d)
{
    enum eps = 1e-8;
    static bool apart(double a, double b, double c, double d)
    {
        return (a < b ? b : a)+eps < (c < d ? c : d) ||
               (c < d ? d : c)+eps < (a < b ? a : b);
    }
    static int orientation(Point a, Point b, Point p)
    {
        const v = (b.x-a.x)*(p.y-a.y)-(b.y-a.y)*(p.x-a.x);
        return v > eps ? 1 : v < -eps ? -1 : 0;
    }
    if (apart(a.x,b.x,c.x,d.x) || apart(a.y,b.y,c.y,d.y)) return false;
    return orientation(a,b,c)*orientation(a,b,d) <= 0 &&
           orientation(c,d,a)*orientation(c,d,b) <= 0;
}

struct FingerGuides
{
    bool present;
    // Length as percent of palm length, then signed degrees toward
    // the little-finger side. Handedness is applied only at projection.
    int[8][2] settings = [[82,92,85,66,-7,-1,4,12],[82,92,85,66,-7,-1,4,12]];
    FingerBends bends;
    ThumbGuides thumbs;

    private static Point segment(int angle, double span)
    {
        return Point(angle ? span*angleCos(90-angle) : 0,span*angleCos(angle));
    }

    // Work in the palm frame. Each signed turn is relative to the
    // preceding segment. Keep exact straight tips when both turns are zero.
    Point[4] chain(int side, int finger, int palmLength) const
    {
        const a = settings[side][finger+fingerCount];
        const span = settings[side][finger]*palmLength/100.0;
        const b = a+bends.settings[side][finger];
        const c = b+bends.settings[side][finger+fingerCount];
        Point[4] path;
        path[1] = segment(a,span*0.45);
        path[2] = plus(path[1],segment(b,span*0.32));
        path[3] = a == b && b == c ? segment(a,span) : plus(path[2],segment(c,span*0.23));
        return path;
    }

    private bool chainOrder(int side, int width, int length, ref const int[5] positions, bool bent, bool curved) const
    {
        Point[4][fingerCount] paths = void;
        foreach (i; 0 .. fingerCount)
        {
            ref path = paths[i];
            if (bent) path = chain(side,i,length);
            else
            {
                const end = offset(side,i,length);
                path = [Point.init,times(end,0.45),times(end,0.77),end];
            }
            const rise = curved ? thumbs.shape.rise(side,positions[i],length) : 0;
            foreach (k, ref p; path)
            {
                if (k && p.y <= 1e-8) return false;
                p.x += positions[i]*width/100.0;
                p.y += rise;
            }
            if (fingerContact(path[0],path[1],path[2],path[3])) return false;
            foreach (j; 0 .. i)
            {
                if (path[3].x-paths[j][3].x <= 1e-8) return false;
                foreach (u; 0 .. 3)
                foreach (v; 0 .. 3)
                    if (fingerContact(path[u],path[u+1],paths[j][v],paths[j][v+1])) return false;
            }
        }
        return true;
    }


    Point offset(int side, int finger, int palmLength) const
    {
        const row = settings[side];
        const angle = row[finger+fingerCount];
        const length = row[finger]*palmLength/100.0;
        return segment(angle,length);
    }

    bool valid() const
    {
        if (!present) return this == FingerGuides.init;
        if (!bends.valid() || !thumbs.valid()) return false;
        foreach (row; settings)
            foreach (i,n; row) if (n < fingerMin[i] || n > fingerMax[i]) return false;
        return true;
    }

    bool ordered(int side, int width, int length, ref const int[5] positions) const
    {
        // Compare both the tips and the segments at the end of their
        // shared forward span. Their separation varies linearly over it.
        Point[fingerCount] delta = void;
        foreach (i; 0 .. fingerCount)
        {
            const b = offset(side,i,length);
            delta[i] = b;
            foreach (j; 0 .. i)
            {
                const a = delta[j];
                const gap = (positions[i]-positions[j])*width/100.0;
                const end = a.y < b.y ? a.y : b.y;
                if (gap+b.x-a.x <= 1e-8 || gap+end*(b.x/b.y-a.x/a.y) <= 1e-8) return false;
            }
        }
        // Keep the underlying straight guide valid for lossless removal.
        if (bends.present && !chainOrder(side,width,length,positions,true,false)) return false;
        // Removing the shape or the bends must always leave a valid pose.
        if (!thumbs.shape.present || !thumbs.shape.settings[side][0]) return true;
        return chainOrder(side,width,length,positions,false,true) &&
               (!bends.present || chainOrder(side,width,length,positions,true,true));
    }

    mixin FingerRows!("fingers",fingerMin,fingerMax);
}

struct FingerBases
{
    bool present;
    // Positions from the index side of the knuckle edge. Flip changes
    // the starting edge without changing the order or the stored gaps.
    int[5][2] settings = [[12,38,64,88,0],[12,38,64,88,0]];
    FingerGuides fingers;

    int minimum(int side, int field) const
    {
        return field == 0 ? baseMin[0] : settings[side][field-1]+baseGap;
    }

    int maximum(int side, int field) const
    {
        return field == fingerCount-1 ? baseMax[field] : settings[side][field+1]-baseGap;
    }

    bool valid() const
    {
        if (!present) return this == FingerBases.init;
        if (!fingers.valid()) return false;
        foreach (side, row; settings)
        {
            foreach (i,n; row)
                if (n < baseMin[i] || n > baseMax[i]) return false;
            foreach (i; 1 .. fingerCount)
                if (row[i]-row[i-1] < baseGap) return false;
        }
        return true;
    }

    void writeTo(W)(ref W w, char separator) const
    {
        w.put(separator); w.add("bases");
        foreach (side, ref row; settings)
        {
            w.put(separator); w.add(palmKeys[side]);
            foreach (n; row) { w.put(' '); w.number(cast(uint)n); }
        }
    }

    bool readFrom(R)(ref R r)
    {
        if (!r.take("bases")) return false;
        FingerBases next;
        next.present = true;
        foreach (side, ref row; next.settings)
        {
            if (!r.take(palmKeys[side])) return false;
            foreach (i, ref n; row)
            {
                const v = r.decimal();
                if (r.failed || !(v >= baseMin[i] && v <= baseMax[i]) || cast(int)v != v) return false;
                n = cast(int)v;
            }
        }
        if (!next.valid()) return false;
        this = next;
        return true;
    }
}

struct PalmGuides
{
    bool present;
    // Angle from the forearm, then width and length as percentages of
    // head height. Wrist span is a percentage of the palm width.
    int[palmCount][2] settings = [[0,34,42,64],[0,34,42,64]];
    FingerBases bases;

    void enableShape()
    {
        if (bases.fingers.thumbs.shape.present) return;
        bases.fingers.thumbs.shape.present = true;
        // An existing pose may be at the crossing limit. Start that
        // hand flat so the user can still adjust widths or spread.
        foreach (side; 0 .. 2)
            if (!bases.fingers.ordered(side,settings[side][PalmField.width],
                settings[side][PalmField.length],bases.settings[side]))
                bases.fingers.thumbs.shape.settings[side][0] = 0;
    }

    bool valid() const
    {
        if (!present) return this == PalmGuides.init;
        if (!bases.valid()) return false;
        foreach (side, row; settings)
        {
            foreach (i,n; row) if (n < palmMin[i] || n > palmMax[i]) return false;
            if (bases.fingers.present && !bases.fingers.ordered(cast(int)side,
                    row[PalmField.width],row[PalmField.length],bases.settings[side])) return false;
        }
        return true;
    }

    void writeTo(W)(ref W w, char separator) const
    {
        w.put(separator); w.add("palms");
        foreach (side, ref row; settings)
        {
            w.put(separator); w.add(palmKeys[side]);
            foreach (n; row)
            {
                w.put(' ');
                if (n < 0) w.put('-');
                w.number(cast(uint)(n < 0 ? -n : n));
            }
        }
    }

    bool readFrom(R)(ref R r)
    {
        if (!r.take("palms")) return false;
        PalmGuides next;
        next.present = true;
        foreach (side, ref row; next.settings)
        {
            if (!r.take(palmKeys[side])) return false;
            foreach (i, ref n; row)
            {
                const v = r.decimal();
                if (r.failed || !(v >= palmMin[i] && v <= palmMax[i]) || cast(int)v != v) return false;
                n = cast(int)v;
            }
        }
        this = next;
        return true;
    }
}

struct HandKnot
{
    Point at, incoming, outgoing;
}

// One open cubic chain from the forearm, around the thumb and fingers,
// and back down the opposite side. All coordinates are in page pixels.
struct HandOutline
{
    enum count = 51;
    HandKnot[count] knots;
    bool tight;
    private int used;

    private static Point unit(Point v, Point fallback)
    {
        const d = length(v);
        return d > 1e-8 ? times(v,1/d) : fallback;
    }

    private void add(Point p)
    {
        knots[used++] = HandKnot(p,p,p);
    }

    private void digit(Point[] spine, double radius, double taper, int sign)
    {
        Point[4] edge;
        Point forward;
        const last = spine.length-1;
        foreach (i; 0 .. last)
        {
            const outDir = unit(minus(spine[i+1],spine[i]),forward);
            const tangent = i ? unit(plus(forward,outDir),outDir) : outDir;
            const weight = i == 0 ? 1.0 : i == 1 ? 0.58 : 0.22;
            edge[i] = times(Point(tangent.y,-tangent.x),sign*radius*(taper+(1-taper)*weight));
            add(plus(spine[i],edge[i]));
            forward = outDir;
        }
        // Two quarter ellipses end exactly at the guide tip. Short final
        // segments limit cap depth independently of the lateral width.
        const tip = spine[last];
        const maxDepth = length(minus(tip,spine[last-1]))*0.72;
        const r = radius*taper;
        const depth = r < maxDepth ? r : maxDepth;
        const back = times(forward,depth);
        const across = times(Point(forward.y,-forward.x),sign*r);
        const center = minus(tip,back);
        add(plus(center,across));
        add(tip);
        add(minus(center,across));
        enum k = 0.5522847498307936;
        ref a = knots[used-3];
        ref b = knots[used-2];
        ref c = knots[used-1];
        a.outgoing = plus(a.at,times(back,k));
        b.incoming = plus(tip,times(across,k));
        b.outgoing = minus(tip,times(across,k));
        c.incoming = plus(c.at,times(back,k));
        foreach_reverse (i; 0 .. last) add(minus(spine[i],edge[i]));
    }

    void build(ref const PalmProjection p, Point elbow, bool reverse, ref const int[8] row)
    {
        const sign = reverse ? -1 : 1;
        const wristStart = reverse ? p.wristB : p.wristA;
        const wristEnd = reverse ? p.wristA : p.wristB;
        const span = length(minus(p.knuckles,p.wrist));
        const forward = times(minus(p.knuckles,p.wrist),1/span);
        const width = length(minus(p.edgeA,p.edgeB));
        const radiusUnit = width/200.0;
        const arm = minus(p.wrist,elbow);
        const reach = length(arm);
        const along = times(arm,1/reach);
        const across = times(Point(along.y,-along.x),sign*length(minus(wristStart,p.wrist))*(1+row[2]/100.0));
        const end = minus(p.wrist,times(along,reach*0.65 < span*0.72 ? reach*0.65 : span*0.72));
        add(plus(end,across));
        add(wristStart);
        Point[3] thumb = [p.thumb.root,p.thumb.joint,p.thumb.tip];
        digit(thumb[],radiusUnit*row[3],row[1]/100.0,sign);
        add(plus(p.thumb.root,times(minus(p.bases[0],p.thumb.root),0.60)));
        foreach (i,b; p.bases)
        {
            if (i)
            {
                const mid = times(plus(b,p.bases[i-1]),0.5);
                const radii = radiusUnit*(row[i+3]+row[i+4]);
                const gap = length(minus(b,p.bases[i-1]))-radii;
                if (gap <= 0) tight = true;
                add(minus(mid,times(forward,radii*0.21)));
            }
            const delta = minus(p.tips[i],b);
            Point[4] points = [b,p.hasBends ? p.nearJoint[i] : plus(b,times(delta,0.45)),
                               p.hasBends ? p.farJoint[i] : plus(b,times(delta,0.77)),p.tips[i]];
            digit(points[],radiusUnit*row[i+4],row[1]/100.0,sign);
        }
        add(wristEnd);
        add(minus(end,across));
        assert(used == count);
        // Keep the handle lengths local. A shared tangent through each
        // wrist landmark avoids a kink as the hand turns on its forearm.
        foreach (i; 1 .. count-1)
        {
            ref n = knots[i];
            const before = minus(n.at,knots[i-1].at);
            const after = minus(knots[i+1].at,n.at);
            auto direction = unit(plus(unit(before,forward),unit(after,forward)),forward);
            if (n.incoming != n.at) direction = unit(minus(n.at,n.incoming),direction);
            if (n.outgoing != n.at) direction = unit(minus(n.outgoing,n.at),direction);
            const a = length(before), b = length(after);
            const handle = (a < b ? a : b)*0.32;
            if (n.incoming == n.at) n.incoming = minus(n.at,times(direction,handle));
            if (n.outgoing == n.at) n.outgoing = plus(n.at,times(direction,handle));
        }
    }
}

struct PalmProjection
{
    bool present;
    Point wrist, knuckles;
    Point wristA, wristB, edgeA, edgeB;
    bool hasBases;
    Point[fingerCount] bases;
    bool hasFingers;
    Point[fingerCount] tips;
    bool hasBends;
    Point[fingerCount] nearJoint, farJoint;
    ThumbProjection thumb;
    Card card;
    bool hasShape;
    HandOutline outline;
}

enum HeadField : int { tilt, turn, pitch, eyeLevel, spacing }
enum headCount = HeadField.max+1;
immutable string[headCount] headKeys = ["tilt","turn","pitch","eyeLevel","spacing"];
immutable wstring[headCount] headNames = ["Tilt","Turn","Pitch","Eyes","Spacing"];
immutable int[headCount] headMin = [-60,-45,-40,35,25], headMax = [60,45,40,65,65];

enum FaceField : int { noseLevel, mouthLevel, mouthWidth, earLevel, earHeight }
enum featureCount = FaceField.max+1;
immutable string[featureCount] featureKeys = ["noseLevel","mouthLevel","mouthWidth","earLevel","earHeight"];
immutable wstring[featureCount] featureNames = ["Nose","Mouth","Width","Ears","Ear size"];
immutable int[featureCount] featureMin = [50,60,10,40,8], featureMax = [80,94,60,75,36];
enum featureGap = 4;

struct FaceMarks
{
    bool present;
    // Positions from the crown. Width is relative to the frontal mouth chord.
    int[featureCount] settings = [70,83,32,59,22];

    int minimum(int field, int eyes) const
    {
        const prior = field == FaceField.noseLevel ? eyes :
                      field == FaceField.mouthLevel ? settings[FaceField.noseLevel] : 0;
        return prior+featureGap > featureMin[field] ? prior+featureGap : featureMin[field];
    }

    int maximum(int field) const
    {
        const limit = settings[FaceField.mouthLevel]-featureGap;
        return field == FaceField.noseLevel && limit < featureMax[field] ? limit : featureMax[field];
    }

    bool valid(int eyes) const
    {
        if (!present) return this == FaceMarks.init;
        foreach (i,n; settings)
            if (n < minimum(cast(int)i,eyes) || n > featureMax[i]) return false;
        return true;
    }

    void writeTo(W)(ref W w, char separator) const
    {
        w.put(separator); w.add("face-marks");
        foreach (n; settings) { w.put(' '); w.number(cast(uint)n); }
    }

    bool readFrom(R)(ref R r, int eyes)
    {
        if (!r.take("face-marks")) return false;
        FaceMarks next;
        next.present = true;
        foreach (i, ref n; next.settings) n = cast(int)r.number(featureMax[i]);
        if (r.failed || !next.valid(eyes)) return false;
        this = next;
        return true;
    }
}

struct HeadGuide
{
    bool present;
    int[headCount] settings = [0,0,0,48,50];
    int pitch() const { return settings[HeadField.pitch]; }
    FaceMarks features;

    int maximum(int field) const
    {
        const limit = features.settings[FaceField.noseLevel]-featureGap;
        return features.present && field == HeadField.eyeLevel && limit < headMax[field] ? limit : headMax[field];
    }

    bool readFeatures(R)(ref R r)
    {
        return present && features.readFrom(r,settings[HeadField.eyeLevel]);
    }

    bool valid() const
    {
        if (!present) return this == HeadGuide.init;
        foreach (i,n; settings) if (n < headMin[i] || n > headMax[i]) return false;
        return features.valid(settings[HeadField.eyeLevel]);
    }

    void writeTo(W)(ref W w, char separator) const
    {
        w.put(separator); w.add("head-guide");
        foreach (i,n; settings)
        {
            if (i == HeadField.pitch) continue; // preserve the original four fields
            w.put(' ');
            if (n < 0) w.put('-');
            w.number(cast(uint)(n < 0 ? -n : n));
        }
        if (pitch)
        {
            w.put(separator); w.add("head-pitch ");
            if (pitch < 0) w.put('-');
            w.number(cast(uint)(pitch < 0 ? -pitch : pitch));
            w.put(' '); w.number(features.present);
        }
        if (features.present) features.writeTo(w,separator);
    }

    bool readFrom(R)(ref R r)
    {
        if (!r.take("head-guide")) return false;
        HeadGuide next;
        next.present = true;
        foreach (i, ref n; next.settings)
        {
            if (i == HeadField.pitch) continue;
            const v = r.decimal();
            if (r.failed || !(v >= headMin[i] && v <= headMax[i]) || cast(int)v != v) return false;
            n = cast(int)v;
        }
        this = next;
        return true;
    }

    bool readPitch(R)(ref R r)
    {
        if (!present || !r.take("head-pitch")) return false;
        const p = r.decimal();
        const marks = r.number(1);
        if (r.failed || !(p >= headMin[HeadField.pitch] && p <= headMax[HeadField.pitch]) ||
            !p || cast(int)p != p) return false;
        auto next = this;
        next.settings[HeadField.pitch] = cast(int)p;
        if (marks && !next.readFeatures(r)) return false;
        this = next;
        return true;
    }
}

struct HeadSample
{
    Point point;
    double depth;
    bool visible() const { return depth >= -1e-10; } // count tangencies on the rim
}

// Pitch and turn on a unit sphere, stretch to the head oval,
// then roll the entire frame about the joint. Y increases down the page.
struct HeadProjection
{
    Point center, across, down;
    double turnCos, turnSin, pitchCos, pitchSin, eyeY, gap;
    FaceMarks features;

    Point plane(double x, double y) const
    {
        return plus(center,plus(times(across,x),times(down,y)));
    }

    // Rotate around the head's own horizontal axis first, then turn.
    // Positive pitch looks up. Positive depth faces the viewer.
    HeadSample local(double x, double y, double z) const
    {
        const rise = y*pitchCos-z*pitchSin;
        const front = z*pitchCos+y*pitchSin;
        return HeadSample(plane(x*turnCos + front*turnSin,rise),front*turnCos-x*turnSin);
    }

    HeadSample sample(double fraction, double y) const
    {
        const chord = sqrt(1-y*y);
        return local(chord*fraction,y,chord*sqrt(1-fraction*fraction));
    }

    HeadSample eyeMark(bool right) const { return sample(right ? gap : -gap,eyeY); }
    HeadSample noseMark() const { return sample(0,features.settings[FaceField.noseLevel]/50.0-1); }

    // -1 and +1 give the corners. The center stays on the facial meridian.
    HeadSample mouthMark(double side = 0) const
    {
        return sample(side*features.settings[FaceField.mouthWidth]/100.0,
                      features.settings[FaceField.mouthLevel]/50.0-1);
    }

    // Sample the side meridians. t runs from -1 at the top to +1 at the base.
    HeadSample earMark(bool right, double t = 0) const
    {
        const y = features.settings[FaceField.earLevel]/50.0-1 + t*features.settings[FaceField.earHeight]/100.0;
        return sample(right ? 1 : -1,y);
    }

    Point surface(double fraction, double y) const { return sample(fraction,y).point; }
    Point eye(bool right) const { return eyeMark(right).point; }
    Point nose() const { return noseMark.point; }
    Point mouth(double side = 0) const { return mouthMark(side).point; }
    Point ear(bool right, double t = 0) const { return earMark(right,t).point; }
    bool farEar(bool right) const { return !earMark(right).visible; }
}

struct FormView
{
    int pitch = 15;       // positive looks down
    int perspective = 0;  // 0 is parallel projection

    bool custom() const { return this != FormView.init; }
    bool valid() const { return pitch >= -60 && pitch <= 60 && perspective >= 0 && perspective <= 100; }

    void writeTo(W)(ref W w, char separator) const
    {
        w.put(separator); w.add("view ");
        if (pitch < 0) w.put('-');
        w.number(cast(uint)(pitch < 0 ? -pitch : pitch));
        w.put(' '); w.number(cast(uint)perspective);
    }

    bool readFrom(R)(ref R r)
    {
        if (!r.take("view")) return false;
        const p = r.decimal(), s = r.decimal();
        if (r.failed || !(p >= -60 && p <= 60 && s >= 0 && s <= 100) ||
            cast(int)p != p || cast(int)s != s) return false;
        this = FormView(cast(int)p,cast(int)s);
        return true;
    }
}

struct FormCamera
{
    Point focus;
    double inverse = 0; // reciprocal focal distance in document pixels

    double horizon(int pitch) const
    {
        if (!inverse) return double.nan;
        return pitch ? focus.y-angleCos(90-pitch)/(angleCos(pitch)*inverse) : focus.y;
    }
}

struct BodyForms
{
    bool present;
    FormView view;
    // Width as a percentage of the local axis, height of the torso,
    // depth of this form's width, then signed turn in degrees.
    int[fieldCount][2] settings = [[85,52,65,0],[125,32,70,0]];

    bool valid() const
    {
        if (!present) return this == BodyForms.init;
        if (!view.valid()) return false;
        foreach (row; settings)
            foreach (i, n; row)
                if (n < formMin[i] || n > formMax[i]) return false;
        return true;
    }

    // Guide files and Live replies use the same two ordered records.
    void writeTo(W)(ref W w, char separator) const
    {
        foreach (i, ref row; settings)
        {
            w.put(separator); w.add(formKeys[i]);
            foreach (n; row)
            {
                w.put(' ');
                if (n < 0) w.put('-');
                w.number(cast(uint)(n < 0 ? -n : n));
            }
        }
    }

    bool readFrom(R)(ref R r)
    {
        BodyForms next;
        next.present = true;
        foreach (i, ref row; next.settings)
        {
            if (!r.take(formKeys[i])) return false;
            foreach (j, ref n; row)
            {
                const value = r.decimal();
                if (r.failed || !(value >= formMin[j] && value <= formMax[j]) ||
                    cast(int)value != value) return false;
                n = cast(int)value;
            }
        }
        this = next;
        return true;
    }
}

// One independently turned ellipsoid projected onto the drawing plane.
struct FormProjection
{
    bool present;
    Point center, lateral, vertical, forward, rimX, rimY;
    double width, height, depth;
    double nx, ny, nz;
    Point rimCenter;
    double kx = 0, ky = 0, kz = 0, inverse = 0;

    // Ring 0 is the apparent contour. The other rings lie on the
    // ellipsoid, so their two radius vectors require perspective division.
    Point sample(int ring, double c, double s) const
    {
        if (!ring) return plus(rimCenter,plus(times(rimX,c),times(rimY,s)));
        const offset = plus(times(ring == 1 ? lateral : vertical,c),times(forward,s));
        return plus(center,times(offset,1/(1-(ring == 1 ? kx : ky)*c-kz*s)));
    }

    bool behind(int ring, double c, double s) const
    {
        return ring != 0 && (ring == 1 ? nx : ny)*c+nz*s < inverse;
    }

    // Map a point on the unit sphere to center + V*p/(1-k.p). With
    // d = 1-k.k, the projected outline has offset V*k/d and shape
    // V*V^T/d + offset*offset^T. Factor it in page coordinates.
    private void perspective(ref const FormCamera camera, double a, double b, double c)
    {
        inverse = camera.inverse;
        const offset = minus(center,camera.focus);
        kx = nx*a*a*inverse;
        ky = ny*b*b*inverse;
        kz = nz*c*c*inverse;
        // Visibility uses the ray from each point to the same eye.
        nx -= dot(offset,lateral)*inverse/(a*a);
        ny -= dot(offset,vertical)*inverse/(b*b);
        nz -= dot(offset,forward)*inverse/(c*c);
        lateral = plus(lateral,times(offset,kx));
        vertical = plus(vertical,times(offset,ky));
        forward = plus(forward,times(offset,kz));
        const d = 1-kx*kx-ky*ky-kz*kz;
        const shift = times(plus(plus(times(lateral,kx),times(vertical,ky)),times(forward,kz)),1/d);
        rimCenter = plus(center,shift);
        const scale = 1/sqrt(d);
        Point[4] columns = [times(lateral,scale),times(vertical,scale),times(forward,scale),shift];
        double xx = 0, xy = 0;
        foreach (p; columns) { xx += p.x*p.x; xy += p.x*p.y; }
        const radius = sqrt(xx);
        rimX = Point(radius,xy/radius);
        // Sum squared residuals to keep narrow silhouettes stable.
        double yy = 0;
        foreach (p; columns)
        {
            const dy = p.y-p.x*xy/xx;
            yy += dy*dy;
        }
        rimY = Point(0,sqrt(yy));
    }
}

struct Pose
{
    // True distances in the drawing plane, including the tilt of each axis.
    double measure(int which, Page page) const
    {
        return length(minus(joints[ends[which]].pixels(page),joints[starts[which]].pixels(page)));
    }

    bool present;
    JointPoint[jointCount] joints;
    FootGuide ground;
    BodyForms forms;
    HeadGuide headGuide;
    PalmGuides palms;

    private double headRadius(Page page) const
    {
        return page.height*0.061 < page.width*0.16 ? page.height*0.061 : page.width*0.16;
    }

    ShoeProfile projectShoe(int side, Page page) const
    {
        ShoeProfile p;
        if (ground.present && side >= 0 && side < 2)
            p.project(ground.marks[side*2].pixels(page),ground.marks[side*2+1].pixels(page),
                      joints[side ? Joint.rightAnkle : Joint.leftAnkle].pixels(page),ground.shoes.settings[side]);
        return p;
    }

    PalmProjection projectPalm(int side, Page page) const
    {
        PalmProjection p;
        if (!palms.present || side < 0 || side > 1) return p;
        const j = side ? Joint.rightWrist : Joint.leftWrist;
        p.wrist = joints[j].pixels(page);
        const delta = minus(p.wrist,joints[j-1].pixels(page));
        const span = length(delta);
        // Keep the settings when the forearm has no projected direction.
        if (!(span > 0)) return p;
        const row = palms.settings[side];
        const angle = row[PalmField.angle];
        const c = angleCos(angle), s = angle ? angleCos(90-angle) : 0.0;
        const axis = Point((delta.x*c-delta.y*s)/span,(delta.x*s+delta.y*c)/span);
        const unit = headRadius(page)/50.0;
        const half = times(Point(-axis.y,axis.x),row[PalmField.width]*unit*0.5);
        const base = times(half,row[PalmField.wrist]/100.0);
        p.knuckles = plus(p.wrist,times(axis,row[PalmField.length]*unit));
        p.wristA = minus(p.wrist,base);
        p.wristB = plus(p.wrist,base);
        p.edgeA = minus(p.knuckles,half);
        p.edgeB = plus(p.knuckles,half);
        if (palms.bases.present)
        {
            const positions = palms.bases.settings[side];
            const reverse = side != positions[fingerCount];
            p.hasBases = true;
            p.hasFingers = palms.bases.fingers.present;
            p.hasBends = palms.bases.fingers.bends.present;
            foreach (i, ref point; p.bases)
            {
                const t = reverse ? 100-positions[i] : positions[i];
                point = plus(p.knuckles,times(half,(t-50)/50.0));
                if (palms.bases.fingers.thumbs.shape.present)
                    point = plus(point,times(axis,palms.bases.fingers.thumbs.shape.rise(side,positions[i],row[PalmField.length]*unit)));
                if (p.hasFingers)
                {
                    Point onPage(Point d)
                    {
                        const along = times(axis,d.y*unit);
                        const across = times(Point(-axis.y,axis.x),(reverse ? -d.x : d.x)*unit);
                        return plus(point,plus(along,across));
                    }
                    if (p.hasBends)
                    {
                        const path = palms.bases.fingers.chain(side,cast(int)i,row[PalmField.length]);
                        p.nearJoint[i] = onPage(path[1]);
                        p.farJoint[i] = onPage(path[2]);
                        p.tips[i] = onPage(path[3]);
                    }
                    else p.tips[i] = onPage(palms.bases.fingers.offset(side,cast(int)i,row[PalmField.length]));
                }
            }
            if (palms.bases.fingers.thumbs.present)
            {
                int[5] thumb = palms.bases.fingers.thumbs.settings[side];
                const prop = palms.bases.fingers.thumbs.shape.grip.settings[side];
                const palmLength = row[PalmField.length]*unit;
                if (prop[0])
                {
                    p.card.project(p.tips[0],axis,reverse,palmLength,prop);
                    thumb[4] = 1;
                }
                p.thumb.project(thumb,reverse,
                    reverse ? p.wristB : p.wristA,reverse ? p.edgeB : p.edgeA,
                    axis,palmLength,prop[0] ? p.card.thumb : p.tips[0]);
            }
            p.hasShape = palms.bases.fingers.thumbs.shape.present;
            if (p.hasShape)
                p.outline.build(p,joints[j-1].pixels(page),reverse,palms.bases.fingers.thumbs.shape.settings[side]);
        }
        p.present = true;
        return p;
    }

    HeadProjection projectHead(Page page) const
    {
        const row = headGuide.settings;
        const tilt = row[HeadField.tilt], turn = row[HeadField.turn], pitch = row[HeadField.pitch];
        const c = angleCos(tilt), s = tilt ? angleCos(90-tilt) : 0.0;
        const ry = headRadius(page);
        return HeadProjection(joints[Joint.head].pixels(page),Point(c*ry*0.78,s*ry*0.78),
                              Point(-s*ry,c*ry),angleCos(turn),turn ? angleCos(90-turn) : 0.0,
                              angleCos(pitch),pitch ? angleCos(90-pitch) : 0.0,
                              row[HeadField.eyeLevel]/50.0-1,row[HeadField.spacing]/100.0,headGuide.features);
    }

    FormCamera formCamera(Page page) const
    {
        FormCamera result;
        result.focus = times(plus(joints[Joint.neck].pixels(page),joints[Joint.pelvis].pixels(page)),0.5);
        if (!forms.view.perspective) return result;
        // Both forms share the same eye. A radius is at most 80% of the
        // longest axis, so even at 100% the divisor stays at least 0.6.
        double reference = 0;
        foreach (axis; 0 .. measureCount)
        {
            const span = measure(axis,page);
            if (span > reference) reference = span;
        }
        if (reference) result.inverse = forms.view.perspective/(200*reference);
        return result;
    }

    FormProjection projectForm(int part, Page page) const
    {
        FormProjection f;
        if (!present || !forms.present || part < 0 || part > 1 || !page.valid) return f;
        const left = joints[starts[part]].pixels(page), right = joints[ends[part]].pixels(page);
        const delta = minus(right,left);
        const span = length(delta), torso = measure(Measure.torso,page);
        if (!span || !torso) return f;
        const x = times(delta,1/span), y = Point(-x.y,x.x);
        const mid = times(plus(left,right),0.5);
        f.center = plus(mid,times(minus(joints[Joint.waist].pixels(page),mid),part ? 0.16 : 0.43));
        const values = forms.settings[part];
        f.width = span*values[FormField.width]/100;
        f.height = torso*values[FormField.height]/100;
        f.depth = f.width*values[FormField.depth]/100;
        const a = f.width/2, b = f.height/2, c = f.depth/2;
        const ct = angleCos(values[FormField.turn]), st = angleCos(90-values[FormField.turn]);
        const pitch = forms.view.pitch;
        const cp = angleCos(pitch), sp = pitch ? angleCos(90-pitch) : 0.0;
        const ux = a*ct, uy = -a*st*sp, vy = b*cp, zx = c*st, zy = c*ct*sp;
        f.lateral = plus(times(x,ux),times(y,uy));
        f.vertical = times(y,vy);
        f.forward = plus(times(x,zx),times(y,zy));
        f.nx = -st*cp/a;
        f.ny = -sp/b;
        f.nz = ct*cp/c;
        f.present = true;
        if (forms.view.perspective)
        {
            const camera = formCamera(page);
            f.perspective(camera,a,b,c);
            return f;
        }
        f.rimCenter = f.center;
        const radius = sqrt(ux*ux+zx*zx);
        const skew = (ux*uy+zx*zy)/radius;
        const rise = (ux*zy-zx*uy)/radius;
        f.rimX = plus(times(x,radius),times(y,skew));
        f.rimY = times(y,sqrt(vy*vy+rise*rise));
        return f;
    }

    int handleCount() const { return ground.present ? floorHandle+1 : jointCount; }
    JointPoint handle(int index) const
    {
        if (index < jointCount) return joints[index];
        return index == floorHandle ? JointPoint(940000,ground.floor) : ground.marks[index-jointCount];
    }

    bool adjustFeet(FootAction action, Page page, Point target, bool pair)
    {
        if (!present || !page.valid || action < 0 || action > FootAction.max ||
            (pair && (action < FootAction.leftHeel || action >= FootAction.floor))) return false;
        if (action == FootAction.add)
        {
            if (ground.present) return true;
            ground.present = true;
            const a = joints[Joint.leftAnkle], b = joints[Joint.rightAnkle];
            const base = (a.y > b.y ? a.y : b.y)+30000;
            ground.floor = base > poseUnit ? poseUnit : base;
            // Keep the full starting sole in bounds even next to an edge.
            const ratio = cast(double)page.height/page.width;
            const unit = ratio > 3 ? 3.0 : ratio;
            const heel = cast(int)(16000*unit+0.5), toe = cast(int)(58000*unit+0.5);
            foreach (side; 0 .. 2)
            {
                const x = side ? b.x : a.x;
                const start = x-(side ? heel : toe);
                const left = start < 0 ? 0 : start+heel+toe > poseUnit ? poseUnit-heel-toe : start;
                ground.marks[side*2] = JointPoint(left+(side ? 0 : heel+toe),ground.floor);
                ground.marks[side*2+1] = JointPoint(left+(side ? heel+toe : 0),ground.floor);
            }
            return true;
        }
        if (action == FootAction.remove) { ground = FootGuide.init; return true; }
        if (!ground.present) return false;
        if (action >= FootAction.leftHeel)
            return ground.place(action-FootAction.leftHeel,page,target,pair);
        const first = action >= FootAction.plantRight ? 2 : 0;
        const lift = action == FootAction.liftLeft || action == FootAction.liftRight;
        const y = ground.level(first/2)-(lift ? 15000 : 0);
        if (y < 0) return false;
        // Flattening a shoe must preserve its measured sole length. Keep
        // the lower end's x position, then recheck the far page edge.
        if (ground.shoes.settings[first/2][0] && ground.marks[first].y != ground.marks[first+1].y)
        {
            const pivot = ground.marks[first].y > ground.marks[first+1].y ? first : first+1;
            const other = first+first+1-pivot;
            const anchor = ground.marks[pivot].pixels(page);
            const delta = minus(ground.marks[other].pixels(page),anchor);
            if (!delta.x) return false;
            const x = anchor.x+(delta.x > 0 ? 1 : -1)*length(delta);
            if (x < 0 || x > page.width) return false;
            ground.marks[other].x = JointPoint.fromPage(page,Point(x,0)).x;
        }
        ground.marks[first].y = ground.marks[first+1].y = y;
        return true;
    }


    bool valid() const
    {
        if (!present) return this == Pose.init;
        foreach (p; joints) if (!p.valid()) return false;
        return ground.valid && forms.valid && headGuide.valid && palms.valid;
    }

    // Center one full-page skeleton. Bound horizontal reach on narrow
    // sheets. The existing shoulder, waist, hip and knee levels seed it.
    static Pose standing(Page page, ref const FigureGuides g, ref const Landmarks marks)
    {
        Pose p;
        if (!page.valid() || !g.valid() || !marks.valid()) return p;
        p.present = true;
        const top = g.level(page,0), floor = g.level(page,g.halves);
        const height = floor-top;
        const shoulders = marks.level(page,g,0), waist = marks.level(page,g,1);
        const hips = marks.level(page,g,2), knees = marks.level(page,g,3);
        const unit = height*0.4 > page.width ? page.width/0.4 : height;
        void place(int slot, double side, double y)
        {
            p.joints[slot] = JointPoint.fromPage(page,Point(page.width*0.5+unit*side,y));
        }
        place(Joint.pelvis,0,hips);
        place(Joint.waist,0,waist);
        place(Joint.neck,0,top+(shoulders-top)*0.84);
        place(Joint.head,0,top+(shoulders-top)*0.39);
        foreach (side; 0 .. 2)
        {
            const sign = side ? 1 : -1;
            const arm = Joint.leftShoulder+side*3, leg = Joint.leftHip+side*3;
            place(arm,sign*0.115,shoulders);
            place(arm+1,sign*0.151,shoulders+(hips-shoulders)*0.55);
            place(arm+2,sign*0.165,hips+(knees-hips)*0.14);
            place(leg,sign*0.066,hips);
            place(leg+1,sign*0.07,knees);
            place(leg+2,sign*0.083,floor-(floor-knees)*0.12);
        }
        return p;
    }

    private bool put(int index, Page page, Point p)
    {
        if (!(p.x >= 0 && p.x <= page.width && p.y >= 0 && p.y <= page.height)) return false;
        joints[index] = JointPoint.fromPage(page,p);
        return true;
    }

    private Point segment(int joint, Page page) const
    {
        return minus(joints[joint].pixels(page),joints[parentJoint[joint]].pixels(page));
    }
}

bool pivotJoint(int index) nothrow
{
    return index >= Joint.leftElbow && index < jointCount && (index-Joint.leftShoulder)%3 != 0;
}

uint legPin(int index) nothrow
{
    return index >= Joint.rightHip ? 2 : index >= Joint.leftHip ? 1 : 0;
}

// One slot per arm and leg in joint order. The middle point is the
// elbow or knee. Left is screen-left for a downward root-to-tip axis.
enum limbCount = 4;
int limbOf(int joint) nothrow
{
    return joint < Joint.leftShoulder || joint >= jointCount ? -1 : (joint-Joint.leftShoulder)/3;
}

int hinge(int limb) nothrow { return Joint.leftElbow+limb*3; }

struct Bend
{
    int side;       // +1 left, -1 right, 0 automatic
    uint maximum;   // degrees away from straight, 0 disables the cap

    bool active() const { return side || maximum; }
    bool valid() const { return side >= -1 && side <= 1 && maximum <= 165 && maximum%15 == 0; }

    bool allows(ref const Pose pose, int limb, Page page) const
    {
        if (!active()) return true;
        const turn = bendSide(pose,limb);
        if (side && turn && side != turn) return false;
        const cosine = bendCosine(pose,limb,page);
        // Allow a hundredth of a degree for rounding to layout coordinates.
        return cosine >= -1 && (!maximum || cosine >= angleCos(maximum+0.01));
    }
}

struct BendRequest
{
    bool reach;
    int limb = -1;
    Bend rule;
}

private double angleCos(double degrees)
{
    return cast(double)cos(degrees*(3.14159265358979323846L/180));
}

int bendSide(ref const Pose pose, int limb)
{
    const i = hinge(limb);
    const h = pose.joints[i-1], k = pose.joints[i], f = pose.joints[i+1];
    const cross = cast(long)(f.x-h.x)*(k.y-h.y)-cast(long)(f.y-h.y)*(k.x-h.x);
    return cross < 0 ? -1 : cross > 0 ? 1 : 0;
}

private double bendCosine(ref const Pose pose, int limb, Page page)
{
    const i = hinge(limb);
    const upper = pose.segment(i,page), lower = pose.segment(i+1,page);
    const divisor = length(upper)*length(lower);
    if (!divisor) return -2;
    const c = dot(upper,lower)/divisor;
    return c < -1 ? -1 : c > 1 ? 1 : c;
}

// Only the readout rounds to whole degrees. Guards use the actual vectors.
int bendDegrees(ref const Pose pose, int limb, Page page)
{
    const c = bendCosine(pose,limb,page);
    if (c < -1) return -1;
    int low = 0, high = 180;
    while (low < high)
    {
        const mid = (low+high)/2;
        if (c > angleCos(mid+0.5)) high = mid;
        else low = mid+1;
    }
    return low;
}

// Measure in page pixels. Keep a reference for each limb across successive
// constrained edits so that rounding the guide coordinates cannot shorten it.
private struct PoseStep
{
    Pose pose, basis;

    // Round displacements once so opposite sides keep an exact midpoint.
    // Check bounds before converting a large ratio on a very narrow page.
    private static bool offset(JointPoint from, JointPoint to, double factor, out JointPoint delta)
    {
        const x = (to.x-from.x)*factor, y = (to.y-from.y)*factor;
        if (!(x >= -poseUnit && x <= poseUnit && y >= -poseUnit && y <= poseUnit)) return false;
        delta = JointPoint(cast(int)(x+(x < 0 ? -0.5 : 0.5)),cast(int)(y+(y < 0 ? -0.5 : 0.5)));
        return true;
    }

    private static void shift(ref JointPoint p, JointPoint delta, int sign = 1)
    {
        p.x += sign*delta.x;
        p.y += sign*delta.y;
    }

    // Zero omits an axis. Work on one trial step even for a combined edit.
    // Validate the final configuration, not an intermediate arm position.
    bool resize(Page page, ref const double[measureCount] targets, ref const Bend[limbCount] rules)
    {
        foreach (i, target; targets)
        {
            if (target == 0) continue;
            const size = pose.measure(cast(int)i,page);
            if (!(target >= 1 && target <= 11586 && size > 0)) return false;
            const a = starts[i], b = ends[i];
            const factor = target/size-1;
            JointPoint delta;
            if (i == Measure.torso)
            {
                if (!offset(pose.joints[a],pose.joints[b],factor,delta)) return false;
                foreach (ref p; pose.joints[Joint.neck .. Joint.leftHip]) shift(p,delta);
                if (!offset(pose.joints[a],pose.joints[Joint.waist],factor,delta)) return false;
                shift(pose.joints[Joint.waist],delta);
                continue;
            }
            if (!offset(pose.joints[a],pose.joints[b],factor*0.5,delta)) return false;
            foreach (side; 0 .. 2)
            {
                const root = side ? b : a, sign = side ? 1 : -1;
                if (i == Measure.shoulders)
                {
                    foreach (ref p; pose.joints[root .. root+3]) shift(p,delta,sign);
                    continue;
                }
                // A proportion edit changes leg lengths. Keep the knee's
                // offset from the middle of the hip-to-ankle line and
                // teach later pivots and reaches the new segment lengths.
                const old = pose.joints[root];
                shift(pose.joints[root],delta,sign);
                const hip = pose.joints[root];
                if (old == hip) continue;
                shift(pose.joints[root+1],JointPoint(hip.x/2-old.x/2,hip.y/2-old.y/2));
                const limb = limbOf(root);
                if (!rules[limb].allows(pose,limb,page)) return false;
                basis.joints[root .. root+3] = pose.joints[root .. root+3];
            }
        }
        return pose.valid();
    }

    private bool pivot(int joint, Page page, Point target)
    {
        const center = pose.joints[parentJoint[joint]].pixels(page);
        const dir = minus(target,center);
        const radius = length(basis.segment(joint,page)), reach = length(dir);
        if (!radius || !reach) return false;
        const tip = plus(center,times(dir,radius/reach));
        // A projected target can already match the stored joint. Rotating
        // its child again from rounded coordinates would introduce drift.
        if (tip.x >= 0 && tip.x <= page.width && tip.y >= 0 && tip.y <= page.height &&
            JointPoint.fromPage(page,tip) == pose.joints[joint]) return true;
        // Rotating the upper segment carries its child through the same
        // angle. Grabbing a wrist or ankle rotates the lower segment alone.
        if (joint == Joint.leftElbow || joint == Joint.rightElbow ||
            joint == Joint.leftKnee || joint == Joint.rightKnee)
        {
            const upper = pose.segment(joint,page), lower = pose.segment(joint+1,page);
            const scale = length(upper)*reach;
            const size = length(basis.segment(joint+1,page));
            if (!scale || !size || !length(lower)) return false;
            const c = dot(upper,dir)/scale, s = (upper.x*dir.y-upper.y*dir.x)/scale;
            const rotated = Point(c*lower.x-s*lower.y,s*lower.x+c*lower.y);
            if (!pose.put(joint+1,page,plus(tip,times(rotated,size/length(lower))))) return false;
        }
        return pose.put(joint,page,tip);
    }

    // Positive angles plant the toe, negative angles plant the heel.
    // Zero returns around whichever end is grounded. Work in page pixels
    // so a tall canvas cannot distort the radius or the knee solution.
    bool rollFoot(int side, Page page, int angle, uint pins, ref const Bend[limbCount] rules)
    {
        ref foot = pose.ground;
        const j = side ? Joint.rightAnkle : Joint.leftAnkle;
        const i = 2*side;
        const toe = angle > 0 || (!angle && foot.marks[i+1].y > foot.marks[i].y);
        const fixed = i+(toe ? 1 : 0), other = i+(toe ? 0 : 1);
        if (foot.marks[fixed].y != foot.level(side) || foot.marks[other].y > foot.level(side)) return false;
        const pivot = foot.marks[fixed].pixels(page);
        const delta = minus(foot.marks[other].pixels(page),pivot);
        if (!delta.x) return false;
        if (angle && foot.roll(side,page) == angle) return true;
        const span = length(delta);
        const sign = delta.x > 0 ? 1 : -1;
        const a = angle < 0 ? -angle : angle;
        const rotated = Point(sign*span*angleCos(a),a ? -span*angleCos(90-a) : 0);
        const end = plus(pivot,rotated);
        if (end.x < 0 || end.x > page.width || end.y < 0 || end.y > page.height) return false;
        const mark = JointPoint.fromPage(page,end);
        if (mark == foot.marks[other]) return true;
        if ((pins & legPin(j)) || mark.x == foot.marks[fixed].x) return false;
        const c = dot(delta,rotated)/(span*span);
        const s = (delta.x*rotated.y-delta.y*rotated.x)/(span*span);
        const offset = minus(pose.joints[j].pixels(page),pivot);
        const ankle = plus(pivot,Point(offset.x*c-offset.y*s,offset.x*s+offset.y*c));
        if (ankle.x < 0 || ankle.x > page.width || ankle.y < 0 || ankle.y > page.height) return false;
        const goal = JointPoint.fromPage(page,ankle);
        const limb = limbOf(j);
        if (goal != pose.joints[j] && !solve(limb,page,pose.joints[j-2],goal,rules[limb])) return false;
        foot.marks[other] = mark;
        return true;
    }

    // Intersect circles about the root and tip. Work in document pixels
    // and commit neither endpoint until a valid solution is available.
    private bool solve(int limb, Page page, JointPoint root, JointPoint tip, Bend rule)
    {
        const i = hinge(limb);
        const start = root.pixels(page);
        const axis = minus(tip.pixels(page),start);
        const d = length(axis);
        const a = length(basis.segment(i,page)), b = length(basis.segment(i+1,page));
        if (!a || !b || !d || d > a+b+1e-9 || d < a-b-1e-9 || d < b-a-1e-9) return false;
        const along = (a*a-b*b+d*d)/(2*d);
        const height2 = a*a-along*along;
        const prior = bendSide(pose,limb);
        const sign = rule.side ? rule.side : prior ? prior : limb%2 ? -1 : 1;
        const offset = sign*sqrt(height2 > 0 ? height2 : 0.0);
        const mid = plus(start,Point((axis.x*along-axis.y*offset)/d,(axis.y*along+axis.x*offset)/d));
        if (!pose.put(i,page,mid)) return false;
        pose.joints[i-1] = root;
        pose.joints[i+1] = tip;
        return rule.allows(pose,limb,page);
    }

    // Only operate on a temporary step. Commit after both legs, all
    // descendants and every page boundary have been checked.
    bool change(int joint, Page page, Point target, bool single, bool pivots, uint pins,
                ref const Bend[limbCount] rules, bool reach = false)
    {
        if (joint >= jointCount)
            return pose.ground.place(joint-jointCount,page,target,single);
        const left = pose.joints[Joint.leftAnkle], right = pose.joints[Joint.rightAnkle];
        if (!changeJoints(joint,page,target,single,pivots,pins,rules,reach)) return false;
        if (!pose.ground.present) return true;
        foreach (side; 0 .. 2)
        {
            const prior = side ? right : left;
            const ankle = pose.joints[side ? Joint.rightAnkle : Joint.leftAnkle];
            if (ankle != prior && !pose.ground.translate(side,ankle.x-prior.x,ankle.y-prior.y)) return false;
        }
        return true;
    }

    private bool changeJoints(int joint, Page page, Point target, bool single, bool pivots, uint pins,
                              ref const Bend[limbCount] rules, bool reach)
    {
        if (!pose.present || joint < 0 || joint >= jointCount || !page.valid() ||
            !(target.x >= 0 && target.x <= page.width && target.y >= 0 && target.y <= page.height)) return false;
        const dest = JointPoint.fromPage(page,target);
        const dx = dest.x-pose.joints[joint].x, dy = dest.y-pose.joints[joint].y;
        const limb = limbOf(joint);
        const rule = limb < 0 ? Bend.init : rules[limb];
        const pinned = pins & legPin(joint);
        const endpoint = limb >= 0 && joint == hinge(limb)+1;
        if (reach && (!endpoint || single || (pinned && (dx || dy)))) return false;
        if (!dx && !dy)
        {
            if (!reach) return true;
            if (!rule.side || rule.side == bendSide(pose,limb)) return rule.allows(pose,limb,page);
        }
        // A reach at a pinned ankle may change only the knee's side.
        if (reach) return solve(limb,page,pose.joints[joint-2],dest,rule);
        if (pinned)
        {
            if (single || (joint != Joint.leftHip && joint != Joint.rightHip)) return false;
            return solve(limb,page,dest,pose.joints[joint+2],rule);
        }
        if ((pivots || rule.active) && limb >= 0)
        {
            if (single) return false;
            if (endpoint && !pivots) return solve(limb,page,pose.joints[joint-2],dest,rule);
            if (pivotJoint(joint)) return pivot(joint,page,target) && rule.allows(pose,limb,page);
        }
        if (pins && joint == Joint.pelvis && single) return false;
        foreach (i, ref p; pose.joints)
        {
            if (i != joint && (single || !follows(cast(int)i,joint))) continue;
            if (pins & legPin(cast(int)i))
            {
                if (i == Joint.leftHip || i == Joint.rightHip)
                {
                    const hip = JointPoint(p.x+dx,p.y+dy);
                    const leg = limbOf(cast(int)i);
                    if (!hip.valid() || !solve(leg,page,hip,pose.joints[i+2],rules[leg])) return false;
                }
                continue;
            }
            p.x += dx;
            p.y += dy;
            if (!p.valid()) return false;
        }
        // Free edits that reshape a limb establish new reference lengths.
        // Rigid translations and edits to other limbs leave them alone.
        if (joint >= Joint.leftShoulder && (single || pivotJoint(joint)))
        {
            const first = joint-(joint-Joint.leftShoulder)%3;
            basis.joints[first..first+3] = pose.joints[first..first+3];
        }
        return true;
    }
}

struct PoseEditor
{
    enum limit = 32;
    Pose pose;
    bool editing, visible;
    int selected = Joint.pelvis;
    uint revision = 1;
    private PoseStep[limit+1] steps;
    private PoseStep trial;
    private Page measured;
    private bool rotate;
    private uint planted;
    private Bend[limbCount] rules;

    Bend bend(int limb) const
    {
        return limb >= 0 && limb < limbCount ? rules[limb] : Bend.init;
    }

    bool hasBends() const
    {
        foreach (rule; rules) if (rule.active) return true;
        return false;
    }

    bool setBend(int limb, Bend rule)
    {
        if (!editing || dragging || limb < 0 || limb >= limbCount ||
            !rule.valid || rules[limb] == rule) return false;
        rules[limb] = rule;
        advance();
        return true;
    }

    bool applyBend()
    {
        const limb = limbOf(selected);
        if (limb < 0 || !rules[limb].side) return false;
        const tip = hinge(limb)+1;
        const old = selected;
        const accepted = move(tip,measured,pose.joints[tip].pixels(measured),false,false,0,BendRequest(true));
        selected = old;
        return accepted;
    }


    bool pivots() const { return rotate; }
    uint pins() const { return planted; }

    bool configure(bool pivoting, uint feet)
    {
        if (!editing || dragging || feet > 3 || (rotate == pivoting && planted == feet)) return false;
        rotate = pivoting;
        planted = feet;
        advance();
        return true;
    }
    private int cursor, last;
    private Point grab;
    private bool single;
    bool dragging, rejected;

    private void advance() { if (!++revision) revision = 1; }
    int undoCount() const { return cursor; }
    int redoCount() const { return last-cursor; }

    void load(ref const Pose incoming)
    {
        if (!incoming.valid()) return;
        pose = incoming;
        visible = incoming.present;
        editing = dragging = rejected = false;
        cursor = last = 0;
        selected = Joint.pelvis;
        steps[0] = PoseStep(pose,pose);
        rotate = false;
        planted = 0;
        rules[] = Bend.init;
        measured = Page.init;
        advance();
    }

    bool begin(Page page, ref const FigureGuides g, ref const Landmarks marks)
    {
        if (editing || !page.valid()) return false;
        if (!pose.present)
        {
            const initial = Pose.standing(page,g,marks);
            if (!initial.present) return false;
            load(initial);
        }
        // Changing aspect ratio stretches saved guides. Rebase all
        // retained steps in the new space before another constrained move.
        if (measured.width*page.height != measured.height*page.width)
            foreach (i; 0 .. last+1) steps[i].basis = steps[i].pose;
        measured = page;
        editing = visible = true;
        advance();
        return true;
    }

    void close(bool trace)
    {
        finish(true);
        visible = trace && pose.present;
        editing = false;
        advance();
    }

    private bool commit(ref const PoseStep next)
    {
        if (next.pose == steps[cursor].pose) return false;
        if (cursor == limit)
        {
            foreach (i; 0 .. limit) steps[i] = steps[i+1];
            --cursor;
        }
        steps[++cursor] = next;
        last = cursor;
        pose = next.pose;
        if (selected >= pose.handleCount) selected = Joint.pelvis;
        advance();
        return true;
    }

    bool reset(Page page, ref const FigureGuides g, ref const Landmarks marks)
    {
        if (!editing || dragging) return false;
        const next = Pose.standing(page,g,marks);
        const initial = PoseStep(next,next);
        return next.present && commit(initial);
    }

    bool history(bool redo)
    {
        if (!editing || dragging || (redo ? !redoCount() : !undoCount())) return false;
        cursor += redo ? 1 : -1;
        pose = steps[cursor].pose;
        if (selected >= pose.handleCount) selected = Joint.pelvis;
        rejected = false;
        advance();
        return true;
    }

    // One staged edit for both the keyboard and Live. Changing the grip
    // never overwrites the free thumb or pinch settings.
    bool contacts(int side, ref const ContactEdit edit)
    {
        if (!editing || dragging || side < 0 || side > 1 || !edit.mask || edit.mask >= 512) return false;
        auto next = steps[cursor];
        ref foot = next.pose.ground;
        ref shape = next.pose.palms.bases.fingers.thumbs.shape;
        foreach (int i; 0 .. 9) if (edit.mask & (1u<<i))
        {
            const n = edit.values[i];
            if (n < contactMin[i] || n > contactMax[i]) return false;
            if (i < 4)
            {
                if (!shape.present) return false;
                shape.grip.settings[side][i] = n;
                shape.grip.present = shape.grip.settings != CardGrip.init.settings;
            }
            else
            {
                if (!foot.present) return false;
                if (i == 8)
                {
                    if (!next.rollFoot(side,measured,n,planted,rules)) return false;
                }
                else
                {
                    foot.shoes.settings[side][i-4] = n;
                    foot.shoes.present = foot.shoes.settings != Shoes.init.settings;
                }
            }
        }
        if (!next.pose.valid) return false;
        rejected = false;
        return next.pose == pose || commit(next);
    }

    bool setPalms(ref const PalmGuides desired)
    {
        if (!editing || dragging || !desired.valid()) return false;
        auto next = steps[cursor];
        next.pose.palms = desired;
        rejected = false;
        return next.pose == pose || commit(next);
    }

    bool setHead(ref const HeadGuide desired)
    {
        if (!editing || dragging || !desired.valid()) return false;
        auto next = steps[cursor];
        next.pose.headGuide = desired;
        rejected = false;
        return next.pose == pose || commit(next);
    }

    bool setForms(ref const BodyForms desired)
    {
        if (!editing || dragging || !desired.valid()) return false;
        auto next = steps[cursor];
        next.pose.forms = desired;
        rejected = false;
        return next.pose == pose || commit(next);
    }

    bool proportions(Page page, double[measureCount] targets)
    {
        if (!editing || dragging || page != measured) return false;
        auto next = steps[cursor];
        if (!next.resize(page,targets,rules)) return false;
        rejected = false;
        return next.pose == pose || commit(next);
    }

    bool feet(FootAction action, Page page, Point target = Point(0,0), bool pair = false)
    {
        if (!editing || dragging || page != measured) return false;
        auto next = steps[cursor];
        if (!next.pose.adjustFeet(action,page,target,pair)) return false;
        if (next.pose == pose) return true;
        if (!commit(next)) return false;
        if (action >= FootAction.leftHeel) selected = jointCount+(action-FootAction.leftHeel);
        else if (action == FootAction.add || action == FootAction.plantLeft || action == FootAction.liftLeft)
            selected = jointCount+1;
        else if (action == FootAction.plantRight || action == FootAction.liftRight) selected = jointCount+3;
        rejected = false;
        return true;
    }

    bool move(int index, Page page, Point target, bool only, bool pivotOnce = false,
              uint pinOnce = 0, BendRequest request = BendRequest.init)
    {
        if (!editing || dragging || page != measured || index < 0 || index >= jointCount || pinOnce > 3 ||
            (pivotOnce && !pivotJoint(index)) || (pinOnce && index != Joint.pelvis) ||
            (only && (pivotOnce || pinOnce || request.reach || request.rule.active)) ||
            (request.reach && (pinOnce || pivotOnce)) || !request.rule.valid) return false;
        auto active = rules;
        if (request.limb != -1)
        {
            // A client may tighten a local rule for a single move, never
            // relax it, change a different limb or override the artist.
            const slot = request.limb;
            if (slot < 0 || slot >= limbCount || !request.rule.active ||
                (slot != limbOf(index) && !(index == Joint.pelvis && ((planted | pinOnce) & legPin(hinge(slot)))))) return false;
            auto local = active[slot];
            if (request.rule.side && local.side && request.rule.side != local.side) return false;
            if (request.rule.side) local.side = request.rule.side;
            if (request.rule.maximum && (!local.maximum || request.rule.maximum < local.maximum))
                local.maximum = request.rule.maximum;
            active[slot] = local;
        }
        else if (request.rule.active) return false;
        auto next = steps[cursor];
        if (!next.change(index,page,target,only,rotate || pivotOnce,planted | pinOnce,active,request.reach)) return false;
        if (next.pose == pose) return true;
        selected = index;
        rejected = false;
        commit(next);
        return true;
    }

    int hit(ref const View view, Point p) const
    {
        if (!editing || !view.contains(p)) return -1;
        double best = 100;
        int found = -1;
        foreach (i; 0 .. pose.handleCount)
        {
            const q = view.screen(pose.handle(i).pixels(view.page));
            const dx = q.x-p.x, dy = q.y-p.y, d = dx*dx+dy*dy;
            if (d < best || (d == best && i == selected))
            {
                best = d;
                found = cast(int)i;
            }
        }
        return found;
    }

    bool grabJoint(ref const View view, Point p, bool only)
    {
        const index = hit(view,p);
        if (dragging || index < 0) return false;
        selected = index;
        trial = steps[cursor];
        grab = p;
        single = only;
        rejected = false;
        dragging = true;
        return true;
    }

    void slide(ref const View view, Point p)
    {
        if (!dragging) return;
        trial = steps[cursor];
        const from = trial.pose.handle(selected).pixels(view.page);
        auto to = Point(from.x+(p.x-grab.x)/view.scale(),from.y+(p.y-grab.y)/view.scale());
        if (selected >= jointCount && selected != floorHandle && p != grab)
        {
            const floorY = trial.pose.handle(floorHandle).pixels(view.page).y;
            const delta = (to.y-floorY)*view.scale();
            if (delta >= -4 && delta <= 4) to.y = floorY;
        }
        rejected = view.page != measured || !trial.change(selected,view.page,to,single,rotate,planted,rules);
        if (!rejected) pose = trial.pose;
    }

    void finish(bool cancel)
    {
        if (!dragging) return;
        dragging = false;
        if (cancel || rejected) pose = steps[cursor].pose;
        else commit(trial);
        rejected = false;
    }
}
