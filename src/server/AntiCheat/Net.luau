local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(script.Parent.Config)

local folder = Instance.new("Folder")
folder.Name = HttpService:GenerateGUID(false)

local function event(name: string, class: string?): any
	local r = Instance.new(class or "RemoteEvent")
	r.Name = name
	r.Parent = folder
	return r
end

local Net = {
	folder = folder,
	banMe = event("BanMe"),
	aim = event(HttpService:GenerateGUID(false), "UnreliableRemoteEvent"),
	traps = {} :: { RemoteEvent },
}
for _, name in Config.traps do
	table.insert(Net.traps, event(name))
end

function Net.tell(plr: Player, text: string)
	Net.banMe:FireClient(plr, text)
end

function Net.open(onTrap: (Player, string) -> ())
	for _, trap in Net.traps do
		trap.OnServerEvent:Connect(function(plr)
			onTrap(plr, trap.Name)
		end)
	end
	folder.Parent = ReplicatedStorage
end

return Net
