local Players = game:GetService("Players")

local Automation = require(script.Parent.Automation)
local Config = require(script.Parent.Config)
local Flags = require(script.Parent.Flags)
local Types = require(script.Parent.Types)

type Bucket = { n: number, t: number, warned: number }

local ALL = {}
local buckets: { [Player]: { [any]: Bucket } } = {}
local refusals: { [Player]: { [string]: { number } } } = {}

local Guard = {
	covered = setmetatable({}, { __mode = "k" }) :: { [any]: boolean },
}

function Guard.position(_: Player): Vector3?
	return nil
end

local function take(plr: Player, key: any, rate: number, burst: number, name: string): boolean
	local mine = buckets[plr]
	if not mine then
		mine = {}
		buckets[plr] = mine
	end

	local now = os.clock()
	local b = mine[key]
	if not b then
		b = { n = burst, t = now, warned = -1 }
		mine[key] = b
	end

	b.n = math.min(burst, b.n + (now - b.t) * rate)
	b.t = now
	if b.n >= 1 then
		b.n -= 1
		return true
	end
	if now - b.warned > 1 then
		b.warned = now
		Flags.add(plr, "remote", name .. " spam")
	end
	return false
end

local function refuse(plr: Player, kind: string, reason: string, name: string)
	local mine = refusals[plr]
	if not mine then
		mine = {}
		refusals[plr] = mine
	end
	local now = os.clock()
	local list = mine[kind .. name] or {}
	mine[kind .. name] = list
	table.insert(list, now)
	while now - list[1] > Config.refuseWindow do
		table.remove(list, 1)
	end
	if #list >= Config.refuseLimit then
		table.clear(list)
		Flags.add(plr, reason, name .. " " .. kind)
	end
end

local function valid(args: any, checks: { (any) -> boolean }): boolean
	if args.n > #checks then
		return false
	end
	for i, check in checks do
		if not check(args[i]) then
			return false
		end
	end
	return true
end

local function alive(plr: Player): boolean
	local hum = plr.Character and plr.Character:FindFirstChildOfClass("Humanoid")
	return hum ~= nil and hum.Health > 0
end

local function close(plr: Player, place: any, range: number): boolean
	local from = Guard.position(plr)
	if not from or place == nil then
		return false
	end
	local pos = place
	if typeof(place) == "Instance" then
		pos = if place:IsA("Model") then place:GetPivot().Position else place.Position
	end
	return (pos - from).Magnitude <= range
end

Players.PlayerRemoving:Connect(function(plr)
	buckets[plr] = nil
	refusals[plr] = nil
end)

function Guard.connect(remote: any, opts: Types.GuardOptions, fn: (Player, ...any) -> ...any)
	assert(opts.args, "guard needs args for " .. remote.Name)
	local rate = opts.rate or 10
	local burst = opts.burst or rate * 2
	local checks = opts.args :: { (any) -> boolean }
	local last = setmetatable({}, { __mode = "k" }) :: { [Player]: number }

	local function run(plr: Player, ...)
		if plr.Parent ~= Players then
			return
		end
		if not take(plr, ALL, Config.remoteRate, Config.remoteBurst, "total") then
			return
		end
		if not take(plr, remote, rate, burst, remote.Name) then
			return
		end
		if not valid(table.pack(...), checks) then
			Flags.add(plr, "badargs", remote.Name)
			return
		end
		if opts.allow and not opts.allow(plr) then
			Flags.add(plr, "denied", remote.Name)
			return
		end
		if not opts.always and Flags.restricted(plr) then
			return
		end
		if opts.alive and not alive(plr) then
			if opts.strict then
				refuse(plr, "while dead", "undead", remote.Name)
			end
			return
		end
		if opts.when and not opts.when(plr) then
			if opts.strict then
				refuse(plr, "at the wrong time", "transition", remote.Name)
			end
			return
		end
		if opts.near and not close(plr, opts.near(plr, ...), opts.range or 15) then
			refuse(plr, "from too far", "reach", remote.Name)
			return
		end
		if opts.cooldown then
			local now = os.clock()
			local ready = last[plr] or 0
			if now < ready - math.min(0.1, opts.cooldown * 0.1) then
				if opts.strict then
					refuse(plr, "on cooldown", "rapid", remote.Name)
				end
				return
			end
			last[plr] = math.max(now, ready) + opts.cooldown
		end
		if opts.pattern then
			Automation.track(plr, remote)
		end
		return fn(plr, ...)
	end

	Guard.covered[remote] = true
	if remote:IsA("RemoteFunction") then
		remote.OnServerInvoke = run
	else
		remote.OnServerEvent:Connect(run)
	end
end

return Guard
