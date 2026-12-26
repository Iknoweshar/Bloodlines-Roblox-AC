local Players = game:GetService("Players")

local Config = require(script.Parent.Config)
local History = require(script.Parent.History)
local Punish = require(script.Parent.Punish)
local Types = require(script.Parent.Types)

type Entry = Types.Entry

local WARN, RESTRICT, KICK, BAN = 1, 2, 3, 4
local names = { "warn", "restrict", "kick", "ban" }

local custom = { layer = "state", weight = 1, confidence = 0.5, label = "Exploiting" }

local Flags = {}
local entries: { [Player]: Entry } = {}
local listeners = {}
local shaken: { [Player]: number } = {}
local storm = { stops = 0, used = 0, since = 0 }

Flags.snapshot = function(_: Player): any
	return nil
end

local function entryFor(plr: Player): Entry
	local d = entries[plr]
	if not d then
		d = {
			layers = {},
			long = 0,
			t = os.clock(),
			level = 0,
			restricted = 0,
			done = false,
			incidents = {},
			said = {},
		}
		entries[plr] = d
	end
	return d
end

local function drain(d: Entry, now: number)
	local dt = now - d.t
	d.t = now
	d.long = math.max(0, d.long - dt * Config.longDecay)
	for layer, score in d.layers do
		local left = score - dt * Config.decay
		d.layers[layer] = if left > 0 then left else nil
	end
end

local function total(d: Entry): number
	local sum, active = 0, 0
	for _, score in d.layers do
		sum += score
		if score >= Config.activeLayer then
			active += 1
		end
	end
	return sum * (1 + Config.correlation * math.max(0, active - 1))
end

local function stormy(plr: Player, layer: string, now: number): boolean
	if layer ~= "movement" and layer ~= "physics" then
		return false
	end
	shaken[plr] = now
	if now < storm.stops then
		return true
	end
	local n = 0
	for _, at in shaken do
		if now - at < Config.stormWindow then
			n += 1
		end
	end
	if n < Config.stormPlayers or n < #Players:GetPlayers() * Config.stormShare then
		return false
	end
	if now - storm.since > 600 then
		storm.since = now
		storm.used = 0
	end
	if storm.used >= Config.stormLimit then
		return false
	end
	storm.used += Config.stormPause
	storm.stops = now + Config.stormPause
	warn("[AC] half the server moved oddly at once, holding movement punishments")
	return true
end

local function corroborated(d: Entry): boolean
	local strong = 0
	for _, score in d.layers do
		if score >= Config.strongLayer then
			strong += 1
		end
	end
	return strong >= Config.strongLayersToBan
end

local function levelFor(plr: Player, d: Entry, sum: number): number
	local limits = Config.levels
	if sum >= limits.kick then
		return if corroborated(d) or History.kicks(plr) >= Config.kicksBeforeBan then BAN else KICK
	end
	if d.long >= Config.longLimit then
		d.long /= 2
		return KICK
	end
	if sum >= limits.restrict then
		return RESTRICT
	end
	return if sum >= limits.warn then WARN else 0
end

local function enforce(plr: Player, d: Entry, level: number, label: string, now: number)
	local allowed = table.find(names, Config.mode) or 0
	local act = math.min(level, allowed)

	if level > d.level and level > allowed then
		warn(string.format("[AC] %s reached %s, mode is %s", plr.Name, names[level], Config.mode))
	end
	if act == RESTRICT then
		d.restricted = now + Config.restrictTime
	end
	if act >= KICK or (act > 0 and level > d.level) then
		if act == BAN then
			d.done = true
			task.spawn(Punish.ban, plr, label, table.clone(d.incidents))
		elseif act == KICK then
			d.done = true
			task.spawn(Punish.kick, plr, label)
		elseif act == RESTRICT then
			Punish.restrict(plr)
		else
			Punish.warn(plr)
		end
	end
	d.level = math.max(d.level, level)
end

local function say(plr: Player, d: Entry, reason: string, info: string?, points: number, sum: number, now: number)
	local last = d.said[reason]
	if last and now - last.t < Config.logEvery then
		last.n += 1
		return
	end
	local more = if last and last.n > 0 then string.format(" (%d more since)", last.n) else ""
	d.said[reason] = { t = now, n = 0 }
	warn(string.format("[AC] %s (%d) %s %s +%.1f = %.1f%s", plr.Name, plr.UserId, reason, info or "", points, sum, more))
end

function Flags.add(plr: Player, reason: string, info: string?, scale: number?)
	local found = Config.detections[reason] or custom
	if plr.Parent ~= Players or found.weight <= 0 then
		return
	end
	local now = os.clock()
	local d = entryFor(plr)
	if d.done then
		return
	end

	drain(d, now)
	if total(d) < Config.levels.warn / 2 then
		d.level = 0
	end

	local points = found.weight * found.confidence * (scale or 1)
	d.layers[found.layer] = math.min((d.layers[found.layer] or 0) + points, Config.caps[found.layer])
	d.long += points

	local sum = total(d)
	local incident = {
		at = os.time(),
		reason = reason,
		layer = found.layer,
		severity = if points >= 3 then "high" elseif points >= 1.5 then "medium" else "low",
		info = info,
		points = points,
		total = sum,
		state = Flags.snapshot(plr),
	}
	table.insert(d.incidents, incident)
	if #d.incidents > 40 then
		table.remove(d.incidents, 1)
	end

	say(plr, d, reason, info, points, sum, now)
	for _, fn in listeners do
		task.spawn(fn, plr, reason, info, sum, incident)
	end

	if stormy(plr, found.layer, now) then
		return
	end
	local level = levelFor(plr, d, sum)
	if level > 0 then
		enforce(plr, d, level, found.label, now)
	end
end

function Flags.get(plr: Player): number
	local d = entries[plr]
	if not d then
		return 0
	end
	drain(d, os.clock())
	return total(d)
end

function Flags.restricted(plr: Player): boolean
	local d = entries[plr]
	return d ~= nil and (d.done or os.clock() < d.restricted)
end

function Flags.report(plr: Player)
	local d = entries[plr]
	if not d then
		return { score = 0, long = 0, layers = {}, incidents = {}, kicks = History.kicks(plr) }
	end
	local score = Flags.get(plr)
	return {
		score = score,
		long = d.long,
		layers = table.clone(d.layers),
		incidents = table.clone(d.incidents),
		kicks = History.kicks(plr),
	}
end

function Flags.start()
	if Config.mode ~= "log" and not table.find(names, Config.mode) then
		warn(string.format('[AC] "%s" isn\'t a mode, using restrict', tostring(Config.mode)))
		Config.mode = "restrict"
	end
end

function Flags.listen(fn: (Player, string, string?, number, Types.Incident) -> ())
	table.insert(listeners, fn)
end

function Flags.restore(plr: Player, long: number)
	if long > 0 then
		entryFor(plr).long += long
	end
end

function Flags.clear(plr: Player): number
	local d = entries[plr]
	entries[plr] = nil
	shaken[plr] = nil
	if not d then
		return 0
	end
	drain(d, os.clock())
	return d.long
end

return Flags
