local Players = game:GetService("Players")

local Config = require(script.Parent.Config)
local Flags = require(script.Parent.Flags)
local Movement = require(script.Parent.Movement)
local Net = require(script.Parent.Net)
local Types = require(script.Parent.Types)

type Body = Types.Body
type Look = { t: number, from: Vector3, dir: Vector3, touch: boolean }
type Shot = { t: number, pos: Vector3, slack: number }
type Focus = { body: Body, n: number, travel: number, way: Vector3, hidden: number, hiddenTravel: number, wall: boolean }
type Aimer = {
	looks: { Look },
	last: number,
	since: number,
	focus: Focus?,
	scan: number,
	shots: { Shot },
	fired: number,
	blind: number,
	hits: number,
	wrong: number,
	total: number,
	landed: number,
	heads: number,
	flicks: number,
	perfect: number,
	flickAt: number,
	snap: { t: number, from: Vector3, clean: boolean }?,
	snaps: number,
	clean: number,
	marks: { [string]: { number } },
}

local LOOKS = 24
local HEAD = Vector3.new(0, 1.5, 0)
local TOP = 0.6

local Aim = {}

local aimers: { [Player]: Aimer } = {}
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
		a = {
			looks = {},
			last = 0,
			since = 0,
			scan = 0,
			shots = {},
			fired = -math.huge,
			blind = 0,
			hits = 0,
			wrong = 0,
			total = 0,
			landed = 0,
			heads = 0,
			flicks = 0,
			perfect = 0,
			flickAt = -math.huge,
			snaps = 0,
			clean = 0,
			marks = {},
		}
		aimers[plr] = a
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

local function visible(s: Body, other: Body, look: Look): boolean
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { s.char, other.char }
	params.IgnoreWater = true
	local target = other.root.Position
	for _, from in { look.from, s.root.Position + HEAD } do
		for _, to in { target, target + HEAD } do
			local hit = workspace:Raycast(from, to - from, params)
			if not hit or hit.Instance.Transparency > 0.2 then
				return true
			end
		end
	end
	return false
end

local function findFocus(plr: Player, look: Look): Focus?
	local best, pick, way = Config.focusDegrees, nil, nil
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
	return { body = pick, n = 0, travel = 0, way = way :: any, hidden = 0, hiddenTravel = 0, wall = false }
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
	if math.deg(math.atan2(near, away)) < Config.hiddenDegrees then
		f.hidden += dt
		f.hiddenTravel += turned
		if f.hidden >= Config.hiddenTime and f.hiddenTravel >= Config.hiddenTravel then
			local info = string.format("%.0f studs behind cover", dist)
			f.hidden = 0
			f.hiddenTravel = 0
			if mark(a, "esp", look.t, Config.hiddenCount, 300) then
				Flags.add(plr, "esp", info)
			end
		end
	else
		f.hidden = 0
		f.hiddenTravel = 0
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

	if look.t - before.t > 0.2 or angle(look.dir, before.dir) < Config.snapTurn then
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

local function agrees(a: Aimer, shot: Shot): boolean?
	local seen = false
	for i, look in a.looks do
		if math.abs(look.t - shot.t) <= 0.3 then
			if look.touch then
				return nil
			end
			seen = true
			local before = a.looks[i - 1] or look
			for part = 0, 1, 0.25 do
				local dir = before.dir:Lerp(look.dir, part)
				if dir.Magnitude > 0.1 and offRay(shot.pos, before.from:Lerp(look.from, part), dir.Unit) <= shot.slack then
					return true
				end
			end
		end
	end
	return if seen then false else nil
end

local function settle(plr: Player, a: Aimer, now: number)
	while a.shots[1] and now - a.shots[1].t > 0.25 do
		local match = agrees(a, table.remove(a.shots, 1) :: Shot)
		if match ~= nil then
			a.hits += 1
			if not match then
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
end

local function onLook(plr: Player, from: any, dir: any, touch: any)
	local s = bodies[plr]
	if not s or s.hum.Health <= 0 then
		return
	end
	local now = os.clock()
	local a = aimerFor(plr)
	if now - a.last < 0.04 then
		return
	end
	if not finite(from) or not finite(dir) or math.abs(dir.Magnitude - 1) > 0.01 then
		a.last = now
		Flags.add(plr, "badargs", "Aim")
		return
	end
	if now - a.last > 1 then
		a.since = now
	end
	local dt = math.min(now - a.last, 0.3)
	a.last = now
	if (from - s.root.Position).Magnitude > Config.cameraReach then
		a.focus = nil
		return
	end

	local look = { t = now, from = from, dir = dir, touch = touch == true }
	local before = a.looks[#a.looks]
	if before and now - before.t > 1 then
		table.clear(a.looks)
		a.focus = nil
		before = nil :: any
	end
	table.insert(a.looks, look)
	if #a.looks > LOOKS then
		table.remove(a.looks, 1)
	end

	if before then
		snapped(plr, a, look, before)
		flicked(plr, a, look)
	end
	follow(plr, a, s, look, dt)
	settle(plr, a, now)
end

local function rewind(body: Body, from: Vector3, dir: Vector3, now: number, back: number): (number?, boolean)
	local best, along, head = math.huge, nil, false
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

function Aim.shoot(plr: Player, from: Vector3, dir: Vector3, opts: { range: number?, spread: number? }?)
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
	local ping = math.min(plr:GetNetworkPing(), 0.4)
	if math.min((at - from).Magnitude, Movement.nearest(s, from, now - 0.3 - ping)) > Config.muzzleReach then
		Flags.add(plr, "origin", string.format("%.0f studs away", (from - at).Magnitude))
		return nil
	end

	local range = if opts and opts.range then opts.range else 500
	local chars: { Instance } = { s.char }
	for _, body in bodies do
		table.insert(chars, body.char)
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = chars
	local start = at + HEAD
	if workspace:Raycast(start, from - start, params) then
		return nil
	end
	local hit = workspace:Raycast(from, dir * range, params)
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

	a.fired = now
	score(plr, a, victim, head)
	local pos = from + dir * limit
	if victim then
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

	local model = hit and hit.Instance:FindFirstAncestorOfClass("Model")
	if model and model:FindFirstChildOfClass("Humanoid") then
		return { target = model, head = hit.Instance.Name == "Head", position = hit.Position }
	end
	return { target = nil, head = false, position = pos }
end

function Aim.lastSeen(plr: Player): number
	local a = aimers[plr]
	return if a then a.last else 0
end

function Aim.steady(plr: Player, now: number): number
	local a = aimers[plr]
	return if a and now - a.last < 1 then now - a.since else 0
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
