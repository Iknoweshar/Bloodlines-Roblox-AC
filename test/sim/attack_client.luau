local process = require("@lune/process")
local engine = require("./engine")
local src, only = (process.args[1] or "src/server/AntiCheat"), process.args[2]
local V, C
local wins, total, bad, honest = 0, 0, 0, 0
local function case(name, secs, mode, want, fn)
	if only and only ~= "" and not name:find(only, 1, true) then return end
	math.randomseed(tonumber(process.env.SEED or "4"))
	local W = engine(src, function(c) c.mode = mode end)
	V, C = W.V3, W.CF; W.loud = only ~= nil and only ~= ""
	W.part("Floor", V.new(0, -5, 0), V.new(4000, 10, 4000)); W.start()
	local c, info = fn(W, secs)
	local errs = if #W.errors > 0 then " ERRORS " .. W.errors[1] else ""
	if want == "clean" then
		honest += 1
		local ok = W.count(c) == 0 and errs == ""
		if not ok then bad += 1 end
		print(string.format("%s %-46s %s%s%s", if ok then "ok     " else "FLAG   ", name, W.list(c), if c.gone then " REMOVED" else "", errs))
	else
		total += 1
		local got = W.count(c, want) > 0
		if not got then wins += 1 end
		print(string.format("%s %-46s %s %s%s%s", if got then "caught " else "CRACKED", name, W.list(c), info or "", if c.gone then " REMOVED" else "", errs))
	end
end
local function two(W, d) local c, v = W.join("x", V.new(0, 3, 0)), W.join("v", V.new(d or 50, 3, 0)); c.look = V.new(1, 0, 0); W.run(4); return c, v end
local function walk(W, c, secs, each) local at = 0; W.run(secs, function() if W.now > at then at = W.now + 1 + math.random(); local a = math.random() * 6.28; c.dir = V.new(math.cos(a), 0, math.sin(a)); c.jump = math.random() < 0.3 end; if each then each() end end) end
local function to(c, v) return (v.pos - c.pos - V.new(0, 1.5, 0)).Unit end

-- cheats
case("local WalkSpeed 100, standing", 20, "restrict", "altered", function(W, s) local c = two(W); c.over[c.hum] = { WalkSpeed = 100 }; W.run(s); return c end)
case("local WalkSpeed inf", 20, "restrict", "altered", function(W, s) local c = two(W); c.over[c.hum] = { WalkSpeed = math.huge }; W.run(s); return c end)
case("local JumpPower 200", 20, "restrict", "altered", function(W, s) local c = two(W); c.over[c.hum] = { JumpPower = 200 }; W.run(s); return c end)
case("local gravity 50", 20, "restrict", "altered", function(W, s) local c = two(W); c.over[W.workspace] = { Gravity = 50 }; W.run(s); return c end)
case("fly script movers, hovering a stud", 20, "restrict", "mover", function(W, s) local c = two(W); c.extra = { W.new("BodyGyro"), W.new("BodyVelocity") }; W.run(s); return c end)
case("hitbox expander, root", 20, "restrict", "resized", function(W, s) local c, v = two(W); c.over[v.root] = { Size = V.new(15, 15, 15) }; W.run(s); return c end)
case("big tool handle", 20, "restrict", "resized", function(W, s) local c = two(W); local t = W.tool(c, "Sword"); local h = W.new("Part", { Name = "Handle", Size = V.new(1, 1, 4) }); h.Parent = t; c.over[h] = { Size = V.new(1, 1, 30) }; W.run(s); return c end)
case("second script sending aim data", 20, "restrict", "forged", function(W, s) local c, v = two(W); local at = 0; W.run(s, function() if W.now > at then at = W.now + 0.2; W.services.ReplicatedStorage:GetChildren(); W.send(c, W.aim, c.pos, to(c, v), false, (c.n or 0) + 1, 1); c.rewrite = false end end); return c end)
case("reports stripped from packets", 40, "restrict", "blind", function(W, s) local c = two(W); c.tamper = function(a) a[6] = nil; a[7] = nil; a.n = 5 end; W.run(s); return c end)
case("client deleted, BanMe answered by a fake", 90, "restrict", "banme", function(W, s) local c = two(W); c.banme = false; W.banMe._onclient = function(_, v) W.task.delay(0.05, function() W.send(c, W.banMe, v, 1) end) end; W.run(s); return c end)
case("camera aimlock, hand off the mouse", 60, "restrict", "handless", function(W, s) local c, v = two(W, 40); c.nohands = true; local at, d = 0, 1; W.run(s, function() if W.now > at then at = W.now + 1.2; d = -d; v.dir = V.new(0, 0, d) end; c.look = to(c, v) end); return c end)
case("camera snaps between two players", 60, "restrict", "handless", function(W, s) local c, v = two(W, 40); local v2 = W.join("v2", V.new(30, 3, 30)); c.nohands = true; local at, k = 0, 0; W.run(s, function() if W.now > at then at = W.now + 0.8; k += 1 end; c.look = to(c, if k % 2 == 0 then v else v2) end); return c end)
for _, junk in { "nan", "string", "huge", "table", "missing" } do
	case("garbage packets: " .. junk, 20, "restrict", "badargs", function(W, s) local c = two(W)
		c.tamper = function(a) if junk == "nan" then a[4] = 0 / 0 elseif junk == "string" then a[5] = "x" elseif junk == "huge" then a[4] = math.huge elseif junk == "table" then a[6] = { 1, 2 }; a[7] = {}; a.n = 7 else a[4] = nil; a[5] = nil end end
		W.run(s); return c end)
end
-- honest
case("honest: walking, mouse moving", 120, "ban", "clean", function(W, s) local c, v = two(W); walk(W, c, s, function() if math.random() < 0.05 then local a = math.random() * 6.28; c.look = V.new(math.cos(a), 0, math.sin(a)) end end); return c end)
case("honest: server changes speed and jump, ping 0.4", 120, "ban", "clean", function(W, s) local c = W.join("x", V.new(0, 3, 0), 0.4); W.run(4); local at, fast = 0, false; c.over[c.hum] = { WalkSpeed = 16, JumpPower = 50 }; c.speed = 16
	walk(W, c, s, function() if W.now > at then at = W.now + 0.5 + math.random() * 8; fast = not fast; local v = if fast then 30 else 16; c.hum.WalkSpeed = v; c.hum.JumpPower = v * 3; W.task.delay(0.4, function() c.over[c.hum] = { WalkSpeed = v, JumpPower = v * 3 }; c.speed = v end) end end); return c end)
case("honest: client dash movers, 0.3s each", 90, "ban", "clean", function(W, s) local c = two(W); local g = W.new("BodyVelocity"); W.run(s, function() c.extra = if W.now % 1.7 < 0.3 then { g } else {} end); return c end)
case("honest: server made movers", 40, "ban", "clean", function(W, s) local c = two(W); W.new("BodyForce", { Force = V.new(0, 100, 0) }).Parent = c.root; W.run(s); return c end)
case("honest: another player grows on the server", 60, "ban", "clean", function(W, s) local c, v = two(W); for i = 1, 12 do local was = v.root.Size; c.over[v.root] = { Size = was }; v.root.Size = V.new(2, 2, 1) * (if i % 2 == 0 then 1 else 4); W.run(1); c.over[v.root] = nil; W.run(4) end; return c end)
case("honest: gamepad tracking a strafing player", 90, "ban", "clean", function(W, s) local c, v = two(W, 40); c.input = "Gamepad1"; c.nohands = true; local at, d, e = 0, 1, 0; W.run(s, function() if W.now > at then at = W.now + 1.2; d = -d; v.dir = V.new(0, 0, d) end; e += (math.random() - 0.5) * 0.02 - e * 0.05; c.look = (to(c, v) + V.new(0, 0, e)).Unit end); return c end)
case("honest: car camera turning by itself", 90, "ban", "clean", function(W, s) local c, v = two(W, 40); c.nohands = true; W.run(s, function() local a = W.now * 0.8; c.look = V.new(math.cos(a), 0, math.sin(a)) end); return c end)
case("honest: camera drifting near a player", 120, "ban", "clean", function(W, s) local c, v = two(W, 40); c.nohands = true; W.run(s, function() local a = math.sin(W.now * 0.7) * 0.3; c.look = V.new(math.cos(a), 0, math.sin(a)) end); return c end)
for _, loss in { 0.3, 0.7 } do case("honest: " .. loss * 100 .. "% packets lost", 200, "ban", "clean", function(W, s) local c = two(W); walk(W, c, s, function() c.aimOn = math.random() > loss end); return c end) end
case("honest: lag spikes up to 6s", 200, "ban", "clean", function(W, s) local c = two(W); W.run(s, function() c.choke = W.now % 40 > 34; if W.now % 3 < 0.02 then c.look = V.new(math.random() - 0.5, 0, math.random() - 0.5).Unit end end); return c end)
case("honest: dying and respawning", 90, "ban", "clean", function(W, s) local c = two(W); for _ = 1, 8 do c.hum.Health = 0; W.run(4); W.spawnChar(c, c.spawn); W.run(7) end; return c end)
case("honest: others leaving mid report", 60, "ban", "clean", function(W, s) local c = two(W); for i = 1, 12 do local o = W.join("o" .. i, V.new(10, 3, i * 5)); W.run(3); W.leave(o); W.run(1) end; return c end)
print(string.format("%d of %d cheats got through, %d of %d honest players flagged", wins, total, bad, honest))
