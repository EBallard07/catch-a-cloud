--!strict
-- The guided opening (D27 S4b): instead of random Sky Quests, a new player gets
-- a few steps, one at a time, each paying a few Sunbeams. Saved as
-- `intro = { step, progress }`; a step past the last means done, and then the
-- normal Sky Quests start. Players who already had catches skip it. Pure Luau.

local Intro = {}

export type Step = { id: string, event: string, goal: number, reward: number, text: string, doneBy: string? }
export type State = { step: number, progress: number }

-- Short words for young readers. `event` is what counts toward the step.
Intro.STEPS = {
	{ id = "catch", event = "catch", goal = 1, reward = 10, text = "Catch a cloud!" },
	{ id = "pen", event = "pen", goal = 1, reward = 10, text = "Take it home to a pen!" },
	-- the pen earns on its own, so collecting early finishes this step too (D31)
	{
		id = "more",
		event = "catch",
		goal = 2,
		reward = 10,
		text = "Catch 2 more clouds!",
		doneBy = "collect",
	},
	{ id = "collect", event = "collect", goal = 1, reward = 15, text = "Step on the pen to collect!" },
	-- the first four steps pay for island level 2 (IslandConfig), so the goal shows at once (D27 S5)
	{ id = "island", event = "island", goal = 1, reward = 20, text = "Grow your island!" },
} :: { Step }

function Intro.isDone(state: any): boolean
	return type(state) ~= "table" or type(state.step) ~= "number" or state.step > #Intro.STEPS
end

-- The step the player is on now, or nil when the intro is done.
function Intro.current(state: any): Step?
	if Intro.isDone(state) then
		return nil
	end
	return Intro.STEPS[state.step]
end

-- Counts `amount` of `event`. Returns the reward to pay (0 if no step finished)
-- and the last step finished, if any. A finished step moves on at once; extra
-- counts never spill into the next step. A step with `doneBy` also finishes
-- when that event happens, and the event then counts for the next step.
function Intro.record(state: State, event: string, amount: number): (number, Step?)
	local step = Intro.current(state)
	if not step or amount <= 0 then
		return 0, nil
	end
	if step.doneBy == event then
		state.step += 1
		state.progress = 0
		local more, last = Intro.record(state, event, amount)
		return step.reward + more, last or step
	end
	if step.event ~= event then
		return 0, nil
	end
	state.progress = math.min(step.goal, state.progress + amount)
	if state.progress < step.goal then
		return 0, nil
	end
	state.step += 1
	state.progress = 0
	return step.reward, step
end

-- Moves past every step the player has already done some other way (for
-- example an island grown before the intro asked for it), paying each one, so
-- the intro never asks for something that is now much harder. Returns the
-- reward and the last step skipped, if any.
function Intro.skipDone(state: State, alreadyDone: (Step) -> boolean): (number, Step?)
	local paid, last = 0, nil :: Step?
	local step = Intro.current(state)
	while step and alreadyDone(step) do
		paid += step.reward
		last = step
		state.step += 1
		state.progress = 0
		step = Intro.current(state)
	end
	return paid, last
end

-- A whole-number step from 1 to one past the last, else done (a broken save
-- never traps a player in the intro).
function Intro.clean(state: any): State
	local done = { step = #Intro.STEPS + 1, progress = 0 }
	if type(state) ~= "table" then
		return done
	end
	local step, progress = state.step, state.progress
	if type(step) ~= "number" or step ~= math.floor(step) or step < 1 or step > #Intro.STEPS + 1 then
		return done
	end
	local cur = Intro.STEPS[step]
	local goal = if cur then cur.goal else 0
	if type(progress) ~= "number" or progress ~= progress then
		progress = 0
	end
	return { step = step, progress = math.clamp(math.floor(progress), 0, math.max(0, goal - 1)) }
end

return Intro
