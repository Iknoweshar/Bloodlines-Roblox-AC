local Players = game:GetService("Players")

local Automation = require(script.Parent.Automation)
local Config = require(script.Parent.Config)
local Flags = require(script.Parent.Flags)
local Types = require(script.Parent.Types)

type Bucket = { n: number, t: number, warned: number }

local ALL = {}
local buckets: { [Player]: { [any]: Bucket } } = {}

local function take(plr: Player, key: any, rate: number, burst: number, name: string): boolean
	local mine = buckets[plr]
	if not mine then
		mine = {}
		buckets[plr] = mine
	end

	local now = os.clock()
	local b = mine[key]
	if not b then
		b = { n = burst, t = now, warned = -1 }
		mine[key] = b
	end

	b.n = math.min(burst, b.n + (now - b.t) * rate)
	b.t = now
	if b.n >= 1 then
		b.n -= 1
		return true
	end
	if now - b.warned > 1 then
		b.warned = now
		Flags.add(plr, "remote", name .. " spam")
	end
	return false
end

local function valid(args: any, checks: { (any) -> boolean }): boolean
	if args.n > #checks then
		return false
	end
	for i, check in checks do
		if not check(args[i]) then
			return false
		end
	end
	return true
end

local function alive(plr: Player): boolean
	local hum = plr.Character and plr.Character:FindFirstChildOfClass("Humanoid")
	return hum ~= nil and hum.Health > 0
end

Players.PlayerRemoving:Connect(function(plr)
	buckets[plr] = nil
end)

return function(remote: any, opts: Types.GuardOptions, fn: (Player, ...any) -> ...any)
	local rate = opts.rate or 10
	local burst = opts.burst or rate * 2
	local checks = opts.args or {}
	local deadCalls = setmetatable({}, { __mode = "k" }) :: any

	local function run(plr: Player, ...)
		if plr.Parent ~= Players then
			return
		end
		if not take(plr, ALL, Config.remoteRate, Config.remoteBurst, "total") then
			return
		end
		if not take(plr, remote, rate, burst, remote.Name) then
			return
		end
		if not valid(table.pack(...), checks) then
			Flags.add(plr, "badargs", remote.Name)
			return
		end
		if not opts.always and Flags.restricted(plr) then
			return
		end
		if opts.alive then
			if not alive(plr) then
				local now = os.clock()
				local first = deadCalls[plr]
				if not first or now - first > 10 then
					deadCalls[plr] = now
				elseif now - first > 2 then
					deadCalls[plr] = nil
					Flags.add(plr, "undead", remote.Name)
				end
				return
			end
			deadCalls[plr] = nil
		end
		if opts.pattern then
			Automation.track(plr, remote)
		end
		return fn(plr, ...)
	end

	if remote:IsA("RemoteFunction") then
		remote.OnServerInvoke = run
	else
		remote.OnServerEvent:Connect(run)
	end
end
