"""Wilted grain: drooping brown-olive stalks.

2 x 2 m field tile centred on the origin, ground at Z=0.
"""
import os
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "lib"))
import fieldtile as ft  # noqa: E402
import lowpoly as lp  # noqa: E402

OUT, PREVIEW, BLEND = lp.cli("nature", "field_grain_wilted")
lp.reset()
ft.soil("#5a4231", "#6b4e38")
ft.rows("stalk", lp.mat("Wilted", "#b08a3e"), 0.4, lean=0.0, droop=40, per_row=7, seed=5, width=0.055)
lp.finish(OUT, PREVIEW, BLEND)
