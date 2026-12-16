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
    guide.close(true);
    if (!expect("42 pose-move 6 head 60 60 single","pose-closed 42") ||
        !expect("pose","ok 42 pose 6 tracing") || !expect("status","ok 42 ready") ||
        editor.revision() != before || editor.capacity() != counts || editor.dirty() ||
        session.updates || session.revision != 42 || !unchanged(drawing.ptr,baseline)) return 46;
    return 0;
}

private int run()
{
    if (GetFileAttributesW(copy.ptr) != uint.max || GetFileAttributesW(drawing.ptr) != uint.max) return 1;
    scope(exit) { baseline.free(); editor.releaseHistory(); }
    GuideLayout layout;
    if (const failed = layouts(layout)) return failed;
    if (const failed = motion(layout)) return failed;
    if (const failed = liveChecks(layout)) return failed;
    enum report = "Pose joints=16 elbow=261,622 wrist=377,760 knee=570,1444 ankle=541,1802 " ~
                  "undo=32 guides=1-4 saved=exact drawing=unchanged\n";
    DWORD bytes;
    if (!WriteFile(GetStdHandle(STD_OUTPUT_HANDLE),report.ptr,report.length,&bytes,null) ||
        bytes != report.length) return 47;
    return 0;
}

extern(C) void poseEntry() { ExitProcess(run()); }
