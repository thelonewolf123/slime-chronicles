"""Sown field: tilled soil with small green sprouts.

2 x 2 m field tile centred on the origin, ground at Z=0.
"""
import os
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "lib"))
import fieldtile as ft  # noqa: E402
import lowpoly as lp  # noqa: E402

OUT, PREVIEW, BLEND = lp.cli("nature", "field_sprout")
lp.reset()
ft.soil()
ft.rows("sprout", lp.mat("Sprout", "#8cc64e"), 0.2, per_row=7, seed=2, width=0.06)
lp.finish(OUT, PREVIEW, BLEND)
