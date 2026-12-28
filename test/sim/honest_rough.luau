-- honest players on bad connections, dashing, thrown, teleported and riding things
local process = require("@lune/process")
local engine = require("./engine")
local src, only = (process.args[1] or "src/server/AntiCheat"), process.args[2]
if only == "" then only = nil end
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
	print(string.format("%s %-44s %s %s%s", if clean then "ok  " else "FLAG", name, W.list(c), extra or "", if c.gone then " REMOVED" else ""))
end
local function roam(W, c, secs, every, jump, each)
	local at = 0
	W.run(secs, function() if W.now > at then at = W.now + every * (0.5 + math.random()); local a = math.random() * 6.28; c.dir = V.new(math.cos(a), 0, math.sin(a)) end; if jump then c.jump = true end; if each then each() end end)
end
local function pulled(c, allowed) local n = c.corrected or 0; return if n > allowed then "pulled back " .. n .. " times" else nil end
for _, loss in { 0.05, 0.2, 0.5 } do for _, p in { 0.05, 0.3 } do
	case(string.format("%d%% packet loss, hopping, ping %.2f", loss * 100, p), function(W) W.loss = loss; local c = W.join("a", V.new(0, 3, 0), p); W.run(3); roam(W, c, 60, 1, true); return c, pulled(c, 0) end)
end end
case("ping swinging 0.05 to 0.6", function(W) local c = W.join("a", V.new(0, 3, 0), 0.05); W.run(3); local t = 0; roam(W, c, 60, 1.2, false, function() t += F; c.ping = 0.3 + 0.27 * math.sin(t * 0.8); c.jump = math.random() < 0.02 end); return c, pulled(c, 0) end)
case("server dash every 2s", function(W) local c = W.join("a", V.new(0, 3, 0), 0.08); W.run(3); local at = 0; roam(W, c, 60, 1.5, false, function() if W.now > at then at = W.now + 2; c.root.AssemblyLinearVelocity = (if c.dir.Magnitude > 0 then c.dir else V.new(1, 0, 0)) * 90 end end); return c, pulled(c, 0) end)
case("server dash in the air, up and forward", function(W) local c = W.join("a", V.new(0, 3, 0), 0.12); W.run(3); local at = 0; roam(W, c, 60, 1.5, true, function() if W.now > at then at = W.now + 2.5; c.root.AssemblyLinearVelocity = V.new(70, 45, 0) end end); return c, pulled(c, 0) end)
case("hit by knockback over and over", function(W) local c = W.join("a", V.new(0, 3, 0), 0.1); W.run(3); local at = 0; roam(W, c, 60, 1.5, false, function() if W.now > at then at = W.now + 0.4; local a = math.random() * 6.28; c.root.AssemblyLinearVelocity = V.new(math.cos(a) * 60, 25, math.sin(a) * 60) end end); return c, pulled(c, 0) end)
case("pushed off a tower by knockback", function(W) W.part("T", V.new(0, 60, 0), V.new(20, 120, 20)); local c = W.join("a", V.new(0, 123, 0), 0.1); W.run(3); c.root.AssemblyLinearVelocity = V.new(100, 40, 0); W.run(4); return c, pulled(c, 0) end)
case("game turns the player all the time", function(W) local c = W.join("a", V.new(0, 3, 0), 0.1); W.run(3); local n = 0; roam(W, c, 40, 1.5, false, function() n += 1; if n % 90 == 0 then c.root.CFrame = C.new(c.root.Position) * C.Angles(0, n, 0) end end); return c end)
case("teleports by plain CFrame, laggy", function(W) local c = W.join("a", V.new(0, 3, 0), 0.25); W.run(3); local at, k = W.now + 1, 0; roam(W, c, 60, 1.5, false, function() if W.now > at then at = W.now + 4; k += 1; c.root.CFrame = C.new(math.random(-900, 900), 3, math.random(-900, 900)) end end); return c, if (c.corrected or 0) > k then "pulled back" else nil end)
case("teleported twice in a row while running", function(W) local c = W.join("a", V.new(0, 3, 0), 0.2); W.run(3); c.dir = V.new(1, 0, 0); for i = 1, 8 do W.AC.teleport(c.plr, C.new(500, 3, 0)); W.run(0.12); W.AC.teleport(c.plr, C.new(-500, 3, 100)); W.run(4) end; return c, if c.corrected > 16 then "pulled back" else nil end)
case("teleported mid lag freeze", function(W) local c = W.join("a", V.new(0, 3, 0), 0.1); W.run(3); c.dir = V.new(0, 0, 1); for i = 1, 5 do c.choke = true; W.run(1); W.AC.teleport(c.plr, C.new(300 * (i % 2), 3, 0)); W.run(1); c.choke = false; W.run(12) end; return c, if c.corrected > 5 then "pulled back" else nil end)
case("dies, ragdolls down a hill, revived", function(W) local c = W.join("a", V.new(0, 3, 0), 0.1); W.run(3); for i = 1, 4 do c.hum.Health = 0; c.push = V.new(30, 0, 0); W.run(3); c.hum.Health = 100; W.run(4) end; return c, pulled(c, 0) end)
case("respawns at random spawns under ping", function(W) for i = 0, 4 do W.part("S", V.new(i * 200, 0.5, 0), V.new(12, 1, 12), { Class = "SpawnLocation" }) end; local c = W.join("a", V.new(0, 4, 0), 0.25); W.run(3); for i = 1, 8 do W.spawnChar(c, V.new(math.random(0, 4) * 200, 4, 0)); c.dir = V.new(0, 0, 1); W.run(5) end; return c, pulled(c, 0) end)
case("engine places the character late", function(W) for i = 0, 4 do W.part("S", V.new(i * 200, 0.5, 0), V.new(12, 1, 12), { Class = "SpawnLocation" }) end; local c = W.join("a", V.new(0, 100, 0), 0.1); W.run(3); for i = 1, 6 do W.spawnChar(c, V.new(0, 100, 50)); W.run(0.1); c.root.CFrame = C.new(200 * (i % 5), 4, 0); W.run(5) end; return c end)
case("swimming near the bottom", function(W) W.water = function(p) return p.Y < 9 end; local c = W.join("a", V.new(0, 3, 0), 0.1); W.run(3); local x, t = 0, 0; c.control = function(c, dt) t += dt; x += 14 * dt; c.pos = V.new(x, 4.6 + 0.3 * math.sin(t * 2), 0); c.vel = V.zero end; W.run(20); return c, pulled(c, 0) end)
case("jumping in a low tunnel", function(W) W.part("Roof", V.new(0, 8, 0), V.new(8000, 4, 8000)); local c = W.join("a", V.new(0, 3, 0), 0.08); W.run(3); local t = 0; local x = 0
	c.control = function(c, dt) t = (t + dt) % 0.16; x += 16 * dt; local y = math.max(0, 50 * t - 98 * t * t); if y > 1 then y = 1 - (y - 1) end; c.pos = V.new(x, 3 + math.clamp(y, 0, 1), 0); c.vel = V.zero end; W.run(30); return c, pulled(c, 0) end)
case("standing half off a curb", function(W) W.part("Curb", V.new(0, 0.75, 0), V.new(40, 1.5, 10)); local c = W.join("a", V.new(0, 4.5, 0), 0.08); W.run(2); c.control = function(c) c.pos = V.new(0, 4.5, 5.7); c.vel = V.zero end; W.run(10); return c, pulled(c, 0) end)
case("walking along stairs", function(W) for i = 1, 30 do W.part("St", V.new(20 + i * 1.5, i * 0.5 - 0.5, 0), V.new(1.5, 1, 20)) end; W.part("Top", V.new(90, 14.5, 0), V.new(50, 1, 20)); local c = W.join("a", V.new(0, 3, 0), 0.1); W.run(3); for i = 1, 4 do c.dir = V.new(1, 0, 0); W.run(6); c.dir = V.new(-1, 0, 0); W.run(6) end; return c, pulled(c, 0) end)
case("jumping up overlapping balconies", function(W) for i = 1, 20 do W.part("B", V.new(if i % 2 == 0 then 6 else 0, i * 6.5 - 0.5, 0), V.new(5, 1, 20)) end; local c = W.join("a", V.new(-6, 3, 0), 0.08); W.run(3); local t, i, from = 0, 0, V.new(3, 3, 0)
	c.control = function(c, dt) t += dt; local k = math.clamp(t / 0.36, 0, 1); local to = V.new(3, i * 6.5 + 9.5, 0); c.pos = V.new(3 + math.sin(k * 3.14) * 1.5 * (if i % 2 == 0 then 1 else -1), from.Y + (to.Y - from.Y) * (1 - (1 - k) ^ 2), 0); if k >= 1 and t > 0.4 and i < 18 then t = 0; i += 1; from = to end; c.vel = V.zero end; W.run(9); return c, pulled(c, 0) end)
case("hopping across a fast conveyor", function(W) local b = W.part("Belt", V.new(0, 0.5, 0), V.new(12, 1, 4000)); b._p.AssemblyLinearVelocity = V.new(0, 0, 40); b._last = V.new(0, 0, 40); local c = W.join("a", V.new(-20, 3, 0), 0.1); W.run(3); W.run(40, function() if c.pos.X > 20 then c.dir = V.new(-1, 0, 0) elseif c.pos.X < -19 then c.dir = V.new(1, 0, 0) end; c.jump = math.random() < 0.02 end); return c, pulled(c, 0) end)
case("jumping off a train sideways and back", function(W) local t = W.part("Train", V.new(0, 0.5, 0), V.new(14, 1, 400)); local c = W.join("a", V.new(0, 4, 0), 0.1); W.run(3); local z = 0; t._last = V.new(0, 0, 50); c.dir = V.zero
	W.run(12, function() z += 50 * F; t.CFrame = C.new(0, 0.5, z); if c.ground == t then c.jump = math.random() < 0.05; if c.jump then c.push = V.new(0, 0, 50) end end end); return c, pulled(c, 0) end)
case("riding on a friend's moving car", function(W) local car = W.part("Car", V.new(0, 1.5, 0), V.new(8, 3, 14), { Anchored = false }); local seat = W.part("DriveSeat", V.new(0, 1.5, 3), V.new(2, 1, 2), { Class = "VehicleSeat", Anchored = false }); car._p.Assembly = { car, seat }; seat._p.Assembly = { car, seat }
	local d = W.join("d", V.new(0, 4.5, 3), 0.08); local c = W.join("a", V.new(0, 6, -3), 0.1); car._p.Owner = d.plr; seat._p.Owner = d.plr; d.hum.SeatPart = seat; seat._p.Occupant = d.hum; W.run(3); local v, z = 0, 0
	d.control = function(d, dt) v = math.min(80, v + 30 * dt); z += v * dt; car._p.CFrame = C.new(0, 1.5, z); seat._p.CFrame = C.new(0, 1.5, z + 3); d.pos = V.new(0, 4.5, z + 3) end; c.control = function(c) c.pos = V.new(0, 6, z - 3); c.vel = V.zero end; W.run(20); return c, pulled(c, 0) end)
case("passenger in a friend's car", function(W) local seat = W.part("DriveSeat", V.new(0, 1.5, 3), V.new(2, 1, 2), { Class = "VehicleSeat", Anchored = false }); local back = W.part("Back", V.new(0, 1.5, 0), V.new(2, 1, 2), { Class = "Seat", Anchored = false })
	local d = W.join("d", V.new(0, 3.5, 3), 0.08); local c = W.join("a", V.new(0, 3.5, 0), 0.1); W.run(2); local all = { seat, back, d.root, c.root }; for _, p in all do p._p.Assembly = all; p._p.Owner = d.plr end; d.hum.SeatPart = seat; seat._p.Occupant = d.hum; c.hum.SeatPart = back; back._p.Occupant = c.hum; local v, z = 0, 0
	d.control = function(d, dt) v = math.min(180, v + 60 * dt); z += v * dt; seat._p.CFrame = C.new(0, 1.5, z + 3); back._p.CFrame = C.new(0, 1.5, z); d.pos = V.new(0, 3.5, z + 3) end; c.control = function(c) c.pos = V.new(0, 3.5, z); c.vel = V.zero end; W.run(15); return c, pulled(c, 0) end)
for _, d in { { 50, 0 }, { 80, 0 }, { 50, 40 }, { 0, 60 } } do case(string.format("jump a gap with a server dash, %d and %d up", d[1], d[2]), function(W)
	for i = 0, 14 do W.part("P", V.new(i * 44, -5, 0), V.new(26, 10, 60)) end; local c = W.join("a", V.new(-8, 3, 0), 0.05 + math.random() * 0.2); W.run(2); c.dir = V.new(1, 0, 0); local jumped, wait = nil, 0
	W.run(30, function() if c.pos.Y < -60 then W.spawnChar(c, V.new(math.floor((c.pos.X - 20) / 44 + 0.5) * 44, 3, 0)); c.dir = V.new(1, 0, 0); c.push = nil; jumped = nil; return end; local x = (c.pos.X + 22) % 44 - 22; if not jumped and x > 12 and c.ground then jumped = W.now; wait = math.random() * 0.45; c.jump = true elseif jumped and jumped > 0 and W.now - jumped > wait then jumped = -1; c.root.AssemblyLinearVelocity = V.new(d[1], d[2], 0) elseif jumped == -1 and x < 0 and c.ground then jumped = nil end end)
	return c, pulled(c, 0) end, true) end
case("falls 900 studs", function(W) W.part("T", V.new(0, 450, 0), V.new(20, 900, 20)); W.part("Pad", V.new(40, -5, 0), V.new(400, 10, 400)); local c = W.join("a", V.new(0, 903, 0), 0.12); W.run(2); c.dir = V.new(1, 0, 0); W.run(8); return c, pulled(c, 0) end)
print(bad .. " bad")
