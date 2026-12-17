<!-- SPDX-License-Identifier: CC0-1.0 -->

# Phase 240 · Profile working sets before expansion

The installed editor now uses the larger of the two layouts tested in [the earlier profile](PHASE-156.md). Run the [checks](TOOLCHAIN.md) to compare both object counts on the same host. The profile prints active editor, document and session sizes, packed snapshot size and the time to pack and unpack the used fields.

Only the original project format belongs on disk. A packed memory experiment depends on the compiler’s object layout. Use the native editor for interchange.

[Previous](PHASE-239.md) · [Next](PHASE-241.md) · [Guide](GUIDE.md) · [Tests](TOOLCHAIN.md) · [Project](../README.md)
