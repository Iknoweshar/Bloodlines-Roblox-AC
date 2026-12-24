local Players = game:GetService("Players")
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

return function(remote)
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
			remote:FireServer(from, dir, input == Enum.UserInputType.Touch)
		end
		task.wait(0.1)
	end
end
