"""Longhouse stage 2: plank walls clad the frame, door gap on the front (-Y).

blender -b -P asset-src/buildings/longhouse_s2.py -- [out.glb] [preview.png] [--blend <path>]
Run from godot/. Front is -Y; the walls stand on Z=0. 2.6 m walls.
"""
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(HERE, "..", "lib"))

import frontier_kit as fk  # noqa: E402


def build():
    fk.longhouse(level=3)


if __name__ == "__main__":
    fk.run("longhouse_s2", build)
