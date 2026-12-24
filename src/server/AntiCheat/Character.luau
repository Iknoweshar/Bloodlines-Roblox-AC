local Config = require(script.Parent.Config)
local Flags = require(script.Parent.Flags)
local Surroundings = require(script.Parent.Surroundings)
local Types = require(script.Parent.Types)

type Body = Types.Body

local State = Enum.HumanoidStateType

local Character = {}

local function show(s: Body, target: Instance, name: string, value: any)
	if s.shown[name] ~= value then
		s.shown[name] = value
		target:SetAttribute(name, value)
	end
end

function Character.publish(s: Body)
	show(s, s.hum, "ws", s.hum.WalkSpeed)
	show(s, s.hum, "jp", s.hum.JumpPower)
	show(s, s.hum, "jh", s.hum.JumpHeight)
	show(s, s.root, "size", s.root.Size)
	show(s, s.root, "anchored", s.root.Anchored)
end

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
	s.gone = s.gone or now
	return true, s.char.Parent ~= nil and now - s.gone > 3
end

local function spoofed(s: Body): string?
	local state = s.hum:GetState()
	if state == State.StrafingNoPhysics then
		return "no physics state"
	end
	if state == State.Seated and not s.hum.SeatPart then
		return "seated without a seat"
	end
	if state == State.Swimming and not Surroundings.water(s.root.Position) then
		return "swimming without water"
	end
	if state == State.Climbing and not Surroundings.wall(s, s.root.Position) then
		return "climbing nothing"
	end
	return nil
end

function Character.step(s: Body, now: number)
	s.stacked = if s.tools > 1 then s.stacked + 1 else 0
	if s.stacked >= 3 then
		s.stacked = 0
		s.hum:UnequipTools()
		Flags.add(s.plr, "tools", s.tools .. " equipped")
	end

	local pos = s.root.Position
	if s.hum.Health <= 0 then
		if not s.died then
			s.died = now
			s.diedAt = pos
		elseif s.diedAt and now >= s.exempt then
			local gap = pos - s.diedAt
			if Vector3.new(gap.X, 0, gap.Z).Magnitude > 60 then
				s.diedAt = nil
				Flags.add(s.plr, "undead", "moved after death", 0.5)
			end
		end
		return
	end
	s.died = nil

	if now < s.exempt then
		s.odd = 0
		return
	end
	local why = spoofed(s)
	s.odd = if why then s.odd + 1 else 0
	if s.odd >= 10 then
		s.odd = 0
		Flags.add(s.plr, "humanoid", why)
	end
end

return Character
