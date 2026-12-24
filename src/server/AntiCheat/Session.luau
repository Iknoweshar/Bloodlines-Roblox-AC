local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Check = require(script.Parent.Check)
local Config = require(script.Parent.Config)
local Flags = require(script.Parent.Flags)
local Guard = require(script.Parent.Guard)
local Net = require(script.Parent.Net)
local Mix = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Mix"))

type Link = { key: number, seen: number, sent: number, waiting: { number } }

local Session = {}
local links: { [Player]: Link } = {}
local rng = Random.new()

local function onReply(plr: Player, answer: number, codes: string)
	local s = links[plr]
	if not s then
		return
	end
	local at = table.find(s.waiting, answer)
	if not at then
		Flags.add(plr, "tamper")
		return
	end
	table.move(s.waiting, at + 1, #s.waiting + at, 1)
	s.seen = math.max(s.seen, os.clock())

	local used = {}
	for code in string.gmatch(codes, "[%w_]+") do
		local found = Config.detections[code]
		if found and found.layer == "client" and not used[code] then
			used[code] = true
			Flags.add(plr, code)
		end
	end
end

function Session.start()
	for _, trap in Net.traps do
		trap.OnServerEvent:Connect(function(plr)
			Flags.add(plr, "trap", trap.Name)
		end)
	end
	Guard(Net.sync, {
		rate = 1,
		burst = 30,
		always = true,
		args = { Check.number(0, 2 ^ 32, true), Check.string(200) },
	}, onReply)
	Net.open()
end

function Session.add(plr: Player)
	links[plr] = {
		key = plr.UserId % 2 ^ 32,
		seen = os.clock() + Config.joinGrace - Config.pingTimeout,
		sent = 0,
		waiting = {},
	}
end

function Session.has(plr: Player): boolean
	return links[plr] ~= nil
end

function Session.remove(plr: Player)
	links[plr] = nil
end

function Session.step(now: number)
	for plr, s in links do
		if now - s.sent >= Config.pingEvery and #s.waiting < 25 then
			local token = rng:NextInteger(1, 2 ^ 31 - 1)
			s.sent = now
			s.key = Mix(s.key, token)
			table.insert(s.waiting, s.key)
			Net.sync:FireClient(plr, token)
		end
		if now - s.seen > Config.pingTimeout then
			s.seen = now
			Flags.add(plr, "timeout")
		end
	end
end

return Session
