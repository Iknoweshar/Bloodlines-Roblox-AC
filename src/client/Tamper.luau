local Players = game:GetService("Players")

local info = debug.info
local probe = Instance.new("RemoteEvent")
local native = {
	pcall,
	getmetatable,
	setmetatable,
	tostring,
	info,
	Instance.new,
	task.wait,
	game.GetService,
	probe.FireServer,
	Players.LocalPlayer.Kick,
}

local bait = Instance.new("Part")
bait.Anchored = true
bait.CanCollide = false
bait.CanTouch = false
bait.Transparency = 1
bait.Size = Vector3.new(4, 1, 4)
bait.CFrame = CFrame.new(math.random(-900, 900), 9000, math.random(-900, 900))
bait.Parent = workspace

local only = RaycastParams.new()
only.FilterType = Enum.RaycastFilterType.Include
only.FilterDescendantsInstances = { bait }

local function hooked()
	for _, fn in native do
		if info(fn, "s") ~= "[C]" then
			return true
		end
	end
	return false
end

local function unlocked()
	return getmetatable(game :: any) ~= "The metatable is locked"
end

local function redirected()
	if not bait.Parent then
		return false
	end
	local hit = workspace:Raycast(bait.Position + Vector3.new(0, 10, 0), Vector3.new(0, -20, 0), only)
	return hit == nil or hit.Instance ~= bait
end

return function(): number
	local found = 0
	for i, test in { hooked, unlocked, redirected } do
		local ok, bad = pcall(test)
		if ok and bad then
			found += 2 ^ (i - 1)
		end
	end
	return found
end
