// SPDX-License-Identifier: CC0-1.0
module app;

import core.sys.windows.windef;
import core.sys.windows.winuser;
import core.sys.windows.winbase : ExitProcess, GetModuleHandleW;
import studio.platform.direct2d : Pixels;
import studio.view;
import studio.workspace;

private extern(Windows)
{
    BOOL SetProcessDpiAwarenessContext(void*);
    UINT GetDpiForWindow(HWND);
    UINT GetDpiForSystem();
    int DwmSetWindowAttribute(HWND, uint, const(void)*, uint);
}

private enum dpiChanged = 0x02E0;
private enum appName = "Genesis Art Studio"w;
private enum windowClass = "GenesisArtWorkspace"w;

private struct Studio
{
    HWND window;
    Renderer renderer;
    Workspace ui;
    Pixels pixels;
    uint dpi = 96;
    uint held;
    View beforeDrag;
    HCURSOR arrow, hand, move;
    bool tracking;

    void refresh()
    {
        InvalidateRect(window, null, FALSE);
    }

    void layout()
    {
        RECT bounds;
        if (!GetClientRect(window, &bounds)) return;
        pixels = Pixels(bounds.right, bounds.bottom);
        if (pixels.w && pixels.h) ui.resize(pixels.w, pixels.h, dpi);
        refresh();
    }

    void setCursor()
    {
        const overButton = ui.hit(ui.pointer) != Action.none;
        SetCursor(ui.dragging ? move : (overButton ? hand :
            (ui.view.contains(ui.pointer) ? move : arrow)));
    }

    Point local(LPARAM coordinates)
    {
        const x = cast(short) coordinates;
        const y = cast(short)(coordinates >> 16);
        return Point(x / ui.view.pixelRatio, y / ui.view.pixelRatio);
    }

    void pointerMove(Point p)
    {
        if (ui.dragging) ui.view.pan(p.x - ui.pointer.x, p.y - ui.pointer.y);
        ui.inside = true;
        ui.pointer = p;
        if (!tracking)
        {
            auto request = TRACKMOUSEEVENT(TRACKMOUSEEVENT.sizeof, TME_LEAVE, window, 0);
            tracking = TrackMouseEvent(&request) != 0;
        }
        setCursor();
        refresh();
    }

    void down(uint message, Point p)
    {
        if (held) return;
        SetFocus(window);
        ui.focus = Action.none;
        pointerMove(p);
        if (ui.view.contains(p))
        {
            beforeDrag = ui.view;
            ui.dragging = true;
        }
        else if (message == WM_LBUTTONDOWN && ui.hit(p) != Action.none)
            ui.pressed = ui.hit(p);
        else return;
        held = message;
        SetCapture(window);
        setCursor();
    }

    void stopGesture(bool revert = false)
    {
        if (ui.dragging && revert) ui.view = beforeDrag;
        ui.dragging = false;
        ui.pressed = Action.none;
        held = 0;
        if (GetCapture() == window) ReleaseCapture();
        refresh();
    }

    void up(uint downMessage, Point p)
    {
        if (held != downMessage) return;
        pointerMove(p);
        const action = ui.pressed;
        stopGesture();
        if (action != Action.none && ui.hit(p) == action) ui.activate(action);
        setCursor();
    }

    void wheel(WPARAM wp, LPARAM lp)
    {
        if (held) return;
        POINT screen;
        screen.x = cast(short)lp;
        screen.y = cast(short)(lp >> 16);
        if (!ScreenToClient(window, &screen)) return;
        const p = Point(screen.x / ui.view.pixelRatio, screen.y / ui.view.pixelRatio);
        if (!ui.view.contains(p)) return;
        ui.view.wheel(p, cast(short)(wp >> 16));
        pointerMove(p);
    }

    bool key(WPARAM code)
    {
        if (code == VK_ESCAPE)
        {
            stopGesture(true);
            ui.focus = Action.none;
            return true;
        }
        if (held) return false;
        enum step = 48;
        switch (code)
        {
            case VK_TAB:
                const backwards = GetKeyState(VK_SHIFT) < 0;
                int next = cast(int)ui.focus + (backwards ? -1 : 1);
                if (next < 1) next = Action.max;
                if (next > Action.max) next = 1;
                ui.focus = cast(Action)next;
                break;
            case VK_SPACE: case VK_RETURN: ui.activate(ui.focus); break;
            case 'G': ui.activate(Action.grid); break;
            case '0': case VK_NUMPAD0: case 'F': case VK_HOME: ui.activate(Action.fit); break;
            case '1': case VK_NUMPAD1: ui.activate(Action.actual); break;
            case VK_OEM_PLUS: case VK_ADD: ui.activate(Action.larger); break;
            case VK_OEM_MINUS: case VK_SUBTRACT: ui.activate(Action.smaller); break;
            case VK_LEFT: ui.view.pan(step, 0); break;
            case VK_RIGHT: ui.view.pan(-step, 0); break;
            case VK_UP: ui.view.pan(0, step); break;
            case VK_DOWN: ui.view.pan(0, -step); break;
            default: return false;
        }
        refresh();
        return true;
    }
}

// One window and its rendering resources belong to the UI thread.
private __gshared Studio host;

private extern(Windows) LRESULT procedure(HWND hwnd, UINT msg, WPARAM wp, LPARAM lp)
{
    switch (msg)
    {
        case WM_CREATE:
            host.window = hwnd;
            host.dpi = GetDpiForWindow(hwnd);
            host.layout();
            return 0;
        case WM_GETMINMAXINFO:
            auto sizes = cast(MINMAXINFO*)lp;
            sizes.ptMinTrackSize.x = 640 * host.dpi / 96;
            sizes.ptMinTrackSize.y = 420 * host.dpi / 96;
            return 0;
        case WM_SIZE:
            if (host.held) host.stopGesture();
            host.layout();
            return 0;
        case dpiChanged:
            host.dpi = cast(ushort)wp;
            auto next = cast(RECT*)lp;
            SetWindowPos(hwnd, null, next.left, next.top, next.right-next.left,
                         next.bottom-next.top, SWP_NOZORDER | SWP_NOACTIVATE);
            host.layout();
            return 0;
        case WM_ERASEBKGND:
            return 1;
        case WM_PAINT:
            PAINTSTRUCT ps;
            BeginPaint(hwnd, &ps);
            const ok = host.renderer.paint(hwnd, host.pixels, host.ui);
            EndPaint(hwnd, &ps);
            if (!ok) PostQuitMessage(30);
            return 0;
        case WM_SETCURSOR:
            if (cast(ushort)lp == HTCLIENT)
            {
                host.setCursor();
                return TRUE;
            }
            break;
        case WM_MOUSEMOVE:
            host.pointerMove(host.local(lp));
            return 0;
        case WM_MOUSELEAVE:
            host.tracking = false;
            host.ui.inside = false;
            host.refresh();
            return 0;
        case WM_MOUSEWHEEL:
            host.wheel(wp, lp);
            return 0;
        case WM_MBUTTONDOWN: case WM_LBUTTONDOWN:
            host.down(msg, host.local(lp));
            return 0;
        case WM_LBUTTONUP: case WM_MBUTTONUP:
            host.up(msg == WM_LBUTTONUP ? WM_LBUTTONDOWN : WM_MBUTTONDOWN, host.local(lp));
            return 0;
        case WM_CANCELMODE: case WM_CAPTURECHANGED: case WM_KILLFOCUS:
            if (host.held) host.stopGesture();
            break;
        case WM_KEYDOWN:
            if (host.key(wp)) return 0;
            break;
        case WM_DESTROY:
            PostQuitMessage(0);
            return 0;
        default: break;
    }
    return DefWindowProcW(hwnd, msg, wp, lp);
}

// Match the toolbar mark in the title bar using an in-memory Windows icon.
private HICON studioIcon(HINSTANCE instance)
{
    ushort[16] mask = void;
    uint[256] pixels = void;
    foreach (y; 0 .. 16)
    {
        mask[y] = 0;
        foreach (x; 0 .. 16)
        {
            const distance = x < 8 ? 7 - x : x - 8;
            const row = y - 2 - distance / 2;
            uint rgb = 0x25262c;
            if (distance < 6 && row >= 0 && row < 10 && row % 4 < 2)
                rgb = row < 4 ? 0xffc19b : (row < 8 ? 0xff956b : 0xf67252);
            pixels[y*16 + x] = 0xff000000 | rgb;
        }
    }
    return CreateIcon(instance, 16, 16, 1, 32, cast(ubyte*)mask.ptr, cast(ubyte*)pixels.ptr);
}

private int run()
{
    SetProcessDpiAwarenessContext(cast(void*)-4); // Per-monitor aware V2.
    host.dpi = GetDpiForSystem();
    if (!host.renderer.initialize()) return 10;
    host.arrow = LoadCursorW(null, IDC_ARROW);
    host.hand = LoadCursorW(null, IDC_HAND);
    host.move = LoadCursorW(null, IDC_SIZEALL);
    // BetterC has no exception runtime. COM declarations omit the nothrow annotation.
    auto wc = WNDCLASSEXW(WNDCLASSEXW.sizeof, CS_HREDRAW | CS_VREDRAW,
        cast(WNDPROC)&procedure, 0, 0, GetModuleHandleW(null),
        null, null, null, null, windowClass.ptr, null);
    wc.hIcon = wc.hIconSm = studioIcon(wc.hInstance);
    if (!RegisterClassExW(&wc)) return 11;

    RECT work;
    if (!SystemParametersInfoW(SPI_GETWORKAREA, 0, &work, 0)) return 12;
    const availableW = work.right - work.left;
    const availableH = work.bottom - work.top;
    int w = 1280 * host.dpi / 96;
    int h = 860 * host.dpi / 96;
    if (w > availableW - 48) w = availableW - 48;
    if (h > availableH - 48) h = availableH - 48;
    auto hwnd = CreateWindowExW(0, windowClass.ptr, "Untitled — Genesis Art Studio"w.ptr,
        WS_OVERLAPPEDWINDOW, work.left + (availableW - w)/2, work.top + (availableH - h)/2,
        w, h, null, null, wc.hInstance, null);
    if (!hwnd) return 13;
    int dark = 1;
    DwmSetWindowAttribute(hwnd, 20, &dark, int.sizeof);
    ShowWindow(hwnd, SW_SHOWNORMAL);
    UpdateWindow(hwnd);

    MSG message;
    for (;;)
    {
        const status = GetMessageW(&message, null, 0, 0);
        if (status < 0) return 14;
        if (!status)
        {
            if (IsWindow(hwnd)) DestroyWindow(hwnd);
            UnregisterClassW(windowClass.ptr, wc.hInstance);
            if (wc.hIcon) DestroyIcon(wc.hIcon);
            return cast(int)message.wParam;
        }
        TranslateMessage(&message);
        DispatchMessageW(&message);
    }
}

extern(C) void studioEntry()
{
    const code = run();
    host.renderer.close();
    if (code) MessageBoxW(null, code == 30
        ? "The drawing surface could not be restored. Please restart the host."w.ptr
        : "The Windows drawing workspace could not start."w.ptr,
        appName.ptr, MB_OK | MB_ICONERROR);
    ExitProcess(code);
}
