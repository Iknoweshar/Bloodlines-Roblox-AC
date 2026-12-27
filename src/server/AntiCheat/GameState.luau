local Players = game:GetService("Players")

local Flags = require(script.Parent.Flags)

local GameState = {}

local machines = {}
local watched: { [Player]: { RBXScriptConnection } } = {}

export type Rule = { to: { string }, after: number? }

function GameState.machine(first: string, rules: { [string]: Rule })
	local states: { [Player]: { name: string, at: number } } = {}
	local machine = {}
	table.insert(machines, states)

	function machine.get(plr: Player): string
		local s = states[plr]
		return if s then s.name else first
	end

	function machine.is(...: string): (Player) -> boolean
		local names = { ... }
		return function(plr)
			return table.find(names, machine.get(plr)) ~= nil
		end
	end

	function machine.set(plr: Player, name: string)
		states[plr] = { name = name, at = os.clock() }
	end

	function machine.try(plr: Player, name: string): boolean
		local now = machine.get(plr)
		if now == name then
			return false
		end
		local rule = rules[now]
		if not rule or not table.find(rule.to, name) then
			Flags.add(plr, "transition", now .. " to " .. name)
			return false
		end
		local s = states[plr]
		if rule.after and s then
			local spent = os.clock() - s.at
			if spent < rule.after then
				if spent < rule.after * 0.8 then
					Flags.add(plr, "transition", string.format("%s after %.1fs", now, spent))
				end
				return false
			end
		end
		machine.set(plr, name)
		return true
	end

	return machine
end

function GameState.watch(plr: Player, value: any, perMinute: number)
	local last = value.Value
	local room = perMinute
	local t = os.clock()
	local list = watched[plr]
	if not list then
		list = {}
		watched[plr] = list
	end
	table.insert(list, value.Changed:Connect(function(new)
		local now = os.clock()
		room = math.min(perMinute, room + (now - t) * perMinute / 60)
		t = now
		local gain = new - last
		if gain ~= gain then
			Flags.add(plr, "stat", value.Name .. " isn't a number")
			return
		end
		last = new
		if gain <= 0 then
			return
		end
		room -= gain
		if room < 0 then
			room = 0
			Flags.add(plr, "stat", string.format("%s +%s", value.Name, tostring(gain)))
		end
	end))
end

Players.PlayerRemoving:Connect(function(plr)
	for _, states in machines do
		states[plr] = nil
	end
	for _, conn in watched[plr] or {} do
		conn:Disconnect()
	end
	watched[plr] = nil
end)

return GameState
