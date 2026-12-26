local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterGui = game:GetService("StarterGui")
local UserInputService = game:GetService("UserInputService")

local plr = Players.LocalPlayer

local pointer = {
	[Enum.UserInputType.MouseMovement] = true,
	[Enum.UserInputType.MouseButton1] = true,
	[Enum.UserInputType.MouseButton2] = true,
	[Enum.UserInputType.MouseButton3] = true,
	[Enum.UserInputType.MouseWheel] = true,
	[Enum.UserInputType.Keyboard] = true,
}

local function remotes(): (RemoteEvent, UnreliableRemoteEvent)
	while true do
		for _, v in ReplicatedStorage:GetChildren() do
			local banMe, aim = v:FindFirstChild("BanMe"), v:FindFirstChildOfClass("UnreliableRemoteEvent")
			if banMe and aim then
				return banMe :: RemoteEvent, aim
			end
		end
		task.wait(0.1)
	end
end

local banMe, aim = remotes()

banMe.OnClientEvent:Connect(function(v)
	if type(v) == "string" then
		pcall(StarterGui.SetCore, StarterGui, "SendNotification", { Title = "Anti-cheat", Text = v, Duration = 6 })
	else
		banMe:FireServer(v)
	end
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
