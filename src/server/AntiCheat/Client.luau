local Config = require(script.Parent.Config)
local Flags = require(script.Parent.Flags)
local Types = require(script.Parent.Types)

type Body = Types.Body
type Claim = { since: number, last: number, n: number, real: any }

local STATS = 5
local PARTS = 7

local Client = {}
local claims: { [Body]: { [any]: Claim } } = setmetatable({}, { __mode = "k" }) :: any

local function number(v: any): boolean
	return type(v) == "number" and v == v
end

local function valid(stats: any, parts: any): boolean
	if type(stats) ~= "table" or type(parts) ~= "table" then
		return false
	end
	for i = 1, STATS do
		if not number(stats[i]) then
			return false
		end
	end
	for i, v in parts do
		if not number(i) or i > PARTS or type(v) ~= "table" or typeof(v[1]) ~= "Vector3" or v[1] ~= v[1] then
			return false
		end
	end
	return true
end

local function holds(s: Body, key: any, wrong: boolean, real: any, now: number): boolean
	local mine = claims[s]
	if not mine then
		mine = {}
		claims[s] = mine
	end
	local c = mine[key]
	if not wrong then
		mine[key] = nil
		return false
	elseif not c or c.real ~= real or now - c.last > Config.claimGap then
		mine[key] = { since = now, last = now, n = 1, real = real }
		return false
	end
	c.last = now
	c.n += 1
	if c.n < Config.claimCount or now - c.since < Config.claimTime then
		return false
	end
	c.since = now + Config.claimEvery - Config.claimTime
	return true
end

function Client.report(plr: Player, s: Body, stats: any, parts: any, now: number): boolean
	if not valid(stats, parts) then
		return false
	end

	local hum = s.hum
	local real = {
		{ "WalkSpeed", stats[1], math.max(hum.WalkSpeed, Config.clientSpeed) },
		{ "JumpPower", stats[2], hum.JumpPower },
		{ "JumpHeight", stats[3], hum.JumpHeight },
	}
	for _, v in real do
		local name, said, is = v[1] :: string, v[2] :: number, v[3] :: number
		if holds(s, name, said > is + 0.5, is, now) then
			Flags.add(plr, "altered", string.format("%s %.0f, should be %.0f", name, said, is))
		end
	end
	local gravity = workspace.Gravity
	if holds(s, "Gravity", math.abs(stats[4] - gravity) > 1, gravity, now) then
		Flags.add(plr, "altered", string.format("Gravity %.0f, should be %.0f", stats[4], gravity))
	end

	local lifts = 0
	for v in s.movers do
		if v:IsDescendantOf(s.char) then
			lifts += 1
		end
	end
	if holds(s, "movers", stats[5] > lifts, lifts, now) then
		Flags.add(plr, "mover", string.format("%.0f the server didn't make", stats[5] - lifts))
	end

	for _, v in parts do
		local size, part = v[1] :: Vector3, v[2]
		if typeof(part) == "Instance" and part:IsA("BasePart") and part:IsDescendantOf(workspace) then
			local is = part.Size
			if holds(s, part, size.Magnitude > is.Magnitude * 1.25 + 0.5, is, now) then
				Flags.add(
					plr,
					"resized",
					string.format("%s %.0f studs, should be %.0f", part.Name, size.Magnitude, is.Magnitude)
				)
			end
		end
	end
	return true
end

return Client
