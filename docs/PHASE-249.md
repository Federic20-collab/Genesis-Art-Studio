<!-- SPDX-License-Identifier: CC0-1.0 -->

# Phase 249 · Review production limits and device recovery

The [production test](../tests/production_tests.d) allocates separate sets of 5,000, 10,000, 25,000 and 50,000 paths with 256 layer identifiers. It checks a geometric scan at each step. These sets measure record storage and scanning only. They are outside the editable document layout.

The editor supports 2,048 objects, 128 rows and an 8,192-pixel edge. Larger interactive scenes need further work on allocation, history and display. Tiled 16K export remains experimental work for later.

[Previous](PHASE-248.md) · [Next](PHASE-250.md) · [Guide](GUIDE.md) · [Tests](TOOLCHAIN.md) · [Project](../README.md)
