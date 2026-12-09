"""Young grain: green stalks about 0.4 m tall.

2 x 2 m field tile centred on the origin, ground at Z=0.
"""
import os
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "lib"))
import fieldtile as ft  # noqa: E402
import lowpoly as lp  # noqa: E402

OUT, PREVIEW, BLEND = lp.cli("nature", "field_grain_young")
lp.reset()
ft.soil()
ft.rows("stalk", lp.mat("Stalk", "#6aad3e"), 0.5, per_row=7, seed=3, width=0.055)
lp.finish(OUT, PREVIEW, BLEND)
