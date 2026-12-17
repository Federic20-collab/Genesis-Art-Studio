<!-- SPDX-License-Identifier: CC0-1.0 -->

# Phase 226 · Retain paired preview mappings

Keep a full view and one close-up. Studio remembers two composite mappings and two isolated mappings independently. Each retains the original scale, trim, padding and choice of expression or isolation. Use the original PNG coordinates, revision and preview ID with `studio_inspect_pixel`.

A third successful preview of one kind expires the oldest of that kind. A drawing change expires all four. An invalid request does not evict a valid mapping. Request fresh images after an edit.

[Previous](PHASE-225.md) · [Next](PHASE-227.md) · [Guide](GUIDE.md) · [Tests](TOOLCHAIN.md) · [Project](../README.md)
