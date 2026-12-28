-- Minimal Roblox server mock. Loads the real modules unmodified.
local roblox = require("@lune/roblox")
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local V3, CF, Enum = roblox.Vector3, roblox.CFrame, roblox.Enum

return function(src: string, tweak: ((any) -> ())?)
	local W = { rough = require("@lune/process").env.ROUGH == "1", now = 1000, clients = {}, flags = {}, log = {}, parts = {}, bans = {}, kicks = {}, errors = {} }

	-- scheduler ------------------------------------------------------------
	local queue = {}
	local function resume(co, ...)
		local ok, err = coroutine.resume(co, ...)
		if not ok then
			table.insert(W.errors, tostring(err))
			print("ERROR", err, debug.traceback(co))
		end
	end
	local task = {}
	function task.spawn(f, ...)
		local co = if type(f) == "thread" then f else coroutine.create(f)
		resume(co, ...)
		return co
	end
	function task.delay(t, f, ...)
		local args = table.pack(...)
		table.insert(queue, { at = W.now + math.max(t, 1 / 60), f = function() task.spawn(f, table.unpack(args, 1, args.n)) end })
	end
	function task.defer(f, ...) task.delay(0, f, ...) end
	function task.wait(t)
		local co, began = coroutine.running(), W.now
		table.insert(queue, { at = W.now + math.max(t or 0, 1 / 60), f = function() resume(co, W.now - began) end })
		return coroutine.yield()
	end
	local function signal()
		local s = { list = {} }
		function s:Connect(f)
			local c = { f = f, Connected = true }
			function c:Disconnect() c.Connected = false; local i = table.find(s.list, c); if i then table.remove(s.list, i) end end
			table.insert(s.list, c)
			return c
		end
		function s:Once(f) local c; c = s:Connect(function(...) c:Disconnect(); f(...) end); return c end
		function s:Wait() local co = coroutine.running(); s:Once(function(...) resume(co, ...) end); return coroutine.yield() end
		function s:Fire(...) for _, c in table.clone(s.list) do task.spawn(c.f, ...) end end
		return s
	end
	W.task, W.signal = task, signal

	-- instances ------------------------------------------------------------
	local supers = {
		Part = "BasePart", TrussPart = "BasePart", Seat = "BasePart", VehicleSeat = "BasePart", SpawnLocation = "BasePart", Terrain = "BasePart",
		HingeConstraint = "Constraint", RopeConstraint = "Constraint", LinearVelocity = "Constraint", VectorForce = "Constraint", AlignPosition = "Constraint",
	}
	local M = {}
	local events = { "ChildAdded", "ChildRemoved", "DescendantAdded", "AncestryChanged", "Destroying", "OnServerEvent", "OnClientEvent",
		"CharacterAdded", "CharacterRemoving", "PlayerAdded", "PlayerRemoving", "PostSimulation", "Heartbeat", "Touched", "Triggered",
		"PromptButtonHoldBegan", "MouseClick", "Changed" }
	local mt = {}
	local function new(class, props)
		local o = setmetatable({ _c = {}, _p = { ClassName = class, Name = class }, _s = {}, _a = {}, _pc = {} }, mt)
		if class ~= "Folder" and (supers[class] == "BasePart") then
			for k, v in { Size = V3.new(4, 1, 2), CFrame = CF.new(), Anchored = false, CanCollide = true, Transparency = 0, CollisionGroup = "Default",
				AssemblyLinearVelocity = V3.zero, AssemblyAngularVelocity = V3.zero, AssemblyMass = 10, Enabled = true, Neutral = true } do o._p[k] = v end
		end
		for k, v in props or {} do if k ~= "Parent" then o._p[k] = v end end
		if props and props.Parent then o.Parent = props.Parent end
		return o
	end
	W.new = new
	local function isInst(v) return type(v) == "table" and getmetatable(v) == mt end
	mt.__index = function(o, k)
		if M[k] then return M[k] end
		if k == "AssemblyRootPart" then return (o._p.Assembly or { o })[1] end
		if k == "Position" and o._p.CFrame then return o._p.CFrame.Position end
		if table.find(events, k) then
			local s = o._s[k]; if not s then s = signal(); o._s[k] = s end
			return s
		end
		local v = o._p[k]
		if v ~= nil then return v end
		for _, c in o._c do if c._p.Name == k then return c end end
		return nil
	end
	mt.__newindex = function(o, k, v)
		if k == "Parent" then
			local old = o._p.Parent
			if old == v then return end
			if old then
				local i = table.find(old._c, o); if i then table.remove(old._c, i) end
				o._p.Parent = v
				old.ChildRemoved:Fire(o)
			end
			o._p.Parent = v
			if v then
				table.insert(v._c, o)
				v.ChildAdded:Fire(o)
				local up = v
				while up do up.DescendantAdded:Fire(o); up = up._p.Parent end
			end
			local function mark(x)
				if x:IsA("BasePart") then
					local i = table.find(W.parts, x)
					local inside = x:IsDescendantOf(W.workspace)
					if inside and not i then table.insert(W.parts, x) elseif not inside and i then table.remove(W.parts, i) end
				end
				for _, c in x._c do mark(c) end
			end
			mark(o)
			o.AncestryChanged:Fire(o, v)
			return
		end
		if k == "OnServerInvoke" then rawset(o, "_invoke", v) return end
		if k == "Position" then k = "CFrame"; v = o._p.CFrame.Rotation + v end
		local was = o._p[k]
		o._p[k] = v
		if was ~= v then
			if o._pc[k] then o._pc[k]:Fire() end
			if o._onset then o._onset(k, v) end
		end
	end
	mt.__tostring = function(o) return o._p.Name end
	function M:IsA(c) local own = self._p.ClassName; return own == c or supers[own] == c or c == "Instance" end
	function M:GetPropertyChangedSignal(k) local s = self._pc[k]; if not s then s = signal(); self._pc[k] = s end; return s end
	function M:FindFirstChild(n, deep)
		for _, c in self._c do if c._p.Name == n then return c end end
		if deep then for _, c in self._c do local f = c:FindFirstChild(n, true); if f then return f end end end
		return nil
	end
	function M:WaitForChild(n) while not self:FindFirstChild(n) do task.wait() end return self:FindFirstChild(n) end
	function M:FindFirstChildOfClass(n) for _, c in self._c do if c._p.ClassName == n then return c end end return nil end
	function M:FindFirstAncestorWhichIsA(n) local up = self._p.Parent; while up do if up:IsA(n) then return up end up = up._p.Parent end return nil end
	M.FindFirstAncestorOfClass = M.FindFirstAncestorWhichIsA
	function M:FindFirstAncestor(n) local up = self._p.Parent; while up do if up._p.Name == n then return up end up = up._p.Parent end return nil end
	function M:GetChildren() return table.clone(self._c) end
	function M:GetDescendants() local o = {}; local function go(x) for _, c in x._c do table.insert(o, c); go(c) end end; go(self); return o end
	function M:IsDescendantOf(a) local up = self._p.Parent; while up do if up == a then return true end up = up._p.Parent end return false end
	function M:GetAttribute(k) return self._a[k] end
	function M:SetAttribute(k, v) self._a[k] = v end
	function M:GetFullName() return self._p.Name end
	function M:Destroy() self.Destroying:Fire(); for _, c in table.clone(self._c) do c:Destroy() end; self.Parent = nil; self._dead = true end
	-- parts
	function M:_asm() return self._p.Assembly or { self } end
	function M:IsGrounded() for _, p in self:_asm() do if p._p.Anchored then return true end end return false end
	function M:GetNetworkOwner() if self:IsGrounded() then error("anchored") end return self._p.Owner end
	function M:SetNetworkOwner(p) self._p.Owner = p end
	function M:CanSetNetworkOwnership() return not self:IsGrounded() end
	function M:GetConnectedParts() return table.clone(self:_asm()) end
	function M:GetJoints() return self._p.Joints or {} end
	function M:GetVelocityAtPosition() return self._p.AssemblyLinearVelocity end
	function M:GetBoundingBox() local p = self:FindFirstChild("HumanoidRootPart") or self:GetDescendants()[1]; return p.CFrame, p.Size end
	function M:PivotTo(cf) local r = self:FindFirstChild("HumanoidRootPart"); r.CFrame = cf end
	function M:GetPivot() return self:FindFirstChild("HumanoidRootPart").CFrame end
	-- humanoid
	function M:TakeDamage(d) self.Health = math.max(0, self._p.Health - d) end
	function M:UnequipTools() for _, t in self._p.Parent:GetChildren() do if t:IsA("Tool") then t.Parent = nil end end end
	-- remotes
	function M:FireClient(plr, ...) local c = W.clients[plr]; if c and self._onclient then self._onclient(c, ...) end end

	-- services -------------------------------------------------------------
	local services = {}
	local game = new("DataModel"); game._p.Name = "game"
	for _, n in { "Players", "Workspace", "ReplicatedStorage", "ReplicatedFirst", "RunService", "HttpService", "DataStoreService", "CollectionService", "ServerScriptService", "StarterGui", "UserInputService" } do
		services[n] = new(n); services[n]._p.Parent = game; table.insert(game._c, services[n])
	end
	local Players, workspace = services.Players, services.Workspace
	W.workspace, W.Players, W.services = workspace, Players, services
	workspace._p.Gravity = 196.2
	workspace._p.StreamingEnabled = false
	workspace.Terrain = new("Terrain")
	function M:GetService(n) return services[n] end
	function M:BindToClose() end
	function M:GetPlayers() local o = {}; for _, c in Players._c do table.insert(o, c) end return o end
	function M:GetPlayerFromCharacter(m) for _, p in Players._c do if p._p.Character == m then return p end end return nil end
	function M:GetNetworkPing() return W.clients[self].fakePing or W.clients[self].ping end
	function M:Kick(msg) table.insert(W.kicks, self); W.leave(W.clients[self]) end
	function M:BanAsync(t) table.insert(W.bans, t); for _, p in Players:GetPlayers() do if p.UserId == t.UserIds[1] then W.leave(W.clients[p]) end end end
	function M:GetBanHistoryAsync() return { GetCurrentPage = function() return {} end } end
	function M:LoadCharacterAsync() W.spawnChar(W.clients[self]) end
	function M:GenerateGUID() W.guid = (W.guid or 0) + 1; return "guid" .. W.guid end
	function M:IsStudio() return false end
	local store = {}
	W.store = store
	function M:GetDataStore() return { GetAsync = function(_, k) return store[k] end, UpdateAsync = function(_, k, f) store[k] = f(store[k]) return store[k] end } end
	local tags = {}
	function M:HasTag(i, t) return tags[t] ~= nil and table.find(tags[t], i) ~= nil end
	function M:GetTagged(t) return tags[t] or {} end
	function M:AddTag(i, t) tags[t] = tags[t] or {}; table.insert(tags[t], i) end

	-- casting --------------------------------------------------------------
	local function filtered(params, p)
		if not params then return false end
		if params.RespectCanCollide and not p._p.CanCollide then return true end
		for _, f in params.FilterDescendantsInstances do if p == f or p:IsDescendantOf(f) then return true end end
		return false
	end
	local function slab(o, d, h) -- ray vs box in object space, returns t in 0..1
		local lo, hi = 0, 1
		for _, a in { "X", "Y", "Z" } do
			local oo, dd, hh = o[a], d[a], h[a]
			if math.abs(dd) < 1e-9 then
				if math.abs(oo) > hh then return nil end
			else
				local t1, t2 = (-hh - oo) / dd, (hh - oo) / dd
				if t1 > t2 then t1, t2 = t2, t1 end
				lo, hi = math.max(lo, t1), math.min(hi, t2)
				if lo > hi then return nil end
			end
		end
		if lo <= 0 then return nil end -- started inside
		return lo
	end
	local function cast(from, dir, params, grow)
		W.casts = (W.casts or 0) + 1
		local best, hit = math.huge, nil
		for _, p in W.parts do
			local cf, half = p._p.CFrame, p._p.Size / 2 + (grow or V3.zero)
			local r = half.Magnitude
			local to = cf.Position - from
			local L = dir.Magnitude
			local along = if L > 0 then math.clamp(to:Dot(dir) / L, 0, L) else 0
			if (to - (if L > 0 then dir / L * along else V3.zero)).Magnitude > r then continue end
			if filtered(params, p) then continue end
			local o = cf:PointToObjectSpace(from)
			local d = cf:PointToObjectSpace(from + dir) - o
			local t = slab(o, d, half)
			if t and t < best then best, hit = t, p end
		end
		if not hit then return nil end
		return { Instance = hit, Position = from + dir * best, Distance = dir.Magnitude * best }
	end
	W.cast = cast
	function M:Raycast(from, dir, params) W.acasts = (W.acasts or 0) + 1 return cast(from, dir, params) end
	function M:Blockcast(cf, size, dir, params)
		local h = cast(cf.Position, dir, params, V3.new(size.X / 2, size.Y / 2, size.Z / 2))
		if h then
			local c, s = h.Instance._p.CFrame, h.Instance._p.Size / 2
			local o = c:PointToObjectSpace(h.Position)
			h.Position = c * V3.new(math.clamp(o.X, -s.X, s.X), math.clamp(o.Y, -s.Y, s.Y), math.clamp(o.Z, -s.Z, s.Z))
		end
		return h
	end
	local function gap(p, pos)
		local at, h = p._p.CFrame:PointToObjectSpace(pos), p._p.Size / 2
		return V3.new(math.max(0, math.abs(at.X) - h.X), math.max(0, math.abs(at.Y) - h.Y), math.max(0, math.abs(at.Z) - h.Z))
	end
	function M:GetPartBoundsInRadius(pos, r, params)
		local out = {}
		for _, p in W.parts do if not filtered(params, p) and gap(p, pos).Magnitude <= r then table.insert(out, p) end end
		return out
	end
	function M:GetPartBoundsInBox(cf, size, params)
		local out = {}
		for _, p in W.parts do
			local g = gap(p, cf.Position)
			if not filtered(params, p) and g.X <= size.X / 2 and g.Y <= size.Y / 2 and g.Z <= size.Z / 2 then table.insert(out, p) end
		end
		return out
	end
	function M:ReadVoxels(region)
		if region.at.Magnitude > 60000 then error("Region out of bounds") end
		return { { { if W.water and W.water(region.at) then Enum.Material.Water else Enum.Material.Air } } }
	end

	-- module environment ---------------------------------------------------
	local ac = new("ModuleScript"); ac._p.Name = "AntiCheat"
	local function env(script)
		local e = {
			game = game, workspace = workspace, script = script, Vector3 = V3, CFrame = CF, Enum = Enum, task = task,
			Color3 = roblox.Color3, warn = function(...) local line = table.concat({ ... }, " "); table.insert(W.log, line); if line:match("%.?%w*:%d+: ") or line:match("attempt to") then table.insert(W.errors, line) end; if W.loud then print("  " .. string.format("%.1f", W.now - 1000), ...) end end,
			print = function(...) if W.loud then print(...) end end,
			Instance = { new = function(c) return new(c) end },
			RaycastParams = { new = function()
				local p = { FilterDescendantsInstances = {}, RespectCanCollide = false }
				function p:AddToFilter(x) local l = table.clone(p.FilterDescendantsInstances); if isInst(x) then table.insert(l, x) else for _, i in x do table.insert(l, i) end end; p.FilterDescendantsInstances = l end
				return p end },
			OverlapParams = { new = function() return { FilterDescendantsInstances = {} } end },
			Region3 = { new = function(a, b) local r = { at = (a + b) / 2 }; function r:ExpandToGrid() return r end; return r end },
			Random = { new = function() return { NextInteger = function(_, a, b) return math.random(a, b) end, NextNumber = function(_, a, b) return (a or 0) + math.random() * ((b or 1) - (a or 0)) end } end },
			typeof = function(v) if isInst(v) then return "Instance" end return typeof(v) end,
			os = { clock = function() return W.now end, time = function() return 1.7e9 + math.floor(W.now) end },
		}
		e.require = function(m) if m._mod == nil then local mod = luau.load(m._src, { debugName = m._p.Name, environment = env(m) })(); m._mod = mod; if m._p.Name == "Config" and tweak then tweak(mod) end end return m._mod end
		return e
	end
	for _, f in fs.readDir(src) do
		local name = f:match("^(%w+)%.luau$")
		if name == "init" then ac._src = fs.readFile(src .. "/" .. f)
		elseif name then local m = new("ModuleScript"); m._p.Name = name; m._src = fs.readFile(src .. "/" .. f); m.Parent = ac end
	end
	ac.Parent = services.ServerScriptService
	W.AC = env(ac).require(ac)
	W.mod = function(n) return ac:FindFirstChild(n)._mod end

	-- world helpers --------------------------------------------------------
	function W.part(name, pos, size, props)
		local p = new((props and props.Class) or "Part", { Name = name, Anchored = true, Size = size, CFrame = CF.new(pos) })
		for k, v in props or {} do if k ~= "Class" then p._p[k] = v end end
		p.Parent = workspace
		return p
	end

	-- clients --------------------------------------------------------------
	local uid = 0
	function W.spawnChar(c, at)
		local old = c.plr._p.Character
		if old then c.plr.CharacterRemoving:Fire(old); old:Destroy() end
		local char = new("Model", { Name = c.plr._p.Name })
		local root = new("Part", { Name = "HumanoidRootPart", Size = V3.new(2, 2, 1), CFrame = CF.new(at or c.spawn), Owner = c.plr })
		root.Parent = char
		local hum = new("Humanoid", { Name = "Humanoid", WalkSpeed = 16, JumpPower = 50, JumpHeight = 7.2, UseJumpPower = false, Health = 100, MaxHealth = 100, HipHeight = 2, RigType = Enum.HumanoidRigType.R15 })
		hum.Parent = char
		c.char, c.root, c.hum = char, root, hum
		c.pos, c.vel, c.rot = at or c.spawn, V3.zero, CF.new()
		c.sent = {}
		root._onset = function(k, v)
			if k == "CFrame" then
				task.delay(c.ping, function() if c.root == root then c.sent = {}; c.pos = v.Position; c.vel = V3.zero; c.corrected = (c.corrected or 0) + 1; c.goal = v.Position end end)
			elseif k == "Anchored" then
				task.delay(c.ping, function() c.anchored = v end)
			elseif k == "AssemblyLinearVelocity" and v.Magnitude > 0.01 then
				task.delay(c.ping, function() if c.root == root then c.vel = v; c.push = V3.new(v.X, 0, v.Z); c.thrown = (c.thrown or 0) + 1 end end)
			end
		end
		c.plr._p.Character = char
		char.Parent = workspace
		c.plr.CharacterAdded:Fire(char)
	end
	function W.join(name, at, ping)
		uid += 1
		local plr = new("Player", { Name = name, UserId = uid, GameplayPaused = false })
		local c = { plr = plr, ping = ping or 0.05, spawn = at, aimOn = true, aimEvery = 0.1, aimAt = 0, banme = true, dir = V3.new(0, 0, 0), look = V3.new(0, 0, -1), choke = false }
		W.clients[plr] = c
		plr.Parent = Players
		Players.PlayerAdded:Fire(plr)
		W.spawnChar(c, at)
		if W.realClient then W.startClient(c) end
		return c
	end
	function W.leave(c)
		if not c.plr._p.Parent then return end
		c.gone = true
		c.plr.CharacterRemoving:Fire(c.char)
		c.plr.Parent = nil
		Players.PlayerRemoving:Fire(c.plr)
		c.char:Destroy()
	end
	function W.send(c, remote, ...) -- client to server
		if W.loss and remote == W.aim and math.random() < W.loss then return end
		local args = table.pack(...)
		if W.realClient and remote == W.aim and args.n == 3 then c.rewrite = true; c.n += 1; args = table.pack(args[1], args[2], args[3], c.n, c.n * 3) end
		task.delay(c.ping, function() if not c.gone then remote.OnServerEvent:Fire(c.plr, table.unpack(args, 1, args.n)) end end)
	end

	-- real client script, seen through a per client view ---------------------
	local clientPath = src .. "/../../client/Main.client.luau"
	local clientSrc = if fs.isFile(clientPath) and fs.readFile(clientPath):find("PointerAction") then fs.readFile(clientPath) else nil
	W.realClient = clientSrc ~= nil
	local fakeEnum = setmetatable({}, { __index = function(e, k) local g = setmetatable({}, { __index = function(g2, n) local item = { k = k, n = n }; rawset(g2, n, item); return item end }); rawset(e, k, g); return g end })
	W.fakeEnum = fakeEnum
	function W.startClient(c)
		c.over, c.extra, c.n = {}, {}, 0
		c.input, c.keys = c.input or "MouseMovement", {}
		local cache, wrap = {}, nil
		local fired = signal()
		c.onclient = fired
		local pm = {}
		local function unwrap(v)
			if getmetatable(v :: any) == pm then return rawget(v, "_i") end
			if type(v) == "table" and getmetatable(v) == nil then local o = {}; for k, x in v do o[k] = unwrap(x) end return o end
			return v
		end
		function wrap(v)
			if isInst(v) then local p = cache[v]; if not p then p = setmetatable({ _i = v }, pm); cache[v] = p end return p end
			if type(v) == "table" and getmetatable(v) == nil then local o = {}; for k, x in v do o[k] = wrap(x) end return o end
			return v
		end
		local cam = setmetatable({}, { __index = function(_, k)
			if k == "CFrame" then return { Position = c.eye or c.pos + V3.new(0, 1.5, 0), LookVector = c.look } end
			if k == "ViewportPointToRay" then return function() return { Origin = c.eye or c.pos + V3.new(0, 1.5, 0), Direction = c.look } end end
			return nil
		end })
		local uis = { InputChanged = signal(), PointerAction = signal(), VREnabled = false }
		c.uis = uis
		function uis.GetLastInputType() return fakeEnum.UserInputType[c.input] end
		function uis.IsKeyDown(_, k) return c.keys[k.n] == true end
		function uis.GetMouseLocation() return { X = 0, Y = 0 } end
		pm.__index = function(p, k)
			local i = rawget(p, "_i")
			local o = c.over[i]
			if o and o[k] ~= nil then return o[k] end
			if k == "LocalPlayer" then return wrap(c.plr) end
			if k == "CurrentCamera" then return cam end
			if k == "OnClientEvent" then return fired end
			if k == "GetService" then return function(_, n) if n == "UserInputService" then return uis elseif n == "StarterGui" then return { SetCore = function() end } end return wrap(services[n]) end end
			if k == "FireServer" then return function(_, ...)
				local args = table.pack(...)
				for a = 1, args.n do args[a] = unwrap(args[a]) end
				if i == W.aim then
					if c.tamper then c.tamper(args) end
					c.aimAt = W.now
					if c.rewrite then c.n += 1; args[4] = c.n else c.n = args[4] end
					if not c.aimOn then return end
					if c.choke then c.held = c.held or {}; table.insert(c.held, args) return end
				elseif i == W.banMe then
					while c.asleep do task.wait(0.1) end
					if not c.banme then return end
					if c.rewrite then args[2] = c.n end
				end
				W.send(c, i, table.unpack(args, 1, args.n))
			end end
			if k == "GetDescendants" then return function() local l = wrap(i:GetDescendants()); for _, x in c.extra do table.insert(l, x) end return l end end
			if k == "IsA" then return function(_, n) return i:IsA(n) or (n == "UnreliableRemoteEvent" and i._p.ClassName == n) end end
			local v = i[k]
			if type(v) == "function" then return function(_, ...) return wrap(v(i, ...)) end end
			return wrap(v)
		end
		pm.__eq = function(a, b) return rawget(a, "_i") == rawget(b, "_i") end
		local e = { game = wrap(game), workspace = wrap(workspace), Enum = fakeEnum, task = task, Vector3 = V3,
			typeof = function(v) if getmetatable(v :: any) == pm then return "Instance" end return typeof(v) end,
			pcall = function(f, ...) local r = table.pack(pcall(f, ...)); if not r[1] then table.insert(W.errors, "client: " .. tostring(r[2])); print("CLIENT ERROR", r[2]) end return table.unpack(r, 1, r.n) end }
		task.spawn(luau.load(clientSrc, { debugName = "Client", environment = e }))
	end

	-- honest controller ----------------------------------------------------
	local function params(c) return { RespectCanCollide = true, FilterDescendantsInstances = { c.char } } end
	function W.physics(c, dt)
		if c.anchored then return end
		local rp = params(c)
		local speed = c.speed or c.hum._p.WalkSpeed
		local move = c.dir * speed * dt
		if c.push then
			move += c.push * dt
			c.push *= math.exp(-dt / (if c.ground then 0.12 else 1.2))
			if c.push.Magnitude < 1 then c.push = nil end
		end
		if move.Magnitude > 0 then
			for _, y in { -1.5, 0, 1.5 } do
				if cast(c.pos + V3.new(0, y, 0), move.Unit * (move.Magnitude + 1), rp) then move = V3.zero break end
			end
		end
		local vy = c.vel.Y - 196.2 * dt
		local pos = c.pos + move + V3.new(0, vy * dt, 0)
		local hit = nil
		for _, off in { V3.zero, V3.new(0.9, 0, 0), V3.new(-0.9, 0, 0), V3.new(0, 0, 0.9), V3.new(0, 0, -0.9) } do
			local h = cast(pos + off + V3.new(0, 0.5, 0), V3.new(0, -3.5 + math.min(0, vy * dt), 0), rp)
			if h and (not hit or h.Position.Y > hit.Position.Y) then hit = h end
		end
		c.ground = hit and hit.Instance
		if hit and vy <= 0 then
			if hit.Instance._last then pos += hit.Instance._last * dt end
			pos = V3.new(pos.X, hit.Position.Y + 3, pos.Z)
			vy = 0
			if c.jump then vy = math.sqrt(2 * 196.2 * c.hum._p.JumpHeight); c.jump = false end
		end
		c.pos, c.vel = pos, V3.new(move.X / dt, vy, move.Z / dt)
	end

	local banMe, aim
	function W.start()
		W.AC.onFlag(function(plr, reason, info, sum, inc)
			table.insert(W.flags, { t = W.now - 1000, plr = plr, reason = reason, info = info, points = inc.points })
			if W.loud then print(string.format("  FLAG %.2f %s %s %s +%.2f", W.now - 1000, plr.Name, reason, tostring(info), inc.points)) end
		end)
		W.AC.start()
		local Net = W.mod("Net")
		banMe, aim = Net.banMe, Net.aim
		W.aim, W.banMe = aim, banMe
		banMe._onclient = function(c, v) if W.realClient then task.delay(c.ping, function() c.onclient:Fire(v) end) return end task.delay(c.ping, function() while c.asleep do task.wait(0.1) end if type(v) == "number" and c.banme then W.send(c, banMe, v) end end) end
	end

	function W.step(dt)
		dt = dt or 1 / 60
		W.now += dt
		local due = {}
		for i = #queue, 1, -1 do if queue[i].at <= W.now then table.insert(due, table.remove(queue, i)) end end
		table.sort(due, function(a, b) return a.at < b.at end)
		for _, q in due do q.f() end
		for _, c in W.clients do
			if c.gone then continue end
			if c.control then c.control(c, dt) else W.physics(c, dt) end
			table.insert(c.sent, { t = W.now, pos = c.pos, rot = c.rot, vel = c.vel, spin = c.spin })
			local pick
			local extra = 0
			if W.rough then
				if W.now > (c.jitAt or 0) then c.jitAt = W.now + 0.05 + math.random() * 0.3; c.jit = math.random() ^ 2 * 0.09 end
				extra = c.jit
			end
			if not W.rough or W.now >= (c.sendAt or 0) then
				if W.rough then c.sendAt = W.now + 0.045 end
				while c.sent[1] and c.sent[1].t <= W.now - c.ping - extra do pick = table.remove(c.sent, 1) end
			end
			if pick and W.loss and math.random() < W.loss then pick = nil end
			if pick and not c.choke and c.root._p.Parent and not c.root._p.Anchored then
				c.root._p.CFrame = c.rot.Rotation + pick.pos -- physics replication, no Changed signal
				c.root._p.AssemblyLinearVelocity = pick.vel
				c.root._p.AssemblyAngularVelocity = pick.spin or V3.zero
			end
			if W.realClient then
				if c.held and not c.choke then for _, a in c.held do W.send(c, aim, table.unpack(a, 1, a.n)) end; c.held = nil end
				if c.look ~= c.lastLook then c.lastLook = c.look; if not c.nohands then c.uis.InputChanged:Fire() end end
			elseif c.aimOn and not c.choke and W.now - c.aimAt >= c.aimEvery and c.hum._p.Health > 0 then
				c.aimAt = W.now
				W.send(c, aim, c.pos + V3.new(0, 1.5, 0), c.look, false)
			end
		end
		services.RunService.PostSimulation:Fire(dt)
		services.RunService.Heartbeat:Fire(dt)
	end
	function W.run(seconds, fn)
		local stop = W.now + seconds
		while W.now < stop do if fn then fn() end W.step() end
	end
	function W.count(c, reason)
		local n = 0
		for _, f in W.flags do if f.plr == c.plr and (not reason or f.reason == reason) then n += 1 end end
		return n
	end
	function W.list(c)
		local o, s = {}, {}
		for _, f in W.flags do if f.plr == c.plr then o[f.reason] = (o[f.reason] or 0) + 1 end end
		for k, n in o do table.insert(s, k .. "x" .. n) end
		table.sort(s)
		return if #s > 0 then table.concat(s, " ") else "no flags"
	end
	function W.tool(c, name) local t = new("Tool", { Name = name }); t.Parent = c.char; return t end
	W.V3, W.CF, W.Enum = V3, CF, Enum
	return W
end
