local Players = game:GetService("Players")

local Automation = require(script.Parent.Automation)
local Config = require(script.Parent.Config)
local Flags = require(script.Parent.Flags)
local Rate = require(script.Parent.Rate)
local Surroundings = require(script.Parent.Surroundings)
local Types = require(script.Parent.Types)

type Options = Types.GuardOptions
type Bucket = { n: number, t: number, warned: number }

local ALL = {}
local buckets: { [Player]: { [any]: Bucket } } = {}
local refusals: { [Player]: { [string]: { number } } } = {}
local ready: { [Player]: { [any]: number } } = {}

local Guard = {
	covered = setmetatable({}, { __mode = "k" }) :: { [any]: boolean },
}

function Guard.position(_: Player): (Vector3?, Vector3?)
	return nil, nil
end

local function mine(all: { [Player]: any }, plr: Player): any
	local list = all[plr]
	if not list then
		list = {}
		all[plr] = list
	end
	return list
end

local function take(plr: Player, key: any, rate: number, burst: number, name: string): boolean
	local list = mine(buckets, plr)
	local now = os.clock()
	local b: Bucket = list[key]
	if not b then
		b = { n = burst, t = now, warned = -1 }
		list[key] = b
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

local function gap(place: any, pos: Vector3): number
	local kind = typeof(place)
	if kind == "Vector3" then
		return (place - pos).Magnitude
	elseif kind == "CFrame" then
		return (place.Position - pos).Magnitude
	elseif kind ~= "Instance" then
		return math.huge
	elseif place:IsA("BasePart") then
		return Surroundings.gap(place.CFrame, place.Size, pos)
	elseif place:IsA("Model") then
		local cf, size = place:GetBoundingBox()
		return Surroundings.gap(cf, size, pos)
	elseif place:IsA("Attachment") then
		return (place.WorldPosition - pos).Magnitude
	end
	local best = math.huge
	for _, v in place:GetChildren() do
		if v:IsA("BasePart") or v:IsA("Model") then
			best = math.min(best, gap(v, pos))
		end
	end
	return best
end

function Guard.distance(plr: Player, place: any): (number, boolean)
	local pos, last = Guard.position(plr)
	if not last then
		return math.huge, false
	end
	local dist = gap(place, last)
	return if pos then math.min(dist, gap(place, pos)) else dist, pos ~= nil
end

local function middle(place: any): (Vector3?, Instance?)
	local kind = typeof(place)
	if kind == "Vector3" then
		return place, nil
	elseif kind == "CFrame" then
		return place.Position, nil
	elseif kind ~= "Instance" then
		return nil, nil
	elseif place:IsA("BasePart") then
		return place.Position, place
	elseif place:IsA("Attachment") then
		return place.WorldPosition, place.Parent
	elseif place:IsA("Model") then
		return place:GetPivot().Position, place
	end
	return nil, nil
end

function Guard.sees(plr: Player, place: any): boolean
	local pos, last = Guard.position(plr)
	local to, object = middle(place)
	if not last or not to then
		return false
	end
	local skip: { Instance } = {}
	for _, other in Players:GetPlayers() do
		if other.Character then
			table.insert(skip, other.Character)
		end
	end
	local whole = object and (object:FindFirstAncestorWhichIsA("Model") or object)
	if whole and whole ~= workspace then
		table.insert(skip, whole)
	elseif object then
		table.insert(skip, object)
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = skip
	params.RespectCanCollide = true
	for _, up in { 0, 1.5, 4 } do
		local from = (pos or last) + Vector3.new(0, up, 0)
		if not workspace:Raycast(from, to - from, params) then
			return true
		end
	end
	return false
end

function Guard.refuse(plr: Player, reason: string, info: string)
	local list = mine(refusals, plr)
	local times = list[info] or {}
	list[info] = times
	local now = os.clock()
	table.insert(times, now)
	while now - times[1] > Config.refuseWindow do
		table.remove(times, 1)
	end
	if #times >= Config.refuseLimit then
		table.clear(times)
		Flags.add(plr, reason, info)
	end
end

function Guard.calm(plr: Player, key: any, name: string, opts: Options): boolean
	local rate = opts.rate or 10
	return plr.Parent == Players
		and take(plr, ALL, Config.remoteRate, Config.remoteBurst, "total")
		and take(plr, key, rate, opts.burst or rate * 2, name)
end

function Guard.permit(plr: Player, key: any, name: string, opts: Options, place: any, range: number): boolean
	if not opts.always and Flags.restricted(plr) then
		return false
	end
	if opts.alive and not alive(plr) then
		if opts.strict then
			Guard.refuse(plr, "undead", name .. " while dead")
		end
		return false
	end
	local now = os.clock()
	local times = mine(ready, plr)
	if opts.cooldown and not Rate.open(times[key] or 0, now) then
		if opts.strict then
			Guard.refuse(plr, "rapid", name .. " on cooldown")
		end
		return false
	end
	if opts.when and not opts.when(plr) then
		if opts.strict then
			Guard.refuse(plr, "transition", name .. " at the wrong time")
		end
		return false
	end
	if place ~= nil then
		local dist, sure = Guard.distance(plr, place)
		if dist > range then
			if sure then
				Guard.refuse(plr, "reach", name .. " from too far")
			end
			return false
		end
		if opts.sight and not Guard.sees(plr, place) then
			return false
		end
	end
	if opts.cooldown then
		times[key] = Rate.after(times[key] or 0, now, opts.cooldown)
	end
	if opts.pattern then
		Automation.track(plr, key)
	end
	return true
end

function Guard.connect(remote: any, opts: Options, fn: (Player, ...any) -> ...any)
	assert(opts.args, "guard needs args for " .. remote.Name)
	local checks = opts.args :: { (any) -> boolean }

	local function run(plr: Player, ...)
		if not Guard.calm(plr, remote, remote.Name, opts) then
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
		local place = nil
		if opts.near then
			place = opts.near(plr, ...)
			if place == nil then
				return
			end
		end
		if Guard.permit(plr, remote, remote.Name, opts, place, opts.range or 15) then
			return fn(plr, ...)
		end
	end

	Guard.covered[remote] = true
	if remote:IsA("RemoteFunction") then
		remote.OnServerInvoke = run
	else
		remote.OnServerEvent:Connect(run)
	end
end

Players.PlayerRemoving:Connect(function(plr)
	buckets[plr] = nil
	refusals[plr] = nil
	ready[plr] = nil
end)

return Guard
