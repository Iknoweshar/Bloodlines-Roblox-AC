local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local AntiCheat = require(ServerScriptService.Server.AntiCheat)
local Config = require(ServerScriptService.Server.AntiCheat.Config)
Config.mode = "log"

local function remote(name)
	local r = Instance.new("RemoteEvent")
	r.Name = name
	r.Parent = ReplicatedStorage
	return r
end

local control = remote("SelfTest")
local guarded = remote("SelfTestGuarded")
local swing = remote("SelfTestSwing")

AntiCheat.guard(guarded, { rate = 5, args = { AntiCheat.check.number(0, 10) } }, function() end)
AntiCheat.weapon("SelfTestSword", { kind = "melee", damage = 10, range = 8, cooldown = 0.5 })
AntiCheat.guard(swing, { rate = 30, args = {} }, function(plr)
	AntiCheat.attack(plr, plr.Character:FindFirstChildOfClass("Tool"))
end)

local function part(name, size, parent)
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.Anchored = true
	p.Position = Vector3.new(0, -300, 0)
	p.Parent = parent
	return p
end

local wall = part("Wall", Vector3.new(1, 40, 60), workspace)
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
local tamper = {}
AntiCheat.onFlag(function(_, reason, info)
	if reason == "banme" or reason == "tampered" then
		table.insert(tamper, reason .. " " .. tostring(info))
		return
	end
	seen[reason] = (seen[reason] or 0) + 1
end)

local cases = {
	{ name = "walking and jumping", clean = true },
	{ name = "faster walkspeed", flag = "speed" },
	{ name = "moving too fast", flag = "speed" },
	{ name = "teleport", flag = "teleport" },
	{ name = "fly", flag = "fly" },
	{ name = "noclip", flag = "noclip", wall = 4 },
	{ name = "spin", flag = "spin" },
	{ name = "hit in range", damage = true, dummy = 5 },
	{ name = "hit from far away", damage = false, dummy = 40 },
	{ name = "teleport, hit, teleport back", damage = false, dummy = 40 },
	{ name = "bad arguments", flag = "badargs" },
	{ name = "remote flood", flag = "remote" },
	{ name = "trap remote", flag = "trap" },
}

local function list()
	local out = {}
	for reason, n in seen do
		table.insert(out, reason .. " x" .. n)
	end
	return if #out > 0 then table.concat(out, ", ") else "nothing"
end

local function run(plr, case)
	local root = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart")
	if not root then
		return false, "no character"
	end
	if case.wall then
		wall.Position = root.Position + Vector3.new(case.wall, 0, 0)
	end
	if case.dummy then
		dummy:PivotTo(CFrame.new(root.Position + root.CFrame.LookVector * case.dummy))
	end
	task.wait(0.5)
	table.clear(seen)
	dummyHum.Health = 1000
	control:FireClient(plr, case.name)

	local stop = os.clock() + (if case.clean then 12 elseif case.flag then 10 else 4)
	repeat
		task.wait(0.1)
	until os.clock() > stop or (case.flag and seen[case.flag])

	wall.Position = Vector3.new(0, -300, 0)
	dummy:PivotTo(CFrame.new(0, -300, 0))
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
local tool = Instance.new("Tool")
tool.Name = "SelfTestSword"
tool.RequiresHandle = false
tool.Parent = plr:WaitForChild("Backpack")
task.wait(6)
char:WaitForChild("Humanoid"):EquipTool(tool)
task.wait(1)

print("[SelfTest] starting, don't touch the controls")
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
if #tamper == 0 then
	passed += 1
	print("[SelfTest] PASS BanMe stays quiet on a normal client")
else
	warn("[SelfTest] FAIL BanMe flagged a normal client: " .. table.concat(tamper, ", "))
end
print(string.format("[SelfTest] %d of %d passed", passed, #cases + 1))
