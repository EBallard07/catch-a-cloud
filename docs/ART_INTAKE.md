# Art intake: Codex's Blender work into the game (D29)

How a model gets from Codex's Blender scene into Catch A Cloud, and where each piece stands.
Contract details: `~/CIEL/Claude/_handoffs/outbox/catch-a-cloud-blender-art-to-codex-2026-12-07.md`.

## The path for one model
1. Codex builds it in Blender (done for most pieces, see below).
2. Codex exports FBX at 1 Blender unit = 1 stud, front -Z, pivot as the slot says. Every export headed
   into Studio is saved in `art/export/` of the Mac clone (`~/Documents/catch-the-cloud/art/export`;
   Master's standing rule, 2026-12-14).
3. **Master's named yes** to upload; Codex imports with Studio's 3D Importer (moderation may take a while).
4. Codex places it at its slot under `Workspace/Templates/...` (or `Workspace/World/...` for maps).
5. Playtest. The server prints `[Assets]` lines at start for any slot that breaks its contract
   (missing names, wrong pivot, unknown id, decor too wide). No line = the slot is good.
6. **Master's named yes** to save the place. Master approves the look.

Every slot below works the moment the model is on the shelf: no code change.

## Slots
| Slot | Pivot | Rules | Today |
|---|---|---|---|
| `Templates/Clouds/<CloudType>` (13) | centre | `MeshArt` + `PartArt` folders | parts; Sunny has a mesh |
| `Templates/Clouds/StormCloud` | centre | | storm clouds use Rainy |
| `Templates/Plants/<Id>` (3) | bottom | | simple parts |
| `Templates/Nimbus` | centre | parts `EyeL`, `EyeR` (they blink by squashing flat) | code parts |
| `Templates/Pets/<CloudType>` | centre | about 2.5 studs; parts named `Puff` shimmer on Rainbow pets | code parts |
| `Templates/Decor/<DecorId>` (19) | bottom | front -Z, at most 16 studs across at scale 1 (lobe gardens draw it 1.5x); colours kept; a child `Spin` model is reserved for moving parts | code shapes |
| `Templates/Kingdom/<PieceId>` (11, D46-D51) | bottom centre | front -Z faces the island centre; parts named `Wall*`/`Roof*`/`Trim*` are recoloured per style; roof versions in child models `Roof_Cone`, `Roof_Dome`, `Roof_Puff`, `Roof_Flat`; the Moat's water part is named `Pond` ([art brief](https://claude.ai/artifact/SRcEvtGkLvuN3xV2RcuK4u), approved 2026-12-14) | code stand-ins (`KingdomBuilder`) |
| `Templates/Scenery/<Kind>` (10): `Tree`, `BlossomTree`, `PineTree`, `Bush`, `Flowers`, `SunFlower`, `Mushroom`, `Rock`, `CloudTuft`, `LampPost` | bottom | 12 parts or fewer; scaled 1.5 to 2.4x at random | code shapes (`SceneryBuilder`) |
| `Templates/Collectables/<Id>` | hats: bottom | hats weld on the head | code stand-ins |
| `Templates/Storm/StormKing` | centre | optional `Face` + `FaceSad` (both needed for the swap) | code parts |
| `Templates/Plaza/<Slot>` (D36): `Ground`, `Stage`, `Showcase`, `GiftPost`, `Stall` (or `Stall_<Shop>`), `JellyPad`, `CourseDeck` | bottom centre; `JellyPad`, `CourseDeck`, `Ground`: centre of the top face | front -Z faces the plaza centre; named parts `Floor`, `Board`, `Post`, `Counter`, `Pad`, `Deck` ([art brief](https://claude.ai/artifact/7sX8RrKQdCyRLCRisZcA1M)) | code stand-ins (`PlazaBuilder`) |
| `World/Shared`, `Homes`, `Portals`, `Worlds`, `Critters` | see handoff | tags, reach, part budgets | hand-placed stand-ins |

Nimbus and pets are drawn on each player's device: the server copies them to
`ReplicatedStorage/ClientTemplates` at start, so Codex still only uses `Workspace/Templates`.

## Codex's work so far (checked 2026-12-08)
All `.blend` scenes plus review renders in `~/CIEL/Codex/Catch A Cloud <name> <id>/`. Nothing is
exported, uploaded or on the shelf yet.

| Folder | Goes to | Waiting on |
|---|---|---|
| art review, expanded plaza | `World/Shared` + plaza tags, StormKing, clouds | export, upload yes |
| one island hub | **design change**: one plaza island + private "My Island" | Master's choice |
| Sky Worlds | `World/Worlds/<id>` | export, upload yes |
| Nimbus | `Templates/Nimbus` | export, upload yes |
| Meadow and garden; Candy and Starry critters; final critters and island growth | critters, `Templates/Plants`, island pieces | export, upload yes; island pieces wait on the hub choice |
| island decor | `Templates/Decor/<id>` | export, upload yes |
| shop gear | `Templates/Collectables/<id>` | export, upload yes |
| shop coils | coil thumbnails in the shop | wired (commit f49e440); emoji fallback open |
| Robux shop | **design change**: coils for Robux, a Game Passes tab | Master's choice |
| UI review, raised icons, shop redesign, shop reference | UI icons and style sheet | PNG files, upload yes, then Claude wires ids |
| world backgrounds | skyboxes | six-face images, upload yes, then wiring |
