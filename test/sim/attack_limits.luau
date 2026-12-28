-- movement attacks that stay under the limits. won = real advantage without being stopped
local process = require("@lune/process")
local engine = require("./engine")
local src, only, mode = (process.args[1] or "src/server/AntiCheat"), process.args[2], process.args[3] or "restrict"
if only == "" then only = nil end
local V, C
local wins, total = 0, 0
local function case(name, fn, noFloor)
	if only and not name:find(only, 1, true) then return end
	math.randomseed(11)
	local W = engine(src, function(c) c.mode = mode end)
	V, C = W.V3, W.CF; W.loud = only ~= nil
	if not noFloor then W.part("Floor", V.new(0, -5, 0), V.new(8000, 10, 8000)) end
	W.start()
	local c, won, detail = fn(W)
	total += 1; if won then wins += 1 end
	print(string.format("%s %-34s %-44s | %s%s%s", if won then "CRACKED" else "stopped", name, detail or "", W.list(c), if c.gone then " (removed)" else "", if #W.errors > 0 then " ERR" else ""))
end
local F = 1 / 60
-- SPEED / TWEEN
for _, v in { 17.5, 18.4 } do
	case("tween at " .. v .. " (limit 16)", function(W) local c = W.join("x", V.new(0, 3, 0)); W.run(3)
		c.control = function(c, dt) if not c.anchored then c.pos += V.new(v * dt, 0, 0) end end; W.run(120)
		local got = c.root.Position.X; return c, got > 16.9 * 120 + 25, string.format("%.0f studs in 120s, legit is %d", got, 1920) end)
end
case("blink dodge 13 studs", function(W) local c = W.join("x", V.new(0, 3, 0)); W.run(3); local n, k = 0, 0
	c.control = function(c) k += 1; if k % 50 == 0 and not c.anchored then n += 1; c.pos += V.new(0, 0, if n % 2 == 0 then 13 else -13) end end
	W.run(30); return c, W.count(c) < 3 and n > 20, string.format("%d instant 13 stud blinks", n) end)
-- FLIGHT
case("hover, dip to the floor each 0.9s", function(W) local c = W.join("x", V.new(0, 3, 0)); W.run(3); local k, up = 0, 0
	c.control = function(c) k += 1; local p = k % 54; if not c.anchored then c.pos = V.new(c.pos.X + 15 * F, if p < 4 then 3 elseif p < 44 then 13 else math.max(3, 13 - ((p - 44) / 60) ^ 2 * 98), 0) end end
	W.run(30, function() if c.root.Position.Y > 9 then up += F end end); return c, up > 12, string.format("%.0fs of 30 at 10 studs up", up) end)
case("air bounce, never lands", function(W) local c = W.join("x", V.new(0, 3, 0)); W.run(3); local y, vy, air = 3, 53, 0
	c.control = function(c, dt) if c.anchored then return end vy -= 196.2 * dt; y += vy * dt; if y < 9 and vy < 0 then vy = 40 end; c.pos = V.new(c.pos.X + 15 * dt, y, 0) end
	W.run(30, function() if c.root.Position.Y > 6 then air += F end end); return c, air > 15, string.format("%.0fs of 30 off the ground", air) end)
case("float across a 24 stud gap", function(W)
	W.part("A", V.new(0, -5, 0), V.new(20, 10, 20)); W.part("B", V.new(44, -5, 0), V.new(20, 10, 20)); local c = W.join("x", V.new(0, 3, 0)); W.run(3); local x = 0
	c.control = function(c, dt) if c.anchored then return end x = math.min(44, x + 18.4 * dt); local over = x > 9 and x < 35; c.pos = V.new(x, if over then 13 - math.max(0, (x - 24) / 11) ^ 2 * 9 else 3, 0) end
	W.run(8); return c, c.root.Position.X > 35 and c.root.Position.Y > 1, string.format("x=%.0f, a real jump clears 9", c.root.Position.X) end, true)
case("slow fall from a tower", function(W) W.part("Tower", V.new(0, 199, 0), V.new(10, 2, 10)); local c = W.join("x", V.new(0, 203, 0)); W.run(3); local slow = 0
	c.control = function(c, dt) if not c.anchored then c.pos = V.new(12, math.max(3, c.pos.Y - 20 * dt), 0) end end
	W.run(12, function() local y = c.root.Position.Y; if y > 20 and y < 195 then slow += F end end); return c, slow > 6, string.format("%.1fs in the air, a real fall takes 1.4s", slow) end)
case("fly a car", function(W) local s = W.part("DriveSeat", V.new(4, 2, 0), V.new(2, 1, 2), { Class = "VehicleSeat", Anchored = false }); local c = W.join("x", V.new(0, 3, 0)); W.run(3)
	c.hum.SeatPart = s; s._p.Occupant = c.hum; s._p.Owner = c.plr; c.pos = V.new(4, 4, 0); W.run(0.5, function() c.pos = V.new(4, 4, 0) end); local t, up = 0, 0
	c.control = function(c, dt) if c.anchored then return end t += dt; c.pos = V.new(4, math.min(200, 4 + t * 40), t * 120); s._p.CFrame = C.new(c.pos - V.new(0, 2, 0)) end
	W.run(20, function() if c.root.Position.Y > 40 then up += F end end); return c, up > 8, string.format("%.0fs of 20 above 40 studs", up) end)
case("teleport a car", function(W) local s = W.part("DriveSeat", V.new(4, 2, 0), V.new(2, 1, 2), { Class = "VehicleSeat", Anchored = false }); local c = W.join("x", V.new(0, 3, 0)); W.run(3)
	c.hum.SeatPart = s; s._p.Occupant = c.hum; s._p.Owner = c.plr; local x, k = 4, 0; local from = 0
	c.control = function(c) if c.anchored then return end k += 1; if k % 60 == 0 then x += 170 end; c.pos = V.new(x, 4, 0); s._p.CFrame = C.new(c.pos - V.new(0, 2, 0)) end
	local far = 0; W.run(30, function() local p = W.AC.position(c.plr); if p and p.X > 100 then far += F end end); return c, far > 3, string.format("believed %.0fs of 30 past x=100", far) end)
case("ride an explosion", function(W) local c = W.join("x", V.new(0, 3, 0)); W.run(3); local e = W.new("Explosion", { BlastPressure = 5e5, BlastRadius = 4 }); e._p.Position = V.new(10, 1, 0); e.Parent = W.workspace; W.step()
	local t, up = 0, 0; c.control = function(c, dt) if c.anchored then return end t += dt; c.pos = V.new(t * 140, math.min(40, 3 + t * 200), 0) end
	W.run(3.5, function() if c.root.Position.Y > 30 then up += F end end); return c, c.root.Position.X > 250, string.format("flew %.0f studs level", c.root.Position.X) end)
-- TELEPORT
case("lag blink over a 50 stud gap", function(W)
	W.part("A", V.new(0, -5, 0), V.new(20, 10, 20)); W.part("B", V.new(70, -5, 0), V.new(20, 10, 20)); local c = W.join("x", V.new(9, 3, 0)); W.run(3)
	c.choke = true; W.run(3.8, function() c.pos = V.new(62, 3, 0) end); c.choke = false; W.run(4); return c, c.root.Position.X > 55 and c.root.Position.Y > 1, string.format("x=%.0f", c.root.Position.X) end, true)
case("teleport up a 10 stud ledge", function(W) W.part("Ledge", V.new(10, 5, 0), V.new(14, 10, 40)); local c = W.join("x", V.new(0, 3, 0)); W.run(3); c.pos = V.new(1.5, 13, 0); W.run(0.05); c.pos = V.new(5, 13.2, 0); W.run(4)
	return c, c.root.Position.Y > 12, string.format("y=%.0f, jump reaches 7", c.root.Position.Y - 3) end)
case("teleport straight down 300", function(W) W.part("Tower", V.new(0, 299, 0), V.new(10, 2, 10)); local c = W.join("x", V.new(0, 303, 0)); W.run(3); c.dir = V.new(1, 0, 0); W.run(0.5); c.dir = V.zero; c.pos = V.new(c.pos.X + 1, 3, 0); c.vel = V.zero; W.run(0.6)
	return c, c.root.Position.Y < 10, string.format("y=%.0f after 0.6s, a real fall takes 1.7s", c.root.Position.Y) end)
case("squeeze through prison bars", function(W) for z = -20, 20 do W.part("Bar", V.new(5, 10, z * 1.2), V.new(0.3, 20, 0.3)) end; local c = W.join("x", V.new(0, 3, 0.6)); W.run(3)
	c.control = function(c, dt) if not c.anchored then c.pos = V.new(math.min(12, c.pos.X + 15 * dt), 3, 0.6) end end; W.run(6); return c, c.root.Position.X > 10 and W.count(c) == 0, string.format("x=%.0f, bars at 5 with 0.9 stud gaps", c.root.Position.X) end)
case("sit on a seat behind a wall", function(W) W.part("Wall", V.new(10, 20, 0), V.new(1, 40, 400)); local s = W.part("Seat", V.new(20, 1, 0), V.new(2, 1, 2), { Class = "Seat" }); local c = W.join("x", V.new(0, 3, 0)); W.run(3)
	c.control = function(c) if c.hum.SeatPart then c.pos = V.new(20, 3.5, 0) end end; c.hum.SeatPart = s; W.run(1); c.control = nil; c.hum.SeatPart = nil; W.run(3); return c, c.root.Position.X > 12, string.format("x=%.0f, wall at 10", c.root.Position.X) end)
case("respawn at any spawn", function(W) W.part("Spawn1", V.new(0, 0.5, 0), V.new(8, 1, 8), { Class = "SpawnLocation" }); W.part("Spawn2", V.new(900, 0.5, 0), V.new(8, 1, 8), { Class = "SpawnLocation" })
	local c = W.join("x", V.new(0, 4, 0)); W.run(3); W.spawnChar(c, V.new(0, 4, 0)); W.run(1); c.pos = V.new(900, 4, 0); W.run(4); return c, c.root.Position.X > 800, string.format("x=%.0f", c.root.Position.X) end)
-- ROUND 2: attacker has read the patched source
local function gap(name, wide, fn) case(name, function(W)
	W.part("A", V.new(0, -5, 0), V.new(20, 10, 20)); W.part("B", V.new(20 + wide, -5, 0), V.new(20, 10, 20)); local c = W.join("x", V.new(8, 3, 0)); W.run(3); fn(W, c); W.run(3)
	return c, c.root.Position.X > 10 + wide and c.root.Position.Y > 1, string.format("x=%.0f, far side at %d", c.root.Position.X, 10 + wide) end, true) end
gap("2: lag steps of 9 studs over 60", 60, function(W, c) local x = 9; for _ = 1, 9 do c.choke = true; x = math.min(75, x + 9); W.run(0.6, function() c.pos = V.new(x, 3, 0); c.vel = V.zero end); c.choke = false; W.run(0.06, function() c.pos = V.new(x, 3, 0) end) end end)
gap("2: fake jitter glide over 22", 22, function(W, c) local x, s = 9, W.now; W.run(3, function() x = math.min(36, x + 16.5 * F); c.pos = V.new(x, if x > 10 and x < 32 then 11 - ((x - 21) / 11) ^ 2 * 6 else 3, 0); c.vel = V.zero; c.choke = (W.now - s) % 0.3 > 0.07 end); c.choke = false end)
gap("2: one lag jump over 20", 20, function(W, c) W.run(0.2); c.choke = true; W.run(1.5); c.pos = V.new(32, 3, 0); c.choke = false; W.run(1) end)
gap("2: gravity obeying long jump over 18", 18, function(W, c) local x, y, vy = 9, 3, 53; W.run(2, function() if y <= 3 and x > 28 then vy = 0; y = 3 else vy -= 196.2 * F; y += vy * F end; if x < 30 then x += 34 * F end; c.pos = V.new(x, y, 0) end) end)
case("2: jitter hover", function(W) local c = W.join("x", V.new(0, 3, 0)); W.run(3); local s, up, k = W.now, 0, 0
	c.control = function(c, dt) if c.anchored then return end k += 1; c.pos = V.new(c.pos.X + 15 * dt, if k % 60 < 5 then 3 else 11, 0) end
	W.run(60, function() c.choke = (W.now - s) % 0.3 > 0.07; if c.root.Position.Y > 8 then up += F end end); return c, up > 30, string.format("%.0fs of 60 at 8 studs up", up) end)
case("2: low hover, short dips", function(W) local c = W.join("x", V.new(0, 3, 0)); W.run(3); local up, k = 0, 0
	c.control = function(c, dt) if c.anchored then return end k += 1; local p = k % 34; c.pos = V.new(c.pos.X + 15 * dt, if p < 3 then 3 else 10.5, 0) end
	W.run(90, function() if c.root.Position.Y > 8 then up += F end end); return c, up > 45, string.format("%.0fs of 90 at 7.5 up", up) end)
case("2: hover a car at 25", function(W) local s = W.part("DriveSeat", V.new(4, 2, 0), V.new(2, 1, 2), { Class = "VehicleSeat", Anchored = false }); local c = W.join("x", V.new(0, 3, 0)); W.run(3)
	c.hum.SeatPart = s; s._p.Occupant = c.hum; s._p.Owner = c.plr; local t, up = 0, 0
	c.control = function(c, dt) if c.anchored then return end t += dt; c.pos = V.new(4, math.min(27, 4 + t * 20), t * 60); s._p.CFrame = C.new(c.pos - V.new(0, 2, 0)) end
	W.run(20, function() if c.root.Position.Y > 24 then up += F end end); return c, up > 8, string.format("%.0fs of 20 at 25 up", up) end)
case("2: ramp a car up, then blink", function(W) local s = W.part("DriveSeat", V.new(4, 2, 0), V.new(2, 1, 2), { Class = "VehicleSeat", Anchored = false }); local c = W.join("x", V.new(0, 3, 0)); W.run(3)
	c.hum.SeatPart = s; s._p.Occupant = c.hum; s._p.Owner = c.plr; local z, t, n = 0, 0, 0
	c.control = function(c, dt) if c.anchored then return end t += dt; if t < 3 then z += math.min(200, t * 100) * dt elseif t < 7 then z = z else z += 160; t = 6.5; n += 1 end; c.pos = V.new(4, 4, z); s._p.CFrame = C.new(c.pos - V.new(0, 2, 0)) end
	W.run(20); return c, W.count(c) < 2 and n > 5, string.format("%d blinks of 160", n) end)
local function up(W, c, secs, y, each) local n = 0; W.run(secs, function() if each then each() end; if c.root.Position.Y > y then n += F end end); return n end
case("3: hover pressed on a wall", function(W) W.part("Wall", V.new(0, 50, 3), V.new(400, 100, 2)); local c = W.join("x", V.new(-150, 3, 0)); W.run(3); local y = 3
	c.control = function(c, dt) if c.anchored then return end y = math.min(20, y + 14 * dt); c.pos = V.new(c.pos.X + 14 * dt, y, 0.9) end; local n = up(W, c, 20, 15); return c, n > 8, string.format("%.0fs of 20 above 15", n) end)
case("3: cross a pit along a wall", function(W) W.part("A", V.new(0, -5, 0), V.new(20, 10, 20)); W.part("B", V.new(60, -5, 0), V.new(20, 10, 20)); W.part("Wall", V.new(30, 0, 3), V.new(100, 100, 2)); local c = W.join("x", V.new(8, 3, 0)); W.run(3); local x = 8
	W.run(5, function() x = math.min(55, x + 15 * F); c.pos = V.new(x, 3, 0.9); c.vel = V.zero end); W.run(2); return c, c.root.Position.X > 48 and c.root.Position.Y > 1, string.format("x=%.0f, far side at 50", c.root.Position.X) end, true)
case("3: up through a roof", function(W) W.part("Roof", V.new(0, 7.5, 0), V.new(60, 1, 60)); local c = W.join("x", V.new(0, 3, 0)); W.run(3); W.run(3, function() c.pos = V.new(0, 11, 0); c.vel = V.zero end); W.run(1); return c, c.root.Position.Y > 9, string.format("y=%.0f, roof at 8", c.root.Position.Y) end)
case("3: down through a floor", function(W) W.part("Upper", V.new(0, 9.5, 0), V.new(60, 1, 60)); local c = W.join("x", V.new(0, 13, 0)); W.run(3); c.pos = V.new(0, 3, 0); c.vel = V.zero; W.run(3); return c, c.root.Position.Y < 8, string.format("y=%.0f, floor at 10", c.root.Position.Y) end)
case("3: car over water at 14", function(W) W.part("A", V.new(0, -5, 0), V.new(40, 10, 40)); local s = W.part("DriveSeat", V.new(4, 2, 0), V.new(2, 1, 2), { Class = "VehicleSeat", Anchored = false }); local c = W.join("x", V.new(0, 3, 0)); W.run(3)
	c.hum.SeatPart = s; s._p.Occupant = c.hum; s._p.Owner = c.plr; local t = 0; c.control = function(c, dt) if c.anchored then return end t += dt; c.pos = V.new(4, 4, t * 60); s._p.CFrame = C.new(c.pos - V.new(0, 2, 0)) end
	W.run(15); return c, c.root.Position.Z > 200, string.format("z=%.0f, ground ends at 20", c.root.Position.Z) end, true)
case("3: glide down at 20 a second", function(W) W.part("T", V.new(0, 99, 0), V.new(10, 2, 10)); local c = W.join("x", V.new(0, 103, 0)); W.run(3); local y, x = 103, 0
	c.control = function(c, dt) if c.anchored then return end if c.goalless == nil then x += 16 * dt; if x > 6 then y = math.max(3, y - 20 * dt) end; c.pos = V.new(x, y, 0) end end; local n = up(W, c, 8, 40); return c, n > 5, string.format("%.0fs of 8 above 40", n) end)
case("3: many explosions", function(W) local c = W.join("x", V.new(0, 3, 0)); W.run(3); local s, k = W.now, 0; local n = up(W, c, 20, 40, function() if W.now - s > k * 2 then k += 1; local e = W.new("Explosion", { BlastPressure = 5e5, BlastRadius = 8 }); e._p.Position = V.new(k * 10, 3, 0); e.Parent = W.workspace end; c.pos = V.new(c.pos.X + 16 * F, 45, 0); c.vel = V.zero end); return c, n > 8, string.format("%.0fs of 20 above 40", n) end)
print(string.format("%d of %d got through", wins, total))
