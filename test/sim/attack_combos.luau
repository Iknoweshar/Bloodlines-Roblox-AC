-- the same tricks combined, and slower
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


case("hover at jump height, no tricks (reference)", function(W) local c = W.join("x", V.new(0, 3, 0)); W.run(3); local up = 0
	for _ = 1, 8 do local p = c.root.Position; local t = 0; c.control = function(c, dt) t += dt; if c.anchored then return end; c.pos = V.new(p.X + 16 * t, math.min(11.5, 3 + 50 * t), 0); c.vel = V.zero end; W.run(1.9, function() if c.root.Position.Y > 10 then up += F end end); c.control = nil; W.run(1) end
	return c, up > 9, string.format("%.1fs of 24 at jump height", up) end)
case("hover 1.8 up, dipping under the rule", function(W) local c = W.join("x", V.new(0, 3, 0)); W.run(3); local x, t, tt = 0, 0, 0
	c.control = function(c, dt) tt += dt; if c.anchored then x = c.root.Position.X return end; x += 15 * dt; c.pos = V.new(x, if tt % 1 < 0.6 then 4.8 else 3, 0); c.vel = V.zero end; W.run(30, function() if c.root.Position.Y > 4.5 then t += F end end); return c, t > 20, string.format("%.0fs of 30 above kill bricks", t) end)
case("hover 0.7 up", function(W) local c = W.join("x", V.new(0, 3, 0)); W.run(3); local x = 0
	c.control = function(c, dt) if c.anchored then x = c.root.Position.X return end; x += 15 * dt; c.pos = V.new(x, 3.7, 0); c.vel = V.zero end; W.run(20); return c, false, "accepted, under the limit" end)
for _, v in { 24, 60 } do case("own a lift, fly it slowly, " .. v, function(W) local p = W.part("Lift", V.new(0, 0.5, 0), V.new(10, 1, 10), { Anchored = false }); W.new("LinearVelocity", { VectorVelocity = V.zero, LineVelocity = 0, PlaneVelocity = V.zero }).Parent = p; local c = W.join("x", V.new(0, 4, 0)); p._p.Owner = c.plr; W.run(3); local x, y, vv = 0, 0.5, 0
	c.control = function(c, dt) if c.anchored then x = c.root.Position.X; vv = 0 return end; vv = math.min(v, vv + 20 * dt); x += vv * dt; y = math.min(60, y + 8 * dt); if p._p.Owner == c.plr then p._p.CFrame = C.new(x, y, 0) end; c.pos = V.new(x, y + 3.5, 0); c.vel = V.zero end; W.run(12); return c, c.root.Position.Y > 40, string.format("x=%.0f y=%.0f after 12s", c.root.Position.X, c.root.Position.Y) end) end
case("stand on my empty car and fly it", function(W) local s = W.part("DriveSeat", V.new(0, 1, 0), V.new(8, 1, 12), { Class = "VehicleSeat", Anchored = false }); local c = W.join("x", V.new(0, 4.5, 0)); s._p.Owner = c.plr; W.run(3); local x, y, v = 0, 1, 0
	c.control = function(c, dt) if c.anchored then x = c.root.Position.X; v = 0 return end; v = math.min(100, v + 40 * dt); x += v * dt; y = math.min(13, y + 6 * dt); s._p.CFrame = C.new(x, y, 0); c.pos = V.new(x, y + 3.5, 0); c.vel = V.zero end; W.run(12); return c, c.root.Position.X > 45 * 12, string.format("x=%.0f y=%.0f after 12s", c.root.Position.X, c.root.Position.Y) end)
case("35 stud blips to a coin", function(W) local c = W.join("x", V.new(0, 3, 0)); W.run(3); local k = 0; c.control = function(c) k += 1; c.pos = V.new(if k % 90 < 6 then 35 else 0, 3, 0); c.vel = V.zero end; local n, t = visits(W, 60, c, 35); return c, t > 2, string.format("%d visits, %.1fs", n, t) end)
for _, up in { 0, 40 } do case("use a server dash as far as allowed, up " .. up, function(W)
	local function dash(cheat) local c = W.join(if cheat then "x" else "a", V.new(0, 3, if cheat then 50 else -50)); W.run(3); local x0 = c.root.Position.X
		for _ = 1, 5 do c.root.AssemblyLinearVelocity = V.new(80, up, 0); if cheat then W.run(0.05); local x, z, t = c.root.Position.X, c.pos.Z, 0; c.control = function(c, dt) if c.anchored then x = c.root.Position.X return end; t += dt; x += (16.5 + (if t < 0.7 then 48 / 0.7 else 0)) * dt; c.pos = V.new(x, 3, z); c.vel = V.zero end; W.run(2.95) else c.dir = V.new(1, 0, 0); W.run(3) end end
		return c, c.root.Position.X - x0 end
	local _, fair = dash(false); local c, got = dash(true); return c, got > fair * 1.35, string.format("%.0f studs, honest dash and run %.0f", got, fair) end) end
case("reset every 2s to stay ahead of the freeze", function(W) local c = W.join("x", V.new(0, 3, 0)); W.run(3); local there, k = 0, 0
	W.run(60, function() k += 1; if k % 120 == 0 then W.spawnChar(c, V.new(0, 3, 0)) end; still(c, V.new(300, 3, 0)); if c.root.Position.X > 280 then there += F end end); return c, there > 2.5, string.format("%.1fs of 60 at the coin", there) end)
case("friend drags my chair at car speed", function(W) local seat = W.part("Chair", V.new(3, 1, 0), V.new(2, 1, 2), { Class = "Seat", Anchored = false }); local c = W.join("x", V.new(0, 3, 0)); local d = W.join("y", V.new(0, 3, 5)); seat._p.Owner = d.plr; W.run(3)
	c.hum.SeatPart = seat; seat._p.Occupant = c.hum; c.root._p.Owner = d.plr; local x = 3; still(c, V.new(3, 3, 0)); W.run(1)
	c.control = function(c, dt) if c.root._p.Anchored then x = c.root.Position.X return end x += 60 * dt; c.pos = V.new(x, 3, 0); seat._p.CFrame = C.new(c.pos - V.new(0, 2, 0)) end; W.run(6)
	return c, c.root.Position.X > 200, string.format("x=%.0f after 6s", c.root.Position.X) end)
print(string.format("%d of %d got through", wins, total))
