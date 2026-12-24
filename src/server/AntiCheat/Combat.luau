local Players = game:GetService("Players")

local Flags = require(script.Parent.Flags)
local Movement = require(script.Parent.Movement)
local Types = require(script.Parent.Types)

local Combat = {}
local used = setmetatable({}, { __mode = "k" }) :: { [any]: number }

function Combat.canHit(bodies: { [Player]: Types.Body }, plr: Player, target: Model, range: number): boolean
	local s = bodies[plr]
	if not s or s.hum.Health <= 0 or target == s.char or Flags.restricted(plr) then
		return false
	end

	local from = s.root.Position
	local victim = Players:GetPlayerFromCharacter(target)
	local v = victim and bodies[victim]
	local pos = if v then v.root.Position else target:GetPivot().Position
	local dist = (pos - from).Magnitude
	if v then
		dist = Movement.nearest(v, from, os.clock() - 0.3 - math.min(plr:GetNetworkPing(), 0.5))
	end

	if dist > range + 3 then
		if dist > range * 1.5 + 8 then
			Flags.add(plr, "reach", string.format("%.0f/%.0f", dist, range))
		end
		return false
	end

	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { s.char, target }
	params.RespectCanCollide = true
	return workspace:Raycast(from, pos - from, params) == nil
end

function Combat.canUse(bodies: { [Player]: Types.Body }, plr: Player, tool: Tool, cooldown: number): boolean
	local s = bodies[plr]
	if not s or s.hum.Health <= 0 or tool.Parent ~= s.char or Flags.restricted(plr) then
		return false
	end
	local now = os.clock()
	local gap = now - (used[tool] or -math.huge)
	if gap < cooldown * 0.9 then
		if gap < cooldown * 0.5 then
			Flags.add(plr, "rapid", tool.Name)
		end
		return false
	end
	used[tool] = now
	return true
end

return Combat
