<!-- SPDX-License-Identifier: CC0-1.0 -->

# Phase 188 · Preview limb edits with an assistant

On a saved Live drawing outside Pose, inspect the path IDs and source frame. Ask the writable bridge for `studio_propose_limb` with the current revision, allowed IDs, region, mode and source and target endpoints. The response includes a proposal ID, changed IDs, changed bounds and paired transparent PNG crops.

## Check the result

Inspect both images at the same scale. The region must include old and new ink. Visible changes beyond the boundary fail the request. A local Pose preview remains separate. The assistant cannot silently accept that local preview.

[Previous](PHASE-187.md) · [Next](PHASE-189.md) · [Guide](GUIDE.md) · [Tests](TOOLCHAIN.md) · [Project](../README.md)
