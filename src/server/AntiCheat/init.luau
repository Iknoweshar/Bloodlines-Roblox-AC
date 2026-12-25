local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Aim = require(script.Aim)
local Audit = require(script.Audit)
local Automation = require(script.Automation)
local BanMe = require(script.BanMe)
local Character = require(script.Character)
local Check = require(script.Check)
local Combat = require(script.Combat)
local Config = require(script.Config)
local Flags = require(script.Flags)
local GameState = require(script.GameState)
local Guard = require(script.Guard)
local History = require(script.History)
local Movement = require(script.Movement)
local Net = require(script.Net)
local Types = require(script.Types)

type Body = Types.Body

local AntiCheat = {
	ammo = Combat.ammo,
	attack = Combat.attack,
	canHit = Combat.canHit,
	canUse = Combat.canUse,
	check = Check,
	flag = Flags.add,
	guard = Guard.connect,
	machine = GameState.machine,
	onFlag = Flags.listen,
	react = Automation.react,
	reload = Combat.reload,
	report = Flags.report,
	restricted = Flags.restricted,
	score = Flags.get,
	setEnemy = Aim.setEnemy,
	shoot = Aim.shoot,
	unguarded = Audit.unguarded,
	watchStat = GameState.watch,
	weapon = Combat.weapon,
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
	if table.find(order, plr) then
		return
	end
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

	local ping = plr:GetNetworkPing()
	local reason, info = Movement.step(s, now, ping)
	if reason then
		local victim = reason ~= "spin" and reason ~= "fling" and reason ~= "badpos" and Movement.disturbed(s, bodies, now)
		if not victim then
			Flags.add(plr, reason, info, if ping > Config.highPing then Config.highPingScale else 1)
			if Config.mode ~= "log" and reason ~= "wallhang" then
				Movement.offence(s, now)
			end
		end
	end
	if bodies[plr] ~= s then
		return
	end
	Character.step(s, now)
	BanMe.step(plr, s, now)

	local quiet = now - math.max(s.born, Aim.lastSeen(plr))
	if quiet < 1 then
		s.moved = 0
	elseif quiet > Config.silentTime and s.moved > Config.silentStudsMoved then
		s.moved = 0
		s.born = now
		Flags.add(plr, "timeout")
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

function AntiCheat.boost(plr: Player, opts: { speed: number?, studs: number?, up: number?, seconds: number? })
	local s = bodies[plr]
	if s then
		Movement.boost(s, os.clock(), opts)
	end
end

function AntiCheat.teleport(plr: Player, cf: CFrame)
	local s = bodies[plr]
	if s then
		Movement.teleport(s, cf, os.clock(), plr:GetNetworkPing())
	end
end

function AntiCheat.position(plr: Player): Vector3?
	local s = bodies[plr]
	return s and Movement.verify(s, os.clock())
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
	Combat.start(bodies)
	BanMe.start()
	Guard.position = AntiCheat.position
	Flags.snapshot = function(plr)
		local s = bodies[plr]
		if not s then
			return nil
		end
		return { position = s.last, speed = s.speed, health = s.hum.Health, ping = plr:GetNetworkPing() }
	end
	Net.open(function(plr, name)
		Flags.add(plr, "trap", name)
	end)

	Players.PlayerAdded:Connect(onPlayer)
	Players.PlayerRemoving:Connect(onLeave)
	for _, plr in Players:GetPlayers() do
		onPlayer(plr)
	end
	game:BindToClose(History.flush)

	task.delay(5, Audit.run)

	RunService.Heartbeat:Connect(function(dt)
		local now = os.clock()
		if dt > Config.hitch then
			for _, s in bodies do
				Movement.allow(s, now, 0.5)
			end
		end
		pump(now, dt)
	end)
end

return AntiCheat
