-- widest pit an honest player can get over: run, jump at the edge, one server dash at the best moment
local process = require("@lune/process")
local engine = require("./engine")
local src = (process.args[1] or "src/server/AntiCheat")
local loud = process.args[2]
local function try(gap, wait, dash, up)
	math.randomseed(3)
	local W = engine(src, function(c) c.mode = "restrict" end); W.loud = loud ~= nil; if loud then print("##", gap, wait, dash, up) end
	local V = W.V3
	W.part("A", V.new(-45, -5, 0), V.new(100, 10, 60)); W.part("B", V.new(5 + gap + 200, -5, 0), V.new(400, 10, 60))
	W.start(); local c = W.join("a", V.new(-20, 3, 0)); W.run(2); c.dir = V.new(1, 0, 0)
	local jumped
	W.run(6, function()
		local x = c.pos.X
		if not jumped and x > 5.4 then jumped = W.now; c.jump = true end
		if dash > 0 and jumped and jumped > 0 and W.now - jumped > wait then jumped = -1; c.root.AssemblyLinearVelocity = V.new(dash, up, 0) end
	end)
	return c.root.Position.X > 5 + gap and c.root.Position.Y > 2, W.count(c), W.errors[1]
end
for _, d in { { 0, 0 }, { 50, 0 }, { 50, 40 }, { 80, 0 } } do
	local best, flags = 0, 0
	for gap = 4, 120, 4 do
		local ok = false
		for _, w in { 0, 0.1, 0.2, 0.3, 0.45 } do local a, f, e = try(gap, w, d[1], d[2]); flags += f; if e then print('ERR', e) end; if a then ok = true end end
		if ok then best = gap else break end
	end
	print(string.format("dash %d up %d: honest player clears %d studs, %d flags", d[1], d[2], best, flags))
end
