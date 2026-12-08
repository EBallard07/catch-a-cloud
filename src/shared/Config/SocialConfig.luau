--!strict
-- Visits, watering and Hearts (D27 S6, PLAN.md section 22). Numbers are
-- placeholders, tuned from playtest telemetry.

local SocialConfig = {
	MaxWatersPerDay = 20, -- waters a visitor can give in a day, all islands together
	MaxHeartsPerDay = 20, -- Hearts a visitor can give in a day (one per island)
	VisitWaterBoost = 0.1, -- growth a visitor's water adds to someone else's plot
	VisitWaterReward = 3, -- Sunbeams the visitor gets for each water
	MaxHearts = 1000000, -- Hearts one island can hold
	VisitRange = 40, -- studs from an island's centre to water it or give it a Heart
}

return SocialConfig
