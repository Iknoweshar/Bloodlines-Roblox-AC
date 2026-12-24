local Players = game:GetService("Players")

local plr = Players.LocalPlayer
local Checks = {}

local movers = {
	BodyVelocity = true,
	BodyPosition = true,
	BodyGyro = true,
	BodyThrust = true,
	LinearVelocity = true,
	AlignPosition = true,
	VectorForce = true,
}

local overlays = {
	Highlight = true,
	BoxHandleAdornment = true,
	SelectionBox = true,
}

local UserInputService = game:GetService("UserInputService")

local info = debug.info
local probe = Instance.new("RemoteEvent")
local native = {
	pcall,
	error,
	require,
	getmetatable,
	setmetatable,
	rawget,
	tostring,
	typeof,
	info,
	os.clock,
	Instance.new,
	task.wait,
	task.spawn,
	game.GetService,
	probe.FireServer,
	plr.Kick,
}

local bait = Instance.new("Part")
bait.Anchored = true
bait.CanCollide = false
bait.CanTouch = false
bait.Transparency = 1
bait.Size = Vector3.new(4, 1, 4)
bait.CFrame = CFrame.new(math.random(-900, 900), 9000, math.random(-900, 900))
bait.Parent = workspace

local baitOnly = RaycastParams.new()
baitOnly.FilterType = Enum.RaycastFilterType.Include
baitOnly.FilterDescendantsInstances = { bait }

local mouse = plr:GetMouse()
local lastLook = Vector3.zero
local drawn = setmetatable({}, { __mode = "k" })

plr:WaitForChild("PlayerGui").DescendantAdded:Connect(function(v)
	if overlays[v.ClassName] then
		drawn[v] = true
	end
end)

local function humanoid()
	return plr.Character and plr.Character:FindFirstChildOfClass("Humanoid")
end

local function above(prop, attr)
	local hum = humanoid()
	local want = hum and hum:GetAttribute(attr)
	return want ~= nil and hum[prop] > want + 1
end

local function has(char, classes)
	for _, v in char:GetDescendants() do
		if classes[v.ClassName] and not v:GetAttribute("allowed") then
			return true
		end
	end
	return false
end

local function others(fn)
	for _, other in Players:GetPlayers() do
		if other ~= plr and other.Character and fn(other.Character) then
			return true
		end
	end
	return false
end

function Checks.c_speed()
	return above("WalkSpeed", "ws")
end

function Checks.c_jump()
	local hum = humanoid()
	if not hum then
		return false
	end
	return if hum.UseJumpPower then above("JumpPower", "jp") else above("JumpHeight", "jh")
end

function Checks.c_gravity()
	local g = workspace:GetAttribute("g")
	return g ~= nil and workspace.Gravity < g - 1
end

function Checks.c_mover()
	return plr.Character ~= nil and has(plr.Character, movers)
end

function Checks.c_anchor()
	local root = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart")
	return root ~= nil and root.Anchored and root:GetAttribute("anchored") == false
end

function Checks.c_hitbox()
	return others(function(char)
		local root = char:FindFirstChild("HumanoidRootPart")
		local size = root and root:GetAttribute("size")
		return size ~= nil and (root.Size - size).Magnitude > 0.5
	end)
end

function Checks.c_esp()
	return others(function(char)
		if has(char, overlays) then
			return true
		end
		for v in drawn do
			local on = v.Adornee
			if v.Parent and on and (on == char or on:IsDescendantOf(char)) and not v:GetAttribute("allowed") then
				return true
			end
		end
		return false
	end)
end

function Checks.c_hook()
	for _, fn in native do
		if info(fn, "s") ~= "[C]" then
			return true
		end
	end
	if getmetatable(game) ~= "The metatable is locked" then
		return true
	end
	local ok, err = pcall(function()
		return (game :: any):NotARealMethod()
	end)
	return ok or string.find(tostring(err), "NotARealMethod", 1, true) == nil
end

function Checks.c_raycast()
	if not bait.Parent then
		return false
	end
	local from = bait.Position + Vector3.new(0, 10, 0)
	local down = Vector3.new(0, -20, 0)
	local a = workspace:Raycast(from, down, baitOnly)
	local b = workspace.Raycast(workspace, from, down, baitOnly)
	return a == nil or b == nil or a.Instance ~= bait or b.Instance ~= bait
end

function Checks.c_mouse()
	local camera = workspace.CurrentCamera
	local still = camera.CFrame.LookVector:Dot(lastLook) > 0.9999
	lastLook = camera.CFrame.LookVector
	if not still or not UserInputService.MouseEnabled or UserInputService.TouchEnabled then
		return false
	end
	local at = UserInputService:GetMouseLocation()
	local ray = camera:ViewportPointToRay(at.X, at.Y)
	local to = mouse.Hit.Position - ray.Origin
	return to.Magnitude > 5 and to.Unit:Dot(ray.Direction) < 0.99
end

return Checks
