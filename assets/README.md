# World snapshot (D12, D18)

Snapshot of the hand-placed world from the Studio place. The world is built and edited in
Roblox Studio's Edit mode; this folder is a one-way copy for history and review. `rojo serve`
never syncs it (it is only in `assets.project.json`, not `default.project.json`).

| Place | Repo | What it is |
| --- | --- | --- |
| `Workspace/World/Shared` | `World/Shared.rbxm` | the shared island; pivot at its top part's centre |
| `Workspace/World/Homes/Home_1..8` | `World/Homes/` | the home islands; pivot at the top-surface centre |
| `Workspace/World/FallReset` | `World/FallReset.rbxm` | invisible floor that respawns players who fall |
| `Workspace/Templates` | `Templates/` | the cloud and plant shelf; the server moves it to ServerStorage at start |

To make every home match after editing Home_1, paste `tools/CopyHome.luau` into Studio's command
bar (it replaces Home_2 and up, keeping their positions).

To take a snapshot:

1. In Studio, File > Download a Copy, into `build/place.rbxl` (gitignored). This saves a local
   copy and leaves the cloud place open as usual.
2. `rojo syncback --input build/place.rbxl assets.project.json --dry-run`, check it only lists
   files under `assets/World` and `assets/Templates`, then run it again without `--dry-run`.
3. `lune run tests/run` checks the world against the same rules the game runs at startup
   (`src/server/AssetContracts.luau`), then commit.

One model can also be snapshotted without the save dialog: in Studio (MCP or a plugin),
`SerializationService:SerializeInstancesAsync({ model })` gives the exact `.rbxm` bytes; carry
them over as base64 and compare a checksum before writing the file (done for Sunny, D20).

History: the first snapshot (2026-12-07) was exported from Studio through Luau because the save
dialog could not be driven remotely (1,974 of 1,974 values matched). The D18 snapshot was rebuilt
from it with the same moves made in Studio; a summary fingerprint of all 17 models (323 values)
matched Studio exactly.
