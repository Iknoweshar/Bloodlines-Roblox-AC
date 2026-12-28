local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local AntiCheat = require(ServerScriptService.Server.AntiCheat)
local Config = require(ServerScriptService.Server.AntiCheat.Config)
Config.mode = "log"

local AWAY = CFrame.new(0, -300, 0)
local check = AntiCheat.check

local function remote(name)
	local r = Instance.new("RemoteEvent")
	r.Name = name
	r.Parent = ReplicatedStorage
	return r
end

local control = remote("SelfTest")
local guarded = remote("SelfTestGuarded")
local far = remote("SelfTestFar")
local swing = remote("SelfTestSwing")
local shoot = remote("SelfTestShoot")

local function held(plr)
	return plr.Character:FindFirstChildOfClass("Tool")
end

AntiCheat.weapon("SelfTestSword", { kind = "melee", damage = 10, range = 8, cooldown = 0.5 })
AntiCheat.weapon("SelfTestGun", { kind = "gun", damage = 10, range = 200, cooldown = 0.2 })
AntiCheat.guard(guarded, { rate = 5, args = { check.number(0, 10) } }, function() end)
AntiCheat.guard(far, {
	args = {},
	range = 20,
	near = function()
		return Vector3.new(0, 500, 0)
	end,
}, function() end)
AntiCheat.guard(swing, { rate = 30, args = {} }, function(plr)
	AntiCheat.attack(plr, held(plr))
end)
AntiCheat.guard(shoot, { rate = 30, args = { check.vector(), check.direction } }, function(plr, from, dir)
	AntiCheat.attack(plr, held(plr), from, dir)
end)

local function part(name, size, parent, class)
	local p = Instance.new(class or "Part")
	p.Name = name
	p.Size = size
	p.Anchored = true
	p.CFrame = AWAY
	p.Parent = parent
	return p
end

local lift = part("Lift", Vector3.new(14, 1, 14), workspace)
local seat = part("Chair", Vector3.new(2, 1, 2), workspace, "Seat")
local deck = part("Deck", Vector3.new(14, 1, 14), workspace)
local stool = part("Stool", Vector3.new(2, 1, 2), workspace, "Seat")

local dummy = Instance.new("Model")
dummy.Name = "Dummy"
local body = part("HumanoidRootPart", Vector3.new(2, 5, 1), dummy)
body.CanCollide = false
dummy.PrimaryPart = body
local dummyHum = Instance.new("Humanoid")
dummyHum.RequiresNeck = false
dummyHum.MaxHealth = 1000
dummyHum.Health = 1000
dummyHum.Parent = dummy
dummy.Parent = workspace
CollectionService:AddTag(dummy, "AntiCheatTarget")

local seen = {}
local session = {}
AntiCheat.onFlag(function(_, reason, info)
	if reason == "banme" or reason == "timeout" then
		table.insert(session, reason .. " " .. tostring(info))
		return
	end
	seen[reason] = (seen[reason] or 0) + 1
end)

local function moveAway(_, char)
	char:PivotTo(char:GetPivot() + Vector3.new(0, 0, 100))
end

local function raise(_, _, root)
	local from = CFrame.new(root.Position.X, -0.45, root.Position.Z)
	local began = os.clock()
	local t = 0
	while t < 9 do
		local up = if t < 4 then t / 4 elseif t < 5 then 1 else (9 - t) / 4
		lift.CFrame = from + Vector3.new(0, 16 * up, 0)
		RunService.Heartbeat:Wait()
		t = os.clock() - began
	end
	lift.CFrame = AWAY
end

local function sitDown(_, _, root, hum)
	seat.CFrame = root.CFrame * CFrame.new(0, -2.5, -6)
	seat:Sit(hum)
	task.wait(3)
	local weld = seat:FindFirstChild("SeatWeld")
	if weld then
		weld:Destroy()
	end
	hum.Sit = false
	task.wait(0.5)
	seat.CFrame = AWAY
end

local function sitLoose(plr, _, root, hum)
	stool.CFrame = root.CFrame * CFrame.new(0, -2, -5)
	stool.Anchored = false
	stool:Sit(hum)
	stool:SetNetworkOwner(plr)
	task.wait(6)
	hum.Sit = false
	task.wait(0.5)
	stool.Anchored = true
	stool.CFrame = AWAY
end

local function onDeck(plr, _, root)
	deck.CFrame = CFrame.new(root.Position + Vector3.new(0, 60, 0))
	AntiCheat.teleport(plr, deck.CFrame + Vector3.new(0, 4, 0))
	task.wait(6)
	deck.CFrame = AWAY
end

local function dash(_, _, root)
	for _ = 1, 3 do
		root.AssemblyLinearVelocity = Vector3.new(0, 0, 60)
		task.wait(2)
	end
end

local function throw(_, _, root)
	for _ = 1, 3 do
		root.AssemblyLinearVelocity = Vector3.new(0, 70, 40)
		task.wait(3)
	end
end

local function step(plr, _, root)
	AntiCheat.teleport(plr, root.CFrame + Vector3.new(0, 0, 30))
end

local function respawn(plr)
	plr:LoadCharacterAsync()
end

local cases = {
	{ name = "walking and jumping", clean = 12 },
	{ name = "server teleport", clean = 4, server = moveAway },
	{ name = "riding a lift", clean = 11, server = raise },
	{ name = "sitting and standing up", clean = 6, server = sitDown },
	{ name = "server dash", clean = 8, server = dash },
	{ name = "thrown up by the server", clean = 11, server = throw },

	{ name = "faster walkspeed", flag = "speed" },
	{ name = "moving too fast", flag = "speed" },
	{ name = "teleport", flag = "teleport" },
	{ name = "fly", flag = "fly" },
	{ name = "noclip", flag = "noclip", wall = 4 },
	{ name = "walking through a wall", flag = "noclip", wall = 4 },
	{ name = "spin", flag = "spin" },
	{ name = "shaking", flag = "speed" },
	{ name = "tweening a little too fast", flag = "speed", wait = 18 },
	{ name = "hovering low with dips", flag = "fly", wait = 14 },
	{ name = "hovering just off the floor", flag = "fly" },
	{ name = "running on after a dash", flag = "speed", server = dash },
	{ name = "floating over a gap", flag = "fly", server = onDeck },
	{ name = "dropping down instantly", flag = "teleport", server = onDeck },
	{ name = "flying a loose chair", flag = "vehicle", server = sitLoose },

	{ name = "local walkspeed, standing still", flag = "altered" },
	{ name = "local body mover", flag = "mover" },
	{ name = "bigger tool handle", flag = "resized", tool = "SelfTestSword" },
	{ name = "faking aim data", flag = "forged" },

	{ name = "hit in range", damage = true, ahead = 5 },
	{ name = "hit from far away", damage = false, ahead = 40 },
	{ name = "teleport, hit, teleport back", damage = false, ahead = 40 },
	{ name = "shooting", damage = true, side = 20, tool = "SelfTestGun" },
	{ name = "shooting through a wall", damage = false, side = 20, wall = 4, tool = "SelfTestGun" },

	{ name = "shooting past the range", damage = false, side = 320, tool = "SelfTestGun" },

	{ name = "bad arguments", flag = "badargs" },
	{ name = "remote from too far away", flag = "reach" },
	{ name = "remote flood", flag = "remote" },
	{ name = "trap remote", flag = "trap" },

	{ name = "respawning", clean = 8, server = respawn },
	{ name = "flying gets pulled back", client = "fly", pulled = true },
	{ name = "ignoring the pull back", pulled = true, camp = true },
	{ name = "blinking away for a frame", pulled = true, camp = true },
	{ name = "leaving during a teleport", pulled = true, camp = true, server = step },
}

local tools = {}

local function list()
	local out = {}
	for reason, n in seen do
		table.insert(out, reason .. " x" .. n)
	end
	return if #out > 0 then table.concat(out, ", ") else "nothing"
end

local function flight(plr, floor)
	local up = 0
	for _ = 1, 50 do
		local pos = AntiCheat.position(plr)
		if pos and pos.Y > floor + 8 then
			up += 1
		end
		task.wait(0.1)
	end
	return up <= 15, string.format("stayed up for %.1fs", up / 10)
end

local function camping(root, start)
	local there = 0
	local stop = os.clock() + 6
	while os.clock() < stop do
		local dt = RunService.Heartbeat:Wait()
		if (root.Position - start).Magnitude > 100 then
			there += dt
		end
	end
	return there <= 0.6, string.format("stayed there for %.1fs", there)
end

local function run(plr, case)
	local char = plr.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not root or not hum then
		return false, "no character"
	end
	if case.tool and tools[case.tool] then
		hum:EquipTool(tools[case.tool])
	end
	local wall = if case.wall then part("Wall", Vector3.new(1, 40, 60), workspace) else nil
	if wall then
		wall.CFrame = CFrame.new(root.Position + Vector3.new(case.wall, 0, 0))
	end
	if case.ahead then
		dummy:PivotTo(CFrame.new(root.Position + root.CFrame.LookVector * case.ahead))
	elseif case.side then
		dummy:PivotTo(CFrame.new(root.Position + Vector3.new(case.side, 0, 0)))
	end
	task.wait(0.5)

	table.clear(seen)
	dummyHum.Health = 1000
	if case.pulled then
		Config.mode = "restrict"
	end
	local floor, start = root.Position.Y, root.Position
	control:FireClient(plr, case.client or case.name)
	if case.server then
		task.spawn(case.server, plr, char, root, hum)
	end
	if case.camp then
		return camping(root, start)
	elseif case.pulled then
		return flight(plr, floor)
	end

	local stop = os.clock() + (case.clean or case.wait or if case.flag then 10 else 4)
	repeat
		task.wait(0.1)
	until os.clock() > stop or (case.flag and seen[case.flag])

	if wall then
		wall:Destroy()
	end
	dummy:PivotTo(AWAY)
	if case.clean then
		return next(seen) == nil, "flagged " .. list()
	elseif case.flag then
		return seen[case.flag] ~= nil, "expected " .. case.flag .. ", got " .. list()
	end
	local hurt = dummyHum.Health < 1000
	return hurt == case.damage, if hurt then "damage went through" else "no damage"
end

local plr = Players:GetPlayers()[1] or Players.PlayerAdded:Wait()
local char = plr.Character or plr.CharacterAdded:Wait()
for _, name in { "SelfTestGun", "SelfTestSword" } do
	local tool = Instance.new("Tool")
	tool.Name = name
	local handle = part("Handle", Vector3.new(1, 1, 1), tool)
	handle.Anchored = false
	handle.CanCollide = false
	handle.Massless = true
	tool.RequiresHandle = true
	tool.Parent = plr:WaitForChild("Backpack")
	tools[name] = tool
end
task.wait(6)
char:WaitForChild("Humanoid"):EquipTool(tools.SelfTestSword)
task.wait(1)

print("[SelfTest] starting, takes about seven minutes, don't touch the controls")
local passed = 0
for _, case in cases do
	local ok, why = run(plr, case)
	if ok then
		passed += 1
		print("[SelfTest] PASS " .. case.name)
	else
		warn("[SelfTest] FAIL " .. case.name .. ": " .. why)
	end
	task.wait(4)
end
if #session == 0 then
	passed += 1
	print("[SelfTest] PASS BanMe stays quiet on a normal client")
else
	warn("[SelfTest] FAIL BanMe flagged a normal client: " .. table.concat(session, ", "))
end
print(string.format("[SelfTest] %d of %d passed", passed, #cases + 1))
