local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local plr = Players.LocalPlayer
local control = ReplicatedStorage:WaitForChild("SelfTest")
local guarded = ReplicatedStorage:WaitForChild("SelfTestGuarded")
local far = ReplicatedStorage:WaitForChild("SelfTestFar")
local swing = ReplicatedStorage:WaitForChild("SelfTestSwing")
local shoot = ReplicatedStorage:WaitForChild("SelfTestShoot")

local function each(seconds, fn)
	local stop = os.clock() + seconds
	while os.clock() < stop do
		fn(RunService.Heartbeat:Wait())
	end
end

local cases = {}

cases["walking and jumping"] = function(root, hum)
	local start = root.Position
	for _, offset in { Vector3.new(20, 0, 0), Vector3.new(20, 0, 20), Vector3.new(0, 0, 20), Vector3.zero } do
		hum:MoveTo(start + offset)
		task.wait(1)
		hum.Jump = true
		task.wait(1.5)
	end
end

cases["faster walkspeed"] = function(root, hum)
	hum.WalkSpeed = 80
	hum:MoveTo(root.Position + Vector3.new(0, 0, 200))
	task.wait(3)
	hum.WalkSpeed = 16
	hum:MoveTo(root.Position)
end

cases["moving too fast"] = function(root)
	each(3, function(dt)
		root.CFrame += Vector3.new(0, 0, 70 * dt)
	end)
end

cases["teleport"] = function(root)
	root.CFrame += Vector3.new(0, 0, 150)
end

cases["fly"] = function(root)
	local at = root.CFrame + Vector3.new(0, 11, 0)
	each(4, function()
		root.CFrame = at
		root.AssemblyLinearVelocity = Vector3.zero
	end)
end

cases["ignoring the pull back"] = function(root)
	local far = root.CFrame + Vector3.new(0, 0, 200)
	each(5, function()
		root.CFrame = far
		root.AssemblyLinearVelocity = Vector3.zero
	end)
end

cases["blinking away for a frame"] = function(root)
	local n = 0
	each(5, function()
		n += 1
		if n % 20 == 0 then
			local home = root.CFrame
			root.CFrame = home + Vector3.new(0, 0, 200)
			RunService.Heartbeat:Wait()
			root.CFrame = home
		end
	end)
end

cases["leaving during a teleport"] = function(root)
	local far = root.CFrame + Vector3.new(0, 0, 230)
	task.wait(0.1)
	each(4, function()
		root.CFrame = far
		root.AssemblyLinearVelocity = Vector3.zero
	end)
end

cases["running on after a dash"] = function(root)
	each(6, function(dt)
		root.CFrame += Vector3.new(0, 0, 60 * dt)
	end)
end

cases["hovering just off the floor"] = function(root)
	local at = root.CFrame + Vector3.new(0, 1.8, 0)
	each(8, function()
		root.CFrame = at
		root.AssemblyLinearVelocity = Vector3.zero
	end)
end

cases["noclip"] = function(root)
	root.CFrame += Vector3.new(8, 0, 0)
end

cases["walking through a wall"] = function(root, hum)
	local wall = workspace:WaitForChild("Wall")
	wall.CanCollide = false
	hum:MoveTo(root.Position + Vector3.new(12, 0, 0))
end

cases["spin"] = function(root)
	each(3, function()
		root.AssemblyAngularVelocity = Vector3.new(0, 900, 0)
	end)
	root.AssemblyAngularVelocity = Vector3.zero
end

cases["shaking"] = function(root)
	local home, side = root.CFrame, 1
	each(4, function()
		side = -side
		root.CFrame = home + Vector3.new(0, 0, 6 * side)
	end)
	root.CFrame = home
end

cases["tweening a little too fast"] = function(root)
	each(16, function(dt)
		root.CFrame += Vector3.new(0, 0, 19 * dt)
	end)
end

cases["hovering low with dips"] = function(root)
	local home, n = root.CFrame, 0
	each(12, function()
		n += 1
		root.CFrame = home + Vector3.new(0, if n % 34 < 3 then 0 else 7.5, 0)
		root.AssemblyLinearVelocity = Vector3.zero
	end)
	root.CFrame = home
end

cases["floating over a gap"] = function(root)
	local deck = workspace:WaitForChild("Deck")
	local at = CFrame.new(deck.Position + Vector3.new(0, 4, 0))
	task.wait(1)
	each(4, function(dt)
		at += Vector3.new(0, 0, 15 * dt)
		root.CFrame = at
		root.AssemblyLinearVelocity = Vector3.zero
	end)
end

cases["dropping down instantly"] = function(root)
	task.wait(1)
	root.CFrame -= Vector3.new(0, 56, 0)
end

cases["flying a loose chair"] = function(root, hum)
	local stop = os.clock() + 3
	while not hum.SeatPart and os.clock() < stop do
		task.wait()
	end
	local at = root.CFrame
	each(4, function(dt)
		at += Vector3.new(0, 30 * dt, 60 * dt)
		root.CFrame = at
		root.AssemblyLinearVelocity = Vector3.zero
	end)
end

cases["local walkspeed, standing still"] = function(_, hum)
	hum.WalkSpeed = 100
	task.wait(9)
	hum.WalkSpeed = 16
end

cases["local body mover"] = function(root)
	local push = Instance.new("BodyVelocity")
	push.MaxForce = Vector3.zero
	push.Parent = root
	task.wait(9)
	push:Destroy()
end

cases["bigger tool handle"] = function()
	local handle = (plr.Character :: Model):WaitForChild("SelfTestSword"):WaitForChild("Handle") :: BasePart
	local size = handle.Size
	handle.Size = Vector3.new(1, 1, 20)
	task.wait(9)
	handle.Size = size
end

cases["faking aim data"] = function(root)
	local folder = (ReplicatedStorage:FindFirstChild("BanMe", true) :: Instance).Parent :: Instance
	local aim = folder:FindFirstChildOfClass("UnreliableRemoteEvent") :: UnreliableRemoteEvent
	for i = 1, 40 do
		aim:FireServer(root.Position, Vector3.zAxis, false, 1e6 + i, 1)
		task.wait(0.05)
	end
end

cases["hit in range"] = function()
	swing:FireServer()
end

cases["hit from far away"] = function()
	swing:FireServer()
end

cases["teleport, hit, teleport back"] = function(root)
	for _ = 1, 3 do
		local home = root.CFrame
		root.CFrame += home.LookVector * 36
		task.wait(0.05)
		swing:FireServer()
		task.wait(0.05)
		root.CFrame = home
		task.wait(0.8)
	end
end

local function fire()
	local from = workspace.CurrentCamera.CFrame.Position
	local at = workspace:WaitForChild("Dummy"):GetPivot().Position
	shoot:FireServer(from, (at - from).Unit)
end
cases["shooting past the range"] = function(root)
	local at = workspace:WaitForChild("Dummy"):GetPivot().Position
	local dir = (at - root.Position).Unit
	shoot:FireServer(root.Position + dir * 130, dir)
end
cases["shooting"] = fire
cases["shooting through a wall"] = fire

cases["remote from too far away"] = function()
	for _ = 1, 6 do
		far:FireServer()
		task.wait(0.3)
	end
end

cases["bad arguments"] = function()
	guarded:FireServer("not a number")
end

cases["remote flood"] = function()
	for _ = 1, 100 do
		guarded:FireServer(1)
	end
end

cases["trap remote"] = function()
	local bait = ReplicatedStorage:FindFirstChild("GiveCurrency", true) :: RemoteEvent
	bait:FireServer(1000)
end

control.OnClientEvent:Connect(function(name)
	local char = plr.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local case = cases[name]
	if root and hum and case then
		case(root, hum)
	end
end)
