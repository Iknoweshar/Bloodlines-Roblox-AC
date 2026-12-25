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
local lastSeen: { [Player]: number } = {}
local pausedUntil = 0

function Flags.snapshot(_: Player): any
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

local function stormy(plr: Player, now: number): boolean
	lastSeen[plr] = now
	local n = 0
	for _, at in lastSeen do
		if now - at < Config.stormWindow then
			n += 1
		end
	end
	if n >= Config.stormPlayers and n >= #Players:GetPlayers() * Config.stormShare then
		if now >= pausedUntil then
			warn("[AC] too many players flagged at once, holding punishments")
		end
		pausedUntil = now + Config.stormPause
	end
	return now < pausedUntil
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
	if act > 0 and (level > d.level or act >= KICK) then
		if act == BAN then
			d.done = true
			task.spawn(Punish.ban, plr, label, table.clone(d.incidents))
		elseif act == KICK then
			d.done = true
			task.spawn(Punish.kick, plr, label)
		elseif level > d.level then
			Punish[names[act]](plr)
		end
	end
	d.level = math.max(d.level, level)
end

function Flags.add(plr: Player, reason: string, info: string?, scale: number?)
	local found: Types.Detection = Config.detections[reason] or custom
	if plr.Parent ~= Players then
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
	if not Config.hints[reason] then
		d.long += points
	end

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

	warn(string.format("[AC] %s (%d) %s %s +%.1f = %.1f", plr.Name, plr.UserId, reason, info or "", points, sum))
	for _, fn in listeners do
		task.spawn(fn, plr, reason, info, sum, incident)
	end

	if stormy(plr, now) then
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
	lastSeen[plr] = nil
	if not d then
		return 0
	end
	drain(d, os.clock())
	return d.long
end

return Flags
