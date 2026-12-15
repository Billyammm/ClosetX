---
name: closetx-garment
description: Create, reshape or repair ClosetX 3D try-on garments (web/tryon/*.glb) with the Blender 5.3 command line. Use when a garment clips into the body, the wearer's body shows through in camera try-on, S/M/L/XL sizing does nothing, artwork lands in the wrong place, a GLB is too large, or a new garment type is needed. Not for characters, mocap or Rigify rigs.
---

# ClosetX try-on garments

Every garment starts from `web/tryon/shirt.glb`, the known-good model. Change that file only when the owner approves it.

## This skill leads

For `shirt.glb`, `crop_top_women.glb` and anything in `web/tryon/`, follow this file first. The `blender-*` skills support it, and lose wherever they disagree:

| Skill | Use it for | Do not use it for |
|---|---|---|
| `blender-clothing` | Reading clipping: cloth that only fails when bending has the wrong weights | `garment.py`: it makes a new shell from the body and loses the hem, cuffs, UVs and shape keys |
| `blender-retopology-uv` | UV and stretch checks | `auto_retopo` (drops shape keys) and `uv_pack` (moves UVs off the wrinkle textures) |
| `blender-export-pipelines` | Export checks | Its `web` preset: it adds mesh compression and WebP, and the try-on page has no mesh decoder |
| `blender-asset-qa` | Step 4 below | Applying its fixes blindly |
| `blender-core` | API changes in Blender 5.3 | Choosing Rigify or animation tools |

Never change the 16 bones, the `Body_Occluder`, the shape keys or the print boxes to satisfy another skill.

## What the try-on page needs

`web/tryon/index.html` breaks without these:

- **16 bones, same names and positions:** `Hips`, `Spine`, `Chest`, `Neck`, `Hem.F/B/L/R`, and `Shoulder`, `UpperArm`, `Forearm`, `Hand` for `.L` and `.R`. No Rigify names.
- **`Body_Occluder` mesh:** the invisible body. In camera mode it hides any cloth inside it, so cloth that sinks in shows the wearer's real body.
- **Shape keys** on the garment: `ChestWide`, `WaistWide`, `SleeveWide`, `Longer`. The body has the first three. A garment without them stays small while the body grows.
- **Garment mesh name starting with `Shirt`.** Its normal and AO textures are used; its colour is replaced.
- **Rest pose in metres, at the shirt's position.** Artwork is projected from rest positions, not UVs. The first UV set only carries the wrinkle textures.
- **For fabric patterns, a second UV set in metres** with every panel laid flat, plus `fabric: true` in `GARMENTS`. The page repeats one swatch over it and dyes it with the garment colour. Only the two dresses and the two gowns have one.

## Commands

Run from the repo root in Git Bash. `OUT` is a temp folder outside the repo, written as a `C:/...` path.

```bash
BL="/c/Program Files/Blender Foundation/Blender 5.3/blender.exe"
K=.claude/skills/closetx-garment/scripts
"$BL" -b --factory-startup --python-exit-code 1 --python $K/build_polo.py -- blender/closetx_garment_template.blend "$OUT/polo.glb"
# The same script makes the button-down; the output name picks the style
"$BL" -b --factory-startup --python-exit-code 1 --python $K/build_polo.py -- blender/closetx_garment_template.blend "$OUT/button_down_polo.glb"
# Pullover hoodie
"$BL" -b --factory-startup --python-exit-code 1 --python $K/build_hoodie.py -- blender/closetx_garment_template.blend "$OUT/hoodie.glb"
"$BL" -b --factory-startup --python-exit-code 1 --python $K/check_garment.py -- "$OUT/polo.glb" "$OUT"
node $K/preview_tryon.mjs crop_top_women.glb "$OUT" "$OUT/crop_top_women.glb"
# Blender template, after shirt.glb changes
"$BL" -b --factory-startup --python-exit-code 1 --python $K/make_template.py -- web/tryon/shirt.glb blender/closetx_garment_template.blend
# Woman mannequin (writes .glb and .blend)
"$BL" -b --factory-startup --disable-autoexec --python-exit-code 1 --python $K/build_mannequin.py -- "$OUT/human_base_meshes_bundle.blend" blender/woman_mannequin
# Women's dress (reads blender/woman_mannequin.glb)
"$BL" -b --factory-startup --python-exit-code 1 --python $K/build_dress.py -- web/tryon/shirt.glb "$OUT/dress.glb"
# The same script makes the sleeveless dress; the output name picks the style
"$BL" -b --factory-startup --python-exit-code 1 --python $K/build_dress.py -- web/tryon/shirt.glb "$OUT/dress_sleeveless.glb"
# Floor-length gowns, gown_slim.glb or gown_flared.glb
"$BL" -b --factory-startup --python-exit-code 1 --python $K/build_gown.py -- web/tryon/shirt.glb "$OUT/gown_slim.glb"
# Women's crop top (reads blender/woman_mannequin.glb). The first file is only a step on the way.
"$BL" -b --factory-startup --python-exit-code 1 --python $K/build_crop_top.py -- web/tryon/shirt.glb "$OUT/crop_top_step.glb"
"$BL" -b --factory-startup --python-exit-code 1 --python $K/build_crop_top_women.py -- "$OUT/crop_top_step.glb" "$OUT/crop_top_women.glb"
```

- `build_dress.py` fits the whole shirt to the mannequin through `build_crop_top_women.py`, then draws the cloth below the waist into a flared skirt. Use it as the example for anything longer than the hips: near the hem the weights move from `Hips` to the `Hem` bones, which the page smooths. It also writes the `Pattern` UV set. For the sleeveless dress it cuts the sleeves off and covers the edge with a band: use `cut_armholes()` as the example for other sleeveless garments. Cloth under the arm must leave the arm bones, or it spikes outward when the arms go up, and an armhole that ends near the armpit lets a hanging arm cut through at L and XL.
- `build_gown.py` runs `build_dress.py` with other skirt values (`GOWNS`): change a gown there, and check that both dresses still rebuild byte for byte. A long skirt needs `hemFollow` in `GARMENTS`, which `check_garment.py` reads. Deep folds need `FINE`, or the hem's thin layers cut through each other: the numbers do not catch that, so look at the hem up close.
- `fit.py` holds the shared fixes: skin clearance, texture repair, lining UVs, export.
- `blender/closetx_garment_template.blend` holds only `ShirtRig`, `Body_Occluder` and `Shirt_Blank`. Start manual modelling there. `*.blend` files are never committed (they store local paths); rebuild this one with `make_template.py`.
- `build_hoodie.py` drops the lining, gathers the body into a waistband and grows the sleeves to the wrists. Use it as the example for long sleeves: past the elbow, weights come from the arm bones (`on_arm()`).
- `build_polo.py` swaps the template's collar and cuffs for a fold-down collar, a three-button placket and ribbed cuffs (`button_down_polo.glb`: buttons to the hem, open collar). Use it as the example for adding parts: `follow()` gives new points the weights and size changes of the cloth under them, and `CHART` says where each part sits in the textures.
- `fix_shirt.py` made the current `shirt.glb` from the first one (`git show c8b47db:web/tryon/shirt.glb`). It refuses a shirt that is already fixed.
- `build_mannequin.py` needs the CC0 [Human Base Meshes 1.4.1](https://download.blender.org/demo/asset-bundles/human-base-meshes/) file, which is not in the repo. Body measurements are in `TARGET` and `GROWTH`. The mannequin is not used by the app yet.
- `build_crop_top_women.py` shrinks the short shirt from `build_crop_top.py` onto the mannequin, which becomes its `Body_Occluder`. Outside girths are in `TARGET`. Use it as the example for other women's garments. The result is in `blender/`; copy it to `web/tryon/` after each rebuild. Every crop top design opens it: crop tops are women only.

## Workflow

1. **Back up** the live model to `model-backups/` (gitignored). Never in `web/tryon/`: that whole folder ships in the web build and the APK.
2. **Build.** Copy and adapt `build_crop_top.py` (reshaping) or `build_polo.py` (adding parts) for another garment. Do not overwrite them.
   - Work on whole edge loops. Delete a band of loops and slide the finished hem to the gap, so there is no raw cut.
   - Weld vertices first (`remove_doubles`, 1e-5). The inner and outer cloth layers are only 2.5 mm apart, so scale each ring to its own size before matching points between rings.
   - Moved hem points take the shape-key offsets and weights of the ring they join.
   - The row above a moved hem needs the UVs of the cloth it replaces, or it shows a blotchy strip.
   - Shading speckles: render with the normal map unplugged first. If they vanish, the texture is at fault, and merging points or recalculating normals will not help. `repair()` refills the blocks listed in `DAMAGE`.
   - Skin at the shoulders or neck: `match_shoulder_weights()` then `ease_out()` fix it. `MATCH` above 0.5 crumples the shoulders.
   - Export textures as JPEG 90 to stay around 1-2 MB.
3. **Check the exported file** in the temp folder with `check_garment.py`. It must print `PASS`. Then import the file, run `qa_check` from `blender-asset-qa` on `Shirt_Blank` with profile `game`, and expect no errors. Two warnings are normal: duplicate points (glTF splits points at texture seams) and the garment not resting on the ground. `dress_sleeveless.glb` and the gowns also warn about UV overlap: their armhole bands reuse the hem's stitching.
4. **Look at the renders** (`sizes.png`, `raised.png`, `down.png`): hem, cuffs, armpits, any skin showing through. The numbers do not catch texture faults.
5. **Set the print area** in `GARMENTS` in `web/tryon/index.html`: `front`/`back` boxes in rest-pose metres (x across, y up), between the collar and the hem. A square box keeps square artwork undistorted. Set `zone` to where the print must stop: `x` just inside the side seams, `hem` above the hem band, `frontTop` and `backTop` below the collar. Check it on the real page with `frontScale=2&backScale=2`. Optional rules: `frontHem` stops the front print higher than the back (hoodie pocket), `placket` keeps a centre strip plain from a height up (polo), and `front.beside` keeps the print next to the buttons (button-down). Set `viewY` to the garment's middle height. For a garment built on a mannequin, add `mannequin: true` (shows it in the 3D preview and places artwork on the cloth at its current size, so measure the boxes at size M) and `zoomOut`.
6. **Check the real page** with `preview_tryon.mjs`. The third argument serves the temp model without installing it. The red frame and the circle in the test artwork should look straight and round.
7. **Install** the model into `web/tryon/`, then run `flutter test test/tryon_view_test.dart test/upload_design_test.dart`.
8. **Show the user the renders** and ask them to test the live camera; these scripts cannot.
9. **Update `HANDOFF.md`.** Commit the GLB and `index.html` together, and only when asked. One without the other makes artwork disappear for shoppers and guests.

A new file name also needs entries in `validModels` and `GARMENTS` (`index.html`), `Garment.modelFileNameFor` (`lib/models/garment.dart`), and `modelFileNameFor` (`admin-dashboard/js/dashboard.js`). For designers to pick it, add it to `availableGarmentModels` (`garment.dart`; `fabricPattern: true` offers the fabric upload) and to the `garment_template` check in a migration. Also run `node --test test/*.mjs`.

## What the check means

`check_garment.py` tests S/M/L/XL in six arm poses (rest, out, raised, overhead, forward, down), reading the size values from `index.html`. Long sleeves also get two bent-elbow poses, where only visible skin counts. It fails when:

- bones, body, shape keys or the mesh name are wrong, or the file is over 2 MB;
- any lower-torso cloth is inside the body, in any pose;
- more than 5 cloth points are inside the body, in any pose except arms down.

A hem below 0.80 m gets two more checks: it may move at most 4 mm (RMS) for each degree of tracking noise at the hips, and must stay clear of the body while the hem bones lag behind a lean, tilt or turn. Cloth below the mannequin's flat end (0.79 m) has no body to touch, so it is skipped. The 4 mm is a chosen limit; the live camera decides.

It also fails when skin visibly covers the cloth from any of 16 directions in any pose (`skin`, limit 20; a few stray rays at the collar edge are normal).

Arms press into the sides when they hang straight down, so `inside` is not zero there.

The first `shirt.glb` (before 2026-12-13) fails this check. The current one passes.
