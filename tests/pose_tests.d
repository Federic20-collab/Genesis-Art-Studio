// SPDX-License-Identifier: 0BSD
module pose_tests;

import studio.pose;
import studio.view : Page, Point, View, FigureGuides, Landmarks;
import studio.platform.swatchfile : GuideLayout, loadLayout, saveLayout, writeLayout, parseLayout;
import studio.platform.files : Block, unchanged, readProject, sameBytes;
import studio.editor : Editor;
import studio.live : Session;
import studio.document : Writer, saveProject;
import studio.layers : LayerStack;
import core.sys.windows.winbase;
import core.sys.windows.windef : DWORD;

private enum sample = "../../art/pose-001/Weight-Shift.gasguides"w;
private enum copy = "study.gasguides"w;
private enum drawing = "study.genart"w;
private __gshared PoseEditor guide;
private __gshared Session session;
private __gshared Editor editor;
private __gshared Block baseline;

private bool expect(string line, string reply, bool changed = false, bool held = false)
{
    char[4096] bytes = void;
    auto w = Writer(bytes[]);
    return session.request(line,w,drawing.ptr,baseline,editor,held) == changed && !w.failed &&
           w.used >= reply.length && bytes[0..reply.length] == reply;
}

private int layouts(ref GuideLayout layout)
{
    Block source, saved;
    scope(exit) { source.free(); saved.free(); }
    GuideLayout loaded;
    if (!readProject(sample.ptr,source) || !loadLayout(sample.ptr,layout) || !layout.pose.present ||
        !saveLayout(copy.ptr,layout) || !loadLayout(copy.ptr,loaded) || loaded != layout ||
        !readProject(copy.ptr,saved) || !sameBytes(saved,source)) return 11;
    // Bad names, a later schema and missing data may not replace the layout.
    if (parseLayout(source.bytes[0..$-15],loaded) || loaded != layout) return 12;
    saved.bytes["GenesisArtStudioGuides ".length] = '5';
    if (parseLayout(saved.bytes,loaded) || loaded != layout) return 13;
    saved.bytes["GenesisArtStudioGuides ".length] = '4';
    // Corrupt the separator before the final ordinate.
    saved.bytes[$-8] = '9';
    if (parseLayout(saved.bytes,loaded) || loaded != layout) return 14;
    auto invalid = layout;
    invalid.pose.joints[Joint.rightAnkle].x = poseUnit+1;
    if (saveLayout(copy.ptr,invalid) || !loadLayout(copy.ptr,loaded) || loaded != layout ||
        !unchanged(sample.ptr,source)) return 15;
    char[2048] text = void;
    foreach (i; 1 .. 4)
    {
        GuideLayout old;
        old.showFace = i == 2;
        if (i == 3) old.face.spacing = 64;
        auto w = Writer(text[]);
        if (!writeLayout(w,old) || text["GenesisArtStudioGuides ".length] != '0'+i ||
            !parseLayout(text[0..w.used],loaded) || loaded != old || loaded.pose.present) return 16;
    }
    return 0;
}

private int motion(ref const GuideLayout layout)
{
    const original = layout.pose;
    const page = Page(1000,2000);
    guide.load(original);
    if (!guide.begin(page,layout.figures,layout.landmarks) ||
        original.joints[Joint.leftElbow].pixels(page) != Point(221,682) ||
        original.joints[Joint.leftElbow].pixels(Page(500,1000)) != Point(110.5,341)) return 20;
    // Move the elbow by (40,-60). The wrist alone should follow.
    if (!guide.move(Joint.leftElbow,page,Point(261,622),false) ||
        guide.pose.joints[Joint.leftWrist].pixels(page) != Point(377,760)) return 21;
    foreach (i,p; original.joints)
        if ((i == Joint.leftElbow || i == Joint.leftWrist) != (p != guide.pose.joints[i])) return 22;
    const raised = guide.pose;
    if (!guide.history(false) || guide.pose != original || !guide.history(true) || guide.pose != raised) return 23;
    const rev = guide.revision;
    if (guide.move(Joint.leftElbow,page,Point(990,622),false) ||
        guide.move(Joint.leftElbow,page,Point(-1,500),true) ||
        guide.pose != raised || guide.revision != rev || guide.undoCount() != 1) return 24;
    if (!guide.move(Joint.rightKnee,page,Point(570,1444),false) ||
        guide.pose.joints[Joint.rightAnkle].pixels(page) != Point(541,1802) ||
        guide.pose.joints[Joint.rightHip] != original.joints[Joint.rightHip]) return 25;
    if (!guide.history(false) || !guide.move(Joint.rightKnee,page,Point(570,1444),true) ||
        guide.redoCount() || guide.pose.joints[Joint.rightAnkle] != original.joints[Joint.rightAnkle]) return 26;
    const changed = guide.pose;
    if (!guide.reset(page,layout.figures,layout.landmarks) || !guide.history(false) || guide.pose != changed)
        return 27;
    if (!guide.move(Joint.pelvis,page,Point(533,1040),false)) return 28;
    foreach (i,p; changed.joints)
        if (guide.pose.joints[i] != JointPoint(p.x+10000,p.y+10000)) return 29;
    GuideLayout current = layout;
    current.pose = guide.pose;
    GuideLayout reopened;
    if (!saveLayout(copy.ptr,current) || !loadLayout(copy.ptr,reopened) || reopened != current) return 30;

    guide.load(original);
    if (!guide.begin(page,layout.figures,layout.landmarks)) return 31;
    foreach (i; 1 .. 41)
        if (!guide.move(Joint.head,page,Point(471+i,236),true)) return 32;
    const finalPose = guide.pose;
    foreach (i; 0 .. PoseEditor.limit) if (!guide.history(false)) return 33;
    if (guide.history(false) || guide.pose.joints[Joint.head].pixels(page) != Point(479,236)) return 34;
    foreach (i; 0 .. PoseEditor.limit) if (!guide.history(true)) return 35;
    if (guide.history(true) || guide.pose != finalPose) return 36;
    foreach (size; [Page(1,1),Page(100,8192),Page(8192,100),Page(8192,8192)])
    {
        const pose = Pose.standing(size,layout.figures,layout.landmarks);
        if (!pose.present || !pose.valid()) return 37;
    }
    return 0;
}

private double distance(Point a, Point b)
{
    import core.math : sqrt;
    return sqrt((a.x-b.x)*(a.x-b.x)+(a.y-b.y)*(a.y-b.y));
}

// Check independently in document pixels, never in normalized guide units.
private bool lengths(ref const Pose before, ref const Pose after, Page page, int root)
{
    foreach (i; root .. root+2)
    {
        const a = distance(before.joints[i].pixels(page),before.joints[i+1].pixels(page));
        const b = distance(after.joints[i].pixels(page),after.joints[i+1].pixels(page));
        if (!(a-b <= 0.02 && b-a <= 0.02)) return false;
    }
    return true;
}

private int constraints(ref const GuideLayout layout)
{
    const original = layout.pose;
    const page = Page(1000,2000);
    guide.load(original);
    if (!guide.begin(page,layout.figures,layout.landmarks) || !guide.configure(true,0)) return 51;
    if (!guide.move(Joint.leftElbow,page,Point(261,622),false)) return 52;
    const turned = guide.pose;
    if (!lengths(original,turned,page,Joint.leftShoulder) ||
        turned.joints[Joint.leftElbow] != JointPoint(247152,344465) ||
        turned.joints[Joint.leftWrist] != JointPoint(377603,406679)) return 53;
    foreach (i,p; original.joints)
        if ((i == Joint.leftElbow || i == Joint.leftWrist) != (p != turned.joints[i])) return 54;
    if (!guide.history(false) || guide.pose != original || !guide.history(true) || guide.pose != turned) return 55;
    const token = guide.revision;
    // Repeating the same aim must not drift the wrist by one layout unit.
    if (!guide.move(Joint.leftElbow,page,Point(261,622),false) ||
        guide.pose != turned || guide.revision != token) return 79;
    if (guide.move(Joint.leftElbow,page,Point(297,448),false) ||
        guide.move(Joint.leftElbow,page,Point(261,622),true) ||
        guide.move(Joint.leftWrist,page,Point(261,622),true) ||
        guide.revision != token || guide.pose != turned) return 56;
    if (!guide.move(Joint.leftWrist,page,Point(370,728),false) ||
        guide.pose.joints[Joint.leftElbow] != turned.joints[Joint.leftElbow] ||
        guide.pose.joints[Joint.leftWrist] == turned.joints[Joint.leftWrist] ||
        !lengths(original,guide.pose,page,Joint.leftShoulder)) return 57;
    if (!guide.move(Joint.rightKnee,page,Point(570,1444),false) ||
        !lengths(original,guide.pose,page,Joint.rightHip) ||
        !guide.move(Joint.rightAnkle,page,Point(512,1800),false) ||
        !lengths(original,guide.pose,page,Joint.rightHip)) return 58;

    foreach (uint pins; 1 .. 4)
    {
        guide.load(original);
        if (!guide.begin(page,layout.figures,layout.landmarks) || !guide.configure(false,pins) ||
            !guide.move(Joint.pelvis,page,Point(548,1060),false)) return 59;
        const moved = guide.pose;
        foreach (side; 0 .. 2)
        {
            const hip = Joint.leftHip+side*3;
            if (!lengths(original,moved,page,hip)) return 60;
            if (pins & (1u<<side))
            {
                if (moved.joints[hip+2] != original.joints[hip+2] ||
                    moved.joints[hip+1] != (side ? JointPoint(734665,753679) : JointPoint(447273,747687))) return 61;
                if (guide.move(hip+1,page,Point(500,1480),false) || guide.move(hip+2,page,Point(500,1800),true)) return 62;
            }
            else foreach (i; hip+1 .. hip+3)
                if (moved.joints[i] != JointPoint(original.joints[i].x+25000,original.joints[i].y+20000)) return 63;
        }
        foreach (i,p; original.joints)
            if ((i <= Joint.leftHip || i == Joint.rightHip) &&
                moved.joints[i] != JointPoint(p.x+25000,p.y+20000)) return 64;
        if (guide.undoCount() != 1 || !guide.history(false) || guide.pose != original ||
            !guide.history(true) || guide.pose != moved || !guide.history(false)) return 65;
        // Ankle would leave the page if translated. Anchoring it is legal.
        if (pins == 3 && (!guide.move(Joint.pelvis,page,Point(523,1220),false) ||
            !guide.history(false) || guide.pose != original)) return 66;
    }
    // Left leg can reach this hip shift. The right cannot. Reject both.
    const rev = guide.revision;
    if (guide.move(Joint.pelvis,page,Point(403,1020),false) || guide.pose != original ||
        guide.revision != rev || guide.undoCount() || !guide.redoCount()) return 67;
    if (!guide.configure(true,1) || !guide.move(Joint.pelvis,page,Point(403,1020),false) ||
        !guide.history(false) || guide.pose != original) return 68;
    if (!guide.move(Joint.leftHip,page,Point(425,1042),false) ||
        !lengths(original,guide.pose,page,Joint.leftHip) ||
        guide.pose.joints[Joint.leftAnkle] != original.joints[Joint.leftAnkle]) return 69;
    GuideLayout current = layout;
    current.pose = guide.pose;
    GuideLayout reopened;
    if (!saveLayout(copy.ptr,current) || !loadLayout(copy.ptr,reopened) || reopened != current) return 70;

    // Repeated rotations and alternating hip motions must not accumulate
    // rounding error, including after history rolls over on a large page.
    const large = Page(4096,8192);
    guide.load(original);
    if (!guide.begin(large,layout.figures,layout.landmarks) || !guide.configure(true,3)) return 71;
    foreach (i; 0 .. 256)
    {
        if (!guide.move(Joint.leftElbow,large,Point(870+i,2570),false) ||
            !guide.move(Joint.pelvis,large,Point(2170+i%21,4300+i%37),false) ||
            !lengths(original,guide.pose,large,Joint.leftShoulder) ||
            !lengths(original,guide.pose,large,Joint.leftHip) ||
            !lengths(original,guide.pose,large,Joint.rightHip) ||
            guide.pose.joints[Joint.leftAnkle] != original.joints[Joint.leftAnkle] ||
            guide.pose.joints[Joint.rightAnkle] != original.joints[Joint.rightAnkle]) return 72;
    }
    const last = guide.pose;
    foreach (i; 0 .. 32) if (!guide.history(false)) return 73;
    foreach (i; 0 .. 32) if (!guide.history(true)) return 74;
    if (guide.pose != last) return 75;

    // Exactly straight legs bend toward their own side of the page.
    Pose straight = original;
    foreach (i; 1 .. 3)
    {
        straight.joints[Joint.leftHip+i].x = straight.joints[Joint.leftHip].x;
        straight.joints[Joint.rightHip+i].x = straight.joints[Joint.rightHip].x;
    }
    guide.load(straight);
    if (!guide.begin(page,layout.figures,layout.landmarks) || !guide.configure(false,3) ||
        !guide.move(Joint.pelvis,page,Point(523,1060),false) ||
        guide.pose.joints[Joint.leftKnee].x >= straight.joints[Joint.leftHip].x ||
        guide.pose.joints[Joint.rightKnee].x <= straight.joints[Joint.rightHip].x ||
        !lengths(straight,guide.pose,page,Joint.leftHip) ||
        !lengths(straight,guide.pose,page,Joint.rightHip)) return 80;
    // Disallow collapsed limbs and ambiguous targets without invalid numbers.
    Pose collapsed = original;
    collapsed.joints[Joint.rightAnkle] = collapsed.joints[Joint.rightKnee];
    collapsed.joints[Joint.leftElbow] = collapsed.joints[Joint.leftShoulder];
    guide.load(collapsed);
    if (!guide.begin(page,layout.figures,layout.landmarks) || !guide.configure(true,2) ||
        guide.move(Joint.pelvis,page,Point(548,1060),false) ||
        guide.move(Joint.leftElbow,page,Point(261,622),false) ||
        guide.pose != collapsed || guide.undoCount()) return 76;
    return 0;
}

private int bends(ref const GuideLayout layout)
{
    const page = Page(1000,2000);
    const original = layout.pose;
    enum arm = 0, leg = 2;
    const high = Point(548,1060);
    guide.load(original);
    if (!guide.begin(page,layout.figures,layout.landmarks) || guide.hasBends ||
        guide.setBend(-1,Bend(1,45)) || guide.setBend(4,Bend(1,45)) ||
        guide.setBend(leg,Bend(2,0)) || guide.setBend(leg,Bend(0,180)) ||
        guide.setBend(arm,Bend(0,32)) || guide.undoCount()) return 81;
    if (bendDegrees(original,arm,page) != 58 || bendDegrees(original,leg,page) != 0 ||
        bendSide(original,arm) != 1 || bendSide(original,leg) != -1) return 82;
    if (!guide.configure(false,3) || !guide.setBend(leg,Bend(1,30))) return 83;
    const token = guide.revision;
    if (guide.setBend(leg,Bend(1,30)) || guide.move(Joint.pelvis,page,high,false) ||
        guide.pose != original || guide.revision != token || guide.undoCount()) return 84;
    if (!guide.setBend(leg,Bend(1,45)) || !guide.move(Joint.pelvis,page,high,false)) return 85;
    const left = guide.pose;
    if (left.joints[Joint.leftKnee] != JointPoint(218822,718914) ||
        left.joints[Joint.rightKnee] != JointPoint(734665,753679) ||
        bendDegrees(left,leg,page) != 32 || bendSide(left,leg) != 1 ||
        !lengths(original,left,page,Joint.leftHip) || !lengths(original,left,page,Joint.rightHip) ||
        left.joints[Joint.leftAnkle] != original.joints[Joint.leftAnkle] ||
        left.joints[Joint.rightAnkle] != original.joints[Joint.rightAnkle]) return 86;
    guide.selected = Joint.leftKnee;
    if (!guide.setBend(leg,Bend(-1,45)) || !guide.applyBend() || guide.undoCount() != 2 ||
        guide.pose.joints[Joint.leftKnee] != JointPoint(447273,747687) ||
        !lengths(original,guide.pose,page,Joint.leftHip)) return 87;
    const right = guide.pose;
    foreach (i,p; left.joints) if (i != Joint.leftKnee && right.joints[i] != p) return 88;
    if (!guide.applyBend() || guide.undoCount() != 2 || !guide.history(false) || guide.pose != left ||
        !guide.history(true) || guide.pose != right || !guide.history(false) || !guide.history(false) ||
        guide.pose != original || !guide.setBend(3,Bend(0,30))) return 89;
    // The second knee fails after the first was solved. No partial change.
    if (guide.move(Joint.pelvis,page,high,false) || guide.pose != original ||
        guide.redoCount() != 2 || !guide.setBend(3,Bend.init) || !guide.setBend(leg,Bend(1,15)) ||
        !guide.move(Joint.pelvis,page,Point(548,1030),false) ||
        guide.pose.joints[Joint.leftKnee] != JointPoint(292344,720358) ||
        bendDegrees(guide.pose,leg,page) != 11 || !guide.history(false)) return 90;

    // Flip the elbow about the shoulder-wrist chord, then reach a new tip.
    guide.selected = Joint.leftWrist;
    if (!guide.setBend(arm,Bend(-1,60)) || !guide.applyBend() || guide.selected != Joint.leftWrist ||
        guide.pose.joints[Joint.leftElbow] != JointPoint(421010,330247) ||
        !lengths(original,guide.pose,page,Joint.leftShoulder)) return 91;
    foreach (i,p; original.joints) if (i != Joint.leftElbow && guide.pose.joints[i] != p) return 92;
    const mirror = guide.pose;
    if (guide.move(Joint.leftWrist,page,Point(340,816),false) ||
        guide.move(Joint.leftWrist,page,Point(351,859),true) ||
        guide.move(Joint.leftElbow,page,Point(351,859),true) ||
        guide.move(Joint.leftWrist,page,Point(297,448),false) ||
        guide.pose != mirror || !guide.move(Joint.leftWrist,page,Point(351,859),false) ||
        guide.pose.joints[Joint.leftWrist].pixels(page) != Point(351,859) ||
        guide.pose.joints[Joint.leftElbow] != JointPoint(377114,340312) ||
        !lengths(original,guide.pose,page,Joint.leftShoulder) ||
        !guide.history(false) || guide.pose != mirror || !guide.history(false) || guide.pose != original) return 93;
    // A lower-segment pivot respects the angle cap even when the desired
    // side is unrestricted. A free elbow may not bypass an active limit.
    if (!guide.configure(true,0) || !guide.setBend(arm,Bend(0,60)) ||
        guide.move(Joint.leftWrist,page,Point(221,500),false) ||
        !guide.move(Joint.leftWrist,page,Point(221,800),false) ||
        !lengths(original,guide.pose,page,Joint.leftShoulder) || !guide.history(false)) return 94;
    guide.close(true);
    if (!guide.begin(page,layout.figures,layout.landmarks) || !guide.hasBends || guide.bend(arm) != Bend(0,60))
        return 95;
    Pose straight = original;
    straight.joints[Joint.leftKnee].x = straight.joints[Joint.leftHip].x;
    straight.joints[Joint.leftAnkle].x = straight.joints[Joint.leftHip].x;
    guide.load(straight);
    if (guide.hasBends || guide.pins || guide.pivots || !guide.begin(page,layout.figures,layout.landmarks) ||
        !guide.setBend(leg,Bend(-1,45)) || !guide.configure(false,1) ||
        !guide.move(Joint.pelvis,page,Point(523,1060),false) || bendSide(guide.pose,leg) != -1 ||
        !lengths(straight,guide.pose,page,Joint.leftHip) || !guide.history(false) || guide.pose != straight)
        return 96;
    if (!guide.setBend(leg,Bend(1,45)) || !guide.move(Joint.pelvis,page,Point(523,1060),false) ||
        bendSide(guide.pose,leg) != 1 || guide.pose.joints[Joint.leftAnkle] != straight.joints[Joint.leftAnkle])
        return 97;
    // Repeated endpoint changes on a large page keep the original lengths.
    guide.load(original);
    const large = Page(4096,8192);
    if (!guide.begin(large,layout.figures,layout.landmarks) || !guide.configure(false,3) ||
        !guide.setBend(leg,Bend(1,45)) || !guide.setBend(arm,Bend(-1,60))) return 98;
    foreach (i; 0 .. 256)
    {
        // The previous pelvic shift carries the shoulder. Keep each reach
        // inside the same 60 degree arc relative to that moving shoulder.
        const root = guide.pose.joints[Joint.leftShoulder].pixels(large);
        if (!guide.move(Joint.leftWrist,large,Point(root.x+200+i%20,root.y+1580+i%53),false)) return 2000+i;
        if (!guide.move(Joint.pelvis,large,Point(2160+i%21,4300+i%37),false)) return 3000+i;
        if (bendSide(guide.pose,arm) != -1 || bendSide(guide.pose,leg) != 1) return 4000+i;
        if (guide.pose.joints[Joint.leftAnkle] != original.joints[Joint.leftAnkle] ||
            !lengths(original,guide.pose,large,Joint.leftHip) ||
            !lengths(original,guide.pose,large,Joint.leftShoulder)) return 5000+i;
    }
    return 0;
}

private int footChecks(ref const GuideLayout layout)
{
    const original = layout.pose;
    const page = Page(1000,2000);
    guide.load(original);
    if (!guide.begin(page,layout.figures,layout.landmarks) ||
        guide.feet(FootAction.liftLeft,page) || !guide.feet(FootAction.add,page)) return 110;
    const initial = guide.pose;
    const both = initial.ground.support;
    if (initial.joints != original.joints || initial.handleCount != 21 ||
        initial.ground.floor != 948000 || both.first != 124000 || both.last != 697000 ||
        both.feet != [Contact.sole,Contact.sole] || !both.contains(523000) ||
        !guide.history(false) || guide.pose != original || guide.selected >= jointCount ||
        !guide.history(true) || guide.pose != initial || !guide.configure(false,3)) return 111;
    if (!guide.feet(FootAction.liftLeft,page)) return 112;
    const raised = guide.pose;
    const one = raised.ground.support;
    if (one.first != 549000 || one.last != 697000 || one.contains(523000) ||
        one.feet != [Contact.air,Contact.sole] || raised.joints != initial.joints ||
        !guide.history(false) || guide.pose != initial || !guide.history(true) || guide.pose != raised)
        return 113;
    if (!guide.feet(FootAction.liftRight,page) || guide.pose.ground.support.present ||
        !guide.feet(FootAction.leftHeel,page,Point(272,1896))) return 114;
    const point = guide.pose.ground.support;
    if (!point.present || point.first != 272000 || point.last != point.first ||
        point.feet[0] != Contact.heel || !point.contains(272000) ||
        !guide.feet(FootAction.leftToe,page,Point(124,1900)) ||
        guide.pose.ground.support.present || guide.pose.ground.support.feet[0] != Contact.below ||
        !guide.feet(FootAction.plantLeft,page) || !guide.feet(FootAction.leftHeel,page,Point(272,1850)) ||
        guide.pose.ground.support.feet[0] != Contact.toe) return 115;
    if (!guide.feet(FootAction.floor,page,Point(0,1910)) || guide.pose.ground.support.present ||
        guide.pose.joints != initial.joints || !guide.feet(FootAction.leftToe,page,Point(139,1886),true) ||
        guide.pose.ground.marks[0] != JointPoint(287000,920000)) return 116;
    const token = guide.revision;
    const keep = guide.pose;
    if (guide.feet(FootAction.leftToe,page,Point(999,1886),true) ||
        guide.feet(FootAction.floor,page,Point(0,2001)) || guide.pose != keep || guide.revision != token)
        return 117;
    GuideLayout current = layout;
    current.pose = keep;
    GuideLayout reopened;
    if (!saveLayout(copy.ptr,current) || !loadLayout(copy.ptr,reopened) || reopened != current ||
        reopened.pose.ground.marks[0].pixels(Page(500,1000)) != Point(143.5,920)) return 118;
    char[2048] text = void;
    auto w = Writer(text[]);
    if (!writeLayout(w,current) || text["GenesisArtStudioGuides ".length] != '5' ||
        parseLayout(text[0..w.used-12],reopened) || reopened != current) return 119;
    text["GenesisArtStudioGuides ".length] = '6';
    if (parseLayout(text[0..w.used],reopened) || reopened != current) return 120;
    text["GenesisArtStudioGuides ".length] = '4';
    if (parseLayout(text[0..w.used],reopened) || reopened != current) return 121;
    auto bad = current;
    bad.pose.ground.floor = poseUnit+1;
    if (saveLayout(copy.ptr,bad) || !loadLayout(copy.ptr,reopened) || reopened != current) return 122;
    if (!guide.feet(FootAction.remove,page) || guide.pose != original || guide.selected >= jointCount ||
        !guide.history(false) || guide.pose != keep) return 123;
    guide.load(initial);
    if (!guide.begin(page,layout.figures,layout.landmarks) || !guide.configure(false,3) ||
        !guide.setBend(2,Bend(1,45)) || !guide.move(Joint.pelvis,page,Point(548,1060),false) ||
        guide.pose.ground != initial.ground || !guide.history(false) || guide.pose != initial) return 124;
    // The pinned leg stays planted. Both free marks travel with their ankle.
    if (!guide.configure(false,1) || !guide.move(Joint.rightAnkle,page,Point(561,1792),false) ||
        guide.pose.ground.marks[2] != JointPoint(529000,928000) ||
        guide.pose.ground.marks[3] != JointPoint(677000,928000) ||
        guide.pose.ground.support.feet != [Contact.sole,Contact.air] ||
        !guide.history(false) || guide.pose != initial ||
        guide.move(Joint.rightAnkle,page,Point(900,1832),false) || guide.pose != initial || !guide.redoCount())
        return 125;
    // Reset and Undo restore the full guide, including contacts.
    if (!guide.reset(page,layout.figures,layout.landmarks) || guide.pose.ground.present ||
        !guide.history(false) || guide.pose != initial) return 126;
    foreach (size; [Page(1,1),Page(100,8192),Page(8192,100),Page(8192,8192)])
    {
        guide.load(original);
        if (!guide.begin(size,layout.figures,layout.landmarks) || !guide.feet(FootAction.add,size) ||
            !guide.pose.valid || !guide.pose.ground.support.present) return 127;
    }
    return 0;
}

private int proportionChecks(ref const GuideLayout layout)
{
    const page = Page(1000,2000);
    guide.load(layout.pose);
    if (!guide.begin(page,layout.figures,layout.landmarks) || !guide.feet(FootAction.add,page) ||
        !guide.configure(true,3)) return 140;
    const start = guide.pose;
    // Independent tilted-axis projections in the original 1000 x 2000 layout.
    static immutable JointPoint[jointCount] a = [
        JointPoint(523000,510000), JointPoint(510591,401186), JointPoint(487683,205512),
        JointPoint(472683,132512), JointPoint(272931,239577), JointPoint(196931,356577),
        JointPoint(312931,425577), JointPoint(711435,221447), JointPoint(783435,368447),
        JointPoint(759435,505447), JointPoint(424361,501780), JointPoint(327680,723390),
        JointPoint(240000,918000), JointPoint(621639,518220), JointPoint(605319,736610),
        JointPoint(581000,916000)];
    static immutable JointPoint[jointCount] b = [
        JointPoint(523000,510000), JointPoint(509371,390483), JointPoint(484209,175562),
        JointPoint(469209,102562), JointPoint(319287,207567), JointPoint(243287,324567),
        JointPoint(359287,393567), JointPoint(658131,193557), JointPoint(730131,340557),
        JointPoint(706131,477557), JointPoint(392796,499150), JointPoint(311898,722075),
        JointPoint(240000,918000), JointPoint(653204,520850), JointPoint(621102,737925),
        JointPoint(581000,916000)];
    const initial = guide.revision;
    if (!guide.proportions(page,[440.0,200,610]) || guide.pose.joints != a ||
        guide.pose.ground != start.ground || guide.undoCount() != 2 || guide.revision != initial+1 ||
        !lengths(start,guide.pose,page,Joint.leftShoulder) || !lengths(start,guide.pose,page,Joint.rightShoulder))
        return 141;
    const first = guide.pose;
    if (!guide.proportions(page,[440.0,200,610]) || guide.revision != initial+1 ||
        !guide.history(false) || guide.pose != start) return 142;
    const token = guide.revision;
    if (guide.proportions(page,[440.0,200,1200]) || guide.proportions(page,[1000.0,0,0]) ||
        guide.proportions(page,[440.0,0.5,0]) || guide.proportions(page,[double.nan,0,0]) ||
        guide.proportions(Page(999,2000),[0.0,200,0]) || guide.pose != start ||
        guide.revision != token || !guide.history(true) || guide.pose != first) return 143;
    // The pinned solver must use the changed leg dimensions, including
    // after undoing and redoing the combined resize.
    if (!guide.move(Joint.pelvis,page,Point(523,1040),false) ||
        !lengths(first,guide.pose,page,Joint.leftHip) || !lengths(first,guide.pose,page,Joint.rightHip) ||
        guide.pose.ground != start.ground || !guide.history(false) || !guide.history(false) ||
        guide.pose != start) return 144;
    if (bendSide(start,2) != -1 || !guide.setBend(2,Bend(1,45)) || guide.proportions(page,[340.0,264,670]) ||
        guide.pose != start || !guide.setBend(2,Bend(-1,45)) ||
        !guide.proportions(page,[340.0,264,670]) || guide.pose.joints != b ||
        guide.pose.ground != start.ground || guide.redoCount() || guide.pins != 3 || !guide.pivots) return 145;
    const second = guide.pose;
    GuideLayout saved = layout, again;
    saved.pose = second;
    if (!saveLayout(copy.ptr,saved) || !loadLayout(copy.ptr,again) || again != saved) return 146;
    foreach (i, target; [340.0,264,670])
    {
        const d = again.pose.measure(cast(int)i,Page(500,1000))-target*0.5;
        if (d < -0.002 || d > 0.002) return 147;
    }
    if (!guide.history(false) || guide.pose != start || !guide.history(true) || guide.pose != second ||
        !guide.feet(FootAction.liftRight,page) || !guide.proportions(page,[390.0,0,0]) ||
        guide.pose.ground.support.feet != [Contact.sole,Contact.air] ||
        guide.pose.joints[Joint.leftHip .. jointCount] != b[Joint.leftHip .. jointCount]) return 148;
    guide.close(true);
    if (guide.proportions(page,[410.0,0,0])) return 149;
    Pose flat = layout.pose;
    flat.joints[Joint.leftHip] = flat.joints[Joint.rightHip];
    guide.load(flat);
    if (!guide.begin(page,layout.figures,layout.landmarks) || guide.proportions(page,[410.0,250,0]) ||
        guide.pose != flat || guide.undoCount() || !guide.proportions(page,[410.0,0,0])) return 150;
    return 0;
}

private int formChecks(ref const GuideLayout layout)
{
    const page = Page(1000,2000);
    BodyForms settings;
    settings.present = true;
    settings.settings[0] = [90,55,60,30];
    settings.settings[1] = [120,35,75,-25];
    // Independent projections of both turned forms on both tilted builds.
    static immutable Point[4] centers = [Point(500.09844,607.80364),
        Point(521.01456,985.17952),
        Point(497.59366,564.45606),
        Point(520.81936,981.75456)];
    static immutable Point[4] fronts = [Point(61.39245,21.64266),
        Point(-40.98867,14.57089),
        Point(47.43968,16.72375),
        Point(-54.10508,19.23399)];
    static immutable Point[4] lateral = [Point(168.77845,-39.6669),
        Point(105.11887,30.8268),
        Point(130.41966,-30.65205),
        Point(138.75758,40.69057)];
    static immutable Point[4] vertical = [Point(13.35304,161.48271),
        Point(-16.95175,101.70947),
        Point(14.66695,177.36641),
        Point(-18.61842,111.71392)];
    foreach (build; 0 .. 2)
    {
        guide.load(layout.pose);
        if (!guide.begin(page,layout.figures,layout.landmarks) || !guide.feet(FootAction.add,page) ||
            !guide.configure(true,3) || !guide.proportions(page,build ? [340.0,264,670] : [440.0,200,610]))
            return 160;
        const before = guide.pose;
        const rev = guide.revision;
        if (!guide.setForms(settings) || !guide.setForms(settings) || guide.revision != rev+1 ||
            guide.pose.joints != before.joints || guide.pose.ground != before.ground ||
            guide.pose.ground.support.feet != [Contact.sole,Contact.sole] ||
            guide.undoCount() != 3 || guide.pins != 3 || !guide.pivots) return 161;
        const after = guide.pose;
        foreach (part; 0 .. 2)
        {
            const i = build*2+part;
            const f = after.projectForm(part,page);
            if (!f.present || distance(f.center,centers[i]) > 0.001 ||
                distance(f.forward,fronts[i]) > 0.001 || distance(f.lateral,lateral[i]) > 0.001 ||
                distance(f.vertical,vertical[i]) > 0.001) return 162;
            // Each support radius of the silhouette must equal that of
            // the projected ellipsoid, including along a diagonal.
            import studio.curves : dot;
            foreach (dir; [Point(1,0),Point(0,1),Point(0.6,0.8)])
            {
                const x = dot(dir,f.lateral), y = dot(dir,f.vertical), z = dot(dir,f.forward);
                const u = dot(dir,f.rimX), v = dot(dir,f.rimY);
                const diff = x*x+y*y+z*z-u*u-v*v;
                if (!(diff > -0.0001 && diff < 0.0001)) return 163;
            }
        }
        if (!guide.history(false) || guide.pose != before) return 164;
        const undoRevision = guide.revision;
        foreach (i; 0 .. fieldCount)
        {
            auto bad = settings;
            bad.settings[0][i] = formMax[i]+1;
            if (guide.setForms(bad)) return 165;
            bad.settings[0][i] = formMin[i]-1;
            if (guide.setForms(bad)) return 166;
        }
        if (guide.revision != undoRevision || !guide.history(true) || guide.pose != after) return 167;
        GuideLayout state = layout, again;
        state.pose = after;
        if (!saveLayout(copy.ptr,state) || !loadLayout(copy.ptr,again) || again != state) return 168;
        const half = again.pose.projectForm(0,Page(500,1000));
        if (distance(Point(half.center.x*2,half.center.y*2),centers[build*2]) > 0.001 ||
            distance(Point(half.forward.x*2,half.forward.y*2),fronts[build*2]) > 0.001) return 169;
        char[2048] bytes = void;
        auto w = Writer(bytes[]);
        if (!writeLayout(w,state) || bytes["GenesisArtStudioGuides ".length] != '6' ||
            parseLayout(bytes[0..w.used-6],again) || again != state) return 170;
        bytes[w.used-3] = '9'; // -25 becomes -95
        if (parseLayout(bytes[0..w.used],again) || again != state) return 171;
        bytes[w.used-3] = '2';
        bytes["GenesisArtStudioGuides ".length] = '7';
        if (parseLayout(bytes[0..w.used],again) || again != state) return 172;
        bytes["GenesisArtStudioGuides ".length] = '5';
        if (parseLayout(bytes[0..w.used],again) || again != state) return 173;
        if (!guide.feet(FootAction.remove,page)) return 174;
        state.pose = guide.pose;
        if (!saveLayout(copy.ptr,state) || !loadLayout(copy.ptr,again) || again != state ||
            !again.pose.forms.present || again.pose.ground.present) return 175;
        const off = BodyForms.init;
        if (!guide.setForms(off) || guide.pose.forms.present || !guide.history(false) ||
            guide.pose != state.pose || !guide.history(false) || guide.pose != after) return 176;
        if (!guide.proportions(page,[400.0,0,0]) || guide.pose.forms != settings ||
            guide.pose.ground != before.ground || guide.pose.projectForm(0,page).width < 359.99 ||
            guide.pose.projectForm(0,page).width > 360.01) return 177;
        guide.close(true);
        if (guide.setForms(off)) return 178;
    }
    Pose collapsed = layout.pose;
    collapsed.forms = settings;
    collapsed.joints[Joint.rightShoulder] = collapsed.joints[Joint.leftShoulder];
    if (collapsed.projectForm(0,page).present || !collapsed.projectForm(1,page).present) return 179;
    collapsed.joints[Joint.neck] = collapsed.joints[Joint.pelvis];
    if (collapsed.projectForm(1,page).present) return 180;
    return 0;
}

private int viewChecks(ref const GuideLayout layout)
{
    import studio.curves : dot;
    import core.math : sqrt;
    const page = Page(1000,2000);
    // Independent pinhole reference. Sample the circle of tangency from
    // the eye in unit-sphere coordinates, then project its points.
    // Order A/B, high/level/low, ribs/pelvis. Front pole, then extrema
    // along the horizontal, vertical and (0.6,0.8) directions.
    static immutable double[8][12] expected = [
        [566.20269,651.36462,315.74035,674.85263,439.73367,772.16181,626.71431,937.15787],
        [475.76418,1030.0837,408.63464,635.65336,878.97683,1092.08417,984.79496,1218.62665],
        [562.17203,596.90729,312.65755,676.78447,439.56279,775.86206,609.21206,956.79304],
        [482.58365,989.93498,406.93079,637.51483,877.62387,1094.33235,988.49806,1215.73429],
        [557.33557,544.13168,311.0999,680.04034,450.76814,767.74557,601.94512,967.55],
        [489.65654,946.73038,405.09966,638.88368,881.26064,1091.62832,994.91265,1209.78851],
        [547.98159,597.57632,355.77642,633.63808,386.45035,733.57437,589.21958,900.44892],
        [460.65202,1041.46229,372.95965,671.86399,856.91732,1109.86786,951.71987,1248.60246],
        [544.80421,556.06353,353.77821,635.57576,380.2487,748.5508,574.2076,922.44438],
        [469.65891,988.08552,371.01747,674.45854,862.54212,1103.50322,960.07823,1240.04364],
        [541.22135,515.82523,352.71979,638.0914,404.12487,732.78981,582.84936,921.1691],
        [479.12341,930.63053,368.58205,676.53913,863.76806,1101.23188,967.20971,1231.86296]];
    foreach (build; 0 .. 2)
    {
        guide.load(layout.pose);
        if (!guide.begin(page,layout.figures,layout.landmarks) || !guide.feet(FootAction.add,page) ||
            !guide.configure(true,3) || !guide.proportions(page,build ? [340.0,264,670] : [440.0,200,610]))
            return 190;
        BodyForms forms;
        forms.present = true;
        forms.settings[0] = [90,55,60,30];
        forms.settings[1] = [120,35,75,-25];
        if (!guide.setForms(forms)) return 191;
        const base = guide.pose;
        GuideLayout state = layout, again;
        state.pose = base;
        char[2048] legacy = void;
        auto old = Writer(legacy[]);
        if (!writeLayout(old,state) || legacy["GenesisArtStudioGuides ".length] != '6') return 192;
        foreach (step, pitch; [30,0,-30])
        {
            forms.view = FormView(pitch,60);
            const before = guide.revision;
            if (!guide.setForms(forms) || !guide.setForms(forms) || guide.revision != before+1 ||
                guide.pose.joints != base.joints || guide.pose.forms.settings != base.forms.settings ||
                guide.pose.ground != base.ground || guide.pins != 3 || !guide.pivots ||
                guide.undoCount() != 4) return 193;
            const changed = guide.pose;
            foreach (part; 0 .. 2)
            {
                const f = changed.projectForm(part,page);
                const refRow = expected[build*6+step*2+part];
                if (!f.present || !f.inverse || f.center != base.projectForm(part,page).center ||
                    distance(f.sample(1,0,1),Point(refRow[0],refRow[1])) > 0.001 ||
                    f.behind(1,0,1) || !f.behind(2,0,-1)) return 194;
                foreach (i, dir; [Point(1,0),Point(0,1),Point(0.6,0.8)])
                {
                    const x = dot(dir,f.rimX), y = dot(dir,f.rimY);
                    const center = dot(dir,f.rimCenter), radius = sqrt(x*x+y*y);
                    const lo = center-radius-refRow[2+2*i], hi = center+radius-refRow[3+2*i];
                    if (!(lo >= -0.001 && lo <= 0.001 && hi >= -0.001 && hi <= 0.001)) return 195;
                }
            }
            state.pose = changed;
            if (!saveLayout(copy.ptr,state) || !loadLayout(copy.ptr,again) || again != state) return 196;
            const half = again.pose.projectForm(0,Page(500,1000)).sample(1,0,1);
            if (distance(Point(half.x*2,half.y*2),changed.projectForm(0,page).sample(1,0,1)) > 0.001)
                return 197;
            char[2048] bytes = void;
            auto w = Writer(bytes[]);
            if (!writeLayout(w,state) || bytes["GenesisArtStudioGuides ".length] != '7' ||
                parseLayout(bytes[0..w.used-4],again) || again != state) return 198;
            bytes["GenesisArtStudioGuides ".length] = '6';
            if (parseLayout(bytes[0..w.used],again) || again != state) return 199;
            bytes["GenesisArtStudioGuides ".length] = '8';
            if (parseLayout(bytes[0..w.used],again) || again != state) return 200;
            if (!guide.history(false) || guide.pose != base) return 201;
            const token = guide.revision;
            foreach (bad; [FormView(61,1),FormView(-61,0),FormView(30,101),FormView(0,-1)])
            {
                forms.view = bad;
                if (guide.setForms(forms) || guide.revision != token) return 202;
            }
            if (!guide.history(true) || guide.pose != changed || !guide.history(false)) return 203;
        }
        forms.view = FormView(-60,100);
        if (!guide.setForms(forms) || !guide.feet(FootAction.remove,page)) return 204;
        state.pose = guide.pose;
        if (!saveLayout(copy.ptr,state) || !loadLayout(copy.ptr,again) || again != state ||
            !guide.history(false)) return 205;
        forms.view = FormView.init;
        if (!guide.setForms(forms) || guide.pose != base) return 206;
        state.pose = guide.pose;
        char[2048] reencoded = void;
        auto back = Writer(reencoded[]);
        if (!writeLayout(back,state) || reencoded[0..back.used] != legacy[0..old.used]) return 207;
    }
    return 0;
}

private int headChecks(ref const GuideLayout layout)
{
    const page = Page(1000,2000);
    // Independent controls from longitude = turn + asin(signed spacing).
    // For each frame compare left eye, centerline crossing and right eye.
    static immutable int[5][5] fields = [[0,0,0,48,50],[30,25,0,48,50],[-30,-25,0,48,50],[60,-45,0,35,65],[-60,45,0,65,25]];
    static immutable double[6][5] reference = [
        [423.458079,231.120000,471.000000,231.120000,518.541921,231.120000],
        [466.263158,227.630245,508.240510,251.865880,540.893093,270.717858],
        [401.106907,270.717858,433.759490,251.865880,475.736842,227.630245],
        [457.445446,139.322824,470.602065,162.110757,499.168250,211.588841],
        [525.748245,214.373257,534.790994,198.710757,541.795478,186.578636]];
    foreach (mode; 0 .. 6)
    {
        guide = PoseEditor.init;
        guide.load(layout.pose);
        if (!guide.begin(page,layout.figures,layout.landmarks)) return 210;
        if ((mode & 1) && !guide.feet(FootAction.add,page)) return 211;
        BodyForms forms;
        forms.present = mode >= 2;
        if (mode >= 4) forms.view = FormView(-30,60);
        if (!guide.setForms(forms)) return 212;
        const base = guide.pose;
        const count = guide.undoCount();
        GuideLayout state = layout, again;
        state.pose = base;
        char[2048] legacy = void;
        auto old = Writer(legacy[]);
        if (!writeLayout(old,state)) return 213;
        foreach (step, row; fields)
        {
            HeadGuide head;
            head.present = true;
            head.settings = row;
            const token = guide.revision;
            if (!guide.setHead(head) || !guide.setHead(head) || guide.revision != token+1 ||
                guide.undoCount() != count+1 || guide.pose.joints != base.joints ||
                guide.pose.ground != base.ground || guide.pose.forms != base.forms) return 214;
            const changed = guide.pose;
            const h = changed.projectHead(page);
            const Point[3] points = [h.eye(false),h.surface(0,h.eyeY),h.eye(true)];
            foreach (i,p; points)
                if (!(distance(p,Point(reference[step][2*i],reference[step][2*i+1])) < 0.001)) return 215;
            if (!(points[0].x < points[1].x && points[1].x < points[2].x) ||
                !(distance(h.plane(0,-1),h.plane(0,1)) > 243.999)) return 216;
            state.pose = changed;
            if (!saveLayout(copy.ptr,state) || !loadLayout(copy.ptr,again) || again != state) return 217;
            const half = again.pose.projectHead(Page(500,1000));
            foreach (right; [false,true])
            {
                const p = half.eye(right);
                if (distance(Point(2*p.x,2*p.y),h.eye(right)) > 0.001) return 218;
            }
            char[2048] bytes = void;
            auto w = Writer(bytes[]);
            enum at = "GenesisArtStudioGuides ".length;
            if (!writeLayout(w,state) || bytes[at] != '8' ||
                parseLayout(bytes[0..w.used-4],again) || again != state) return 219;
            foreach (bad; ['7','9'])
            {
                bytes[at] = bad;
                if (parseLayout(bytes[0..w.used],again) || again != state) return 220;
            }
            bytes[at] = '8';
            bytes[w.used-3] = '9';
            if (parseLayout(bytes[0..w.used],again) || again != state) return 221;
            if (!guide.move(Joint.head,page,Point(501,286),true)) return 222;
            const moved = guide.pose.projectHead(page);
            foreach (right; [false,true])
            {
                const p = h.eye(right);
                if (distance(moved.eye(right),Point(p.x+30,p.y+50)) > 0.001) return 223;
            }
            if (!guide.history(false) || guide.pose != changed || !guide.history(false) || guide.pose != base)
                return 224;
            const saved = guide.revision;
            foreach (i; 0 .. headCount)
            foreach (bad; [headMin[i]-1,headMax[i]+1])
            {
                auto invalid = head;
                invalid.settings[i] = bad;
                if (guide.setHead(invalid) || guide.revision != saved) return 225;
            }
            if (!guide.history(true) || guide.pose != changed || !guide.history(false)) return 226;
        }
        HeadGuide on, off;
        on.present = true;
        if (!guide.setHead(on) || !guide.setHead(off) || guide.pose != base) return 227;
        state.pose = guide.pose;
        char[2048] bytes = void;
        auto back = Writer(bytes[]);
        if (!writeLayout(back,state) || bytes[0..back.used] != legacy[0..old.used]) return 228;
    }
    return 0;
}

private Point[10] facialPoints(ref const HeadProjection h)
{
    return [h.nose,h.mouth(-1),h.mouth,h.mouth(1),
            h.ear(false,-1),h.ear(false),h.ear(false,1),
            h.ear(true,-1),h.ear(true),h.ear(true,1)];
}

private int featureChecks(ref const GuideLayout layout)
{
    const page = Page(1000,2000);
    // Independent longitudes relative to the turn: 0 at the nose and
    // mouth center, +/- asin(width) at corners and +/- 90 at the ears.
    static immutable int[5][5] frames = [[0,0,0,48,50],[30,25,0,48,50],[-30,-25,0,48,50],[60,-45,0,35,65],[-60,45,0,65,25]];
    static immutable int[5][5] marks = [[70,83,32,59,22],[70,83,32,59,22],[70,83,32,59,22],[50,60,60,40,8],[80,94,10,75,36]];
    static immutable double[20][5] expected = [
        [471.000000,284.800000,448.123061,316.520000,471.000000,316.520000,493.876939,316.520000,
         375.916158,231.120000,377.394285,257.960000,383.784419,284.800000,
         566.083842,231.120000,564.605715,257.960000,558.215581,284.800000],
        [478.520741,296.691488,437.573748,309.677832,456.905367,320.838947,473.485307,330.411380,
         398.810065,188.686183,386.550226,212.600124,378.145750,238.739960,
         548.069935,274.861409,533.489774,297.435712,515.054250,317.784120],
        [463.479259,296.691488,468.514693,330.411380,485.094633,320.838947,504.426252,309.677832,
         393.930065,274.861409,408.510226,297.435712,426.945750,317.784120,
         543.189935,188.686183,555.449774,212.600124,563.854250,238.739960],
        [437.355859,177.726639,403.718833,168.265600,416.904589,191.104000,443.276102,236.780800,
         468.285053,162.977573,459.166629,166.704000,450.277587,170.827729,
         532.881803,274.862427,525.095411,280.896000,517.079636,286.532271],
        [561.308372,225.981311,578.278459,264.908258,579.956569,262.001687,581.474476,259.372595,
         452.478917,302.239456,494.690869,316.966211,544.694981,318.196548,
         519.104510,186.840544,552.964230,216.033789,579.031790,258.723452]];
    foreach (mode; 0 .. 6)
    {
        guide = PoseEditor.init;
        guide.load(layout.pose);
        if (!guide.begin(page,layout.figures,layout.landmarks)) return 232;
        if ((mode & 1) && !guide.feet(FootAction.add,page)) return 233;
        BodyForms forms;
        forms.present = mode >= 2;
        if (mode >= 4) forms.view = FormView(-30,60);
        if (!guide.setForms(forms)) return 234;
        foreach (step, row; frames)
        {
            HeadGuide head;
            head.present = true;
            head.settings = row;
            if (!guide.setHead(head)) return 235;
            const base = guide.pose;
            const count = guide.undoCount();
            const token = guide.revision;
            GuideLayout state = layout, again;
            state.pose = base;
            char[2048] legacy = void;
            auto old = Writer(legacy[]);
            enum at = "GenesisArtStudioGuides ".length;
            if (!writeLayout(old,state) || legacy[at] != '8') return 236;

            head.features.present = true;
            head.features.settings = marks[step];
            if (!guide.setHead(head) || !guide.setHead(head) || guide.revision != token+1 ||
                guide.undoCount() != count+1 || guide.pose.joints != base.joints ||
                guide.pose.ground != base.ground || guide.pose.forms != base.forms) return 237;
            const changed = guide.pose;
            const h = changed.projectHead(page);
            const eyes = base.projectHead(page);
            foreach (right; [false,true])
                if (h.eye(right) != eyes.eye(right) || h.farEar(right) != (right ? row[1] > 0 : row[1] < 0))
                    return 238;
            state.pose = changed;
            if (!saveLayout(copy.ptr,state) || !loadLayout(copy.ptr,again) || again != state) return 239;
            const half = again.pose.projectHead(Page(500,1000));
            const scaled = facialPoints(half);
            if (!guide.move(Joint.head,page,Point(501,286),true)) return 240;
            const moved = guide.pose.projectHead(page);
            const shifted = facialPoints(moved);
            foreach (i,p; facialPoints(h))
            {
                if (!(distance(p,Point(expected[step][2*i],expected[step][2*i+1])) < 0.001)) return 241;
                if (!(distance(p,Point(2*scaled[i].x,2*scaled[i].y)) < 0.001)) return 242;
                if (!(distance(shifted[i],Point(p.x+30,p.y+50)) < 0.001)) return 243;
            }
            if (!guide.history(false) || guide.pose != changed || !guide.history(false) || guide.pose != base)
                return 244;
            const saved = guide.revision;
            foreach (i; 0 .. featureCount)
            foreach (bad; [featureMin[i]-1,featureMax[i]+1])
            {
                auto invalid = head;
                invalid.features.settings[i] = bad;
                if (guide.setHead(invalid) || guide.revision != saved) return 245;
            }
            auto crossed = head;
            crossed.features.settings[0] = 77;
            crossed.features.settings[1] = 80;
            if (guide.setHead(crossed) || !guide.history(true) || guide.pose != changed) return 246;
            char[2048] bytes = void;
            auto w = Writer(bytes[]);
            if (!writeLayout(w,state) || bytes[at] != '9' ||
                parseLayout(bytes[0..w.used-4],again) || again != state) return 247;
            bytes[at] = '8';
            if (parseLayout(bytes[0..w.used],again) || again != state) return 248;
            bytes[at] = '9';
            bytes[w.used-2] = '9';
            bytes[w.used-3] = '9';
            if (parseLayout(bytes[0..w.used],again) || again != state) return 249;
            head.features = FaceMarks.init;
            if (!guide.setHead(head) || guide.pose != base) return 250;
            state.pose = guide.pose;
            auto back = Writer(bytes[]);
            if (!writeLayout(back,state) || bytes[0..back.used] != legacy[0..old.used]) return 251;
        }
    }
    return 0;
}

private HeadSample[15] headPoints(ref const HeadProjection h)
{
    return [h.sample(0,-1),h.sample(0,1),h.eyeMark(false),h.sample(0,h.eyeY),h.eyeMark(true),
            h.noseMark,h.mouthMark(-1),h.mouthMark,h.mouthMark(1),
            h.earMark(false,-1),h.earMark(false),h.earMark(false,1),
            h.earMark(true,-1),h.earMark(true),h.earMark(true,1)];
}

private int pitchChecks(ref const GuideLayout layout)
{
    import studio.curves : dot, minus;
    const page = Page(1000,2000);
    // Independent matrix controls, ordered as in headPoints. The visibility
    // bits are the signs of the rotated surface depths, including tangencies.
    static immutable int[10][8] cases = [
        [0,0,0,48,50,70,83,32,59,22],
        [0,0,30,48,50,70,83,32,59,22],
        [0,0,-30,48,50,70,83,32,59,22],
        [30,25,30,48,50,70,83,32,59,22],
        [-30,-25,-30,48,50,70,83,32,59,22],
        [0,5,30,48,50,70,83,32,59,22],
        [60,45,-40,65,65,80,94,60,75,36],
        [-60,-45,40,35,65,50,60,60,40,8]];
    static immutable string[8] flags = [
        "111111111111111",
        "011111111011011",
        "101111111100100",
        "011111111111000",
        "101111111000111",
        "011111111111011",
        "101101100110000",
        "010111111000111"];
    static immutable double[30][8] expected = [
        [471.000000,114.000000,471.000000,358.000000,423.458079,231.120000,471.000000,231.120000,518.541921,231.120000,
         471.000000,284.800000,448.123061,316.520000,471.000000,316.520000,493.876939,316.520000,
         375.916158,231.120000,377.394285,257.960000,383.784419,284.800000,
         566.083842,231.120000,564.605715,257.960000,558.215581,284.800000],
        [471.000000,130.344901,471.000000,341.655099,423.458079,178.988525,471.000000,170.822616,518.541921,178.988525,
         471.000000,222.354616,448.123061,262.314871,471.000000,259.905164,493.876939,262.314871,
         375.916158,231.773796,377.394285,255.017918,383.784419,278.262040,
         566.083842,231.773796,564.605715,255.017918,558.215581,278.262040],
        [471.000000,130.344901,471.000000,341.655099,423.458079,284.559067,471.000000,292.724976,518.541921,284.559067,
         471.000000,334.169463,448.123061,349.149860,471.000000,351.559567,493.876939,349.149860,
         375.916158,231.773796,377.394285,255.017918,383.784419,278.262040,
         566.083842,231.773796,564.605715,255.017918,558.215581,278.262040],
        [506.413358,134.445912,435.586642,337.554088,487.594585,179.749708,533.030250,196.552821,562.224520,222.837321,
         512.432542,244.164757,472.848513,267.453035,493.200657,276.420861,508.760071,288.186583,
         397.786599,188.850223,391.155821,211.861942,388.380406,237.099555,
         547.046469,275.025449,538.095370,296.697530,525.288907,316.143715],
        [400.758258,154.554088,541.241742,317.445912,431.167616,315.068418,468.527795,302.927689,505.797550,271.980805,
         499.406236,332.955984,499.644157,350.116493,517.613278,342.524506,535.555715,329.382945,
         393.560395,275.829777,410.173739,293.078058,430.642446,308.100445,
         542.820265,189.654551,557.113288,208.242470,567.550947,229.056285],
        [466.853130,130.344901,475.146870,341.655099,429.688443,178.988525,478.010967,170.822616,524.410462,178.988525,
         479.241701,222.354616,456.059345,262.314871,479.132967,259.905164,501.639116,262.314871,
         376.112106,231.773796,378.496920,255.017918,385.775049,278.262040,
         565.556144,231.773796,564.995953,255.017918,559.542447,278.262040],
        [573.562538,226.728683,368.437462,245.271317,388.820604,263.433874,400.031399,318.769224,430.543408,335.699891,
         375.749772,308.642813,355.144269,259.413016,360.729156,283.985316,374.320367,292.626992,
         423.328448,179.598528,390.582050,190.169447,365.627813,214.236784,
         489.954041,294.997440,448.855411,291.101869,399.964621,273.709881],
        [411.689535,151.813895,530.310465,320.186105,364.429066,250.813509,363.835449,215.924001,406.151870,178.547492,
         377.313304,241.429940,389.648386,291.351008,391.068253,258.157454,429.205656,222.835808,
         422.094695,268.370317,426.173516,276.258779,430.481720,283.749939,
         486.691445,156.485464,492.102298,162.066779,497.283769,168.045396]];
    foreach (mode; 0 .. 12)
    {
        guide = PoseEditor.init;
        guide.load(layout.pose);
        if (!guide.begin(page,layout.figures,layout.landmarks)) return 260;
        if ((mode & 1) && !guide.feet(FootAction.add,page)) return 261;
        BodyForms forms;
        forms.present = mode%6 >= 2;
        if (mode%6 >= 4) forms.view = FormView(-30,60);
        if (!guide.setForms(forms)) return 262;
        foreach (step, row; cases)
        {
            HeadGuide head;
            head.present = true;
            head.settings[] = row[0..5];
            head.settings[HeadField.pitch] = 0;
            if (mode >= 6)
            {
                head.features.present = true;
                head.features.settings[] = row[5..10];
            }
            if (!guide.setHead(head)) return 263;
            const base = guide.pose;
            const count = guide.undoCount();
            const token = guide.revision;
            GuideLayout state = layout, again;
            state.pose = base;
            char[2048] legacy = void;
            auto old = Writer(legacy[]);
            enum at = "GenesisArtStudioGuides ".length;
            if (!writeLayout(old,state) || legacy[at] != (mode < 6 ? '8' : '9')) return 264;
            head.settings[HeadField.pitch] = row[2];
            if (!guide.setHead(head) || !guide.setHead(head) || guide.revision != token+(step ? 1 : 0) ||
                guide.undoCount() != count+(step ? 1 : 0) || guide.pose.joints != base.joints ||
                guide.pose.ground != base.ground || guide.pose.forms != base.forms ||
                guide.pose.headGuide.features != base.headGuide.features) return 265;
            const changed = guide.pose;
            state.pose = changed;
            if (!saveLayout(copy.ptr,state) || !loadLayout(copy.ptr,again) || again != state) return 266;
            const h = changed.projectHead(page);
            const half = again.pose.projectHead(Page(500,1000));
            const samples = headPoints(h), scaled = headPoints(half);
            if (!guide.move(Joint.head,page,Point(501,286),true)) return 267;
            const movedHead = guide.pose.projectHead(page);
            const moved = headPoints(movedHead);
            foreach (i; 0 .. (mode < 6 ? 5 : 15))
            {
                const p = samples[i].point;
                if (!(distance(p,Point(expected[step][2*i],expected[step][2*i+1])) < 0.001)) return 268;
                if (samples[i].visible != (flags[step][i] == '1') ||
                    samples[i].visible != scaled[i].visible || samples[i].visible != moved[i].visible) return 269;
                if (!(distance(p,Point(2*scaled[i].point.x,2*scaled[i].point.y)) < 0.001) ||
                    !(distance(moved[i].point,Point(p.x+30,p.y+50)) < 0.001)) return 270;
            }
            if (mode >= 6 && samples[7].visible && samples[5].visible && samples[3].visible &&
                (!(dot(minus(h.nose,samples[3].point),h.down) > 0) ||
                 !(dot(minus(h.mouth,h.nose),h.down) > 0))) return 271;
            if (!guide.history(false) || guide.pose != changed) return 272;
            if (!step) continue;
            char[2048] bytes = void;
            auto w = Writer(bytes[]);
            if (!writeLayout(w,state) || bytes[at..at+2] != "10" ||
                parseLayout(bytes[0..w.used-3],again) || again != state) return 273;
            foreach (bad; ["11","09","00","1x"])
            {
                bytes[at..at+2] = bad[];
                if (parseLayout(bytes[0..w.used],again) || again != state) return 274;
            }
            bytes[at..at+2] = "10";
            enum marker = "head-pitch ";
            size_t pos;
            while (pos+marker.length < w.used && bytes[pos..pos+marker.length] != marker) ++pos;
            pos += marker.length;
            if (pos+4 >= w.used) return 275;
            if (bytes[pos] == '-') ++pos;
            foreach (bad; ["41","00"])
            {
                bytes[pos..pos+2] = bad[];
                if (parseLayout(bytes[0..w.used],again) || again != state) return 276;
            }
            if (!guide.history(false) || guide.pose != base) return 277;
            const saved = guide.revision;
            foreach (bad; [-41,41])
            {
                auto invalid = head;
                invalid.settings[HeadField.pitch] = bad;
                if (guide.setHead(invalid) || guide.revision != saved) return 278;
            }
            if (!guide.history(true) || guide.pose != changed || !guide.setHead(base.headGuide) ||
                guide.pose != base) return 279;
            auto back = Writer(bytes[]);
            state.pose = guide.pose;
            if (!writeLayout(back,state) || bytes[0..back.used] != legacy[0..old.used]) return 280;
        }
    }
    return 0;
}

private Point[6] palmPoints(PalmProjection p)
{
    return [p.wrist,p.knuckles,p.wristA,p.wristB,p.edgeA,p.edgeB];
}

private int shapeChecks(ref const GuideLayout layout, size_t step)
{
    const page = Page(1000,2000);
    const prior = guide.pose;
    const count = guide.undoCount();
    const token = guide.revision;
    PalmGuides palms = prior.palms;
    palms.enableShape();
    palms.bases.fingers.thumbs.shape.settings[0] = [palms.bases.fingers.thumbs.shape.settings[0][0],62,39,26,23,21,18,14];
    palms.bases.fingers.thumbs.shape.settings[1] = [palms.bases.fingers.thumbs.shape.settings[1][0],76,18,22,18,22,20,16];
    if (!guide.setPalms(palms) || !guide.setPalms(palms) || guide.revision!=token+1) return 401;
    const shaped = guide.pose;
    bool near(double a,double b) { return a-b < 0.001 && a-b > -0.001; }
    bool scaled(Point a,Point b) { return distance(a,Point(b.x*2,b.y*2)) < 0.001; }
    foreach (side; 0 .. 2)
    {
        const row = palms.bases.fingers.thumbs.shape.settings[side];
        if (step < 2 && !row[0]) return 402;
        const joint = side ? Joint.rightWrist : Joint.leftWrist;
        const start = prior.joints[joint].pixels(page);
        foreach (move; 0 .. 2)
        {
            if (move && !guide.move(joint,page,Point(start.x+30,start.y+50),true)) return 403;
            Pose flat = guide.pose;
            flat.palms = prior.palms;
            foreach (flip; 0 .. 2)
            {
                Pose test = guide.pose;
                test.palms.bases.settings[side][4] ^= flip;
                flat.palms.bases.settings[side][4] = test.palms.bases.settings[side][4];
                const base = flat.projectPalm(side,page);
                const p = test.projectPalm(side,page);
                const half = test.projectPalm(side,Page(500,1000));
                if (!p.hasShape || !half.hasShape || base.hasShape || p.wrist!=base.wrist ||
                    p.thumb.root!=base.thumb.root || p.thumb.joint!=base.thumb.joint || p.thumb.tip!=base.thumb.tip ||
                    !near(p.thumb.gap,distance(p.thumb.tip,p.tips[0])) ||
                    test.projectPalm(1-side,page)!=shaped.projectPalm(1-side,page)) return 404;
                const length = distance(p.wrist,p.knuckles);
                const width = distance(p.edgeA,p.edgeB);
                const reverse = side!=test.palms.bases.settings[side][4];
                const k = p.outline.knots[];
                if (k[1].at!=(reverse ? p.wristB : p.wristA) || k[49].at!=(reverse ? p.wristA : p.wristB) ||
                    k[5].at!=p.thumb.tip || !near(distance(k[0].at,k[50].at),distance(p.wristA,p.wristB)*(100+row[2])/100) ||
                    !near(distance(k[2].at,k[8].at),width*row[3]/100) ||
                    !near(distance(k[4].at,k[6].at),width*row[3]*row[1]/10000)) return 405;
                foreach (i,b; p.bases)
                {
                    const x = palms.bases.settings[side][i]-40;
                    const rise = length*row[0]*(3600-x*x)/360000.0;
                    const dx = (p.knuckles.x-p.wrist.x)*rise/length;
                    const dy = (p.knuckles.y-p.wrist.y)*rise/length;
                    const n = 10+10*i;
                    if (!(distance(b,Point(base.bases[i].x+dx,base.bases[i].y+dy)) < 0.001) ||
                        !(distance(p.tips[i],Point(base.tips[i].x+dx,base.tips[i].y+dy)) < 0.001) ||
                        p.tips[i]!=k[n+4].at || !near(distance(k[n].at,k[n+8].at),width*row[4+i]/100) ||
                        !near(distance(k[n+3].at,k[n+5].at),width*row[4+i]*row[1]/10000)) return 406;
                }
                foreach (i,ref knot; k)
                {
                    const small = half.outline.knots[i];
                    if (!scaled(knot.at,small.at) || !scaled(knot.incoming,small.incoming) ||
                        !scaled(knot.outgoing,small.outgoing)) return 407;
                    if (i==1 || i==49)
                    {
                        const a=knot.incoming, b=knot.outgoing;
                        if (!near(a.x+b.x,2*knot.at.x) || !near(a.y+b.y,2*knot.at.y) ||
                            distance(a,b)<0.001) return 408;
                    }
                }
                if (step==2 && !p.outline.tight) return 409;
                test.joints[joint]=test.joints[joint-1];
                if (test.projectPalm(side,page).hasShape) return 410;
            }
        }
        if (!guide.history(false) || guide.pose!=shaped) return 411;
    }
    GuideLayout state=layout, again;
    state.pose=shaped;
    if (!saveLayout(copy.ptr,state) || !loadLayout(copy.ptr,again) || again!=state) return 412;
    char[2048] bytes=void, previous=void;
    auto w=Writer(bytes[]);
    enum at="GenesisArtStudioGuides ".length;
    if (!writeLayout(w,state) || bytes[at..at+2]!="16" ||
        parseLayout(bytes[0..w.used-6],again) || again!=state) return 413;
    bytes[at+1]='5';
    if (parseLayout(bytes[0..w.used],again) || again!=state) return 414;
    bytes[at+1]='6';
    bytes[w.used-3..w.used-1]="33"[];
    if (parseLayout(bytes[0..w.used],again) || again!=state || !guide.history(false)) return 415;
    const before = guide.revision;
    foreach (i; 0 .. 8)
    {
        auto bad=palms;
        bad.bases.fingers.thumbs.shape.settings[0][i]=shapeMin[i]-1;
        if (guide.setPalms(bad)) return 416;
        bad=palms;
        bad.bases.fingers.thumbs.shape.settings[1][i]=shapeMax[i]+1;
        if (guide.setPalms(bad) || guide.revision!=before) return 417;
    }
    // Existing axes are legal. Raising the middle base lets the index
    // pass across it, so activation must preserve the pose with a flat row.
    PalmGuides edge;
    edge.present=edge.bases.present=edge.bases.fingers.present=edge.bases.fingers.thumbs.present=true;
    edge.settings[0]=[0,15,75,60];
    edge.bases.settings[0]=[10,20,36,80,0];
    edge.bases.fingers.settings[0]=[80,80,80,80,36,40,40,40];
    if (!edge.valid()) return 418;
    edge.bases.fingers.thumbs.shape.present=true;
    edge.bases.fingers.thumbs.shape.settings[0][0]=30;
    if (guide.setPalms(edge) || guide.revision!=before) return 419;
    edge.bases.fingers.thumbs.shape=HandShape.init;
    // At the default 14% arc the steeper little-finger end crosses first.
    edge.bases.settings[0]=[10,36,85,95,0];
    edge.bases.fingers.settings[0]=[80,80,80,80,-40,-40,-40,-36];
    edge.enableShape();
    if (!edge.valid() || edge.bases.fingers.thumbs.shape.settings[0][0] || !edge.bases.fingers.thumbs.shape.settings[1][0]) return 420;
    if (!guide.history(true) || guide.pose!=shaped || !guide.setPalms(prior.palms) ||
        guide.pose!=prior) return 421;
    auto legacy=Writer(previous[]), back=Writer(bytes[]);
    state.pose=guide.pose;
    if (!writeLayout(legacy,layout) || !writeLayout(back,state) ||
        bytes[at..at+2]!="15" || bytes[0..back.used]!=previous[0..legacy.used]) return 422;
    while (guide.undoCount()>count) if (!guide.history(false)) return 423;
    if (guide.pose!=prior) return 424;
    return 0;
}

private int thumbChecks(ref const GuideLayout layout, size_t step)
{
    const page = Page(1000,2000);
    // Free root, joint and tip from independent polar coordinates on Weight Shift.
    static immutable double[6][6] free = [
        [392.13884,833.89547,451.09134,828.68623,494.99413,849.11207],
        [694.83598,1027.03733,643.57968,1056.62321,619.36451,1098.55525],
        [315.19426,878.16503,273.57277,927.8551,264.40895,980.09078],
        [721.01176,1037.5806,692.82479,1086.39039,692.82009,1132.50639],
        [346.56835,797.25462,344.08776,769.18201,353.81435,748.27591],
        [643.04461,1055.81191,575.10496,1136.76249,493.84908,1166.32785]];
    const prior = guide.pose;
    const count = guide.undoCount();
    const token = guide.revision;
    PalmGuides palms = prior.palms;
    palms.bases.fingers.thumbs.present = true;
    if (!guide.setPalms(palms) || !guide.setPalms(palms) || guide.revision != token+1) return 380;
    const manual = guide.pose;
    GuideLayout manualState = layout;
    manualState.pose = manual;
    if (const failure = shapeChecks(manualState,step)) return failure;
    foreach (side; 0 .. 2)
    {
        const hand = manual.projectPalm(side,page);
        const t = hand.thumb;
        const refRow = free[2*step+side];
        if (!t.present || t.pinching || !(distance(t.root,Point(refRow[0],refRow[1])) < 0.001) ||
            !(distance(t.joint,Point(refRow[2],refRow[3])) < 0.001) ||
            !(distance(t.tip,Point(refRow[4],refRow[5])) < 0.001)) return 381;
        const j = side ? Joint.rightWrist : Joint.leftWrist;
        const wrist = prior.joints[j].pixels(page);
        foreach (flip; 0 .. 2)
            foreach (reach; 0 .. 2)
            {
                auto trial = palms;
                trial.bases.settings[side][4] ^= flip;
                trial.bases.fingers.thumbs.settings[side] = [reach ? 85 : 10,reach ? 175 : 40,-80,60,1];
                if (!guide.setPalms(trial)) return 382;
                foreach (move; 0 .. 2)
                {
                    if (move && !guide.move(j,page,Point(wrist.x+30,wrist.y+50),true)) return 383;
                    const p = guide.pose.projectPalm(side,page);
                    const small = guide.pose.projectPalm(side,Page(500,1000)).thumb;
                    const q = p.thumb;
                    const first = distance(q.root,q.joint), second = distance(q.joint,q.tip);
                    const total = distance(p.wrist,p.knuckles)*(reach ? 1.75 : 0.40);
                    const d = distance(q.root,p.tips[0]);
                    const gap = d > total ? d-total : d < total*0.1 ? total*0.1-d : 0;
                    bool near(double a, double b) { return a-b < 0.001 && a-b > -0.001; }
                    if (!q.pinching || q.contact != (gap == 0) || !near(q.gap,gap) ||
                        !near(first,total*0.55) || !near(second,total*0.45) ||
                        !near(distance(q.tip,p.tips[0]),gap) || (q.contact && q.tip != p.tips[0]) ||
                        !near(q.gap,2*small.gap) || !near(distance(q.joint,Point(2*small.joint.x,2*small.joint.y)),0) ||
                        guide.pose.projectPalm(1-side,page) != manual.projectPalm(1-side,page)) return 384;
                    if (step == 0 && q.contact != (reach != 0)) return 385;
                }
                if (!guide.history(false) || !guide.history(false) || guide.pose != manual) return 386;
            }
    }
    palms.bases.fingers.thumbs.settings[1] = [85,175,-80,60,1];
    if (!guide.setPalms(palms)) return 387;
    GuideLayout state = layout, again;
    state.pose = guide.pose;
    if (!saveLayout(copy.ptr,state) || !loadLayout(copy.ptr,again) || again != state) return 388;
    char[2048] bytes = void;
    auto w = Writer(bytes[]);
    enum at = "GenesisArtStudioGuides ".length;
    if (!writeLayout(w,state) || bytes[at..at+2] != "15" ||
        parseLayout(bytes[0..w.used-6],again) || again != state) return 389;
    bytes[at+1] = '4';
    if (parseLayout(bytes[0..w.used],again) || again != state) return 390;
    bytes[at+1] = '5';
    bytes[w.used-2] = '2';
    if (parseLayout(bytes[0..w.used],again) || again != state || !guide.history(false)) return 391;
    const saved = guide.revision;
    foreach (i; 0 .. 5)
    {
        auto bad = palms;
        bad.bases.fingers.thumbs.settings[0][i] = thumbMin[i]-1;
        if (guide.setPalms(bad)) return 392;
        bad = palms;
        bad.bases.fingers.thumbs.settings[1][i] = thumbMax[i]+1;
        if (guide.setPalms(bad) || guide.revision != saved) return 393;
    }
    if (!guide.history(true) || guide.pose != state.pose || !guide.setPalms(prior.palms) ||
        guide.pose != prior) return 394;
    char[2048] previous = void;
    auto legacy = Writer(previous[]), back = Writer(bytes[]);
    state.pose = guide.pose;
    if (!writeLayout(legacy,layout) || !writeLayout(back,state) ||
        bytes[0..back.used] != previous[0..legacy.used]) return 395;
    while (guide.undoCount() > count) if (!guide.history(false)) return 396;
    if (guide.pose != prior) return 397;
    return 0;
}

private int fingerBendChecks(ref const GuideLayout layout, size_t step)
{
    const page = Page(1000,2000);
    static immutable int[8][2][3] turns = [[[-25,-10,8,24,-15,-7,7,18],[-18,-9,4,21,-24,8,-3,20]],
        [[-32,-11,15,37,11,4,9,-14],[-30,-14,6,26,-18,-3,13,22]],
        [[-90,0,0,90,65,0,0,-65],[-65,0,0,65,30,0,0,-30]]];
    // Independently rotate the straight base-to-tip vector. Each row
    // gives the far joint and tip as (along,across) fractions of it.
    static immutable double[4][4][6] controls = [
        [[0.740018492,-0.135237844,0.916208714,-0.283078994],[0.765138481,-0.055567417,0.985088575,-0.122812909],[0.766885782,0.044535392,0.989048722,0.104063773],[0.742334546,0.130155726,0.913257856,0.284055765]],
        [[0.754338085,-0.098885438,0.925261395,-0.252785478],[0.766060269,-0.050059029,0.996025239,-0.054073082],[0.769220496,0.022322072,0.999185466,0.026336125],[0.748745736,0.114677744,0.92232894,0.265571321]],
        [[0.721375391,-0.169574165,0.936098889,-0.251998793],[0.764120699,-0.061058879,0.992406314,-0.089088828],[0.759096264,0.082822094,0.96921172,0.176371522],[0.705563363,0.192580807,0.91727948,0.282448967]],
        [[0.727128129,-0.16,0.881028169,-0.33092331],[0.760494632,-0.077415007,0.980444726,-0.144660499],[0.768247007,0.033449108,0.985716279,0.108329784],[0.737614095,0.140278767,0.891514134,0.311202077]],
        [[0.45,-0.32,0.658450791,-0.4172022],[0.77,0,1,0],[0.77,0,1,0],[0.45,0.32,0.658450791,0.4172022]],
        [[0.585237844,-0.290018492,0.773642814,-0.421941072],[0.77,0,1,0],[0.77,0,1,0],[0.585237844,0.290018492,0.773642814,0.421941072]]];
    const prior = guide.pose;
    const token = guide.revision;
    const count = guide.undoCount();
    PalmGuides palms = prior.palms;
    palms.bases.fingers.bends.present = true;
    if (!guide.setPalms(palms)) return 350;
    foreach (side; 0 .. 2)
        if (guide.pose.projectPalm(side,page).tips != prior.projectPalm(side,page).tips) return 351;
    palms.bases.fingers.bends.settings = turns[step];
    if (!guide.setPalms(palms) || !guide.setPalms(palms) || guide.revision != token+2 ||
        guide.undoCount() != count+2) return 352;
    const bent = guide.pose;
    GuideLayout bentState = layout;
    bentState.pose = bent;
    if (const failure = thumbChecks(bentState,step)) return failure;
    foreach (side; 0 .. 2)
    {
        const j = side ? Joint.rightWrist : Joint.leftWrist;
        const wrist = prior.joints[j].pixels(page);
        const initial = bent.projectPalm(side,page);
        const sign = side == palms.bases.settings[side][4] ? 1 : -1;
        foreach (move; 0 .. 2)
        {
            if (move && !guide.move(j,page,Point(wrist.x+30,wrist.y+50),true)) return 353;
            const p = guide.pose.projectPalm(side,page);
            const half = guide.pose.projectPalm(side,Page(500,1000));
            Pose straight = guide.pose;
            straight.palms = prior.palms;
            const reference = straight.projectPalm(side,page);
            if (!p.hasBends || !half.hasBends || p.bases != reference.bases ||
                guide.pose.projectPalm(1-side,page) != bent.projectPalm(1-side,page)) return 354;
            foreach (i,b; p.bases)
            {
                const end = reference.tips[i];
                const dx = end.x-b.x, dy = end.y-b.y;
                const span = distance(b,end);
                const row = controls[2*step+side][i];
                const double[3] along = [0.45,row[0],row[2]], across = [0.0,row[1],row[3]];
                const double[3] fraction = [0.45,0.32,0.23];
                const Point[3] full = [p.nearJoint[i],p.farJoint[i],p.tips[i]];
                const Point[3] small = [half.nearJoint[i],half.farJoint[i],half.tips[i]];
                foreach (n,q; full)
                {
                    const expected = Point(b.x+dx*along[n]-sign*dy*across[n],b.y+dy*along[n]+sign*dx*across[n]);
                    if (!(distance(q,expected) < 0.001) ||
                        !(distance(q,Point(2*small[n].x,2*small[n].y)) < 0.001)) return 355;
                    const error = distance(n ? full[n-1] : b,q)-span*fraction[n];
                    if (!(error > -0.001 && error < 0.001)) return 356;
                }
            }
        }
        if (!guide.history(false) || guide.pose != bent) return 357;
        auto flipped = palms;
        flipped.bases.settings[side][4] ^= 1;
        if (!guide.setPalms(flipped)) return 358;
        const reverse = guide.pose.projectPalm(side,page);
        foreach (i; 0 .. fingerCount)
        {
            const Point[3] a = [initial.nearJoint[i],initial.farJoint[i],initial.tips[i]];
            const Point[3] b = [reverse.nearJoint[i],reverse.farJoint[i],reverse.tips[i]];
            foreach (n,q; a)
            {
                const da = distance(q,initial.edgeA)-distance(b[n],initial.edgeB);
                const db = distance(q,initial.edgeB)-distance(b[n],initial.edgeA);
                if (da < -0.001 || da > 0.001 || db < -0.001 || db > 0.001) return 359;
            }
        }
        if (!guide.history(false) || !guide.move(j,page,prior.joints[j-1].pixels(page),true) ||
            guide.pose.projectPalm(side,page).hasBends || !guide.pose.projectPalm(1-side,page).hasBends ||
            !guide.history(false) || guide.pose != bent) return 360;
    }
    GuideLayout state = layout, again;
    state.pose = bent;
    if (!saveLayout(copy.ptr,state) || !loadLayout(copy.ptr,again) || again != state) return 361;
    char[2048] bytes = void;
    auto w = Writer(bytes[]);
    enum at = "GenesisArtStudioGuides ".length;
    if (!writeLayout(w,state) || bytes[at..at+2] != "14" ||
        parseLayout(bytes[0..w.used-6],again) || again != state) return 362;
    bytes[at+1] = '3';
    if (parseLayout(bytes[0..w.used],again) || again != state) return 363;
    bytes[at+1] = '4';
    bytes[w.used-3..w.used-1] = "66"[];
    if (parseLayout(bytes[0..w.used],again) || again != state) return 364;
    if (!guide.history(false)) return 365;
    const saved = guide.revision;
    foreach (i; 0 .. 8)
    {
        auto bad = palms;
        bad.bases.fingers.bends.settings[0][i] = fingerBendMin[i]-1;
        if (guide.setPalms(bad)) return 366;
        bad = palms;
        bad.bases.fingers.bends.settings[1][i] = fingerBendMax[i]+1;
        if (guide.setPalms(bad) || guide.revision != saved) return 367;
    }
    // Both tips stay ordered. The middle segments cross before the
    // final turns bring those tips back into order.
    PalmGuides crossing;
    crossing.present = crossing.bases.present = crossing.bases.fingers.present = true;
    crossing.bases.fingers.bends.present = true;
    crossing.bases.fingers.bends.settings[0] = [10,-75,0,0,-60,60,0,0];
    if (guide.setPalms(crossing) || guide.revision != saved || !guide.history(true) ||
        guide.pose != bent || !guide.setPalms(prior.palms) || guide.pose != prior) return 368;
    char[2048] old = void;
    auto legacy = Writer(old[]);
    auto back = Writer(bytes[]);
    state.pose = guide.pose;
    if (!writeLayout(legacy,layout) || !writeLayout(back,state) ||
        bytes[0..back.used] != old[0..legacy.used] || bytes[at..at+2] != "13") return 369;
    foreach (i; 0 .. 3) if (!guide.history(false)) return 370;
    if (guide.pose != prior || guide.undoCount() != count) return 371;
    return 0;
}

private int fingerChecks(ref const GuideLayout layout, size_t step)
{
    const page = Page(1000,2000);
    static immutable int[8][2][3] cases = [[[82,92,85,66,-7,-1,4,12],[82,92,85,66,-7,-1,4,12]],
        [[91,104,89,58,-18,-4,7,23],[70,97,81,69,-25,-6,9,26]],
        [[25,150,150,25,-40,0,0,40],[150,25,25,150,-40,0,0,40]]];
    // Independent polar coordinates using the forearm angle plus the
    // signed palm and finger turns, before and after a (+30,+50) move.
    static immutable double[8][12] expected = [
        [488.58079,935.41975,472.47758,963.14285,445.31226,976.34773,410.61456,978.4239],
        [514.00247,991.19706,496.83888,1018.27649,469.18308,1030.42063,434.43103,1031.15301],
        [674.17339,1165.53384,703.276,1178.98457,733.09888,1174.19714,762.69846,1155.97337],
        [723.68301,1220.62867,754.04419,1230.9283,783.19407,1223.0158,810.70187,1201.7658],
        [324.17564,1040.26421,371.50387,1047.53017,409.91289,1019.2922,442.08342,970.02416],
        [345.6646,1089.60325,392.67634,1098.6946,432.14895,1071.96357,466.20128,1023.97688],
        [752.00122,1150.67709,796.97483,1165.27619,828.0546,1133.05611,852.46213,1102.3096],
        [799.50479,1197.62974,845.76945,1207.39396,873.26992,1172.0696,894.29126,1138.91573],
        [365.86615,763.97548,422.1467,731.69295,424.50174,734.49463,383.02317,784.38642],
        [398.01178,815.13407,455.49901,785.05284,457.74391,787.94352,414.36639,836.19343],
        [326.90058,1101.75652,507.58224,924.54116,508.96614,908.74165,361.84449,702.81359],
        [371.61468,1193.91073,532.55508,998.59218,532.26143,982.7349,364.19983,793.50898]];
    const prior = guide.pose;
    const token = guide.revision;
    const count = guide.undoCount();
    PalmGuides palms = prior.palms;
    palms.bases.fingers.present = true;
    palms.bases.fingers.settings = cases[step];
    if (!guide.setPalms(palms) || !guide.setPalms(palms) || guide.revision != token+1 ||
        guide.undoCount() != count+1) return 327;
    const extended = guide.pose;
    GuideLayout fingerState = layout;
    fingerState.pose = extended;
    if (const failure = thumbChecks(fingerState,step)) return failure;
    if (const failure = fingerBendChecks(fingerState,step)) return failure;
    foreach (side; 0 .. 2)
    {
        const j = side ? Joint.rightWrist : Joint.leftWrist;
        const wrist = prior.joints[j].pixels(page);
        const initial = extended.projectPalm(side,page);
        if (!initial.hasFingers || initial.bases != prior.projectPalm(side,page).bases) return 328;
        foreach (move; 0 .. 2)
        {
            if (move && !guide.move(j,page,Point(wrist.x+30,wrist.y+50),true)) return 329;
            const p = guide.pose.projectPalm(side,page);
            const half = guide.pose.projectPalm(side,Page(500,1000));
            const row = expected[4*step+2*side+move];
            if (!p.hasFingers || !half.hasFingers || p.wrist != guide.pose.joints[j].pixels(page) ||
                guide.pose.projectPalm(1-side,page) != extended.projectPalm(1-side,page)) return 330;
            foreach (i,q; p.tips)
            {
                if (!(distance(q,Point(row[2*i],row[2*i+1])) < 0.001) ||
                    !(distance(q,Point(2*half.tips[i].x,2*half.tips[i].y)) < 0.001)) return 331;
                const span = distance(p.wrist,p.knuckles)*cases[step][side][i]/100.0;
                const actual = distance(p.bases[i],q);
                if (actual < span-0.001 || actual > span+0.001) return 332;
            }
        }
        if (!guide.history(false) || guide.pose != extended) return 333;
        auto flipped = palms;
        flipped.bases.settings[side][fingerCount] ^= 1;
        if (!guide.setPalms(flipped)) return 334;
        const reverse = guide.pose.projectPalm(side,page);
        foreach (i,q; reverse.tips)
            if (distance(q,initial.wrist)-distance(initial.tips[i],initial.wrist) > 0.001 ||
                distance(initial.tips[i],initial.wrist)-distance(q,initial.wrist) > 0.001 ||
                distance(q,initial.edgeA)-distance(initial.tips[i],initial.edgeB) > 0.001 ||
                distance(initial.tips[i],initial.edgeB)-distance(q,initial.edgeA) > 0.001) return 335;
        if (!guide.history(false) || !guide.move(j,page,prior.joints[j-1].pixels(page),true) ||
            guide.pose.projectPalm(side,page).hasFingers || !guide.pose.projectPalm(1-side,page).hasFingers ||
            !guide.history(false) || guide.pose != extended) return 336;
    }
    GuideLayout state = layout, again;
    state.pose = extended;
    if (!saveLayout(copy.ptr,state) || !loadLayout(copy.ptr,again) || again != state) return 337;
    char[2048] bytes = void;
    auto w = Writer(bytes[]);
    enum at = "GenesisArtStudioGuides ".length;
    if (!writeLayout(w,state) || bytes[at..at+2] != "13" ||
        parseLayout(bytes[0..w.used-6],again) || again != state) return 338;
    bytes[at+1] = '2';
    if (parseLayout(bytes[0..w.used],again) || again != state) return 339;
    bytes[at+1] = '3';
    bytes[w.used-3..w.used-1] = "41"[];
    if (parseLayout(bytes[0..w.used],again) || again != state) return 340;
    if (!guide.history(false) || guide.pose != prior) return 341;
    const saved = guide.revision;
    foreach (i; 0 .. 8)
    {
        auto bad = palms;
        bad.bases.fingers.settings[0][i] = fingerMin[i]-1;
        if (guide.setPalms(bad)) return 342;
        bad = palms;
        bad.bases.fingers.settings[1][i] = fingerMax[i]+1;
        if (guide.setPalms(bad) || guide.revision != saved) return 343;
    }
    // Tips still increase from index to little, but the short index
    // cuts across the long middle finger before reaching its tip.
    auto crossing = palms;
    crossing.settings[0] = [0,15,42,64];
    crossing.bases.settings[0] = [12,38,64,88,0];
    crossing.bases.fingers.settings[0] = [25,150,150,150,40,12,20,30];
    if (guide.setPalms(crossing) || guide.revision != saved || !guide.history(true) ||
        guide.pose != extended || !guide.setPalms(prior.palms) || guide.pose != prior) return 344;
    char[2048] old = void;
    auto legacy = Writer(old[]);
    auto back = Writer(bytes[]);
    state.pose = guide.pose;
    if (!writeLayout(legacy,layout) || !writeLayout(back,state) ||
        bytes[0..back.used] != old[0..legacy.used] || bytes[at..at+2] != "12") return 345;
    if (!guide.history(false) || !guide.history(false) || guide.pose != prior ||
        guide.undoCount() != count) return 346;
    return 0;
}

// Check each underlying pose layout while it has a version 11 palm pair.
private int baseChecks(ref const GuideLayout layout, size_t step)
{
    const page = Page(1000,2000);
    static immutable int[5][2][3] cases = [[[12,38,64,88,0],[12,38,64,88,0]],
        [[9,31,57,90,1],[20,40,65,88,0]],
        [[5,15,25,35,0],[65,75,85,95,1]]];
    // Independent polar distances from wrist to each finger, before and
    // after moving just that wrist by (+30,+50), in index-to-little order.
    static immutable double[8][12] expected = [
        [427.07279,878.16233,410.56155,892.04134,394.05032,905.92034,378.80918,918.73174],
        [454.75543,931.60315,437.71967,944.83305,420.6839,958.06295,404.95858,970.27517],
        [691.65333,1083.33836,713.14066,1085.22046,734.62799,1087.10256,754.46245,1088.83989],
        [732.37806,1137.04613,753.94396,1136.64676,775.50986,1136.24739,795.41685,1135.87874],
        [329.43262,938.26118,349.13138,932.96459,372.41172,926.70498,401.95985,918.76009],
        [354.86351,987.87993,374.75241,983.34932,398.25747,977.99497,428.09082,971.19906],
        [752.00818,1082.35709,766.16175,1075.75892,783.85372,1067.51121,800.13033,1059.92332],
        [792.29118,1129.69163,805.66814,1121.63457,822.38935,1111.56325,837.77286,1102.29763],
        [363.75807,775.99197,366.11311,778.79365,368.46814,781.59533,370.82318,784.39701],
        [395.44044,827.06001,397.68533,829.9507,399.93022,832.84138,402.17512,835.73207],
        [551.77384,944.33268,553.15774,928.53317,554.54164,912.73367,555.92554,896.93416],
        [578.59089,1013.60239,578.29724,997.7451,578.00358,981.88782,577.70993,966.03054]];
    const prior = guide.pose;
    const token = guide.revision;
    const count = guide.undoCount();
    PalmGuides palms = prior.palms;
    palms.bases.present = true;
    palms.bases.settings = cases[step];
    if (!guide.setPalms(palms) || !guide.setPalms(palms) || guide.revision != token+1 ||
        guide.undoCount() != count+1) return 305;
    const spaced = guide.pose;
    GuideLayout baseState = layout;
    baseState.pose = spaced;
    if (const failure = fingerChecks(baseState,step)) return failure;
    foreach (side; 0 .. 2)
    {
        const j = side ? Joint.rightWrist : Joint.leftWrist;
        const wrist = prior.joints[j].pixels(page);
        const initial = spaced.projectPalm(side,page);
        if (!initial.hasBases || palmPoints(initial) != palmPoints(prior.projectPalm(side,page))) return 306;
        foreach (move; 0 .. 2)
        {
            if (move && !guide.move(j,page,Point(wrist.x+30,wrist.y+50),true)) return 307;
            const p = guide.pose.projectPalm(side,page);
            const half = guide.pose.projectPalm(side,Page(500,1000));
            const row = expected[4*step+2*side+move];
            if (!p.hasBases || !half.hasBases || p.wrist != guide.pose.joints[j].pixels(page) ||
                guide.pose.projectPalm(1-side,page) != spaced.projectPalm(1-side,page)) return 308;
            const width = distance(p.edgeA,p.edgeB);
            foreach (i,q; p.bases)
            {
                if (!(distance(q,Point(row[2*i],row[2*i+1])) < 0.001) ||
                    !(distance(q,Point(2*half.bases[i].x,2*half.bases[i].y)) < 0.001)) return 309;
                if (i && distance(q,p.bases[i-1])+0.001 < width*0.1) return 310;
            }
        }
        if (!guide.history(false) || guide.pose != spaced) return 311;
        auto flipped = palms;
        flipped.bases.settings[side][fingerCount] ^= 1;
        if (!guide.setPalms(flipped)) return 312;
        const reverse = guide.pose.projectPalm(side,page);
        foreach (i,p; reverse.bases)
            if (distance(Point((p.x+initial.bases[i].x)/2,(p.y+initial.bases[i].y)/2),
                         initial.knuckles) > 0.001) return 313;
        if (!guide.history(false) || !guide.move(j,page,prior.joints[j-1].pixels(page),true) ||
            guide.pose.projectPalm(side,page).hasBases || !guide.pose.projectPalm(1-side,page).hasBases ||
            !guide.history(false) || guide.pose != spaced) return 314;
    }
    GuideLayout state = layout, again;
    state.pose = spaced;
    if (!saveLayout(copy.ptr,state) || !loadLayout(copy.ptr,again) || again != state) return 315;
    char[2048] bytes = void;
    auto w = Writer(bytes[]);
    enum at = "GenesisArtStudioGuides ".length;
    if (!writeLayout(w,state) || bytes[at..at+2] != "12" ||
        parseLayout(bytes[0..w.used-4],again) || again != state) return 316;
    bytes[at+1] = '1';
    if (parseLayout(bytes[0..w.used],again) || again != state) return 317;
    bytes[at+1] = '2';
    bytes[w.used-2] = '2';
    if (parseLayout(bytes[0..w.used],again) || again != state) return 318;
    if (!guide.history(false) || guide.pose != prior) return 319;
    const saved = guide.revision;
    foreach (side; 0 .. 2)
    foreach (i; 1 .. fingerCount)
    {
        auto bad = palms;
        bad.bases.settings[side][i] = bad.bases.settings[side][i-1]+9;
        if (guide.setPalms(bad) || guide.revision != saved) return 320;
    }
    if (!guide.history(true) || guide.pose != spaced || !guide.setPalms(prior.palms) ||
        guide.pose != prior) return 321;
    char[2048] old = void;
    auto legacy = Writer(old[]);
    auto back = Writer(bytes[]);
    state.pose = guide.pose;
    if (!writeLayout(legacy,layout) || !writeLayout(back,state) ||
        bytes[0..back.used] != old[0..legacy.used] || bytes[at..at+2] != "11") return 322;
    // Leave the caller at the original history depth.
    if (!guide.history(false) || !guide.history(false) || guide.pose != prior ||
        guide.undoCount() != count) return 323;
    return 0;
}

private int palmChecks(ref const GuideLayout layout)
{
    const page = Page(1000,2000);
    static immutable int[4][2][3] cases = [[[0,34,42,64],[0,34,42,64]],
        [[25,38,46,60],[-30,32,40,70]],
        [[-90,15,20,30],[90,65,75,100]]];
    // Independently calculated from atan2 of the two Weight Shift forearms.
    static immutable double[12][6] expected = [
        [337,820,402.94098,898.44703,357.32152,802.91815,316.67848,837.08185,434.69335,871.75663,371.18861,925.13743],
        [732,984,723.05789,1086.08912,758.44594,986.31643,705.55406,981.68357,764.37967,1089.70855,681.7361,1082.4697],
        [337,820,366.14393,928.39026,363.86193,812.77737,310.13807,827.22263,410.91382,916.35255,321.37404,940.42797],
        [732,984,773.23854,1072.45984,756.76875,972.45321,707.23125,995.54679,808.62247,1055.96442,737.8546,1088.95525],
        [337,820,374.35573,788.59953,333.46745,815.79748,340.53255,824.20252,362.58055,774.59113,386.13091,802.60793],
        [732,984,549.69799,968.03194,725.08051,1062.99754,738.91949,905.00246,542.7785,1047.02948,556.61749,889.03441]];
    foreach (mode; 4 .. 11)
    {
        guide = PoseEditor.init;
        guide.load(layout.pose);
        if (!guide.begin(page,layout.figures,layout.landmarks)) return 284;
        if (mode >= 5 && !guide.feet(FootAction.add,page)) return 285;
        BodyForms forms;
        forms.present = mode >= 6;
        if (mode >= 7) forms.view = FormView(-30,60);
        HeadGuide head;
        head.present = mode >= 8;
        head.features.present = mode >= 9;
        if (mode == 10) head.settings[HeadField.pitch] = 30;
        if (!guide.setForms(forms) || !guide.setHead(head)) return 286;
        const base = guide.pose;
        GuideLayout state = layout, again;
        state.pose = base;
        char[2048] legacy = void;
        auto old = Writer(legacy[]);
        if (!writeLayout(old,state) || base.projectPalm(0,page).present) return 287;
        foreach (step, rows; cases)
        {
            PalmGuides palms;
            palms.present = true;
            palms.settings = rows;
            const token = guide.revision;
            if (!guide.setPalms(palms) || !guide.setPalms(palms) || guide.revision != token+1) return 288;
            const changed = guide.pose;
            state.pose = changed;
            if (!saveLayout(copy.ptr,state) || !loadLayout(copy.ptr,again) || again != state) return 289;
            if (const failure = baseChecks(state,step)) return failure;
            foreach (side; 0 .. 2)
            {
                const j = side ? Joint.rightWrist : Joint.leftWrist;
                const p = changed.projectPalm(side,page);
                if (!p.present || p.wrist != changed.joints[j].pixels(page)) return 290;
                const scaled = palmPoints(changed.projectPalm(side,Page(500,1000)));
                const row = expected[2*step+side];
                foreach (i,q; palmPoints(p))
                    if (!(distance(q,Point(row[2*i],row[2*i+1])) < 0.001) ||
                        !(distance(q,Point(2*scaled[i].x,2*scaled[i].y)) < 0.001)) return 291;
                const target = Point(p.wrist.x+30,p.wrist.y+50);
                if (!guide.move(j,page,target,true)) return 292;
                const moved = guide.pose.projectPalm(side,page);
                if (!moved.present || moved.wrist != guide.pose.joints[j].pixels(page) ||
                    distance(moved.wrist,target) > 0.001 || guide.pose.palms != palms ||
                    distance(moved.knuckles,p.knuckles) < 1 ||
                    guide.pose.projectPalm(1-side,page) != changed.projectPalm(1-side,page) ||
                    !guide.history(false) || guide.pose != changed) return 293;
                const elbow = changed.joints[j-1].pixels(page);
                if (!guide.move(j,page,elbow,true) || guide.pose.projectPalm(side,page).present ||
                    guide.pose.palms != palms || !guide.pose.projectPalm(1-side,page).present ||
                    !guide.history(false) || guide.pose != changed || guide.pose.projectPalm(side,page) != p)
                    return 294;
            }
            char[2048] bytes = void;
            auto w = Writer(bytes[]);
            enum at = "GenesisArtStudioGuides ".length;
            if (!writeLayout(w,state) || bytes[at..at+8] != "11\nbase " ||
                bytes[at+8..at+8+(mode == 10 ? 2 : 1)] != legacy[at..at+(mode == 10 ? 2 : 1)] ||
                parseLayout(bytes[0..w.used-6],again) || again != state) return 295;
            bytes[at+8] = '3';
            if (parseLayout(bytes[0..w.used],again) || again != state) return 296;
            if (!guide.history(false) || guide.pose != base) return 297;
            const saved = guide.revision;
            foreach (i; 0 .. palmCount)
            {
                auto invalid = palms;
                invalid.settings[0][i] = palmMin[i]-1;
                if (guide.setPalms(invalid)) return 298;
                invalid = palms;
                invalid.settings[1][i] = palmMax[i]+1;
                if (guide.setPalms(invalid) || guide.revision != saved) return 299;
            }
            if (!guide.history(true) || guide.pose != changed ||
                !guide.setPalms(base.palms) || guide.pose != base) return 300;
            auto back = Writer(bytes[]);
            state.pose = guide.pose;
            if (!writeLayout(back,state) || bytes[0..back.used] != legacy[0..old.used]) return 301;
        }
    }
    return 0;
}

private int liveChecks(ref const GuideLayout layout)
{
    LayerStack layers;
    layers.page = Page(1000,2000);
    editor.load(null,layers);
    if (!saveProject(drawing.ptr,editor.scene(),&baseline,false,layers)) return 41;
    const before = editor.revision();
    const counts = editor.capacity();
    guide = PoseEditor.init;
    session.pose = &guide;
    session.revision = 42;
    guide.load(layout.pose);
    if (!guide.begin(layers.page,layout.figures,layout.landmarks) ||
        !expect("pose","ok 42 pose 3 editing canvas 1000 2000 undo 0 redo 0 joints 16") ||
        !expect("42 resize 1600 1000 top","paused 42") ||
        !expect("41 pose-move 3 head 60 60 single","stale 42") ||
        !expect("42 pose-move 2 head 60 60 single","pose-changed 42") ||
        !expect("42 pose-move 3 head 60 60 single","paused 42",false,true)) return 42;
    foreach (line; ["42 pose-move 3 waist -1 60 single","42 pose-move 3 pelvis 999 30 branch"])
        if (!expect(line,"pose-range 42")) return 43;
    foreach (line; ["42 pose-move 3 bad 60 60 single","42 pose-move 3 waist 60 single",
                    "42 pose-move 3 head 60 60 single extra","42 pose-move 3 head 60 60 nearest"])
        if (!expect(line,"invalid 42")) return 44;
    if (guide.pose != layout.pose || guide.undoCount() ||
        !expect("42 pose-move 3 left-elbow 261 622 branch","ok 42 pose 4 editing",true) ||
        !expect("42 pose-move 4 left-elbow 261 622 branch","ok 42 pose 4 editing") ||
        !expect("42 pose-move 3 left-elbow 200 300 single","pose-changed 42") ||
        guide.pose.joints[Joint.leftWrist].pixels(layers.page) != Point(377,760) ||
        !guide.history(false) || guide.pose != layout.pose ||
        !expect("42 pose-move 4 head 60 60 single","pose-changed 42")) return 45;
    if (!guide.configure(true,1) || !expect("42 pose-move 5 left-elbow 261 622 pivot","pose-changed 42") ||
        !expect("42 pose-move 6 left-ankle 270 1800 single","pose-constraint 42") ||
        !expect("42 pose-move 6 left-knee 320 1470 pivot","pose-constraint 42") ||
        !expect("42 pose-move 6 left-elbow 261 622 plant-left","pose-constraint 42") ||
        !expect("42 pose-move 6 pelvis 403 1020 plant-right","pose-constraint 42") ||
        !expect("42 pose-move 6 pelvis 548 1060 plant-right","ok 42 pose 7 editing",true) ||
        guide.pose.joints[Joint.leftAnkle] != layout.pose.joints[Joint.leftAnkle] ||
        guide.pose.joints[Joint.rightAnkle] != layout.pose.joints[Joint.rightAnkle] ||
        !guide.history(false) || guide.pose != layout.pose || !guide.configure(false,0)) return 77;
    if (!expect("42 pose-move 9 left-elbow 261 622 pivot","ok 42 pose 10 editing",true) ||
        guide.pose.joints[Joint.leftWrist] != JointPoint(377603,406679) ||
        !expect("42 pose-move 10 pelvis 548 1060 plant-both","ok 42 pose 11 editing",true) ||
        guide.pose.joints[Joint.leftAnkle] != layout.pose.joints[Joint.leftAnkle] ||
        guide.pose.joints[Joint.rightAnkle] != layout.pose.joints[Joint.rightAnkle] ||
        guide.pivots || guide.pins || !guide.history(false) || !guide.history(false) ||
        guide.pose != layout.pose) return 78;
    foreach (line; ["42 pose-move 13 left-wrist 337 820 reach bend left-elbow left 33",
                    "42 pose-move 13 left-wrist 337 820 reach bend left-elbow right",
                    "42 pose-move 13 left-wrist 337 820 reach bend left-elbow down 30",
                    "42 pose-move 13 left-wrist 337 820 reach bend left-hip right 45",
                    "42 pose-move 13 left-wrist 337 820 reach bend left-elbow auto 0",
                    "42 pose-move 13 left-wrist 337 820 reach bend left-elbow auto 60 extra"])
        if (!expect(line,"invalid 42")) return 101;
    if (!expect("42 pose-move 13 left-wrist 337 820 reach bend left-elbow right 60","ok 42 pose 14 editing",true) ||
        guide.pose.joints[Joint.leftElbow] != JointPoint(421010,330247) || guide.hasBends ||
        !guide.history(false) || guide.pose != layout.pose || !guide.setBend(2,Bend(1,30))) return 102;
    if (!expect("42 pose-move 15 pelvis 548 1060 plant-both","pose-changed 42") ||
        !expect("42 pose-move 16 pelvis 548 1060 plant-both bend left-knee auto 90","pose-constraint 42") ||
        !expect("42 pose-move 16 pelvis 548 1030 plant-both bend left-knee right 15","pose-constraint 42") ||
        !expect("42 pose-move 16 pelvis 548 1030 plant-both bend left-elbow right 60","pose-constraint 42") ||
        !expect("42 pose-move 16 pelvis 548 1030 plant-both bend left-knee auto 15","ok 42 pose 17 editing",true) ||
        guide.pose.joints[Joint.leftKnee] != JointPoint(292344,720358) ||
        guide.bend(2) != Bend(1,30) || !guide.history(false) || guide.pose != layout.pose) return 103;
    foreach (line; ["42 pose-feet 18 floor","42 pose-feet 18 left-toe 50",
                    "42 pose-feet 18 right-heel 500 1860 extra","42 pose-feet 18 add pair",
                    "42 pose-feet 18 remove 1","42 pose-feet 18 knee"])
        if (!expect(line,"invalid 42")) return 130;
    if (!expect("41 pose-feet 18 add","stale 42") || !expect("42 pose-feet 17 add","pose-changed 42") ||
        !expect("42 pose-feet 18 add","paused 42",false,true) ||
        !expect("42 pose-feet 18 lift-left","feet-off 42") ||
        !expect("42 pose-feet 18 add","ok 42 pose 19 editing",true) ||
        !expect("42 pose-feet 19 add","ok 42 pose 19 editing") ||
        !expect("42 pose-feet 19 lift-left","ok 42 pose 20 editing",true) ||
        guide.pose.ground.support.first != 549000 || guide.pose.joints != layout.pose.joints ||
        !expect("42 pose-feet 20 floor 2001","pose-range 42") ||
        !expect("42 pose-feet 20 left-toe 995 1850 pair","pose-range 42") ||
        !expect("42 pose-feet 20 left-toe 130 1850 pair","ok 42 pose 21 editing",true) ||
        guide.pose.ground.marks[0] != JointPoint(278000,925000) ||
        !expect("42 pose-feet 21 floor 1850","ok 42 pose 22 editing",true) ||
        guide.pose.ground.support.feet != [Contact.sole,Contact.below] ||
        !expect("42 pose-feet 22 remove","ok 42 pose 23 editing",true) ||
        guide.pose != layout.pose || !guide.history(false) || !guide.pose.ground.present) return 131;
    const kept = guide.pose;
    foreach (line; ["42 pose-proportions 24","42 pose-proportions 24 shoulders",
                    "42 pose-proportions 24 torso 240 torso 300","42 pose-proportions 24 hips -1",
                    "42 pose-proportions 24 shoulders 50 hips 0","42 pose-proportions 24 head 10",
                    "42 pose-proportions 24 hips 200 extra","42 pose-proportions 24 torso 1e99"])
        if (!expect(line,"invalid 42")) return 151;
    if (!expect("42 pose-proportions 24 shoulders 440","paused 42",false,true) ||
        !expect("41 pose-proportions 24 hips 200","stale 42") ||
        !expect("42 pose-proportions 23 hips 200","pose-changed 42") ||
        !expect("42 pose-proportions 24 hips 200 torso 610 shoulders 440","pose-size 42") ||
        !expect("42 pose-proportions 24 torso 1200","pose-size 42") ||
        guide.pose != kept || !guide.redoCount() ||
        !expect("42 pose-proportions 24 shoulders 440.5","ok 42 pose 25 editing",true) ||
        !expect("42 pose-proportions 25 shoulders 440.5","ok 42 pose 25 editing") ||
        guide.pose.ground != kept.ground || !guide.history(false) || guide.pose != kept) return 152;
    foreach (line; ["42 pose-forms 26 ribs","42 pose-forms 26 add depth 25","42 pose-forms 26 remove ribs",
                    "42 pose-forms 26 pelvis depth 1","42 pose-forms 26 ribs width 40 width 50",
                    "42 pose-forms 26 ribs height 80.5","42 pose-forms 26 pelvis turn -61",
                    "42 pose-forms 26 ribs angle 20","42 pose-forms 26 head width 75"])
        if (!expect(line,"invalid 42")) return 181;
    if (!expect("42 pose-forms 26 add","paused 42",false,true) ||
        !expect("41 pose-forms 26 add","stale 42") || !expect("42 pose-forms 25 add","pose-changed 42") ||
        !expect("42 pose-forms 26 pelvis depth 50","forms-off 42") ||
        !expect("42 pose-forms 26 add","ok 42 pose 27 editing",true) ||
        !expect("42 pose-forms 27 ribs turn 30 width 90 height 55 depth 60","ok 42 pose 28 editing",true) ||
        !expect("42 pose-forms 28 add","ok 42 pose 28 editing") ||
        guide.pose.forms.settings[0] != [90,55,60,30] || guide.pose.forms.settings[1] != [125,32,70,0] ||
        guide.pose.joints != kept.joints || guide.pose.ground != kept.ground ||
        !expect("42 pose-forms 28 remove","ok 42 pose 29 editing",true) || guide.pose != kept) return 182;
    foreach (line; ["42 pose-view 29","42 pose-view 29 pitch 20 pitch 30","42 pose-view 29 pitch 1.5",
                    "42 pose-view 29 perspective -1","42 pose-view 29 width 80","42 pose-view 29 pitch -61",
                    "42 pose-view 29 perspective 101","42 pose-view 29 pitch 15 extra"])
        if (!expect(line,"invalid 42")) return 208;
    if (!expect("42 pose-view 29 pitch 30","paused 42",false,true) ||
        !expect("41 pose-view 29 pitch 30","stale 42") || !expect("42 pose-view 28 pitch 30","pose-changed 42") ||
        !expect("42 pose-view 29 pitch 30","forms-off 42") ||
        !expect("42 pose-forms 29 add","ok 42 pose 30 editing",true) ||
        !expect("42 pose-view 30 perspective 60 pitch 30","ok 42 pose 31 editing",true) ||
        !expect("42 pose-view 31 pitch 30","ok 42 pose 31 editing") ||
        !expect("42 pose-view 31 pitch 0","ok 42 pose 32 editing",true) ||
        guide.pose.forms.view != FormView(0,60) ||
        !expect("42 pose-view 32 pitch -30","ok 42 pose 33 editing",true) ||
        !expect("42 pose-forms 33 ribs height 45","ok 42 pose 34 editing",true) ||
        guide.pose.forms.view != FormView(-30,60) || guide.pose.joints != kept.joints ||
        guide.pose.ground != kept.ground || !guide.history(false) || !guide.history(false) ||
        guide.pose.forms.view != FormView(0,60)) return 209;
    const noHead = guide.pose;
    if (!expect("42 pose-head 36 set tilt 20","head-off 42") ||
        !expect("41 pose-head 36 add","stale 42") || !expect("42 pose-head 35 add","pose-changed 42") ||
        !expect("42 pose-head 36 add","paused 42",false,true) ||
        !expect("42 pose-head 36 add","ok 42 pose 37 editing",true) ||
        !expect("42 pose-head 37 add","ok 42 pose 37 editing")) return 229;
    foreach (line; ["42 pose-head 37 set","42 pose-head 37 set tilt 61","42 pose-head 37 set turn -46",
                    "42 pose-head 37 set spacing 50.5","42 pose-head 37 set eyeLevel 34",
                    "42 pose-head 37 set tilt 2 tilt 3","42 pose-head 37 add turn 5","42 pose-head 37 set pitch 42"])
        if (!expect(line,"invalid 42")) return 230;
    if (!expect("42 pose-head 37 set turn 25 tilt -30 eyeLevel 52 spacing 42","ok 42 pose 38 editing",true) ||
        guide.pose.headGuide.settings != [-30,25,0,52,42] || guide.pose.forms != noHead.forms ||
        !expect("42 pose-head 38 set tilt -30","ok 42 pose 38 editing") ||
        !expect("42 pose-head 38 remove","ok 42 pose 39 editing",true) || guide.pose != noHead) return 231;
    if (!expect("42 pose-face 39 add","head-off 42") ||
        !expect("42 pose-head 39 add","ok 42 pose 40 editing",true) ||
        !expect("42 pose-face 40 set noseLevel 62","face-off 42") ||
        !expect("41 pose-face 40 add","stale 42") || !expect("42 pose-face 39 add","pose-changed 42") ||
        !expect("42 pose-face 40 add","paused 42",false,true) ||
        !expect("42 pose-face 40 add","ok 42 pose 41 editing",true) ||
        !expect("42 pose-face 41 add","ok 42 pose 41 editing")) return 252;
    foreach (line; ["42 pose-face 41 set","42 pose-face 41 set earHeight 37","42 pose-face 41 set earLevel 39",
                    "42 pose-face 41 set mouthWidth 60.5","42 pose-face 41 set mouthLevel 95",
                    "42 pose-face 41 set noseLevel 62 noseLevel 64","42 pose-face 41 remove earLevel 50",
                    "42 pose-face 41 set tilt 20"])
        if (!expect(line,"invalid 42")) return 253;
    if (!expect("42 pose-face 41 set noseLevel 51","face-order 42") ||
        !expect("42 pose-face 41 set mouthLevel 73","face-order 42") ||
        !expect("42 pose-face 41 set mouthWidth 60 earHeight 20 mouthLevel 70 noseLevel 56 earLevel 58",
                "ok 42 pose 42 editing",true) ||
        !expect("42 pose-head 42 set eyeLevel 53","face-order 42") ||
        !expect("42 pose-head 42 set eyeLevel 52 turn -25","ok 42 pose 43 editing",true) ||
        !expect("42 pose-face 43 set earLevel 58","ok 42 pose 43 editing") ||
        guide.pose.headGuide.features.settings != [56,70,60,58,20] ||
        !expect("42 pose-face 43 remove","ok 42 pose 44 editing",true) ||
        guide.pose.headGuide.features.present || !guide.history(false) || !guide.pose.headGuide.features.present ||
        !expect("42 pose-head 45 remove","ok 42 pose 46 editing",true) || guide.pose != noHead) return 254;
    if (!expect("42 pose-head 46 add","ok 42 pose 47 editing",true) ||
        !expect("42 pose-head 47 set pitch 30 turn 10","ok 42 pose 48 editing",true) ||
        !expect("42 pose-head 48 set pitch 30","ok 42 pose 48 editing") ||
        !expect("42 pose-head 47 set pitch 0","pose-changed 42") ||
        !expect("41 pose-head 48 set pitch 0","stale 42") ||
        !expect("42 pose-head 48 set pitch 0","paused 42",false,true) ||
        guide.pose.headGuide.pitch != 30 || guide.pose.forms != noHead.forms) return 281;
    foreach (line; ["42 pose-head 48 set pitch 41","42 pose-head 48 set pitch -41",
                    "42 pose-head 48 set pitch 1.5","42 pose-head 48 set pitch 20 pitch 0",
                    "42 pose-face 48 set pitch 5"])
        if (!expect(line,"invalid 42")) return 282;
    if (!expect("42 pose-face 48 add","ok 42 pose 49 editing",true) ||
        !expect("42 pose-head 49 set pitch -40","ok 42 pose 50 editing",true) ||
        guide.pose.headGuide.pitch != -40 || !guide.pose.headGuide.features.present ||
        !expect("42 pose-head 50 set pitch 0","ok 42 pose 51 editing",true) ||
        guide.pose.headGuide.pitch || !guide.history(false) || guide.pose.headGuide.pitch != -40 ||
        !expect("42 pose-head 52 remove","ok 42 pose 53 editing",true) || guide.pose != noHead) return 283;
    if (!expect("42 pose-palms 53 left angle 0","palms-off 42") ||
        !expect("42 pose-palms 53 add","ok 42 pose 54 editing",true) ||
        !expect("41 pose-palms 54 remove","stale 42") ||
        !expect("42 pose-palms 53 remove","pose-changed 42") ||
        !expect("42 pose-palms 54 remove","paused 42",false,true)) return 302;
    foreach (line; ["42 pose-palms 54 left angle -91","42 pose-palms 54 left width 66",
                    "42 pose-palms 54 right wrist 29","42 pose-palms 54 right length 19",
                    "42 pose-palms 54 right length 25.5","42 pose-palms 54 right wrist 30 wrist 60",
                    "42 pose-palms 54 add angle 10","42 pose-palms 54 left"])
        if (!expect(line,"invalid 42")) return 303;
    if (!expect("42 pose-palms 54 left angle 25 width 38 length 46 wrist 60","ok 42 pose 55 editing",true) ||
        !expect("42 pose-palms 55 left angle 25","ok 42 pose 55 editing") ||
        !expect("42 pose-palms 55 right angle -30","ok 42 pose 56 editing",true) ||
        guide.pose.palms.settings[0] != [25,38,46,60] || guide.pose.palms.settings[1] != [-30,34,42,64] ||
        !expect("42 pose-palms 56 remove","ok 42 pose 57 editing",true) || guide.pose != noHead) return 304;
    if (!expect("42 pose-bases 57 add","palms-off 42") ||
        !expect("42 pose-palms 57 add","ok 42 pose 58 editing",true) ||
        !expect("42 pose-bases 58 left ring 62","bases-off 42") ||
        !expect("42 pose-bases 58 add","ok 42 pose 59 editing",true) ||
        !expect("41 pose-bases 59 remove","stale 42") ||
        !expect("42 pose-bases 58 remove","pose-changed 42") ||
        !expect("42 pose-bases 59 remove","paused 42",false,true)) return 324;
    foreach (line; ["42 pose-bases 59 left index 4","42 pose-bases 59 left little 96",
                    "42 pose-bases 59 right flip 2","42 pose-bases 59 right middle 37.5",
                    "42 pose-bases 59 right ring 65 ring 64","42 pose-bases 59 left",
                    "42 pose-bases 59 add flip 1","42 pose-bases 59 remove index 12"])
        if (!expect(line,"invalid 42")) return 325;
    if (!expect("42 pose-bases 59 left index 29","base-order 42") ||
        !expect("42 pose-bases 59 left index 29 middle 45 flip 1","ok 42 pose 60 editing",true) ||
        !expect("42 pose-bases 60 add","ok 42 pose 60 editing") ||
        !expect("42 pose-bases 60 left flip 1","ok 42 pose 60 editing") ||
        !expect("42 pose-bases 60 right little 91 ring 67","ok 42 pose 61 editing",true) ||
        guide.pose.palms.bases.settings[0] != [29,45,64,88,1] ||
        guide.pose.palms.bases.settings[1] != [12,38,67,91,0] ||
        !expect("42 pose-bases 61 remove","ok 42 pose 62 editing",true) ||
        guide.pose.palms.bases.present || !guide.pose.palms.present || !guide.history(false) ||
        !guide.pose.palms.bases.present || !expect("42 pose-palms 63 remove","ok 42 pose 64 editing",true) ||
        guide.pose != noHead) return 326;
    if (!expect("42 pose-fingers 64 add","palms-off 42") ||
        !expect("42 pose-palms 64 add","ok 42 pose 65 editing",true) ||
        !expect("42 pose-fingers 65 add","bases-off 42") ||
        !expect("42 pose-bases 65 add","ok 42 pose 66 editing",true) ||
        !expect("42 pose-fingers 66 left indexLength 88","fingers-off 42") ||
        !expect("42 pose-fingers 66 add","ok 42 pose 67 editing",true) ||
        !expect("41 pose-fingers 67 remove","stale 42") ||
        !expect("42 pose-fingers 66 remove","pose-changed 42") ||
        !expect("42 pose-fingers 67 remove","paused 42",false,true)) return 347;
    foreach (line; ["42 pose-fingers 67 left indexLength 24","42 pose-fingers 67 left littleSpread 41",
                    "42 pose-fingers 67 right ringSpread -41","42 pose-fingers 67 right middleLength 58.5",
                    "42 pose-fingers 67 right ringLength 65 ringLength 64","42 pose-fingers 67 left",
                    "42 pose-fingers 67 add ringSpread 1","42 pose-fingers 67 remove indexLength 76"])
        if (!expect(line,"invalid 42")) return 348;
    if (!expect("42 pose-fingers 67 left indexSpread 40","finger-order 42") ||
        !expect("42 pose-fingers 67 left indexSpread 10","ok 42 pose 68 editing",true) ||
        !expect("42 pose-palms 68 left width 15","finger-order 42") ||
        !expect("42 pose-bases 68 left index 25","finger-order 42") ||
        !expect("42 pose-fingers 68 add","ok 42 pose 68 editing") ||
        !expect("42 pose-fingers 68 left indexSpread 10","ok 42 pose 68 editing") ||
        !expect("42 pose-fingers 68 right littleLength 56 ringSpread 6","ok 42 pose 69 editing",true) ||
        guide.pose.palms.bases.fingers.settings[0] != [82,92,85,66,10,-1,4,12] ||
        guide.pose.palms.bases.fingers.settings[1] != [82,92,85,56,-7,-1,6,12] ||
        !expect("42 pose-fingers 69 remove","ok 42 pose 70 editing",true) ||
        guide.pose.palms.bases.fingers.present || !guide.pose.palms.bases.present ||
        !guide.history(false) || !guide.pose.palms.bases.fingers.present ||
        !expect("42 pose-bases 71 remove","ok 42 pose 72 editing",true) ||
        guide.pose.palms.bases.present || !expect("42 pose-palms 72 remove","ok 42 pose 73 editing",true) ||
        guide.pose != noHead) return 349;
    if (!expect("42 pose-finger-bends 73 add","palms-off 42") ||
        !expect("42 pose-palms 73 add","ok 42 pose 74 editing",true) ||
        !expect("42 pose-finger-bends 74 add","bases-off 42") ||
        !expect("42 pose-bases 74 add","ok 42 pose 75 editing",true) ||
        !expect("42 pose-finger-bends 75 add","fingers-off 42") ||
        !expect("42 pose-fingers 75 add","ok 42 pose 76 editing",true) ||
        !expect("42 pose-finger-bends 76 left indexNear 20","finger-bends-off 42") ||
        !expect("42 pose-finger-bends 76 add","ok 42 pose 77 editing",true) ||
        !expect("41 pose-finger-bends 77 remove","stale 42") ||
        !expect("42 pose-finger-bends 76 remove","pose-changed 42") ||
        !expect("42 pose-finger-bends 77 remove","paused 42",false,true)) return 372;
    foreach (line; ["42 pose-finger-bends 77 left indexNear 91","42 pose-finger-bends 77 left littleFar 66",
                    "42 pose-finger-bends 77 right ringFar -66","42 pose-finger-bends 77 right middleNear 8.5",
                    "42 pose-finger-bends 77 right ringNear 5 ringNear 4","42 pose-finger-bends 77 left",
                    "42 pose-finger-bends 77 add ringNear 1","42 pose-finger-bends 77 remove indexNear 0"])
        if (!expect(line,"invalid 42")) return 373;
    if (!expect("42 pose-finger-bends 77 left indexNear 10 indexFar -60 middleNear -75 middleFar 60","finger-order 42") ||
        !expect("42 pose-finger-bends 77 left indexNear -30 indexFar -20","ok 42 pose 78 editing",true) ||
        !expect("42 pose-finger-bends 78 add","ok 42 pose 78 editing") ||
        !expect("42 pose-finger-bends 78 left indexNear -30","ok 42 pose 78 editing") ||
        !expect("42 pose-finger-bends 78 right littleNear 25 littleFar 15","ok 42 pose 79 editing",true) ||
        guide.pose.palms.bases.fingers.bends.settings[0] != [-30,0,0,0,-20,0,0,0] ||
        guide.pose.palms.bases.fingers.bends.settings[1] != [0,0,0,25,0,0,0,15] ||
        !expect("42 pose-finger-bends 79 remove","ok 42 pose 80 editing",true) ||
        guide.pose.palms.bases.fingers.bends.present || !guide.pose.palms.bases.fingers.present ||
        !guide.history(false) || !guide.pose.palms.bases.fingers.bends.present ||
        !expect("42 pose-fingers 81 remove","ok 42 pose 82 editing",true) ||
        guide.pose.palms.bases.fingers.present || !expect("42 pose-palms 82 remove","ok 42 pose 83 editing",true) ||
        guide.pose != noHead) return 374;
    if (!expect("42 pose-thumbs 83 add","palms-off 42") ||
        !expect("42 pose-palms 83 add","ok 42 pose 84 editing",true) ||
        !expect("42 pose-thumbs 84 add","bases-off 42") ||
        !expect("42 pose-bases 84 add","ok 42 pose 85 editing",true) ||
        !expect("42 pose-thumbs 85 add","fingers-off 42") ||
        !expect("42 pose-fingers 85 add","ok 42 pose 86 editing",true) ||
        !expect("42 pose-thumbs 86 left pinch 1","thumbs-off 42") ||
        !expect("42 pose-thumbs 86 add","ok 42 pose 87 editing",true) ||
        !expect("41 pose-thumbs 87 remove","stale 42") ||
        !expect("42 pose-thumbs 86 remove","pose-changed 42") ||
        !expect("42 pose-thumbs 87 remove","paused 42",false,true)) return 398;
    foreach (line; ["42 pose-thumbs 87 left root 9","42 pose-thumbs 87 left bend 111",
                    "42 pose-thumbs 87 right pinch 2","42 pose-thumbs 87 right length 54.5",
                    "42 pose-thumbs 87 right angle 5 angle 4","42 pose-thumbs 87 left",
                    "42 pose-thumbs 87 add root 80","42 pose-thumbs 87 remove pinch 1"])
        if (!expect(line,"invalid 42")) return 399;
    if (!expect("42 pose-thumbs 87 left root 60 length 145 angle -42 bend 51 pinch 1","ok 42 pose 88 editing",true) ||
        !expect("42 pose-thumbs 88 left pinch 1","ok 42 pose 88 editing") ||
        !expect("42 pose-thumbs 88 right angle -25","ok 42 pose 89 editing",true) ||
        guide.pose.palms.bases.fingers.thumbs.settings[0] != [60,145,-42,51,1] ||
        guide.pose.palms.bases.fingers.thumbs.settings[1] != [45,105,-25,30,0] ||
        !expect("42 pose-thumbs 89 remove","ok 42 pose 90 editing",true) ||
        !guide.history(false) || !guide.pose.palms.bases.fingers.thumbs.present ||
        !expect("42 pose-palms 91 remove","ok 42 pose 92 editing",true) || guide.pose != noHead) return 400;
    if (!expect("42 pose-hand-shape 92 add","palms-off 42") ||
        !expect("42 pose-palms 92 add","ok 42 pose 93 editing",true) ||
        !expect("42 pose-bases 93 add","ok 42 pose 94 editing",true) ||
        !expect("42 pose-fingers 94 add","ok 42 pose 95 editing",true) ||
        !expect("42 pose-hand-shape 95 add","thumbs-off 42") ||
        !expect("42 pose-thumbs 95 add","ok 42 pose 96 editing",true) ||
        !expect("42 pose-hand-shape 96 left arc 23","hand-shape-off 42") ||
        !expect("42 pose-hand-shape 96 add","ok 42 pose 97 editing",true) ||
        !expect("41 pose-hand-shape 97 remove","stale 42") ||
        !expect("42 pose-hand-shape 96 remove","pose-changed 42") ||
        !expect("42 pose-hand-shape 97 remove","paused 42",false,true)) return 425;
    foreach (line; ["42 pose-hand-shape 97 left arc 31","42 pose-hand-shape 97 left flare -1",
                    "42 pose-hand-shape 97 right taper 39","42 pose-hand-shape 97 right thumbWidth 23.5",
                    "42 pose-hand-shape 97 right arc 4 arc 9","42 pose-hand-shape 97 left",
                    "42 pose-hand-shape 97 add arc 10","42 pose-hand-shape 97 remove taper 40"])
        if (!expect(line,"invalid 42")) return 426;
    if (!expect("42 pose-hand-shape 97 left arc 26 taper 65 flare 41 thumbWidth 27 indexWidth 17 middleWidth 18 ringWidth 15 littleWidth 12","ok 42 pose 98 editing",true) ||
        !expect("42 pose-hand-shape 98 left arc 26","ok 42 pose 98 editing") ||
        !expect("42 pose-hand-shape 98 add","ok 42 pose 98 editing") ||
        !expect("42 pose-hand-shape 98 right ringWidth 16","ok 42 pose 99 editing",true) ||
        guide.pose.palms.bases.fingers.thumbs.shape.settings[0]!=[26,65,41,27,17,18,15,12] ||
        guide.pose.palms.bases.fingers.thumbs.shape.settings[1]!=[14,68,24,24,20,21,16,16] ||
        !expect("41 pose-contact 99 left order 1","stale 42") ||
        !expect("42 pose-contact 98 left order 1","pose-changed 42") ||
        !expect("42 pose-contact 99 left order 1","paused 42",false,true) ||
        !expect("42 pose-contact 99 left order 1 order 2","invalid 42") ||
        !expect("42 pose-contact 99 right gap 2.5","invalid 42") ||
        !expect("42 pose-contact 99 right roll 61","invalid 42") ||
        !expect("42 pose-contact 99 left order 0","ok 42 pose 99 editing") ||
        !expect("42 pose-hand-shape 99 remove","ok 42 pose 100 editing",true) ||
        !guide.history(false) || !guide.pose.palms.bases.fingers.thumbs.shape.present ||
        !expect("42 pose-thumbs 101 remove","ok 42 pose 102 editing",true) ||
        guide.pose.palms.bases.fingers.thumbs.shape.present ||
        !expect("42 pose-palms 102 remove","ok 42 pose 103 editing",true) || guide.pose!=noHead) return 427;
    guide.close(true);
    if (!expect("42 pose-hand-shape 104 add","pose-closed 42") ||
        !expect("42 pose-thumbs 104 add","pose-closed 42") ||
        !expect("42 pose-finger-bends 104 add","pose-closed 42") ||
        !expect("42 pose-fingers 104 add","pose-closed 42") ||
        !expect("42 pose-bases 104 add","pose-closed 42") ||
        !expect("42 pose-palms 104 add","pose-closed 42") ||
        !expect("42 pose-face 104 add","pose-closed 42") ||
        !expect("42 pose-head 104 set pitch 10","pose-closed 42") ||
        !expect("42 pose-view 104 perspective 0","pose-closed 42") ||
        !expect("42 pose-forms 104 add","pose-closed 42") ||
        !expect("42 pose-proportions 104 hips 200","pose-closed 42") ||
        !expect("42 pose-feet 104 lift-right","pose-closed 42") ||
        !expect("42 pose-move 104 head 60 60 single","pose-closed 42") ||
        !expect("pose","ok 42 pose 104 tracing") || !expect("status","ok 42 ready") ||
        editor.revision() != before || editor.capacity() != counts || editor.dirty() ||
        session.updates || session.revision != 42 || !unchanged(drawing.ptr,baseline)) return 46;
    return 0;
}

private int contactChecks(ref const GuideLayout layout)
{
    const page = Page(1000,2000), half = Page(500,1000);
    bool roundTrip(ref const Pose pose, char versionDigit)
    {
        GuideLayout current = layout, copy = layout;
        current.pose = pose;
        char[2048] bytes = void;
        auto w = Writer(bytes[]);
        if (!writeLayout(w,current) || bytes["GenesisArtStudioGuides ".length+1] != versionDigit ||
            !parseLayout(bytes[0 .. w.used],copy) || copy != current ||
            parseLayout(bytes[0 .. w.used-7],copy) || copy != current) return false;
        if (versionDigit == '7')
        {
            bytes["GenesisArtStudioGuides 17\ncontacts ".length] = '0';
            if (parseLayout(bytes[0 .. w.used],copy) || copy != current) return false;
        }
        return true;
    }
    bool near(double a, double b, double error = 0.001)
    {
        return a-b <= error && b-a <= error;
    }
    bool set(int side, int field, int n)
    {
        ContactEdit edit;
        return edit.put(field,n) && guide.contacts(side,edit);
    }
    guide.load(layout.pose);
    if (!guide.begin(page,layout.figures,layout.landmarks) || set(0,0,1) || set(1,4,50)) return 431;
    PalmGuides palms;
    palms.present = palms.bases.present = palms.bases.fingers.present = palms.bases.fingers.thumbs.present = true;
    palms.enableShape();
    if (!guide.setPalms(palms) || !roundTrip(guide.pose,'6')) return 432;
    foreach (side; 0 .. 2) foreach (flip; 0 .. 2) foreach (bent; 0 .. 2) foreach (order; [1,2])
    {
        auto hand = palms;
        hand.bases.settings[side][4] = flip;
        hand.bases.fingers.bends.present = bent != 0;
        hand.bases.fingers.thumbs.settings[side] = [65,170,-46,35,1];
        if (!guide.setPalms(hand)) return 433;
        const before = guide.pose;
        const pinch = before.projectPalm(side,page);
        ContactEdit card;
        if (!card.put(0,order) || !card.put(1,-17) || !card.put(2,26) || !card.put(3,14) ||
            card.put(0,1) || card.put(4,86) || !guide.contacts(side,card)) return 434;
        const held = guide.pose;
        const p = held.projectPalm(side,page), small = held.projectPalm(side,half);
        const t = p.thumb;
        const span = distance(p.wrist,p.knuckles);
        if (!pinch.thumb.contact || p.tips != pinch.tips || p.card.index != p.tips[0] ||
            p.card.thumb == p.card.index || !t.contact || t.tip != p.card.thumb ||
            !near(distance(t.root,t.joint),span*1.7*0.55) || !near(distance(t.joint,t.tip),span*1.7*0.45) ||
            !near(distance(p.card.corners[0],p.card.corners[3]),span*0.26*1.70) ||
            held.projectPalm(1-side,page).card.order || !roundTrip(held,'7')) return 435;
        foreach (i,q; p.card.corners)
            if (!near(q.x,2*small.card.corners[i].x) || !near(q.y,2*small.card.corners[i].y)) return 436;
        double enter, leave;
        if (!p.card.covered(p.card.index,p.card.thumb,enter,leave) || enter || leave != 1) return 437;
        const token = guide.revision;
        if (!guide.contacts(side,card) || guide.revision != token || !guide.history(false) || guide.pose != before ||
            !guide.history(true) || guide.pose != held || !guide.history(false)) return 438;
        PalmGuides shortHand = held.palms;
        shortHand.bases.fingers.thumbs.settings[side][1] = 40;
        if (!guide.setPalms(shortHand)) return 439;
        const shortTip = guide.pose.projectPalm(side,page).thumb;
        if (shortTip.contact || !(shortTip.gap > 0) || !near(shortTip.gap,distance(shortTip.tip,p.card.thumb)) ||
            !near(distance(shortTip.root,shortTip.joint)+distance(shortTip.joint,shortTip.tip),span*0.4)) return 440;
    }
    guide.load(layout.pose);
    if (!guide.begin(page,layout.figures,layout.landmarks) || !guide.feet(FootAction.add,page)) return 441;
    const floor = guide.pose;
    foreach (side; 0 .. 2)
    {
        ContactEdit shoe;
        if (!shoe.put(4,53) || !shoe.put(5,14) || !shoe.put(6,6) || !guide.contacts(side,shoe)) return 442;
        const base = guide.pose;
        const profile = base.projectShoe(side,page), small = base.projectShoe(side,half);
        if (!profile.present || profile.inverted || !near(profile.span,148) || !roundTrip(base,'7') ||
            profile.edge[3] != base.ground.marks[side*2].pixels(page) ||
            profile.edge[4] != base.ground.marks[side*2+1].pixels(page)) return 443;
        foreach (i,p; profile.edge)
            if (!near(p.x,2*small.edge[i].x) || !near(p.y,2*small.edge[i].y)) return 444;
        const rev = guide.revision;
        if (set(side,4,12) || set(side,7,53) || guide.revision != rev ||
            !set(side,7,-10) || guide.pose.ground.support.feet[side] != Contact.below ||
            guide.pose.ground.support.feet[1-side] != Contact.sole ||
            guide.feet(FootAction.floor,page,Point(0,1)) ||
            !guide.feet(side ? FootAction.plantRight : FootAction.plantLeft,page) ||
            guide.pose.ground.support.feet != [Contact.sole,Contact.sole] ||
            guide.pose.ground.marks[2*side].y != 938000 || guide.pose.joints != base.joints ||
            !guide.history(false) || !guide.history(false) || guide.pose != base) return 445;
        if (!guide.configure(false,3) || set(side,8,15) || guide.pose != base ||
            !guide.configure(false,0)) return 446;
        foreach (angle; [-15,-5,5,21])
        {
            const j = side ? Joint.rightAnkle : Joint.leftAnkle;
            const pivot = side*2+(angle > 0 ? 1 : 0);
            if (!set(side,8,angle)) return 447;
            const rolled = guide.pose, token = guide.revision;
            if (rolled.ground.roll(side,page) != angle ||
                rolled.ground.support.feet[side] != (angle > 0 ? Contact.toe : Contact.heel) ||
                rolled.ground.marks[pivot] != base.ground.marks[pivot] ||
                rolled.ground.marks[2-2*side .. 4-2*side] != base.ground.marks[2-2*side .. 4-2*side] ||
                !near(rolled.projectShoe(side,page).span,profile.span,0.003) ||
                !near(rolled.projectShoe(side,page).clearance,profile.clearance,0.003) ||
                !lengths(base,rolled,page,j-2) || !set(side,8,angle) || guide.revision != token ||
                set(side,8,-angle) || guide.pose != rolled || !roundTrip(rolled,'7')) return 448;
            foreach (i,q; rolled.joints) if (i != j && i != j-1 && q != base.joints[i]) return 449;
            if (!guide.feet(side ? FootAction.plantRight : FootAction.plantLeft,page) ||
                !near(guide.pose.projectShoe(side,page).span,profile.span,0.003) ||
                !guide.history(false) || guide.pose != rolled) return 454;
            if (!set(side,8,0) || guide.pose.ground.support.feet[side] != Contact.sole ||
                !guide.history(false) || guide.pose != rolled || !guide.history(false) || guide.pose != base ||
                !guide.history(true) || guide.pose != rolled || !guide.history(false)) return 450;
        }
        if (!guide.history(false) || guide.pose != floor) return 451;
    }
    if (!guide.setPalms(palms) || !set(0,0,1) || !set(1,4,53) || !roundTrip(guide.pose,'7')) return 452;
    if (!set(0,0,0) || !set(1,4,0) || !roundTrip(guide.pose,'6')) return 453;
    guide.close(false);
    return 0;
}

private int run()
{
    if (GetFileAttributesW(copy.ptr) != uint.max || GetFileAttributesW(drawing.ptr) != uint.max) return 1;
    scope(exit) { baseline.free(); editor.releaseHistory(); }
    GuideLayout layout;
    if (const failed = layouts(layout)) return failed;
    if (const failed = motion(layout)) return failed;
    if (const failed = constraints(layout)) return failed;
    if (const failed = bends(layout)) return failed;
    if (const failed = footChecks(layout)) return failed;
    if (const failed = proportionChecks(layout)) return failed;
    if (const failed = formChecks(layout)) return failed;
    if (const failed = viewChecks(layout)) return failed;
    if (const failed = headChecks(layout)) return failed;
    if (const failed = featureChecks(layout)) return failed;
    if (const failed = pitchChecks(layout)) return failed;
    if (const failed = palmChecks(layout)) return failed;
    if (const failed = contactChecks(layout)) return failed;
    if (const failed = liveChecks(layout)) return failed;
    enum report = "Contacts cards=16 short=16 shoe_edges=20 rolls=8 pivot=exact leg_tolerance_px=0.02 scale=1/2 layouts=16+17 undo=exact\n" ~
                  "Hand shapes hands=2 variants=48 knots=2448 controls=4896 tolerance_px=0.001 scale=1/2 guide=16 undo=exact\n" ~
                  "Thumbs hands=2 fingers=straight+bent pinch_trials=96 scale=1/2 tolerance_px=0.001 guide=15 undo=exact\n" ~
                  "Finger bends hands=2 fingers=4 settings=3 layouts=7 points=1008 segments=1008 tolerance_px=0.001 scale=1/2 crossing=blocked undo=exact\n" ~
                  "Fingers hands=2 tips=4 settings=3 layouts=7 points=336 tolerance_px=0.001 scale=1/2 crossing=blocked undo=exact\n" ~
                  "Bases hands=2 fingers=4 settings=3 layouts=7 points=336 tolerance_px=0.001 scale=1/2 minGap=10% flip=exact undo=exact\n" ~
                  "Palms hands=2 settings=3 bases=7 points=252 tolerance_px=0.001 scale=1/2 wrist=exact undo=exact layouts=4-11\n" ~
                  "Pitch frames=8 combinations=12 points=960 visibility=exact tolerance_px=0.001 scale=1/2 undo=exact layouts=8,9,10\n" ~
                  "Face frames=5 combinations=6 landmarks=10 tolerance_px=0.001 scale=1/2 eyes=fixed undo=exact layouts=8,9\n" ~
                  "Head frames=5 combinations=6 tolerance_px=0.001 scale=1/2 joints=exact undo=exact layouts=4..8\n" ~
                  "View pitch=30/0/-30 perspective=60 projections=12 tolerance_px=0.001 joints=exact feet=fixed undo=exact layouts=6,7\n" ~
                  "Forms ribs=90/55/60/30 pelvis=120/35/75/-25 builds=A,B silhouette=exact joints=exact feet=fixed undo=exact layout=6\n" ~
                  "Proportions shoulders/hips/torso A=440/200/610 B=340/264/670 contacts=fixed pins=both undo=exact layout=half rollback=exact\n" ~
                  "Feet floor=1896 both=124..697 right=549..697 pelvis=523 heel=272 toe=124 " ~
                  "air=none below=excluded pins=exact layout=5 undo=exact\n" ~
                  "Bend kneeL=218.822,1437.828 kneeR=447.273,1495.374 cap30=refused cap45=ok " ~
                  "elbowR=421.010,660.494 wrist=351,859 straight=both pairs=256 undo=exact\n" ~
                  "Pivot elbow=247.152,688.930 wrist=377.603,813.358 pins=L,R,both knees=447.273,1495.374/734.665,1507.358 " ~
                  "ankles=fixed maxTolerance_px=0.02 pairs=256 undo=exact rollback=both\n" ~
                  "Pose joints=16 elbow=261,622 wrist=377,760 knee=570,1444 ankle=541,1802 " ~
                  "undo=32 guides=1-4 saved=exact drawing=unchanged\n";
    DWORD bytes;
    if (!WriteFile(GetStdHandle(STD_OUTPUT_HANDLE),report.ptr,report.length,&bytes,null) ||
        bytes != report.length) return 47;
    return 0;
}

extern(C) void poseEntry() { ExitProcess(run()); }
