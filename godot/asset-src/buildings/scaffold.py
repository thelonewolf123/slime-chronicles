"""Scaffold: a generic under-construction kit for any 1 x 1 m footprint.

blender -b -P asset-src/buildings/scaffold.py -- [out.glb] [preview.png] [--blend <path>]
Run from godot/. Front is -Y; the scaffold stands on Z=0. 1 x 1 m, 2.5 m tall;
the view scales it in X/Z to wrap any footprint.
"""
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(HERE, "..", "lib"))

import frontier_kit as fk  # noqa: E402


def build():
    fk.scaffold()


if __name__ == "__main__":
    fk.run("scaffold", build)
