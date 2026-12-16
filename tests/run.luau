--!strict
-- Minimal test runner for pure shared modules. Run with Lune from the repo root:
--   lune run tests/run
-- Pure modules (Rng, CloudPath, CatchMath) avoid Roblox globals so they load here.

local specs = {
	require("./Rng.spec"),
	require("./StormFace.spec"),
	require("./Play.spec"),
	require("./StickerImages.spec"),
	require("./CloudPath.spec"),
	require("./CatchMath.spec"),
	require("./DataSchema.spec"),
	require("./RateLimiter.spec"),
	require("./Economy.spec"),
	require("./Assets.spec"),
	require("./ArtChoice.spec"),
	require("./YoungAudience.spec"),
	require("./SkyLayout.spec"),
	require("./Variants.spec"),
	require("./Quests.spec"),
	require("./Activities.spec"),
	require("./Worlds.spec"),
	require("./WorldPages.spec"),
	require("./PetsCritters.spec"),
	require("./SixWorlds.spec"),
	require("./CloudSpots.spec"),
	require("./NextUp.spec"),
	require("./Scenery.spec"),
	require("./Kingdom.spec"),
	require("./UiMath.spec"),
	require("./CloudNames.spec"),
	require("./SoundConfig.spec"),
	require("./Nimbus.spec"),
	require("./Intro.spec"),
	require("./Island.spec"),
	require("./Social.spec"),
	require("./DevTools.spec"),
	require("./GameEvents.spec"),
	require("./Codes.spec"),
	require("./Collectables.spec"),
	require("./Transfer.spec"),
	require("./Rarity.spec"),
	require("./Pens.spec"),
	require("./PlazaPlay.spec"),
	require("./Companions.spec"),
	require("./IslandTheme.spec"),
	require("./Buildings.spec"),
	require("./Tow.spec"),
	require("./Snatch.spec"),
	require("./Fuse.spec"),
	require("./MapFit.spec"),
	require("./MapPaint.spec"),
	require("./ModelPaint.spec"),
	require("./Loaned.spec"),
	require("./Boosts.spec"),
	require("./LuckyClouds.spec"),
	require("./Sizes.spec"),
	require("./Boutique.spec"),
}

local passed, failed = 0, 0
for _, spec in specs do
	for name, fn in spec do
		local ok, err = pcall(fn)
		if ok then
			passed += 1
		else
			failed += 1
			print("FAIL  " .. name .. "\n      " .. tostring(err))
		end
	end
end
print(string.format("%d passed, %d failed", passed, failed))
if failed > 0 then
	error("tests failed")
end
