# World models (D12)

Snapshot of `ServerStorage/Assets` from the Studio place. The models are built and edited in
Roblox Studio; this folder is a one-way copy for history and review. `rojo serve` never syncs it
(it is only in `assets.project.json`, not `default.project.json`).

To take a snapshot (PLAN.md section 13, option A):

1. In Studio, File > Download a Copy, into `build/place.rbxl` (gitignored). This saves a local
   copy and leaves the cloud place open as usual.
2. `rojo syncback --input build/place.rbxl assets.project.json` (first time with `--dry-run`).
3. `lune run tests/run` checks the model contracts (`tests/Assets.spec.luau`), then commit.

The first snapshot (2026-12-07) was exported from Studio through Luau instead, because the save
dialog could not be driven remotely. A property-by-property comparison of the rebuilt files
against Studio matched all 1,974 dumped values across 219 instances.
