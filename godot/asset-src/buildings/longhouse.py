"""Longhouse: thick ochre thatch, a smoke hole and a red door curtain.

blender -b -P asset-src/buildings/longhouse.py -- [out.glb] [preview.png] [--blend <path>]
Run from godot/. Front is -Y; the longhouse stands on Z=0. 10 x 5 m footprint,
2.6 m walls; the finished home of eight.
"""
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(HERE, "..", "lib"))

import frontier_kit as fk  # noqa: E402


def build():
    fk.longhouse(level=5)


if __name__ == "__main__":
    fk.run("longhouse", build)
