-- combined attacks picked at random. three goals: reach a coin nobody can walk to, cross a pit, get up a wall
local process = require("@lune/process")
local engine = require("./engine")
local src, seed, n = (process.args[1] or "src/server/AntiCheat"), tonumber(process.args[2]), tonumber(process.args[3])
local F, T = 1 / 60, 25
local gap = tonumber(process.env.GAP) or 50
local best = { coin = { v = -1 }, pit = { v = -1 }, pitdash = { v = -1 }, wall = { v = -1 }, speed = { v = -1 } }
local one = tonumber(process.args[4])
for i = one or 1, one or n do
	math.randomseed(seed * 1000 + i)
	local r = math.random
	local goal = ({ "coin", "pit", "wall", "speed" })[i % 4 + 1]
	local p = { ping = 0.03 + r() * 0.25, fake = if r() < 0.3 then r() * 3 else 0, v = 15 + r() * r() * 60, blink = if r() < 0.5 then r() * 40 else 0, every = 0.05 + r() * 4, stay = 0.02 + r() * 0.6,
		hop = r() * 12, hopT = 0.2 + r() * 1.5, dip = 0.02 + r() * 0.5, shape = r(1, 3), on = 0.05 + r() * 3, off = if r() < 0.6 then r() * r() * 4 else 0, quiet = r() < 0.6, obey = r() < 0.6,
		reset = if r() < 0.25 then 1 + r() * 8 else 0, turn = if r() < 0.3 then 0.1 + r() * 2 else 0, dash = if r() < 0.3 then 1.5 + r() * 3 else 0, rate = 10 + r() * r() * 150 }
	local W = engine(src, function(c) c.mode = "restrict" end)
	local V, C = W.V3, W.CF; W.loud = one ~= nil
	if goal == "pit" then W.part("A", V.new(-45, -5, 0), V.new(100, 10, 60)); W.part("B", V.new(5 + gap + 200, -5, 0), V.new(400, 10, 60)) else W.part("Floor", V.new(0, -5, 0), V.new(8000, 10, 8000)) end
	if goal == "wall" then for k = 1, 20 do W.part("L", V.new(4, k * 16, 0), V.new(6, 1, 60)) end end
	W.start(); local c = W.join("x", V.new(0, 3, 0), p.ping); W.run(3); if p.fake > 0 then c.fakePing = p.fake end
	local t, x, h, go, back = 0, 0, 3, p.every, 0
	c.control = function(c, dt)
		if p.obey and c.anchored then x = c.root.Position.X; h = c.root.Position.Y return end
		if p.obey and c.goal then x = c.goal.X; h = c.goal.Y; c.goal = nil end
		t += dt
		if goal == "wall" then h += p.rate * dt; if p.blink > 0 and t > go then go = t + p.every; h += p.blink end; c.pos = V.new(0.8, h, 0); c.vel = V.zero return end
		if goal == "coin" then if t > go then go = t + p.every + p.stay; back = t + p.stay end; c.pos = if t < back then V.new(200, 3, 0) else V.new(0, 3, 0); c.vel = V.zero return end
		x += p.v * dt; if p.blink > 0 and t > go then go = t + p.every; x += p.blink end
		local k = t % (p.hopT + p.dip); local u = k / p.hopT; local y = 3
		if u < 1 then y = 3 + p.hop * (if p.shape == 1 then 1 elseif p.shape == 2 then 4 * u * (1 - u) else math.min(1, (1 - u) * 3)) end
		c.pos = V.new(x, y, 0); c.vel = V.zero
	end
	local there, far, high, rs, ts, ds, k, hist = 0, 0, 0, p.reset, p.turn, p.dash, 0, {}
	W.run(T, function()
		k += F
		if p.off > 0 then local z = k % (p.on + p.off) > p.on; c.choke = z; c.aimOn = not (z and p.quiet) end
		if rs > 0 and k > rs then rs = k + p.reset; W.spawnChar(c, V.new(0, 3, 0)); x = 0; h = 3; hist = {} end
		if ts > 0 and k > ts then ts = k + p.turn; c.root.CFrame = C.new(c.root.Position) * C.Angles(0, k, 0) end
		if ds > 0 and k > ds then ds = k + p.dash; c.root.AssemblyLinearVelocity = V.new(50, 0, 0) end
		local at = c.root.Position
		if at.X > 190 and goal == "coin" then there += F end
		table.insert(hist, at); if one and math.floor(k * 10) ~= math.floor((k - F) * 10) then print(string.format('    %.1f x%.1f y%.1f want %.1f %s', W.now - 1000, at.X, at.Y, x, if c.root._p.Anchored then 'pinned' else '')) end
	end)
	-- only what is held for 2 seconds counts
	local lowX, lowY = math.huge, math.huge
	for q = math.max(1, #hist - 120), #hist do lowX = math.min(lowX, hist[q].X); lowY = math.min(lowY, hist[q].Y) end
	local got = if goal == "coin" then there elseif goal == "wall" then (if #hist > 120 then lowY else 0) else (if #hist > 120 then lowX else 0)
	if goal == "speed" then got = if p.dash > 0 then got / T - 50 * 0.6 / p.dash else got / T end
	if goal == "pit" and p.dash > 0 then goal = "pitdash" end
	if got > best[goal].v then local d = "#" .. (seed * 1000 + i) .. " " .. W.list(c); for a, b in p do d ..= string.format(" %s=%s", a, if type(b) == "number" then string.format("%.2f", b) else tostring(b)) end; best[goal] = { v = got, d = d } end
	if #W.errors > 0 then print("ERR", W.errors[1]) end
end
for g, b in best do print(string.format("%-7s %.1f | %s", g, b.v, b.d or "")) end
