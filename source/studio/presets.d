// SPDX-License-Identifier: CC0-1.0
module studio.presets;

import studio.curves;
import studio.palette : swatches;
import studio.transform : boundsOf;
import studio.view : Point;

enum personalIndex = 3;
enum presetCount = 6;
immutable string[4] paletteKeys = ["studio", "lagoon", "ember", "personal"];
immutable wstring[4] paletteNames = ["Studio"w, "Lagoon"w, "Ember"w, "Personal"w];
immutable wstring[presetCount][4] presetNames = [
    ["Sky"w, "Petal"w, "Mint"w, "Pearl"w, "Glow"w, "Shade"w],
    ["Pupil"w, "Iris"w, "Tide"w, "Prism"w, "Halo"w, "Gleam"w],
    ["Dusk"w, "Clay"w, "Silk"w, "Honey"w, "Flame"w, "Blush"w],
    ["Slot 1"w, "Slot 2"w, "Slot 3"w, "Slot 4"w, "Slot 5"w, "Slot 6"w]
];

void fitAxis(ref Gradient g, ref const Stroke shape, FillKind kind)
{
    const b = boundsOf(shape);
    const center = b.center();
    const half = clamp((kind == FillKind.linear || b.height() > b.width() ?
        b.height() : b.width())*0.5,0.5,50000);
    g.start = kind == FillKind.linear ? Point(center.x,center.y-half) : center;
    g.end = Point(center.x,center.y+half);
    g.kind = kind;
}

// Unit axes are placeholders. Presets never retain source coordinates or object IDs.
struct Preset
{
    uint first;
    Gradient gradient;

    bool valid() const
    {
        return first <= 0xffffff && gradient.active() && gradient.valid() &&
               gradient.start == Point(0,0) && gradient.end == Point(0,1);
    }

    bool capture(ref const Stroke s)
    {
        if (!s.closed() || !s.style.paint.solid || !s.gradient.active() || !s.gradient.valid()) return false;
        first = s.style.paint.fill;
        gradient = s.gradient;
        gradient.start = Point(0,0);
        gradient.end = Point(0,1);
        return true;
    }

    bool apply(ref Stroke s) const
    {
        if (!valid() || !s.closed() || !s.style.paint.solid || s.locked) return false;
        Gradient next = gradient;
        if (s.gradient.kind == next.kind)
        {
            next.start = s.gradient.start;
            next.end = s.gradient.end;
        }
        else fitAxis(next,s,next.kind);
        if (!next.valid()) return false;
        s.gradient = next;
        s.style.paint.fill = first;
        return true;
    }
}

struct PalettePage
{
    uint[16] colors;
    Preset[presetCount] ramps;

    bool valid() const
    {
        foreach (color; colors) if (color > 0xffffff) return false;
        foreach (ref p; ramps) if (!p.valid()) return false;
        return true;
    }
}

private alias C = ColorStop;
private Preset ramp(FillKind kind, C[] stops...)
{
    Preset p;
    p.first = stops[0].rgb;
    p.gradient = Gradient(kind,stops[$-1].rgb,Point(0,0),Point(0,1));
    p.gradient.startOpacity = stops[0].opacity;
    p.gradient.endOpacity = stops[$-1].opacity;
    p.gradient.interior = cast(int)stops.length-2;
    foreach (i, stop; stops[1..$-1]) p.gradient.middle[i] = stop;
    return p;
}

enum initialPalette = PalettePage(swatches, [
    ramp(FillKind.linear, C(0,0x354397), C(54,0x55b6ec), C(100,0xc3f7ff)),
    ramp(FillKind.linear, C(0,0x702c68), C(38,0xe94e63), C(74,0xff966d), C(100,0xffdebf)),
    ramp(FillKind.linear, C(0,0x174355), C(58,0x299eaa), C(100,0xb5f2bb)),
    ramp(FillKind.radial, C(0,0xffffff), C(34,0xffece9), C(71,0xe2d3ff), C(100,0x7771bd)),
    ramp(FillKind.radial, C(0,0xfffee7), C(37,0xffdf7c,88), C(100,0xff905d,0)),
    ramp(FillKind.linear, C(0,0x18152b,85), C(100,0x342e50,0))
]);

// Six ramps from the original Lagoon Prism eye study.
private enum lagoon = PalettePage([
    0x100e29,0x241f60,0x4d3d98,0x6b48ba,0x8c7dec,0x275bab,0x2975ce,0x78c8ff,
    0x09b3b7,0x43ebeb,0x60f3d0,0xb2f6fb,0xff9d8f,0xffd181,0xfff6a3,0xffffff
], [
    ramp(FillKind.linear, C(0,0x242049), C(26,0x100e29), C(61,0x1f173d),
        C(83,0x44215f,97), C(100,0x295884,84)),
    ramp(FillKind.linear, C(0,0x241f60), C(31,0x4d3d98,94), C(57,0x275bab),
        C(79,0x1688b2,96), C(100,0x285192)),
    ramp(FillKind.linear, C(0,0x613dc1,88), C(21,0x2975ce), C(47,0x09b3b7,96),
        C(73,0x07a2bb), C(100,0x6b48ba,85)),
    ramp(FillKind.linear, C(0,0x8c7dec,95), C(23,0x43ebeb), C(44,0xffda88,92),
        C(57,0xfff4ab,88), C(79,0x53ead0), C(100,0x549cf0,95)),
    ramp(FillKind.radial, C(0,0xfff6a3), C(28,0xffd181), C(48,0xff9d8f,94),
        C(74,0x60f3d0), C(100,0x23cedf)),
    ramp(FillKind.radial, C(0,0xffffff), C(28,0xfffef6), C(57,0xffebd1),
        C(76,0xb2f6fb,96), C(100,0x78c8ff,85))
]);

private enum ember = PalettePage([
    0x2d1f38,0x572a49,0x86344b,0xb54946,0xe76b47,0xf59053,0xffb475,0xffddaa,
    0xfff3d3,0xffdb69,0xeaa640,0xa36b38,0x61382c,0x994878,0xe5829e,0xffc7bc
], [
    ramp(FillKind.linear, C(0,0x2d1f38), C(40,0x994878), C(73,0xe76b47), C(100,0xffdb69)),
    ramp(FillKind.linear, C(0,0x61382c), C(55,0xb54946), C(100,0xffb475)),
    ramp(FillKind.linear, C(0,0x86344b), C(32,0xe5829e), C(46,0xfff3d3), C(76,0xe5829e), C(100,0x994878)),
    ramp(FillKind.radial, C(0,0xfff3d3), C(32,0xffdb69), C(79,0xeaa640), C(100,0xa36b38)),
    ramp(FillKind.radial, C(0,0xffffff), C(18,0xffdb69), C(58,0xe76b47,85), C(100,0x86344b,0)),
    ramp(FillKind.radial, C(0,0xffc7bc,95), C(54,0xe5829e,60), C(100,0xb54946,0))
]);

immutable PalettePage[3] builtins = [initialPalette, lagoon, ember];
