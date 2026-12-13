# Project rules

Before exploring files, always read these first:

- @AGENT-GUIDE.md
- `graphify-out/GRAPH_REPORT.md`

Never explore `legacy/`, `unity-mvp/`, or `build/`.

## Ask first

- When the user asks a question, answer it only. Reading files to find the answer is fine; do not edit files or start work.
- Before changing any file, or running anything that changes something, ask first and wait for the answer. Also ask when a request is unclear.
- Ask with choices (`A / B / C`, and so on), with one marked `[Recommended]`.
- Once the user has picked, do only what they picked, without asking again for the same thing.

## Capstone manuscript

For the capstone PDF, its gap report or rewritten chapters, follow `master-toolkit` (`references/docs-pdf.md` §5), plus:

- Write in formal, objective, third-person academic English ("The researchers developed...", "The system processes...").
- Compare every documented feature, user role, database table, figure and diagram with the current code and migrations, not a sample.
- Gap report columns: `| Chapter / Figure | Old PDF Content | Current Codebase Reality | Action Needed |`.
- Mark new screenshots, survey numbers and adviser approvals as `[TODO: manual update]`; never make them up.
- Save to `docs/updated/`, one Markdown file per chapter. `docs/` is never committed.

## 3D try-on garments

For `shirt.glb`, `crop_top_women.glb` or anything in `web/tryon/`, the `closetx-garment` skill leads. The `blender-*` skills only support it; where they disagree, `closetx-garment` wins. Always keep:

- `shirt.glb` as the template: build from it, and change it only when the owner approves that change;
- the 16 bones, names and positions unchanged (no Rigify, no renaming);
- the `Body_Occluder` mesh and the cloth's clearance from it;
- the S/M/L/XL shape keys `ChestWide`, `WaistWide`, `SleeveWide`, `Longer`;
- the print boxes in `GARMENTS` in `web/tryon/index.html`, and the cloth inside them.
