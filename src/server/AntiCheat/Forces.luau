local Config = require(script.Parent.Config)
local Types = require(script.Parent.Types)

type Body = Types.Body

local classes = {
	"BodyVelocity",
	"BodyPosition",
	"BodyForce",
	"BodyThrust",
	"RocketPropulsion",
	"LinearVelocity",
	"VectorForce",
	"LineForce",
	"AlignPosition",
}

local Forces = {}

function Forces.lifts(v: Instance): boolean
	for _, class in classes do
		if v:IsA(class) then
			return true
		end
	end
	return false
end

local function note(s: Body, v: Instance)
	if Forces.lifts(v) then
		s.movers[v] = true
	end
end

function Forces.watch(s: Body)
	for _, v in s.char:GetDescendants() do
		note(s, v)
	end
	table.insert(s.conns, s.char.DescendantAdded:Connect(function(v)
		note(s, v)
	end))
end

function Forces.push(s: Body, now: number, speed: number, seconds: number)
	s.pushSpeed = math.max(speed, if now < s.pushUntil then s.pushSpeed else 0)
	s.pushUntil = math.max(s.pushUntil, now + seconds)
end

local function straightUp(s: Body, force: Vector3): number?
	if math.abs(force.X) + math.abs(force.Z) > 1 then
		return nil
	end
	return force.Y / math.max(s.root.AssemblyMass, 0.1)
end

local function strength(s: Body, v: Instance): (number, number)
	if v:IsA("Constraint") and not v.Enabled then
		return 0, 0
	end
	local speed, lift = Config.pushSpeed, nil
	if v:IsA("BodyVelocity") then
		speed = if v.MaxForce.Magnitude > 0 then v.Velocity.Magnitude * 1.2 + 10 else 0
	elseif v:IsA("LinearVelocity") then
		speed = math.max(v.VectorVelocity.Magnitude, math.abs(v.LineVelocity), v.PlaneVelocity.Magnitude) * 1.2 + 10
	elseif v:IsA("BodyForce") then
		lift = straightUp(s, v.Force)
	elseif v:IsA("VectorForce") and v.RelativeTo == Enum.ActuatorRelativeTo.World then
		lift = straightUp(s, v.Force)
	end
	if lift and lift < workspace.Gravity then
		return 0, lift
	end
	return speed, 0
end

function Forces.step(s: Body, now: number)
	local float = 0
	for v in s.movers do
		if not v:IsDescendantOf(s.char) then
			s.movers[v] = nil
			continue
		end
		local speed, lift = strength(s, v)
		float += lift
		if speed > 0 then
			Forces.push(s, now, speed, 1.5)
		end
	end
	if float >= s.float or now - s.floatAt > 1.5 then
		s.float = float
		s.floatAt = now
	end
end

function Forces.blast(bodies: { [Player]: Body }, v: Explosion, now: number)
	if v.BlastPressure <= 0 then
		return
	end
	for _, s in bodies do
		if (s.last - v.Position).Magnitude < v.BlastRadius + 10 then
			Forces.push(s, now, Config.pushSpeed, 3)
		end
	end
end

return Forces
