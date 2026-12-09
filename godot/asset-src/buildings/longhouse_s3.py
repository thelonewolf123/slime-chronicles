"""Longhouse stage 3: the A-frame roof structure over the walls.

blender -b -P asset-src/buildings/longhouse_s3.py -- [out.glb] [preview.png] [--blend <path>]
Run from godot/. Front is -Y; the frame stands on Z=0. 10 x 5 m footprint.
"""
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(HERE, "..", "lib"))

import frontier_kit as fk  # noqa: E402


def build():
    fk.longhouse(level=4)


if __name__ == "__main__":
    fk.run("longhouse_s3", build)
