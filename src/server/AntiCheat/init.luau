local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Aim = require(script.Aim)
local Character = require(script.Character)
local Check = require(script.Check)
local Combat = require(script.Combat)
local Config = require(script.Config)
local Flags = require(script.Flags)
local GameState = require(script.GameState)
local Guard = require(script.Guard)
local History = require(script.History)
local Movement = require(script.Movement)
local Session = require(script.Session)
local Types = require(script.Types)

type Body = Types.Body

local AntiCheat = {
	check = Check,
	flag = Flags.add,
	guard = Guard,
	machine = GameState.machine,
	onFlag = Flags.listen,
	report = Flags.report,
	restricted = Flags.restricted,
	score = Flags.get,
	setEnemy = Aim.setEnemy,
	shoot = Aim.shoot,
	watchStat = GameState.watch,
}

local bodies: { [Player]: Body } = {}
local order: { Player } = {}
local cursor = 0
local owed = 0
local errorAt = -math.huge
local started = false

local function drop(plr: Player, char: Model?)
	local s = bodies[plr]
	if s and (not char or s.char == char) then
		Character.stop(s)
		bodies[plr] = nil
	end
end

local function onCharacter(plr: Player, char: Model)
	drop(plr)
	local root = char:WaitForChild("HumanoidRootPart", 10) :: BasePart?
	local hum = char:WaitForChild("Humanoid", 10) :: Humanoid?
	if root and hum and plr.Parent == Players and plr.Character == char then
		drop(plr)
		local s = Movement.new(plr, char, root, hum, os.clock())
		bodies[plr] = s
		Character.watch(s)
	end
end

local function onPlayer(plr: Player)
	if Session.has(plr) then
		return
	end
	Session.add(plr)
	table.insert(order, plr)

	plr.CharacterAdded:Connect(function(char)
		onCharacter(plr, char)
	end)
	plr.CharacterRemoving:Connect(function(char)
		drop(plr, char)
	end)
	if plr.Character then
		task.spawn(onCharacter, plr, plr.Character)
	end
	task.spawn(function()
		local long = History.load(plr)
		if plr.Parent == Players then
			Flags.restore(plr, long)
		end
	end)
end

local function onLeave(plr: Player)
	drop(plr)
	Session.remove(plr)
	local at = table.find(order, plr)
	if at then
		table.remove(order, at)
	end
	History.leave(plr, Flags.clear(plr))
end

local function step(plr: Player, now: number)
	local s = bodies[plr]
	if not s then
		return
	end
	local broken, stuck = Character.broken(s, now)
	if broken then
		if stuck then
			drop(plr)
			Flags.add(plr, "body")
			task.spawn(plr.LoadCharacter, plr)
		end
		return
	end

	Character.publish(s)
	local ping = plr:GetNetworkPing()
	local reason, info = Movement.step(s, now, ping)
	if reason then
		local victim = reason ~= "spin" and reason ~= "fling" and reason ~= "badpos" and Movement.disturbed(s, bodies, now)
		if not victim then
			Flags.add(plr, reason, info, if ping > Config.highPing then Config.highPingScale else 1)
		end
	end
	if bodies[plr] == s then
		Character.step(s, now)
	end
end

local function pump(now: number, dt: number)
	owed = math.min(owed + #order * dt / Config.tick, #order)
	while owed >= 1 and #order > 0 do
		owed -= 1
		cursor = cursor % #order + 1
		local ok, err = pcall(step, order[cursor], now)
		if not ok and now - errorAt > 10 then
			errorAt = now
			warn("[AC] " .. tostring(err))
		end
	end
end

function AntiCheat.allow(plr: Player, seconds: number)
	local s = bodies[plr]
	if s then
		Movement.allow(s, os.clock(), seconds)
	end
end

function AntiCheat.teleport(plr: Player, cf: CFrame)
	local s = bodies[plr]
	if s then
		Movement.allow(s, os.clock(), 1 + math.min(plr:GetNetworkPing() * 2, 1))
		s.char:PivotTo(cf)
	end
end

function AntiCheat.canHit(plr: Player, target: Model, range: number): boolean
	return Combat.canHit(bodies, plr, target, range)
end

function AntiCheat.canUse(plr: Player, tool: Tool, cooldown: number): boolean
	return Combat.canUse(bodies, plr, tool, cooldown)
end

function AntiCheat.own(object: Instance)
	local parts = object:GetDescendants()
	table.insert(parts, object)
	for _, part in parts do
		if part:IsA("BasePart") and part:CanSetNetworkOwnership() then
			part:SetNetworkOwner(nil)
		end
	end
end

function AntiCheat.start()
	if started then
		return
	end
	started = true
	Aim.start(bodies)
	Session.start()

	Players.PlayerAdded:Connect(onPlayer)
	Players.PlayerRemoving:Connect(onLeave)
	for _, plr in Players:GetPlayers() do
		onPlayer(plr)
	end
	game:BindToClose(History.flush)

	local second = 0
	RunService.Heartbeat:Connect(function(dt)
		local now = os.clock()
		if dt > Config.hitch then
			for _, s in bodies do
				Movement.allow(s, now, 0.5)
			end
		end
		pump(now, dt)

		second += dt
		if second >= 1 then
			second = 0
			workspace:SetAttribute("g", workspace.Gravity)
			Session.step(now)
		end
	end)
end

return AntiCheat
