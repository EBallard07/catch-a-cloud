-- Example code list for Catch A Cloud (D28b). Do NOT put real codes in this
-- repo: it is public. In Studio, make a ModuleScript named "CodeList" directly
-- in ServerStorage, paste this in, and change the codes there. ServerStorage is
-- never sent to players, so they can't read the list. Times are UTC seconds
-- (https://www.unixtimestamp.com); 0 means "always started" / "never ends".
-- Rewards: sunbeams, fluff, decor = { [DecorConfig id] = count }.
-- maxLevel (optional): only islands at or below this level can use the code.
return {
	{ code = "EXAMPLE1", starts = 0, ends = 0, maxLevel = 3, reward = { sunbeams = 100 } },
	{
		code = "EXAMPLE2",
		starts = 1796083200,
		ends = 1801353600,
		reward = { fluff = 50, decor = { Lamp = 1 } },
	},
}
