local Crowd = require(script.Parent.Crowd)
local Forces = require(script.Parent.Forces)

local SPARE = 3
local PIECES = 400
local KEEP = 1

local Loose = {}
local known: { [BasePart]: { at: number, held: boolean } } = setmetatable({}, { __mode = "k" }) :: any

function Loose.mover(part: BasePart): Player?
	if part == workspace.Terrain or part:IsGrounded() then
		return nil
	end
	local ok, plr = pcall(part.GetNetworkOwner, part)
	return if ok then plr else nil
end

local function pieces(part: BasePart): { BasePart }
	local all = part:GetConnectedParts(true) :: { any }
	if not table.find(all, part) then
		table.insert(all, part)
	end
	return all
end

local function driven(part: BasePart): boolean
	for _, v in pieces(part) do
		if v:IsA("VehicleSeat") or (v:IsA("Seat") and v.Occupant) then
			return true
		end
	end
	return false
end

local function standing(part: BasePart): boolean
	local hum, model = Crowd.humanoid(part)
	local root = hum and hum.RootPart
	if not hum or not model or not root or Crowd.of(part) then
		return false
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { model }
	params.RespectCanCollide = true
	local leg = model:FindFirstChild("Left Leg")
	local legs = if leg and leg:IsA("BasePart") then leg.Size.Y else 0
	local reach = hum.HipHeight + root.Size.Y / 2 + legs + 4
	return workspace:Raycast(root.Position, Vector3.new(0, -reach, 0), params) ~= nil
end

local function across(joint: Constraint, from: BasePart): BasePart?
	local a, b = joint.Attachment0, joint.Attachment1
	if not joint.Enabled or not a or not b then
		return nil
	end
	local apart, room = b.WorldPosition - a.WorldPosition, 0
	if joint:IsA("RopeConstraint") or joint:IsA("RodConstraint") then
		room = joint.Length
	elseif joint:IsA("SpringConstraint") then
		room = if joint.LimitsEnabled then joint.MaxLength else joint.FreeLength * 2 + SPARE
	elseif joint:IsA("SlidingBallConstraint") then
		local along = apart:Dot(a.WorldAxis)
		if joint.LimitsEnabled and (along > joint.UpperLimit + SPARE or along < joint.LowerLimit - SPARE) then
			return nil
		end
		apart -= a.WorldAxis * along
	elseif not (joint:IsA("HingeConstraint") or joint:IsA("BallSocketConstraint") or joint:IsA("UniversalConstraint")) then
		return nil
	end
	if apart.Magnitude > room + SPARE then
		return nil
	end
	local other = if a.Parent == from then b.Parent else a.Parent
	return if other and other:IsA("BasePart") then other else nil
end

local function trace(start: BasePart, seen: { [BasePart]: boolean }): boolean
	local queue, done = { start }, 0
	for i = 1, PIECES do
		local at = queue[i]
		if not at or done > PIECES then
			return false
		elseif at:IsGrounded() then
			return true
		end
		for _, part in pieces(at) do
			done += 1
			seen[part] = true
			for _, v in part:GetChildren() do
				if Forces.lifts(v) then
					return true
				end
			end
			for _, joint in part:GetJoints() do
				local other = if joint:IsA("Constraint") then across(joint, part) else nil
				if other and not seen[other] then
					seen[other] = true
					table.insert(queue, other)
				end
			end
		end
	end
	return false
end

local function held(part: BasePart): boolean
	local now = os.clock()
	local last = known[part]
	if last and now - last.at < KEEP then
		return last.held
	end
	local seen = {}
	local ok = trace(part, seen)
	for v in seen do
		known[v] = { at = now, held = ok }
	end
	return ok
end

function Loose.solid(part: BasePart): boolean
	return Loose.mover(part) == nil or driven(part) or standing(part) or held(part)
end

return Loose
