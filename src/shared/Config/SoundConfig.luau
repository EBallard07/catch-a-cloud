--!strict
-- Sound (D27 S3). Free Creator Store audio only: nothing uploaded, nothing
-- bought. Every id below loaded in Studio on 2026-12-07 (IsLoaded, length > 0);
-- a missing or broken id is skipped, never an error. Pure Luau, so the sound
-- setting maths is tested in Lune.

local SoundConfig = {}

-- The player's sound setting, saved as `settings.sound`.
SoundConfig.ALL = 0 -- music and effects
SoundConfig.EFFECTS = 1 -- effects only
SoundConfig.OFF = 2 -- silence
SoundConfig.MODES = { 0, 1, 2 }

SoundConfig.Effects = {
	catch = { id = 135385970610304, volume = 0.6 }, -- "Twinkle08": a sparkly chime when a cloud is netted
	coin = { id = 1169806635, volume = 0.35 }, -- Sunbeams or fluff came in
	swish = { id = 9126283592, volume = 0.5 }, -- the net is grabbed
	giggle = { id = 99409176579366, volume = 0.45 }, -- a happy little squeak from a caught cloud
	miss = { id = 131592087962832, volume = 0.45 }, -- "Miss Decline": the cloud wriggled free
	poof = { id = 109359226723492, volume = 0.4 }, -- a cloud drifts away
	levelUp = { id = 111024425308324, volume = 0.6 }, -- a quest, page or island level is done
	tap = { id = 113540004808215, volume = 0.25 }, -- any UI button
	star = { id = 139330213484352, volume = 0.5 }, -- a new Cloud Book entry
} :: { [string]: { id: number, volume: number } }

-- Music per world; worlds not listed use `hub`.
SoundConfig.Music = {
	hub = { id = 109989754107173, volume = 0.18 }, -- "Peppy Penguin Party"
	Meadow = { id = 131851738367101, volume = 0.18 }, -- "Bed & Breakfast"
	StarryNight = { id = 127351009735659, volume = 0.2 }, -- "a lullaby for the underwater cyclops"
	BubbleBay = { id = 127351009735659, volume = 0.2 },
	RainbowFalls = { id = 109013970903424, volume = 0.18 }, -- "Arsilia Rich (Day)"
	CandySky = { id = 132921711367845, volume = 0.18 }, -- "Ahead"
	SnowglobeHills = { id = 131851738367101, volume = 0.18 },
} :: { [string]: { id: number, volume: number } }

SoundConfig.MusicFade = 1.5 -- seconds to cross-fade between worlds
SoundConfig.PitchWobble = 0.06 -- effects play a little higher or lower each time, so repeats don't grate

-- A saved setting is a whole number 0, 1 or 2; anything else means "all on".
function SoundConfig.clean(mode: any): number
	if type(mode) == "number" and (mode == 0 or mode == 1 or mode == 2) then
		return mode
	end
	return SoundConfig.ALL
end

-- The button cycles: all on, effects only, off, and back.
function SoundConfig.nextMode(mode: any): number
	return (SoundConfig.clean(mode) + 1) % 3
end

function SoundConfig.musicOn(mode: any): boolean
	return SoundConfig.clean(mode) == SoundConfig.ALL
end

function SoundConfig.effectsOn(mode: any): boolean
	return SoundConfig.clean(mode) ~= SoundConfig.OFF
end

-- The track for a world id (or the hub track for an unknown world).
function SoundConfig.musicFor(world: any): { id: number, volume: number }
	local track = if type(world) == "string" then SoundConfig.Music[world] else nil
	return track or SoundConfig.Music.hub
end

-- The button's icon and words for a mode.
function SoundConfig.label(mode: any): (string, string)
	local m = SoundConfig.clean(mode)
	if m == SoundConfig.ALL then
		return "🔊", "Sound: On"
	elseif m == SoundConfig.EFFECTS then
		return "🔉", "Music: Off"
	end
	return "🔇", "Sound: Off"
end

return SoundConfig
