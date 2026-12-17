// SPDX-License-Identifier: 0BSD
module studio.platform.dialogs;

import core.sys.windows.windef;
import core.sys.windows.winuser;
import core.sys.windows.commdlg;
import core.sys.windows.winbase : GetEnvironmentVariableW, GetFileAttributesW, GetModuleHandleW, GetLocalTime, SYSTEMTIME, lstrcmpiW;
import core.sys.windows.winnt : FILE_ATTRIBUTE_DIRECTORY;
import studio.curves;
import studio.view : Point, FaceGuides, Landmarks, FigureGuides, Page, PageRegion, RegionScale, pagePresets, pageEdge, pageNumber, maxPageEdge, ResizeAnchor;
import studio.editor;
import studio.mirror : RepeatPlan;
import studio.layers : maxLayers, maxVariantFolders, Placement;
import studio.selection : LightChange, LightOp, Tone, HueShift, Saturation, ColorReplacement;
import studio.palette : Channel, colorCode, parseColorCode, swapRedBlue;
import studio.nodes;
import studio.transform : FigureTarget, ObjectAlignment, ObjectSpacing, SizeMatch, boundsOf, SelectionSize, Bounds, AlignResult, Mapping;
import studio.contour : maxNodes;
import studio.document;
import studio.svg;
import studio.platform.files;
import studio.platform.swatchfile : GuideLayout, loadLayout, saveLayout, VariantPreset;
import studio.platform.png;
import studio.platform.viewset : saveViewSet, PlaneScale;
import studio.preview : PngResult;
import studio.platform.recovery;

enum Command { none, blank, open, save, saveAs, svg, png, rename, live, objects, search, recover, retry, preview, transformBox, about,
               portrait, square, hd, large, largePortrait, custom, resize, pngSize, transparency, pngRegion, navigator, figures, proportions, landmarks, levels, loadGuides, saveGuides, nextView, previousView, matchPointers, alignGuide, copyView, reverseShading, matchShading, frameLive, followLive, compareViews, chooseReference, grayscale, compareValues, tone, sameColor, replaceColor, saveCopy, compareDrawing, nextChange, previousChange, selectReview, restorePaths, viewSet, planeSet, face, faceLevels, loadLook, saveLook, compareLook, useLook, saveComparedLook, pngComparison, hue, saturation, alignObjects, selectionSize, drawingActions, savePaths, insertPaths, pathsPng, pathsSvg, capacity, pose, lighting, parts, importStack, paintDesktop }

bool newCanvas(Command cmd)
{
    return cmd == Command.blank || (cmd >= Command.portrait && cmd <= Command.custom);
}
private enum title = "Genesis Art Studio"w;

Command fileMenu(HWND owner, int x, int y, bool selected, bool live, bool objects, bool failed, bool multi,
                 bool transparency, bool grayscale, bool navigator, bool figures, bool landmarks, bool face, bool matching, bool gradients, bool lastEdit, bool following, bool comparing, bool values, bool savedDrawing, bool expression)
{
    auto menu = CreatePopupMenu();
    if (!menu) return Command.none;
    scope(exit) DestroyMenu(menu);
    AppendMenuW(menu,0,Command.paintDesktop,"&Painting studio\tCtrl+Tab"w.ptr);
    AppendMenuW(menu,0,Command.blank,"&New  1600 × 1000\tCtrl+N"w.ptr);
    auto sizes = CreatePopupMenu();
    if (sizes)
    {
        static assert(Command.largePortrait-Command.portrait+2 == pagePresets.length);
        AppendMenuW(sizes,0,Command.portrait,"&Portrait  1000 × 1600"w.ptr);
        AppendMenuW(sizes,0,Command.square,"&Square  1600 × 1600"w.ptr);
        AppendMenuW(sizes,0,Command.hd,"&Full HD  1920 × 1080"w.ptr);
        AppendMenuW(sizes,0,Command.large,"Large &landscape  3200 × 2000"w.ptr);
        AppendMenuW(sizes,0,Command.largePortrait,"Lar&ge portrait  2000 × 3200"w.ptr);
        AppendMenuW(sizes,MF_SEPARATOR,0,null);
        AppendMenuW(sizes,0,Command.custom,"&Custom…"w.ptr);
        if (!AppendMenuW(menu,MF_POPUP,cast(UINT_PTR)sizes,"New &canvas size"w.ptr))
            DestroyMenu(sizes);
    }
    AppendMenuW(menu,0,Command.resize,"Resi&ze canvas…"w.ptr);
    AppendMenuW(menu,0,Command.open,"&Open…\tCtrl+O"w.ptr);
    AppendMenuW(menu,0,Command.recover,"Recover &draft…\tCtrl+Shift+R"w.ptr);
    if (failed) AppendMenuW(menu,0,Command.retry,"Retry recovery cop&y"w.ptr);
    AppendMenuW(menu,0,Command.save,"&Save\tCtrl+S"w.ptr);
    AppendMenuW(menu,0,Command.saveAs,"Save &as…\tCtrl+Shift+S"w.ptr);
    AppendMenuW(menu,0,Command.saveCopy,"Save a copy…\tCtrl+Shift+V"w.ptr);
    AppendMenuW(menu,MF_SEPARATOR,0,null);
    AppendMenuW(menu,0,Command.png,"Export &PNG…\tCtrl+E"w.ptr);
    AppendMenuW(menu,0,Command.pngSize,"Export PNG at s&ize…"w.ptr);
    AppendMenuW(menu,0,Command.pngRegion,"&Export PNG region…\tCtrl+R"w.ptr);
    AppendMenuW(menu,0,Command.planeSet,"Export 3D reference planes…\tCtrl+P"w.ptr);
    AppendMenuW(menu,0,Command.viewSet,"Export figure views as ZIP…\tCtrl+Shift+P"w.ptr);
    AppendMenuW(menu,0,Command.svg,"Export S&VG…\tCtrl+Shift+E"w.ptr);
    AppendMenuW(menu,MF_SEPARATOR,0,null);
    AppendMenuW(menu,live ? MF_CHECKED : 0,Command.live,"&Live edits\tCtrl+L"w.ptr);
    AppendMenuW(menu,live && lastEdit ? 0 : MF_GRAYED,Command.frameLive,"Frame last Live edit\tCtrl+Shift+F"w.ptr);
    AppendMenuW(menu,!live ? MF_GRAYED : following ? MF_CHECKED : 0,Command.followLive,"Follow Live edits\tCtrl+F6"w.ptr);
    AppendMenuW(menu,selected && !multi ? 0 : MF_GRAYED,Command.rename,"&Rename object…\tF2"w.ptr);
    AppendMenuW(menu,selected ? 0 : MF_GRAYED,Command.transformBox,"&Transform selection\tT"w.ptr);
    AppendMenuW(menu,selected ? 0 : MF_GRAYED,Command.selectionSize,"Size selection…\tCtrl+T"w.ptr);
    AppendMenuW(menu,selected && multi ? 0 : MF_GRAYED,Command.alignObjects,"Align or distribute objects…\tCtrl+Shift+A"w.ptr);
    AppendMenuW(menu,0,Command.sameColor,"Select matching color\tCtrl+K"w.ptr);
    AppendMenuW(menu,selected ? 0 : MF_GRAYED,Command.replaceColor,"Replace color in selection…\tCtrl+Shift+K"w.ptr);
    AppendMenuW(menu,selected ? 0 : MF_GRAYED,Command.parts,"Attached parts…"w.ptr);
    AppendMenuW(menu,0,Command.importStack,"Insert layered drawing…"w.ptr);
    AppendMenuW(menu,selected ? 0 : MF_GRAYED,Command.lighting,"Light and material…"w.ptr);
    AppendMenuW(menu,selected ? 0 : MF_GRAYED,Command.tone,"Lighten or darken selection…\tShift+K"w.ptr);
    AppendMenuW(menu,selected ? 0 : MF_GRAYED,Command.hue,"Shift hue of selection…\tShift+U"w.ptr);
    AppendMenuW(menu,selected ? 0 : MF_GRAYED,Command.saturation,"Adjust saturation…\tCtrl+U"w.ptr);
    AppendMenuW(menu,gradients ? 0 : MF_GRAYED,Command.reverseShading,"Reverse &gradients\tShift+X"w.ptr);
    AppendMenuW(menu,multi && gradients ? 0 : MF_GRAYED,Command.matchShading,"Match gradient sto&ps\tShift+J"w.ptr);
    AppendMenuW(menu,0,Command.preview,"&Clean view\tF4"w.ptr);
    AppendMenuW(menu,transparency ? MF_CHECKED : 0,Command.transparency,"Transparency &grid\tF5"w.ptr);
    AppendMenuW(menu,grayscale ? MF_CHECKED : 0,Command.grayscale,"Grayscale view\tShift+F5"w.ptr);
    AppendMenuW(menu,savedDrawing ? MF_CHECKED : 0,Command.compareDrawing,savedDrawing ?
        "Close saved comparison\tCtrl+Shift+F11"w.ptr : "Compare saved drawing…\tCtrl+Shift+F11"w.ptr);
    AppendMenuW(menu,0,Command.compareLook,"Compare saved expression…"w.ptr);
    if (savedDrawing) AppendMenuW(menu,0,Command.pngComparison,"Export right pane as PNG…"w.ptr);
    if (expression)
    {
        AppendMenuW(menu,0,Command.useLook,"Apply compared expression"w.ptr);
        AppendMenuW(menu,0,Command.saveComparedLook,"Save compared expression as…"w.ptr);
    }
    else if (savedDrawing)
    {
        AppendMenuW(menu,0,Command.nextChange,"Next change\tF12"w.ptr);
        AppendMenuW(menu,0,Command.previousChange,"Previous change\tShift+F12"w.ptr);
        AppendMenuW(menu,0,Command.selectReview,"Select reviewed object\tCtrl+F12"w.ptr);
        AppendMenuW(menu,selected ? 0 : MF_GRAYED,Command.restorePaths,"Restore selected paths\tCtrl+Shift+F12"w.ptr);
    }
    AppendMenuW(menu,values ? MF_CHECKED : 0,Command.compareValues,"Compare color and grayscale\tCtrl+F11"w.ptr);
    AppendMenuW(menu,navigator ? MF_CHECKED : 0,Command.navigator,"Navigator\tF6"w.ptr);
    auto guides = CreatePopupMenu();
    if (guides)
    {
        AppendMenuW(guides,figures ? MF_CHECKED : 0,Command.figures,"&Show figure guides\tF7"w.ptr);
        AppendMenuW(guides,0,Command.proportions,"Set &proportions…\tShift+F7"w.ptr);
        AppendMenuW(guides,MF_SEPARATOR,0,null);
        AppendMenuW(guides,0,Command.pose,"Edit &pose guide…\tCtrl+Shift+F9"w.ptr);
        AppendMenuW(guides,landmarks ? MF_CHECKED : 0,Command.landmarks,"Show &landmarks\tF8"w.ptr);
        AppendMenuW(guides,0,Command.levels,"Set landmark &heights…\tShift+F8"w.ptr);
        AppendMenuW(guides,MF_SEPARATOR,0,null);
        AppendMenuW(guides,face ? MF_CHECKED : 0,Command.face,"Show &face guides\tCtrl+Shift+F7"w.ptr);
        AppendMenuW(guides,0,Command.faceLevels,"Set face &levels…\tCtrl+Shift+F8"w.ptr);
        AppendMenuW(guides,MF_SEPARATOR,0,null);
        AppendMenuW(guides,0,Command.nextView,"&Next view\tF9"w.ptr);
        AppendMenuW(guides,0,Command.previousView,"P&revious view\tShift+F9"w.ptr);
        AppendMenuW(guides,matching ? MF_CHECKED : 0,Command.matchPointers,"&Matching pointers\tCtrl+F9"w.ptr);
        AppendMenuW(guides,comparing ? MF_CHECKED : 0,Command.compareViews,"Compare &columns\tF11"w.ptr);
        AppendMenuW(guides,comparing ? 0 : MF_GRAYED,Command.chooseReference,"Choose &reference…\tShift+F11"w.ptr);
        AppendMenuW(guides,MF_SEPARATOR,0,null);
        AppendMenuW(guides,selected ? 0 : MF_GRAYED,Command.alignGuide,"Align selection to &guide…\tA"w.ptr);
        AppendMenuW(guides,selected ? 0 : MF_GRAYED,Command.copyView,"&Copy selection to view…\tShift+A"w.ptr);
        AppendMenuW(guides,0,Command.loadGuides,"&Open layout…\tCtrl+F7"w.ptr);
        AppendMenuW(guides,0,Command.saveGuides,"S&ave layout as…\tCtrl+F8"w.ptr);
        if (!AppendMenuW(menu,MF_POPUP,cast(UINT_PTR)guides,"Figure guides"w.ptr))
            DestroyMenu(guides);
    }
    AppendMenuW(menu,objects ? MF_CHECKED : 0,Command.objects,"O&bjects\tF3"w.ptr);
    AppendMenuW(menu,0,Command.search,"&Find object…\tCtrl+F"w.ptr);
    AppendMenuW(menu,MF_SEPARATOR,0,null);
    AppendMenuW(menu,0,Command.drawingActions,"Drawing actions…\tF1"w.ptr);
    AppendMenuW(menu,0,Command.capacity,"Drawing capacity…"w.ptr);
    AppendMenuW(menu,0,Command.about,"Ab&out Genesis Art Studio…"w.ptr);
    POINT p = POINT(x,y);
    ClientToScreen(owner,&p);
    return cast(Command)TrackPopupMenu(menu,TPM_RETURNCMD | TPM_NONOTIFY,p.x,p.y,0,owner,null);
}

private bool addRepeatMenu(HMENU parent, ref const DrawingChoices choices)
{
    auto menu = CreatePopupMenu();
    if (!menu) return false;
    bool attached;
    scope(exit) if (!attached) DestroyMenu(menu);
    static immutable wstring[8] labels = ["Row of 3"w,"Row of 5"w,"Column of 3"w,"Column of 5"w,
                                          "Grid 2 × 2"w,"Grid 3 × 3"w,"Grid 4 × 4"w,"Fill right and down"w];
    static assert(labels.length == DrawingAction.tilesFit-DrawingAction.row3+1);
    foreach (i,label; labels)
        if (!AppendMenuW(menu,0,DrawingAction.row3+i,label.ptr)) return false;
    if (!AppendMenuW(menu,MF_SEPARATOR,0,null)) return false;
    static immutable wstring[4] rings = ["4 around pointer"w,"6 around pointer"w,
                                         "8 around pointer"w,"12 around pointer"w];
    foreach (i,label; rings)
        if (!AppendMenuW(menu,choices.onPage ? 0 : MF_GRAYED,DrawingAction.ring4+i,label.ptr)) return false;
    if (!AppendMenuW(menu,MF_SEPARATOR,0,null) ||
        !AppendMenuW(menu,0,DrawingAction.customRepeat,"&Custom grid…"w.ptr)) return false;
    attached = AppendMenuW(parent,MF_POPUP | (choices.selection ? 0 : MF_GRAYED),
                           cast(UINT_PTR)menu,"&Repeat selection"w.ptr) != 0;
    return attached;
}

private bool addShapeMenu(HMENU parent, ref const DrawingChoices choices)
{
    auto menu = CreatePopupMenu();
    if (!menu) return false;
    bool attached;
    scope(exit) if (!attached) DestroyMenu(menu);
    static immutable wstring[5] shapes = ["&Box\tR"w,"&Oval\tO"w,"Rounded box   10%"w,
                                           "Rounded box   20%"w,"Rounded box   40%"w];
    foreach (i,label; shapes)
    {
        const id = DrawingAction.rectangle+i;
        if (!AppendMenuW(menu,choices.shape == id ? MF_CHECKED : 0,id,label.ptr)) return false;
    }
    static immutable wstring[8] names = ["Triangle"w,"Diamond"w,"Pentagon"w,"Hexagon"w,
                                          "7 sides"w,"Octagon"w,"12 sides"w,"16 sides"w];
    static assert(names.length == polygonCounts.length && DrawingAction.poly16-DrawingAction.poly3+1 == names.length);
    auto polygons = CreatePopupMenu();
    if (!polygons) return false;
    if (!AppendMenuW(menu,MF_POPUP,cast(UINT_PTR)polygons,"&Polygon"w.ptr))
    {
        DestroyMenu(polygons);
        return false;
    }
    foreach (i,name; names)
    {
        const id = DrawingAction.poly3+i;
        if (!AppendMenuW(polygons,choices.shape == id ? MF_CHECKED : 0,id,name.ptr)) return false;
    }
    auto stars = CreatePopupMenu();
    if (!stars) return false;
    if (!AppendMenuW(menu,MF_POPUP,cast(UINT_PTR)stars,"&Star"w.ptr))
    {
        DestroyMenu(stars);
        return false;
    }
    static immutable wstring[5] rays = ["4 points"w,"5 points"w,"6 points"w,"7 points"w,"8 points"w];
    foreach (i,name; rays)
    {
        const id = DrawingAction.star4+i;
        if (!AppendMenuW(stars,choices.shape == id ? MF_CHECKED : 0,id,name.ptr)) return false;
    }
    attached = AppendMenuW(parent,MF_POPUP | (choices.ready ? 0 : MF_GRAYED),
                           cast(UINT_PTR)menu,"S&hapes"w.ptr) != 0;
    return attached;
}

private bool addGridMenu(HMENU parent, ref const DrawingChoices choices)
{
    auto menu = CreatePopupMenu();
    if (!menu) return false;
    bool attached;
    scope(exit) if (!attached) DestroyMenu(menu);
    if (!AppendMenuW(menu,choices.grid ? MF_CHECKED : 0,DrawingAction.gridVisible,"Show &grid\tG"w.ptr) ||
        !AppendMenuW(menu,choices.snapping ? MF_CHECKED : 0,DrawingAction.gridSnap,"&Snap to grid\tShift+G"w.ptr) ||
        !AppendMenuW(menu,MF_SEPARATOR,0,null)) return false;
    static immutable wstring[7] names = ["&Follow zoom"w,"1 px"w,"5 px"w,"10 px"w,"25 px"w,"50 px"w,"100 px"w];
    static assert(names.length == gridSteps.length && names.length == DrawingAction.grid100-DrawingAction.gridAuto+1);
    foreach (i,name; names)
        if (!AppendMenuW(menu,choices.fixedGrid == gridSteps[i] ? MF_CHECKED : 0,
            DrawingAction.gridAuto+i,name.ptr)) return false;
    attached = AppendMenuW(parent,MF_POPUP | (choices.ready ? 0 : MF_GRAYED),
                           cast(UINT_PTR)menu,"&Grid and snapping"w.ptr) != 0;
    return attached;
}

package HMENU createDrawingMenu(ref const DrawingChoices choices)
{
    auto menu = CreatePopupMenu();
    if (!menu) return null;
    if (AppendMenuW(menu,choices.selection ? 0 : MF_GRAYED,DrawingAction.copy,"&Copy paths\tCtrl+C"w.ptr) &&
        AppendMenuW(menu,choices.selection ? 0 : MF_GRAYED,DrawingAction.cut,"Cu&t paths\tCtrl+X"w.ptr) &&
        AppendMenuW(menu,choices.paste ? 0 : MF_GRAYED,DrawingAction.paste,"&Paste in place\tCtrl+V"w.ptr) &&
        AppendMenuW(menu,choices.place ? 0 : MF_GRAYED,DrawingAction.place,"Paste at p&ointer\tCtrl+Alt+V"w.ptr) &&
        AppendMenuW(menu,choices.appearance ? 0 : MF_GRAYED,DrawingAction.appearance,"Paste &appearance\tCtrl+Shift+B"w.ptr) &&
        AppendMenuW(menu,MF_SEPARATOR,0,null) &&
        AppendMenuW(menu,choices.overlap ? 0 : MF_GRAYED,DrawingAction.next,"Select &next under pointer\tQ"w.ptr) &&
        AppendMenuW(menu,choices.overlap ? 0 : MF_GRAYED,DrawingAction.previous,"Select pre&vious under pointer\tShift+Q"w.ptr) &&
        AppendMenuW(menu,MF_SEPARATOR,0,null) &&
        AppendMenuW(menu,choices.onPage ? 0 : MF_GRAYED,DrawingAction.center,"Center vie&w here"w.ptr) &&
        addGridMenu(menu,choices) &&
        addShapeMenu(menu,choices) &&
        addRepeatMenu(menu,choices) &&
        AppendMenuW(menu,choices.selection ? 0 : MF_GRAYED,DrawingAction.position,"Measurements and pos&ition…"w.ptr) &&
        AppendMenuW(menu,choices.selection ? 0 : MF_GRAYED,DrawingAction.savePaths,"Save paths as &drawing…"w.ptr) &&
        AppendMenuW(menu,choices.ready ? 0 : MF_GRAYED,DrawingAction.insertPaths,"Insert paths from &file…"w.ptr) &&
        AppendMenuW(menu,choices.ready && choices.onPage ? 0 : MF_GRAYED,DrawingAction.insertHere,"Insert paths h&ere…"w.ptr) &&
        AppendMenuW(menu,choices.selection ? 0 : MF_GRAYED,DrawingAction.exportPathsPng,"Export paths as PNG…"w.ptr) &&
        AppendMenuW(menu,choices.selection ? 0 : MF_GRAYED,DrawingAction.exportPathsSvg,"Export paths as SVG…"w.ptr) &&
        AppendMenuW(menu,MF_SEPARATOR,0,null) &&
        AppendMenuW(menu,0,DrawingAction.shortcuts,"Drawing &shortcuts…"w.ptr)) return menu;
    DestroyMenu(menu);
    return null;
}

DrawingAction drawingMenu(HWND owner, int x, int y, ref const DrawingChoices choices)
{
    auto menu = createDrawingMenu(choices);
    if (!menu) return DrawingAction.none;
    scope(exit) DestroyMenu(menu);
    POINT p = POINT(x,y);
    ClientToScreen(owner,&p);
    return cast(DrawingAction)TrackPopupMenu(menu,TPM_RETURNCMD | TPM_NONOTIFY,p.x,p.y,0,owner,null);
}

void drawingShortcuts(HWND owner)
{
    enum help = "Draw\r\n"w ~
        "N   Pencil      S   Steady      W   Pressure      Shift+B   Brushes\r\n"w ~
        "B   Curve      P   Path      Hold Shift to snap to 15° steps\r\n"w ~
        "O   Oval      R   Box      D   Switch between center and corner\r\n"w ~
        "Shift for a circle or square      G   Grid      Shift+G   Snap\r\n"w ~
        "Drag a preset shape      ↑ ↓   Sides or corners      ← →   Star depth\r\n\r\n"w ~
        "Select and move\r\n"w ~
        "V   Edit      Q or Shift+Q   Step through overlapping paths\r\n"w ~
        "Start moving, then hold Shift to stay on one axis.\r\n"w ~
        "Ctrl+arrow   Nudge 1 px      Add Shift for 10 px\r\n"w ~
        "F   Fit page      Shift+F   Frame selection      F3   Objects\r\n\r\n"w ~
        "Reuse artwork\r\n"w ~
        "Ctrl+C   Copy      Ctrl+X   Cut      Ctrl+V   Paste in place\r\n"w ~
        "Ctrl+Alt+V   Paste at pointer      Ctrl+Shift+B   Paste appearance\r\n"w ~
        "Ctrl+Z   Undo      Ctrl+Y   Redo\r\n\r\n"w ~
        "Point at the page before pressing F1 for actions at that spot."w;
    MessageBoxW(owner,help.ptr,"Drawing shortcuts"w.ptr,MB_OK);
}

ObjectAlignment objectAlignmentMenu(HWND owner, int x, int y, ref const Stroke fixed,
                                    int count, out ObjectSpacing spacing, out SizeMatch sizing)
{
    auto menu = CreatePopupMenu();
    if (!menu) return ObjectAlignment.none;
    scope(exit) DestroyMenu(menu);
    char[32] prefix = void;
    auto w = Writer(prefix[]);
    w.add("Fixed   #");
    w.number(fixed.id);
    w.add("   ");
    wchar[33+2*nameLimit] title = 0;
    size_t used;
    foreach (c; prefix[0..w.used]) title[used++] = c;
    foreach (c; fixed.label())
    {
        if (c == '&') title[used++] = '&';
        title[used++] = c;
    }
    AppendMenuW(menu,MF_GRAYED,0,title.ptr);
    AppendMenuW(menu,MF_SEPARATOR,0,null);
    AppendMenuW(menu,0,ObjectAlignment.center,"&Center both axes"w.ptr);
    AppendMenuW(menu,MF_SEPARATOR,0,null);
    AppendMenuW(menu,0,ObjectAlignment.left,"&Left edges"w.ptr);
    AppendMenuW(menu,0,ObjectAlignment.centerX,"Centers on &X"w.ptr);
    AppendMenuW(menu,0,ObjectAlignment.right,"&Right edges"w.ptr);
    AppendMenuW(menu,MF_SEPARATOR,0,null);
    AppendMenuW(menu,0,ObjectAlignment.top,"&Top edges"w.ptr);
    AppendMenuW(menu,0,ObjectAlignment.centerY,"Centers on &Y"w.ptr);
    AppendMenuW(menu,0,ObjectAlignment.bottom,"&Bottom edges"w.ptr);
    AppendMenuW(menu,MF_SEPARATOR,0,null);
    enum horizontal = ObjectAlignment.max+1, vertical = horizontal+1,
         acrossGaps = vertical+1, downGaps = acrossGaps+1,
         matchWidth = downGaps+1, matchHeight = matchWidth+1, matchBoth = matchHeight+1;
    const b = boundsOf(fixed);
    const wide = b.width() > 1e-9, tall = b.height() > 1e-9;
    AppendMenuW(menu,wide ? 0 : MF_GRAYED,matchWidth,"Match &width"w.ptr);
    AppendMenuW(menu,tall ? 0 : MF_GRAYED,matchHeight,"Match &height"w.ptr);
    AppendMenuW(menu,wide && tall ? 0 : MF_GRAYED,matchBoth,"Match both d&imensions"w.ptr);
    AppendMenuW(menu,MF_SEPARATOR,0,null);
    AppendMenuW(menu,MF_GRAYED,0,"Space centers between outer objects"w.ptr);
    AppendMenuW(menu,count >= 3 ? 0 : MF_GRAYED,horizontal,"Evenly across a &row"w.ptr);
    AppendMenuW(menu,count >= 3 ? 0 : MF_GRAYED,vertical,"Evenly down a col&umn"w.ptr);
    AppendMenuW(menu,MF_SEPARATOR,0,null);
    AppendMenuW(menu,MF_GRAYED,0,"Space edges between outer objects"w.ptr);
    AppendMenuW(menu,count >= 3 ? 0 : MF_GRAYED,acrossGaps,"Equal &gaps across a row"w.ptr);
    AppendMenuW(menu,count >= 3 ? 0 : MF_GRAYED,downGaps,"Equal gaps &down a column"w.ptr);
    POINT p = POINT(x,y);
    ClientToScreen(owner,&p);
    const result = TrackPopupMenu(menu,TPM_RETURNCMD | TPM_NONOTIFY,p.x,p.y,0,owner,null);
    if (result >= matchWidth && result <= matchBoth)
    {
        sizing = result == matchWidth ? SizeMatch.width : result == matchHeight ? SizeMatch.height : SizeMatch.both;
        return ObjectAlignment.none;
    }
    if (result == acrossGaps || result == downGaps)
    {
        spacing = result == acrossGaps ? ObjectSpacing.horizontalGaps : ObjectSpacing.verticalGaps;
        return ObjectAlignment.none;
    }
    if (result == horizontal || result == vertical)
    {
        spacing = result == horizontal ? ObjectSpacing.horizontal : ObjectSpacing.vertical;
        return ObjectAlignment.none;
    }
    return cast(ObjectAlignment)result;
}

FigureTarget alignmentMenu(HWND owner, int x, int y, int count)
{
    auto menu = CreatePopupMenu();
    if (!menu) return FigureTarget.none;
    scope(exit) DestroyMenu(menu);
    static immutable wstring[4] labels = ["Center on &Front"w,"Center on &Side"w,
                                          "Center on &Back"w,"Center on &Three-quarter"w];
    foreach (i, label; labels)
        AppendMenuW(menu,i < count ? 0 : MF_GRAYED,FigureTarget.front+i,label.ptr);
    AppendMenuW(menu,MF_SEPARATOR,0,null);
    AppendMenuW(menu,0,FigureTarget.top,"Align top to &crown"w.ptr);
    AppendMenuW(menu,0,FigureTarget.shoulders,"Center on sh&oulders"w.ptr);
    AppendMenuW(menu,0,FigureTarget.waist,"Center on &waist"w.ptr);
    AppendMenuW(menu,0,FigureTarget.hips,"Center on &hips"w.ptr);
    AppendMenuW(menu,0,FigureTarget.knees,"Center on &knees"w.ptr);
    AppendMenuW(menu,0,FigureTarget.ground,"Align bottom to &ground"w.ptr);
    AppendMenuW(menu,MF_SEPARATOR,0,null);
    AppendMenuW(menu,0,FigureTarget.eyes,"Center on &eyes"w.ptr);
    AppendMenuW(menu,0,FigureTarget.nose,"Center on &nose"w.ptr);
    AppendMenuW(menu,0,FigureTarget.mouth,"Center on &mouth"w.ptr);
    AppendMenuW(menu,0,FigureTarget.leftEye,"Front · &Left eye (horizontal)"w.ptr);
    AppendMenuW(menu,0,FigureTarget.rightEye,"Front · &Right eye (horizontal)"w.ptr);
    POINT p = POINT(x,y);
    ClientToScreen(owner,&p);
    return cast(FigureTarget)TrackPopupMenu(menu,TPM_RETURNCMD | TPM_NONOTIFY,p.x,p.y,0,owner,null);
}

// -2 cancels, -1 follows the working column, 0..3 pins a specific view.
int referenceMenu(HWND owner, int x, int y, int count, int current, int pinned)
{
    static immutable wstring[4] labels = ["&Front"w,"&Side"w,"&Back"w,"&Three-quarter"w];
    if (count < 2 || count > labels.length) return -2;
    auto menu = CreatePopupMenu();
    if (!menu) return -2;
    scope(exit) DestroyMenu(menu);
    AppendMenuW(menu,pinned < 0 ? MF_CHECKED : 0,1,"&Automatic (next column)"w.ptr);
    AppendMenuW(menu,MF_SEPARATOR,0,null);
    foreach (i; 0 .. count)
        AppendMenuW(menu,(i == current ? MF_GRAYED : 0) | (i == pinned ? MF_CHECKED : 0),i+2,labels[i].ptr);
    POINT p = POINT(x,y);
    ClientToScreen(owner,&p);
    return cast(int)TrackPopupMenu(menu,TPM_RETURNCMD | TPM_NONOTIFY,p.x,p.y,0,owner,null)-2;
}

int columnMenu(HWND owner, int x, int y, int count, int current, bool copying = false)
{
    static immutable wstring[4] labels = ["&Front\tCtrl+1"w,"&Side\tCtrl+2"w,
                                          "&Back\tCtrl+3"w,"&Three-quarter\tCtrl+4"w];
    static immutable wstring[4] destinations = ["Copy to &Front"w,"Copy to &Side"w,
                                                "Copy to &Back"w,"Copy to &Three-quarter"w];
    if (count < 1 || count > labels.length) return -1;
    auto menu = CreatePopupMenu();
    if (!menu) return -1;
    scope(exit) DestroyMenu(menu);
    foreach (i; 0 .. count)
        AppendMenuW(menu,current == i ? (copying ? MF_GRAYED : MF_CHECKED) : 0,i+1,
                    copying ? destinations[i].ptr : labels[i].ptr);
    POINT p = POINT(x,y);
    ClientToScreen(owner,&p);
    return cast(int)TrackPopupMenu(menu,TPM_RETURNCMD | TPM_NONOTIFY,p.x,p.y,0,owner,null)-1;
}

NodeOp nodeMenu(HWND owner, int x, int y, bool vertex, int count, int index, out bool position, out PointKind kind)
{
    auto menu = CreatePopupMenu();
    if (!menu) return NodeOp.none;
    scope(exit) DestroyMenu(menu);
    enum coordinates = NodeOp.max+1, inHandle = coordinates+1, outHandle = inHandle+1;
    if (vertex)
    {
        AppendMenuW(menu,0,coordinates,"&Position anchor…"w.ptr);
        if (count || index == 1) AppendMenuW(menu,0,inHandle,"Position incoming &handle…"w.ptr);
        if (count || !index) AppendMenuW(menu,0,outHandle,"Position &outgoing handle…"w.ptr);
    }
    if (count)
    {
        if (vertex) AppendMenuW(menu,MF_SEPARATOR,0,null);
        AppendMenuW(menu,count >= maxNodes ? MF_GRAYED : 0,NodeOp.split,vertex ?
            "Split following edge at &midpoint\tIns"w.ptr : "&Insert anchor here\tIns"w.ptr);
        AppendMenuW(menu,0,NodeOp.straighten,vertex ?
            "Straighten following &edge"w.ptr : "Straighten &edge"w.ptr);
    }
    if (vertex && count)
    {
        AppendMenuW(menu,MF_SEPARATOR,0,null);
        AppendMenuW(menu,0,NodeOp.smooth,"&Smooth anchor"w.ptr);
        AppendMenuW(menu,0,NodeOp.corner,"Make &corner"w.ptr);
        AppendMenuW(menu,count <= 2 ? MF_GRAYED : 0,NodeOp.remove,"&Remove anchor"w.ptr);
    }
    POINT p = POINT(x,y);
    ClientToScreen(owner,&p);
    const result = TrackPopupMenu(menu,TPM_RETURNCMD | TPM_NONOTIFY | TPM_RIGHTBUTTON,
                                  p.x,p.y,0,owner,null);
    position = result >= coordinates && result <= outHandle;
    kind = result == inHandle ? PointKind.incoming : result == outHandle ? PointKind.outgoing : PointKind.anchor;
    return position ? NodeOp.none : cast(NodeOp)result;
}

private void error(HWND owner, wstring message)
{
    MessageBoxW(owner,message.ptr,title.ptr,MB_OK | MB_ICONWARNING);
}

// A standard Win32 dialog template built at compile time. Dialog units scale
// with the system font. This keeps the standalone D build free of resource files.
private struct CanvasDialog
{
    enum widthEdit = 101, heightEdit = 102, swapButton = 103, fitCheck = 104;
    enum transparentButton = 120, whiteButton = 121, trimCheck = 122;
    enum button = 0x80, edit = 0x81, label = 0x82;
    enum firstAnchor = 110, lastAnchor = firstAnchor + ResizeAnchor.max;
    struct Request
    {
        Page page;
        Command operation = Command.custom;
        ResizeAnchor anchor = ResizeAnchor.center;
        bool fit;
        PngMode png = PngMode.transparent;
    }
    align(4) ushort[1400] words;
    size_t used;

    void word(uint n) { words[used++] = cast(ushort)n; }
    void dword(uint n) { word(n); word(n >> 16); }
    void text(wstring value) { foreach (c; value) word(c); word(0); }

    void control(uint kind, uint id, uint style, uint x, uint y, uint w, uint h, wstring title)
    {
        if (used & 1) word(0);
        dword(WS_CHILD | WS_VISIBLE | style);
        dword(kind == edit ? WS_EX_CLIENTEDGE : 0);
        word(x); word(y); word(w); word(h); word(id);
        word(0xffff); word(kind);
        text(title);
        word(0);
        ++words[4];
    }

    void begin(wstring caption, uint bottom, uint width = 231)
    {
        dword(WS_POPUP | WS_CAPTION | WS_SYSMENU | DS_MODALFRAME | DS_CENTER | DS_SETFONT);
        dword(0);
        word(0); // Control count, incremented in control().
        word(0); word(0); word(width); word(bottom+29);
        word(0); word(0);
        text(caption);
        word(9); text("Segoe UI"w);
    }

    static CanvasDialog build(Command operation)
    {
        const resizing = operation == Command.resize;
        const exporting = operation == Command.pngSize;
        CanvasDialog d;
        const bottom = resizing ? 220 : exporting ? 239 : 81;
        d.begin(resizing ? "Resize canvas"w : exporting ? "Export PNG at size"w : "New custom canvas"w,bottom);
        static assert(maxPageEdge == 8192);
        d.control(label,0xffff,SS_LEFT,12,10,208,14,"Enter whole numbers from 1 to 8192 pixels."w);
        d.control(label,0xffff,SS_LEFT,12,31,64,12,"&Width (px)"w);
        d.control(edit,widthEdit,WS_TABSTOP | ES_AUTOHSCROLL,77,28,69,16,""w);
        d.control(label,0xffff,SS_LEFT,12,54,64,12,"&Height (px)"w);
        d.control(edit,heightEdit,WS_TABSTOP | ES_AUTOHSCROLL,77,51,69,16,""w);
        d.control(button,swapButton,WS_TABSTOP,157,39,62,17,"&Swap"w);
        if (resizing || exporting)
        {
            d.control(label,0xffff,SS_LEFT,12,78,208,13,
                      exporting ? "Align the page in the PNG"w : "Align the canvas at"w);
            enum names = ["Top left"w,"Top"w,"Top right"w,"Left"w,"Center"w,"Right"w,
                          "Bottom left"w,"Bottom"w,"Bottom right"w];
            static assert(names.length == lastAnchor-firstAnchor+1);
            foreach (i,name; names)
            {
                const style = BS_AUTORADIOBUTTON | BS_PUSHLIKE | (i == 0 ? WS_GROUP : 0) |
                              (i == ResizeAnchor.center ? WS_TABSTOP : 0);
                d.control(button,firstAnchor+cast(uint)i,style,12+cast(uint)i%3*70,
                          94+cast(uint)i/3*22,67,20,name);
            }
        }
        if (exporting)
        {
            d.control(label,0xffff,SS_LEFT,12,169,61,13,"Background"w);
            d.control(button,transparentButton,WS_GROUP | WS_TABSTOP | BS_AUTORADIOBUTTON,
                      77,167,80,15,"&Transparent"w);
            d.control(button,whiteButton,BS_AUTORADIOBUTTON,162,167,57,15,"Wh&ite"w);
            d.control(button,trimCheck,WS_GROUP | WS_TABSTOP | BS_AUTOCHECKBOX,
                      12,186,208,15,"Trim transparent &margins"w);
            d.control(label,0xffff,SS_LEFT,12,205,208,30,
                "The page fits without stretching. Trimming removes empty borders after scaling, so the PNG can be smaller than the size above."w);
        }
        else if (resizing)
        {
            d.control(button,fitCheck,WS_GROUP | WS_TABSTOP | BS_AUTOCHECKBOX,
                      12,166,208,14,"Scale artwork to &fit"w);
            d.control(label,0xffff,SS_LEFT,12,185,208,30,
                "Fit scales the page and rounds outlines to 0.5 px steps. Half-pixel widths need Studio 0.159 or later."w);
        }
        d.control(button,IDOK,WS_GROUP | WS_TABSTOP | BS_DEFPUSHBUTTON,91,bottom,62,18,
                  resizing ? "&Resize"w : exporting ? "&Next…"w : "&Create"w);
        d.control(button,IDCANCEL,WS_TABSTOP,157,bottom,62,18,"Cancel"w);
        return d;
    }

    static int edge(HWND window, int id) nothrow
    {
        wchar[16] input = void;
        const n = GetDlgItemTextW(window,id,input.ptr,input.length);
        return pageEdge(input[0..n]);
    }

    static void fill(HWND window, int width, int height) nothrow
    {
        SetDlgItemInt(window,widthEdit,width,false);
        SetDlgItemInt(window,heightEdit,height,false);
        SetFocus(GetDlgItem(window,widthEdit));
        SendDlgItemMessageW(window,widthEdit,EM_SETSEL,0,-1);
    }

    static extern(Windows) INT_PTR respond(HWND window, UINT msg, WPARAM wp, LPARAM lp) nothrow
    {
        if (msg == WM_INITDIALOG)
        {
            const start = cast(const(Request)*)lp;
            SetWindowLongPtrW(window,GWLP_USERDATA,lp);
            if (start.operation != Command.custom)
                CheckRadioButton(window,firstAnchor,lastAnchor,firstAnchor+start.anchor);
            if (start.operation == Command.pngSize)
            {
                const white = start.png == PngMode.white;
                CheckRadioButton(window,transparentButton,whiteButton,white ? whiteButton : transparentButton);
                CheckDlgButton(window,trimCheck,start.png == PngMode.trimmed ? BST_CHECKED : BST_UNCHECKED);
                EnableWindow(GetDlgItem(window,trimCheck),!white);
            }
            if (start.operation == Command.resize)
                CheckDlgButton(window,fitCheck,start.fit ? BST_CHECKED : BST_UNCHECKED);
            foreach (id; [widthEdit,heightEdit])
                SendDlgItemMessageW(window,id,EM_SETLIMITTEXT,12,0);
            fill(window,start.page.width,start.page.height);
            return 0; // Focus is already on the selected width.
        }
        if (msg == WM_CLOSE || (msg == WM_COMMAND && (wp & 0xffff) == IDCANCEL))
        {
            EndDialog(window,0);
            return 1;
        }
        if (msg != WM_COMMAND) return 0;
        const id = wp & 0xffff;
        const p = Page(edge(window,widthEdit),edge(window,heightEdit));
        if ((id == widthEdit || id == heightEdit) && (wp >> 16) == EN_CHANGE)
        {
            EnableWindow(GetDlgItem(window,IDOK),p.valid());
            EnableWindow(GetDlgItem(window,swapButton),p.valid());
            return 1;
        }
        if ((id == transparentButton || id == whiteButton) && (wp >> 16) == BN_CLICKED)
        {
            if (id == whiteButton) CheckDlgButton(window,trimCheck,BST_UNCHECKED);
            EnableWindow(GetDlgItem(window,trimCheck),id == transparentButton);
            return 1;
        }
        if (id != IDOK && id != swapButton) return 0;
        if (p.valid())
        {
            if (id == swapButton) fill(window,p.height,p.width);
            else
            {
                auto request = cast(Request*)GetWindowLongPtrW(window,GWLP_USERDATA);
                if (!request) return 0;
                request.page = p;
                if (request.operation == Command.pngSize)
                    request.png = IsDlgButtonChecked(window,whiteButton) == BST_CHECKED ? PngMode.white :
                                  IsDlgButtonChecked(window,trimCheck) == BST_CHECKED ? PngMode.trimmed :
                                  PngMode.transparent;
                if (request.operation == Command.resize)
                    request.fit = IsDlgButtonChecked(window,fitCheck) == BST_CHECKED;
                if (request.operation != Command.custom)
                {
                    foreach (i; firstAnchor .. lastAnchor+1)
                        if (IsDlgButtonChecked(window,i) == BST_CHECKED)
                            request.anchor = cast(ResizeAnchor)(i-firstAnchor);
                }
                EndDialog(window,IDOK);
            }
        }
        return 1;
    }

    static bool chooseSize(HWND owner, ref Request request)
    {
        static immutable fresh = build(Command.custom);
        static immutable existing = build(Command.resize);
        static immutable output = build(Command.pngSize);
        const layout = request.operation == Command.resize ? existing.words.ptr :
                       request.operation == Command.pngSize ? output.words.ptr : fresh.words.ptr;
        const result = DialogBoxIndirectParamW(GetModuleHandleW(null),
            cast(const(DLGTEMPLATE)*)layout,owner,&respond,cast(LPARAM)&request);
        if (result == -1) error(owner,"Windows could not open the size dialog."w);
        return result == IDOK && request.page.valid();
    }

    static bool resize(HWND owner, ref Editor e)
    {
        auto request = Request(e.layers.page,Command.resize);
        while (chooseSize(owner,request))
        {
            final switch (e.resizeCanvas(request.page,request.anchor,request.fit))
            {
                case ResizeResult.resized: return true;
                case ResizeResult.unchanged: return false;
                case ResizeResult.locked:
                    error(owner,"Unlock the locked layers and objects before resizing the canvas."w);
                    return false;
                case ResizeResult.wouldCrop:
                    error(owner,"This size could crop artwork. Try Scale artwork to fit, a larger page or a different alignment. Hidden paths and masks also need room."w);
                    break;
                case ResizeResult.tooWide:
                    error(owner,"An outline would exceed 96 pixels. Try a smaller enlargement or turn off Scale artwork to fit."w);
                    break;
                case ResizeResult.range:
                    error(owner,"A handle or gradient would move beyond the drawing limits. Try Top left or a smaller change."w);
                    break;
                case ResizeResult.invalid:
                    error(owner,"Finish the current edit before resizing the canvas."w);
                    return false;
            }
        }
        return false;
    }
}

// Edit a draft. The workspace sees one complete rectangle only after Apply.
private struct BoundsDialog
{
    enum xEdit = 201, yEdit = 202, widthEdit = 203, heightEdit = 204;
    enum pageWidth = 205, pageHeight = 206, hint = 207;
    Page page;
    PageRegion frame;

    static CanvasDialog build()
    {
        CanvasDialog d;
        d.begin("Set PNG region bounds"w,145);
        d.control(d.label,0xffff,SS_LEFT,12,10,63,12,"Page size (px)"w);
        d.control(d.label,pageWidth,SS_RIGHT,77,10,26,12,""w);
        d.control(d.label,0xffff,SS_CENTER,104,10,12,12,"×"w);
        d.control(d.label,pageHeight,SS_LEFT,117,10,35,12,""w);
        enum fields = ["&X (px)"w,"&Y (px)"w,"&Width (px)"w,"&Height (px)"w];
        foreach (i,name; fields)
        {
            const x = 12 + cast(uint)i%2*109, y = 31 + cast(uint)i/2*38;
            d.control(d.label,0xffff,SS_LEFT,x,y,98,12,name);
            d.control(d.edit,xEdit+cast(uint)i,WS_TABSTOP | ES_AUTOHSCROLL,x,y+13,98,17,""w);
        }
        d.control(d.label,hint,SS_LEFT,12,111,207,27,""w);
        d.control(d.button,IDOK,WS_TABSTOP | BS_DEFPUSHBUTTON,91,145,62,18,"&Apply"w);
        d.control(d.button,IDCANCEL,WS_TABSTOP,157,145,62,18,"Cancel"w);
        return d;
    }

    static int value(HWND window, int id) nothrow
    {
        wchar[16] input = void;
        const n = GetDlgItemTextW(window,id,input.ptr,input.length);
        // Reject an overlong paste, even if the buffered prefix looks valid.
        return n == input.length-1 ? -1 : pageNumber(input[0..n]);
    }

    static wstring guidance(Page page, PageRegion r) nothrow
    {
        if (r.x < 0 || r.y < 0) return "Enter whole numbers for X and Y, starting at 0."w;
        if (r.x >= page.width || r.y >= page.height) return "Start inside the page. X and Y begin at 0."w;
        if (r.width < 1 || r.height < 1) return "Width and height must be positive whole numbers."w;
        if (r.width > page.width-r.x) return "The frame crosses the right edge. Reduce X or width."w;
        if (r.height > page.height-r.y) return "The frame crosses the bottom edge. Reduce Y or height."w;
        return "X and Y start at 0 in the top-left corner. Apply to review the frame before exporting."w;
    }

    static extern(Windows) INT_PTR respond(HWND window, UINT msg, WPARAM wp, LPARAM lp) nothrow
    {
        if (msg == WM_CLOSE || (msg == WM_COMMAND && (wp & 0xffff) == IDCANCEL))
        {
            EndDialog(window,0);
            return 1;
        }
        const id = wp & 0xffff;
        const apply = msg == WM_COMMAND && id == IDOK;
        if (msg == WM_INITDIALOG)
        {
            const start = cast(const(BoundsDialog)*)lp;
            SetDlgItemInt(window,pageWidth,start.page.width,false);
            SetDlgItemInt(window,pageHeight,start.page.height,false);
            SetDlgItemInt(window,xEdit,start.frame.x,false);
            SetDlgItemInt(window,yEdit,start.frame.y,false);
            SetDlgItemInt(window,widthEdit,start.frame.width,false);
            SetDlgItemInt(window,heightEdit,start.frame.height,false);
            SetWindowLongPtrW(window,GWLP_USERDATA,lp);
        }
        else if (!apply && !(msg == WM_COMMAND && id >= xEdit && id <= heightEdit && (wp >> 16) == EN_CHANGE))
            return 0;

        auto draft = cast(BoundsDialog*)GetWindowLongPtrW(window,GWLP_USERDATA);
        if (!draft) return 0;
        const r = PageRegion(value(window,xEdit),value(window,yEdit),
                             value(window,widthEdit),value(window,heightEdit));
        const valid = r.valid(draft.page);
        if (apply && valid)
        {
            draft.frame = r;
            EndDialog(window,IDOK);
        }
        else
        {
            EnableWindow(GetDlgItem(window,IDOK),valid);
            SetDlgItemTextW(window,hint,guidance(draft.page,r).ptr);
        }
        return 1;
    }
}

bool chooseRegionBounds(HWND owner, Page page, ref PageRegion frame)
{
    static immutable layout = BoundsDialog.build();
    auto draft = BoundsDialog(page,frame);
    const result = DialogBoxIndirectParamW(GetModuleHandleW(null),
        cast(const(DLGTEMPLATE)*)layout.words.ptr,owner,&BoundsDialog.respond,cast(LPARAM)&draft);
    if (result == -1) error(owner,"Windows could not open the PNG region dialog."w);
    if (result != IDOK || !draft.frame.valid(page)) return false;
    frame = draft.frame;
    return true;
}

package struct ToneDialog
{
    enum amount = 510, lighter = 511, darker = 512, lines = 513, fills = 514,
         decrease = 515, increase = 516, hint = 517;
    struct Draft { HWND owner; Editor* editor; Tone channels; Command adjustment; }

    static CanvasDialog build(Command adjustment)
    {
        CanvasDialog d;
        const hue = adjustment == Command.hue;
        const saturation = adjustment == Command.saturation;
        d.begin(hue ? "Shift hue of selection"w : saturation ? "Adjust saturation"w : "Lighten or darken selection"w,145);
        d.control(d.label,0xffff,SS_LEFT,12,10,208,13,
            hue ? "Rotate colors together. Grays stay neutral."w :
            saturation ? "Intensify colors or mute them toward gray."w :
                         "Mix selected colors toward white or black."w);
        d.control(d.label,0xffff,SS_LEFT,12,33,65,13,hue ? "A&ngle (°)"w : "A&mount (%)"w);
        d.control(d.edit,amount,WS_TABSTOP | ES_AUTOHSCROLL,80,30,51,17,""w);
        d.control(d.button,decrease,WS_TABSTOP,138,30,38,17,"− 5"w);
        d.control(d.button,increase,WS_TABSTOP,181,30,38,17,"+ 5"w);
        d.control(d.button,lighter,WS_GROUP | WS_TABSTOP | BS_AUTORADIOBUTTON,12,56,94,15,
                  hue ? "&Positive (+)"w : saturation ? "&Increase"w : "&Lighten"w);
        d.control(d.button,darker,BS_AUTORADIOBUTTON,119,56,98,15,
                  hue ? "N&egative (−)"w : saturation ? "&Decrease"w : "&Darken"w);
        d.control(d.button,lines,WS_GROUP | WS_TABSTOP | BS_AUTOCHECKBOX,12,79,94,15,"&Stroke"w);
        d.control(d.button,fills,WS_TABSTOP | BS_AUTOCHECKBOX,119,79,98,15,"&Fill and stops"w);
        d.control(d.label,hint,SS_LEFT,12,103,208,33,""w);
        d.control(d.button,IDOK,WS_TABSTOP | BS_DEFPUSHBUTTON,91,145,62,18,"&Apply"w);
        d.control(d.button,IDCANCEL,WS_TABSTOP,157,145,62,18,"Cancel"w);
        return d;
    }

    // Leave the edited area visible. The artist can drag the dialog elsewhere.
    static void place(HWND window, HWND owner) nothrow
    {
        RECT parent, dialog;
        // GetMonitorInfoW fills every output field after reading cbSize.
        MONITORINFO monitor = void;
        monitor.cbSize = MONITORINFO.sizeof;
        if (!GetWindowRect(owner,&parent) || !GetWindowRect(window,&dialog) ||
            !GetMonitorInfoW(MonitorFromWindow(owner,MONITOR_DEFAULTTONEAREST),&monitor)) return;
        const w = dialog.right-dialog.left, h = dialog.bottom-dialog.top;
        const area = monitor.rcWork;
        int x = parent.right-w-18, y = parent.top+(parent.bottom-parent.top-h)/2;
        if (x+w > area.right) x = area.right-w;
        if (y+h > area.bottom) y = area.bottom-h;
        if (x < area.left) x = area.left;
        if (y < area.top) y = area.top;
        SetWindowPos(window,null,x,y,0,0,SWP_NOZORDER | SWP_NOSIZE | SWP_NOACTIVATE);
    }

    static extern(Windows) INT_PTR respond(HWND window, UINT msg, WPARAM wp, LPARAM lp) nothrow
    {
        const id = wp & 0xffff;
        if (msg == WM_CLOSE || (msg == WM_COMMAND && id == IDCANCEL))
        {
            EndDialog(window,0);
            return 1;
        }
        const apply = msg == WM_COMMAND && id == IDOK;
        if (msg == WM_INITDIALOG)
        {
            auto initial = cast(Draft*)lp;
            if (initial.owner) place(window,initial.owner);
            SetDlgItemInt(window,amount,initial.adjustment == Command.hue ? 30 : 10,false);
            CheckRadioButton(window,lighter,darker,lighter);
            CheckDlgButton(window,lines,initial.channels.stroke ? BST_CHECKED : BST_UNCHECKED);
            CheckDlgButton(window,fills,initial.channels.fill ? BST_CHECKED : BST_UNCHECKED);
            EnableWindow(GetDlgItem(window,lines),initial.channels.stroke);
            EnableWindow(GetDlgItem(window,fills),initial.channels.fill);
            SetWindowLongPtrW(window,GWLP_USERDATA,lp);
        }
        else if (!apply && !(msg == WM_COMMAND &&
            ((id == amount && (wp >> 16) == EN_CHANGE) ||
             (id >= lighter && id <= increase && (wp >> 16) == BN_CLICKED)))) return 0;
        auto draft = cast(Draft*)GetWindowLongPtrW(window,GWLP_USERDATA);
        if (!draft) return 0;
        const value = BoundsDialog.value(window,amount);
        const hue = draft.adjustment == Command.hue;
        const limit = hue ? 180 : 100;
        if (msg == WM_COMMAND && (id == decrease || id == increase))
        {
            const step = value+(id == decrease ? -5 : 5);
            SetDlgItemInt(window,amount,step < 1 ? 1 : step > limit ? limit : step,false);
            return 1;
        }
        const magnitude = value >= 1 && value <= limit ? value : 0;
        const change = IsDlgButtonChecked(window,darker) == BST_CHECKED ? -magnitude : magnitude;
        const stroke = IsDlgButtonChecked(window,lines) == BST_CHECKED;
        const fill = IsDlgButtonChecked(window,fills) == BST_CHECKED;
        const valid = hue ? draft.editor.previewHue(HueShift(change,stroke,fill)) :
            draft.adjustment == Command.saturation ? draft.editor.previewSaturation(Saturation(change,stroke,fill)) :
            draft.editor.previewTone(Tone(change,stroke,fill));
        if (apply && valid) EndDialog(window,IDOK);
        else
        {
            EnableWindow(GetDlgItem(window,IDOK),valid);
            const message = !magnitude ? (hue ? "Enter a whole angle from 1 to 180 degrees."w :
                                                    "Enter a whole percentage from 1 to 100."w) :
                !valid ? "Select at least one paint channel."w :
                "Previewing on the canvas. Opacity stays the same. Apply creates one Undo step."w;
            SetDlgItemTextW(window,hint,message.ptr);
            if (draft.owner)
            {
                InvalidateRect(draft.owner,null,FALSE);
                UpdateWindow(draft.owner);
            }
        }
        return 1;
    }
}

bool adjustColors(HWND owner, ref Editor editor, Command adjustment)
{
    static immutable toneLayout = ToneDialog.build(Command.tone);
    static immutable hueLayout = ToneDialog.build(Command.hue);
    static immutable saturationLayout = ToneDialog.build(Command.saturation);
    const layout = adjustment == Command.hue ? hueLayout.words.ptr :
                   adjustment == Command.saturation ? saturationLayout.words.ptr : toneLayout.words.ptr;
    auto draft = ToneDialog.Draft(owner,&editor,editor.availableTone(),adjustment);
    if (!editor.beginPaintPreview()) return false;
    const result = DialogBoxIndirectParamW(GetModuleHandleW(null),
        cast(const(DLGTEMPLATE)*)layout,owner,&ToneDialog.respond,cast(LPARAM)&draft);
    const changed = editor.finishPaintPreview(result == IDOK);
    if (result == -1) error(owner,"Windows could not open the color adjustment."w);
    if (result == IDOK && !changed) error(owner,"Cannot apply the adjustment. The colors are unchanged."w);
    return true;
}

package struct LightingDialog
{
    enum preset = 710, field = 730, paint = 750, hint = 751, action = 760;
    enum wstring[7] names = ["Cel"w,"Skin"w,"Hair"w,"Cloth"w,"Leather"w,"Metal"w,"Contact"w];
    enum wstring[11] labels = ["Angle  0–359"w,"Split  36–68"w,"Feather  1–16"w,"Shadow"w,
        "Highlight"w,"Rim"w,"Bounce"w,"Texture"w,"Seed"w,"Link  0–99"w,"Grade  50 neutral"w];
    enum wstring[4] actions = ["Light"w,"Recolor link"w,"Bake"w,"Flat"w];
    struct Draft { HWND owner; Editor* editor; Lighting original; }

    static CanvasDialog build()
    {
        CanvasDialog d;
        d.begin("Light and material"w,296,288);
        d.control(d.label,0xffff,SS_LEFT,12,10,264,13,"Light travels clockwise from the right. Values are 0–100."w);
        foreach (i,name; names)
            d.control(d.button,cast(uint)(preset+i),BS_AUTORADIOBUTTON | (i ? 0 : WS_GROUP|WS_TABSTOP),
                cast(uint)(12+i%4*66),cast(uint)(30+i/4*17),65,14,name);
        foreach (i,name; labels)
        {
            const x = cast(uint)(12+i%2*135), y = cast(uint)(70+i/2*22);
            d.control(d.label,0xffff,SS_LEFT,x,y+3,81,14,name);
            d.control(d.edit,cast(uint)(field+i),WS_TABSTOP | ES_AUTOHSCROLL,x+84,y,40,16,""w);
        }
        d.control(d.label,0xffff,SS_LEFT,12,207,146,14,"Base hex (blank keeps each color)"w);
        d.control(d.edit,paint,WS_TABSTOP | ES_AUTOHSCROLL,162,204,106,16,""w);
        foreach (i,name; actions)
            d.control(d.button,cast(uint)(action+i),BS_AUTORADIOBUTTON | (i ? 0 : WS_GROUP|WS_TABSTOP),
                cast(uint)(12+i*66),229,65,14,name);
        d.control(d.label,hint,SS_LEFT,12,250,263,38,""w);
        d.control(d.button,IDOK,WS_TABSTOP | BS_DEFPUSHBUTTON,144,296,62,18,"&Apply"w);
        d.control(d.button,IDCANCEL,WS_TABSTOP,211,296,62,18,"Cancel"w);
        return d;
    }

    static extern(Windows) INT_PTR respond(HWND window, UINT msg, WPARAM wp, LPARAM lp) nothrow
    {
        const id = wp & 0xffff;
        if (msg == WM_CLOSE || (msg == WM_COMMAND && id == IDCANCEL))
        {
            EndDialog(window,0);
            return 1;
        }
        const apply = msg == WM_COMMAND && id == IDOK;
        if (msg == WM_INITDIALOG)
        {
            auto d = cast(Draft*)lp;
            if (d.owner) ToneDialog.place(window,d.owner);
            const material = d.original.material == Finish.none ? Finish.cel : d.original.material;
            CheckRadioButton(window,preset,preset+6,preset+material-1);
            CheckRadioButton(window,action,action+3,action);
            static foreach (i,f; lightFields)
                SetDlgItemInt(window,field+i,__traits(getMember,d.original,f),false);
            SetWindowLongPtrW(window,GWLP_USERDATA,lp);
        }
        else if (!apply && !(msg == WM_COMMAND && ((wp >> 16) == EN_CHANGE || (wp >> 16) == BN_CLICKED))) return 0;
        auto draft = cast(Draft*)GetWindowLongPtrW(window,GWLP_USERDATA);
        if (!draft) return 0;
        LightChange change;
        foreach (i; 0 .. 7) if (IsDlgButtonChecked(window,preset+i)==BST_CHECKED)
            change.recipe.material = cast(Finish)(i+1);
        foreach (i; 0 .. 4) if (IsDlgButtonChecked(window,action+i)==BST_CHECKED)
            change.operation = cast(LightOp)i;
        static foreach (i,f; lightFields)
            __traits(getMember,change.recipe,f) = BoundsDialog.value(window,field+i);
        wchar[16] input = void;
        const n = GetDlgItemTextW(window,paint,input.ptr,input.length);
        change.useColor = n != 0;
        if (n && !parseColorCode(input[0..n],change.recipe.base)) change.recipe.angle = -1;
        const valid = draft.editor.previewLight(change);
        if (apply && valid) { EndDialog(window,IDOK); return 1; }
        EnableWindow(GetDlgItem(window,IDOK),valid);
        const info = !change.recipe.valid() ? "Check numeric limits and use a six-digit base color."w :
            !valid && change.operation == LightOp.linked ? "Select every member of one link. Enter its ID and a new hex color."w :
            !valid ? "Use editable filled shapes outside masks. Bake and Flat need existing lighting."w :
            change.operation == LightOp.bake ? "Keep the visible gradient and remove lighting settings."w :
            change.operation == LightOp.flat ? "Restore the original base paint and remove lighting."w :
            change.operation == LightOp.linked ? "Update base color across this link. Keep individual lighting settings."w :
            "Preview replaces fill gradients. Link 0 is independent. Apply makes one drawing edit."w;
        SetDlgItemTextW(window,hint,info.ptr);
        if (draft.owner) { InvalidateRect(draft.owner,null,FALSE); UpdateWindow(draft.owner); }
        return 1;
    }
}

bool adjustLighting(HWND owner, ref Editor editor)
{
    static immutable layout = LightingDialog.build();
    if (!editor.beginPaintPreview()) return false;
    auto draft = LightingDialog.Draft(owner,&editor,editor.strokes[editor.selected].lighting);
    const result = DialogBoxIndirectParamW(GetModuleHandleW(null),
        cast(const(DLGTEMPLATE)*)layout.words.ptr,owner,&LightingDialog.respond,cast(LPARAM)&draft);
    const changed = editor.finishPaintPreview(result == IDOK);
    if (result == -1) error(owner,"Windows could not open the lighting panel."w);
    if (result == IDOK && !changed) error(owner,"Lighting could not be applied."w);
    return true;
}

package struct PartsDialog
{
    enum preset = 810, field = 830, hint = 850, operation = 860;
    enum wstring[7] names = ["Sleeve"w,"Seam"w,"Folds"w,"Pendant"w,"Hair"w,"Pin"w,"Instance"w];
    enum wstring[6] labels = ["Width  8–320"w,"Spacing  4–160"w,"Count  1–12"w,"Gravity / pin %"w,"Copy X"w,"Copy Y"w];
    enum string[6] fields = ["width","spacing","density","gravity","dx","dy"];
    enum wstring[5] actions = ["Create"w,"Refresh"w,"Local paint"w,"Inherit"w,"Detach"w];
    struct Draft { Component spec; PartAction action; }

    static CanvasDialog build()
    {
        CanvasDialog d;
        d.begin("Attached parts"w,230,300);
        d.control(d.label,0xffff,SS_LEFT,12,10,276,13,"Create on one curve, or update selected attached paths."w);
        foreach (i,name; names)
            d.control(d.button,cast(uint)(preset+i),BS_AUTORADIOBUTTON | (i ? 0 : WS_GROUP|WS_TABSTOP),
                cast(uint)(12+i%4*69),cast(uint)(30+i/4*17),68,14,name);
        foreach (i,name; labels)
        {
            const x = cast(uint)(12+i%2*141), y = cast(uint)(70+i/2*23);
            d.control(d.label,0xffff,SS_LEFT,x,y+3,79,14,name);
            d.control(d.edit,cast(uint)(field+i),WS_TABSTOP | ES_AUTOHSCROLL,x+79,y,52,16,""w);
        }
        foreach (i,name; actions)
            d.control(d.button,cast(uint)(operation+i),BS_AUTORADIOBUTTON | (i ? 0 : WS_GROUP|WS_TABSTOP),
                cast(uint)(12+i*56),146,56,14,name);
        d.control(d.label,hint,SS_LEFT,12,172,278,48,""w);
        d.control(d.button,IDOK,WS_TABSTOP | BS_DEFPUSHBUTTON,156,230,62,18,"&Apply"w);
        d.control(d.button,IDCANCEL,WS_TABSTOP,222,230,62,18,"Cancel"w);
        return d;
    }

    static extern(Windows) INT_PTR respond(HWND window, UINT msg, WPARAM wp, LPARAM lp) nothrow
    {
        const id = wp & 0xffff;
        if (msg == WM_CLOSE || (msg == WM_COMMAND && id == IDCANCEL))
        {
            EndDialog(window,0);
            return 1;
        }
        const apply = msg == WM_COMMAND && id == IDOK;
        if (msg == WM_INITDIALOG)
        {
            auto d = cast(Draft*)lp;
            const kind = d.spec.kind == Attachment.none ? Attachment.sleeve : d.spec.kind;
            CheckRadioButton(window,preset,preset+6,preset+kind-1);
            CheckRadioButton(window,operation,operation+4,operation+d.action);
            static foreach (i,f; fields) SetDlgItemInt(window,field+i,__traits(getMember,d.spec,f),true);
            SetWindowLongPtrW(window,GWLP_USERDATA,lp);
        }
        else if (!apply && !(msg == WM_COMMAND && ((wp >> 16) == EN_CHANGE || (wp >> 16) == BN_CLICKED))) return 0;
        auto draft = cast(Draft*)GetWindowLongPtrW(window,GWLP_USERDATA);
        if (!draft) return 0;
        foreach (i; 0 .. 7) if (IsDlgButtonChecked(window,preset+i)==BST_CHECKED)
            draft.spec.kind = cast(Attachment)(i+1);
        foreach (i; 0 .. 5) if (IsDlgButtonChecked(window,operation+i)==BST_CHECKED)
            draft.action = cast(PartAction)i;
        const create = draft.action == PartAction.create;
        bool valid = true;
        foreach (i; 0..7) EnableWindow(GetDlgItem(window,preset+i),create);
        static foreach (i,f; fields)
        {{
            const k = draft.spec.kind;
            const on = create && (i==0 ? k!=Attachment.instance : i==1 ? k==Attachment.seam :
                i==2 ? k==Attachment.folds || k==Attachment.hair : i==3 ? k==Attachment.pendant || k==Attachment.pin :
                k==Attachment.instance);
            EnableWindow(GetDlgItem(window,field+i),on);
            if (on)
            {
                wchar[16] input = void;
                const n = GetDlgItemTextW(window,field+i,input.ptr,input.length);
                const neg = n && input[0]=='-';
                const value = n<15 && n>neg ? pageNumber(input[neg..n]) : -1;
                enum int[6] low = [8,4,1,0,-8192,-8192], high = [320,160,12,100,8192,8192];
                const result = neg ? -value : value;
                if (value<0 || result<low[i] || result>high[i]) valid=false;
                else __traits(getMember,draft.spec,f) = result;
            }
        }}
        if (apply && valid) { EndDialog(window,IDOK); return 1; }
        EnableWindow(GetDlgItem(window,IDOK),valid);
        const info = !valid ? "Check the ranges. Gravity and pin position are 0–100. Copy offsets are signed pixels up to 8192."w :
            create ? "Create uses the selected curve as a guide. Instance takes any single path. New paths stay on the same layer."w :
            draft.action == PartAction.detach ? "Remove source links and keep the current artwork."w :
            draft.action == PartAction.local ? "Keep current paint during future refreshes."w :
            draft.action == PartAction.inherit ? "Refresh and replace local paint from the source."w :
            "Rebuild selected parts from their source. Manual geometry edits are replaced. Local paint is preserved."w;
        SetDlgItemTextW(window,hint,info.ptr);
        return 1;
    }
}

wstring attachedParts(HWND owner, ref Editor editor)
{
    if (editor.busy() || editor.plotting() || editor.selected < 0) return "Select a source or attached artwork"w;
    static immutable layout = PartsDialog.build();
    PartsDialog.Draft draft;
    const c = editor.strokes[editor.selected].component;
    if (c.kind != Attachment.none) { draft.spec = c; draft.action = PartAction.refresh; }
    const result = DialogBoxIndirectParamW(GetModuleHandleW(null),cast(const(DLGTEMPLATE)*)layout.words.ptr,
        owner,&PartsDialog.respond,cast(LPARAM)&draft);
    if (result != IDOK) return result==-1 ? "Cannot open the attachment controls"w : "Drawing unchanged"w;
    return editor.components(draft.action,draft.spec) ? "Attached parts updated   /   Ctrl + Z undoes changes"w :
        "Check source, locks, drawing limits and page edges"w;
}

private struct ReplaceDialog
{
    enum from = 520, to = 521, choose = 522, hint = 523, matches = 524, scopeLabel = 525;
    struct Draft { HWND owner; Editor* editor; Channel channel; uint source; uint* custom; }

    static CanvasDialog build()
    {
        CanvasDialog d;
        d.begin("Replace color in selection"w,136);
        d.control(d.label,scopeLabel,SS_LEFT,12,10,208,15,""w);
        d.control(d.label,0xffff,SS_LEFT,12,33,48,13,"&Find"w);
        d.control(d.edit,from,WS_TABSTOP | ES_AUTOHSCROLL,62,30,83,17,""w);
        d.control(d.label,0xffff,SS_LEFT,12,56,48,13,"&With"w);
        d.control(d.edit,to,WS_TABSTOP | ES_AUTOHSCROLL,62,53,83,17,""w);
        d.control(d.button,choose,WS_TABSTOP,151,53,68,17,"&Choose…"w);
        d.control(d.label,0xffff,SS_LEFT,12,79,100,14,"Matching objects"w);
        d.control(d.label,matches,SS_RIGHT,148,79,70,14,""w);
        d.control(d.label,hint,SS_LEFT,12,99,208,32,""w);
        d.control(d.button,IDOK,WS_TABSTOP | BS_DEFPUSHBUTTON,91,136,62,18,"&Replace"w);
        d.control(d.button,IDCANCEL,WS_TABSTOP,157,136,62,18,"Cancel"w);
        return d;
    }

    static bool read(HWND window, int control, out uint value) nothrow
    {
        // Keep one spare character so a longer pasted string cannot pass
        // validation as a truncated six-digit color.
        wchar[9] text;
        const n = GetDlgItemTextW(window,control,text.ptr,cast(int)text.length);
        return parseColorCode(text[0..n],value);
    }

    static extern(Windows) INT_PTR respond(HWND window, UINT msg, WPARAM wp, LPARAM lp) nothrow
    {
        const id = wp & 0xffff;
        if (msg == WM_CLOSE || (msg == WM_COMMAND && id == IDCANCEL))
        {
            EndDialog(window,0);
            return 1;
        }
        const apply = msg == WM_COMMAND && id == IDOK;
        if (msg == WM_INITDIALOG)
        {
            auto initial = cast(Draft*)lp;
            ToneDialog.place(window,initial.owner);
            SetDlgItemTextW(window,scopeLabel,initial.channel == Channel.fill ?
                "Selected fills and gradient stops"w.ptr : "Selected strokes"w.ptr);
            const code = colorCode(initial.source);
            SetDlgItemTextW(window,from,code.ptr);
            SetDlgItemTextW(window,to,code.ptr);
            SetWindowLongPtrW(window,GWLP_USERDATA,lp);
        }
        else if (!apply && !(msg == WM_COMMAND &&
            (((id == from || id == to) && (wp >> 16) == EN_CHANGE) ||
             (id == choose && (wp >> 16) == BN_CLICKED)))) return 0;
        auto draft = cast(Draft*)GetWindowLongPtrW(window,GWLP_USERDATA);
        if (!draft) return 0;
        uint source, target;
        const found = read(window,from,source);
        const ready = read(window,to,target);
        if (msg == WM_COMMAND && id == choose)
        {
            const start = ready ? target : found ? source : draft.source;
            auto request = CHOOSECOLORW(CHOOSECOLORW.sizeof,window,null,swapRedBlue(start),
                draft.custom,CC_FULLOPEN | CC_RGBINIT | CC_ANYCOLOR,0,null,null);
            if (ChooseColorW(&request))
            {
                const code = colorCode(swapRedBlue(request.rgbResult));
                SetDlgItemTextW(window,to,code.ptr);
            }
            return 1;
        }
        const valid = found && ready && source != target;
        const count = draft.editor.previewReplacement(valid ?
            ColorReplacement(draft.channel,source,target) : ColorReplacement.init);
        if (apply && count) { EndDialog(window,IDOK); return 1; }
        EnableWindow(GetDlgItem(window,IDOK),count != 0);
        if (valid) SetDlgItemInt(window,matches,count,false);
        else SetDlgItemTextW(window,matches,"—"w.ptr);
        const message = !found || !ready ? "Enter six hex digits, for example #AACCFF."w :
            !valid ? "Choose a new color or type its hex code."w :
            !count ? "No selected object uses that color in this channel."w :
            "Previewing on the canvas. Opacity stays the same. Replace creates one Undo step."w;
        SetDlgItemTextW(window,hint,message.ptr);
        InvalidateRect(draft.owner,null,FALSE);
        UpdateWindow(draft.owner);
        if (msg == WM_INITDIALOG)
        {
            SetFocus(GetDlgItem(window,to));
            SendDlgItemMessageW(window,to,EM_SETSEL,0,-1);
            return 0;
        }
        return 1;
    }
}

bool replacePaint(HWND owner, ref Editor editor, Channel channel, uint source, uint* custom)
{
    static immutable layout = ReplaceDialog.build();
    auto draft = ReplaceDialog.Draft(owner,&editor,channel,source,custom);
    if (!editor.beginPaintPreview()) return false;
    const result = DialogBoxIndirectParamW(GetModuleHandleW(null),
        cast(const(DLGTEMPLATE)*)layout.words.ptr,owner,&ReplaceDialog.respond,cast(LPARAM)&draft);
    const changed = editor.finishPaintPreview(result == IDOK);
    if (result == -1) error(owner,"Windows could not open Replace color."w);
    if (result == IDOK && !changed) error(owner,"Cannot replace the color. The drawing is unchanged."w);
    return true;
}

private struct ScaleDialog
{
    enum height = 530, first = 531, hint = 535;
    struct Draft { PlaneScale scale; Landmarks marks; }

    static CanvasDialog build()
    {
        CanvasDialog d;
        d.begin("3D reference height"w,182);
        d.control(d.label,0xffff,SS_LEFT,12,10,208,26,
            "Measure from the ground to the crown. The exported planes use meters."w);
        d.control(d.label,0xffff,SS_LEFT,12,42,112,13,"Figure &height (mm)"w);
        d.control(d.edit,height,WS_TABSTOP | ES_AUTOHSCROLL,127,39,92,17,""w);
        d.control(d.label,0xffff,SS_LEFT,12,66,208,13,"Height above ground (mm)"w);
        foreach (i,name; ["Shoulders"w,"Waist"w,"Hips"w,"Knees"w])
        {
            const y = 84+cast(uint)i*16;
            d.control(d.label,0xffff,SS_LEFT,20,y,100,14,name);
            d.control(d.label,first+cast(uint)i,SS_RIGHT,124,y,90,14,""w);
        }
        d.control(d.label,hint,SS_LEFT,12,150,207,27,""w);
        d.control(d.button,IDOK,WS_TABSTOP | BS_DEFPUSHBUTTON,91,182,62,18,"&Next…"w);
        d.control(d.button,IDCANCEL,WS_TABSTOP,157,182,62,18,"Cancel"w);
        return d;
    }

    static void level(HWND window, int id, uint value) nothrow
    {
        wchar[14] text = 0;
        size_t i = text.length-1;
        text[--i] = cast(wchar)('0'+value%10);
        text[--i] = cast(wchar)('0'+value/10%10);
        text[--i] = '.';
        value /= 100;
        do
        {
            text[--i] = cast(wchar)('0'+value%10);
            value /= 10;
        } while (value);
        SetDlgItemTextW(window,id,text.ptr+i);
    }

    static extern(Windows) INT_PTR respond(HWND window, UINT msg, WPARAM wp, LPARAM lp) nothrow
    {
        const id = wp & 0xffff;
        if (msg == WM_CLOSE || (msg == WM_COMMAND && id == IDCANCEL))
        {
            EndDialog(window,0);
            return 1;
        }
        const apply = msg == WM_COMMAND && id == IDOK;
        if (msg == WM_INITDIALOG)
        {
            auto initial = cast(Draft*)lp;
            SetDlgItemInt(window,height,initial.scale.millimeters,false);
            SetWindowLongPtrW(window,GWLP_USERDATA,lp);
        }
        else if (!apply && !(msg == WM_COMMAND && id == height && (wp >> 16) == EN_CHANGE)) return 0;
        auto draft = cast(Draft*)GetWindowLongPtrW(window,GWLP_USERDATA);
        if (!draft) return 0;
        wchar[8] input;
        const n = GetDlgItemTextW(window,height,input.ptr,input.length);
        const scale = PlaneScale.parse(input[0..n]);
        if (apply && scale.valid())
        {
            draft.scale = scale;
            EndDialog(window,IDOK);
            return 1;
        }
        foreach (i, percent; draft.marks.percent)
        {
            const field = first+cast(int)i;
            if (scale.valid()) level(window,field,scale.hundredths(percent));
            else SetDlgItemTextW(window,field,"—"w.ptr);
        }
        EnableWindow(GetDlgItem(window,IDOK),scale.valid());
        SetDlgItemTextW(window,hint,scale.valid() ?
            "The ZIP includes separate 3D landmark lines."w.ptr :
            "Enter a whole number from 1 to 999999."w.ptr);
        return 1;
    }

    static bool chooseHeight(HWND owner, ref PlaneScale scale, Landmarks marks)
    {
        static immutable layout = build();
        auto draft = Draft(scale,marks);
        const result = DialogBoxIndirectParamW(GetModuleHandleW(null),
            cast(const(DLGTEMPLATE)*)layout.words.ptr,owner,&respond,cast(LPARAM)&draft);
        if (result == -1) error(owner,"Windows could not open 3D reference height."w);
        if (result != IDOK || !draft.scale.valid()) return false;
        scale = draft.scale;
        return true;
    }
}

// Resolve the eligible rows once while opening the modal dialog. Keep
// layer IDs separate from the text displayed in the drop-down lists.
package struct ExpressionDialog
{
    enum first = 580;
    enum compare = first + 2*maxVariantFolders;
    enum previous = compare+1, next = compare+2, pageLabel = compare+3;
    enum pageSize = 8;
    static assert(maxVariantFolders <= 9*pageSize);
    bool allowCompare;

    const(wchar)[] finish(INT_PTR result, ref Editor e, out VariantPreset proposal) const
    {
        if (result == -1) return "Windows could not open Combine variants"w;
        if (result == compare && allowCompare && selected)
        {
            proposal.count = selected;
            proposal.ids[0..proposal.count] = choices[0..selected];
            return null;
        }
        if (result != IDOK || !selected) return null;
        const status = e.setVariants(choices[0..selected]);
        if (status == Placement.ready) return "Variants combined   /   Ctrl + Z to undo"w;
        if (status == Placement.unchanged) return "These variants are already visible"w;
        return "Could not combine variants   /   Check the folders and locks"w;
    }

    struct Row
    {
        ObjectName title;
        int start, count, pick;
    }

    // Each base belongs to a single folder. Share one pool across all pages.
    ObjectName[maxLayers] names;
    uint[maxLayers] ids;
    Row[maxVariantFolders] rows;
    int count, selected, offset;
    uint[maxVariantFolders] choices;

    void collect(ref const Editor e)
    {
        count = selected = offset = 0;
        int used;
        const stack = &e.layers;
        foreach_reverse (i; 0 .. stack.count)
        {
            if (!stack.rows[i].folder[0] || stack.folderBottom(i) != i) continue;
            const status = stack.variantStatus(stack.rows[i].id,e.strokes[0..e.count]);
            if (status != Placement.ready && status != Placement.unchanged) continue;
            auto row = &rows[count++];
            *row = Row(stack.rows[i].folder,used);
            foreach_reverse (j; i .. stack.folderTop(i)+1)
            {
                if (stack.rows[j].clipped || stack.rows[j].mask != Mask.none) continue;
                ids[used] = stack.rows[j].id;
                names[used++] = stack.rows[j].name;
                ++row.count;
            }
        }
    }

    static CanvasDialog build(int n, bool canCompare)
    {
        CanvasDialog d;
        const paged = n > pageSize;
        if (paged) n = pageSize;
        const bottom = cast(uint)(46+24*n+(paged ? 24 : 0));
        d.begin("Combine variants"w,bottom,326);
        d.control(d.label,0xffff,SS_LEFT,12,10,302,24,
            canCompare ? "Choose one layer per folder. Keep current leaves a folder out. Compare shows the result beside your drawing."w :
                         "Keep current leaves a folder out. To compare, close any open comparison and leave room for both panes."w);
        foreach (i; 0 .. n)
        {
            const y = 38+cast(uint)i*24;
            d.control(d.label,first+maxVariantFolders+i,SS_LEFT | SS_NOPREFIX | SS_ENDELLIPSIS,
                      12,y+2,126,14,""w);
            d.control(0x85,first+i,WS_TABSTOP | WS_VSCROLL | CBS_DROPDOWNLIST | CBS_HASSTRINGS,
                      144,y,170,115,""w);
        }
        if (paged)
        {
            d.control(d.button,previous,WS_TABSTOP,12,bottom-26,68,18,"&Previous"w);
            d.control(d.label,pageLabel,SS_CENTER,88,bottom-23,150,14,""w);
            d.control(d.button,next,WS_TABSTOP,246,bottom-26,68,18,"&Next"w);
        }
        d.control(d.button,compare,WS_TABSTOP,120,bottom,62,18,"&Compare"w);
        d.control(d.button,IDOK,WS_TABSTOP | BS_DEFPUSHBUTTON,186,bottom,62,18,"&Apply"w);
        d.control(d.button,IDCANCEL,WS_TABSTOP,252,bottom,62,18,"Cancel"w);
        return d;
    }

    static extern(Windows) INT_PTR respond(HWND window, UINT msg, WPARAM wp, LPARAM lp) nothrow
    {
        const id = wp & 0xffff;
        if (msg == WM_CLOSE || (msg == WM_COMMAND && id == IDCANCEL))
        {
            EndDialog(window,0);
            return 1;
        }
        const apply = msg == WM_COMMAND && id == IDOK;
        const review = msg == WM_COMMAND && id == compare;
        const turn = msg == WM_COMMAND && (id == previous || id == next);
        if (msg == WM_INITDIALOG) SetWindowLongPtrW(window,GWLP_USERDATA,lp);
        else if (!apply && !review && !turn && !(msg == WM_COMMAND && (wp >> 16) == CBN_SELCHANGE)) return 0;
        auto draft = cast(ExpressionDialog*)GetWindowLongPtrW(window,GWLP_USERDATA);
        if (!draft) return 0;
        if (msg != WM_INITDIALOG)
        {
            foreach (i; 0 .. pageSize)
            {
                if (draft.offset+i >= draft.count) break;
                auto row = &draft.rows[draft.offset+i];
                const k = SendDlgItemMessageW(window,first+i,CB_GETCURSEL,0,0);
                row.pick = k > 0 && k <= row.count ? cast(int)k : 0;
            }
        }
        if (turn)
        {
            const target = draft.offset + (id == next ? pageSize : -pageSize);
            if (target < 0 || target >= draft.count) return 1;
            draft.offset = target;
        }
        if (msg == WM_INITDIALOG || turn)
        {
            if (draft.count > pageSize)
            {
                wchar[12] caption = "Page 1 of 1\0"w;
                caption[5] += draft.offset/pageSize;
                caption[10] += (draft.count-1)/pageSize;
                SetDlgItemTextW(window,pageLabel,caption.ptr);
                EnableWindow(GetDlgItem(window,previous),draft.offset > 0);
                EnableWindow(GetDlgItem(window,next),draft.offset+pageSize < draft.count);
            }
            foreach (i; 0 .. pageSize)
            {
                auto box = GetDlgItem(window,first+i);
                if (!box) break;
                const visible = draft.offset+i < draft.count;
                ShowWindow(GetDlgItem(window,first+maxVariantFolders+i),visible ? SW_SHOWNA : SW_HIDE);
                ShowWindow(box,visible ? SW_SHOWNA : SW_HIDE);
                SendMessageW(box,CB_RESETCONTENT,0,0);
                if (!visible) continue;
                auto row = &draft.rows[draft.offset+i];
                SetDlgItemTextW(window,first+maxVariantFolders+i,row.title.ptr);
                SendMessageW(box,CB_ADDSTRING,0,cast(LPARAM)"Keep current"w.ptr);
                foreach (ref name; draft.names[row.start..row.start+row.count])
                    SendMessageW(box,CB_ADDSTRING,0,cast(LPARAM)name.ptr);
                if (SendMessageW(box,CB_GETCOUNT,0,0) != row.count+1)
                {
                    EndDialog(window,-1);
                    return 1;
                }
                SendMessageW(box,CB_SETDROPPEDWIDTH,440,0);
                SendMessageW(box,CB_SETCURSEL,row.pick,0);
            }
            if (turn) SendMessageW(window,WM_NEXTDLGCTL,cast(WPARAM)GetDlgItem(window,first),1);
        }
        draft.selected = 0;
        foreach (ref row; draft.rows[0..draft.count])
            if (row.pick) draft.choices[draft.selected++] = draft.ids[row.start+row.pick-1];
        EnableWindow(GetDlgItem(window,IDOK),draft.selected != 0);
        EnableWindow(GetDlgItem(window,compare),draft.allowCompare && draft.selected != 0);
        if (draft.selected && (apply || (review && draft.allowCompare))) EndDialog(window,id);
        return 1;
    }
}

const(wchar)[] combineVariants(HWND owner, ref Editor e, bool canCompare, out VariantPreset proposal)
{
    ExpressionDialog draft;
    draft.allowCompare = canCompare;
    draft.collect(e);
    if (!draft.count) return "Choose a folder with at least two unlocked variants"w;
    auto layout = ExpressionDialog.build(draft.count,canCompare);
    const result = DialogBoxIndirectParamW(GetModuleHandleW(null),cast(const(DLGTEMPLATE)*)layout.words.ptr,
        owner,&ExpressionDialog.respond,cast(LPARAM)&draft);
    return draft.finish(result,e,proposal);
}

private struct LandmarkDialog(Marks)
{
    enum face = is(Marks == FaceGuides);
    enum buttons = 163;
    enum first = 411, hint = 415, reset = 416;
    static CanvasDialog build()
    {
        CanvasDialog d;
        d.begin(face ? "Face levels"w : "Landmark heights"w,buttons);
        d.control(d.label,0xffff,SS_LEFT,12,10,208,24,face ?
            "Heights run from crown to chin. Front spacing sets the gap between the two eye centers."w :
            "Measure down from the top of the figure (0%) to the ground (100%). All views share these lines."w);
        static if (face) enum fields = ["&Eyes (%)"w,"&Nose (%)"w,"&Mouth (%)"w,"Front &spacing (%)"w];
        else enum fields = ["&Shoulders (%)"w,"&Waist (%)"w,"&Hips (%)"w,"&Knees (%)"w];
        foreach (i,name; fields)
        {
            const y = 39+cast(uint)i*22;
            d.control(d.label,0xffff,SS_LEFT,12,y+2,112,13,name);
            d.control(d.edit,first+cast(uint)i,WS_TABSTOP | ES_AUTOHSCROLL,127,y,92,16,""w);
        }
        d.control(d.label,hint,SS_LEFT,12,buttons-35,208,30,""w);
        d.control(d.button,reset,WS_TABSTOP,12,buttons,62,18,"&Defaults"w);
        d.control(d.button,IDOK,WS_TABSTOP | BS_DEFPUSHBUTTON,91,buttons,62,18,"&Apply"w);
        d.control(d.button,IDCANCEL,WS_TABSTOP,157,buttons,62,18,"Cancel"w);
        return d;
    }

    static extern(Windows) INT_PTR respond(HWND window, UINT msg, WPARAM wp, LPARAM lp) nothrow
    {
        const id = wp & 0xffff;
        if (msg == WM_CLOSE || (msg == WM_COMMAND && id == IDCANCEL))
        {
            EndDialog(window,0);
            return 1;
        }
        const apply = msg == WM_COMMAND && id == IDOK;
        if (msg == WM_INITDIALOG || (msg == WM_COMMAND && id == reset))
        {
            const initial = msg == WM_INITDIALOG ? *cast(const(Marks)*)lp : Marks.init;
            foreach (i,p; initial.percent) SetDlgItemInt(window,first+cast(int)i,p,false);
            static if (face) SetDlgItemInt(window,first+Marks.count,initial.spacing,false);
            if (msg == WM_INITDIALOG) SetWindowLongPtrW(window,GWLP_USERDATA,lp);
        }
        else if (!apply && !(msg == WM_COMMAND && id >= first && id < hint && (wp >> 16) == EN_CHANGE))
            return 0;
        auto draft = cast(Marks*)GetWindowLongPtrW(window,GWLP_USERDATA);
        if (!draft) return 0;
        Marks request;
        bool range;
        foreach (i, ref p; request.percent)
        {
            p = BoundsDialog.value(window,first+cast(int)i);
            if (p < 1 || p > 99) range = true;
        }
        static if (face)
        {
            request.spacing = BoundsDialog.value(window,first+Marks.count);
            if (request.spacing < 1 || request.spacing > 99) range = true;
        }
        if (apply && request.valid())
        {
            *draft = request;
            EndDialog(window,IDOK);
        }
        else
        {
            EnableWindow(GetDlgItem(window,IDOK),request.valid());
            const message = range ? "Enter a whole percentage from 1 to 99 for each line."w :
                !request.valid() ? "Each height must be greater than the one above it."w :
                face ? "Spacing is a percentage of the eye line. Apply to show both marks in Front."w :
                "Apply to show the landmarks. You can also drag their labels beside the page."w;
            SetDlgItemTextW(window,hint,message.ptr);
        }
        return 1;
    }
}

bool chooseLandmarks(Marks)(HWND owner, ref Marks marks)
{
    alias Dialog = LandmarkDialog!Marks;
    static immutable layout = Dialog.build();
    auto draft = marks;
    const result = DialogBoxIndirectParamW(GetModuleHandleW(null),
        cast(const(DLGTEMPLATE)*)layout.words.ptr,owner,&Dialog.respond,cast(LPARAM)&draft);
    if (result == -1) error(owner,"Windows could not open the guide settings."w);
    if (result != IDOK || !draft.valid()) return false;
    marks = draft;
    return true;
}

private struct FigureDialog
{
    enum columns = 401, heads = 402, margin = 403, subdivisions = 404, hint = 405;
    static CanvasDialog build()
    {
        CanvasDialog d;
        d.begin("Figure guides"w,163);
        d.control(d.label,0xffff,SS_LEFT,12,10,208,24,
            "Line up drawings on the same page. Each column uses the same height marks."w);
        enum fields = ["View &columns"w,"Height in &heads"w,"Top and bottom &margin (%)"w];
        foreach (i,name; fields)
        {
            const y = 39+cast(uint)i*22;
            d.control(d.label,0xffff,SS_LEFT,12,y+2,130,13,name);
            d.control(d.edit,columns+cast(uint)i,WS_TABSTOP | ES_AUTOHSCROLL,148,y,71,16,""w);
        }
        d.control(d.button,subdivisions,WS_TABSTOP | BS_AUTOCHECKBOX,12,106,208,14,
            "Show half-head &divisions"w);
        d.control(d.label,hint,SS_LEFT,12,128,208,31,""w);
        d.control(d.button,IDOK,WS_TABSTOP | BS_DEFPUSHBUTTON,91,163,62,18,"&Apply"w);
        d.control(d.button,IDCANCEL,WS_TABSTOP,157,163,62,18,"Cancel"w);
        return d;
    }

    static extern(Windows) INT_PTR respond(HWND window, UINT msg, WPARAM wp, LPARAM lp) nothrow
    {
        const id = wp & 0xffff;
        if (msg == WM_CLOSE || (msg == WM_COMMAND && id == IDCANCEL))
        {
            EndDialog(window,0);
            return 1;
        }
        const apply = msg == WM_COMMAND && id == IDOK;
        if (msg == WM_INITDIALOG)
        {
            const g = cast(const(FigureGuides)*)lp;
            SetDlgItemInt(window,columns,g.columns,false);
            SetDlgItemInt(window,margin,g.margin,false);
            wchar[6] text;
            int k;
            const whole = g.halves/2;
            if (whole >= 10) text[k++] = '1';
            text[k++] = cast(wchar)('0'+whole%10);
            if (g.halves%2) { text[k++] = '.'; text[k++] = '5'; }
            text[k] = 0;
            SetDlgItemTextW(window,heads,text.ptr);
            CheckDlgButton(window,subdivisions,g.subdivisions ? BST_CHECKED : BST_UNCHECKED);
            SetWindowLongPtrW(window,GWLP_USERDATA,lp);
        }
        else if (!apply && !(msg == WM_COMMAND && id >= columns && id <= margin && (wp >> 16) == EN_CHANGE))
            return 0;
        auto draft = cast(FigureGuides*)GetWindowLongPtrW(window,GWLP_USERDATA);
        if (!draft) return 0;
        wchar[16] input = void;
        const n = GetDlgItemTextW(window,heads,input.ptr,input.length);
        const g = FigureGuides(BoundsDialog.value(window,columns),
            n == input.length-1 ? 0 : FigureGuides.readHeight(input[0..n]),
            BoundsDialog.value(window,margin),IsDlgButtonChecked(window,subdivisions) == BST_CHECKED);
        if (apply && g.valid())
        {
            *draft = g;
            EndDialog(window,IDOK);
        }
        else
        {
            EnableWindow(GetDlgItem(window,IDOK),g.valid());
            const message = g.columns < 1 || g.columns > 4 ? "Enter 1 to 4 columns for front, side, back and three-quarter views."w :
                !g.halves ? "Use 2 to 12 heads in whole or half steps, such as 7.5."w :
                !g.valid() ? "Enter a whole percentage from 0 to 25 for each margin."w :
                "Choose 1–4 views, 2–12 heads in half steps and 0–25% margins. F7 hides the guides."w;
            SetDlgItemTextW(window,hint,message.ptr);
        }
        return 1;
    }
}

bool chooseFigures(HWND owner, ref FigureGuides guides)
{
    static immutable layout = FigureDialog.build();
    auto draft = guides;
    const result = DialogBoxIndirectParamW(GetModuleHandleW(null),
        cast(const(DLGTEMPLATE)*)layout.words.ptr,owner,&FigureDialog.respond,cast(LPARAM)&draft);
    if (result == -1) error(owner,"Windows could not open Figure guides."w);
    if (result != IDOK || !draft.valid()) return false;
    guides = draft;
    return true;
}

package struct PointDialog
{
    enum xEdit = 620, yEdit = 621, hint = 622, left = 623, right = 624, up = 625, down = 626;
    enum independent = 627, aligned = 628, mirrored = 629;
    HWND owner;
    Editor* editor;
    Point original;
    PointKind kind;
    bool partners;
    bool valid, updating;
    Point current;

    static CanvasDialog build(PointKind kind = PointKind.anchor, bool partners = false)
    {
        CanvasDialog d;
        const bottom = partners ? 201 : 145;
        d.begin(kind == PointKind.anchor ? "Position anchor"w :
                kind == PointKind.incoming ? "Position incoming handle"w : "Position outgoing handle"w,bottom);
        d.control(d.label,0xffff,SS_LEFT,12,10,207,14,"Drawing pixels from the top left of the page."w);
        d.control(d.label,0xffff,SS_LEFT,12,30,98,12,"&X (horizontal)"w);
        d.control(d.edit,xEdit,WS_TABSTOP | ES_AUTOHSCROLL,12,44,98,17,""w);
        d.control(d.label,0xffff,SS_LEFT,121,30,98,12,"&Y (vertical)"w);
        d.control(d.edit,yEdit,WS_TABSTOP | ES_AUTOHSCROLL,121,44,98,17,""w);
        d.control(d.button,left,WS_TABSTOP,12,66,47,18,"&Left 1"w);
        d.control(d.button,right,WS_TABSTOP,63,66,47,18,"&Right 1"w);
        d.control(d.button,up,WS_TABSTOP,121,66,47,18,"&Up 1"w);
        d.control(d.button,down,WS_TABSTOP,172,66,47,18,"&Down 1"w);
        if (partners)
        {
            d.control(d.button,independent,WS_GROUP | WS_TABSTOP | BS_AUTORADIOBUTTON,12,93,207,14,"Leave the &other handle in place"w);
            d.control(d.button,aligned,BS_AUTORADIOBUTTON,12,111,207,14,"Align and &keep the other length"w);
            d.control(d.button,mirrored,BS_AUTORADIOBUTTON,12,129,207,14,"&Mirror direction and length"w);
        }
        d.control(d.label,hint,WS_GROUP | SS_LEFT,12,bottom-50,207,41,""w);
        d.control(d.button,IDOK,WS_TABSTOP | BS_DEFPUSHBUTTON,91,bottom,62,18,"&Apply"w);
        d.control(d.button,IDCANCEL,WS_TABSTOP,157,bottom,62,18,"Cancel"w);
        return d;
    }

    // Display six decimal places at most. Keep full precision in the draft
    // when the other axis is edited or the artist nudges by one pixel.
    static void display(HWND window, int id, double value) nothrow
    {
        const negative = value < 0;
        auto n = cast(long)((negative ? -value : value)*1_000_000+0.5);
        wchar[24] buf = 0;
        int pos = 23;
        if (n%1_000_000)
        {
            foreach (i; 0 .. 6)
            {
                if (pos != 23 || n%10) buf[--pos] = cast(wchar)('0'+n%10);
                n /= 10;
            }
            buf[--pos] = '.';
        }
        else n /= 1_000_000;
        do
        {
            buf[--pos] = cast(wchar)('0'+n%10);
            n /= 10;
        } while (n);
        if (negative) buf[--pos] = '-';
        SetDlgItemTextW(window,id,buf.ptr+pos);
    }

    static double value(HWND window, int id) nothrow
    {
        wchar[24] buf = void;
        const n = GetDlgItemTextW(window,id,buf.ptr,buf.length);
        if (!n || n >= buf.length-1) return double.nan;
        const negative = buf[0] == '-';
        bool dot, seen;
        long digits;
        int unit = 1;
        foreach (c; buf[negative ? 1 : 0 .. n])
        {
            if (c == '.' && !dot) { dot = true; continue; }
            if (c < '0' || c > '9' || unit >= 1_000_000) return double.nan;
            if (dot) unit *= 10;
            digits = digits*10+(c-'0');
            if (digits > 100_000_000L*unit) return double.nan;
            seen = true;
        }
        return seen ? cast(double)(negative ? -digits : digits)/unit : double.nan;
    }

    void update(HWND window, int id) nothrow
    {
        if (updating) return;
        updating = true;
        scope(exit) updating = false;
        const page = editor.layers.page;
        const handle = kind != PointKind.anchor;
        const low = handle ? -1e8 : 0.0;
        const highX = handle ? 1e8 : page.width;
        const highY = handle ? 1e8 : page.height;
        if (id == xEdit) current.x = value(window,xEdit);
        if (id == yEdit) current.y = value(window,yEdit);
        if (id >= left && id <= down)
        {
            const horizontal = id == left || id == right;
            auto p = horizontal ? &current.x : &current.y;
            const next = *p + (id == left || id == up ? -1 : 1);
            if (!(next >= low && next <= (horizontal ? highX : highY))) return;
            *p = next;
            display(window,horizontal ? xEdit : yEdit,next);
        }
        const link = !partners ? HandleLink.independent :
            IsDlgButtonChecked(window,aligned) == BST_CHECKED ? HandleLink.aligned :
            IsDlgButtonChecked(window,mirrored) == BST_CHECKED ? HandleLink.mirrored : HandleLink.independent;
        const status = editor.previewPoint(current,link);
        valid = status == AlignResult.moved;
        EnableWindow(GetDlgItem(window,IDOK),valid);
        EnableWindow(GetDlgItem(window,left),current.x >= low+1 && current.x <= highX);
        EnableWindow(GetDlgItem(window,right),current.x >= low && current.x <= highX-1);
        EnableWindow(GetDlgItem(window,up),current.y >= low+1 && current.y <= highY);
        EnableWindow(GetDlgItem(window,down),current.y >= low && current.y <= highY-1);
        const info = valid ? (handle ? "Previewing the bend. The anchor stays fixed. Apply creates one Undo step."w :
            "Previewing the anchor and its handles. Apply creates one Undo step."w) :
            status == AlignResult.unchanged ? "Type a coordinate or move one pixel at a time. Smaller Y moves the anchor up."w :
            handle && link == HandleLink.aligned ? "Check both coordinates. Alignment needs a handle away from its anchor."w :
            handle ? "Check both handle positions. Use up to six decimal places. Negative values are allowed."w :
            "Use page coordinates with up to six decimal places. Keep both handles within limits."w;
        SetDlgItemTextW(window,hint,info.ptr);
        if (owner)
        {
            InvalidateRect(owner,null,FALSE);
            UpdateWindow(owner);
        }
    }

    static extern(Windows) INT_PTR respond(HWND window, UINT msg, WPARAM wp, LPARAM lp) nothrow
    {
        const id = cast(int)(wp & 0xffff);
        if (msg == WM_INITDIALOG)
        {
            auto d = cast(PointDialog*)lp;
            if (d.owner) ToneDialog.place(window,d.owner);
            d.current = d.original;
            if (d.partners) CheckRadioButton(window,independent,mirrored,independent);
            display(window,xEdit,d.current.x);
            display(window,yEdit,d.current.y);
            SetWindowLongPtrW(window,GWLP_USERDATA,lp);
            d.update(window,0);
            SetFocus(GetDlgItem(window,xEdit));
            SendDlgItemMessageW(window,xEdit,EM_SETSEL,0,-1);
            return 0;
        }
        if (msg == WM_CLOSE || (msg == WM_COMMAND && id == IDCANCEL))
        {
            EndDialog(window,0);
            return 1;
        }
        if (msg != WM_COMMAND) return 0;
        auto d = cast(PointDialog*)GetWindowLongPtrW(window,GWLP_USERDATA);
        if (!d || d.updating) return 0;
        if (((id == xEdit || id == yEdit) && (wp >> 16) == EN_CHANGE) ||
            (id >= left && id <= mirrored && (wp >> 16) == BN_CLICKED)) d.update(window,id);
        else if (id == IDOK && d.valid) EndDialog(window,IDOK);
        else return 0;
        return 1;
    }
}

wstring editPointPosition(HWND owner, ref Editor editor, int index, PointKind kind)
{
    Point start;
    if (!editor.beginPointPreview(index,start,kind)) return "Choose one editable point"w;
    static immutable anchorLayout = PointDialog.build();
    static immutable inLayout = PointDialog.build(PointKind.incoming);
    static immutable outLayout = PointDialog.build(PointKind.outgoing);
    static immutable pairedIn = PointDialog.build(PointKind.incoming,true);
    static immutable pairedOut = PointDialog.build(PointKind.outgoing,true);
    const partners = kind != PointKind.anchor && editor.strokes[editor.selected].closed();
    const layout = kind == PointKind.anchor ? &anchorLayout :
        kind == PointKind.incoming ? (partners ? &pairedIn : &inLayout) : (partners ? &pairedOut : &outLayout);
    auto draft = PointDialog(owner,&editor,start,kind,partners);
    const result = DialogBoxIndirectParamW(GetModuleHandleW(null),
        cast(const(DLGTEMPLATE)*)layout.words.ptr,owner,&PointDialog.respond,cast(LPARAM)&draft);
    if (editor.finishPointPreview(result == IDOK && draft.valid))
        return kind == PointKind.anchor ? "Anchor moved   /   Ctrl + Z to undo"w : "Handle moved   /   Ctrl + Z to undo"w;
    return result == -1 ? "Windows could not open the position dialog"w : "Point unchanged"w;
}

package struct PositionDialog
{
    enum x = 660, y = 661, width = 662, height = 663, center = 664, hint = 665;
    HWND owner;
    Editor* editor;
    Bounds box;
    Point offset;
    bool updating, valid;

    static CanvasDialog build()
    {
        CanvasDialog d;
        d.begin("Measurements and position"w,173);
        d.control(d.label,0xffff,SS_LEFT,12,9,207,14,"Path bounds in pixels, excluding stroke width."w);
        d.control(d.label,0xffff,SS_LEFT,12,30,98,12,"Width"w);
        d.control(d.edit,width,ES_READONLY | ES_AUTOHSCROLL,12,43,98,17,""w);
        d.control(d.label,0xffff,SS_LEFT,121,30,98,12,"Height"w);
        d.control(d.edit,height,ES_READONLY | ES_AUTOHSCROLL,121,43,98,17,""w);
        d.control(d.label,0xffff,SS_LEFT,12,68,98,12,"&X (horizontal)"w);
        d.control(d.edit,x,WS_TABSTOP | ES_AUTOHSCROLL,12,81,98,17,""w);
        d.control(d.label,0xffff,SS_LEFT,121,68,98,12,"&Y (vertical)"w);
        d.control(d.edit,y,WS_TABSTOP | ES_AUTOHSCROLL,121,81,98,17,""w);
        d.control(d.button,center,WS_TABSTOP | BS_AUTOCHECKBOX,12,105,207,16,"Use &center instead of upper left"w);
        d.control(d.label,hint,SS_LEFT,12,129,207,36,""w);
        d.control(d.button,IDOK,WS_TABSTOP | BS_DEFPUSHBUTTON,91,173,62,18,"&Apply"w);
        d.control(d.button,IDCANCEL,WS_TABSTOP,157,173,62,18,"Cancel"w);
        return d;
    }

    void update(HWND window, int id) nothrow
    {
        if (updating) return;
        updating = true;
        scope(exit) updating = false;
        const base = IsDlgButtonChecked(window,center) == BST_CHECKED ? box.center() : Point(box.left,box.top);
        if (id == center)
        {
            if (!valid) offset = Point.init;
            PointDialog.display(window,x,base.x+offset.x);
            PointDialog.display(window,y,base.y+offset.y);
        }
        // Never feed the rounded text of the untouched axis back into the drawing.
        if (id == x) offset.x = PointDialog.value(window,x)-base.x;
        if (id == y) offset.y = PointDialog.value(window,y)-base.y;
        const status = editor.previewPosition(offset);
        valid = status == AlignResult.moved;
        EnableWindow(GetDlgItem(window,IDOK),valid);
        const info = valid ? "Previewing the selection. Apply moves all paths in one step."w :
            status == AlignResult.unchanged ? "Enter a position or close to keep the drawing unchanged."w :
                                              "Check the numbers and keep every anchor on the page."w;
        SetDlgItemTextW(window,hint,info.ptr);
        if (owner) { InvalidateRect(owner,null,FALSE); UpdateWindow(owner); }
    }

    static extern(Windows) INT_PTR respond(HWND window, UINT msg, WPARAM wp, LPARAM lp) nothrow
    {
        const id = cast(int)(wp & 0xffff);
        if (msg == WM_INITDIALOG)
        {
            auto d = cast(PositionDialog*)lp;
            if (d.owner) ToneDialog.place(window,d.owner);
            PointDialog.display(window,width,d.box.width());
            PointDialog.display(window,height,d.box.height());
            SetWindowLongPtrW(window,GWLP_USERDATA,lp);
            d.update(window,center);
            SetFocus(GetDlgItem(window,x));
            SendDlgItemMessageW(window,x,EM_SETSEL,0,-1);
            return 0;
        }
        if (msg == WM_CLOSE || (msg == WM_COMMAND && id == IDCANCEL))
        {
            EndDialog(window,0);
            return 1;
        }
        if (msg != WM_COMMAND) return 0;
        auto d = cast(PositionDialog*)GetWindowLongPtrW(window,GWLP_USERDATA);
        if (!d || d.updating) return 0;
        if (((id == x || id == y) && (wp >> 16) == EN_CHANGE) ||
            (id == center && (wp >> 16) == BN_CLICKED)) d.update(window,id);
        else if (id == IDOK && d.valid) EndDialog(window,IDOK);
        else return 0;
        return 1;
    }
}

wstring positionSelection(HWND owner, ref Editor editor)
{
    if (!editor.beginSizePreview()) return "Select editable paths outside masks"w;
    static immutable layout = PositionDialog.build();
    auto draft = PositionDialog(owner,&editor,editor.selectionBounds());
    const result = DialogBoxIndirectParamW(GetModuleHandleW(null),cast(const(DLGTEMPLATE)*)layout.words.ptr,
        owner,&PositionDialog.respond,cast(LPARAM)&draft);
    if (editor.finishSizePreview(result == IDOK && draft.valid)) return "Selection moved   /   Ctrl + Z to undo"w;
    return result == -1 ? "Windows could not open the position dialog"w : "Selection unchanged"w;
}

package struct RepeatDialog
{
    enum columns = 640, rows = 641, dx = 642, dy = 643, hint = 644;
    HWND owner;
    Editor* editor;
    Point step;
    RepeatPlan plan;
    bool valid;

    static CanvasDialog build()
    {
        CanvasDialog d;
        d.begin("Repeat selection"w,161);
        d.control(d.label,0xffff,SS_LEFT,12,9,207,18,"Counts include the original selection."w);
        d.control(d.label,0xffff,SS_LEFT,12,29,98,12,"&Columns"w);
        d.control(d.edit,columns,WS_TABSTOP | ES_AUTOHSCROLL,12,42,98,17,""w);
        d.control(d.label,0xffff,SS_LEFT,121,29,98,12,"&Rows"w);
        d.control(d.edit,rows,WS_TABSTOP | ES_AUTOHSCROLL,121,42,98,17,""w);
        d.control(d.label,0xffff,SS_LEFT,12,68,98,12,"&X step (px)"w);
        d.control(d.edit,dx,WS_TABSTOP | ES_AUTOHSCROLL,12,81,98,17,""w);
        d.control(d.label,0xffff,SS_LEFT,121,68,98,12,"&Y step (px)"w);
        d.control(d.edit,dy,WS_TABSTOP | ES_AUTOHSCROLL,121,81,98,17,""w);
        d.control(d.label,hint,SS_LEFT,12,110,207,43,""w);
        d.control(d.button,IDOK,WS_TABSTOP | BS_DEFPUSHBUTTON,91,161,62,18,"&Apply"w);
        d.control(d.button,IDCANCEL,WS_TABSTOP,157,161,62,18,"Cancel"w);
        return d;
    }

    void update(HWND window)
    {
        const c = BoundsDialog.value(window,columns), r = BoundsDialog.value(window,rows);
        const x = PointDialog.value(window,dx), y = PointDialog.value(window,dy);
        const counts = c > 0 && r > 0 && c*r > 1 && c*r <= maxCurves;
        const steps = (c == 1 || (x != 0 && x >= -maxPageEdge && x <= maxPageEdge)) &&
                       (r == 1 || (y != 0 && y >= -maxPageEdge && y <= maxPageEdge));
        plan = RepeatPlan(counts && steps ? c*r : 0,Point(c == 1 ? 0 : x,r == 1 ? 0 : y),c);
        valid = editor.previewRepeat(plan);
        EnableWindow(GetDlgItem(window,dx),c != 1);
        EnableWindow(GetDlgItem(window,dy),r != 1);
        EnableWindow(GetDlgItem(window,IDOK),valid);
        const info = !counts ? "Use whole counts for 2 to 2,048 positions in total."w :
            !steps ? "Enter a nonzero step for each repeated direction."w :
            valid ? "Previewing the grid. Use a negative step to repeat left or up."w :
                    "The grid exceeds the page or object limit. Reduce the step or count."w;
        SetDlgItemTextW(window,hint,info.ptr);
        if (owner) { InvalidateRect(owner,null,FALSE); UpdateWindow(owner); }
    }

    static extern(Windows) INT_PTR respond(HWND window, UINT msg, WPARAM wp, LPARAM lp)
    {
        const id = cast(int)(wp & 0xffff);
        if (msg == WM_INITDIALOG)
        {
            auto d = cast(RepeatDialog*)lp;
            if (d.owner) ToneDialog.place(window,d.owner);
            SetDlgItemInt(window,columns,2,false);
            SetDlgItemInt(window,rows,1,false);
            PointDialog.display(window,dx,d.step.x);
            PointDialog.display(window,dy,d.step.y);
            SetWindowLongPtrW(window,GWLP_USERDATA,lp);
            d.update(window);
            SetFocus(GetDlgItem(window,columns));
            SendDlgItemMessageW(window,columns,EM_SETSEL,0,-1);
            return 0;
        }
        if (msg == WM_CLOSE || (msg == WM_COMMAND && id == IDCANCEL))
        {
            EndDialog(window,0);
            return 1;
        }
        if (msg != WM_COMMAND) return 0;
        auto d = cast(RepeatDialog*)GetWindowLongPtrW(window,GWLP_USERDATA);
        if (!d) return 0;
        if (id >= columns && id <= dy && (wp >> 16) == EN_CHANGE) d.update(window);
        else if (id == IDOK && d.valid) EndDialog(window,IDOK);
        else return 0;
        return 1;
    }
}

wstring customRepeat(HWND owner, ref Editor editor, int interval)
{
    if (editor.busy() || editor.plotting() || editor.selected < 0) return "Select editable paths"w;
    const b = editor.selectionBounds();
    const gap = interval ? interval : 16;
    auto draft = RepeatDialog(owner,&editor,Point(b.width()+gap,b.height()+gap));
    static immutable layout = RepeatDialog.build();
    // Like the host procedure, the callback uses the BetterC editor without an exception runtime.
    const result = DialogBoxIndirectParamW(GetModuleHandleW(null),cast(const(DLGTEMPLATE)*)layout.words.ptr,
        owner,cast(DLGPROC)&RepeatDialog.respond,cast(LPARAM)&draft);
    if (editor.finishRepeat(draft.plan,result == IDOK && draft.valid))
        return "Copies selected   /   Ctrl + Z undoes the grid"w;
    return result == -1 ? "Windows could not open the repeat dialog"w : "Selection unchanged"w;
}

package struct SizeDialog
{
    enum widthEdit = 610, heightEdit = 611, keep = 612, hint = 613;
    HWND owner;
    Editor* editor;
    Bounds original;
    bool updating, valid;
    int last;

    static CanvasDialog build()
    {
        CanvasDialog d;
        d.begin("Size selection"w,136);
        d.control(d.label,0xffff,SS_LEFT,12,10,207,14,"Resize around the selection center."w);
        d.control(d.label,0xffff,SS_LEFT,12,30,98,12,"&Width (px)"w);
        d.control(d.edit,widthEdit,WS_TABSTOP | ES_AUTOHSCROLL,12,44,98,17,""w);
        d.control(d.label,0xffff,SS_LEFT,121,30,98,12,"&Height (px)"w);
        d.control(d.edit,heightEdit,WS_TABSTOP | ES_AUTOHSCROLL,121,44,98,17,""w);
        d.control(d.button,keep,WS_TABSTOP | BS_AUTOCHECKBOX,12,69,207,15,"&Keep proportions"w);
        d.control(d.label,hint,SS_LEFT,12,92,207,38,""w);
        d.control(d.button,IDOK,WS_TABSTOP | BS_DEFPUSHBUTTON,91,136,62,18,"&Apply"w);
        d.control(d.button,IDCANCEL,WS_TABSTOP,157,136,62,18,"Cancel"w);
        return d;
    }

    private static void rounded(HWND window, int id, double value) nothrow
    {
        if (value >= 0 && value <= 1e9) SetDlgItemInt(window,id,cast(uint)(value+0.5),false);
        else SetDlgItemTextW(window,id,""w.ptr);
    }

    void update(HWND window, int id) nothrow
    {
        if (updating) return;
        updating = true;
        scope(exit) updating = false;
        if (id == widthEdit || id == heightEdit) last = id;
        const linked = IsDlgButtonChecked(window,keep) == BST_CHECKED;
        SelectionSize size;
        if (!linked || last == widthEdit) size.width = BoundsDialog.value(window,widthEdit);
        if (!linked || last == heightEdit) size.height = BoundsDialog.value(window,heightEdit);
        if (!linked && (size.width <= 0 || size.height <= 0)) size = SelectionSize.init;
        if (linked && last)
        {
            Mapping m;
            const result = size.plan(original,editor.layers.page,m);
            const other = last == widthEdit ? heightEdit : widthEdit;
            if (result == AlignResult.moved || result == AlignResult.unchanged)
                rounded(window,other,last == widthEdit ? original.height()*m.sy : original.width()*m.sx);
            else SetDlgItemTextW(window,other,""w.ptr);
        }
        const status = editor.previewSize(size);
        valid = status == AlignResult.moved;
        EnableWindow(GetDlgItem(window,IDOK),valid);
        const info = status == AlignResult.outside ? "Cannot fit this size. Check the canvas edges and scale limits."w :
            status == AlignResult.unchanged ? "The selection already has this size."w :
            !valid ? "Enter whole pixels from 1 to 8192. The original drawing is shown."w :
            linked ? "Previewing the exact proportion. The other field is rounded for display only."w :
                     "Previewing both dimensions. Outline thickness stays the same."w;
        SetDlgItemTextW(window,hint,info.ptr);
        if (owner)
        {
            InvalidateRect(owner,null,FALSE);
            UpdateWindow(owner);
        }
    }

    static extern(Windows) INT_PTR respond(HWND window, UINT msg, WPARAM wp, LPARAM lp) nothrow
    {
        const id = cast(int)(wp & 0xffff);
        if (msg == WM_INITDIALOG)
        {
            auto d = cast(SizeDialog*)lp;
            if (d.owner) ToneDialog.place(window,d.owner);
            const w = d.original.width(), h = d.original.height();
            rounded(window,widthEdit,w);
            rounded(window,heightEdit,h);
            CheckDlgButton(window,keep,BST_CHECKED);
            EnableWindow(GetDlgItem(window,keep),w > 1e-9 && h > 1e-9);
            EnableWindow(GetDlgItem(window,widthEdit),w > 1e-9);
            EnableWindow(GetDlgItem(window,heightEdit),h > 1e-9);
            EnableWindow(GetDlgItem(window,IDOK),false);
            SetDlgItemTextW(window,hint,"Edit a side to preview. Starting values are rounded to whole pixels."w.ptr);
            SetWindowLongPtrW(window,GWLP_USERDATA,lp);
            const first = w > 1e-9 ? widthEdit : heightEdit;
            SetFocus(GetDlgItem(window,first));
            SendDlgItemMessageW(window,first,EM_SETSEL,0,-1);
            return 0;
        }
        if (msg == WM_CLOSE || (msg == WM_COMMAND && id == IDCANCEL))
        {
            EndDialog(window,0);
            return 1;
        }
        if (msg != WM_COMMAND) return 0;
        auto d = cast(SizeDialog*)GetWindowLongPtrW(window,GWLP_USERDATA);
        if (!d || d.updating) return 0;
        if (((id == widthEdit || id == heightEdit) && (wp >> 16) == EN_CHANGE) ||
            (id == keep && (wp >> 16) == BN_CLICKED)) d.update(window,id);
        else if (id == IDOK && d.valid) EndDialog(window,IDOK);
        else return 0;
        return 1;
    }
}

wstring sizeSelection(HWND owner, ref Editor editor)
{
    if (!editor.beginSizePreview()) return "Select editable paths with a nonzero size outside masks"w;
    static immutable layout = SizeDialog.build();
    auto draft = SizeDialog(owner,&editor,editor.selectionBounds());
    const result = DialogBoxIndirectParamW(GetModuleHandleW(null),
        cast(const(DLGTEMPLATE)*)layout.words.ptr,owner,&SizeDialog.respond,cast(LPARAM)&draft);
    if (editor.finishSizePreview(result == IDOK && draft.valid)) return "Selection resized   /   Ctrl + Z to undo"w;
    if (result == -1) return "Windows could not open the selection size dialog"w;
    return result == IDOK ? "Cannot resize this selection"w : "Size unchanged"w;
}

// Keep the most recently edited side exact. Updating its partner also emits
// EN_CHANGE, so guard the write to avoid rounding the chosen side a second time.
private struct RegionSizeDialog
{
    enum widthEdit = 301, heightEdit = 302, hint = 303;
    Page page;
    PageRegion frame;
    RegionScale scale;
    bool updating;

    static CanvasDialog build()
    {
        CanvasDialog d;
        d.begin("PNG region output size"w,108);
        d.control(d.label,0xffff,SS_LEFT,12,10,207,14,"Edit either side to keep the frame proportions."w);
        d.control(d.label,0xffff,SS_LEFT,12,31,98,12,"Output &width (px)"w);
        d.control(d.edit,widthEdit,WS_TABSTOP | ES_AUTOHSCROLL,12,45,98,17,""w);
        d.control(d.label,0xffff,SS_LEFT,121,31,98,12,"Output &height (px)"w);
        d.control(d.edit,heightEdit,WS_TABSTOP | ES_AUTOHSCROLL,121,45,98,17,""w);
        d.control(d.label,hint,SS_LEFT,12,72,207,27,""w);
        d.control(d.button,IDOK,WS_TABSTOP | BS_DEFPUSHBUTTON,91,108,62,18,"&Apply"w);
        d.control(d.button,IDCANCEL,WS_TABSTOP,157,108,62,18,"Cancel"w);
        return d;
    }

    void update(HWND window, int id) nothrow
    {
        updating = true;
        scope(exit) updating = false;
        if (id)
        {
            const n = BoundsDialog.value(window,id);
            scale = RegionScale(n > 0 ? n : 0,id == widthEdit ? RegionScale.Unit.width : RegionScale.Unit.height);
        }
        const pixels = frame.pixels(page,scale);
        const valid = pixels.valid();
        if (id != widthEdit)
        {
            if (pixels.width > 0) SetDlgItemInt(window,widthEdit,pixels.width,false);
            else SetDlgItemTextW(window,widthEdit,""w.ptr);
        }
        if (id != heightEdit)
        {
            if (pixels.height > 0) SetDlgItemInt(window,heightEdit,pixels.height,false);
            else SetDlgItemTextW(window,heightEdit,""w.ptr);
        }
        EnableWindow(GetDlgItem(window,IDOK),valid);
        SetDlgItemTextW(window,hint,!valid ? "Use whole pixels. Both sides must fit within 1 to 8192 pixels before trimming."w.ptr :
            scale.unit == RegionScale.Unit.height ? "Height stays fixed. Width follows the frame and rounds to the nearest pixel."w.ptr :
            "Width stays fixed. Height follows the frame and rounds to the nearest pixel."w.ptr);
    }

    static extern(Windows) INT_PTR respond(HWND window, UINT msg, WPARAM wp, LPARAM lp) nothrow
    {
        const id = cast(int)(wp & 0xffff);
        if (msg == WM_INITDIALOG)
        {
            auto draft = cast(RegionSizeDialog*)lp;
            SetWindowLongPtrW(window,GWLP_USERDATA,lp);
            draft.update(window,0);
            const first = draft.scale.unit == RegionScale.Unit.height ? heightEdit : widthEdit;
            SetFocus(GetDlgItem(window,first));
            SendDlgItemMessageW(window,first,EM_SETSEL,0,-1);
            return 0;
        }
        if (msg == WM_CLOSE || (msg == WM_COMMAND && id == IDCANCEL))
        {
            EndDialog(window,0);
            return 1;
        }
        if (msg != WM_COMMAND) return 0;
        auto draft = cast(RegionSizeDialog*)GetWindowLongPtrW(window,GWLP_USERDATA);
        if (!draft || draft.updating) return 0;
        if ((id == widthEdit || id == heightEdit) && (wp >> 16) == EN_CHANGE)
            draft.update(window,id);
        else if (id == IDOK && draft.frame.pixels(draft.page,draft.scale).valid())
            EndDialog(window,IDOK);
        else return 0;
        return 1;
    }
}

bool chooseRegionSize(HWND owner, Page page, PageRegion frame, ref RegionScale scale)
{
    if (!frame.valid(page)) return false;
    static immutable layout = RegionSizeDialog.build();
    auto draft = RegionSizeDialog(page,frame,scale);
    if (!scale.exact())
    {
        const current = frame.pixels(page,scale);
        draft.scale = RegionScale(current.valid() ? current.width : frame.width,RegionScale.Unit.width);
    }
    const result = DialogBoxIndirectParamW(GetModuleHandleW(null),
        cast(const(DLGTEMPLATE)*)layout.words.ptr,owner,&RegionSizeDialog.respond,cast(LPARAM)&draft);
    if (result == -1) error(owner,"Windows could not open the PNG output size dialog."w);
    if (result != IDOK || !frame.pixels(page,draft.scale).valid()) return false;
    scale = draft.scale;
    return true;
}

private size_t length(const(wchar)* p)
{
    size_t i;
    while (p[i]) ++i;
    return i;
}

private size_t basename(const(wchar)* p)
{
    size_t i = length(p);
    while (i && p[i-1] != '\\' && p[i-1] != '/') --i;
    return i;
}

// Offer a portable local timestamp. Keep the extension even if the drawing
// is untitled or the current name leaves no space for a suffix.
private void copyName(ref FilePath target, const(wchar)* current, SYSTEMTIME now)
{
    enum suffix = " - 0000-00-00 000000.genart"w;
    enum fallback = "Untitled"w;
    auto first = basename(current);
    auto end = length(current);
    if (end > first+7 && current[end-7] == '.') end -= 7;
    if (end <= first || end+suffix.length >= target.length || end-first+suffix.length > 255)
    {
        if (first+fallback.length+suffix.length >= target.length) first = 0;
        target[0..first] = current[0..first];
        end = first+fallback.length;
        target[first..end] = fallback[];
    }
    else target[0..end] = current[0..end];
    target[end..end+suffix.length] = suffix[];
    target[end+suffix.length] = 0;
    void digits(int at, int places, int value)
    {
        foreach_reverse (i; 0 .. places)
        {
            target[end+at+i] = cast(wchar)('0'+value%10);
            value /= 10;
        }
    }
    digits(3,4,now.wYear);
    digits(8,2,now.wMonth);
    digits(11,2,now.wDay);
    digits(14,2,now.wHour);
    digits(16,2,now.wMinute);
    digits(18,2,now.wSecond);
}

private void documentsFolder(ref FilePath folder)
{
    const n = GetEnvironmentVariableW("USERPROFILE"w.ptr,folder.ptr,folder.length);
    enum documents = "\\Documents"w;
    if (n < 3 || n+documents.length >= folder.length) { folder[0] = 0; return; }
    folder[n..n+documents.length] = documents[];
    const attr = GetFileAttributesW(folder.ptr);
    if (attr == uint.max || !(attr & FILE_ATTRIBUTE_DIRECTORY)) folder[n] = 0;
}

private bool choose(HWND owner, Command cmd, ref FilePath path, const(wchar)* current,
                    bool afterRecovery = false, PngMode* mode = null, RegionScale scale = RegionScale.init,
                    int column = -1, bool binding = false)
{
    const recovery = cmd == Command.recover;
    const layout = cmd == Command.loadGuides || cmd == Command.saveGuides;
    const look = cmd == Command.loadLook || cmd == Command.saveLook || cmd == Command.compareLook || cmd == Command.saveComparedLook;
    const open = cmd == Command.open || cmd == Command.importStack || cmd == Command.insertPaths || recovery || cmd == Command.loadGuides || cmd == Command.loadLook || cmd == Command.compareLook || cmd == Command.compareDrawing;
    const svg = cmd == Command.svg || cmd == Command.pathsSvg;
    const png = cmd == Command.png || cmd == Command.pathsPng || cmd == Command.pngRegion || cmd == Command.pngComparison;
    const set = cmd == Command.viewSet || cmd == Command.planeSet;
    const ext = binding ? "gasbind"w : look ? "gaslook"w : set ? "zip"w : layout ? "gasguides"w : recovery ? "gasdraft"w : svg ? "svg"w : (png ? "png"w : "genart"w);
    const copy = cmd == Command.saveCopy || cmd == Command.savePaths;
    if (copy)
    {
        SYSTEMTIME now;
        GetLocalTime(&now);
        copyName(path,current,now);
    }
    else if (!open && current[0])
    {
        const n = length(current);
        size_t end = n;
        if (svg || png || layout || look || set)
        {
            while (end && current[end-1] != '.') --end;
            if (end) --end;
            else end = n;
        }
        foreach (i; 0 .. end) path[i] = current[i];
        static immutable wstring[4] views = [" - Front"w," - Side"w," - Back"w," - Three-quarter"w];
        const part = column >= 0 && column < views.length ? views[column] : " - Region"w;
        const suffix = scale.exact() ? " Custom"w :
                       scale.value == 400 ? " 4x"w : scale.value == 200 ? " 2x"w : ""w;
        if (cmd == Command.pngRegion && end+part.length+suffix.length+ext.length+2 < path.length)
        {
            foreach (c; part) path[end++] = c;
            foreach (c; suffix) path[end++] = c;
        }
        enum pathsName = " - Selected paths"w;
        if ((cmd == Command.pathsPng || cmd == Command.pathsSvg) && end+pathsName.length+ext.length+2 < path.length)
            foreach (c; pathsName) path[end++] = c;
        enum referenceName = " - Comparison"w;
        if (cmd == Command.pngComparison && end+referenceName.length+ext.length+2 < path.length)
            foreach (c; referenceName) path[end++] = c;
        enum comparisonName = " - Expression"w;
        if (cmd == Command.saveComparedLook && end+comparisonName.length+ext.length+2 < path.length)
            foreach (c; comparisonName) path[end++] = c;
        const setName = cmd == Command.planeSet ? " - 3D References"w : " - Views"w;
        if (set && end+setName.length+ext.length+2 < path.length)
            foreach (c; setName) path[end++] = c;
        if ((svg || png || layout || look || set) && end+ext.length+2 < path.length)
        {
            path[end++] = '.';
            foreach (c; ext) path[end++] = c;
        }
    }
    static assert(OPENFILENAMEW.sizeof == 152);
    OPENFILENAMEW dialog = void;
    (cast(ubyte*)&dialog)[0..dialog.sizeof] = 0;
    dialog.lStructSize = dialog.sizeof;
    dialog.hwndOwner = owner;
    FilePath initial = 0;
    if (recovery) dialog.lpstrInitialDir = current;
    else if (afterRecovery && !current[0])
    {
        // The common dialog remembers the last folder, including hidden
        // recovery storage. Offer a normal destination for the new copy.
        documentsFolder(initial);
        if (initial[0]) dialog.lpstrInitialDir = initial.ptr;
    }
    dialog.lpstrFilter = binding ? "Limb bindings (*.gasbind)\0*.gasbind\0"w.ptr :
                         look ? "Studio expressions (*.gaslook)\0*.gaslook\0"w.ptr :
                         set ? "Figure views (*.zip)\0*.zip\0"w.ptr :
                         layout ? "Figure guide layouts (*.gasguides)\0*.gasguides\0"w.ptr :
                         recovery ? "Studio recovery copies (*.gasdraft)\0Draft-*.gasdraft\0"w.ptr :
                         svg ? "Scalable Vector Graphics (*.svg)\0*.svg\0"w.ptr :
                         png ? "Transparent PNG (*.png)\0*.png\0PNG on white (*.png)\0*.png\0Trimmed transparent PNG (*.png)\0*.png\0"w.ptr :
                         "Genesis Art Studio (*.genart)\0*.genart\0"w.ptr;
    // PNG filter order follows PngMode. A new Ctrl+E keeps the whole page.
    dialog.nFilterIndex = png && mode ? cast(uint)*mode : 1;
    dialog.lpstrFile = path.ptr;
    dialog.nMaxFile = path.length;
    dialog.lpstrDefExt = ext.ptr;
    dialog.lpstrTitle = binding ? (open ? "Load a limb binding"w.ptr : "Save the current limb reference"w.ptr) :
                         cmd == Command.compareLook ? "Compare saved expression"w.ptr :
                         cmd == Command.saveComparedLook ? "Save compared expression as"w.ptr :
                         look ? (open ? "Apply saved expression"w.ptr : "Save shown variants as an expression"w.ptr) :
                         cmd == Command.planeSet ? "Export 3D reference planes to a new ZIP"w.ptr :
                         set ? "Export all figure views to a new ZIP"w.ptr :
                         cmd == Command.compareDrawing ? "Compare a saved drawing"w.ptr :
                         cmd == Command.pathsPng ? "Export selected paths as PNG"w.ptr :
                         cmd == Command.pathsSvg ? "Export selected paths as SVG"w.ptr :
                         cmd == Command.importStack ? "Insert all layers from a same-size drawing"w.ptr :
                         cmd == Command.insertPaths ? "Insert paths from a single-layer drawing"w.ptr :
                         cmd == Command.savePaths ? "Save selected paths on one new layer"w.ptr :
                         copy ? "Save a copy under a new name"w.ptr :
                         layout ? (open ? "Open figure guide layout"w.ptr : "Save figure guide layout"w.ptr) :
                         recovery ? "Recover draft as an unsaved copy"w.ptr : open ? "Open drawing"w.ptr : svg ? "Export SVG"w.ptr :
                         cmd == Command.pngComparison ? "Export right pane as PNG"w.ptr :
                         cmd == Command.pngRegion ? "Export PNG region"w.ptr :
                         png ? "Export PNG"w.ptr : "Save drawing"w.ptr;
    enum OFN_DONTADDTORECENT = 0x02000000; // Windows SDK CommDlg.h
    dialog.Flags = OFN_EXPLORER | OFN_PATHMUSTEXIST | OFN_NOCHANGEDIR | OFN_HIDEREADONLY |
                   OFN_DONTADDTORECENT | (open ? OFN_FILEMUSTEXIST : (copy || set) ? 0 : OFN_OVERWRITEPROMPT);
    if (!(open ? GetOpenFileNameW(&dialog) : GetSaveFileNameW(&dialog)))
    {
        if (CommDlgExtendedError()) error(owner,"Windows could not open the file dialog."w);
        return false;
    }
    const n = length(path.ptr);
    bool ok = n > ext.length+1 && path[n-ext.length-1] == '.';
    if (ok) foreach (i,c; ext)
        if ((path[n-ext.length+i] | 32) != c) ok = false;
    if (!ok) error(owner,binding ? "Choose a .gasbind file."w : look ? "Choose a .gaslook filename for an expression."w : set ? "Choose a .zip filename for the figure views."w : layout ? "Choose a .gasguides file for a figure layout."w : recovery ? "Choose a Studio recovery copy."w : svg ? "Use a .svg filename."w : png ? "Use a .png filename."w :
                   "Use a .genart filename for an editable drawing."w);
    if (ok && png && mode)
    {
        if (dialog.nFilterIndex < PngMode.min || dialog.nFilterIndex > PngMode.max) return false;
        *mode = cast(PngMode)dialog.nFilterIndex;
    }
    return ok;
}

const(wchar)[] variantFile(HWND owner, bool save, const(wchar)* drawing, ref Editor e)
{
    VariantPreset preset;
    if (save)
    {
        preset = VariantPreset.capture(e.layers,e.scene());
        if (!preset.count) return "Show one variant in an unlocked folder before saving"w;
    }
    FilePath path = 0;
    if (!choose(owner,save ? Command.saveLook : Command.loadLook,path,drawing,true)) return null;
    if (save)
        return preset.save(path.ptr,e.layers,e.scene()) ? "Expression saved   /   Ctrl + M to apply"w :
                                                          "Could not save this expression"w;
    if (!preset.load(path.ptr,e.layers)) return "Cannot match this expression to the drawing"w;
    return expressionStatus(e.setVariants(preset.choices()));
}

private const(wchar)[] expressionStatus(Placement status)
{
    if (status == Placement.ready) return "Expression applied   /   Ctrl + Z to undo"w;
    if (status == Placement.unchanged) return "This expression is already visible"w;
    if (status == Placement.locked) return "Unlock the expression layers and masks first"w;
    return "Could not apply expression   /   Check the variant folders"w;
}

bool bindingFile(HWND owner, bool save, const(wchar)* drawing, ref FilePath path)
{
    return choose(owner,save ? Command.saveGuides : Command.loadGuides,path,drawing,true,null,RegionScale.init,-1,true);
}

// The layout has its own file picker and never replaces the drawing path,
// its file baseline, recovery state or Live connection.
bool chooseLayout(HWND owner, Command cmd, const(wchar)* drawing, ref GuideLayout layout)
{
    if (cmd != Command.loadGuides && cmd != Command.saveGuides) return false;
    FilePath path = 0;
    if (!choose(owner,cmd,path,drawing,true)) return false;
    if (cmd == Command.loadGuides)
    {
        if (loadLayout(path.ptr,layout)) return true;
        error(owner,"Cannot read this figure layout. Check the file and version. The current guides are unchanged."w);
    }
    else
    {
        if (saveLayout(path.ptr,layout)) return true;
        error(owner,"Cannot save the figure layout. Check the destination or choose a different name."w);
    }
    return false;
}

package size_t describeCapacity(ref const Editor e, ref wchar[512] text)
{
    const c = e.capacity();
    char[511] line = void;
    auto w = Writer(line[]);
    w.add("Objects    "); w.number(c.objects); w.add(" / "); w.number(maxCurves);
    w.add("    ("); w.number(c.freeObjects()); w.add(" free)\r\n");
    w.add("Layers     "); w.number(c.layers); w.add(" / "); w.number(maxLayers);
    w.add("    ("); w.number(c.freeLayers()); w.add(" free, masks included)\r\n");
    w.add("Canvas    "); w.number(c.page.width); w.add(" x "); w.number(c.page.height);
    w.add(" px    ("); w.number(maxPageEdge); w.add(" per side)\r\n\r\n");
    w.add("Most anchors in a closed path    "); w.number(c.peakNodes);
    w.add(" / "); w.number(maxNodes);
    w.add("\r\nClosed paths at the limit    "); w.number(c.fullPaths);
    if (c.fullPaths)
    {
        w.add("\r\nFind the first with Ctrl+F    #"); w.number(c.firstFullId);
    }
    w.add("\r\n\r\nMost stops in a gradient    "); w.number(c.peakStops);
    w.add(" / "); w.number(maxStops);
    w.add("\r\nGradients at the limit    "); w.number(c.fullGradients);
    if (c.fullGradients)
    {
        w.add("\r\nFind the first with Ctrl+F    #"); w.number(c.firstGradientId);
    }
    w.add("\r\n\r\nUndo    "); w.number(c.undo);
    w.add("    /    Redo    "); w.number(c.redo);
    w.add("    (up to "); w.number(Editor.historyLimit); w.add(" total steps)");
    w.add("\r\nHistory storage    "); w.number((c.historyBytes+1023)/1024);
    w.add(" / "); w.number(Editor.historyBudget/1024); w.add(" KiB");
    w.add("\r\nCounts include hidden and locked artwork.");
    if (w.failed) return 0;
    foreach (i; 0 .. w.used) text[i] = line[i];
    text[w.used] = 0;
    return w.used;
}

struct Projects
{
    FilePath path = 0;
    uint pathGeneration;
    private Document incoming;
    // Keep the displayed copy separate from both the open editor and the
    // scratch document used by Open and Recover. A failed Open must not
    // overwrite a visible reference.
    private Document comparison;
    private FilePath referencePath = 0;
    private VariantPreset compared;

    const(Document)* openExpression(HWND owner, ref Editor e, ref const(wchar)[] report)
    {
        FilePath candidate = 0;
        if (!choose(owner,Command.compareLook,candidate,path.ptr,true)) return null;
        VariantPreset next;
        if (!next.load(candidate.ptr,e.layers))
        {
            report = "Cannot match this expression to the drawing"w;
            return null;
        }
        const status = comparison.previewVariants(e.scene(),e.layers,next.choices());
        if (status != Placement.ready && status != Placement.unchanged)
        {
            report = expressionStatus(status);
            return null;
        }
        referencePath = candidate;
        compared = next;
        return &comparison;
    }

    const(Document)* proposedExpression(ref Editor e, const(uint)[] ids)
    {
        VariantPreset next;
        if (!ids.length || ids.length > next.ids.length) return null;
        next.count = cast(int)ids.length;
        next.ids[0..next.count] = ids[];
        const status = comparison.previewVariants(e.scene(),e.layers,ids);
        if (status != Placement.ready && status != Placement.unchanged) return null;
        compared = next;
        return &comparison;
    }

    // The pinned drawing can have different dimensions from the open page.
    // Always use its own scene and page, independent of the current view.
    package bool writeComparedPng(const(wchar)* target, const(Document)* shown,
                                  PngMode mode, out PngResult size) const
    {
        if (shown !is &comparison || mode < PngMode.min || mode > PngMode.max) return false;
        const page = shown.layers.page;
        return writePngAtSize(target,shown.content(),page,page,ResizeAnchor.center,mode,&size);
    }

    const(wchar)[] exportComparison(HWND owner, const(Document)* shown)
    {
        if (shown !is &comparison) return null;
        FilePath candidate = 0;
        PngMode mode = PngMode.transparent;
        if (!choose(owner,Command.pngComparison,candidate,path.ptr,true,&mode)) return null;
        PngResult size;
        if (!writeComparedPng(candidate.ptr,shown,mode,size))
        {
            error(owner,size.empty ? "No visible pixels to trim in the comparison. No file was written."w :
                                  "Could not export the comparison. Check the folder and available space."w);
            return null;
        }
        if (mode == PngMode.trimmed) return exportReport(size,true);
        return mode == PngMode.white ? "Comparison PNG exported on white"w : "Transparent comparison PNG exported"w;
    }

    const(wchar)[] saveComparedExpression(HWND owner, ref Editor e)
    {
        if (!compared.matches(comparison.layers,e.layers))
            return "Expression layers changed   /   Compare again"w;
        const status = e.layers.variantPlan(e.scene(),compared.choices());
        if (status != Placement.ready && status != Placement.unchanged) return expressionStatus(status);
        FilePath candidate = 0;
        if (!choose(owner,Command.saveComparedLook,candidate,path.ptr,true)) return null;
        return compared.saveChoices(candidate.ptr,comparison.layers,comparison.content()) ?
            "Compared expression saved   /   Ctrl + M to apply"w : "Could not save this expression"w;
    }

    const(wchar)[] applyExpression(ref Editor e)
    {
        if (!compared.matches(comparison.layers,e.layers))
            return "Expression layers changed   /   Compare again"w;
        return expressionStatus(e.setVariants(compared.choices()));
    }

    const(Document)* openReference(HWND owner)
    {
        referencePath = path;
        if (!choose(owner,Command.compareDrawing,referencePath,path.ptr,afterRecovery)) return null;
        if (loadProject(referencePath.ptr,comparison))
        {
            compared = VariantPreset.init;
            return &comparison;
        }
        error(owner,"Cannot read this saved drawing. The current canvas is unchanged."w);
        return null;
    }

    const(wchar)[] referenceName() const
    {
        return referencePath[basename(referencePath.ptr)..length(referencePath.ptr)];
    }

    private Pending pending;
    private bool afterRecovery;
    Block baseline;
    private bool titleDirty, initialized, cleanView, liveView, onHold, grayView;

    bool named() const { return path[0] != 0; }

    void invalidateTitle() { initialized = false; }

    void updateTitle(HWND owner, bool dirty, bool preview, bool linked, bool paused, bool grayscale)
    {
        if (initialized && titleDirty == dirty && cleanView == preview &&
            liveView == linked && onHold == paused && grayView == grayscale) return;
        grayView = grayscale;
        cleanView = preview;
        liveView = linked;
        onHold = paused;
        titleDirty = dirty;
        initialized = true;
        wchar[pathLimit+128] text = void;
        size_t i;
        if (grayscale) foreach (c; "Grayscale  ·  Shift+F5 for color  ·  "w) text[i++] = c;
        if (preview)
        {
            foreach (c; "Clean view  ·  Esc to exit  ·  "w) text[i++] = c;
            if (linked) foreach (c; paused ? "Live on hold  ·  "w : "Live  ·  "w) text[i++] = c;
        }
        if (dirty) text[i++] = '*';
        if (named())
        {
            for (auto k = basename(path.ptr); path[k]; ++k) text[i++] = path[k];
        }
        else foreach (c; "Untitled"w) text[i++] = c;
        foreach (c; " — Genesis Art Studio"w) text[i++] = c;
        text[i] = 0;
        SetWindowTextW(owner,text.ptr);
    }

    private bool ready(HWND owner, ref Editor e)
    {
        if (!e.plotting()) return true;
        error(owner,"Finish the current path with Enter or cancel it with Escape first."w);
        return false;
    }

    bool save(HWND owner, ref Editor e, bool ask)
    {
        if (!ready(owner,e)) return false;
        FilePath target = 0;
        if (!ask && named() && !unchanged(path.ptr,baseline))
        {
            if (MessageBoxW(owner,"The file changed outside Studio or is unavailable. Save a separate copy?"w.ptr,
                title.ptr,MB_YESNO | MB_ICONWARNING | MB_DEFBUTTON2) != IDYES) return false;
            ask = true;
        }
        const existing = !ask && named();
        if (!existing)
        {
            if (!choose(owner,Command.saveAs,target,path.ptr,afterRecovery)) return false;
        }
        else target = path;
        if (!saveProject(target.ptr,e.strokes[0..e.count],&baseline,existing,e.layers))
        {
            if (stagingExists(target.ptr))
                error(owner,"A .writing file is present beside this drawing. Another save may be running or may have stopped. Keep both files and use Save as with a new name."w);
            else error(owner,"Could not save this drawing. Check the folder and available space, or try Save as."w);
            return false;
        }
        if (!existing) ++pathGeneration;
        path = target;
        afterRecovery = false;
        initialized = false;
        e.markSaved();
        return true;
    }

    private PlaneScale referenceScale;

    bool exportViews(HWND owner, ref Editor e, ref const GuideLayout layout, bool planes)
    {
        if (e.busy() || !ready(owner,e)) return false;
        if (!layout.valid() || e.layers.page.width < layout.figures.columns)
        {
            error(owner,"Choose fewer figure columns with Shift+F7, or use a wider page."w);
            return false;
        }
        auto scale = referenceScale;
        if (planes && !ScaleDialog.chooseHeight(owner,scale,layout.landmarks)) return false;
        FilePath target = 0;
        if (!choose(owner,planes ? Command.planeSet : Command.viewSet,target,path.ptr,afterRecovery)) return false;
        if (saveViewSet(target.ptr,e.strokes[0..e.count],e.layers.page,layout,planes,scale))
        {
            if (planes) referenceScale = scale;
            return true;
        }
        error(owner,"Could not export the views. Choose an unused .zip name and check space in the folder."w);
        return false;
    }

    // Extract the selected paths in stack order. Never include a hidden
    // sibling, a mask row, a layer name or an unrelated expression.
    private bool collectPaths(ref const Editor e)
    {
        if (e.busy() || e.plotting() || e.selected < 0) return false;
        incoming.layers = typeof(incoming.layers).init;
        incoming.layers.page = e.layers.page;
        incoming.count = 0;
        foreach (i; 0 .. e.count) if (e.selectedAt(i))
        {
            const s = &e.strokes[i];
            if (!s.editable() || s.maskFor) return false;
            incoming.items[incoming.count] = *s;
            incoming.layers.bind(0,incoming.items[incoming.count++]);
        }
        return incoming.count > 0;
    }

    wstring importStack(HWND owner, ref Editor e)
    {
        FilePath source = 0;
        if (!choose(owner,Command.importStack,source,path.ptr,afterRecovery)) return "Drawing unchanged"w;
        return loadProject(source.ptr,incoming) && e.insertStack(incoming.content(),incoming.layers) ?
            "Layers inserted above the drawing   /   Ctrl + Z undoes"w :
            "Use a valid drawing of the same size and check layer and path limits"w;
    }

    package bool insertPathsFrom(const(wchar)* source, ref Editor e, bool here, Point target,
                                 out bool limited)
    {
        if (e.busy() || e.plotting() || !e.layers.writable(e.activeLayer) ||
            !loadProject(source,incoming) || !incoming.count || incoming.layers.count != 1 ||
            incoming.count > maxCurves-e.count) return false;
        const layer = &incoming.layers.rows[0];
        if (layer.opacity != 100 || layer.blend != Blend.normal || layer.mask != Mask.none) return false;
        foreach (ref s; incoming.content()) if (!s.editable() || s.maskFor) return false;
        Point offset;
        if (here && !e.placementOffset(incoming.content(),target,offset,limited)) return false;
        return e.pastePaths(incoming.content(),incoming.count-1,offset);
    }

    wstring insertPaths(HWND owner, ref Editor e, bool here, Point target)
    {
        FilePath source = 0;
        if (!choose(owner,Command.insertPaths,source,path.ptr,afterRecovery)) return "Drawing unchanged"w;
        bool limited;
        if (!insertPathsFrom(source.ptr,e,here,target,limited))
            return "Check layer, page and capacity. Use a single layer of editable paths."w;
        return limited ? "Inserted at the nearest page edge   /   Ctrl + Z undoes"w :
                         "Paths inserted on active layer   /   Ctrl + Z undoes"w;
    }

    package bool exportPathsTo(const(wchar)* target, ref const Editor e, bool svg, PngMode mode,
                               out PngResult size)
    {
        if (!collectPaths(e)) return false;
        const page = incoming.layers.page;
        if (svg) return writeSvg(target,incoming.content(),page);
        return mode >= PngMode.min && mode <= PngMode.max &&
               writePngAtSize(target,incoming.content(),page,page,ResizeAnchor.center,mode,&size);
    }

    const(wchar)[] exportPaths(HWND owner, ref const Editor e, bool svg)
    {
        FilePath target = 0;
        PngMode mode = PngMode.trimmed;
        if (!choose(owner,svg ? Command.pathsSvg : Command.pathsPng,target,path.ptr,true,&mode)) return null;
        PngResult size;
        if (!exportPathsTo(target.ptr,e,svg,mode,size))
            return size.empty ? "No visible pixels to trim. No file written."w :
                                "Check folder access and select editable paths outside masks"w;
        if (svg) return "Selected paths exported as SVG"w;
        return mode == PngMode.trimmed ? exportReport(size,true) : "Selected paths exported as PNG"w;
    }

    package bool savePathsTo(const(wchar)* target, ref const Editor e)
    {
        return (!named() || lstrcmpiW(path.ptr,target) != 0) && collectPaths(e) && saveProjectCopy(target,incoming.content(),incoming.layers);
    }

    wstring savePaths(HWND owner, ref const Editor e)
    {
        FilePath target = 0;
        if (!choose(owner,Command.savePaths,target,path.ptr,afterRecovery)) return "Selection unchanged"w;
        return savePathsTo(target.ptr,e) ? "Paths saved as a separate drawing"w :
            "Use editable artwork outside masks and an unused filename"w;
    }

    private bool copyTo(const(wchar)* target, ref const Editor e) const
    {
        if (e.busy() || e.plotting() || (named() && lstrcmpiW(path.ptr,target) == 0)) return false;
        return saveProjectCopy(target,e.strokes[0..e.count],e.layers);
    }

    bool canLeave(HWND owner, ref Editor e)
    {
        if (!e.dirty()) return true;
        if (!ready(owner,e)) return false;
        const answer = MessageBoxW(owner,
            "Save changes to this drawing?\n\nChoose No to discard changes, or Cancel to keep editing."w.ptr,
            title.ptr,MB_YESNOCANCEL | MB_ICONQUESTION | MB_DEFBUTTON1);
        return answer == IDNO || (answer == IDYES && save(owner,e,false));
    }

    bool recover(HWND owner, ref Editor e, ref Recovery store)
    {
        if (!ready(owner,e)) return false;
        store.available = store.find();
        if (!store.available)
        {
            MessageBoxW(owner,"No interrupted drafts are available. Active drawings stay in their own windows."w.ptr,
                        title.ptr,MB_OK | MB_ICONINFORMATION);
            return false;
        }
        FilePath choice = 0;
        afterRecovery = true;
        if (!choose(owner,Command.recover,choice,store.directory())) return false;
        if (!store.read(choice.ptr,pending))
        {
            error(owner,"Choose a complete draft in the recovery folder that is not open in another window."w);
            return false;
        }
        scope(exit) pending.cancel();
        if (!canLeave(owner,e)) return false;
        if (!store.install(pending,e))
        {
            error(owner,"The draft changed or became unavailable. Your current drawing is still open."w);
            return false;
        }
        baseline.free();
        path[0] = 0;
        afterRecovery = true;
        initialized = false;
        ++pathGeneration;
        return true;
    }

    private wchar[40] lastExport;

    private const(wchar)[] exportReport(PngResult size, bool trimmed)
    {
        char[40] text = void;
        auto w = Writer(text[]);
        w.add(trimmed ? "Trimmed PNG exported   " : "Region exported   ");
        w.number(size.width);
        w.add(" x ");
        w.number(size.height);
        w.add(" px");
        foreach (i,c; text[0..w.used]) lastExport[i] = c;
        return lastExport[0..w.used];
    }

    bool execute(HWND owner, ref Editor e, Command cmd, out const(wchar)[] pngReport,
                 PageRegion region = PageRegion.init, RegionScale scale = RegionScale.init, int column = -1)
    {
        if (cmd == Command.capacity)
        {
            wchar[512] text = void;
            if (describeCapacity(e,text)) MessageBoxW(owner,text.ptr,"Drawing capacity"w.ptr,MB_OK);
            return false;
        }
        if (cmd == Command.about)
        {
            enum wstring buildVersion = studioVersion;
            enum details = "Genesis Art Studio   ·   Phase 160\r\nWindows x64   ·   Version "w ~
                           buildVersion ~ "\r\n\r\n"w ~
                           "Pencil   N      Brushes   Shift+B      Layers   Shift+F3\r\n\r\n"w ~
                           "Original code   0BSD\r\nOriginal documentation and sample art   CC0 1.0\r\n"w ~
                           "Your drawings are yours to license."w;
            MessageBoxW(owner,details.ptr,"About Genesis Art Studio"w.ptr,MB_OK);
            return false;
        }
        if (cmd == Command.none || !ready(owner,e)) return false;
        if (cmd == Command.save || cmd == Command.saveAs)
            return save(owner,e,cmd == Command.saveAs);
        if (cmd == Command.saveCopy)
        {
            if (e.busy()) return false;
            FilePath copy = 0;
            if (!choose(owner,cmd,copy,path.ptr,afterRecovery)) return false;
            if (copyTo(copy.ptr,e)) return true;
            error(owner,"Could not save a copy. Choose an unused .genart name in a writable folder. Existing files are kept."w);
            return false;
        }
        if (cmd == Command.resize) return CanvasDialog.resize(owner,e);
        if (newCanvas(cmd))
        {
            typeof(e.layers) stack;
            if (cmd == Command.custom)
            {
                auto request = CanvasDialog.Request(e.layers.page);
                if (!CanvasDialog.chooseSize(owner,request)) return false;
                stack.page = request.page;
            }
            else if (cmd != Command.blank) stack.page = pagePresets[1+cmd-Command.portrait];
            if (!canLeave(owner,e)) return false;
            baseline.free();
            path[0] = 0;
            initialized = false;
            e.load(null,stack);
            return true;
        }
        FilePath target = 0;
        if (cmd == Command.open)
        {
            if (!choose(owner,cmd,target,path.ptr,afterRecovery) || !canLeave(owner,e)) return false;
            if (!loadProject(target.ptr,incoming,&baseline))
            {
                error(owner,"Could not open this drawing. Check the file, format version and size. Your current canvas is unchanged."w);
                return false;
            }
            e.load(incoming.content(),incoming.layers);
            path = target;
            initialized = false;
            return true;
        }
        const cropped = cmd == Command.pngRegion;
        if (cropped && !region.pixels(e.layers.page,scale).valid()) return false;
        if (!cropped && cmd != Command.png && cmd != Command.pngSize && cmd != Command.svg) return false;
        auto output = CanvasDialog.Request(e.layers.page,Command.pngSize);
        if (cmd == Command.pngSize && !CanvasDialog.chooseSize(owner,output)) return false;
        const format = cropped || cmd == Command.pngSize ? Command.png : cmd;
        if (!choose(owner,cropped ? cmd : format,target,path.ptr,afterRecovery,&output.png,scale,column)) return false;
        const items = e.strokes[0..e.count];
        PngResult size;
        const ok = cropped ? writePngRegion(target.ptr,items,e.layers.page,region,output.png,&size,scale) :
            format == Command.png ? writePngAtSize(target.ptr,items,e.layers.page,output.page,output.anchor,output.png,&size) :
            writeSvg(target.ptr,items,e.layers.page);
        if (size.empty)
            error(owner,"No visible pixels to trim at this size. Show some artwork, increase the size or choose Transparent PNG. No file was written."w);
        else if (!ok) error(owner,"Could not export. Check the output folder and available space."w);
        else if (format == Command.png)
            pngReport = cropped || output.png == PngMode.trimmed ? exportReport(size,output.png == PngMode.trimmed) :
                        output.png == PngMode.white ? "PNG exported on white"w : "Transparent PNG exported"w;
        return ok;
    }

    void close() { baseline.free(); }
}
