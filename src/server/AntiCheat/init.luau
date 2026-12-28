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
local Crowd = require(script.Crowd)
local Flags = require(script.Flags)
local Forces = require(script.Forces)
local GameState = require(script.GameState)
local Guard = require(script.Guard)
local History = require(script.History)
local Movement = require(script.Movement)
local Net = require(script.Net)
local Surroundings = require(script.Surroundings)
local Types = require(script.Types)
local World = require(script.World)

type Body = Types.Body

local AntiCheat = {
	ammo = Combat.ammo,
	attack = Combat.attack,
	canHit = Combat.canHit,
	canUse = Combat.canUse,
	check = Check,
	click = World.click,
	flag = Flags.add,
	guard = Guard.connect,
	ignore = Surroundings.ignore,
	machine = GameState.machine,
	onFlag = Flags.listen,
	prompt = World.prompt,
	react = Automation.react,
	reload = Combat.reload,
	report = Flags.report,
	restricted = Flags.restricted,
	score = Flags.get,
	setEnemy = Aim.setEnemy,
	shoot = Aim.shoot,
	touch = World.touch,
	unguarded = Audit.unguarded,
	watchStat = GameState.watch,
	weapon = Combat.weapon,
}

local bodies: { [Player]: Body } = {}
local records: { [Player]: Types.Record } = {}
local order: { Player } = {}
local cursor = 0
local owed = 0
local sampledAt = 0
local errorAt = -math.huge
local started = false
local warned = false

local function drop(plr: Player, char: Model?)
	local s = bodies[plr]
	if s and (not char or s.char == char) then
		Character.stop(s)
		records[plr] = Movement.record(s)
		bodies[plr] = nil
	end
end

local function current(plr: Player, char: Model): boolean
	return plr.Parent == Players and plr.Character == char
end

local function onCharacter(plr: Player, char: Model)
	drop(plr)
	local root = char:WaitForChild("HumanoidRootPart", 30) :: BasePart?
	local hum = char:WaitForChild("Humanoid", 30) :: Humanoid?
	if not root or not hum then
		return
	end
	while current(plr, char) and not char:IsDescendantOf(workspace) do
		char.AncestryChanged:Wait()
	end
	task.wait()
	if not current(plr, char) or not root.Parent then
		return
	end

	drop(plr)
	local s = Movement.new(plr, char, root, hum, os.clock(), records[plr])
	bodies[plr] = s
	Combat.respawned(plr)
	Character.watch(s)
	Forces.watch(s)
	Movement.watch(s)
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
	records[plr] = nil
	local at = table.find(order, plr)
	if at then
		table.remove(order, at)
	end
	History.leave(plr, Flags.clear(plr))
end

local function step(plr: Player, now: number, rush: boolean?)
	local s = bodies[plr]
	if not s then
		return
	end
	local broken, stuck = Character.broken(s, now)
	if broken then
		if stuck then
			drop(plr)
			Flags.add(plr, "body")
			if Config.mode ~= "log" then
				task.spawn(plr.LoadCharacterAsync, plr)
			end
		end
		return
	end

	local ping = plr:GetNetworkPing()
	local reason, info, scale = Movement.step(s, now, ping, rush)
	if reason then
		local shaken = reason == "spin" or reason == "fling" or reason == "badpos"
		if shaken or not Movement.disturbed(s, now) then
			Flags.add(plr, reason, info, scale)
			if scale == 1 and Movement.corrects() then
				Movement.offence(s, now)
			end
		end
	end
	if bodies[plr] ~= s then
		return
	end
	Character.step(s)
	BanMe.step(plr, s, now)

	local quiet = now - math.max(s.mutedAt, Aim.lastSeen(plr))
	if quiet < 1 then
		s.moved = 0
	elseif quiet > Config.silentTime and s.moved > Config.silentStudsMoved then
		s.moved = 0
		s.mutedAt = now
		if Aim.heard() then
			Flags.add(plr, "timeout")
		elseif not warned then
			warned = true
			warn("[AC] no player has sent any aim data yet, is the client half installed?")
		end
	end
end

local function guarded(fn: (Player, number) -> (), plr: Player, now: number)
	local ok, err = pcall(fn, plr, now)
	if not ok and now - errorAt > 10 then
		errorAt = now
		warn("[AC] " .. tostring(err))
	end
end

local function sample(plr: Player, now: number)
	local s = bodies[plr]
	if s then
		Movement.sample(s, now, Aim.lastSeen(plr))
	end
end

local function glance(plr: Player, now: number)
	local s = bodies[plr]
	if s and Movement.glance(s, now) then
		step(plr, now, true)
	end
end

local function pump(now: number, dt: number)
	for _, plr in order do
		guarded(glance, plr, now)
	end
	if now - sampledAt > Config.sampleEvery - 0.01 then
		sampledAt = now
		for _, plr in order do
			guarded(sample, plr, now)
		end
	end
	owed = math.min(owed + #order * dt / Config.tick, #order)
	while owed >= 1 and #order > 0 do
		owed -= 1
		cursor = cursor % #order + 1
		guarded(step, order[cursor], now)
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
	Flags.start()
	Crowd.start(bodies)
	Aim.start(bodies)
	Combat.start(bodies)
	BanMe.start()
	Guard.position = function(plr)
		local s = bodies[plr]
		return AntiCheat.position(plr), s and s.last
	end
	Flags.snapshot = function(plr): any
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
	game:BindToClose(function()
		for _, plr in table.clone(order) do
			onLeave(plr)
		end
		History.flush()
	end)

	task.delay(5, Audit.run)

	workspace.ChildAdded:Connect(function(v)
		if v:IsA("Explosion") then
			Movement.blast(bodies, v, os.clock())
		end
	end)
	RunService.PostSimulation:Connect(function(dt)
		pump(os.clock(), dt)
	end)
end

return AntiCheat
