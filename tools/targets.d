// SPDX-License-Identifier: 0BSD
module tools.targets;

struct Target
{
    string name, entry;
    string[] sources, libraries, linkOnly;
    bool standard() const { return !entry.length; }
    bool windowed() const { return name=="studio"; }
}

Target[] targets()
{
    Target[] list;
    void add(string name,string entry,string[] sources,string[] libraries,string[] linkOnly=null)
    {
        list~=Target(name,entry,sources,libraries,linkOnly);
    }
    auto platform = "source/studio/platform";
    auto view = "source/studio/view.d";
    auto startup = platform~"/startup.d";
    auto d2d = platform~"/direct2d.d";
    auto native = ["kernel32","user32","d2d1"];
    add("windows_probe", "probeEntry", ["tests/windows_probe.d", d2d], native);
    add("view_tests", "viewTestEntry", ["tests/view_tests.d", view, startup], ["kernel32"]);
    auto curves = "source/studio/curves.d";
    auto editor = "source/studio/editor.d";
    auto geometry = ["source/studio/pose.d", "source/studio/presets.d", "source/studio/contour.d",
        "source/studio/palette.d", "source/studio/transform.d", "source/studio/nodes.d",
        "source/studio/history.d", "source/studio/selection.d", "source/studio/groups.d",
        "source/studio/mirror.d", "source/studio/pencil.d", "source/studio/eraser.d", "source/studio/brushes.d",
        "source/studio/layers.d"];
    auto testInputs = [curves, editor, view, startup] ~ geometry;
    auto paint = ["source/studio/raster.d","source/studio/paintfile.d","source/studio/finish.d","source/studio/surface.d","source/studio/atlas.d"];
    add("raster_tests", "rasterEntry", ["tests/raster_tests.d","source/studio/document.d",platform~"/files.d"] ~ paint ~ testInputs, ["kernel32"]);
    add("curve_tests", "curveTestEntry", ["tests/curve_tests.d"] ~ testInputs, ["kernel32"]);
    add("shape_tests", "shapeTestEntry", ["tests/shape_tests.d"] ~ testInputs, ["kernel32"]);
    auto objects = "source/studio/objects.d";
    add("stop_tests", "stopTestEntry", ["tests/stop_tests.d"] ~ testInputs, ["kernel32"]);
    add("gradient_tests", "gradientTestEntry", ["tests/gradient_tests.d"] ~ testInputs, ["kernel32"]);
    add("opacity_tests", "opacityTestEntry", ["tests/opacity_tests.d"] ~ testInputs, ["kernel32"]);
    add("group_tests", "groupTestEntry", ["tests/group_tests.d", objects] ~ testInputs, ["kernel32"]);
    add("selection_tests", "selectionTestEntry", ["tests/selection_tests.d", objects] ~ testInputs, ["kernel32"]);
    add("history_tests", "historyTestEntry", ["tests/history_tests.d"] ~ testInputs, ["kernel32"]);
    add("node_tests", "nodeTestEntry", ["tests/node_tests.d"] ~ testInputs, ["kernel32"]);
    add("transform_tests", "transformTestEntry", ["tests/transform_tests.d"] ~ testInputs, ["kernel32"]);
    add("object_tests", "objectTestEntry", ["tests/object_tests.d", objects] ~ testInputs, ["kernel32"]);
    auto preview = "source/studio/preview.d";
    auto documents = [preview, "source/studio/document.d", "source/studio/svg.d", platform~"/files.d", platform~"/png.d"];
    add("pencil_tests", "pencilTestEntry", ["tests/pencil_tests.d", "source/studio/document.d", platform~"/files.d"] ~ testInputs, ["kernel32"]);
    auto pen = platform~"/pen.d";
    add("pressure_tests", "pressureTestEntry", ["tests/pressure_tests.d", pen, "source/studio/document.d",
        platform~"/files.d"] ~ testInputs, ["kernel32","user32"]);
    add("eraser_tests", "eraserTestEntry", ["tests/eraser_tests.d", "source/studio/document.d", platform~"/files.d"] ~ testInputs, ["kernel32"]);
    add("mirror_tests", "mirrorTestEntry", ["tests/mirror_tests.d", "source/studio/document.d", platform~"/files.d"] ~ testInputs, ["kernel32"]);
    auto workspaceTests = ["tests/workspace_tests.d", "source/studio/workspace.d", d2d,
        platform~"/directwrite.d", "source/studio/ink.d", objects, preview, "source/studio/document.d",
        platform~"/files.d", platform~"/png.d"] ~ testInputs;
    add("workspace_tests", "workspaceTestEntry", workspaceTests, ["kernel32","d2d1","dwrite","ole32"]);
    auto paintDesk = ["source/studio/desktop.d","source/studio/ground.d"] ~ paint;
    auto paintSession = ["source/studio/paintlive.d"] ~ paintDesk;
    add("ground_tests", "groundEntry", ["tests/ground_tests.d"] ~ paintSession ~ workspaceTests[1..$], ["kernel32","d2d1","ole32"], ["dwrite"]);
    add("atlas_tests", "atlasEntry", ["tests/atlas_tests.d"] ~ paintSession ~ workspaceTests[1..$], ["kernel32","d2d1","ole32"], ["dwrite"]);
    add("surface_tests", "surfaceEntry", ["tests/surface_tests.d"] ~ paintSession ~ workspaceTests[1..$], ["kernel32","d2d1","ole32"], ["dwrite"]);
    add("finish_tests", "finishEntry", ["tests/finish_tests.d"] ~ paintSession ~ workspaceTests[1..$], ["kernel32","d2d1","ole32"], ["dwrite"]);
    add("paint_live_tests", "paintLiveEntry", ["tests/paint_live_tests.d"] ~ paintSession ~ workspaceTests[1..$], ["kernel32","d2d1","dwrite","ole32"]);
    add("desktop_tests", "desktopEntry", ["tests/desktop_tests.d"] ~ paintDesk ~ workspaceTests[1..$], ["kernel32","d2d1","dwrite","ole32"]);
    add("production_tests", "productionEntry", ["tests/production_tests.d"] ~ workspaceTests[1..$], ["kernel32","d2d1","dwrite","ole32"]);
    auto documentTests = ["tests/document_tests.d", d2d, "source/studio/ink.d", platform~"/viewset.d", platform~"/swatchfile.d"] ~ testInputs ~ documents;
    add("document_tests", "documentTestEntry", documentTests, ["kernel32","d2d1","ole32","advapi32"]);
    auto eyeTests = ["tests/eye_tests.d", d2d, "source/studio/ink.d"] ~ testInputs ~ documents;
    add("eye_tests", "eyeTestEntry", eyeTests, ["kernel32","d2d1","ole32"]);
    auto sampleTests = ["tests/sample_tests.d", d2d, "source/studio/ink.d"] ~ testInputs ~ documents;
    add("sample_tests", "sampleTestEntry", sampleTests, ["kernel32","d2d1","ole32"]);
    auto swatchFile = platform~"/swatchfile.d";
    auto presetTests = ["tests/preset_tests.d", swatchFile, "source/studio/document.d", platform~"/files.d"] ~ testInputs;
    add("preset_tests", "presetTestEntry", presetTests, ["kernel32"]);
    auto dialogTests = ["tests/expression_tests.d", platform~"/dialogs.d", platform~"/viewset.d",
        platform~"/recovery.d", swatchFile, d2d, "source/studio/ink.d"] ~ testInputs ~ documents;
    add("expression_tests", "dialogCheckEntry", dialogTests, ["kernel32","user32","ole32","d2d1"], ["comdlg32","advapi32"]);
    auto brushTests = ["tests/brush_tests.d", swatchFile, "source/studio/document.d", platform~"/files.d"] ~ testInputs;
    add("brush_tests", "brushTestEntry", brushTests, ["kernel32"]);
    auto live = "source/studio/live.d";
    auto liveTests = ["tests/live_tests.d", live, swatchFile, preview, "source/studio/document.d", platform~"/files.d"] ~ testInputs;
    add("live_tests", "liveTestEntry", liveTests, ["kernel32"]);
    add("pose_tests", "poseEntry", ["tests/pose_tests.d"] ~ liveTests[1..$], ["kernel32"]);
    auto capacityTests = ["tests/capacity_tests.d", objects] ~ liveTests[1..$];
    add("capacity_tests", "capacityTestEntry", capacityTests, ["kernel32"]);
    auto profileSources = ["tests/scale_profile.d", live, swatchFile] ~ workspaceTests[1..$];
    foreach(name;["phase156-1024","phase156-2048"])
        add(name,"profileEntry",profileSources,["kernel32","d2d1","dwrite","ole32"]);
    auto detailSources = ["tests/detail_profile.d", live, swatchFile, d2d, "source/studio/ink.d"] ~ testInputs ~ documents;
    foreach(name;["phase158-standard","phase158-wide","phase158-combined"])
        add(name,"detailEntry",detailSources,["kernel32","d2d1","ole32"]);
    add("width_tests", "widthEntry", ["tests/width_tests.d", d2d, "source/studio/ink.d"] ~ testInputs ~ documents, ["kernel32","d2d1","ole32"]);
    auto recovery = platform~"/recovery.d";
    add("endurance_tests", "enduranceEntry", ["tests/endurance_tests.d", recovery, "source/studio/document.d",
        platform~"/files.d"] ~ testInputs, ["kernel32"]);
    auto recoveryTests = ["tests/recovery_tests.d", recovery, "source/studio/document.d", platform~"/files.d"] ~ testInputs;
    add("recovery_tests", "recoveryTestEntry", recoveryTests, ["kernel32"]);
    auto bridge = ["tests/bridge_fixture.d", live, swatchFile] ~ paintSession ~ workspaceTests[1..$];
    add("bridge_fixture", "bridgeTestEntry", bridge, ["kernel32","d2d1","dwrite","ole32"]);
    auto assistant = ["assistant/server.d","assistant/live.d","assistant/paint.d","assistant/catalog.d","assistant/tools.d",
        "assistant/pipe.d","assistant/review.d", "source/studio/document.d", curves, view,
        "source/studio/pose.d", "source/studio/contour.d", "source/studio/palette.d", "source/studio/layers.d",
        platform~"/files.d"];
    auto runtime = ["kernel32","advapi32","shell32","msvcrt","ucrtbase"];
    add("studio-mcp", "", assistant, runtime);
    add("mcp_tests", "", assistant ~ "tests/mcp_tests.d", runtime);
    auto sheet = ["assistant/sheet.d","assistant/scene.d","source/studio/document.d","source/studio/ink.d",
        "source/studio/preview.d","source/studio/platform/png.d","source/studio/platform/files.d",
        "source/studio/platform/swatchfile.d","source/studio/platform/direct2d.d","source/studio/curves.d",
        "source/studio/view.d","source/studio/pose.d","source/studio/presets.d","source/studio/contour.d",
        "source/studio/palette.d","source/studio/transform.d","source/studio/selection.d",
        "source/studio/pencil.d","source/studio/brushes.d","source/studio/layers.d","source/studio/mirror.d"];
    add("studio-sheet", "", sheet, runtime ~ ["d2d1","ole32"]);
    auto sources = ["source/app.d", platform~"/viewset.d", pen, "source/studio/workspace.d", view, startup, d2d,
        platform~"/directwrite.d", curves, editor, "source/studio/ink.d", platform~"/dialogs.d", live,
        swatchFile, platform~"/link.d", objects, recovery] ~ geometry ~ documents;
    add("studio", "studioEntry", sources ~ paintSession, native ~ ["dwrite","dwmapi","comdlg32","ole32","advapi32","gdi32"]);
    return list;
}
