"""Hearth: stone ring, ash firebed with emissive embers and small flames.

blender -b -P asset-src/buildings/hearth.py -- [out.glb] [preview.png] [--blend <path>]
Run from godot/. Front is -Y; the hearth rests on Z=0. 1.6 m across.
"""
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(HERE, "..", "lib"))

import frontier_kit as fk  # noqa: E402


def build():
    fk.hearth(with_fire=True)


if __name__ == "__main__":
    fk.run("hearth", build)
