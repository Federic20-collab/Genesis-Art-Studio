// SPDX-License-Identifier: 0BSD
module live_tests;

import studio.live;
import studio.preview : RasterFrame, PngResult;
import studio.curves;
import studio.editor;
import studio.mirror : MirrorAxis;
import studio.document;
import studio.view;
import studio.platform.files;
import core.sys.windows.winbase : ExitProcess, GetFileAttributesW;

private __gshared Block baseline;
private __gshared Editor e;
private __gshared Session session;
private __gshared Document doc;
private __gshared char[liveLineBytes] output;
private enum project = "live-test.genart"w;

private bool expect(const(char)[] line, string reply, bool change = false, bool held = false)
{
    auto w = Writer(output[]);
    if (session.request(line,w,project.ptr,baseline,e,held) != change ||
        w.failed || w.used < reply.length) return false;
    foreach (i,c; reply) if (output[i] != c) return false;
    return true;
}

private bool fakeImage(ref Block pixels, const(Stroke)[] items, ref const RasterFrame frame, PngResult* info)
{
    if (frame.x == 37 && frame.zoom != 1)
    {
        if (frame.y != 13 || frame.clipPage || frame.paper || frame.trim ||
            !((frame.width == 137 && frame.height == 92 && frame.zoom == 137.0/91) ||
              (frame.width == 151 && frame.height == 101 && frame.zoom == 101.0/61)) ||
            !pixels.allocate(3)) return false;
        *info = PngResult(frame.width,frame.height);
        pixels.bytes[] = 'a';
        return true;
    }
    if (frame.zoom == 2)
    {
        if (frame.x || frame.y || frame.width != 3200 || frame.height != 2000 ||
            frame.clipPage || !frame.paper || frame.trim || frame.page != Page.init ||
            !pixels.allocate(3)) return false;
        *info = PngResult(frame.width,frame.height);
        pixels.bytes[] = 'a';
        return true;
    }
    if (frame.x == 37)
    {
        if (frame.y != 13 || frame.width != 91 || frame.height != 61 ||
            frame.zoom != 1 || frame.paper || frame.trim || frame.clipPage || frame.page != Page.init ||
            frame.offset != Point.init || !pixels.allocate(3)) return false;
        *info = PngResult(91,61);
        pixels.bytes[] = 'a';
        return true;
    }
    if (frame.width != 800 || frame.x || frame.y || frame.zoom != 0.5 ||
        frame.page != Page.init || items.length != 1) return false;
    if (frame.clipPage)
    {
        // The two fit requests use different anchors to check both fields.
        if (frame.height != 800 || frame.offset != Point(0,frame.paper ? 150 : 300)) return false;
    }
    else if (frame.height != 500 || !frame.paper || frame.offset != Point.init) return false;
    *info = frame.trim ? PngResult(21,37,false,14,319) : PngResult(frame.width,frame.height);
    if (!pixels.allocate(6001)) return false;
    pixels.bytes[] = frame.grayscale ? 'g' : 'a';
    return true;
}

private __gshared int renders;

private bool fakePixels(ref Block pixels, const(Stroke)[] items, bool paper, Page page)
{
    ++renders;
    if (!pixels.allocate(page.width*page.height*4)) return false;
    auto first = cast(ubyte*)pixels.bytes.ptr;
    first[0] = 0x56;
    first[1] = 0x34;
    first[2] = 0x12;
    first[3] = paper ? 255 : 128;
    return true;
}

private int runTests()
{
    if (GetFileAttributesW(project.ptr) != uint.max) return 1;
    if (!saveProject(project.ptr,null,&baseline)) return 2;
    session.revision = 42;
    if (!expect("status\n","ok 42 ready objects 0")) return 3;
    if (!expect("capacity\n","ok 42 capacity objects 0 2048 layers 1 128 canvas 1600 1000 8192 nodes 0 16 0 0 undo 0 redo 0 steps 128") ||
        !expect("capacity gradients","ok 42 capacity objects 0 2048 layers 1 128 canvas 1600 1000 8192 nodes 0 16 0 0 undo 0 redo 0 steps 128 gradients 0 8 0 0") ||
        !expect("capacity gradients history","invalid 42") ||
        !expect("capacity gradients gradients","invalid 42") ||
        !expect("capacity history gradients extra","invalid 42") ||
        !expect("capacity history gradients","paused 42",false,true) ||
        !expect("capacity extra","invalid 42") || !expect("capacity","paused 42",false,true) ||
        session.revision != 42 || session.updates || e.dirty() || !unchanged(project.ptr,baseline)) return 310;
    if (!expect("guides","ok 42 guides canvas 1600 1000 visible 0 columns 3 halves 15 margin 6 divisions 1 landmarks 0 ") ||
        !expect("guides set","invalid 42") || !expect("guides","paused 42",false,true)) return 231;
    session.guides = GuideState(FigureGuides(4,16,10,false),Landmarks([18,44,51,75]),true,true);
    if (!expect("guides\n","ok 42 guides canvas 1600 1000 visible 1 columns 4 halves 16 margin 10 divisions 0 landmarks 1 " ~
        "axes 200 600 1000 1400 levels 100 150 200 250 300 350 400 450 500 550 600 650 700 750 800 850 900 " ~
        "shoulders 18 244 waist 44 452 hips 51 508 knees 75 700") || session.revision != 42 ||
        session.updates || e.dirty() || !unchanged(project.ptr,baseline)) return 232;
    session.guides.face = FaceGuides([42,68,85]);
    session.guides.faceVisible = true;
    if (!expect("guides face","ok 42 guides canvas 1600 1000 visible 1 columns 4 halves 16 margin 10 divisions 0 landmarks 1 " ~
        "axes 200 600 1000 1400 levels 100 150 200 250 300 350 400 450 500 550 600 650 700 750 800 850 900 " ~
        "shoulders 18 244 waist 44 452 hips 51 508 knees 75 700 face 1 eyes 42 142 nose 68 168 mouth 85 185") ||
        !expect("guides face extra","invalid 42") || !expect("guides face","paused 42",false,true) ||
        session.revision != 42 || session.updates || e.dirty() || !unchanged(project.ptr,baseline)) return 294;
    session.guides.face.spacing = 65;
    if (!expect("guides eyes","ok 42 guides canvas 1600 1000 visible 1 columns 4 halves 16 margin 10 divisions 0 landmarks 1 " ~
        "axes 200 600 1000 1400 levels 100 150 200 250 300 350 400 450 500 550 600 650 700 750 800 850 900 " ~
        "shoulders 18 244 waist 44 452 hips 51 508 knees 75 700 face 1 eyes 42 142 nose 68 168 mouth 85 185 " ~
        "spacing 65 left-eye 174 right-eye 226") || !expect("guides eyes more","invalid 42") ||
        !expect("guides eyes","paused 42",false,true) || !unchanged(project.ptr,baseline)) return 296;
    session.guides.visible = false;
    if (!expect("guides","invalid 42")) return 233;
    session.guides = GuideState.init;
    if (!expect("42 canvas 1600 1000\n","ok 42 unchanged") ||
        !expect("42 canvas 1600 0\n","invalid 42") ||
        !expect("42 canvas 8193 1601\n","invalid 42") ||
        !expect("42 canvas -1 10\n","invalid 42") ||
        !expect("42 canvas 2.5 10\n","invalid 42") ||
        !expect("42 canvas 3200 2000 extra\n","invalid 42") ||
        !expect("41 canvas 1000 1600\n","stale 42")) return 201;
    if (!expect("42 put curve 10 \"Line\" width 8 taper both stroke #234567 on fill #ffaa88 off cubic 100 200 200 80 300 400 500 200\n","ok 43 saved",true)) return 4;
    if (e.dirty() || !e.canUndo() || !unchanged(project.ptr,baseline) || e.count != 1) return 5;
    const firstArea = session.lastEdit;
    if (!firstArea.available(Page.init) || firstArea.paths.left != 100 || firstArea.paths.right != 500 ||
        firstArea.width != 8) return 270;
    if (!expect("43 width 10 8\n","ok 43 unchanged")) return 28;
    foreach (bad; ["43 width 10 0","43 width 10 0.25","43 width 10 96.5","43 width 10 4.50",
                   "43 width 10 .5","43 width 10 2.5e0","43 width 10 -0.5"])
        if (!expect(bad,"invalid 43") || !unchanged(project.ptr,baseline)) return 365;
    if (!expect("42 remove 10\n","stale 43") || !expect("43 remove 10 bad\n","invalid 43")) return 6;
    if (!expect("43 width 10 5\n","paused 43",false,true)) return 7;
    if (!expect("43 move 10 -1000 0\n","invalid") || !expect("43 width 10 99\n","invalid") ||
        !expect("43 stroke 10 #ffffff off\n","invalid") || !expect("43 out 10 2 0 0\n","invalid") ||
        !expect("43 remove 20\n","invalid")) return 8;
    if (!expect("43 anchor 10 0 -0.001 200","invalid 43") ||
        !expect("43 anchor 10 1 500 1000.000001","invalid 43") ||
        !expect("43 anchor 10 2 110 190","invalid 43") || !unchanged(project.ptr,baseline)) return 348;
    foreach (bad; ["43 bend 10 1 0.5 0 30","43 bend 10 0 0 0 5","43 bend 10 0 1 30 30",
                   "43 bend 10 0 0.5 30","43 bend 10 0 0.5 0 40 extra","43 bend 10 0 0.5 0 100000000"])
        if (!expect(bad,"invalid 43") || !unchanged(project.ptr,baseline)) return 349;
    if (!expect("42 bend 10 0 0.5 0 30","stale 43") ||
        !expect("43 bend 10 0 0.5 0 30","paused 43",false,true) ||
        !expect("43 bend 10 0 0.5 0 0","ok 43 unchanged")) return 350;
    e.strokes[0].locked = true;
    if (!expect("43 bend 10 0 0.5 0 30","locked 43")) return 351;
    e.strokes[0].locked = false;
    if (session.lastEdit != firstArea) return 271;
    if (!expect("43 anchor 10 0 110 190\n","ok 44 saved",true) ||
        e.strokes[0].h1 != Point(210,70) || !e.selectId(10)) return 9;
    if (!expect("44 in 10 1 270 270\n","ok 45 saved",true) ||
        !expect("45 out 10 0 220 70\n","ok 46 saved",true) ||
        !expect("46 width 10 60\n","ok 47 saved",true) ||
        !expect("47 taper 10 start\n","ok 48 saved",true) ||
        !expect("48 rename 10 \"Arc 1\"\n","ok 49 saved",true) ||
        !expect("49 stroke 10 #abcdef on\n","ok 50 saved",true)) return 10;
    if (!loadProject(project.ptr,doc) || doc.count != 1 || doc.items[0] != e.strokes[0] ||
        doc.items[0].style.paint.stroke != 0xabcdef || e.selected != 0) return 11;
    if (!expect("get 10\n","ok 50 GenesisArtStudio 1") || !expect("at 0\n","ok 50 GenesisArtStudio 1")) return 12;
    if (!expect("50 put shape 75 \"Loop\" width 4 taper even stroke #004f8f off fill #ffaa66 on nodes 2 node 100 100 110 90 140 140 node 300 300 200 200 210 210\n","ok 51 saved",true)) return 13;
    if (!expect("51 fill 75 #ffffff on\n","ok 52 saved",true) ||
        !expect("52 move 75 4 5\n","ok 53 saved",true) || e.strokes[1].loop.nodes[0].anchor != Point(104,105)) return 14;
    if (!expect("53 order 75 1\n","ok 53 unchanged") || !expect("53 order 10 2\n","invalid 53") ||
        !expect("53 order 999 0\n","invalid 53") || !expect("53 order 75 0 extra\n","invalid 53")) return 29;
    if (!expect("53 order 75 0\n","ok 54 saved",true) || e.selected != 1 ||
        e.strokes[0].id != 75 || !unchanged(project.ptr,baseline)) return 30;
    e.undo();
    if (e.strokes[0].id != 10 || !expect("54 order 75 0\n","paused 54")) return 31;
    e.redo();
    if (e.strokes[0].id != 75 || e.dirty()) return 32;
    e.selectId(10);
    if (!expect("54 remove 75\n","ok 55 saved",true) || e.count != 1 || e.selected != 0) return 15;
    e.undo();
    if (e.count != 2 || !e.dirty() || !expect("55 remove 10\n","paused 55")) return 16;
    e.redo();
    if (e.dirty() || e.count != 1) return 17;
    e.selectId(10);
    // A well-formed page replacement must be distinguishable from a partial save.
    const liveBefore = e.capacity();
    const heldStroke = e.strokes[0];
    const heldRev = e.revision();
    // A second GUI has replaced the file. The editor must refuse a stale
    // save as well as a Live edit even when the new file is syntactically valid.
    auto otherPage = e.layers;
    otherPage.page = Page(2400,3200);
    Block incoming;
    scope(exit) incoming.free();
    if (!saveProject(project.ptr,e.scene(),&incoming,false,otherPage) ||
        saveProject(project.ptr,e.scene(),&baseline,true,e.layers) || !unchanged(project.ptr,incoming) ||
        session.checkFile(project.ptr,baseline,e,false) || session.disk != Disk.pageMismatch ||
        !expect("status","ok 55 page-mismatch objects 1 selected 10 updates 13 canvas 1600 1000 incoming 2400 3200") ||
        !expect("55 remove 10","conflict 55") || !unchanged(project.ptr,incoming) ||
        e.capacity() != liveBefore || e.revision() != heldRev || e.strokes[0] != heldStroke ||
        e.selected != 0 || e.dirty() || !e.canUndo()) return 366;
    if (!writeFile(project.ptr,baseline.bytes) || session.checkFile(project.ptr,baseline,e,false) ||
        session.disk != Disk.current || !expect("status","ok 55 ready") ||
        !unchanged(project.ptr,baseline)) return 367;
    e.undo();
    if (e.count != 2 || !e.dirty()) return 368;
    e.redo();
    if (e.count != 1 || e.dirty() || e.strokes[0] != heldStroke || e.capacity() != liveBefore) return 369;
    e.selectId(10);
    if (!writeFile(project.ptr,"GenesisArtStudio 1 canvas 1600") ||
        session.checkFile(project.ptr,baseline,e,false) || session.disk != Disk.invalid ||
        !expect("55 remove 10\n","conflict 55") || e.count != 1) return 18;
    doc.items[0].style.width = 82;
    if (!saveProject(project.ptr,doc.content())) return 19;
    if (session.checkFile(project.ptr,baseline,e,true) || session.disk != Disk.waiting) return 20;
    if (!session.checkFile(project.ptr,baseline,e,false) || e.strokes[0].style.width != 82 ||
        e.dirty() || e.selected != 0 || !e.canUndo() || session.revision != 56) return 21;
    if (session.checkFile(project.ptr,baseline,e,false) || session.revision != 56) return 22;
    if (!session.lastEdit.available(e.layers.page) || session.lastEdit.width != 82) return 272;
    View v;
    v.resize(Sheet.width,Sheet.height,0,1);
    v.actualSize();
    if (!e.begin(v,e.strokes[0].a) || !expect("56 remove 10\n","paused 56")) return 23;
    e.cancel();
    e.stepWidth(2);
    if (!expect("56 width 10 50\n","paused 56") || !saveProject(project.ptr,null)) return 24;
    if (session.checkFile(project.ptr,baseline,e,false) || e.count != 1 || e.strokes[0].style.width != 84) return 25;
    if (saveProject(project.ptr,e.strokes[0..e.count],&baseline,true)) return 26;
    if (!loadProject(project.ptr,doc) || doc.count != 0) return 27;
    // Commit a locked manual revision. Both local editing paths
    // must keep its record intact until the person unlocks it.
    if (!e.toggleState(0,true) || !saveProject(project.ptr,e.strokes[0..e.count],&baseline)) return 33;
    e.markSaved();
    session.advance();
    session.disk = Disk.current;
    if (!expect("get 10\n","ok 57 GenesisArtStudio 2") ||
        !expect("57 pick 10 stroke 0 0 white\n","locked 57") ||
        !expect("propose-edit 57 0 0 1600 1000 100 1 10 1 move 10 1 2","locked 57") ||
        !expect("57 remove 10\n","locked 57") || !expect("57 move 10 5 5\n","locked 57") ||
        !expect("57 order 10 0\n","locked 57") || !expect("57 visible 10 off\n","locked 57") ||
        !expect("57 put curve 10 \"Bad\" width 4 taper even stroke #004f8f on fill #ffaa66 off cubic 0 0 40 40 80 80 120 120\n","locked 57") ||
        !unchanged(project.ptr,baseline)) return 34;
    foreach (cmd; ["57 match-appearance 10 1 75\n","57 gradient-axis 1 10 0 0 100 200\n","57 match-stops 10 1 75\n","57 reverse-gradients 1 10\n","57 copy-view 1 10 3 front side\n","57 align-guide 1 10 side 800\n","57 mirror-copy 1 10 vertical\n","57 preset 10 studio stroke 1\n","57 stops 10 2 0 #000000 100 100 #ffffff 100\n","57 gradient 10 solid\n","57 opacity 10 stroke 42\n","57 group 1 10 \"Bad\"\n","57 transform-set 1 10 1 1 0 2 3\n","57 node 10 0 split 0.5\n","57 transform 10 1 1 45\n","57 width 10 5\n","57 taper 10 end\n","57 stroke 10 #010203 on\n",
        "57 fill 10 #040506 off\n","57 rename 10 \"Bad\"\n","57 in 10 1 43 2\n",
        "57 out 10 0 42 17\n","57 anchor 10 1 1300 600\n"])
        if (!expect(cmd,"locked 57") || !unchanged(project.ptr,baseline)) return 39;
    if (!saveProject(project.ptr,null) || session.checkFile(project.ptr,baseline,e,false) ||
        session.disk != Disk.locked || e.count != 1 || !expect("status\n","ok 57 locked")) return 35;
    if (!writeFile(project.ptr,baseline.bytes) || session.checkFile(project.ptr,baseline,e,false) ||
        session.disk != Disk.current || !expect("status\n","ok 57 ready")) return 36;
    if (!e.toggleState(0,true) || !saveProject(project.ptr,e.strokes[0..e.count],&baseline)) return 37;
    e.markSaved();
    session.advance();
    if (!expect("58 visible 10 maybe\n","invalid 58") || !expect("58 visible 10 off\n","ok 59 saved",true) ||
        !e.strokes[0].hidden || !expect("59 visible 10 off\n","ok 59 unchanged") ||
        !expect("59 put curve 10 \"Arc\" width 4 taper even stroke #004f8f on fill #ffaa66 off cubic 0 0 40 40 80 80 120 120\n","ok 60 saved",true) ||
        !e.strokes[0].hidden || !expect("60 visible 10 on\n","ok 61 saved",true) ||
        e.strokes[0].hidden || !expect("get 10\n","ok 61 GenesisArtStudio 1")) return 38;
    session.preview.render = &fakeImage;
    if (!expect("preview-map fit 800 800 bottom transparent trim","ok 61 png 21 37 6001 0 map 1 0 0 1600 1000 0.5 0 300 14 319 ") ||
        !expect("preview-next 61 6000","ok 61 png 21 37 6001 6000") ||
        session.mapping.document(3,6) != Point(35,51) ||
        !expect("inspect-pixel 61 1 21 0 0","invalid 61") ||
        !expect("inspect-pixel 61 1 3 6 0","paused 61",false,true) ||
        !expect("inspect-pixel 61 1 3 6 0 extra","invalid 61") ||
        !expect("inspect-pixel 61 1 3 6 0","render-failed 61") ||
        !expect("preview-map fit 800 800 center white","ok 61 png 800 800 6001 0 map 2 ") ||
        !expect("inspect-pixel 61 1 3 6 0","render-failed 61") ||
        !expect("inspect-pixel 61 2 3 6 0","ok 61 pixel 2 7 -287 0 padding 0 0") ||
        e.dirty() || !unchanged(project.ptr,baseline)) return 311;
    if (!expect("preview-isolate 61 path 10 37 13 91 61 100 transparent","ok 61 png 91 61 3 0 map 3 ") ||
        !expect("inspect-pixel 61 2 3 6 0","ok 61 pixel 2 7 -287 0 padding 0 0") ||
        !expect("preview-isolate 61 group 10 37 13 91 61 100 transparent","no-component 61") ||
        !expect("preview-isolate 60 path 10 37 13 91 61 100 transparent","stale 61") ||
        !expect("preview-isolate 61 layer 1 37 13 91 61 100 transparent","paused 61",false,true) ||
        !expect("check-seam 61 10 10 0 0 horizontal 100","invalid 61") ||
        !expect("check-seam 61 10 11 0 0 diagonal 100","invalid 61") ||
        !expect("check-seam 61 10 11 0 0 horizontal 100 extra","invalid 61") ||
        !expect("check-seam 60 10 11 0 0 horizontal 100","stale 61") ||
        !expect("check-seam 61 10 11 0 0 horizontal 100","paused 61",false,true) ||
        e.dirty() || !unchanged(project.ptr,baseline)) return 312;
    enum proposal = "propose-edit 61 0 0 1600 1000 100 1 10 ";
    if (!expect(proposal ~ "1 move 10 1 0","paused 61",false,true) ||
        !expect(proposal ~ "1 remove 10","invalid 61") ||
        !expect(proposal ~ "2 move 10 1 0","invalid 61") ||
        !expect(proposal ~ "1 move 10 1 0 | move 10 2 0","invalid 61") ||
        !expect(proposal ~ "1 move 10 1 0","render-failed 61") ||
        !expect("propose-edit 60 0 0 1 1 100 1 10 1 move 10 1 0","stale 61") ||
        !expect("review-edit 61","stale-proposal 61") ||
        !expect("resolve-edit 61 1 accept","stale-proposal 61") ||
        session.proposalId || e.dirty() || !unchanged(project.ptr,baseline)) return 371;
    if (!expect("preview fit 800 800 bottom transparent trim grayscale\n","ok 61 png 21 37 6001 0 Z2dn") ||
        !expect("preview-next 61 6000\n","ok 61 png 21 37 6001 6000 Zw==") ||
        !expect("preview 0 0 1600 1000 50 white grayscale\n","ok 61 png 800 500 6001 0 Z2dn") ||
        !expect("preview-next 61 6000\n","ok 61 png 800 500 6001 6000 Zw==") ||
        session.revision != 61 || e.dirty() || !unchanged(project.ptr,baseline)) return 287;
    foreach (bad; ["preview fit 800 800 center white trim grayscale\n",
                   "preview 0 0 1600 1000 50 white grayscale trim\n",
                   "preview fit 800 800 bottom transparent grayscale trim\n",
                   "preview fit 800 800 bottom transparent trim grayscale grayscale\n",
                   "preview 0 0 1600 1000 50 transparent grayscale extra\n"])
        if (!expect(bad,"invalid 61")) return 288;
    if (!expect("preview fit 800 800 center white\n","ok 61 png 800 800 6001 0 YWFh") ||
        !expect("preview-next 61 6000\n","ok 61 png 800 800 6001 6000 YQ==") ||
        !expect("preview fit 800 800 bottom transparent\n","paused 61",false,true) ||
        !expect("preview fit 800 800 bottom transparent\n","ok 61 png 800 800 6001 0 YWFh") ||
        !expect("preview-next 61 6000\n","ok 61 png 800 800 6001 6000 YQ==") ||
        session.revision != 61 || e.dirty() || !unchanged(project.ptr,baseline)) return 217;
    if (!expect("preview fit 800 800 bottom transparent trim\n","ok 61 png 21 37 6001 0 YWFh") ||
        !expect("preview-next 61 6000\n","ok 61 png 21 37 6001 6000 YQ==") ||
        session.revision != 61 || e.dirty() || !unchanged(project.ptr,baseline)) return 219;
    foreach (bad; ["preview fit 800 800 center white trim\n","preview fit 800 800 center transparent trim trim\n",
                   "preview 0 0 1600 1000 50 white trim\n","preview 0 0 1600 1000 50 transparent trim extra\n",
                   "preview fit 0 800 bottom transparent\n","preview fit 800 8193 center white\n",
                   "preview fit 800 800 unknown white\n","preview fit 800 800 bottom\n",
                   "preview fit 800 800 center other\n","preview fit 800 800 bottom transparent extra\n"])
        if (!expect(bad,"invalid 61")) return 218;
    if (!expect("preview 37 13 91 61 100 transparent\n","ok 61 png 91 61 3 0 YWFh") ||
        session.revision != 61 || e.dirty() || !unchanged(project.ptr,baseline)) return 220;
    if (!expect("preview 37 13 91 61 width 137 transparent\n","ok 61 png 137 92 3 0 YWFh") ||
        !expect("preview 37 13 91 61 height 101 transparent\n","ok 61 png 151 101 3 0 YWFh") ||
        session.revision != 61 || e.dirty() || !unchanged(project.ptr,baseline)) return 222;
    foreach (bad; ["preview 37 13 91 61 width 0 white\n","preview 37 13 91 61 height 8192 transparent trim\n",
                   "preview 37 13 91 61 width 8193 white\n","preview 37 13 91 61 width 137 height 101 white\n",
                   "preview 37 13 91 61 height white\n","preview 37 13 91 61 size 137 white\n"])
        if (!expect(bad,"invalid 61")) return 223;
    // A standard crop after a fit must forget its offset and page clip.
    if (!expect("preview 0 0 1600 1000 50 white\n","ok 61 png 800 500 6001 0 YWFh") ||
        !expect("preview-next 61 10\n","invalid 61") ||
        !expect("preview-next 61 6000\n","ok 61 png 800 500 6001 6000 YQ==") ||
        !expect("preview-next 61 6000\n","invalid 61") || session.revision != 61) return 40;
    if (!expect("preview 0 0 1600 1000 200 white\n","ok 61 png 3200 2000 3 0 YWFh") ||
        session.revision != 61 || e.dirty() || !unchanged(project.ptr,baseline)) return 221;
    foreach (bad; ["preview 0 0 1601 1 400 white\n","preview 0 0 1 1001 400 transparent trim\n",
        "preview 1000 0 900 400 100 white\n",
        "preview 0 0 0 1 50 white\n","preview -1 0 40 40 50 white\n",
        "preview 0 0 40 40 51 white\n","preview 0 0 400 500 100 path.png\n",
        "preview 0 0 40 40 100 white extra\n","preview-next 61 0\n"])
        if (!expect(bad,"invalid 61")) return 41;
    if (!expect("preview 0 0 1600 1000 50 white\n","paused 61",false,true) ||
        !expect("preview 0 0 1600 1000 50 white\n","ok 61 png") ||
        !expect("61 width 10 5\n","ok 62 saved",true) ||
        !expect("inspect-pixel 62 2 3 6 0","stale-preview 62") ||
        !expect("preview-next 61 6000\n","stale 62") ||
        !expect("preview-next 62 6000\n","invalid 62")) return 42;
    foreach (cmd; ["62 transform 10 0 1 90\n","62 transform 10 65 1 90\n",
        "62 transform 10 1 1 4000\n","62 transform 10 1 -1 0 0 0\n",
        "62 transform 10 1 1 0 100\n","62 transform 10 1 1 0 100 100 extra\n"])
        if (!expect(cmd,"invalid 62")) return 43;
    if (!expect("62 transform 10 1 1 0\n","ok 62 unchanged") ||
        !expect("62 transform 10 -1 1 0\n","ok 63 saved",true) ||
        e.strokes[0].a != Point(120,0) || e.strokes[0].b != Point(0,120) ||
        !expect("63 transform 10 1 1 90 60 60\n","ok 64 saved",true) ||
        e.strokes[0].a != Point(120,120) || e.strokes[0].b != Point(0,0)) return 44;
    e.undo();
    if (e.strokes[0].a != Point(120,0) || !e.dirty()) return 45;
    e.redo();
    if (!expect("64 node 10 0 corner\n","invalid 64") ||
        !expect("64 put shape 75 \"Loop\" width 4 taper even stroke #004f8f off fill #ffaa66 on nodes 2 node 100 100 110 90 140 140 node 300 300 200 200 210 210\n","ok 65 saved",true)) return 46;
    foreach (cmd; ["65 node 75 0 split 0\n","65 node 75 1 split 1\n","65 node 75 1 split\n",
            "65 node 75 0 split 0.5 extra\n","65 node 75 2 split 0.5\n","65 node 75 0 remove\n",
            "65 node 75 1 smooth 0.4\n","65 node 75 0 other\n","65 anchor 75 0 25 25 mirror\n",
            "65 in 75 1 25 25 bad\n","65 in 75 0 -100000000 100 mirror\n",
            "65 out 75 0 -100000001 100\n","65 out 10 0 40 40 link\n","65 in 75 0 100 100 link\n"])
        if (!expect(cmd,"invalid 65") || !unchanged(project.ptr,baseline)) return 47;
    const initial = e.strokes[1];
    if (!expect("65 node 75 1 split 0.5\n","ok 66 saved",true) || e.strokes[1].loop.count != 3 ||
        e.strokes[1].loop.nodes[2].anchor != initial.loop.at(1,0.5) ||
        !expect("66 node 75 2 remove\n","ok 67 saved",true) || e.strokes[1].loop.count != 2 ||
        !expect("67 node 75 0 split 0.25\n","ok 68 saved",true) ||
        !expect("68 node 75 1 corner\n","ok 69 saved",true) ||
        !expect("69 node 75 0 smooth\n","ok 70 saved",true) ||
        !expect("70 node 75 2 straighten\n","ok 71 saved",true)) return 48;
    if (!expect("71 in 75 0 125 75 mirror\n","ok 72 saved",true) ||
        e.strokes[1].loop.nodes[0].outgoing != Point(75,125) ||
        !expect("72 out 75 0 80 80 link\n","ok 73 saved",true) ||
        length(minus(e.strokes[1].loop.nodes[0].incoming,Point(125,125))) > 1e-8) return 49;
    e.undo();
    if (!e.dirty() || e.strokes[1].loop.nodes[0].outgoing != Point(75,125)) return 50;
    e.redo();
    e.selectId(75);
    const line0 = e.strokes[0], shape0 = e.strokes[1];
    foreach (cmd; ["73 transform-set 0 1 1 0 0 0\n","73 transform-set 2 10 10 1 1 0 0 0\n",
            "73 transform-set 2 10 123 1 1 0 0 0\n","73 transform-set 1 10 1 1 0 0 0 15\n",
            "73 transform-set 2 10 75 1 1 0 1350 0\n","73 transform-set 1 10 0 1 0 0 0\n",
            "73 transform-set 1 75 1 1 3601 0 0\n","73 transform-set 2 10 75 1 1 0 0 0 15 15 extra\n"])
        if (!expect(cmd,"invalid 73") || !unchanged(project.ptr,baseline) ||
            e.strokes[0] != line0 || e.strokes[1] != shape0) return 51;
    if (!expect("73 transform-set 2 75 10 1 1 0 0 0\n","ok 73 unchanged") ||
        !expect("73 transform-set 2 75 10 -1 -1 0 3 2 300 300\n","ok 74 saved",true) ||
        e.selected != 1 || e.strokes[0].a != Point(483,482) ||
        e.strokes[1].loop.nodes[0].anchor != Point(503,502) || !unchanged(project.ptr,baseline)) return 52;
    const line1 = e.strokes[0], shape1 = e.strokes[1];
    e.undo();
    if (e.strokes[0] != line0 || e.strokes[1] != shape0 || !e.dirty() ||
        !expect("74 transform-set 2 10 75 1 1 0 3 3\n","paused 74")) return 53;
    e.redo();
    if (e.strokes[0] != line1 || e.strokes[1] != shape1 || e.dirty()) return 54;
    doc.count = 3;
    doc.items[0] = shape0;
    doc.items[1] = line0;
    doc.items[2] = line1;
    doc.items[2].id = 160;
    if (!saveProject(project.ptr,doc.content()) || !session.checkFile(project.ptr,baseline,e,false) ||
        e.count != 3 || e.selected != 0 || e.dirty()) return 55;
    e.undo();
    if (e.count != 2 || e.selected != 1 || e.strokes[0] != line1 || e.strokes[1] != shape1) return 56;
    e.undo();
    if (e.strokes[0] != line0 || e.strokes[1] != shape0) return 57;
    e.redo();
    e.redo();
    if (e.count != 3 || e.dirty() || e.selected != 0 || !unchanged(project.ptr,baseline)) return 58;
    if (!expect("selection\n","ok 75 selection 75 1 75") ||
        !e.toggleMember(2) || !expect("selection\n","ok 75 selection 160 2 75 160") ||
        !e.selectAll() || !expect("selection\n","ok 75 selection 160 3 75 10 160") ||
        !expect("selection\n","paused 75",false,true) ||
        !expect("75 transform-set 3 75 10 160 1 1 0 2 1\n","ok 76 saved",true) ||
        !expect("selection\n","ok 76 selection 160 3 75 10 160")) return 59;
    e.selected = -1;
    if (!expect("selection\n","ok 76 selection 0 0") || e.dirty()) return 60;
    foreach (cmd; ["76 group 2 10 10 \"Eyes\"\n","76 group 0 \"Bad\"\n","76 group 1 10 \" tail\"\n",
                   "76 group 1 10 - extra\n","76 group 2 10 74 \"Eyes\"\n","76 group 1 75\n"])
        if (!expect(cmd,"invalid 76") || !unchanged(project.ptr,baseline)) return 61;
    if (!expect("76 group 2 75 10 \"Pupil light\"\n","ok 77 saved",true) ||
        !expect("get 10\n","ok 77 GenesisArtStudio 3") ||
        !expect("get 160\n","ok 77 GenesisArtStudio 1") ||
        !expect("77 group 2 10 75 \"Pupil light\"\n","ok 77 unchanged") ||
        e.strokes[0].group != e.strokes[1].group || e.strokes[0].group[0] != 'P' ||
        e.strokes[2].group[0]) return 62;
    if (!expect("77 put curve 10 \"Line\" width 4 taper even stroke #004f8f on fill #ffaa66 off cubic 0 0 40 40 80 80 120 120\n","ok 78 saved",true) ||
        e.strokes[1].group != e.strokes[0].group ||
        !expect("78 group 2 10 75 -\n","ok 79 saved",true) || e.strokes[1].group[0]) return 63;
    foreach (cmd; ["79 opacity 10 fill 32\n","79 opacity 10 stroke -1\n","79 opacity 10 stroke 101\n",
                   "79 opacity 10 stroke 0.1\n","79 opacity 75 fill\n","79 opacity 75 rgb 50\n"])
        if (!expect(cmd,"invalid 79") || !unchanged(project.ptr,baseline)) return 64;
    if (!expect("79 opacity 10 stroke 42\n","ok 80 saved",true) ||
        !expect("80 opacity 75 fill 50\n","ok 81 saved",true) ||
        !expect("get 10\n","ok 81 GenesisArtStudio 4") ||
        !expect("81 opacity 75 fill 50\n","ok 81 unchanged") ||
        e.strokes[1].style.paint.strokeOpacity != 42 || e.strokes[0].style.paint.fillOpacity != 50 ||
        !unchanged(project.ptr,baseline)) return 65;
    e.undo();
    if (e.strokes[0].style.paint.fillOpacity != 100 || e.strokes[1].style.paint.strokeOpacity != 42) return 66;
    e.redo();
    if (!expect("81 group 1 75 \"線線線線線線線線線線線線線線線線線線線線線線線線線線線線線線線線\"\n","ok 82 saved",true) ||
        e.strokes[0].groupName().length != 32 || !unchanged(project.ptr,baseline)) return 67;
    foreach (cmd; ["82 gradient 10 linear #333388 0 0 50 50\n","82 gradient 75 radial #fff 0 0 1 1\n",
                   "82 gradient 75 solid #fff000\n","82 gradient 75 radial #000000 20 20 20 20\n",
                   "82 gradient 75 linear #000000 20 20 40 30 #badbad extra\n"])
        if (!expect(cmd,"invalid 82") || !unchanged(project.ptr,baseline)) return 68;
    if (!expect("82 gradient 75 linear #445566 30 40 290 310 #112233\n","ok 83 saved",true) ||
        !expect("get 75\n","ok 83 GenesisArtStudio 5") ||
        !expect("83 gradient 75 linear #445566 30 40 290 310\n","ok 83 unchanged") ||
        e.strokes[0].style.paint.fill != 0x112233 || e.strokes[0].style.paint.fillOpacity != 50 ||
        !expect("83 move 75 5 10\n","ok 84 saved",true) ||
        e.strokes[0].gradient != Gradient(FillKind.linear,0x445566,Point(35,50),Point(295,320)) ||
        !expect("84 gradient 75 radial #ffffff 120 125 200 200\n","ok 85 saved",true) ||
        e.strokes[0].gradient.kind != FillKind.radial ||
        !expect("85 gradient 75 solid\n","ok 86 saved",true) ||
        e.strokes[0].gradient.active() || !expect("get 75\n","ok 86 GenesisArtStudio 4") ||
        !unchanged(project.ptr,baseline)) return 69;
    enum ramp = "3 0 #ff0000 90 45 #00ff00 60 100 #0000ff 0";
    if (!expect("86 stops 75 " ~ ramp ~ "\n","invalid 86") ||
        !expect("86 gradient 75 radial #0000ff 60 60 160 60 #ff0000 stops " ~ ramp ~ "\n","ok 87 saved",true) ||
        !expect("get 75\n","ok 87 GenesisArtStudio 6") || !expect("87 stops 75 " ~ ramp ~ "\n","ok 87 unchanged") ||
        !unchanged(project.ptr,baseline)) return 70;
    foreach (cmd; ["87 stops 75 1 0 #000000 0\n","87 stops 75 2 0 #000000 0 99 #ffffff 50\n",
        "87 stops 75 3 0 #000000 100 0 #123456 90 100 #ffffff 0\n","87 stops 75 9\n",
        "87 stops 75 2 0 #ffffff 100 100 #eeeaff 101\n","87 stops 75 2 0 #ffffff 0 100 #000000 100 extra\n"])
        if (!expect(cmd,"invalid 87") || !unchanged(project.ptr,baseline)) return 71;
    if (!expect("87 gradient 75 linear #0000ff 40 40 100 100\n","ok 88 saved",true) ||
        e.strokes[0].gradient.middle[0] != ColorStop(45,0x00ff00,60) ||
        !expect("88 stops 75 2 0 #555555 100 100 #ffffff 100\n","ok 89 saved",true) ||
        !expect("get 75\n","ok 89 GenesisArtStudio 5")) return 72;
    e.undo();
    if (e.strokes[0].gradient.startOpacity != 90 || e.strokes[0].gradient.endOpacity ||
        e.strokes[0].gradient.count() != 3 || e.strokes[0].style.paint.fill != 0xff0000) return 73;
    if (!expect("palette studio\n","paused 89")) return 74;
    e.redo();
    if (!expect("palette lagoon\n","ok 89 colors #100E29") ||
        !expect("palette personal\n","ok 89 colors #1B1B25")) return 75;
    foreach (cmd; ["palette unknown\n","palette studio extra\n","89 preset 75 studio fill 0\n",
        "89 preset 75 personal fill 17\n","89 preset 75 ember gradient 7\n",
        "89 preset 75 lagoon gradient 1 extra\n","89 preset 75 studio store 1\n"])
        if (!expect(cmd,"invalid 89") || !unchanged(project.ptr,baseline)) return 76;
    e.personal.colors[0] = 0x123456;
    session.advance();
    if (!expect("89 preset 75 personal fill 1\n","stale 90") ||
        !expect("palette personal\n","ok 90 colors #123456") ||
        !expect("90 preset 75 personal fill 1\n","ok 91 saved",true) ||
        e.strokes[0].style.paint.fill != 0x123456) return 77;
    const before = e.strokes[0];
    if (!expect("91 preset 75 lagoon gradient 4\n","ok 92 saved",true) ||
        !expect("92 preset 75 lagoon gradient 4\n","ok 92 unchanged") ||
        e.strokes[0].gradient.start != before.gradient.start ||
        e.strokes[0].gradient.end != before.gradient.end || e.strokes[0].gradient.count() != 6 ||
        !loadProject(project.ptr,doc) || doc.items[0] != e.strokes[0]) return 78;
    e.undo();
    if (e.strokes[0] != before || !expect("92 preset 75 studio fill 1\n","paused 92")) return 79;
    if (!expect("sample 0 0 white\n","paused 92")) return 80;
    e.redo();
    if (!expect("sample 0 0 white\n","render-failed 92") ||
        !expect("92 pick 75 fill 0 0 white\n","render-failed 92")) return 81;
    session.renderPixels = &fakePixels;
    foreach (cmd; ["sample 1600 0 white\n","sample 0 1000 white\n","sample -1 0 white\n",
        "sample 0 0 screen\n","sample 0 0 transparent extra\n","92 pick 75 stop 0 0 0 white\n",
        "92 pick 75 other 0 0 white\n","92 pick 75 stroke 1 1 white extra\n"])
        if (!expect(cmd,"invalid 92") || renders) return 82;
    if (!expect("91 pick 75 fill 0 0 white\n","stale 92") ||
        !expect("sample 0 0 white\n","paused 92",false,true) || renders) return 83;
    if (!expect("sample 0 0 transparent\n","ok 92 pixel #123456 128") ||
        !expect("sample 1599 999 transparent\n","ok 92 pixel none 0") ||
        !expect("92 pick 75 fill 1 1 transparent\n","empty 92") || renders != 1) return 84;
    if (!expect("sample 0 0 white\n","ok 92 pixel #123456 255") || renders != 2) return 85;
    const painted = e.strokes[0];
    if (!expect("92 pick 75 stop 2 0 0 white\n","ok 93 saved",true) || renders != 2 ||
        session.samples.ready() || e.strokes[0].gradient.middle[0].rgb != 0x123456 ||
        !loadProject(project.ptr,doc) || doc.items[0] != e.strokes[0]) return 86;
    if (!expect("93 pick 75 stop 2 0 0 white\n","ok 93 unchanged") || renders != 3) return 87;
    e.undo();
    if (e.strokes[0] != painted) return 88;
    e.redo();
    if (!expect("92 mirror-copy 1 10 vertical\n","stale 93") ||
        !expect("93 mirror-copy 1 10 vertical\n","paused 93",false,true)) return 89;
    foreach (cmd; ["93 mirror-copy 0 vertical\n","93 mirror-copy 2 10 10 vertical\n",
        "93 mirror-copy 1 75 vertical 0\n","93 mirror-copy 1 10 horizontal 1001\n",
        "93 mirror-copy 1 10 vertical 500 extra\n","93 mirror-copy 1 10 vertical 500.5\n",
        "93 mirror-copy 1 10 diagonal\n","93 mirror-copy 1 1234 vertical\n"])
        if (!expect(cmd,"invalid 93") || e.count != 3 || !unchanged(project.ptr,baseline)) return 90;
    const original = e.strokes[0];
    if (!expect("93 mirror-copy 2 10 75 vertical\n","ok 94 copies 2 75 ",true) ||
        !loadProject(project.ptr,doc) || e.count != 5 || doc.count != 5 || e.dirty() ||
        e.strokes[0] != original || e.strokes[2].gradient.start.x != 1600-original.gradient.start.x ||
        e.strokes[3].a != Point(1600,0) || e.strokes[4].id != 160 || e.strokes[2].id == e.strokes[3].id ||
        !doc.items[2].equivalent(e.strokes[2]) || !doc.items[3].equivalent(e.strokes[3])) return 91;
    e.undo();
    if (e.count != 3 || !e.dirty() || !expect("94 mirror-copy 1 10 vertical\n","paused 94")) return 92;
    e.redo();
    if (!e.selectAll() || e.selectionCount() != 5) return 94;
    if (e.dirty() || e.count != 5 || !expect("94 mirror-copy 1 10 horizontal 260\n","ok 95 copies 1 10 ",true) ||
        e.count != 6 || e.strokes[2].a != Point(0,520) || e.selectionCount() != 5 || e.selectedAt(2)) return 93;
    e.undo();
    if (e.count != 5 || e.selectionCount() != 5 || e.selected != 4) return 95;
    e.redo();
    if (e.count != 6 || e.selectionCount() != 5 || e.selectedAt(2) || e.dirty()) return 96;
    enum pencil = "pencil 9 both #ABCDEF 70 fine 4 20 20 180 20 180 200 240 200\n";
    if (!expect("94 " ~ pencil,"stale 95") || !expect("95 " ~ pencil,"paused 95",false,true)) return 97;
    static foreach (bad; ["0 even #010203 100 fine 2 0 0 1 1","97 even #010203 100 fine 2 0 0 1 1",
                   "8 none #010203 100 fine 2 0 0 1 1","8 even #010203 101 fine 2 0 0 1 1",
                   "8 even #010203 100 fast 2 0 0 1 1","8 even #010203 100 fine 2 0 0 0 0",
                   "8 even #010203 100 fine 2 2 2 1601 1","8 even #010203 100 fine 2 2 2 10",
                   "8 even #010203 100 fine 2 2 2 4 4 5","8 even #010203 100 fine 129 1 2"])
        if (!expect("95 pencil " ~ bad ~ "\n","invalid 95") || e.count != 6 ||
            !unchanged(project.ptr,baseline)) return 98;
    if (!expect("95 " ~ pencil,"ok 96 pencil 3 ",true) || e.count != 9 || e.dirty() ||
        e.selectionCount() != 5 || e.strokes[6].style.paint.stroke != 0xabcdef ||
        e.strokes[7].style.paint.strokeOpacity != 70 || e.strokes[8].style.profile != Profile.end ||
        !loadProject(project.ptr,doc) || doc.count != 9 || !doc.items[8].equivalent(e.strokes[8])) return 99;
    e.undo();
    if (e.count != 6 || e.selectionCount() != 5 || !e.dirty()) return 100;
    e.redo();
    if (e.count != 9 || e.dirty() || !expect("96 pencil 5 even #010203 100 smooth 2 0 0 80 80\n",
                                            "ok 97 pencil 1 ",true)) return 101;
    const coat = e.strokes[6].coat;
    if (!coat || e.strokes[8].coat != coat || e.strokes[9].coat) return 102;
    if (!expect("96 coat 1 10 separate\n","stale 97")) return 103;
    foreach (cmd; ["97 coat 1 10 shared\n","97 coat 1 75 separate\n",
                   "97 coat 1 10 bad\n","97 coat 2 10 10 shared\n","97 coat 1 10 separate extra\n"])
        if (!expect(cmd,"invalid 97") || !unchanged(project.ptr,baseline)) return 103;
    char[128] msg;
    auto w = Writer(msg[]);
    w.add("97 coat 3");
    foreach_reverse (i; 6 .. 9) { w.put(' '); w.number(e.strokes[i].id); }
    w.add(" separate\n");
    if (!expect(msg[0..w.used],"paused 97",false,true) ||
        !expect(msg[0..w.used],"ok 98 saved",true) || e.dirty() || e.selectionCount() != 5 ||
        !loadProject(project.ptr,doc) || doc.items[6].coat || doc.items[7].coat || doc.items[8].coat)
        return 104;
    e.undo();
    if (e.strokes[6].coat != coat || e.strokes[8].coat != coat || !e.dirty()) return 105;
    e.redo();
    msg[1] = '8';
    if (!expect(msg[0..w.used],"ok 98 unchanged") || e.dirty()) return 106;
    enum jitter = "pencil 7 even #1675AE 50 fine 9 10 100 14 103 18 97 22 103 26 97 30 103 34 97 38 103 42 100";
    static foreach (bad; [" steady"," steady medium"," low"," steady low high"," steady off extra"])
        if (!expect("98 " ~ jitter ~ bad ~ "\n","invalid 98") || !unchanged(project.ptr,baseline)) return 107;
    if (!expect("97 " ~ jitter ~ " steady high\n","stale 98") ||
        !expect("98 " ~ jitter ~ " steady low\n","paused 98",false,true)) return 108;
    const beforeJitter = e.count;
    if (!expect("98 " ~ jitter ~ " steady high\n","ok 99 pencil ",true) ||
        e.count <= beforeJitter || e.count >= beforeJitter+8 || e.dirty() || !loadProject(project.ptr,doc) ||
        doc.count != e.count || doc.items[beforeJitter].a != Point(10,100) ||
        doc.items[e.count-1].b != Point(42,100) || e.selectionCount() != 5) return 109;
    foreach (i; beforeJitter .. e.count) if (!doc.items[i].equivalent(e.strokes[i])) return 110;
    e.undo();
    if (!e.dirty() || e.count != beforeJitter) return 111;
    e.redo();
    if (e.dirty() || e.count != doc.count ||
        !expect("99 " ~ jitter ~ " steady low\n","ok 100 pencil ",true) ||
        !expect("100 " ~ jitter ~ " steady off\n","ok 101 pencil 8 ",true)) return 112;
    enum sampleLine = "put curve 777 \"Trim\" width 16 taper both stroke #123456 on fill #ffffff off " ~
                      "cubic 100 900 200 900 300 900 400 900\n";
    if (!expect("101 " ~ sampleLine,"ok 102 saved",true)) return 113;
    enum cut = "erase 20 1 777 2 250 800 250 950\n";
    if (!expect("101 " ~ cut,"stale 102") || !expect("102 " ~ cut,"paused 102",false,true)) return 114;
    static foreach (bad; ["0 1 777 1 250 900","97 1 777 1 250 900","10 2 777 777 1 250 900",
                     "10 1 75 1 250 900","10 1 777 0","10 1 777 129","10 1 777 1 -1 40",
                     "10 1 777 1 250 1001","10 1 777 2 250 900","10 1 777 1 250 900 extra"])
        if (!expect("102 erase " ~ bad ~ "\n","invalid 102") || !unchanged(project.ptr,baseline)) return 115;
    const beforeCut = e.count;
    if (!expect("102 erase 20 1 777 1 1500 990\n","ok 102 unchanged") ||
        !expect("102 " ~ cut,"ok 103 erased 2 777 ",true) || !loadProject(project.ptr,doc) ||
        e.count != beforeCut+1 || doc.count != e.count || e.dirty() ||
        !doc.items[beforeCut-1].clippedTaper() || !doc.items[beforeCut].clippedTaper() ||
        doc.items[beforeCut-1].b.x >= 240 || doc.items[beforeCut].a.x <= 260) return 116;
    e.undo();
    if (e.count != beforeCut || !e.dirty() || e.strokes[beforeCut-1].clippedTaper()) return 117;
    e.redo();
    if (e.dirty() || !expect("103 taper 777 even\n","ok 104 saved",true) ||
        e.strokes[beforeCut-1].clippedTaper()) return 118;
    if (!expect("104 erase 32 1 777 2 90 900 240 900\n","ok 105 erased 0 saved",true) ||
        e.find(777) >= 0 || e.count != beforeCut) return 119;
    enum brush = "pencil 40 even #EC7744 100 smooth 3 100 500 300 500 500 500";
    static foreach (bad; ["1 1","1 0 1","100 100 101","1 1 1 1","1 1 1 steady high"])
        if (!expect("105 " ~ brush ~ " pressure " ~ bad ~ "\n","invalid 105") ||
            !unchanged(project.ptr,baseline)) return 120;
    if (!expect("105 " ~ brush ~ " steady high pressure 10 100 30\n","ok 106 pencil 1 ",true) ||
        e.strokes[e.count-1].pressure.levels[4] != 100 || e.strokes[e.count-1].radius(0) != 2 ||
        e.strokes[e.count-1].radius(1) != 6 || !loadProject(project.ptr,doc) ||
        !doc.items[e.count-1].equivalent(e.strokes[e.count-1])) return 121;
    if (!expect("106 " ~ sampleLine,"ok 107 saved",true)) return 122;
    enum change = "pressure 777 5 10 25 50 100 50 25 10 5\n";
    if (!expect("106 " ~ change,"stale 107") || !expect("107 " ~ change,"paused 107",false,true) ||
        !expect("107 pressure 75 5 10 25 50 100 50 25 10 5\n","invalid 107") ||
        !expect("107 pressure 777 5 10 25 50 100 50 25 10\n","invalid 107") ||
        !expect("107 pressure 777 5 10 25 50 101 50 25 10 5\n","invalid 107") ||
        !expect("107 " ~ change,"ok 108 saved",true) || !expect("108 " ~ change,"ok 108 unchanged") ||
        !loadProject(project.ptr,doc) || doc.items[e.find(777)].pressure.levels[2] != 25) return 123;
    e.undo();
    if (!e.dirty() || !e.strokes[e.find(777)].pressure.flat()) return 124;
    e.redo();
    if (e.dirty() || e.strokes[e.find(777)].pressure.levels[0] != 5) return 125;
    const previousPen = e.pen;
    const previousSteady = e.stabilizer();
    const oldUpdates = session.updates;
    if (!expect("brushes\n","ok 108 brushes 5 even #242436 100 off ") ||
        !expect("brushes\n","paused 108",false,true) || session.updates != oldUpdates) return 126;
    // Simulate an artist replacing a brush slot in the active window.
    e.brushes.slots[2].width = 62;
    session.advance();
    enum stroke = "brush-stroke 3 smooth 2 100 650 500 650 pressure 50 50\n";
    if (!expect("108 " ~ stroke,"stale 109") || !expect("109 " ~ stroke,"paused 109",false,true)) return 127;
    static foreach (bad; ["brush-stroke 0 smooth 2 100 650 500 650","brush-stroke 7 fine 2 100 650 500 650",
        "brush-stroke 3 smooth 2 100 650 500 650 steady high","brush-stroke 1 fine 2 100 650 500 650 pressure 50",
        "apply-brush 777 0","apply-brush 777 7","apply-brush 777 3 extra","apply-brush 75 1"])
        if (!expect("109 " ~ bad ~ "\n","invalid 109") || !unchanged(project.ptr,baseline)) return 128;
    const priorSize = e.count;
    if (!expect("109 " ~ stroke,"ok 110 pencil 1 ",true) || !loadProject(project.ptr,doc) ||
        e.count != priorSize+1 || doc.count != e.count || e.dirty() ||
        doc.items[priorSize].pressure.levels[0] != 6 || doc.items[priorSize].pressure.levels[4] != 50 ||
        doc.items[priorSize].style.width != 62 || doc.items[priorSize].style.paint.stroke != 0x315ec4 ||
        e.pen != previousPen || e.stabilizer() != previousSteady) return 129;
    // In Edit mode the controls follow the selected object.
    e.use(Tool.edit);
    if (!e.selectId(777)) return 140;
    const oldCurve = e.strokes[e.find(777)];
    if (!expect("110 apply-brush 777 4\n","ok 111 saved",true)) return 130;
    if (!expect("111 apply-brush 777 4\n","ok 111 unchanged")) return 133;
    if (!loadProject(project.ptr,doc)) return 134;
    if (doc.items[e.find(777)].style.paint.strokeOpacity != 68) return 135;
    if (session.updates != oldUpdates+2) return 136;
    if (doc.items[e.find(777)].pressure != e.brushes.slots[3].pressure) return 137;
    if (e.selected != e.find(777) || e.pen != doc.items[e.selected].style) return 138;
    e.undo();
    if (!e.dirty() || e.strokes[e.find(777)] != oldCurve) return 131;
    e.redo();
    if (e.dirty() || !e.strokes[e.find(777)].equivalent(doc.items[e.find(777)])) return 132;
    // In Pencil mode drawing and restyling must leave the working brush alone.
    if (!e.chooseBrush(2)) return 141;
    const activeStyle = e.pen;
    const activePressure = e.profilePoints();
    const activeSteady = e.stabilizer();
    if (!expect("111 apply-brush 777 5\n","ok 112 saved",true) ||
        !expect("112 brush-stroke 4 fine 2 100 200 300 200\n","ok 113 pencil 1 ",true) ||
        e.selected != -1 || e.tool != Tool.pencil || e.pen != activeStyle ||
        e.profilePoints() != activePressure || e.stabilizer() != activeSteady) return 142;
    const artistAxis = MirrorAxis(false,700);
    if (!e.setSymmetry(true,artistAxis)) return 143;
    enum pair = "brush-stroke 3 fine 2 120 200 450 250 pressure 25 80 symmetry horizontal 400\n";
    const originalCount = e.count;
    const priorUpdates = session.updates;
    if (!expect("112 " ~ pair,"stale 113") || !expect("113 " ~ pair,"paused 113",false,true)) return 144;
    static foreach (bad; ["symmetry","symmetry sideways","symmetry vertical 1601",
                           "symmetry horizontal 1001","symmetry horizontal 20",
                           "symmetry vertical 800 extra","symmetry vertical pressure 40 60"])
        if (!expect("113 brush-stroke 2 smooth 2 20 100 200 250 " ~ bad ~ "\n","invalid 113") ||
            !unchanged(project.ptr,baseline) || e.count != originalCount) return 145;
    if (!expect("113 " ~ pair,"ok 114 pencil 2 ",true) || session.updates != priorUpdates+1 ||
        e.count != originalCount+2 || e.dirty() || !loadProject(project.ptr,doc) || doc.count != e.count ||
        doc.items[originalCount+1].a != Point(120,600) || doc.items[originalCount+1].b != Point(450,550) ||
        doc.items[originalCount].pressure != doc.items[originalCount+1].pressure ||
        !e.symmetryOn() || e.symmetryAxis() != artistAxis || e.pen != activeStyle) return 146;
    e.undo();
    if (e.count != originalCount || !e.dirty()) return 147;
    e.redo();
    if (e.count != doc.count || e.dirty()) return 148;
    // No implicit symmetry on requests from an older client.
    if (!expect("114 pencil 9 both #113355 90 smooth 2 100 180 400 180\n","ok 115 pencil 1 ",true) ||
        !expect("115 pencil 9 both #113355 90 smooth 2 100 180 400 180 steady low symmetry vertical\n",
                "ok 116 pencil 2 ",true) || e.strokes[e.count-1].a != Point(1500,180) ||
        e.count != originalCount+5 || !e.symmetryOn() || e.symmetryAxis() != artistAxis) return 149;
    const radialStart = e.count;
    const radialUpdates = session.updates;
    enum spoke = "brush-stroke 3 fine 2 510 350 510 150 pressure 25 90 symmetry radial ";
    if (!expect("115 " ~ spoke ~ "4 510 350\n","stale 116") ||
        !expect("116 " ~ spoke ~ "4 510 350\n","paused 116",false,true)) return 150;
    static foreach (bad; ["","0","1","17","4 510","6 1601 300","6 400 1001","4 510 350 extra","8 100 50"])
        if (!expect("116 " ~ spoke ~ bad ~ "\n","invalid 116") || e.count != radialStart ||
            !unchanged(project.ptr,baseline) || session.updates != radialUpdates) return 151;
    if (!expect("116 " ~ spoke ~ "4 510 350\n","ok 117 pencil 4 ",true) ||
        e.count != radialStart+4 || e.dirty() || !loadProject(project.ptr,doc) || doc.count != e.count ||
        session.updates != radialUpdates+1 || e.symmetryAxis() != artistAxis ||
        e.symmetryGuide().sectors || e.pen != activeStyle || e.stabilizer() != activeSteady) return 152;
    static immutable Point[4] endpoints = [Point(510,150),Point(710,350),Point(510,550),Point(310,350)];
    foreach (i; 0 .. 4)
    {
        const s = &doc.items[radialStart+i];
        if (s.a != Point(510,350) || s.b != endpoints[i] ||
            s.pressure != doc.items[radialStart].pressure || !s.equivalent(e.strokes[radialStart+i])) return 153;
    }
    e.undo();
    if (e.count != radialStart || !e.dirty()) return 154;
    e.redo();
    if (e.count != radialStart+4 || e.dirty()) return 155;
    if (!expect("117 pencil 20 even #0C3242 65 smooth 2 800 500 800 250 steady low symmetry radial 7\n",
                "ok 118 pencil 7 ",true) || !loadProject(project.ptr,doc) || doc.count != radialStart+11 ||
        !doc.items[radialStart+10].equivalent(e.strokes[radialStart+10])) return 156;

    const beforeFold = e.count;
    const beforeUpdates = session.updates;
    enum fold = "brush-stroke 3 fine 2 510 350 540 150 pressure 25 90 symmetry kaleidoscope ";
    if (!expect("117 " ~ fold ~ "8 510 350\n","stale 118") ||
        !expect("118 " ~ fold ~ "8 510 350\n","paused 118",false,true)) return 157;
    static foreach (bad; ["","0","2","3","7","15","18","8 510","6 1601 300","8 100 50","4 510 350 extra"])
        if (!expect("118 " ~ fold ~ bad ~ "\n","invalid 118") || e.count != beforeFold ||
            !unchanged(project.ptr,baseline) || session.updates != beforeUpdates) return 158;
    if (!expect("118 " ~ fold ~ "8 510 350\n","ok 119 pencil 8 ",true) ||
        e.count != beforeFold+8 || e.dirty() || !loadProject(project.ptr,doc) || doc.count != e.count ||
        session.updates != beforeUpdates+1 || e.symmetryAxis() != artistAxis || !e.symmetryOn() ||
        e.symmetryGuide().kaleidoscope || e.pen != activeStyle || e.stabilizer() != activeSteady) return 159;
    if (doc.items[beforeFold+1].b != Point(710,320) || doc.items[beforeFold+7].b != Point(480,150)) return 160;
    foreach (i; beforeFold .. beforeFold+8)
        if (!doc.items[i].equivalent(e.strokes[i]) || doc.items[i].pressure != doc.items[beforeFold].pressure ||
            doc.items[i].coat != doc.items[beforeFold].coat || doc.items[i].group != doc.items[beforeFold].group) return 161;
    e.undo();
    if (e.count != beforeFold || !e.dirty()) return 162;
    e.redo();
    if (e.count != beforeFold+8 || e.dirty()) return 163;
    if (!expect("119 pencil 20 even #0C3242 65 smooth 2 800 500 800 250 steady low symmetry kaleidoscope 8\n",
                "ok 120 pencil 4 ",true) || !loadProject(project.ptr,doc) || doc.count != beforeFold+12 ||
        doc.items[beforeFold+9].b != Point(1050,500) || session.updates != beforeUpdates+2) return 164;

    // Layer edits save even when the new layer is still empty. An explicit
    // drawing target must leave the artist's active layer alone.
    if (!expect("layers\n","ok 120 layers 1 layer 1 visible editable \"Layer 1\"") ||
        !expect("119 layer 3 add \"Ink\"\n","stale 120") ||
        !expect("120 layer 3 add \"Ink\"\n","paused 120",false,true) ||
        !expect("120 layer 3 add \"Ink\"\n","ok 121 saved",true) ||
        e.layers.count != 2 || e.activeLayer != 1 || !loadProject(project.ptr,doc) ||
        doc.layers != e.layers) return 165;
    enum lineOnLayer = " pencil 20 even #0C3242 65 smooth 2 110 110 260 360\n";
    const startLayers = e.count;
    if (!expect("121 on 3" ~ lineOnLayer,"ok 122 pencil 1 ",true) ||
        e.count != startLayers+1 || e.strokes[startLayers].layer != 3 || e.activeLayer != 1) return 166;
    const topId = e.strokes[startLayers].id;
    if (!expect("122 on 1" ~ lineOnLayer,"ok 123 pencil 1 ",true) ||
        e.count != startLayers+2 || e.strokes[startLayers].layer != 1 ||
        e.strokes[startLayers+1].id != topId || !loadProject(project.ptr,doc) ||
        !doc.items[startLayers+1].equivalent(e.strokes[startLayers+1])) return 167;
    if (!expect("123 layer 3 lock\n","ok 124 saved",true) ||
        !expect("124 layer 3 hide\n","locked 124") ||
        !expect("124 on 3" ~ lineOnLayer,"locked 124") ||
        !e.strokes[startLayers+1].layerLocked || e.strokes[startLayers].layerLocked ||
        !unchanged(project.ptr,baseline) || e.dirty() || session.updates != beforeUpdates+6) return 168;
    e.undo();
    if (e.strokes[startLayers+1].layerLocked || !e.dirty()) return 169;
    e.redo();
    if (!e.strokes[startLayers+1].layerLocked || e.dirty()) return 170;
    if (!expect("124 layer 3 opacity 12\n","locked 124") ||
        !expect("123 layer 1 opacity 45\n","stale 124") ||
        !expect("124 layer 1 opacity 45\n","paused 124",false,true)) return 171;
    static foreach (bad; ["","-5","1.5","101","45 extra"])
        if (!expect("124 layer 1 opacity " ~ bad ~ "\n","invalid 124") ||
            !unchanged(project.ptr,baseline) || e.layers.translucent()) return 172;
    if (!expect("124 layer 1 opacity 45\n","ok 125 saved",true) ||
        !expect("125 layer 1 opacity 45\n","ok 125 unchanged") ||
        !expect("layers\n","ok 125 layers 2 layer 1 visible editable opacity 45 \"Layer 1\"") ||
        !loadProject(project.ptr,doc) || doc.layers != e.layers || doc.items[startLayers].layerOpacity != 45 ||
        doc.items[startLayers+1].layerOpacity != 100 || e.dirty()) return 173;
    if (!expect("125 on 1" ~ lineOnLayer,"ok 126 pencil 1 ",true) ||
        !loadProject(project.ptr,doc) || doc.items[startLayers+1].layerOpacity != 45 ||
        e.strokes[startLayers+2].id != topId || session.updates != beforeUpdates+8) return 174;
    if (!expect("126 layer 3 blend screen\n","locked 126") ||
        !expect("125 layer 1 blend multiply\n","stale 126") ||
        !expect("126 layer 1 blend multiply\n","paused 126",false,true)) return 175;
    static foreach (bad; ["","1","Screen","darken","normal extra"])
        if (!expect("126 layer 1 blend " ~ bad ~ "\n","invalid 126") ||
            !unchanged(project.ptr,baseline) || e.layers.blended()) return 176;
    if (!expect("126 layer 1 blend multiply\n","ok 127 saved",true) ||
        !expect("127 layer 1 blend multiply\n","ok 127 unchanged") ||
        !expect("layers\n","ok 127 layers 2 layer 1 visible editable blend multiply opacity 45 \"Layer 1\"") ||
        !loadProject(project.ptr,doc) || doc.layers != e.layers || doc.items[startLayers].layerBlend != Blend.multiply ||
        doc.items[startLayers+2].layerBlend != Blend.normal || e.dirty()) return 177;
    if (!expect("127 layer 1 blend screen\n","ok 128 saved",true) ||
        !expect("128 on 1" ~ lineOnLayer,"ok 129 pencil 1 ",true) ||
        !loadProject(project.ptr,doc) || doc.items[startLayers+2].layerBlend != Blend.screen ||
        e.strokes[startLayers+3].id != topId || session.updates != beforeUpdates+11) return 178;
    if (!expect("129 layer 1 clip\n","invalid 129") || !expect("129 layer 3 clip\n","locked 129") ||
        !expect("129 layer 4 add \"Shine\"\n","ok 130 saved",true) ||
        !expect("129 layer 4 clip\n","stale 130") || !expect("130 layer 4 clip\n","paused 130",false,true) ||
        !expect("130 layer 4 clip on\n","invalid 130") || !unchanged(project.ptr,baseline)) return 179;
    if (!expect("130 layer 4 clip\n","ok 131 saved",true) ||
        !expect("131 layer 4 clip\n","ok 131 unchanged") ||
        !expect("layers\n","ok 131 layers 3 layer 1 visible editable clip off blend screen opacity 45") ||
        !loadProject(project.ptr,doc) || doc.layers.clipBase(2) != 3 || doc.layers != e.layers) return 180;
    if (!expect("131 on 4" ~ lineOnLayer,"ok 132 pencil 1 ",true) ||
        !loadProject(project.ptr,doc) || doc.items[doc.count-1].clipBase != 3 || e.dirty() ||
        !expect("132 layer 4 unclip\n","ok 133 saved",true) ||
        !expect("133 layer 4 unclip\n","ok 133 unchanged") ||
        !loadProject(project.ptr,doc) || doc.layers.clipping() || doc.items[doc.count-1].clipBase ||
        !doc.items[doc.count-1].equivalent(e.strokes[e.count-1])) return 181;
    if (!expect("133 layer 3 mask\n","locked 133") || !expect("132 layer 4 mask\n","stale 133") ||
        !expect("133 layer 4 mask\n","paused 133",false,true) ||
        !expect("133 layer 4 mask extra\n","invalid 133") || !unchanged(project.ptr,baseline)) return 182;
    if (!expect("133 layer 4 mask\n","ok 134 saved",true) ||
        !expect("134 layer 4 mask\n","invalid 134") || !expect("134 layer 2 clip\n","invalid 134") ||
        !expect("134 layer 2 mask\n","invalid 134") || !expect("134 layer 2 blend normal\n","invalid 134") ||
        !expect("layers\n","ok 134 layers 4 layer 1 visible editable mask none clip off blend screen") ||
        !loadProject(project.ptr,doc) || doc.layers.maskFor(3) != 4 || doc.layers.effect(2) != Mask.hide) return 183;
    if (!expect("134 on 2" ~ lineOnLayer,"ok 135 pencil 1 ",true) ||
        !expect("135 layer 2 reveal\n","ok 136 saved",true) ||
        !expect("136 layer 2 reveal\n","ok 136 unchanged") ||
        !loadProject(project.ptr,doc) || doc.items[doc.count-1].maskFor != 4 ||
        doc.items[doc.count-2].layerMask != Mask.reveal || e.dirty()) return 184;
    if (!expect("136 layer 2 hide\n","ok 137 saved",true) ||
        !loadProject(project.ptr,doc) || doc.items[doc.count-2].layerMask != Mask.none ||
        !expect("137 layer 2 show\n","ok 138 saved",true) ||
        !expect("138 layer 2 conceal\n","ok 139 saved",true) ||
        !expect("139 layer 2 release\n","ok 140 saved",true) ||
        !loadProject(project.ptr,doc) || doc.layers.masked() || !doc.items[doc.count-1].layerHidden ||
        doc.items[doc.count-1].maskFor || doc.layers != e.layers || e.dirty()) return 185;
    if (!expect("139 layer 4 folder \"Study\"\n","stale 140") ||
        !expect("140 layer 4 folder \"Study\"\n","paused 140",false,true) ||
        !expect("140 layer 3 folder \"Study\"\n","locked 140") ||
        !expect("140 layer 4 folder \"\"\n","invalid 140") ||
        !expect("140 layer 4 collapse\n","invalid 140") || !unchanged(project.ptr,baseline)) return 186;
    if (!expect("140 layer 4 folder \"Study\"\n","ok 141 saved",true) ||
        !expect("141 layer 1 folder \"Study\"\n","invalid 141") ||
        !expect("141 layer 2 folder \"Study\"\n","ok 142 saved",true) ||
        !expect("142 layer 4 collapse\n","ok 143 saved",true) ||
        !expect("143 layer 2 collapse\n","ok 143 unchanged") ||
        !expect("layers\n","ok 143 layers 4 layer 1 visible editable folder none mask none") ||
        !loadProject(project.ptr,doc) || doc.layers != e.layers || !doc.layers.rows[3].collapsed ||
        !doc.layers.rows[2].collapsed || !doc.layers.rows[3].hidden || e.dirty()) return 187;
    if (!expect("143 layer 2 rename-folder \"Detail\"\n","ok 144 saved",true) ||
        !expect("144 layer 4 expand\n","ok 145 saved",true) ||
        !expect("145 layer 2 unfile\n","ok 146 saved",true) ||
        !expect("146 layer 4 dissolve\n","ok 147 saved",true) ||
        !loadProject(project.ptr,doc) || doc.layers.folders() || doc.layers != e.layers ||
        !unchanged(project.ptr,baseline) || e.dirty()) return 188;
    if (!expect("147 layer 1 hide-folder\n","invalid 147") ||
        !expect("147 layer 4 folder \"Study\"\n","ok 148 saved",true) ||
        !expect("148 layer 2 folder \"Study\"\n","ok 149 saved",true) ||
        !expect("148 layer 4 hide-folder\n","stale 149") ||
        !expect("149 layer 4 hide-folder\n","paused 149",false,true) ||
        !expect("149 layer 2 lower-folder\n","invalid 149") ||
        !expect("149 layer 4 raise-folder\n","invalid 149") ||
        !expect("149 variants 0\n","invalid 149") ||
        !expect("149 variants 2 4\n","invalid 149") ||
        !expect("149 variants 2 4 2\n","invalid 149") ||
        !expect("149 variants 1 4 extra\n","invalid 149") ||
        !expect("148 variants 1 4\n","stale 149") ||
        !expect("149 variants 1 4\n","paused 149",false,true) ||
        !expect("149 layer 4 next-variant extra\n","invalid 149") ||
        !expect("148 layer 4 previous-variant\n","stale 149") ||
        !expect("149 layer 4 next-variant\n","paused 149",false,true) ||
        !expect("149 layer 4 show-only extra\n","invalid 149") ||
        !expect("148 layer 4 show-only\n","stale 149") ||
        !expect("149 layer 4 show-only\n","paused 149",false,true) ||
        !expect("149 layer 1 show-only\n","invalid 149") ||
        !expect("149 layer 4 hide-folder on\n","invalid 149") || !unchanged(project.ptr,baseline)) return 189;
    const updatesBeforeTry = session.updates;
    const selectionBeforeTry = e.selected;
    if (!loadProject(project.ptr,doc) ||
        !expect("preview-variants 149 1 4 37 13 91 61 100 transparent\n","ok 149 png 91 61 3 0 YWFh") ||
        !expect("preview-variants 148 1 4 37 13 91 61 100 transparent\n","stale 149") ||
        !expect("preview-variants 149 1 4 37 13 91 61 100 transparent\n","paused 149",false,true) ||
        !expect("preview-variants 149 0 37 13 91 61 100 transparent\n","invalid 149") ||
        !expect("preview-variants 149 1 4\n","invalid 149") ||
        !expect("preview-variants 149 2 4 2 fit 400 250 center white\n","invalid 149") ||
        !expect("preview-variants 149 33 4\n","invalid 149") ||
        !expect("show-variants 149 1 4 extra\n","invalid 149") ||
        !expect("show-variants 149 2 4 2\n","invalid 149") ||
        !expect("show-variants 148 1 4\n","stale 149") ||
        !expect("show-variants 149 1 4\n","paused 149",false,true) ||
        !expect("show-variants 149 1 2\n","review-busy 149") ||
        !unchanged(project.ptr,baseline) || session.updates != updatesBeforeTry || e.selected != selectionBeforeTry ||
        e.dirty() || doc.layers != e.layers) return 311;
    e.undo();
    if (e.layers == doc.layers || !e.dirty()) return 312;
    e.redo();
    if (e.layers != doc.layers || e.dirty()) return 313;
    if (!expect("149 layer 4 hide-folder\n","ok 150 saved",true) ||
        !expect("150 layer 2 hide-folder\n","ok 150 unchanged") ||
        !expect("layers\n","ok 150 layers 4 layer 1 visible editable folder-hidden off folder none") ||
        !expect("150 on 4" ~ lineOnLayer,"invalid 150") || !loadProject(project.ptr,doc) ||
        doc.layers != e.layers || doc.layers.writable(4) || !doc.layers.rows[3].hidden ||
        doc.layers.rows[2].hidden || !doc.items[doc.count-2].layerHidden || e.dirty()) return 190;
    if (!expect("150 layer 5 add \"Above\"\n","ok 151 saved",true) ||
        !expect("151 layer 2 raise-folder\n","ok 152 saved",true) ||
        !loadProject(project.ptr,doc) || doc.layers.rows[2].id != 5 || !doc.layers.rows[3].folderHidden ||
        !expect("152 layer 4 lower-folder\n","ok 153 saved",true) ||
        !expect("153 layer 2 show-folder\n","ok 154 saved",true) ||
        !expect("154 layer 4 show-folder\n","ok 154 unchanged") ||
        !loadProject(project.ptr,doc) || doc.layers.rows[4].id != 5 || !doc.layers.writable(4) ||
        doc.layers.writable(2) || doc.layers.hiddenFolders() || doc.layers != e.layers || e.dirty()) return 191;
    if (!expect("154 layer 2 lock\n","ok 155 saved",true) ||
        !expect("preview-variants 155 1 4 fit 400 250 center white\n","locked 155") ||
        !expect("show-variants 155 1 4\n","locked 155") ||
        !expect("155 variants 1 4\n","locked 155") ||
        !expect("155 layer 4 previous-variant\n","locked 155") ||
        !expect("155 layer 4 show-only\n","locked 155") ||
        !expect("155 layer 4 hide-folder\n","locked 155") ||
        !expect("155 layer 4 raise-folder\n","locked 155") ||
        !unchanged(project.ptr,baseline) || e.dirty()) return 192;
    if (!expect("154 layer 4 folder-above 5\n","stale 155") ||
        !expect("155 layer 4 folder-above 5\n","paused 155",false,true) ||
        !expect("155 layer 4 folder-above 5\n","locked 155") ||
        !expect("155 layer 5 below 1\n","locked 155") ||
        !expect("155 layer 5 above\n","invalid 155") ||
        !expect("155 layer 5 above 0\n","invalid 155") ||
        !expect("155 layer 5 above 99\n","invalid 155") ||
        !expect("155 layer 5 above 4 extra\n","invalid 155") ||
        !expect("155 layer 5 folder-below 4\n","invalid 155") || !unchanged(project.ptr,baseline)) return 193;
    if (!expect("155 layer 6 add \"Middle\"\n","ok 156 saved",true) ||
        !expect("156 layer 7 add \"Front\"\n","ok 157 saved",true) ||
        !expect("157 layer 7 below 5\n","ok 158 saved",true) ||
        !expect("158 layer 7 below 5\n","ok 158 unchanged") ||
        !loadProject(project.ptr,doc) || doc.layers.rows[4].id != 7 || doc.layers.rows[6].id != 6 ||
        !expect("158 layer 7 above 6\n","ok 159 saved",true) ||
        !expect("159 layer 5 folder \"Cloud\"\n","ok 160 saved",true) ||
        !expect("160 layer 6 folder \"Cloud\"\n","ok 161 saved",true) ||
        !expect("161 layer 5 folder-above 7\n","ok 162 saved",true) ||
        !expect("162 layer 6 folder-below 7\n","ok 163 saved",true) ||
        !loadProject(project.ptr,doc) || doc.layers != e.layers || doc.layers.rows[6].id != 7 ||
        e.dirty() || !unchanged(project.ptr,baseline)) return 194;
    if (!expect("162 layer 5 duplicate-folder\n","stale 163") ||
        !expect("163 layer 5 duplicate-folder\n","paused 163",false,true) ||
        !expect("163 layer 4 duplicate-folder\n","locked 163") ||
        !expect("163 layer 3 duplicate\n","locked 163") ||
        !expect("163 layer 7 duplicate-folder\n","invalid 163") ||
        !expect("163 layer 5 duplicate 7\n","invalid 163") ||
        !unchanged(project.ptr,baseline)) return 195;
    if (!expect("163 on 5" ~ lineOnLayer,"ok 164 pencil 1 ",true) ||
        !expect("164 layer 6 clip\n","ok 165 saved",true)) return 196;
    const beforeCopy = e.count;
    if (!expect("165 layer 6 duplicate-folder\n","ok 166 layer-copies 2 5 8 6 9 saved",true) ||
        !loadProject(project.ptr,doc) || doc.layers != e.layers || doc.count != beforeCopy+1 ||
        doc.layers.rows[6].folderLabel() != "Cloud copy"w || doc.layers.clipBase(7) != 8 ||
        doc.layers.clipBase(5) != 5 || doc.items[beforeCopy].layer != 8 ||
        doc.items[beforeCopy].id == doc.items[beforeCopy-1].id || e.dirty()) return 197;
    if (!expect("166 layer 9 duplicate\n","ok 167 layer-copies 1 9 10 saved",true) ||
        e.layers.clipBase(8) != 8 || e.layers.rows[9].id != 7 ||
        !unchanged(project.ptr,baseline) || e.dirty()) return 198;
    e.undo();
    if (e.layers != doc.layers || e.scene() != doc.content() || !e.dirty()) return 199;

    e.load(null);
    if (!saveProject(project.ptr,null,&baseline,true) ||
        !expect("167 canvas 2000 8192\n","ok 168 saved",true) ||
        !loadProject(project.ptr,doc) || doc.layers != e.layers || e.layers.page != Page(2000,8192) ||
        e.symmetryAxis().position != 1000 || e.symmetryGuide().pivot != Point(1000,4096)) return 202;
    e.undo();
    if (e.layers.page != Page.init || !e.dirty() || e.symmetryAxis().position != 800 ||
        !expect("168 canvas 1600 1600\n","paused 168")) return 203;
    e.redo();
    if (e.layers.page != doc.layers.page || e.dirty() || e.symmetryGuide().pivot != Point(1000,4096) ||
        !expect("168 layer 1 lock\n","ok 169 saved",true) ||
        !expect("169 resize 1537 911 center\n","locked 169") ||
        !expect("169 resize 1537 911 center fit\n","locked 169") ||
        !expect("169 canvas 1537 911\n","locked 169") || !unchanged(project.ptr,baseline)) return 204;
    e.load(null);
    if (!saveProject(project.ptr,null,&baseline,true) ||
        !expect("169 canvas 1537 911\n","ok 170 saved",true) ||
        !expect("170 canvas 1537 911\n","ok 170 unchanged") ||
        !loadProject(project.ptr,doc) || doc.layers != e.layers || doc.layers.page != Page(1537,911)) return 205;
    e.undo();
    if (!e.dirty() || e.layers.page != Page.init) return 206;
    e.redo();
    if (e.dirty() || e.layers.page != doc.layers.page || e.symmetryAxis().position != 768.5 ||
        e.symmetryGuide().pivot != Point(768.5,455.5) || !unchanged(project.ptr,baseline)) return 207;
    if (!expect("170 put curve 10 \"Resize\" width 8 taper even stroke #234567 on fill #ffaa88 off cubic 100 200 200 80 300 400 500 200\n","ok 171 saved",true)) return 208;
    const originalLine = e.strokes[0];
    e.selectId(10);
    if (!expect("170 resize 1600 1000 center\n","stale 171") ||
        !expect("171 resize 1600 1000 center\n","paused 171",false,true) ||
        !expect("171 resize 0 1000 center\n","invalid 171") ||
        !expect("171 resize 1600 1000\n","invalid 171") ||
        !expect("171 resize 1600 1000 top extra\n","invalid 171") ||
        !expect("171 resize 1600 1000 invalid\n","invalid 171") ||
        !expect("171 resize 502 911 top-left\n","would-crop 171") ||
        !expect("171 resize 1537 911 top\n","ok 171 unchanged") ||
        !unchanged(project.ptr,baseline) || e.strokes[0] != originalLine) return 209;
    if (!expect("171 resize 1600 1000 center\n","ok 172 saved",true) ||
        !loadProject(project.ptr,doc) || doc.layers.page != Page.init || e.layers != doc.layers ||
        e.selected != 0 || e.strokes[0].a != Point(131.5,244.5) ||
        !doc.items[0].equivalent(e.strokes[0]) || e.dirty()) return 210;
    e.undo();
    if (e.layers.page != Page(1537,911) || e.strokes[0] != originalLine || !e.dirty() ||
        !expect("172 resize 1600 1000 left\n","paused 172")) return 211;
    e.redo();
    if (e.dirty() || e.layers.page != Page.init || e.strokes[0].a != Point(131.5,244.5) ||
        !unchanged(project.ptr,baseline)) return 212;
    const fullSize = e.strokes[0];
    if (!expect("171 resize 800 800 center fit\n","stale 172") ||
        !expect("172 resize 800 800 center fit\n","paused 172",false,true) ||
        !expect("172 resize 800 800 center fit extra\n","invalid 172") ||
        !expect("172 resize 800 800 center stretch\n","invalid 172") ||
        !expect("172 resize 1600 1000 center fit\n","ok 172 unchanged") ||
        e.strokes[0] != fullSize || !unchanged(project.ptr,baseline)) return 213;
    if (!expect("172 resize 800 800 bottom-right fit\n","ok 173 saved",true) ||
        !loadProject(project.ptr,doc) || doc.layers.page != Page(800,800) || doc.layers != e.layers ||
        e.selected != 0 || !doc.items[0].equivalent(e.strokes[0]) || e.dirty() ||
        e.strokes[0].style.width != 4 || e.strokes[0].a != Point(65.75,422.25)) return 214;
    e.undo();
    if (e.strokes[0] != fullSize || e.layers.page != Page.init || !e.dirty() ||
        !expect("173 resize 400 400 center fit\n","paused 173")) return 215;
    e.redo();
    if (e.dirty() || !doc.items[0].equivalent(e.strokes[0]) ||
        !expect("173 width 10 49\n","ok 174 saved",true) ||
        !expect("174 resize 1600 1600 center fit\n","stroke-too-wide 174") ||
        e.layers.page != Page(800,800) || !unchanged(project.ptr,baseline) ||
        !loadProject(project.ptr,doc) || doc.items[0].style.width != 49 ||
        !doc.items[0].equivalent(e.strokes[0]) || doc.layers != e.layers) return 216;
    const beforeAlign = e.strokes[0];
    session.guides = GuideState.init;
    if (!expect("guides","ok 174 guides canvas 800 800")) return 240;
    const oldEye = session.guides.face.level(e.layers.page,session.guides.figures,0);
    session.guides.face.percent[0] = 45;
    char[100] oldRequest;
    auto stale = Writer(oldRequest[]);
    stale.add("174 align-guide 1 10 eyes "); stale.decimal(oldEye);
    if (stale.failed || !expect(oldRequest[0..stale.used],"guide-changed 174") ||
        e.strokes[0] != beforeAlign || !unchanged(project.ptr,baseline)) return 295;
    const oldLeft = session.guides.face.eyeX(e.layers.page,session.guides.figures,false);
    session.guides.face.spacing = 45;
    stale = Writer(oldRequest[]);
    stale.add("174 align-guide 1 10 left-eye "); stale.decimal(oldLeft);
    if (stale.failed || !expect(oldRequest[0..stale.used],"guide-changed 174") ||
        e.strokes[0] != beforeAlign || !unchanged(project.ptr,baseline)) return 297;
    session.guides.landmarks.place(1,45);
    if (!expect("174 align-guide 1 10 waist 315.52","guide-changed 174") ||
        !expect("174 align-guide 1 10 three-quarter 700","guide-changed 174") ||
        !expect("174 align-guide 1 10 wrong 400","invalid 174") ||
        !expect("174 align-guide 1 10 side 400 extra","invalid 174") ||
        !expect("174 align-guide 1 10 side","invalid 174") ||
        !expect("174 align-guide 1 10 side 400","paused 174",false,true) ||
        !expect("173 align-guide 1 10 side 400","stale 174") ||
        e.strokes[0] != beforeAlign || !unchanged(project.ptr,baseline)) return 241;
    if (!expect("174 align-guide 1 10 side 400","ok 175 saved",true) ||
        !expect("175 align-guide 1 10 side 400","ok 175 unchanged") ||
        !loadProject(project.ptr,doc) || !doc.items[0].equivalent(e.strokes[0]) ||
        e.strokes[0].a != Point(300,422.25) || e.dirty() || e.selected != 0) return 242;
    e.undo();
    if (e.strokes[0] != beforeAlign || !e.dirty() ||
        !expect("175 align-guide 1 10 side 400","paused 175")) return 243;
    e.redo();
    if (e.dirty() || !unchanged(project.ptr,baseline) ||
        !expect("175 align-guide 1 10 front 133.33333333333334","ok 176 saved",true) ||
        !expect("176 align-guide 1 10 front 133.33333333333334","ok 176 unchanged") ||
        !expect("176 align-guide 1 10 waist 364.8","ok 177 saved",true) ||
        !expect("177 align-guide 1 10 waist 364.8","ok 177 unchanged") ||
        !loadProject(project.ptr,doc) || !doc.items[0].equivalent(e.strokes[0])) return 244;
    const source = e.strokes[0];
    const seed = e.copySeed();
    foreach (cmd; ["177 copy-view 1 10 3 front front","177 copy-view 1 10 3 front three-quarter",
                   "177 copy-view 1 10 3 waist back","177 copy-view 1 10 3 front back extra",
                   "177 copy-view 1 10 1 front back","177 copy-view 1 88 3 front back"])
        if (!expect(cmd,"invalid 177")) return 245;
    session.guides.figures.columns = 4;
    if (!expect("177 copy-view 1 10 3 front back","guide-changed 177")) return 246;
    session.guides.figures.columns = 3;
    if (!expect("177 copy-view 1 10 3 side back","wrong-view 177") ||
        !expect("177 copy-view 1 10 3 front back","paused 177",false,true) ||
        e.count != 1 || e.strokes[0] != source || e.copySeed() != seed || !unchanged(project.ptr,baseline)) return 247;
    if (!expect("177 copy-view 1 10 3 front back","ok 178 copies 1 10 ",true) ||
        !expect("177 copy-view 1 10 3 front back","stale 178") || e.dirty() || e.count != 2 ||
        e.strokes[0] != source || e.strokes[1].id == source.id || e.selected != 0 ||
        e.strokes[1].a != Point(source.a.x+1600.0/3,source.a.y) || !loadProject(project.ptr,doc) ||
        doc.count != 2 || !doc.items[1].equivalent(e.strokes[1])) return 248;
    e.undo();
    if (e.count != 1 || e.strokes[0] != source || !e.dirty()) return 249;
    e.redo();
    if (e.count != 2 || e.dirty() || !doc.items[1].equivalent(e.strokes[1])) return 250;
    enum loopShape = " \"Tone\" width 4 taper even stroke #004f8f off fill #ffaa66 on nodes 2 node 100 100 110 90 140 140 node 300 300 200 200 210 210\n";
    if (!expect("178 put shape 1001" ~ loopShape,"ok 179 saved",true) ||
        !expect("179 put shape 1002" ~ loopShape,"ok 180 saved",true) ||
        !expect("180 gradient 1001 radial #0000ff 60 60 160 60 #ff0000 stops " ~ ramp,"ok 181 saved",true) ||
        !expect("181 reverse-gradients 2 1001 1002","needs-gradients 181") ||
        !expect("181 gradient 1002 linear #0000ff 60 60 160 60 #ff0000 stops " ~ ramp,"ok 182 saved",true)) return 251;
    const one = e.strokes[2], two = e.strokes[3];
    if (!expect("181 reverse-gradients 2 1001 1002","stale 182") ||
        !expect("182 reverse-gradients 2 1001 1002","paused 182",false,true) ||
        !expect("182 reverse-gradients 2 1001 1001","invalid 182") ||
        !expect("182 reverse-gradients 1 1001 extra","invalid 182") ||
        !expect("182 reverse-gradients 2 1001 10","needs-gradients 182") ||
        e.strokes[2] != one || !unchanged(project.ptr,baseline)) return 252;
    if (!expect("182 reverse-gradients 2 1002 1001","ok 183 saved",true) ||
        !loadProject(project.ptr,doc) || e.dirty() || e.strokes[2].gradient.middle[0] != ColorStop(55,0x00ff00,60) ||
        e.strokes[3].gradient.endOpacity != 90 || !doc.items[2].equivalent(e.strokes[2]) ||
        !doc.items[3].equivalent(e.strokes[3])) return 253;
    e.undo();
    if (!e.dirty() || e.strokes[2] != one || e.strokes[3] != two) return 254;
    e.redo();
    if (!expect("183 match-stops 1001 1 1002","ok 183 unchanged") ||
        !expect("183 stops 1002 2 0 #556677 41 100 #998877 65","ok 184 saved",true)) return 255;
    const light = e.strokes[3], origin = e.strokes[2];
    if (!expect("184 match-appearance 1001 2 1002 1001","invalid 184") ||
        !expect("184 match-appearance 1001 2 1002 1002","invalid 184") ||
        !expect("184 match-appearance 1001 2 1002 10","appearance-kind 184") ||
        !expect("184 match-appearance 1001 1 1002 extra","invalid 184") ||
        !expect("184 match-appearance 1001 1 1002","paused 184",false,true) ||
        !expect("183 match-appearance 1001 1 1002","stale 184") ||
        e.strokes[3] != light || e.strokes[2] != origin || !unchanged(project.ptr,baseline)) return 357;
    if (!expect("184 match-stops 1001 2 1002 1001","invalid 184") ||
        !expect("184 match-stops 1001 2 1002 10","needs-gradients 184") ||
        !expect("184 match-stops 1002 1 1001 extra","invalid 184") ||
        !expect("184 match-stops 1001 1 1002","paused 184",false,true) ||
        !expect("183 match-stops 1001 1 1002","stale 184") || e.strokes[3] != light ||
        !unchanged(project.ptr,baseline)) return 256;
    if (!expect("184 match-stops 1001 1 1002","ok 185 saved",true) ||
        !expect("185 match-stops 1001 1 1002","ok 185 unchanged") ||
        !loadProject(project.ptr,doc) || doc.items[3].gradient.kind != FillKind.linear ||
        doc.items[3].gradient.middle != origin.gradient.middle || doc.items[3].gradient.endOpacity != 90 ||
        !doc.items[3].equivalent(e.strokes[3]) || e.strokes[2] != origin || e.dirty()) return 257;
    e.undo();
    if (!e.dirty() || e.strokes[3] != light || e.strokes[2] != origin) return 258;
    e.redo();
    if (!expect("185 gradient-axis 2 1001 1002 40 60 40 60","invalid 185") ||
        !expect("185 gradient-axis 2 1001 1002 0 0 0.001 0","invalid 185") ||
        !expect("185 gradient-axis 2 1001 1002 1 2 3 100001","invalid 185") ||
        !expect("185 gradient-axis 2 1001 10 1 2 3 4","needs-gradients 185") ||
        !expect("185 gradient-axis 1 1001 1 2 3 4 extra","invalid 185") ||
        !expect("185 gradient-axis 1 1001 1 2 3 4","paused 185",false,true) ||
        e.strokes[2] != origin || !unchanged(project.ptr,baseline)) return 259;
    if (!expect("185 gradient-axis 2 1001 1002 -33.5 24 650 512","ok 186 saved",true) ||
        !expect("185 gradient-axis 2 1001 1002 0 0 100 100","stale 186") ||
        !expect("186 gradient-axis 2 1001 1002 -33.5 24 650 512","ok 186 unchanged") ||
        !loadProject(project.ptr,doc) || doc.items[2].gradient.start != Point(-33.5,24) ||
        doc.items[3].gradient.end != Point(650,512) || doc.items[2].gradient.middle != origin.gradient.middle ||
        doc.items[2].gradient.kind != FillKind.radial || doc.items[3].gradient.kind != FillKind.linear) return 260;
    e.undo();
    if (!e.dirty() || e.strokes[2] != origin || e.strokes[3].gradient.start != origin.gradient.start) return 261;
    e.redo();
    const beforeToneA = e.strokes[2], beforeToneB = e.strokes[3];
    foreach (bad; ["186 adjust-tone 2 1001 1001 lighten 20 both","186 adjust-tone 2 1001 99999 darken 20 stroke",
                   "186 adjust-tone 1 1001 lighten 0 fill","186 adjust-tone 1 1001 darken 101 stroke",
                   "186 adjust-tone 1 1001 lighten 1.5 both","186 adjust-tone 1 1001 dim 20 both",
                   "186 adjust-tone 1 1001 darken 20 edge","186 adjust-tone 1 1001 darken 20 fill extra"])
        if (!expect(bad,"invalid 186")) return 289;
    e.strokes[3].hidden = true;
    if (!expect("186 adjust-tone 2 1001 1002 lighten 60 both","needs-paint 186")) return 290;
    e.strokes[3] = beforeToneB;
    e.strokes[3].locked = true;
    if (!expect("186 adjust-tone 2 1001 1002 lighten 60 both","locked 186")) return 291;
    e.strokes[3] = beforeToneB;
    if (!expect("186 adjust-tone 2 1001 1002 darken 50 fill","paused 186",false,true) ||
        !expect("185 adjust-tone 2 1001 1002 darken 50 fill","stale 186") ||
        e.strokes[2] != beforeToneA || !unchanged(project.ptr,baseline)) return 292;
    if (!expect("186 adjust-tone 2 1001 1002 darken 50 fill","ok 187 saved",true) ||
        !loadProject(project.ptr,doc) || e.dirty() || doc.items[2].gradient.middle[0] != ColorStop(55,0x008000,60) ||
        doc.items[3].gradient.end != beforeToneB.gradient.end || doc.items[3].gradient.endOpacity != 90 ||
        !doc.items[2].equivalent(e.strokes[2]) || !doc.items[3].equivalent(e.strokes[3])) return 293;
    e.undo();
    if (!e.dirty() || e.strokes[2] != beforeToneA || e.strokes[3] != beforeToneB) return 294;
    e.redo();
    if (!expect("187 adjust-tone 2 1001 1002 lighten 100 both","ok 188 saved",true) ||
        !expect("188 adjust-tone 2 1002 1001 lighten 100 both","ok 188 unchanged") ||
        !expect("188 shift-hue 2 1002 1001 negative 179 both","ok 188 unchanged") ||
        e.strokes[2].style.paint.fill != 0xffffff || !unchanged(project.ptr,baseline)) return 295;
    const beforeReplaceA = e.strokes[2], beforeReplaceB = e.strokes[3];
    const accepted = session.updates;
    enum replacement = "replace-color 2 1001 1002 fill #ffffff #123456";
    foreach (bad; ["188 replace-color 2 1001 1001 fill #FFFFFF #000000",
                   "188 replace-color 2 1001 99999 fill #FFFFFF #000000",
                   "188 replace-color 1 1001 both #FFFFFF #000000",
                   "188 replace-color 1 1001 fill #ffffff #FFFFFF",
                   "188 replace-color 1 1001 fill #112233 #FFF",
                   "188 replace-color 1 1001 fill #FFFFFF #000000 extra"])
        if (!expect(bad,"invalid 188")) return 310;
    if (!expect("187 " ~ replacement,"stale 188") ||
        !expect("188 " ~ replacement,"paused 188",false,true) ||
        !expect("188 replace-color 2 1001 10 fill #ffffff #123456","color-mismatch 188")) return 311;
    e.strokes[3].locked = true;
    if (!expect("188 " ~ replacement,"locked 188")) return 312;
    e.strokes[3] = beforeReplaceB;
    e.strokes[3].maskFor = 1;
    if (!expect("188 " ~ replacement,"color-mismatch 188")) return 313;
    e.strokes[3] = beforeReplaceB;
    if (e.strokes[2] != beforeReplaceA || session.updates != accepted || !unchanged(project.ptr,baseline)) return 314;
    if (!expect("188 " ~ replacement,"ok 189 saved",true) || session.updates != accepted+1 ||
        !loadProject(project.ptr,doc) || e.dirty() || !expect("188 " ~ replacement,"stale 189") ||
        !expect("189 " ~ replacement,"color-mismatch 189")) return 315;
    foreach (i; 2 .. 4)
    {
        Stroke expected = i == 2 ? beforeReplaceA : beforeReplaceB;
        expected.style.paint.fill = expected.gradient.endColor = 0x123456;
        foreach (ref stop; expected.gradient.middle[0..expected.gradient.interior]) stop.rgb = 0x123456;
        if (e.strokes[i] != expected || !doc.items[i].equivalent(expected)) return 316;
    }
    e.undo();
    if (!e.dirty() || e.strokes[2] != beforeReplaceA || e.strokes[3] != beforeReplaceB) return 317;
    e.redo();
    if (e.dirty() || !expect("find-color fill #123456","ok 189 matches 2 1001 1002")) return 318;
    const hueA = e.strokes[2], hueB = e.strokes[3];
    const beforeHue = session.updates;
    enum shift = "shift-hue 2 1001 1002 positive 120 fill";
    foreach (bad; ["189 shift-hue 2 1001 1001 positive 1 both","189 shift-hue 1 1001 positive 181 both",
                   "189 shift-hue 1 1001 negative 0 both","189 shift-hue 1 1001 negative 1.5 fill",
                   "189 shift-hue 1 1001 darken 20 stroke","189 shift-hue 1 1001 positive 25 other",
                   "189 shift-hue 1 1001 negative 180 fill extra"])
        if (!expect(bad,"invalid 189")) return 321;
    if (!expect("188 " ~ shift,"stale 189") || !expect("189 " ~ shift,"paused 189",false,true)) return 322;
    e.strokes[3].locked = true;
    if (!expect("189 " ~ shift,"locked 189")) return 323;
    e.strokes[3] = hueB;
    e.strokes[3].maskFor = 1;
    if (!expect("189 " ~ shift,"needs-paint 189")) return 324;
    e.strokes[3] = hueB;
    if (e.strokes[2] != hueA || session.updates != beforeHue || !unchanged(project.ptr,baseline) ||
        !expect("189 " ~ shift,"ok 190 saved",true) || session.updates != beforeHue+1 ||
        !loadProject(project.ptr,doc) || e.dirty()) return 325;
    foreach (i; 2 .. 4)
    {
        Stroke shifted = i == 2 ? hueA : hueB;
        shifted.style.paint.fill = shifted.gradient.endColor = 0x561234;
        foreach (ref stop; shifted.gradient.middle[0..shifted.gradient.interior]) stop.rgb = 0x561234;
        if (e.strokes[i] != shifted || !doc.items[i].equivalent(shifted)) return 326;
    }
    e.undo();
    if (!e.dirty() || e.strokes[2] != hueA || e.strokes[3] != hueB) return 327;
    e.redo();
    if (e.dirty() || !unchanged(project.ptr,baseline)) return 328;
    const beforeSaturation = e.strokes[2], secondColor = e.strokes[3];
    enum mute = "adjust-saturation 2 1001 1002 decrease 100 fill";
    if (!expect("189 " ~ mute,"stale 190") || !expect("190 " ~ mute,"paused 190",false,true) ||
        !expect("190 adjust-saturation 2 1001 1001 increase 15 both","invalid 190") ||
        !expect("190 adjust-saturation 1 1001 decrease 0 fill","invalid 190") ||
        !expect("190 adjust-saturation 1 1001 increase 101 fill","invalid 190") ||
        !expect("190 adjust-saturation 1 1001 negative 50 stroke","invalid 190") ||
        !expect("190 adjust-saturation 1 1001 decrease 10 outline","invalid 190")) return 329;
    e.strokes[3].locked = true;
    if (!expect("190 " ~ mute,"locked 190")) return 330;
    e.strokes[3] = secondColor;
    if (!unchanged(project.ptr,baseline) || e.strokes[2] != beforeSaturation ||
        !expect("190 " ~ mute,"ok 191 saved",true) ||
        !expect("191 adjust-saturation 2 1001 1002 increase 100 fill","ok 191 unchanged") ||
        !loadProject(project.ptr,doc) || e.dirty()) return 331;
    foreach (i; 2 .. 4)
    {
        Stroke muted = i == 2 ? beforeSaturation : secondColor;
        muted.style.paint.fill = muted.gradient.endColor = 0x343434;
        foreach (ref stop; muted.gradient.middle[0..muted.gradient.interior]) stop.rgb = 0x343434;
        if (e.strokes[i] != muted || !doc.items[i].equivalent(muted)) return 332;
    }
    e.undo();
    if (!e.dirty() || e.strokes[2] != beforeSaturation || e.strokes[3] != secondColor) return 333;
    e.redo();
    if (e.dirty() || !unchanged(project.ptr,baseline)) return 334;
    const alignmentRev = session.updates;
    enum alignPair = "align-objects 2 1001 1002 1001 center";
    foreach (bad; ["191 align-objects 1 1001 1001 center","191 align-objects 2 1001 1002 10 left",
                   "191 align-objects 2 1001 1002 1001 unknown","191 align-objects 2 1001 1002 1002 top more",
                   "191 align-objects 2 1001 1001 1001 center","191 align-objects 2 1001 1002 12345 bottom"])
        if (!expect(bad,"invalid 191")) return 335;
    if (!expect("190 " ~ alignPair,"stale 191") || !expect("191 " ~ alignPair,"paused 191",false,true)) return 336;
    e.strokes[3].locked = true;
    if (!expect("191 " ~ alignPair,"locked 191")) return 337;
    e.strokes[3].locked = false;
    if (session.updates != alignmentRev || !unchanged(project.ptr,baseline) || e.dirty()) return 338;
    enum space = "distribute 3 1001 1002 10 horizontal";
    if (!expect("191 distribute 2 1001 1002 horizontal","invalid 191") ||
        !expect("191 distribute 3 1001 1002 10 depth","invalid 191") ||
        !expect("191 distribute 3 1001 1002 10 vertical extra","invalid 191") ||
        !expect("190 " ~ space,"stale 191") || !expect("191 " ~ space,"paused 191",false,true)) return 339;
    e.strokes[3].locked = true;
    if (!expect("191 " ~ space,"locked 191")) return 340;
    e.strokes[3].locked = false;
    if (!expect("191 " ~ space ~ " gaps extra","invalid 191") ||
        !expect("191 " ~ space ~ " edges","invalid 191") ||
        !expect("191 " ~ space ~ " gaps","paused 191",false,true) ||
        !expect("190 " ~ space ~ " gaps","stale 191")) return 342;
    enum match = "match-size 2 1001 1002 1001 both";
    if (!expect("191 match-size 2 1001 1002 10 width","invalid 191") ||
        !expect("191 match-size 2 1001 1002 1001 depth","invalid 191") ||
        !expect("191 " ~ match ~ " extra","invalid 191") ||
        !expect("191 " ~ match,"paused 191",false,true) ||
        !expect("190 " ~ match,"stale 191")) return 343;
    e.strokes[2].locked = true;
    if (!expect("191 " ~ match,"locked 191")) return 344;
    e.strokes[2].locked = false;
    enum exact = "resize-objects 2 1001 1002 width 60";
    foreach (bad; ["191 resize-objects 1 1001 both 1","191 resize-objects 1 1001 both 1 0",
                   "191 resize-objects 1 1001 both 0 1","191 resize-objects 1 1001 length 2",
                   "191 resize-objects 1 1001 width 8193","191 resize-objects 1 1001 width 0",
                   "191 resize-objects 1 1001 height 4 5","191 resize-objects 2 1001 1001 height 40"])
        if (!expect(bad,"invalid 191")) return 345;
    if (!expect("191 " ~ exact,"paused 191",false,true) || !expect("190 " ~ exact,"stale 191")) return 346;
    e.strokes[3].locked = true;
    if (!expect("191 " ~ exact,"locked 191")) return 347;
    e.strokes[3].locked = false;
    if (session.updates != alignmentRev || !unchanged(project.ptr,baseline) || e.dirty()) return 341;
    return areaTests();
}

private int areaTests()
{
    static __gshared Stroke[3] before;
    static __gshared Stroke[4] after;
    foreach (i; 0 .. 3)
    {
        before[i].id = i+1;
        before[i].span(Point(100+500*i,200),Point(200+500*i,400));
        before[i].defaultName();
    }
    e.load(before[]);
    if (!e.selectId(1) || !e.toggleMember(2)) return 273;
    const rev = e.revision();
    View view;
    view.resize(960,620,114,1.5);
    LiveArea area;
    const fit = view;
    if (area.frame(view) || view != fit) return 274;
    after[0] = before[0];
    after[1].id = 4;
    after[1].span(Point(300,220),Point(360,270));
    after[2] = before[1];
    after[3] = before[2];
    area.capture(e,after[],Page.init);
    if (!area.frame(view) || view.fitted || view.center != Point(330,245) ||
        area.paths.left != 300 || area.paths.right != 360 || !view.contains(view.screen(after[1].b))) return 275;
    after[1] = before[2];
    area.capture(e,after[0..2],Page.init);
    if (!area.frame(view) || view.center != Point(650,300)) return 276;
    after[1] = before[1];
    after[2] = before[2];
    after[1].hidden = true;
    area.capture(e,after[0..3],Page.init);
    if (!area.frame(view) || view.center != Point(650,300)) return 277;
    after[1].hidden = false;
    after[1].span(Point(830,500),Point(930,600));
    area.capture(e,after[0..3],Page.init);
    if (!area.frame(view) || view.center != Point(880,550) || area.available(Page(900,600))) return 278;
    after[0] = before[1];
    after[1] = before[0];
    area.capture(e,after[0..3],Page.init);
    if (!area.frame(view) || area.paths.left != 100 || area.paths.right != 700) return 279;
    area.capture(e,before[],Page.init);
    // Follow at 150% display scaling, with a nonzero toolbar height.
    view.fit();
    if (area.follow(view,true) || view != fit) return 281;
    after[0] = before[0];
    after[1] = before[1];
    after[1].span(Point(610,250),Point(620,260));
    area.capture(e,after[0..3],Page.init);
    if (!area.follow(view,true) || view.center != Point(615,255) || view.scale() != 4) return 282;
    const steady = view;
    after[1].span(Point(614,252),Point(624,262));
    area.capture(e,after[0..3],Page.init);
    if (!area.follow(view,false) || view != steady) return 283;
    after[1].span(Point(1410,850),Point(1420,860));
    area.capture(e,after[0..3],Page.init);
    if (!area.follow(view,false) || view.center != Point(1415,855) || view.zoom != steady.zoom) return 284;
    after[1].span(Point(80,90),Point(1510,960));
    area.capture(e,after[0..3],Page.init);
    if (!area.follow(view,false) || view.zoom >= steady.zoom ||
        !view.contains(view.screen(after[1].a)) || !view.contains(view.screen(after[1].b))) return 285;
    view.page = Page(1000,1600);
    const changed = view;
    if (area.follow(view,true) || view != changed) return 286;
    area.capture(e,before[],Page.init);
    if (area.frame(view) || e.revision() != rev || e.dirty() || e.canUndo() ||
        !e.selectedAt(0) || e.selected != 2 || e.strokes[0..3] != before[]) return 280;
    return 0;
}

private int colorQueries()
{
    static __gshared Stroke[maxCurves] all;
    foreach (i, ref s; all)
    {
        s.id = uint.max-1-cast(uint)i;
        s.defaultName();
        s.loop.box(Point(20,40),Point(120,90),false);
        s.style.paint.fill = 0xaabbcc;
        s.style.paint.stroke = 0x445566;
    }
    all[3].gradient = Gradient(FillKind.linear,0x443322,Point(25,60),Point(90,60));
    all[3].gradient.interior = 1;
    all[3].gradient.middle[0] = ColorStop(60,0x443322,0);
    e.load(all[]);
    if (!e.selectId(all[2].id)) return 287;
    const rev = e.revision();
    const updates = session.updates;
    session.revision = 42;
    if (!expect("find-color fill #443322\n","ok 42 matches 1 4294967291") ||
        !expect("find-color stroke #443322\n","ok 42 matches 0") ||
        !expect("find-color stroke #445566\n","ok 42 matches 2048 4294967294 ") ||
        !expect("find-color fill #aabbcc\n","paused 42",false,true)) return 288;
    static foreach (invalid; ["both #ABCDEF","fill #ABC","fill 123456","fill #112233 extra","stroke #xxaa00",""])
        if (!expect("find-color " ~ invalid ~ "\n","invalid 42")) return 289;
    auto w = Writer(output[]);
    if (session.request("find-color fill #AaBbCc\n",w,project.ptr,baseline,e,false) ||
        w.failed || w.used <= 8192 || w.used >= liveLineBytes) return 290;
    auto r = Reader(output[0..w.used]);
    if (!r.take("ok") || !r.take("42") || !r.take("matches") ||
        r.number(maxCurves) != maxCurves) return 291;
    foreach (ref s; all)
        if (r.number(uint.max-1) != s.id) return 292;
    if (r.failed || r.pos != w.used || e.selected != 2 || e.selectionCount() != 1 ||
        e.revision() != rev || e.dirty() || e.canUndo() || e.scene() != all[] ||
        session.revision != 42 || session.updates != updates) return 293;

    if (!saveProject(project.ptr,all[],&baseline) || !loadProject(project.ptr,doc) ||
        doc.count != maxCurves || !expect("ids","ok 42 ids 2048 4294967294 ") ||
        !expect("ids extra","invalid 42") || !expect("ids","paused 42",false,true)) return 350;
    static __gshared char[liveLineBytes] command;
    auto edit = Writer(command[]);
    edit.add("42 resize-objects ");
    edit.number(maxCurves);
    foreach (i, ref s; all)
    {
        if (!s.equivalent(doc.items[i])) return 351;
        edit.put(' ');
        edit.number(s.id);
    }
    edit.add(" width 50\n");
    if (edit.failed || edit.used <= 8192) return 352;
    if (!expect(command[0..edit.used],"ok 43 saved",true)) return 355;
    if (!loadProject(project.ptr,doc) || doc.count != maxCurves) return 356;
    foreach (i, ref s; all)
        if (doc.items[i].id != s.id || doc.items[i].loop == s.loop ||
            !doc.items[i].equivalent(e.strokes[i])) return 353;
    const master = e.strokes[3], previous = e.strokes[0];
    edit = Writer(command[]);
    edit.add("43 match-appearance 4294967291 ");
    edit.number(maxCurves-1);
    foreach (i, ref s; all) if (i != 3)
    {
        edit.put(' ');
        edit.number(s.id);
    }
    if (edit.failed || !expect(command[0..edit.used],"ok 44 saved",true) ||
        !expect("44 match-appearance 4294967291 1 4294967294","ok 44 unchanged") ||
        e.strokes[3] != master || !loadProject(project.ptr,doc) || doc.count != maxCurves) return 358;
    foreach (i, ref s; all)
        if (e.strokes[i].gradient != master.gradient || e.strokes[i].id != s.id ||
            !doc.items[i].equivalent(e.strokes[i])) return 359;
    e.undo();
    if (e.strokes[0] != previous || e.strokes[3] != master) return 360;
    e.undo();
    if (e.scene() != all[] || !e.canRedo()) return 354;
    return 0;
}

private int primitiveChecks()
{
    e.load(null);
    if (!saveProject(project.ptr,null,&baseline)) return 364;
    session.revision = 178;
    session.disk = Disk.current;
    enum presetRecord = "shape 901 \"Sample\" width 4 taper even stroke #004f8f off fill #ffaa66 on preset ";
    enum starArgs = "20 40 220 240 star 8 55";
    Stroke preset;
    auto fileRecord = Reader(presetRecord ~ starArgs);
    if (fileRecord.item(preset,RecordForm.either)) return 361;
    static foreach (bad; ["10 10 10 80 box","20 40 220 240 polygon 17","20 40 220 240 rounded 46",
                          "20 40 220 240 star 4 91","20 40 220 240 star 9 55","10 10 1601 300 oval"])
        if (!expect("178 put " ~ presetRecord ~ bad,"invalid 178") || !unchanged(project.ptr,baseline)) return 362;
    if (!expect("178 put " ~ presetRecord ~ starArgs,"ok 179 saved",true) ||
        e.count != 1 || e.strokes[0].loop.count != 16 || !loadProject(project.ptr,doc) ||
        !doc.items[0].equivalent(e.strokes[0])) return 363;
    e.undo();
    return e.count == 0 ? 0 : 365;
}

private int repeatChecks()
{
    static __gshared Stroke[1] single;
    single[0].id = uint.max-1;
    single[0].defaultName();
    single[0].span(Point(0,0),Point(5,5));
    e.load(single[]);
    if (!saveProject(project.ptr,single[],&baseline)) return 366;
    session.revision = 42;
    session.disk = Disk.current;
    if (!expect("bounds 1 4294967294","ok 42 bounds 0 0 5 5") ||
        !expect("bounds 1 4294967294","paused 42",false,true) ||
        !expect("bounds 2 4294967294 4294967294","invalid 42") ||
        !expect("41 position-set 1 4294967294 center 43 90","stale 42") ||
        !expect("42 position-set 1 4294967294 center 0 0","out-of-range 42") ||
        !expect("42 position-set 1 4294967294 upper-left 0 0","ok 42 unchanged") ||
        !unchanged(project.ptr,baseline) || e.dirty() || e.canUndo()) return 370;
    enum base = "42 repeat-grid 1 4294967294 ";
    if (!expect(base ~ "64 33 10 10","repeat-full 42") ||
        !expect(base ~ "2 2 -10 10","repeat-outside 42") ||
        !expect(base ~ "2 2 0 0","invalid 42") ||
        !expect(base ~ "2 2 12 12","paused 42",false,true) ||
        !expect("41 repeat-ring 1 4294967294 4 200 200","stale 42") ||
        !unchanged(project.ptr,baseline) || e.count != 1) return 367;
    if (!expect(base ~ "64 32 10 10","ok 43 copies 2047 4294967294 ",true) ||
        e.count != maxCurves || !loadProject(project.ptr,doc) || doc.count != maxCurves ||
        !e.strokes[2047].equivalent(doc.items[2047]) || e.strokes[2047].a != Point(630,310)) return 368;
    e.undo();
    return e.scene() == single[] ? 0 : 369;
}

// Only this test host can deny allocations. The same Live request
// must remain safe to retry after both kinds of failure.
version (HistoryFaultTests)
private int deniedMemory()
{
    import studio.history : History;
    Stroke s;
    s.id = 1;
    s.defaultName();
    s.span(Point(20,30),Point(30,40));
    e.load((&s)[0..1]);
    if (!saveProject(project.ptr,e.scene(),&baseline)) return 372;
    session.revision = 42;
    session.disk = Disk.current;
    const updates = session.updates;
    enum repeat = "42 repeat-grid 1 1 2 2 25 25";
    session.denyScratch = true;
    if (!expect(repeat,"scratch-memory 42") || !expect("capacity history","ok 42 capacity") ||
        !expect("capacity history extra","invalid 42") || session.scratchBytes()) return 373;
    session.denyScratch = false;
    History.failNext = true;
    if (!expect(repeat,"history-memory 42") || !e.takeHistoryWarning() ||
        session.revision != 42 || session.updates != updates || session.scratchBytes() ||
        e.dirty() || e.canUndo() || e.canRedo() || e.count != 1 || e.strokes[0] != s ||
        History.allocations || !unchanged(project.ptr,baseline)) return 374;
    if (!expect(repeat,"ok 43 copies 3 ",true) || session.scratchBytes() ||
        !unchanged(project.ptr,baseline) || e.count != 4 || History.allocations != 1) return 375;
    // A competing file change must not consume the baseline or history
    // if the replacement cannot be made reversible.
    const before = e.capacity();
    const revision = e.revision();
    if (!saveProject(project.ptr,null)) return 376;
    session.denyScratch = true;
    if (session.checkFile(project.ptr,baseline,e,false) || session.disk != Disk.memory) return 377;
    session.denyScratch = false;
    History.failNext = true;
    if (session.checkFile(project.ptr,baseline,e,false) || session.disk != Disk.memory ||
        !e.takeHistoryWarning() || session.scratchBytes() || e.revision() != revision ||
        e.capacity() != before || session.revision != 43 || unchanged(project.ptr,baseline) ||
        !loadProject(project.ptr,doc) || doc.count || e.count != 4) return 378;
    if (!session.checkFile(project.ptr,baseline,e,false) || session.revision != 44 ||
        e.count || !unchanged(project.ptr,baseline) || session.scratchBytes()) return 379;
    e.undo();
    if (e.count != 4) return 380;
    e.undo();
    if (e.count != 1 || e.strokes[0] != s) return 381;
    e.releaseHistory();
    return History.allocations ? 382 : 0;
}

// Reproduce the original page change without using a private work file.
// Only the disposable Live project is written. Keep the 559-object sample
// available for a direct comparison after a real resize, Undo and Redo.
private int pageChange()
{
    enum sample = "../../art/mira-001/Mira.genart"w;
    if (!loadProject(sample.ptr,doc) || doc.count != 559 || doc.layers.page != Page(2400,3200)) return 383;
    e.load(doc.content(),doc.layers);
    if (!e.selectId(178) || !saveProject(project.ptr,e.scene(),&baseline,false,e.layers)) return 384;
    session.revision = 159;
    session.updates = 0;
    session.disk = Disk.current;
    auto incoming = doc.layers;
    incoming.page = Page(4200,8000);
    const before = e.capacity();
    const rev = e.revision();
    Block replacement;
    scope(exit) replacement.free();
    if (!saveProject(project.ptr,doc.content(),&replacement,false,incoming) ||
        session.checkFile(project.ptr,baseline,e,false) ||
        !expect("status","ok 159 page-mismatch objects 559 selected 178 updates 0 canvas 2400 3200 incoming 4200 8000") ||
        !expect("159 resize 4200 8000 top","conflict 159") ||
        e.revision() != rev || e.capacity() != before || e.dirty() || e.layers != doc.layers ||
        e.scene() != doc.content() || !unchanged(project.ptr,replacement)) return 385;
    if (!writeFile(project.ptr,baseline.bytes) || session.checkFile(project.ptr,baseline,e,false) ||
        !expect("status","ok 159 ready") ||
        !expect("159 resize 4200 8000 top","ok 160 saved",true) ||
        !unchanged(project.ptr,baseline) || e.layers.page != incoming.page ||
        e.capacity().undo != 1 || !matchesDocument(baseline.bytes,e.scene(),e.layers)) return 386;
    foreach (i, ref old; doc.content())
    {
        const a = old.closed() ? old.loop.nodes[0].anchor : old.a;
        const b = e.strokes[i].closed() ? e.strokes[i].loop.nodes[0].anchor : e.strokes[i].a;
        if (b != Point(a.x+900,a.y) || old.style != e.strokes[i].style) return 387;
    }
    e.undo();
    if (e.scene() != doc.content() || e.layers != doc.layers || e.canUndo()) return 388;
    e.redo();
    if (e.canRedo() || e.dirty() || !matchesDocument(baseline.bytes,e.scene(),e.layers)) return 389;
    e.releaseHistory();
    return 0;
}

extern(C) void liveTestEntry()
{
    int code = runTests();
    if (!code) code = colorQueries();
    if (!code) code = primitiveChecks();
    if (!code) code = repeatChecks();
    version (HistoryFaultTests) if (!code) code = deniedMemory();
    if (!code) code = pageChange();
    session.preview.clear();
    session.samples.clear();
    baseline.free();
    ExitProcess(code);
}
