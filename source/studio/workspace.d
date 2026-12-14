// SPDX-License-Identifier: CC0-1.0
module studio.workspace;

import core.sys.windows.windef : HWND;
import studio.platform.direct2d;
import studio.platform.directwrite;
import studio.view;
import studio.curves;
import studio.editor;
import studio.ink : InkCache;

enum Action
{
    none, undo, redo, remove, grid, smaller, actual, larger, fit,
    curve, edit, pan, width, even, start, end, both
}
enum header = 114;
enum footer = 38;

struct Workspace
{
    View view;
    Editor editor;
    Point pointer;
    bool inside, grid, dragging, space;
    Action pressed, focus;

    void resize(uint width, uint height, uint dpi)
    {
        const ratio = dpi / 96.0;
        view.resize(width / ratio, height / ratio - header - footer, header, ratio);
    }

    bool isPan() const { return space || editor.tool == Tool.pan; }
    bool compact() const { return view.width < 1020; }
    bool narrow() const { return view.width < 780; }

    Box button(Action action) const
    {
        const w = cast(float) view.width;
        const r = w - 20;
        if (action >= Action.undo && action <= Action.remove)
        {
            const step = compact() ? 40 : 86;
            const x = r - 338 - (4-cast(int)action)*step;
            return Box(x,14,x+step-4,48);
        }
        if (action >= Action.curve && action <= Action.pan)
        {
            const step = narrow() ? 57 : 82;
            const x = (narrow() ? 10 : 20) + (cast(int)action-Action.curve)*step;
            return Box(x,70,x+step-2,105);
        }
        if (action == Action.width)
        {
            const x = narrow() ? 199.0f : 351.0f;
            return Box(x,70,x+(narrow() ? 100 : (compact() ? 108 : 152)),105);
        }
        if (action >= Action.even)
        {
            const step = compact() ? 56 : 88;
            const x = (narrow() ? 373.0f : (compact() ? 530 : 644)) +
                      (cast(int)action - Action.even)*step;
            return Box(x,70,x+step-2,105);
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

    bool enabled(Action action) const
    {
        if (action == Action.undo) return editor.canUndo();
        if (action == Action.redo) return editor.canRedo();
        if (action == Action.remove) return editor.selected >= 0;
        if (action == Action.smaller) return view.zoom > View.minZoom;
        if (action == Action.larger) return view.zoom < View.maxZoom;
        return true;
    }

    Action hit(Point p) const
    {
        if (p.y >= header) return Action.none;
        foreach (i; 1 .. cast(int)Action.max + 1)
        {
            const b = button(cast(Action)i);
            if (p.x >= b.left && p.x < b.right && p.y >= b.top && p.y < b.bottom)
                return cast(Action)i;
        }
        return Action.none;
    }

    void updateWidth(double x)
    {
        const b = button(Action.width);
        const t = clamp((x-b.left-7)/(b.right-b.left-14),0,1);
        editor.previewWidth(cast(int)(minWidth + t*(maxWidth-minWidth) + 0.5));
    }

    void activate(Action action)
    {
        if (!enabled(action)) return;
        editor.full = false;
        final switch (action)
        {
            case Action.undo:    editor.undo(); break;
            case Action.redo:    editor.redo(); break;
            case Action.remove:  editor.erase(); break;
            case Action.curve:   editor.tool = Tool.curve; break;
            case Action.edit:    editor.tool = Tool.edit; break;
            case Action.pan:     editor.tool = Tool.pan; break;
            case Action.width:   focus = Action.width; break;
            case Action.even: case Action.start: case Action.end: case Action.both:
                editor.setProfile(cast(Profile)(cast(int)action - Action.even));
                break;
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
    private InkCache paths;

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
        paths.trim(0);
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
            const drawn = canvas(ui);
            toolbar(ui);
            status(ui);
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

    private bool canvas(ref const Workspace ui)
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
        target.pushClip(&page,1);
        const ok = paths.draw(factory,target,ink(0x1b1b25),ui.view,
                              ui.editor.strokes[0 .. ui.editor.count]);
        target.popClip();
        if (ui.editor.selected >= 0 && ui.editor.tool != Tool.pan && !ui.dragging)
            controls(ui,ui.editor.strokes[ui.editor.selected]);
        target.popClip();
        return ok;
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
        rect(Box(0,61,w,62), border);

        // Three folded lines form the studio mark.
        foreach (i; 0 .. 3)
        {
            const y = 24.0f + i * 7;
            const tone = i == 0 ? 0xffc19b : (i == 1 ? accent : 0xf67252);
            line(21,y+3,33,y-3,tone,3.8f);
            line(31.5f,y-3,44,y+3,tone,3.8f);
        }
        label(w < 740 ? "Genesis"w : "Genesis Art Studio"w, title, Box(57,0,231,62), light);
        if (w >= 970)
        {
            rect(Box(230,21,231,41), border);
            label("1600 × 1000 px"w, caption, Box(250,0,390,62), muted);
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

    private void strokeTools(ref const Workspace ui, Action hover)
    {
        rect(Box(0,62,cast(float)ui.view.width,header),0x2b2c33);
        rect(Box(0,header-1,cast(float)ui.view.width,header),border);
        const profile = ui.button(Action.even);
        const last = ui.button(Action.both);
        const tools = ui.button(Action.curve);
        const pan = ui.button(Action.pan);
        panel(Box(tools.left-2,68,pan.right+2,107),8,0x1e1f25);
        panel(Box(profile.left-2,68,last.right+2,107),8,0x1e1f25);
        const style = ui.editor.style();
        foreach (i; cast(int)Action.curve .. cast(int)Action.max+1)
        {
            const action = cast(Action)i;
            const b = ui.button(action);
            const hot = hover == action;
            if (action == Action.width)
            {
                if (!ui.narrow()) label("Width"w,caption,Box(b.left-49,70,b.left,105),muted);
                const x = b.left+7 + (style.width-minWidth)*(b.right-b.left-14)/(maxWidth-minWidth);
                panel(Box(b.left+6,86,b.right-6,89),1.5f,0x51525d);
                rect(Box(b.left+6,86,x,89),accent);
                auto dial = Oval(XY(x,87.5f),6,6);
                target.fillEllipse(&dial,ink(hot ? 0xffbd9c : accent));
                panel(Box(b.right+6,74,b.right+62,101),5,0x1e1f25);
                Label num;
                num.number(style.width);
                num.data[num.count++] = ' ';
                num.data[num.count++] = 'p';
                num.data[num.count++] = 'x';
                label(num.text(),buttonFont,Box(b.right+6,74,b.right+62,101),light);
            }
            else
            {
                const tool = action < Action.width;
                const on = tool ? i-Action.curve == cast(int)(ui.space ? Tool.pan : ui.editor.tool)
                                : i-Action.even == cast(int)style.profile;
                const tone = on ? accent : (hot ? light : muted);
                if (on || hot)
                    panel(b,6,on ? 0x503630 : 0x383942);
                const icon = tool ? !ui.narrow() : !ui.compact();
                const x = b.left + 17;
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
                    else
                    {
                        const example = Style(7,cast(Profile)(i-Action.even));
                        foreach (column; 0 .. 23)
                        {
                            const thickness = cast(float)example.radius((column+0.5)/23);
                            rect(Box(x-9+column,87.5f-thickness,x-8+column,87.5f+thickness),tone);
                        }
                    }
                }
                const text = action == Action.curve ? "Curve"w : action == Action.edit ? "Edit"w :
                             action == Action.pan ? "Pan"w : action == Action.even ? "Even"w :
                             action == Action.start ? "Start"w : action == Action.end ? "End"w : "Both"w;
                label(text,buttonFont,Box(b.left+(icon ? 25 : 0),70,b.right,105),tone);
            }
            if (ui.focus == action) panel(b,6,accent,true);
        }
        if (!ui.narrow()) rect(Box(281,75,282,100),0x474852);
        if (!ui.compact()) label("Taper"w,caption,Box(596,70,644,105),muted);
        if (ui.view.width > 1140)
        {
            const r = cast(float)ui.view.width-20;
            const active = ui.editor.selected >= 0;
            Label n;
            n.number(active ? ui.editor.strokes[ui.editor.selected].id : ui.editor.count);
            label(active ? "Curve"w : "Curves"w,caption,Box(r-94,70,r-46,105),muted);
            label(n.text(),buttonFont,Box(r-46,70,r,105),active ? accent : light);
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
        const hit = ui.inside ? ui.hit(ui.pointer) : Action.none;
        const hint = ui.editor.full ? "512 curves reached. Remove a curve to continue."w :
            ui.dragging || ui.isPan() ? "Drag to pan   /   Scroll to zoom   /   0 to fit"w :
            hit == Action.curve ? "Curve   /   B     Drag from the first anchor to the last"w :
            hit == Action.edit ? "Edit   /   V     Select a stroke or drag to move it"w :
            hit == Action.width || ui.focus == Action.width ? "Drag or scroll over the slider to adjust stroke width"w :
            hit == Action.remove ? "Delete the selected curve   /   Delete"w :
            hit == Action.undo ? "Undo the last change   /   Ctrl + Z"w :
            hit == Action.redo ? "Redo the last change   /   Ctrl + Y"w :
            hit >= Action.even ? "Choose which ends taper to a point"w :
            ui.editor.selected >= 0 ? "Drag squares to move anchors or circles to bend"w :
            ui.editor.tool == Tool.edit ? "Click a stroke to edit it or drag to move it"w :
            "Drag to draw a curve, then pull the round handles"w;
        label(hint,caption,Box(43,t,416,t+footer),ui.editor.full ? accent : muted);
        if (w >= 890)
        {
            panel(Box(416,cy-10,464,cy+10),4,0x53545c,true);
            label("Space"w,keyFont,Box(416,cy-10,464,cy+10),light);
            label("+ drag to pan"w,caption,Box(473,t,568,t+footer),muted);
            key("0"w,586,cy);
            label("Fit"w,caption,Box(615,t,658,t+footer),muted);
        }
        if (w > 1100)
        {
            key("G"w,669,cy);
            label("Grid"w,caption,Box(698,t,744,t+footer),muted);
            label("Session only"w,caption,Box(w-300,t,w-205,t+footer),accent);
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
