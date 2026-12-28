-- attacker controls everything the client sends and never obeys a pull-back
local process = require("@lune/process")
local engine = require("./engine")
local src, only = (process.args[1] or "src/server/AntiCheat"), process.args[2]
if only == "" then only = nil end
local V, C
local F = 1 / 60
local wins, total = 0, 0
local function case(name, fn, noFloor)
	if only and not name:find(only, 1, true) then return end
	math.randomseed(11)
	local W = engine(src, function(c) c.mode = "restrict" end)
	V, C = W.V3, W.CF; W.loud = only ~= nil
	if not noFloor then W.part("Floor", V.new(0, -5, 0), V.new(8000, 10, 8000)) end
	W.start()
	local c, won, detail = fn(W)
	total += 1; if won then wins += 1 end
	print(string.format("%s %-34s %-52s | %s%s", if won then "CRACKED" else "stopped", name, detail or "", W.list(c), if #W.errors > 0 then " ERR " .. W.errors[1] else ""))
end
-- the cheat overwrites its position every frame, so server corrections do nothing locally
for _, ping in { 0.05, 0.2 } do
	case("camp at a coin 300 away, ping " .. ping, function(W) local c = W.join("x", V.new(0, 3, 0), ping); W.run(3); local first, there, gone = 0, 0, false
		c.control = function(c) c.pos = V.new(300, 3, 0); c.vel = V.zero end
		W.run(60, function() local at = c.root.Position.X > 250; if at then there += F; if not gone then first += F end elseif there > 0 then gone = true end end)
		return c, first > 0.15 or there > 2, string.format("first visit %.2fs, %.1fs of 60 there", first, there) end)
	case("grab and go home, ping " .. ping, function(W) local c = W.join("x", V.new(0, 3, 0), ping); W.run(3); local there, k, best, run = 0, 0, 0, 0
		c.control = function(c) k += 1; c.pos = if k % 120 < 12 then V.new(300, 3, 0) else V.new(0, 3, 0); c.vel = V.zero end
		W.run(60, function() if c.root.Position.X > 250 then there += F; run += F; best = math.max(best, run) else run = 0 end end)
		return c, best > 0.15, string.format("longest visit %.2fs, %.1fs of 60 there", best, there) end)
	case("ratchet: always 20 ahead, ping " .. ping, function(W) local c = W.join("x", V.new(0, 3, 0), ping); W.run(3)
		c.control = function(c) c.pos = V.new(c.root.Position.X + 20, 3, 0); c.vel = V.zero end
		W.run(60); local got = c.root.Position.X; return c, got > 60 * 17, string.format("%.0f studs in 60s, walking is 960", got) end)
	case("fly high, ignore pull-backs, ping " .. ping, function(W) local c = W.join("x", V.new(0, 3, 0), ping); W.run(3); local up, x = 0, 0
		c.control = function(c, dt) x += 40 * dt; c.pos = V.new(x, 40, 0); c.vel = V.zero end
		W.run(60, function() if c.root.Position.Y > 12 then up += F end end); return c, up > 3, string.format("%.1fs of 60 in the sky, x=%.0f", up, c.root.Position.X) end)
end
case("go dark 4s, blink", function(W) local c = W.join("x", V.new(0, 3, 0)); W.run(3); local most, was = 0, 0
	for i = 1, 3 do c.choke = true; W.run(4); c.pos = V.new(c.root.Position.X + 68, 3, 0); c.choke = false; local b = c.root.Position.X; W.run(1.5); most = math.max(most, c.root.Position.X - b); W.run(20) end
	return c, most > 45, string.format("biggest blink %.0f studs", most) end)
case("car 0 to 250 at once", function(W) local s = W.part("DriveSeat", V.new(4, 2, 0), V.new(2, 1, 2), { Class = "VehicleSeat", Anchored = false }); local c = W.join("x", V.new(0, 3, 0)); W.run(3)
	c.hum.SeatPart = s; s._p.Occupant = c.hum; s._p.Owner = c.plr; local z = 0; c.pos = V.new(4, 4, 0); c.control = function() end; W.run(1)
	c.control = function(c, dt) if c.anchored then return end z += 250 * dt; c.pos = V.new(4, 4, z); s._p.CFrame = C.new(c.pos - V.new(0, 2, 0)) end
	W.run(1); local z1 = c.root.Position.Z; return c, z1 > 150, string.format("%.0f studs in the first second", z1) end)
case("shoot up a ladder", function(W) W.part("Truss", V.new(3, 100, 0), V.new(2, 200, 2), { Class = "TrussPart" }); local c = W.join("x", V.new(0, 3, 0)); W.run(3); local y = 3
	c.control = function(c, dt) if c.anchored then y = c.root.Position.Y return end y = math.min(190, y + 45 * dt); c.pos = V.new(1, y, 0); c.vel = V.zero end; W.run(3)
	return c, c.root.Position.Y > 90, string.format("%.0f studs up in 3s, climbing is 48", c.root.Position.Y) end)
print(string.format("%d of %d got through", wins, total))
