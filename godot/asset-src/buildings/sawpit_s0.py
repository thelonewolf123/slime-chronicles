"""Sawpit stage 0: the pit dug out — dark soil inset inside a timber edge.

blender -b -P asset-src/buildings/sawpit_s0.py -- [out.glb] [preview.png] [--blend <path>]
Run from godot/. Front is -Y; the pit rim rests on Z=0. 3.2 x 1.3 m.
"""
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(HERE, "..", "lib"))

import frontier_kit as fk  # noqa: E402


def build():
    fk.sawpit_stage()


if __name__ == "__main__":
    fk.run("sawpit_s0", build)
