"""Hearth stage 0: the ring of stones staked out, firewood laid beside it.

blender -b -P asset-src/buildings/hearth_s0.py -- [out.glb] [preview.png] [--blend <path>]
Run from godot/. Front is -Y; the ring rests on Z=0.
"""
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(HERE, "..", "lib"))

import frontier_kit as fk  # noqa: E402


def build():
    fk.hearth(with_fire=False)


if __name__ == "__main__":
    fk.run("hearth_s0", build)
