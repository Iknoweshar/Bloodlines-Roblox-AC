local Config = require(script.Parent.Config)
local Surroundings = require(script.Parent.Surroundings)
local Types = require(script.Parent.Types)

type Body = Types.Body

local TRAIL = 20

local known, authority = pcall(function()
	return (workspace :: any).AuthorityMode == (Enum :: any).AuthorityMode.Server
end)

local Movement = { engine = known and authority }

local function top(s: Body, now: number): number
	return s.speed * Config.speedMult + Config.speedPad + (if now < s.boostUntil then s.boostSpeed else 0)
end

local function finite(v: Vector3): boolean
	return v == v and math.abs(v.X) < 1e6 and math.abs(v.Y) < 1e6 and math.abs(v.Z) < 1e6
end

local function gravity(): number
	return math.max(workspace.Gravity, 1)
end

local function jumpHeight(hum: Humanoid): number
	if hum.UseJumpPower then
		return hum.JumpPower ^ 2 / (2 * gravity())
	end
	return hum.JumpHeight
end

local function land(s: Body)
	s.air = 0
	s.wall = 0
	s.fell = false
	s.jumps = 0
end

local function newWindow(s: Body)
	s.time = 0
	s.path = 0
	s.room = 0
end

function Movement.reset(s: Body)
	local cf = s.root.CFrame
	s.last = cf.Position
	s.safe = cf
	s.floor = cf.Position.Y
	s.stale = 0
	s.drop = 0
	land(s)
	newWindow(s)
	s.budget = (s.speed * Config.speedMult + Config.speedPad) * Config.burst
end

function Movement.new(plr: Player, char: Model, root: BasePart, hum: Humanoid, now: number): Body
	local ray = RaycastParams.new()
	ray.FilterType = Enum.RaycastFilterType.Exclude
	ray.FilterDescendantsInstances = { char }
	ray.RespectCanCollide = true
	ray.IgnoreWater = true
	ray.CollisionGroup = root.CollisionGroup

	local overlap = OverlapParams.new()
	overlap.FilterType = Enum.RaycastFilterType.Exclude
	overlap.FilterDescendantsInstances = { char }
	overlap.RespectCanCollide = true
	overlap.CollisionGroup = root.CollisionGroup
	overlap.MaxParts = 32

	local s = {
		plr = plr,
		char = char,
		root = root,
		hum = hum,
		ray = ray,
		overlap = overlap,
		conns = {},
		equipped = setmetatable({}, { __mode = "k" }),
		marks = {},
		frozen = 0,
		born = now,
		moved = 0,
		boostSpeed = 0,
		boostUp = 0,
		boostUntil = 0,
		extra = 0,
		trail = {},
		trailAt = 0,
		t = now,
		speed = hum.WalkSpeed,
		exempt = now + Config.spawnGrace,
		hold = 0,
		spin = 0,
		fling = 0,
		wild = -math.huge,
		bumped = -math.huge,
		tools = 0,
		stacked = 0,
		equips = 0,
		equipAt = 0,
		odd = 0,
	} :: any
	Movement.reset(s)
	return s
end

function Movement.allow(s: Body, now: number, seconds: number)
	s.exempt = math.max(s.exempt, now + math.min(seconds, Config.allowLimit))
end

function Movement.boost(s: Body, now: number, opts: { speed: number?, studs: number?, up: number?, seconds: number? })
	local seconds = opts.seconds or 0.5
	s.boostSpeed = opts.speed or 0
	s.boostUp = opts.up or 0
	s.boostUntil = now + seconds + 0.5
	s.extra = opts.studs or 0
	s.budget += s.extra
	s.room += s.extra + s.boostSpeed * (seconds + 0.5)
end

local function settle(s: Body, now: number, seconds: number)
	s.root.AssemblyLinearVelocity = Vector3.zero
	s.root.AssemblyAngularVelocity = Vector3.zero
	s.last = s.safe.Position
	s.floor = s.last.Y
	s.stale = 0
	s.drop = 0
	land(s)
	newWindow(s)
	s.hold = now + seconds
end

local function setback(s: Body, now: number, ping: number)
	if s.hum.SeatPart then
		s.hum.Sit = false
	end
	s.root.CFrame = s.safe
	settle(s, now, Config.setbackHold + math.min(ping, 0.5))
end

function Movement.teleport(s: Body, cf: CFrame, now: number, ping: number)
	s.char:PivotTo(cf)
	s.safe = s.root.CFrame
	settle(s, now, Config.teleportHold + math.min(ping, 0.5))
end

function Movement.offence(s: Body, now: number)
	table.insert(s.marks, now)
	while s.marks[1] and now - s.marks[1] > Config.freezeWindow do
		table.remove(s.marks, 1)
	end
	if #s.marks >= Config.freezeCount and not s.root.Anchored then
		table.clear(s.marks)
		s.root.CFrame = s.safe
		s.root.Anchored = true
		s.frozen = now + Config.freezeTime
	end
end

local function physics(s: Body, move: Vector3, dt: number): string?
	s.spin = if s.root.AssemblyAngularVelocity.Magnitude > Config.spin then s.spin + 1 else 0
	if s.spin >= 3 then
		s.spin = 0
		return "spin"
	end

	local fast = s.root.AssemblyLinearVelocity.Magnitude > Config.fling
	s.fling = if fast and move.Magnitude / dt < Config.fling / 4 then s.fling + 1 else 0
	if s.fling >= 2 then
		s.fling = 0
		return "fling"
	end
	return nil
end

local function average(s: Body, dist: number, dt: number): string?
	s.time += dt
	s.path += dist
	s.room += s.speed * dt
	if s.time < Config.window then
		return nil
	end
	local path, room, time = s.path, s.room * Config.windowMult + 8, s.time
	newWindow(s)
	return if path > room then string.format("avg %.1f", path / time) else nil
end

local function seated(s: Body, pos: Vector3, seat: Instance): (string?, string?)
	local dist = (pos - s.last).Magnitude
	if dist > 0.5 and s.seat == seat then
		local wall = Surroundings.blocked(s, s.last, pos)
		if wall then
			return "noclip", wall
		end
	end
	if s.seat ~= seat then
		s.seat = seat
		if dist > Config.seatReach + s.budget then
			return "seat", string.format("sat from %.0f studs", dist)
		end
	else
		local top = tonumber(seat:GetAttribute("maxSpeed")) or Config.seatSpeed
		if dist > top * math.min(s.stale, 1.5) + Config.teleport then
			return "seat", string.format("%.0f studs", dist)
		end
	end
	local stale = if dist > 0.01 then 0 else s.stale
	Movement.reset(s)
	s.stale = stale
	return nil
end

local function dropped(s: Body, down: number): boolean
	local t = math.min(s.stale, 1)
	return down > (s.drop * t + gravity() * t * t / 2) * 1.3 + 15
end

local function airborne(s: Body, pos: Vector3, move: Vector3, dt: number): (string?, string?)
	local height = jumpHeight(s.hum)
	local lifted = s.t < s.boostUntil + 2 * math.sqrt(2 * s.boostUp / gravity())
	if lifted then
		height += s.boostUp
	end
	if pos.Y - s.floor > height * 1.5 + 6 then
		return "fly", string.format("%.0f up", pos.Y - s.floor)
	end

	local rise = move.Y / dt
	if rise < -10 then
		s.fell = true
	elseif rise > 10 and s.fell then
		s.fell = false
		if not (lifted and s.boostUp > 0) and not Surroundings.ground(s, pos, 13) then
			s.jumps += 1
			if s.jumps > Config.airJumps then
				return "airjump"
			end
		end
	end

	if lifted then
		s.air = 0
	elseif rise > -Config.fallSpeed then
		s.air += if move.Magnitude < 0.01 then dt / 3 else dt
	else
		s.air = 0
	end
	if s.air > 1 + 2 * math.sqrt(2 * height / gravity()) then
		return "fly", string.format("%.1fs", s.air)
	end
	return nil
end

local function check(s: Body, pos: Vector3, dt: number): (string?, string?)
	local move = pos - s.last
	local dist = Vector3.new(move.X, 0, move.Z).Magnitude

	local far = Config.teleport + s.extra
	if dist > far or move.Y > far + s.boostUp or dropped(s, -move.Y) then
		return "teleport", string.format("%.0f studs", move.Magnitude)
	end
	if dist > s.budget then
		return "speed", string.format("%.1f/%.1f", dist, s.budget)
	end
	s.budget -= dist
	s.moved += dist

	local avg = average(s, dist, dt)
	if avg then
		return "speed", avg
	end
	local shaken = physics(s, move, dt)
	if shaken then
		return shaken
	end

	if move.Magnitude > 0.5 then
		local wall = Surroundings.blocked(s, s.last, pos)
		if wall then
			return "noclip", wall
		end
	end

	if move.Magnitude > 0.01 then
		s.drop = math.max(0, -move.Y / math.max(s.stale, dt))
		s.stale = 0
	end

	if Surroundings.ground(s, pos, 3) then
		s.floor = pos.Y
		s.safe = s.root.CFrame
		land(s)
		return nil
	end

	local near, truss = Surroundings.wall(s, pos)
	if near then
		local held = s.wall
		s.floor = pos.Y
		land(s)
		if truss then
			return nil
		end
		local climbing = s.hum:GetState() == Enum.HumanoidStateType.Climbing
		s.wall = held + (if climbing then dt / 3 else dt)
		if s.wall > Config.wallTime then
			s.wall = 0
			return "wallhang"
		end
		return nil
	end

	local reason, info = airborne(s, pos, move, dt)
	if reason and Surroundings.water(pos) then
		s.floor = pos.Y
		land(s)
		return nil
	end
	return reason, info
end

local function record(s: Body, now: number, pos: Vector3)
	s.trailAt = s.trailAt % TRAIL + 1
	local sample = s.trail[s.trailAt]
	if sample then
		sample.t = now
		sample.pos = pos
	else
		s.trail[s.trailAt] = { t = now, pos = pos }
	end
end

function Movement.verify(s: Body, now: number): Vector3?
	local pos = s.root.Position
	if not finite(pos) or s.hum.Health <= 0 or now < s.hold or s.frozen > 0 or now < s.born + Config.spawnGrace then
		return nil
	end
	if Movement.engine or now < s.exempt or s.root.Anchored then
		return pos
	end

	local move = pos - s.last
	local max = top(s, now)
	local room = math.min(s.budget + max * (now - s.t), max * Config.burst + s.extra)
	if s.hum.SeatPart then
		room = Config.teleport
	end
	if Vector3.new(move.X, 0, move.Z).Magnitude > room or math.abs(move.Y) > Config.teleport + s.boostUp then
		return nil
	end
	if move.Magnitude > 0.5 and Surroundings.blocked(s, s.last, pos) then
		return nil
	end
	return pos
end

function Movement.step(s: Body, now: number, ping: number): (string?, string?)
	local dt = now - s.t
	if dt <= 0 then
		return nil
	end
	s.t = now
	s.stale += dt

	local hum = s.hum
	s.speed = math.max(hum.WalkSpeed, s.speed - 40 * dt)

	local pos = s.root.Position
	if not finite(pos) then
		setback(s, now, ping)
		return "badpos"
	end
	if Movement.engine then
		s.moved += (pos - s.last).Magnitude
		s.last = pos
		record(s, now, pos)
		return nil
	end
	if s.frozen > 0 then
		if now >= s.frozen then
			s.frozen = 0
			s.root.Anchored = false
			setback(s, now, ping)
		end
		return nil
	end
	if now < s.exempt or hum.Health <= 0 or s.root.Anchored then
		s.seat = hum.SeatPart
		Movement.reset(s)
		return nil
	end

	if
		s.root.AssemblyAngularVelocity.Magnitude > Config.spin
		or s.root.AssemblyLinearVelocity.Magnitude > Config.fling
	then
		s.wild = now
	end

	if now >= s.boostUntil then
		s.extra = 0
	end
	local max = top(s, now)
	s.budget = math.min(s.budget + max * dt, max * Config.burst + s.extra)
	if now < s.hold then
		return nil
	end

	local reason, info
	local seat = hum.SeatPart
	if seat then
		reason, info = seated(s, pos, seat)
	else
		s.seat = nil
		reason, info = check(s, pos, dt)
	end
	if reason and reason ~= "wallhang" then
		setback(s, now, ping)
		return reason, info
	end
	s.last = pos

	record(s, now, pos)
	return reason, info
end

function Movement.disturbed(s: Body, bodies: { [Player]: Body }, now: number): boolean
	if now - s.bumped < Config.disturbTime then
		return true
	end
	local pos = s.last
	for _, other in bodies do
		if
			other ~= s
			and now - other.wild < Config.disturbTime
			and (other.last - pos).Magnitude < Config.disturbRadius
		then
			s.bumped = now
			return true
		end
	end
	if Surroundings.fastPart(s, pos, Config.disturbRadius, 100) then
		s.bumped = now
		return true
	end
	return false
end

function Movement.at(s: Body, t: number): Vector3?
	local later = nil
	for i = 0, TRAIL - 1 do
		local p = s.trail[(s.trailAt - 1 - i) % TRAIL + 1]
		if not p then
			return nil
		end
		if p.t <= t then
			if not later then
				return if t - p.t < 0.6 then p.pos else nil
			end
			if later.t - p.t > 1 then
				return nil
			end
			return p.pos:Lerp(later.pos, (t - p.t) / (later.t - p.t))
		end
		later = p
	end
	return nil
end

function Movement.nearest(s: Body, from: Vector3, since: number): number
	local best = (s.last - from).Magnitude
	for _, p in s.trail do
		if p.t >= since then
			best = math.min(best, (p.pos - from).Magnitude)
		end
	end
	return best
end

return Movement
