local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(script.Parent.Config)

local folder = Instance.new("Folder")
folder.Name = "Net"

local function event(name: string): RemoteEvent
	local r = Instance.new("RemoteEvent")
	r.Name = name
	r.Parent = folder
	return r
end

local Net = {
	sync = event("Sync"),
	notice = event("Notice"),
	traps = {} :: { RemoteEvent },
}

for _, name in Config.traps do
	table.insert(Net.traps, event(name))
end

function Net.open()
	folder.Parent = ReplicatedStorage
end

return Net
