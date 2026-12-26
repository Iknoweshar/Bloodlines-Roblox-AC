local Players = game:GetService("Players")

local Config = require(script.Parent.Config)
local Flags = require(script.Parent.Flags)

type Track = {
	last: number,
	since: number,
	n: number,
	sum: number,
	squares: number,
	streak: number,
}

local Automation = {}
local reactions: { [Player]: { number } } = {}
local tracks: { [Player]: { [any]: Track } } = {}

local function start(now: number): Track
	return { last = now, since = now, n = 0, sum = 0, squares = 0, streak = 0 }
end

function Automation.track(plr: Player, key: any)
	local now = os.clock()
	local mine = tracks[plr]
	if not mine then
		mine = {}
		tracks[plr] = mine
	end
	local t = mine[key]
	if not t or now - t.last > Config.grindBreak then
		mine[key] = start(now)
		return
	end

	local gap = now - t.last
	t.last = now
	t.n += 1
	t.sum += gap
	t.squares += gap * gap

	if now - t.since > Config.grindMinutes * 60 then
		t.since = now
		Flags.add(plr, "grind", Config.grindMinutes .. " minutes without a break")
	end
	if t.n < Config.patternSize then
		return
	end

	local mean = t.sum / t.n
	local spread = math.sqrt(math.max(0, t.squares / t.n - mean * mean)) / math.max(mean, 1e-4)
	t.n = 0
	t.sum = 0
	t.squares = 0

	local tooFast = mean < 1 / Config.clickLimit
	t.streak = if tooFast or spread < Config.patternSpread then t.streak + 1 else 0
	if t.streak >= 2 then
		t.streak = 0
		Flags.add(plr, "robotic", string.format("%.1f/s, %.1f%% spread", 1 / math.max(mean, 1e-4), spread * 100))
	end
end

function Automation.react(plr: Player, startedAt: number)
	local took = os.clock() - startedAt - math.min(plr:GetNetworkPing(), 0.4)
	if math.abs(took) > 1 then
		return
	end
	local list = reactions[plr]
	if not list then
		list = {}
		reactions[plr] = list
	end
	table.insert(list, took)
	if #list < Config.reactionSamples then
		return
	end

	local sum, squares = 0, 0
	for _, t in list do
		sum += t
		squares += t * t
	end
	local mean = sum / #list
	local spread = math.sqrt(math.max(0, squares / #list - mean * mean))
	table.clear(list)
	if (mean < Config.reactionFast and spread < Config.reactionSpread) or spread < Config.reactionFlat then
		Flags.add(plr, "reaction", string.format("%.0fms, %.0fms spread", mean * 1000, spread * 1000))
	end
end

Players.PlayerRemoving:Connect(function(plr)
	reactions[plr] = nil
	tracks[plr] = nil
end)

return Automation
