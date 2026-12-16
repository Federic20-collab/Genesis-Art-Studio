// SPDX-License-Identifier: 0BSD
module studio.palette;

enum Channel { stroke, fill }

// Store straight RGB, coverage percentages and on/off switches independently.
immutable uint[16] swatches = [
    0x1b1b25, 0x626678, 0xffffff, 0xffdebf, 0xff966d, 0xe94e63, 0xc13e87, 0x8248b4,
    0x5248be, 0x4777de, 0x77c8f2, 0x299eaa, 0x6ac99c, 0xb5d85e, 0xffcc53, 0x9b6348
];

wchar[8] colorCode(uint rgb) nothrow
{
    wchar[8] text;
    text[0] = '#';
    foreach (i; 0 .. 6) text[6-i] = "0123456789ABCDEF"w[(rgb >> (4*i)) & 15];
    text[7] = 0;
    return text;
}

bool parseColorCode(const(wchar)[] text, out uint rgb) nothrow
{
    if (text.length == 7 && text[0] == '#') text = text[1..$];
    if (text.length != 6) return false;
    uint value;
    foreach (c; text)
    {
        value <<= 4;
        if (c >= '0' && c <= '9') value |= c-'0';
        else if (c >= 'a' && c <= 'f') value |= c-'a'+10;
        else if (c >= 'A' && c <= 'F') value |= c-'A'+10;
        else return false;
    }
    rgb = value;
    return true;
}

uint swapRedBlue(uint rgb) nothrow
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
