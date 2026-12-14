// SPDX-License-Identifier: CC0-1.0
module studio.platform.directwrite;

import core.sys.windows.basetyps : GUID;
import core.sys.windows.unknwn : IUnknown;

private immutable GUID writeId = GUID(0xb859ee5a, 0xd838, 0x4b5b,
    [0xa2, 0xe8, 0x1a, 0xdc, 0x7d, 0x93, 0xdb, 0x48]);

private extern(Windows) int DWriteCreateFactory(uint kind, const(GUID)* id, void** result);

extern(Windows) interface TextFormat : IUnknown
{
    int textAlignment(uint);
    int paragraphAlignment(uint);
    int wrapping(uint);
}

// Reserve the first twelve DirectWrite factory methods. Only createFormat
// is callable in this binding.
extern(Windows) interface WriteFactory : IUnknown
{
    void _fonts();
    void _customFonts();
    void _registerCollection();
    void _unregisterCollection();
    void _file();
    void _customFile();
    void _face();
    void _rendering();
    void _monitorRendering();
    void _customRendering();
    void _registerFile();
    void _unregisterFile();
    int createFormat(const(wchar)*, void*, uint, uint, uint, float,
                     const(wchar)*, TextFormat*);
}

WriteFactory createWriteFactory()
{
    void* raw;
    if (DWriteCreateFactory(0, &writeId, &raw) < 0) return null;
    return cast(WriteFactory) raw;
}

bool prepare(WriteFactory factory, ref TextFormat format, float size,
             uint weight, bool centered = false)
{
    // Segoe UI is resolved on the host. Normal stretch, upright, no wrap.
    if (factory.createFormat("Segoe UI"w.ptr, null, weight, 0, 5, size,
                             "en-US"w.ptr, &format) < 0) return false;
    return format.paragraphAlignment(2) >= 0 && format.wrapping(1) >= 0 &&
           format.textAlignment(centered ? 2 : 0) >= 0;
}
