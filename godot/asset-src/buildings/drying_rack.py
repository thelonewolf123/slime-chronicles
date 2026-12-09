"""Drying rack: side rails loaded with hanging cloth strips.

blender -b -P asset-src/buildings/drying_rack.py -- [out.glb] [preview.png] [--blend <path>]
Run from godot/. Front is -Y; the rack stands on Z=0. 3 x 1 m, 1.8 m tall.
"""
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(HERE, "..", "lib"))

import frontier_kit as fk  # noqa: E402


def build():
    fk.drying_rack(with_rails=True)


if __name__ == "__main__":
    fk.run("drying_rack", build)
