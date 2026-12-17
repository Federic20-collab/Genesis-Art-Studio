<!-- SPDX-License-Identifier: CC0-1.0 -->

# Phase 265 · Resolve competing editor and Live changes

Two editors can start from identical files. If the second saves a new canvas size, the first must keep its own drawing and selection intact. The conflict test checks that both a guarded editor save and a Live removal fail against the changed page. When the original bytes return the Live status recovers and history remains usable.

Save unsent work separately before choosing which version to keep. An external program that ignores Studio’s staging file can still intervene during replacement.

[Previous](PHASE-264.md) · [Next](PHASE-266.md) · [Guide](GUIDE.md) · [Tests](TOOLCHAIN.md) · [Project](../README.md)
