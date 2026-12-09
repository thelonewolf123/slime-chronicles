"""Ripe grain: golden stalks with heavy heads.

2 x 2 m field tile centred on the origin, ground at Z=0.
"""
import os
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "lib"))
import fieldtile as ft  # noqa: E402
import lowpoly as lp  # noqa: E402

OUT, PREVIEW, BLEND = lp.cli("nature", "field_grain_ripe")
lp.reset()
ft.soil()
ft.rows("stalk", lp.mat("Straw", "#c9a645"), 0.8, head=lp.mat("Wheat", "#e2bf55"), per_row=6, seed=4, width=0.02)
lp.finish(OUT, PREVIEW, BLEND)
