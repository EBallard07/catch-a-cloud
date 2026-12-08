--!strict
-- Visits, cheers and Hearts (D27 S6; cheers replace watering in D31). Numbers are
-- placeholders, tuned from playtest telemetry.

local SocialConfig = {
	MaxWatersPerDay = 20, -- cheers a visitor can give in a day, all islands together (one per pen)
	MaxHeartsPerDay = 20, -- Hearts a visitor can give in a day (one per island)
	CheerSeconds = 60, -- a cheer adds this many seconds of the pen's earnings (D31)
	VisitWaterReward = 50, -- Sunbeams the visitor gets for each cheer (D31: pen-era prices)
	MaxHearts = 1000000, -- Hearts one island can hold
	VisitRange = 40, -- studs from an island's centre to cheer it or give it a Heart
}

return SocialConfig
