"""Lean-to: the lashed frame closed over with a plank roof slope.

blender -b -P asset-src/buildings/lean_to.py -- [out.glb] [preview.png] [--blend <path>]
Run from godot/. Front is -Y; the shelter stands on Z=0. 3 x 2.5 m.
"""
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(HERE, "..", "lib"))

import frontier_kit as fk  # noqa: E402


def build():
    fk.lean_to(with_roof=True)


if __name__ == "__main__":
    fk.run("lean_to", build)
