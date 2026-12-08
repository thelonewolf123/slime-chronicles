# Performance baseline

Measured by `godot/tools/test_live.gd` (windowed, real renderer, 600 frames after starting a new game in the legacy Slime Chronicles world with the Sim autoload ticking at 10 Hz and no sim systems registered yet). Run with `godot/tools/run_tests.sh --quick --live`.

| Date | Build | Machine | Resolution | Avg FPS | Avg process ms | Max process ms | Draw calls | Nodes | Static mem |
|---|---|---|---|---|---|---|---|---|---|
| 2026-12-09 | reboot/main, M0 | Apple M1 Pro, GL Compatibility (Metal) | 1280×720 | 48.9–53.7 | 22.6–38.3 | 41.9–1025 * | 367–434 | 13,797 | 202 MB |

\* The 1 s spike happened in one of four runs, probably shader compilation on first sight. M10 needs a warm-up pass.

**What this says:** before any simulation work, the legacy scene already costs about 25–38 ms per frame and roughly 400 draw calls on a laptop GPU. Most of that is the 13.8k-node world (foliage and props as separate nodes). The citizen simulation (M2+) must stay in the RefCounted sim with pooled views, and M10 needs MultiMesh or batching for foliage to reach the browser target. Every milestone re-runs this and appends a row.
