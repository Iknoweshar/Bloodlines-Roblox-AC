# Testing

## Automatic

```
rojo build test.project.json -o SelfTest.rbxlx
```

Open the file in Studio, press Play and don't touch the controls. It cheats on your own character for about two minutes and prints PASS or FAIL for each check. If any fail, open an issue with the output.

It covers speed, teleport, fly, noclip, spin, melee range, teleport hits, bad arguments, floods and traps, and checks that normal walking isn't flagged.

## By hand

Set `mode = "log"` and start a local server with two players.

| Check | Do this on the client | Expect |
|---|---|---|
| Normal play | ten minutes of jumping, ladders, swimming, seats, tools and dying | no `[AC]` flags |
| Dashes and teleports | use every movement ability in your game | no flags |
| Silent aim | shoot a player while looking away, 10 times | `silentaim` |
| Aimlock | point the camera at a strafing player every frame for 30s | `aimlock` |
| Client deleted | delete the client script, then shoot and walk around | shots do nothing, `timeout` after a minute |
| BanMe blocked | remove the `banMe:FireServer` line from the client and keep playing | `banme` within about 90 seconds |
| Cooldowns | fire your attack remote every frame | damage only at the weapon's rate |
| Your remotes | send wrong types, huge numbers, `0/0` and extra arguments | `badargs`, nothing happens |

Then test with real lag: turn on Network Simulation in Studio at 200ms and play normally again.

Bans and saved history only work in a published game, so test those with an alt in a private server.
