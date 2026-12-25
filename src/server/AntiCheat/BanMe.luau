local Players = game:GetService("Players")

local Aim = require(script.Parent.Aim)
local Check = require(script.Parent.Check)
local Config = require(script.Parent.Config)
local Flags = require(script.Parent.Flags)
local Guard = require(script.Parent.Guard)
local Net = require(script.Parent.Net)
local Types = require(script.Parent.Types)

type Ask = { token: number, sent: { [number]: boolean }, hinted: number, at: number, waiting: boolean, next: number, missed: number }

local names = { "hooked function", "locked metatable changed", "redirected raycast" }

local BanMe = {}
local asks: { [Player]: Ask } = {}
local rng = Random.new()

local function onReply(plr: Player, token: number, found: number)
	local a = asks[plr]
	if not a or a.sent[token] == nil then
		Flags.add(plr, "banme", "wrong reply", 0.4)
		return
	end
	if not a.sent[token] then
		return
	end
	a.sent[token] = false
	if token == a.token then
		a.waiting = false
		a.missed = 0
	end

	local now = os.clock()
	if found == 0 or now - a.hinted < Config.hintEvery then
		return
	end
	a.hinted = now
	local seen = {}
	for i, name in names do
		if bit32.btest(found, bit32.lshift(1, i - 1)) then
			table.insert(seen, name)
		end
	end
	Flags.add(plr, "tampered", table.concat(seen, ", "))
end

function BanMe.step(plr: Player, s: Types.Body, now: number)
	local a = asks[plr]
	if not a then
		a = { token = 0, sent = {}, hinted = -1e3, at = now, waiting = false, next = now + rng:NextNumber(5, 15), missed = 0 }
		asks[plr] = a
	end

	if a.waiting then
		local waited = now - a.at
		if waited < Config.banMeTimeout then
			return
		end
		if s.born > a.at or Aim.steady(plr, now) < Config.banMeTimeout - 2 then
			if waited > Config.banMeTimeout * 4 then
				a.waiting = false
			end
			return
		end
		a.waiting = false
		a.missed += 1
		if a.missed >= Config.banMeMisses then
			a.missed = 0
			Flags.add(plr, "banme", "calls blocked")
		end
	elseif now >= a.next and s.hum.Health > 0 and Aim.steady(plr, now) > 2 then
		a.token = rng:NextInteger(1, 2 ^ 31 - 1)
		a.sent[a.token] = true
		a.at = now
		a.waiting = true
		a.next = now + rng:NextNumber(Config.banMeEvery * 0.6, Config.banMeEvery * 1.4)
		Net.banMe:FireClient(plr, a.token)
	end
end

function BanMe.start()
	Guard.connect(Net.banMe, {
		rate = 1,
		burst = 5,
		always = true,
		args = { Check.number(1, 2 ^ 31, true), Check.number(0, 7, true) },
	}, onReply)
end

Players.PlayerRemoving:Connect(function(plr)
	asks[plr] = nil
end)

return BanMe
