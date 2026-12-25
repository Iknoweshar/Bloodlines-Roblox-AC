local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterGui = game:GetService("StarterGui")
local UserInputService = game:GetService("UserInputService")

local net = ReplicatedStorage:WaitForChild("Net", 20)
if not net then
	warn("[AC] the server half isn't installed")
	return
end

local tamper = require(script.Parent:WaitForChild("Tamper"))

local plr = Players.LocalPlayer
local aim = net:WaitForChild("Aim")

local pointer = {
	[Enum.UserInputType.MouseMovement] = true,
	[Enum.UserInputType.MouseButton1] = true,
	[Enum.UserInputType.MouseButton2] = true,
	[Enum.UserInputType.MouseButton3] = true,
	[Enum.UserInputType.MouseWheel] = true,
	[Enum.UserInputType.Keyboard] = true,
}

local banMe = net:WaitForChild("BanMe")
banMe.OnClientEvent:Connect(function(token)
	banMe:FireServer(token, tamper())
end)

net:WaitForChild("Notice").OnClientEvent:Connect(function(text)
	pcall(StarterGui.SetCore, StarterGui, "SendNotification", { Title = "Anti-cheat", Text = text, Duration = 6 })
end)

while true do
	local camera = workspace.CurrentCamera
	local hum = plr.Character and plr.Character:FindFirstChildOfClass("Humanoid")
	if camera and hum and hum.Health > 0 then
		local input = UserInputService:GetLastInputType()
		local from, dir = camera.CFrame.Position, camera.CFrame.LookVector
		if pointer[input] then
			local at = UserInputService:GetMouseLocation()
			local ray = camera:ViewportPointToRay(at.X, at.Y)
			from, dir = ray.Origin, ray.Direction.Unit
		end
		aim:FireServer(from, dir, input == Enum.UserInputType.Touch)
	end
	task.wait(0.1)
end
