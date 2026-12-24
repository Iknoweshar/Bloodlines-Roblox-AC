local DataStoreService = game:GetService("DataStoreService")

local Config = require(script.Parent.Config)

local DAY = 86400

type Record = { kicks: { number }, long: number, at: number }

local History = {}
local records: { [Player]: Record } = {}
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

local function update(userId: number, change: (Record) -> ())
	if not opened then
		return
	end
	saving += 1
	for try = 1, 3 do
		local ok, err = pcall(function()
			store:UpdateAsync("u" .. userId, function(raw)
				local r = clean(raw)
				change(r)
				return r
			end)
		end)
		if ok then
			break
		end
		if try == 3 then
			warn("[AC] history save failed: " .. tostring(err))
		else
			task.wait(try)
		end
	end
	saving -= 1
end

function History.load(plr: Player): number
	local raw = nil
	if opened then
		local ok, got = pcall(function()
			return store:GetAsync("u" .. plr.UserId)
		end)
		raw = if ok then got else nil
	end
	local r = clean(raw)
	if plr.Parent then
		records[plr] = r
	end
	return math.max(0, r.long - (os.time() - r.at) * Config.longDecay)
end

function History.kicks(plr: Player): number
	local r = records[plr]
	return if r then #recent(r.kicks) else 0
end

function History.addKick(plr: Player)
	local now = os.time()
	task.spawn(update, plr.UserId, function(r)
		table.insert(r.kicks, now)
	end)
end

function History.leave(plr: Player, long: number)
	local before = records[plr]
	records[plr] = nil
	if long > 1 or (before and before.long > 1) then
		task.spawn(update, plr.UserId, function(r)
			r.long = long
			r.at = os.time()
		end)
	end
end

function History.flush()
	local stop = os.clock() + 20
	while saving > 0 and os.clock() < stop do
		task.wait(0.1)
	end
end

return History
