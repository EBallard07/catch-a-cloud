# World models (D12)

Snapshot of `ServerStorage/Assets` from the Studio place. The models are built and edited in
Roblox Studio; this folder is a one-way copy for history and review. `rojo serve` never syncs it
(it is only in `assets.project.json`, not `default.project.json`).

To take a snapshot (PLAN.md section 13, option A):

1. In Studio, File > Save to File As, into `build/place.rbxl` (gitignored). Keep the place
   cloud-saved as usual.
2. `rojo syncback --input build/place.rbxl assets.project.json` (first time with `--dry-run`).
3. `lune run tests/run` checks the model contracts, then commit.
