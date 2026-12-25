local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(script.Parent.Config)
local Guard = require(script.Parent.Guard)
local Movement = require(script.Parent.Movement)
local Net = require(script.Parent.Net)

local Audit = {}

function Audit.unguarded(): { string }
	local out = {}
	for _, root in { ReplicatedStorage, workspace } do
		for _, v in root:GetDescendants() do
			local remote = v:IsA("RemoteEvent") or v:IsA("RemoteFunction") or v:IsA("UnreliableRemoteEvent")
			if remote and not Guard.covered[v] and not v:IsDescendantOf(Net.folder) then
				table.insert(out, v:GetFullName())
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
		warn("[AC] remotes without a guard: " .. table.concat(open, ", "))
	end
end

return Audit
