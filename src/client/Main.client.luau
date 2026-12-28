local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterGui = game:GetService("StarterGui")
local UserInputService = game:GetService("UserInputService")

local EVERY = 0.1
local REPORT = 10
local NEAREST = 3

local plr = Players.LocalPlayer

local pointer = {
	[Enum.UserInputType.MouseMovement] = true,
	[Enum.UserInputType.MouseButton1] = true,
	[Enum.UserInputType.MouseButton2] = true,
	[Enum.UserInputType.MouseButton3] = true,
	[Enum.UserInputType.MouseWheel] = true,
	[Enum.UserInputType.Keyboard] = true,
}

local movers = {
	"BodyVelocity",
	"BodyPosition",
	"BodyForce",
	"BodyThrust",
	"RocketPropulsion",
	"LinearVelocity",
	"VectorForce",
	"LineForce",
	"AlignPosition",
}

local count, hands = 0, 0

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

local function moved()
	hands += 1
end

local function steering(input: Enum.UserInputType): boolean
	return not pointer[input]
		or UserInputService.VREnabled
		or UserInputService:IsKeyDown(Enum.KeyCode.Left)
		or UserInputService:IsKeyDown(Enum.KeyCode.Right)
end

local function lifting(char: Model): number
	local n = 0
	for _, v in char:GetDescendants() do
		for _, class in movers do
			if v:IsA(class) then
				n += 1
				break
			end
		end
	end
	return n
end

local function add(list: { any }, part: Instance?)
	if part and part:IsA("BasePart") then
		table.insert(list, { part.Size, part })
	end
end

local function sizes(char: Model, from: Vector3): { any }
	local near = {}
	for _, other in Players:GetPlayers() do
		local body = other ~= plr and other.Character
		local root = body and body:FindFirstChild("HumanoidRootPart")
		if body and root and root:IsA("BasePart") then
			table.insert(near, { body = body, root = root, dist = (root.Position - from).Magnitude })
		end
	end
	table.sort(near, function(a, b)
		return a.dist < b.dist
	end)

	local list = {}
	for i = 1, math.min(NEAREST, #near) do
		add(list, near[i].root)
		add(list, near[i].body:FindFirstChild("Head"))
	end
	local tool = char:FindFirstChildOfClass("Tool")
	add(list, tool and tool:FindFirstChild("Handle"))
	return list
end

local function send(aim: UnreliableRemoteEvent)
	local camera, char = workspace.CurrentCamera, plr.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not camera or not char or not hum or hum.Health <= 0 then
		return
	end
	local input = UserInputService:GetLastInputType()
	local from, dir = camera.CFrame.Position, camera.CFrame.LookVector
	if pointer[input] then
		local at = UserInputService:GetMouseLocation()
		local ray = camera:ViewportPointToRay(at.X, at.Y)
		from, dir = ray.Origin, ray.Direction.Unit
	end
	if steering(input) then
		moved()
	end
	count += 1
	local stats, parts = nil, nil
	if count % REPORT == 0 then
		stats = { hum.WalkSpeed, hum.JumpPower, hum.JumpHeight, workspace.Gravity, lifting(char) }
		parts = sizes(char, from)
	end
	aim:FireServer(from, dir, input == Enum.UserInputType.Touch, count, hands, stats, parts)
end

UserInputService.InputChanged:Connect(moved)
UserInputService.PointerAction:Connect(moved)

local banMe, aim = remotes()

banMe.OnClientEvent:Connect(function(v)
	if type(v) == "string" then
		pcall(StarterGui.SetCore, StarterGui, "SendNotification", { Title = "Anti-cheat", Text = v, Duration = 6 })
	else
		banMe:FireServer(v, count)
	end
end)

while true do
	pcall(send, aim)
	task.wait(EVERY)
end
