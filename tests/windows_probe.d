// SPDX-License-Identifier: CC0-1.0
module windows_probe;

import core.sys.windows.winbase : ExitProcess;
import core.sys.windows.winuser : GetDesktopWindow;
import studio.platform.direct2d : factoryAvailable;

static assert(size_t.sizeof == 8, "Build the probe for Windows x64.");

// Use an explicit entry point so this small check needs no runtime startup code.
extern(C) void probeEntry()
{
    if (GetDesktopWindow() is null)
        ExitProcess(10);
    if (!factoryAvailable())
        ExitProcess(20);
    ExitProcess(0);
}
