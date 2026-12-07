--!strict
-- Which look the cloud templates use (D20). A cloud template may hold two
-- art folders, PartArt (built from Parts in Studio) and MeshArt (a Blender
-- mesh); each clone keeps only the chosen one. "Parts" is the switch back if
-- a mesh is still in moderation or fails to load. Templates without these
-- folders (Rainy, Windy today) are left as they are.

export type ArtChoice = "Mesh" | "Parts"

local ArtConfig: { CloudArt: ArtChoice } = {
	CloudArt = "Mesh",
}

return ArtConfig
