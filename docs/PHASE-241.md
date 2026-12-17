<!-- SPDX-License-Identifier: CC0-1.0 -->

# Phase 241 · Increase usable drawing capacity

Studio 0.249.0 accepts 2,048 editable paths. Check **File → Drawing capacity** and count hidden alternatives too. A single Pencil gesture can add many paths. A repeat that would exceed the limit is rejected before committing copies.

The smaller compatibility reader still exercises rejection of oversized projects and preservation of the active drawing. Keep a separate copy before crossing the earlier 1,024-object boundary.

[Previous](PHASE-240.md) · [Next](PHASE-242.md) · [Guide](GUIDE.md) · [Tests](TOOLCHAIN.md) · [Project](../README.md)
