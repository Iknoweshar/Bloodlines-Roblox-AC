local Types = require(script.Parent.Types)

type Body = Types.Body
type Sample = Types.Sample

local SIZE = 80

local Trail = {}

local function back(s: Body, age: number): Sample
	return s.trail[(s.trailAt - 1 - age) % #s.trail + 1]
end

function Trail.add(s: Body, now: number, pos: Vector3)
	s.trailAt = s.trailAt % SIZE + 1
	local sample = s.trail[s.trailAt]
	if sample then
		sample.t = now
		sample.pos = pos
	else
		s.trail[s.trailAt] = { t = now, pos = pos }
	end
end

function Trail.newest(s: Body): Sample?
	return s.trail[s.trailAt]
end

function Trail.since(s: Body, t: number): { Sample }
	local n = 0
	while n < #s.trail and back(s, n).t > t do
		n += 1
	end
	local out: { Sample } = {}
	for age = n - 1, 0, -1 do
		table.insert(out, back(s, age))
	end
	return out
end

function Trail.at(s: Body, t: number): Vector3?
	local newest = Trail.newest(s)
	if not newest then
		return nil
	end
	if t >= newest.t then
		return if t - newest.t < 0.6 then newest.pos else nil
	end

	local low, high = 0, #s.trail - 1
	if back(s, high).t > t then
		return nil
	end
	while high - low > 1 do
		local mid = (low + high) // 2
		if back(s, mid).t > t then
			low = mid
		else
			high = mid
		end
	end
	local a, b = back(s, high), back(s, low)
	if b.t - a.t > 1 then
		return nil
	end
	return a.pos:Lerp(b.pos, (t - a.t) / (b.t - a.t))
end

function Trail.nearest(s: Body, from: Vector3, since: number, upto: number?): (number, Vector3)
	local best, at = (s.last - from).Magnitude, s.last
	for _, p in s.trail do
		local dist = (p.pos - from).Magnitude
		if dist < best and p.t >= since and p.t <= (upto or math.huge) then
			best, at = dist, p.pos
		end
	end
	return best, at
end

return Trail
