local Players = game:GetService("Players")

local Config = require(script.Parent.Config)
local History = require(script.Parent.History)
local Net = require(script.Parent.Net)
local Types = require(script.Parent.Types)

local DAY = 86400
local rng = Random.new()

local Punish = {}

local function pastBans(userId: number): number
	local ok, count = pcall(function()
		local n = 0
		for _, entry in Players:GetBanHistoryAsync(userId):GetCurrentPage() do
			if entry.Ban then
				n += 1
			end
		end
		return n
	end)
	return if ok then count else 0
end

local function length(days: number): string
	if days < 0 then
		return "Permanent"
	end
	return days .. (if days == 1 then " day" else " days")
end

local function message(title: string, code: string, days: number?): string
	local lines = { title, "", "Code: " .. code }
	if days then
		table.insert(lines, "Length: " .. length(days))
	end
	table.insert(lines, "")
	table.insert(lines, Config.appeal)
	return table.concat(lines, "\n")
end

local function evidence(incidents: { Types.Incident }): string
	local out = {}
	for i = #incidents, 1, -1 do
		local x = incidents[i]
		table.insert(out, if x.info then x.reason .. " " .. x.info else x.reason)
	end
	return table.concat(out, ", ")
end

local function newCode(kind: string, plr: Player, label: string): string
	local code = string.format("%s@%02d", string.char(rng:NextInteger(65, 90)), rng:NextInteger(0, 99))
	warn(string.format("[AC] %s %s (%d) %s code %s", kind, plr.Name, plr.UserId, label, code))
	return code
end

function Punish.warn(plr: Player)
	Net.notice:FireClient(plr, "Unusual activity detected. Keep it up and you'll be removed.")
end

function Punish.restrict(plr: Player)
	Net.notice:FireClient(plr, "Some actions are paused for a moment.")
end

function Punish.kick(plr: Player, label: string)
	History.addKick(plr)
	plr:Kick(message("You were kicked", newCode("kick", plr, label)))
end

function Punish.ban(plr: Player, label: string, incidents: { Types.Incident })
	local code = newCode("ban", plr, label)
	local days = Config.banDays[math.min(pastBans(plr.UserId) + 1, #Config.banDays)]
	local text = message("You have been banned", code, days)
	local ok, err = pcall(function()
		Players:BanAsync({
			UserIds = { plr.UserId },
			Duration = if days < 0 then -1 else days * DAY,
			DisplayReason = string.sub(text, 1, 400),
			PrivateReason = string.sub(code .. " " .. label .. ": " .. evidence(incidents), 1, 1000),
			ExcludeAltAccounts = not Config.banAlts,
			ApplyDeviceBlock = Config.banDevice,
			ApplyToUniverse = true,
		})
	end)
	if not ok then
		warn("[AC] ban failed: " .. tostring(err))
		History.addKick(plr)
		plr:Kick(message("You were kicked", code))
	end
end

return Punish
