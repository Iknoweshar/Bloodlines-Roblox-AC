local Players = game:GetService("Players")

local Aim = require(script.Parent.Aim)
local Check = require(script.Parent.Check)
local Config = require(script.Parent.Config)
local Flags = require(script.Parent.Flags)
local Guard = require(script.Parent.Guard)
local Net = require(script.Parent.Net)
local Types = require(script.Parent.Types)

type Ask = {
	token: number,
	sent: { [number]: { at: number, count: number } },
	at: number,
	alive: number,
	waiting: boolean,
	next: number,
	missed: number,
}

local BanMe = {}
local asks: { [Player]: Ask } = {}
local rng = Random.new()

local function onReply(plr: Player, token: number, count: number)
	local a = asks[plr]
	local ask = a and a.sent[token]
	local most = if ask then ask.count + (os.clock() - ask.at) * 12 + 40 else 0
	if not a or not ask or count < ask.count or count > most then
		Flags.add(plr, "banme", "wrong reply", 0.4)
		return
	end
	a.sent[token] = nil
	if token == a.token then
		a.waiting = false
		a.missed = 0
	end
end

function BanMe.step(plr: Player, s: Types.Body, now: number)
	local a = asks[plr]
	if not a then
		a = {
			token = 0,
			sent = {},
			at = now,
			alive = 0,
			waiting = false,
			next = now + rng:NextNumber(5, 15),
			missed = 0,
		}
		asks[plr] = a
	end

	if a.waiting then
		local waited = now - a.at
		if waited < Config.banMeTimeout then
			return
		end
		local heard = Aim.alive(plr) - a.alive
		if heard < Config.banMeTimeout - 2 then
			if waited < Config.banMeTimeout * 4 then
				return
			elseif heard < 3 then
				a.waiting = false
				return
			end
		end
		a.waiting = false
		a.missed += 1
		if a.missed >= Config.banMeMisses then
			a.missed = 0
			Flags.add(plr, "banme", "calls blocked")
		end
	elseif now >= a.next and s.hum.Health > 0 and Aim.steady(plr, now) > 2 then
		a.token = rng:NextInteger(1, 2 ^ 31 - 1)
		a.sent[a.token] = { at = now, count = Aim.count(plr) }
		a.at = now
		a.alive = Aim.alive(plr)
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
		args = { Check.number(1, 2 ^ 31, true), Check.number(0, 2 ^ 31, true) },
	}, onReply)
end

Players.PlayerRemoving:Connect(function(plr)
	asks[plr] = nil
end)

return BanMe
