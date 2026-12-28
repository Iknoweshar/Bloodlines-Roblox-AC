local Config = require(script.Parent.Config)
local Crowd = require(script.Parent.Crowd)
local Forces = require(script.Parent.Forces)
local Loose = require(script.Parent.Loose)
local Ride = require(script.Parent.Ride)
local Surroundings = require(script.Parent.Surroundings)
local Trail = require(script.Parent.Trail)
local Types = require(script.Parent.Types)

type Body = Types.Body
type Under = { part: BasePart?, y: number, riding: boolean }

local FALL = 100
local SETTLE = 0.4
local DROP = 6

local known, authority = pcall(function()
	return (workspace :: any).AuthorityMode == (Enum :: any).AuthorityMode.Server
end)

local Movement = {
	engine = known and authority,
	at = Trail.at,
	nearest = Trail.nearest,
}

local heard = { moves = 0, signals = 0, deaf = false }

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

local function finite(v: Vector3): boolean
	return v == v and v.Magnitude < 1e6
end

local function sound(cf: CFrame): boolean
	return finite(cf.Position) and finite(cf.RightVector) and finite(cf.UpVector) and finite(cf.LookVector)
end

local function gravity(s: Body): number
	return math.max(workspace.Gravity - s.float, 5)
end

local function jumpHeight(hum: Humanoid): number
	return if hum.UseJumpPower then hum.JumpPower ^ 2 / (2 * math.max(workspace.Gravity, 1)) else hum.JumpHeight
end

local function delay(ping: number): number
	return SETTLE + math.min(ping, 1)
end

local function refresh(s: Body, now: number, keep: number)
	local speed, jump = s.hum.WalkSpeed, jumpHeight(s.hum)
	if speed > 0 then
		speed = math.max(speed, Config.clientSpeed)
	end
	if speed >= s.speed or now - s.speedAt > keep then
		s.speed = speed
		s.speedAt = now
	end
	if jump >= s.jump or now - s.jumpAt > keep then
		s.jump = jump
		s.jumpAt = now
	end
	local group = s.root.CollisionGroup
	if group ~= s.ray.CollisionGroup then
		s.ray.CollisionGroup = group
		s.overlap.CollisionGroup = group
	end
end

local function wobble(s: Body): number
	return if s.lag < Config.lagLimit then s.hush else 0
end

local function pace(s: Body, now: number, mult: number?, pad: number?): number
	return s.speed * (mult or Config.speedMult)
		+ (pad or Config.speedPad)
		+ Ride.speed(s, now)
		+ (if now < s.boostUntil then s.boostSpeed else 0)
		+ (if now < s.pushUntil then s.pushSpeed else 0)
end

local function fill(s: Body, max: number, dt: number)
	local burst = if s.fresh then Config.burst + math.min(s.ping, 1) else math.min((if s.seat then Config.seatSteady else Config.steady) + s.hush, Config.burst)
	if s.doubt then
		burst += math.min(s.t - s.passedAt, 0.5)
	end
	local room = max * (burst + math.min(s.stall, Config.stallCredit)) + s.extra
	s.budget = math.min(s.budget + max * dt, room)
end

local function save(s: Body, rate: number, dt: number)
	local room = rate * (Config.longBurst + math.min(s.stall, Config.stallCredit)) + s.extra
	s.long = math.min(s.long + rate * dt, room)
end

local function top(s: Body): number
	return s.footUp * Config.jumpMult + Config.jumpPad
end

local function stand(s: Body, y: number, at: number, lift: number, on: Body?)
	local g = gravity(s)
	s.footY = y
	s.footAt = at
	local spot = Trail.at(s, at) or s.last
	s.footPos = Vector3.new(spot.X, y, spot.Z)
	s.on = on
	s.footUp = s.jump * math.max(workspace.Gravity, 1) / g
		+ math.max(lift, 0) ^ 2 / (2 * g)
		+ (if at < s.boostUntil then s.boostUp else 0)
end

local function ceiling(s: Body, t: number): number
	local g = gravity(s)
	local free = math.max(0, t - s.footAt - math.sqrt(2 * s.footUp / g) - Config.airSlack - wobble(s))
	local full = FALL / g
	local fallen = if free < full then g * free * free / 2 else FALL * (free - full / 2)
	return s.footY + top(s) - fallen
end

local function drop(s: Body): (number, number)
	local air = s.air
	local n = #air
	if n < 5 then
		return 0, 0
	end
	local time, height = 0, 0
	for _, p in air do
		time += p.t / n
		height += p.y / n
	end
	local t2, t3, t4, ty, t2y = 0, 0, 0, 0, 0
	for _, p in air do
		local x, y = p.t - time, p.y - height
		t2 += x ^ 2
		t3 += x ^ 3
		t4 += x ^ 4
		ty += x * y
		t2y += x ^ 2 * y
	end
	local under = (t4 - t2 ^ 2 / n) * t2 - t3 ^ 2
	if under < 1e-12 then
		return 0, 0
	end
	local long = air[n].t - air[1].t
	return -2 * (t2y * t2 - ty * t3) / under * long, long
end

local function touchdown(s: Body)
	local fell, flew = drop(s)
	s.fell += fell
	s.flew += flew
	if s.flew > Config.fallTime * 2 then
		s.fell /= 2
		s.flew /= 2
	end
	table.clear(s.air)
end

local function grounded(s: Body)
	table.clear(s.air)
	s.fell = 0
	s.flew = 0
end

local function rebase(s: Body, cf: CFrame, at: number)
	grounded(s)
	s.last = cf.Position
	s.clear = s.last
	s.clearAt = at
	s.basedAt = at
	s.safe = cf
	s.safeOn = nil
	s.hops = 0
	s.floats = 0
	s.loft = 0
	s.stuckY = nil
	s.doubt = nil
	stand(s, s.last.Y, at, 0)
	s.footPos = s.last
end

local function landed(s: Body, cf: CFrame, part: BasePart?)
	s.hops = 0
	s.falls = 0
	s.stuckY = nil
	if part and Loose.mover(part) then
		s.safeOn = part
		s.safeAt = part.CFrame:ToObjectSpace(cf)
	else
		s.safeOn = nil
		s.safe = cf
	end
end

local function owned(s: Body): boolean
	local ok, owner = pcall(s.root.GetNetworkOwner, s.root)
	return ok and owner == s.plr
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

	local leg = char:FindFirstChild("Left Leg")
	local cf = root.CFrame
	local s: Body = {
		plr = plr,
		char = char,
		root = root,
		hum = hum,
		ray = ray,
		overlap = overlap,
		conns = {},
		legs = if hum.RigType == Enum.HumanoidRigType.R6 and leg and leg:IsA("BasePart") then leg.Size.Y else 0,
		born = now,
		moved = 0,
		mutedAt = now,

		speed = hum.WalkSpeed,
		speedAt = now,
		jump = jumpHeight(hum),
		jumpAt = now,
		boostSpeed = 0,
		boostUp = 0,
		boostUntil = 0,
		extra = 0,
		movers = {},
		pushSpeed = 0,
		pushUntil = 0,
		float = 0,
		floatAt = 0,

		trail = {},
		trailAt = 0,
		movedAt = now,
		signalAt = 0,
		stall = 0,
		stallAt = 0,
		lag = 0,
		hush = 0,
		hushAt = 0,

		t = now,
		ping = 0,
		exempt = 0,
		hold = now + SETTLE,
		trustAt = now,
		goal = nil,
		goalAt = now,
		tries = 0,
		pin = 0,
		jumps = 0,
		frozen = 0,
		frozenAt = -math.huge,
		freezes = 0,
		marks = {},
		flagged = -math.huge,

		last = cf.Position,
		passedAt = now,
		budget = 0,
		long = 0,
		fresh = true,
		clear = cf.Position,
		clearAt = now,
		basedAt = now,
		safe = cf,
		safeOn = nil,
		safeAt = cf,
		footY = cf.Position.Y,
		footAt = now,
		footPos = cf.Position,
		footUp = 0,
		on = nil,
		hops = 0,
		falls = 0,
		climb = math.huge,
		air = {},
		fell = 0,
		flew = 0,
		floats = 0,
		loft = 0,
		placed = false,
		paused = 0,
		stuck = 0,
		stuckY = nil,

		seat = nil,
		satAt = -math.huge,
		drive = 0,
		sitting = false,
		ride = nil,
		carry = 0,
		carryAt = 0,
		nearby = {},
		surveyAt = now,
		moving = setmetatable({}, { __mode = "k" }) :: any,
		doubt = nil,

		spins = 0,
		flings = 0,
		wild = -math.huge,
		wildSince = -math.huge,
		bumped = -math.huge,

		equipped = {},
		tools = 0,
		stacked = 0,
		equips = 0,
		equipAt = 0,
		gone = nil,
	}
	s.budget = pace(s, now) * Config.burst
	s.long = pace(s, now) * Config.longBurst
	rebase(s, cf, now)
	return s
end

function Movement.watch(s: Body)
	for _, name in { "WalkSpeed", "JumpPower", "JumpHeight" } do
		table.insert(s.conns, s.hum:GetPropertyChangedSignal(name):Connect(function()
			refresh(s, os.clock(), 0.5 + math.min(s.plr:GetNetworkPing(), 1))
		end))
	end
	if not Config.serverMoves then
		return
	end
	table.insert(s.conns, s.root:GetPropertyChangedSignal("CFrame"):Connect(function()
		Movement.moved(s, os.clock(), s.plr:GetNetworkPing())
	end))
	table.insert(s.conns, s.root:GetPropertyChangedSignal("AssemblyLinearVelocity"):Connect(function()
		Movement.launched(s, os.clock())
	end))
end

function Movement.allow(s: Body, now: number, seconds: number)
	s.exempt = math.max(s.exempt, now + math.min(seconds, Config.allowLimit))
end

function Movement.boost(s: Body, now: number, opts: { speed: number?, studs: number?, up: number?, seconds: number? })
	s.boostSpeed = opts.speed or 0
	s.boostUp = opts.up or 0
	s.boostUntil = now + (opts.seconds or 0.5) + 0.5
	s.extra = opts.studs or 0
	s.budget += s.extra
	s.long += s.extra
	if s.boostUp > 0 then
		stand(s, math.min(s.last.Y, ceiling(s, now)), now, 0)
	end
end

function Movement.blast(bodies: { [Player]: Body }, v: Explosion, now: number)
	if v.BlastPressure <= 0 then
		return
	end
	for _, s in bodies do
		local dist, reach = (s.last - v.Position).Magnitude, v.BlastRadius + 10
		if dist < reach then
			local share = 1 - dist / reach / 2
			Movement.boost(s, now, {
				speed = if now < s.boostUntil then s.boostSpeed else 0,
				studs = math.max(Config.blastStuds * share, s.extra),
				up = math.max(Config.blastUp * share, if now < s.boostUntil then s.boostUp else 0),
				seconds = 1,
			})
		end
	end
end

local function settle(s: Body, cf: CFrame, now: number, ping: number)
	if not s.goal or s.tries == 0 then
		s.goalAt = now
	end
	s.goal = cf
	s.fresh = true
	s.hold = now + delay(ping)
	s.spins = 0
	s.flings = 0
	rebase(s, cf, s.hold)
end

function Movement.corrects(): boolean
	return Config.pullBack and Config.mode ~= "log"
end

local function put(s: Body, cf: CFrame, now: number, ping: number)
	s.root.CFrame = cf
	s.root.AssemblyLinearVelocity = Vector3.zero
	s.root.AssemblyAngularVelocity = Vector3.zero
	settle(s, cf, now, ping)
end

local function pin(s: Body, cf: CFrame, now: number, ping: number)
	put(s, cf, now, ping)
	if s.pin > 0 or not s.root.Anchored then
		s.root.Anchored = true
		s.pin = now + math.clamp(ping * 2 + 0.1, 0.2, 0.8) * (1 + s.tries / 2)
		s.hold = s.pin
	end
end

local function release(s: Body, now: number)
	s.pin = 0
	s.root.Anchored = false
	pcall(s.root.SetNetworkOwner, s.root, s.plr)
	if s.goal then
		rebase(s, s.goal, now)
	end
	s.hold = now
end

local function home(s: Body): CFrame
	local on, safe = s.safeOn, s.safe
	if on and on:IsDescendantOf(workspace) and Loose.solid(on) then
		safe = on.CFrame * s.safeAt
	end
	if safe.Position.Y - s.last.Y <= DROP then
		return safe
	elseif s.falls == 0 then
		return safe.Rotation + s.last
	end
	local floor = Surroundings.floor(s, s.last, 500)
	local y = if floor then floor.y else s.last.Y - 20 * s.falls
	return safe.Rotation + Vector3.new(s.last.X, y, s.last.Z)
end

local function putBack(s: Body, now: number, ping: number)
	local safe, to = s.safe, home(s)
	local falling = safe.Position.Y - to.Position.Y > DROP
	s.tries = 0
	pin(s, to, now, ping)
	if falling then
		s.safe = safe
		s.falls += 1
	end
end

function Movement.teleport(s: Body, cf: CFrame, now: number, ping: number)
	s.char:PivotTo(cf)
	s.root.AssemblyLinearVelocity = Vector3.zero
	s.root.AssemblyAngularVelocity = Vector3.zero
	s.tries = 0
	settle(s, s.root.CFrame, now, ping)
end

function Movement.moved(s: Body, now: number, ping: number)
	local cf = s.root.CFrame
	local pos = cf.Position
	if heard.deaf or not sound(cf) or (s.goal and (s.goal.Position - pos).Magnitude < 0.5) then
		return
	end
	s.signalAt = now
	if flat(pos - s.last).Magnitude <= s.budget and pos.Y <= ceiling(s, now) and not Surroundings.crossed(s, pos) then
		return
	end
	s.tries = 0
	settle(s, cf, now, ping)
end

function Movement.launched(s: Body, now: number)
	local v = s.root.AssemblyLinearVelocity
	if not heard.deaf and v.Magnitude > 5 and v.Magnitude < 1e4 then
		s.signalAt = now
		local up = math.max(v.Y, 0)
		Movement.boost(s, now, {
			speed = flat(v).Magnitude * 1.2 + 10,
			studs = s.extra,
			up = up * up / (2 * gravity(s)) * 1.2 + 3,
			seconds = 1 + 2 * up / gravity(s),
		})
	end
end

local function freeze(s: Body, now: number)
	if s.root.Anchored and s.pin == 0 then
		return
	end
	s.pin = 0
	s.freezes = if now - s.frozenAt < Config.freezeMemory then s.freezes + 1 else 0
	s.frozenAt = now
	s.frozen = now + math.min(Config.freezeTime * 2 ^ s.freezes, Config.freezeMost)
	s.root.CFrame = home(s)
	s.root.Anchored = true
end

function Movement.offence(s: Body, now: number)
	table.insert(s.marks, now)
	while s.marks[1] and now - s.marks[1] > Config.freezeWindow do
		table.remove(s.marks, 1)
	end
	local again = if now - s.frozenAt < Config.freezeMemory then s.freezes + 1 else 0
	if #s.marks >= math.max(1, Config.freezeCount - again) then
		table.clear(s.marks)
		freeze(s, now)
	end
end

local function thaw(s: Body, now: number, ping: number)
	s.frozen = 0
	s.root.Anchored = false
	pcall(s.root.SetNetworkOwner, s.root, s.plr)
	putBack(s, now, ping)
end

local function listen(s: Body, now: number, before: number)
	heard.moves += 1
	if s.signalAt > before then
		heard.signals += 1
	end
	if heard.moves < 400 then
		return
	end
	if heard.signals > heard.moves / 5 then
		heard.deaf = true
		warn("[AC] can't tell server teleports apart here, use AntiCheat.teleport for them")
	end
	heard.moves = 0
	heard.signals = 0
end

local function shaking(s: Body, now: number, pos: Vector3, quiet: number)
	local v, turn = s.root.AssemblyLinearVelocity, s.root.AssemblyAngularVelocity
	local limit = math.max(Config.fling, s.speed * 3)
	local flung = not (Vector3.new(v.X, math.max(v.Y, 0), v.Z).Magnitude <= limit and v.Y > -limit * 3)
	local spun = not (turn.Magnitude <= Config.spin)
	if flung or spun then
		if now - s.wild > Config.disturbTime then
			s.wildSince = now
		end
		s.wild = now
	end
	if quiet > 0.5 then
		return
	end
	local before = Trail.at(s, now - 0.3)
	local real = if before then (pos - before).Magnitude / 0.3 else math.huge
	s.spins = if spun then s.spins + 1 else math.max(0, s.spins - 0.2)
	s.flings = if flung and not (real > limit / 4) then s.flings + 1 else math.max(0, s.flings - 0.1)
end

function Movement.sample(s: Body, now: number, seen: number)
	local pos = s.root.Position
	if not finite(pos) then
		return
	end
	local before = Trail.newest(s)
	local gap = if before then now - before.t else 0
	if not before or pos ~= before.pos then
		s.movedAt = now
		if before and not Movement.engine then
			listen(s, now, before.t)
		end
	end
	local height = if before then before.pos.Y else pos.Y
	Trail.add(s, now, pos)

	seen = math.max(seen, s.born)
	local quiet = math.max(now - math.max(s.movedAt, seen), gap)
	local paused = workspace.StreamingEnabled and s.plr.GameplayPaused and now - s.movedAt > 0.2 and s.paused < 15
	s.paused = if paused then s.paused + gap else math.max(0, s.paused - gap / 10)
	local late = quiet > 0.15 and now - seen < 10
	if paused or (late and s.lag < Config.lagLimit) then
		s.footAt += gap
	end
	s.lag = if late and not paused
		then math.min(s.lag + gap, Config.lagLimit * 2)
		else math.max(0, s.lag - gap * Config.lagRecover)
	if quiet > 0.5 and now - seen < 10 then
		s.stall = quiet
		s.stallAt = now
	elseif now - s.stallAt > 1 then
		s.stall = 0
	end
	local high = if now < s.hold then 0 else math.clamp(pos.Y - s.footY, 0, s.footUp + 10)
	s.loft += (high - s.loft) * math.min(gap / Config.loftTime, 1)
	if quiet >= s.hush or now - s.hushAt > 2 then
		s.hush = quiet
		s.hushAt = now
	end
	shaking(s, now, pos, quiet)
	if quiet > 0.15 or now < s.hold then
		table.clear(s.air)
	elseif
		(pos.Y > s.footY + 2 or now - s.footAt > 0.3)
		and not Surroundings.floor(s, pos, math.max(0.5, math.abs(pos.Y - height) * 2))
	then
		if s.movedAt == now then
			table.insert(s.air, { t = now, y = pos.Y })
		end
	elseif #s.air > 0 then
		touchdown(s)
		s.climb = math.huge
	end
end

local function carried(s: Body, now: number)
	for _, p in Trail.since(s, now - 1.5) do
		local other = Crowd.below(s, p)
		if other then
			Ride.carry(s, other.speed, now)
			local gift = other.speed * math.min(now - p.t, 1)
			s.budget += gift
			s.long += gift
			return
		end
	end
end

local function rising(a: Types.Sample, b: Types.Sample): number
	return (b.pos.Y - a.pos.Y) / (b.t - a.t)
end

local function brushed(s: Body, from: Vector3, to: Vector3): boolean
	for part = 0, 1, 0.5 do
		if Surroundings.ledge(s, from + flat(to - from) * part) then
			return true
		end
	end
	return false
end

local function kick(s: Body, samples: { Types.Sample }, i: number): Types.Spot?
	if i == 1 or i == #samples then
		return nil
	end
	local a, b, c = samples[math.max(i - 3, 1)], samples[i], samples[math.min(i + 2, #samples)]
	local before = math.min(rising(a, b), rising(samples[i - 1], b))
	local after = rising(b, c)
	if before > 15 or after < before + 10 then
		return nil
	end
	local jumped = after > 0.6 * math.sqrt(2 * gravity(s) * s.jump)
	if jumped and brushed(s, b.pos, c.pos) then
		return { y = b.pos.Y, lift = 0 }
	end
	local blur = 0.06 + (if wobble(s) > 0.15 then wobble(s) / 2 else 0)
	local floor = Surroundings.floor(s, b.pos, math.max(2, math.max(-before, after) * blur))
	if floor or not jumped then
		return floor
	end
	s.hops += 1
	return if s.hops <= Config.airJumps then { y = b.pos.Y, lift = 0 } else nil
end

local function holding(s: Body, samples: { Types.Sample }, first: number, last: number): (number?, Types.Spot?)
	for i = last, first, -1 do
		local pos = samples[i].pos
		local spot = Surroundings.support(s, pos)
		if spot then
			if not spot.on then
				landed(s, s.root.CFrame.Rotation + pos, spot.part)
			end
			return i, spot
		end
		if s.ride and Ride.near(s, samples[i]) then
			return i, { y = pos.Y, lift = s.ride.v.Y }
		end
	end
	for i = last, first, -1 do
		local other = Crowd.below(s, samples[i])
		if other then
			return i, { y = samples[i].pos.Y, lift = 0, on = other }
		end
	end
	for i = last, first, -1 do
		local spot = kick(s, samples, i)
		if spot then
			return i, spot
		end
	end
	return nil, nil
end

local function climbed(s: Body, from: Vector3, to: Vector3): number?
	if s.stall == 0 then
		return nil
	end
	local rise, dist = to.Y - from.Y, flat(to - from).Magnitude
	local reach = s.jump * Config.jumpMult + Config.jumpPad
	for part = 1, 0, -0.1 do
		local floor = Surroundings.floor(s, to - flat(to - from) * (1 - part), math.max(rise, 0))
		if floor and floor.y - from.Y < reach and to.Y - floor.y < reach then
			return floor.y
		end
	end
	if rise > math.min(s.stall, Config.stallCredit) * s.speed then
		return nil
	end
	return if Surroundings.ladder(s, to) or (rise < dist * 1.5 and Surroundings.slope(s, from, to)) then to.Y else nil
end

local function hanging(s: Body, pos: Vector3, now: number): (boolean, string?)
	local most = s.stuckY or (s.footY + top(s))
	if pos.Y > most + 0.1 or not Surroundings.touching(s, pos) then
		return false, nil
	end
	s.stuck += math.max(0, now - s.footAt)
	s.stuckY = pos.Y
	stand(s, pos.Y, now, 0)
	s.footUp = 0
	return true, if s.stuck > Config.wallTime then "wallhang" else nil
end

local function airborne(s: Body, pos: Vector3, now: number): (string?, string?)
	local samples = Trail.since(s, s.footAt)
	table.insert(samples, { t = now, pos = pos })
	local first = 1
	while true do
		local over = nil
		for i = first, #samples do
			if samples[i].t > s.passedAt and samples[i].pos.Y > ceiling(s, samples[i].t) then
				over = i
				break
			end
		end
		if not over then
			return nil, nil
		end

		local at, spot = holding(s, samples, first, over - 1)
		if at and spot then
			if spot.part or spot.on then
				s.climb = math.huge
			end
			stand(s, spot.y, samples[at].t, spot.lift, spot.on)
			first = at + 1
		else
			local high = samples[over]
			local from = if over > first then samples[over - 1].pos else s.last
			local up = climbed(s, from, high.pos)
			if up then
				stand(s, up, high.t, 0)
				first = over + 1
			else
				local stuck, why = hanging(s, pos, now)
				if stuck then
					return why, nil
				end
				return "fly", string.format("%.0f studs too high", high.pos.Y - ceiling(s, high.t))
			end
		end
	end
end

local function strayed(s: Body, pos: Vector3): number
	local far = flat(pos - s.last).Magnitude
	local path, from = 0, s.last
	for _, p in Trail.since(s, math.max(s.passedAt, s.clearAt)) do
		far = math.max(far, flat(p.pos - s.last).Magnitude)
		path += flat(p.pos - from).Magnitude
		from = p.pos
	end
	path += flat(pos - from).Magnitude
	return math.max(far, path - Config.shake)
end

local function rose(s: Body, pos: Vector3, now: number): boolean
	if pos.Y > ceiling(s, now) then
		return true
	end
	for _, p in Trail.since(s, math.max(s.passedAt, s.clearAt)) do
		if p.pos.Y > ceiling(s, p.t) + 1 then
			return true
		end
	end
	return false
end

local function leap(s: Body, pos: Vector3, now: number): number?
	local far = flat(pos - s.footPos).Magnitude
	local g = gravity(s)
	local drop = math.max(0, s.footUp - (pos.Y - s.footY))
	local air = math.sqrt(2 * s.footUp / g) + math.sqrt(2 * drop / g)
	local reach = pace(s, now) * air + Config.jumpReach
	if far <= reach then
		return nil
	end
	local run = Surroundings.chasm(s, s.footPos, pos)
	return if run > reach then run else nil
end

local function floating(s: Body, now: number): boolean
	local half = Config.floatTime / 2
	local c = Trail.newest(s)
	local a, b = c and Trail.at(s, c.t - half * 2), c and Trail.at(s, c.t - half)
	if not a or not b or not c or s.basedAt > now - half * 2 then
		return false
	end
	local bend = c.pos.Y - 2 * b.Y + a.Y
	if bend < -Config.floatShare * gravity(s) * half ^ 2 then
		s.floats = 0
		return false
	end
	local y = a.Y
	for _, p in Trail.since(s, now - half * 2) do
		if Surroundings.floor(s, p.pos, math.max(2, math.abs(p.pos.Y - y))) then
			s.floats = 0
			return false
		end
		y = p.pos.Y
	end
	for i, p in { a, b, c.pos } do
		local at = { t = now - half * (3 - i), pos = p }
		if Surroundings.support(s, p) or Surroundings.touching(s, p) or Crowd.below(s, at) then
			s.floats = 0
			return false
		end
	end
	if wobble(s) > 0.15 then
		s.lag += 0.3
		return false
	end
	s.floats += 1
	return s.floats >= Config.floatCount
end

local function weightless(s: Body, now: number): boolean
	local fell, flew = drop(s)
	fell += s.fell
	flew += s.flew
	local share = Config.fallShare - math.min(s.hush, 0.35)
	if flew < Config.fallTime or fell > flew * gravity(s) * share then
		return false
	end
	for ago = 0, 1, 0.2 do
		local pos = Trail.at(s, now - ago)
		local held = pos
			and (
				Surroundings.support(s, pos) and not Surroundings.floor(s, pos, 0)
				or Surroundings.touching(s, pos)
				or Crowd.below(s, { t = now - ago, pos = pos })
			)
		if held then
			grounded(s)
			return false
		end
	end
	return true
end

local function lofty(s: Body, now: number): number?
	local limit = s.footUp * Config.loftShare + Config.loftPad
	local span = math.max(2.5, 8 * math.sqrt(2 * s.footUp / gravity(s)))
	if s.loft < limit * 0.85 or span > 3.8 then
		return nil
	end
	local sum, n = 0, 0
	for ago = 0, span, 0.15 do
		local pos = Trail.at(s, now - ago)
		if pos and now - ago > s.basedAt then
			local floor = Surroundings.floor(s, pos, s.footUp + 4)
			sum += if floor then math.max(0, pos.Y - floor.y) else s.footUp
			n += 1
		end
	end
	local mean = if n > 0 then sum / n else 0
	if n >= span / 0.2 and mean > limit then
		return mean
	end
	s.loft = math.min(s.loft, mean)
	return nil
end

local function plunged(s: Body, pos: Vector3, now: number, dt: number): boolean
	local drop = s.last.Y - pos.Y
	if drop < 15 then
		return false
	end
	local slack = wobble(s) + s.stall
	local speed = workspace.Gravity * (now - s.footAt + 0.6 + slack)
	return drop > speed * (dt + 0.2 + slack) + 10
end

local function walk(s: Body, pos: Vector3, now: number, dt: number, dist: number, under: Under): (string?, string?)
	if dist > s.budget then
		return if dist > Config.teleport then "teleport" else "speed", string.format("%.0f studs, %.0f allowed", dist, s.budget)
	end
	local net = flat(pos - s.last).Magnitude
	if net > s.long then
		return "speed", string.format("over %.0f for too long", s.speed)
	end
	local wall = Surroundings.crossed(s, pos)
	if wall then
		return "noclip", wall.Name
	end
	local free = not under.riding and now >= s.pushUntil and now >= s.boostUntil and Ride.speed(s, now) < 1
	if free and plunged(s, pos, now, dt) then
		return "teleport", string.format("dropped %.0f studs", s.last.Y - pos.Y)
	end
	if free then
		local run = leap(s, pos, now)
		if run and not Surroundings.support(s, s.last) then
			return "fly", string.format("%.0f studs without any ground", run)
		elseif run and net > 10 then
			return "teleport", string.format("%.0f studs over a gap", run)
		end
	end

	local rate = s.speed * Config.climbMult
	local room = top(s) + 3 + rate * (0.3 + math.min(s.stall, Config.stallCredit))
	if not free then
		grounded(s)
	elseif weightless(s, now) then
		return "fly", "not falling between landings"
	end
	if not free or under.part then
		s.loft = if free then s.loft else 0
		s.climb = room
	else
		s.climb = math.min(s.climb + rate * dt, room) - math.max(0, pos.Y - s.last.Y)
		if s.climb < 0 then
			return "fly", "climbing too fast"
		end
	end
	if under.riding then
		local ride = s.ride :: Types.Ride
		stand(s, pos.Y, now, ride.v.Y)
		s.safeOn = ride.part
		s.safeAt = ride.part.CFrame:ToObjectSpace(s.root.CFrame)
	elseif now < s.pushUntil then
		stand(s, pos.Y, now, 0)
	elseif rose(s, pos, now) then
		return airborne(s, pos, now)
	elseif not under.part then
		if now >= s.boostUntil and floating(s, now) then
			return "fly", "not falling"
		end
		local mean = if free then lofty(s, now) else nil
		if mean then
			return "fly", string.format("%.0f studs up on average", mean)
		end
	else
		s.floats = 0
		local on = Crowd.of(under.part :: BasePart)
		stand(s, under.y, now, if s.ride then s.ride.v.Y else 0, on)
		if not on then
			landed(s, s.root.CFrame, under.part)
			s.stuck = math.max(0, s.stuck - 0.4)
		end
	end
	return nil, nil
end

local function drive(s: Body, pos: Vector3, now: number, dt: number, seat: BasePart?): (string?, string?)
	local move = pos - s.last
	local dist = (if seat then Vector3.new(move.X, math.max(move.Y, 0), move.Z) else move).Magnitude
	if dist > s.budget then
		return "vehicle", string.format("%.0f studs, %.0f allowed", dist, s.budget)
	end
	local wall = Surroundings.crossed(s, pos)
	if wall then
		return "noclip", wall.Name
	end
	if seat then
		if Loose.low(seat, 14, s.plr) then
			stand(s, pos.Y, now, 0)
			s.safe = s.root.CFrame
			s.safeOn = nil
		elseif pos.Y > ceiling(s, now) then
			return "vehicle", "flying " .. seat.Name
		end
		return nil, nil
	end
	local on = s.hum.SeatPart :: BasePart
	if Loose.low(on, Config.seatHeight + Loose.depth(on), s.plr) or Loose.flies(on) then
		stand(s, pos.Y, now, math.min(move.Y / dt, 100))
		s.safe = s.root.CFrame
		s.safeOn = nil
	elseif pos.Y > ceiling(s, now) + 10 then
		return "vehicle", "flying " .. on.Name
	end
	local brake = if move.Magnitude < 0.1 or wobble(s) > 0.08 then 20 else 100
	local fast = math.min(math.max(move.Magnitude / dt, s.drive - brake * dt), Config.seatSpeed)
	s.drive = math.min(fast, s.drive + Config.seatPull * dt + 5)
	Ride.carry(s, math.min(flat(move).Magnitude / dt, s.drive), now)
	return nil, nil
end

local function sit(s: Body, pos: Vector3, seat: Instance?, now: number): string?
	if seat == s.seat then
		return nil
	end
	local dist = (pos - s.last).Magnitude
	local reach = if now - s.satAt < Config.seatEvery then 6 else Config.seatReach
	local far = seat ~= nil
		and now >= s.exempt
		and (dist > reach + s.budget or (dist > 6 and not Surroundings.reaches(s, s.last, pos, seat)))
	if seat and far and Movement.corrects() then
		local weld = seat:FindFirstChild("SeatWeld")
		if weld then
			weld:Destroy()
		end
		s.hum.Sit = false
		putBack(s, now, s.ping)
	else
		s.seat = seat
		if seat then
			rebase(s, s.root.CFrame, now)
			s.budget = math.max(0, s.budget - dist)
			s.drive = Ride.speed(s, now)
		end
		s.satAt = now
		s.sitting = seat ~= nil and (pos - (seat :: BasePart).Position).Magnitude > 8
	end
	return if far then string.format("sat from %.0f studs", dist) else nil
end

local function arrived(s: Body, pos: Vector3, now: number, ping: number): boolean
	local goal = s.goal
	if not goal then
		return true
	end
	local rise = pos.Y - goal.Position.Y
	if flat(pos - goal.Position).Magnitude <= s.budget + 4 and rise <= s.jump * 1.15 + 8 then
		s.goal = nil
		s.tries = 0
		return true
	end
	if not (s.stall > 0 and now - s.goalAt < Config.lagWait) then
		s.tries += 1
		if s.tries > 2 then
			return true
		end
	end
	if Movement.corrects() then
		pin(s, goal, now, ping)
	else
		s.hold = now + delay(ping)
	end
	return false
end

local function scale(s: Body, now: number, ping: number): number
	local first = now - s.flagged > Config.firstWindow
	s.flagged = now
	if first or (s.stall > 0 and s.lag < Config.lagLimit) or now - s.born < Config.spawnGrace then
		return Config.firstScale
	end
	return if ping > Config.highPing then Config.highPingScale else 1
end

function Movement.blatant(s: Body, now: number): boolean
	local pos = s.root.Position
	if
		Movement.engine
		or not Movement.corrects()
		or not finite(pos)
		or now < math.max(s.hold, s.exempt, s.born + Config.spawnGrace)
		or s.pin > 0
		or s.frozen > 0
		or s.hum.Health <= 0
		or s.hum.SeatPart ~= s.seat
		or s.root.Anchored
	then
		s.jumps = 0
		return false
	end
	local far = flat(pos - s.last).Magnitude
	local room = s.budget + pace(s, now) * (now - s.t)
	if not s.goal then
		room += if s.seat or s.ride then Config.teleport else Config.blatant
	end
	local high = not s.seat and not s.ride and pos.Y > ceiling(s, now) + Config.blatant
	s.jumps = if far > room + 4 or high then s.jumps + 1 else 0
	return s.jumps >= 2 and owned(s)
end

function Movement.step(s: Body, now: number, ping: number, rush: boolean?): (string?, string?, number?)
	local dt = now - s.t
	if dt <= 0 then
		return nil, nil, nil
	end
	s.t = now
	s.ping = ping
	refresh(s, now, 0.5 + math.min(ping, 1))
	Forces.step(s, now)

	local cf = s.root.CFrame
	if not sound(cf) then
		if Movement.corrects() then
			putBack(s, now, ping)
		end
		return "badpos", nil, 1
	end
	local pos = cf.Position
	if Movement.engine then
		s.moved += (pos - s.last).Magnitude
		s.last = pos
		return nil, nil, nil
	end
	if s.frozen > 0 then
		if now >= s.frozen then
			thaw(s, now, ping)
		end
		return nil, nil, nil
	end

	if s.pin > 0 then
		if now >= s.pin or s.hum.Health <= 0 then
			release(s, now)
		end
		return nil, nil, nil
	end

	local seat = s.hum.SeatPart
	if s.hum.Health <= 0 then
		rebase(s, cf, now)
		return nil, nil, nil
	end
	if now >= s.hold then
		local far = sit(s, pos, seat, now)
		if far then
			return "seat", far, scale(s, now, ping)
		end
	end
	if s.sitting then
		local near = seat ~= nil and (pos - seat.Position).Magnitude <= 8
		s.sitting = not near and now - s.satAt < 1
		if near and (pos - s.last).Magnitude <= Config.seatReach and Surroundings.reaches(s, s.last, pos, seat) then
			rebase(s, cf, now)
		end
		if s.sitting then
			return nil, nil, nil
		end
	end
	if now < s.exempt or s.root.Anchored or not owned(s) then
		s.goal = nil
		rebase(s, cf, now)
		return nil, nil, nil
	end

	if now >= s.boostUntil then
		s.extra = 0
	end
	local top = seat and tonumber(seat:GetAttribute("maxSpeed"))
	local loose = seat ~= nil and not top and not Loose.vehicle(seat)
	if seat and not loose then
		top = math.min(top or Config.seatSpeed, s.drive * 1.1 + Config.seatRamp)
	end
	if s.doubt and now >= s.hold then
		if not s.placed and now - s.born < Config.spawnGrace and Surroundings.spawn(s, pos) then
			s.placed = true
			rebase(s, cf, now)
			return nil, nil, nil
		end
		if Ride.find(s, pos, now) then
			local gift = Ride.speed(s, now) * 0.6
			s.budget += gift
			s.long += gift
		elseif s.doubt == "speed" then
			carried(s, now)
		end
	end

	local under: Under = { part = nil, y = pos.Y, riding = false }
	if not seat then
		under.part, under.y = Surroundings.under(s, pos)
		under.riding = Ride.step(s, under.part, pos, now)
	end
	fill(s, top or pace(s, now), dt)
	save(s, pace(s, now, Config.longMult, Config.longPad), dt)
	if now < s.hold or not arrived(s, pos, now, ping) then
		return nil, nil, nil
	end

	local reason, info
	local dist = if seat and not loose then flat(pos - s.last).Magnitude else strayed(s, pos)
	if s.doubt == "teleport" then
		reason, info = "teleport", string.format("%.0f studs", (pos - s.last).Magnitude)
	elseif s.goal then
		reason, info = "teleport", "ignores being put back"
	elseif s.spins >= 12 then
		reason = "spin"
	elseif s.flings >= 6 then
		reason = "fling"
	elseif seat then
		reason, info = drive(s, pos, now, dt, if loose then seat else nil)
	else
		reason, info = walk(s, pos, now, dt, dist, under)
	end

	if not reason then
		s.budget -= dist
		if not seat then
			s.long -= flat(pos - s.last).Magnitude
		end
		s.moved += flat(pos - s.last).Magnitude
		s.last = pos
		s.passedAt = now
		s.fresh = false
		s.doubt = nil
		if (pos - s.clear).Magnitude > 0.5 then
			s.clear = pos
			s.clearAt = now
		end
		return nil, nil, nil
	end
	s.trustAt = now
	if not rush and not s.doubt and not s.goal and (reason == "speed" or reason == "fly" or reason == "noclip" or reason == "teleport") then
		s.doubt = reason
		Surroundings.survey(s, pos, now)
		return nil, nil, nil
	end

	s.long = math.max(s.long, pace(s, now) * Config.steady)
	local late = s.stall > Config.stallCredit and s.lag < Config.lagLimit and not s.goal
	if late and dist <= pace(s, now) * (s.stall + 1) and Movement.corrects() then
		putBack(s, now, ping)
		return nil, nil, nil
	end
	if Movement.corrects() then
		local ignored = s.goal ~= nil
		putBack(s, now, ping)
		if ignored then
			freeze(s, now)
		end
	else
		s.goal = nil
		s.spins = 0
		s.flings = 0
		rebase(s, cf, now)
	end
	return reason, info, scale(s, now, ping)
end

function Movement.verify(s: Body, now: number): Vector3?
	local pos = s.root.Position
	if not finite(pos) or s.hum.Health <= 0 or s.frozen > 0 or s.pin > 0 or s.doubt then
		return nil
	end
	if Movement.engine or now < s.exempt or s.root.Anchored then
		return pos
	end
	if now < s.hold or s.goal or s.stall > 0 or s.sitting or s.hum.SeatPart ~= s.seat then
		return nil
	end

	local move = pos - s.last
	local dt = now - s.t
	local room = s.budget + pace(s, now) * dt
	if not s.hum.SeatPart then
		room = math.min(room, pace(s, now) * (dt + 0.25) + s.extra)
	end
	if flat(move).Magnitude > room or pos.Y > ceiling(s, now) + 3 then
		return nil
	end
	return if Surroundings.crossed(s, pos) then nil else pos
end

function Movement.near(s: Body, from: Vector3, now: number, ping: number): number
	local dist = Trail.nearest(s, from, math.max(now - 0.3 - ping, s.trustAt), s.t)
	return dist
end

function Movement.disturbed(s: Body, now: number): boolean
	if now - s.bumped < Config.disturbTime then
		return true
	end
	if Crowd.shaken(s, now) or Surroundings.fastest(s, s.last, Config.disturbRadius) > 100 then
		s.bumped = now
		return true
	end
	return false
end

return Movement
