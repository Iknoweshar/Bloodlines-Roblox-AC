local Players = game:GetService("Players")
local ReplicatedFirst = game:GetService("ReplicatedFirst")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(script.Parent.Config)
local Guard = require(script.Parent.Guard)
local Movement = require(script.Parent.Movement)
local Net = require(script.Parent.Net)

local SHOW = 12
local kinds = { "RemoteEvent", "UnreliableRemoteEvent", "RemoteFunction", "ProximityPrompt", "ClickDetector" }

local Audit = {}

local function skipped(v: Instance): boolean
	return Guard.covered[v] == true
		or v:IsDescendantOf(Net.folder)
		or v:FindFirstAncestor("DefaultChatSystemChatEvents") ~= nil
end

function Audit.unguarded(): { string }
	local out, seen = {}, {}
	for _, root in { ReplicatedStorage, ReplicatedFirst, workspace, Players } do
		for _, v in root:GetDescendants() do
			if table.find(kinds, v.ClassName) and not skipped(v) then
				local name = v:GetFullName()
				if not seen[name] then
					seen[name] = true
					table.insert(out, name)
				end
			end
		end
	end
	return out
end

function Audit.run()
	print("[AC] running, punishments: " .. Config.mode)
	if Movement.engine then
		print("[AC] Server Authority is on, movement is simulated by the server")
	else
		warn("[AC] Server Authority is off, movement is checked but not simulated. See the README")
	end
	local open = Audit.unguarded()
	if #open > 0 then
		local more = if #open > SHOW then string.format(" and %d more", #open - SHOW) else ""
		warn("[AC] nothing guards these: " .. table.concat(open, ", ", 1, math.min(#open, SHOW)) .. more)
	end
end

return Audit
