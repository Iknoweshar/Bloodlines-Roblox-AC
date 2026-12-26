local Config = require(script.Parent.Config)
local Flags = require(script.Parent.Flags)
local Types = require(script.Parent.Types)

type Body = Types.Body

local Character = {}

function Character.watch(s: Body)
	for _, v in s.char:GetChildren() do
		if v:IsA("Tool") then
			s.tools += 1
		end
	end
	table.insert(s.conns, s.char.ChildAdded:Connect(function(v)
		if not v:IsA("Tool") then
			return
		end
		s.tools += 1
		local now = os.clock()
		s.equipped[v] = now
		if now - s.equipAt > Config.equipWindow then
			s.equipAt = now
			s.equips = 0
		end
		s.equips += 1
		if s.equips > Config.equipLimit then
			s.equips = 0
			Flags.add(s.plr, "toolspam", Config.equipLimit .. " equips")
		end
	end))
	table.insert(s.conns, s.char.ChildRemoved:Connect(function(v)
		if v:IsA("Tool") then
			s.tools -= 1
			s.equipped[v] = nil
		end
	end))
end

function Character.stop(s: Body)
	for _, conn in s.conns do
		conn:Disconnect()
	end
	table.clear(s.conns)
end

function Character.broken(s: Body, now: number): (boolean, boolean)
	if s.root.Parent and s.hum.Parent then
		s.gone = nil
		return false, false
	end
	if s.hum.Health <= 0 then
		return true, false
	end
	local since = s.gone or now
	s.gone = since
	return true, s.char.Parent ~= nil and now - since > 3
end

function Character.step(s: Body)
	s.stacked = if s.tools > 1 then s.stacked + 1 else 0
	if s.stacked >= 3 then
		s.stacked = 0
		if Config.mode ~= "log" then
			s.hum:UnequipTools()
		end
		Flags.add(s.plr, "tools", s.tools .. " equipped")
	end
end

return Character
