<!-- SPDX-License-Identifier: CC0-1.0 -->

# Phase 247 · Benchmark large native files and Live

The active native file limit is 16 MiB. Use matching versions of the bridge and Studio. A Live request or reply now fits up to 65,536 bytes including the line ending. This accommodates large identifier sets and long layer names. PNG previews still have a separate 8 MiB limit.

The profile measures native serialization, saving, reopening, an ordinary correction and a 4,200 × 8,000 correction. A file one byte over the document limit must leave the previous result intact.

[Previous](PHASE-246.md) · [Next](PHASE-248.md) · [Guide](GUIDE.md) · [Tests](TOOLCHAIN.md) · [Project](../README.md)
