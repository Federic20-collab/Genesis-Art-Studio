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
        rejected = false;
        advance();
        return true;
    }

    bool move(int index, Page page, Point target, bool only, bool pivotOnce = false,
              uint pinOnce = 0, BendRequest request = BendRequest.init)
    {
        if (!editing || dragging || page != measured || pinOnce > 3 ||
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
        const from = trial.pose.joints[selected].pixels(view.page);
        const to = Point(from.x+(p.x-grab.x)/view.scale(),from.y+(p.y-grab.y)/view.scale());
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
