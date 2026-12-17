// SPDX-License-Identifier: 0BSD
module studio.brushes;

import studio.curves;
import studio.pencil : Stabilizer;

enum brushCount = 6;
enum string[4] steadyKeys = ["off","low","high","adaptive"];

// Brush settings deliberately exclude document IDs, groups, coats, geometry
// and fill paint. Pressure is always measured across a new full stroke.
struct Brush
{
    float width = 0;
    Profile taper;
    uint rgb;
    int opacity;
    Stabilizer steady;
    Pressure pressure;
    Dynamics dynamics;
    ObjectName title = 0;

    const(wchar)[] caption() const return
    {
        size_t n;
        while (n < nameLimit && title[n]) ++n;
        return title[0..n];
    }

    bool valid() const
    {
        return (!title[0] || validName(caption())) && dynamics.valid() &&
               dynamics.start == 0 && dynamics.end == 1 && validWidth(width) && taper <= Profile.max &&
               rgb <= 0xffffff && opacity >= 0 && opacity <= 100 && steady <= Stabilizer.max &&
               pressure.start == 0 && pressure.end == 1 && pressure.valid(false);
    }

    void configure(ref Style pen) const
    {
        pen.width = width;
        pen.profile = taper;
        pen.paint.outline = true;
        pen.paint.stroke = rgb;
        pen.paint.strokeOpacity = opacity;
    }

    bool apply(ref Stroke target) const
    {
        if (!valid() || !target.editable() || target.closed()) return false;
        configure(target.style);
        target.resetTaper();
        target.pressure = pressure;
        target.dynamics = dynamics;
        return true;
    }
}

struct BrushBook
{
    Brush[brushCount] slots;

    bool extended() const
    {
        foreach (ref slot; slots)
            if (slot.dynamics.active() || slot.title[0] || slot.steady == Stabilizer.adaptive) return true;
        return false;
    }

    bool valid() const
    {
        foreach (ref slot; slots) if (!slot.valid()) return false;
        return true;
    }
}

enum starterBrushes = BrushBook([
    Brush(5,Profile.even,0x242436,100,Stabilizer.off),
    Brush(18,Profile.both,0x1b355e,100,Stabilizer.low),
    Brush(36,Profile.even,0x315ec4,100,Stabilizer.high,Pressure([12,36,68,92,100,91,60,28,8])),
    Brush(54,Profile.even,0x158670,68,Stabilizer.low,Pressure([42,85,100,76,34,52,94,83,30])),
    Brush(28,Profile.end,0xe85232,92,Stabilizer.off,Pressure([80,92,100,86,74,65,58,50,45])),
    Brush(76,Profile.even,0x933bb5,32,Stabilizer.high)
]);
