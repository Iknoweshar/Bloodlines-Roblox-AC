local CollectionService = game:GetService("CollectionService")

local Config = require(script.Parent.Config)
local Crowd = require(script.Parent.Crowd)
local Loose = require(script.Parent.Loose)
local Trail = require(script.Parent.Trail)
local Types = require(script.Parent.Types)

type Body = Types.Body

local DOWN = Vector3.new(0, -1, 0)
local FOOT = Vector3.new(2.4, 1, 2.4)
local REACH = Vector3.new(5, 6, 5)
local WATER = Vector3.new(2, 2, 2)
local SLACK = 2
local SIDES = { 0.45, 0.65, 0.85 }

local sides: { Vector3 } = {}
for i = 0, 7 do
	table.insert(sides, Vector3.new(math.cos(i * math.pi / 4), 0, math.sin(i * math.pi / 4)))
end

local Surroundings = {}
local ignored: { [Instance]: boolean } = {}

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

local function without(s: Body, water: boolean): RaycastParams
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { s.char }
	params.RespectCanCollide = true
	params.IgnoreWater = not water
	params.CollisionGroup = s.root.CollisionGroup
	return params
end

local function firm(s: Body, part: BasePart): boolean
	if Loose.solid(part) then
		return true
	end
	local other = Crowd.of(part)
	return other ~= nil and Crowd.steady(s, other)
end

local function thickness(part: BasePart): number
	local cf, size = part.CFrame, part.Size
	return math.abs(cf.RightVector.Y) * size.X + math.abs(cf.UpVector.Y) * size.Y + math.abs(cf.LookVector.Y) * size.Z
end

local function holding(s: Body, hit: RaycastResult?): BasePart?
	local params = nil
	for _ = 1, 8 do
		if not hit then
			return nil
		end
		local part = hit.Instance
		if firm(s, part) then
			return part
		end
		params = params or without(s, true)
		params:AddToFilter(part)
		local from = hit.Position + Vector3.new(0, 0.1, 0)
		local depth = thickness(part) + 2.5
		hit = workspace:Raycast(from, DOWN * depth, params)
		if not hit and Surroundings.water(from + DOWN * depth) then
			return part
		end
	end
	return nil
end

function Surroundings.height(s: Body): number
	return s.hum.HipHeight + s.root.Size.Y / 2 + s.legs
end

function Surroundings.under(s: Body, pos: Vector3): (BasePart?, number)
	local height = Surroundings.height(s)
	local hit = workspace:Raycast(pos, DOWN * (height + SLACK), s.ray)
	local part = holding(s, hit)
	return part, if hit then hit.Position.Y + height else pos.Y
end

function Surroundings.ground(s: Body, pos: Vector3): (BasePart?, number)
	local height = Surroundings.height(s)
	local reach = height + SLACK
	local part, y = Surroundings.under(s, pos)
	if part then
		return part, y
	end

	local hit = workspace:Blockcast(CFrame.new(pos), FOOT, DOWN * (reach - 0.5), s.ray)
	if hit then
		local level = Vector3.new(pos.X, hit.Position.Y + 0.4, pos.Z)
		local edge = hit.Position + Vector3.new(0, 0.4, 0)
		if (edge - level).Magnitude < 0.1 or not workspace:Raycast(level, edge - level, s.ray) then
			part = holding(s, hit)
			if part then
				return part, hit.Position.Y + height
			end
		end
	end

	for i = 1, 8, 2 do
		local side = sides[i] * 1.2
		local wall = workspace:Raycast(pos, side, s.ray)
		if wall then
			side = sides[i] * math.max(0, wall.Distance - 0.1)
		end
		hit = workspace:Raycast(pos + side, DOWN * reach, s.ray)
		part = holding(s, hit)
		if part and hit then
			return part, hit.Position.Y + height
		end
	end
	return nil, pos.Y
end

function Surroundings.step(s: Body, pos: Vector3): number?
	local height = Surroundings.height(s)
	local hit = workspace:Blockcast(CFrame.new(pos), FOOT, DOWN * (height + SLACK - 0.5), s.ray)
	return if hit then hit.Position.Y + height else nil
end

function Surroundings.ledge(s: Body, pos: Vector3): boolean
	local reach = DOWN * (Surroundings.height(s) + 2.5)
	for _, side in sides do
		local hit = workspace:Raycast(pos + side * 1.6, reach, s.ray)
		if hit and Loose.solid(hit.Instance) then
			return true
		end
	end
	return false
end

function Surroundings.ladder(s: Body, pos: Vector3): boolean
	for _, part in workspace:GetPartBoundsInBox(CFrame.new(pos), REACH, s.overlap) do
		if part:IsA("TrussPart") and Loose.solid(part) then
			return true
		end
	end
	local look = flat(s.root.CFrame.LookVector)
	if look.Magnitude < 0.1 then
		return false
	end
	look = look.Unit * 2.5
	for _, dir in { look, Vector3.new(-look.Z, 0, look.X), Vector3.new(look.Z, 0, -look.X), -look } do
		local rungs, was = 0, false
		for y = -3, 2, 0.5 do
			local hit = workspace:Raycast(pos + Vector3.new(0, y, 0), dir, s.ray)
			local solid = hit ~= nil and Loose.solid(hit.Instance)
			if solid and not was then
				rungs += 1
			end
			was = solid
		end
		if rungs >= 2 then
			return true
		end
	end
	return false
end

function Surroundings.touching(s: Body, pos: Vector3): boolean
	local reach = s.root.Size.X / 2 + 1
	for _, y in { -2, 0, 1.5 } do
		for _, dir in sides do
			local hit = workspace:Raycast(pos + Vector3.new(0, y, 0), dir * reach, s.ray)
			if hit and Loose.solid(hit.Instance) then
				return true
			end
		end
	end
	return false
end

function Surroundings.water(pos: Vector3): boolean
	local region = Region3.new(pos - WATER, pos + WATER):ExpandToGrid(4)
	local ok, mats = pcall(workspace.Terrain.ReadVoxels, workspace.Terrain, region, 4)
	if not ok then
		return false
	end
	for _, layer in mats do
		if type(layer) == "table" then
			for _, row in layer do
				if table.find(row, Enum.Material.Water) then
					return true
				end
			end
		end
	end
	return false
end

local function spot(part: BasePart, y: number, pos: Vector3): Types.Spot
	local lift = if part.Anchored then part:GetVelocityAtPosition(pos).Y else 0
	return { y = y, lift = lift, part = part, on = Crowd.of(part) }
end

function Surroundings.floor(s: Body, pos: Vector3, extra: number): Types.Spot?
	local height = Surroundings.height(s)
	local hit = workspace:Raycast(pos, DOWN * (height + SLACK + extra), s.ray)
	local part = holding(s, hit)
	return if hit and part then spot(part, hit.Position.Y + height, pos) else nil
end

function Surroundings.support(s: Body, pos: Vector3): Types.Spot?
	local part, y = Surroundings.ground(s, pos)
	if part then
		return spot(part, y, pos)
	end
	return if Surroundings.water(pos) or Surroundings.ladder(s, pos) then { y = pos.Y, lift = 0 } else nil
end

function Surroundings.slope(s: Body, from: Vector3, to: Vector3): boolean
	local steps = math.clamp(math.ceil((to - from).Magnitude / 4), 1, 16)
	for i = 1, steps do
		if not Surroundings.ground(s, from:Lerp(to, i / steps)) then
			return false
		end
	end
	return true
end

function Surroundings.ignore(object: Instance)
	local parts = object:GetDescendants()
	table.insert(parts, object)
	for _, part in parts do
		if part:IsA("BasePart") and not ignored[part] then
			ignored[part] = true
			part.Destroying:Once(function()
				ignored[part] = nil
			end)
		end
	end
end

local function passable(s: Body, part: BasePart): boolean
	local movedAt = s.moving[part]
	return (movedAt ~= nil and os.clock() - movedAt < 2)
		or ignored[part] == true
		or CollectionService:HasTag(part, Config.ignoreTag)
end

local function obstacle(s: Body, from: Vector3, to: Vector3): BasePart?
	local params = s.ray
	for _ = 1, 30 do
		local hit = workspace:Raycast(from, to - from, params)
		if not hit then
			return nil
		end
		local part = hit.Instance
		if part == workspace.Terrain then
			return part
		end
		local loose = not part:IsGrounded()
		if not loose and not passable(s, part) then
			return part
		end
		if params == s.ray then
			params = without(s, false)
		end
		params:AddToFilter(part)
		if loose then
			params:AddToFilter(part:GetConnectedParts(true) :: any)
		end
	end
	return nil
end

local function avoidable(s: Body, from: Vector3, to: Vector3): boolean
	local move = to - from
	local side = Vector3.new(-move.Z, 0, move.X)
	local middle = from + move / 2
	local far, room = move.Magnitude > 6, s.budget + 4
	local turns = { middle + Vector3.new(0, 7, 0) }
	if side.Magnitude > 0.1 then
		side = side.Unit
		for _, wide in if far then { 2.5, move.Magnitude * 0.4, move.Magnitude * 0.8 } else { 2.5 } do
			table.insert(turns, middle + side * wide)
			table.insert(turns, middle - side * wide)
		end
	end
	if far then
		table.insert(turns, Vector3.new(from.X, to.Y, to.Z))
		table.insert(turns, Vector3.new(to.X, to.Y, from.Z))
	end

	local first: { Vector3 }, second: { Vector3 } = {}, {}
	for _, turn in turns do
		if (turn - from).Magnitude + (to - turn).Magnitude < room then
			local leaves, arrives = not obstacle(s, from, turn), not obstacle(s, turn, to)
			if leaves and arrives then
				return true
			end
			if leaves then
				table.insert(first, turn)
			elseif arrives then
				table.insert(second, turn)
			end
		end
	end
	for _, a in if s.stall > 0 then first else {} do
		for _, b in second do
			if (a - from).Magnitude + (b - a).Magnitude + (to - b).Magnitude < room and not obstacle(s, a, b) then
				return true
			end
		end
	end
	return false
end

function Surroundings.blocked(s: Body, from: Vector3, to: Vector3): BasePart?
	local wall = obstacle(s, from, to)
	return if wall and not avoidable(s, from, to) then wall else nil
end

local function squeezed(s: Body, from: Vector3, to: Vector3): BasePart?
	local move = flat(to - from)
	if move.Magnitude < 0.05 then
		return nil
	end
	local side = Vector3.new(-move.Z, 0, move.X).Unit
	local function beside(way: number): BasePart?
		for _, wide in SIDES do
			local wall = obstacle(s, from + side * wide * way, to + side * wide * way)
			if wall then
				return wall
			end
		end
		return nil
	end
	local wall = beside(1)
	return if wall and beside(-1) then wall else nil
end

function Surroundings.chasm(s: Body, from: Vector3, to: Vector3): number
	local move = flat(to - from)
	local steps = math.clamp(math.ceil(move.Magnitude / 3), 1, 40)
	local side = Vector3.new(-move.Z, 0, move.X).Unit
	local high = math.max(from.Y, to.Y) + 4
	local down = DOWN * (high - math.min(from.Y, to.Y) + Surroundings.height(s) + 10)
	local run, most = 0, 0
	for i = 1, steps - 1 do
		local spot, found = from:Lerp(to, i / steps), false
		local at = Vector3.new(spot.X, high, spot.Z)
		for _, wide in { 0, 6, -6, 12, -12 } do
			if workspace:Raycast(at + side * wide, down, s.ray) then
				found = true
				break
			end
		end
		run = if found then 0 else run + move.Magnitude / steps
		most = math.max(most, run)
	end
	return most
end

function Surroundings.reaches(s: Body, from: Vector3, to: Vector3, seat: Instance): boolean
	local params = without(s, false)
	params:AddToFilter(seat:FindFirstAncestorWhichIsA("Model") or seat)
	local function open(a: Vector3, b: Vector3): boolean
		local hit = workspace:Raycast(a, b - a, params)
		return hit == nil or not hit.Instance:IsGrounded() or passable(s, hit.Instance)
	end
	for _, y in { 0, 4, 8 } do
		local up = Vector3.new(0, y, 0)
		if open(from, from + up) and open(from + up, to + up) and open(to + up, to) then
			return true
		end
	end
	return false
end

local function detour(s: Body, pos: Vector3, samples: { Types.Sample }): Vector3?
	local best, far = 4, nil
	local move = pos - s.clear
	for _, p in samples do
		local to = p.pos - s.clear
		local part = if move.Magnitude > 0.1 then math.clamp(to:Dot(move) / move:Dot(move), 0, 1) else 0
		local off = (to - move * part).Magnitude
		if off > best then
			best, far = off, p.pos
		end
	end
	return far
end

function Surroundings.crossed(s: Body, pos: Vector3): BasePart?
	local samples = Trail.since(s, s.clearAt)
	if not obstacle(s, s.clear, pos) then
		local far = detour(s, pos, samples)
		if (not far or not obstacle(s, s.clear, far)) and not squeezed(s, s.clear, pos) then
			return nil
		end
	end
	local from = s.clear
	for _, sample in samples do
		local wall = Surroundings.blocked(s, from, sample.pos) or squeezed(s, from, sample.pos)
		if wall then
			return wall
		end
		from = sample.pos
	end
	return Surroundings.blocked(s, from, pos) or squeezed(s, from, pos)
end

function Surroundings.survey(s: Body, pos: Vector3, now: number): { { part: BasePart, cf: CFrame } }
	local moved = {}
	for part, cf in s.nearby do
		if part.CFrame ~= cf then
			s.moving[part] = now
			table.insert(moved, { part = part, cf = cf })
		end
	end
	table.clear(s.nearby)
	for _, part in workspace:GetPartBoundsInRadius(pos, 25, s.overlap) do
		if part:IsGrounded() then
			s.nearby[part] = part.CFrame
		end
	end
	s.surveyAt = now
	return moved
end

function Surroundings.spawn(s: Body, pos: Vector3): boolean
	for _, part in workspace:GetPartBoundsInRadius(pos, 12) do
		if part:IsA("SpawnLocation") and part.Enabled and (part.Neutral or part.TeamColor == s.plr.TeamColor) then
			return true
		end
	end
	return false
end

function Surroundings.gap(cf: CFrame, size: Vector3, pos: Vector3): number
	local at, half = cf:PointToObjectSpace(pos), size / 2
	return Vector3.new(
		math.max(0, math.abs(at.X) - half.X),
		math.max(0, math.abs(at.Y) - half.Y),
		math.max(0, math.abs(at.Z) - half.Z)
	).Magnitude
end

function Surroundings.fastest(s: Body, pos: Vector3, radius: number): number
	local top = 0
	for _, part in workspace:GetPartBoundsInRadius(pos, radius, s.overlap) do
		local speed = part:GetVelocityAtPosition(pos).Magnitude
		if speed > top and Loose.mover(part) ~= s.plr then
			top = speed
		end
	end
	return top
end

return Surroundings
