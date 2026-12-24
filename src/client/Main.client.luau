local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterGui = game:GetService("StarterGui")

local Aim = require(script.Parent:WaitForChild("Aim"))
local Checks = require(script.Parent:WaitForChild("Checks"))
local Mix = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Mix"))

local plr = Players.LocalPlayer
local net = ReplicatedStorage:WaitForChild("Net")
local sync = net:WaitForChild("Sync")

local key = plr.UserId % 2 ^ 32
local beat = os.clock()
local streak = {}
local found = {}

sync.OnClientEvent:Connect(function(token)
	key = Mix(key, token)
	if os.clock() - beat > 15 then
		return
	end
	local codes = {}
	for code in found do
		table.insert(codes, code)
	end
	table.clear(found)
	sync:FireServer(key, table.concat(codes, ","))
end)

net:WaitForChild("Notice").OnClientEvent:Connect(function(text)
	pcall(StarterGui.SetCore, StarterGui, "SendNotification", { Title = "Anti-cheat", Text = text, Duration = 6 })
end)

local function onCharacter(char)
	local hum = char:WaitForChild("Humanoid", 10)
	if not hum then
		return
	end
	local jumped = false
	hum.StateChanged:Connect(function(_, new)
		if new == Enum.HumanoidStateType.Jumping then
			if jumped then
				found.c_airjump = true
			end
			jumped = true
		elseif new ~= Enum.HumanoidStateType.Freefall then
			jumped = false
		end
	end)
end

plr.CharacterAdded:Connect(onCharacter)
if plr.Character then
	task.spawn(onCharacter, plr.Character)
end

task.spawn(Aim, net:WaitForChild("Aim"))

while true do
	for code, check in Checks do
		local ok, bad = pcall(check)
		streak[code] = if ok and bad then (streak[code] or 0) + 1 else 0
		if streak[code] >= 2 then
			found[code] = true
		end
	end
	beat = os.clock()
	task.wait(1)
end
