// SPDX-License-Identifier: CC0-1.0
module studio.platform.direct2d;

import core.sys.windows.basetyps : GUID;
import core.sys.windows.unknwn : IUnknown;

// ID2D1Factory from the Windows SDK. Only the inherited Release method is used here.
private immutable GUID factoryId = GUID(0x06152247, 0x6f50, 0x465a,
    [0x92, 0x45, 0x11, 0x8b, 0xfd, 0x3b, 0x60, 0x07]);

private extern(Windows) int D2D1CreateFactory(uint kind, const(GUID)* id,
    const(void)* options, void** result) nothrow @nogc;

/// Check the factory lifetime without creating a window or drawing anything.
bool factoryAvailable()
{
    enum singleThreaded = 0;
    void* factory;
    const hr = D2D1CreateFactory(singleThreaded, &factoryId, null, &factory);
    if (hr < 0 || factory is null)
        return false;

    (cast(IUnknown) factory).Release();
    return true;
}
