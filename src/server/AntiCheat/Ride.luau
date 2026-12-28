local Config = require(script.Parent.Config)
local Crowd = require(script.Parent.Crowd)
local Loose = require(script.Parent.Loose)
local Surroundings = require(script.Parent.Surroundings)
local Types = require(script.Parent.Types)

type Body = Types.Body
type Ride = Types.Ride

local KEEP = 1.5

local Ride = {}

local function measure(s: Body, r: Ride, pos: Vector3, now: number)
	local dt = now - r.t
	if dt <= 0 then
		return
	end
	local cf = r.part.CFrame
	local moved = (cf * r.cf:PointToObjectSpace(pos) - pos) / dt
	local limit = if Loose.pushed(r.part, s.plr) then Config.looseSpeed else Config.seatSpeed
	r.moved = if moved.Magnitude < limit then moved else Vector3.zero
	r.v = r.moved
	r.cf = cf
	r.t = now
	if r.part.Anchored then
		local belt = r.part:GetVelocityAtPosition(pos)
		if belt.Magnitude > r.v.Magnitude then
			r.v = belt
		end
	end
end

function Ride.carry(s: Body, v: Vector3 | number, now: number)
	local speed = if type(v) == "number" then v else Vector3.new(v.X, 0, v.Z).Magnitude
	if speed >= s.carry * 0.9 or now - s.carryAt > KEEP then
		s.carry = speed
		s.carryAt = now
		s.carryDir = if type(v) == "number" or speed < 0.1 then nil else Vector3.new(v.X, 0, v.Z).Unit
	end
end

function Ride.momentum(s: Body, now: number): number
	return if now - s.carryAt < KEEP then s.carry else 0
end

function Ride.speed(s: Body, now: number): number
	local speed, dir = Ride.momentum(s, now), s.carryDir
	local move = s.root.Position - s.last
	move = Vector3.new(move.X, 0, move.Z)
	if speed == 0 or not dir or not (move.Magnitude > 0.1) then
		return speed
	end
	return speed * math.max(0, move.Unit:Dot(dir))
end

function Ride.near(s: Body, p: Types.Sample): boolean
	local r = s.ride
	if not r or r.moved.Magnitude < 1 then
		return false
	end
	local from, path = p.pos + r.moved * (r.t - p.t), r.moved * (math.min(s.ping, 0.5) + 0.35)
	local steps = math.clamp(math.ceil(path.Magnitude / 4), 1, 16)
	for i = 0, steps do
		local gap = Surroundings.gap(r.part.CFrame, r.part.Size, from + path * (i / steps))
		if gap < Surroundings.height(s) + 2 then
			return true
		end
	end
	return false
end

function Ride.step(s: Body, part: BasePart?, pos: Vector3, now: number): boolean
	local r = s.ride
	if r then
		local left = r.part ~= part and (Loose.mover(r.part) == s.plr or not Loose.solid(r.part))
		if left or not r.part:IsDescendantOf(workspace) then
			s.ride = nil
			r = nil
		end
	end
	if r then
		measure(s, r, pos, now)
		local near = Ride.near(s, { t = now, pos = pos })
		if near or part == r.part then
			Ride.carry(s, r.v, now)
		end
		if near then
			if now - s.surveyAt > 0.5 then
				Surroundings.survey(s, pos, now)
			end
			return true
		end
	end

	local other = if part then Crowd.of(part) else nil
	if other then
		Ride.carry(s, other.speed, now)
	elseif part and (not r or r.part ~= part) then
		Loose.claim(part, s.plr)
		local v = if part.Anchored then part:GetVelocityAtPosition(pos) else Vector3.zero
		s.ride = { part = part, cf = part.CFrame, t = now, moved = Vector3.zero, v = v }
		Ride.carry(s, v, now)
	end
	return false
end

function Ride.find(s: Body, pos: Vector3, now: number): boolean
	local since = s.surveyAt
	local best, closest = nil, math.huge
	for _, found in Surroundings.survey(s, pos, now) do
		local size = found.part.Size
		local gap = Surroundings.gap(found.part.CFrame, size, pos)
		if size.X > 2 and size.Z > 2 and gap < closest then
			best, closest = found, gap
		end
	end
	if not best then
		return false
	end
	local ride = { part = best.part, cf = best.cf, t = since, moved = Vector3.zero, v = Vector3.zero }
	measure(s, ride, pos, now)
	ride.cf = best.cf
	ride.t = since
	s.ride = ride
	Ride.carry(s, ride.v, now)
	return true
end

return Ride
