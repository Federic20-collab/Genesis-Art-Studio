// SPDX-License-Identifier: 0BSD
module studio.workspace;

import core.sys.windows.windef : HWND;
import core.sys.windows.unknwn : IUnknown;
import studio.platform.direct2d;
import studio.platform.directwrite;
import studio.platform.files : Block;
import studio.view;
import studio.pose;
import studio.curves;
import studio.contour;
import studio.palette;
import studio.preview : PixelMap, Pixel;
import studio.presets;
import studio.brushes;
import studio.editor;
import studio.document : Document;
import studio.objects;
import studio.layers;
import studio.transform;
import studio.mirror;
import studio.ink : InkCache, InkCrop;
import studio.platform.png : BlendCanvas, needsBlend;
import studio.selection : CoatState, AppearanceResult;
import studio.pencil : Stabilizer, PencilGuide;

enum Column { name, visibility, lock }

enum Action
{
    none, undo, redo, remove, grid, smaller, actual, larger, fit,
    curve, pencil, eraser, edit, pan, ellipse, box, path, width, even, start, end, both,
    outlineOnly, fillOnly, painted, pressure, graph, resetPressure, stroke, fill, clearPaint,
    color0, color1, color2, color3, color4, color5, color6, color7,
    color8, color9, color10, color11, color12, color13, color14, color15,
    library, eyedropper, custom, opacity, steady, closePath, file, rename, live, recover, preview,
    symmetry, symmetryGuide, verticalAxis, horizontalAxis, radialAxis, kaleidoscopeAxis, centerAxis,
    fewerSectors, moreSectors, cancelMirror, applyMirror,
    setTransform, setFrame, setDuplicate, setMirror, setCoat, setHide, setLock, setClear,
    studioTab, lagoonTab, emberTab, personalTab, brushesTab, dismissLibrary,
    ramp0, ramp1, ramp2, ramp3, ramp4, ramp5,
    brush0, brush1, brush2, brush3, brush4, brush5,
    stopStrip, addStop, dropStop, linear, radial, swapColors, resetAxis, solid,
    applyExpression, reference, objects, closeObjects, objectTab, groupTab, layerTab, search, clearQuery,
    folders, blendNormal, blendMultiply, blendScreen, cycleBlend,
    layerMask, maskHide, maskReveal, maskBypass, cycleMask, releaseMask,
    layerClip, layerOpacity, layerAdd, layerDuplicate, layerRename, layerRemove, layerMove, layerRaise, layerLower, groupName, ungroup, byPrefix,
    frame, duplicate, mirror, raise, lower,
    transformBox, flipX, flipY, turn, cancelRegion, exportRegion, regionBounds, reuseRegion,
    region1x, region2x, region4x, regionSize, regionColumn
}
enum header = 114;
enum footer = 94;
enum paletteHeight = 56;
enum drawer = 88;

struct LayerDrag
{
    int index = -1, first, gap = -1;
    Point start;
    LayerOrder order;
    Placement result;
    bool moving;

    wstring hint() const
    {
        final switch (result)
        {
            case Placement.ready: return order.folder ? "Release to move folder   /   Esc cancels"w :
                                                       "Release to move layer and attached rows   /   Esc cancels"w;
            case Placement.locked: return "A locked row blocks this move"w;
            case Placement.clipping: return "Keep clipped layers with their base"w;
            case Placement.membership: return "Move within this folder or drag its header"w;
            case Placement.unchanged: return "Same position   /   Drag to a different row"w;
            case Placement.invalid: return "Drop on a layer row   /   Esc cancels"w;
        }
    }
}

// The rectangle belongs to the temporary viewport, never to editor selection.
struct ExportRegion
{
    enum top = 64, bottom = 40;
    enum Part { none, draw, move, nw, ne, sw, se }
    bool active;
    PageRegion bounds;
    int column = -1;
    RegionScale scale; // Output size, independent of the framing view.
    private PageRegion previous;
    private Point anchor;
    private Part drag;

    bool ready() const { return bounds.width > 0 && bounds.height > 0; }

    Box screenBox(ref const View view) const
    {
        const a = view.screen(Point(bounds.x,bounds.y));
        const b = view.screen(Point(bounds.x+bounds.width,bounds.y+bounds.height));
        return Box(cast(float)a.x,cast(float)a.y,cast(float)b.x,cast(float)b.y);
    }

    bool corners(Box b) const { return b.right-b.left >= 18 && b.bottom-b.top >= 18; }

    Part hit(ref const View view, Point p) const
    {
        if (!ready()) return Part.draw;
        const b = screenBox(view);
        if (corners(b))
        {
            const left = p.x >= b.left-7 && p.x <= b.left+7;
            const right = p.x >= b.right-7 && p.x <= b.right+7;
            const topEdge = p.y >= b.top-7 && p.y <= b.top+7;
            const bottomEdge = p.y >= b.bottom-7 && p.y <= b.bottom+7;
            if (topEdge && left) return Part.nw;
            if (topEdge && right) return Part.ne;
            if (bottomEdge && left) return Part.sw;
            if (bottomEdge && right) return Part.se;
        }
        return p.x >= b.left && p.x < b.right && p.y >= b.top && p.y < b.bottom ? Part.move : Part.draw;
    }

    private static Point snap(ref const View view, Point p)
    {
        const q = onPage(view.document(p),view.page);
        return Point(cast(int)(q.x+0.5),cast(int)(q.y+0.5));
    }

    void begin(ref const View view, Point p)
    {
        previous = bounds;
        drag = hit(view,p);
        if (drag == Part.draw || drag == Part.move)
        {
            anchor = snap(view,p);
            if (drag == Part.draw) bounds = PageRegion.init;
        }
        else
        {
            // A corner drag keeps its opposite corner fixed, even across a flip.
            anchor = Point(bounds.x + (drag == Part.nw || drag == Part.sw ? bounds.width : 0),
                           bounds.y + (drag == Part.nw || drag == Part.ne ? bounds.height : 0));
        }
    }

    void update(ref const View view, Point p)
    {
        if (drag == Part.none) return;
        const q = snap(view,p);
        if (drag == Part.move)
        {
            bounds = previous;
            nudge(view.page,cast(int)(q.x-anchor.x),cast(int)(q.y-anchor.y),false);
            return;
        }
        const left = q.x < anchor.x ? q.x : anchor.x;
        const topEdge = q.y < anchor.y ? q.y : anchor.y;
        const right = q.x > anchor.x ? q.x : anchor.x;
        const bottomEdge = q.y > anchor.y ? q.y : anchor.y;
        bounds = PageRegion(cast(int)left,cast(int)topEdge,cast(int)(right-left),cast(int)(bottomEdge-topEdge));
    }

    void finish(bool revert)
    {
        if (drag != Part.none && (revert || !ready())) bounds = previous;
        drag = Part.none;
    }

    void nudge(Page page, int dx, int dy, bool resize)
    {
        if (!ready()) return;
        if (resize)
        {
            bounds.width = cast(int)clamp(bounds.width+dx,1,page.width-bounds.x);
            bounds.height = cast(int)clamp(bounds.height+dy,1,page.height-bounds.y);
        }
        else
        {
            bounds.x = cast(int)clamp(bounds.x+dx,0,page.width-bounds.width);
            bounds.y = cast(int)clamp(bounds.y+dy,0,page.height-bounds.height);
        }
    }
}

// The overview uses its own page transform, independent of the edit zoom.
// The same bounds drive the bitmap, the locator and pointer input.
struct Navigator
{
    Box card, paper;
    View mini;

    bool visible() const { return mini.width > 0; }

    bool contains(Point p) const
    {
        return visible() && p.x >= card.left && p.x < card.right &&
            p.y >= card.top && p.y < card.bottom;
    }

    bool closeAt(Point p) const
    {
        return contains(p) && p.x >= card.right-30 && p.y < card.top+30;
    }

    bool surface(Point p) const
    {
        return contains(p) && p.y >= card.top+30;
    }

    Point position(Point p) const
    {
        const d = mini.document(Point(p.x-paper.left,p.y-paper.top));
        return Point(clamp(d.x,0,mini.page.width),clamp(d.y,0,mini.page.height));
    }

    Box locator(ref const View view) const
    {
        const a = mini.screen(view.document(Point(0,view.top)));
        const b = mini.screen(view.document(Point(view.width,view.top+view.height)));
        return Box(paper.left+cast(float)clamp(a.x,0,mini.width),
                   paper.top+cast(float)clamp(a.y,0,mini.height),
                   paper.left+cast(float)clamp(b.x,0,mini.width),
                   paper.top+cast(float)clamp(b.y,0,mini.height));
    }
}

// The labels may fan out when two lines are close. Only the labels move.
// The colored rules still land at the exact requested percentages.
struct LandmarkLayout
{
    Box[Landmarks.count] tags;
    float[Landmarks.count] y;
    bool[Landmarks.count] shown;

    int hit(Point p) const
    {
        foreach (i,b; tags)
            if (shown[i] && p.x >= b.left && p.x < b.right && p.y >= b.top && p.y < b.bottom)
                return cast(int)i;
        return -1;
    }
}

enum PoseAction { none, undo, redo, reset, fit, pivot, pins, head, save, trace, hide, side, cap, applyBend, feet, plant, lift, smaller, dimension, larger,
                  palms, forms, ribs, pelvis, camera, less, setting, more, clearForms,
                  highView, levelView, lowView, backForms,
                  front, headTilt, headTurn, headPitch, headLevel, headSpacing, headLess, headValue, headMore, headFace, headRemove,
                  faceNose, faceMouth, faceWidth, faceEars, faceHeight,
                  palmDone, palmLeft, palmRight, palmAngle, palmWidth, palmLength, palmWrist,
                  palmLess, palmValue, palmMore, palmBases, palmTips, palmRemove, palmDetail, quickThumb,
                  contact, cardTab, shoeTab, depthTab, rollTab, contactSide, contactLess, contactField, contactMore, neutral,
                  bindLimb, bindApply, bindMode, bindBand, bindCompare, bindSave, bindOpen }

struct Workspace
{
    PoseEditor pose;
    PoseAction posePressed;
    // One temporary binding per Pose session. Keep the original in
    // Editor until Apply. Neither rendering nor guide Undo writes ink.
    private Block boundMemory;
    private Members boundMembers;
    private ulong boundRevision;
    private int boundJoint = -1;
    private Page boundPage;
    private Point bindRoot, bindTip;
    private JointPoint shownRoot, shownTip;
    private LimbWarp shownMap;
    LimbMode limbMode;
    int limbBand = 50;
    bool showRest;

    bool captureLimb(out LimbReference frame) const
    {
        if (!currentBinding()) return false;
        frame = LimbReference(boundJoint,limbMode,limbBand,bindRoot,bindTip,boundMembers);
        return true;
    }

    bool recallLimb(ref const LimbReference frame)
    {
        if (!pose.editing || pose.dragging || binding || contactPanel || adjustingForms ||
            adjustingHead || adjustingPalms || !pivotJoint(frame.joint) || !limbScope(editor.scene(),frame.parts))
            return false;
        LimbWarp check;
        if (!check.configure(editor.layers.page,frame.root,frame.tip,frame.root,frame.tip,frame.mode,frame.transition))
            return false;
        int[maxCurves] selected = void, prior = void;
        int count, old;
        foreach (i; 0 .. editor.count)
        {
            if (frame.parts.has(i)) selected[count++] = i;
            if (editor.selectedAt(i)) prior[old++] = i;
        }
        const original = pose.selected, primary = editor.selected;
        pose.selected = frame.joint;
        if (!editor.selectRows(selected[0..count]) || !beginBinding())
        {
            pose.selected = original;
            editor.selectRows(prior[0..old],primary);
            return false;
        }
        bindRoot = frame.root;
        bindTip = frame.tip;
        limbMode = frame.mode;
        limbBand = frame.transition;
        previewBinding();
        return true;
    }

    void limbAction(PoseAction a, bool reverse)
    {
        if (!binding) return;
        if (a == PoseAction.bindCompare) showRest = !showRest;
        else
        {
            showRest = false;
            if (a == PoseAction.bindMode) limbMode = cast(LimbMode)((limbMode+(reverse ? 2 : 1))%3);
            else if (a == PoseAction.bindBand) limbBand = (limbBand+(reverse ? 80 : 0))%100+10;
        }
        previewBinding();
    }


    private bool boundReady;
    private wstring bindStatus;
    private wstring bindHelp;

    bool binding() const { return boundJoint >= 0; }

    void releaseBinding()
    {
        boundMemory.free();
        boundJoint = -1;
        boundReady = false;
        bindStatus = bindHelp = null;
    }

    bool beginBinding()
    {
        if (!pose.editing || pose.dragging || binding || editor.busy() || editor.plotting() ||
            contactPanel || adjustingPalms || adjustingForms || adjustingHead) return false;
        bindHelp = null;
        const j = pose.selected;
        if (j < Joint.leftElbow || j >= jointCount || !pivotJoint(j))
        {
            bindHelp = "Select a wrist, elbow, knee or ankle"w;
            report = bindHelp;
            return false;
        }
        if (!editor.selectionCount)
        {
            bindHelp = "Select artwork before entering Pose"w;
            report = bindHelp;
            return false;
        }
        if (!limbScope(editor.scene(),editor.selectedMask()))
        {
            bindHelp = "Select all linked rows and check locks"w;
            report = bindHelp;
            return false;
        }
        boundPage = editor.layers.page;
        bindRoot = pose.pose.joints[j-1].pixels(boundPage);
        bindTip = pose.pose.joints[j].pixels(boundPage);
        if (length(minus(bindTip,bindRoot)) < 0.01)
        {
            bindHelp = "Separate the two joints first"w;
            report = bindHelp;
            return false;
        }
        if (!boundMemory.allocate(editor.count*Stroke.sizeof))
        {
            bindHelp = "Insufficient memory for preview"w;
            report = bindHelp;
            return false;
        }
        limbMode = LimbMode.rigid;
        limbBand = 50;
        showRest = false;
        boundJoint = j;
        boundRevision = editor.revision;
        boundMembers = editor.selectedMask();
        auto rows = (cast(Stroke*)boundMemory.bytes.ptr)[0..editor.count];
        rows[] = editor.scene()[];
        report = null;
        bindStatus = "Move the limb to preview"w;
        bindHelp = null;
        return true;
    }

    private bool currentBinding() const
    {
        return binding && pose.editing && editor.revision == boundRevision && editor.layers.page == boundPage &&
               editor.count*Stroke.sizeof == boundMemory.bytes.length && editor.selectedMask() == boundMembers &&
               !editor.busy() && !editor.plotting();
    }

    void previewBinding()
    {
        if (!binding) return;
        boundReady = false;
        if (!currentBinding()) { bindStatus = "Selection changed. Cancel and bind again."w; return; }
        shownRoot = pose.pose.joints[boundJoint-1];
        shownTip = pose.pose.joints[boundJoint];
        if (!shownMap.configure(boundPage,bindRoot,bindTip,shownRoot.pixels(boundPage),shownTip.pixels(boundPage),limbMode,limbBand))
        { bindStatus = "Check reach or angle"w; return; }
        if (shownMap.rigid.cosine == 1 && !shownMap.rigid.sine && shownMap.rigid.offset == Point.init &&
            (limbMode == LimbMode.rigid || shownMap.scale == 1))
        { bindStatus = "Move the limb to preview"w; return; }
        auto rows = (cast(Stroke*)boundMemory.bytes.ptr)[0..editor.count];
        bool difference;
        foreach (i, ref item; editor.scene()) if (boundMembers.has(cast(int)i))
        {
            if (!item.editable() || !shownMap.apply(item,rows[i]))
            { bindStatus = "Blocked. Check page edges and locks."w; return; }
            if (rows[i] != item) difference = true;
        }
        boundReady = difference && !pose.rejected;
        bindStatus = pose.rejected ? "Blocked by the pose"w : !difference ? "Move the limb to preview"w :
                     "Preview    /    Shift + Enter to apply"w;
    }

    bool bindingReady() const
    {
        return boundReady && !showRest && currentBinding() && !pose.rejected &&
               pose.pose.joints[boundJoint-1] == shownRoot && pose.pose.joints[boundJoint] == shownTip;
    }

    const(Stroke)[] bindingScene() const
    {
        return bindingReady ? (cast(const(Stroke)*)boundMemory.bytes.ptr)[0..editor.count] : editor.scene();
    }

    bool applyBinding()
    {
        if (!bindingReady || pose.dragging || dragging) return false;
        if (!editor.changeLimb(shownMap) || editor.revision == boundRevision)
        {
            bindStatus = "Drawing unchanged. Check Undo memory."w;
            return false;
        }
        endPose(true);
        report = "Limb applied   /   Ctrl + Z undoes the drawing edit"w;
        return true;
    }

    bool contactPanel;
    int contactSide, contactField;
    bool needsContactGuide() const
    {
        return contactField < 4 ? !pose.pose.palms.bases.fingers.thumbs.shape.present : !pose.pose.ground.present;
    }

    int contactValue() const
    {
        if (contactField < 4)
            return pose.pose.palms.bases.fingers.thumbs.shape.grip.settings[contactSide][contactField];
        if (contactField < 8) return pose.pose.ground.shoes.settings[contactSide][contactField-4];
        return pose.pose.ground.roll(contactSide,view.page);
    }

    void contactAction(PoseAction a, bool big)
    {
        report = null;
        if (a == PoseAction.contact)
        {
            contactPanel = !contactPanel;
            if (contactPanel)
            {
                if (adjustingPalms) contactSide = palmSide;
                else if (footSelected) contactSide = (pose.selected-jointCount)/2;
                formPanel = headPanel = palmPanel = false;
                contactField = !footSelected && pose.pose.palms.bases.fingers.thumbs.shape.present ? 0 : 4;
            }
            return;
        }
        if (!contactPanel) return;
        if (a == PoseAction.contactSide) contactSide = 1-contactSide;
        else if (a == PoseAction.contactField) contactField = (contactField+(big ? 8 : 1))%9;
        else if (a >= PoseAction.cardTab && a <= PoseAction.rollTab)
            contactField = a == PoseAction.cardTab ? 0 : a == PoseAction.shoeTab ? 4 : a == PoseAction.depthTab ? 7 : 8;
        else if (a == PoseAction.contactLess || a == PoseAction.contactMore || a == PoseAction.neutral)
        {
            if (needsContactGuide)
            {
                if (a != PoseAction.neutral) { report = "Choose Add first"w; return; }
                if (contactField < 4)
                {
                    auto hands = pose.pose.palms;
                    hands.present = hands.bases.present = hands.bases.fingers.present = hands.bases.fingers.thumbs.present = true;
                    hands.enableShape();
                    pose.setPalms(hands);
                }
                else pose.feet(FootAction.add,view.page);
                return;
            }
            const field = contactField;
            const old = contactValue();
            const increase = a == PoseAction.contactMore;
            int value = old + (increase ? 1 : -1)*(big && field ? 10 : 1);
            if (field == 4 && increase && !old) value = 52;
            if (field == 4 && value < 20) value = 0;
            if (value > contactMax[field]) value = contactMax[field];
            if (value < contactMin[field]) value = contactMin[field];
            ContactEdit edit;
            if (a == PoseAction.neutral && field < 4)
                foreach (i,n; CardGrip.init.settings[0]) edit.put(cast(int)i,n);
            else if (a == PoseAction.neutral && field < 7)
                foreach (i; 0 .. 3) edit.put(4+i,Shoes.init.settings[0][i]);
            else edit.put(field,a == PoseAction.neutral ? 0 : value);
            if (!pose.contacts(contactSide,edit)) report = field == 8 ? "Check pins and reach"w : "Check page limits"w;
        }
    }


    bool startPose()
    {
        if (preview || region.active || mirroring || picking() || dragging || movingLandmark >= 0 ||
            editor.busy() || editor.plotting() || correctionId ||
            !pose.begin(view.page,figures,landmarks)) return false;
        editing = view;
        view.resize(windowWidth,view.height+header+footer+extra()-ExportRegion.top-ExportRegion.bottom,
                    ExportRegion.top,view.pixelRatio);
        view.fit();
        focus = Action.none;
        posePressed = PoseAction.none;
        contactPanel = formPanel = headPanel = palmPanel = basePanel = tipPanel = false;
        space = false;
        report = null;
        return true;
    }

    void endPose(bool trace)
    {
        if (!pose.editing) return;
        releaseBinding();
        pose.close(trace);
        view = editing;
        space = false;
        posePressed = PoseAction.none;
        report = trace ? "Pose behind ink   /   Ctrl + Shift + F9 to edit   /   Ctrl + F8 to save guides"w :
                         "Pose hidden   /   Ctrl + Shift + F9 to resume"w;
    }

    bool tracePose() const
    {
        return pose.visible && pose.pose.present && !pose.editing && !preview &&
               !region.active && !picking() && !mirroring && !comparing;
    }

    bool palmPanel, basePanel, tipPanel, spreadField, bendPanel, farField, thumbPanel;
    bool shapePanel, shapeWidths, shapeAxes;
    int shapeField;
    bool adjustingShape() const { return adjustingPalms && !basePanel && shapePanel && pose.pose.palms.bases.fingers.thumbs.shape.present; }
    int shapeSlot() const { return shapeField+(shapeWidths ? 4 : 0); }
    int palmSide, palmField, baseField, thumbField;
    bool adjustingPalms() const { return palmPanel && pose.pose.palms.present; }

    bool adjustingBases() const { return adjustingPalms && basePanel && pose.pose.palms.bases.present; }

    bool adjustingTips() const { return adjustingBases && tipPanel && pose.pose.palms.bases.fingers.present; }
    bool adjustingBends() const { return adjustingTips && bendPanel && pose.pose.palms.bases.fingers.bends.present; }
    bool adjustingThumb() const { return adjustingBases && thumbPanel && pose.pose.palms.bases.fingers.thumbs.present; }
    PoseAction lastPalmButton() const { return !adjustingThumb && !adjustingBends ? PoseAction.palmDetail : PoseAction.palmRemove; }
    bool secondTipField() const { return adjustingBends ? farField : spreadField; }
    int tipField() const { return baseField+(secondTipField ? fingerCount : 0); }

    int palmLimit(bool high) const
    {
        if (adjustingShape) return high ? shapeMax[shapeSlot] : shapeMin[shapeSlot];
        if (adjustingThumb) return high ? thumbMax[thumbField] : thumbMin[thumbField];
        if (adjustingBends) return high ? fingerBendMax[tipField] : fingerBendMin[tipField];
        if (adjustingTips) return high ? fingerMax[tipField] : fingerMin[tipField];
        if (!adjustingBases) return high ? palmMax[palmField] : palmMin[palmField];
        const positions = &pose.pose.palms.bases;
        return high ? positions.maximum(palmSide,baseField) : positions.minimum(palmSide,baseField);
    }

    int palmSetting() const
    {
        if (adjustingShape) return pose.pose.palms.bases.fingers.thumbs.shape.settings[palmSide][shapeSlot];
        if (adjustingThumb) return pose.pose.palms.bases.fingers.thumbs.settings[palmSide][thumbField];
        if (adjustingBends) return pose.pose.palms.bases.fingers.bends.settings[palmSide][tipField];
        if (adjustingTips) return pose.pose.palms.bases.fingers.settings[palmSide][tipField];
        return adjustingBases ? pose.pose.palms.bases.settings[palmSide][baseField] :
                                pose.pose.palms.settings[palmSide][palmField];
    }

    // Stop a ten-unit step at the first contact, including when a palm
    // or a base change would make existing finger segments intersect.
    bool palmStep(ref PalmGuides next, bool more, bool big) const
    {
        ref n = adjustingShape ? next.bases.fingers.thumbs.shape.settings[palmSide][shapeSlot] :
                adjustingThumb ? next.bases.fingers.thumbs.settings[palmSide][thumbField] :
                adjustingBends ? next.bases.fingers.bends.settings[palmSide][tipField] :
                adjustingTips ? next.bases.fingers.settings[palmSide][tipField] :
                adjustingBases ? next.bases.settings[palmSide][baseField] : next.settings[palmSide][palmField];
        const start = n;
        const limit = palmLimit(more);
        const delta = more ? 1 : -1;
        foreach (step; 0 .. (big ? 10 : 1))
        {
            if (n == limit) break;
            n += delta;
            if (next.bases.fingers.present && !next.bases.fingers.ordered(palmSide,
                next.settings[palmSide][PalmField.width],next.settings[palmSide][PalmField.length],
                next.bases.settings[palmSide]))
            {
                n -= delta;
                break;
            }
        }
        return n != start;
    }

    void palmAction(PoseAction a, bool big)
    {
        if (!canPose(a)) return;
        auto next = pose.pose.palms;
        if (a == PoseAction.palmDone && adjustingShape) { shapePanel = false; return; }
        if (a == PoseAction.palmDone && adjustingThumb) { thumbPanel = false; return; }
        if (a == PoseAction.palmDone && adjustingBends) { bendPanel = false; return; }
        if (a == PoseAction.palmDone && adjustingTips) { tipPanel = false; return; }
        if (a == PoseAction.palmDone && adjustingBases) { basePanel = false; return; }
        if (a == PoseAction.palms || a == PoseAction.palmDone)
        {
            if (adjustingPalms) { palmPanel = false; return; }
            if (!next.present)
            {
                next.present = true;
                if (!pose.setPalms(next)) return;
                palmField = 0;
            }
            if (pose.selected == Joint.leftWrist || pose.selected == Joint.rightWrist)
                palmSide = pose.selected == Joint.rightWrist ? 1 : 0;
            headPanel = formPanel = basePanel = tipPanel = thumbPanel = shapePanel = false;
            palmPanel = true;
            return;
        }
        if (adjustingShape)
        {
            if (a == PoseAction.palmDetail) { shapeAxes = !shapeAxes; return; }
            if (a == PoseAction.palmRemove)
            {
                next.bases.fingers.thumbs.shape = HandShape.init;
                if (pose.setPalms(next)) shapePanel = false;
                return;
            }
            if (a == PoseAction.palmBases || a == PoseAction.palmTips)
            {
                shapeWidths = a == PoseAction.palmTips;
                return;
            }
        }
        if (a == PoseAction.palmDetail && !adjustingBases)
        {
            next.bases.present = next.bases.fingers.present = next.bases.fingers.thumbs.present = true;
            next.enableShape();
            if (!pose.setPalms(next)) return;
            basePanel = tipPanel = bendPanel = thumbPanel = shapeWidths = shapeAxes = false;
            shapeField = 0;
            shapePanel = true;
            return;
        }
        if (a == PoseAction.quickThumb || (a == PoseAction.palmDetail && !adjustingTips))
        {
            if (adjustingThumb) { thumbPanel = false; return; }
            next.bases.present = next.bases.fingers.present = next.bases.fingers.thumbs.present = true;
            if (!pose.setPalms(next)) return;
            shapePanel = false;
            basePanel = thumbPanel = true;
            tipPanel = bendPanel = false;
            thumbField = 0;
            return;
        }
        if (adjustingThumb)
        {
            if (a == PoseAction.palmRemove)
            {
                next.bases.fingers.thumbs = ThumbGuides.init;
                if (pose.setPalms(next)) thumbPanel = false;
                return;
            }
            if (a == PoseAction.palmBases || a == PoseAction.palmTips)
            {
                next.bases.fingers.thumbs.settings[palmSide][4] = a == PoseAction.palmTips;
                pose.setPalms(next);
                return;
            }
        }
        if (a == PoseAction.palmDetail)
        {
            if (adjustingBends) { bendPanel = false; return; }
            next.bases.fingers.bends.present = true;
            if (!pose.setPalms(next)) return;
            bendPanel = true;
            farField = false;
            return;
        }
        if (adjustingTips && (a == PoseAction.palmBases || a == PoseAction.palmTips))
        {
            if (adjustingBends) farField = a == PoseAction.palmTips;
            else spreadField = a == PoseAction.palmTips;
            return;
        }
        if (a == PoseAction.palmTips)
        {
            next.bases.present = next.bases.fingers.present = true;
            if (!pose.setPalms(next)) return;
            if (!adjustingBases) baseField = 0;
            basePanel = tipPanel = true;
            shapePanel = thumbPanel = bendPanel = spreadField = false;
            return;
        }
        if (a == PoseAction.palmBases)
        {
            if (adjustingBases)
            {
                next.bases.settings[palmSide][fingerCount] ^= 1;
                pose.setPalms(next);
            }
            else
            {
                next.bases.present = true;
                if (!pose.setPalms(next)) return;
                baseField = 0;
                shapePanel = thumbPanel = tipPanel = false;
                basePanel = true;
            }
            return;
        }
        if (a == PoseAction.palmRemove)
        {
            if (adjustingBends)
            {
                next.bases.fingers.bends = FingerBends.init;
                if (pose.setPalms(next)) bendPanel = false;
                return;
            }
            if (adjustingTips)
            {
                next.bases.fingers = FingerGuides.init;
                if (pose.setPalms(next)) tipPanel = false;
                return;
            }
            if (adjustingBases)
            {
                next.bases = FingerBases.init;
                if (pose.setPalms(next)) basePanel = false;
                return;
            }
            const off = PalmGuides.init;
            if (pose.setPalms(off)) palmPanel = false;
            return;
        }
        if (a == PoseAction.palmLeft || a == PoseAction.palmRight)
        {
            palmSide = a == PoseAction.palmRight ? 1 : 0;
            pose.selected = palmSide ? Joint.rightWrist : Joint.leftWrist;
            return;
        }
        // All hand rows share the same four field slots and adjustment controls.
        ref field = adjustingShape ? shapeField : adjustingThumb ? thumbField : adjustingBases ? baseField : palmField;
        if (a >= PoseAction.palmAngle && a <= PoseAction.palmWrist)
        {
            field = a-PoseAction.palmAngle;
            return;
        }
        if (a == PoseAction.palmValue)
        {
            static assert(palmCount == fingerCount);
            field = (field+(big ? palmCount-1 : 1))%palmCount;
            return;
        }
        if (palmStep(next,a == PoseAction.palmMore,big)) pose.setPalms(next);
    }

    bool headPanel;
    int headField;
    bool adjustingHead() const { return headPanel && pose.pose.headGuide.present; }

    bool featurePanel;
    int featureField;
    bool adjustingFeatures() const { return adjustingHead && featurePanel && pose.pose.headGuide.features.present; }

    PoseAction headSlot(PoseAction a) const
    {
        if (adjustingFeatures && a >= PoseAction.front && a <= PoseAction.headSpacing)
            return a == PoseAction.headSpacing ? PoseAction.none :
                cast(PoseAction)(a-PoseAction.front+PoseAction.faceNose);
        return a;
    }

    private void featureAction(PoseAction a, bool big)
    {
        auto next = pose.pose.headGuide;
        if (a == PoseAction.headFace) { featurePanel = false; return; }
        if (a == PoseAction.headRemove)
        {
            next.features = FaceMarks.init;
            if (pose.setHead(next)) featurePanel = false;
            return;
        }
        if (a >= PoseAction.faceNose)
        {
            featureField = a-PoseAction.faceNose;
            return;
        }
        if (a == PoseAction.headValue)
        {
            featureField = (featureField+(big ? featureCount-1 : 1))%featureCount;
            return;
        }
        const lo = next.features.minimum(featureField,next.settings[HeadField.eyeLevel]);
        const hi = next.features.maximum(featureField);
        ref n = next.features.settings[featureField];
        n += (a == PoseAction.headLess ? -1 : 1)*(big ? 10 : 1);
        if (n < lo) n = lo;
        if (n > hi) n = hi;
        pose.setHead(next);
    }

    void headAction(PoseAction a, bool big)
    {
        if (!canPose(a)) return;
        auto next = pose.pose.headGuide;
        if (a == PoseAction.head)
        {
            if (adjustingHead) { headPanel = false; return; }
            if (!next.present)
            {
                next.present = true;
                if (!pose.setHead(next)) return;
                headField = 0;
            }
            formPanel = palmPanel = false;
            headPanel = true;
            featurePanel = false;
            return;
        }
        if (adjustingFeatures) { featureAction(a,big); return; }
        if (a == PoseAction.headFace)
        {
            if (!next.features.present)
            {
                next.features.present = true;
                if (!pose.setHead(next)) return;
                featureField = 0;
            }
            featurePanel = true;
            return;
        }
        if (a == PoseAction.headRemove)
        {
            const off = HeadGuide.init;
            if (pose.setHead(off)) headPanel = false;
            return;
        }
        if (a == PoseAction.front)
        {
            next.settings[HeadField.tilt] = next.settings[HeadField.turn] = next.settings[HeadField.pitch] = 0;
        }
        else if (a >= PoseAction.headTilt && a <= PoseAction.headSpacing)
        {
            headField = a-PoseAction.headTilt;
            return;
        }
        else if (a == PoseAction.headValue)
        {
            headField = (headField+(big ? headCount-1 : 1))%headCount;
            return;
        }
        else
        {
            ref n = next.settings[headField];
            n += (a == PoseAction.headLess ? -1 : 1)*(big ? 10 : 1);
            if (n < headMin[headField]) n = headMin[headField];
            if (n > next.maximum(headField)) n = next.maximum(headField);
        }
        pose.setHead(next);
    }

    bool formPanel;
    int formPart, formField;
    bool adjustingForms() const { return formPanel && pose.pose.forms.present; }

    bool viewPanel, strengthField;
    bool adjustingView() const { return adjustingForms && viewPanel; }

    PoseAction formSlot(PoseAction a) const
    {
        if (!adjustingView) return a;
        if (a == PoseAction.clearForms) return PoseAction.backForms;
        if (a >= PoseAction.ribs && a <= PoseAction.camera)
            return cast(PoseAction)(a-PoseAction.ribs+PoseAction.highView);
        return a;
    }

    private void viewAction(PoseAction a, bool big)
    {
        if (a == PoseAction.backForms) { viewPanel = false; return; }
        if (a == PoseAction.setting) { strengthField = !strengthField; return; }
        auto next = pose.pose.forms;
        if (a >= PoseAction.highView && a <= PoseAction.lowView)
        {
            next.view = FormView(a == PoseAction.highView ? 30 : a == PoseAction.lowView ? -30 : 0,60);
            strengthField = false;
        }
        else
        {
            const step = (a == PoseAction.less ? -1 : 1)*(big ? 10 : 5);
            if (strengthField) next.view.perspective = cast(int)clamp(next.view.perspective+step,0,100);
            else next.view.pitch = cast(int)clamp(next.view.pitch+step,-60,60);
        }
        pose.setForms(next);
    }

    void formAction(PoseAction a, bool big)
    {
        if (!canPose(a)) return;
        auto next = pose.pose.forms;
        if (a == PoseAction.forms)
        {
            if (adjustingForms) { formPanel = false; return; }
            if (!next.present)
            {
                next.present = true;
                if (!pose.setForms(next)) return;
                formPart = formField = 0;
            }
            headPanel = palmPanel = false;
            formPanel = true;
            viewPanel = false;
            return;
        }
        if (adjustingView) { viewAction(a,big); return; }
        if (a == PoseAction.camera) { viewPanel = true; strengthField = false; return; }
        if (a == PoseAction.clearForms)
        {
            const off = BodyForms.init;
            if (pose.setForms(off)) formPanel = false;
            return;
        }
        if (a == PoseAction.ribs || a == PoseAction.pelvis)
        {
            formPart = a == PoseAction.ribs ? 0 : 1;
            return;
        }
        if (a == PoseAction.setting)
        {
            formField = (formField+(big ? fieldCount-1 : 1))%fieldCount;
            return;
        }
        ref n = next.settings[formPart][formField];
        n += (a == PoseAction.less ? -1 : 1)*(big ? 10 : 5);
        if (n < formMin[formField]) n = formMin[formField];
        if (n > formMax[formField]) n = formMax[formField];
        pose.setForms(next);
    }

    bool footSelected() const
    {
        return pose.pose.ground.present && pose.selected >= jointCount && pose.selected < floorHandle;
    }

    // The spine selection doubles as the measurement selector. No mode or
    // extra layout state is needed, and Tab still reaches every control.
    int bodyMeasure() const
    {
        if (pose.selected == Joint.pelvis) return Measure.hips;
        if (pose.selected == Joint.neck) return Measure.shoulders;
        if (pose.selected == Joint.waist || pose.selected == Joint.head) return Measure.torso;
        return -1;
    }

    void sizeAction(PoseAction a, bool big)
    {
        if (!canPose(a)) return;
        const axis = bodyMeasure;
        if (a == PoseAction.dimension)
        {
            pose.selected = axis == Measure.shoulders ? Joint.waist :
                            axis == Measure.torso ? Joint.pelvis : Joint.neck;
            return;
        }
        double[measureCount] targets = 0;
        targets[axis] = pose.pose.measure(axis,view.page) + (a == PoseAction.larger ? 1 : -1)*(big ? 10 : 1);
        if (targets[axis] < 1 || !pose.proportions(view.page,targets))
            report = "Check axis length, knee limits and page edges"w;
    }

    bool canPose(PoseAction a) const
    {
        if (!pose.editing || pose.dragging || dragging) return false;
        if (a == PoseAction.bindLimb) return !contactPanel && !adjustingForms && !adjustingPalms && !adjustingHead;
        if (a == PoseAction.bindApply) return bindingReady;
        if (a == PoseAction.bindOpen) return !binding && !contactPanel && !adjustingForms && !adjustingPalms && !adjustingHead;
        if (a >= PoseAction.bindMode) return binding && (a != PoseAction.bindBand || limbMode == LimbMode.bend);
        if (binding && (a >= PoseAction.side || a == PoseAction.head || a == PoseAction.trace ||
                        a == PoseAction.reset || a == PoseAction.save)) return false;
        if (a >= PoseAction.contact) return a == PoseAction.contact || contactPanel;
        if (contactPanel && (a >= PoseAction.side || a == PoseAction.head)) return false;
        if (a >= PoseAction.palmDone)
        {
            if (!adjustingPalms) return false;
            if (a == PoseAction.quickThumb) return !adjustingTips;
            if (a == PoseAction.palmDetail) return true;
            if (adjustingThumb && thumbField >= 2 && pose.pose.palms.bases.fingers.thumbs.settings[palmSide][4] &&
                (a == PoseAction.palmLess || a == PoseAction.palmMore)) return false;
            if (a == PoseAction.palmLess || a == PoseAction.palmMore)
            {
                PalmGuides next = pose.pose.palms;
                return palmStep(next,a == PoseAction.palmMore,false);
            }
            return true;
        }
        if (a == PoseAction.palms) return true;
        if (adjustingPalms && a >= PoseAction.side) return false;
        if (a >= PoseAction.front)
        {
            if (!adjustingHead) return false;
            const head = &pose.pose.headGuide;
            if (adjustingFeatures)
            {
                if (a <= PoseAction.headSpacing) return false;
                const n = head.features.settings[featureField];
                if (a == PoseAction.headLess) return n > head.features.minimum(featureField,head.settings[HeadField.eyeLevel]);
                if (a == PoseAction.headMore) return n < head.features.maximum(featureField);
                return true;
            }
            if (a >= PoseAction.faceNose) return false;
            const n = head.settings[headField];
            if (a == PoseAction.headLess) return n > headMin[headField];
            if (a == PoseAction.headMore) return n < head.maximum(headField);
            return true;
        }
        if (a >= PoseAction.side && adjustingHead) return false;
        if (a == PoseAction.forms) return true;
        if (a > PoseAction.forms)
        {
            if (!adjustingForms) return false;
            if (adjustingView)
            {
                if (a >= PoseAction.highView || a == PoseAction.setting) return true;
                const f = pose.pose.forms.view;
                if (a == PoseAction.less) return strengthField ? f.perspective > 0 : f.pitch > -60;
                if (a == PoseAction.more) return strengthField ? f.perspective < 100 : f.pitch < 60;
                return false;
            }
            if (a >= PoseAction.highView) return false;
            const n = pose.pose.forms.settings[formPart][formField];
            if (a == PoseAction.less) return n > formMin[formField];
            if (a == PoseAction.more) return n < formMax[formField];
            return true;
        }
        if (a >= PoseAction.side && adjustingForms) return false;
        if (a >= PoseAction.smaller) return a == PoseAction.dimension || bodyMeasure >= 0;
        if (a == PoseAction.feet) return true;
        if (a == PoseAction.plant || a == PoseAction.lift) return footSelected;
        if (a >= PoseAction.side)
        {
            const limb = limbOf(pose.selected);
            return limb >= 0 && (a != PoseAction.applyBend || pose.bend(limb).side);
        }
        if (a == PoseAction.undo) return pose.undoCount() > 0;
        if (a == PoseAction.redo) return pose.redoCount() > 0;
        return a != PoseAction.none;
    }

    void footAction(PoseAction a)
    {
        if (!canPose(a)) return;
        const right = pose.selected >= jointCount+2;
        const op = a == PoseAction.feet ? (pose.pose.ground.present ? FootAction.remove : FootAction.add) :
                  a == PoseAction.plant ? (right ? FootAction.plantRight : FootAction.plantLeft) :
                  right ? FootAction.liftRight : FootAction.liftLeft;
        if (!pose.feet(op,view.page)) report = "Check floor height, sole direction and page edges"w;
    }

    Box poseButton(PoseAction a) const
    {
        if (a >= PoseAction.side)
        {
            const y = cast(float)(view.top+view.height);
            if (a == PoseAction.bindOpen) return Box(240,y+5,282,y+35);
            if (a == PoseAction.bindLimb) return binding ? Box(6,y+5,72,y+35) : Box(195,y+5,236,y+35);
            if (a == PoseAction.bindApply) return Box(windowWidth-80,y+5,windowWidth-6,y+35);
            if (a >= PoseAction.bindMode)
            {
                const x = 76+64*(a-PoseAction.bindMode);
                return Box(x,y+5,x+60,y+35);
            }
            if (a >= PoseAction.contact)
            {
                if (!contactPanel) return Box(139,y+5,192,y+35);
                static immutable float[11] edges = [0,54,106,158,218,264,321,361,505,545,608];
                const index = a-PoseAction.contact;
                const scale = clamp((windowWidth-8)/608.0,1.0,1.26);
                const x = (cast(float)windowWidth-608*scale)/2;
                return Box(cast(float)(x+edges[index]*scale+2),y+5,cast(float)(x+edges[index+1]*scale-2),y+35);
            }
            if (a >= PoseAction.palmDone)
            {
                static immutable float[14] normal = [0,42,84,126,171,221,263,305,347,397,439,492,547,608];
                static immutable float[15] extra = [0,42,70,98,141,191,229,267,305,357,395,448,501,557,608];
                const compact = lastPalmButton == PoseAction.palmDetail;
                if (a == PoseAction.quickThumb || (!compact && a == PoseAction.palmDetail)) return Box.init;
                static immutable float[15] main = [0,42,84,126,168,210,254,296,338,382,424,466,508,562,608];
                const edges = compact ? (adjustingBases ? extra[] : main[]) : normal[];
                const index = a-PoseAction.palmDone;
                const scale = compact ? clamp((windowWidth-8)/608.0,1.0,1.24) : 1.0;
                const x = (cast(float)windowWidth-608*scale)/2;
                return Box(cast(float)(x+edges[index]*scale+2),y+5,cast(float)(x+edges[index+1]*scale-2),y+35);
            }
            if (a == PoseAction.palms) return Box(71,y+5,135,y+35);
            if (a >= PoseAction.front)
            {
                static immutable float[12] headEdges = [0,54,100,148,201,255,321,363,429,471,527,598];
                static immutable float[11] faceEdges = [0,58,118,172,244,318,360,429,471,527,598];
                const face = adjustingFeatures || a >= PoseAction.faceNose;
                const edges = face ? faceEdges[] : headEdges[];
                const index = a >= PoseAction.faceNose ? a-PoseAction.faceNose :
                              a-PoseAction.front-(face && a >= PoseAction.headLess ? 1 : 0);
                const x = (cast(float)windowWidth-598)/2;
                return Box(x+edges[index]+2,y+5,x+edges[index+1]-2,y+35);
            }
            if (a >= PoseAction.forms)
            {
                // Leave the normal status line and pose controls intact
                // until the artist opens the separate row of form controls.
                const w = cast(float)windowWidth;
                if (a == PoseAction.forms) return Box(8,y+5,adjustingForms ? 84 : 67,y+35);
                if (a == PoseAction.clearForms || a == PoseAction.backForms) return Box(w-92,y+5,w-8,y+35);
                static immutable float[7] edges = [0,78,143,201,245,387,431];
                const index = a >= PoseAction.highView ? a-PoseAction.highView : a-PoseAction.ribs;
                const origin = (w-431)/2-4;
                return Box(origin+edges[index]+2,y+5,origin+edges[index+1]-2,y+35);
            }
            if (a >= PoseAction.smaller)
            {
                const x = cast(float)windowWidth-328;
                const start = a == PoseAction.smaller ? 0 : a == PoseAction.dimension ? 44 : 196;
                const end = a == PoseAction.smaller ? 44 : a == PoseAction.dimension ? 196 : 240;
                return Box(x+start+2,y+5,x+end-2,y+35);
            }
            const slot = a == PoseAction.plant ? 3 : a == PoseAction.lift ? 2 :
                         cast(int)PoseAction.feet+1-cast(int)a;
            const x = cast(float)windowWidth-8-80*slot;
            return Box(x+2,y+5,x+78,y+35);
        }
        enum count = cast(int)PoseAction.hide;
        const unit = cast(float)clamp((windowWidth-148)/count,52,84);
        const x = cast(float)windowWidth-8-unit*(count+1-cast(int)a);
        return Box(x+2,14,x+unit-2,50);
    }

    PoseAction poseHit(Point p) const
    {
        if (!pose.editing) return PoseAction.none;
        if (p.y >= view.top+view.height && !adjustingForms && !adjustingHead && !adjustingPalms)
        {
            if (!contactPanel) foreach (a; [PoseAction.bindLimb,PoseAction.bindOpen,PoseAction.bindApply,PoseAction.bindMode,PoseAction.bindBand,PoseAction.bindCompare,PoseAction.bindSave])
            {
                if (a != PoseAction.bindLimb && binding == (a == PoseAction.bindOpen)) continue;
                const b = poseButton(a);
                if (p.x >= b.left && p.x < b.right && p.y >= b.top && p.y < b.bottom) return a;
            }
            if (binding) return PoseAction.none;
            foreach (k; cast(int)PoseAction.contact .. cast(int)(contactPanel ? PoseAction.neutral : PoseAction.contact)+1)
            {
                const a = cast(PoseAction)k;
                const b = poseButton(a);
                if (p.x >= b.left && p.x < b.right && p.y >= b.top && p.y < b.bottom) return a;
            }
            if (contactPanel) return PoseAction.none;
        }
        const limb = limbOf(pose.selected);
        if (adjustingHead)
            foreach (k; cast(int)PoseAction.front .. cast(int)PoseAction.headRemove+1)
            {
                const a = headSlot(cast(PoseAction)k);
                if (a == PoseAction.none) continue;
                const b = poseButton(a);
                if (p.x >= b.left && p.x < b.right && p.y >= b.top && p.y < b.bottom) return a;
            }
        if (adjustingPalms)
            foreach (k; cast(int)PoseAction.palmDone .. cast(int)lastPalmButton+1)
            {
                const a = cast(PoseAction)k;
                const b = poseButton(a);
                if (p.x >= b.left && p.x < b.right && p.y >= b.top && p.y < b.bottom) return a;
            }
        const last = adjustingHead || adjustingPalms ? PoseAction.hide : PoseAction.clearForms;
        foreach (k; 1 .. cast(int)last+1)
        {
            const a = formSlot(cast(PoseAction)k);
            if (a > PoseAction.forms && !adjustingForms) continue;
            if (a >= PoseAction.side && a < PoseAction.forms && adjustingForms) continue;
            if (a >= PoseAction.smaller && a <= PoseAction.larger && bodyMeasure < 0) continue;
            if ((a == PoseAction.plant || a == PoseAction.lift) && !footSelected) continue;
            if (a >= PoseAction.side && a <= PoseAction.applyBend && limb < 0) continue;
            const b = poseButton(a);
            if (p.x >= b.left && p.x < b.right && p.y >= b.top && p.y < b.bottom) return a;
        }
        return PoseAction.none;
    }

    void bendAction(PoseAction action, bool reverse)
    {
        if (!canPose(action)) return;
        const limb = limbOf(pose.selected);
        if (limb < 0) return;
        auto rule = pose.bend(limb);
        if (action == PoseAction.side)
        {
            const step = reverse ? -1 : 1;
            rule.side = !rule.side ? step : rule.side == step ? -step : 0;
        }
        else if (action == PoseAction.cap) rule.maximum = (rule.maximum+(reverse ? 165 : 15))%180;
        else if (action == PoseAction.applyBend)
        {
            if (!pose.applyBend()) report = "Check reach, page edges and the bend limit"w;
            return;
        }
        else return;
        pose.setBend(limb,rule);
    }

    View view;
    private View editing;
    bool preview;
    bool navigatorOpen, navigating;
    FigureGuides figures;
    bool figuresVisible, landmarksVisible, linkedPointers;
    Landmarks landmarks;
    FaceGuides face;
    bool faceVisible;
    int movingLandmark = -1;
    private double startY = 0;
    private int startPercent;

    bool comparing, compareValues;
    const(Document)* savedReference;
    bool expressionReference;
    uint correctionId;
    private View beforeCorrection;
    private const(wchar)[] referenceName;

    private uint reviewedId;
    private Label changeReport;

    private bool canReview()
    {
        if (preview || region.active || mirroring || picking() || dragging ||
            editor.busy() || editor.plotting() || movingLandmark >= 0) return false;
        if (correctionId)
        {
            report = "Apply or discard the complete proposal"w;
            return false;
        }
        if (expressionReference)
        {
            report = "Use Apply compared expression for layer choices"w;
            return false;
        }
        if (!savedReference)
        {
            report = "Compare a saved drawing with Ctrl + Shift + F11"w;
            return false;
        }
        if (!showReference())
        {
            report = "Widen the window or hide Objects with F3"w;
            return false;
        }
        return true;
    }

    void selectReviewed()
    {
        if (!canReview()) return;
        VersionChanges changes;
        changes.compare(editor.scene(),savedReference.content());
        foreach (ref item; changes.rows[0..changes.count]) if (item.id == reviewedId)
        {
            if (item.current < 0) { report = "Removed in the working drawing"w; return; }
            const s = &editor.strokes[item.current];
            if (!s.editable() || s.maskFor) { report = "This object is protected"w; return; }
            immutable int[1] rows = [item.current];
            if (editor.selectRows(rows[]))
            {
                syncChannel();
                report = "Reviewed object selected"w;
            }
            return;
        }
        report = "Press F12 to review a current change"w;
    }

    void restoreSelectedPaths()
    {
        if (!canReview()) return;
        final switch (editor.restorePaths(savedReference.content(),savedReference.layers.page))
        {
            case PathRestore.restored: report = "Paths restored   /   Ctrl + Z to undo"w; break;
            case PathRestore.same: report = "Selected paths already match"w; break;
            case PathRestore.missing: report = "A selected ID is missing in the saved drawing"w; break;
            case PathRestore.protectedArt: report = "Use visible, unlocked artwork outside masks"w; break;
            case PathRestore.kind: report = "Open and closed paths cannot be exchanged"w; break;
            case PathRestore.bounds: report = "A saved path would extend outside this page"w; break;
            case PathRestore.invalid: report = "Select paths to restore first"w; break;
        }
    }

    void stepChange(bool previous)
    {
        if (!canReview()) return;
        VersionChanges changes;
        changes.compare(editor.scene(),savedReference.content());
        const i = changes.step(reviewedId,previous);
        if (i < 0)
        {
            reviewedId = 0;
            report = savedReference.layers == editor.layers ? "No object changes"w :
                "Objects match   /   Check canvas or layer settings"w;
            return;
        }
        const item = changes.rows[i];
        reviewedId = item.id;
        Bounds area;
        double width = 0;
        void include(ref const Stroke s)
        {
            if (s.invisible()) return;
            const b = boundsOf(s);
            area.includePoint(Point(b.left,b.top));
            area.includePoint(Point(b.right,b.bottom));
            if (s.style.paint.outline && s.style.width > width) width = s.style.width;
        }
        if (item.current >= 0) include(editor.strokes[item.current]);
        if (item.saved >= 0) include(savedReference.items[item.saved]);
        const shown = area.frame(view,width);
        changeReport.count = 0;
        changeReport.number(i+1);
        changeReport.add(" / "w);
        changeReport.number(changes.count);
        final switch (item.kind)
        {
            case ChangeKind.added: changeReport.add("   Added #"w); break;
            case ChangeKind.changed: changeReport.add("   Changed #"w); break;
            case ChangeKind.reordered: changeReport.add("   Reordered #"w); break;
            case ChangeKind.removed: changeReport.add("   Removed #"w); break;
        }
        changeReport.number(item.id);
        if (!shown) changeReport.add("   Hidden"w);
        report = changeReport.text();
    }

    bool wholeReference() const { return compareValues || savedReference !is null; }

    // An unsolicited pane must never replace a comparison or interrupt a gesture.
    bool canShowExpression()
    {
        return !comparing && !savedReference && !layerDrag.moving && movingLandmark < 0 &&
               !editor.plotting() && panelLeft() >= 500 && canCompareDrawing();
    }

    bool canCompareDrawing()
    {
        if (preview || region.active || mirroring || picking() || dragging || editor.busy()) return false;
        if (panelLeft() >= 500) return true;
        report = "Widen the window or hide Objects with F3"w;
        return false;
    }

    bool compareCorrection(const(Document)* drawing, uint ticket, PageRegion area)
    {
        if (!ticket || !area.valid(view.page) || !canShowExpression()) return false;
        beforeCorrection = view;
        if (!compareDrawing(drawing,"Proposed edit"w)) return false;
        correctionId = ticket;
        Bounds(area.x,area.x+area.width,area.y,area.y+area.height).frame(view,0);
        report = "Proposal on right   /   Apply saves one edit   /   Discard leaves the original"w;
        return true;
    }

    private void endCorrection()
    {
        if (!correctionId) return;
        correctionId = 0;
        auto target = (preview || region.active) ? &editing : &view;
        target.center = beforeCorrection.center;
        target.zoom = beforeCorrection.zoom;
        target.fitted = beforeCorrection.fitted;
    }

    bool compareDrawing(const(Document)* drawing, const(wchar)[] name, bool expression = false)
    {
        if (!drawing || !canCompareDrawing()) return false;
        endCorrection();
        reviewedId = 0;
        savedReference = drawing;
        expressionReference = expression;
        referenceName = name;
        compareValues = false;
        comparing = true;
        syncReference();
        report = expression ? "Review on right   /   Apply or Close   /   Ctrl + Z to undo"w :
                              "Saved drawing on right   /   F12 steps through changes"w;
        return true;
    }

    void closeDrawingReference()
    {
        if (!savedReference) return;
        endCorrection();
        savedReference = null;
        expressionReference = false;
        referenceName = null;
        comparing = false;
        syncReference();
        report = "Saved comparison closed"w;
    }
    int pinnedReference = -1;

    // The Objects panel always stays at the right window edge. Preserve room
    // for the active view when a narrow window also has its panel open.
    double panelLeft() const
    {
        return windowWidth - (list.opened ? ObjectList.width : 0);
    }

    bool split() const
    {
        return comparing && (wholeReference() || figures.columns > 1) && panelLeft() >= 500;
    }

    bool showReference() const
    {
        return split() && !preview && !region.active && !pose.editing;
    }

    void syncReference()
    {
        if (!wholeReference() && figures.columns < 2) comparing = false;
        if (!comparing || wholeReference() || pinnedReference >= figures.columns) pinnedReference = -1;
        view.resize(canvasWidth(),view.height,header,view.pixelRatio);
    }

    void toggleReference(bool values = false)
    {
        if (preview || region.active || mirroring || picking() || dragging || editor.busy()) return;
        const opening = !comparing || savedReference !is null || compareValues != values;
        if (opening && !values && figures.columns < 2)
        {
            report = "Choose two or more columns with Shift + F7"w;
            return;
        }
        if (opening && panelLeft() < 500)
        {
            report = "Widen the window or hide Objects with F3"w;
            return;
        }
        endCorrection();
        savedReference = null;
        expressionReference = false;
        referenceName = null;
        comparing = opening;
        compareValues = opening && values;
        syncReference();
        if (comparing && !compareValues && view.fitted)
        {
            const edge = cast(double)view.page.width/figures.columns;
            Bounds(0,edge,0,view.page.height).frame(view,0);
        }
        report = compareValues ? "Shift + F5 swaps color   /   Ctrl + F11 to close"w :
            comparing ? "Compare columns   /   F9 next   /   F11 to close"w : "Reference closed"w;
    }

    int workingColumn() const
    {
        const col = figures.columnAt(view.page,view.center.x);
        return col >= 0 ? col : view.center.x < 0 ? 0 : figures.columns-1;
    }

    int referenceColumn() const
    {
        const working = workingColumn();
        if (wholeReference()) return working;
        if (pinnedReference >= 0 && pinnedReference < figures.columns && pinnedReference != working)
            return pinnedReference;
        return (working+1)%figures.columns;
    }

    bool chooseReference(int index)
    {
        if (wholeReference() || !enabled(Action.reference) || index < -1 || index >= figures.columns ||
            index == workingColumn()) return false;
        pinnedReference = index;
        report = index < 0 ? "Reference follows the next column"w :
            "Reference pinned   /   Shift + F11 to change"w;
        return true;
    }

    View referenceView() const
    {
        View other = view;
        other.width = panelLeft()-view.width;
        if (savedReference) other.page = savedReference.layers.page;
        else if (!compareValues)
            other.center.x += figures.axis(view.page,referenceColumn())-figures.axis(view.page,workingColumn());
        other.fitted = false;
        return other;
    }

    bool matching() const
    {
        return linkedPointers && showFigureGuides() && !mirroring && figures.columns > 1;
    }

    bool showMatches() const
    {
        if (!matching() || !inside || dragging || movingLandmark >= 0 || !view.contains(pointer) ||
            navigator().contains(pointer) || landmarkAt(pointer) >= 0) return false;
        const p = view.document(pointer);
        return p.y >= 0 && p.y < view.page.height && figures.columnAt(view.page,p.x) >= 0;
    }

    void toggleMatches()
    {
        if (figures.columns < 2)
        {
            report = "Choose two or more columns with Shift + F7"w;
            return;
        }
        linkedPointers = !matching();
        if (linkedPointers) figuresVisible = true;
        report = linkedPointers ? "Matching pointers   /   Ctrl + F9 to hide"w : "Matching pointers hidden"w;
    }

    void visitColumn(int index, bool previous = false)
    {
        if (preview || region.active || mirroring || picking() || dragging || editor.busy()) return;
        if (index < 0) index = view.stepColumn(figures,previous);
        else if (index < figures.columns)
        {
            view.center.x = figures.axis(view.page,index);
            view.fitted = false;
        }
        if (index < 0 || index >= figures.columns)
        {
            report = "Choose more columns with Shift + F7"w;
            return;
        }
        static immutable wstring[4] messages = [
            "Front   /   F9 next   /   Shift + F9 previous"w,
            "Side   /   F9 next   /   Shift + F9 previous"w,
            "Back   /   F9 next   /   Shift + F9 previous"w,
            "Three-quarter   /   F9 next   /   Shift + F9 previous"w];
        report = messages[index];
    }

    bool canAlign() const
    {
        if (preview || region.active || mirroring || picking() || dragging || movingLandmark >= 0 ||
            editor.busy() || editor.plotting() || editor.selected < 0 || view.page != editor.layers.page) return false;
        foreach (i; 0 .. editor.count)
            if (editor.selectedAt(i) && !editor.strokes[i].editable()) return false;
        return true;
    }

    private Label colorMatches;
    private struct PaintSearch
    {
        ulong revision;
        Members parts;
        uint primary, rgb;
        Channel channel;
    }
    private PaintSearch searchColor;

    // Expanding a selection closes the gradient editor. Preserve the chosen
    // middle or end stop only for the same channel, revision and selection.
    uint replacementSource() const
    {
        if (editor.multiple() && channel == searchColor.channel &&
            editor.revision() == searchColor.revision && editor.selectedMask() == searchColor.parts &&
            editor.strokes[editor.selected].id == searchColor.primary)
            return searchColor.rgb;
        return currentColor();
    }

    void selectMatchingColor()
    {
        if (preview || region.active || mirroring || picking() || dragging || movingLandmark >= 0 ||
            editor.busy() || editor.plotting()) return;
        const which = editor.editingGradient() ? Channel.fill : channel;
        const rgb = currentColor();
        if (editor.selected >= 0 && (!editor.style().paint.visible(which) ||
            (which == Channel.fill && !editor.closedSelection())))
        {
            report = "Choose an enabled stroke or fill color"w;
            return;
        }
        if (!editor.selectColor(which,rgb))
        {
            report = "No editable artwork uses that color"w;
            return;
        }
        channel = which;
        searchColor = PaintSearch(editor.revision(),editor.selectedMask(),
                                  editor.strokes[editor.selected].id,rgb,which);
        colorMatches.count = 0;
        colorMatches.add(which == Channel.fill ? "Fill "w : "Stroke "w);
        colorMatches.hexColor(rgb);
        colorMatches.add("   × "w);
        colorMatches.number(editor.selectionCount());
        report = colorMatches.text();
    }

    void matchShading()
    {
        if (preview || region.active || mirroring || picking() || dragging || movingLandmark >= 0) return;
        const before = editor.revision();
        if (!editor.matchSelectionStops()) report = "Select gradients, adding the source last"w;
        else report = before == editor.revision() ? "Gradient stops already match"w : "Stops matched   /   Ctrl + Z to undo"w;
    }

    void reverseShading()
    {
        if (preview || region.active || mirroring || picking() || dragging || movingLandmark >= 0) return;
        const before = editor.revision();
        if (!editor.reverseSelection()) report = "Select only editable shapes with gradient fills"w;
        else report = before == editor.revision() ? "Gradient unchanged"w : "Gradients reversed   /   Ctrl + Z to undo"w;
    }

    int copySource() const
    {
        if (!canAlign() || figures.columns < 2) return -1;
        return sourceColumn(editor.selectionBounds(),view.page,figures);
    }

    bool copyToView(int target)
    {
        if (copySource() < 0 || !editor.copyToColumn(figures,target))
        {
            report = "Copy needs one source view and space for every object"w;
            return false;
        }
        figuresVisible = true;
        report = "Copied to view   /   Ctrl + Z to undo"w;
        return true;
    }

    bool distribute(ObjectSpacing axis)
    {
        const result = canAlign() ? editor.distribute(axis) : AlignResult.invalid;
        report = result == AlignResult.moved ? "Objects spaced evenly   /   Ctrl + Z to undo"w :
                 result == AlignResult.unchanged ? "Objects are already evenly spaced"w :
                 result == AlignResult.crowded ? "Not enough room   /   Move the outer objects farther apart"w :
                 result == AlignResult.outside ? "Cannot space these objects within the canvas"w :
                 "Select three or more editable objects outside masks"w;
        return result == AlignResult.moved || result == AlignResult.unchanged;
    }

    bool matchSize(SizeMatch dimensions)
    {
        const result = canAlign() ? editor.matchSize(dimensions) : AlignResult.invalid;
        report = result == AlignResult.moved ? "Size matched to primary object   /   Ctrl + Z to undo"w :
                 result == AlignResult.unchanged ? "Sizes already match"w :
                 result == AlignResult.degenerate ? "Choose a dimension every path has"w :
                 result == AlignResult.outside ? "Cannot match size within canvas and scaling limits"w :
                 "Select two or more editable objects outside masks"w;
        return result == AlignResult.moved || result == AlignResult.unchanged;
    }

    bool alignToPrimary(ObjectAlignment target)
    {
        const result = canAlign() ? editor.alignToPrimary(target) : AlignResult.invalid;
        report = result == AlignResult.moved ? "Aligned to primary object   /   Ctrl + Z to undo"w :
                 result == AlignResult.unchanged ? "Already aligned to primary object"w :
                 result == AlignResult.outside ? "Cannot align these objects within the canvas"w :
                 "Select two or more editable objects outside masks"w;
        return result == AlignResult.moved || result == AlignResult.unchanged;
    }

    bool alignToGuide(FigureTarget target)
    {
        Point delta;
        if (!canAlign() || !guideOffset(editor.selectionBounds(),view.page,figures,landmarks,target,delta,face))
        {
            report = "Choose editable objects and an available guide"w;
            return false;
        }
        const move = delta != Point.init;
        if (move && !editor.nudge(delta))
        {
            report = "Cannot move this selection within the canvas"w;
            return false;
        }
        figuresVisible = true;
        if (target >= FigureTarget.shoulders && target <= FigureTarget.knees) landmarksVisible = true;
        if (target >= FigureTarget.eyes) faceVisible = true;
        report = move ? "Aligned to guide   /   Ctrl + Z to undo"w : "Already aligned to guide"w;
        return true;
    }

    bool showFace() const
    {
        return faceVisible && showFigureGuides() && !mirroring;
    }

    void displayFace(bool show)
    {
        faceVisible = show;
        if (show) figuresVisible = true;
        report = show ? "Face guides   /   Ctrl + Shift + F8 for eyes, nose and mouth"w :
                        "Face guides hidden   /   Ctrl + Shift + F7 to show"w;
    }

    bool showLandmarks() const
    {
        return landmarksVisible && showFigureGuides() && !mirroring;
    }

    void displayLandmarks(bool show)
    {
        landmarksVisible = show;
        if (show) figuresVisible = true;
        report = show ? "Drag a landmark label   /   Shift + F8 for heights"w :
                        "Landmarks hidden   /   F8 to show"w;
    }

    LandmarkLayout landmarkLayout() const
    {
        LandmarkLayout layout;
        if (!showLandmarks() || view.height < 120 || view.width < 230) return layout;
        const right = view.screen(Point(view.page.width,0)).x;
        if (right <= 0 || view.screen(Point()).x >= view.width) return layout;
        const x = cast(float)clamp(right+8,6,view.width-126);
        const first = cast(float)view.top+14;
        const last = cast(float)(view.top+view.height)-14;
        float at = first;
        foreach (i; 0 .. Landmarks.count)
        {
            const y = cast(float)view.screen(Point(0,landmarks.level(view.page,figures,i))).y;
            if (y < view.top || y >= view.top+view.height) continue;
            layout.y[i] = y;
            layout.shown[i] = true;
            const center = y > at ? y : at;
            layout.tags[i] = Box(x,center-11,x+120,center+11);
            at = center+26;
        }
        at = last;
        foreach_reverse (i; 0 .. Landmarks.count)
        {
            if (!layout.shown[i]) continue;
            auto tag = &layout.tags[i];
            if (tag.bottom > at+11) { tag.top = at-11; tag.bottom = at+11; }
            at = tag.top-15;
        }
        return layout;
    }

    int landmarkAt(Point p) const
    {
        if (!showLandmarks() || navigator().contains(p)) return -1;
        return landmarkLayout().hit(p);
    }

    bool beginLandmark(Point p)
    {
        const index = landmarkAt(p);
        if (index < 0 || movingLandmark >= 0) return false;
        startY = p.y;
        movingLandmark = index;
        startPercent = landmarks.percent[index];
        return true;
    }

    void moveLandmark(Point p)
    {
        if (movingLandmark < 0) return;
        const height = (figures.level(view.page,figures.halves)-figures.level(view.page,0))*view.scale();
        const value = startPercent+(p.y-startY)*100/height;
        landmarks.place(movingLandmark,cast(int)(clamp(value,0,100)+0.5));
    }

    void finishLandmark(bool cancel)
    {
        if (cancel && movingLandmark >= 0) landmarks.percent[movingLandmark] = startPercent;
        movingLandmark = -1;
    }

    bool showFigureGuides() const
    {
        return figuresVisible && !preview && !region.active && !picking() && !pose.editing;
    }

    void showFigures(bool visible)
    {
        figuresVisible = visible;
        report = visible ? "Figure guides   /   Shift + F7 for proportions   /   F7 to hide"w :
                           "Figure guides hidden   /   F7 to show"w;
    }
    ExportRegion region;
    private PageRegion lastRegion;
    Editor editor;
    ObjectList list;
    LayerDrag layerDrag;
    double windowWidth = 0;
    bool scrolling;
    bool pressureOpen;
    int inkPage, knot = -1;
    enum wstring[8] inkHelp = [
        "Pressure   /   Shift + W for width controls"w,
        "Width   /   Drag dots   /   Shift + W next   /   W done"w,
        "Response   /   50 linear   /   Shift + W next   /   W done"w,
        "Minimum pressure   /   Shift + W next   /   W done"w,
        "Start taper   /   Shift + W next   /   W done"w,
        "End taper   /   Shift + W next   /   W done"w,
        "Variation   /   Shift + W next   /   W done"w,
        "Seed   /   Shift + W for width   /   W done"w
    ];

    void nextInk()
    {
        if (!editor.canPressure() || editor.busy()) return;
        inkPage = pressureOpen ? inkPage%7+1 : 1;
        pressureOpen = true;
        knot = -1;
    }

    int inkValue() const
    {
        const d = editor.profileInk();
        switch (inkPage)
        {
            case 1: return knot < 0 ? 100 : d.levels[knot];
            case 2: return d.response;
            case 3: return d.floor;
            case 4: return d.entry;
            case 5: return d.exit;
            case 6: return d.variation;
            default: return d.seed;
        }
    }

    bool pressureMode() const { return pressureOpen && editor.canPressure(); }

    int pressureIndex(double x) const
    {
        const b = button(Action.graph);
        return cast(int)(clamp((x-b.left-7)/(b.right-b.left-14),0,1)*(Pressure.size-1)+0.5);
    }

    void updatePressure(Point p)
    {
        const value = cast(ubyte)(1.5+99*clamp((100-p.y)/25,0,1));
        if (!inkPage) { editor.adjustPressure(pressureIndex(p.x),value); return; }
        const b = button(Action.graph);
        const x = cast(ubyte)(0.5+100*clamp((p.x-b.left-7)/(b.right-b.left-14),0,1));
        auto d = editor.profileInk();
        switch (inkPage)
        {
            case 1:
                if (knot < 0)
                {
                    knot = 0;
                    while (knot < 4 && x*2 > d.stop(knot)+d.stop(knot+1)) ++knot;
                }
                d.levels[knot] = value;
                if (knot > 0 && knot < 4)
                    d.stops[knot-1] = cast(ubyte)clamp(x,d.stop(knot-1)+1,d.stop(knot+1)-1);
                break;
            case 2: d.response = x; break;
            case 3: d.floor = x; break;
            case 4: d.entry = x; break;
            case 5: d.exit = x; break;
            case 6: d.variation = x; break;
            default: d.seed = x; break;
        }
        editor.adjustInk(d);
    }
    double grab = 0;
    Channel channel;
    private uint channelObject;
    Point pointer;
    bool inside, grid, transparency, grayscale, dragging, space, named;
    const(wchar)[] report;
    bool linked, paused, following, hasDraft, backupFailed, protectedDraft;
    uint changes;
    Action pressed, focus;
    int pageIndex;
    bool libraryOpen, paletteUnavailable, showingBrushes, brushesUnavailable;
    wstring paletteNotice;
    PixelMap dropper;
    MirrorAxis guide;
    bool mirroring, fitsMirror, placingAxis;
    int sectors;
    bool kaleidoscope;
    Point radialCenter = Sheet.middle;

    bool placingRadial() const { return placingAxis && sectors > 0; }

    PencilGuide stagedGuide() const { return PencilGuide(guide,sectors,radialCenter,kaleidoscope); }

    bool showSymmetry() const
    {
        return !mirroring && !preview && !region.active && editor.tool == Tool.pencil;
    }

    void editSymmetryAxis()
    {
        if (!showSymmetry() || editor.busy() || editor.plotting()) return;
        focus = Action.none;
        dropper.clear();
        const previous = editor.symmetryGuide();
        guide = previous.axis;
        sectors = previous.sectors;
        kaleidoscope = previous.kaleidoscope;
        radialCenter = previous.pivot;
        mirroring = placingAxis = fitsMirror = true;
    }

    void startMirror(bool horizontal)
    {
        if (placingAxis)
        {
            sectors = 0;
            kaleidoscope = false;
            guide.center(horizontal);
            return;
        }
        if (preview || editor.busy() || editor.plotting() || editor.selected < 0 ||
            editor.protectedSelection())
        {
            report = "Select visible, unlocked objects to mirror"w;
            return;
        }
        if (editor.count+editor.selectionCount() > maxCurves)
        {
            report = "Too many copies for this page (2048 object limit)"w;
            return;
        }
        focus = Action.none;
        dropper.clear();
        guide.page = editor.layers.page;
        guide.center(horizontal);
        mirroring = true;
        fitsMirror = editor.mirrorCopy(guide,true);
    }

    void moveGuide(Point p)
    {
        if (placingRadial())
        {
            const bounded = onPage(p,editor.layers.page);
            radialCenter = Point(cast(int)(bounded.x+0.5),cast(int)(bounded.y+0.5));
            return;
        }
        const previous = guide.position;
        guide.place(p);
        if (!placingAxis && guide.position != previous) fitsMirror = editor.mirrorCopy(guide,true);
    }

    void nudgeGuide(int amount, bool vertical = false)
    {
        if (placingRadial())
        {
            const step = vertical ? Point(0,amount) : Point(amount,0);
            radialCenter = onPage(plus(radialCenter,step),editor.layers.page);
            return;
        }
        const previous = guide.position;
        guide.position = clamp(previous+amount,0,guide.extent());
        if (!placingAxis && guide.position != previous) fitsMirror = editor.mirrorCopy(guide,true);
    }

    void finishMirror(bool apply)
    {
        if (placingAxis)
        {
            if (apply && !editor.setSymmetry(true,stagedGuide())) return;
            focus = Action.none;
            mirroring = placingAxis = fitsMirror = false;
            report = apply ? "Symmetry on   /   Y to turn off"w : null;
            return;
        }
        if (apply && (!fitsMirror || !editor.mirrorCopy(guide))) return;
        focus = Action.none;
        mirroring = fitsMirror = false;
        report = apply ? "Mirrored copies selected   /   Ctrl + Z to undo"w : null;
    }

    bool picking() const { return dropper.ready(); }

    bool pickAt(Point cursor)
    {
        if (!view.contains(cursor)) return false;
        Pixel pixel;
        if (!dropper.read(view.document(cursor),pixel) || !pixel.alpha) return false;
        return editor.applySample(channel,pixel.rgb);
    }

    int extra() const { return libraryOpen ? drawer : 0; }
    float paintTop() const { return cast(float)(view.top+view.height+extra()); }
    const(PalettePage)* colors() const { return editor.palette(pageIndex); }

    void toggleLibrary()
    {
        if (preview || dragging || editor.busy()) return;
        const h = view.height+extra();
        libraryOpen = !libraryOpen;
        paletteNotice = null;
        focus = Action.none;
        view.resize(canvasWidth(),h-extra(),header,view.pixelRatio);
        list.sync(editor,view.height,true);
    }

    void resize(uint width, uint height, uint dpi)
    {
        const ratio = dpi / 96.0;
        windowWidth = width / ratio;
        if (preview || region.active || pose.editing)
        {
            editing.resize(canvasWidth(),height/ratio-header-footer-extra(),header,ratio);
            const top = preview ? 0 : ExportRegion.top;
            const bottom = preview ? 0 : ExportRegion.bottom;
            view.resize(windowWidth,height/ratio-top-bottom,top,ratio);
        }
        else view.resize(canvasWidth(), height / ratio - header - footer - extra(), header, ratio);
    }

    // New, Open and Recover replace the drawing even if its size is unchanged.
    void resetDrawingView()
    {
        releaseBinding();
        pose = PoseEditor.init;
        closeDrawingReference();
        pinnedReference = -1;
        lastRegion = PageRegion.init;
        list.reset();
        view.fit();
    }

    // Manual opens, recovery and Live or history changes share one viewport.
    void syncPage()
    {
        if (view.page == editor.layers.page) return;
        lastRegion = PageRegion.init;
        dropper.clear();
        view.page = editor.layers.page;
        view.fit();
        if (preview || region.active || pose.editing)
        {
            // Live can replace the page between gestures. Never reuse stale bounds.
            if (region.active) region = ExportRegion(true);
            editing.page = view.page;
            editing.fit();
        }
    }

    void toggleGrayscale()
    {
        grayscale = !grayscale;
        report = grayscale ? "Grayscale view   /   Shift + F5 for color"w :
                             "Color view   /   Shift + F5 for grayscale"w;
    }

    void toggleTransparency()
    {
        transparency = !transparency;
        report = transparency ? "Transparency grid on   /   F5 for white"w :
                                "White page   /   F5 for transparency grid"w;
    }

    void beginRegion()
    {
        if (preview || region.active || mirroring || dragging || editor.busy()) return;
        if (editor.plotting())
        {
            report = "Finish the path or press Esc before framing a region"w;
            return;
        }
        editing = view;
        region = ExportRegion(true);
        view.resize(windowWidth,view.height+header+footer+extra()-ExportRegion.top-ExportRegion.bottom,
                    ExportRegion.top,view.pixelRatio);
        dropper.clear();
        report = null;
        focus = Action.none;
        space = false;
    }

    PageRegion initialBounds() const
    {
        return region.ready() ? region.bounds : PageRegion(0,0,view.page.width,view.page.height);
    }

    bool applyBounds(Page page, PageRegion candidate)
    {
        if (!region.active || page != view.page || page != editor.layers.page ||
            !candidate.valid(page)) return false;
        region.bounds = candidate;
        // Bring a distant detail into view without changing its scale.
        const b = region.screenBox(view);
        if (b.right <= 0 || b.left >= view.width || b.bottom <= view.top || b.top >= view.top+view.height)
        {
            view.center = Point(candidate.x+candidate.width/2.0,candidate.y+candidate.height/2.0);
            view.fitted = false;
        }
        return true;
    }

    int framedColumn() const
    {
        if (!region.active || region.column < 0 || !region.ready() || view.page != editor.layers.page)
            return -1;
        return region.bounds == figures.columnBounds(view.page,region.column) ? region.column : -1;
    }

    bool frameColumn(Page page, int index)
    {
        if (!applyBounds(page,figures.columnBounds(page,index))) return false;
        region.column = index;
        view.fit();
        return true;
    }

    // Called only after the PNG writer succeeds. Store page bounds before
    // trimming, never the output path, renderer state or pixels.
    void regionExported()
    {
        if (region.active && view.page == editor.layers.page && region.bounds.valid(view.page))
            lastRegion = region.bounds;
        endRegion();
    }

    void endRegion()
    {
        if (!region.active) return;
        view = editing;
        region = ExportRegion.init;
        space = false;
        focus = Action.none;
    }

    Navigator navigator() const
    {
        Navigator n;
        if (!navigatorOpen || preview || region.active || pose.editing || mirroring || picking() ||
            view.width < 230 || view.height < 152) return n;
        const w = cast(float)clamp(view.width*0.25,132,208);
        const h = cast(float)clamp(view.height*0.32,68,132);
        const top = cast(float)view.top+12, right = cast(float)view.width-12;
        n.card = Box(right-w-20,top,right,top+h+40);
        n.mini.page = view.page;
        const sx = cast(double)w/view.page.width, sy = cast(double)h/view.page.height;
        const scale = sx < sy ? sx : sy;
        n.mini.width = scale*view.page.width;
        n.mini.height = scale*view.page.height;
        n.mini.pixelRatio = view.pixelRatio;
        n.mini.zoom = scale*view.pixelRatio;
        n.mini.center = view.page.middle();
        const left = n.card.left+10+(w-cast(float)n.mini.width)/2;
        const y = top+30+(h-cast(float)n.mini.height)/2;
        n.paper = Box(left,y,left+cast(float)n.mini.width,y+cast(float)n.mini.height);
        return n;
    }

    void navigate(Point p, int delta = 0)
    {
        const n = navigator();
        if (!n.visible()) return;
        view.center = n.position(p);
        view.fitted = false;
        if (delta) view.wheel(view.midpoint(),delta);
    }

    void toggleNavigator()
    {
        navigatorOpen = !navigatorOpen;
        report = navigatorOpen ? "Navigator   /   Drag to move   /   F6 to hide"w : "Navigator hidden"w;
    }

    void togglePreview()
    {
        if (dragging || editor.busy()) return;
        if (preview) view = editing;
        else
        {
            editing = view;
            view.resize(windowWidth,view.height+header+footer+extra(),0,view.pixelRatio);
            view.fit();
        }
        preview = !preview;
        focus = Action.none;
        space = false;
    }

    private double canvasWidth() const
    {
        return split() ? panelLeft()/2 : panelLeft();
    }

    void showList(bool show)
    {
        list.opened = show;
        focus = Action.none;
        view.resize(canvasWidth(),view.height,header,view.pixelRatio);
        list.sync(editor,view.height,true);
    }

    bool inList(Point p) const
    {
        return !preview && !region.active && list.opened && p.x >= panelLeft() && p.x < windowWidth &&
               p.y >= header && p.y < header+view.height;
    }

    int rowAt(Point p) const
    {
        if (mirroring || !inList(p) || p.y < header+list.firstY(view.height) || p.x >= windowWidth-14) return -1;
        return list.visible(cast(int)(p.y-header-list.firstY(view.height))/ObjectList.row);
    }

    Column stateColumn(Point p) const
    {
        const row = rowAt(p);
        if (row < 0) return Column.name;
        if (list.isFolder(row))
            return p.x >= windowWidth-71 && p.x < windowWidth-43 ? Column.visibility : Column.name;
        if (p.x >= windowWidth-43) return Column.lock;
        if (p.x >= windowWidth-71) return Column.visibility;
        return Column.name;
    }

    // Defer choosing a layer or folding a header until release. Moving
    // the pointer previews a private stack and never touches history.
    bool beginLayerDrag(Point p)
    {
        const index = rowAt(p);
        if (!list.layers || list.size || index < 0 || stateColumn(p) != Column.name ||
            editor.plotting() || editor.busy() || layerDrag.index >= 0) return false;
        layerDrag = LayerDrag.init;
        layerDrag.start = p;
        layerDrag.index = index;
        layerDrag.first = list.first;
        layerDrag.order.folder = list.isFolder(index);
        const rank = layerDrag.order.folder ? index-maxLayers : editor.layers.artwork(index);
        layerDrag.order.source = editor.layers.rows[rank].id;
        return true;
    }

    void previewLayerDrag(Point p)
    {
        auto drag = &layerDrag;
        if (drag.index < 0) return;
        const delta = Point(p.x-drag.start.x,p.y-drag.start.y);
        if (!drag.moving && delta.x*delta.x+delta.y*delta.y < 16) return;
        drag.moving = true;
        drag.result = Placement.invalid;
        drag.gap = -1;
        const y = p.y-header-list.firstY(view.height);
        if (!inList(p) || p.x >= windowWidth-14 || y < 0 || y >= list.rows*ObjectList.row) return;
        const slot = cast(int)y/ObjectList.row;
        const index = list.visible(slot);
        const target = index < 0 ? list.indices[list.count-1] : index;
        int rank = list.isFolder(target) ? target-maxLayers : editor.layers.artwork(target);
        bool above = index >= 0 && y-slot*ObjectList.row < ObjectList.row/2;
        if (list.isFolder(target) && !editor.layers.rows[rank].collapsed)
        {
            rank = editor.layers.artwork(editor.layers.folderTop(rank));
            above = true;
        }
        drag.order.target = editor.layers.rows[rank].id;
        drag.order.above = above;
        auto trial = editor.layers;
        int boundary;
        drag.result = trial.reorder(drag.order,boundary);
        drag.gap = list.orderGap(editor,boundary,drag.order);
    }

    bool scrollLayerDrag(Point p)
    {
        if (!layerDrag.moving || !inList(p) || p.x >= windowWidth-14) return false;
        const y = p.y-header-list.firstY(view.height);
        const bottom = list.rows*ObjectList.row;
        if (y < 0 || y >= bottom || (y >= 7 && y < bottom-7)) return false;
        const before = list.first;
        list.scrollTo(before+(y < 7 ? -1 : 1));
        if (list.first == before) return false;
        previewLayerDrag(p);
        return true;
    }

    // Owned by this window, independent of the current file and never
    // exposed to the Windows clipboard, the Live link or recovery drafts.
    private Block clipMemory;
    private const(Stroke)[] copied;
    private int copiedPrimary;

    void clearCopied()
    {
        copied = null;
        copiedPrimary = -1;
        clipMemory.free();
    }

    private bool transferReady() const
    {
        return !preview && !region.active && !mirroring && !picking() && !dragging &&
               movingLandmark < 0 && !editor.busy() && !editor.plotting() && layerDrag.index < 0;
    }

    void toggleSnapping()
    {
        if (preview || region.active || mirroring || picking() || editor.busy()) return;
        editor.snapGrid = !editor.snapGrid;
        if (editor.snapGrid) grid = true;
        report = editor.snapGrid ? "Snap to grid   /   Shift + G to turn off"w :
                                   "Grid visible   /   Free placement"w;
    }

    DrawingChoices drawingChoices() const
    {
        DrawingChoices menu;
        menu.target = pointer;
        if (editor.tool == Tool.ellipse) menu.shape = DrawingAction.oval;
        if (editor.tool == Tool.box)
            menu.shape = editor.cornerPercent == 10 ? DrawingAction.round10 :
                         editor.cornerPercent == 20 ? DrawingAction.round20 :
                         editor.cornerPercent == 40 ? DrawingAction.round40 :
                         editor.cornerPercent || editor.polygonSides ? DrawingAction.none : DrawingAction.rectangle;
        if (editor.tool == Tool.box && editor.starDepth)
            menu.shape = cast(DrawingAction)(DrawingAction.star4+editor.polygonSides/2-4);
        else if (editor.tool == Tool.box && editor.polygonSides)
            foreach (i,n; polygonCounts) if (editor.polygonSides == n)
                menu.shape = cast(DrawingAction)(DrawingAction.poly3+i);
        menu.ready = transferReady() && !space;
        menu.grid = grid;
        menu.snapping = editor.snapGrid;
        menu.fixedGrid = view.fixedGrid;
        if (!transferReady() || space) return menu;
        const canvas = inside && view.contains(pointer) && !navigator().contains(pointer);
        menu.overlap = canvas && editor.tool == Tool.edit && landmarkAt(pointer) < 0;
        menu.paste = copied.length && copied.length <= maxCurves-editor.count &&
                     editor.layers.writable(editor.activeLayer);
        menu.documentPoint = view.document(pointer);
        menu.onPage = canvas && inPage(menu.documentPoint,editor.layers.page);
        menu.place = menu.paste && menu.onPage;
        menu.selection = canAlign();
        menu.appearance = menu.selection && copied.length && !copied[copiedPrimary].maskFor;
        if (menu.appearance)
        {
            foreach (i; 0 .. editor.count) if (editor.selectedAt(i) &&
                (editor.strokes[i].maskFor || editor.strokes[i].closed() != copied[copiedPrimary].closed()))
            {
                menu.appearance = false;
                break;
            }
        }
        return menu;
    }

    bool runDrawingAction(DrawingAction action, ref const DrawingChoices menu)
    {
        if (!transferReady() || space) return false;
        final switch (action)
        {
            case DrawingAction.star4: case DrawingAction.star5: case DrawingAction.star6:
            case DrawingAction.star7: case DrawingAction.star8:
                activate(Action.box);
                editor.polygonSides = 2*(action-DrawingAction.star4+4);
                editor.starDepth = 55;
                report = "Star   /   Shift regular   /   D changes origin"w;
                return true;
            case DrawingAction.poly3: case DrawingAction.poly4: case DrawingAction.poly5:
            case DrawingAction.poly6: case DrawingAction.poly7: case DrawingAction.poly8:
            case DrawingAction.poly12: case DrawingAction.poly16:
                activate(Action.box);
                editor.polygonSides = polygonCounts[action-DrawingAction.poly3];
                report = "Polygon   /   Shift regular   /   D changes origin"w;
                return true;
            case DrawingAction.rectangle: case DrawingAction.oval:
            case DrawingAction.round10: case DrawingAction.round20: case DrawingAction.round40:
                activate(action == DrawingAction.oval ? Action.ellipse : Action.box);
                editor.cornerPercent = action == DrawingAction.round10 ? 10 :
                                       action == DrawingAction.round20 ? 20 :
                                       action == DrawingAction.round40 ? 40 : 0;
                report = editor.cornerPercent ? "Rounded box   /   D changes origin   /   R plain box"w :
                                                "Drag to draw   /   D changes origin"w;
                return true;
            case DrawingAction.row3: case DrawingAction.row5:
            case DrawingAction.column3: case DrawingAction.column5:
            case DrawingAction.tiles2: case DrawingAction.tiles3:
            case DrawingAction.tiles4: case DrawingAction.tilesFit:
            case DrawingAction.ring4: case DrawingAction.ring6:
            case DrawingAction.ring8: case DrawingAction.ring12:
                if (!menu.selection || !canAlign()) return false;
                const horizontal = action == DrawingAction.row3 || action == DrawingAction.row5;
                const total = action == DrawingAction.row3 || action == DrawingAction.column3 ? 3 : 5;
                const bounds = editor.selectionBounds();
                const gap = view.fixedGrid ? view.fixedGrid : 16;
                const step = horizontal ? Point(bounds.width()+gap,0) : Point(0,bounds.height()+gap);
                RepeatPlan plan = RepeatPlan(total,step);
                if (action >= DrawingAction.tiles2 && action <= DrawingAction.tilesFit)
                {
                    plan.step = Point(bounds.width()+gap,bounds.height()+gap);
                    int columns = 2+action-DrawingAction.tiles2;
                    int rows = columns;
                    if (action == DrawingAction.tilesFit)
                    {
                        columns = 1+cast(int)((view.page.width-bounds.right)/plan.step.x);
                        rows = 1+cast(int)((view.page.height-bounds.bottom)/plan.step.y);
                    }
                    plan.total = columns*rows;
                    plan.columns = columns;
                }
                if (action >= DrawingAction.ring4 && action <= DrawingAction.ring12)
                {
                    if (!menu.onPage) return false;
                    static immutable int[4] counts = [4,6,8,12];
                    plan = RepeatPlan(counts[action-DrawingAction.ring4],Point.init,0,true,
                                      editor.snapGrid ? view.gridPoint(menu.documentPoint) : menu.documentPoint);
                }
                if (!editor.repeatSelection(plan))
                {
                    report = "Copies need space on the page and free object slots"w;
                    return false;
                }
                if (list.opened) list.sync(editor,view.height,true);
                report = "Copies selected   /   Ctrl + Z undoes the set"w;
                return true;
            case DrawingAction.gridVisible: activate(Action.grid); return true;
            case DrawingAction.gridSnap: toggleSnapping(); return true;
            case DrawingAction.gridAuto: case DrawingAction.grid1: case DrawingAction.grid5:
            case DrawingAction.grid10: case DrawingAction.grid25: case DrawingAction.grid50:
            case DrawingAction.grid100:
                grid = true;
                view.fixedGrid = gridSteps[action-DrawingAction.gridAuto];
                report = view.fixedGrid ? "Fixed grid   /   Shift + G toggles snap"w :
                                          "Grid follows zoom   /   Shift + G toggles snap"w;
                return true;
            case DrawingAction.center:
                if (!menu.onPage || !inPage(menu.documentPoint,view.page)) return false;
                view.center = menu.documentPoint;
                view.fitted = false;
                report = "View centered   /   F fits the page"w;
                return true;
            case DrawingAction.copy:
            case DrawingAction.cut: return menu.selection && copyPaths(action == DrawingAction.cut);
            case DrawingAction.paste: return menu.paste && pastePaths();
            case DrawingAction.appearance: return menu.appearance && pasteAppearance();
            case DrawingAction.place:
            case DrawingAction.next:
            case DrawingAction.previous:
                // A popup can move the mouse or trigger WM_MOUSELEAVE. Use
                // the opening position for the command, then resume tracking.
                const place = action == DrawingAction.place;
                if (!(place ? menu.place : menu.overlap)) return false;
                const current = pointer;
                const wasInside = inside;
                scope(exit) { pointer = current; inside = wasInside; }
                pointer = menu.target;
                inside = true;
                return place ? pastePaths(true) : pickUnder(action == DrawingAction.previous);
            case DrawingAction.none:
            case DrawingAction.exportPathsPng: case DrawingAction.exportPathsSvg:
            case DrawingAction.insertPaths: case DrawingAction.insertHere:
            case DrawingAction.savePaths:
            case DrawingAction.position:
            case DrawingAction.customRepeat:
            case DrawingAction.shortcuts: return false;
        }
    }

    bool copyPaths(bool cut = false)
    {
        if (!transferReady()) return false;
        const n = editor.selectionCount();
        if (!n || editor.protectedSelection())
        {
            report = "Select visible, unlocked artwork to copy"w;
            return false;
        }
        Block next;
        if (!next.allocate(n*Stroke.sizeof))
        {
            report = "Not enough memory to copy this selection"w;
            return false;
        }
        auto rows = (cast(Stroke*)next.bytes.ptr)[0..n];
        int used, primary = -1;
        foreach (i; 0 .. editor.count) if (editor.selectedAt(i))
        {
            if (!editor.strokes[i].editable()) { next.free(); return false; }
            if (i == editor.selected) primary = used;
            rows[used++] = editor.strokes[i];
        }
        if (primary < 0 || used != n) { next.free(); return false; }
        // Keep the previous clipboard until both the snapshot and the
        // optional undoable removal have succeeded.
        if (cut)
        {
            const before = editor.count;
            editor.erase();
            if (editor.count != before-n) { next.free(); return false; }
            focus = Action.none;
            if (list.opened) list.sync(editor,view.height,true);
        }
        clearCopied();
        clipMemory = next;
        copied = rows;
        copiedPrimary = primary;
        report = cut ? "Cut in Studio   /   Ctrl + Z restores artwork"w :
                       "Copied   /   Ctrl + V in place   /   Ctrl + Alt + V at pointer"w;
        return true;
    }

    bool pasteAppearance()
    {
        if (!transferReady()) return false;
        if (!copied.length)
        {
            report = "Copy the source style with Ctrl + C first"w;
            return false;
        }
        final switch (editor.pasteAppearance(copied[copiedPrimary]))
        {
            case AppearanceResult.invalid: report = "Select editable artwork outside masks"w; break;
            case AppearanceResult.kind: report = "Match shapes to shapes or curves to curves"w; break;
            case AppearanceResult.range: report = "Gradient does not fit every selected path"w; break;
            case AppearanceResult.same: report = "Appearance already matches"w; return true;
            case AppearanceResult.changed:
                focus = Action.none;
                report = "Appearance pasted   /   Ctrl + Z undoes"w;
                return true;
        }
        return false;
    }

    bool pastePaths(bool atPointer = false)
    {
        if (!transferReady()) return false;
        Point offset;
        bool limited;
        if (atPointer && copied.length)
        {
            const p = view.document(pointer);
            if (!inside || !view.contains(pointer) || navigator().contains(pointer) ||
                !inPage(p,editor.layers.page))
            {
                report = "Point at the destination on the drawing page"w;
                return false;
            }
            if (!editor.placementOffset(copied,p,offset,limited))
            {
                report = "The copied paths are larger than the page"w;
                return false;
            }
        }
        if (!copied.length) report = "Copy a selection in Studio with Ctrl + C"w;
        else if (!editor.layers.writable(editor.activeLayer))
            report = "Choose a visible, unlocked layer to paste"w;
        else if (copied.length > maxCurves-editor.count)
            report = "Not enough room for the whole selection"w;
        else if (!editor.pastePaths(copied,copiedPrimary,offset))
            report = "Copied artwork does not fit on this page"w;
        else
        {
            focus = Action.none;
            if (list.opened) list.sync(editor,view.height,true);
            report = limited ? "Pasted inside the nearest page edge"w :
                     atPointer ? "Pasted at the pointer   /   Ctrl + Z undoes"w :
                     "Pasted on the active layer   /   Ctrl + Z undoes"w;
            return true;
        }
        return false;
    }

    private wchar[nameLimit+32] pickReport;

    bool pickUnder(bool backwards)
    {
        if (preview || region.active || mirroring || picking() || dragging || movingLandmark >= 0 ||
            editor.busy() || editor.plotting() || layerDrag.index >= 0 || space) return false;
        if (editor.tool != Tool.edit || !inside || !view.contains(pointer) ||
            navigator().contains(pointer) || landmarkAt(pointer) >= 0)
        {
            report = "Choose Edit (V) and point at overlapping objects"w;
            return false;
        }
        int rank, total;
        if (!editor.stepPick(view,pointer,backwards,rank,total))
        {
            report = "No editable object under the pointer"w;
            return false;
        }
        Label prefix;
        prefix.number(rank);
        prefix.add(" of "w);
        prefix.number(total);
        prefix.add("   #"w);
        prefix.number(editor.strokes[editor.selected].id);
        prefix.add("   "w);
        const name = editor.strokes[editor.selected].label();
        pickReport[0..prefix.count] = prefix.text();
        pickReport[prefix.count..prefix.count+name.length] = name[];
        report = pickReport[0..prefix.count+name.length];
        focus = Action.none;
        if (list.opened) list.sync(editor,view.height,true);
        return true;
    }

    private wchar[nameLimit+10] variantReport;

    bool stepVariant(bool above)
    {
        if (preview || region.active || mirroring || picking() || dragging || movingLandmark >= 0 ||
            editor.busy() || editor.plotting() || layerDrag.index >= 0) return false;
        uint target;
        const status = editor.layers.adjacentVariant(editor.activeLayer,above,editor.scene(),target);
        if (status != Placement.ready || !editor.changeLayer(LayerOp.showOnly,target))
        {
            report = status == Placement.locked ? "Unlock the variants and masks first"w :
                     status == Placement.clipping ? "Keep clipped shading inside the folder"w :
                     "Choose a folder with two or more independent layers"w;
            return false;
        }
        editor.chooseLayer(target);
        if (list.opened) list.sync(editor,view.height,true);
        const name = editor.layers.rows[editor.layers.find(target)].label();
        enum prefix = "Variant   "w;
        variantReport[0..prefix.length] = prefix[];
        variantReport[prefix.length..prefix.length+name.length] = name[];
        report = variantReport[0..prefix.length+name.length];
        focus = Action.none;
        return true;
    }

    void finishLayerDrag(bool cancel)
    {
        const drag = layerDrag;
        layerDrag = LayerDrag.init;
        if (drag.index < 0) return;
        if (!cancel && !drag.moving)
        {
            list.choose(editor,drag.index);
            return;
        }
        if (!cancel && drag.result == Placement.ready && editor.reorderLayers(drag.order))
        {
            list.sync(editor,view.height);
            const rank = editor.layers.find(drag.order.source);
            list.reveal(list.position(drag.order.folder ? maxLayers+editor.layers.folderBottom(rank) : rank));
            return;
        }
        list.scrollTo(drag.first);
    }

    Box thumb() const
    {
        const x = cast(float)windowWidth;
        const start = header+list.firstY(view.height);
        const span = cast(float)(list.rows*ObjectList.row);
        if (!list.maximum()) return Box(0,0,0,0);
        const length = cast(float)clamp(span*list.rows/list.count,18,span);
        const y = start+(span-length)*list.first/list.maximum();
        return Box(x-10,y,x-5,y+length);
    }

    void scroll(double y)
    {
        const b = thumb();
        const travel = list.rows*ObjectList.row - (b.bottom-b.top);
        if (travel > 0) list.scrollTo(cast(int)((y-header-list.firstY(view.height)-grab)*list.maximum()/travel+0.5));
    }

    bool startScroll(Point p)
    {
        if (!inList(p) || !list.maximum() || p.x < windowWidth-14 ||
            p.y < header+list.firstY(view.height) || p.y >= header+list.firstY(view.height)+list.rows*ObjectList.row)
            return false;
        const b = thumb();
        scrolling = true;
        grab = p.y < b.top || p.y >= b.bottom ? (b.bottom-b.top)/2 : p.y-b.top;
        scroll(p.y);
        return true;
    }

    bool isPan() const { return preview || space || (!region.active && !mirroring && !picking() && editor.tool == Tool.pan); }
    bool compact() const { return windowWidth < 1100; }
    bool narrow() const { return windowWidth < 780; }

    // Only the two labeled controls are actionable. The title is inert.
    Box referenceBar() const
    {
        const end = cast(float)panelLeft()-10, y = cast(float)view.top+10;
        const edge = cast(float)view.width+10;
        const left = end-354 > edge ? end-354 : edge;
        return Box(left,y,end,y+32);
    }

    Box button(Action action) const
    {
        const w = cast(float) windowWidth;
        const r = w - 20;
        if (region.active)
        {
            const y = cast(float)(view.top+view.height);
            if (action == Action.reuseRegion) return Box(16,y+5,178,y+35);
            if (action == Action.regionSize) return Box(w-232,y+5,w-96,y+35);
            if (action >= Action.region1x && action <= Action.region4x)
            {
                const x = w-360+(cast(int)action-Action.region1x)*42;
                return Box(x,y+5,x+38,y+35);
            }
            if (action == Action.regionColumn) return Box(r-450,14,r-346,50);
            if (action == Action.regionBounds) return Box(r-336,14,r-224,50);
            if (action == Action.cancelRegion) return Box(r-214,14,r-130,50);
            if (action == Action.exportRegion) return Box(r-120,14,r,50);
            return Box(0,0,0,0);
        }
        if (action >= Action.undo && action <= Action.remove)
        {
            const step = compact() ? 40 : 86;
            const x = r - 338 - (4-cast(int)action)*step;
            return Box(x,14,x+step-4,48);
        }
        if (action >= Action.curve && action <= Action.path)
        {
            const step = narrow() ? 36 : (compact() ? 46 : 59);
            const x = (compact() ? 10 : 20) + (cast(int)action-Action.curve)*step;
            return Box(x,70,x+step-2,105);
        }
        if (action >= Action.verticalAxis && action <= Action.applyMirror)
        {
            if (!mirroring || (!placingAxis && (action == Action.radialAxis || action == Action.kaleidoscopeAxis)))
                return Box(0,0,0,0);
            if (action == Action.fewerSectors || action == Action.moreSectors)
            {
                if (!placingRadial()) return Box(0,0,0,0);
                const x = (compact() ? 10.0f : 20.0f)+(action == Action.fewerSectors ? 184 : 321);
                return Box(x,71,x+35,104);
            }
            const top = paintTop()+10;
            const margin = compact() ? 10.0f : 20.0f;
            // The four symmetry modes share the row with Center, Cancel and Apply.
            // Reserve extra width for the longest label even at the minimum width.
            const step = narrow() ? 70.0f : (compact() ? 84.0f : 106.0f);
            const extra = narrow() ? 30.0f : (compact() ? 26.0f : 16.0f);
            const origin = margin+(narrow() ? 78 : compact() ? 135 : 155);
            const offset = cast(int)action-Action.verticalAxis;
            const x = action == Action.centerAxis ?
                origin+(placingAxis ? offset*step+extra : 2*step) :
                action < Action.centerAxis ? origin+offset*step :
                w-margin-(Action.applyMirror-action+1)*step+6;
            const width = step-6+(action == Action.kaleidoscopeAxis ? extra : 0);
            return Box(x,top,x+width,top+36);
        }
        if (action >= Action.setTransform && action <= Action.setClear)
        {
            if (!editor.multiple()) return Box(0,0,0,0);
            const top = paintTop()+10;
            const left = compact() ? 10.0f : 20.0f;
            enum count = Action.setClear-Action.setTransform+1;
            const available = (w-2*left+6)/count;
            const step = available < 118 ? available : 118;
            const x = left+(cast(int)action-Action.setTransform)*step;
            return Box(x,top,x+step-6,top+36);
        }
        if (action >= Action.studioTab && action <= Action.brush5)
        {
            if (!libraryOpen) return Box(0,0,0,0);
            const left = compact() ? 10.0f : 20.0f;
            const y = paintTop()-drawer;
            if (action == Action.dismissLibrary) return Box(w-left-30,y+5,w-left,y+33);
            if (action <= Action.brushesTab)
            {
                const step = narrow() ? 76.0f : (compact() ? 88.0f : 106.0f);
                const x = left+(cast(int)action-Action.studioTab)*step;
                return Box(x,y+5,x+step-4,y+33);
            }
            if ((action >= Action.brush0) != showingBrushes) return Box(0,0,0,0);
            const first = showingBrushes ? Action.brush0 : Action.ramp0;
            const step = (w-2*left+6)/(showingBrushes ? brushCount : presetCount);
            const x = left+(cast(int)action-first)*step;
            return Box(x,y+38,x+step-6,y+82);
        }
        if (action >= Action.stopStrip && action <= Action.dropStop)
        {
            if (!editor.editingGradient()) return Box(0,0,0,0);
            const left = button(Action.curve).left;
            const right = button(Action.path).right;
            const size = narrow() ? 32.0f : 38.0f;
            if (action == Action.addStop) return Box(right-size*2,70,right-size-3,105);
            if (action == Action.dropStop) return Box(right-size,70,right,105);
            return Box(left,70,right-size*2-(compact() ? 51 : 84),105);
        }
        if (action >= Action.linear && action <= Action.solid)
        {
            if (!editor.editingGradient()) return Box(0,0,0,0);
            const left = button(Action.path).right+16;
            const right = narrow() ? 620.0f : (compact() ? 770 : 1081);
            const step = (right-left)/5;
            const x = left+(cast(int)action-Action.linear)*step;
            return Box(x,70,x+step-3,105);
        }
        if (editor.editingGradient() && action >= Action.width && action <= Action.painted) return Box(0,0,0,0);
        if (editor.multiple() && action >= Action.width && action <= Action.closePath) return Box(0,0,0,0);
        if (action == Action.width)
        {
            const x = narrow() ? 306.0f : (compact() ? 387 : 553);
            return Box(x,70,x+(narrow() ? 72 : (compact() ? 90 : 116)),105);
        }
        if (action >= Action.pressure && action <= Action.resetPressure)
        {
            if (!editor.canPressure()) return Box(0,0,0,0);
            const left = narrow() ? 447.0f : compact() ? 550 : 745;
            const right = narrow() ? 615.0f : compact() ? 768 : 1081;
            const toggle = right-(narrow() ? 36 : compact() ? 56 : 84);
            if (action == Action.pressure) return Box(toggle,70,right-2,105);
            if (!pressureMode()) return Box(0,0,0,0);
            const reset = toggle-(narrow() ? 31 : compact() ? 44 : 60);
            if (action == Action.resetPressure) return Box(reset,70,toggle-3,105);
            return Box(left,70,reset-4,105);
        }
        if (action >= Action.even && action <= Action.painted)
        {
            if (pressureMode()) return Box(0,0,0,0);
            const shapes = action >= Action.outlineOnly;
            if (editor.tool == Tool.eraser || editor.shapeStyle() != shapes) return Box(0,0,0,0);
            if (editor.canPressure())
            {
                const left = narrow() ? 447.0f : compact() ? 550 : 745;
                const step = (button(Action.pressure).left-left)/4;
                const x = left+(cast(int)action-Action.even)*step;
                return Box(x,70,x+step-2,105);
            }
            const span = narrow() ? 168.0f : (compact() ? 218 : 288);
            const step = span / (shapes ? 3 : 4);
            const group = shapes ? Action.outlineOnly : Action.even;
            const x = (narrow() ? 447.0f : (compact() ? 550 : 793)) +
                      (cast(int)action - group)*step;
            return Box(x,70,x+step-2,105);
        }
        if (action == Action.file)
        {
            const x = w >= 800 ? 245 : (w >= 700 ? 139 : 56);
            return Box(x,14,x+70,48);
        }
        if (action == Action.live)
            return w >= 910 ? Box(327,14,405,48) : Box(0,0,0,0);
        if (action == Action.symmetry || action == Action.symmetryGuide)
        {
            if (!showSymmetry()) return Box(0,0,0,0);
            const y = paintTop()+paletteHeight+5;
            return action == Action.symmetry ? Box(416,y,524,y+28) : Box(528,y,598,y+28);
        }
        if (action == Action.preview)
        {
            const y = paintTop()+paletteHeight+5;
            return enabled(action) ? Box(760,y,884,y+28) : Box(0,0,0,0);
        }
        if (action == Action.recover)
            return enabled(action) ? Box(417,14,button(Action.undo).left-12,48) : Box(0,0,0,0);
        if (action == Action.rename)
        {
            if (editor.selected < 0 || w < 980) return Box(0,0,0,0);
            return Box(417,14,button(Action.undo).left-12,48);
        }
        if (action == Action.reference || action == Action.applyExpression)
        {
            if (!showReference()) return Box(0,0,0,0);
            const bar = referenceBar();
            const end = bar.right, y = bar.top;
            if (correctionId) return action == Action.applyExpression ?
                Box(end-136,y,end-74,bar.bottom) : Box(end-68,y,end,bar.bottom);
            if (action == Action.applyExpression)
                return expressionReference ? Box(end-124,y,end-62,bar.bottom) : Box(0,0,0,0);
            if (savedReference) return Box(end-56,y,end,bar.bottom);
            return Box(end-228,y,end,y+30);
        }
        if (action == Action.objects)
            return w >= 1230 ? Box(w-142,70,w-20,105) : Box(0,0,0,0);
        if (action >= Action.closeObjects)
        {
            if (!list.opened) return Box(0,0,0,0);
            if ((list.layers && action >= Action.groupName) ||
                (!list.layers && action >= Action.folders && action <= Action.layerLower)) return Box(0,0,0,0);
            if ((list.groups && action >= Action.frame && action <= Action.lower) ||
                (!list.groups && action >= Action.groupName && action <= Action.byPrefix)) return Box(0,0,0,0);
            const mask = list.layers && editor.onMask();
            if ((action >= Action.blendNormal && action <= Action.cycleBlend && mask) ||
                (action >= Action.maskHide && action <= Action.releaseMask && !mask) ||
                (action == Action.layerClip && mask)) return Box(0,0,0,0);
            const left = cast(float)panelLeft()+14;
            const bottom = cast(float)(view.height+header);
            if (list.tight(view.height))
            {
                const a = bottom-32, b = bottom-3;
                switch (action)
                {
                    case Action.objectTab: return Box(left,header+7,left+55,header+39);
                    case Action.groupTab: return Box(left+56,header+7,left+108,header+39);
                    case Action.layerTab: return Box(left+109,header+7,left+159,header+39);
                    case Action.folders: return Box(left+162,header+7,left+215,header+39);
                    case Action.search: return Box(left,header+41,left+(list.size ? 68 : 95),header+71);
                    case Action.clearQuery: return list.size ? Box(left+68,header+41,left+95,header+71) : Box(0,0,0,0);
                    case Action.layerMask: return Box(left+99,header+41,left+156,header+71);
                    case Action.cycleMask: case Action.cycleBlend: return Box(left+218,header+7,w-45,header+39);
                    case Action.maskHide: case Action.maskReveal: case Action.maskBypass:
                    case Action.blendNormal: case Action.blendMultiply: case Action.blendScreen:
                        return Box(0,0,0,0);
                    case Action.layerOpacity: return Box(left+160,header+41,w-14,header+71);
                    case Action.layerAdd: return Box(left,a,left+24,b);
                    case Action.layerDuplicate: return Box(left+27,a,left+66,b);
                    case Action.layerRename: return Box(left+69,a,left+108,b);
                    case Action.layerRemove: return Box(left+111,a,left+139,b);
                    case Action.layerMove: return Box(left+142,a,left+179,b);
                    case Action.releaseMask: case Action.layerClip: return Box(left+182,a,left+231,b);
                    case Action.layerRaise: return Box(left+234,a,left+263,b);
                    case Action.layerLower: return Box(left+266,a,w-14,b);
                    default: break;
                }
            }
            const searchEnd = w-(list.layers ? 186 : 14);
            const y = bottom-ObjectList.footer+10;
            switch (action)
            {
                case Action.closeObjects: return Box(w-44,header+8,w-12,header+38);
                case Action.objectTab: return Box(left,header+7,left+72,header+39);
                case Action.groupTab: return Box(left+73,header+7,left+144,header+39);
                case Action.layerTab: return Box(left+145,header+7,left+215,header+39);
                case Action.folders: return Box(left+218,header+7,w-45,header+39);
                case Action.maskHide: case Action.blendNormal: return Box(left,y-80,left+99,y-47);
                case Action.maskReveal: case Action.blendMultiply: return Box(left+103,y-80,left+205,y-47);
                case Action.maskBypass: case Action.blendScreen: return Box(left+209,y-80,w-14,y-47);
                case Action.layerOpacity: return Box(left,y-40,w-14,y-7);
                case Action.layerAdd: return Box(left,y,left+57,y+33);
                case Action.layerDuplicate: return Box(left+61,y,left+139,y+33);
                case Action.layerRename: return Box(left+143,y,left+211,y+33);
                case Action.layerRemove: return Box(left+215,y,w-14,y+33);
                case Action.layerMove: return Box(left,y+40,left+142,y+73);
                case Action.layerRaise: return Box(left+148,y+40,left+225,y+73);
                case Action.layerLower: return Box(left+231,y+40,w-14,y+73);
                case Action.groupName: return Box(left,y,left+96,y+33);
                case Action.ungroup: return Box(left+102,y,left+196,y+33);
                case Action.byPrefix: return Box(left+202,y,w-14,y+33);
                case Action.search: return Box(left,header+46,searchEnd-(list.size ? 32 : 0),header+83);
                case Action.clearQuery: return list.size ? Box(searchEnd-32,header+46,searchEnd,header+83) : Box(0,0,0,0);
                case Action.layerMask: return Box(searchEnd+5,header+46,w-109,header+83);
                case Action.releaseMask: case Action.layerClip: return Box(w-104,header+46,w-14,header+83);
                case Action.frame: return Box(left,y,left+62,y+33);
                case Action.duplicate: return Box(left+68,y,left+148,y+33);
                case Action.mirror: return Box(left+154,y,left+222,y+33);
                case Action.raise: return Box(left+228,y,left+265,y+33);
                case Action.lower: return Box(left+271,y,w-14,y+33);
                case Action.transformBox: return Box(left,y+40,left+99,y+73);
                case Action.flipX: return Box(left+105,y+40,left+169,y+73);
                case Action.flipY: return Box(left+175,y+40,left+239,y+73);
                case Action.turn: return Box(left+245,y+40,w-14,y+73);
                default: return Box(0,0,0,0);
            }
        }
        if (action >= Action.stroke)
        {
            const y = paintTop()+28;
            const left = compact() ? 10.0f : 20.0f;
            const chip = narrow() ? 70 : (compact() ? 86 : 149);
            const close = narrow() ? 68 : 100;
            const custom = narrow() ? 42 : 86;
            const lib = narrow() ? 42 : (compact() ? 64 : 82);
            const start = left + 2*chip + lib + (compact() ? 5 : 14);
            if (action == Action.library) return Box(left+2*chip,y-17,left+2*chip+lib,y+17);
            const alpha = narrow() ? 104 : (compact() ? 134 : 202);
            const pick = w >= 1190 ? 70.0f : 34.0f;
            const available = w-start-left-close-custom-alpha-pick-22;
            const step = available / 17 < 36 ? available / 17 : 36.0f;
            if (action == Action.stroke || action == Action.fill)
            {
                const x = left + (action == Action.fill ? chip : 0);
                return Box(x,y-18,x+chip-4,y+18);
            }
            if (action <= Action.color15)
            {
                const x = start + (cast(int)action-Action.clearPaint)*step;
                return Box(x,y-17,x+step,y+17);
            }
            const xPick = start+17*step+5;
            if (action == Action.eyedropper)
                return Box(xPick,y-17,xPick+pick,y+17);
            if (action == Action.custom)
                return Box(xPick+pick+4,y-17,xPick+pick+4+custom,y+17);
            if (action == Action.opacity)
                return Box(w-left-close-alpha-8,y-17,w-left-close-8,y+17);
            if ((action == Action.steady) != (editor.tool == Tool.pencil)) return Box(0,0,0,0);
            return Box(w-left-close,y-17,w-left,y+17);
        }
        switch (action)
        {
            case Action.grid:    return Box(r-321, 14, r-244, 48);
            case Action.smaller: return Box(r-224, 14, r-188, 48);
            case Action.actual:  return Box(r-188, 14, r-114, 48);
            case Action.larger:  return Box(r-114, 14, r-78, 48);
            case Action.fit:     return Box(r-68, 14, r, 48);
            default:             return Box(0,0,0,0);
        }
    }

    const(wchar)[] duplicateHint() const
    {
        const folder = list.foldedActive(editor);
        final switch (editor.copyStatus(folder))
        {
            case CopyStatus.invalid: return "Finish the current edit first"w;
            case CopyStatus.locked: return "Unlock the layers, masks and objects to copy"w;
            case CopyStatus.clipping: return "Keep the clipping base and its followers in the same folder"w;
            case CopyStatus.layersFull: return "The copy would exceed 128 layers, including masks"w;
            case CopyStatus.objectsFull: return "The copy would exceed 2048 objects"w;
            case CopyStatus.ready:
                if (folder) return "Duplicate the whole folder   /   Ctrl + Shift + D"w;
                return "Duplicate this layer with its mask and attached clips   /   Ctrl + Shift + D"w;
        }
    }

    bool enabled(Action action) const
    {
        if (action == Action.cancelRegion || action == Action.regionBounds) return region.active;
        if (action == Action.regionColumn)
            return region.active && view.page == editor.layers.page && view.page.width >= figures.columns;
        if (action >= Action.region1x && action <= Action.region4x) return region.active;
        if (action == Action.regionSize) return region.active && region.bounds.valid(view.page) && view.page == editor.layers.page;
        if (action == Action.exportRegion)
            return region.active && view.page == editor.layers.page && region.bounds.pixels(view.page,region.scale).valid();
        if (action == Action.reuseRegion)
            return region.active && view.page == editor.layers.page && lastRegion.valid(view.page);
        if (region.active) return false;
        if (action == Action.radialAxis || action == Action.kaleidoscopeAxis) return placingAxis;
        if (action == Action.fewerSectors) return placingRadial() &&
            sectors > (kaleidoscope ? PencilGuide.minKaleidoscope : PencilGuide.minSectors);
        if (action == Action.moreSectors) return placingRadial() && sectors < PencilGuide.maxSectors;
        if (action >= Action.verticalAxis && action <= Action.applyMirror)
            return mirroring && (action != Action.applyMirror || fitsMirror);
        if (mirroring && !(action >= Action.grid && action <= Action.fit)) return false;
        if (action == Action.eyedropper) return !preview && editor.canPick(channel);
        if (action == Action.library) return !editor.multiple();
        if (action >= Action.studioTab && action <= Action.dismissLibrary) return libraryOpen;
        if (action >= Action.ramp0 && action <= Action.ramp5)
            return libraryOpen && !showingBrushes && editor.canGradient();
        if (action >= Action.brush0 && action <= Action.brush5)
            return libraryOpen && showingBrushes && !editor.busy() && !editor.plotting() && !editor.multiple();
        if (action == Action.stopStrip) return editor.editingGradient();
        if (action == Action.addStop)
            return editor.editingGradient() && editor.strokes[editor.selected].gradient.count() < maxStops;
        if (action == Action.dropStop || (action == Action.remove && editor.editingGradient()))
            return editor.innerStop();
        if (action >= Action.linear && action <= Action.solid) return editor.editingGradient();
        if (editor.editingGradient() && ((action >= Action.width && action <= Action.painted) ||
            action == Action.clearPaint)) return false;
        if (action == Action.setCoat) return editor.selectedCoat() != CoatState.invalid;
        if (action >= Action.setTransform && action <= Action.setClear) return editor.multiple();
        if (editor.multiple() && (action == Action.rename || action == Action.width ||
            (action >= Action.even && action <= Action.closePath))) return false;
        if (editor.protectedSelection())
        {
            if (action == Action.rename || action == Action.remove || action == Action.width ||
                (action >= Action.even && action <= Action.painted) ||
                (action >= Action.clearPaint && action <= Action.closePath) || action >= Action.duplicate)
                return false;
            if (action == Action.frame && editor.strokes[editor.selected].invisible()) return false;
        }
        if (action == Action.preview) return windowWidth >= 1200;
        if (action == Action.live) return windowWidth >= 910;
        if (action == Action.recover)
            return hasDraft && windowWidth >= 980 && button(Action.undo).left >= 535 &&
                   !named && !editor.dirty() && !editor.count;
        if (action == Action.applyExpression)
            return (expressionReference || correctionId) && savedReference && !editor.plotting() && enabled(Action.reference);
        if (action == Action.reference) return showReference() && !picking() && !dragging && !editor.busy();
        if (action == Action.objects) return windowWidth >= 1230;
        if (action >= Action.closeObjects && !list.opened) return false;
        if (action == Action.folders) return list.layers && !editor.busy() && !editor.plotting() &&
            (!editor.layers.rows[editor.folderOwner()].locked || editor.layers.rows[editor.folderOwner()].folder[0]);
        if (action == Action.clearQuery) return list.size > 0;
        if (action >= Action.blendNormal && action <= Action.cycleBlend)
            return list.layers && !editor.onMask() && (action == Action.cycleBlend) == list.tight(view.height) &&
                !editor.busy() && !editor.plotting() &&
                !editor.layers.rows[editor.layers.find(editor.activeLayer)].locked;
        if (action == Action.layerMask)
            return list.layers && !editor.busy() && !editor.plotting() &&
                (editor.onMask() || editor.layers.hasMask(editor.layers.find(editor.activeLayer)) ||
                 editor.canArrange(LayerOp.mask));
        if (action >= Action.maskHide && action <= Action.cycleMask)
            return list.layers && editor.onMask() && (action == Action.cycleMask) == list.tight(view.height) &&
                !editor.busy() && !editor.plotting() &&
                (action == Action.maskBypass || !editor.layers.rows[editor.layers.find(editor.activeLayer)].locked);
        if (action == Action.releaseMask)
            return list.layers && editor.onMask() && editor.canArrange(LayerOp.releaseMask);
        if (action == Action.layerClip)
            return list.layers && !editor.onMask() && editor.layers.find(editor.activeLayer) > 0 && editor.canArrange(editor.clipAction());
        if (action == Action.layerOpacity)
            return list.layers && (!editor.busy() || editor.part == Part.layerOpacity) &&
                !editor.plotting() && !editor.layers.rows[editor.layers.find(editor.activeLayer)].locked;
        if (action >= Action.layerAdd && action <= Action.layerLower)
        {
            if (!list.layers || editor.busy() || editor.plotting()) return false;
            if (action == Action.layerAdd) return editor.layers.count < maxLayers;
            if (action == Action.layerDuplicate) return editor.copyStatus(list.foldedActive(editor)) == CopyStatus.ready;
            const rank = editor.layers.find(editor.activeLayer);
            if (rank < 0 || editor.layers.rows[rank].locked) return false;
            if (action == Action.layerRemove) return editor.canArrange(LayerOp.remove);
            if (action == Action.layerRaise) return editor.canArrange(list.foldedActive(editor) ? LayerOp.raiseFolder : LayerOp.raise);
            if (action == Action.layerLower) return editor.canArrange(list.foldedActive(editor) ? LayerOp.lowerFolder : LayerOp.lower);
            if (action == Action.layerMove)
            {
                if (!editor.layers.writable(editor.activeLayer) || editor.protectedSelection()) return false;
                foreach (i; 0 .. editor.count)
                    if (editor.selectedAt(i) && editor.strokes[i].layer != editor.activeLayer) return true;
                return false;
            }
            return true;
        }
        if (action == Action.byPrefix)
            return list.groups && list.indexByGroup.prefixes && !editor.plotting() && !list.size;
        if (action == Action.groupName || action == Action.ungroup)
            return list.groups && editor.selected >= 0 && !editor.plotting() && !editor.protectedSelection() &&
                   (action == Action.groupName || editor.groupedSelection());
        if (list.groups && action >= Action.frame && action <= Action.lower) return false;
        if (action >= Action.frame)
        {
            if (editor.selected < 0 || editor.plotting()) return false;
            if (action == Action.raise) return editor.stepPossible(1);
            if (action == Action.lower) return editor.stepPossible(-1);
        }
        if (action == Action.rename) return windowWidth >= 980 && editor.selected >= 0;
        if (action == Action.undo) return editor.canUndo();
        if (action == Action.redo) return editor.canRedo();
        if (action == Action.remove) return editor.selected >= 0 || editor.plotting();
        if (action == Action.smaller) return view.zoom > View.minZoom;
        if (action == Action.larger) return view.zoom < View.maxZoom;
        if (action == Action.opacity) return editor.canAdjust(channel);
        if (action == Action.pressure) return editor.canPressure();
        if (action == Action.graph || action == Action.resetPressure) return pressureMode();
        if (pressureMode() && action >= Action.even && action <= Action.both) return false;
        if (action == Action.symmetry || action == Action.symmetryGuide)
            return showSymmetry() && !editor.busy() && !editor.plotting();
        if (action == Action.steady) return editor.tool == Tool.pencil && !editor.busy();
        if (action == Action.closePath) return editor.tool != Tool.pencil &&
            (editor.closedSelection() ? editor.canGradient() : editor.canClose());
        if (action == Action.clearPaint) return editor.canHide(channel);
        if (action >= Action.curve && action <= Action.path) return !editor.plotting();
        if (action >= Action.even && action <= Action.painted)
            return editor.tool != Tool.eraser && editor.shapeStyle() == (action >= Action.outlineOnly);
        return true;
    }

    Action hit(Point p) const
    {
        if (view.contains(p)) return Action.none;
        foreach (i; 1 .. cast(int)Action.max + 1)
        {
            if (mirroring && !(i >= Action.verticalAxis && i <= Action.applyMirror) &&
                !(i >= Action.grid && i <= Action.fit)) continue;
            if (editor.editingGradient() && i >= Action.curve && i <= Action.path) continue;
            const b = button(cast(Action)i);
            if (p.x >= b.left && p.x < b.right && p.y >= b.top && p.y < b.bottom)
                return cast(Action)i;
        }
        return Action.none;
    }

    uint currentColor() const
    {
        if (editor.editingGradient()) return editor.currentStop().rgb;
        return editor.style().paint.rgb(channel);
    }

    void chooseColor(uint rgb)
    {
        if (editor.editingGradient()) editor.colorStop(rgb);
        else editor.paint(channel,rgb);
    }

    void syncChannel()
    {
        editor.syncGradient();
        if (editor.editingGradient()) channel = Channel.fill;
        const id = editor.selected < 0 ? 0 : editor.strokes[editor.selected].id;
        if (id && id != channelObject && !editor.multiple())
        {
            const paint = editor.style().paint;
            if (!editor.closedSelection() || !paint.solid) channel = Channel.stroke;
            else if (!paint.outline) channel = Channel.fill;
        }
        channelObject = editor.multiple() ? 0 : id;
    }

    Box stopTrack() const
    {
        const b = button(Action.stopStrip);
        return Box(b.left+11,80,b.right-11,95);
    }

    double stripPosition(double x) const
    {
        const b = stopTrack();
        return 100*clamp((x-b.left)/(b.right-b.left),0,1);
    }

    bool beginStrip(double x)
    {
        const b = stopTrack();
        return editor.beginStrip(stripPosition(x),850/(b.right-b.left));
    }

    Box layerOpacityTrack() const
    {
        const b = button(Action.layerOpacity);
        const y = (b.top+b.bottom)/2;
        if (list.tight(view.height)) return Box(b.left+59,y-2,b.right-45,y+2);
        return Box(b.left+100,y-2,b.right-53,y+2);
    }

    void updateLayerOpacity(double x)
    {
        const b = layerOpacityTrack();
        editor.previewLayerOpacity(cast(int)(clamp((x-b.left)/(b.right-b.left),0,1)*100+0.5));
    }

    Box opacityTrack() const
    {
        const b = button(Action.opacity);
        const y = (b.top+b.bottom)/2;
        return Box(b.left+(compact() ? 10 : 65),y-2,b.right-46,y+2);
    }

    void updateOpacity(double x)
    {
        const b = opacityTrack();
        editor.previewOpacity(cast(int)(clamp((x-b.left)/(b.right-b.left),0,1)*100+0.5));
    }

    void updateWidth(double x)
    {
        const b = button(Action.width);
        const t = clamp((x-b.left-7)/(b.right-b.left-14),0,1);
        if (editor.tool == Tool.eraser) editor.previewWidth(cast(int)(1 + t*(maxWidth-1) + 0.5));
        else editor.previewWidth(cast(int)(1 + t*(2*maxWidth-1) + 0.5)*0.5f);
    }

    void transformSelection(Action action)
    {
        if (editor.busy() || editor.plotting() || editor.selected < 0 || editor.protectedSelection())
        {
            report = "Select a visible, unlocked object first"w;
            return;
        }
        focus = Action.none;
        if (action == Action.transformBox)
        {
            editor.use(editor.transforming() ? Tool.edit : Tool.transformBox);
            return;
        }
        if (!editor.transformObject(action == Action.flipX ? -1 : 1,
                                    action == Action.flipY ? -1 : 1,action == Action.turn ? 90 : 0))
            report = "Keep all anchors on the page"w;
    }

    void activate(Action action)
    {
        if (!enabled(action)) return;
        if (action >= Action.region1x && action <= Action.region4x)
        {
            region.scale = RegionScale(100u << (cast(int)action-Action.region1x));
            return;
        }
        if (action == Action.reuseRegion)
        {
            applyBounds(view.page,lastRegion);
            return;
        }
        editor.full = false;
        if (action >= Action.color0 && action <= Action.color15)
        {
            chooseColor(colors().colors[cast(int)action-Action.color0]);
            return;
        }
        if (action >= Action.brush0 && action <= Action.brush5)
        {
            if (editor.chooseBrush(cast(int)action-Action.brush0))
            {
                channel = Channel.stroke;
                pressureOpen = false;
                paletteNotice = "Brush ready   /   W to adjust pressure"w;
            }
            return;
        }
        if (action >= Action.studioTab && action <= Action.brushesTab)
        {
            showingBrushes = action == Action.brushesTab;
            if (!showingBrushes) pageIndex = cast(int)action-Action.studioTab;
            paletteNotice = null;
            return;
        }
        if (action >= Action.ramp0 && action <= Action.ramp5)
        {
            if (editor.applyPreset(colors().ramps[cast(int)action-Action.ramp0]))
                channel = Channel.fill;
            return;
        }
        switch (action)
        {
            case Action.library: case Action.dismissLibrary: toggleLibrary(); break;
            case Action.setTransform: transformSelection(Action.transformBox); break;
            case Action.setFrame: frameSelection(editor,view); break;
            case Action.setDuplicate: editor.duplicate(); break;
            case Action.mirror: case Action.setMirror: startMirror(false); break;
            case Action.radialAxis:
                kaleidoscope = false;
                if (!sectors) sectors = PencilGuide.defaultSectors;
                break;
            case Action.kaleidoscopeAxis:
                kaleidoscope = true;
                if (!sectors) sectors = PencilGuide.defaultKaleidoscope;
                else if (sectors < PencilGuide.minKaleidoscope) sectors = PencilGuide.minKaleidoscope;
                else if (sectors % 2) ++sectors;
                break;
            case Action.fewerSectors: sectors -= kaleidoscope ? 2 : 1; break;
            case Action.moreSectors: sectors += kaleidoscope ? 2 : 1; break;
            case Action.centerAxis:
                if (placingRadial()) radialCenter = editor.layers.page.middle();
                else startMirror(guide.horizontal);
                break;
            case Action.verticalAxis: case Action.horizontalAxis:
                startMirror(action == Action.horizontalAxis);
                break;
            case Action.cancelMirror: case Action.applyMirror:
                finishMirror(action == Action.applyMirror);
                break;
            case Action.setCoat: editor.setCoat(editor.selectedCoat() == CoatState.separate); break;
            case Action.setHide: editor.toggleSelectedState(false); break;
            case Action.setLock: editor.toggleSelectedState(true); break;
            case Action.setClear: editor.selected = -1; editor.use(Tool.edit); break;
            case Action.transformBox: case Action.flipX: case Action.flipY: case Action.turn:
                transformSelection(action);
                break;
            case Action.preview: togglePreview(); break;
            case Action.objects: showList(!list.opened); break;
            case Action.closeObjects: showList(false); break;
            case Action.clearQuery: list.reset(); break;
            case Action.objectTab: case Action.groupTab: case Action.layerTab:
                list.showGroups(action == Action.groupTab);
                list.layers = action == Action.layerTab;
                list.reset();
                focus = Action.none;
                break;
            case Action.blendNormal: case Action.blendMultiply: case Action.blendScreen:
                editor.setLayerMode(cast(Blend)(action-Action.blendNormal));
                break;
            case Action.cycleBlend:
                editor.setLayerMode(cast(Blend)((editor.layerMode()+1)%blendNames.length));
                break;
            case Action.layerAdd:
                // The initial name is unique even after arbitrary renames.
                for (uint n = 1; n <= maxLayers+1; ++n)
                {
                    Label name;
                    foreach (c; "Layer "w) name.data[name.count++] = c;
                    name.number(n);
                    bool taken;
                    foreach (ref row; editor.layers.rows[0..editor.layers.count])
                        if (row.name == layerName(name.text())) { taken = true; break; }
                    if (taken) continue;
                    editor.changeLayer(LayerOp.add,editor.layers.freeId(),name.text());
                    break;
                }
                list.reset();
                break;
            case Action.layerDuplicate:
                if (editor.duplicateLayer(list.foldedActive(editor))) list.reset();
                break;
            case Action.layerMask:
                if (editor.focusMask()) list.reset();
                break;
            case Action.maskHide: editor.changeLayer(LayerOp.conceal,editor.activeLayer); break;
            case Action.maskReveal: editor.changeLayer(LayerOp.reveal,editor.activeLayer); break;
            case Action.maskBypass: editor.changeLayer(LayerOp.visibility,editor.activeLayer); break;
            case Action.cycleMask:
                editor.changeLayer(editor.layers.rows[editor.layers.find(editor.activeLayer)].mask == Mask.hide ?
                                   LayerOp.reveal : LayerOp.conceal,editor.activeLayer);
                break;
            case Action.releaseMask: editor.changeLayer(LayerOp.releaseMask,editor.activeLayer); break;
            case Action.layerClip: editor.changeLayer(editor.clipAction(),editor.activeLayer); break;
            case Action.layerRemove: editor.changeLayer(LayerOp.remove,editor.activeLayer); break;
            case Action.layerMove: editor.changeLayer(LayerOp.assign,editor.activeLayer); break;
            case Action.layerRaise: case Action.layerLower:
                if (list.foldedActive(editor)) editor.moveActiveFolder(action == Action.layerRaise);
                else editor.changeLayer(action == Action.layerRaise ? LayerOp.raise : LayerOp.lower,editor.activeLayer);
                break;
            case Action.ungroup: editor.setGroup(null); list.reset(); break;
            case Action.byPrefix: editor.groupByPrefix(); list.reset(); break;
            case Action.frame: frameSelection(editor,view); break;
            case Action.duplicate: editor.duplicate(); break;
            case Action.raise: editor.stepOrder(1); break;
            case Action.lower: editor.stepOrder(-1); break;
            case Action.undo:    editor.undo(); break;
            case Action.redo:    editor.redo(); break;
            case Action.remove:
                if (editor.editingGradient()) editor.deleteStop();
                else editor.erase();
                break;
            case Action.curve: case Action.pencil: case Action.eraser: case Action.edit: case Action.pan:
            case Action.ellipse: case Action.box: case Action.path:
                pressureOpen = false;
                editor.use(cast(Tool)(cast(int)action-Action.curve));
                if (action == Action.curve || action == Action.pencil) channel = Channel.stroke;
                if (action >= Action.ellipse) channel = Channel.fill;
                break;
            case Action.pressure: pressureOpen = !pressureOpen; inkPage = 0; break;
            case Action.resetPressure: if (inkPage) editor.resetInk(); else editor.resetPressure(); break;
            case Action.graph: break;
            case Action.steady: editor.cycleStabilizer(); break;
            case Action.symmetry:
                if (editor.setSymmetry(!editor.symmetryOn(),editor.symmetryGuide()))
                    report = editor.symmetryOn() ? "Symmetry on   /   Shift + Y for settings"w :
                                                  "Symmetry off"w;
                break;
            case Action.symmetryGuide: editSymmetryAxis(); break;
            case Action.layerOpacity: case Action.opacity: focus = action; break;
            case Action.width:   focus = Action.width; break;
            case Action.even: case Action.start: case Action.end: case Action.both:
                editor.setProfile(cast(Profile)(cast(int)action - Action.even));
                break;
            case Action.outlineOnly: case Action.fillOnly: case Action.painted:
                editor.appearance(action != Action.fillOnly, action != Action.outlineOnly);
                if (action != Action.painted) channel = action == Action.fillOnly ? Channel.fill : Channel.stroke;
                break;
            case Action.stopStrip: editor.nextStop(); break;
            case Action.addStop: editor.addStop(); break;
            case Action.dropStop: editor.deleteStop(); break;
            case Action.linear: editor.setGradient(FillKind.linear); break;
            case Action.radial: editor.setGradient(FillKind.radial); break;
            case Action.swapColors: editor.swapStops(); break;
            case Action.resetAxis: editor.setGradient(editor.strokes[editor.selected].gradient.kind,true); break;
            case Action.solid: editor.setGradient(FillKind.solid); focus = Action.none; break;
            case Action.stroke: case Action.fill:
                if (editor.editingGradient()) editor.selectStop(action == Action.stroke ? 0 : maxStops);
                else channel = action == Action.fill ? Channel.fill : Channel.stroke;
                break;
            case Action.clearPaint: editor.paint(channel,0,true); break;
            case Action.closePath:
                if (editor.closedSelection())
                {
                    editor.toggleGradient();
                    channel = Channel.fill;
                    focus = Action.none;
                }
                else editor.closePath();
                break;
            case Action.grid:
                grid = !grid;
                if (!grid) editor.snapGrid = false;
                break;
            case Action.smaller: view.wheel(view.midpoint(), -120); break;
            case Action.larger:  view.wheel(view.midpoint(), 120); break;
            case Action.fit:     view.fit(); break;
            case Action.actual:  view.actualSize(); break;
            default: break;
        }
    }
}

private enum accent = 0xff956b;
private enum light = 0xf2f3f5;
private enum muted = 0xb5b7c2;
private enum chrome = 0x25262c;
private enum border = 0x414249;
private enum pad = 0x191a1f;

private Color color(uint rgb, float alpha = 1)
{
    return Color((rgb >> 16) / 255.0f, ((rgb >> 8) & 255) / 255.0f,
                 (rgb & 255) / 255.0f, alpha);
}

// Tiny stack formatter for the toolbar and live document coordinates.
private struct Label
{
    wchar[48] data = void;
    uint count;

    void add(wstring s)
    {
        foreach (c; s) data[count++] = c;
    }

    void lineWidth(float width)
    {
        number(cast(uint)width);
        if (width != cast(uint)width) add(".5"w);
    }

    void number(uint n)
    {
        if (n >= 10) number(n / 10);
        data[count++] = cast(wchar)('0' + n % 10);
    }

    void guidePosition(double value)
    {
        const whole = cast(uint)value;
        number(whole);
        if (value != whole)
        {
            data[count++] = '.';
            data[count++] = '5';
        }
    }

    void hexColor(uint rgb)
    {
        const code = colorCode(rgb);
        foreach (c; code[0..7]) data[count++] = c;
    }

    void percent(double zoom)
    {
        const tenths = cast(uint)(zoom * 1000 + 0.5);
        number(tenths / 10);
        if (tenths % 10)
        {
            data[count++] = '.';
            number(tenths % 10);
        }
        data[count++] = '%';
    }

    const(wchar)[] text() const { return data[0 .. count]; }
}

struct Renderer
{
    private Factory factory;
    private WindowTarget target;
    private SolidBrush brush;
    private BitmapBrush checks;
    private WriteFactory writing;
    private TextFormat title, caption, buttonFont, keyFont;
    private Pixels size;
    private InkCache paths;
    private BlendCanvas blended;
    private BlendCanvas overview, referenceBlend;
    private InkCache overviewInk, referenceInk;

    bool initialize()
    {
        factory = createFactory();
        writing = createWriteFactory();
        return factory !is null && writing !is null &&
               prepare(writing, title, 18, 600) &&
               prepare(writing, caption, 13, 400) &&
               prepare(writing, buttonFont, 14, 600, true) &&
               prepare(writing, keyFont, 12, 600, true);
    }

    void discard()
    {
        paths.trim(0);
        paths.clearTips();
        referenceInk.trim(0);
        referenceInk.clearTips();
        blended.clear();
        referenceBlend.clear();
        discardOverview();
        release(checks);
        release(brush);
        release(target);
    }

    void close()
    {
        discard();
        release(title);
        release(caption);
        release(buttonFont);
        release(keyFont);
        release(writing);
        release(factory);
    }

    private bool ready(HWND hwnd, Pixels next)
    {
        if (target !is null && (size.w != next.w || size.h != next.h))
        {
            // Fixed-size test bitmaps lack the window target's resize method.
            version (WorkspaceTests) if (!hwnd) return false;
            if (target.resize(&next) < 0) discard();
        }
        size = next;
        if (target !is null) return true;
        TargetOptions options;
        auto window = WindowOptions(hwnd, next, 0);
        if (factory.createWindowTarget(&options, &window, &target) < 0)
        {
            options.kind = 1; // Software fallback.
            if (factory.createWindowTarget(&options, &window, &target) < 0) return false;
        }
        return prepareBrush();
    }

    version (WorkspaceTests)
    {
        import studio.platform.png : CanvasProbe;

        bool attachProbe(ref CanvasProbe probe, Pixels next)
        {
            discard();
            size = next;
            return probe.open(factory,next,target) && prepareBrush();
        }

        bool hasGridBrush() const { return checks !is null; }

        bool fullPass;
        void clearSnapshots() { blended.clear(); referenceBlend.clear(); overview.clear(); }
        size_t skippedRows() const { return paths.skippedRows(); }
        size_t pathRows() const { return paths.rowCount(); }
        size_t blendRows() const { return blended.rowCount(); }
        size_t otherRows() const
        {
            return referenceInk.rowCount() + overviewInk.rowCount() +
                   referenceBlend.rowCount() + overview.rowCount();
        }
    }

    private bool prepareBrush()
    {
        auto initial = color(light);
        if (target.createSolidBrush(&initial, null, &brush) < 0)
        {
            discard();
            return false;
        }
        return true;
    }

    // Both desktops own the same Direct2D lifetime and device-loss path.
    bool paintDesktop(D)(HWND hwnd, Pixels next, ref D desk)
    {
        if (!next.w || !next.h) return true;
        foreach (attempt; 0 .. 2)
        {
            if (!ready(hwnd,next)) return false;
            target.setDpi(desk.dpi,desk.dpi);
            target.begin();
            desk.draw(target,brush,caption,keyFont);
            const hr = target.end(null,null);
            if (hr >= 0) return true;
            discard();
            if (hr != recreateTarget) return false;
        }
        return false;
    }

    bool paint(HWND hwnd, Pixels next, ref const Workspace ui)
    {
        if (!next.w || !next.h) return true;
        foreach (attempt; 0 .. 2)
        {
            if (!ready(hwnd, next)) return false;
            const dpi = cast(float)(ui.view.pixelRatio * 96);
            target.setDpi(dpi, dpi);
            target.begin();
            auto background = color(pad);
            target.clear(&background);
            const drawn = canvas(ui);
            if (ui.showReference()) referencePane(ui);
            else
            {
                referenceInk.trim(0);
                referenceInk.clearTips();
                referenceBlend.clear();
            }
            if (ui.pose.editing) poseTools(ui);
            else if (ui.region.active) regionTools(ui);
            else if (!ui.preview)
            {
                if (ui.list.opened)
                {
                    objectPanel(ui);
                    if (ui.mirroring) rect(Box(cast(float)ui.panelLeft(),header,cast(float)ui.windowWidth,
                                              ui.paintTop()-ui.extra()),pad,0.42f);
                }
                toolbar(ui);
                if (ui.libraryOpen)
                {
                    libraryPanel(ui);
                    if (ui.mirroring) rect(Box(0,ui.paintTop()-drawer,cast(float)ui.windowWidth,ui.paintTop()),pad,0.42f);
                }
                paintTools(ui);
                status(ui);
            }
            const hr = target.end(null, null);
            if (hr >= 0) return drawn;
            discard();
            if (hr != recreateTarget) return false;
        }
        return false;
    }

    private SolidBrush ink(uint rgb, float alpha = 1)
    {
        auto c = color(rgb, alpha);
        brush.setColor(&c);
        return brush;
    }

    private void rect(Box b, uint rgb, float a = 1)
    {
        target.fill(&b, ink(rgb, a));
    }

    private void panel(Box b, float radius, uint rgb, bool outline = false)
    {
        auto shape = Rounded(b, radius, radius);
        if (outline) target.rounded(&shape, ink(rgb), 1, null);
        else target.fillRounded(&shape, ink(rgb));
    }

    private void line(float x, float y, float x2, float y2, uint rgb, float weight = 1.5f)
    {
        target.line(XY(x,y), XY(x2,y2), ink(rgb), weight, null);
    }

    private void label(const(wchar)[] s, TextFormat font, Box b, uint rgb)
    {
        target.drawText(s.ptr, cast(uint)s.length, font, &b, ink(rgb), 2, 0);
    }

    private InkCrop paneCrop(ref const View view) const
    {
        version (WorkspaceTests) if (fullPass) return InkCrop.init;
        return InkCrop(view,16);
    }

    private bool canvas(ref const Workspace ui)
    {
        const view = ui.view;
        const w = cast(float)view.width;
        const top = cast(float)view.top;
        const bottom = cast(float)(view.top + view.height);
        auto clip = Box(0, top, w, bottom);
        target.pushClip(&clip, 1);
        const a = view.screen(Point());
        const b = view.screen(Point(view.page.width, view.page.height));
        const page = Box(cast(float)a.x, cast(float)a.y, cast(float)b.x, cast(float)b.y);

        // A quiet pasteboard texture stays fixed while the page moves.
        ink(0x32333b);
        for (float y = top + 12; y < bottom; y += 24)
            for (float x = 12; x < w; x += 24)
            {
                if (x > a.x && x < b.x && y > a.y && y < b.y) continue;
                auto dot = Oval(XY(x, y), 0.85f, 0.85f);
                target.fillEllipse(&dot, brush);
            }

        foreach (i; 1 .. 9)
        {
            const d = i * 1.5f;
            rect(Box(page.left-d, page.top-d+4, page.right+d, page.bottom+d+4), 0, 0.047f);
        }
        if (ui.transparency) transparencyGrid(page,clip);
        else rect(page, 0xffffff);
        if (ui.grid && !ui.preview && !ui.region.active && !ui.picking()) drawGrid(ui.view, page, clip);
        target.pushClip(&page,1);
        if (ui.tracePose()) drawPose(ui,true);
        if (ui.showFigureGuides()) figureGuides(ui.view,ui.figures,page,clip);
        if (ui.showFace()) faceGuides(ui.view,ui.figures,ui.face,clip);
        if (ui.showLandmarks())
        {
            foreach (i; 0 .. Landmarks.count)
            {
                const y = cast(float)view.screen(Point(0,ui.landmarks.level(view.page,ui.figures,i))).y;
                if (y >= clip.top && y < clip.bottom)
                    line(clip.left,y,clip.right,y,i == ui.movingLandmark ? 0xb73d18 : 0xe19978,1.4f);
            }
        }
        // Draw the working guide below ink. It never enters exports or Live previews.
        const paired = !ui.pose.editing && ui.showSymmetry() && ui.editor.symmetryOn() && !ui.picking();
        const layout = ui.editor.symmetryGuide();
        if (paired)
        {
            if (layout.sectors) radialGuide(ui,layout,true);
            else mirrorGuide(ui,clip,true);
        }
        const scene = ui.mirroring && !ui.placingAxis && ui.fitsMirror ?
            ui.editor.mirrorPreview() : ui.bindingScene();
        const mix = ui.grayscale || needsBlend(scene);
        paths.crop = paneCrop(ui.view);
        if (!mix) blended.clear();
        const ok = mix ? blended.draw(factory,target,paths,ui.view,scene,ui.grayscale) :
                         paths.draw(factory,target,ink(0x1b1b25),ui.view,scene);
        if (ok && !ui.pose.editing && !ui.editor.previewingPaint() && !ui.editor.previewingGeometry() && !ui.mirroring && !ui.preview && !ui.region.active && ui.editor.multiple() && !ui.dragging && !ui.isPan() && !ui.editor.transforming())
            paths.highlight(target,ink(0xe64a14,0.93f),ui.view,ui.editor.selectedMask());
        target.popClip();
        if (ui.pose.editing) drawPose(ui,false);
        else if (ui.region.active) regionOverlay(ui,page);
        else if (ui.placingRadial())
        {
            target.pushClip(&page,1);
            radialGuide(ui,ui.stagedGuide(),false);
            target.popClip();
        }
        else if (ui.mirroring) mirrorGuide(ui,clip);
        else if (ui.picking())
        {
            if (ui.inside && view.contains(ui.pointer) && !ui.isPan() && !ui.dragging) loupe(ui);
        }
        else if (!ui.preview && ui.editor.tool == Tool.eraser && ui.inside && view.contains(ui.pointer) &&
                 !ui.dragging && !ui.isPan() && (ui.editor.part == Part.eraser || inPage(view.document(ui.pointer),view.page)))
        {
            const r = cast(float)(ui.editor.shownWidth()*view.scale()/2);
            const cursor = Oval(XY(cast(float)ui.pointer.x,cast(float)ui.pointer.y),r,r);
            target.ellipse(&cursor,ink(0xffffff,0.95f),3,null);
            target.ellipse(&cursor,ink(0xc03c13),1.4f,null);
        }
        else if (!ui.preview && ui.editor.tool == Tool.pencil && ui.inside && view.contains(ui.pointer) &&
                 !ui.dragging && !ui.isPan() && !ui.editor.busy() && inPage(view.document(ui.pointer),view.page))
        {
            const r = cast(float)(ui.editor.pen.width*view.scale()/2);
            if (paired)
            {
                const p = view.document(ui.pointer);
                const radius = r < 3 ? 3.0f : r;
                bool valid = true;
                foreach (i; 1 .. layout.instances())
                {
                    const mapping = layout.mapping(i);
                    if (!mapping.fits(p)) { valid = false; continue; }
                    const ghost = view.screen(mapping.map(p));
                    const echo = Oval(XY(cast(float)ghost.x,cast(float)ghost.y),radius,radius);
                    target.ellipse(&echo,ink(0xffffff,0.9f),3,null);
                    target.ellipse(&echo,ink(0x00867c),1.6f,null);
                }
                if (!valid)
                {
                    const x = cast(float)ui.pointer.x, y = cast(float)ui.pointer.y;
                    const warning = Oval(XY(x,y),radius+3,radius+3);
                    target.ellipse(&warning,ink(0xe34942),1.8f,null);
                    line(x-5,y+5,x+5,y-5,0xe34942,2);
                }
            }
            if (r >= 4)
            {
                const cursor = Oval(XY(cast(float)ui.pointer.x,cast(float)ui.pointer.y),r,r);
                target.ellipse(&cursor,ink(0xffffff,0.9f),2.6f,null);
                target.ellipse(&cursor,ink(ui.editor.pen.paint.stroke),1.2f,null);
            }
        }
        else if (!ui.preview && ui.editor.part == Part.marquee)
        {
            const area = ui.editor.area.box();
            const p = ui.view.screen(Point(area.left,area.top)), q = ui.view.screen(Point(area.right,area.bottom));
            const r = Box(cast(float)p.x,cast(float)p.y,cast(float)q.x,cast(float)q.y);
            rect(r,0xe56436,0.13f);
            target.rectangle(&r,ink(0xffffff),2.6f,null);
            target.rectangle(&r,ink(0xd95122),1.2f,null);
        }
        else if (!ui.preview && ui.editor.plotting()) contourControls(ui,ui.editor.draft,true);
        else if (!ui.preview && !ui.editor.previewingPaint() && !ui.editor.previewingGeometry() && ui.editor.selected >= 0 && !ui.editor.protectedSelection() &&
                 ui.editor.tool != Tool.pan && !ui.dragging)
        {
            const s = &ui.editor.strokes[ui.editor.selected];
            if (ui.editor.editingGradient() || ui.editor.part == Part.fillAxis) gradientControls(ui,*s);
            else if (ui.editor.transforming()) transformControls(ui);
            else if (ui.editor.multiple())
            {
                const f = ui.editor.frame(ui.view);
                const p = f.handle(Grip.nw), q = f.handle(Grip.se);
                const r = Box(cast(float)p.x,cast(float)p.y,cast(float)q.x,cast(float)q.y);
                target.rectangle(&r,ink(0xffffff,0.85f),2.6f,null);
                target.rectangle(&r,ink(0xd95122),1.2f,null);
            }
            else if (s.closed())
            {
                contourControls(ui,s.loop,false);
                if (ui.editor.part == Part.draw && ui.editor.fromCenter)
                    crosshair(ui.view.screen(times(plus(s.a,s.b),0.5)));
            }
            else controls(ui,*s);
            if (ui.editor.part == Part.bend)
            {
                const p = ui.view.screen(ui.editor.bendPosition());
                const mark = Oval(XY(cast(float)p.x,cast(float)p.y),5,5);
                target.fillEllipse(&mark,ink(ui.editor.bendRejected() ? 0xcd2c32 : 0x00867c));
                target.ellipse(&mark,ink(0xffffff),1.6f,null);
            }
        }
        if (ui.showMatches()) matchingPointers(ui,page);
        if (ui.showLandmarks()) landmarkLabels(ui,page);
        const n = ui.navigator();
        if (n.visible()) drawNavigator(ui,n);
        else discardOverview();
        target.popClip();
        return ok;
    }

    private void referencePane(ref const Workspace ui)
    {
        const local = ui.referenceView();
        const x = cast(float)ui.view.width;
        const top = cast(float)local.top, bottom = cast(float)(local.top+local.height);
        auto clip = Box(x,top,cast(float)ui.panelLeft(),bottom);
        target.pushClip(&clip,1);
        scope(exit) target.popClip();
        rect(clip,0x1e2228);

        // Workspace furniture and vector paths use absolute client coordinates.
        // The blend bitmap has its own local origin and is translated once.
        View v = local;
        v.center.x -= x/v.scale();
        const col = ui.referenceColumn();
        const span = cast(double)v.page.width/ui.figures.columns;
        const a = v.screen(Point(ui.wholeReference() ? 0 : span*col,0));
        const b = v.screen(Point(ui.wholeReference() ? v.page.width : span*(col+1),v.page.height));
        const page = Box(cast(float)a.x,cast(float)a.y,cast(float)b.x,cast(float)b.y);
        if (page.left < clip.right && page.right > clip.left && page.top < bottom && page.bottom > top)
        {
            target.pushClip(&page,1);
            if (ui.transparency) transparencyGrid(page,clip);
            else rect(page,0xffffff);
            if (ui.showFigureGuides())
            {
                const left = cast(float)v.screen(Point()).x;
                const right = cast(float)v.screen(Point(v.page.width,0)).x;
                figureGuides(v,ui.figures,Box(left,page.top,right,page.bottom),clip);
                if (ui.showFace()) faceGuides(v,ui.figures,ui.face,clip);
            }
            if (ui.showLandmarks())
                foreach (i; 0 .. Landmarks.count)
                {
                    const y = cast(float)v.screen(Point(0,ui.landmarks.level(v.page,ui.figures,i))).y;
                    line(x,y,clip.right,y,i == ui.movingLandmark ? 0xb73d18 : 0xe19978,1.4f);
                }
            const scene = ui.savedReference ? ui.savedReference.content() : ui.editor.scene();
            // Use the local pane before the client-coordinate translation.
            // Its visibility and cached highlights are independent of the main view.
            auto cache = &referenceInk;
            cache.crop = paneCrop(local);
            bool ok;
            const gray = ui.compareValues ? !ui.grayscale : ui.grayscale;
            if (gray || needsBlend(scene))
            {
                const shift = Matrix(1,0,0,1,x,0);
                target.transform(&shift);
                ok = referenceBlend.draw(factory,target,*cache,local,scene,gray);
                const identity = Matrix.init;
                target.transform(&identity);
            }
            else
            {
                referenceBlend.clear();
                ok = cache.draw(factory,target,ink(0x1b1b25),v,scene);
            }
            if (ok && ui.showMatches())
            {
                const p = ui.view.document(ui.pointer);
                if (ui.wholeReference()) crosshair(v.screen(p));
                else if (ui.figures.columnAt(v.page,p.x) == ui.workingColumn())
                    crosshair(v.screen(ui.figures.corresponding(v.page,p,col)));
            }
            target.popClip();
            if (!ok)
            {
                rect(clip,pad);
                label("Reference unavailable"w,keyFont,clip,muted);
            }
        }
        rect(Box(x,top,x+2,bottom),0x474e59);
        if (ui.savedReference)
        {
            const bar = ui.referenceBar();
            const close = ui.button(Action.reference);
            const first = (ui.expressionReference || ui.correctionId) ? ui.button(Action.applyExpression) : close;
            const title = Box(bar.left,bar.top,first.left-6,bar.bottom);
            panel(title,6,chrome);
            label(ui.referenceName.length ? ui.referenceName : "Saved"w,keyFont,
                  Box(title.left+4,title.top,title.right-4,title.bottom),0xa2e9df);
            const over = ui.inside ? ui.hit(ui.pointer) : Action.none;
            foreach (action; [Action.applyExpression,Action.reference])
            {
                const apply = action == Action.applyExpression;
                if (apply && !ui.expressionReference && !ui.correctionId) continue;
                const control = ui.button(action);
                const enabled = ui.enabled(action);
                const hot = enabled && over == action;
                const pressed = hot && ui.pressed == action;
                const fill = !enabled ? chrome : apply ?
                    (pressed ? 0x22584f : hot ? 0x32776b : 0x275f57) :
                    (pressed ? 0x363840 : hot ? 0x484b55 : 0x333640);
                panel(control,6,fill);
                if (enabled && (ui.focus == action || hot)) panel(control,6,apply ? 0xa2e9df : light,true);
                label(apply ? "Apply"w : ui.correctionId ? "Discard"w : "Close"w,keyFont,control,enabled ? light : muted);
            }
            return;
        }
        static immutable wstring[4] names = ["Front"w,"Side"w,"Back"w,"Three-quarter"w];
        Label tag;
        if (ui.compareValues)
            tag.add(ui.grayscale ? "Grayscale   →   Color"w : "Color   →   Grayscale"w);
        else
        {
            tag.add(names[ui.workingColumn()]);
            tag.add("   →   "w);
            tag.add(names[col]);
        }
        const box = ui.button(Action.reference);
        const hot = ui.enabled(Action.reference) && ((ui.inside && ui.hit(ui.pointer) == Action.reference) ||
            ui.focus == Action.reference);
        const pinned = ui.pinnedReference == col;
        const tone = pinned ? 0xffbb95 : 0xa2e9df;
        panel(box,6,hot ? 0x383c46 : chrome);
        if (hot) panel(box,6,tone,true);
        const end = box.right, mid = box.top+15;
        label(tag.text(),keyFont,Box(box.left,box.top,end-66,box.bottom),tone);
        if (ui.compareValues)
        {
            label("Swap"w,keyFont,Box(end-60,box.top,end-5,box.bottom),light);
            return;
        }
        label(pinned ? "Pinned"w : "Auto"w,keyFont,Box(end-71,box.top,end-22,box.bottom),light);
        line(end-18,mid-2,end-14,mid+2,tone,1.4f);
        line(end-14,mid+2,end-10,mid-2,tone,1.4f);
    }

    private void crosshair(Point q)
    {
        const x = cast(float)q.x, y = cast(float)q.y;
        const ring = Oval(XY(x,y),6,6);
        target.ellipse(&ring,ink(0xffffff),3.5f,null);
        target.ellipse(&ring,ink(0x075c66),1.6f,null);
        line(x-10,y,x+10,y,0xffffff,3);
        line(x,y-10,x,y+10,0xffffff,3);
        line(x-10,y,x+10,y,0x087d82,1.5f);
        line(x,y-10,x,y+10,0x087d82,1.5f);
    }

    private void matchingPointers(ref const Workspace ui, Box page)
    {
        const view = ui.view;
        const p = view.document(ui.pointer);
        const source = ui.figures.columnAt(view.page,p.x);
        target.pushClip(&page,1);
        foreach (i; 0 .. ui.figures.columns)
        {
            if (i == source) continue;
            const q = view.screen(ui.figures.corresponding(view.page,p,i));
            if (!view.contains(q)) continue;
            crosshair(q);
        }
        target.popClip();
    }

    private void landmarkLabels(ref const Workspace ui, Box page)
    {
        static immutable wstring[Landmarks.count] names = ["Shoulders"w,"Waist"w,"Hips"w,"Knees"w];
        const layout = ui.landmarkLayout();
        const hover = ui.inside ? ui.landmarkAt(ui.pointer) : -1;
        foreach (i,b; layout.tags)
        {
            if (!layout.shown[i]) continue;
            const hot = ui.movingLandmark == i || hover == i;
            const mid = (b.top+b.bottom)/2;
            const x = page.right < b.left ? page.right : b.left-8;
            line(x,layout.y[i],b.left,mid,0xd9754b,1.5f);
            panel(b,5,hot ? 0x80391e : 0x49332f);
            panel(b,5,hot ? 0xff956b : 0x915942,true);
            label(names[i],keyFont,Box(b.left,b.top,b.left+76,b.bottom),0xfff2ec);
            Label value;
            value.number(ui.landmarks.percent[i]);
            value.add("%"w);
            label(value.text(),keyFont,Box(b.left+76,b.top,b.right-1,b.bottom),0xffbb95);
        }
    }

    private void discardOverview()
    {
        overview.clear();
        overviewInk.trim(0);
    }

    private void drawNavigator(ref const Workspace ui, ref const Navigator n)
    {
        const c = n.card, b = n.paper;
        panel(Box(c.left-2,c.top+2,c.right+2,c.bottom+4),9,0x15161a);
        panel(c,8,chrome);
        panel(c,8,0x575963,true);
        label("Navigator"w,buttonFont,Box(c.left+4,c.top,c.left+86,c.top+30),light);
        label("F6"w,keyFont,Box(c.right-62,c.top,c.right-30,c.top+30),muted);
        const x = c.right-15, y = c.top+15;
        const tint = ui.inside && n.closeAt(ui.pointer) ? accent : muted;
        line(x-4,y-4,x+4,y+4,tint);
        line(x-4,y+4,x+4,y-4,tint);
        rect(Box(c.left+10,c.top+30,c.right-10,c.bottom-10),pad);
        rect(b,0xffffff);
        target.pushClip(&b,1);
        const shift = Matrix(1,0,0,1,b.left,b.top);
        target.transform(&shift);
        // Reuse the artwork bitmap while panning. A different scene, including
        // an in-progress stroke or Live replacement, immediately recomposes it.
        const ok = overview.draw(factory,target,overviewInk,n.mini,ui.editor.scene(),ui.grayscale);
        const identity = Matrix.init;
        target.transform(&identity);
        target.popClip();
        if (!ok)
        {
            rect(b,pad);
            label("View unavailable"w,keyFont,c,muted);
            return;
        }
        const f = n.locator(ui.view);
        if (f.right <= f.left || f.bottom <= f.top)
        {
            rect(b,pad,0.36f);
            panel(Box(c.left+32,y+24,c.right-32,y+48),5,chrome);
            label("Off page"w,keyFont,Box(c.left+32,y+24,c.right-32,y+48),accent);
            return;
        }
        target.antialias(1);
        if (f.top > b.top) rect(Box(b.left,b.top,b.right,f.top),pad,0.30f);
        if (f.bottom < b.bottom) rect(Box(b.left,f.bottom,b.right,b.bottom),pad,0.30f);
        if (f.left > b.left) rect(Box(b.left,f.top,f.left,f.bottom),pad,0.30f);
        if (f.right < b.right) rect(Box(f.right,f.top,b.right,f.bottom),pad,0.30f);
        target.antialias(0);
        target.rectangle(&f,ink(0x191a1f),3,null);
        target.rectangle(&f,ink(accent),1.5f,null);
    }

    private void regionOverlay(ref const Workspace ui, Box page)
    {
        if (!ui.region.ready()) return;
        const b = ui.region.screenBox(ui.view);
        // Shade only the excluded page. Leave every pixel inside the frame visible.
        target.pushClip(&page,1);
        target.antialias(1);
        if (b.top > page.top) rect(Box(page.left,page.top,page.right,b.top),0x111219,0.60f);
        if (b.bottom < page.bottom) rect(Box(page.left,b.bottom,page.right,page.bottom),0x111219,0.60f);
        if (b.left > page.left) rect(Box(page.left,b.top,b.left,b.bottom),0x111219,0.60f);
        if (b.right < page.right) rect(Box(b.right,b.top,page.right,b.bottom),0x111219,0.60f);
        target.antialias(0);
        target.popClip();
        const edge = Box(b.left-1,b.top-1,b.right+1,b.bottom+1);
        target.rectangle(&edge,ink(0x15161a),2,null);
        target.rectangle(&edge,ink(accent),1,null);
        if (ui.region.corners(b))
            foreach (x; [b.left,b.right]) foreach (y; [b.top,b.bottom])
            {
                panel(Box(x-5,y-5,x+5,y+5),2,0x15161a);
                panel(Box(x-4,y-4,x+4,y+4),1.5f,accent);
            }
    }

    private static void regionLabels(PageRegion r, ref Label origin, ref Label dims)
    {
        origin.add("X  "w); origin.number(r.x); origin.add("    Y  "w); origin.number(r.y);
        dims.number(r.width); dims.add(" × "w); dims.number(r.height); dims.add(" px"w);
    }

    private void drawForms(ref const Workspace ui, bool trace)
    {
        if (!trace && ui.adjustingView)
        {
            const camera = ui.pose.pose.formCamera(ui.view.page);
            const center = ui.view.screen(camera.focus);
            const x = cast(float)center.x, y = cast(float)center.y;
            // Reference horizon for the camera before each local axis tilt.
            if (camera.inverse)
            {
                const horizon = camera.horizon(ui.pose.pose.forms.view.pitch);
                if (horizon >= 0 && horizon <= ui.view.page.height)
                {
                    const a = ui.view.screen(Point(0,horizon));
                    const b = ui.view.screen(Point(ui.view.page.width,horizon));
                    line(cast(float)a.x,cast(float)a.y,cast(float)b.x,cast(float)b.y,0x378292,1.5f);
                }
            }
            line(x-8,y,x+8,y,0x155f6c,2);
            line(x,y-8,x,y+8,0x155f6c,2);
        }
        // Segment both great circles and the true outline in screen space.
        // Far arcs are dashed in the editor and omitted while tracing.
        enum segments = 96;
        enum ca = 0.9978589232386035, sa = 0.06540312923014306;
        foreach (part; 0 .. 2)
        {
            const f = ui.pose.pose.projectForm(part,ui.view.page);
            if (!f.present) continue;
            const on = !trace && ui.adjustingForms && (ui.adjustingView || ui.formPart == part);
            const tint = trace ? 0x227e90u : part ? 0x3757a6u : 0x9f4b24u;
            foreach (ring; 0 .. 3)
            {
                auto prev = ui.view.screen(f.sample(ring,1,0));
                double c = 1, s = 0;
                foreach (k; 1 .. segments+1)
                {
                    const u = c*ca-s*sa, v = s*ca+c*sa;
                    const far = f.behind(ring,(c+u)*0.5,(s+v)*0.5);
                    const q = ui.view.screen(f.sample(ring,u,v));
                    if (!far || (!trace && k%4 < 2))
                    {
                        const opacity = trace ? (ring ? 0.22f : 0.36f) :
                            far ? 0.35f : ring ? 0.78f : on ? 1f : 0.90f;
                        const weight = trace || far ? 1f : ring ? 1.5f : on ? 3f : 2f;
                        target.line(XY(cast(float)prev.x,cast(float)prev.y),
                                    XY(cast(float)q.x,cast(float)q.y),ink(tint,opacity),weight,null);
                    }
                    c = u;
                    s = v;
                    prev = q;
                }
            }
        }
    }

    private void drawFeet(ref const Workspace ui, bool trace, int over)
    {
        const model = &ui.pose;
        const ground = &model.pose.ground;
        const page = ui.view.page;
        const span = ground.support();
        XY screen(JointPoint p)
        {
            const q = ui.view.screen(p.pixels(page));
            return XY(cast(float)q.x,cast(float)q.y);
        }
        const handle = screen(model.pose.handle(floorHandle));
        const pelvis = screen(model.pose.joints[Joint.pelvis]);
        if (!trace)
        {
            const start = screen(JointPoint(0,ground.floor));
            const end = screen(JointPoint(poseUnit,ground.floor));
            line(start.x,handle.y,end.x,handle.y,0x5378ae,1.8f);
            if (span.present && ground.level(0) == ground.floor && ground.level(1) == ground.floor)
            {
                const a = screen(JointPoint(span.first,ground.floor));
                const b = screen(JointPoint(span.last,ground.floor));
                rect(Box(a.x-2,handle.y-4,b.x+2,handle.y+4),0x16916d);
            }
            const color = span.contains(model.pose.joints[Joint.pelvis].x) ? 0x126249u : 0xb9442au;
            target.line(pelvis,XY(pelvis.x,handle.y),ink(color,0.65f),1.5f,null);
            line(pelvis.x,handle.y-9,pelvis.x,handle.y+9,color,3);
        }
        foreach (side; 0 .. 2)
        {
            const ankle = screen(model.pose.joints[side ? Joint.rightAnkle : Joint.leftAnkle]);
            const heel = screen(ground.marks[side*2]), toe = screen(ground.marks[side*2+1]);
            const tint = trace ? 0x227e90u : span.feet[side] == Contact.below ? 0xc13e37u :
                         span.feet[side] == Contact.air ? 0x7654a6u : 0x135e51u;
            const level = ground.level(side);
            if (!trace && level != ground.floor)
            {
                const mid = (heel.x+toe.x)/2;
                const y = screen(JointPoint(0,level)).y;
                const width = (heel.x > toe.x ? heel.x-toe.x : toe.x-heel.x)*0.68f+24;
                line(mid-width,y,mid+width,y,side ? 0x3256a3 : 0x9c4920,2);
            }
            const shoe = model.pose.projectShoe(side,page);
            if (shoe.present)
            {
                XY pixel(Point p)
                {
                    const q = ui.view.screen(p);
                    return XY(cast(float)q.x,cast(float)q.y);
                }
                const edge = shoe.edge[];
                auto outline = ink(trace ? 0x227e90u : shoe.inverted ? 0xc13e37u :
                                   side ? 0x3256a3u : 0x9c4920u,trace ? 0.62f : 1f);
                PathGeometry path;
                GeometrySink sink;
                scope(exit) { release(sink); release(path); }
                if (factory.createPath(&path) >= 0 && path.open(&sink) >= 0)
                {
                    sink.beginFigure(pixel(edge[0]),1);
                    foreach (i; 1 .. edge.length)
                    {
                        if (i == 4) { sink.lineTo(pixel(edge[i])); continue; }
                        const a = edge[i-1], b = edge[i];
                        const c = plus(a,times(minus(b,edge[i > 1 && i != 5 ? i-2 : i-1]),0.16));
                        const d = minus(b,times(minus(edge[i+1 < edge.length && i != 3 ? i+1 : i],a),0.16));
                        const piece = Cubic(pixel(c),pixel(d),pixel(b));
                        sink.cubicTo(&piece);
                    }
                    sink.endFigure(0);
                    if (sink.close() >= 0) target.drawGeometry(path,outline,trace ? 1.4f : 2.6f,null);
                }
                target.line(pixel(shoe.welt[0]),pixel(shoe.welt[1]),outline,1.4f,null);
                if (trace) continue;
                target.line(pixel(edge[0]),pixel(edge[$-1]),ink(tint,0.65f),1.4f,null);
            }
            auto brush = ink(tint,trace ? 0.4f : shoe.present ? 0.42f : 0.95f);
            target.line(ankle,heel,brush,2,null);
            target.line(ankle,toe,brush,2,null);
            target.line(heel,toe,brush,trace ? 1.5f : 2.5f,null);
        }
        if (trace) return;
        foreach (i; jointCount .. floorHandle+1)
        {
            const point = screen(model.pose.handle(i));
            const on = i == model.selected;
            const color = on ? 0xffbe88u : i == floorHandle ? 0xadd6ffu : 0xf6fafbu;
            const r = on ? 6f : 4.5f;
            const borderColor = on && model.rejected ? 0xcf213du : i == over ? 0xde5d27u : 0x182737u;
            if (i == floorHandle)
            {
                rect(Box(point.x-r-2,point.y-r-2,point.x+r+2,point.y+r+2),borderColor);
                rect(Box(point.x-r,point.y-r,point.x+r,point.y+r),color);
            }
            else
            {
                const mark = Oval(point,r,r);
                target.fillEllipse(&mark,ink(color));
                target.ellipse(&mark,ink(borderColor),2,null);
            }
        }
    }

    private void drawHead(ref const Workspace ui, bool trace)
    {
        const f = ui.pose.pose.projectHead(ui.view.page);
        const outline = trace ? 0x227e90u : 0x7654a6u;
        XY spot(Point p)
        {
            const q = ui.view.screen(p);
            return XY(cast(float)q.x,cast(float)q.y);
        }
        // Split a segment at the projected rim. Never trace its hidden part.
        void segment(HeadSample a, HeadSample b, uint tint, float weight, int step, bool dashed = true)
        {
            if (!a.visible && !b.visible)
            {
                if (!trace && dashed && step%4 < 2)
                    target.line(spot(a.point),spot(b.point),ink(tint,0.55f),1.4f,null);
                return;
            }
            if (a.visible != b.visible)
            {
                const t = clamp(a.depth/(a.depth-b.depth),0,1);
                const rim = plus(a.point,times(minus(b.point,a.point),t));
                if (!a.visible) a.point = rim;
                else b.point = rim;
            }
            target.line(spot(a.point),spot(b.point),ink(trace ? 0x227e90 : tint,trace ? 0.44f : 1f),
                        trace ? 1f : weight,null);
        }
        void dotMark(HeadSample sample, float radius, uint tint, uint edge = 0)
        {
            if (!sample.visible && trace) return;
            const mark = Oval(spot(sample.point),radius,radius);
            if (!sample.visible) { target.ellipse(&mark,ink(tint,0.62f),1f,null); return; }
            target.fillEllipse(&mark,ink(trace ? 0x227e90 : tint,trace ? 0.55f : 1f));
            if (!trace && edge) target.ellipse(&mark,ink(edge),1f,null);
        }
        // The silhouette stays fixed. Rotate the crown-to-chin meridian
        // and the eye latitude with the same frame used by the assistant.
        enum ca = 0.9978589232386035, sa = 0.06540312923014306;
        double x = 0, y = -1;
        auto a = spot(f.plane(0,-1)), b = a;
        auto m = f.local(0,-1,0);
        foreach (step; 1 .. 49)
        {
            const u = x*ca-y*sa, v = y*ca+x*sa;
            const left = spot(f.plane(-u,v)), right = spot(f.plane(u,v));
            const mid = f.local(0,v,u);
            target.line(a,left,ink(outline,trace ? 0.4f : 0.95f),trace ? 1f : 2f,null);
            target.line(b,right,ink(outline,trace ? 0.4f : 0.95f),trace ? 1f : 2f,null);
            segment(m,mid,0xab3e61,1.8f,step-1);
            x = u; y = v; a = left; b = right; m = mid;
        }
        import core.math : sqrt;
        const chord = sqrt(1-f.eyeY*f.eyeY);
        if (!f.pitchSin)
            target.line(spot(f.plane(-chord,f.eyeY)),spot(f.plane(chord,f.eyeY)),
                        ink(trace ? 0x227e90 : 0x156c87,trace ? 0.42f : 1f),trace ? 1f : 1.6f,null);
        else
        {
            x = chord;
            double z = 0;
            auto last = f.local(x,f.eyeY,z);
            foreach (step; 0 .. 96)
            {
                const u = x*ca-z*sa, v = z*ca+x*sa;
                const p = f.local(u,f.eyeY,v);
                segment(last,p,0x156c87,1.6f,step,false);
                last = p; x = u; z = v;
            }
        }
        if (f.features.present)
        {
            foreach (right; [false,true])
            {
                auto previous = f.earMark(right,-1);
                foreach (step; 1 .. 17)
                {
                    const p = f.earMark(right,step/8.0-1);
                    segment(previous,p,0x12634f,2.8f,step-1);
                    previous = p;
                }
                foreach (t; [-1,0,1])
                {
                    const p = f.earMark(right,t);
                    if (p.visible) dotMark(p,t ? 2f : 3f,0x12634f);
                }
            }
            auto lip = f.mouthMark(-1);
            const pieces = f.pitchSin ? 16 : 1;
            foreach (step; 1 .. pieces+1)
            {
                const p = f.mouthMark(2.0*step/pieces-1);
                segment(lip,p,0x92345e,2f,step-1);
                lip = p;
            }
            foreach (side; [-1,0,1]) dotMark(f.mouthMark(side),side ? 2.1f : 3.2f,0x92345e);
            dotMark(f.noseMark,3.2f,0xb14b10,0xfff0d7);
        }
        foreach (right; [false,true]) dotMark(f.eyeMark(right),3.6f,0x00536b,0xe4fdff);
    }

    private void drawPalms(ref const Workspace ui, bool trace)
    {
        XY pos(Point p)
        {
            const q = ui.view.screen(p);
            return XY(cast(float)q.x,cast(float)q.y);
        }
        foreach (side; 0 .. 2)
        {
            const p = ui.pose.pose.projectPalm(side,ui.view.page);
            if (!p.present) continue;
            const active = ui.adjustingPalms && ui.palmSide == side;
            const color = trace ? 0x227e90u : side ? 0x3256a3u : 0x9c4920u;
            if (p.hasShape)
            {
                PathGeometry path;
                GeometrySink sink;
                scope(exit) { release(sink); release(path); }
                if (factory.createPath(&path) >= 0 && path.open(&sink) >= 0)
                {
                    const knots = p.outline.knots[];
                    if (p.card.order)
                    {
                        const card = &p.card;
                        foreach (i; 0 .. 4)
                            target.line(pos(card.corners[i]),pos(card.corners[(i+1)%4]),
                                        ink(trace ? color : 0x00767a,trace ? 0.45f : 0.91f),1.6f,null);
                        if (!trace)
                        {
                            if (!p.thumb.contact)
                                target.line(pos(p.thumb.tip),pos(card.thumb),ink(0xda4a29),1.5f,null);
                            auto near = Oval(pos(card.index),4,4);
                            auto far = Oval(pos(card.thumb),4,4);
                            target.fillEllipse(&near,ink(0x08777a));
                            target.fillEllipse(&far,ink(p.thumb.contact ? 0x16916d : 0xda4a29));
                            target.ellipse(&near,ink(0xffffff),1,null);
                            target.ellipse(&far,ink(0xffffff),1,null);
                        }
                    }
                    sink.beginFigure(pos(knots[0].at),1);
                    foreach (i; 1 .. knots.length)
                    {
                        // Only the rear digit may be covered by the card.
                        // Keep other contours cubic and do not paint over ink.
                        const rear = p.card.order == 1 ? i >= 3 && i <= 8 :
                                          p.card.order == 2 && i >= 11 && i <= 18;
                        if (!rear)
                        {
                            const piece = Cubic(pos(knots[i-1].outgoing),pos(knots[i].incoming),pos(knots[i].at));
                            sink.cubicTo(&piece);
                            continue;
                        }
                        Point a = knots[i-1].at;
                        foreach (sample; 1 .. 33)
                        {
                            const t = sample/32.0, u = 1-t;
                            const b = plus(plus(times(knots[i-1].at,u*u*u),times(knots[i-1].outgoing,3*t*u*u)),
                                           plus(times(knots[i].incoming,3*t*t*u),times(knots[i].at,t*t*t)));
                            double start, end;
                            if (!p.card.covered(a,b,start,end)) sink.lineTo(pos(b));
                            else
                            {
                                const delta = minus(b,a);
                                if (start > 0) sink.lineTo(pos(plus(a,times(delta,start))));
                                sink.endFigure(0);
                                sink.beginFigure(pos(plus(a,times(delta,end))),1);
                                if (end < 1) sink.lineTo(pos(b));
                            }
                            a = b;
                        }
                    }
                    sink.endFigure(0);
                    if (sink.close() >= 0)
                    {
                        const clean = (ui.adjustingShape && !ui.shapeAxes) || ui.contactPanel;
                        target.drawGeometry(path,ink(color,trace ? 0.62f : clean ? 1f : 0.82f),
                                            trace ? 1.3f : active ? 2.8f : 2.1f,null);
                        if (trace || clean) continue;
                    }
                }
            }
            const XY[4] corners = [pos(p.wristA),pos(p.edgeA),pos(p.edgeB),pos(p.wristB)];
            foreach (i; 0 .. 4)
            {
                if (i == 1 && p.hasShape)
                {
                    // Show the actual knuckle row instead of a detached flat bar.
                    const reverse = side != ui.pose.pose.palms.bases.settings[side][fingerCount];
                    XY from = corners[1];
                    foreach (k; 0 .. fingerCount)
                    {
                        const at = pos(p.bases[reverse ? fingerCount-1-k : k]);
                        target.line(from,at,ink(color,0.82f),1.6f,null);
                        from = at;
                    }
                    target.line(from,corners[2],ink(color,0.82f),1.6f,null);
                }
                else target.line(corners[i],corners[(i+1)%4],ink(color,trace ? 0.42f : 1f),
                                 trace ? 1f : active ? 2.8f : 2f,null);
            }
            target.line(pos(p.wrist),pos(p.knuckles),ink(color,trace ? 0.35f : 0.85f),1.5f,null);
            if (p.hasBases)
            {
                // Let the dots shrink at fit zoom. Keep the index distinct
                // and draw the selected finger last at very small scales.
                const selected = active && ui.adjustingBases && !ui.adjustingThumb ? ui.baseField : -1;
                if (p.hasFingers)
                {
                    foreach (i,tip; p.tips)
                    {
                        const focus = i == selected;
                        const at = pos(tip);
                        const tint = trace ? color : i == 0 ? 0xb14b10u : 0x00536bu;
                        auto start = pos(p.bases[i]);
                        auto stroke = ink(tint,trace ? 0.46f : 0.92f);
                        const weight = trace ? 1f : focus ? 2.8f : 1.7f;
                        if (p.hasBends)
                        {
                            const XY[2] joints = [pos(p.nearJoint[i]),pos(p.farJoint[i])];
                            foreach (joint; joints)
                            {
                                target.line(start,joint,stroke,weight,null);
                                start = joint;
                            }
                            target.line(start,at,stroke,weight,null);
                            foreach (j,joint; joints)
                            {
                                const selectedJoint = focus && ui.adjustingBends && ui.farField == (j == 1);
                                const r = trace ? 1.8f : selectedJoint ? 4.3f : 3.2f;
                                const dot = Oval(joint,r,r);
                                const tone = trace ? color : j ? 0x70409du : 0x12634fu;
                                target.fillEllipse(&dot,ink(tone,trace ? 0.60f : 1f));
                                if (!trace) target.ellipse(&dot,ink(selectedJoint ? 0x14334au : 0xffffffu),
                                                           selectedJoint ? 1.7f : 1f,null);
                            }
                        }
                        else target.line(start,at,stroke,weight,null);
                        const radius = trace ? 2.1f : focus ? 4.2f : 3.2f;
                        const end = Oval(at,radius,radius);
                        target.fillEllipse(&end,ink(trace ? color : 0xffffffu,trace ? 0.58f : 1f));
                        if (!trace) target.ellipse(&end,ink(tint),focus ? 2.4f : 1.7f,null);
                    }
                }
                if (p.thumb.present)
                {
                    const t = p.thumb;
                    const focus = active && ui.adjustingThumb;
                    const tint = trace ? color : !t.pinching ? 0x9b2861u : t.contact ? 0x007250u : 0xb34500u;
                    const weight = trace ? 1f : focus ? 2.8f : 1.8f;
                    auto brush = ink(tint,trace ? 0.46f : 1f);
                    target.line(pos(t.root),pos(t.joint),brush,weight,null);
                    target.line(pos(t.joint),pos(t.tip),brush,weight,null);
                    foreach (j,point; [t.root,t.joint,t.tip])
                    {
                        const radius = trace ? 2f : focus ? 4.2f : 3.3f;
                        const mark = Oval(pos(point),radius,radius);
                        target.fillEllipse(&mark,ink(trace || j == 1 ? tint : 0xffffffu,trace ? 0.56f : 1f));
                        if (!trace) target.ellipse(&mark,ink(j == 1 ? 0xffffffu : tint),j == 1 ? 1f : 2f,null);
                    }
                }
                float r = 3.5f;
                foreach (i; 1 .. fingerCount)
                {
                    const gap = length(minus(p.bases[i],p.bases[i-1]))*ui.view.scale();
                    if (gap*0.36 < r) r = cast(float)(gap*0.36);
                }
                if (r < 1.6f) r = 1.6f;
                foreach (k; 0 .. fingerCount+1)
                {
                    if (k == selected || (k == fingerCount && selected < 0)) continue;
                    const i = k == fingerCount ? selected : k;
                    const at = pos(p.bases[i]);
                    const mark = Oval(at,r,r);
                    if (i == selected && !trace)
                    {
                        const ring = Oval(at,r+1.6f,r+1.6f);
                        target.ellipse(&ring,ink(0x14334a),1.6f,null);
                    }
                    const tint = trace ? color : i == 0 ? 0xb14b10u : 0x00536bu;
                    target.fillEllipse(&mark,ink(tint,trace ? 0.65f : 1f));
                    if (!trace) target.ellipse(&mark,ink(0xffffff),1f,null);
                }
                continue;
            }
            const center = Oval(pos(p.knuckles),3.5f,3.5f);
            target.fillEllipse(&center,ink(color,trace ? 0.55f : 1f));
            if (!trace) target.ellipse(&center,ink(0xffffff),1f,null);
        }
    }

    private void drawPose(ref const Workspace ui, bool trace)
    {
        const model = &ui.pose;
        XY[jointCount] points = void;
        foreach (i, ref mark; model.pose.joints)
        {
            const p = ui.view.screen(mark.pixels(ui.view.page));
            points[i] = XY(cast(float)p.x,cast(float)p.y);
        }
        if (model.pose.forms.present) drawForms(ui,trace);
        if (model.pose.palms.present) drawPalms(ui,trace);
        // Shoulder and hip axes show the tilt independently of the spine.
        foreach (i; [Joint.leftShoulder,Joint.leftHip])
            target.line(points[i],points[i+3],ink(0x415766,trace ? 0.30f : 0.65f),1.5f,null);
        if (!trace && !ui.adjustingForms && !ui.adjustingHead && !ui.adjustingPalms && ui.bodyMeasure >= 0)
        {
            const axis = ui.bodyMeasure;
            const a = axis == Measure.shoulders ? Joint.leftShoulder :
                      axis == Measure.hips ? Joint.leftHip : Joint.pelvis;
            const b = axis == Measure.torso ? Joint.neck : a+3;
            target.line(points[a],points[b],ink(0x3569be,0.65f),8,null);
        }
        const over = !trace && ui.inside ? model.hit(ui.view,ui.pointer) : -1;
        if (model.pose.ground.present) drawFeet(ui,trace,over);
        foreach (i; 1 .. jointCount)
        {
            const a = points[parentJoint[i]], b = points[i];
            const active = !trace && follows(i,model.selected);
            const tint = i < 4 ? 0xb389ffu : (i-4)/3%2 == 0 ? 0x3fcfc7u : 0xff956bu;
            if (!trace) target.line(a,b,ink(0x172734,0.93f),active ? 6 : 5,null);
            target.line(a,b,ink(trace ? 0x227e90 : tint,trace ? 0.45f : 1f),active ? 3.2f : 2f,null);
        }
        const head = points[Joint.head];
        const radius = cast(float)clamp(ui.view.page.height*ui.view.scale()*0.061,4,
                                       ui.view.page.width*ui.view.scale()*0.16+4);
        const skull = Oval(head,radius*0.78f,radius);
        const guided = model.pose.headGuide.present;
        if (!guided) target.ellipse(&skull,ink(trace ? 0x227e90 : 0x7654a6,trace ? 0.4f : 0.9f),2,null);
        foreach (j; 0 .. jointCount)
        {
            // Draw the selected handle last, including over a coincident joint.
            const i = model.selected >= jointCount ? j :
                      j == jointCount-1 ? model.selected : j >= model.selected ? j+1 : j;
            const on = !trace && i == model.selected;
            const r = trace ? 3f : on ? 7f : i == over ? 6f : 5f;
            const mark = Oval(points[i],r,r);
            const pinned = !trace && (i == Joint.leftAnkle || i == Joint.rightAnkle) && (model.pins & legPin(i));
            if (pinned)
            {
                const p = points[i];
                target.line(XY(p.x-10,p.y+10),XY(p.x+10,p.y+10),ink(0x146e62),3,null);
            }
            if (!guided || i != Joint.head)
                target.fillEllipse(&mark,ink(trace ? 0x227e90 : on ? 0xffbe88 : pinned ? 0x67d9b4 : 0xf6fafb,trace ? 0.55f : 1f));
            if (!trace) target.ellipse(&mark,ink(0x182737),2,null);
            if (on || i == over)
            {
                const ring = Oval(points[i],r+3,r+3);
                target.ellipse(&ring,ink(model.rejected ? 0xcf213d : 0xde5d27),1.5f,null);
            }
        }
        if (guided) drawHead(ui,trace);
    }

    private void poseTools(ref const Workspace ui)
    {
        static immutable wstring[4] pinNames = ["Pins"w,"Pin L"w,"Pin R"w,"Both"w];
        static immutable wstring[PoseAction.hide] tools = [
            "Undo"w,"Redo"w,"Reset"w,"Fit"w,"Pivot"w,"Pins"w,"Head"w,"Save"w,"Trace"w,"Hide"w
        ];
        static immutable wstring[PoseAction.backForms] tips = [
            "Undo the last pose change   /   Ctrl + Z"w, "Redo a pose change   /   Ctrl + Y"w,
            "Reset to a standing pose using the current landmark levels   /   R"w,
            "Fit the whole page   /   F"w,
            "Pivot elbows, wrists, knees and ankles at fixed length   /   P"w,
            "Keep ankles in place   /   A cycles left, right, both, off"w,
            "N   /   Head tilt, turn, eye line and spacing"w,
            "Save this pose in a guide layout   /   Ctrl + F8"w,
            "Draw over a faint guide   /   Enter"w, "Hide the pose and return to drawing   /   Esc"w,
            "B   /   Auto, left or right of the limb axis"w,
            "L   /   Maximum bend in 15° steps. Shift reverses."w,
            "X   /   Apply side with both endpoints fixed"w,
            "G   /   Add or remove foot and floor guides"w,
            "T   /   Place heel and toe on the floor"w,
            "Y   /   Raise heel and toe above the floor"w,
            "J   /   Reduce 1 px, Shift for 10"w,
            "S   /   Cycle shoulders, torso and hips"w,
            "K   /   Increase 1 px, Shift for 10"w,
            "O   /   Palm and wrist guides"w,
            "V   /   Rib cage and pelvis"w,
            "Rib cage"w, "Pelvis"w, "W   /   View"w, "Smaller"w, "Change field"w, "Larger"w, "Remove both"w,
            "High"w, "Level"w, "Low"w, "Back"w
        ];
        const w = cast(float)ui.windowWidth;
        const h = cast(float)(ui.view.top+ui.view.height);
        const over = ui.inside ? ui.poseHit(ui.pointer) : PoseAction.none;
        rect(Box(0,0,w,ExportRegion.top),chrome);
        rect(Box(0,ExportRegion.top-1,w,ExportRegion.top),border);
        rect(Box(0,h,w,h+ExportRegion.bottom),chrome);
        const left = ui.poseButton(PoseAction.undo).left;
        const titleEnd = left > 146 ? 144f : left-2;
        label(ui.linked ? "POSE   ·   LIVE"w : "POSE GUIDE"w,keyFont,Box(4,4,titleEnd,27),ui.linked ? 0x67d9b4 : accent);
        const selection = ui.pose.selected;
        if (ui.bindHelp.length && ui.report == ui.bindHelp && !ui.binding)
            label(ui.bindHelp,keyFont,Box(2,22,left-3,60),accent);
        else if (ui.contactPanel)
        {
            const field = ui.contactField, side = ui.contactSide;
            Label info;
            if (field < 4)
            {
                const p = ui.pose.pose.projectPalm(side,ui.view.page);
                if (ui.needsContactGuide) info.add("Add hand guides"w);
                else if (!p.hasShape) info.add("Check wrist"w);
                else if (!p.card.order) info.add("Card off"w);
                else if (p.thumb.contact) info.add("Both touch"w);
                else { info.add("Short "w); info.number(cast(uint)(p.thumb.gap+0.5)); info.add(" px"w); }
            }
            else if (!ui.pose.pose.ground.present) info.add("Add feet"w);
            else
            {
                const shoe = ui.pose.pose.projectShoe(side,ui.view.page);
                info.add(contactNames[ui.pose.pose.ground.support.feet[side]]);
                if (shoe.inverted) info.add("  /  ankle!"w);
                else if (!shoe.present && ui.pose.pose.ground.shoes.settings[side][0]) info.add("  /  axis!"w);
                else { info.add("   "w); info.number(cast(uint)(shoe.span+0.5)); info.add(" px"w); }
            }
            label(ui.report.length ? ui.report : info.text(),keyFont,Box(2,22,left-3,58),ui.report.length ? accent : light);
        }
        else
        {
            label(selection < jointCount ? jointNames[selection] : footNames[selection-jointCount],
                  buttonFont,Box(4,24,titleEnd,57),light);
        }
        if (!ui.contactPanel && !(ui.bindHelp.length && ui.report == ui.bindHelp) && left > 302)
        {
            const p = ui.pose.pose.handle(selection).pixels(ui.view.page);
            Label pos;
            if (selection != floorHandle) { pos.add("X "w); pos.number(cast(uint)(p.x+0.5)); }
            pos.add("   Y "w); pos.number(cast(uint)(p.y+0.5));
            label(pos.text(),keyFont,Box(144,0,left,64),muted);
        }
        foreach (i, name; tools)
        {
            const a = cast(PoseAction)(i+1);
            const b = ui.poseButton(a);
            const enabled = ui.canPose(a);
            const hot = enabled && a == over;
            const main = a == PoseAction.trace && enabled;
            const active = (a == PoseAction.pivot && ui.pose.pivots) || (a == PoseAction.pins && ui.pose.pins) ||
                                (a == PoseAction.head && ui.pose.pose.headGuide.present);
            const captionText = a == PoseAction.head && ui.adjustingHead ? "Done"w : a == PoseAction.pins ? pinNames[ui.pose.pins] : name;
            panel(b,6,main ? (hot ? 0xffb792 : accent) : active ? (hot ? 0x93ebce : 0x67d9b4) :
                  hot ? 0x494c59 : 0x333640);
            if (ui.posePressed == a) panel(b,6,0xffd0ac,true);
            label(captionText,b.right-b.left < 58 ? keyFont : buttonFont,b,main || active ? pad : enabled ? light : 0x868995);
        }
        if (ui.binding)
        {
            const cancel = ui.poseButton(PoseAction.bindLimb), apply = ui.poseButton(PoseAction.bindApply);
            panel(cancel,5,over == PoseAction.bindLimb ? 0x494c59 : 0x333640);
            panel(apply,5,ui.bindingReady ? 0x67d9b4 : 0x333640);
            label("Cancel"w,buttonFont,cancel,light);
            label("Apply"w,buttonFont,apply,ui.bindingReady ? pad : muted);
            Label band, name;
            band.number(ui.limbBand); band.add("%"w);
            foreach (a; [PoseAction.bindMode,PoseAction.bindBand,PoseAction.bindCompare,PoseAction.bindSave])
            {
                const b = ui.poseButton(a);
                const nameText = a == PoseAction.bindMode ? limbModeNames[ui.limbMode] :
                    a == PoseAction.bindBand ? band.text() : a == PoseAction.bindSave ? "Store"w :
                    ui.showRest ? "Preview"w : "Before"w;
                const current = a == PoseAction.bindMode || (a == PoseAction.bindCompare && ui.showRest);
                panel(b,5,current ? 0xadd6ff : a == over ? 0x494c59 : 0x333640);
                label(nameText,keyFont,b,current ? pad : ui.canPose(a) ? light : muted);
            }
            name.add(jointNames[ui.boundJoint]); name.add("   /   "w); name.number(ui.boundMembers.count);
            if (w >= 870) label(name.text(),keyFont,Box(336,h,474,h+ExportRegion.bottom),accent);
            label(ui.showRest ? "Original artwork"w : ui.bindStatus,keyFont,Box(w >= 870 ? 474 : 336,h,apply.left-2,h+ExportRegion.bottom),light);
            return;
        }
        if (ui.contactPanel)
        {
            const index = ui.contactField;
            const side = ui.contactSide;
            const n = ui.contactValue;
            Label field;
            field.add(contactLabels[index]); field.add("   "w);
            if (!index) field.add(n == 1 ? "Thumb back"w : n == 2 ? "Index back"w : "Off"w);
            else
            {
                if (n < 0) field.add("−"w);
                field.number(cast(uint)(n < 0 ? -n : n));
                field.add(index == 1 || index == 8 ? "°"w : index == 7 ? "‰"w : "%"w);
            }
            static immutable wstring[10] names = ["Back","Card","Shoe","Depth","Roll","","−","","+","Zero"];
            foreach (i, title; names)
            {
                const a = cast(PoseAction)(PoseAction.contact+i);
                const b = ui.poseButton(a);
                const hot = a == over;
                const current = i == (index < 4 ? 1 : index < 7 ? 2 : index == 7 ? 3 : 4);
                const name = i == 5 ? (side ? "Right"w : "Left"w) : i == 7 ? field.text() :
                             i == 9 && ui.needsContactGuide ? "Add"w : i == 9 && index < 7 ? "Reset"w : title;
                panel(b,5,current ? 0x67d9b4 : i == 7 ? 0xadd6ff : hot ? 0x494c59 : 0x333640);
                if (a == ui.posePressed) panel(b,5,0xffd0ac,true);
                label(name,keyFont,b,current || i == 7 ? pad : light);
            }
            return;
        }
        if (ui.adjustingPalms)
        {
            const bases = ui.adjustingBases;
            const editingTips = ui.adjustingTips;
            const bending = ui.adjustingBends;
            const shape = ui.adjustingShape;
            const thumb = ui.adjustingThumb;
            const pinch = thumb && ui.pose.pose.palms.bases.fingers.thumbs.settings[ui.palmSide][4];
            const compact = ui.lastPalmButton == PoseAction.palmDetail;
            const i = shape ? ui.shapeField : thumb ? ui.thumbField : bases ? ui.baseField : ui.palmField;
            const n = ui.palmSetting;
            const hand = ui.pose.pose.projectPalm(ui.palmSide,ui.view.page);
            const valid = hand.present;
            Label value;
            if (n < 0) value.add("−"w);
            value.number(cast(uint)(n < 0 ? -n : n));
            value.add((shape ? false : thumb ? i >= 2 : editingTips ? bending || ui.spreadField : !bases && i == PalmField.angle) ? "°  ›"w : "%  ›"w);
            foreach (k; cast(int)PoseAction.palmDone .. cast(int)ui.lastPalmButton+1)
            {
                const a = cast(PoseAction)k;
                const b = ui.poseButton(a);
                const field = k-cast(int)PoseAction.palmAngle;
                const name = a == PoseAction.palmDone ? (bases || shape ? "Back"w : "Done"w) :
                             a == PoseAction.palmBases ? (shape ? "Form"w : thumb ? "Free"w : bending ? "Near"w : editingTips ? "Length"w : bases ? "Flip"w : "Bases"w) :
                             a == PoseAction.palmDetail ? (shape ? (ui.shapeAxes ? "Clean"w : "Axes"w) :
                             editingTips ? "Bend"w : bases ? "Thumb"w : "Shape"w) :
                             a == PoseAction.palmTips ? (shape ? "Digits"w : thumb ? "Pinch"w : bending ? "Far"w : editingTips ? "Spread"w : "Tips"w) :
                             a == PoseAction.palmRemove ? "Remove"w :
                             a == PoseAction.palmLeft ? (compact ? "L"w : "Left"w) :
                             a == PoseAction.palmRight ? (compact ? "R"w : "Right"w) :
                             a == PoseAction.palmLess ? "−"w : a == PoseAction.palmMore ? "+"w :
                             a == PoseAction.palmValue ? (valid ? (pinch && i >= 2 ? "Auto"w : value.text()) : "No axis"w) :
                             shape ? (ui.shapeWidths ? fingerNames[field] : shapeNames[field]) :
                             thumb ? thumbNames[field] : bases ? fingerNames[field] : palmNames[field];
                const enabled = ui.canPose(a);
                const selected = field == i || a == PoseAction.palmValue ||
                                 (shape && a == (ui.shapeWidths ? PoseAction.palmTips : PoseAction.palmBases)) ||
                                 (thumb && a == (pinch ? PoseAction.palmTips : PoseAction.palmBases)) ||
                                 (editingTips && a == (ui.secondTipField ? PoseAction.palmTips : PoseAction.palmBases)) ||
                                 a == (ui.palmSide ? PoseAction.palmRight : PoseAction.palmLeft);
                const tint = ui.palmSide ? 0xadc4ffu : 0xffc299u;
                panel(b,5,selected ? tint : enabled && over == a ? 0x494c59 : 0x333640);
                if (ui.posePressed == a) panel(b,5,0xffd0ac,true);
                label(name,keyFont,b,selected ? pad : enabled ? light : 0x868995);
            }
            if (w >= 1000)
            {
                Label status;
                if (pinch && valid)
                {
                    if (hand.thumb.contact) status.add("Index contact"w);
                    else
                    {
                        status.add("Gap  "w);
                        status.number(cast(uint)(hand.thumb.gap+0.5));
                        status.add(" px"w);
                    }
                }
                else if (thumb) status.add("I   /   Free    T   /   Pinch"w);
                label(shape ? (hand.outline.tight ? "Tight bases"w : "I  Form    T  Digits"w) :
                      thumb ? status.text() : bending ? "I   /   Near    T   /   Far"w : editingTips ? "B   /   Bend"w : bases ? "H   /   Thumb"w : "Q   /   Shape"w,keyFont,Box(0,h,ui.poseButton(PoseAction.palmDone).left,h+ExportRegion.bottom),muted);
                label(valid ? "J K   /   Adjust    Shift   /   10"w : "Separate elbow and wrist"w,keyFont,
                      Box(ui.poseButton(ui.lastPalmButton).right,h,w,h+ExportRegion.bottom),muted);
            }
            return;
        }
        if (ui.adjustingHead)
        {
            const face = ui.adjustingFeatures;
            const i = face ? ui.featureField : ui.headField;
            const head = ui.pose.pose.headGuide;
            const n = face ? head.features.settings[i] : head.settings[i];
            Label value;
            if (n < 0) value.add("−"w);
            value.number(cast(uint)(n < 0 ? -n : n));
            value.add(!face && i < HeadField.eyeLevel ? "°  ›"w : "%  ›"w);
            foreach (k; cast(int)PoseAction.front .. cast(int)PoseAction.headRemove+1)
            {
                const a = ui.headSlot(cast(PoseAction)k);
                if (a == PoseAction.none) continue;
                const b = ui.poseButton(a);
                const field = k-cast(int)(face ? PoseAction.front : PoseAction.headTilt);
                const name = a == PoseAction.front ? "Front"w : a == PoseAction.headRemove ? "Remove"w :
                             a == PoseAction.headFace ? (face ? "Back"w : "Face"w) :
                             a == PoseAction.headLess ? "−"w : a == PoseAction.headMore ? "+"w :
                             a == PoseAction.headValue ? value.text() : face ? featureNames[field] : headNames[field];
                const enabled = ui.canPose(a);
                const selected = field == i || a == PoseAction.headValue;
                const visible = a == PoseAction.headFace && !face && head.features.present;
                panel(b,5,selected ? 0xadd6ff : visible ? 0x67d9b4 : enabled && over == a ? 0x494c59 : 0x333640);
                if (ui.posePressed == a) panel(b,5,0xffd0ac,true);
                label(name,keyFont,b,selected || visible ? pad : enabled ? light : 0x868995);
            }
            if (w >= 1000)
            {
                label(face ? "M   /   Back to head"w : "M   /   Facial landmarks"w,keyFont,
                      Box(0,h,ui.poseButton(PoseAction.front).left,h+ExportRegion.bottom),muted);
                label("J K   /   Adjust    Shift   /   10"w,keyFont,Box(ui.poseButton(PoseAction.headRemove).right,h,w,h+ExportRegion.bottom),muted);
            }
            return;
        }
        const formButton = ui.poseButton(PoseAction.forms);
        const showForms = ui.pose.pose.forms.present;
        panel(formButton,5,showForms ? 0x67d9b4 : over == PoseAction.forms ? 0x494c59 : 0x333640);
        if (ui.posePressed == PoseAction.forms) panel(formButton,5,0xffd0ac,true);
        label(ui.adjustingForms ? "Done"w : "Forms"w,keyFont,formButton,showForms ? pad : light);
        if (ui.adjustingForms)
        {
            const i = ui.formField;
            const camera = ui.adjustingView;
            const v = ui.pose.pose.forms.view;
            const n = camera ? (ui.strengthField ? v.perspective : v.pitch) :
                               ui.pose.pose.forms.settings[ui.formPart][i];
            Label number;
            number.add(camera ? (ui.strengthField ? "Perspective"w : "Pitch"w) : fieldNames[i]);
            number.add("  "w);
            if (n < 0) number.add("−"w);
            number.number(cast(uint)(n < 0 ? -n : n));
            number.add((camera ? !ui.strengthField : i == FormField.turn) ? "°  ›"w : "%  ›"w);
            const defined = camera || ui.pose.pose.projectForm(ui.formPart,ui.view.page).present;
            foreach (k; cast(int)PoseAction.ribs .. cast(int)PoseAction.clearForms+1)
            {
                const a = ui.formSlot(cast(PoseAction)k);
                const b = ui.poseButton(a);
                const active = camera ? v.perspective == 60 &&
                    ((a == PoseAction.highView && v.pitch == 30) || (a == PoseAction.levelView && !v.pitch) ||
                     (a == PoseAction.lowView && v.pitch == -30)) :
                    a == (ui.formPart ? PoseAction.pelvis : PoseAction.ribs);
                const enabled = ui.canPose(a), hot = enabled && over == a;
                const middle = a == PoseAction.setting;
                const bg = active ? (camera || ui.formPart ? 0xadc4ffu : 0xffc299u) :
                           middle ? (hot ? 0x91ead2u : 0x67d9b4u) : hot ? 0x494c59u : 0x333640u;
                const name = middle ? (!defined ? "Separate joints"w : number.text()) :
                             a == PoseAction.ribs ? "Rib cage"w : a == PoseAction.pelvis ? "Pelvis"w :
                             a == PoseAction.camera ? "View"w : a == PoseAction.backForms ? "Back"w :
                             a == PoseAction.highView ? "High"w : a == PoseAction.levelView ? "Level"w :
                             a == PoseAction.lowView ? "Low"w :
                             a == PoseAction.less ? "−"w : a == PoseAction.more ? "+"w : "Remove"w;
                panel(b,5,bg);
                if (ui.posePressed == a) panel(b,5,0xffd0ac,true);
                label(name,keyFont,b,active || middle ? pad : enabled ? light : 0x868995);
            }
            if (w >= 1000)
            {
                label(camera ? "H   E   L   /   View"w : "C   /   Switch form"w,keyFont,Box(88,h,ui.poseButton(PoseAction.ribs).left,h+ExportRegion.bottom),muted);
                label("D   /   Field     J K   /   Adjust"w,keyFont,Box(ui.poseButton(PoseAction.more).right,h,w-96,h+ExportRegion.bottom),muted);
            }
            return;
        }
        const open = ui.poseButton(PoseAction.bindOpen);
        panel(open,5,over == PoseAction.bindOpen ? 0x494c59 : 0x333640);
        label("Load"w,keyFont,open,light);
        const bind = ui.poseButton(PoseAction.bindLimb);
        panel(bind,5,over == PoseAction.bindLimb ? 0x494c59 : 0x333640);
        label("Bind"w,keyFont,bind,light);
        const contactButton = ui.poseButton(PoseAction.contact);
        panel(contactButton,5,over == PoseAction.contact ? 0x494c59 : 0x333640);
        label("Contact"w,keyFont,contactButton,light);
        const overTip = over == PoseAction.bindLimb ? "Z   /   Attach selected art to a limb"w :
                        over == PoseAction.contact ? "2–5   /   Card, shoe, floor depth and roll"w :
                        over && over <= PoseAction.backForms ? tips[over-1] : null;
        const palmButton = ui.poseButton(PoseAction.palms);
        const showPalms = ui.pose.pose.palms.present;
        panel(palmButton,5,showPalms ? 0x67d9b4 : over == PoseAction.palms ? 0x494c59 : 0x333640);
        if (ui.posePressed == PoseAction.palms) panel(palmButton,5,0xffd0ac,true);
        label("Palms"w,keyFont,palmButton,showPalms ? pad : light);
        foreach (n; cast(int)PoseAction.feet .. cast(int)PoseAction.lift+1)
        {
            const a = cast(PoseAction)n;
            if (a != PoseAction.feet && !ui.footSelected) continue;
            const b = ui.poseButton(a);
            const enabled = ui.canPose(a);
            const active = a == PoseAction.feet && ui.pose.pose.ground.present;
            const name = a == PoseAction.plant ? "Plant"w : a == PoseAction.lift ? "Lift"w : "Feet"w;
            panel(b,5,active ? 0x67d9b4 : over == a && enabled ? 0x494c59 : 0x333640);
            if (ui.posePressed == a) panel(b,5,0xffd0ac,true);
            label(name,keyFont,b,active ? pad : enabled ? light : 0x868995);
        }
        const axis = ui.bodyMeasure;
        if (axis >= 0)
        {
            Label dimension;
            dimension.add(measureNames[axis]);
            dimension.add("  "w);
            dimension.number(cast(uint)(ui.pose.pose.measure(axis,ui.view.page)+0.5));
            dimension.add(" px  ›"w);
            foreach (n; cast(int)PoseAction.smaller .. cast(int)PoseAction.larger+1)
            {
                const a = cast(PoseAction)n;
                const b = ui.poseButton(a);
                const center = a == PoseAction.dimension;
                const hot = over == a && ui.canPose(a);
                panel(b,5,center ? (hot ? 0xc3e0ff : 0xadd6ff) : hot ? 0x494c59 : 0x333640);
                if (ui.posePressed == a) panel(b,5,0xffd0ac,true);
                label(center ? dimension.text() : a == PoseAction.smaller ? "−"w : "+"w,
                      center ? keyFont : buttonFont,b,center ? pad : light);
            }
        }
        const limb = limbOf(ui.pose.selected);
        if (limb >= 0)
        {
            const rule = ui.pose.bend(limb);
            const angle = bendDegrees(ui.pose.pose,limb,ui.view.page);
            const side = bendSide(ui.pose.pose,limb);
            Label capText, actual;
            capText.add("Limit "w);
            if (rule.maximum) { capText.number(rule.maximum); capText.add("°"w); }
            else capText.add("off"w);
            actual.add(jointNames[hinge(limb)]);
            static assert("Right elbow  /  180° in line  /  Outside rule"w.length <= actual.data.length);
            if (angle < 0) actual.add("  /  Undefined"w);
            else
            {
                actual.add("  /  "w); actual.number(cast(uint)angle); actual.add("°"w);
                actual.add(side > 0 ? " left"w : side < 0 ? " right"w : " in line"w);
            }
            const fits = rule.allows(ui.pose.pose,limb,ui.view.page);
            if (!fits) actual.add("  /  Outside rule"w);
            foreach (n; cast(int)PoseAction.side .. cast(int)PoseAction.applyBend+1)
            {
                const a = cast(PoseAction)n;
                const b = ui.poseButton(a);
                const name = a == PoseAction.cap ? capText.text() : a == PoseAction.applyBend ? "Apply"w :
                    rule.side > 0 ? "Side left"w : rule.side < 0 ? "Side right"w : "Side auto"w;
                const active = a == PoseAction.cap ? rule.maximum != 0 : a == PoseAction.side && rule.side != 0;
                const hot = over == a && ui.canPose(a);
                panel(b,5,active ? (hot ? 0x93ebce : 0x67d9b4) : hot ? 0x494c59 : 0x333640);
                if (ui.posePressed == a) panel(b,5,0xffd0ac,true);
                label(name,keyFont,b,active ? pad : ui.canPose(a) ? light : 0x868995);
            }
            const hint = ui.pose.rejected ? "Blocked. Check angle, pins, reach or page edges."w :
                overTip.length ? overTip : ui.report.length && (w >= 900 || ui.report.length < 48) ? ui.report : actual.text();
            label(hint,keyFont,Box(284,h,w-332,h+ExportRegion.bottom),ui.pose.rejected || !fits ? accent : light);
            return;
        }
        if (ui.pose.pose.ground.present)
        {
            const span = ui.pose.pose.ground.support;
            Label status;
            status.add("L "w); status.add(contactNames[span.feet[0]]);
            status.add("   R "w); status.add(contactNames[span.feet[1]]);
            status.add(!span.present ? "   /   No support"w :
                span.contains(ui.pose.pose.joints[Joint.pelvis].x) ? "   /   Pelvis in span"w : "   /   Pelvis outside"w);
            const message = ui.pose.rejected ? "Blocked. Check reach and page edges."w :
                overTip.length ? overTip : ui.report.length && ui.report.length <= 48 ? ui.report : status.text();
            const warn = ui.pose.rejected || span.feet[0] == Contact.below || span.feet[1] == Contact.below;
            label(message,keyFont,Box(284,h,w-(axis >= 0 ? 332 : ui.footSelected ? 252 : 92),h+ExportRegion.bottom),warn ? accent : light);
            return;
        }
        const hint = ui.pose.rejected ? "Blocked. Check angle, pins, reach or page edges."w :
            ui.report.length ? ui.report :
            overTip.length ? overTip :
            axis >= 0 ? (w >= 900 ? "S   /   Change measurement     J or K   /   Adjust 1 px, Shift for 10"w :
                                      "S   /   Cycle     J or K   /   Adjust"w) :
            ui.pose.hasBends ? "Bend limits active   /   Select a limb to check its settings"w :
            ui.pose.pins ? "Drag the pelvis or a hip to bend the pinned leg   /   A changes pins"w :
            ui.pose.pivots ? "Aim a limb with a drag   /   P returns to free movement"w :
            w >= 900 ? "Drag a joint   /   Shift-drag one   /   Select a limb for bend controls   /   Tab selects   /   Arrows move   /   Drag paper to pan"w :
                       "Select a limb for bend controls   /   Tab selects   /   Arrows move"w;
        label(hint,keyFont,Box(284,h,w-(axis >= 0 ? 332 : 92),h+ExportRegion.bottom),ui.pose.rejected ? accent : light);
    }

    private void regionTools(ref const Workspace ui)
    {
        const w = cast(float)ui.windowWidth;
        const h = cast(float)(ui.view.top+ui.view.height);
        const over = ui.inside ? ui.hit(ui.pointer) : Action.none;
        rect(Box(0,0,w,ExportRegion.top),chrome);
        rect(Box(0,ExportRegion.top-1,w,ExportRegion.top),border);
        if (w >= 700)
        {
            line(25,20,25,39,accent,2);
            line(25,39,44,39,accent,2);
            line(20,25,39,25,accent,2);
            line(39,25,39,44,accent,2);
        }
        const start = w < 700 ? 4.0f : w < 830 ? 56.0f : 173.0f;
        if (w >= 830)
        {
            label("PNG region"w,title,Box(55,0,162,64),light);
            rect(Box(166,19,167,45),border);
        }
        const column = ui.button(Action.regionColumn);
        const bounds = ui.button(Action.regionBounds);
        const cancel = ui.button(Action.cancelRegion), save = ui.button(Action.exportRegion);
        if (ui.region.ready())
        {
            Label origin, dims;
            regionLabels(ui.region.bounds,origin,dims);
            if (column.left-start < 285)
            {
                label(dims.text(),buttonFont,Box(start,5,start+128,34),accent);
                label(origin.text(),caption,Box(start+6,31,column.left-4,57),muted);
            }
            else
            {
                label(dims.text(),buttonFont,Box(start,0,start+128,64),accent);
                label(origin.text(),caption,Box(start+140,0,column.left-5,64),muted);
            }
        }
        else label(column.left-start < 245 ? "Drag to frame"w : "Drag to frame the area to export"w,
                   caption,Box(start+12,0,column.left-4,64),muted);
        const index = ui.framedColumn();
        const canFrame = ui.enabled(Action.regionColumn);
        static immutable wstring[4] titles = ["Front"w,"Side"w,"Back"w,"Three-quarter"w];
        panel(column,6,!canFrame ? 0x303139 : over == Action.regionColumn ? 0x484953 :
              index >= 0 ? 0x553832 : 0x35363f);
        label(index >= 0 ? titles[index] : "Column   C"w,index == 3 ? keyFont : buttonFont,column,
              !canFrame ? 0x999ba7 : index >= 0 ? accent : light);
        panel(bounds,6,over == Action.regionBounds ? 0x484953 : 0x35363f);
        label("Set bounds…"w,buttonFont,bounds,light);
        panel(cancel,6,over == Action.cancelRegion ? 0x484953 : 0x35363f);
        label("Cancel"w,buttonFont,cancel,light);
        const canSave = ui.enabled(Action.exportRegion);
        panel(save,6,!canSave ? 0x383940 : over == Action.exportRegion ? 0xffb18d : accent);
        label("Export PNG…"w,buttonFont,save,canSave ? 0x231b1a : 0x999ba7);

        rect(Box(0,h,w,h+ExportRegion.bottom),chrome);
        const reuse = ui.button(Action.reuseRegion);
        const available = ui.enabled(Action.reuseRegion);
        const hover = over == Action.reuseRegion;
        panel(reuse,5,!available ? 0x303139 : hover ? 0x484953 : 0x393a43);
        label("Reuse last region"w,buttonFont,Box(reuse.left,h,reuse.right-26,h+40),
              available ? light : 0x999ba7);
        if (available) key("R"w,reuse.right-27,h+20);
        else label("R"w,keyFont,Box(reuse.right-27,h,reuse.right-7,h+40),0x999ba7);

        const left = reuse.right+16;
        const right = w-410;
        const pixels = ui.region.bounds.pixels(ui.view.page,ui.region.scale);
        const tooLarge = ui.region.ready() && !pixels.valid();
        if (hover)
        {
            // In a narrow window the output controls occupy most of the strip.
            const popup = right-left < 280;
            const x = popup ? 24 : left;
            const y = popup ? h-46 : h;
            if (popup) panel(Box(12,y,316,y+40),6,chrome,true);
            if (available)
            {
                Label origin, dims;
                regionLabels(ui.lastRegion,origin,dims);
                label(dims.text(),buttonFont,Box(x,y,x+128,y+40),accent);
                label(origin.text(),caption,Box(x+140,y,x+280,y+40),muted);
            }
            else label("Export a region to reuse its frame here."w,caption,Box(x,y,x+280,y+40),muted);
        }
        else if (right-left >= 170)
        {
            const wide = right-left >= 550;
            const hint = tooLarge ? (wide ? "Reduce the frame or scale to fit 8192 px per side"w : "Reduce frame or scale"w) :
                wide ? (ui.region.ready() ?
                    "B for bounds   /   D for size   /   S for scale   /   Enter to export   /   Esc to cancel"w :
                    "Space + drag to pan   /   B for bounds   /   S for scale   /   Ctrl + A for the whole page"w) :
                    "B bounds   /   D size   /   S scale"w;
            label(hint,caption,Box(left,h,right,h+40),tooLarge ? 0xff9689 : muted);
        }
        label("PNG"w,keyFont,Box(w-400,h,w-365,h+40),muted);
        foreach (i,name; ["1×"w,"2×"w,"4×"w])
        {
            const action = cast(Action)(Action.region1x+i);
            const b = ui.button(action);
            const selected = ui.region.scale == RegionScale(100u << i);
            panel(b,5,selected ? 0x603e34 : over == action ? 0x484953 : 0x35363f);
            label(name,buttonFont,b,selected ? 0xffaf86 : light);
        }
        const output = ui.button(Action.regionSize);
        const custom = ui.region.scale.exact();
        panel(output,5,over == Action.regionSize && ui.region.ready() ? 0x484953 :
              custom ? 0x603e34 : 0x35363f);
        if (!ui.region.ready()) label("No frame"w,buttonFont,output,muted);
        else if (tooLarge) label("Max 8192 px"w,buttonFont,output,0xff9689);
        else
        {
            Label outputSize;
            outputSize.number(pixels.width); outputSize.add(" × "w); outputSize.number(pixels.height); outputSize.add(" px…"w);
            label(outputSize.text(),buttonFont,output,custom ? 0xffaf86 : light);
        }
        rect(Box(w-90,h+10,w-89,h+30),border);
        Label zoom;
        zoom.percent(ui.view.zoom);
        label(zoom.text(),buttonFont,Box(w-86,h,w-4,h+40),muted);
    }

    private void radialGuide(ref const Workspace ui, PencilGuide layout, bool drawing)
    {
        const center = ui.view.screen(layout.pivot);
        const x = cast(float)center.x, y = cast(float)center.y;
        const tint = ui.editor.pencilRejected() ? 0xe34942 : 0x00867c;
        const start = minus(layout.pivot,Point(0,ui.view.page.width+ui.view.page.height));
        foreach (sector; 0 .. layout.sectors)
        {
            // Guide rays follow the sector boundaries even where the ink flips.
            const far = ui.view.screen(layout.rotation(sector).map(start));
            const alternate = layout.kaleidoscope && sector % 2 && !ui.editor.pencilRejected();
            target.line(XY(x,y),XY(cast(float)far.x,cast(float)far.y),
                        ink(alternate ? 0xd87928 : tint,drawing ? 0.30f : 0.70f),drawing ? 1.0f : 1.4f,null);
        }
        const r = drawing ? 4.0f : 10.0f;
        const hub = Oval(XY(x,y),r,r);
        target.fillEllipse(&hub,ink(0xffffff,0.95f));
        target.ellipse(&hub,ink(tint),2,null);
        if (!drawing)
        {
            line(x-5,y,x+5,y,tint);
            line(x,y-5,x,y+5,tint);
        }
    }

    private void mirrorGuide(ref const Workspace ui, Box clip, bool drawing = false)
    {
        const axis = drawing ? ui.editor.symmetryAxis() : ui.guide;
        const pos = ui.view.screen(Point(axis.position,axis.position));
        const across = axis.horizontal;
        const tint = (drawing ? !ui.editor.pencilRejected() : ui.fitsMirror) ? 0x00867c : 0xe34942;
        const x = cast(float)pos.x, y = cast(float)pos.y;
        const start = across ? clip.left : clip.top;
        const end = across ? clip.right : clip.bottom;
        if (across) line(start,y,end,y,0xffffff,3);
        else line(x,start,x,end,0xffffff,3);
        for (float k = start; k < end; k += 10)
        {
            if (across) line(k,y,k+6,y,tint,1.8f);
            else line(x,k,x,k+6,tint,1.8f);
        }
        if (drawing) return;
        // Keep the guide easy to grab when zoomed into part of a drawing.
        const cx = across ? clip.left+20 : x;
        const cy = across ? y : clip.top+20;
        const knob = Oval(XY(cx,cy),11,11);
        target.fillEllipse(&knob,ink(tint));
        foreach (side; [-1,1])
        {
            if (across)
            {
                line(cx-4,cy+side*2,cx,cy+side*6,0xffffff);
                line(cx+4,cy+side*2,cx,cy+side*6,0xffffff);
            }
            else
            {
                line(cx+side*2,cy-4,cx+side*6,cy,0xffffff);
                line(cx+side*2,cy+4,cx+side*6,cy,0xffffff);
            }
        }
    }

    private void loupe(ref const Workspace ui)
    {
        const p = ui.view.document(ui.pointer);
        Pixel center;
        if (!ui.dropper.read(p,center)) return;
        const x = cast(int)p.x, y = cast(int)p.y;
        const w = 194.0f, h = 88.0f;
        const u = cast(float)ui.pointer.x, v = cast(float)ui.pointer.y;
        const left = cast(float)clamp(u+w+24 <= ui.view.width ? u+18 : u-w-18,3,ui.view.width-w-3);
        const top = cast(float)clamp(v-h/2,ui.view.top+3,ui.view.top+ui.view.height-h-3);
        const box = Box(left,top,left+w,top+h);
        panel(box,8,0x1d1e25);
        panel(box,8,0x646570,true);
        const a = left+8, b = top+8;
        foreach (row; 0 .. 9) foreach (col; 0 .. 9)
        {
            const l = a+col*8, t = b+row*8;
            const tile = Box(l,t,l+8,t+8);
            Pixel c;
            if (ui.dropper.read(Point(x+col-4,y+row-4),c))
            {
                if (c.alpha < 255) rect(tile,(row+col)%2 ? 0x777885 : 0xbfc1cc);
                if (c.alpha) rect(tile,c.rgb,c.alpha/255.0f);
            }
            else rect(tile,pad);
        }
        const outline = Box(a+31,b+31,a+41,b+41);
        target.rectangle(&outline,ink(0x17181d),3,null);
        target.rectangle(&outline,ink(0xffffff),1,null);
        const right = left+w-8;
        const chip = Box(left+89,b+2,left+109,b+22);
        if (center.alpha) panel(chip,4,center.rgb);
        else line(chip.left,chip.bottom,chip.right,chip.top,accent,2);
        panel(chip,4,muted,true);
        Label rgb;
        rgb.hexColor(center.rgb);
        label(center.alpha ? rgb.text() : "Empty"w,keyFont,Box(chip.right+3,b,right,b+24),light);
        Label alpha;
        alpha.number((center.alpha*100+127)/255);
        alpha.data[alpha.count++] = '%';
        label(ui.dropper.paper() ? "On white"w : "Alpha"w,caption,Box(left+90,b+24,right,b+47),muted);
        if (!ui.dropper.paper()) label(alpha.text(),keyFont,Box(left+138,b+24,right,b+47),light);
        const to = ui.editor.editingGradient() ? "Gradient stop"w :
                   ui.channel == Channel.stroke ? "Stroke"w : "Fill"w;
        label(to,caption,Box(left+90,b+46,right,b+72),accent);
    }

    private void gradientControls(ref const Workspace ui, ref const Stroke s)
    {
        const g = s.gradient;
        const a = ui.view.screen(g.start), b = ui.view.screen(g.end);
        const first = XY(cast(float)a.x,cast(float)a.y), last = XY(cast(float)b.x,cast(float)b.y);
        if (g.kind == FillKind.radial)
        {
            const r = cast(float)(g.radius()*ui.view.scale());
            auto ring = Oval(first,r,r);
            target.ellipse(&ring,ink(0xffffff,0.82f),2.5f,null);
            target.ellipse(&ring,ink(0x282736,0.88f),1,null);
        }
        target.line(first,last,ink(0xffffff),3.5f,null);
        target.line(first,last,ink(0x282736),1.5f,null);
        stopHandles(g,s.style.paint.fill,ui.editor.stopIndex(),first,last);
    }

    private void stopHandles(ref const Gradient g, uint start, int selected, XY first, XY last)
    {
        // Draw the selected handle last so it stays visible on short axes.
        foreach (i; 0 .. g.count()+1)
        {
            if (i == selected) continue;
            const active = i == g.count();
            const p = g.at(active ? selected : i,start);
            const t = p.position/100.0f;
            const pt = XY(first.x+(last.x-first.x)*t,first.y+(last.y-first.y)*t);
            const size = active ? 8.0f : 6.5f;
            auto stop = Oval(pt,size,size);
            target.fillEllipse(&stop,ink(p.rgb));
            target.ellipse(&stop,ink(0x24232b),4.5f,null);
            target.ellipse(&stop,ink(active ? accent : 0xffffff),active ? 2.6f : 1.7f,null);
        }
    }

    private void transformControls(ref const Workspace ui)
    {
        const f = ui.editor.frame(ui.view);
        const tone = ui.editor.transformRejected() ? 0xcd2c32 : 0xcf4618;
        const over = ui.inside ? f.hit(ui.pointer) : Grip.none;
        const Grip[5] corners = [Grip.nw,Grip.ne,Grip.se,Grip.sw,Grip.nw];
        foreach (pass; 0 .. 2)
        {
            const fg = pass ? tone : 0xffffff;
            const size = pass ? 1.2f : 3.2f;
            foreach (i; 0 .. 5)
            {
                const a = f.handle(i == 4 ? Grip.n : corners[i]);
                const b = f.handle(i == 4 ? Grip.rotate : corners[i+1]);
                line(cast(float)a.x,cast(float)a.y,cast(float)b.x,cast(float)b.y,fg,size);
            }
            const x = cast(float)f.center.x, y = cast(float)f.center.y;
            line(x-5,y,x+5,y,fg,size);
            line(x,y-5,x,y+5,fg,size);
        }
        foreach (i; cast(int)Grip.rotate .. cast(int)Grip.max+1)
        {
            const g = cast(Grip)i;
            if (!f.enabled(g)) continue;
            const p = f.handle(g);
            const x = cast(float)p.x, y = cast(float)p.y;
            const inner = g == over ? accent : 0xffffff;
            if (g == Grip.rotate)
            {
                auto circle = Oval(XY(x,y),6,6);
                target.fillEllipse(&circle,ink(inner));
                target.ellipse(&circle,ink(tone),2,null);
                auto dot = Oval(XY(x,y),2,2);
                target.fillEllipse(&dot,ink(tone));
            }
            else
            {
                auto b = Box(x-4.5f,y-4.5f,x+4.5f,y+4.5f);
                rect(b,inner);
                target.rectangle(&b,ink(tone),1.8f,null);
            }
        }
    }

    private void contourControls(ref const Workspace ui, ref const Contour path, bool draft)
    {
        if (draft)
        {
            foreach (i; 0 .. path.count-1)
            {
                auto p = ui.view.screen(path.nodes[i].anchor);
                foreach (j; 1 .. 49)
                {
                    const q = ui.view.screen(path.at(i,j/48.0));
                    line(cast(float)p.x,cast(float)p.y,cast(float)q.x,cast(float)q.y,0xd95122,2);
                    p = q;
                }
            }
            if (ui.inside && ui.view.contains(ui.pointer) && !ui.editor.busy())
            {
                const last = ui.view.screen(path.nodes[path.count-1].anchor);
                line(cast(float)last.x,cast(float)last.y,cast(float)ui.pointer.x,
                     cast(float)ui.pointer.y,0xe56436,1);
            }
        }
        foreach (i; 0 .. path.count)
        {
            const n = &path.nodes[i];
            const a = ui.view.screen(n.anchor);
            const x = cast(float)a.x, y = cast(float)a.y;
            foreach (c; [n.incoming,n.outgoing])
            {
                if (c == n.anchor) continue;
                const p = ui.view.screen(c);
                const u = cast(float)p.x, v = cast(float)p.y;
                line(x,y,u,v,0xffffff,2.4f);
                line(x,y,u,v,0xe56436,1.3f);
                auto dot = Oval(XY(u,v),4,4);
                target.fillEllipse(&dot,ink(light));
                target.ellipse(&dot,ink(0xd95122),1.6f,null);
            }
        }
        foreach (i; 0 .. path.count)
        {
            const a = ui.view.screen(path.nodes[i].anchor);
            const x = cast(float)a.x, y = cast(float)a.y;
            const start = draft && !i;
            const r = start ? 6.5f : 5.0f;
            auto b = Box(x-r,y-r,x+r,y+r);
            rect(b,start ? accent : 0xffffff);
            target.rectangle(&b,ink(0xd95122),2,null);
        }
        if (!draft && ui.inside && !ui.isPan() && !ui.dragging)
        {
            const hit = ui.editor.targetNode(ui.view,ui.pointer);
            if (hit.index >= 0)
            {
                const p = ui.view.screen(path.at(hit.index,hit.t));
                const x = cast(float)p.x, y = cast(float)p.y;
                if (hit.vertex) rect(Box(x-3,y-3,x+3,y+3),0xd95122);
                else
                {
                    auto mark = Oval(XY(x,y),5,5);
                    target.fillEllipse(&mark,ink(0xd95122));
                    target.ellipse(&mark,ink(light),1.6f,null);
                    line(x-3,y,x+3,y,light,1.3f);
                    line(x,y-3,x,y+3,light,1.3f);
                }
            }
        }
    }

    // A single repeated brush fills only the visible page, even at maximum zoom.
    private void transparencyGrid(Box page, Box clip)
    {
        enum pale = 0xf3f4f6, gray = 0xd4d7de;
        enum cell = 12.0f;
        if (checks is null)
        {
            enum a = 0xff000000u | pale, b = 0xff000000u | gray;
            const uint[4] tile = [a,b,b,a];
            auto format = BitmapOptions(87,1); // Premultiplied BGRA.
            auto repeat = TileOptions(1,1,0); // Wrap both axes, nearest neighbor.
            IUnknown bitmap;
            scope(exit) release(bitmap);
            if (target.createBitmap(Pixels(2,2),tile.ptr,8,&format,&bitmap) >= 0)
                target.createBitmapBrush(bitmap,&repeat,null,&checks);
        }
        if (checks !is null)
        {
            auto placement = Matrix(cell,0,0,cell,page.left,page.top);
            checks.transform(&placement);
            target.fill(&page,checks);
            return;
        }

        // If the driver cannot allocate a bitmap brush, reuse the swatch pattern.
        const step = 2*cell;
        const x = page.left + step*cast(int)((clip.left-page.left)/step);
        const y = page.top + step*cast(int)((clip.top-page.top)/step);
        target.pushClip(&page,1);
        target.antialias(1);
        for (float row = y; row < clip.bottom && row < page.bottom; row += step)
            checker(Box(x,row,clip.right < page.right ? clip.right : page.right,row+step),gray,pale);
        target.antialias(0);
        target.popClip();
    }

    private void checker(Box b, uint dark = 0x646570, uint bright = 0xbfc1cc)
    {
        rect(b,dark);
        const size = (b.bottom-b.top)/2;
        bool bottom;
        for (float x = b.left; x < b.right; x += size)
        {
            const y = bottom ? b.top+size : b.top;
            rect(Box(x,y,x+size < b.right ? x+size : b.right,y+size),bright);
            bottom = !bottom;
        }
    }

    private void brushPanel(ref const Workspace ui, Action hover, float y, Box close)
    {
        const help = ui.paletteNotice.length ? ui.paletteNotice :
            ui.brushesUnavailable ? "Brush file unavailable"w :
            ui.editor.multiple() ? "Select one curve"w :
            ui.editor.plotting() ? "Finish the path first"w :
            ui.focus >= Action.brush0 && ui.focus <= Action.brush5 ?
                (ui.narrow() ? "Tab / Enter"w :
                 ui.compact() ? "Tab to move   /   Enter to use"w :
                 "Enter to draw   /   Shift+Enter to save   /   Ctrl+Enter to apply to a curve"w) :
            ui.narrow() ? "Shift-click to save"w :
            ui.compact() ? "Click to use   /   Shift-click to save"w :
            "Click to draw   /   Shift-click to save   /   Ctrl-click to apply to a curve"w;
        label(help,caption,Box(ui.button(Action.brushesTab).right+10,y+4,close.left-2,y+34),
              ui.brushesUnavailable || ui.paletteNotice.length ? accent : muted);

        Brush current;
        const matching = ui.editor.captureBrush(current);
        foreach (i, ref preset; ui.editor.brushes.slots)
        {
            const action = cast(Action)(Action.brush0+i);
            const b = ui.button(action);
            const hot = hover == action && ui.enabled(action);
            const active = matching && preset == current;
            panel(b,6,hot ? 0x484952 : active ? 0x503630 : 0x32333c);
            const strip = Box(b.left+5,b.top+4,b.right-5,b.top+24);
            const c = preset.rgb;
            const pale = 3*(c>>16)+6*((c>>8)&255)+(c&255) > 1830;
            panel(strip,4,pale ? 0x434451 : 0xf6f5f2);

            // Compress the displayed width to fit a 20 DIP sample strip.
            Stroke tip;
            preset.configure(tip.style);
            tip.pressure = preset.pressure;
            tip.dynamics = preset.dynamics;
            tip.style.width = 2+cast(int)(preset.width+3)/8;
            const x = strip.left+10, right = strip.right-10;
            const mid = strip.top+10;
            tip.span(Point(x,mid),Point(right,mid));
            tip.h1.y -= 9;
            tip.h2.y += 9;
            paths.drawTip(factory,target,ink(c,preset.opacity/100.0f),cast(int)i,tip);

            const fg = active || hot ? accent : light;
            Label slot;
            slot.number(cast(uint)i+1);
            label(slot.text(),keyFont,Box(b.left+3,b.top+24,b.left+23,b.bottom),fg);
            Label desc;
            desc.lineWidth(preset.width);
            foreach (ch; " px"w) desc.data[desc.count++] = ch;
            if (b.right-b.left >= 110)
            {
                foreach (ch; "   /   "w) desc.data[desc.count++] = ch;
                desc.number(preset.opacity);
                desc.data[desc.count++] = '%';
            }
            label(preset.title[0] ? preset.caption() : desc.text(),keyFont,Box(b.left+16,b.top+24,b.right-4,b.bottom),muted);
            if (hot || active || ui.focus == action) panel(b,6,ui.focus == action ? light : accent,true);
        }
    }

    private void libraryPanel(ref const Workspace ui)
    {
        const y = ui.paintTop()-drawer;
        const w = cast(float)ui.windowWidth;
        const hover = ui.inside ? ui.hit(ui.pointer) : Action.none;
        rect(Box(0,y,w,y+drawer),chrome);
        rect(Box(0,y,w,y+1),border);
        foreach (i; 0 .. paletteNames.length+1)
        {
            const brushes = i == paletteNames.length;
            const title = brushes ? "Brushes"w : paletteNames[i];
            const action = cast(Action)(Action.studioTab+i);
            const b = ui.button(action);
            const on = brushes ? ui.showingBrushes : !ui.showingBrushes && i == ui.pageIndex;
            panel(b,5,on ? 0x503630 : (hover == action ? 0x484952 : 0x34353e));
            label(title,buttonFont,b,on ? accent : light);
            if (ui.focus == action) panel(b,5,accent,true);
        }
        const close = ui.button(Action.dismissLibrary);
        const tone = hover == Action.dismissLibrary || ui.focus == Action.dismissLibrary ? accent : muted;
        line(close.left+10,y+14,close.left+20,y+24,tone);
        line(close.left+10,y+24,close.left+20,y+14,tone);
        if (ui.showingBrushes) { brushPanel(ui,hover,y,close); return; }
        const personal = ui.pageIndex == personalIndex;
        const help = ui.paletteNotice.length ? ui.paletteNotice :
            personal && ui.paletteUnavailable ? "Personal file unavailable. Check your saved palette."w :
            ui.editor.multiple() ? "Select just one filled shape"w :
            personal ? (ui.compact() ? "Shift-click a slot to save"w : "Shift-click a swatch or gradient to replace that slot"w) :
            !ui.editor.canGradient() ? (ui.narrow() ? "Select a filled shape"w : "Select a filled shape for gradients"w) :
            ui.editor.editingGradient() ? "Drag the dots to adjust the stops"w :
            ui.narrow() ? "Click a gradient to apply"w : "Choose a gradient, then press J to edit its stops"w;
        label(help,caption,Box(ui.button(Action.brushesTab).right+10,y+4,close.left-2,y+34),
              personal && (ui.paletteUnavailable || ui.paletteNotice.length) ? accent : muted);
        const page = ui.colors();
        Stroke preview;
        foreach (i, ref preset; page.ramps)
        {
            const action = cast(Action)(Action.ramp0+i);
            const b = ui.button(action);
            const hot = hover == action && ui.enabled(action);
            const active = ui.editor.canGradient() &&
                ui.editor.strokes[ui.editor.selected].style.paint.fill == preset.first &&
                sameRamp(ui.editor.strokes[ui.editor.selected].gradient,preset.gradient);
            panel(b,6,hot ? 0x4c4d59 : (active ? 0x503630 : 0x32333c));
            const strip = Box(b.left+6,b.top+5,b.right-6,b.top+21);
            checker(strip);
            preview.style.paint.fill = preset.first;
            preview.gradient = preset.gradient;
            paths.drawStrip(target,preview,strip);
            const x = b.left+14;
            const cy = b.top+32;
            const fg = hot || active ? accent : muted;
            if (preset.gradient.kind == FillKind.radial)
            {
                const ring = Oval(XY(x,cy),5,5);
                const center = Oval(XY(x,cy),2,2);
                target.ellipse(&ring,ink(fg),1,null);
                target.fillEllipse(&center,ink(fg));
            }
            else
            {
                line(x-5,cy,x+5,cy,fg);
                line(x+2,cy-3,x+5,cy,fg);
                line(x+2,cy+3,x+5,cy,fg);
            }
            label(presetNames[ui.pageIndex][i],keyFont,Box(b.left+18,b.top+21,b.right-6,b.bottom),
                  ui.enabled(action) ? light : muted);
            if (hot || active || ui.focus == action) panel(b,6,ui.focus == action ? light : accent,true);
        }
    }

    private static bool sameRamp(Gradient value, ref const Gradient preset)
    {
        value.start = preset.start;
        value.end = preset.end;
        return value == preset;
    }

    private void mirrorTools(ref const Workspace ui, float top)
    {
        const hover = ui.inside ? ui.hit(ui.pointer) : Action.none;
        const narrow = ui.narrow();
        const x = ui.compact() ? 10.0f : 20.0f;
        const edge = ui.button(Action.verticalAxis).left;
        label(ui.placingAxis ? "Symmetry"w : "Mirror copy"w,narrow ? keyFont : buttonFont,
              Box(x,top+3,edge-8,top+29),light);
        Label coordinate;
        if (ui.placingRadial())
        {
            coordinate.guidePosition(ui.radialCenter.x);
            foreach (c; ", "w) coordinate.data[coordinate.count++] = c;
            coordinate.guidePosition(ui.radialCenter.y);
        }
        else
        {
            coordinate.data[coordinate.count++] = ui.guide.horizontal ? 'Y' : 'X';
            coordinate.data[coordinate.count++] = ' ';
            coordinate.guidePosition(ui.guide.position);
            foreach (c; " px"w) coordinate.data[coordinate.count++] = c;
        }
        label(coordinate.text(),keyFont,Box(x,top+25,edge-8,top+50),ui.fitsMirror ? 0x72e0cb : 0xff807b);
        foreach (i; cast(int)Action.verticalAxis .. cast(int)Action.applyMirror+1)
        {
            const action = cast(Action)i;
            const b = ui.button(action);
            if (b.right <= b.left || action == Action.fewerSectors || action == Action.moreSectors) continue;
            const on = action == (ui.placingRadial() ? (ui.kaleidoscope ? Action.kaleidoscopeAxis : Action.radialAxis) :
                ui.guide.horizontal ? Action.horizontalAxis : Action.verticalAxis);
            const enabled = ui.enabled(action);
            const hot = enabled && action == hover;
            const apply = action == Action.applyMirror && enabled;
            panel(b,6,apply ? (hot ? 0xffa881 : accent) : on ? 0x254942 : hot ? 0x474853 : 0x363741);
            if (on) panel(b,6,0x55c6b4,true);
            const text = action == Action.verticalAxis ? "Vertical"w :
                         action == Action.horizontalAxis ? "Horizontal"w :
                         action == Action.radialAxis ? "Radial"w :
                         action == Action.kaleidoscopeAxis ? "Kaleidoscope"w :
                         action == Action.centerAxis ? "Center"w :
                         action == Action.cancelMirror ? "Cancel"w : ui.placingRadial() ? "Apply"w :
                         ui.placingAxis ? "Use axis"w : "Copy"w;
            label(text,narrow ? keyFont : buttonFont,b,apply ? pad : !enabled ? muted : on ? 0x99f4e3 : light);
        }
        const left = ui.button(Action.centerAxis).right+18;
        const right = ui.button(Action.cancelMirror).left-12;
        if (right-left > 240)
            label(ui.fitsMirror ? "Arrow keys move 1 px, Shift moves 10"w : "Keep every anchor on the page"w,
                  caption,Box(left,top,right,top+paletteHeight),ui.fitsMirror ? muted : 0xff807b);
    }

    private void paintTools(ref const Workspace ui)
    {
        const top = ui.paintTop();
        const width = cast(float)ui.windowWidth;
        const cy = top + 28;
        rect(Box(0,top,width,top+paletteHeight),0x2b2c33);
        rect(Box(0,top,width,top+1),border);
        if (ui.mirroring) { mirrorTools(ui,top); return; }
        if (ui.editor.multiple())
        {
            const hover = ui.inside ? ui.hit(ui.pointer) : Action.none;
            foreach (i; cast(int)Action.setTransform .. cast(int)Action.setClear+1)
            {
                const action = cast(Action)i;
                const b = ui.button(action);
                const active = (action == Action.setTransform && ui.editor.transforming()) ||
                    (action == Action.setCoat && ui.editor.selectedCoat() == CoatState.combined);
                const enabled = ui.enabled(action);
                const hot = enabled && action == hover;
                panel(b,6,active ? 0x503630 : (hot ? 0x484953 : 0x363741));
                if (ui.focus == action) panel(b,6,accent,true);
                const text = action == Action.setTransform ? "Transform"w :
                    action == Action.setFrame ? "Frame"w : action == Action.setDuplicate ? "Duplicate"w :
                    action == Action.setMirror ? "Mirror"w : action == Action.setCoat ? "One coat"w :
                    action == Action.setHide ? "Hide"w : action == Action.setLock ? "Lock"w : "Deselect"w;
                label(text,ui.narrow() ? keyFont : buttonFont,b,!enabled ? muted : active || hot ? accent : light);
            }
            if (width >= 1200)
                label("Shift-click to add or remove a part"w,caption,Box(982,top,width-10,top+paletteHeight),muted);
            return;
        }
        const settings = ui.editor.style().paint;
        const selected = ui.currentColor();
        const editing = ui.editor.editingGradient();
        const hover = ui.inside ? ui.hit(ui.pointer) : Action.none;
        foreach (i; cast(int)Action.stroke .. cast(int)Action.closePath+1)
        {
            const action = cast(Action)i;
            const b = ui.button(action);
            if (b.right <= b.left) continue;
            const x = (b.left+b.right)/2;
            const enabled = ui.enabled(action);
            const hot = action == hover && enabled;
            if (action == Action.stroke || action == Action.fill)
            {
                const which = action == Action.stroke ? Channel.stroke : Channel.fill;
                const on = editing ? ui.editor.stopIndex() == (action == Action.fill ?
                    ui.editor.strokes[ui.editor.selected].gradient.count()-1 : 0) : which == ui.channel;
                const visible = editing || settings.visible(which);
                const rgb = editing ? (action == Action.stroke ? settings.fill :
                    ui.editor.strokes[ui.editor.selected].gradient.endColor) : settings.rgb(which);
                const size = ui.narrow() ? 13.0f : 19.0f;
                const left = b.left+(ui.narrow() ? 5 : 10);
                const chip = Box(left,cy-size/2,left+size,cy+size/2);
                panel(b,6,hot ? 0x414149 : 0x1e1f25);
                if (on) panel(b,6,accent,true);
                panel(chip,3,visible ? rgb : 0xffffff);
                if (!editing && visible && which == Channel.fill && ui.editor.closedSelection())
                {
                    const g = ui.editor.strokes[ui.editor.selected].gradient;
                    if (g.active())
                    {
                        const half = Box(chip.left+size/2,chip.top,chip.right,chip.bottom);
                        target.pushClip(&half,1);
                        panel(chip,3,g.endColor);
                        target.popClip();
                    }
                }
                panel(chip,3,0x676875,true);
                if (!visible)
                    line(chip.left,chip.bottom,chip.right,chip.top,0xe94e63,2);
                label(editing ? (action == Action.stroke ? "Start"w : "End"w) :
                      (which == Channel.stroke ? "Stroke"w : "Fill"w),caption,
                      Box(chip.right+(ui.narrow() ? 4 : 7),b.top,b.right,b.bottom),on ? light : muted);
                if (!ui.compact())
                {
                    Label hex;
                    hex.hexColor(rgb);
                    label(visible ? hex.text() : "None"w,keyFont,
                          Box(b.right-68,b.top,b.right-3,b.bottom),muted);
                }
            }
            else if (action <= Action.color15)
            {
                const erase = action == Action.clearPaint;
                const rgb = erase ? 0xffffff : ui.colors().colors[i-Action.color0];
                const mark = erase ? !settings.visible(ui.channel) :
                                   settings.visible(ui.channel) && rgb == selected;
                const r = (b.right-b.left)*0.34f;
                auto dot = Oval(XY(x,cy),r,r);
                target.fillEllipse(&dot,ink(enabled ? rgb : 0x555660));
                target.ellipse(&dot,ink(0xffffff,0.22f),1,null);
                if (erase)
                    line(x-r*0.71f,cy+r*0.71f,x+r*0.71f,cy-r*0.71f,enabled ? 0xe94e63 : 0x9799a3,2);
                if (mark || hot || ui.focus == action)
                {
                    auto rim = Oval(XY(x,cy),r+2.5f,r+2.5f);
                    target.ellipse(&rim,ink(mark ? accent : light),1.5f,null);
                }
                continue;
            }
            else if (action == Action.eyedropper)
            {
                const on = ui.picking();
                const fg = !enabled ? 0x838390 : on || hot ? accent : light;
                panel(b,6,on ? 0x503630 : hot ? 0x484952 : 0x373840);
                if (on) panel(b,6,accent,true);
                const cx = b.left+17;
                line(cx-7,cy+7,cx-3,cy+6,fg);
                line(cx-7,cy+7,cx-6,cy+3,fg);
                line(cx-3,cy+6,cx+4,cy-1,fg);
                line(cx-6,cy+3,cx+1,cy-4,fg);
                line(cx-1,cy-6,cx+6,cy+1,fg,2);
                line(cx+2,cy-3,cx+7,cy-8,fg,4);
                if (b.right-b.left > 40) label("Pick"w,buttonFont,Box(b.left+29,b.top,b.right-4,b.bottom),fg);
            }
            else if (action == Action.library)
            {
                const on = ui.libraryOpen;
                panel(b,6,on ? 0x503630 : (hot ? 0x484952 : 0x373840));
                label(ui.narrow() ? "Lib."w : "Library"w,buttonFont,b,on || hot ? accent : light);
                if (on) panel(b,6,accent,true);
            }
            else if (action == Action.opacity)
            {
                const percent = ui.editor.shownOpacity(ui.channel);
                const track = ui.opacityTrack();
                const value = track.left+(track.right-track.left)*percent/100;
                panel(b,6,hot ? 0x393a43 : 0x1e1f25);
                if (!ui.compact()) label(editing ? "Stop α"w : "Opacity"w,caption,Box(b.left+9,b.top,track.left,b.bottom),enabled ? muted : 0x838390);
                panel(track,2,0x53535f);
                if (enabled)
                {
                    if (value > track.left) rect(Box(track.left,track.top,value,track.bottom),accent);
                    auto knob = Oval(XY(value,cy),5.5f,5.5f);
                    target.fillEllipse(&knob,ink(hot ? 0xffc19b : accent));
                }
                Label num;
                num.number(percent);
                num.data[num.count++] = '%';
                label(enabled ? num.text() : "—"w,keyFont,Box(track.right+4,b.top,b.right-2,b.bottom),enabled ? light : muted);
            }
            else if (action == Action.steady)
            {
                const level = ui.editor.stabilizer();
                const on = level != Stabilizer.off;
                const text = ui.narrow() ?
                    (level == Stabilizer.adaptive ? "Auto"w : level == Stabilizer.high ? "S  High"w : on ? "S  Low"w : "S  Off"w) :
                    (level == Stabilizer.adaptive ? "Adaptive"w : level == Stabilizer.high ? "Steady high"w : on ? "Steady low"w : "Steady off"w);
                panel(b,6,on ? 0x503630 : hot ? 0x484952 : 0x373840);
                if (on) panel(b,6,accent,true);
                label(text,ui.narrow() ? keyFont : buttonFont,b,on || hot ? accent : light);
            }
            else
            {
                const close = action == Action.closePath;
                const name = close && ui.editor.closedSelection() ?
                    (editing ? "Done"w : (ui.narrow() ? "Grad."w : "Gradient"w)) :
                    close ? (ui.narrow() ? "Close"w : "Close path"w) :
                                     (ui.narrow() ? "…"w : "Custom…"w);
                panel(b,6,hot ? 0x484952 : (close && enabled ? 0x503630 : 0x373840));
                label(name,buttonFont,b,enabled ? (close ? accent : light) : 0x90929e);
            }
            if (ui.focus == action) panel(b,6,light,true);
        }
    }

    private void controls(ref const Workspace ui, ref const Stroke s)
    {
        const a = ui.view.screen(s.a), b = ui.view.screen(s.b);
        const h1 = ui.view.screen(s.h1), h2 = ui.view.screen(s.h2);
        foreach (side; 0 .. 2)
        {
            const p = side ? b : a, q = side ? h2 : h1;
            const x = cast(float)p.x, y = cast(float)p.y;
            const u = cast(float)q.x, v = cast(float)q.y;
            line(x,y,u,v,0xffffff,2.4f);
            line(x,y,u,v,0xe56436,1.3f);
        }
        foreach (i; 0 .. 4)
        {
            const p = i == 0 ? a : (i == 1 ? b : (i == 2 ? h1 : h2));
            const x = cast(float)p.x, y = cast(float)p.y;
            const dx = ui.pointer.x - p.x, dy = ui.pointer.y - p.y;
            const hot = ui.inside && dx*dx + dy*dy < 81;
            const radius = hot ? 6.5f : 5.0f;
            const fill = hot ? 0xffc7aa : 0xffffff;
            const rim = 0xd95122;
            if (i < 2)
            {
                auto box = Box(x-radius,y-radius,x+radius,y+radius);
                rect(box,fill);
                target.rectangle(&box,ink(rim),2,null);
            }
            else
            {
                auto dot = Oval(XY(x,y),radius,radius);
                target.fillEllipse(&dot,ink(fill));
                target.ellipse(&dot,ink(rim),2,null);
            }
        }
    }

    // These are construction lines below the artwork. They follow document
    // coordinates but use a fixed screen pen for legibility while zooming.
    private void faceGuides(ref const View v, ref const FigureGuides g, ref const FaceGuides face, Box clip)
    {
        const head = cast(float)((g.level(v.page,2)-g.level(v.page,0))*v.scale());
        const column = cast(float)(v.page.width*v.scale()/g.columns);
        const span = head < column ? head : column;
        if (span < 12) return;
        static immutable wstring[3] names = ["Eyes"w,"Nose"w,"Mouth"w];
        const eyeRadius = cast(float)(face.radius(v.page,g,0)*v.scale());
        foreach (col; 0 .. g.columns)
        {
            const x = cast(float)v.screen(Point(g.axis(v.page,col),0)).x;
            if (x+column/2 < clip.left || x-column/2 > clip.right) continue;
            float last = -100;
            foreach (i; 0 .. FaceGuides.count)
            {
                const y = cast(float)v.screen(Point(0,face.level(v.page,g,i))).y;
                if (y < clip.top || y > clip.bottom) continue;
                const radius = cast(float)(face.radius(v.page,g,i)*v.scale());
                line(x-radius,y,x+radius,y,0x9851ca,1.4f);
                if (col == 0 && i == 0)
                {
                    const tick = span < 60 ? span/10 : 6;
                    foreach (right; [false,true])
                    {
                        const px = cast(float)v.screen(Point(face.eyeX(v.page,g,right),0)).x;
                        line(px,y-tick,px,y+tick,0x7534aa,1.6f);
                    }
                }
                const start = x+eyeRadius+4;
                if (head >= 145 && y-last >= 18 && start+48 < x+column/2 && start+48 < clip.right)
                {
                    label(names[i],keyFont,Box(start,y-9,start+48,y+9),0x6a3193);
                    last = y;
                }
            }
        }
    }

    private void figureGuides(ref const View v, ref const FigureGuides g, Box page, Box clip)
    {
        if (!g.valid() || page.right <= clip.left || page.left >= clip.right ||
            page.bottom <= clip.top || page.top >= clip.bottom) return;
        const top = cast(float)v.screen(Point(0,g.level(v.page,0))).y;
        const bottom = cast(float)v.screen(Point(0,g.level(v.page,g.halves))).y;
        const half = (bottom-top)/g.halves;
        const column = (page.right-page.left)/g.columns;
        const stroke = cast(float)(1/v.pixelRatio);
        static immutable wstring[4] names = ["Front"w,"Side"w,"Back"w,"Three-quarter"w];
        const left = page.left < clip.left ? clip.left : page.left;
        const right = page.right > clip.right ? clip.right : page.right;
        foreach (i; 0 .. g.columns)
        {
            const x = cast(float)v.screen(Point(g.axis(v.page,i),0)).x;
            if (i && column >= 32)
            {
                const edge = x-column/2;
                line(edge,top,edge,bottom,0xd4e1eb,stroke);
            }
            if (column < 10) continue;
            line(x,top,x,bottom,0x68b4c9,1);
            if (column >= 105 && top-page.top >= 19 && top >= clip.top && top < clip.bottom+20)
                label(names[i],keyFont,Box(x-51,top-20,x+51,top-1),0x22677d);
        }
        foreach (i; 0 .. g.halves+1)
        {
            const limit = i == 0 || i == g.halves;
            const minor = i%2 && !limit;
            if (!limit && (half < 4 || (minor && (!g.subdivisions || half < 12)))) continue;
            const y = cast(float)v.screen(Point(0,g.level(v.page,i))).y;
            if (y < clip.top || y > clip.bottom) continue;
            const tone = limit ? 0x4595af : minor ? 0xd4e8ef : 0x8bc4d5;
            line(left,y,right,y,tone,limit ? 1.4f : minor ? stroke : 1);
            if (!minor && half >= 10 && column >= 84 && y-page.top >= 10 && page.bottom-y >= 10 &&
                (i != g.halves-1 || half >= 22))
            {
                Label count;
                count.guidePosition(i/2.0);
                const tag = Box(page.left+4,y-8,page.left+34,y+8);
                panel(tag,4,0xe8f5f8);
                label(count.text(),keyFont,tag,0x22677d);
            }
        }
    }

    private void drawGrid(ref const View view, Box page, Box clip)
    {
        target.pushClip(&page, 1);
        target.antialias(1);
        const step = view.visibleGridSpacing();
        const stroke = cast(float)(1 / view.pixelRatio);
        // Only ranges intersecting the viewport are submitted to the driver.
        for (int i = 1; i * step < view.page.width; ++i)
        {
            const x = cast(float)view.screen(Point(i*step, 0)).x;
            if (x >= clip.left && x < clip.right)
                line(x, clip.top, x, clip.bottom, i % 4 ? 0xe9ebef : 0xd4d8df, stroke);
        }
        for (int i = 1; i * step < view.page.height; ++i)
        {
            const y = cast(float)view.screen(Point(0, i*step)).y;
            if (y >= clip.top && y < clip.bottom)
                line(clip.left, y, clip.right, y, i % 4 ? 0xe9ebef : 0xd4d8df, stroke);
        }
        target.antialias(0);
        target.popClip();
    }

    private void visibilityEye(float w, float y, bool hidden, Column hover)
    {
        const eye = w-57;
        const eyeColor = hover == Column.visibility ? accent : hidden ? 0x8e8f9b : muted;
        if (hover == Column.visibility) panel(Box(eye-13,y-13,eye+13,y+13),5,0x45464f);
        auto rim = Oval(XY(eye,y),8,5);
        target.ellipse(&rim,ink(eyeColor),1.3f,null);
        if (hidden) line(eye-7,y+7,eye+7,y-7,eyeColor,1.8f);
        else
        {
            auto pupil = Oval(XY(eye,y),2.5f,2.5f);
            target.fillEllipse(&pupil,ink(eyeColor));
        }
    }

    private void objectState(float w, float y, ref const Stroke s, Column hover)
    {
        visibilityEye(w,y,s.invisible(),hover);
        const x = w-29;
        const fg = s.frozen() || hover == Column.lock ? accent : 0x90929e;
        if (hover == Column.lock) panel(Box(x-13,y-13,x+13,y+13),5,0x45464f);
        const offset = s.frozen() ? 0.0f : 3.0f;
        panel(Box(x-3.5f+offset,y-8,x+3.5f+offset,y+1),3.5f,fg,true);
        const body = Box(x-6,y-2,x+6,y+7);
        panel(body,2,s.frozen() ? fg : 0x303139);
        if (!s.frozen())
        {
            panel(body,2,fg,true);
            line(x+6.5f,y-4,x+6.5f,y-1,hover == Column.lock ? 0x45464f : 0x303139,2);
        }
        else line(x,y+1,x,y+4,0x503630,1.5f);
    }

    private void objectPanel(ref const Workspace ui)
    {
        const list = &ui.list;
        const x = cast(float)ui.panelLeft(), w = cast(float)ui.windowWidth;
        const bottom = cast(float)(ui.view.height+header);
        const hover = ui.inside ? ui.hit(ui.pointer) : Action.none;
        const hoveredRow = ui.inside ? ui.rowAt(ui.pointer) : -1;
        auto clip = Box(x,header,w,bottom);
        target.pushClip(&clip,1);
        rect(clip,0x222329);
        rect(Box(x,header,x+1,bottom),border);
        foreach (tab; [Action.objectTab,Action.groupTab,Action.layerTab])
        {
            const b = ui.button(tab);
            const active = tab == (list.layers ? Action.layerTab : list.groups ? Action.groupTab : Action.objectTab);
            if (active || hover == tab) panel(b,6,active ? 0x503630 : 0x34353e);
            if (ui.focus == tab) panel(b,6,accent,true);
            label(tab == Action.objectTab ? "Objects"w : tab == Action.layerTab ? "Layers"w : "Groups"w,
                  list.tight(ui.view.height) ? keyFont : buttonFont,b,active ? accent : light);
        }
        Label counter;
        counter.number(list.count);
        if (list.size)
        {
            counter.data[counter.count++] = '/';
            counter.number(list.layers ? ui.editor.layers.count : list.groups ? list.indexByGroup.total : ui.editor.count);
        }
        if (list.layers)
        {
            const b = ui.button(Action.folders);
            const hot = hover == Action.folders;
            panel(b,6,hot ? 0x384651 : 0x303b43);
            if (ui.focus == Action.folders) panel(b,6,accent,true);
            label("Folders"w,keyFont,b,ui.enabled(Action.folders) ? 0x99dbd9 : muted);
        }
        else
            label(counter.text(),keyFont,Box(x+230,header,w-44,header+46),muted);
        const field = ui.button(Action.search);
        const tight = list.tight(ui.view.height);
        const search = Box(field.left,field.top,list.size ? ui.button(Action.clearQuery).right : field.right,field.bottom);
        panel(search,7,pad);
        if (ui.focus == Action.search || hover == Action.search || list.typing)
            panel(search,7,accent,true);
        const sx = x+31, sy = (field.top+field.bottom)/2;
        auto glass = Oval(XY(sx,sy),5.5f,5.5f);
        target.ellipse(&glass,ink(muted),1.5f,null);
        line(sx+4,sy+4,sx+9,sy+9,muted);
        Label capacity;
        if (list.layers && !list.size && !tight)
        {
            capacity.add("Find   "w);
            capacity.number(ui.editor.layers.count);
            capacity.add("/"w);
            capacity.number(maxLayers);
        }
        if (!list.typing)
            label(list.size ? list.query() : tight ? "Find"w : list.layers ? capacity.text() : list.groups ? "Search groups"w : "Search name, group or #ID"w,caption,
                  Box(x+51,field.top,field.right-5,field.bottom),list.size ? light : muted);
        foreach (action; [Action.closeObjects,Action.clearQuery])
        {
            if (!ui.enabled(action)) continue;
            const b = ui.button(action);
            const cx = (b.left+b.right)/2, cy = (b.top+b.bottom)/2;
            if (ui.focus == action) panel(b,6,accent,true);
            const fg = hover == action ? accent : muted;
            line(cx-4.5f,cy-4.5f,cx+4.5f,cy+4.5f,fg);
            line(cx+4.5f,cy-4.5f,cx-4.5f,cy+4.5f,fg);
        }

        if (!list.count)
            label(list.layers ? "No layers match"w : ui.editor.count ? "No objects match"w : "Your drawing is empty"w,buttonFont,
                Box(x+14,header+list.firstY(ui.view.height),w-14,bottom-list.footerHeight(ui.view.height)),muted);
        foreach (i; 0 .. list.rows)
        {
            const index = list.visible(i);
            if (index < 0) break;
            const t = cast(float)(header+list.firstY(ui.view.height)+i*ObjectList.row), cy = t+ObjectList.row/2;
            if (list.layers)
            {
                if (list.isFolder(index))
                {
                    const first = index-maxLayers;
                    const top = ui.editor.layers.folderTop(first);
                    const folder = &ui.editor.layers.rows[first];
                    const active = ui.editor.layers.find(ui.editor.activeLayer);
                    const current = folder.collapsed && first <= active && active <= top;
                    const tone = folder.folderHidden ? 0x999ba7 : current ? accent : 0x99dbd9;
                    panel(Box(x+9,t+1,w-15,t+ObjectList.row-1),6,
                          current ? 0x503630 : hoveredRow == index ? 0x384651 : 0x29343b);
                    if (folder.collapsed)
                    {
                        line(x+21,cy-4,x+25,cy,tone);
                        line(x+25,cy,x+21,cy+4,tone);
                    }
                    else
                    {
                        line(x+19,cy-2,x+23,cy+2,tone);
                        line(x+23,cy+2,x+27,cy-2,tone);
                    }
                    panel(Box(x+34,cy-7,x+42,cy-3),1.5f,tone);
                    panel(Box(x+34,cy-5,x+51,cy+7),2,tone);
                    label(folder.folderLabel(),caption,Box(x+60,t,current ? w-166 : w-74,t+ObjectList.row),tone);
                    if (current) label(ui.editor.layers.rows[active].label(),caption,
                                       Box(w-161,t,w-73,t+ObjectList.row),folder.folderHidden ? muted : light);
                    visibilityEye(w,cy,folder.folderHidden,hoveredRow == index ? ui.stateColumn(ui.pointer) : Column.name);
                    Label total;
                    total.number(top-first+1);
                    label(total.text(),keyFont,Box(w-43,t,w-15,t+ObjectList.row),tone);
                    continue;
                }
                const layer = &ui.editor.layers.rows[index];
                const dim = ui.editor.layers.hiddenAt(index);
                const current = ui.editor.activeLayer == layer.id;
                if (current || hoveredRow == index)
                    panel(Box(x+9,t+1,w-15,t+ObjectList.row-1),6,current ? 0x503630 : 0x34353e);
                if (current) panel(Box(x+9,t+7,x+12,t+ObjectList.row-7),1.5f,accent);
                if (!list.size && ui.editor.layers.rows[ui.editor.layers.artwork(index)].folder[0])
                    line(x+16,t,x+16,t+ObjectList.row,0x446161);
                const tone = current ? accent : muted;
                if (layer.mask != Mask.none)
                {
                    const badge = Box(x+21,cy-10,x+41,cy+10);
                    panel(badge,5,0x35384c);
                    label(layer.mask == Mask.hide ? "H"w : "R"w,keyFont,badge,dim ? muted : 0xb7caff);
                    line(x+48,cy,x+48,cy+15,muted);
                    line(x+48,cy+15,x+43,cy+15,muted);
                }
                else if (layer.blend == Blend.normal)
                {
                    foreach (dy; [0,5])
                    {
                        line(x+22,cy+dy-2,x+31,cy+dy+2,tone);
                        line(x+31,cy+dy+2,x+40,cy+dy-2,tone);
                    }
                    line(x+22,cy-2,x+31,cy-6,tone);
                    line(x+31,cy-6,x+40,cy-2,tone);
                }
                else
                {
                    const badge = Box(x+21,cy-10,x+41,cy+10);
                    const shadow = layer.blend == Blend.multiply;
                    panel(badge,5,shadow ? 0x403657 : 0x254652);
                    label(shadow ? "M"w : "S"w,keyFont,badge,dim ? muted :
                          shadow ? 0xd6c2ff : 0x98e7ec);
                }
                const alpha = current ? ui.editor.shownLayerOpacity() : layer.opacity;
                if (alpha < 100)
                {
                    Label percent;
                    percent.number(alpha);
                    percent.data[percent.count++] = '%';
                    label(percent.text(),keyFont,Box(w-151,t,w-113,t+ObjectList.row),accent);
                }
                if (layer.clipped)
                {
                    const mark = dim ? muted : 0x99dbd9;
                    line(x+57,cy-5,x+50,cy-5,mark,1.5f);
                    line(x+50,cy-5,x+50,cy+6,mark,1.5f);
                    line(x+46,cy+2,x+50,cy+6,mark,1.5f);
                    line(x+54,cy+2,x+50,cy+6,mark,1.5f);
                }
                label(layer.label(),caption,Box(x+(layer.clipped ? 63 : layer.mask != Mask.none ? 56 : 49),t,w-(alpha < 100 ? 151 : 114),t+ObjectList.row),
                      dim ? 0x9799a5 : current ? 0xffc19b : light);
                Label n;
                n.number(ui.editor.layerSize(layer.id));
                label(n.text(),keyFont,Box(w-114,t,w-71,t+ObjectList.row),tone);
                Stroke flags;
                flags.hidden = layer.hidden;
                flags.locked = layer.locked;
                objectState(w,cy,flags,hoveredRow == index ? ui.stateColumn(ui.pointer) : Column.name);
                continue;
            }
            const s = &ui.editor.strokes[index];
            const active = list.groups ? list.indexByGroup.rows[index].selected != 0 : ui.editor.selectedAt(index);
            if (active || hoveredRow == index)
                panel(Box(x+9,t+1,w-15,t+ObjectList.row-1),6,active ? 0x503630 : 0x34353e);
            if (active) panel(Box(x+9,t+7,x+12,t+ObjectList.row-7),1.5f,accent);
            if (list.groups)
            {
                const g = &list.indexByGroup.rows[index];
                const tone = active ? accent : muted;
                panel(Box(x+21,cy-5,x+35,cy+7),2,tone,true);
                panel(Box(x+25,cy-8,x+39,cy+4),2,active ? 0x503630 : 0x303139);
                panel(Box(x+25,cy-8,x+39,cy+4),2,tone,true);
                const name = s.group[0] ? s.groupName() : "Ungrouped"w;
                label(name,caption,Box(x+49,t,w-116,t+ObjectList.row),
                      g.allHidden() ? 0x9799a5 : active ? 0xffc19b : light);
                Label n;
                n.number(g.count);
                label(n.text(),keyFont,Box(w-116,t,w-71,t+ObjectList.row),active ? accent : muted);
                Stroke flags;
                flags.hidden = g.allHidden();
                flags.locked = g.allLocked();
                objectState(w,cy,flags,hoveredRow == index ? ui.stateColumn(ui.pointer) : Column.name);
                if (g.hidden && !flags.hidden) line(w-61,cy+10,w-53,cy+10,accent,2);
                if (g.locked && !flags.locked) line(w-33,cy+10,w-25,cy+10,accent,2);
                continue;
            }
            const paint = s.style.paint;
            const chip = Box(x+23,cy-8,x+39,cy+8);
            panel(chip,4,0x1b1b20);
            if (s.closed())
            {
                if (paint.solid) panel(chip,4,paint.fill);
                if (paint.outline)
                {
                    if (paint.solid) panel(Box(x+22,cy-9,x+40,cy+9),4,paint.stroke,true);
                    else panel(Box(x+25,cy-6,x+37,cy+6),3,paint.stroke,true);
                }
            }
            else
            {
                panel(chip,4,0x868790);
                line(x+26,cy+4,x+36,cy-4,paint.stroke,3);
            }
            panel(chip,4,0x72737d,true);
            Label id;
            id.data[id.count++] = '#';
            id.number(s.id);
            const left = w-(id.count > 6 ? 163 : 124);
            label(s.label(),caption,Box(x+50,t,left,t+ObjectList.row),
                  s.invisible() ? 0x9799a5 : active ? 0xffc19b : light);
            label(id.text(),keyFont,Box(left,t,w-71,t+ObjectList.row),active ? accent : 0xa2a3ae);
            objectState(w,cy,*s,hoveredRow == index ? ui.stateColumn(ui.pointer) : Column.name);
        }
        if (ui.layerDrag.moving)
        {
            const drag = &ui.layerDrag;
            const y = cast(float)(header+list.firstY(ui.view.height));
            const origin = list.position(drag.index)-list.first;
            if (origin >= 0 && origin < list.rows)
            {
                const t = y+origin*ObjectList.row;
                panel(Box(x+9,t+1,w-15,t+ObjectList.row-1),6,accent,true);
            }
            const gap = drag.gap-list.first;
            if (gap >= 0 && gap <= list.rows && drag.result != Placement.unchanged)
            {
                const t = y+gap*ObjectList.row;
                const color = drag.result == Placement.ready ? 0x80e4cf : 0xff807b;
                line(x+15,t,w-21,t,color,2.5f);
                panel(Box(x+11,t-3,x+18,t+3),3,color);
                panel(Box(w-24,t-3,w-17,t+3),3,color);
            }
        }
        if (list.maximum()) panel(ui.thumb(),2.5f,ui.scrolling ? accent : 0x60616e);
        const edge = bottom-list.footerHeight(ui.view.height);
        rect(Box(x+1,edge,w,bottom),chrome);
        rect(Box(x+1,edge,w,edge+1),border);
        if (list.layers)
        {
            const rank = ui.editor.layers.find(ui.editor.activeLayer);
            const activeRow = &ui.editor.layers.rows[rank];
            const mask = ui.editor.onMask();
            const linked = ui.editor.layers.hasMask(rank);
            const maskButton = ui.button(Action.layerMask);
            const canMask = ui.enabled(Action.layerMask);
            panel(maskButton,6,mask || linked ? 0x35384c : !canMask ? 0x2d2e35 :
                  hover == Action.layerMask ? 0x4a4040 : 0x393a43);
            if (ui.focus == Action.layerMask) panel(maskButton,6,accent,true);
            label(mask ? "Artwork"w : linked ? "Mask"w : "+ Mask"w,keyFont,maskButton,
                  !canMask ? muted : mask || linked ? 0xb7caff : hover == Action.layerMask ? accent : light);
            const toggleAction = mask ? Action.releaseMask : Action.layerClip;
            const toggle = ui.button(toggleAction);
            const clipped = ui.editor.clipAction() == LayerOp.unclip;
            const canClip = ui.enabled(toggleAction);
            panel(toggle,6,clipped ? 0x254652 : !canClip ? 0x2d2e35 : hover == toggleAction ? 0x4a4040 : 0x393a43);
            if (ui.focus == toggleAction) panel(toggle,6,accent,true);
            label(mask ? "Release"w : clipped ? "Unclip"w : tight ? "Clip"w : "Clip below"w,keyFont,toggle,
                  !canClip ? muted : clipped ? 0x99dbd9 : hover == toggleAction ? accent : light);
            if (mask)
            {
                foreach (action; [Action.maskHide,Action.maskReveal,Action.maskBypass,Action.cycleMask])
                {
                    const tab = ui.button(action);
                    if (tab.right <= tab.left) continue;
                    const hide = activeRow.mask == Mask.hide;
                    const on = action == Action.maskBypass ? activeRow.hidden :
                               !activeRow.hidden && (action == Action.cycleMask || (action == Action.maskHide) == hide);
                    const ok = ui.enabled(action);
                    panel(tab,6,on ? 0x3e4565 : hover == action && ok ? 0x42434c : 0x303139);
                    if (ui.focus == action) panel(tab,6,accent,true);
                    label(action == Action.maskBypass ? (activeRow.hidden ? "Enable"w : "Bypass"w) :
                          action == Action.maskHide || (action == Action.cycleMask && hide) ? "Hide"w : "Reveal"w,
                          keyFont,tab,!ok ? muted : on ? 0xcad4ff : hover == action ? accent : light);
                }
            }
            else foreach (action; [Action.blendNormal,Action.blendMultiply,Action.blendScreen,Action.cycleBlend])
            {
                const tab = ui.button(action);
                if (tab.right <= tab.left) continue;
                const current = ui.editor.layerMode();
                const mode = action == Action.cycleBlend ? current : cast(Blend)(action-Action.blendNormal);
                const on = current == mode;
                const ok = ui.enabled(action);
                const over = hover == action && ok;
                panel(tab,6,on ? 0x503630 : over ? 0x42434c : 0x303139);
                if (ui.focus == action) panel(tab,6,accent,true);
                label(mode == Blend.normal ? "Normal"w : mode == Blend.multiply ? "Multiply"w : "Screen"w,
                      keyFont,tab,!ok ? 0x9996a3 : on ? 0xffc19b : over ? accent : light);
            }
            const b = ui.button(Action.layerOpacity);
            const track = ui.layerOpacityTrack();
            const percent = ui.editor.shownLayerOpacity();
            const value = track.left+(track.right-track.left)*percent/100;
            const enabled = ui.enabled(Action.layerOpacity);
            const hot = enabled && (hover == Action.layerOpacity || ui.editor.part == Part.layerOpacity);
            panel(b,6,hot ? 0x393a43 : 0x1e1f25);
            if (ui.focus == Action.layerOpacity) panel(b,6,accent,true);
            label(tight ? "Opacity"w : mask ? "Mask opacity"w : "Layer opacity"w,caption,
                  Box(b.left+(tight ? 5 : 10),b.top,track.left,b.bottom),enabled ? light : muted);
            panel(track,2,0x53535f);
            if (value > track.left) rect(Box(track.left,track.top,value,track.bottom),enabled ? accent : 0x777784);
            auto knob = Oval(XY(value,(track.top+track.bottom)/2),5.5f,5.5f);
            target.fillEllipse(&knob,ink(enabled ? (hot ? 0xffc19b : accent) : 0x868790));
            Label num;
            num.number(percent);
            num.data[num.count++] = '%';
            label(num.text(),keyFont,Box(track.right+8,b.top,b.right-3,b.bottom),enabled ? light : muted);
        }
        foreach (action; [Action.layerAdd,Action.layerDuplicate,Action.layerRename,Action.layerRemove,Action.layerMove,
                          Action.layerRaise,Action.layerLower,Action.frame,Action.duplicate,Action.mirror,Action.raise,Action.lower,
                          Action.groupName,Action.ungroup,Action.byPrefix,
                          Action.transformBox,Action.flipX,Action.flipY,Action.turn])
        {
            const b = ui.button(action);
            if (b.right <= b.left) continue;
            const ok = ui.enabled(action);
            const hot = hover == action && ok;
            const active = action == Action.transformBox && ui.editor.transforming();
            const fg = !ok ? 0x81828e : (hot || active ? accent : light);
            panel(b,6,active ? 0x503630 : (hot ? 0x4a4040 : (ok ? 0x393a43 : 0x2d2e35)));
            if (ui.focus == action) panel(b,6,accent,true);
            if ((action == Action.layerRaise || action == Action.layerLower) && list.foldedActive(ui.editor))
                label(action == Action.layerRaise ? (tight ? "F ↑"w : "Folder ↑"w) :
                                                    (tight ? "F ↓"w : "Folder ↓"w),keyFont,b,fg);
            else if (tight && action >= Action.layerAdd && action <= Action.layerLower)
                label(action == Action.layerAdd ? "+"w : action == Action.layerDuplicate ? "Copy"w :
                      action == Action.layerRename ? "Name"w :
                      action == Action.layerRemove ? "Del"w : action == Action.layerMove ? "Move"w :
                      action == Action.layerRaise ? "Up"w : "Down"w,keyFont,b,fg);
            else if (action >= Action.layerAdd && action <= Action.layerLower)
                label(action == Action.layerAdd ? "+ New"w : action == Action.layerDuplicate ? "Duplicate"w :
                      action == Action.layerRename ? "Rename…"w :
                      action == Action.layerRemove ? "Delete empty"w : action == Action.layerMove ? "Move selection here"w :
                      action == Action.layerRaise ? "Raise"w : "Lower"w,keyFont,b,fg);
            else if (action >= Action.groupName && action <= Action.byPrefix)
                label(action == Action.groupName ? "Group…"w : action == Action.ungroup ?
                      "Ungroup"w : "By prefix"w,keyFont,b,fg);
            else if (action >= Action.transformBox)
                label(action == Action.transformBox ? "Transform"w : action == Action.flipX ? "Flip X"w :
                      action == Action.flipY ? "Flip Y"w : "90°"w,keyFont,b,fg);
            else if (action == Action.frame || action == Action.duplicate || action == Action.mirror)
                label(action == Action.frame ? "Frame"w : action == Action.mirror ? "Mirror"w : "Duplicate"w,keyFont,b,fg);
            else
            {
                const cx = (b.left+b.right)/2, cy = (b.top+b.bottom)/2;
                const d = action == Action.raise ? -1.0f : 1.0f;
                line(cx,cy-6*d,cx,cy+6*d,fg);
                line(cx,cy+6*d,cx-5,cy+d,fg);
                line(cx,cy+6*d,cx+5,cy+d,fg);
            }
        }
        target.popClip();
    }

    private void toolbar(ref const Workspace ui)
    {
        const w = cast(float)ui.windowWidth;
        rect(Box(0,0,w,header), chrome);
        rect(Box(0,61,w,62), border);

        // Three folded lines form the studio mark.
        foreach (i; 0 .. 3)
        {
            const y = 24.0f + i * 7;
            const tone = i == 0 ? 0xffc19b : (i == 1 ? accent : 0xf67252);
            line(21,y+3,33,y-3,tone,3.8f);
            line(31.5f,y-3,44,y+3,tone,3.8f);
        }
        if (w >= 700) label(w < 800 ? "Genesis"w : "Genesis Art Studio"w, title, Box(57,0,231,62), light);
        if (w >= 800) rect(Box(230,21,231,41), border);
        const file = ui.button(Action.file);
        const over = ui.inside ? ui.hit(ui.pointer) : Action.none;
        panel(file,7,over == Action.file ? 0x484953 : 0x35363f);
        if (ui.focus == Action.file) panel(file,7,accent,true);
        label("File"w,buttonFont,Box(file.left,file.top,file.right-14,file.bottom),ui.mirroring ? muted : light);
        line(file.right-21,29,file.right-17,33,muted,1.5f);
        line(file.right-17,33,file.right-13,29,muted,1.5f);
        if (w >= 910)
        {
            const b = ui.button(Action.live);
            const hot = over == Action.live || ui.focus == Action.live;
            const on = ui.linked;
            const tone = on ? (ui.paused ? 0xffc096 : 0x7adcc2) : muted;
            panel(b,7,on ? (ui.paused ? 0x4c352d : 0x203d39) : (hot ? 0x484953 : 0x35363f));
            if (hot) panel(b,7,tone,true);
            auto ring = Oval(XY(b.left+15,31),4,4);
            target.fillEllipse(&ring,ink(tone));
            label(on && ui.paused ? "Hold"w : on && ui.following ? "Follow"w : "Live"w,buttonFont,Box(b.left+13,b.top,b.right,b.bottom),tone);
        }
        if (w >= 980)
        {
            if (ui.editor.selected >= 0)
            {
                const b = ui.button(Action.rename);
                const hot = (over == Action.rename || ui.focus == Action.rename) && !ui.editor.multiple();
                panel(b,6,hot ? 0x414149 : 0x1e1f26);
                Label count;
                if (ui.editor.multiple())
                {
                    count.number(ui.editor.selectionCount());
                    if (ui.editor.canReverseSelection())
                    {
                        count.add("  /  From #"w);
                        count.number(ui.editor.strokes[ui.editor.selected].id);
                    }
                    else count.add(" selected"w);
                }
                const name = ui.editor.multiple() ? count.text() : ui.editor.strokes[ui.editor.selected].label();
                target.pushClip(&b,1);
                label(name,caption,Box(b.left+11,b.top,b.right-8,b.bottom),hot ? accent : light);
                target.popClip();
            }
            else if (ui.enabled(Action.recover))
            {
                const b = ui.button(Action.recover);
                panel(b,7,over == Action.recover ? 0x664035 : 0x503630);
                if (ui.focus == Action.recover) panel(b,7,accent,true);
                label("Recover draft"w,buttonFont,b,accent);
            }
            else if (ui.linked)
            {
                Label count;
                count.number(ui.changes);
                label(count.text(),buttonFont,Box(410,0,457,62),0x7adcc2);
                if (ui.button(Action.undo).left > 538)
                    label(ui.changes == 1 ? "live edit"w : "live edits"w,caption,Box(459,0,540,62),muted);
            }
            else if (ui.button(Action.undo).left > 535)
            {
                Label size;
                size.number(ui.view.page.width);
                foreach (c; " × "w) size.data[size.count++] = c;
                size.number(ui.view.page.height);
                foreach (c; " px"w) size.data[size.count++] = c;
                label(size.text(),caption,Box(421,0,535,62),muted);
            }
        }
        const start = ui.button(Action.smaller);
        const finish = ui.button(Action.larger);
        panel(Box(start.left,start.top,finish.right,finish.bottom), 7, 0x191a20);
        rect(Box(start.left-11,20,start.left-10,42), border);
        const hover = ui.inside && !ui.dragging ? ui.hit(ui.pointer) : Action.none;
        historyButtons(ui,hover);
        strokeTools(ui,hover);
        foreach (i; cast(int)Action.grid .. cast(int)Action.fit + 1)
        {
            const action = cast(Action)i;
            const b = ui.button(action);
            const hot = hover == action;
            const down = ui.pressed == action && hot;
            const on = (action == Action.grid && ui.grid) || (action == Action.fit && ui.view.fitted);
            const fg = !ui.enabled(action) ? 0x777983 : (on ? accent : (hot || action != Action.grid ? light : muted));
            if (hot || on || action == Action.fit)
                panel(b, 7, down ? 0x58413a : (hot ? 0x414149 : (on ? 0x49332e : 0x34353e)));
            if (ui.focus == action) panel(b, 7, accent, true);
            const x = (b.left + b.right) / 2;
            switch (action)
            {
                case Action.grid:
                    foreach (n; 0 .. 2) foreach (m; 0 .. 2)
                    {
                        const l = b.left + 10 + m * 8;
                        const t = 24.5f + n * 8;
                        panel(Box(l,t,l+5,t+5), 1, fg, true);
                    }
                    label(ui.editor.snapGrid ? "Snap"w : "Grid"w, buttonFont, Box(b.left+24,b.top,b.right,b.bottom), fg);
                    break;
                case Action.actual:
                    Label value;
                    value.percent(ui.view.zoom);
                    label(value.text(), buttonFont, b, fg);
                    break;
                case Action.larger:
                    line(x,25,x,37,fg);
                    goto case Action.smaller;
                case Action.smaller:
                    line(x-6,31,x+6,31,fg);
                    break;
                case Action.fit:
                    foreach (sx; [-1,1]) foreach (sy; [-1,1])
                    {
                        const u = b.left + 18 + 7*sx;
                        const v = 31.0f + 6*sy;
                        line(u, v, u - sx*5, v, fg);
                        line(u, v-sy*0.5f, u, v-sy*4, fg);
                    }
                    label("Fit"w, buttonFont, Box(b.left+24,b.top,b.right,b.bottom), fg);
                    break;
                default: break;
            }
        }
    }

    private void historyButtons(ref const Workspace ui, Action hover)
    {
        foreach (action; [Action.undo,Action.redo,Action.remove])
        {
            const b = ui.button(action);
            const enabled = ui.enabled(action);
            const hot = hover == action && enabled;
            const tone = !enabled ? 0x777983 : (hot ? accent : light);
            if (hot) panel(b,6,0x414149);
            if (ui.focus == action) panel(b,6,accent,true);
            const x = b.left + 18;
            if (action == Action.remove)
            {
                line(x-7,26,x+7,26,tone);
                line(x-3,23.5f,x+3,23.5f,tone);
                panel(Box(x-5,28,x+5,38),1,tone,true);
                line(x-2,30,x-2,36,tone,1);
                line(x+2,30,x+2,36,tone,1);
            }
            else
            {
                const sign = action == Action.undo ? 1.0f : -1.0f;
                line(x-sign*7,29,x-sign*2,24,tone);
                line(x-sign*7,28,x-sign*2,33,tone);
                line(x-sign*7,28.5f,x+sign*3,28.5f,tone);
                line(x+sign*3,28.5f,x+sign*6,31.5f,tone);
                line(x+sign*6,31,x+sign*6,35,tone);
                line(x+sign*6,34.5f,x+sign*4,37,tone);
                line(x+sign*4,36.5f,x-sign*3,36.5f,tone);
            }
            if (!ui.compact())
                label(action == Action.undo ? "Undo"w : (action == Action.redo ? "Redo"w : "Delete"w),
                      caption,Box(x+14,14,b.right,48),tone);
        }
    }

    private void gradientBar(ref const Workspace ui, Action hover)
    {
        const s = &ui.editor.strokes[ui.editor.selected];
        const area = ui.button(Action.stopStrip);
        const b = ui.stopTrack();
        const active = ui.editor.currentStop();
        checker(b);
        paths.drawStrip(target,*s,b);
        stopHandles(s.gradient,s.style.paint.fill,ui.editor.stopIndex(),XY(b.left,87.5f),XY(b.right,87.5f));
        if (ui.focus == Action.stopStrip) panel(area,6,accent,true);
        const right = ui.button(Action.addStop).left;
        Label info;
        info.number(active.position);
        info.data[info.count++] = '%';
        if (!ui.compact())
        {
            const swatch = Box(area.right+6,80,area.right+21,95);
            panel(swatch,3,active.rgb);
            panel(swatch,3,muted,true);
        }
        label(info.text(),keyFont,Box(area.right+(ui.compact() ? 0 : 21),70,right,105),accent);
        foreach (action; [Action.addStop,Action.dropStop])
        {
            const box = ui.button(action);
            const enabled = ui.enabled(action);
            const hot = hover == action && enabled;
            panel(box,6,hot ? 0x503630 : 0x393a43);
            if (ui.focus == action) panel(box,6,accent,true);
            const x = (box.left+box.right)/2;
            const tone = !enabled ? 0x777983 : hot ? accent : light;
            line(x-5,87.5f,x+5,87.5f,tone,1.8f);
            if (action == Action.addStop) line(x,82.5f,x,92.5f,tone,1.8f);
        }
    }

    private void strokeTools(ref const Workspace ui, Action hover)
    {
        rect(Box(0,62,cast(float)ui.windowWidth,header),0x2b2c33);
        rect(Box(0,header-1,cast(float)ui.windowWidth,header),border);
        if (ui.mirroring)
        {
            const w = cast(float)ui.windowWidth;
            const tone = ui.fitsMirror ? 0x83dfcf : 0xff807b;
            const x = ui.compact() ? 10.0f : 20.0f;
            // Keep the tool area devoted to the active gesture at every width.
            panel(Box(x,71,x+165,104),6,ui.fitsMirror ? 0x254942 : 0x503035);
            const cx = x+20;
            line(cx,78,cx,97,tone);
            foreach (side; [-1,1])
            {
                line(cx+side*4,81,cx+side*10,93,tone);
                line(cx+side*4,81,cx+side*4,93,tone);
                line(cx+side*4,93,cx+side*10,93,tone);
            }
            if (ui.placingRadial())
            {
                label(ui.kaleidoscope ? "Kaleidoscope"w : "Radial"w,buttonFont,Box(x+36,71,x+160,104),tone);
                const less = ui.button(Action.fewerSectors), more = ui.button(Action.moreSectors);
                Label sectors;
                sectors.number(ui.sectors);
                foreach (c; " sectors"w) sectors.data[sectors.count++] = c;
                label(sectors.text(),buttonFont,Box(less.right,71,more.left,104),light);
                foreach (action; [Action.fewerSectors,Action.moreSectors])
                {
                    const b = ui.button(action);
                    const enabled = ui.enabled(action);
                    panel(b,6,enabled && hover == action ? 0x484953 : 0x363741);
                    label(action == Action.fewerSectors ? "−"w : "+"w,buttonFont,b,enabled ? light : muted);
                }
                label(ui.narrow() ? "Drag center   /   Enter to apply"w :
                      ui.kaleidoscope ? "Drag center   /   [ ] for pairs   /   Enter to apply"w :
                      "Drag the center   /   [ ] for sectors   /   Enter to apply"w,
                      caption,Box(x+375,70,w-10,105),muted);
                return;
            }
            label(ui.placingAxis ? "Pencil axis"w : "Mirror preview"w,buttonFont,Box(x+36,71,x+160,104),tone);
            if (ui.placingAxis)
            {
                label(ui.guide.horizontal ? "Top and bottom"w : "Left and right"w,
                      buttonFont,Box(x+177,70,x+315,105),light);
                label("Drag to place   /   Enter to use   /   Esc to cancel"w,
                      caption,Box(x+334,70,w-10,105),muted);
                return;
            }
            Label count;
            count.number(ui.editor.selectionCount());
            foreach (c; ui.editor.multiple() ? " copies"w : " copy"w) count.data[count.count++] = c;
            label(count.text(),buttonFont,Box(x+172,70,x+279,105),light);
            rect(Box(x+284,77,x+285,98),border);
            label(ui.guide.horizontal ? "Top and bottom"w : "Left and right"w,
                  buttonFont,Box(x+295,70,x+439,105),muted);
            if (w >= 920)
                label(ui.fitsMirror ? "Each copy will be independently editable"w : "Move the guide toward the page center"w,
                      caption,Box(x+455,70,w-162,105),ui.fitsMirror ? muted : tone);
            Label total;
            total.number(ui.editor.count+(ui.fitsMirror ? ui.editor.selectionCount() : 0));
            foreach (c; " / 2048 objects"w) total.data[total.count++] = c;
            const counter = Box(w-x-148,73,w-x,102);
            panel(counter,5,0x1e1f25);
            label(total.text(),buttonFont,counter,light);
            return;
        }
        const shapes = ui.editor.shapeStyle();
        const profile = ui.button(shapes ? Action.outlineOnly : Action.even);
        const last = ui.button(shapes ? Action.painted : Action.both);
        const tools = ui.button(Action.curve);
        const pan = ui.button(Action.path);
        panel(Box(tools.left-2,68,pan.right+2,107),8,0x1e1f25);
        if (ui.editor.multiple())
        {
            const start = pan.right+(ui.narrow() ? 12 : 20);
            const b = ui.editor.previewingGeometry() ? ui.editor.selectedMask().bounds(ui.editor.scene()) : ui.editor.selectionBounds();
            Label count;
            count.number(ui.editor.selectionCount());
            foreach (c; " objects"w) count.data[count.count++] = c;
            label(ui.windowWidth >= 980 ? "Selection"w : count.text(),buttonFont,Box(start,70,start+97,105),accent);
            Label size;
            size.number(cast(uint)(b.width()+0.5));
            foreach (c; " × "w) size.data[size.count++] = c;
            size.number(cast(uint)(b.height()+0.5));
            foreach (c; " px"w) size.data[size.count++] = c;
            panel(Box(start+107,73,start+263,102),5,0x1e1f25);
            label(size.text(),buttonFont,Box(start+107,73,start+263,102),light);
            if (!ui.compact()) label("T to transform   /   Ctrl + T for exact size"w,caption,Box(start+278,70,start+555,105),muted);
        }
        else if (ui.editor.editingGradient())
        {
            gradientBar(ui,hover);
            const kind = ui.editor.strokes[ui.editor.selected].gradient.kind;
            foreach (i; cast(int)Action.linear .. cast(int)Action.solid+1)
            {
                const action = cast(Action)i;
                const b = ui.button(action);
                const active = action == Action.linear && kind == FillKind.linear ||
                               action == Action.radial && kind == FillKind.radial;
                const text = action == Action.linear ? "Linear"w : action == Action.radial ? "Radial"w :
                             action == Action.swapColors ? "Swap"w : action == Action.resetAxis ? "Reset"w : "Solid"w;
                panel(b,6,active ? 0x503630 : (hover == action ? 0x484952 : 0x383942));
                if (ui.focus == action) panel(b,6,accent,true);
                label(text,buttonFont,b,active ? accent : light);
            }
        }
        else if (ui.editor.tool == Tool.eraser)
        {
            const x = ui.narrow() ? 447.0f : (ui.compact() ? 550 : 793);
            const w = ui.narrow() ? 166.0f : (ui.compact() ? 216 : 286);
            label(ui.compact() ? "Open strokes only"w : "Eraser   /   Open strokes only"w,
                  buttonFont,Box(x,70,x+w,105),muted);
        }
        else if (ui.editor.canPressure())
        {
            const b = ui.button(Action.pressure);
            const active = ui.pressureMode();
            const p = ui.editor.profilePoints();
            const left = active ? ui.button(Action.graph).left : profile.left;
            panel(Box(left-2,68,b.right+2,107),8,0x1e1f25);
            const marked = active || !p.flat() || ui.editor.profileInk().active();
            panel(b,6,marked ? 0x503630 : hover == Action.pressure ? 0x484953 : 0x383942);
            if (ui.focus == Action.pressure) panel(b,6,accent,true);
            if (ui.editor.part == Part.pressure)
            {
                Label value;
                value.number(ui.inkPage ? ui.inkValue() : p.levels[ui.pressureIndex(ui.pointer.x)]);
                value.data[value.count++] = '%';
                label(value.text(),keyFont,b,accent);
            }
            else label(active ? (ui.narrow() ? "OK"w : "Done"w) :
                       ui.narrow() ? "W"w : ui.compact() ? "Press."w : "Pressure"w,
                       ui.compact() ? keyFont : buttonFont,b,marked ? accent : light);
            if (active)
            {
                const reset = ui.button(Action.resetPressure);
                panel(reset,6,hover == Action.resetPressure ? 0x484953 : 0x383942);
                if (ui.focus == Action.resetPressure) panel(reset,6,accent,true);
                label(ui.narrow() ? (ui.inkPage ? "All"w : "100"w) : "Reset"w,keyFont,reset,light);
                const graph = ui.button(Action.graph);
                if (ui.inkPage)
                {
                    const d = ui.editor.profileInk();
                    const x0 = graph.left+7, dx = (graph.right-graph.left-14)/100;
                    float priorY = 0;
                    foreach (i; 0 .. 101)
                    {
                        const y = cast(float)(100-25*d.factor(i/100.0,p.at(i/100.0)/100));
                        if (i) line(x0+(i-1)*dx,priorY,x0+i*dx,y,0x68bfa9);
                        priorY = y;
                    }
                    if (ui.inkPage == 1)
                    {
                        foreach (i; 0 .. 5)
                        {
                            const x = cast(float)(x0+dx*d.stop(i));
                            const y = 100.0f-(d.levels[i]-1)*25.0f/99;
                            if (i) line(cast(float)(x0+dx*d.stop(i-1)),priorY,x,y,accent);
                            priorY = y;
                            auto dot = Oval(XY(x,y),3.1f,3.1f);
                            target.fillEllipse(&dot,ink(ui.knot==i ? 0xffffff : accent));
                        }
                    }
                    else
                    {
                        const x = x0+dx*ui.inkValue();
                        line(x,72,x,103,accent);
                        Label number;
                        number.number(ui.inkValue());
                        label(number.text(),keyFont,Box(graph.left+1,70,graph.right-1,105),light);
                    }
                }
                else
                {
                    const step = (graph.right-graph.left-14)/(Pressure.size-1);
                    float lastY = 0;
                    foreach (i; 0 .. Pressure.size)
                    {
                        const x = graph.left+7+i*step;
                        const y = 100.0f-(p.levels[i]-1)*25.0f/99;
                        line(x,75,x,100,0x45464f);
                        if (i) line(x-step,lastY,x,y,accent);
                        lastY = y;
                        auto dot = Oval(XY(x,y),3.1f,3.1f);
                        const hot = (hover == Action.graph || ui.editor.part == Part.pressure) &&
                                        ui.pressureIndex(ui.pointer.x) == i;
                        target.fillEllipse(&dot,ink(hot ? 0xffffff : accent));
                    }
                }
            }
        }
        else panel(Box(profile.left-2,68,last.right+2,107),8,0x1e1f25);
        const style = ui.editor.style();
        foreach (i; cast(int)Action.curve .. cast(int)Action.painted+1)
        {
            const action = cast(Action)i;
            if (ui.editor.editingGradient() || (ui.editor.multiple() && action >= Action.width)) break;
            if ((ui.editor.tool == Tool.eraser || ui.pressureMode()) && action >= Action.even) break;
            if (action >= Action.even && (action >= Action.outlineOnly) != shapes) continue;
            const b = ui.button(action);
            const hot = hover == action && ui.enabled(action);
            if (action == Action.width)
            {
                if (!ui.compact()) label(ui.editor.tool == Tool.eraser ? "Size"w : "Width"w,caption,Box(b.left-49,70,b.left,105),muted);
                const low = ui.editor.tool == Tool.eraser ? 1f : minWidth;
                const x = b.left+7 + (ui.editor.shownWidth()-low)*(b.right-b.left-14)/(maxWidth-low);
                panel(Box(b.left+6,86,b.right-6,89),1.5f,0x51525d);
                rect(Box(b.left+6,86,x,89),accent);
                auto dial = Oval(XY(x,87.5f),6,6);
                target.fillEllipse(&dial,ink(hot ? 0xffbd9c : accent));
                panel(Box(b.right+6,74,b.right+62,101),5,0x1e1f25);
                Label num;
                num.lineWidth(ui.editor.shownWidth());
                num.data[num.count++] = ' ';
                num.data[num.count++] = 'p';
                num.data[num.count++] = 'x';
                label(num.text(),buttonFont,Box(b.right+6,74,b.right+62,101),light);
            }
            else
            {
                const tool = action < Action.width;
                const appearance = !style.paint.outline ? Action.fillOnly :
                                   (!style.paint.solid ? Action.outlineOnly : Action.painted);
                const on = tool ? i-Action.curve == cast(int)(ui.space ? Tool.pan : ui.editor.tool)
                                : (shapes ? action == appearance : i-Action.even == cast(int)style.profile);
                const tone = on ? accent : (hot ? light : muted);
                if (on || hot)
                    panel(b,6,on ? 0x503630 : 0x383942);
                const icon = !ui.compact() && (tool || (!shapes && !ui.editor.canPressure()));
                const x = b.left + (tool ? 12 : 17);
                if (icon)
                {
                    if (action == Action.curve)
                    {
                        line(x-7,94,x-1,81,tone);
                        line(x-1,81,x+7,89,tone);
                        rect(Box(x-9,92,x-5,96),tone);
                        rect(Box(x-3,79,x+1,83),tone);
                        rect(Box(x+5,87,x+9,91),tone);
                    }
                    else if (action == Action.pencil)
                    {
                        line(x-8,95,x-7,90,tone);
                        line(x-7,90,x+2,81,tone);
                        line(x+2,81,x+6,85,tone);
                        line(x+6,85,x-3,94,tone);
                        line(x-3,94,x-8,95,tone);
                        line(x-7,90,x-3,94,tone);
                        line(x,83,x+4,87,tone);
                    }
                    else if (action == Action.eraser)
                    {
                        line(x-8,90,x+2,80,tone);
                        line(x+2,80,x+8,86,tone);
                        line(x+8,86,x-1,95,tone);
                        line(x-8,90,x-3,95,tone);
                        line(x-3,95,x+8,95,tone);
                        line(x-4,86,x+2,92,tone);
                    }
                    else if (action == Action.edit)
                    {
                        line(x-5,80,x-3,94,tone);
                        line(x-5,80,x+6,88,tone);
                        line(x-3,94,x+1,90,tone);
                        line(x+1,90,x+6,88,tone);
                        line(x+1,90,x+5,96,tone);
                    }
                    else if (action == Action.pan)
                    {
                        line(x-8,87.5f,x+8,87.5f,tone);
                        line(x,79.5f,x,95.5f,tone);
                        foreach (a; [-1,1]) foreach (c; [-1,1])
                        {
                            line(x+8*a,87.5f,x+5*a,87.5f+3*c,tone);
                            line(x,87.5f+8*a,x+3*c,87.5f+5*a,tone);
                        }
                    }
                    else if (action == Action.box)
                    {
                        auto shape = Box(x-7,81,x+7,94);
                        target.rectangle(&shape,ink(tone),1.5f,null);
                    }
                    else if (action == Action.ellipse)
                    {
                        auto oval = Oval(XY(x,87.5f),8,6.5f);
                        target.ellipse(&oval,ink(tone),1.5f,null);
                    }
                    else if (action == Action.path)
                    {
                        line(x-7,93,x,80,tone);
                        line(x,80,x+7,93,tone);
                        line(x-7,93,x+7,93,tone);
                        rect(Box(x-9,91,x-5,95),tone);
                        rect(Box(x-2,78,x+2,82),tone);
                        rect(Box(x+5,91,x+9,95),tone);
                    }
                    else
                    {
                        const example = Style(7,cast(Profile)(i-Action.even));
                        foreach (column; 0 .. 17)
                        {
                            const thickness = cast(float)example.radius((column+0.5)/17);
                            rect(Box(x-11+column,87.5f-thickness,x-10+column,87.5f+thickness),tone);
                        }
                    }
                }
                const text = action == Action.curve ? "Curve"w : action == Action.pencil ? "Pencil"w :
                             action == Action.eraser ? "Erase"w : action == Action.edit ? "Edit"w :
                             action == Action.pan ? "Pan"w : action == Action.box ? "Box"w :
                             action == Action.ellipse ? "Oval"w : action == Action.path ? "Path"w :
                             action == Action.outlineOnly ? (ui.narrow() ? "Line"w : "Outline"w) :
                             action == Action.fillOnly ? "Fill"w : action == Action.even ? "Even"w :
                             action == Action.start ? "Start"w : action == Action.end ? "End"w : "Both"w;
                label(text,ui.narrow() || tool || (ui.compact() && ui.editor.canPressure()) ? keyFont : buttonFont,
                      Box(b.left+(icon ? (tool ? 21 : 26) : 0),70,b.right,105),tone);
            }
            if (ui.focus == action) panel(b,6,accent,true);
        }
        if (!ui.compact()) rect(Box(495,75,496,100),0x474852);
        if (!ui.editor.canPressure() && ui.editor.tool != Tool.eraser && !ui.compact() && !ui.editor.multiple() && !ui.editor.editingGradient()) label(shapes ? "Paint"w : "Taper"w,caption,Box(745,70,793,105),muted);
        if (ui.enabled(Action.objects))
        {
            const b = ui.button(Action.objects);
            const hot = hover == Action.objects;
            const on = ui.list.opened;
            panel(b,7,on ? 0x503630 : (hot ? 0x484953 : 0x393a43));
            if (ui.focus == Action.objects) panel(b,7,accent,true);
            label("Objects"w,buttonFont,Box(b.left,b.top,b.right-40,b.bottom),on ? accent : light);
            Label n;
            n.number(ui.editor.count);
            const counter = Box(b.right-43,76,b.right-7,99);
            panel(counter,5,0x1e1f25);
            label(n.text(),keyFont,counter,on ? accent : muted);
        }
    }

    private void status(ref const Workspace ui)
    {
        const w = cast(float)ui.windowWidth;
        const t = ui.paintTop()+paletteHeight;
        enum strip = footer-paletteHeight;
        const cy = t + strip / 2;
        rect(Box(0,t,w,t+strip), chrome);
        rect(Box(0,t,w,t+1), border);
        panel(Box(22,cy-8,33,cy+8),5,accent,true);
        line(27.5f,cy-5,27.5f,cy-1,accent);
        const hit = ui.inside ? ui.hit(ui.pointer) : Action.none;
        const coat = ui.editor.selectedCoat();
        Label shape;
        if (ui.editor.part == Part.draw && ui.editor.tool == Tool.box)
        {
            if (ui.editor.cornerPercent)
            {
                shape.add("Corner "w);
                shape.number(ui.editor.cornerPercent);
                shape.add("%   /   Up or Down to change"w);
            }
            else if (ui.editor.starDepth)
            {
                shape.number(ui.editor.polygonSides/2);
                shape.add(" tips  ↑ ↓     Depth "w);
                shape.number(ui.editor.starDepth);
                shape.add("%  ← →"w);
            }
            else if (ui.editor.polygonSides)
            {
                shape.number(ui.editor.polygonSides);
                shape.add(" sides   /   Up or Down to change"w);
            }
        }
        const hint =
            ui.backupFailed ? "Recovery failed. Save or use File to retry."w :
            shape.count ? shape.text() :
            ui.layerDrag.moving ? ui.layerDrag.hint() :
            ui.movingLandmark >= 0 ? "Adjusting landmark   /   Esc to restore"w :
            ui.inside && ui.landmarkAt(ui.pointer) >= 0 ? "Drag to change height   /   Shift + F8 for percentages"w :
            ui.navigating || (ui.inside && ui.navigator().contains(ui.pointer)) ?
                "Navigator   /   Drag to move   /   Scroll to zoom   /   F6 to hide"w :
            ui.placingRadial() ? "Arrows move center   /   C recenter   /   Esc cancel"w :
            ui.placingAxis ? "M vertical  /  Shift + M horizontal  /  R radial  /  K kaleidoscope"w :
            ui.mirroring && !ui.fitsMirror ? "Outside the page. Move the guide or choose Center."w :
            ui.mirroring ? "Drag the guide   /   Enter to copy   /   Esc to cancel"w :
            hit == Action.mirror || hit == Action.setMirror ? "Mirror copy   /   M vertical, Shift + M horizontal"w :
            ui.picking() && ui.report.length ? ui.report :
            ui.picking() ? (ui.dropper.paper() ? "Pick on white   /   I for artwork   /   Esc to cancel"w :
                "Pick artwork   /   Shift + I for white   /   Esc to cancel"w) :
            hit == Action.eyedropper ? (ui.enabled(hit) ? "Eyedropper   /   I for artwork, Shift + I on white"w :
                "Choose one editable target and finish any path"w) :
            hit == Action.library || hit == Action.dismissLibrary ? "Brushes, palettes and gradients   /   L"w :
            hit == Action.brushesTab ? "Pencil brushes   /   Shift + B"w :
            hit >= Action.brush0 && hit <= Action.brush5 ?
                (ui.editor.selected >= 0 ? "Ctrl-click to apply   /   Shift-click to save"w :
                 "Click to draw   /   Ctrl + Shift-click to restore"w) :
            hit >= Action.studioTab && hit <= Action.personalTab ? "Switch palettes without changing the drawing"w :
            hit >= Action.ramp0 && hit <= Action.ramp5 ?
                (!ui.editor.canGradient() ? "Select one unlocked shape with a fill"w :
                ui.pageIndex == personalIndex ? "Click to apply. Shift-click to store this gradient."w :
                "Apply this gradient   /   Ctrl + Z to undo"w) :
            hit == Action.applyExpression && ui.correctionId ? "Save the proposed edit   /   Ctrl + Z to undo"w :
            hit == Action.reference && ui.correctionId ? "Discard the proposal without saving"w :
            hit == Action.applyExpression ? "Apply the compared layer choices   /   Ctrl + Z to undo"w :
            hit == Action.reference ? (ui.savedReference ? "Close comparison   /   Ctrl + Shift + F11"w :
                ui.compareValues ? "Swap color and grayscale   /   Shift + F5"w :
                "Choose reference column   /   Shift + F11"w) :
            hit == Action.preview ? "F4 for Clean view   /   F5 for transparency grid"w :
            hit == Action.recover ? "Recover a draft   /   Ctrl + Shift + R"w :
            ui.hasDraft && !ui.named && !ui.editor.dirty() && !ui.editor.count && hit == Action.none ?
                "Drafts available   /   File → Recover draft"w :
            hit == Action.objects || hit == Action.closeObjects ? "Toggle the object list   /   F3"w :
            hit == Action.folders ? (ui.enabled(hit) ? "Organize, duplicate, move or hide a folder"w :
                                     "Unlock the artwork and finish any open path"w) :
            hit == Action.layerTab ? "Layers   /   Shift + F3"w :
            hit == Action.layerMask ?
                (ui.editor.onMask() ? "Return to the artwork below this mask"w :
                 ui.editor.layers.hasMask(ui.editor.layers.find(ui.editor.activeLayer)) ? "Edit the attached mask"w :
                 !ui.enabled(Action.layerMask) ? "Use an unlocked layer and leave one layer slot free"w :
                 "Add a mask   /   Draw on it to hide part of this layer"w) :
            hit == Action.maskHide ? "Hide where the mask is painted   /   Any color works"w :
            hit == Action.maskReveal ? "Reveal only where the mask is painted"w :
            hit == Action.maskBypass ? "Toggle the mask without changing its strokes"w :
            hit == Action.cycleMask ? "Click to switch Hide and Reveal"w :
            hit == Action.releaseMask ? "Detach mask   /   Keep its paths in a hidden top layer"w :
            hit == Action.layerClip ?
                (ui.editor.layers.find(ui.editor.activeLayer) == 0 ? "Choose a layer above the bottom layer"w :
                 ui.editor.plotting() ? "Finish the open path before changing the mask"w :
                 !ui.enabled(Action.layerClip) ? "Unlock the affected layer to change clipping"w :
                 ui.editor.clipAction() == LayerOp.unclip ? "Unclip   /   Reveal the full artwork on this layer"w :
                 "Clip below   /   Paint inside the first unclipped layer below"w) :
            hit >= Action.blendNormal && hit <= Action.cycleBlend ?
                (!ui.enabled(hit) ? "Unlock the layer and finish any open path"w :
                 hit == Action.blendNormal ? "Normal   /   Paint over the layers below"w :
                 hit == Action.blendMultiply ? "Multiply   /   Darken the artwork underneath"w :
                 hit == Action.blendScreen ? "Screen   /   Lighten the artwork underneath"w :
                 "Click to cycle Normal, Multiply and Screen"w) :
            ui.editor.part == Part.layerOpacity || hit == Action.layerOpacity ?
                (ui.enabled(Action.layerOpacity) ? "Layer opacity   /   Drag, scroll or use arrow keys"w :
                 ui.editor.plotting() ? "Finish the path to adjust this layer"w : "Unlock this layer to adjust opacity"w) :
            hit == Action.layerAdd ? "Add an empty layer on top   /   Up to 128 layers"w :
            hit == Action.layerDuplicate ? ui.duplicateHint() :
            hit == Action.layerRename ? "Rename the active layer   /   F2"w :
            hit == Action.layerRemove ? "Delete an empty, unlocked layer"w :
            hit == Action.layerMove ? "Select objects, then choose a destination layer"w :
            hit == Action.layerRaise || hit == Action.layerLower ?
                (ui.list.foldedActive(ui.editor) ? (ui.enabled(hit) ? "Move the entire folder one step"w :
                  "At the edge or blocked by a lock or clipping"w) : "Move the active layer in the stack"w) :
            ui.inside && ui.list.isFolder(ui.rowAt(ui.pointer)) ?
                (ui.stateColumn(ui.pointer) == Column.visibility ? "Show or hide folder   /   Keep each layer's eye setting"w :
                 "Click to fold or expand   /   Drag to move folder"w) :
            ui.list.layers && ui.inside && ui.rowAt(ui.pointer) >= 0 ? (ui.stateColumn(ui.pointer) == Column.visibility ?
                "Show or hide the entire layer"w : ui.stateColumn(ui.pointer) == Column.lock ?
                "Lock or unlock the entire layer"w : ui.list.size ? "Clear search to drag layers"w :
                "Click to choose   /   Drag to reorder"w) :
            hit == Action.objectTab ? "List individual drawing objects"w :
            hit == Action.groupTab ? "Select, hide or lock named groups"w :
            hit == Action.groupName ? "Assign a group name   /   Ctrl + G"w :
            hit == Action.ungroup ? "Remove group membership   /   Ctrl + Shift + G"w :
            hit == Action.byPrefix ? (ui.list.size ? "Clear the group search first"w :
                "Group unassigned parts by name before /"w) :
            hit == Action.search ? "Find a name, group or #ID   /   Ctrl + F"w :
            hit == Action.clearQuery ? "Show all objects"w :
            hit == Action.setTransform ? "Transform selected objects together   /   T"w :
            hit == Action.setFrame ? "Frame all selected parts   /   Shift + F"w :
            hit == Action.setDuplicate ? "Duplicate the whole selection   /   Ctrl + D"w :
            hit == Action.setCoat ? (coat == CoatState.combined ? "Separate the ink   /   Ctrl + Shift + J"w :
                coat == CoatState.separate ? "Apply opacity once   /   Ctrl + J"w :
                "Choose adjacent curves of matching color and opacity"w) :
            hit == Action.setHide ? "Hide the selection   /   Ctrl + H"w :
            hit == Action.setLock ? "Lock the selection   /   Ctrl + Shift + L"w :
            hit == Action.setClear ? "Clear the selection   /   Esc in Edit"w :
            hit == Action.transformBox ? "Transform   /   T     Drag a square or rotate with the circle"w :
            hit == Action.flipX ? "Flip horizontally   /   Shift + H"w :
            hit == Action.flipY ? "Flip vertically   /   Shift + V"w :
            hit == Action.turn ? "Rotate 90° clockwise   /   Shift + R"w :
            hit == Action.frame ? "Zoom to the selection   /   Shift + F"w :
            hit == Action.duplicate ? "Duplicate the selection   /   Ctrl + D"w :
            hit == Action.raise ? "Move forward   /   Ctrl + ]"w :
            hit == Action.lower ? "Move backward   /   Ctrl + ["w :
            ui.list.typing ? "Enter selects first. Ctrl + Enter selects matches."w :
            ui.inside && ui.list.groups && ui.stateColumn(ui.pointer) == Column.visibility ?
                "Show or hide every member of this group"w :
            ui.inside && ui.list.groups && ui.stateColumn(ui.pointer) == Column.lock ?
                "Lock or unlock every member of this group"w :
            ui.inside && ui.stateColumn(ui.pointer) == Column.visibility ?
                "Show or hide in the canvas and exports   /   Ctrl + H"w :
            ui.inside && ui.stateColumn(ui.pointer) == Column.lock ?
                "Lock or unlock editing   /   Ctrl + Shift + L"w :
            ui.inside && ui.rowAt(ui.pointer) >= 0 ? "Ctrl toggles a row. Shift selects a range."w :
            hit == Action.live ? (ui.linked ? "Stop live edits   /   Ctrl + L"w :
                "Connect local assistants. Live edits save instantly."w) :
            hit == Action.file ? "New, open, save or export a drawing"w :
            hit == Action.rename && ui.editor.multiple() ? "Select one object to rename it"w :
            hit == Action.pressure ? "W pressure   /   Shift + W width, response and taper"w :
            hit == Action.resetPressure ? (ui.inkPage ? "Reset all width controls. Keep the pressure samples."w : "Restore full pressure at every point"w) :
            hit == Action.graph || ui.editor.part == Part.pressure ?
                Workspace.inkHelp[ui.inkPage] :
            ui.editor.eraseFailure().length ? ui.editor.eraseFailure() :
            ui.editor.part == Part.eraser ? "Release to erase   /   Esc to cancel"w :
            ui.editor.pencilRejected() ? ui.editor.pencilFailure() :
            ui.editor.part == Part.pencil ? "Release to finish the stroke   /   Esc to cancel"w :
            hit == Action.symmetry ? "Y   /   Toggle Pencil symmetry"w :
            hit == Action.symmetryGuide ? "Shift + Y   /   Mirror, radial or kaleidoscope"w :
            ui.editor.part == Part.fillAxis && ui.editor.multiple() ? "Shared gradient axis   /   Esc cancels"w :
            ui.editor.part == Part.marquee ? "Drag around the parts to select. Esc cancels."w :
            hit == Action.rename && ui.editor.protectedSelection() ? "Show and unlock this object to rename it"w :
            hit == Action.rename ? "Rename the selected object   /   F2"w :
            ui.report.length && hit == Action.none ? ui.report :
            ui.editor.protectedSelection() && (hit == Action.none || !ui.enabled(hit)) ?
                (ui.editor.strokes[ui.editor.selected].layerHidden ? "Hidden layer   /   Shift + F3 to show it"w :
                 ui.editor.strokes[ui.editor.selected].layerLocked ? "Layer locked   /   Shift + F3 to unlock"w :
                 ui.editor.strokes[ui.editor.selected].hidden ? "Hidden   /   Ctrl + H to show this object"w :
                "Locked   /   Ctrl + Shift + L to unlock"w) :
            ui.editor.bendRejected() ? "Handle limit reached. Keeping the last valid bend."w :
            ui.editor.part == Part.bend ? "Bending one edge   /   Esc to cancel"w :
            ui.editor.movingOnAxis() ? "Hold Shift to move horizontally or vertically"w :
            ui.editor.transformRejected() ? "Limit reached. Keeping the last valid position."w :
            ui.editor.transforming() && hit == Action.none ?
                "Shift locks proportions or snaps rotation. Esc exits."w :
            ui.editor.full ? "Not enough space. Maximum 2048 objects."w :
            ui.editor.multiple() && hit == Action.none && !ui.isPan() ?
                (ui.editor.canReverseSelection() ? "Ctrl + Shift + drag for a shared gradient axis"w :
                 coat == CoatState.combined ? "One coat   /   Ctrl + Shift + J to separate"w :
                 coat == CoatState.separate ? "Ctrl + J for one coat   /   T to transform"w :
                 "Drag a selected part to move all. T transforms."w) :
            ui.editor.plotting() ? (ui.editor.draft.count == maxNodes ? "16 anchors reached. Enter closes the path."w :
                "Shift snaps to 15°   /   Enter closes   /   Esc cancels"w) :
            ui.editor.editingGradient() && (hit == Action.opacity || ui.editor.part == Part.opacity) ?
                "Selected stop opacity   /   Done for overall fill"w :
            ui.editor.editingGradient() && (hit == Action.dropStop || hit == Action.remove) ?
                (ui.editor.innerStop() ? "Delete the selected stop"w : "The first and last stops stay in place"w) :
            hit == Action.addStop ? (ui.enabled(hit) ? "Add a stop in the widest gap   /   Insert"w : "Maximum 8 stops"w) :
            hit == Action.stopStrip ? "Click to add a stop. Drag a dot to reposition it."w :
            ui.editor.part == Part.opacity || hit == Action.opacity ?
                (!ui.enabled(Action.opacity) ? "Select an active paint to change opacity"w :
                ui.channel == Channel.stroke ? "Stroke opacity   /   Drag or scroll to adjust"w :
                "Fill opacity   /   Drag or scroll to adjust"w) :
            ui.editor.editingGradient() && hit == Action.solid ? "Keep the start color as a solid fill"w :
            ui.editor.editingGradient() && hit == Action.resetAxis ? "Fit the gradient to the shape"w :
            ui.editor.editingGradient() && hit == Action.swapColors ? "Reverse colors, positions and opacities   /   Shift + X"w :
            ui.editor.editingGradient() ? "Click the color bar to add a stop. X selects next."w :
            hit == Action.steady ? "S cycles Off, Low and High   /   Shift + S adaptive"w :
            hit == Action.closePath && ui.editor.closedSelection() ?
                (ui.editor.canGradient() ? "Edit the fill gradient   /   J"w : "Enable Fill or Both for a gradient"w) :
            hit == Action.closePath ? "Join the selected curve ends with an editable edge"w :
            hit == Action.clearPaint ? "Remove the active paint. Keep one visible color."w :
            hit == Action.custom ? "Choose a custom RGB color"w :
            hit == Action.fill && ui.editor.closedSelection() && ui.editor.strokes[ui.editor.selected].gradient.active() ?
                "Start color   /   J to edit the gradient"w :
            hit == Action.fill ? "Fill color for closed shapes"w :
            ui.channel == Channel.fill && ui.editor.selected >= 0 && !ui.editor.closedSelection() &&
                (hit == Action.none || hit >= Action.color0) ?
                "Fill appears when you close the curve   /   C"w :
            hit == Action.stroke ? "Stroke color for lines and outlines"w :
            hit >= Action.color0 ? "Apply the swatch to the active color"w :
            ui.dragging || ui.isPan() ? "Drag to pan   /   Scroll to zoom   /   0 to fit"w :
            hit == Action.eraser ? "Eraser   /   E     Cut through open strokes"w :
            hit == Action.pencil ? "Pencil   /   N     Draw a freehand line"w :
            hit == Action.curve ? "Curve   /   B     Shift snaps to 15° steps"w :
            hit == Action.edit ? "Edit   /   V     Select an object or drag to move it"w :
            ui.editor.tool == Tool.eraser && (hit == Action.width || ui.focus == Action.width) ?
                "Drag or scroll to adjust eraser size"w :
            hit == Action.width || ui.focus == Action.width ? "Drag or scroll for width. Shift+scroll adjusts by 0.5 px."w :
            hit == Action.remove ? "Delete the selection   /   Delete"w :
            hit == Action.undo ? "Undo the last change   /   Ctrl + Z"w :
            hit == Action.redo ? "Redo the last change   /   Ctrl + Y"w :
            hit == Action.path || ui.editor.tool == Tool.path ? "Path   /   P     Place points, then click the first to close"w :
            hit == Action.box ? "Box   /   R     Shift square   /   D center"w :
            hit == Action.ellipse ? "Oval   /   O     Shift circle   /   D center"w :
            hit >= Action.outlineOnly ? "Choose an outline, a solid fill or both"w :
            hit >= Action.even ? "Choose which ends taper to a point"w :
            ui.editor.tool == Tool.box && ui.editor.starDepth && (ui.editor.selected < 0 || ui.editor.part == Part.draw) ?
                (ui.editor.fromCenter ? "Star from center   /   Shift regular   /   R plain box"w :
                 "Star from corner   /   Shift regular   /   R plain box"w) :
            ui.editor.tool == Tool.box && ui.editor.polygonSides && (ui.editor.selected < 0 || ui.editor.part == Part.draw) ?
                (ui.editor.fromCenter ? "Polygon from center   /   Shift regular   /   R plain box"w :
                 "Polygon from corner   /   Shift regular   /   R plain box"w) :
            ui.editor.tool == Tool.box && ui.editor.cornerPercent && (ui.editor.selected < 0 || ui.editor.part == Part.draw) ?
                (ui.editor.fromCenter ? "Rounded box from center   /   D corner   /   R plain"w :
                 "Rounded box from corner   /   D center   /   R plain"w) :
            ui.editor.regularShape() && (ui.editor.selected < 0 || ui.editor.part == Part.draw) ?
                (ui.editor.fromCenter ? "Center   /   D corner   /   Ctrl draws on top"w :
                 "Corner   /   D center   /   Ctrl draws on top"w) :
            ui.editor.part == Part.incoming || ui.editor.part == Part.outgoing ?
                "Ctrl links handles. Ctrl + Shift mirrors them."w :
            ui.editor.tool == Tool.eraser ? "Drag to erase   /   [ ] for size   /   Ctrl + Z to undo"w :
            ui.pressureMode() ? Workspace.inkHelp[ui.inkPage] :
            ui.editor.layers.rows[ui.editor.folderOwner()].folderHidden && ui.editor.tool != Tool.pan ?
                "Folder hidden   /   Shift + F3 to show its eye"w :
            ui.editor.layers.writable(ui.editor.activeLayer) && !ui.editor.shownLayerOpacity() &&
                ui.editor.tool != Tool.edit && ui.editor.tool != Tool.pan ?
                "Layer at 0%   /   Shift + F3 to adjust opacity"w :
            !ui.editor.layers.writable(ui.editor.activeLayer) && ui.editor.tool != Tool.edit &&
                ui.editor.tool != Tool.eraser && ui.editor.tool != Tool.pan ?
                "Choose a visible, unlocked layer   /   Shift + F3"w :
            ui.showSymmetry() && ui.editor.symmetryOn() ?
                (ui.editor.symmetryGuide().kaleidoscope ? "Kaleidoscope   /   Shift + Y for settings"w :
                 ui.editor.symmetryGuide().sectors ? "Radial symmetry   /   Shift + Y for settings"w :
                 "Drawing both sides   /   Shift + Y to move the axis"w) :
            ui.editor.tool == Tool.pencil ? "Pencil   /   W pressure   /   S steady   /   Shift detail"w :
            ui.editor.canPositionPoint() ? "Ctrl + drag to bend   /   Right-click to refine"w :
            ui.editor.selected >= 0 ? "Drag squares to move anchors or circles to bend"w :
            ui.editor.tool == Tool.edit ? "Click or drag a box   /   Q cycles overlaps"w :
            "Drag a curve   /   Shift snaps to 15° steps"w;
        label(hint,caption,Box(43,t,416,t+strip),ui.editor.full || ui.backupFailed ? accent : muted);
        if (ui.showSymmetry())
        {
            const on = ui.editor.symmetryOn();
            const axis = ui.editor.symmetryAxis();
            const b = ui.button(Action.symmetry), guide = ui.button(Action.symmetryGuide);
            const tint = on ? 0x99f4e3 : light;
            panel(b,5,on ? 0x254942 : hit == Action.symmetry ? 0x484953 : 0x35363f);
            if (on || ui.focus == Action.symmetry) panel(b,5,ui.focus == Action.symmetry ? light : 0x55c6b4,true);
            label("Symmetry   Y"w,keyFont,b,tint);
            panel(guide,5,hit == Action.symmetryGuide ? 0x484953 : 0x35363f);
            if (ui.focus == Action.symmetryGuide) panel(guide,5,light,true);
            Label value;
            const sectors = ui.editor.symmetryGuide().sectors;
            if (sectors)
            {
                value.number(sectors);
                const suffix = ui.editor.symmetryGuide().kaleidoscope ? "× Mirror"w : "× Radial"w;
                foreach (c; suffix) value.data[value.count++] = c;
            }
            else
            {
                value.data[value.count++] = axis.horizontal ? 'Y' : 'X';
                value.data[value.count++] = ' ';
                value.guidePosition(axis.position);
            }
            label(on ? value.text() : "Setup..."w,keyFont,guide,tint);
            if (w >= 890) label("0  Fit"w,caption,Box(609,t,658,t+strip),muted);
        }
        else if (w >= 890)
        {
            panel(Box(416,cy-10,464,cy+10),4,0x53545c,true);
            label("Space"w,keyFont,Box(416,cy-10,464,cy+10),light);
            label("+ drag to pan"w,caption,Box(473,t,568,t+strip),muted);
            key("0"w,586,cy);
            label("Fit"w,caption,Box(615,t,658,t+strip),muted);
        }
        if (w > 1100)
        {
            key("G"w,669,cy);
            label("Grid"w,caption,Box(698,t,744,t+strip),muted);
            label(ui.backupFailed ? "No backup"w : ui.editor.dirty() ?
                  (ui.protectedDraft ? "Draft saved"w : "Unsaved"w) : (ui.named ? "Saved"w : "Untitled"w),
                  caption,Box(w-300,t,w-205,t+strip),ui.editor.dirty() ? accent : muted);
        }

        if (ui.enabled(Action.preview))
        {
            const b = ui.button(Action.preview);
            panel(b,5,hit == Action.preview ? 0x484953 : 0x35363f);
            if (ui.focus == Action.preview) panel(b,5,accent,true);
            label("Clean view    F4"w,keyFont,b,hit == Action.preview ? accent : light);
        }
        if (ui.showSymmetry() && w < 796) return;
        const map = ui.navigator();
        const p = map.surface(ui.pointer) ? map.position(ui.pointer) : ui.view.document(ui.pointer);
        const active = ui.inside && (!map.contains(ui.pointer) || map.surface(ui.pointer)) && ui.view.contains(ui.pointer) &&
            p.x >= 0 && p.x < ui.view.page.width && p.y >= 0 && p.y < ui.view.page.height;
        foreach (axis; 0 .. 2)
        {
            const x = w - 188 + axis*72;
            label(axis ? "Y"w : "X"w, keyFont, Box(x,t,x+14,t+strip), 0x969aa8);
            Label pos;
            if (active) pos.number(cast(uint)(axis ? p.y : p.x));
            label(active ? pos.text() : "—"w, caption, Box(x+21,t,x+70,t+strip), light);
        }
        label("px"w, caption, Box(w-37,t,w-12,t+strip), muted);
    }

    private void key(const(wchar)[] s, float x, float y)
    {
        const b = Box(x,y-10,x+20,y+10);
        panel(b,4,0x53545c,true);
        label(s,keyFont,b,light);
    }
}
