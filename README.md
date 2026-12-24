# High Advanced Roblox AC

Server-authoritative anti-cheat for Roblox, written in Luau. The server decides everything. Client reports are hints and can't punish anyone on their own.

## How it works

Each detection has a weight and a confidence and belongs to a layer. Points add up per layer, layers that agree with each other count for more, and scores drain over time. A slower score survives rejoining, so spacing out cheats doesn't reset anything.

| Layer | Catches |
|---|---|
| Movement | speed, teleport, fly, infinite jump, noclip, wall hanging, seat abuse |
| Physics | spin and velocity flings, invalid positions |
| Character | broken characters, stacked tools, equip spam, spoofed humanoid states |
| Remote | floods, bad arguments, trap remotes, reach, rapid fire |
| State | acting while dead, invalid transitions, impossible stat gains |
| Automation | macro timing, impossible click rates, endless grinding |
| Aim | silent aim, aimlock, snap aim, inhuman flicks and accuracy, tracking through walls |
| Session | missing or tampered client |
| Client | local property changes, hitboxes, ESP highlights, replaced functions, redirected raycasts and mouse hits |

| Response | When |
|---|---|
| Pull back | any bad movement |
| Warn | score 5 |
| Restrict | score 9, guarded remotes and hits stop working for 30s |
| Kick | score 14, or a long record of smaller flags |
| Ban | score 14 with two layers holding strong evidence, or two kicks in the last 7 days |

Bans go 1 day, 7 days, 30 days, permanent. If a big part of the server gets flagged at once, punishments pause, since that's usually a game bug.

## Setup

```
rojo serve
```

Set `mode` in `Config.luau` to `log`, `restrict`, `kick` or `ban`. Start on `log` and follow [TESTING.md](TESTING.md) before moving up. History needs API access to DataStores turned on in the experience settings.

## Usage

```lua
local AntiCheat = require(game.ServerScriptService.Server.AntiCheat)
local Check = AntiCheat.check

AntiCheat.guard(buyRemote, {
	rate = 5,
	alive = true,
	args = { Check.string(30), Check.number(1, 99, true) },
}, function(player, item, amount)
end)

if AntiCheat.canUse(player, tool, 0.5) and AntiCheat.canHit(player, targetCharacter, 8) then
	humanoid:TakeDamage(10)
end

AntiCheat.guard(shootRemote, {
	rate = 12,
	alive = true,
	args = { Check.vector(), Check.direction },
}, function(player, origin, direction)
	local tool = player.Character:FindFirstChildOfClass("Tool")
	if not tool or not AntiCheat.canUse(player, tool, 0.1) then
		return
	end
	local shot = AntiCheat.shoot(player, origin, direction, { range = 500 })
	if shot and shot.target then
		shot.target.Humanoid:TakeDamage(if shot.head then 40 else 20)
	end
end)

local round = AntiCheat.machine("lobby", {
	lobby = { to = { "match" } },
	match = { to = { "lobby" }, after = 10 },
})
if round.try(player, "match") then
end

AntiCheat.watchStat(player, player.leaderstats.Cash, 5000)
AntiCheat.own(workspace.Crates)

AntiCheat.teleport(player, CFrame.new(0, 10, 0))
AntiCheat.allow(player, 3)

AntiCheat.onFlag(function(player, reason, info, score)
end)
print(AntiCheat.report(player))
```

- Send the origin and direction from the client, never who got hit. `shoot` works out the hit on the server
- Silent aim and accuracy checks only see guns that use `shoot`. Aimlock, snaps and wall tracking work without it
- `setEnemy(function(player, other) end)` changes who counts as an enemy. By default it's anyone not on the same team
- `teleport` for your own teleports, `allow` before dashes, launches and knockback
- `pattern = true` on a guard checks for macros. Leave it off for hold-to-fire weapons
- `own` keeps loose parts on the server so players can't fling them
- Set the attribute `maxSpeed` on seats faster than 250 studs/s
- Set the attribute `allowed` on body movers or highlights your game adds to characters
- For double jump, raise `airJumps` and set the `c_airjump` weight to 0

## Limits

- Nothing in Luau can stop an executor from injecting
- Client checks can be bypassed, which is why they can't punish alone
- Aim checks go by behaviour, so they're evidence and not proof. On their own they restrict, and only kick after building up over time
- Heavily smoothed or randomised aimbots can pass as a good player
- ESP is only noticed when someone follows players through walls. Drawing it can't be seen from a script
- Touch players skip the silent aim check
- Turn off or loosen the aim checks if your game has aim assist, wallhack abilities or a radar
- Vehicles are only checked for top speed and teleports
- Remotes you don't pass to `guard` aren't protected
