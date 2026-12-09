"""Storage shed stage 1: plank walls close the frame, wide doorway left open.

blender -b -P asset-src/buildings/storage_shed_s1.py -- [out.glb] [preview.png] [--blend <path>]
Run from godot/. Front is -Y; the shed stands on Z=0. 4 x 3 m footprint.
"""
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(HERE, "..", "lib"))

import frontier_kit as fk  # noqa: E402


def build():
    fk.storage_shed(level=2)


if __name__ == "__main__":
    fk.run("storage_shed_s1", build)
