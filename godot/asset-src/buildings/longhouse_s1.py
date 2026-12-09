"""Longhouse stage 1: the timber frame — posts, top plates and tie beams.

blender -b -P asset-src/buildings/longhouse_s1.py -- [out.glb] [preview.png] [--blend <path>]
Run from godot/. Front is -Y; the frame stands on Z=0. 2.6 m walls.
"""
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(HERE, "..", "lib"))

import frontier_kit as fk  # noqa: E402


def build():
    fk.longhouse(level=2)


if __name__ == "__main__":
    fk.run("longhouse_s1", build)
