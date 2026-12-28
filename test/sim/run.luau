-- runs every suite against the real modules: lune run test/sim/run [path to an AntiCheat folder]
local process = require("@lune/process")
local task = require("@lune/task")

local src = process.args[1] or "src/server/AntiCheat"
local WORKERS = 4

local jobs = {}
local function add(suite: string, env: { [string]: string }?, args: { string }?)
	table.insert(jobs, { suite = suite, env = env or {}, args = args or {} })
end

for _, suite in { "attack_limits", "attack_hard", "attack_windows", "attack_combos", "attack_client", "honest_dash" } do
	add(suite)
end
for _, suite in { "honest_basic", "honest_games", "honest_rough" } do
	for _, seed in { "5", "6" } do
		add(suite, { SEED = seed, ROUGH = "0" })
		add(suite, { SEED = seed, ROUGH = "1" })
	end
end
for seed = 1, 4 do
	add("attack_random", { GAP = "70" }, { tostring(seed), "80" })
end

-- how far a random attack may get: seconds at the coin, studs over the pit, studs up the wall, studs a second
local allowed = { coin = 1, pit = 12, pitdash = 12, wall = 12, speed = 16.6 }
local cracked, flagged, broken, total, best = 0, 0, 0, 0, {}

local function read(job, out: string)
	for line in out:gmatch("[^\n]+") do
		local word = line:match("^(%S+)")
		if word == "stopped" or word == "ok" then
			total += 1
		elseif word == "CRACKED" or word == "FLAG" then
			total += 1
			cracked += if word == "CRACKED" then 1 else 0
			flagged += if word == "FLAG" then 1 else 0
			print(job.suite, line)
		end
		if line:find("ERR", 1, true) then
			broken += 1
			print(job.suite, line)
		end
		if job.suite == "attack_random" and allowed[word] then
			best[word] = math.max(best[word] or 0, tonumber(line:match("^%S+%s+(%S+)")) or 0)
		elseif job.suite == "honest_dash" then
			flagged += tonumber(line:match("(%d+) flags")) or 0
		end
	end
end

local next, busy = 1, WORKERS
for _ = 1, WORKERS do
	task.spawn(function()
		while jobs[next] do
			local job = jobs[next]
			next += 1
			local result = process.exec("lune", { "run", "test/sim/" .. job.suite, src, table.unpack(job.args) }, { env = job.env })
			if not result.ok then
				broken += 1
				print(job.suite, "didn't finish", result.stderr)
			end
			read(job, result.stdout)
		end
		busy -= 1
	end)
end
while busy > 0 do
	task.wait(0.1)
end

for goal, most in allowed do
	local got = best[goal] or 0
	print(string.format("random attacks, %-8s best %.1f, allowed %.1f", goal, got, most))
	cracked += if got > most then 1 else 0
end
print(string.format("%d cases, %d attacks got through, %d honest flags, %d errors", total, cracked, flagged, broken))
process.exit(if cracked + flagged + broken > 0 then 1 else 0)
