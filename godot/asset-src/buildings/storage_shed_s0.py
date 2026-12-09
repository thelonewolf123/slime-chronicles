"""Storage shed stage 0: the 4 x 3 m plank floor lifted on short posts.

blender -b -P asset-src/buildings/storage_shed_s0.py -- [out.glb] [preview.png] [--blend <path>]
Run from godot/. Front is -Y; the floor deck rests at 0.3 m.
"""
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(HERE, "..", "lib"))

import frontier_kit as fk  # noqa: E402


def build():
    fk.storage_shed(level=1)


if __name__ == "__main__":
    fk.run("storage_shed_s0", build)
