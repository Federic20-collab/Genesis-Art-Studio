// SPDX-License-Identifier: CC0-1.0
module studio.workspace;

import core.sys.windows.windef : HWND;
import studio.platform.direct2d;
import studio.platform.directwrite;
import studio.view;

enum Action { none, grid, smaller, actual, larger, fit }
enum header = 62;
enum footer = 38;

struct Workspace
{
    View view;
    Point pointer;
    bool inside, grid, dragging;
    Action pressed, focus;

    void resize(uint width, uint height, uint dpi)
    {
        const ratio = dpi / 96.0;
        view.resize(width / ratio, height / ratio - header - footer, header, ratio);
    }

    Box button(Action action) const
    {
        const r = cast(float) view.width - 20;
        final switch (action)
        {
            case Action.grid:    return Box(r-321, 14, r-244, 48);
            case Action.smaller: return Box(r-224, 14, r-188, 48);
            case Action.actual:  return Box(r-188, 14, r-114, 48);
            case Action.larger:  return Box(r-114, 14, r-78, 48);
            case Action.fit:     return Box(r-68, 14, r, 48);
            case Action.none:    return Box(0,0,0,0);
        }
    }

    Action hit(Point p) const
    {
        foreach (i; 1 .. cast(int)Action.max + 1)
        {
            const b = button(cast(Action)i);
            if (p.x >= b.left && p.x < b.right && p.y >= b.top && p.y < b.bottom)
                return cast(Action)i;
        }
        return Action.none;
    }

    void activate(Action action)
    {
        final switch (action)
        {
            case Action.grid:    grid = !grid; break;
            case Action.smaller: view.wheel(view.midpoint(), -120); break;
            case Action.larger:  view.wheel(view.midpoint(), 120); break;
            case Action.fit:     view.fit(); break;
            case Action.actual:  view.actualSize(); break;
            case Action.none:    break;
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
    wchar[24] data = void;
    uint count;

    void number(uint n)
    {
        if (n >= 10) number(n / 10);
        data[count++] = cast(wchar)('0' + n % 10);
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
    private WriteFactory writing;
    private TextFormat title, caption, buttonFont, keyFont;
    private Pixels size;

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
        auto initial = color(light);
        if (target.createSolidBrush(&initial, null, &brush) < 0)
        {
            discard();
            return false;
        }
        return true;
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
            canvas(ui);
            toolbar(ui);
            status(ui);
            const hr = target.end(null, null);
            if (hr >= 0) return true;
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

    private void canvas(ref const Workspace ui)
    {
        const view = ui.view;
        const w = cast(float)view.width;
        const bottom = cast(float)(header + view.height);
        auto clip = Box(0, header, w, bottom);
        target.pushClip(&clip, 1);
        const a = view.screen(Point());
        const b = view.screen(Point(Sheet.width, Sheet.height));
        const page = Box(cast(float)a.x, cast(float)a.y, cast(float)b.x, cast(float)b.y);

        // A quiet pasteboard texture stays fixed while the page moves.
        ink(0x32333b);
        for (float y = header + 12; y < bottom; y += 24)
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
        rect(page, 0xffffff);
        if (ui.grid) drawGrid(ui.view, page, clip);
        target.popClip();
    }

    private void drawGrid(ref const View view, Box page, Box clip)
    {
        target.pushClip(&page, 1);
        target.antialias(1);
        const step = view.gridSpacing();
        const stroke = cast(float)(1 / view.pixelRatio);
        // Only ranges intersecting the viewport are submitted to the driver.
        for (int i = 1; i * step < Sheet.width; ++i)
        {
            const x = cast(float)view.screen(Point(i*step, 0)).x;
            if (x >= clip.left && x < clip.right)
                line(x, clip.top, x, clip.bottom, i % 4 ? 0xe9ebef : 0xd4d8df, stroke);
        }
        for (int i = 1; i * step < Sheet.height; ++i)
        {
            const y = cast(float)view.screen(Point(0, i*step)).y;
            if (y >= clip.top && y < clip.bottom)
                line(clip.left, y, clip.right, y, i % 4 ? 0xe9ebef : 0xd4d8df, stroke);
        }
        target.antialias(0);
        target.popClip();
    }

    private void toolbar(ref const Workspace ui)
    {
        const w = cast(float)ui.view.width;
        rect(Box(0,0,w,header), chrome);
        rect(Box(0,header-1,w,header), border);

        // Three folded lines form the studio mark.
        foreach (i; 0 .. 3)
        {
            const y = 24.0f + i * 7;
            const tone = i == 0 ? 0xffc19b : (i == 1 ? accent : 0xf67252);
            line(21,y+3,33,y-3,tone,3.8f);
            line(31.5f,y-3,44,y+3,tone,3.8f);
        }
        label("Genesis Art Studio"w, title, Box(57,0,231,header), light);
        if (w >= 738)
        {
            rect(Box(230,21,231,41), border);
            label("1600 × 1000 px"w, caption, Box(250,0,390,header), muted);
        }
        const start = ui.button(Action.smaller);
        const finish = ui.button(Action.larger);
        panel(Box(start.left,start.top,finish.right,finish.bottom), 7, 0x191a20);
        rect(Box(start.left-11,20,start.left-10,42), border);
        const hover = ui.inside && !ui.dragging ? ui.hit(ui.pointer) : Action.none;
        foreach (i; 1 .. cast(int)Action.max + 1)
        {
            const action = cast(Action)i;
            const b = ui.button(action);
            const hot = hover == action;
            const down = ui.pressed == action && hot;
            const on = (action == Action.grid && ui.grid) || (action == Action.fit && ui.view.fitted);
            const fg = on ? accent : (hot || action != Action.grid ? light : muted);
            if (hot || on || action == Action.fit)
                panel(b, 7, down ? 0x58413a : (hot ? 0x414149 : (on ? 0x49332e : 0x34353e)));
            if (ui.focus == action) panel(b, 7, accent, true);
            const x = (b.left + b.right) / 2;
            final switch (action)
            {
                case Action.grid:
                    foreach (n; 0 .. 2) foreach (m; 0 .. 2)
                    {
                        const l = b.left + 10 + m * 8;
                        const t = 24.5f + n * 8;
                        panel(Box(l,t,l+5,t+5), 1, fg, true);
                    }
                    label("Grid"w, buttonFont, Box(b.left+24,b.top,b.right,b.bottom), fg);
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
                case Action.none: break;
            }
        }
    }

    private void status(ref const Workspace ui)
    {
        const w = cast(float)ui.view.width;
        const t = cast(float)(ui.view.top + ui.view.height);
        const cy = t + footer / 2;
        rect(Box(0,t,w,t+footer), chrome);
        rect(Box(0,t,w,t+1), border);
        panel(Box(22,cy-8,33,cy+8),5,accent,true);
        line(27.5f,cy-5,27.5f,cy-1,accent);
        label(ui.dragging ? "Panning"w : "Drag to pan"w, caption, Box(43,t,123,t+footer), muted);
        rect(Box(129,cy-7,130,cy+7), border);
        label("Scroll to zoom"w, caption, Box(145,t,250,t+footer), muted);
        if (w > 708)
        {
            key("1"w, 264, cy);
            label("Actual size"w, caption, Box(293,t,370,t+footer), muted);
            key("0"w, 384, cy);
            label("Fit"w, caption, Box(413,t,458,t+footer), muted);
        }

        const p = ui.view.document(ui.pointer);
        const active = ui.inside && ui.view.contains(ui.pointer) &&
            p.x >= 0 && p.x < Sheet.width && p.y >= 0 && p.y < Sheet.height;
        foreach (axis; 0 .. 2)
        {
            const x = w - 188 + axis*72;
            label(axis ? "Y"w : "X"w, keyFont, Box(x,t,x+14,t+footer), 0x969aa8);
            Label pos;
            if (active) pos.number(cast(uint)(axis ? p.y : p.x));
            label(active ? pos.text() : "—"w, caption, Box(x+21,t,x+70,t+footer), light);
        }
        label("px"w, caption, Box(w-37,t,w-12,t+footer), muted);
    }

    private void key(const(wchar)[] s, float x, float y)
    {
        const b = Box(x,y-10,x+20,y+10);
        panel(b,4,0x53545c,true);
        label(s,keyFont,b,light);
    }
}
