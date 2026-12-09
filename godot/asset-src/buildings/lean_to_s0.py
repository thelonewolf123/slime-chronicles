"""Lean-to stage 0: two posts, the ridge pole and the lean rafters.

blender -b -P asset-src/buildings/lean_to_s0.py -- [out.glb] [preview.png] [--blend <path>]
Run from godot/. Front is -Y; the frame stands on Z=0. 3 x 2.5 m.
"""
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(HERE, "..", "lib"))

import frontier_kit as fk  # noqa: E402


def build():
    fk.lean_to(with_roof=False)


if __name__ == "__main__":
    fk.run("lean_to_s0", build)
