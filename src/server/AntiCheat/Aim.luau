local Players = game:GetService("Players")

local Client = require(script.Parent.Client)
local Config = require(script.Parent.Config)
local Crowd = require(script.Parent.Crowd)
local Flags = require(script.Parent.Flags)
local Movement = require(script.Parent.Movement)
local Net = require(script.Parent.Net)
local Types = require(script.Parent.Types)

type Body = Types.Body
type Look = { t: number, from: Vector3, dir: Vector3, touch: boolean }
type Shot = { t: number, pos: Vector3, slack: number }
type Focus = { body: Body, n: number, travel: number, way: Vector3, hidden: number, hiddenFrom: Vector3, wall: boolean }
type Result = { target: Model?, head: boolean, position: Vector3 }
type Aimer = {
	looks: { Look },
	last: number,
	seen: number,
	since: number,
	alive: number,
	count: number,
	countAt: number,
	bare: number,
	hands: number,
	still: number,
	auto: number,
	autos: number,
	autoAt: number,
	calls: number,
	countedAt: number,
	focus: Focus?,
	scan: number,
	shots: { Shot },
	fired: number,
	blind: number,
	thin: number,
	hits: number,
	wrong: number,
	total: number,
	landed: number,
	heads: number,
	flicks: number,
	perfect: number,
	exact: { at: number, dist: number, body: { { number } }, head: { { number } } },
	flickAt: number,
	snap: { t: number, from: Vector3, clean: boolean }?,
	snaps: number,
	clean: number,
	marks: { [string]: { number } },
}

local LOOKS = 24
local HEAD = Vector3.new(0, 1.5, 0)
local TOP = 0.6
local LEAN = 4
local STEP = 0.025

local Aim = {}

local aimers: { [Player]: Aimer } = {}
local heard = false
local bodies: { [Player]: Body } = {}

function Aim.isEnemy(plr: Player, other: Player): boolean
	return plr.Team == nil or plr.Team ~= other.Team
end

local function finite(v: any): boolean
	return typeof(v) == "Vector3" and v == v and v.Magnitude < 1e6
end

local function angle(a: Vector3, b: Vector3): number
	return math.deg(math.acos(math.clamp(a:Dot(b), -1, 1)))
end

local function offRay(p: Vector3, from: Vector3, dir: Vector3): number
	local to = p - from
	local along = to:Dot(dir)
	return if along <= 0 then to.Magnitude else (to - dir * along).Magnitude
end

local function aimerFor(plr: Player): Aimer
	local a = aimers[plr]
	if not a then
		local fresh: Aimer = {
			looks = {},
			last = 0,
			seen = 0,
			since = 0,
			alive = 0,
			count = 0,
			countAt = 0,
			bare = 0,
			hands = 0,
			still = 0,
			auto = 0,
			autos = 0,
			autoAt = 0,
			calls = 0,
			countedAt = 0,
			focus = nil,
			snap = nil,
			scan = 0,
			shots = {},
			fired = -math.huge,
			blind = 0,
			thin = 0,
			hits = 0,
			wrong = 0,
			total = 0,
			landed = 0,
			heads = 0,
			flicks = 0,
			perfect = 0,
			exact = { at = 0, dist = 0, body = {}, head = {} },
			flickAt = -math.huge,
			snaps = 0,
			clean = 0,
			marks = {},
		}
		aimers[plr] = fresh
		return fresh
	end
	return a
end

local function mark(a: Aimer, name: string, now: number, need: number, within: number): boolean
	local list = a.marks[name]
	if not list then
		list = {}
		a.marks[name] = list
	end
	table.insert(list, now)
	while #list > 0 and now - list[1] > within do
		table.remove(list, 1)
	end
	if #list >= need then
		table.clear(list)
		return true
	end
	return false
end

local function miss(body: Body, look: Look, lag: number): (number, number)
	local pos = Movement.at(body, look.t - lag)
	if not pos then
		return math.huge, 0
	end
	local off = math.min(offRay(pos, look.from, look.dir), offRay(pos + HEAD, look.from, look.dir))
	return off, (pos - look.from).Magnitude
end

local function bestMiss(body: Body, look: Look): (number, number)
	local best, dist = math.huge, 0
	for lag = 0, TOP, 0.05 do
		local off, d = miss(body, look, lag)
		if off < best then
			best, dist = off, d
		end
	end
	return best, dist
end

local function precise(off: number, dist: number, studs: number, degrees: number): boolean
	return off <= studs and dist >= Config.aimMinDistance and math.deg(math.atan2(off, dist)) <= degrees
end

local function locked(a: Aimer, body: Body, count: number): (boolean, number)
	local best, far = math.huge, 0
	for lag = 0, TOP, 0.05 do
		local sum, dist = 0, 0
		for i = #a.looks - count + 1, #a.looks do
			local off, d = miss(body, a.looks[i], lag)
			sum += off
			dist += d
			if sum / count > best then
				break
			end
		end
		if sum / count < best then
			best, far = sum / count, dist / count
		end
	end
	return precise(best, far, Config.lockStuds, Config.lockDegrees), best
end

local function clear(from: Vector3, to: Vector3, params: RaycastParams): boolean
	for _ = 1, 10 do
		local hit = workspace:Raycast(from, to - from, params)
		if not hit then
			return true
		end
		if hit.Instance.CanCollide and hit.Instance.Transparency <= 0.2 then
			return false
		end
		params:AddToFilter(hit.Instance)
	end
	return true
end

local function visible(s: Body, other: Body, look: Look): boolean
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { s.char, other.char }
	params.IgnoreWater = true
	local target = other.root.Position
	for _, from in { look.from, s.root.Position + HEAD } do
		if clear(from, target, params) or clear(from, target + HEAD, params) then
			return true
		end
	end
	return false
end

local function findFocus(plr: Player, look: Look): Focus?
	local best, pick, way = Config.focusDegrees, nil :: Body?, Vector3.zero
	for other, body in bodies do
		if other ~= plr and body.hum.Health > 0 and Aim.isEnemy(plr, other) then
			local to = body.root.Position - look.from
			local dist = to.Magnitude
			if dist > Config.aimMinDistance and dist < Config.aimMaxDistance then
				local off = angle(to / dist, look.dir)
				if off < best then
					best, pick, way = off, body, to / dist
				end
			end
		end
	end
	if not pick then
		return nil
	end
	return { body = pick, n = 0, travel = 0, way = way, hidden = 0, hiddenFrom = way, wall = false }
end

local function follow(plr: Player, a: Aimer, s: Body, look: Look, dt: number)
	local f = a.focus
	if not f then
		a.scan += 1
		if a.scan % 3 == 0 then
			a.focus = findFocus(plr, look)
		end
		return
	end

	local body = f.body
	local to = body.root.Position - look.from
	local dist = to.Magnitude
	if not body.root.Parent or body.hum.Health <= 0 or dist < Config.aimMinDistance or dist > Config.aimMaxDistance then
		a.focus = nil
		return
	end
	local way = to / dist
	local off = angle(way, look.dir)
	if off > Config.focusDegrees then
		a.focus = nil
		return
	end

	local turned = angle(f.way, way)
	f.way = way
	f.n += 1
	f.travel += turned

	if f.n % 3 == 1 then
		f.wall = not visible(s, body, look)
	end
	local near, away = math.huge, 1
	if f.wall then
		near, away = bestMiss(body, look)
	end
	if math.deg(math.atan2(near, away)) >= Config.hiddenDegrees then
		f.hidden = 0
	else
		if f.hidden == 0 then
			f.hiddenFrom = way
		end
		f.hidden += dt
		if f.hidden >= Config.hiddenTime and angle(f.hiddenFrom, way) >= Config.hiddenTravel then
			f.hidden = 0
			if mark(a, "esp", look.t, Config.hiddenCount, 300) then
				Flags.add(plr, "esp", string.format("%.0f studs behind cover", dist))
			end
		end
	end

	if f.n >= Config.lockSamples then
		local moved = f.travel >= Config.lockTravel
		f.n = 0
		f.travel = 0
		if moved then
			local tight, err = locked(a, body, math.min(Config.lockSamples, #a.looks))
			if tight and mark(a, "lock", look.t, Config.lockCount, 60) then
				Flags.add(plr, "aimlock", string.format("%.2f studs off", err))
			end
		end
	end
end

local function onTarget(plr: Player, look: Look): (boolean, boolean)
	local near = false
	for other, body in bodies do
		if other ~= plr and body.hum.Health > 0 and Aim.isEnemy(plr, other) then
			local to = body.root.Position - look.from
			local dist = to.Magnitude
			if dist < Config.aimMaxDistance and to:Dot(look.dir) > dist * 0.97 then
				local off, d = bestMiss(body, look)
				if precise(off, d, Config.snapStuds, Config.snapDegrees) then
					return true, true
				end
				near = near or off < Config.snapNear
			end
		end
	end
	return false, near
end

local function snapped(plr: Player, a: Aimer, look: Look, before: Look)
	local snap = a.snap
	if snap then
		if look.t - snap.t > 0.35 then
			a.snap = nil
		elseif angle(look.dir, snap.from) < 3 then
			a.snap = nil
			a.snaps += 1
			if snap.clean then
				a.clean += 1
			end
			if a.snaps >= Config.snapCount then
				local share = a.clean / a.snaps
				a.snaps = 0
				a.clean = 0
				if share >= Config.snapShare then
					Flags.add(plr, "aimsnap", string.format("%.0f%% perfect, then straight back", share * 100))
				end
			end
			return
		end
	end

	if look.t - before.t > 0.3 or angle(look.dir, before.dir) < Config.snapTurn then
		return
	end
	a.flickAt = look.t
	local clean, near = onTarget(plr, look)
	if near then
		a.snap = { t = look.t, from = before.dir, clean = clean }
	end
end

local function flicked(plr: Player, a: Aimer, look: Look)
	if a.flickAt < 0 or look.t - a.fired > 0.3 or look.t - a.flickAt > 0.3 then
		return
	end
	a.flickAt = -math.huge
	a.flicks += 1
	local clean = onTarget(plr, look)
	if clean then
		a.perfect += 1
	end
	if a.flicks >= Config.flickShots then
		local share = a.perfect / a.flicks
		a.flicks = 0
		a.perfect = 0
		if share >= Config.flickShare then
			Flags.add(plr, "aimflick", string.format("%.0f%% perfect", share * 100))
		end
	end
end

local function points(before: Look, look: Look, shot: Shot): boolean
	if look.touch and Config.tapToShoot then
		return angle((shot.pos - look.from).Unit, look.dir) < 60
	end
	for part = 0, 1, 0.25 do
		local dir = before.dir:Lerp(look.dir, part)
		if dir.Magnitude > 0.1 and offRay(shot.pos, before.from:Lerp(look.from, part), dir.Unit) <= shot.slack then
			return true
		end
	end
	return false
end

local function agrees(a: Aimer, shot: Shot): boolean
	local seen, latest = false, nil :: Look?
	for i, look in a.looks do
		if math.abs(look.t - shot.t) <= 0.3 then
			seen = true
			if points(a.looks[i - 1] or look, look, shot) then
				return true
			end
		elseif look.t < shot.t then
			latest = look
		end
	end
	return not seen and latest ~= nil and points(latest, latest, shot)
end

local function settle(plr: Player, a: Aimer, now: number)
	while a.shots[1] and now - a.shots[1].t > 0.25 do
		a.hits += 1
		if not agrees(a, table.remove(a.shots, 1) :: Shot) then
			a.wrong += 1
		end
		if a.wrong >= Config.silentCount and a.wrong >= a.hits * Config.silentShare then
			Flags.add(plr, "silentaim", string.format("%d of %d hits off the crosshair", a.wrong, a.hits))
			a.hits = 0
			a.wrong = 0
		elseif a.hits >= 20 then
			a.hits = 0
			a.wrong = 0
		end
	end
end

local function handless(plr: Player, a: Aimer, look: Look, before: Look)
	local turned = angle(look.dir, before.dir)
	if a.still < 2 or look.t - before.t > 0.3 or turned < 0.3 then
		return
	end
	if look.t - a.autoAt > Config.handlessTime then
		a.autoAt = look.t
		a.auto = 0
		a.autos = 0
	end
	if not onTarget(plr, look) then
		a.auto = math.max(0, a.auto - turned)
		return
	end
	a.auto += math.min(turned, 30)
	a.autos += 1
	if a.auto >= Config.handlessDegrees and a.autos >= Config.handlessLooks then
		Flags.add(plr, "handless", string.format("turned %.0f degrees onto players without touching the mouse", a.auto))
		a.auto = 0
		a.autos = 0
	end
end

local function whole(v: any): boolean
	return type(v) == "number" and v >= 0 and v < 2 ^ 31 and v % 1 == 0
end

local function fresh(plr: Player, a: Aimer, count: number, now: number): boolean
	local ahead = count - a.count
	local most = (now - a.countAt) * 12 + 40
	if a.count == 0 or (ahead > 0 and ahead <= most) then
		a.count = count
		a.countAt = now
		return true
	end
	if (ahead == 0 or ahead > most) and mark(a, "forged", now, Config.forgedCount, 20) then
		Flags.add(plr, "forged", "aim data sent by something else")
	end
	return false
end

local function onLook(plr: Player, from: any, dir: any, touch: any, count: any, hands: any, stats: any, parts: any)
	local s = bodies[plr]
	if not s or s.hum.Health <= 0 then
		return
	end
	local now = os.clock()
	local a = aimerFor(plr)
	if now - a.countedAt > 1 then
		a.countedAt = now
		a.calls = 0
	end
	a.calls += 1
	if a.calls == Config.aimRate then
		Flags.add(plr, "remote", "Aim spam")
	end
	if not whole(count) or not whole(hands) then
		Flags.add(plr, "badargs", "Aim")
		return
	end
	if not fresh(plr, a, count, now) then
		return
	end
	a.bare += 1
	if stats ~= nil then
		if not Client.report(plr, s, stats, parts, now) then
			Flags.add(plr, "badargs", "Aim")
			return
		end
		a.bare = 0
	elseif a.bare >= Config.bareLooks then
		a.bare = 0
		Flags.add(plr, "blind", "leaving out client reports")
	end
	if now - a.seen < 0.04 then
		return
	end
	if now - a.seen > 1 then
		a.since = now
	end
	a.alive += math.min(now - a.seen, 0.25)
	a.seen = now
	heard = true
	if not finite(from) or not finite(dir) or math.abs(dir.Magnitude - 1) > 0.01 then
		Flags.add(plr, "badargs", "Aim")
		return
	end
	if (from - s.root.Position).Magnitude > Config.cameraReach then
		a.focus = nil
		return
	end
	local dt = math.min(now - a.last, 0.3)
	a.last = now

	local look = { t = now, from = from, dir = dir, touch = touch == true }
	local before: Look? = a.looks[#a.looks]
	if before and now - before.t > 1 then
		table.clear(a.looks)
		a.focus = nil
		before = nil
	end
	table.insert(a.looks, look)
	if #a.looks > LOOKS then
		table.remove(a.looks, 1)
	end

	if before then
		a.still = if hands == a.hands then a.still + 1 else 0
		handless(plr, a, look, before)
		snapped(plr, a, look, before)
		flicked(plr, a, look)
	end
	a.hands = hands
	follow(plr, a, s, look, dt)
	settle(plr, a, now)
end

local function rewind(body: Body, from: Vector3, dir: Vector3, now: number, back: number): (number?, boolean)
	local best, along, head = math.huge, nil :: number?, false
	for lag = 0, back, 0.05 do
		local pos = Movement.at(body, now - lag)
		if pos then
			local top = offRay(pos + HEAD, from, dir)
			if top <= 1 and top < best then
				best, along, head = top, (pos - from):Dot(dir), true
			end
			local reach = (pos - from):Dot(dir)
			local gap = from + dir * reach - pos
			local side = Vector3.new(gap.X, 0, gap.Z).Magnitude
			if reach > 0 and side <= Config.hitRadius and math.abs(gap.Y) <= 3.2 and gap.Magnitude < best then
				best, along, head = gap.Magnitude, reach, false
			end
		end
	end
	return along, head
end

local function score(plr: Player, a: Aimer, victim: Body?, head: boolean)
	a.total += 1
	if victim then
		a.landed += 1
		if head then
			a.heads += 1
		end
	end
	if a.total < Config.accuracyShots then
		return
	end
	local accuracy, heads = a.landed / a.total, a.heads / math.max(a.landed, 1)
	a.total = 0
	a.landed = 0
	a.heads = 0
	if accuracy >= Config.accuracyLimit and heads >= Config.headLimit then
		Flags.add(plr, "accuracy", string.format("%.0f%% hit, %.0f%% head", accuracy * 100, heads * 100))
	end
end

local function tightest(shots: { { number } }): number
	local keep, best = math.ceil(#shots * 2 / 3), math.huge
	for lag = 1, #shots[1] do
		local offs = {}
		for _, shot in shots do
			table.insert(offs, shot[lag])
		end
		table.sort(offs)
		local sum = 0
		for i = 1, keep do
			sum += offs[i]
		end
		best = math.min(best, sum / keep)
	end
	return best
end

local function exact(plr: Player, a: Aimer, body: Body, from: Vector3, dir: Vector3, now: number)
	local at, before = Movement.at(body, now - 0.1), Movement.at(body, now - 0.4)
	if not at or not before then
		return
	end
	local move, dist = at - before, (at - from).Magnitude
	if Vector3.new(move.X, 0, move.Z).Magnitude < Config.trueSpeed * 0.3 or dist < Config.trueDistance then
		return
	end

	local e = a.exact
	if now - e.at < Config.trueEvery then
		return
	end
	e.at = now
	local chests, heads = {}, {}
	for i = 0, TOP / STEP do
		local pos = Movement.at(body, now - i * STEP) or at
		table.insert(chests, offRay(pos, from, dir))
		table.insert(heads, offRay(pos + HEAD, from, dir))
	end
	table.insert(e.body, chests)
	table.insert(e.head, heads)
	e.dist += dist
	if #e.body < Config.trueHits then
		return
	end
	local off = math.min(tightest(e.body), tightest(e.head))
	local far = e.dist / #e.body
	a.exact = { at = now, dist = 0, body = {}, head = {} }
	local close = off <= Config.trueStuds and math.deg(math.atan2(off, far)) <= Config.trueDegrees
	if close and mark(a, "exact", now, 2, 300) then
		Flags.add(plr, "truehits", string.format("%.2f studs off dead centre at %.0f studs", off, far))
	end
end

local function humanoid(part: Instance): Model?
	local _, model = Crowd.humanoid(part)
	return model
end

local function trace(from: Vector3, to: Vector3, params: RaycastParams): RaycastResult?
	for _ = 1, 10 do
		local hit = workspace:Raycast(from, to - from, params)
		if not hit or hit.Instance == workspace.Terrain or hit.Instance.CanCollide or humanoid(hit.Instance) then
			return hit
		end
		params:AddToFilter(hit.Instance)
	end
	params.RespectCanCollide = true
	return workspace:Raycast(from, to - from, params)
end

local function thin(plr: Player, a: Aimer, now: number)
	if now - a.since < 2 then
		return
	end
	local n = 0
	for _, look in a.looks do
		if now - look.t < 2 then
			n += 1
		end
	end
	a.thin = if n < Config.thinLooks then a.thin + 1 else math.max(0, a.thin - 0.5)
	if a.thin >= Config.thinShots then
		a.thin = 0
		Flags.add(plr, "blind", "sending too little aim data")
	end
end

function Aim.shoot(plr: Player, from: Vector3, dir: Vector3, opts: { range: number?, spread: number? }?): Result?
	local s = bodies[plr]
	if not s or s.hum.Health <= 0 or Flags.restricted(plr) then
		return nil
	end
	if not finite(from) or not finite(dir) or dir.Magnitude < 0.5 then
		Flags.add(plr, "badargs", "shot")
		return nil
	end
	dir = dir.Unit

	local now = os.clock()
	local a = aimerFor(plr)
	local at = Movement.verify(s, now)
	if not at then
		return nil
	end
	if now - a.last > Config.aimTimeout then
		a.blind += 1
		if a.blind >= Config.blindHits then
			a.blind = 0
			Flags.add(plr, "blind", "shooting without aim data")
		end
		return nil
	end
	a.blind = math.max(0, a.blind - 0.2)
	thin(plr, a, now)

	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	for _, other in Players:GetPlayers() do
		if other.Character then
			params:AddToFilter(other.Character)
		end
	end

	local ping = math.min(plr:GetNetworkPing(), 0.4)
	local eye = at + HEAD
	local off = math.min((at - from).Magnitude, Movement.near(s, from, now, ping))
	local camera = off > Config.muzzleReach
	if off > Config.cameraReach then
		Flags.add(plr, "origin", string.format("%.0f studs away", off))
		return nil
	elseif camera then
		from += dir * math.max(0, (at - from):Dot(dir))
	elseif trace(eye, from, params) then
		return nil
	end

	local range = if opts and opts.range then opts.range else 500
	local hit = trace(from, from + dir * range, params)
	local limit = if hit then (hit.Position - from).Magnitude else range
	local victim: Body?, head = nil, false
	for other, body in bodies do
		if other ~= plr and body.hum.Health > 0 and Aim.isEnemy(plr, other) then
			local along, top = rewind(body, from, dir, now, math.min(ping + 0.3, TOP))
			if along and along <= limit then
				victim, head, limit = body, top, along
			end
		end
	end

	local pos = from + dir * limit
	local model = if hit and not victim then humanoid(hit.Instance) else nil
	local function blocked(start: Vector3): RaycastResult?
		local block = trace(start, pos, params)
		return if block and (victim or humanoid(block.Instance) ~= model) then block else nil
	end
	local block = blocked(eye)
	if block and not camera then
		local lean = from - eye
		block = blocked(if lean.Magnitude > LEAN then eye + lean.Unit * LEAN else from)
	end
	if block then
		victim, model, pos = nil, nil, block.Position
	elseif (pos - eye).Magnitude > range + Config.muzzleReach then
		victim, model = nil, nil
	end

	a.fired = now
	score(plr, a, victim, head)
	if victim then
		exact(plr, a, victim, from, dir, now)
		local spread = if opts and opts.spread then math.tan(math.rad(opts.spread)) else 0
		table.insert(a.shots, {
			t = now,
			pos = pos,
			slack = math.max(Config.silentStuds, limit * Config.silentSlack) + limit * spread,
		})
		if #a.shots > 30 then
			table.remove(a.shots, 1)
		end
		return { target = victim.char, head = head, position = pos }
	end
	return { target = model, head = model ~= nil and hit ~= nil and hit.Instance.Name == "Head", position = pos }
end

function Aim.heard(): boolean
	return heard
end

function Aim.lastSeen(plr: Player): number
	local a = aimers[plr]
	return if a then a.seen else 0
end

function Aim.alive(plr: Player): number
	local a = aimers[plr]
	return if a then a.alive else 0
end

function Aim.count(plr: Player): number
	local a = aimers[plr]
	return if a then a.count else 0
end

function Aim.steady(plr: Player, now: number): number
	local a = aimers[plr]
	return if a and now - a.seen < 1 then now - a.since else 0
end

function Aim.setEnemy(fn: (Player, Player) -> boolean)
	Aim.isEnemy = fn
end

function Aim.start(list: { [Player]: Body })
	bodies = list
	Net.aim.OnServerEvent:Connect(onLook)
end

Players.PlayerRemoving:Connect(function(plr)
	aimers[plr] = nil
	for _, a in aimers do
		if a.focus and a.focus.body.plr == plr then
			a.focus = nil
		end
	end
end)

return Aim
