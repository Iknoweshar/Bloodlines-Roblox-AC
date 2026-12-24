# Testing

Keep `mode = "log"`. Use a local server with two players in Studio. Flags show in the server output as `[AC]`.

Run the client snippets from a client command bar. First play normally for ten minutes with jumping, ladders, swimming, seats, tools and respawning. You should see no flags.

`me` is `game.Players.LocalPlayer.Character` and `root` is `me.HumanoidRootPart`.

| Check | Do this on the client | Expect |
|---|---|---|
| Speed | `me.Humanoid.WalkSpeed = 60` and run | `speed`, pulled back |
| Teleport | `root.CFrame += Vector3.new(200, 0, 0)` | `teleport`, pulled back |
| Fly | `workspace.Gravity = 0` and jump | `fly` |
| Infinite jump | call `me.Humanoid:ChangeState("Jumping")` while falling from high up | `airjump` |
| Noclip | `root.CFrame += Vector3.new(6, 0, 0)` through a thin wall | `noclip` |
| Seat | `seat:Sit(me.Humanoid)` from far away | `seat` |
| Fling | `root.AssemblyAngularVelocity = Vector3.new(0, 900, 0)` in a loop | `spin` |
| Tools | parent two tools from Backpack to `me` | `tools` |
| Trap | `game.ReplicatedStorage.Net.GiveCurrency:FireServer()` | `trap` |
| Remote flood | fire a guarded remote 200 times | `remote` |
| Bad arguments | fire a guarded remote with a table or `0/0` | `badargs` |
| Dead actions | fire a guarded remote with `alive = true` for 5s after dying | `undead` |
| Reach | make your hit remote claim a far player | `reach` |
| Silent aim | shoot a player with your gun remote while looking away from them, 10 times | `silentaim` |
| Aimlock | point the camera at a strafing player's root every frame for 30s | `aimlock` |
| Wall tracking | same thing with a wall between you | `esp` after a while |
| Macro | fire a guarded remote with `pattern = true` every 0.2s, 100 times | `robotic` |
| Client gone | destroy the client script | `timeout` after about a minute |

From the server command bar, check `watchStat` by adding a huge amount to the stat, and `machine` by trying a move that isn't listed.

Then set `mode = "kick"` and repeat the speed test until you get kicked. Bans and saved history only work in a published game, so test those with an alt in a private server.
