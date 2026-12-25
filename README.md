# High Advanced Roblox AC

Server-side anti-cheat for Roblox, written in Luau. The client never decides anything, never reports on itself, and deleting it only takes away your ability to shoot.

## How it works

**Prevention comes first.** These are always on, whatever `mode` is set to:

- Movement the server can't explain gets pulled back
- Attacks only count from a position the server has verified, so teleporting in to hit someone does nothing
- The server works out hits, damage, cooldowns, ammo, reloads and range by itself
- Remotes refuse bad arguments, wrong permissions, wrong states, cooldown skips and floods

**Punishment is separate.** Detections add points to a layer (movement, physics, character, remote, state, automation, aim, session). Layers that agree count for more. Points drain over time, and a slower record survives rejoining.

| Score | Response |
|---|---|
| 5 | Warn |
| 9 | Restrict: guarded remotes and attacks stop for 30s |
| 14 | Kick |
| 14 on two separate layers, or two kicks in the last 7 days | Ban: 1 day, 7 days, 30 days, permanent |

Kick and ban messages only show a random code like `P@47`. The real reason goes to the server output, and to the private ban notes.

Three movement offences in 8 seconds also freezes the player on the server for 2 seconds. Punishments pause if a big part of the server gets flagged at once.

## Setup

1. `rojo serve`
2. **Turn on Server Authority if your game supports it.** Select Workspace in Studio and set `AuthorityMode` to `Server`. Roblox then simulates movement on the server, which beats any movement check a script can do. Test your game after, since custom movement has to be written for it. The anti-cheat detects it and hands movement over to the engine
3. Pass every remote through `guard`. Any it finds without one get listed in the output when the server starts
4. Set `mode` in `Config.luau` to `log`, `restrict`, `kick` or `ban`. It starts on `restrict`. Follow [TESTING.md](TESTING.md) before using `kick` or `ban`

## Remotes

```lua
local AntiCheat = require(game.ServerScriptService.Server.AntiCheat)
local Check = AntiCheat.check

local round = AntiCheat.machine("lobby", {
	lobby = { to = { "match" } },
	match = { to = { "lobby" }, after = 10 },
})

AntiCheat.guard(buyRemote, {
	args = { Check.string(30), Check.number(1, 99, true) },
	rate = 5,
	cooldown = 0.5,
	alive = true,
	when = round.is("lobby"),
	near = function() return workspace.Shop.Counter end,
	range = 12,
	allow = function(player) return not player:GetAttribute("Banned") end,
}, function(player, item, amount)
end)
```

`args` is required. Refused calls on cooldown, while dead or in the wrong state aren't flagged, because normal players spam buttons. Add `strict = true` if your client already blocks those.

## Combat

```lua
AntiCheat.weapon("Sword", { kind = "melee", damage = 20, range = 8, cooldown = 0.5, angle = 120, draw = 0.3 })
AntiCheat.weapon("Rifle", { kind = "gun", damage = 20, headDamage = 40, range = 400, cooldown = 0.1, ammo = 30, reload = 2 })

AntiCheat.guard(swingRemote, { args = {}, rate = 15 }, function(player)
	AntiCheat.attack(player, player.Character:FindFirstChildOfClass("Tool"))
end)

AntiCheat.guard(shootRemote, { args = { Check.vector(), Check.direction }, rate = 15 }, function(player, origin, direction)
	AntiCheat.attack(player, player.Character:FindFirstChildOfClass("Tool"), origin, direction)
end)
```

The name matches the Tool's name. The client only says "I attacked", never who got hit or for how much. Tag NPCs with `AntiCheatTarget` so swords can hit them. For auto-parry, call `AntiCheat.react(player, attackStartedAt)` whenever a parry lands.

## Movement

```lua
AntiCheat.teleport(player, CFrame.new(0, 10, 0))
AntiCheat.boost(player, { studs = 30, seconds = 0.3 })
AntiCheat.boost(player, { up = 25, seconds = 0.3 })
```

Set WalkSpeed and JumpPower **on the server**. Speed changed only on the client counts as cheating. Use `boost` for dashes and launches, since it only allows what you give it. `allow(player, seconds)` turns checks off completely, so avoid it.

## Other tools

`watchStat`, `own`, `position`, `canHit`, `canUse`, `reload`, `ammo`, `setEnemy`, `report`, `onFlag`, `unguarded`

## BanMe

Cheat scripts often hook `__namecall` to swallow any remote called `BanMe`. So the server regularly asks each client to fire it. If a player's aim data keeps arriving but their `BanMe` calls don't, something is blocking them, and that alone scores enough for a kick (in `restrict` mode, a 30s restriction). In `ban` mode, a second kick within 7 days becomes a ban. Lag, crashes and phones in the background stop both, so they don't count.

The reply also carries a quick check for hooked functions and redirected raycasts. That part is only a hint, and never punishes anyone by itself. Never put anything important behind it.

## Limits

- Someone who answers `BanMe` correctly instead of blocking it won't be caught by it

- Nothing in Luau stops an executor from injecting
- With Server Authority off, players still own their movement. Going slightly over the speed limit, or gaining a few studs before being pulled back, is possible
- Aim checks are evidence, not proof. Smoothed aimbots can pass as a good player, and ESP is only noticed when someone follows players through walls
- Touch players skip the silent aim check, and a client can pretend to be on touch
- Vehicles only get speed, teleport and wall checks
- Anything you don't put through `guard`, `attack` or `teleport` isn't protected
