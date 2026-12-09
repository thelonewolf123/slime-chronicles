"""Longhouse stage 0: the 10 x 5 m footprint staked and roped, footings laid.

blender -b -P asset-src/buildings/longhouse_s0.py -- [out.glb] [preview.png] [--blend <path>]
Run from godot/. Front is -Y; the site rests on Z=0.
"""
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(HERE, "..", "lib"))

import frontier_kit as fk  # noqa: E402


def build():
    fk.longhouse(level=1)


if __name__ == "__main__":
    fk.run("longhouse_s0", build)
