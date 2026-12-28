# Testing

## Automatic

```
rojo build test.project.json -o SelfTest.rbxlx
```

Open the file in Studio, press Play and don't touch the controls. It cheats on your own character for about six minutes and prints PASS or FAIL for each check. If any fail, open an issue with the output.

It covers speed, slow tweens, teleport, fly, low hovering, gaps, instant drops, noclip, spin, shaking, flying chairs, local speed, body movers and tool sizes, faked aim data, melee range, teleport hits, shooting through walls and past the gun's range, bad arguments, distance, floods and traps. It also checks that walking, lifts, seats, respawning and teleports from the server aren't flagged, and that a flying player actually gets pulled back down, even when their client refuses.

If `teleport`, `noclip` and `faster walkspeed` fail together, set `serverMoves = false` in `Config.luau` and use `AntiCheat.teleport` for every teleport your game does.

## By hand

Set `mode = "log"` and start a local server with two players.

| Check | Do this on the client | Expect |
|---|---|---|
| Normal play | ten minutes of jumping, ladders, swimming, seats, tools and dying | no `[AC]` flags |
| Dashes and teleports | use every movement ability in your game | no flags |
| Explosions and launch pads | get thrown by all of them | no flags |
| Vehicles | drive, jump off ramps, sail and fly everything you have | no flags |
| Moving platforms | ride every lift, train and vehicle | no flags |
| Silent aim | shoot a player while looking away, 10 times | `silentaim` |
| Aimlock | point the camera at a strafing player every frame for 30s | `aimlock` |
| Client deleted | play for a few seconds, delete the client script, then shoot and walk around | shots do nothing, `timeout` after a minute |
| Hitbox expander | set another player's `HumanoidRootPart.Size` to 15, 15, 15 on the client | `resized` within 10 seconds |
| Camera aimbot | point the camera at a strafing player without touching the mouse | `handless` or `aimlock` |
| BanMe blocked | remove the `banMe:FireServer` line from the client and keep playing | `banme` within about 90 seconds |
| Cooldowns | fire your attack remote every frame | damage only at the weapon's rate |
| Your remotes | send wrong types, huge numbers, `0/0` and extra arguments | `badargs`, nothing happens |

Then test with real lag: turn on Network Simulation in Studio at 200ms and play normally again.

Bans and saved history only work in a published game, so test those with an alt in a private server.
