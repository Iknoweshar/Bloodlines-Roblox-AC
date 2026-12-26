local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(script.Parent.Config)

local folder = Instance.new("Folder")
folder.Name = "Net"

local function event(name: string, class: string?): any
	local r = Instance.new(class or "RemoteEvent")
	r.Name = name
	r.Parent = folder
	return r
end

local Net = {
	folder = folder,
	notice = event("Notice"),
	banMe = event("BanMe"),
	aim = event("Aim", "UnreliableRemoteEvent"),
	traps = {} :: { RemoteEvent },
}
table.insert(Net.traps, Net.notice)
for _, name in Config.traps do
	table.insert(Net.traps, event(name))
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
