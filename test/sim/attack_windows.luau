-- one frame trips, spawn and teleport windows, dashes, revives and lifts
local process = require("@lune/process")
local engine = require("./engine")
local src, only = (process.args[1] or "src/server/AntiCheat"), process.args[2]
if only == "" then only = nil end
local V, C
local F = 1 / 60
local wins, total = 0, 0
local function case(name, fn, noFloor, tweak)
	if only and not name:find(only, 1, true) then return end
	math.randomseed(11)
	local W = engine(src, function(c) c.mode = "restrict"; if tweak then tweak(c) end end)
	V, C = W.V3, W.CF; W.loud = only ~= nil
	if not noFloor then W.part("Floor", V.new(0, -5, 0), V.new(8000, 10, 8000)) end
	W.start()
	local c, won, detail = fn(W)
	total += 1; if won then wins += 1 end
	print(string.format("%s %-40s %-52s | %s%s", if won then "CRACKED" else "stopped", name, detail or "", W.list(c), if #W.errors > 0 then " ERR " .. W.errors[1] else ""))
end
local function still(c, p) c.control = function(c) c.pos = p; c.vel = V.zero end end
local function visits(W, secs, c, x, each)
	local n, on, t = 0, false, 0
	W.run(secs, function() if each then each() end; local at = math.abs(c.root.Position.X - x) < 8; if at and not on then n += 1 end; if at then t += F end; on = at end)
	return n, t
end

for _, ping in { 0.05, 0.2 } do
	case("one frame blips to a coin, ping " .. ping, function(W) local c = W.join("x", V.new(0, 3, 0), ping); W.run(3); local k = 0
		c.control = function(c) k += 1; c.pos = if k % 60 == 0 then V.new(300, 3, 0) else V.new(0, 3, 0); c.vel = V.zero end
		local n, t = visits(W, 60, c, 300); return c, n > 12, string.format("%d visits in 60s", n) end)
	case("use the window after a server teleport, " .. ping, function(W) local c = W.join("x", V.new(0, 3, 0), ping); W.run(3); local there = 0
		for i = 1, 6 do W.AC.teleport(c.plr, C.new(0, 3, 40 * (i % 2))); still(c, V.new(300, 3, 0)); local _, t = visits(W, 1.2, c, 300); there += t; still(c, V.new(0, 3, 40 * (i % 2))); W.run(8) end
		return c, there > 0.8, string.format("%.1fs at the coin over 6 teleports", there) end)
end
case("same, faking a 1.5s ping", function(W) local c = W.join("x", V.new(0, 3, 0), 0.05); c.fakePing = 1.5; W.run(3); local there = 0
	for i = 1, 6 do W.AC.teleport(c.plr, C.new(0, 3, 40 * (i % 2))); still(c, V.new(300, 3, 0)); local _, t = visits(W, 2, c, 300); there += t; still(c, V.new(0, 3, 40 * (i % 2))); W.run(8) end
	return c, there > 0.8, string.format("%.1fs at the coin over 6 teleports", there) end)
case("send my car away, get pulled back to it", function(W) local car = W.part("Car", V.new(0, 1.5, 0), V.new(8, 3, 12), { Anchored = false }); local seat = W.part("DriveSeat", V.new(0, 1.5, 3), V.new(2, 1, 2), { Class = "VehicleSeat", Anchored = false })
	car._p.Assembly = { car, seat }; seat._p.Assembly = { car, seat }; local c = W.join("x", V.new(0, 6, 0)); car._p.Owner = c.plr; seat._p.Owner = c.plr; W.run(3)
	still(c, V.new(0, 6, 0)); W.run(1); car._p.CFrame = C.new(1000, 1.5, 0); seat._p.CFrame = C.new(1000, 1.5, 3); W.run(0.05); still(c, V.new(60, 6, 0)); W.run(1.5); c.control = nil; W.run(2)
	return c, c.root.Position.X > 200, string.format("x=%.0f, car was sent to 1000", c.root.Position.X) end)
case("friend carries me in a chair", function(W) local seat = W.part("Chair", V.new(3, 1, 0), V.new(2, 1, 2), { Class = "Seat", Anchored = false }); local c = W.join("x", V.new(0, 3, 0)); local d = W.join("y", V.new(0, 3, 5)); seat._p.Owner = d.plr; W.run(3)
	c.hum.SeatPart = seat; seat._p.Occupant = c.hum; c.root._p.Owner = d.plr; local x = 3; still(c, V.new(3, 3, 0)); W.run(1)
	c.control = function(c, dt) if c.root._p.Anchored then x = c.root.Position.X return end x += 400 * dt; c.pos = V.new(x, 30, 0); seat._p.CFrame = C.new(c.pos - V.new(0, 2, 0)) end; W.run(3)
	return c, c.root.Position.X > 200, string.format("x=%.0f after 3s", c.root.Position.X) end)
case("die, float away, get revived", function(W) local c = W.join("x", V.new(0, 3, 0)); W.run(3); c.hum.Health = 0; still(c, V.new(500, 3, 0)); W.run(3); c.hum.Health = 100; W.run(3); return c, c.root.Position.X > 100, string.format("x=%.0f after the revive", c.root.Position.X) end)
case("reset, jump to the last checkpoint spawn", function(W) W.part("S1", V.new(0, 0.5, 0), V.new(12, 1, 12), { Class = "SpawnLocation" }); W.part("S9", V.new(500, 0.5, 0), V.new(12, 1, 12), { Class = "SpawnLocation" })
	local c = W.join("x", V.new(0, 4, 0)); W.run(4); W.spawnChar(c, V.new(0, 4, 0)); still(c, V.new(500, 4, 0)); W.run(4); return c, c.root.Position.X > 100, string.format("x=%.0f", c.root.Position.X) end)
case("reset after each teleport to lose the record", function(W) local c = W.join("x", V.new(0, 3, 0)); W.run(3); local there, frozen = 0, 0
	for i = 1, 12 do still(c, V.new(300, 3, 0)); local _, t = visits(W, 0.6, c, 300); there += t; W.spawnChar(c, V.new(0, 3, 0)); still(c, V.new(0, 3, 0)); W.run(1.4) end
	return c, there > 1.2 , string.format("%.1fs at the coin in 24s", there) end)
case("sit at a coin from respawn", function(W) local c = W.join("x", V.new(0, 3, 0)); W.run(3); local there = 0
	for i = 1, 6 do W.spawnChar(c, V.new(0, 3, 0)); still(c, V.new(300, 3, 0)); local _, t = visits(W, 1.5, c, 300); there += t; still(c, V.new(0, 3, 0)); W.run(5) end
	return c, there > 0.8, string.format("%.1fs at the coin over 6 respawns", there) end)
case("game turns me while I'm somewhere illegal", function(W) local c = W.join("x", V.new(0, 3, 0)); W.run(3); still(c, V.new(300, 3, 0)); local n = 0
	local _, t = visits(W, 6, c, 300, function() n += 1; if n % 3 == 0 then c.root.CFrame = C.new(c.root.Position) * C.Angles(0, n, 0) end end); return c, t > 1, string.format("%.1fs of 6 at the coin", t) end)
case("game turns me once a second, same thing", function(W) local c = W.join("x", V.new(0, 3, 0)); W.run(3); local n = 0; W.run(0.96); still(c, V.new(300, 3, 0))
	local _, t = visits(W, 6, c, 300, function() n += 1; if n % 60 == 5 then c.root.CFrame = C.new(c.root.Position) * C.Angles(0, n, 0) end end); return c, t > 1, string.format("%.1fs of 6 at the coin", t) end)
case("stretch a server dash", function(W)
	local function dash(cheat) local c = W.join(if cheat then "x" else "a", V.new(0, 3, if cheat then 50 else -50)); W.run(3); local x0 = c.root.Position.X
		for _ = 1, 5 do c.root.AssemblyLinearVelocity = V.new(80, 0, 0); if cheat then W.run(0.05); local x, z = c.root.Position.X, c.pos.Z; c.control = function(c, dt) if c.anchored then x = c.root.Position.X return end; x += 95 * dt; c.pos = V.new(x, 3, z); c.vel = V.zero end; W.run(1.4); c.control = nil; c.push = nil; W.run(1.55) else c.dir = V.new(1, 0, 0); W.run(3) end end
		return c, c.root.Position.X - x0 end
	local _, fair = dash(false); local c, got = dash(true); return c, got > fair * 1.35, string.format("%.0f studs, honest dash and run %.0f", got, fair) end)
case("fly during a server dash", function(W) local function go(name, z, dash) local c = W.join(name, V.new(0, 3, z)); W.run(3); local up = 0
	for _ = 1, 8 do if dash then c.root.AssemblyLinearVelocity = V.new(60, 0, 0) end; W.run(0.06); local p = c.root.Position; local t = 0; c.control = function(c, dt) t += dt; if c.anchored then return end; c.pos = V.new(p.X + 16 * t, math.min(11.5, 3 + 50 * t), z); c.vel = V.zero end; W.run(1.9, function() if c.root.Position.Y > 10 then up += F end end); c.control = nil; W.run(1) end
	return c, up end
	local _, plain = go("b", 80, false); local c, up = go("x", 0, true); return c, up > 6 and up > plain * 1.35, string.format("%.1fs of 24 at jump height, same thing without the dash %.1fs", up, plain) end)
for _, gapy in { 8, 5 } do
	case("rocket up balconies " .. gapy .. " apart", function(W) for i = 1, 40 do W.part("B", V.new(4, i * gapy, 0), V.new(6, 1, 30)) end; local c = W.join("x", V.new(0, 3, 0)); W.run(3); local t, i = 0, 0
		c.control = function(c, dt) if c.anchored then i = math.max(0, math.floor((c.root.Position.Y - 3) / gapy)); t = 0 return end; t += dt; if t > 0.12 then t = 0; i += 1 end; c.pos = if i == 0 then V.new(0, 3, 0) else V.new(0.6, i * gapy + 3.5, 0); c.vel = V.zero end
		W.run(3); return c, c.root.Position.Y > 90, string.format("%.0f studs up in 3s, jumping up does about 45", c.root.Position.Y) end)
end
case("sprint off the side of a conveyor", function(W) local b = W.part("Belt", V.new(0, 0.5, 0), V.new(10, 1, 4000)); b._p.AssemblyLinearVelocity = V.new(0, 0, 40); local c = W.join("x", V.new(0, 4, 0)); W.run(3); local x, d, path = 0, 1, 0
	c.control = function(c, dt) if c.anchored then x = c.root.Position.X return end; x += d * 50 * dt; if x > 32 then d = -1 elseif x < -32 then d = 1 end; c.pos = V.new(x, if math.abs(x) < 6 then 4 else 3, 0); c.vel = V.zero end
	local was = c.root.Position; W.run(30, function() local p = c.root.Position; if (p - was).Magnitude < 5 then path += (p - was).Magnitude end; was = p end); return c, path / 30 > 22, string.format("%.1f studs a second, limit 16", path / 30) end)
case("hover 1.8 above the floor", function(W) local c = W.join("x", V.new(0, 3, 0)); W.run(3); local x, t = 0, 0
	c.control = function(c, dt) if c.anchored then x = c.root.Position.X return end; x += 15 * dt; c.pos = V.new(x, 4.8, 0); c.vel = V.zero end; W.run(30, function() if c.root.Position.Y > 4.5 then t += F end end); return c, t > 10, string.format("%.0fs of 30 above kill bricks", t) end)
case("moving platform, fake 3s ping", function(W) local p = W.part("Plat", V.new(0, 0.5, 0), V.new(14, 1, 14)); local c = W.join("x", V.new(0, 4, 0)); W.run(2); c.fakePing = 3; local x, t = 0, 0; local up = 0
	c.control = function(c, dt) c.pos = V.new(p.CFrame.Position.X, 4, 0); c.vel = V.zero end
	W.run(1, function() x += 60 * F; p.CFrame = C.new(x, 0.5, 0) end); local far = 0
	c.control = function(c, dt) if c.anchored then far = 0 return end; far = math.min(150, far + 100 * dt); c.pos = V.new(p.CFrame.Position.X + far, 4, 0); c.vel = V.zero end
	W.run(4, function() x += 60 * F; p.CFrame = C.new(x, 0.5, 0); if c.root.Position.X - x > 60 then up += F end end); return c, up > 1, string.format("%.1fs of 4 more than 60 ahead of it", up) end)
case("send a limb to the coin", function(W) local c = W.join("x", V.new(0, 3, 0)); local limb = W.new("Part", { Name = "LeftHand", Size = V.new(1, 1, 1), CFrame = C.new(0, 3, 0), Owner = c.plr }); limb.Parent = c.char; W.run(3); local t = 0
	W.run(20, function() if limb._p.Owner == c.plr then limb._p.CFrame = C.new(300, 3, 0) end; if limb.Position.X > 250 then t += F end end); return c, t > 2, string.format("%.1fs of 20 there", t) end)
case("cross 60 studs with fake loading pauses", function(W) W.workspace._p.StreamingEnabled = true; W.part("A", V.new(0, -5, 0), V.new(20, 10, 20)); W.part("B", V.new(80, -5, 0), V.new(20, 10, 20)); local c = W.join("x", V.new(5, 3, 0)); W.run(3); c.plr._p.GameplayPaused = true; local x, t = 5, 0
	c.control = function(c, dt) if c.anchored then x = c.root.Position.X return end; t += dt; if t % 0.7 < 0.3 then x += 16 * dt end; c.pos = V.new(x, 3, 0); c.vel = V.zero end; W.run(14); return c, c.root.Position.X > 60, string.format("x=%.0f, far side at 70", c.root.Position.X) end, true)
case("sprint stops, keep sprinting on a fake ping", function(W) local c = W.join("x", V.new(0, 3, 0)); c.fakePing = 1.5; W.run(3); local x, k = 0, 0
	c.control = function(c, dt) if c.anchored then x = c.root.Position.X return end; x += 34 * dt; c.pos = V.new(x, 3, 0); c.vel = V.zero end
	W.run(30, function() k += 1; c.hum.WalkSpeed = if k % 120 < 12 then 32 else 16 end); local v = c.root.Position.X / 30; return c, v > 24, string.format("%.1f studs a second, honest is 17.6", v) end)
case("elevator I own, fly it away", function(W) local p = W.part("Lift", V.new(0, 0.5, 0), V.new(10, 1, 10), { Anchored = false }); W.new("LinearVelocity", { VectorVelocity = V.zero, LineVelocity = 0, PlaneVelocity = V.zero }).Parent = p; local c = W.join("x", V.new(0, 4, 0)); p._p.Owner = c.plr; W.run(3); local x, y = 0, 0.5
	c.control = function(c, dt) if c.anchored then x = c.root.Position.X; y = c.root.Position.Y - 3.5 return end; x += 120 * dt; y = math.min(60, y + 40 * dt); if p._p.Owner == c.plr then p._p.CFrame = C.new(x, y, 0) end; c.pos = V.new(x, y + 3.5, 0); c.vel = V.zero end; W.run(5); return c, c.root.Position.X > 250, string.format("x=%.0f y=%.0f after 5s", c.root.Position.X, c.root.Position.Y) end)
case("two cheats leapfrog on heads", function(W) local a = W.join("x", V.new(0, 3, 0)); local b = W.join("y", V.new(0, 7, 0)); W.run(2); local xa, xb, top, t = 0, 0, b, 0
	local function drive(c, k) c.control = function(c, dt) if c.anchored then return end; local mine = if c == a then xa else xb; local other = if c == a then xb else xa; local v = if top == c then 31 else 16.5; mine += v * dt; if c == a then xa = mine else xb = mine end; c.pos = V.new(mine, if top == c and math.abs(mine - other) < 2.5 then 7 else 3, 0); c.vel = V.zero end end; drive(a); drive(b)
	W.run(30, function() t += F; if math.abs(xa - xb) > 20 then top = if top == a then b else a end end); local v = math.max(a.root.Position.X, b.root.Position.X) / 30; return a, v > 20, string.format("%.1f studs a second, limit 16", v) end)
print(string.format("%d of %d got through", wins, total))
