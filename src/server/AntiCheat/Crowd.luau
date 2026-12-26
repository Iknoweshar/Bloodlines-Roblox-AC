local Players = game:GetService("Players")

local Config = require(script.Parent.Config)
local Trail = require(script.Parent.Trail)
local Types = require(script.Parent.Types)

type Body = Types.Body

local Crowd = {}
local bodies: { [Player]: Body } = {}

function Crowd.start(all: { [Player]: Body })
	bodies = all
end

function Crowd.humanoid(part: Instance): (Humanoid?, Model?)
	local model: any = part:FindFirstAncestorWhichIsA("Model")
	while model and model ~= workspace do
		local hum = model:FindFirstChildOfClass("Humanoid")
		if hum then
			return hum, model
		end
		model = model:FindFirstAncestorWhichIsA("Model")
	end
	return nil, nil
end

function Crowd.of(part: BasePart): Body?
	if part:IsGrounded() then
		return nil
	end
	local _, model = Crowd.humanoid(part)
	local plr = model and Players:GetPlayerFromCharacter(model)
	return if plr then bodies[plr] else nil
end

function Crowd.steady(s: Body, other: Body): boolean
	local at: Body? = other
	for _ = 1, 10 do
		if not at then
			return true
		end
		if at == s or at.doubt or at.goal then
			return false
		end
		at = at.on
	end
	return false
end

function Crowd.below(s: Body, p: Types.Sample): Body?
	for _, other in bodies do
		if other == s or (other.last - p.pos).Magnitude > 40 or not Crowd.steady(s, other) then
			continue
		end
		for ago = 0, 0.6, 0.05 do
			local pos = if p.t - ago > other.trustAt then Trail.at(other, p.t - ago) else nil
			local gap = if pos then p.pos - pos else Vector3.zero
			if gap.Y > 3.5 and gap.Y < 7 and Vector3.new(gap.X, 0, gap.Z).Magnitude < 3 then
				return other
			end
		end
	end
	return nil
end

function Crowd.shaken(s: Body, now: number): boolean
	local own = if now - s.wild < Config.disturbTime then s.wildSince else math.huge
	for _, other in bodies do
		if
			other ~= s
			and now - other.wild < Config.disturbTime
			and other.wildSince < own
			and (other.last - s.last).Magnitude < Config.disturbRadius
		then
			return true
		end
	end
	return false
end

return Crowd
