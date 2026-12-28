local process = require("@lune/process")
local engine = require("./engine")
local src = (process.args[1] or "src/server/AntiCheat")
local V, C
local only = process.args[2]
local bad = 0
local function case(name, fn, tweak)
	if only and not name:find(only) then return end
	math.randomseed(tonumber(process.env.SEED or "3"))
	local W = engine(src, function(c) c.mode = "ban"; if tweak then tweak(c) end end)
	V, C = W.V3, W.CF
	W.loud = only ~= nil
	W.part("Floor", V.new(0, -5, 0), V.new(4000, 10, 4000))
	W.start()
	local c, extra = fn(W)
	if name:find("wander ping 0.03") or name:find("walls") then extra = nil; print("     rays per player per second", math.floor((W.mod("Config") and W.acasts or 0) / 120)) end
	local clean = W.count(c) == 0 and not extra and #W.errors == 0
	if not clean then bad += 1 end
	print(string.format("%s %-34s %s %s", if clean then "ok  " else "FLAG", name, W.list(c), extra or ""))
end
local function wander(W, c, seconds, jumpy)
	local at = 0
	W.run(seconds, function()
		if W.now > at then
			at = W.now + 0.3 + math.random() * 1.5
			local a = math.random() * 6.28
			c.dir = V.new(math.cos(a), 0, math.sin(a))
			if math.random() < 0.15 then c.dir = V.zero end
			c.jump = jumpy and math.random() < 0.6
		end
	end)
end
for _, ping in { 0.03, 0.15, 0.35 } do
	case("wander ping " .. ping, function(W) local c = W.join("a", V.new(0, 3, 0), ping); W.run(3); wander(W, c, 120, true); return c end)
end
case("adad strafe", function(W)
	local c = W.join("a", V.new(0, 3, 0)); W.run(2); local s, at = 1, 0
	W.run(60, function() if W.now > at then at = W.now + 0.1 + math.random() * 0.25; s = -s; c.dir = V.new(s, 0, 0); c.jump = math.random() < 0.1 end end)
	return c end)
case("jitter 50ms spikes", function(W)
	local c = W.join("a", V.new(0, 3, 0)); W.run(2); local at = 0
	task = nil
	local till = 0
	local dirAt = 0
	W.run(120, function()
		if W.now > at then at = W.now + 0.4 + math.random(); till = W.now + 0.05 + math.random() * 0.15 end
		c.choke = W.now < till
		if W.now > dirAt then dirAt = W.now + 1; local a = math.random() * 6.28; c.dir = V.new(math.cos(a), 0, math.sin(a)); c.jump = math.random() < 0.5 end
	end)
	return c end)
for _, len in { 0.6, 1, 2, 4 } do
	case("lag freeze " .. len .. "s every 40s", function(W)
		local c = W.join("a", V.new(0, 3, 0)); W.run(2); local start = W.now
		local dirAt = 0
		W.run(160, function()
			c.choke = (W.now - start) % 40 > 40 - len
			if W.now > dirAt then dirAt = W.now + 2; local a = math.random() * 6.28; c.dir = V.new(math.cos(a), 0, math.sin(a)); c.jump = math.random() < 0.5 end
		end)
		return c end)
end
case("walls and corners", function(W)
	for x = -40, 40, 10 do for z = -40, 40, 10 do if (x + z) % 20 == 0 then W.part("Pillar", V.new(x, 10, z), V.new(4, 20, 4)) end end end
	local c = W.join("a", V.new(5, 3, 5)); W.run(3); wander(W, c, 120, true); return c end)
case("fall 60 then walk", function(W)
	W.part("Ledge", V.new(0, 60, 0), V.new(20, 2, 20))
	local c = W.join("a", V.new(0, 64, 0)); W.run(3); c.dir = V.new(1, 0, 0); W.run(8); return c, if c.pos.Y > 5 then "stuck up" else nil end)
case("steps", function(W)
	for i = 1, 30 do W.part("Step", V.new(10 + i * 4, i * 3 - 1.5, 0), V.new(4, 3, 10)) end
	local c = W.join("a", V.new(0, 3, 0)); W.run(3); c.dir = V.new(1, 0, 0); W.run(12, function() c.jump = true end); return c end)
case("lift", function(W)
	local lift = W.part("Lift", V.new(0, 0.5, 0), V.new(14, 1, 14))
	local c = W.join("a", V.new(0, 4, 0)); W.run(3); local t0 = W.now
	W.run(16, function() local t = (W.now - t0) % 8; local y = if t < 4 then t * 5 else (8 - t) * 5; lift._last = V.new(0, (if t < 4 then 5 else -5), 0); lift.CFrame = C.new(0, 0.5 + y, 0) end)
	return c end)
case("fast train", function(W)
	local tr = W.part("Train", V.new(0, 0.5, 0), V.new(14, 1, 40))
	local c = W.join("a", V.new(0, 4, 0)); W.run(3); tr._last = V.new(0, 0, 60)
	W.run(20, function() tr.CFrame = C.new(0, 0.5, tr.CFrame.Position.Z + 1) end); return c end)
case("parked car roof", function(W)
	local car = W.part("Car", V.new(20, 2.5, 0), V.new(6, 5, 10), { Anchored = false })
	local seat = W.part("Seat", V.new(20, 3, 0), V.new(2, 1, 2), { Class = "VehicleSeat", Anchored = false, CanCollide = false })
	car._p.Assembly = { car, seat }; seat._p.Assembly = { car, seat }
	local c = W.join("a", V.new(10, 3, 0)); car._p.Owner = c.plr; seat._p.Owner = c.plr
	W.run(2); c.dir = V.new(1, 0, 0); c.jump = true; W.run(0.2); W.run(3, function() if c.pos.X > 20 then c.dir = V.zero else c.jump = true end end)
	W.run(6); return c, if c.pos.Y < 7 then "not on roof " .. tostring(c.pos) else nil end)
case("riding someone's car", function(W)
	local car = W.part("Car", V.new(0, 1.5, 0), V.new(6, 1, 10), { Anchored = false })
	local seat = W.part("Seat", V.new(0, 2.5, 4), V.new(2, 1, 2), { Class = "VehicleSeat", Anchored = false, CanCollide = false })
	car._p.Assembly = { car, seat }; seat._p.Assembly = { car, seat }
	local d = W.join("driver", V.new(50, 3, 0)); local c = W.join("a", V.new(0, 5, 0)); car._p.Owner = d.plr; seat._p.Owner = d.plr; seat._p.Occupant = d.hum
	W.run(3); car._last = V.new(0, 0, 60)
	W.run(10, function() car._p.CFrame += V.new(0, 0, 1); seat._p.CFrame += V.new(0, 0, 1) end); return c end)
case("server teleport", function(W) local c = W.join("a", V.new(0, 3, 0)); W.run(3); W.AC.teleport(c.plr, C.new(200, 3, 0)); W.run(3); c.root.CFrame = C.new(-300, 3, 0); W.run(3); return c, if math.abs(c.pos.X + 300) > 2 then "not moved" else nil end)
case("respawns", function(W) local c = W.join("a", V.new(0, 3, 0)); for _ = 1, 5 do W.run(3); c.dir = V.new(1, 0, 0); W.run(2); W.spawnChar(c, c.spawn) end; W.run(2) return c end)
case("chairs", function(W)
	local s = W.part("Chair", V.new(8, 1, 0), V.new(2, 1, 2), { Class = "Seat" })
	local c = W.join("a", V.new(0, 3, 0)); W.run(3)
	for _ = 1, 3 do
		c.dir = V.new(1, 0, 0); W.run(0.3); c.dir = V.zero
		c.hum.SeatPart = s; s._p.Occupant = c.hum; c.pos = V.new(8, 3.5, 0); c.control = function() end; W.run(4)
		c.hum.SeatPart = nil; s._p.Occupant = nil; c.control = nil; W.run(1); c.dir = V.new(-1, 0, 0); W.run(1) c.dir = V.zero
	end
	return c end)
case("driving", function(W)
	local s = W.part("DriveSeat", V.new(4, 2, 0), V.new(2, 1, 2), { Class = "VehicleSeat", Anchored = false })
	local c = W.join("a", V.new(0, 3, 0)); W.run(3); c.hum.SeatPart = s; s._p.Occupant = c.hum; c.pos = V.new(4, 4, 0); s._p.Owner = c.plr
	local v = 0
	c.control = function(c, dt) v = math.min(v + 60 * dt, 120); c.pos += V.new(0, 0, v * dt); s._p.CFrame = C.new(c.pos - V.new(0, 2, 0)) end
	W.run(15); c.hum.SeatPart = nil; s._p.Occupant = nil; c.control = nil; W.run(4); return c end)
case("knockback explosion", function(W)
	local c = W.join("a", V.new(0, 3, 0)); W.run(3); local e = W.new("Explosion", { BlastPressure = 5e5, BlastRadius = 10, Position = V.new(3, 1, 0) }); e._p.Position = V.new(3, 1, 0); e.Parent = W.workspace
	W.step(); W.step(); c.vel = V.new(0, 100, 0); W.run(5); return c end)
case("boost dash", function(W)
	local c = W.join("a", V.new(0, 3, 0)); W.run(3); c.dir = V.new(1, 0, 0)
	for _ = 1, 4 do W.AC.boost(c.plr, { studs = 30, seconds = 0.3 }); c.speed = 116; W.run(0.3); c.speed = nil; W.run(2) end; return c end)
print(bad .. " bad")
