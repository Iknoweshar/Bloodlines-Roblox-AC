local Players = game:GetService("Players")

local Guard = require(script.Parent.Guard)
local Types = require(script.Parent.Types)

type Options = Types.GuardOptions

local World = {}

local function setup(v: Instance, given: Options?, rate: number): Options
	local opts: Options = if given then table.clone(given) else {}
	if opts.alive == nil then
		opts.alive = true
	end
	opts.rate = opts.rate or rate
	Guard.covered[v] = true

	local part = if v:IsA("BasePart") then v else v:FindFirstAncestorWhichIsA("BasePart")
	if part and not part.Anchored then
		warn("[AC] " .. v:GetFullName() .. " isn't anchored, exploiters can drag it over to themselves")
	end
	return opts
end

local function allowed(plr: Player, opts: Options): boolean
	return not opts.allow or opts.allow(plr)
end

function World.prompt(prompt: ProximityPrompt, given: Options?, fn: (Player) -> ())
	local opts = setup(prompt, given, 10)
	local began = setmetatable({}, { __mode = "k" }) :: { [Player]: number }

	local function range(): number
		return opts.range or prompt.MaxActivationDistance + 4
	end

	prompt.PromptButtonHoldBegan:Connect(function(plr)
		local dist, sure = Guard.distance(plr, prompt.Parent)
		if dist <= range() or not sure then
			began[plr] = os.clock()
		end
	end)
	prompt.Triggered:Connect(function(plr)
		local held = os.clock() - (began[plr] or math.huge)
		began[plr] = nil
		if not Guard.calm(plr, prompt, prompt.Name, opts) or not allowed(plr, opts) then
			return
		end
		if not prompt.Enabled or not prompt:IsDescendantOf(workspace) then
			Guard.refuse(plr, "transition", prompt.Name .. " while it's off")
			return
		end
		if prompt.HoldDuration > 0 and held < prompt.HoldDuration * 0.8 - 0.1 then
			Guard.refuse(plr, "rapid", prompt.Name .. " without holding it")
			return
		end
		if Guard.permit(plr, prompt, prompt.Name, opts, prompt.Parent, range()) then
			fn(plr)
		end
	end)
end

function World.click(detector: ClickDetector, given: Options?, fn: (Player) -> ())
	local opts = setup(detector, given, 20)
	detector.MouseClick:Connect(function(plr)
		if not Guard.calm(plr, detector, detector.Name, opts) or not allowed(plr, opts) then
			return
		end
		local reach = detector.MaxActivationDistance
		if reach <= 0 or not detector:IsDescendantOf(workspace) then
			return
		end
		if Guard.permit(plr, detector, detector.Name, opts, detector.Parent, opts.range or reach + 5) then
			fn(plr)
		end
	end)
end

function World.touch(part: BasePart, given: Options?, fn: (Player, BasePart) -> ())
	local opts = setup(part, given, 10)
	opts.cooldown = opts.cooldown or 0.5
	opts.strict = false
	part.Touched:Connect(function(hit)
		local char = hit:FindFirstAncestorOfClass("Model")
		local plr = char and Players:GetPlayerFromCharacter(char)
		if plr and allowed(plr, opts) and Guard.permit(plr, part, part.Name, opts, part, opts.range or 8) then
			fn(plr, hit)
		end
	end)
end

return World
