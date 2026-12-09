# Performance baseline

Measured by `godot/tools/test_live.gd` (windowed, real renderer, 600 frames after starting a new game in the legacy Slime Chronicles world with the Sim autoload ticking at 10 Hz and no sim systems registered yet). Run with `godot/tools/run_tests.sh --quick --live`.

| Date | Build | Machine | Resolution | Avg FPS | Avg process ms | Max process ms | Draw calls | Nodes | Static mem |
|---|---|---|---|---|---|---|---|---|---|
| 2026-12-09 | reboot/main, M0 | Apple M1 Pro, GL Compatibility (Metal) | 1280×720 | 48.9–53.7 | 22.6–38.3 | 41.9–1025 * | 367–434 | 13,797 | 202 MB |

\* The 1 s spike happened in one of four runs, probably shader compilation on first sight. M10 needs a warm-up pass.

**What this says:** before any simulation work, the legacy scene already costs about 25–38 ms per frame and roughly 400 draw calls on a laptop GPU. Most of that is the 13.8k-node world (foliage and props as separate nodes). The citizen simulation (M2+) must stay in the RefCounted sim with pooled views, and M10 needs MultiMesh or batching for foliage to reach the browser target. Every milestone re-runs this and appends a row.
| 2026-12-09 | reboot/main, M2 | Apple M1 Pro, GL Compatibility (Metal) | 1280×720 | 33.5 | 37.4 | 96 | 1,320 | 14,005 | 207 MB |

**M2 note:** the 11 citizens are near the spawn, so all of them render at near LOD with toon outlines, about 58 draw calls each (≈640 total). That is what cut FPS from about 50 to 33 on this laptop. Before M2 shipped, `ItemWorldView` rebuilt its ring mesh and material every second and cost about 100 ms per frame; that was found by profiling and fixed. Planned for M10: merge citizen material surfaces in the generators, drop the outline at mid LOD, and use impostors far away.
| 2026-12-09 | reboot/main, M3 | Apple M1 Pro, GL Compatibility (Metal) | 1280×720 | 31.6–32.9 | 39.8–42.0 | 85–116 | 2,005 | 14,385 | 248 MB |

**M3 note:** the simulation adopts every tree and rock within 60 m of the camp and renders them itself. The first per-node version cost about 4,800 draw calls; batching by model with MultiMesh brought that to about 2,000.
| 2026-12-09 | reboot/main, M4 | Apple M1 Pro, GL Compatibility (Metal) | 1280×720 | 37.1 | 33.1 | 69 | 2,154 | 14,429 | 249 MB |
| 2026-12-09 | reboot/main, M5 | Apple M1 Pro, GL Compatibility (Metal) | 1280×720 | 33.5 | 48.3* | 157 | 2,151 | 14,619 | 281 MB |

\* M5 process time varies a lot between identical runs (32.7–47.7 ms back to back in a probe). Switching the three M5 sim systems or the two M5 views off did not lower it. The sample is taken right after founding, before any field exists. Treat this row as noise until the M10 perf pass measures properly.
| 2026-12-09 | reboot/main, M6 | Apple M1 Pro, GL Compatibility (Metal) | 1280×720 | 37.0 | 40.6 | 92 | 2,176 | 14,692 | 283 MB |
