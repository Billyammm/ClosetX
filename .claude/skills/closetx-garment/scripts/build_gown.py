"""Build gown_slim.glb or gown_flared.glb: women's sleeveless gowns, ankle to floor length.
Usage: see ../SKILL.md (args: shirt.glb gown_slim.glb, or gown_flared.glb).

The bodice, armholes, hem, weights and fabric UVs are those of dress_sleeveless.glb. Only the skirt's shape differs, so
this runs build_dress.py with the values below; they are explained there.
"""
import os
import runpy
import sys

FLOOR = {"HEM": .045, "LONGER": .12}  # size M sits between the ankle (about .07 m) and the floor; XL stays above it
GOWNS = {
    "gown_slim.glb": FLOOR | {
        "FLARE": (.225, .185, .012), "flare": lambda down: ((down - .5).clip(0) / .5) ** 2,
        "FOLD": .007, "FOLDS": 7, "HIP_ROOM": .003, "BLEND": .006, "TAPER": .18},
    "gown_flared.glb": FLOOR | {
        "FLARE": (.55, .48, .05), "flare": lambda down: down ** 2 * (3 - 2 * down),  # round, like a bell
        "FOLD": .034, "FOLDS": 11, "FINE": True},
}
runpy.run_path(os.path.join(os.path.dirname(os.path.abspath(__file__)), "build_dress.py"),
               init_globals={"GOWN": GOWNS[os.path.basename(sys.argv[-1])]}, run_name="__main__")
