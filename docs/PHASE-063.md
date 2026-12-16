<!-- SPDX-License-Identifier: CC0-1.0 -->
# Phase 063 · Consecutive Live requests

When two local assistant calls arrive close together, the previous connection can still be closing. In [Phase 062](PHASE-062.md) that caused an inspection to fail immediately after a successful save.

The D bridge now tries to open the pipe immediately. If another client is using it, the bridge waits for availability for up to a quarter of a second. A free connection wakes it immediately. This leaves an ordinary Live edit free of any added delay.

## What happens on a failure

- **Live off or unavailable** — Open a saved working copy and enable **Ctrl+L**.
- **Still busy** — The new command has sent no data. Finish the other operation and inspect the current drawing.
- **Interrupted during a transfer** — The edit may already be on disk. Check the revision and the intended objects before deciding what remains to do.

The wait is cancellable. The bridge keeps one connection for each request and its preview chunks. It never reconnects halfway through a transfer or automatically repeats an edit. The editor still checks the drawing revision, active gesture, guide position where applicable and saved baseline.

## Windows verification

On 16 December 2026 two clients used an isolated 137-object drawing in the same Phase 062 editor. The original bridge failed while the first client held the pipe for 45 ms. With only the bridge replaced, the second client waited for release and read the correct revision. Twelve consecutive read-only requests then returned that same revision. A separate 420 ms hold produced the busy message before release. The update counter stayed at zero and the file retained its original SHA-256 digest.

## Next check

Return to the reference sheet. Test copying one selection between views with its relative position, gradients and editable groups intact. A selection that spans two source columns must stay in place. [Phase 064](PHASE-064.md) adds copying between views with a single Undo.

[Live protocol](LIVE.md) · [Assistant guide](PHASE-009.md) · [Verification](TOOLCHAIN.md)
