---
name: closetx-garment
description: Create, reshape or repair ClosetX 3D try-on garments (web/tryon/*.glb) with the Blender 5.3 command line. Use when a garment clips into the body, the wearer's body shows through in camera try-on, S/M/L/XL sizing does nothing, artwork lands in the wrong place, a GLB is too large, or a new garment type is needed. Not for characters, mocap or Rigify rigs.
---

# ClosetX try-on garments

Every garment starts from `web/tryon/shirt.glb`, the known-good model. Never edit that file.

## What the try-on page needs

`web/tryon/index.html` breaks without these:

- **16 bones, same names and positions:** `Hips`, `Spine`, `Chest`, `Neck`, `Hem.F/B/L/R`, and `Shoulder`, `UpperArm`, `Forearm`, `Hand` for `.L` and `.R`. No Rigify names.
- **`Body_Occluder` mesh:** the invisible body. In camera mode it hides any cloth inside it, so cloth that sinks in shows the wearer's real body.
- **Shape keys** on the garment: `ChestWide`, `WaistWide`, `SleeveWide`, `Longer`. The body has the first three. A garment without them stays small while the body grows.
- **Garment mesh name starting with `Shirt`.** Its normal and AO textures are used; its colour is replaced.
- **Rest pose in metres, at the shirt's position.** Artwork is projected from rest positions, not UVs. UVs only carry the wrinkle textures.

## Commands

Run from the repo root in Git Bash. `OUT` is a temp folder outside the repo, written as a `C:/...` path.

```bash
BL="/c/Program Files/Blender Foundation/Blender 5.3/blender.exe"
K=.claude/skills/closetx-garment/scripts
"$BL" -b --factory-startup --python-exit-code 1 --python $K/build_crop_top.py -- web/tryon/shirt.glb "$OUT/crop_top.glb"
"$BL" -b --factory-startup --python-exit-code 1 --python $K/check_garment.py -- "$OUT/crop_top.glb" "$OUT"
node $K/preview_tryon.mjs crop_top.glb "$OUT" "$OUT/crop_top.glb"
```

## Workflow

1. **Back up** the live model to `model-backups/` (gitignored). Never in `web/tryon/`: that whole folder ships in the web build and the APK.
2. **Build.** `build_crop_top.py` is the worked example; copy and adapt it for another garment. Do not overwrite it.
   - Work on whole edge loops. Delete a band of loops and slide the finished hem to the gap, so there is no raw cut.
   - Weld vertices first (`remove_doubles`, 1e-5). The inner and outer cloth layers are only 2.5 mm apart, so scale each ring to its own size before matching points between rings.
   - Moved hem points take the shape-key offsets and weights of the ring they join.
   - The row above a moved hem needs the UVs of the cloth it replaces, or it shows a blotchy strip.
   - Export textures as JPEG 90 to stay around 1-2 MB.
3. **Check the exported file** in the temp folder with `check_garment.py`. It must print `PASS`.
4. **Look at the renders** (`sizes.png`, `raised.png`, `down.png`): hem, cuffs, armpits, any skin showing through. The numbers do not catch texture faults.
5. **Set the print area** in `GARMENTS` in `web/tryon/index.html`: `front`/`back` boxes in rest-pose metres (x across, y up), between the collar and the hem. A square box keeps square artwork undistorted. Set `viewY` to the garment's middle height.
6. **Check the real page** with `preview_tryon.mjs`. The third argument serves the temp model without installing it. The red frame and the circle in the test artwork should look straight and round.
7. **Install** the model into `web/tryon/`, then run `flutter test test/tryon_view_test.dart test/upload_design_test.dart`.
8. **Show the user the renders** and ask them to test the live camera; these scripts cannot.
9. **Update `HANDOFF.md`.** Commit the GLB and `index.html` together, and only when asked. One without the other makes artwork disappear for shoppers and guests.

A new file name also needs entries in `validModels` and `GARMENTS` (`index.html`), `lib/models/garment.dart`, and `modelFileNameForTemplate` (`admin-dashboard/js/dashboard.js`).

## What the check means

`check_garment.py` tests S/M/L/XL in six arm poses (rest, out, raised, overhead, forward, down), reading the size values from `index.html`. It fails when:

- bones, body, shape keys or the mesh name are wrong, or the file is over 2 MB;
- any lower-torso cloth is inside the body, in any pose;
- more cloth points are inside the body than on `shirt.glb`, in any pose except arms down.

Zero overlap is not the target. The shirt itself overlaps at the back collar, and arms press into its sides when they hang straight down.

Known flaws that come from `shirt.glb`: speckles near the back sleeve cuffs, and skin at the shoulder tops on XL with arms raised and on all sizes with arms straight overhead. `build_crop_top.py` fixes the arms-raised one (`SHOULDER_LIFT`); the overhead one remains.
