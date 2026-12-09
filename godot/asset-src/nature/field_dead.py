"""Dead field: flattened grey-brown stubble.

2 x 2 m field tile centred on the origin, ground at Z=0.
"""
import os
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "lib"))
import fieldtile as ft  # noqa: E402
import lowpoly as lp  # noqa: E402

OUT, PREVIEW, BLEND = lp.cli("nature", "field_dead")
lp.reset()
ft.soil("#4f4136", "#5d4c3f")
ft.rows("stubble", lp.mat("Stubble", "#7d7262"), 0.14, droop=60, per_row=5, seed=6, width=0.035)
lp.finish(OUT, PREVIEW, BLEND)
