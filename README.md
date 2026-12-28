# Bloodlines Roblox AC

Server-side anti-cheat for Roblox, written in Luau. The server decides everything. The client half only reports what it sees, and the server compares that with the truth. It never decides anything, and deleting it just stops you shooting.

## How it works

**Blocking comes first:**

- Movement the server can't explain gets pulled back, and the server holds the character there for a moment. It doesn't ask the client, so a cheat can't refuse
- Attacks only count from a position the server has verified, so teleporting in to hit someone does nothing
- The server works out hits, damage, cooldowns, ammo, reloads and range by itself
- Remotes, prompts, click detectors and touches are refused when the arguments, distance, state or timing are wrong

**Punishment is separate.** Detections add points to a layer (movement, physics, character, remote, state, automation, aim, client, session). Layers that agree count for more. Points drain over time, a first movement offence barely counts, and a slower record survives rejoining.

| Score | Response |
|---|---|
| 5 | Warn |
| 9 | Restrict: guarded remotes and attacks stop for 30s |
| 14 | Kick |
| 14 with two layers on 3 or more, or after two kicks in 7 days | Ban: 1 day, 7 days, 30 days, permanent |

Kick and ban messages only show a random code like `P@47`. The real reason goes to the server output and to the private ban notes.

Bans also cover alt accounts, and on PC and Mac they block the device for a day. Turn that off with `banAlts` and `banDevice`. To lift a ban early, use `Players:UnbanAsync`, because unbanning from the Creator Hub leaves the device blocked.

Three movement offences in 20 seconds also freezes the player for 2 seconds, and so does ignoring a pull back. Each freeze within a minute of the last one is twice as long, up to 15 seconds, and takes one offence less to set off. If half the server gets flagged for movement at once, those punishments pause for a few seconds, since that's a server problem and not ten cheaters.

## Setup

1. `rojo serve`
2. **Turn on Server Authority if your game supports it.** Select Workspace in Studio and set `AuthorityMode` to `Server`. Roblox then simulates movement on the server, which beats any movement check a script can do. Custom movement has to be written for it, so test your game after. The anti-cheat notices and leaves movement to the engine
3. Put every remote, prompt and click detector through the functions below. Any it finds without one get listed in the output when the server starts
4. Set `mode` in `Config.luau`. It starts on `restrict`

| Mode | Does |
|---|---|
| `log` | Only prints. Players are never moved, stopped or punished, but bad attacks and remote calls are still refused |
| `restrict` | Pulls back and restricts, never kicks |
| `kick` | Kicks too |
| `ban` | Kicks and bans. Roblox wants your game's rules posted where players can read them first |

Go through [TESTING.md](TESTING.md) before using `kick` or `ban`.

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
}, function(player, item, amount)
end)
```

`args` is required. Calls on cooldown, while dead or when `when` says no are refused quietly, because normal players spam buttons. Add `strict = true` if your client already blocks those, and they get flagged as well. Use `allow` for things a normal player can never send, like admin remotes. That one always flags.

## Prompts, clicks and touches

```lua
AntiCheat.prompt(chest.Prompt, { cooldown = 1, sight = true, when = round.is("match") }, function(player)
end)

AntiCheat.click(button.ClickDetector, {}, function(player)
end)

AntiCheat.touch(checkpoint, { range = 8 }, function(player)
end)
```

Exploiters can fire all three from anywhere. Roblox only checks the distance on a prompt's `Triggered`, and checks nothing at all on click detectors. Keep them on anchored parts, or they can be dragged over. Add `sight = true` to refuse them through walls. It works on remotes with `near` too.

A cheater can also just not touch things, so don't rely on `Touched` for kill bricks or finish lines. Check `AntiCheat.position(player)` instead.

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

The name matches the Tool's name, and players can only hold one at a time. Swapping weapons blocks attacks for 0.3 seconds after a shot, which is `swapDelay` in the config, and `draw` makes a weapon slower to bring out. The client only says "I attacked", never who got hit or for how much. For guns, send the camera's position and the direction of the crosshair. First person, third person and firing from the muzzle all work.

Tag NPCs with `AntiCheatTarget` so swords can hit them. Players on the same team can't hurt each other unless you change that with `setEnemy`. To catch auto-parry, save `os.clock()` on the server when an attack starts and call `AntiCheat.react(player, thatTime)` when it gets parried.

## Movement

```lua
AntiCheat.teleport(player, CFrame.new(0, 10, 0))
AntiCheat.boost(player, { studs = 30, seconds = 0.3 })
AntiCheat.boost(player, { up = 25, seconds = 0.3 })
```

Moving a character from a server script with `PivotTo` works too, but `AntiCheat.teleport` is the safer choice. If every teleport in your game uses it and every dash uses `boost`, set `serverMoves = false`, so nothing else can count as one.

Setting `AssemblyLinearVelocity` on a character from the server is picked up by itself while `serverMoves` is on. It allows the distance that push would carry them, once, and they still have to fall.

Set WalkSpeed and JumpPower **on the server**. Speed changed only on the client counts as cheating. Use `boost` for dashes and launches, since it only allows what you give it. `allow(player, seconds)` turns the checks off completely, so avoid it.

What gets checked, all from positions the server saw:

- **Speed** in short bursts and over the long run, so tweening slightly too fast adds up and gets caught
- **Height** against how high they can jump and how long they've been off the ground
- **Gravity**. Anyone in the air has to be falling. Hovering, gliding and bouncing on nothing all fail this, even with quick taps on the floor in between, and so does floating just above the floor
- **Every frame**, for jumps too big to be real, so blinking somewhere and back between checks doesn't work
- **After a teleport, spawn or revive**, they have to be where the server put them. Offences and freezes carry over a respawn
- **Climbing** at the speed the game allows, so ladders can't be used to shoot upwards
- **Gaps**. Nobody can cross more empty space than they can jump, however bad their connection is
- **Walls**, including squeezing through bars, going through floors and sitting on a seat behind a wall
- **Drops**. Falling faster than gravity allows is a teleport
- **Vehicles** can't fly without something lifting them, or jump ahead faster than they were driving

| If your game has | Do this |
|---|---|
| Double jumps | `airJumps = 1` in the config |
| Sprinting set by the client | Move it to the server, or set `clientSpeed` to the top speed |
| Doors that only open on the client | `AntiCheat.ignore(door)` on the server, again for every new copy. The `AntiCheatIgnore` tag works too, but cheaters can see tags |
| Loose crates or rafts players stand on | `AntiCheat.own(object)`, or whoever is nearest controls them |
| Loose lifts with a body mover in them | Nothing. The server takes them over when the player controlling one steps on it |
| Seats you put players in from far away | `AntiCheat.allow(player, 1)` right before |
| Tools with a `BodyVelocity` or `LinearVelocity` in them | Turn it off when it isn't being used, checks are looser while it's on |
| Explosions that throw players | Parent them straight to `workspace` |
| Vehicles over 250 studs a second | Raise `seatSpeed`, or set `maxSpeed` as an attribute on the seat |
| Planes, helicopters and boats with no body mover, or boats on water made of parts | Set a `flies` attribute to true on the seat, or it gets pulled down once it's 16 studs above the ground |
| Gliders or slow falling done on the client | Use `boost`, or a `BodyForce` the server made |
| Vehicles with no `VehicleSeat`, constraints or body movers | Set `maxSpeed` on the seat, or it counts as a loose chair and only goes walking speed |
| Client scripts that change WalkSpeed, jump or gravity | Do it on the server, or set the weight of `altered` to 0 |
| Client scripts that keep a body mover on the character | Make it on the server, or set the weight of `mover` to 0. Dashes under 4 seconds are fine |
| Client scripts that resize characters or tool handles | Set the weight of `resized` to 0 |
| Lock-on cameras for mouse players | Set the weight of `handless` to 0 |
| Tap to shoot on phones | `tapToShoot = true` |
| A camera over 140 studs from the player | Raise `cameraReach` |

## Everything else

| Function | Does |
|---|---|
| `position(player)` | Where they are, or nil if the server doesn't believe it |
| `watchStat(player, value, perMinute)` | Flags gains above that rate. Call it after their data loads and leave room for purchases |
| `canHit(player, target, range)` | Range and wall check for your own melee code |
| `canUse(player, tool, cooldown)` | Cooldown for tools that aren't weapons |
| `reload(player, tool)`, `ammo(player, name)` | Reloading and what's left |
| `flag(player, reason, info)` | Add points from your own checks. Half a point each, unless you add the reason to `detections` in the config |
| `onFlag(fn)` | Runs on every flag, for webhooks or admin panels |
| `report(player)`, `score(player)`, `restricted(player)` | What it knows about someone |
| `unguarded()` | Lists remotes, prompts and click detectors nothing checks |

Every detection's weight is in `Config.luau`. Setting one to 0 stops it from scoring. Bad movement still gets pulled back unless you also set `pullBack = false`.

## The client half

Some cheats only change things on the player's own machine, so the server never sees them. The client reports these once a second, and the server flags anything that stays wrong for 4 seconds:

| Report | Catches |
|---|---|
| WalkSpeed, jump and gravity | Values changed on the client, even while standing still |
| Body movers on the character | Fly scripts, before they take off |
| Sizes of nearby players and the held tool | Hitbox expanders |
| Whether the mouse really moved | Aimbots that turn the camera by themselves |

Shooting needs the same packets, so blocking them stops the cheater's gun as well. Every packet is numbered, so a second script sending fake ones clashes with the real one, and leaving the reports out gets flagged too.

A good enough cheat can still fake every number in there. So these reports only ever add points, they never clear anyone, and no other check depends on them. Points from them stop at 10, enough to restrict someone but not to ban on their own. Staying flagged for minutes can still lead to a kick.

## BanMe

Cheat scripts often hook `__namecall` to swallow any remote called `BanMe`. So the server regularly asks each client to fire it. If a player's aim data keeps arriving but their `BanMe` calls don't, something is blocking them, and that alone scores enough for a kick. Each answer also has to carry the right packet number, so a script that only copies the reply gets caught. Lag, crashes and phones in the background stop both, so they don't count.

It only catches scripts that block it. Anyone who lets it through isn't noticed by this.

## Executors that hide their hooks

Newer executors like Potassium and Volt hook everything without leaving a trace and can answer `BanMe` or fake their aim data. So treat `BanMe` as a bonus. Everything that blocks a cheat runs on the server and only uses what the server saw happen.

Aim data can be faked, but a shot has to really hit. The server measures how close each hit on a moving player was to dead centre. An aimbot stays within a third of a stud hit after hit, and people don't.

## What cheaters can see

Dex and tools like it only show what Roblox sends to the player. From the anti-cheat, that's the client script and one folder of remotes. The checks, settings and scores never leave the server.

The folder and the aim remote get random names in every server, so scripts can't look them up by name. `BanMe` and the traps keep their names because they're bait. This only slows people down, so nothing relies on it.

Your own game works the same way. Players can read anything in `ReplicatedStorage`, `StarterGui` and `Workspace`, so keep admin lists, loot odds and keys in `ServerStorage` or `ServerScriptService`.

## Limits

- Nothing in Luau stops an executor from injecting, and current ones hide their hooks from scripts. That's why nothing here looks for hooks
- A cheat that fakes all of its aim data, with human mistakes in it, looks the same as a good player. It still can't shoot through walls, past the gun's range, faster than the gun fires, or from anywhere but where it's standing
- Aim checks need a pattern over many shots. Silent aim that only bends shots a few studs, smoothed aimbots and careful ESP can get past them
- With Server Authority off, players own their movement. Going up to about 3% over the speed limit, floating under a stud off the floor, or gaining a few studs before being pulled back, is possible
- If your game's own dash goes off in the middle of a jump, a cheater can stretch it over a gap about 50 studs wide. An honest player gets over about 36. Without a dash they can't
- A game script that reads a character's position and writes it back can make a teleport look like the server did it. Use `AntiCheat.teleport` and `boost`, and set `serverMoves = false`
- Someone losing half their packets can get pulled back now and then without cheating
- A cheat that rewrites the client's reports gets past everything in the client half. Aimbots that move the real mouse get past the mouse check
- An aimbot that misses on purpose or adds enough wobble can stay under the hit check
- Vehicles are checked more loosely than players. A car can hover up to 16 studs off the ground, and up to 250 studs a second is allowed unless you set `maxSpeed` on the seat
- Someone whose connection freezes for over 2 seconds gets put back where they were, without points for it. A cheat can fake a freeze too, but never gets further than walking would have
- A teleport can show on the server for about a tenth of a second before it's undone. Use `AntiCheat.touch` or `AntiCheat.position` for pickups and finish lines, never plain `Touched`
- DragDetectors aren't covered
- Anything you don't put through the functions above isn't protected
- It was tuned in a simulator (`test/sim`), so start your own game on `log` and check the output before punishing anyone
