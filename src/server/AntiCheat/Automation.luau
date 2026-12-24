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

Players.PlayerRemoving:Connect(function(plr)
	tracks[plr] = nil
end)

return Automation
