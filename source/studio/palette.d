// SPDX-License-Identifier: CC0-1.0
module studio.palette;

enum Channel { stroke, fill }

// Store straight RGB, coverage percentages and on/off switches independently.
immutable uint[16] swatches = [
    0x1b1b25, 0x626678, 0xffffff, 0xffdebf, 0xff966d, 0xe94e63, 0xc13e87, 0x8248b4,
    0x5248be, 0x4777de, 0x77c8f2, 0x299eaa, 0x6ac99c, 0xb5d85e, 0xffcc53, 0x9b6348
];

uint swapRedBlue(uint rgb)
{
    return ((rgb & 255) << 16) | (rgb & 0xff00) | ((rgb >> 16) & 255);
}

struct Paint
{
    uint stroke = 0x1b1b25;
    uint fill = 0x77c8f2;
    bool outline = true;
    bool solid = true;
    int strokeOpacity = 100;
    int fillOpacity = 100;

    bool translucent() const { return strokeOpacity != 100 || fillOpacity != 100; }
    int opacity(Channel which) const { return which == Channel.stroke ? strokeOpacity : fillOpacity; }

    bool setOpacity(Channel which, int percent)
    {
        if (percent < 0 || percent > 100) return false;
        if (which == Channel.stroke) strokeOpacity = percent;
        else fillOpacity = percent;
        return true;
    }

    bool visible(Channel which) const { return which == Channel.stroke ? outline : solid; }
    uint rgb(Channel which) const { return which == Channel.stroke ? stroke : fill; }

    void set(Channel which, uint color)
    {
        if (which == Channel.stroke)
        {
            stroke = color & 0xffffff;
            outline = true;
        }
        else
        {
            fill = color & 0xffffff;
            solid = true;
        }
    }

    bool canHide(Channel which) const
    {
        return which == Channel.stroke ? solid : outline;
    }

    void hide(Channel which)
    {
        if (!canHide(which)) return;
        if (which == Channel.stroke) outline = false;
        else solid = false;
    }
}
