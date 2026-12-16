// SPDX-License-Identifier: 0BSD
module studio.pose;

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

struct Pose
{
    bool present;
    JointPoint[jointCount] joints;

    bool valid() const
    {
        if (!present) return this == Pose.init;
        foreach (p; joints) if (!p.valid()) return false;
        return true;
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

    // Reject the whole request if even one dependent point leaves the page.
    bool place(int joint, Page page, Point target, bool single)
    {
        if (!present || joint < 0 || joint >= jointCount || !page.valid() ||
            !(target.x >= 0 && target.x <= page.width && target.y >= 0 && target.y <= page.height)) return false;
        const pt = JointPoint.fromPage(page,target);
        const dx = pt.x-joints[joint].x, dy = pt.y-joints[joint].y;
        auto next = this;
        foreach (i, ref p; next.joints)
        {
            if (i != joint && (single || !follows(cast(int)i,joint))) continue;
            p.x += dx;
            p.y += dy;
            if (!p.valid()) return false;
        }
        this = next;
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
    private Pose[limit+1] steps;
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
        steps[0] = pose;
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

    private bool commit(ref const Pose next)
    {
        if (next == steps[cursor]) return false;
        if (cursor == limit)
        {
            foreach (i; 0 .. limit) steps[i] = steps[i+1];
            --cursor;
        }
        steps[++cursor] = next;
        last = cursor;
        pose = next;
        advance();
        return true;
    }

    bool reset(Page page, ref const FigureGuides g, ref const Landmarks marks)
    {
        if (!editing || dragging) return false;
        const next = Pose.standing(page,g,marks);
        return next.present && commit(next);
    }

    bool history(bool redo)
    {
        if (!editing || dragging || (redo ? !redoCount() : !undoCount())) return false;
        cursor += redo ? 1 : -1;
        pose = steps[cursor];
        rejected = false;
        advance();
        return true;
    }

    bool move(int index, Page page, Point target, bool only)
    {
        if (!editing || dragging) return false;
        auto next = pose;
        if (!next.place(index,page,target,only)) return false;
        if (next == pose) return true;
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
        foreach (i, pt; pose.joints)
        {
            const q = view.screen(pt.pixels(view.page));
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
        grab = p;
        single = only;
        rejected = false;
        dragging = true;
        return true;
    }

    void slide(ref const View view, Point p)
    {
        if (!dragging) return;
        auto next = steps[cursor];
        const from = next.joints[selected].pixels(view.page);
        const to = Point(from.x+(p.x-grab.x)/view.scale(),from.y+(p.y-grab.y)/view.scale());
        rejected = !next.place(selected,view.page,to,single);
        if (!rejected) pose = next;
    }

    void finish(bool cancel)
    {
        if (!dragging) return;
        dragging = false;
        if (cancel || rejected) pose = steps[cursor];
        else { const next = pose; commit(next); }
        rejected = false;
    }
}
