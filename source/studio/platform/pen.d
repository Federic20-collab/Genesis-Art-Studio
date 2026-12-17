// SPDX-License-Identifier: 0BSD
module studio.platform.pen;

import core.sys.windows.windef : HWND, POINT, BOOL;
import core.sys.windows.winuser : ScreenToClient;
import studio.view : Point, View;
import studio.editor : Editor;

// The Windows DMD distribution links User32 but does not declare these
// pointer structures in every version of its headers. The build is x64.
enum penUpdate = 0x245, penDown = 0x246, penUp = 0x247;
enum penEnter = 0x249, penLeave = 0x24a, penCaptureChanged = 0x24c;

struct PointerInfo
{
    uint kind, id, frame, flags;
    void* device;
    HWND target;
    POINT pixel, metric, rawPixel, rawMetric;
    uint time, history;
    int data;
    uint keys;
    ulong counter;
    uint change;
}

struct PenPacket
{
    PointerInfo pointer;
    uint flags, mask, pressure, rotation;
    int tiltX, tiltY;

    bool cancelled() const { return (pointer.flags & 0x8000) != 0; }
    bool contact() const { return (pointer.flags & 4) != 0; }

    ubyte level(ubyte previous = 100) const
    {
        // A lift often reports zero. Keep the final contact width.
        if (!contact() || !(mask & 1)) return previous;
        if (pressure >= 1024) return 100;
        const percent = (pressure*100+512)/1024;
        return cast(ubyte)(percent ? percent : 1);
    }

    bool local(HWND window, double ratio, out Point p) const
    {
        POINT pt = pointer.pixel;
        if (!ScreenToClient(window,&pt)) return false;
        p = Point(pt.x/ratio,pt.y/ratio);
        return true;
    }
}

static assert(PointerInfo.sizeof == 96 && PenPacket.sizeof == 120);
static assert(PointerInfo.pixel.offsetof == 32 && PenPacket.pressure.offsetof == 104);

private extern(Windows) BOOL GetPointerPenInfo(uint id, PenPacket* info);
private extern(Windows) BOOL GetPointerPenInfoHistory(uint id, uint* count, PenPacket* info);

bool readPen(uint id, out PenPacket info)
{
    return GetPointerPenInfo(id,&info) && info.pointer.kind == 3 && info.pointer.id == id;
}

// Slot zero is delivered by the host. Preserve the contacts leading up
// to it, including a final history batch whose newest packet is a lift.
void queueContacts(ref Editor editor, ref const View view, uint id, const(PenPacket)[] packets,
                   POINT offset, ref ubyte level)
{
    if (packets.length <= 1) return;
    foreach_reverse (ref sample; packets[1..$])
    {
        if (sample.pointer.id != id || sample.pointer.kind != 3 ||
            !sample.contact() || sample.cancelled()) continue;
        const pixel = sample.pointer.pixel;
        const past = Point((pixel.x+offset.x)/view.pixelRatio,(pixel.y+offset.y)/view.pixelRatio);
        level = sample.level(level);
        editor.inputMillis = sample.pointer.time;
        editor.queuePen(view,past,level);
    }
}

// History is newest first, including the current packet. Consume the
// bounded tail in reverse order before fitting the preview once.
uint readHistory(uint id, PenPacket[] packets)
{
    uint n = cast(uint)packets.length;
    if (!GetPointerPenInfoHistory(id,&n,packets.ptr)) return 0;
    return n > packets.length ? cast(uint)packets.length : n;
}
