local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")

local Aim = require(script.Parent.Aim)
local Config = require(script.Parent.Config)
local Flags = require(script.Parent.Flags)
local Movement = require(script.Parent.Movement)
local Rate = require(script.Parent.Rate)
local Surroundings = require(script.Parent.Surroundings)
local Types = require(script.Parent.Types)

type Body = Types.Body
export type Weapon = {
	kind: string,
	damage: number,
	headDamage: number?,
	range: number,
	cooldown: number,
	angle: number?,
	targets: number?,
	ammo: number?,
	reload: number?,
	draw: number?,
	spread: number?,
	strict: boolean?,
	when: ((Player) -> boolean)?,
	damageFor: ((Player, Model, number) -> number)?,
}
type State = { ready: number, ammo: number?, reload: number?, early: { number } }
type Hit = { target: Model, head: boolean, damage: number }

local HEAD = Vector3.new(0, 1.5, 0)

local Combat = {}
local bodies: { [Player]: Body } = {}
local weapons: { [string]: Weapon } = {}
local used: { [Player]: { name: string, at: number } } = {}
local states: { [Player]: { [string]: State } } = {}

local function stateFor(plr: Player, name: string): State
	local mine = states[plr]
	if not mine then
		mine = {}
		states[plr] = mine
	end
	local st = mine[name]
	if not st then
		local fresh: State = { ready = 0, ammo = nil, reload = nil, early = {} }
		mine[name] = fresh
		return fresh
	end
	return st
end

local function cooled(plr: Player, st: State, name: string, cooldown: number, now: number, strict: boolean?): boolean
	if Rate.open(st.ready, now) then
		st.ready = Rate.after(st.ready, now, cooldown)
		return true
	end
	if strict and st.ready - now > cooldown * 0.5 + 0.15 then
		table.insert(st.early, now)
		while now - st.early[1] > Config.refuseWindow do
			table.remove(st.early, 1)
		end
		if #st.early >= Config.earlyLimit then
			table.clear(st.early)
			Flags.add(plr, "rapid", name)
		end
	end
	return false
end

local function reloaded(st: State, w: Weapon, equipped: number, now: number)
	local began = st.reload
	if not began then
		return
	end
	if equipped > began then
		st.reload = nil
	elseif Rate.open(began + (w.reload or 0), now) then
		st.reload = nil
		st.ammo = nil
	end
end

local function clear(s: Body, target: Model, from: Vector3, to: Vector3): boolean
	local skip: { Instance } = { target }
	for _, plr in Players:GetPlayers() do
		if plr.Character then
			table.insert(skip, plr.Character)
		end
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = skip
	params.RespectCanCollide = true
	params.CollisionGroup = s.root.CollisionGroup
	return workspace:Raycast(from, to - from, params) == nil
		or workspace:Raycast(from + HEAD, to - from, params) == nil
end

local function measure(char: Model, from: Vector3): (number, Vector3)
	local cf, size = char:GetBoundingBox()
	return Surroundings.gap(cf, size, from), cf.Position
end

local function holding(plr: Player, tool: any): Body?
	local s = bodies[plr]
	if not s or s.hum.Health <= 0 or Flags.restricted(plr) then
		return nil
	end
	if typeof(tool) ~= "Instance" or not tool:IsA("Tool") or tool.Parent ~= s.char or s.tools > 1 then
		return nil
	end
	return s
end

local function swing(plr: Player, s: Body, w: Weapon, from: Vector3, now: number): { Hit }
	local found: { { char: Model, dist: number } } = {}
	local look = s.root.CFrame.LookVector
	local limit = math.cos(math.rad(math.min(180, (w.angle or 120) / 2 + 15)))
	local back = now - 0.2 - math.min(plr:GetNetworkPing(), 0.4)

	local function try(char: Model, dist: number, pos: Vector3)
		if dist > w.range + 2 then
			return
		end
		local flat = Vector3.new(pos.X - from.X, 0, pos.Z - from.Z)
		if flat.Magnitude > 2 and flat.Unit:Dot(look) < limit then
			return
		end
		if clear(s, char, from, pos) then
			table.insert(found, { char = char, dist = dist })
		end
	end

	for other, body in bodies do
		if other ~= plr and body.hum.Health > 0 and Aim.isEnemy(plr, other) then
			try(body.char, Movement.nearest(body, from, back))
		end
	end
	for _, char in CollectionService:GetTagged(Config.targetTag) do
		local hum = char:FindFirstChildOfClass("Humanoid")
		if hum and hum.Health > 0 and char:IsA("Model") and char:IsDescendantOf(workspace) then
			try(char, measure(char, from))
		end
	end

	table.sort(found, function(a, b)
		return a.dist < b.dist
	end)
	local hits: { Hit } = {}
	for i = 1, math.min(#found, w.targets or 1) do
		table.insert(hits, { target = found[i].char, head = false, damage = w.damage })
	end
	return hits
end

function Combat.weapon(name: string, spec: Weapon)
	assert(spec.kind == "gun" or spec.kind == "melee", "weapon kind must be gun or melee")
	assert(spec.damage and spec.range and spec.cooldown, "weapon needs damage, range and cooldown")
	weapons[name] = spec
end

function Combat.attack(plr: Player, tool: Tool, from: Vector3?, dir: Vector3?): { Hit }
	local s = holding(plr, tool)
	local w = weapons[if s then tool.Name else ""]
	if not s or not w or (w.when and not w.when(plr)) then
		return {}
	end
	local now = os.clock()
	if not Rate.open((s.equipped[tool] or 0) + (w.draw or 0), now) then
		return {}
	end
	local pos = Movement.verify(s, now)
	if not pos then
		return {}
	end

	local other = used[plr]
	if other and other.name ~= tool.Name and now - other.at < Config.swapDelay then
		return {}
	end

	local st = stateFor(plr, tool.Name)
	reloaded(st, w, s.equipped[tool] or 0, now)
	local left = st.ammo or w.ammo or 1
	if st.reload or left <= 0 or not cooled(plr, st, tool.Name, w.cooldown, now, w.strict) then
		return {}
	end
	used[plr] = { name = tool.Name, at = now }
	if w.ammo then
		st.ammo = left - 1
	end

	local hits: { Hit } = {}
	if w.kind == "gun" then
		local shot = if from and dir then Aim.shoot(plr, from, dir, { range = w.range, spread = w.spread }) else nil
		if shot and shot.target then
			hits = {
				{
					target = shot.target,
					head = shot.head,
					damage = if shot.head then w.headDamage or w.damage else w.damage,
				},
			}
		end
	else
		hits = swing(plr, s, w, pos, now)
	end

	for _, hit in hits do
		local hum = hit.target:FindFirstChildOfClass("Humanoid")
		if w.damageFor then
			hit.damage = w.damageFor(plr, hit.target, hit.damage)
		end
		if hum and hum.Health > 0 and hit.damage > 0 then
			hum:TakeDamage(hit.damage)
		end
	end
	return hits
end

function Combat.reload(plr: Player, tool: Tool): boolean
	local s = holding(plr, tool)
	local w = weapons[if s then tool.Name else ""]
	if not s or not w or not w.ammo then
		return false
	end
	local now = os.clock()
	local st = stateFor(plr, tool.Name)
	reloaded(st, w, s.equipped[tool] or 0, now)
	if st.reload or (st.ammo or w.ammo) >= w.ammo then
		return false
	end
	st.reload = now
	return true
end

function Combat.ammo(plr: Player, name: string): number
	local w = weapons[name]
	if not w or not w.ammo then
		return 0
	end
	local st = stateFor(plr, name)
	local s = bodies[plr]
	local tool = s and s.char:FindFirstChild(name)
	if s and tool then
		reloaded(st, w, s.equipped[tool] or 0, os.clock())
	end
	return st.ammo or w.ammo
end

function Combat.respawned(plr: Player)
	for _, st in states[plr] or {} do
		st.ammo = nil
		st.reload = nil
	end
end

function Combat.canUse(plr: Player, tool: Tool, cooldown: number): boolean
	if not holding(plr, tool) then
		return false
	end
	return cooled(plr, stateFor(plr, tool.Name), tool.Name, cooldown, os.clock(), false)
end

function Combat.canHit(plr: Player, target: Model, range: number): boolean
	local s = bodies[plr]
	if not s or target == s.char or not target:IsDescendantOf(workspace) or Flags.restricted(plr) then
		return false
	end
	local now = os.clock()
	local from = Movement.verify(s, now)
	if not from then
		return false
	end

	local victim = Players:GetPlayerFromCharacter(target)
	local v = victim and bodies[victim]
	local dist, pos = 0, from
	if not v then
		dist, pos = measure(target, from)
	else
		dist, pos = Movement.nearest(v, from, now - 0.2 - math.min(plr:GetNetworkPing(), 0.4))
	end
	if dist > range + 3 then
		if dist > range * 1.5 + 8 then
			Flags.add(plr, "reach", string.format("%.0f/%.0f", dist, range))
		end
		return false
	end
	return clear(s, target, from, pos)
end

function Combat.start(list: { [Player]: Body })
	bodies = list
end

Players.PlayerRemoving:Connect(function(plr)
	states[plr] = nil
	used[plr] = nil
end)

return Combat
