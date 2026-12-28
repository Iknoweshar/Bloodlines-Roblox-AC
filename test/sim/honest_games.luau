local process = require("@lune/process")
local engine = require("./engine")
local src, only = (process.args[1] or "src/server/AntiCheat"), process.args[2]
local V, C
local bad = 0
local F = 1 / 60
local function case(name, fn, noFloor, tweak)
	if only and not name:find(only, 1, true) then return end
	math.randomseed(tonumber(process.env.SEED or "5"))
	local W = engine(src, function(c) c.mode = "ban"; if tweak then tweak(c) end end)
	V, C = W.V3, W.CF; W.loud = only ~= nil
	if not noFloor then W.part("Floor", V.new(0, -5, 0), V.new(8000, 10, 8000)) end; W.start()
	local c, extra = fn(W)
	local clean = W.count(c) == 0 and not extra and #W.errors == 0
	if not clean then bad += 1 end
	print(string.format("%s %-36s %s %s%s", if clean then "ok  " else "FLAG", name, W.list(c), extra or "", if c.gone then " REMOVED" else ""))
end
local function roam(W, c, secs, every, jump, each)
	local at = 0
	W.run(secs, function() if W.now > at then at = W.now + every * (0.5 + math.random()); local a = math.random() * 6.28; c.dir = V.new(math.cos(a), 0, math.sin(a)) end; if jump then c.jump = true end; if each then each() end end)
end
for _, p in { 0.04, 0.25 } do case("bunny hopping nonstop ping " .. p, function(W) local c = W.join("a", V.new(0, 3, 0), p); W.run(3); roam(W, c, 90, 1.5, true); return c end) end
for _, p in { 0.04, 0.3 } do case("sprint toggling 16 to 32 ping " .. p, function(W) local c = W.join("a", V.new(0, 3, 0), p); W.run(3); local at, fast = 0, false
	roam(W, c, 90, 1.5, false, function() if W.now > at then at = W.now + 1 + math.random() * 3; fast = not fast; local v = if fast then 32 else 16; c.hum.WalkSpeed = v; W.task.delay(p, function() c.speed = v end); c.speed = c.speed or 16 end; c.jump = math.random() < 0.02 end); return c end) end
case("super jump 50 studs", function(W) local c = W.join("a", V.new(0, 3, 0)); W.run(1); c.hum.JumpHeight = 50; W.run(2); roam(W, c, 60, 2, true); return c end)
case("low gravity", function(W) W.workspace._p.Gravity = 196.2; local c = W.join("a", V.new(0, 3, 0)); W.run(3); roam(W, c, 30, 1, true); return c end)
case("7 stud ledges", function(W) for i = 1, 8 do W.part("L", V.new(i * 12, i * 6.8 / 2, 0), V.new(12, i * 6.8, 30)) end; local c = W.join("a", V.new(0, 3, 0)); W.run(3); c.dir = V.new(1, 0, 0); W.run(12, function() if c.pos.X > 100 then c.dir = V.zero end; c.jump = true end); return c, if c.pos.Y < 40 then "did not climb " .. tostring(c.pos) else nil end)
case("max distance gap jumps", function(W) for i = 0, 40 do W.part("P", V.new(i * 14, -1, 0), V.new(6, 2, 6)) end; local c = W.join("a", V.new(0, 3, 0), 0.1); W.run(3); c.dir = V.new(1, 0, 0); W.run(30, function() c.jump = c.pos.X % 14 > 2.6 and c.pos.X % 14 < 3.4; if c.pos.X > 555 then c.dir = V.zero end end); return c, if c.pos.Y < 0 then "fell at " .. tostring(c.pos) else nil end, true)
case("ramp up and down", function(W) local r = W.part("Ramp", V.new(40, 8, 0), V.new(60, 1, 20)); r._p.CFrame = C.new(40, 8, 0) * C.Angles(0, 0, math.rad(20)); local c = W.join("a", V.new(0, 3, 0)); W.run(3); c.dir = V.new(1, 0, 0); W.run(5); c.dir = V.new(-1, 0, 0); W.run(5); return c end)
case("fall 400", function(W) W.part("T", V.new(0, 399, 0), V.new(10, 2, 10)); local c = W.join("a", V.new(0, 403, 0), 0.1); W.run(3); c.dir = V.new(1, 0, 0); W.run(6); return c, if c.pos.Y > 5 then "not down" else nil end)
case("narrow doors at angles", function(W) for i = 1, 6 do local x = i * 12; W.part("W", V.new(x, 10, 31.2), V.new(1, 20, 60)); W.part("W", V.new(x, 10, -31.2), V.new(1, 20, 60)) end
	local c = W.join("a", V.new(5, 3, 0), 0.1); W.run(3); local n, dir = 0, 1; local goal = 1
	W.run(90, function() -- weave: aim at each door from an angle
		local i = math.floor(c.pos.X / 12) + (if dir > 0 then 1 else 0); local dx = i * 12; local near = math.abs(c.pos.X - dx) < 2.5
		local tz = if near then 0 elseif math.abs(c.pos.X - dx) > 7 then 5 * ((i % 2) * 2 - 1) else 0
		local to = V.new(dx + dir * 2, 0, tz) - V.new(c.pos.X, 0, c.pos.Z); if to.Magnitude > 0.1 then c.dir = to.Unit end
		if c.pos.X > 78 then dir = -1 elseif c.pos.X < 6 then dir = 1 end end)
	return c end)
case("corridor with pillars, laggy", function(W) for i = 0, 30 do W.part("P", V.new(i * 7, 10, (i % 3 - 1) * 4), V.new(1.5, 20, 1.5)) end; local c = W.join("a", V.new(3, 3, 0), 0.15); W.run(3); local s = W.now; roam(W, c, 90, 0.8, false, function() c.choke = (W.now - s) % 9 > 8.6 end); return c end)
case("launch pad 120 up by velocity", function(W) local c = W.join("a", V.new(0, 3, 0), 0.08); W.run(3); for _ = 1, 4 do c.root.AssemblyLinearVelocity = V.new(0, 120, 0); W.run(c.ping); c.vel = V.new(0, 120, 0); c.dir = V.new(1, 0, 0); W.run(4) end; return c end)
case("explosion throws sideways", function(W) local c = W.join("a", V.new(0, 3, 0), 0.08); W.run(3); for i = 1, 4 do local e = W.new("Explosion", { BlastPressure = 5e5, BlastRadius = 8 }); e._p.Position = c.pos - V.new(4, 2, 0); e.Parent = W.workspace; W.run(c.ping); c.vel = V.new(0, 70, 0); c.dir = V.new(1, 0, 0); c.speed = 70; W.run(0.7); c.speed = nil; c.dir = V.zero; W.run(3) end; return c end)
case("fast lift down 40 a second", function(W) local l = W.part("Lift", V.new(0, 200, 0), V.new(14, 1, 14)); local c = W.join("a", V.new(0, 203.5, 0)); W.run(3); l._last = V.new(0, -40, 0); W.run(4.5, function() l.CFrame = C.new(0, l.CFrame.Position.Y - 40 * F, 0); c.pos = V.new(c.pos.X, l.CFrame.Position.Y + 3.5, c.pos.Z) end); l._last = V.zero; W.run(2); return c end)
case("conveyor at 25", function(W) local b = W.part("Belt", V.new(0, 0.5, 0), V.new(10, 1, 2000)); b._p.AssemblyLinearVelocity = V.new(0, 0, 25); b._last = V.new(0, 0, 25); local c = W.join("a", V.new(0, 4, 0)); W.run(20); return c end)
case("off a moving train", function(W) local t = W.part("Train", V.new(0, 0.5, 0), V.new(14, 1, 40)); local c = W.join("a", V.new(0, 4, 0)); W.run(3); t._last = V.new(0, 0, 60); W.run(5, function() t.CFrame = C.new(0, 0.5, t.CFrame.Position.Z + 1) end); c.dir = V.new(1, 0, 0); W.run(5, function() t.CFrame = C.new(0, 0.5, t.CFrame.Position.Z + 1) end); return c end)
local function car(W, c, class) local s = W.part("DriveSeat", c.pos + V.new(0, 0, 4), V.new(2, 1, 2), { Class = class or "VehicleSeat", Anchored = false }); c.hum.SeatPart = s; s._p.Occupant = c.hum; s._p.Owner = c.plr; c.pos += V.new(0, 1, 4); return s end
case("sports car 0 to 200 and back", function(W) local c = W.join("a", V.new(0, 3, 0), 0.08); W.run(3); local s = car(W, c); local v, a = 0, 0
	c.control = function(c, dt) a += dt; local want = if a % 8 < 4 then 200 else 0; v += math.clamp(want - v, -150 * dt, 90 * dt); c.pos += V.new(0, 0, v * dt); s._p.CFrame = C.new(c.pos - V.new(0, 2, 0)) end; W.run(40); c.hum.SeatPart = nil; s._p.Occupant = nil; c.control = nil; W.run(3); return c end)
case("car jumps off a ramp and a cliff", function(W) W.part("Plateau", V.new(0, 50, 0), V.new(40, 100, 400)); local c = W.join("a", V.new(0, 103, -190), 0.08); W.run(3); local s = car(W, c); local v, vy = 0, 0
	c.control = function(c, dt) v = math.min(120, v + 60 * dt); local g = W.cast(c.pos, V.new(0, -3.2, 0), { FilterDescendantsInstances = { c.char, s } }); if g and vy <= 0 then vy = 0; if c.pos.Z > 150 and c.pos.Z < 154 then vy = 60 end else vy -= 196.2 * dt end; c.pos += V.new(0, vy * dt, v * dt); if c.pos.Y < 3 then c.pos = V.new(c.pos.X, 3, c.pos.Z); vy = 0 end; s._p.CFrame = C.new(c.pos - V.new(0, 2, 0)) end
	W.run(14); return c end)
case("car with lag spikes", function(W) local c = W.join("a", V.new(0, 3, 0), 0.1); W.run(3); local s = car(W, c); local v = 0; local t0 = W.now
	c.control = function(c, dt) v = math.min(110, v + 60 * dt); c.pos += V.new(0, 0, v * dt); s._p.CFrame = C.new(c.pos - V.new(0, 2, 0)) end; W.run(30, function() c.choke = (W.now - t0) % 7 > 6.2 end); return c end)
case("tall ship, wheel 34 studs up", function(W) local c = W.join("a", V.new(0, 3, 0), 0.08); W.run(3); local s = car(W, c); s._p.Size = V.new(10, 60, 20); s._p.CFrame = C.new(0, 34, 30); c.pos = V.new(0, 66, 30); W.AC.teleport(c.plr, C.new(0, 66, 30)); local v = 0
	c.control = function(c, dt) v = math.min(60, v + 20 * dt); c.pos += V.new(0, 0, v * dt); s._p.CFrame = C.new(c.pos - V.new(0, 32, 0)) end; W.run(25); return c end)
case("plane with a mover", function(W) local c = W.join("a", V.new(0, 3, 0), 0.08); W.run(3); local s = car(W, c); W.new("LinearVelocity", { VectorVelocity = V.zero, LineVelocity = 0, PlaneVelocity = V.zero }).Parent = s; local v = 0
	c.control = function(c, dt) v = math.min(150, v + 50 * dt); c.pos += V.new(0, if v > 80 then 40 * dt else 0, v * dt); s._p.CFrame = C.new(c.pos - V.new(0, 2, 0)) end; W.run(15); return c end)
case("prompt seats you 20 studs off, table between", function(W) W.part("Table", V.new(10, 1.5, 0), V.new(6, 3, 6)); local s = W.part("Chair", V.new(20, 1, 0), V.new(2, 1, 2), { Class = "Seat" }); local c = W.join("a", V.new(0, 3, 0)); W.run(3); c.hum.SeatPart = s; c.pos = V.new(20, 3.5, 0); c.control = function() end; W.run(3); c.control = nil; c.hum.SeatPart = nil; W.run(2); return c end)
case("lag while crossing a bridge", function(W) W.part("A", V.new(0, -5, 0), V.new(20, 10, 20)); W.part("Bridge", V.new(60, -1, 0), V.new(110, 2, 5)); local c = W.join("a", V.new(5, 3, 0), 0.1); W.run(3); c.dir = V.new(1, 0, 0); W.run(1); c.choke = true; W.run(2.5); c.choke = false; W.run(1.5); c.dir = V.zero; W.run(2); return c end, true)
case("lag in the middle of a jump over a gap", function(W) W.part("A", V.new(0, -5, 0), V.new(20, 10, 20)); W.part("B", V.new(27, -5, 0), V.new(20, 10, 20)); local c = W.join("a", V.new(0, 3, 0), 0.1); W.run(3); c.dir = V.new(1, 0, 0); W.run(4, function() if c.pos.X > 9 and c.pos.X < 10 then c.jump = true end; c.choke = c.pos.X > 11 and c.pos.X < 22; if c.pos.X > 30 then c.dir = V.zero end end); return c, if c.pos.Y < 0 then "fell" else nil end, true)
print(bad .. " bad")
