// SPDX-License-Identifier: CC0-1.0
module studio.platform.startup;

// The x64 compiler references this data symbol when it emits floating-point
// operations. This build uses its own entry points and no CRT startup object.
extern(C) __gshared int _fltused = 0x9875;

// DMD 2.114 emits memcmp for some fixed-size comparisons in BetterC.
// Compare unsigned bytes and stop at the first difference.
extern(C) int memcmp(const void* left, const void* right, size_t count) nothrow @nogc
{
    const a = cast(const(ubyte)*)left;
    const b = cast(const(ubyte)*)right;
    foreach (i; 0 .. count)
        if (a[i] != b[i]) return cast(int)a[i] - cast(int)b[i];
    return 0;
}
