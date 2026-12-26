local DataStoreService = game:GetService("DataStoreService")
local RunService = game:GetService("RunService")

local Config = require(script.Parent.Config)

local DAY = 86400

type Record = { kicks: { number }, long: number, at: number }

local History = {}
local records: { [Player]: Record } = {}
local kicked: { [Player]: number } = {}
local saving = 0

local opened, store = pcall(function()
	return DataStoreService:GetDataStore(Config.storeName)
end)

local function recent(kicks: any): { number }
	local out = {}
	if type(kicks) ~= "table" then
		return out
	end
	local oldest = os.time() - Config.kickMemoryDays * DAY
	for _, at in kicks do
		if type(at) == "number" and at > oldest then
			table.insert(out, at)
		end
	end
	return out
end

local function clean(raw: any): Record
	if type(raw) ~= "table" then
		return { kicks = {}, long = 0, at = os.time() }
	end
	return {
		kicks = recent(raw.kicks),
		long = tonumber(raw.long) or 0,
		at = tonumber(raw.at) or os.time(),
	}
end

local function faded(r: Record): number
	return math.max(0, r.long - (os.time() - r.at) * Config.longDecay)
end

local function try(what: string, fn: () -> any): (boolean, any)
	local ok, got = false, nil
	for i = 1, 3 do
		ok, got = pcall(fn)
		if ok then
			return true, got
		elseif i < 3 then
			task.wait(i)
		end
	end
	warn(string.format("[AC] history %s failed: %s", what, tostring(got)))
	return false, nil
end

local function update(userId: number, change: (Record) -> ())
	if not opened then
		return
	end
	saving += 1
	try("save", function()
		return store:UpdateAsync("u" .. userId, function(raw)
			local r = clean(raw)
			change(r)
			return r
		end)
	end)
	saving -= 1
end

function History.load(plr: Player): number
	if not opened then
		return 0
	end
	local ok, raw = try("load", function()
		return store:GetAsync("u" .. plr.UserId)
	end)
	if not ok or not plr.Parent then
		return 0
	end
	local r = clean(raw)
	records[plr] = r
	return faded(r)
end

function History.kicks(plr: Player): number
	local r = records[plr]
	return if r then #recent(r.kicks) else 0
end

function History.addKick(plr: Player)
	local at = os.time()
	if plr.Parent then
		kicked[plr] = at
		return
	end
	task.spawn(update, plr.UserId, function(r)
		table.insert(r.kicks, at)
	end)
end

function History.leave(plr: Player, long: number)
	local loaded, kick = records[plr], kicked[plr]
	records[plr] = nil
	kicked[plr] = nil
	if not kick and long <= 1 and (not loaded or loaded.long <= 1) then
		return
	end
	task.spawn(update, plr.UserId, function(r)
		r.long = if loaded then long else faded(r) + long
		r.at = os.time()
		if kick then
			table.insert(r.kicks, kick)
		end
	end)
end

function History.flush()
	local stop = os.clock() + 20
	while saving > 0 and os.clock() < stop and not RunService:IsStudio() do
		task.wait(0.1)
	end
end

return History
