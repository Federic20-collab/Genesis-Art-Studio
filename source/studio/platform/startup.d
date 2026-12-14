// SPDX-License-Identifier: CC0-1.0
module studio.platform.startup;

// The x64 compiler references this data symbol when it emits floating-point
// operations. This build uses its own entry points and no CRT startup object.
extern(C) __gshared int _fltused = 0x9875;
