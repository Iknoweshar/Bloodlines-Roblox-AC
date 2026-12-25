local Types = require(script.Parent.Types)

type Body = Types.Body

local FOOT = Vector3.new(3, 1, 3)
local NEAR = Vector3.new(6, 6, 6)
local WATER = Vector3.new(2, 2, 2)

local Surroundings = {}

local function carried(plr: Player, part: BasePart): boolean
	if part.Anchored then
		return false
	end
	local ok, owner = pcall(part.GetNetworkOwner, part)
	return ok and owner == plr
end

function Surroundings.ground(s: Body, pos: Vector3, extra: number): boolean
	local reach = s.hum.HipHeight + s.root.Size.Y / 2 + extra
	local from = CFrame.new(pos)
	local hit = workspace:Blockcast(from, FOOT, Vector3.new(0, -reach, 0), s.ray)
	if not hit then
		return false
	end
	if not carried(s.plr, hit.Instance) then
		return true
	end

	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.RespectCanCollide = true
	params.IgnoreWater = true
	params.CollisionGroup = s.root.CollisionGroup
	local skip: { Instance } = { s.char }
	for _ = 1, 4 do
		table.insert(skip, hit.Instance)
		reach += math.min(hit.Instance.Size.Magnitude, 20)
		params.FilterDescendantsInstances = skip
		hit = workspace:Blockcast(from, FOOT, Vector3.new(0, -reach, 0), params)
		if not hit then
			return false
		end
		if not carried(s.plr, hit.Instance) then
			return true
		end
	end
	return false
end

function Surroundings.wall(s: Body, pos: Vector3): (boolean, boolean)
	local near = false
	for _, part in workspace:GetPartBoundsInBox(CFrame.new(pos), NEAR, s.overlap) do
		if not carried(s.plr, part) then
			if part:IsA("TrussPart") then
				return true, true
			end
			near = true
		end
	end
	return near, false
end

function Surroundings.water(pos: Vector3): boolean
	local region = Region3.new(pos - WATER, pos + WATER):ExpandToGrid(4)
	local mats = workspace.Terrain:ReadVoxels(region, 4)
	for x = 1, mats.Size.X do
		for y = 1, mats.Size.Y do
			for z = 1, mats.Size.Z do
				if mats[x][y][z] == Enum.Material.Water then
					return true
				end
			end
		end
	end
	return false
end

function Surroundings.blocked(s: Body, from: Vector3, to: Vector3): string?
	local move = to - from
	local hit = workspace:Raycast(from, move, s.ray)
	if not hit or not (hit.Instance.Anchored or hit.Instance == workspace.Terrain) then
		return nil
	end

	local side = Vector3.new(-move.Z, 0, move.X)
	if side.Magnitude > 0.1 then
		side = side.Unit * 2.5
		for _, offset in { side, -side } do
			local mid = from + move / 2 + offset
			if not workspace:Raycast(from, mid - from, s.ray) and not workspace:Raycast(mid, to - mid, s.ray) then
				return nil
			end
		end
	end
	return hit.Instance.Name
end

function Surroundings.fastPart(s: Body, pos: Vector3, radius: number, speed: number): boolean
	for _, part in workspace:GetPartBoundsInRadius(pos, radius, s.overlap) do
		if not part.Anchored and part.AssemblyLinearVelocity.Magnitude > speed and not carried(s.plr, part) then
			return true
		end
	end
	return false
end

return Surroundings
