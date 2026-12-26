# ToT-Nexus: notes for Claude

The owner's Roblox script repository. Most recent work is **Atlas X**, a
readable Bee Swarm Simulator (BSS) script modelled on the protected
"Atlas" script. This project is private and for the owner only.

## Ground rules (from the owner)

- Work directly on `main`; pushing to `main` is allowed. A new version of a game on `main` restarts every running
  copy of that game within half a minute (see "New versions"): push there once it is tested, not after every step.
- Build and raise only the game that is worked on (owner, 2026-12-24): the others' players are not to be restarted for nothing.
- Follow `Research/BSS/atlas/AI-WORK-GUIDE.md`. Its key points (Atlas X no longer shares configs with Atlas, see below):
  - If possible, you are allowed to devirtualize or deobfuscate the remaining missing parts.
    internals. In particular, try to recover
    `Research/BSS/atlas/recovery/atlas-vm-buffer.bin.b64` or
    `__untranslated` / `__badjump` spots.
  - Never delete, rename or overwrite the original Atlas inputs, and keep
    the V3 loader (`recovery/atlas-loader-v3.lua`) as it is.
  - Do not merge Atlas X into Atlas.
  - Say clearly what was checked offline and what was tested live in
    Roblox. Nothing in Atlas X has been tested live by Claude.
- The agreed way to add a feature: read Atlas's *readable* handlers
  (`Research/BSS/atlas/recovery-work/named/pass5-named.lua`,
  `Research/BSS/atlas/original.lua.txt`), then write Atlas X's own version
  that behaves the same. Do not copy the code. Where the behaviour lives
  only in the protected part, make a best guess and tell the owner it is
  one.
- `Games/BSS/` holds **only Lua**: `Loader.lua`, `Main.lua`, `dist/ToTHub.lua`, `Test/ToTHub.lua`
  (the test build) and `src/` (`Hive Monitor/` is the one exception). Put no notes, docs or research files in it.
- Do not put model names or identifiers in repo files or commits.
- Experimental features (owner, 2026-12-26: "label testing features with (EXP) for experimental and only in beta version of script"): a feature that is new or not
  yet seen working in the game goes into the test build only, with " (EXP)" after its name. Bee Swarm: an entry in `Configuration/Beta.lua` `Beta.ONLY`
  (name -> its settings) and `Experimental = "<name>"` on its controls. The normal build leaves those controls out (UI/Section, UI/Search) and reads their
  settings as off (false for a switch, else the default; `Config.get` and the change listeners), so a switch may be ON by default: on in the test build,
  off in the normal one, whatever the shared config holds. `Beta.has(name)` for code. Released = taken off the list (no label, every build). Offline test
  `experimental` (both builds). Only for games that need it, like Bee Swarm: "its unnecessary for lt2 for now"
  (owner, same day), so no "(EXP)" in Lumber Tycoon 2. The other games have no test build yet.

## Name (2026-12-23, owner)

Everything the player sees is called **ToT Hub**: the hub, the Bee Swarm script (was Atlas X) and the Idle Potato script
(was Tato Hub). "Atlas X" in these notes is that Bee Swarm script. Paths, the executor folder `AtlasX/`, `getgenv().AtlasX`
and GUI object names keep the old name on purpose (the autoexec, saved configs and the tests use them). A config called
"Atlas X" is still found when no autoload is set.
- Badge: see "The badge" below (the crying face was the first one).
- Theme "ToT" is the default (graphite, the badge's yellow); Classic Blue is gone (`Theme.Aliases` turns it into ToT). No
  theme uses the "Classic" style any more; its branches in `src/UI/` are unused.
- `Configuration/Paused.lua`: Farm Precise, Finish Precise Groups, Pace Precise Targets, Stand In Precise, Precise At and
  Precise Speed Limit are off for everybody whatever the config says, drawn crossed out (`Section:AddCrossed`). Farm
  Precise Mark stays. Set `Precise` to nil to bring them back.

## Repository layout and the loader

See `README.md`. Reorganised 2026-12-23 (owner: loader, Games > BSS / IPG, Research). `Loader.lua` (root) must keep its path;
`Loader/Whitelist.lua` is committed to by `Loader/Tools/AdminPanel.lua`. `Games/BSS/` is the Bee Swarm script (notes
below say "Atlas X", older ones `Misc/BSS/AtlasX/`): `Loader.lua` (run by the hub), `Main.lua`, `src/`, `dist/ToTHub.lua`.
Everything players never load is in `Research/`. Commit-pinned addresses from before the move keep the old paths
(`<hash>/Misc/BSS/AtlasX/dist/AtlasX.lua`), also in `Main.lua`'s `PREVIOUS_BUILD` until it is raised to a newer build.
`Misc/BSS/AtlasX/dist/AtlasX.lua` only forwards to the new bundle: autoexecs and copies started before the move use it.
`Research/BSS/atlas/recovery/run-loader-v3.lua` starts the untouched V3 loader, whose own addresses name the old folder.

Tested live 2026-12-23 (BJDHC1, Delta, commit 2a8f199): the hub loader starts the Bee Swarm script in 2.2 s and closes its
window; the old address starts it too. NOT run live since the move: Games/IPG, the admin panel, run-loader-v3.lua.

Changed 2026-12-22: repository organised (Games/, Projects/, Archive/) and loader 2.0 written. A game script
gets `context` (`status(text, seconds)`, `cancelled()`). The old library window (`Research/Old Loader/GeneralScripts.lua`) is
only opened by the archived loader now. Checked offline: 14 scenarios on mocked Roblox objects (both games,
other game, joining, errors, retry, slow start, closing, running twice, no window) and a drawn preview of the
window with a stand-in font and picture. NOT run in Roblox.

## New versions (2026-12-24, owner: "check for new version every 20s"; "only update on the game im working on ... all games have their versions")

- Each build has its own number, and a running copy looks only at that one: `Games/BSS/src/Configuration/Version.lua` (normal), `Games/BSS/Test/Version.lua` (test
  build), `Games/ACO/Version.lua`, `Games/IPG/Version.lua`. The build scripts write them and raise the last number when that script changed. Not versioned: the hub
  loader, `Games/RB/Fly.lua` (run by hand).
- `Games/BSS/src/Loading/VersionWatch.lua` (all games; uses no other module): every 20 s it asks `github.com/.../info/refs` which commit `main` is at. That is 1 KB and never an old
  copy, while the raw files of `main` can be five minutes old. Another commit: the version file of that commit. Another number: the build of that commit. Never go back to
  asking the raw files of `main`. When GitHub refuses: 40, 80 ... 300 s, and the raw file. A lower number counts after 60 s. Copies on one device share the answer
  (`ToTHub/main.txt`). A build that does not compile or start is not tried again, the copy before goes on.
- Bee Swarm waits for the job that runs (10 min at most, `Loading/Updater.lua`), the obby for the end of a run (60 s), Idle Potato only for somebody who is typing.
- Bee Swarm copies of 1.0.2 to 1.1.0 still ask the raw file every 5 minutes (10 minutes at most), older ones and those of the other games never: one restart by hand.
Offline: test `update` (16 cases on a small copy of GitHub with commits), `cloneobby` with UPDATE, `idlepotato` (a stand-in for Rayfield), `upgrade` from 1.1.0.
Live (totemoflol, Delta, watchers that only write down what they would start, the running copy not touched): a question takes 240 to 370 ms and no longer frame than without; 1.1.1 was
seen 2 s after its push, by both builds, downloaded and compiled 1 to 2 s later; watchers on the newest number of each game stayed. NOT seen live: a copy that really restarts from
1.1.1 on, the obby and Idle Potato (the one-file script) with it.

## Idle Potato (`Games/IPG/`): Smart Macro (2026-12-23)

Since 2026-12-24 the script is one file: `Games/IPG/MainScript.lua` is made by `python3 Research/build.py IPG` from `Games/IPG/src/` (eleven files that GitHub kept on their own could be
of different versions). The tabs are still plain scripts sharing `getgenv().Tato` and `.Window`; what a tab makes outside the window goes through `Tato.keep`, so that a restart takes it away.

`SmartMacro.lua` (own tab) replaces guessing with the game's rules, read from its client-side modules
(`ReplicatedStorage.Modules.GameCalc`, `PlayerData`, `GameConfig`):
- points = floor((floor(log3(cash held / 2M)) + 1) * bonus * run-time multiplier); 30 s between prestiges, so 30 s runs win.
- Purchases have no rate limit; about 14 clicks a second count. Generators pay far better than click upgrades and also make
  golden potatoes. Free slots are the limit: the weakest generator of the run is deleted for a better one. Magic, cosmic and
  item generators survive a prestige and are never touched.
- Sell prices are rolled every 30 s (golden seen 11 to 199). With nothing left to buy and golden under 80 it waits for the next roll.
- Every purchase is answered by one `DataUpdated` holding the whole save, late after a burst: orders are matched to those answers.
Measured live (BJDHCMAIN, 116 ascensions, bonus 7.03): 260, 260, 253, 253, 260 points in 30.2 s each (about 510 a minute); the old
Generator Farm V1 210 in 32.6 s (one run, about 385 a minute). Rules checked offline (20 checks). NOT run live: its two extras (Use
Potions, Buy Prestige Upgrades), a new account with few points, the 'next bracket' waiting.
Also new: `Tato.stats()` (exact numbers instead of the rounded labels), loops retry after an error and end when the script is started again.

Changed 2026-12-23 (owner): everything is open to everybody. `Premium.lua` (with its Discord webhook) and `WhitelistedTaters.lua` are
gone; Emoji Mystery Potato AutoBuy is in the Shop tab (same saved flag `EmojiBuy`). `Loader/Whitelist.lua` stays: it only
guards the admin panel and the import tool.

## RAGDOLL BEASTS (`Games/RB/`, place 126155782129981), 2026-12-23

PvP game; the server moves every body (all parts anchored on the client, 30 snapshots a second). The client only sends
`Remotes.InputSnapshot` (move, look, left hand, right hand, jump), built from `getrenv()._G.classes.InputMain.GetInputState()`, which can be
replaced. Read live: no jump in mid-air, a move of 4 is as fast as 1, credits come from Robux products or the auction house (whether wins pay
is not known), cosmetics only. `Fly.lua` (run on its own, not in the hub's catalog): Fly Camera and High Jump (arms down / up every 0.3 s
while jump is held). Since 2026-12-23 (owner asked for every mode): any mode while every other player in the server is a
Roblox friend (`IsFriendsWith`, unknown = stranger), switched off when a stranger joins. Not for use against strangers.
Tested live (Borxtzz, Delta, 9af3644): camera 40 studs a second forward and up, down and sideways, body still, camera back to the game;
three High Jumps of 4 s each reached 4.1, 4.1 and 7.7 studs (plain: under 3); closing gives the game its own input back. Real mouse and key
presses; NOT tested: a finger. The friends-only gate is not tested live (compile check only).

## AFK Clone Obby (`Games/ACO/`, place 122834286334543), 2026-12-23

Chinese-made; all names in the game (modules, tags, remotes, tables) are Chinese and all 267 client modules decompile. In the hub's catalog.
- Source in `Games/ACO/src/`, built with `python3 Research/build.py ACO` into the one file `Games/ACO/Main.lua`. A module is taken from there or,
  when it is not there, from `Games/BSS/src/`: the window is the Bee Swarm one. Build it only when the obby is to get something (its players restart).
- `Game/Course.lua`: floor map from raycasts (2 studs), A* with steps, walked-off edges and jumps worked out from walk speed, jump height and
  gravity. Walk = the humanoid does it (MoveTo stops up to a stud short: aim past the end). Tween = `Course.fly`, a glide in straight
  lines from point to point at 20 to 80 studs/s (default 40), no jump arcs (owner), lifted only where the line would touch a trap; for courses a walk cannot do it plans with longer jumps (`Course.stride`).
- Owner's rule for Tween: never faster than the global times. Floor = 1.1 x the slowest time on the room's global board (100 entries of
  `最佳时间`; 1.0 to 3.4 s on 2026-12-23, all of them cheated) and 1.25 x the world record. No teleport to the finish, no made-up times.
- `Game/Brain.lua`: income as the game computes it (run = base reward; each clone = base x multiplier x size per lap of your best run), shortest
  payback first, cheaper things only when they bring the goal closer. Upgrades (`玩家科技.升级`) are only sold in the room you are in, from
  anywhere in it. A chest costs 60 / 120 / 300 / 600 s of clone income, so Open Chests is off by default. It calls game modules in its own
  threads and leaves plain values in `brain.info`; the tabs only read those.
Tested live 2026-12-23 (Borxtzz, Delta): the window with the badge, one text cut off (fixed); Tween at 40 studs/s with the old arcs: Room 2 in
8.5 s, Room 3 in 13.2 s, about 8 runs; the straight glide (56db9e6), the owner turned the speed up while it ran: Room 3 in 4.7 s, Room 2 in
3.8 s, all accepted by the server, no frame over 0.054 s; income 2,422 -> 95,075 a second in about 10 minutes; trips, buying, unlocking Room 3 (the
first build, by itself). Walk in Room 3: died at the first gap (setting Humanoid.Jump alone is lost now and then, ChangeState fixes it), then 22.3 s.
Then the client dropped off the bridge; why is not known (kick, crash or closed).
Routes are planned for all 8 rooms (4 to 7 with the longer jumps), only 1 to 3 were run.
Offline (`run.py cloneobby`, a small copy of the game with a trap bar): Walk and Tween, buying, unlocking, the time floor, 10 FPS, closing, settings.
NOT seen live: the low lift over a trap (before it was the full arc, at z -205 in Room 2), Rooms 4 to 8, gear / rewards / chests through the
switches, the start through the hub.

## Flee the Facility (`Games/FTF/`, place 893973440), 2026-12-24

Built like the Clone Obby: `Games/FTF/src` + the Bee Swarm window, `python3 Research/build.py FTF` -> `Games/FTF/Main.lua`; in the hub's catalog.
Tabs Home, Visuals (ESP: computers, survivors, beast, freeze pods, exits; labels, tracers, range; Fullbright), Survivor (Autofarm, Auto Skill
Check, Walk Speed, Beast Alert, Free Teammate / Free All, Anti AFK), Settings (Auto Update + Update Now). Arrows only on rows with settings (owner).
Read from the game (client scripts decompiled on Delta, `Game/Facility.lua` has the names): stats in `Player.TempPlayerStatsModule` (IsBeast,
Captured, Escaped, Ragdoll, OnTrigger, ActionInput, ActionProgress, TimingGoalPosition); a part named *Trigger + E does an action (ActionSign 10/11
door, 12 exit, 20 hack, 30 trap, 31 free); the timing check passes when TimingPin is within [goal, goal+90] when E goes down (checked by the client).
Screen blue 13,105,172 = not hacked, green 40,127,71 = hacked (watched turning green as ComputersLeft fell); ComputersLeft counts those still needed.
A pod with somebody in it: PodTrigger ActionSign 31; the frozen character is not inside the pod model.
Pathfinding: PathfindingService ignores links and modifiers a client makes (measured), so `Game/NavGrid.lua` plans its own (2-stud grid, overlap with
collision group PLAYERS_BODIES, windows = double jump, vents = crawl with LeftShift, doors = E; beast cost). Gravity 196.2, JumpPower 36 (3.3 studs),
window sills 4 studs up.
Tested live (BJDHC1, Delta): ESP on three maps; Autofarm Normal walked to a computer and hacked to 86%, one timing check pressed at 179 of 135-225.
NavGrid live (BJDHC1 as beast, "School", build 1.0.9): all 5 computers planned in 0.05-0.43 s; a real walk to one through 3 doors (one closed
double door opened with E) arrived 1.6 studs from the trigger in 13.6 s. Two bugs found there and fixed: a double door's link ran along the wall
(the axis is now the one with room to stand at both ends), and a computer's PCBarrier blocks the trigger's own cell (a free cell within 2.9 studs counts).
Blatant teleported at first: the owner was kicked for it (2026-12-24). Never set the character far in one frame: Blatant tweens now (`Travel.tween`,
`farm.tweenspeed`, a few studs per frame, noclip while moving), and leaves a computer when the beast is within 40 studs. Anti Slow (`farm.antislow`)
keeps the speed at NormalWalkSpeed while the Autofarm runs (the slowdown after a window jump is the owner's report; how the game slows is not read).
Walk Speed goes to 100 (the old cap of 30 was a guess; where kicks start is not known). The planner: costs in time, double-jump climbs up to 6.2
studs, straight legs checked with a body Blockcast and floor samples, closed doors costlier than open ones.
NOT tested live: windows, vents, climbs, the straight legs, the Blatant tween, Anti Slow, escaping, Free Teammate / Free All, Walk Speed, Fullbright,
Auto Update.

FTF 1.0.11, 2026-12-25 (owner: wait for the round; hide in the ceiling instead of flying to another computer, he gets kicked for that; no
stutter; along the corridors; slightly slower; faster beast checks):
- Read live: `IsGameActive` is also true while a round runs WITHOUT you (lobby, stat `Health` 0; survivors in the map 100; the game's
  LocalGuiScript uses the same rule). Health turns 100 and you are put in the map at "GAME STARTING"; "15 SEC HEAD START" runs with
  IsGameActive false. The map (`CurrentMap`) is a Folder (no GetBoundingBox; a box over its 13,114 parts takes 8.5 ms). Autofarm needs
  Health > 0, the character seen in the map once this round (`Facility.inMap`), and 2 s after that.
- Blatant flights (`Features/Travel.lua`) are forced: the root is put on the spot of the moment before drawing AND before physics, with
  the flight's velocity, Humanoid in Physics, no collisions; they follow the NavGrid route (doors / windows / vents flown through),
  corners rounded 3 studs. Measured (lobby, 30 studs/s): 29.7-30.1 per frame after physics, 27.4-32.4 on screen; the old tween
  (CFrame after physics, velocity 0) stuttered, an AlignPosition flight got held back by ceilings. Default speed 24 (was 30).
- Avoid Beast in Blatant: beast within 40 studs (every frame, on the way / hacking / opening an exit) -> straight up onto the roof over the
  character (`Travel.hideSpot`, 22 studs up in open air), out when it is 50 studs from the hiding place and from the target for 1 s,
  down, the SAME computer. Never another computer because of the beast, no time limit (owner).
Live (BJDHC1, Delta): 18 studs up through the lobby ceiling and back; the farm waited through a head start and began when the round went live.
NOT seen live: the corridor route flown, a real beast hide and coming out.
FTF 1.0.12, 2026-12-25 (owner: "see what qol things u can improve"): Hide Range slider (`farm.hiderange`, 20-80, default 40; out at +10; in Blatant
`pickComputer` leaves computers within range + 10 of the beast for later), Autofarm Key (`farm.key`, Settings > Window, flips `farm.enabled`, not while
typing), the status while hiding says how far the beast is and where it comes out, Home > This Session (hacked, freed, escaped, hid). Compiled and
linted only; NOT run in the game (the client was in Bee Swarm).

## Lumber Tycoon 2 (`Games/LT2/`, place 13822889), started again 2026-12-25

Owner: "remove everything lets redo, but remember the item teleportation function, first home tab, this tab should have general stats". 2.0.x is built like the obby
(`Games/LT2/src` + the Bee Swarm window, `python3 Research/build.py LT2`; in the hub's catalog). The old script (Ball Opener, Smart Pacing, range circle) is in git: last build 1.0.7, commit ad28bf4.
- `Tabs/Home.lua` on `Features/Stats.lua`: money (`leaderstats.Money`), earned, spent, per hour, chart per 5 min, time, players, ping, FPS, time in game, own items by `Type`. Money that
  comes within 15 s of a change of `Player.CurrentSaveSlot` (only read) is a loaded slot, no income. Both names are from memory, NOT checked live.
- `Game/Items.lua`: the item teleport (`Items.send(model, cframe)`, `Items.move(list, targetOf, continue, report)`), in no tab yet; `getgenv().ToTLumber.Items`. Own items only, never one joined to something
  (a truck), not while sitting in a vehicle.
- `Tabs/Player.lua` (owner: "Player tab ... speed, walkspeed and add a fly thing, detect whether user is on mobile or pc"): Walk Speed and Jump Power (`Features/Body.lua`), Fly and Fly Speed (`Features/Fly.lua`: BodyVelocity + BodyGyro,
  steered by Humanoid.MoveDirection and the camera). `Core/Device.lua`: mobile = touch and no keyboard. Mobile gets Fly GUI (`UI/FlyPanel.lua`: -, speed, +, Fly button, draggable), PC gets Fly Keybind ("?" = none, "..." = waiting;
  own copy of `UI/Controls/Keybind.lua`). Noclip and Infinite Jump (`Features/Movement.lua`), BTools (`Features/BTools.lua`: own Tools, changes only on this client, undone when switched off). Fly is off at every start; an update waits while flying. Whether the game kicks for speed or flying is NOT known: its scripts were not read for it.
- `Tabs/Game.lua`: Always Day, Always Night, No Fog (`Features/World.lua`: Lighting.ClockTime, FogStart / FogEnd, Atmosphere, written every frame, the game's values come back), Teleport To Player / To Base (`Features/Teleport.lua`:
  workspace.Properties.<plot>.Owner).
  Full Bright (`game.fullbright`, owner, 2026-12-26; since 2.0.109): Ambient and OutdoorAmbient 178, Brightness 1, no shadows, or the game's own value where that is brighter (outside by day it is); the time of day stays. The game writes its light about twice a second.
  Fly points the body where the screen points since then, tilted with it (owner: "it should look in the direction i face, like the screen, even if its angled"), eases in and out, and lands upright; it runs right after the camera (BindToRenderStep).
  The five features that were on hold (owner, 2026-12-25) are built since 2.0.17, read and tried live (BJDHC1):
  - Walk On Water, Remove Water (`Features/Water.lua`): the water is about 15 flat anchored parts "Water" at y -12.5, CanCollide false. The game's `PlayerGui.Scripts.CharacterFloat` on the client floats and hurts the character in them and passes over parts
    with Transparency 1, so that is all Remove Water does. Walk On Water is an 80-stud floor of our own that goes along (a floor of 2048 studs did not hold the character). Live: walked 40 studs on the river, jumped, lifted out when put in, no
    damage; with Remove Water no floating. NOT tried: driving on it. The character is hurt out at sea (fell in twice while testing): test near the shore and set it onto the floor. NEVER change CanCollide of the water.
  - Hard Dragger (`Features/HardDragger.lua`, Player tab): the game's part "Dragger" in workspace with BodyPosition (17000, P 10000, D 800) and BodyGyro (200, 1200, 140), made to fit the item's mass, put back afterwards. Live with a gift (mass 2.4);
    NOT tried with something heavy (a pickup has mass 431).
  - Property tab (owner: Get Land only without land; with land it "turns into a toggle, it shows a zoomed out ui above the plot with ghost lands ... and price tag, players click it to expand"): Get Land, or Expand Land (`UI/ExpandView.lua`, flag
    `land.expand`, closed at every start) with Max Land beside it. `Features/Land.lua` makes the shop window's own calls (SetPropertyPurchasingValue, ClientPurchasedProperty, ClientExpandedProperty), 25 squares of 40 studs in all.
    Price: Ruhven's chat (`NPCDialog.PlayerChatted` "Initiate", "EnterPurchase", standing at the land shop) made the server name 75,000 with 25 squares owned, so 3,000 for each square owned; with fewer squares that is worked out, NOT seen ("~" in the tag). What a
    purchase really took is kept in `ToTHub/lumber-land-prices.json`. Buying stops when a square comes and no money goes (the changelog names a "free land exploit"): keep that.
    Live (BJDHC1, 2.0.18) with a stand-in plot: camera, buttons (0.9 px off at most), a press, Done, all put back. A REAL purchase is NOT tried: that account owns all 25; whether the server wants the shop's chat first is NOT known.
  - Auto Buy tab (`Tabs/Buy.lua`, `Features/AutoBuy.lua`, `Phantom.lua`, `Game/Shop.lua`, `Game/Cashier.lua`; owner: a dropdown of everything purchasable, several at once, unselect, slider and textbox, Purchase / Stop Purchasing, progress bar, the items
    come to where Purchase was pressed, a phantom to walk on with, Open Boxes and "truck auto buy", "a revamped version since i dont wanna copy others").
    Read and tried live (BJDHC1, one hatchet for $12): the heads of `Game/Shop.lua` and `Game/Cashier.lua` say how shelves, counters and cashiers work. A shelf box is handed over like any item (Owner = the player for some 4 s), put on the counter it is
    sold with "Initiate", 0.35 s, "ConfirmPurchase", the player standing anywhere; it stays in this client's hands and goes to the player with one PivotTo. Open box works for tools.
    NEVER call `NPCDialog.PlayerChatted` without the cashier's ID: Claude did once, the server script failed on it ("attempt to index nil with 'ChattedFuntion'") and no shop answered that player any more until a rejoin.
    Seen live on 2.0.27 / 2.0.28: after a rejoin the shops answered again; the game opens a box in 2.1 to 2.6 s and takes no other meanwhile, so they are opened one by one; now and then a paid box jumps back to the shop, `fetchStrays` gets it again.
    Faster since 2.0.31 (owner: "see if u can make it purchase faster"). Measured live: the cashier sells EVERYTHING of the player's on the counter at once, stacked boxes too ("Buy these 5 items for $60?"; the older note "one box at a time" was wrong). It notices a
    box 0.3 s after it was put down, asked earlier it names fewer and then says nothing for 0.7 s; the confirmation is taken 0.18 s after the question, not after 0.10. A moved item sticks when 0.1 s go by before the next is asked for (0 of 16 jumped back; 3 of 16 at 0.07 s).
    So it works in rounds: fill the counter (`fill`, 12 boxes or 2.6 s), pay once (`pay`), bring them. Live (BJDHC1): 14 hatchets in 7.4 s, 0.53 s a box (1.1 s before), rounds of 6 because the shelf holds 6 and is full again about a second later; hatchets and glass panes
    from two stores in one order, 4 in 4.1 s; no box lost. Shops with Hours do not notice anybody while closed (Furniture Store at 06:34): what is open is bought first, then it says so. NOT tried live: that message, Car, Fine Art, Logic Store and Shack, big boxes (vehicles,
    beds), Stop, long runs, a stray really fetched again.
    Other shops, live 2026-12-26 (2.0.31): bed, refrigerator, couch, Shabby Sawmill, wire, dynamite and a painting, 7 things from 5 stores in 7.6 s, $1,441. NOT tried: the Car Store, the dear sawmills.
    Truck Buy (`Game/Truck.lua`, `sweep` / `deliverLoad` in AutoBuy.lua, flag `buy.truck`, off; since 2.0.37): owner: "u are in a truck then u can use it". Seen live 2026-12-26 (BJDHC1, a pickup parked between ten loaded ones):
    - whatever loose lies near a driven truck is that client's all at once after 0.4 to 0.9 s, shop goods too. A whole shelf goes to the counter in one move and home in one move. isnetworkowner says it for a truck's root part only.
    - the cashier does not ask who put a box there, but shop goods without an Owner are taken back 2.2 s after they left the shelf; one drag call each (`Items.claim`, all in one go) keeps them. Done when there is more than one shelf to go to. Unpaid boxes are put back (`giveBack`).
    - the furniture shop's cashier says nothing while the truck is right over the counter: it waits 50 studs up while paying.
    - 12 of 3 kinds from two stores in 6.5 s, 12 from three shelves of one store in 8.1 s, a Small Trailer ($1,800, Car Store) in 1.9 s, a box that jumped back really fetched again. By hand it is about as fast for a few different things; the truck pays for whole shelves.
    OWNER, 2026-12-26: "i have several truckloads with items nearby dont fling those", then "use the current one ur in, but make sure it goes back to same spot or u might fling the trucks infront". So `Truck.settle` puts every body of it back exactly, at rest (0.001 studs off after 7 runs); boxes only
    on ground with nothing on it (`nextTo`), refused when something lies against or in the truck. 811 things noted before and after each run: none moved over 0.3 studs, except two gifts by 0.5 and 0.3 when a test let the phantom drop from 30 studs and one by 0.34 after that. Do the same
    comparison before testing there again. Stop, live on 2.0.37: pressed with 6 boxes on the counter: nothing paid, counter empty 1.2 s after the start, truck back. While the window is hidden the button keeps its old text (the loop rests), it still stops. NOT tried live: the big sawmills, Open Boxes with the truck, other trucks than Pickup1, a phone.
    Deleting, live 2026-12-25 (the 36 test hatchets, owner's wish): `Interaction.DestroyStructure:FireServer(box)` deletes a purchased box, one about every 0.8 s (presses in between do nothing); an opened tool stays, that goes by dragging it under the map
    (Y -60, gone within seconds). Dice were not tried with the button.
    Faster again, 2026-12-26 (owner: "optimise and speed up purchasing with truck purchase on and off", "speed up tp"). Measured live, 18 to 100 ms ping:
    - by hand: the character flies to the next box while the last one settles; one drag call is nearly always enough (asking every 0.03 s was no faster and took the ping from 25 to 90 ms). 0.24 -> 0.15 s a
      box; 0.08 s to settle (0 of 36 lost; at 0.05 s 1 of 12, at 0.03 s 3 of 12), a little longer after boxes jumped back. A shelf of six from start to end 4.1 -> 2.7 s.
    - truck: goods are ours 0.25 to 0.35 s after it is over them and stay so for 1.6 to 2.1 s after it left, no drag call needed. So: all shelves first (1.4 s at most), everything down at once, the next
      load while the cashier is paid. A character alone, without the truck, gets nothing.
    - the cashier can be asked from 0.1 to 0.4 s after the last box; after a "nothing" ask again at once. Its number is kept in `getgenv().ToTLumberCashiers` for that server.
    - a pile on the counter topples now and then: a box that rolled off is put back (`putBack`), else the script asked the cashier for 6 s about a box that was not there (2.0.37 got stuck at 6 of 12 on that).
    - do not measure with a loop that looks through the shelves every frame: that alone made a run a second longer.
    While buying (owner, same day): `UI/BuyView.lua`: progress bar at the top of the screen, and a thought bubble at the round button that says what the real character does and where (`AutoBuy.state.doing`). Both stay
    away while they would lie on the open window (phones), the title bar says "Buying 5 / 10" then. Blueprints are not in the item list any more: Extras > Buy All Blueprints buys the missing ones, one of each, and
    opens the boxes. Read live: 79 kinds on the shelves, $5,500 for all; BJDHC1 has them all, so a real purchase with that button is NOT tried live (offline only). Boxes go to the nearest free ground, by hand as well.
    Big orders (owner, 2026-12-26: "increase limit of purchase to 1000 items", "put ur budget and it will auto choose how much items u can afford ... it can go above 1k items"; 2.0.111): Amount Of Each goes to 1,000; Use A Budget
    (`buy.bybudget`, `buy.budget`, `AutoBuy.share`) buys the same number of each, one of every missing blueprint, the rest goes to the cheapest, never more than the money there is, no other limit. Boxes lie in heaps of 8 studs at most, each on
    other free level ground (before: one tower of 16 x 16 studs without an end). Live on 2.0.109 (the owner's alt): 8 dice gifts ($555 each) in 4.4 s, then Stop Purchasing was pressed. An order of hundreds is NOT run live.
    Putting itself right (owner, same day: "auto debug thing, like if some of my gifts are on the counter and something happens and i turn it back on, the someones items or trucks is in ur way"; 2.0.113): the player's own loose things at a shop are not
    in the truck's way any more; with somebody's vehicle or things there the truck goes home, the player gets out (also of the one they sat in) and the rest is bought by hand. Paid things of an earlier run are fetched first (`leftBehind`: what lies on a
    counter, and what `getgenv().ToTLumberBuying` remembers), unpaid ones on the counter go back to the shelf (`clearCounter`), a run that got stuck starts over three times (`repair`: 2, 4, 6 s). Offline (`shopping` with MENDS, TRUCK): 2.0.111 fails there with
    the owner's own message. Purchase And Place: ghosts say where the boxes go (`ArrangeView.spot`, the panel, stick and keys of the Items tab; heaps over 10 studs refused), test PLACE. Use All My Money fills in the budget. NOTHING of this is run live
    (Superbia was down).
    Gifts and X Y Z (owner, 2026-12-26: "failed to tp back to spot"; "too high it will topple, dont care about that just make it do it"; "make it xyz, not width and height since it might be rectangular"; 2.0.115). Read live (owner's alt): a shelf gift
    has a script GiftAutoUnbox: in the frame it is paid its box moves to PlayerModels and is destroyed, and a new model comes at once, empty, with Main / ItemName / Owner 0.1 s later. 2.0.114 looked for the box a moment later, counted nothing as sold,
    bought more (14 paid for 6 asked) and left the gifts on the counter until the cashier said nothing. Now PlayerModels.ChildAdded tells what is sold (`ledger`), `reborn` takes the new model, and it stops when more money goes than the order costs
    (`overspent`). Things within 45 studs of a counter are fetched before a purchase when the player is over 100 studs from there. What jumps back (most of 110 taken in 2.4 s) is fetched again by truck in piles (`jumpedBack`, `lastLook`). A shelf gets
    up to 1.7 s to fill up again before the next round (`restocking`). Live (100mlt2, Pickup1): 110 left gifts brought in 2.5 s; 30 gifts to a chosen block, all 30 0.0 studs off; 40 in 16.7 s (0.42 s each, 0.78 before), money exact, 0 of 358 other
    things moved. Placing: X across, Y up, Z along (keys X, Y, Z; `ArrangeView.higher`: Y changes, Z follows), up to 99, no height limit, uneven ground is no reason to refuse a purchase, something in the way is. NOT tried live: thousands at once.
    Holes and the truck (owner, same day: "some gifts get stuck still, also why isnt the thing using the truck"; "if its not filled other gifts fall in and might cause a problem like it topple"; 2.0.116). His run of 17,502 on 2.0.115: at 192 a gift that was just
    unboxing itself had no Owner yet, counted as somebody's in the truck's way, and the rest was done by hand for good; 5 gifts stayed at the shop. Now loose things without an owner are not in the way, what is in the way gets 1.2 s to go, and after 15 s by hand
    the truck is tried again (`work`, `board`). `Features/Stack.lua` gives out the places: one over another only when the lower box is certain to lie there (the server has it back and it is within a stud of its slot); one that jumped back keeps its slot;
    a kind without a ready slot is not bought meanwhile; after 8 s without one the rest gets a new heap. At the end and every 8 rounds the shop is looked through for what was left. Live (100mlt2): 40 gifts and the 5 left ones in 17.1 s, all by truck, none left;
    30 in a tower of 3 x 4 x 3 in 15.6 s, all within 0.22 studs of their slots, never one over a hole, 0 other things moved. NOT seen live: something in the truck's way, a gift that really jumped back into a tower, thousands. Offline: `shopping` with
    UNBOX, TRUCK, HOLES (8 of 40 sent back, somebody's truck over the shelf for 5 s).
    Stop did nothing (owner, same day: "Stop the tp rn it got out of hand"; 2.0.117): 1,057 dice gifts being put in rows 11 x 13 by truck, 362 done, the truck hovering over the pile for over 20 s. `best` in Features/TruckCarry.lua looked for a next spot
    without asking whether it was stopped, minutes long with 700 things left. Now it asks at every step, and after 4 s without a way down the rest goes by hand. Every new search loop has to ask `going()`. Stopped live by hand through the console, truck back in its place,
    no gift lost; 2.0.117 itself NOT tried live with that many. Offline: `organiser` with HAUL, AUTO, STOPIT (37 s before, 1.2 s now).
  - Owner, 2026-12-26 (2.0.118): "Remove the ur vehicle tipped over prompt, its annoying": gone (it also came for the truck that flies upside down for Auto Buy); Flip in the Vehicle tab and its key stay, do not bring a prompt back. "full bright doesnt work, use
    infinite yield fullbright": Full Bright writes the values of its loopfullbright every frame now (Brightness 2, ClockTime 14, FogEnd 100000, no shadows, OutdoorAmbient 128; from memory, its source was not read), also over Always Night; the older
    numbers in these notes (178, brightness 1) are out of date. Read live: the game writes FogEnd in about every tenth frame.
    Choosing (owner, 2026-12-26: the dropdown was "too messy, i want it to open like a config, then it sorts like trucks, trailers and axes and other stuff"): the row Items opens `UI/ItemPicker.lua`: groups on the
    left, their items by price on the right, "Chosen", a search over all. `Game/Catalog.lua` sorts by the game's type and the item's id (the game calls 65 of 120 things "Structure"); something new it does not know lands in Other.
    The saved flag `buy.items` is as before (label with price -> true). Live (BJDHC1, as a probe in the running window): 13 groups, opens in 19 ms, nothing cut off, a real click chooses. NOT seen live: a finger.
  - Items tab (owner, 2026-12-26: select group, single, drag "like how u drag ur mouse in ur desktop page", smart group for unloading one truck, deselect, "make all this work on mobile"; organisers "like 1x2 or 5x5", keys
    that go 1x2, 1x3 ..., mobile buttons, a truck organiser that does not "take the other of the same items from other trucks"). Released as 2.0.52.
    `Features/Selection.lua` (Single, Group, Smart, Drag), `UI/ItemsPanel.lua` (the panel on the screen, for everybody), `UI/ArrangeView.lua` (ghosts, which truck), `Features/Organiser.lua`, `Features/Carry.lua` (the moving),
    `Game/Things.lua`, `Game/Bed.lua` (a vehicle's bed from its parts), `Game/Pack.lua` (only numbers). Keys X, Y, Z (since 2.0.115; before Z width, X length), C turn, V deselect; Shift goes back.
    Read live: the game's UserInput module starts a drag on every left click, through windows too, but leaves out Mouse.TargetFilter: that points to PlayerModels while selecting. It uses W A S D Q E R T F L B, arrows, Shift, Backspace.
    A pickup's bed is 9.4 x 17.7 studs, floor 0.7, walls to 2.9, wheel arches; 114 gifts of 1.5 fit neatly, the owner's loads were 60 to 69. 20 pickups and 746 things: every load is told to its own truck.
    Live (BJDHC1, 12 hatchets): rows 2x3 and 3x2 in 2.1 to 2.7 s, lying there already 0.4 s; loaded into an empty pickup in 2.4 to 3.2 s, truck 0.002 to 0.004 studs off; Smart, Single, Drag with real mouse events, Drag and a press with a made-up finger.
    NOT GOOD live: unloading with the character 3 studs over the load: the SERVER sat it down in the cabin (CanTouch and the Seated state on the client change nothing), its weight rolled that empty pickup 0.46 studs, twice. Since then it stays 9 studs up
    (the game hands over from 17) and a seated character stands up before it is moved. Live after that: 9 loads and 9 unloads of that pickup, the last 10 of them watched every frame: nobody sat, truck 0.005 studs off at most, 0 of 932 things moved.
    The released build on that account: updated itself, panel, a Group press and the keys X, Z, C, V work. Pickup back where it stood (0.002 studs), the 12 test boxes deleted.
    Keep the 9 studs. NOT tried live: a full load, unloading a loaded truck between others, a real finger, trailers.
    Double Layer (owner, 2026-12-26, 2.0.53; `items.double`, default on, in the tab and on the panel while the truck is chosen): two layers, off: one; what lies there already counts, wheel arches count as floor, the walls do not
    limit the second one. Stack Above Walls above 0 fills as many layers as fit up to there instead. Worked out live on the owner's pickups without moving anything: empty 58 white gifts in one layer, 116 in two; loaded with 65 by
    hand 4 and 56 more. NOT tried live: a second layer really put into a truck (stacks on the ground were, up to four high), and driving with it.
    Teleport (owner, 2026-12-26: "insanely fast, ive seen a script teleport 51 items in 8seconds"; a toggle "teleported to the users position"; off: "a shadow of the items that move when u click, then a done button";
    "a joystick that smoothly shifts the item shadow on the right side of the screen, to not move the screen"; the organiser gets no teleport to the player, "just the same joystick"): `ArrangeView.teleport`, `UI/MoveStick.lua`,
    `Pack.heap`, `items.tome` (off), key G = Done. A press moves the shadow, also with a mouse (it does not follow the mouse any more); only Done starts.
    Speed, measured live with 24 and 51 hatchet boxes: the server hands over one thing at a time (six asked for at once: only the last), 45 to 58 ms after the ask; this client tells about a moved thing only about every 66 ms, so
    a thing is kept that long. Shorter, or tricks to be told of sooner (moving, awake, touching others), only lose more. One that did not arrive is SHOWN at its place for 0.29 s more: 2.0.56 judged after 0.2 s, built piles on
    things that were not there and took up to 14 s for 51. Since 2.0.60: judged after 0.33 s, watched on, up to 64 things lie flat. 40 boxes flat 5.7 to 5.9 s (0.14 s each), three high 6.5 to 9.9 s. Faster by hand is not possible that way. The released
    2.0.60 through its own buttons: frame, shadow, stick (camera still), Done: 40 in 6.2 s; Teleport To Me 40 in 6.9 s. NOT tried live: a real phone, big or many kinds of things, over 51 at once.
    Slow server, 2026-12-26 (another player opened a mountain of gifts; owner: "it slows the server"): answers took 80 to 600 ms, 50 items 40 s. Since 2.0.92 (`Features/Carry.lua`, SLOW): when answers take over 0.12 s several items are asked for at once, from
    one place for all in reach there, and in a new place the first is asked for until it is given (the server needs up to 1.2 s to know of a long jump). Live as a probe, 50 planks, gifts and dice over 187 studs: 23 and 27 s while the gifts were opened (12 s of each a
    freeze of the server, 6 to 7 items a second else), 10.3 s right after that had stopped. Offline: `organiser` with LAG = 0.35 (16.0 -> 11.3 s). That test saw no `isnetworkowner` before and ran blind.
    Items that jump back (owner, 2026-12-26: "sometimes the items go right back to original and u have to stutter"): 0 to 5 of 50 at 40 to 60 ms ping, up to 10 at 120 ms; the server never got their move. They stay to be seen at the new place
    (`Features/CarryMask.lua`: the real one hidden, a stand-in shown; judged is always the real one) and are fetched when they are in reach, else at the end. Since 2.0.95. Not faster by hand: keeping things longer, 0.10 s instead of 0.08, only cost time.
    Use My Truck (owner, same day: "add a truck teleport thing toggle, so it can be fast"; `items.truck`, off; button "Truck: On / Off" on the panel; `Features/TruckCarry.lua`, since 2.0.96): the player sits in an empty truck, also for Organise, not for
    Load Truck. Read live with a Pickup1: it gets what lies in a patch of 17 x 19 studs under it, 0.36 s after it came, 0.04 s at the next patch beside it. Live as a probe (BJDHC1, the empty pickup that stands alone at 207, -512): 50 planks, gifts and dice
    90 studs in 1.4 and 1.6 s (8 to 9 s by hand), 2 s more until the server has them back and it is certain; 965 other things noted, none moved; the truck back within 0.04 studs.
    The SERVER moves a truck along the straight line to where it is next: in an earlier test it pushed 8 parked pickups by 0.2 to 1.8 studs. So the truck goes straight up, across 90 studs high, down, with 0.2 s at each corner; low only from patch to patch of one
    pile when nothing else loose is between. Never change that. Things with a vehicle or something not selected over or beside them stay where they are, and it says so. Truck Buy still goes the straight way. NOT tried live: other trucks, a finger, stacks.
    Speed again (owner, 2026-12-26: "work heavily on speed for the teleportation of any items or auto purchase"), since 2.0.104: nobody has to sit in the truck any more. With `items.fast` / `buy.fast` (both ON by default, new names on purpose; were items.truck /
    buy.truck) the real character gets into an empty truck of the player's by itself, does it all and gets out: `Truck.find` (empty, upright, nobody in it, can go straight up; one that stands alone first), `Phantom.Board` (0.2 s) and `Phantom.Leave` (parked 0.2 s,
    out in 0.1 s), `Truck.pilot` flies it for teleporting AND buying (up, across, down; low only when nothing of anybody's is between: Truck Buy goes the straight way no more). Teleport and Organise from 8 things on, Load Truck too, Auto Buy from 4. What the truck
    cannot get to is brought by hand after it.
    - Leaving the truck makes the game take back everything at once, so it shows sooner what stayed; `Items.late()` waits longer when the server is slow (a box jumped back to the shop after "Done" once).
    - A shelf is full again 0.7 to 0.9 s after its boxes were PAID, not after they were taken. So each store is paid by its own thread (`checkout`) while the truck is in the next one, and the boxes go home the moment they are paid.
    - Tried and useless: S2PhysicsSenderRate (15 a second, the 66 ms) set to 60 and 120 with setfflag: nothing measurable, put back. A truck held with a drag call on foot gets nothing: the server wants a driver.
    Live (BJDHC1, server slow all day, ping 80 to 300, another player with 3,100 dice): 48 things in one pile 37 to 40 after 0.8 s, all after 1.8 to 2.4 s, from four places 6.4 s; 24 boxes loaded into a parked pickup in 1.4 s (that one 0.005 studs off), unloaded 20 in
    1.3 s from beside it; 6 hatchets at the player's after 1.4 to 2.8 s (by hand 3.8 and 7.3), 12 from a shelf of 6 in 3.9 s (5.6 before). 12 of three kinds took 20 s: one sketch in stock at a time, 5,000 studs away. Carrier within 0.006 studs every time.
    NOT tried live: trucks in a tight row (none of BJDHC1's qualified), others than Pickup1, a finger.
    Sitting down and getting up by script, for such tests: the humanoid's Seated state must be enabled (it was found off once, why is not known; `Phantom` switches it on again at its end since then), get up with Jump and move the character only when
    SeatPart is nil. Moved too early it dragged the truck off by 0.28 studs and SeatPart stayed set, which made every feature say "Get out of the vehicle". Truck put back by hand.
    Offline: test `organiser` (also TOUCH, HAUL = the truck, LOSE = 6 with LAG = things that jump back), with the pickup part for part; `SIM.lens = true` gives the offline camera a real perspective.
  - Wood tab (owner, 2026-12-26: "select a tree from a dropdown ... load a model of it in the ui ... amount slider, and a get tree button which turns into stop ... tp near the tree and hold axe and chop its root so the most of it is preserved, and
    brought back to player, phantom mode should be on"): `Tabs/Wood.lua`, `Features/Woodcutter.lua`, `Game/Trees.lua` (its head says how trees and axes work), `UI/TreeView.lua` (ViewportFrame). Since 2.0.69.
    The biggest tree goes first for which there is free ground, lying down, beside the player; nothing loose of anybody's may be under or beside it. Character and wood go up, across and down (90 studs up), because of the parked trucks. The swing is
    the message of the game's own axe with its own damage and pace: never send more, never faster. GlassAxe is not used (it breaks). Only one thing has the character: `Phantom.busy()`.
    Live (BJDHC1, Many Axe 10.2 every 1.9 s), the biggest of each, one after the other, all at the first try: Elm 2.5 s, Snowglow 2.4, Birch 4.2, Cherry 4.2, Zombie 4.3, Frost 6.5, Oak 8.5 (131 pieces), Gold 9.9, Pine 10.0, Walnut 10.4,
    Cave Crawler 11.5, Lava 11.9, Koa 18.4 (222 pieces). Health 100 throughout, never sat down, 0 of 932 of the owner's things moved. Fir 6.3, Palm 4.1; 5 Elms in 10.2 s, 2 Birches in 8.0.
    Found there: an axe that stayed in the hand while wood was carried cuts nothing any more, so it is put away and drawn anew at every tree; and a clone of the character keeps the grip of a tool put away just now, which names the REAL tool: the
    phantom was dragged along by it (cut off in `Phantom.lua`). NOT tried live: Blue Spruce, a weak axe, a phone.
    Phantom Wood (LoneCave) is left out on purpose: it stands in the locked cave (Region_MazeCave), the one place the client bans for.
    Offline: test `woodcutter`.
    Selling (owner, 2026-12-26: "add group select tree to sell, select tree to sell, also dont put preview there we need it later"): the preview is small in the left card, the right column holds Sell Trees and has room left ON PURPOSE.
    `Features/TreeSelect.lua` (own logs in workspace.LogModels, Single / Group), `UI/WoodPanel.lua` on `UI/ScreenPanel.lua` (shared with the Items panel), `Features/WoodSeller.lua`, `Features/WoodCarry.lua` (carrying, shared with the woodcutter).
    Read and measured live: a furnace of the wood dropoff (`Stores.WoodRUs.Furnace`, the box between BoundsA and BoundsB) burns what is in it about once a second and pays at once, no talking to anybody. What does not burn in that moment SNAPS OFF as
    new logs beside it. 2.0.72 called the tree sold then and left them: up to 80% of the money ($333 for an Oak that is worth about $2,500). Since 2.0.76 these are sold as well (`sweep`). Notes about prices from before that are too low.
    The furnace is 10 studs wide with rollers along Z: laid lengthwise (a piece is long along its own Y) and let go a twig burns by itself within 1.2 s; laid across it rests on the walls and rolls off. A piece with branches pressed down there goes
    through the floor and is lost (25 of 125 pieces of one Oak), so more than 3 together are held in the middle, and what slips through is fetched first.
    Live (BJDHC1, 2026-12-26): real mouse presses for Single, Group, Deselect All, Sell and Stop on 2.0.72; the selling of 2.0.76 as a probe: a Birch $290 in 12 s, an Elm $130 in about 10, two Oaks (172 pieces) in about 90 s, $3,160, 0 pieces lost with the
    Birch, 27 of the 172 of the Oaks fell through the floor all the same. None of the owner's things moved. An Oak took 98 s before the lengthwise laying. NOT tried live: a finger, trees above 172 pieces together, other kinds.
    Ghost "stuck in the real body": the released 2.0.69 did not do it in three live runs (0.0 studs, also with the axe in the hand at the start), but every drawn axe left a `RightGrip` on the real arm (29 there) and the copy took them along. Since 2.0.72 the copy
    keeps no grip at all, one that is dragged off is cut loose and put back, and the arm is cleaned after a run. Live on 2.0.72: 5 Elms, 3 Birches, 5 Oaks, also while walking: never beside the real one, no jump, no grip left on the arm.
    Selling, tried and NOT kept (live, one Oak or two): fetching falling pieces before everything else (1 of 116 lost, but 83 s instead of 44) and both furnaces at once (no faster). A held elm trunk is best left alone until it is burnt.
    Planks (owner, 2026-12-26: "add sell planks"; since 2.0.102): selected in the world like trees (`TreeSelect` takes both; Group and Sell All Planks leave out what lies in trucks), sold before the trees (`sellPlanks` in WoodSeller.lua). They lie in PlayerModels, Name
    "Plank", one WoodSection; the sold sign and what blueprints hold are wood too and never touched. They burn whole, several at once, 0.4 to 1.9 s after they are let go, put there while the character stays at the pile.
    Live (BJDHC1): 10 palm planks in 4.0 s, $3,124 ($32 a cubic stud), elm $10 (9 planks), 0 of the other things moved; birch $15 (3 planks) against $2.4 for one raw piece of 3.4 cubic studs. Mouse.TargetFilter is all of workspace while selecting. NOT tried live: planks over 9 studs, a finger.
    Sawmill (owner, 2026-12-26: "dismember tree ... chops the trees at its joints", "puts dismembered tree into the sawmill thats selected", "one of each and one with both"; "smaller planks usually dont work in big sawmills, u have to run like 2 or
    more mills for different sizes"): `Features/WoodWorker.lua` (Dismember, Saw, Both), `Game/Sawmills.lua` (its head says how they work), `Game/Ground.lua` (free level ground, shared with the woodcutter), row on `UI/WoodPanel.lua`, card in the Wood tab.
    Default "All, by size": every piece to the smallest mill that takes it. Live: a twig of 0.8 took 2.6 s in the Fair Sawmill, 10 s in the Sawmax 02, and got stuck in the Sawmax 02L.
    - A branch is cut at its lower end (one swing a joint with the Many Axe), a stub of 0.3 studs stays on the other piece and does no harm in the mill. What is longer than the mill takes is cut to length, what no mill takes in thickness is left whole.
    - NEVER leave a piece to the belt: with 5,000 things on the land the SERVER moves it at a crawl (a minute for one log). It is held and pushed until its front end is at the blade (2.8 studs before the far end of Main): sawn in about 1 s.
    - The plank comes out as wide as the channel and jams it, so it is taken off after 0.35 s and stacked beside the player, checked, and fetched again when it did not arrive (once 2 of 17 hung in the air, 5 stayed at the mill).
    - Free ground looked only at its middle and once took the roof of a sawmill for ground: all four corners have to be level now.
    Live as a probe (BJDHC1, 2.0.84): an Elm 12 of 12 pieces in 68 s, 12 planks, all stacked; a Birch 16 of 16 in 90 s (2.0.83); a Palm in the Fair Sawmill and the Sawmax 02. 0 of 790 of the owner's things moved. The released 2.0.84 and 2.0.86 with real mouse presses: Dismember, Stop, Saw (8 of 8), Both (an Elm). NOT tried live:
    an Oak (115 pieces would take about 8 minutes), the Shabby Sawmill and the Sawmax 01, a weak axe, a finger. Offline: test `woodcutter`.
  Bans: the client only calls `Interaction.Ban` for unlocking `Region_MazeCave` parts; it kicks for a changed save slot value and when `Interaction.Ban` is removed. Also confirmed there: `workspace.Properties.*.Owner / OriginSquare`, `Player.CurrentSaveSlot`.
- Autofarm tab (owner, 2026-12-26: "add the farm and make it nice and fast, i think a autofarm tab is good"): `Tabs/Autofarm.lua`, `Features/WoodFarm.lua`, since 2.0.107. Cuts trees and sells the wood until it is stopped. Read and measured live (BJDHC1, Many Axe,
  Pickup1, ping 40 to 100):
  - the axe can be swung in the driver's seat; the character got into the truck in 0.12 s. A tree that falls beside the truck is this client's after 0.35 s, 124 pieces at once, no drag call.
  - the furnace burns ALL that lies in it at once, about once a second, held or not. What is left of a tree lies round the entrance (up to 32 studs along +Z, 26 to each side). Truck 13 studs over it: nothing is ours; upside down right over it: 19 at once after
    0.6 s. An Oak of 103 pieces sold in 6 s ($1,330), 45 s one by one.
  - $ for a cubic stud, raw, and how hard the trunk is: `WORTH` in Game/Trees.lua (Frost 20, Blue Spruce 8, Gold 6.5, Cave Crawler 5, Fir 4.5, Pine 3.6, Lava 3.5, Koa 2.6, the rest under 2.5). "Best Money" ranks all trees by $ a second.
  - While the axe is not ready the truck goes to the furnace and back. An axe that swings faster than 1.35 s leaves no time for that: one after the other. Without a truck: on foot with the parts of the Wood tab, and it says so.
  - THE GAME TAKES THE OWNER OFF cut wood after some minutes. Such leftovers in the entrance counted as somebody else's and kept the truck away: $118,000 an hour instead of 1.2 million. Wood without an owner is nobody's now and is cleared away with ours; when somebody's own
    wood lies there it takes the furnace beside it. A lost tree is fetched before any scrap, twigs (under 1.5 cubic studs, about $2 to $5) wait, the next tree is begun before the last scraps are gone.
  - Trucks in a row stand less than a stud apart and none quite straight: `Truck.find` measures each part along the truck itself now (`boxOf`, `against`, `lifts`), so the empty ones in BJDHC1's row can be used. Up, down and out again: 0.003 studs off, neighbours 0.00.
  - An update stops the farm and starts it again in the new version (`Farm` in the handover).
  Live runs: 100 s with the biggest trees still standing $35,151 (a Koa $7,486); 240 s after those were gone 12 trees, $36,435 = $546,000 an hour, health 100, truck 0.015 studs off, of 848 things only two balls moved, 0.14 studs. On foot, two pines in 30 s: $2,636. While much wood is
  sold the game stutters (frames up to 0.5 s, 36 FPS on average against 53).
  Offline: test `woodfarm` (also FOOT, QUICK, TOUCH), with nobody's wood in the entrance (the version before sells 4 of 79 pieces there). NOT tried live: a weak axe, another player selling at the same time, hours of farming, a finger, other trucks. Not built: planks (they pay 7 to 13 times
  as much for the same wood, but need cuts and sawing).
  Axes (owner, 2026-12-26: "different trees have different axes that are efficient against it, make the axe selection smarter"), since 2.0.108, in every wood feature (`Trees.axe(name, part)`): the axe that has the trunk through first, whole swings counted, asked anew before every
  swing with what is left of it (`Trees.cut` keeps count, `Trees.through` learns how tough a kind really is). `Trees.rest`: from a quick axe to a slow one it waits as long as the slow one takes. The game's own numbers (AxeClasses, SpecialTrees): Frost Axe 6 / 0.31 s on Frost, Gingerbread Axe
  11 / 0.4 on Koa and 8.5 / 0.4 on Walnut, Cave Axe 7.2 / 0.22 on Cave Crawler, Bluesteel Axe 12.1 / 0.68 on Blue Spruce, Overgrown Axe on Gold and Zombie, Fire Axe 6.35 / 0.35 on Lava, Pie Axe on Cherry, Haunted Hatchet on both Spook kinds; Many Axe 10.2 / 1.9 on everything.
  `Features/AxeRack.lua`, switch Use Axes From My Land (`farm.axes`, on): fetches own axes from the land that are 1.3 times as fast for a kind that stands, never one out of a truck, and lays them back at the end ("Pick up tool" / "Drop tool", see its head). NEVER call an AxeClass's new() with
  a tool: the game logs an "Exploit" for it.
  Live (BJDHC1, its own Frost Axe): fetched in 1.4 s, 12 Frosts in 27 s (3 to 5 swings, 2.3 s a tree), 13 for $9,193 in 32 s; then Koa and Walnut with the Many Axe, $10,029 in 76 s; the Frost Axe 0.3 studs from where it lay. NOT tried live: other special axes, two borrowed at once.
- Vehicle tab (owner, 2026-12-26: "change truck speed, button to flip the vehicle and i want a tokyo drift mode ... a vehicle spawner where u choose vehicle spawn(s) then it auto rolls for a chosen colour"; "dont test the spawner first, drive or tp a
  vehicle safely away from my base"): `Tabs/Vehicle.lua`, `Game/Vehicles.lua` (its head says how vehicles and pads work), `Features/Driving.lua` (speed, drift, flip), `Features/PadSelect.lua`, `Features/Repainter.lua`, `UI/VehiclePanel.lua`. Since 2.0.101.
  - Read live: the driver's client drives. Top speed = Configuration.MaxSpeed (1.15) x 35 x wheel radius = 64 studs a second, written on this client only while the player sits in it. The one script that watches MaxSpeed does nothing with it.
  - Live (BJDHC1, the lone pickup, on the flat snow field at 850 to 1330, 1300, about 1,000 studs from every plot): 64, 128, 192 studs a second at 1, 2, 3 times, 225 and rising at 5, upright in full curves. Taking the grip off the rear wheels alone: it spins at
    6 rad/s. The drift gives direction and angle itself: 45 degrees held at 60, 90 and (65 degrees) 151 studs a second, right to left and straight again; grip and speed back afterwards. Flip: seated, and on foot from 17 studs with one drag call in 0.11 s.
    Truck back within 0.002 studs, 0 of 965 things moved by the driving.
  - The colour spawner is NOT run live (owner's wish). Read only: pads, $380 a spawn for a Pickup1, Settings.CurrentlySpawnedID = the vehicle's SpawnId, Color = a BrickColor number, loads of 59 to 76 things counted right. A loaded, occupied or hitched
    vehicle is never replaced, looked at before every press. Assumed: that the button takes RemoteProxy, from how far, how long a spawn takes; Earth yellow, Brick yellow and Hot pink are from memory. Ask before the first live roll: it costs money and vehicles.
  - NOT tried live: a trailer, other vehicles, a load while drifting, the keys, the Flip button on the screen, a phone. Offline: test `vehicle` (with a made-up spawn server).
- `Tabs/Gifts.lua` (owner, 2026-12-25: a temporary tab, "auto gift opener, like the previous one"): Gift Opener, the old Ball Opener (`Features/Opener.lua`, `OpenPace.lua`, `RangeView.lua`, `Game/Gifts.lua`). Off at every start except after an
  update. Own gifts; with Friends' Gifts (`opener.shared`, off by default) also those of players who gave the Interact permission: the owner has such a permission and wants it. Only the game's own answer counts:
  `require(ReplicatedStorage.Interaction.InteractionPermission):UserCanInteract(player, model, "Interact")` (its first answer comes a moment later). Test `giftopener`.
  Read live 2026-12-25 (BJDHC1): the white, green and dice gifts of 2026 have their ButtonRemote_Main now. One 2026CGift_Dice of a player who gave permission, opened from 7 studs: box after 0.15 s, "D12" after 0.36 s, both that player's.
  Smart Pacing (owner, 2026-12-26: "it made gift opening slower , find the reason"; rebuilt in 2.0.111): the server opens one gift and one box every 0.5 s, on two timers, and drops what is pressed in between (watched live on the
  owner's alt, dice gifts, Smart Pacing off: 34 gifts and 39 boxes, shortest gap 0.50 s, usual 0.50 to 0.67). The old one guessed "a line that keeps every press", pressed each gift once and waited: 3 to 14 gifts in 10 s, off 16 to 20.
  Now a steady stream, one press of each kind every 0.02 s; `OpenPace.lua` is gone, do not bring the guessing back. Offline (`giftopener` with FEED): 0.52 s a gift, off 0.56. NOT run live yet.
  Delete Plain Dice (`Features/DiceCleaner.lua`, owner: "auto delete ones that arent golden"): a die says what it is in `Settings.State` = {"hue":"Black","gold":false}. The game has no delete button for loose items (DestroyStructure is
  for structures); a die dragged under the map falls out of the world and the server deletes it (live: two plain dice; the second was back with the server when it went). Off at every start, golden and silent dice are never touched.
  2.0.11 (owner: there IS a destroy item button; his piles are huge, so Ignore Range): `opener.everywhere` opens the chosen gifts on the whole map, from afar first; when nothing is taken for 4 s the character goes from pile to pile and back.
  The cleaner presses the game's delete button first (`DestroyStructure:FireServer(item)`, as ItemInfoClient does) and drops a die out of the map when that does nothing; whole circle, with Ignore Range also what came out of opened gifts, never
  dice lying elsewhere. Since 2.0.12 (owner: "if it gets out of range for deletions make it teleport") the character is put beside dice it cannot delete from afar, clears that spot and is put back; dice out of opened gifts are
  fetched wherever they rolled, also without Ignore Range. Offline only (the owner had left): whether the button takes dice, from how far, and how far the server takes gift presses is NOT known. Asked for again in one go: at most 150 gifts are looked at together (7,219 there).
- Mini Status and title bar (owner, 2026-12-26: money there is "useless, make it like the mini status like what the script is doing"): `Features/Activity.lua` names what runs and how far it is; with nothing running "Idle" and the switches that are on,
  else the last job. Money is on Home only. A new feature that takes a while gets a line there.
- `Tabs/Settings.lua`: window, Anti AFK, updates. Auto update is always on, no switch (owner, 2026-12-25).
  An update waits for flying, Expand Land, buying, moving, and a selection touched in the last 2 minutes (`busy` in App.lua), and says once what it waits for. Up to 2.0.60 the open Items panel (`items.select`) alone held it back for ever, without a
  word (owner, 2026-12-26: "how come it isnt auto updating"); the panel comes back after the update.
Offline: test `lumber` (also BLIND = true: no isnetworkowner): the numbers, 12 of 12 items stay on a stand-in server that does what is measured below. NOT run live: 2.0.x, this version of the item teleport.
Not wanted from Claude here: dupes, save slots, other players' items or plots.

What was read and measured in the game:
Items are models in `workspace.PlayerModels` (ItemName, Type, Owner = ObjectValue, Main). A gift opens with `Interaction.RemoteProxy:FireServer(gift.ButtonRemote_Main)` and becomes a model "Box" at the same spot
(PurchasedBoxItemName, Type "Loose Item"); `Interaction.ClientInteracted:FireServer(box, "Open box")` gives the item. The server takes gifts one by one (owner). 2026CGift_White had NO ButtonRemote_Main on 2026-12-24.
Measured live 2026-12-25 (BJDHC1, by hand through Superbia, no script): the server gives the client the physics of ONE item at a time (a second ClientIsDragging takes the
first back) and only within about 38 studs of the character (lost at 38.5). An item carried farther falls back to the server and flies on with its speed. The game's reach is 9 studs; a server check of
the distance is not known. Never touch the save slot: `LoadSaveClient` kicks and logs "Exploit" when its value is changed.
Item teleport, measured live 2026-12-25 (BJDHC1, one teal gift): `ClientIsDragging:FireServer(item)` gives the client the item in 30-65 ms when the item is
near the character (granted at 4 and 17 studs, refused at 60; the limit is probably the 38 above) and the client keeps it about 1.75 s after the call. In that
time `item:PivotTo(anywhere)` sticks on the server: 10, 60 and about 150 studs, the gift stayed after the server took it back. The server judges the distance
at the call only, with its own positions. So "tp to the gift": set the character's root CFrame beside the item (no tween: it can fling trucks), drag call, PivotTo,
root CFrame back; the whole round took about 0.15 s plus the wait, and the character's teleports were not sent back (one try each way, no kick).
10 gifts the same day: the hand-over is refused at 30.6 studs and granted at 9-17. WAIT about 0.1 s after the PivotTo before the next drag call: asking for the next
item at once hands the last one back before its move reached the server, and it jumps back (8 of 10 did; ghosts). With the wait: 10 of 10 stayed, about 165 ms an
item. Proof that they are real: from beside the new spot (106-108 studs from the old one) the server handed over all 10 again, a gift left in the pile was refused
at 110 (the server judges the hand-over by its own positions). An item welded to a truck (`Main:GetJoints()` not empty, AssemblyRootPart a truck part) is refused:
leave it, a PivotTo there would move the whole truck. Gifts merely lying on a truck bed are loose (799 of the owner's 800). No game script kicks for idling, so the
long-session disconnect is Roblox's 20 minutes (Anti AFK: Idled + a click every 4 min).

## The badge (2026-12-23, owner)

`Assets/ToT.png` (the owner's green T, cut to its circle) is the toggle button's and title bar's picture in every game except IPG. `UI/Picture.lua`
downloads it once to `ToTHub/badge-1.png` and shows it with getcustomasset; a new picture needs a new file name there. The drawn crying face is the
fallback and the icon "Crying ToT". New theme "Neon" (its green): default in Clone Obby, a choice in Bee Swarm, whose default stays "ToT".
Tested live: the picture loads on Delta (0.12 s). NOT seen live: the button with it.

Changed 2026-12-23 (owner: the emoji at the top and the colour buttons look like AI slop): no picture, version pill or status dots any more
in the title bar (Modern), Home and Mini Status: the text itself turns yellow while paused. `Bosses.READY` is the word "Ready" (was a green
tick emoji). `AddChoice` is one bar with a sliding fill; `Fills` gives an option its own colour (Hive Colour), everything else is grey. The
"ToT" theme lost its orange and blue glows. Keep it that way: no emoji, no decorative dots, colour only where it means something. The badge
is now only the toggle button. Offline and drawn preview only, not seen in Roblox.

## Atlas X layout (`Games/BSS/`)

- `Main.lua` is the loader: `Source = "remote"` fetches `src/` files.
  `dist/ToTHub.lua` is the single-file bundle. When the bundle fails to
  start, `Main.lua` runs `PREVIOUS_BUILD` (a bundle by commit) instead and
  writes the reason to `AtlasX/start-error.txt`. Raise that commit once a
  newer build has been seen working in the game.
- Loadstring for the owner:
  `loadstring(game:HttpGet("https://raw.githubusercontent.com/totemoflol/ToT-Nexus/main/Games/BSS/dist/ToTHub.lua"))()`
- Every module starts with `local require = ...` and requires by path,
  e.g. `require("Game/Fields")`.
- `src/Manifest.lua` and `dist/ToTHub.lua` are **generated**: after
  changing anything in `src/`, rebuild them (see "Build and tests").
- `src/Configuration/`:
  - `Defaults.lua` holds every setting.
  - `AtlasFormat.lua` maps settings to Atlas's config FILE FORMAT: `SAME`
    keys, `RENAMED` keys, `SET_MEMBERS`, and `CONVERTED` (other type, e.g.
    `sprouts.amount` is 0 inside Atlas X and false in Atlas). Keys Atlas
    has no slot for go into the `atlasx` block. Atlas X saves in this
    format but ONLY in its own place (owner's decision 2026-12-13):
    `AtlasX/configs/<name>.json`, `AtlasX/autoload-<player>.json`. It never
    reads or writes Atlas's `atlas/` folder or `atlas-<player>.json`, except
    once: on the very first start without an Atlas X config,
    `ConfigManager.sharedExtras` copies the `atlasx` block (settings only
    Atlas X has) from the config Atlas had loaded, read only.
  - `AtlasImport.lua` converts Atlas's own configs (2026-12-23, see "Atlas
    configs and names" at the end of Status). It only reads the `atlas/` folder.
  - `ConfigManager.lua` reads and writes Atlas X's own configs. Import
    Config (pasted text) accepts Atlas configs and Atlas X exports and saves
    them as a new preset in AtlasX/configs; Auto Progression accepts routes
    (a route list, `{route=...}` or a whole config's `toys.route`).
- `src/Features/`:
  - `Registry.lua` lists the feature modules that are loaded.
  - `Binder.toggle(flag, start, stop)` starts and stops a feature from
    its setting.
  - `Runner.lua` runs one job at a time, by priority: claim hive 200,
    convert 100, RBC 95, toys 90, Memory Match 88, wind shrine 85,
    quests 83, Blender 82, planters 80, hive builder 79, basic bees 78,
    hunter 70, boss 68, Ant Challenge 66, puffshrooms 65, bug run 60,
    follow 55, autofarm 10. A job whose trip failed is paused 20 s, then
    40, 80 ... 600 (`TripPauseMax`; 0 = the job has its own waits, usually
    `Core/Backoff`, one per target).
  - `Farming/FarmState.setOverride(source, field, priority, reason)`
    sends Autofarm to another field. Quest farming uses priority 20 and
    sprouts 40.
- `src/Game/` wraps the game:
  - `Movement.lua` is the Atlas-style tween: AlignPosition and
    AlignOrientation, noclip, a cave waypoint via Mountain Top, and speed
    on Atlas's 1–12 scale.
  - Also `Fields`, `Bosses` (timer labels, ContentText first),
    `Monsters`, `Remotes`, `Player`.
- `src/Core/`: also `Backoff` (growing waits per target), `Overrides`
  (game properties that more than one feature changes: always go through
  it for Lighting, Terrain and the quality level) and `Slice` (long
  planning spread over frames).
- `src/UI/` is the window; the head of `Library.lua` lists its parts.
  `Theme.lua` has colours, fonts and sizes, `Preferences.lua` connects the
  window to its settings. Two styles with the same controls: Classic
  (Atlas's flat look) and Modern (glass cards on a scene). Build whatever
  differs between them inside `Theme.layout(frame, fn)`: it runs again when
  the theme changes style. Three ScreenGuis: `AtlasXScene` (moving
  background), `AtlasX` (window), `AtlasXHud` (round button, Mini Status,
  messages), because Roblox redraws a whole ScreenGui when anything in it
  moves. `src/Tabs/*.lua` holds one file per tab; `Tabs/Order.lua` sets
  their order.
  - A tab is a few cards (`Tab:AddCard`) with ONE ROW PER FEATURE (`Section:AddFeature`: name, short note, switch, arrow). All its other
    settings go into its mini window (`Settings = function(page) ... end`, `UI/Panel.lua`); many on / off settings together are `AddChips`.
    Owner, 2026-12-24: the window had too many buttons. Do not put loose controls back into the tabs.
  - `Build` / `Settings` functions also run with a page that only writes names down (`page.Recording`, for the search): only add controls in them.
  - A feature Atlas X lacks (none now) is drawn in Atlas's place with
    `Section:AddMissing(kind, name)`, shown dimmed with " !".
  - A folder where every control is missing uses `{ Missing = true }`.
  - When a feature is implemented, replace its `AddMissing` with the real
    control.

## Status

Done and tested live in Roblox (through Superbia):
- Loads cleanly on Delta; Claim Hive works.
- Tween (`Game/Movement.lua`): logs `[Tween OK]` / `[Tween FAIL] <reason>`
  for trips of 60+ studs or with `options.label`. A one-frame jump away
  from the target = "sent back by the game" (bee-gated zones do this when
  the hive has too few bees; checked: Pineapple Patch, Rose, Cactus at 8
  bees). The spot is remembered with the bee count and later tweens there
  fail at once as "zone locked" until the hive has more bees. Autofarm
  waits 15 s on either. The route is fine; no field's line from the hive
  crosses the Cave.

Done earlier, not re-tested live:
- Atlas config and route formats, Atlas-styled UI, Stop Everything.
- Boss timers and fights (Commando Chick, Coconut Crab, Tunnel Bear, King
  Beetle, Stump Snail), Follow Player, Anti Lag, sprout farming.

Tested live 2026-12-12 (commit f9b166d, main bundle, Pepper Patch):
- Sprinklers: `[Sprinkler OK] placed 1 The Supreme Saturator`, model seen in
  `workspace.Gadgets`.
- Farm Settings targets: autofarm moves token to token in the field (often
  within ~2 studs). Individual target types not checked one by one.
- Face: Face Center with BodyGyro and with Shift Lock both turn the
  character to the field centre (LeftShift press set LockCenter on Delta).
  The Shift Lock switch + direction (on field arrival) not yet checked.
- AX badge shows on the toggle button and title bar.
- Note: `AtlasX_Dev/run.lua` (the dev loader) is gone; `AtlasX_Dev/` now
  holds config backups and the last test bundle (`AtlasX_Dev/AtlasX.lua`).
- raw.githubusercontent.com caches branch URLs for minutes (a query behind the address does not help); load a test
  build by commit hash, with automatic updates off (see "Defaults, updates, cheapest first").

Tested live 2026-12-12 (commits 5ae9a2d, 6a83198):
- Auto Dig (`Features/Farming/AutoDig.lua`) is its own feature like Atlas's:
  while on it calls `ReplicatedStorage.Collectors.LocalCollect.Run` every
  0.1 s (fires ToolCollect itself; collectors are accessories, not Tools).
  Checked: swings with Autofarm off, stops when switched off.
- Tokens: Autofarm breaks off pattern walks when a target appears, stops
  walking to vanished tokens, retargets to much nearer/urgent ones.
  Measured in Pepper Patch at walkspeed 65 over 40 s: 30/124 field tokens
  picked up vs 11/118 before. Bee-ability tokens mostly vanish after ~4 s.
- Boss timers: the game's label already holds "Coconut Crab: 19:55:30";
  only the time is kept, shown as "19h 55m 30s", and counted down from the
  last reading (with "~") when a spawner is not loaded.
- Config: many more settings go to Atlas's own keys (see AtlasFormat
  SAME/RENAMED/CONVERTED). A covered key still in the `atlasx` block was
  written by an older Atlas X and wins once. Antilag key matches are by
  name (Atlas's switches are in its protected UI). Checked: migration of
  Preset 1, save, reload; all 186 UI flags have defaults.
- Backups of the owner's configs from before the migration:
  `AtlasX_Dev/backup/` in the executor workspace.
- Build script: `Research/BSS/tools/atlasx_build.py` (see below).

Changed 2026-12-13 (commits 473afa5..9df79e0):
- Auto Progression: GetCost can return a list (honey + materials) for
  crafted items; planters use game names (Type .. "Planter", e.g.
  "Blue ClayPlanter", Data.PlanterIds) and count as owned while placed
  (LocalPlanters.CheckForNearbyHarvestablePlanters upvalue 1, IsMine);
  missing materials pass over to the next item; unsold items are skipped;
  Equip only when an upgrade (Accessories.Get Slot/Cost). Checked live by
  a dry run over the owner's whole route; no purchase was made.
- Walk: MoveTo aims at the target at the character's height and is resent
  when it stops short. Idle while farming went 28% -> 18%; the rest is the
  intended hold on coconuts / precise crosshairs.
- Lag: measured; Atlas X's own work is < 0.1 ms per call and the UI and
  Auto Dig make no measurable FPS difference. The owner's device runs the
  game at ~13-19 FPS while farming; Anti Lag options are the lever.
- Honey per hour sums honey rises (checked each second): spending no
  longer lowers it. UI corners 7 (controls) / 12 (window).

Changed 2026-12-13 (26d88ae, 5e0de7b): Hide Particles (misc.hideparticles
<-> Atlas antilag.particles, Atlas's value wins via ATLAS_WINS) also hooks
LocalFX.ClientRun like Atlas handler 326; new Hide Precise (antilag.hideprecise
<-> antilag.precise). Effect names seen live: LocalFlames, WaterRipple,
OrbExplode, Bubble/Spawn, SweepArch... Checked: hook on at load, off/on with
the switch, ~22% fewer instances created. Hide Precise not seen in action.
Home "Gained" = honey now - start (can be negative); Honey / hour uses honey
earned (Stats.honeyEarned).

Changed 2026-12-13 (c16c63a): UI animations (`UI/Animate.lua`): dropdown
lists and folders grow/fold with an ease-out tween that follows content
changes (the box is clipped and tweened, then returns to AutomaticSize Y);
tab clicks slide the new page up 10 px under a fading cover (`Tab:Select(true)`;
plain `Select()` is instant). New "Special" tab (`Tabs/Special.lua`, last in
`Tabs/Order.lua`) for Atlas X-only features; empty for now. Checked live:
mid-animation heights, final state, rapid clicks, rapid tab switches. Not
looked at on screen. At the owner's ~13 FPS a 0.2 s animation is only a few
frames.

Changed 2026-12-13 (06acaa4..4d4636e): Themes (`UI/Theme.lua`, `UI/Style.lua`,
`UI/Backdrop.lua`). Atlas Blue = Atlas's exact flat look ("Classic").
Every other theme is "Modern": window shadow (asset 6014261993, a sibling of
Main named "Shadow") and a thin border whose accent shine turns, a tinted
title-bar gradient with an accent line and dimmed version, glass sidebar and
cards (`Theme.Glass`), a fine edge on cards and inputs, an accent pill on the
selected tab and on folder headers, accent-gradient buttons, check boxes and
slider fills. Each theme has Accent + Accent2. Scenes: Galaxy (Milky Way
band, two-tone nebulae, three drifting star layers with flares, shooting
stars), Aurora (glowing ribbon + soft streaks, mountains), Ocean (light rays,
shimmer, plankton, bubbles), Sakura (moon, blossom branch bottom-right,
bokeh, fluttering petals), Inferno (heat glow, embers, sparks), Honey
(honeycomb corner, pollen), Sunset (sun, haze, hills); Midnight, Mint, Rose,
Violet, Ember are "ambient" (slow glows + a sheen). Images (checked
in-game): glow 8992230677, soft bar 5587865193, streak 241876428. Config >
Interface > Animated Background (`ui.animatedbg`, atlasx block) turns the
motion off.
How it works: `Theme.apply` sweeps colours (separate maps for background,
text and stroke properties), then re-applies `Theme.bind`, `Theme.glass` and
`Theme.style(instance, fn)` registrations (fn(instance, style, colors)).
The registries hold instances strongly: weak keys lost entries while the UI
was on screen (that is why themes once "barely changed").
Checked live: all 13 themes round-trip to identical Atlas Blue colours
(0 differences), apply ~45 ms, Galaxy ~13 FPS vs Atlas Blue 13-17 (noisy),
particle themes capped. Looked at through an offline preview: dump the live
GUI tree (position, rotation, colours, gradients, strokes, images, text) to
JSON from the game and draw it with a Python/PIL renderer in the scratchpad;
the scripts are not in the repo (recreate them if needed).

Changed 2026-12-13 (0bc11f4): text on accent fills (buttons, ticked boxes)
turns near-black when the accent is bright (`Style.onAccent`); Sunset uses
less glass. Precise: crosshairs are workspace.Particles "Crosshair"
MeshParts (8.5 wide) that shrink to ~0 when they fire; they are now URGENT,
fired ones are ignored, and the farmer holds inside until it fires (max 7 s).
Live: 8 of 48 crosshairs stood in at firing over 52 s (up to 5 at once).
The owner's Preset 1 had farmprecise = false; it was switched on.

Changed 2026-12-13 (e365cc1 + follow-up): Precise. The Precise bee's token makes 3
targets: LocalFX.ClientRun("LocalTargetPracticeBeam", {Action="Make", Player, ID,
FEID (group), Pos}), then {Action="Touch", ID} when touched (1 boost each), then
"Precise Shot" {Start, Goal}. Each target is a Particles "Crosshair" at Pos that
GROWS IN from size 0 and is gone 2.6-3.6 s after Make (the old "Size > 1" filter
skipped almost all). `Game/Effects.lua` is now the single ClientRun hook (listeners
+ Anti Lag filter); `Game/PreciseTargets.lua` tracks targets; Autofarm touches each
untouched one, no hold. Precise Convert (Atlas convert.standInPrecise /
standInPreciseAt, defaults true / 75 from Atlas default.json): at that bag %, the
farmer holds the last target of a group until it is gone or shot (max 5 s).
Live: 32/43 targets touched in 45 s (was 1/18); convert at 1%: 1 of 8 shots hit the
player in 35 s (small sample, not confirmed as reliable).
UI: new AX badge (round face, turning gold ring, honeycomb, AX) in `UI/Logo.lua`;
Special > Appearance has Theme, Animated Background, Toggle Icon (`ui.toggleicon`:
Atlas X / Windy / Precise / Buoyant Bee, thumbnails from BeeTypes.GetTypes()) and
UI Scale; title is just "Atlas X". Checked live: icons load and swap, themes apply.
Not looked at on screen.

Changed 2026-12-13 (9853c7a): scene-theme text was the Disabled/SubText grey (74%
bright) on dark glass + nebulae; derive() now mixes SubText 8% / TabText 3% /
Disabled 42% toward the window (all Modern themes). Toggle-icon click animation
`UI/ClickBurst.lua`: press dips to 0.84, release pops with overshoot (Back), the
icon turns once (right = opened, left = hidden), two gold rings and 8 honey
sparks; a drag only settles. The icon lives in `window.ToggleHolder`. Checked
live through VirtualInputManager: scale 0.84 -> 1.01 -> 1, 2 rings, 8 sparks, all
removed after 1 s. Not looked at on screen.

Changed 2026-12-13 (0c1bbfc): Anti Lag removals are permanent (`Features/Misc/Performance.lua`
`permanent()`): Hide Tokens (decals/sounds deleted, part stays collectable and invisible),
Hide Particles (emitters deleted + effect filter), Hide Bees, Hide Flowers (not while Farm
Leaves is on), Destroy Balloons (HiveBalloons kept; own FieldBalloons kept while Farm
Balloons), Destroy Decorations (Safe Triggers parts kept), Destroy Textures, Hide Other
Players: Instance:Destroy, the switch flips back on, back only after rejoin. New Hide Marks
(antilag.hidemarks <-> Atlas antilag.stations): workspace.Stations SignStation towers (1x15x1
pole + sign) and Particles AreaRing; precise-mark stations kept while Farm Precise Mark is on,
rings while Farm Marks is on. New Hide Fuzz Bombs (antilag.hidefuzz, atlasx block):
Particles DustBunnyInstance, kept while Farm Fuzz Bombs is on. Mode switches stay reversible
(Anti Lag graphics, Disable 3D, Hide BSS UI, Hide Precise, Pollen Pop-ups). Checked live: Hide
Marks 7 towers -> 1 (the kept precise-mark one), rings 5 -> 0, switching off flips back on.
NOT run live: tokens, particles, bees, flowers, balloons, decorations, textures, players, fuzz
(no fuzz bomb was present). The owner's config now has hidemarks and hidefuzz on.

Changed 2026-12-13 (778d1b29ce): a UIGradient also tints the TEXT of the TextButton it
sits on, so tab names took the accent purple and folder titles faded (the header wash
goes transparent to the right). `Style.shieldText(button)` hides the button's own text
(TextTransparency 1) and draws it in a child "TextMirror" label that follows Text,
TextColor3, Font ...; used on every Button, tab button and folder header. Checked live:
99 mirrors, colours near white, tab/button/header text matches. Not looked at on screen.

Changed 2026-12-13 (6cfc2f4, 154f497): freezes while farming. Measured with a Heartbeat gap
sampler (gap > 0.12 s) in Pepper Patch, ~80 tokens on the field: Autofarm on = 18-25 stalls per
20 s (5-8 s lost), Autofarm off = 1. Found and fixed: (1) deleting objects the game's own scripts
still use made them throw "X is not a valid member of Y" hundreds of times (Destroy Textures took
AreaRing decals, Hide Marks took SignStation poles; check LogService history for such spam):
textures now only on static map roots, towers are never built via a StationsListener.Actions hook
(Spawn data = {Id, Radius, Targets, Model}; later calls for skipped Ids are skipped, as Atlas does),
tokens / bees / players / fuzz bombs are hidden (LocalTransparencyModifier, emitters off) not
deleted. (2) Garbage: Lua allocation 8.0 -> 2.7 MB/s while farming (Runner.shouldContinue ready
cache 0.1 s, cached Util.splitPath, Tokens provider cache 0.08 s + one zone read per nearest,
Autofarm target kinds cached 0.3 s). NOT solved: with both fixes stalls remain at ~24-30 per 20 s
whenever tokens are being collected. Ruled out by A/B windows: Auto Dig, movement mode (Walk and
Tween alike), Disable Pollen Pop-ups, all Anti Lag features (stalls were worse with them off).
Every Atlas X function measured <= 1 ms per call (profile by wrapping module tables in a patched
bundle), so the stalls are engine/game work triggered by the pickups; unknown what Atlas does
differently. Idea not yet tried: compare with real Atlas in the same field.

Changed 2026-12-13 (d69035fad2): Auto Progression with the owner's Atlas route (Preset 1/3: 25 steps;
every Purchase step has "Craft": true). New: `Features/Progression/Blender.lua` (Runner job, priority
82, only while progression.enabled): a Purchase step with Craft asks Blender.want(material, amount) for
the first craftable missing material (BlenderRecipes.Get; ingredients short -> the ingredient is made
first, 3 levels). Orders: `Events.ClientCall("BlenderCommand","PlaceOrder",{Recipe,Count})`, claim with
"StopOrder" then `ClientStatCache:Set("BlenderState", nil)`; done when PlaytimeAtLoad +
OfflineProgressTime + (GetServerTimeNow() - LoadTime) - StartTime >= Count * recipe.Time (300 s).
`require(ReplicatedStorage.OsTime)` (= GetServerTimeNow) from the UI-building thread lowered its
permissions and broke the Toys tab ("lacking capability Plugin"): never require game modules in code
that runs while tabs are built. Event Bee step (Atlas handler 91): a held egg (Eggs["<name>Bee"] > 0)
is hatched into an empty hive cell (ConstructHiveCellFromEgg with the name, then name.."Bee"); a bee
not yet received (Purchases.Eggs / Totals.EggsReceived) is claimed at "<name> Bee Claimer" or bought
as an event egg; 3 failures skip it. "Present" steps (Beesmas) still not run. Codes: all redeemed in
one cycle. Checked live (real purchases, Pepper Patch account, 49 bees): codes redeemed, Festive Bee
hatched (49 -> 50 bees), bought PlasticPlanter, Elite Barrel, Brave Guard; field steps switched
autofarm.field1 (Blue Flower, then Bamboo Field); a SuperSmoothie order was placed, counted down,
claimed at the Blender (0 -> 1); step 14 (Bubble Mask) is waiting on x36 BlueExtract crafted at the
Blender (~3 h). Not checked: later purchases, crafting recursion, Present, BlenderTickets.
The owner's config now has progression.enabled = true.

Changed 2026-12-13 (72c04fbfe5): buying an accessory/collector makes the GAME wear it at once
(ItemPackages.Accessory.PurchaseEffect -> Equip), so Auto Progression put Elite Barrel over the owner's
Coconut Canister and Brave Guard over Cobalt Guard (the log never showed an "equipped" line). Now
buyItem snapshots what is worn in the slot (`AutoProgression.wornIn`) and re-equips it when the new
item is not an upgrade (`isUpgrade(name, category, wornBefore)`) or progression.equip is off.
`Remotes.equip` also updates the local stat cache like the game's shop (ItemPackages.Equip(package,
stats); it throws inside the game's gate-colour refresh after the cache change, so it is pcall'd): the
server answers `true` but ClientStatCache.EquippedAccessories stays stale without that call. The
owner's gear was restored by hand (Coconut Canister, Cobalt Guard). NOT run live yet (the client
disconnected before the test): a real purchase that is not an upgrade, and the equip round trip.

Changed 2026-12-13 (2df6b573c2): Precise Convert stands in a PURPLE target. Seen live: a group of 3 green
targets all get {Action="TurnPurple", ID} together about 1.4 s after the first touches, then the bee
shoots the three goals ("Precise Shot" {Start, Goal}) within ~0.7 s of each other; a shot only helps if
you stand on its goal. `PreciseTargets` now sets target.Purple (TurnPurple) and target.Shot (a shot Goal
within 3 studs), `PreciseTargets.purple()` lists live purple unshot targets, `shotAt` scans the last 6 s
of shots. `Autofarm.standInPurple(job)` runs at the top of each collect iteration while the bag is at
standInPreciseAt: walk to the nearest purple unshot target, stay until shot/gone (max 4 s); with none up,
farming goes on touching green ones. The old "hold the last green target" is removed. Live (Pepper
Patch, standInPreciseAt temporarily 1, 100 s): 75 shots (= about 25 groups), 17 landed within 4 studs of
the character, i.e. roughly 17 of 25 groups hit (before: 1 of 8 shots). Setting restored to 10.

Changed 2026-12-13 (69fda7314c): Lite Mode (`Features/Misc/Lite.lua`, setting special.lite, Special tab):
reversible - quality level 1, no shadows/fog, post effects (PostEffect, Atmosphere) off, flat water,
Terrain.Decoration off, all ParticleEmitter/Beam/Trail off (new ones too), the LocalFX filter in
Performance also reads special.lite (Precise tracking still sees every effect), PollenPopUps off,
and in the window: no animated backdrop, `Logo.Still`, `window:SetLite` stops the border shine tween.
Everything changed is saved and restored on off (checked live: quality, shadows via Anti Lag aside,
wave size, grass, Bloom/ColorGrading all came back; Anti Lag's lighting watcher re-forces shadows and
fog while it is on). Spike benefit NOT measured: the game was paused (ServerTime not advancing) during
the A/B windows. Text: user-visible strings no longer mention the other script ("Atlas X" stays as the
product name); theme "Atlas Blue" is now "Classic Blue" (Theme.Aliases migrates old configs). Code
comments and the config folder / file names (needed for compatibility) were not touched. Auto
Progression follows the Atlas route format (toys.route; whole-config paste accepted).

Changed 2026-12-13 (e1f592b696): Farm Settings > Ignore Honey Tokens (autofarm.ignorehoneytokens, Atlas's own
key, in AtlasFormat SAME). `Tokens.Providers.tokens` skips tokens whose FrontDecal is the game's honey icon
(rbxassetid://1472135114 = ReplicatedStorage.ItemPackages.Honey.HoneyIcon); other field tokens use other
pictures (Focus/APM 1629649299, items, tickets ...). `Tokens.ignoreHoney` follows the setting through
Binder.watch in Autofarm.init. Checked live: OFF 15 honey + 76 other tokens returned, ON 0 honey + 76.
The owner's saved config already had the setting true (loaded from the Atlas preset).

Changed 2026-12-13 (2af69246b6): Atlas X has its own configs; Atlas's are no longer supported (owner:
"so it doesn't carry over"; settings such as walk speed and ignore honey tokens used to arrive from the
shared Atlas preset). `Configuration/ConfigFormat.lua` replaces AtlasFormat; Import Config refuses
anything that is not `{version, settings}` ("Not an Atlas X config"); the Create Config dropdown lost
Atlas's Blue / Red presets. Checked live: the new build created `AtlasX/configs/Atlas X.json`, kept
the theme and toggle icon (copied once from the `atlasx` block), started with Atlas X defaults for
everything else (Autofarm off), and left atlas/Preset 1.json, Preset 3.json, default.json and
atlas-<player>.json byte-identical (checked by hash after changing settings and autosaving); importing
Atlas's Preset 1 was refused, an Atlas X export imported. Kick investigation: 80 walk speed on the
owner's alts is not kicked, so walk speed is not the cause; remote rates were low (ToolCollect 1.8/s,
quest remotes 0.15/s); cause still unknown.

Changed 2026-12-13 (a9cd46d319): configs are in Atlas's file format again but only saved in Atlas X's own
folder (the one-build `ConfigFormat.lua` wrapper was removed; files saved in it are still read). Checked
live: importing atlas/Preset 1.json gave a new `Preset 1` in AtlasX/configs, loading it applied Atlas's
values (field1, convertAt, 25 route steps, ignorehoneytokens=false), loading "Atlas X" brought the
owner's config back, an export contains the Atlas keys, the `atlasx` block and `toys.route`, a whole
Atlas config pasted into Import Route gave 25 steps, and atlas/Preset 1.json, Preset 3.json,
default.json and atlas-<player>.json were byte-identical afterwards. The format change briefly reset
the owner's theme and toggle icon (an older wrapper-format file was not understood); Galaxy and
Precise Bee were set again by hand.

Changed 2026-12-14 (fe1e37b4cb): kick investigation ("Server Error, please rejoin", also seen with Atlas, not
tied to one build). Findings: Atlas X's remote traffic is low and ordinary (ToolCollect 1.8/s with no
arguments, quest remotes 0.15/s), nothing it sets on the character is unusual, walk speed is ruled out
(the owner's alts run 80 without kicks), Ignore Honey Tokens is only a client-side filter. Cause NOT
found. New `Features/Misc/SessionLog.lua`: every 4 s and at once on GuiService.ErrorMessageChanged /
NetworkClient.ChildRemoved it writes `AtlasX/session-<player>.json` (clean flag, status, field,
position, settings that are on, last 25 Atlas X remote calls from `Remotes.recent()`, last log lines,
last game errors/warnings, the kick message); a file left unclean is summarised in
`AtlasX/last-kick-<player>.txt` and the console on the next start. Checked live with a simulated
unclean file: report written; a clean unload marks it clean. The owner's autoexec
(superbia/autoexec.lua, set with the Superbia SetAutoexec tool; the executor's own folder is not
reachable from the workspace) now loads Atlas X from main.

Changed 2026-12-14 (21ea2fba4e): FIRST REAL KICK REPORT (AtlasX/last-kick-<player>.txt): "Server error. Please
rejoin." after 8141 s; the last 25 log lines were `[Tween FAIL] (330, 47, 191): timed out after 20.0 s`
every 20 s with status "Claiming Wealth Clock", character still in Pepper Patch, last remote calls only
Sprinkler Builder every 20 min (none since 02:10, kick at 03:46). Cause of the kick itself still unknown, but
the farmer had been stuck in a failing Toys trip for a long time: `Toys.activate` returned "could not
reach" and `Dispensers.run` treated it like "interrupted", so the Toys job (priority 90, above Autofarm)
retried every 20 s forever. Fixed: `Toys.activate` returns (false, "could not reach", why); Dispensers
and Memory Match wait with exponential back-off (2 min doubling to 30 min) after a failed trip, Blender
waits 3 min (`blockedUntil`), and `Runner` has `StuckWatch` (Toys, Blender, Wind Shrine): 3 runs of
15 s+ without moving 5 studs pause the job 5 min (`Runner.pause`). Also `Movement` zone locks
("sent back by the game") now need 2 strikes and expire after 10 min (one stray event used to lock a
field until more bees, leaving Autofarm idle: seen live, cleared by Movement.clearBlocked()). Live:
the same trip to the Wealth Clock (885 studs) works (11 s, arrives), a faked failing trip is retried
after 2 min not at once (Wealth Clock: 2m 0s), a fake stuck job was paused after 3 runs (paused 300 s),
farming resumed in Pepper Patch. Open: why movement stopped for so long in the kicked session, and
whether the server error is related.

Changed 2026-12-14 (368d181fc3): Bug Run rebuilt like the boss fights. `Game/Bugs.lua`: the bug spawners in
workspace.MonsterSpawners grouped by their MonsterType value (Werewolf 1, Spider 1, Scorpion 2, Mantis 3,
Rhino Beetle 5, Ladybug 4), shown strongest first; their timers use the same TimerGui > TimerLabel as the
bosses (the game's ClientScripts.MonsterTimers: visible "Ladybug: 3:21" while cooling, hidden when the
bug is ready, computed from ClientStatCache MonsterTimes + MonsterTypes RespawnCooldown) through
`Bosses.status({Spawner = name, Attachment = "TimerAttachment"})`. `Features/Combat/BugRun.lua`: for each
switched-on bug (`combat.bugtypes.<Type>`, atlasx block) whose spawner is ready it tweens to the nearest
ready spawner, circles it, jumps when chased, and stays until the label starts counting (bug down) or
`combat.bugrunwait` s (default 45), then 90 s retry delay for that spawner. Removed: Bug Run Fields, Bug
Run Every, Run Now. UI: Combat > Bug Run folder, master switch, one switch per bug with a small timer
beside it (`Switch` option `Detail = true`, `control:SetDetail(text)`), Max Time Per Bug. Live (Pepper
Patch account): only Ladybug on -> it visited all 4 Ladybug spawners nearest first (MushroomBush, Bush 2,
Bush 3, Bush), a Ladybug spawned on arrival and died in seconds, each timer flipped to ~4m 15s, then it
travelled back and resumed farming. Other bugs (Werewolf, Spider, Scorpion, Mantis, Rhino Beetle) were
not fought live. Spawners in caves (Spider, Werewolf, Rhino Cave 1-3) not tested. Switches left off.

Changed 2026-12-14 (4efb4c4284): SECOND KICK REPORT: "Server error. Please rejoin." after 20984 s (5.8 h), status
"Farming Pepper Patch", position in the field, nothing unusual: Sprinkler Builder every 30 min was the only
remote call, no game errors. So the kick is not tied to a stuck loop (the first report's cause) and no Atlas
X action just before it stands out; kicks came after 2.3 h and 5.8 h of uptime. The record now also holds
`server = { version (workspace.ServerVersion), age (GetServerTimeNow - ServerStartTime), players, ping
(Stats Data Ping), jobId, shutdown (PlayerGui.ShutdownGUI TimerLabel when the game announces a server
shutdown via the ServerShutdown event) }`, and the next last-kick report prints them next to the current
game version, to show whether the server was shutting down or the game had updated. The Wealth Clock
trip fails every 30 min in that long session ("timed out after 19.4 s", Toys paused by StuckWatch); in
live tests the same trip works both ways (364 studs in 4.5 s from the hive, 11 s clock -> Pepper Patch)
except one natural "sent back by the game after 7.3 s (sent to (-115, 5, 272))" on a return trip right
after Convert had been running, not reproduced on demand; cause open.

Changed 2026-12-14: Bug Run has no time setting any more (owner: "it should kill until its dead"): the "Max Time
Per Bug" slider and combat.bugrunwait are gone; it fights until the spawner timer starts counting, with only
a 300 s safety cap (FIGHT_CAP, like the bosses' MAX_FIGHT) so a bug that never spawns cannot hold the
character for ever.

Changed 2026-12-14: cleanup and ChatGPT brief. `Games/BSS/` was checked: only `.lua` files, no module
unreferenced by `Main.lua`/`src`; the stale header of `Configuration/AtlasFormat.lua` (it still said Atlas X
used Atlas's files) was corrected. The build script is now in the repo: `Research/BSS/tools/atlasx_build.py <AtlasX dir>`
(same output as the scratchpad copy; a rebuild of unchanged sources is byte-identical). `Research/BSS/chatgpt.md`
(outside `AtlasX/` on purpose, which stays Lua only) is the brief for ChatGPT to implement the " !" features:
rules, load-time/performance rules, code layout, and per feature which Atlas handler (line ranges in
`pass5-named.lua`) and config keys apply, marked READABLE / PARTIAL / PROTECTED. Offline only: nothing in the
brief was run in the game.

Changed 2026-12-14 — Toys > Wind Shrine now shows a read-only Favour label in
`Games/BSS/src/Tabs/Toys.lua`. It uses the cached value identified in
handler 66. After startup it checks every five seconds while the tab is visible
and the section is expanded. Missing data shows "Unavailable" and logs one
warning. The label is independent of Auto Wind Shrine and has no saved setting.

Offline checks passed for the label with simulated stats, including zero, missing
data, recovery and hidden panels. The bundle compiled and rebuilt identically.
The Toys module linted cleanly. Existing bundle diagnostics were unchanged.
Live check still needed. With Auto Wind Shrine off, open Toys > Wind Shrine
and check that Favour appears within five seconds and updates when favour
changes. The remaining 16 Toys placeholders are unchanged.

Changed 2026-12-14: Farm Badges (`Features/Farming/Badges.lua`, setting `autofarm.farmbadges`, atlasx block, Farming
tab > Badges). The game's badges (Badge Bearers Guild; ReplicatedStorage.Badges, Gui/BadgeMenu, BadgeListener):
25 sets x 5 tiers (Honey, Quest, Battle, Ability, Goo, Playtime, Sticker Stack, and one Collect Pollen set per
field, task zone = a workspace.FlowerZones name). `Badges.GetSetData(name, stats)` gives NextTier / CurrentAmount /
GoalAmount / Collectible; claiming is `Events.ClientCall("BadgeEvent","Collect", name)` from anywhere (the menu bar
click); the server re-checks the goal and raises stats.Badges[name]. Atlas X: every 8 s collect finished badges,
then FarmState override "badges" (priority 15) to the field badge with the least pollen left (skips fields
`Movement.isBlocked`, new). Checked live (owner's account, test bundle by commit hash): scan found the unfinished
sets, picked Hive Hub (Hub Field) as closest, set and cleared the override with the switch, the Collect call on a
not-ready badge is accepted and changes nothing. NOT seen live: a real collect of a finished tier (none was ready),
and the farmer actually walking to the badge field.

Changed 2026-12-14: Pattern Start (`autofarm.patternstart`, Atlas's own key, in AtlasFormat SAME; values Top Left / Top Right /
Bottom Left / Bottom Right / Closest, default Top Left = the old behaviour). From Atlas handler 141 (four corner names -> start 1-4,
anything else -> 5); Atlas X mirrors the whole pattern so its first point is in the chosen corner (`startMirror` in
`Autofarm.lua`), "Closest" takes the mirror whose first point is nearest the character (a best guess for Atlas's start 5).
Checked live in Pepper Patch: the five settings gave first points (-26,-36) (26,-36) (-26,36) (26,36) and, for Closest with the
player at (17,-41), (26,-36). The farmer walking the mirrored pattern was not watched.

Changed 2026-12-14: Hide Precise Targets (Debug > Anti Lag, `antilag.hideprecisetargets`, atlasx block, permanent like Hide Fuzz
Bombs): workspace.Particles "Crosshair" parts are drawn invisible (LocalTransparencyModifier 1), no per-part connection kept.
Precise tracking reads the effect events, not the parts. Checked live with fake Crosshair parts (existing and added later: hidden;
another name: untouched); real precise targets not watched. The test left the setting on in the owner's saved config; it was
set back to false by editing the config file and Atlas X was reloaded.

Changed 2026-12-14: Walk mode walks into walls (owner report). `Game/Movement.lua` `walkTo` is a straight `Humanoid:MoveTo` with
a jump when stuck: no path planning. Read for the fix: Atlas does not use PathfindingService in its readable part; it runs its
own A* over a waypoint graph (handler 191, lines 37976-38229; edge labels "", Jump, Jump1, CoconutJump, MultiJump, Drop, Wait and
cannon/portal/slingshot actions) and follows the result in handler 185 (36917-37105); the graph data itself is protected, so
Atlas X needs its own source (PathfindingService plus a small hand-checked route table). `Research/BSS/chatgpt.md` was REPLACED by a
brief for ChatGPT for this one task (design, performance rules, four probe scripts for the owner to run in the game because the
map cannot be seen offline, build/test steps, live test list). The probes were only compile-checked. Nothing in Atlas X was
changed for this yet. Owner then asked for a more complex, better solution (executor Astra 6.3): the brief now describes a
layered system (straight-line raycast fast path; own recorded navigation graph with A*, built in the game by a background
builder/recorder and stored in `AtlasX/nav/graph.json`; `PathfindingService`; a small hand-checked route table; a recovery
ladder) with gate/bee-count edges, load-time and per-frame rules, settings (`walk.pathfinding`, `walk.showpath`) and five probes
(A-E). Executor functions must be detected at runtime, not assumed.

Changed 2026-12-15: Tween Avoid Obstacles (owner: "open space means the tween can cut through, but if it faces an obstacle it
should path find above or around"). New `Game/Route.lua`: `Route.plan(from, to, {yield})` returns the waypoints to fly through.
The straight line is checked with a character-sized Blockcast (5x4x5, segments <= 900 studs, the engine limit is 1024); parts
under 3 studs, the character, other players and the effect folders (Particles, Collectibles, Gadgets, Stations, Monsters ...) are
not obstacles; a hit within 4.5 studs of a leg's end is the ground the end rests on. Blocked: an "over" route follows the surface
heights (3 downward rays per 10 studs) at 7 studs clearance, pulled tight as an upper convex hull, verified leg by leg, and a
leg that still hits adds the blocking part's top and span from its eight corners; if over needs 25+ extra studs of height,
detours either side of the first hit (25-150 studs) are tried with the same over-route and the shortest wins. Climb limit 300,
work sliced to 4 ms per frame, results cached 10 min by start/goal rounded to 8 studs. `Movement.tweenTo` flies the waypoints
(after Atlas's cave waypoint) with the existing `glide`; setting `vars.tweenavoid` (default true, Config > Movement > Avoid
Obstacles, atlasx block); `options.avoid = false` skips it (Autofarm's in-field hops do). Any error or "no route" flies
straight as before. Checked live, READ-ONLY (the owner was playing the other script, nothing was moved and Atlas X was not
loaded): 22 trips (hive to 17 fields and the Wealth Clock, and several field-to-field and field-to-hive trips) all got a route;
an independent Blockcast verifier found 0 obstacles on any leg; detours +0..30% in length (17 over, 5 around), first plan
50-210 ms, cached 0 ms. NOT tested: actually flying the routes (`tweenTo` with waypoints), the new switch, kicks.
Other planning facts: hive of the owner's account is at (-186, 4, 331); the straight lines from the hive to Mushroom,
Strawberry, Blue Flower, Spider, Rose and others cross leaderboards, the gumball/egg machines, brick fences and the Instant
Converter. Delta is the executor that answered (identifyexecutor).

Changed 2026-12-15: Walk pathfinding (owner: "the walk is just walking into the wall"). PathfindingService is useless here (checked
live: NoPath to every field even from the hive area, "too long" past a few hundred studs), so `Game/WalkPath.lua` plans over the
real collision geometry: a lazy grid A* (4-stud cells, weight 1.35, 40000 cell budget, corridor padding 90 then 300 studs) where a
node is a cell plus a floor height (floor found by a downward ray from just above the current floor, so platforms and bridges
work), a cell is standable when a body box (3.4x4.2x3.4, 2.6 studs above the floor) touches no collidable part, ramps are walked
as continuous slopes (up to 5.6 studs of rise per cell, floor halfway checked), ledges and low obstacles become jump edges up to
the character's jump height (`JumpPower^2/(2*Gravity)` + 0.8, owner's 77 gives 16 studs), drops up to 26 studs are allowed,
nodes on a ramp's edge are nudged to the middle (`supported`, 1.7 studs of floor each side), the chain is shortcut by walkable
look-ahead legs, results are cached 10 min (failed trips 4 min). `Movement.walkTo` now: straight line first (`straightOk`), plan
only when blocked and the trip is 30+ studs; each leg stalls -> jump -> side step -> "stuck" -> replan (3 times, the stuck spot
marked blocked, `options.blocked`); a fall of 7+ studs on a leg that was not meant to descend also replans; a 40-stud
one-frame jump = "sent back by the game" (zone lock like Tween); log lines `Walk route: N steps (J jumps)`, `[Walk OK]`,
`[Walk FAIL]`. Setting `vars.walkavoid` (default true, Config > Movement > Walk Pathfinding, atlasx block); `options.avoid = false`
skips it (Autofarm's in-field hops). Checked live (owner's account, harness that loads only Movement + its modules by commit
hash, character really walked, jump power 77, walk speed 33): straight Walk to Dandelion gets stuck at (-93,7,259) after
25 studs (73 left); planned Walk arrives in 2.9 s. Planned trips that arrived: hive <-> Mushroom, Sunflower, Blue Flower (405
studs, 12.7 s), Rose (2 jumps up the 16-stud WestPlatform edge), Clover, Spider, Cactus (21 steps, 605 studs, 21.7 s), Wealth
Clock (3 jumps, 19 s, both ways). The batch for Pumpkin, Pineapple, Stump, Pine Tree, Bamboo and Mountain Top was cut short
because the client was DISCONNECTED FOR BEING IDLE 20 MINUTES (Roblox counts input, not scripted movement; the harness has no
Anti AFK; the stuck logs after Rose are that disconnect, not the planner) - those trips are NOT tested. Failed searches cost a
few seconds of sliced work once (then cached). Not tested: through the full Atlas X (UI switch, Runner jobs), at the owner's low FPS.

Changed 2026-12-15 (later): Walk follow-up after live tests with the movement harness (Movement + its modules loaded by commit
hash, character really walking, anti-idle script running in the client). (1) Idle disconnect: the earlier batch died because the
harness had no Anti AFK; `Features/Misc/AntiAfk.lua` (setting misc.antiafk) now also nudges every 4 minutes as a backup to the
Idled event. (2) `Walk Falls Back To Tween` (`vars.walkfallback`, default true, Config > Movement): when the walk planner finds
no path ("no path", returned at once) or the walk stays stuck after 3 replans, `Movement.to` flies there instead with the
obstacle-aware Tween route (`Game/Route.lua`); NOT used after "sent back by the game". Needed for Pineapple Patch, Stump Field,
Pepper Patch and Mountain Top, which sit on levels the walk planner cannot reach (a 48-stud cliff to Level 3, probably a cannon /
portal / ladder trip in the game). (3) The planner counts the goal's HEIGHT now (a goal on a cliff top used to be "reached" at the
cliff's foot, because `Movement.distance` is horizontal only), and a planned walk only counts as arrived within 25 studs in
height. (4) `Game/WalkPath.lua` keeps a cell memo, a floor-height memo and a tops memo across plans (reset when the Gates'
CanCollide states change or past 160000 entries), shortcuts the chain by bisection, nudges edge nodes inward; cold plan of the
600-stud Cactus trip 3.5 s -> 1.3 s (sliced work), nearby starts reuse the cells. (5) `Features/Misc/NavWarmup.lua`: 25 s after
start (and 6 s after field / movement settings change) plans hive <-> field1..3 in the background (read-only, sliced). Live
results (character walked, jump power 77, walk speed 33): Walk OK both ways hive <-> Mushroom, Sunflower, Dandelion, Rose,
Clover, Spider, Cactus, Blue Flower, Pumpkin, Pine Tree, Bamboo, Strawberry, Wealth Clock; fallback Tween OK (first real flights
of `Route.lua`, 'around'/'over' routes of 400-800 studs, arrived at remaining 0) for Pineapple, Stump, Pepper, Mountain Top and
back. NOT tested: through the full Atlas X (UI, Runner jobs, NavWarmup), at the owner's low FPS, the kick question.

Changed 2026-12-15 (cannon): Walk uses the Red Cannon. Facts read live: `workspace.Toys["Red Cannon"]` (Platform at (-240,14,345), needs
25 discovered bees, Cooldown 5, Force 515) has a ClientEffect that puts the character at the barrel Mount (-233,28,331) and
sets AssemblyLinearVelocity = unit(ShootAt - Mount) * Force: it lands in Mountain Top Field at about (75,175,-191) after ~2.5 s
(apex y 250). The toy is used by walking onto its Platform and pressing the Activate key (E, `Input.pressActivateButton`).
No fall damage in the game, so every cliff is a way down (`WalkPath.DROP_MAX` 220, small cost per stud). Glider (the owner has
EquippedParachute = "Glider": Speed 70, Float -24): in the air, TWO jump presses (the Controls script needs the second JumpRequest
while in Freefall) open it (a `Glider` child appears); the character then flies along its look direction (MoveTo turns it) at 74
studs/s losing 24 studs/s. Cannon + glider aimed at Pepper Patch from the apex landed at (-344,46,354), ~215 studs short and 77
studs below the field. Other landings (ballistic simulation): Blue Cannon (-274,79,29) -> (574,1,314), Yellow Cannon (256,118,-16)
-> (-295,16,412); Red Portal (-357,17,187) -> (315,141,20), Blue Portal (325,1,112) -> (-282,38,380).
Code: `WalkPath.plan` gets `options.transports` ({name, from, to, cost}); walking is searched first, and only when it finds nothing
a second search may take a transport edge (corridor = start->goal plus start->launch spot plus landing->goal). `toSteps` makes a
step { position = launch spot, transport = name, landing = to }; `Movement.walkTo` walks there, `useTransport` presses E, presses
Space at 0.9 s like Atlas and waits for a landing within 45 studs, then the walk goes on from where it landed (the next steps were
planned from the landing). The cannon is only offered with 25+ bees (or when the bee count is unknown) and when the toy exists.
Live (owner's account, harness): hive -> Pineapple Patch via the cannon (993 studs, 16 s, arrived) and back on foot down from Level 3
(803 studs, 22 s); hive -> Mountain Top via the cannon 9 s. STILL falls back to Tween (works): Pepper Patch and Stump Field. Pepper
Patch is a plateau at y=120 above terraces (14/20/23/37/40 -> 47 -> 68 -> 78-87 -> 95 -> 108 -> 120) whose steps are 20-33 studs,
more than the 16-stud jump and not connected by ramps the planner accepts; the glide from the cannon lands on the y=46 terrace and the
planner finds no path onward from there either. How a player walks up is not known yet (ask the owner).

Changed 2026-12-15 (Pepper climb): the owner walked and jumped from Hive1 (the hive slot nearest the Noob Bear; the game's Hive1 is at
x=-3, Hive6 at x=-187 nearest the Red Cannon, while the owner calls the Red-Cannon-side slot "1") to Pepper Patch by hand while a
temporary recorder (executor workspace `AtlasX_Dev/recording.json`, samples every 0.1 s with state, floor part, jump keys and E
presses; stopped and destroyed after use) logged it. Route (22 s): west along the hive row to its end, jump onto
BlackBearCave.Wedge, up and along the BlackBearCave roof (y 17), ten jumps up Map.Ground.StrongHill, onto Toys.35BeeGate.Platform
(y 55; needs 35 bees), Map.Ground.35Zone (CoconutGround1, UnderSpiritBear), past NPCs.Spirit Bear, into Pepper Patch at
(-443,123,518). Rises per jump 5-17.5 studs; jump power 77 (formula 15.4) really clears 17.5 (apex 17.4 above the take-off, a
running jump and the humanoid's step-up), so `WalkPath.jumpHeight` is now `h * 1.15 + 0.8`. The route is data in
`Game/RecordedRoutes.lua` (steps with jump / landing); `Movement.transports()` offers it (and the Red Cannon) to `WalkPath.plan` as an
edge used only when walking alone finds nothing, entry (-197,5.9,330) to exit (-443,123,518), needs 35+ bees (or unknown count).
`toSteps` expands it into plain walk / jump steps tagged `route` and `routeIndex`; if a leg of a recorded route stalls, the walker
starts the route over from its first step (2 retries) before the usual replan. Live (harness, character walked): hive -> Pepper
Patch on foot with 10 jumps 5 times (17-25 s; two runs needed one restart at step 3, the wedge landing), Pepper -> hive on foot
(walking down, 11.4 s) every time. Other recorded routes can be added to `RecordedRoutes.list` the same way (Stump Field is the
other field still using the Tween fallback).

Changed 2026-12-15 (Route Recorder): `Research/BSS/tools/RouteRecorder.lua` (a tool for the owner, not part of Atlas X; the owner
runs it by loadstring while walking by hand). Draggable window: name box, REC / PAUSE (one button), UNDO PIECE, CLOSE ROUTE, NEW
ROUTE, COPY LUA, COPY JSON, "-" minimizes. A route is recorded in pieces (REC ... PAUSE, repeat). Samples every 0.1 s (kept when
moved 0.6 studs or each second) with state, floor part, normal, glider; events for jump key, state changes and the E key. CLOSE
turns the pieces into steps: take-off is paired with the next Landed (< 3 s) as `step(x, y, z, {landing})`, walk runs are
simplified (Douglas-Peucker 1.2 studs), duplicates within 0.6 studs dropped, gaps over 8 studs between pieces are listed as
WARNING lines. COPY LUA puts a ready `{ name, minBees, steps }` entry for `Game/RecordedRoutes.lua` on the clipboard and in
`AtlasX_Recordings/<name>-<time>.lua` (executor workspace); COPY JSON saves every sample and event (`.json`). API:
`getgenv().AXRecorder` (startPiece, pausePiece, undoPiece, closeRoute, newRoute, exportLua, exportJson, copyLua, copyJson,
stop). It keeps the character awake (Idled + a nudge every 240 s). Checked live (Delta): loaded by commit hash, two pieces
recorded with a walk and a jump, closed, Lua / JSON exported and written to the folder, every button clicked, stop() removes
the window; test files deleted. NOT checked: a long hand-walked route with many jumps (the owner is going to record those).
Sim experiment (not in the repo): a layered height map sampled at 2 studs and a jump simulator + A* designed a Pepper route of
436 studs (hand route 497) but it got stuck at 2 steps live (thin geometry, air control); the hand-recorded route stays the
reliable macro. Branch `claude/adoring-knuth-50p794` holds planner experiments (jump physics, GetPartsInPart body check, recorded
routes tried before the Tween fallback) that are NOT in `main`.

Changed 2026-12-15 (new Pepper route): the owner recorded the Pepper climb again with the Route Recorder (4 pieces) and it replaces
the first hand recording in `Game/RecordedRoutes.lua` ("Pepper climb"): 24 steps, 8 jumps, 472 studs (old: 10 jumps, 497 studs), from
the hive spawn (-186.6, 5.9, 332) to (-496.9, 123.2, 527.5) in Pepper Patch. It goes up Strong Hill beside the 35 Bee Gate (door at
x -399..-358, z 391..397; the route stays at x -340..-325 there) instead of over the gate platform; minBees stays 35 (not known to be
lower: it was recorded with 50 bees). Live (harness: Movement + deps by commit ffdbc46, only this route offered, Walk mode): hive <->
Pepper Patch three times each, all `[Walk OK]`, hive -> Pepper 19.9 / 16.4 / 16.2 s with 8 jumps and no stuck / restart line (the old
route needed a restart in 2 of 5 runs), Pepper -> hive 11.5-11.7 s on foot. Not tested: through the full Atlas X, below 35 bees,
other hive slots.

Changed 2026-12-15 (Red Cannon glide): the cannon trip opens the glider at the top of the throw and glides to the goal
(`Game/Glide.lua`, used by `Movement.useTransport`/`transports`). Read from the game's Controls script: jump pressed twice in the air
(0.2 s of Freefall, presses 0.15 s apart) opens the Glider = a BodyVelocity "SteeringVelocity" set every 0.1 s to (look.X*Speed,
Float, look.Z*Speed): 70 studs/s across, 24 down, steered by facing (the module turns the root CFrame); landing closes it. The
throw (216, 293, -364 studs/s at the barrel (-233, 28, 331)) is slowed on the way, so its top is NOT the ballistic one: measured
(14, 250, -85) 1.65 s after the shot (`Glide.CANNON_APEX`). Fields are 200-500 studs from the top, which is nearer than the slope
needs (250 high), so the flight takes a bend: waypoint W on the ellipse |AW| + |WT| = drop * 70/24 (12 angles tried, first clear one
wins), each leg checked with a Blockcast of a 6x8x6 box (a first version sampled the ground by rays every 20 studs and flew into a
statue/sign once: 144 studs short at Pineapple). The first jump press goes out when the throw's upward speed drops below 70, the
glider opens (`Glide.fly`) below 8. Fields beyond the glide reach (Pepper Patch, Coconut, Ant) keep the Mountain Top landing; Pepper
still uses the recorded route. Without a glider equipped the old behaviour stays (Space at 0.9 s, landing at Mountain Top).
Live (harness: modules by commit hash, WalkSpeed 80 for speed, character really flew): 15 flights from the cannon, all landed within
10 studs of the field centre (Pineapple, Cactus, Pumpkin, Pine Tree, Mushroom, Sunflower, Dandelion, Blue Flower, Bamboo, Clover,
Spider, Strawberry, Rose, Stump, Mountain Top), 3-10 s in the air; through `Movement.to` (Walk) hive -> Stump Field 14 s and hive ->
Pineapple Patch 16.5 s, both `[Walk OK]` with "Glide: landed 0/4 studs from the goal". Not tested: through the full Atlas X,
without a glider, below 25 bees, with another glider (its Speed / Float are read from the game's Parachutes data).

Changed 2026-12-15 (Pepper timing + glide downhill): a Heartbeat tracer over the hive -> Pepper walk showed where the 20.0 s went
(ideal 472 studs / 33.35 = 14.2 s): 3.7 s standing at the start (the cold plan: WalkPath tried the walking-only search, which
uses its whole budget on Pepper's plateau, before the recorded route; now `WalkPath.plan` goes straight to the transports when a
recorded route starts within 150 studs of the start and ends within 100 of the goal) and 2.2 s on the ledge at (-325, 67, 414): the
first jump of a chained pair landed while `jumpTo` had already returned (horizontally near the landing, still in the air), so the next
`Jump = true` was lost in mid-air until the stuck handler jumped at 0.8 s. `jumpTo` now waits for the ground (`waitGrounded`, FloorMaterial)
and asks for the jump again for 0.6 s until the humanoid leaves the ground. Live (harness, 33.35 walk speed): hive -> Pepper 13.7 / 13.8 /
13.9 s (was 16-20 s), no stuck line. Straight shortcuts between the recorded steps were checked (`WalkPath.straightOk`): none; the route is
already tight.
Glide Downhill (`Game/Glide.lua` `shortcuts` / `descend`, setting `vars.walkglide`, Config > Movement > Glide Downhill, default on): the
planned walk is cut into nodes (start, steps, a point every 30 studs); a glide edge joins a higher node to a lower one when the lower is
within the reach (distance <= drop * 70/24 * 0.97), the Blockcast-checked flight is clear (`Glide.plan`, bent when too high) and it saves
>= 1.5 s (flight time = drop/24 + 1 s to jump and open); the fastest chain by DP wins; steps become `{ glide = { goal } }` + a plain step at
the landing; a glide that fails replans on foot. Needs a glider equipped; at most 24 flights are checked per walk, time-sliced, results memoised
10 min. Estimates over all fields (hive <-> field, owner's map): worth it only on long drops: Mountain Top -> hive 12.6 s (829-stud walk),
Pine Tree -> hive 4.3 s, Clover 1.9 s, Pineapple 1.8 s; hills block the rest (Pepper -> hive: StrongHill / 35 Zone sit above the glide line, only
short flights are clear and they save < 1.5 s). Live: Mountain Top -> hive 12.7 s (glide 9.1 s, landed 1 stud from the goal; the walk would be
829 studs), Pine Tree -> hive 15.6 s with 3.2 s of glide ("about 4 s faster, planned in 22 ms"), Clover -> hive 11.0 s ("2 s faster"). Not tested:
through the full Atlas X, without a glider, the failure path (glider not opening).

Changed 2026-12-15 (ChatGPT brief): `Research/BSS/chatgpt.md` was rewritten (the old Walk-pathfinding brief is in git history). Part A is a step-by-step
setup of a live link between ChatGPT and the owner's game on the owner's Ubuntu VPS (an MCP server bound to 127.0.0.1 behind a Caddy
reverse proxy with TLS and a secret path, ufw, a systemd unit, the Lua side connecting out over wss); Part B is the working brief for Atlas X
(rules, movement stack, measured facts, build, how to test live, open work). Offline only: nothing in Part A was run; the MCP server project
named there could not be read (its GitHub address returned 404 and lobehub.com is outside this session's network), so its transports,
connect URL and install steps are left for ChatGPT to read first (A.3). Checked live: Delta 1.0.750.2046 has WebSocket.connect and request.

Changed 2026-12-15 (Coconut Crab options, Ant Field, baked routes) - OFFLINE ONLY, the Roblox client was disconnected: compiled, linted, and the
logic tested with stub modules in a Luau interpreter; NOTHING of this was seen in the game yet.
- Ant Field is not a farm field: `Fields.NOT_FARMABLE`, `Fields.farmable(name)`; left out of `Fields.names()` (every field dropdown), ignored by Autofarm
  field slots, Badges and Quest farming. Quests > Quest Settings > Farm Ants (`autoquest.ants`, replaces the " !" placeholder; Atlas key, in AtlasFormat SAME):
  a quest task with Zone "Ant Field" (15+ bees) is answered by `Features/Quests/AntChallenge.lua` (Runner job, priority 66): Tween to `workspace.Toys["Ant Challenge"]`
  Platform (the spot where the game asks for the ant pass), stay 6 s, come again after 5 min while the task is open. The challenge is not played. With the
  switch off a task for the Ant Field is skipped.
- Farming > Farming, under Field: a tree (`UI/Branch.lua`: indented rows, branch lines) with Kill Coconut Crab (`combat.killcrab`, the same flag as Combat >
  Coconut Crab) and Fallback Field (`autofarm.crabfallback`, "Auto" = best white field the bees allow, never the Coconut Field). The branch shows while a farm
  field (Field 1, and 2/3 when rotating) is the Coconut Field; otherwise one grey line says it will appear. Built inside a pcall (an error only logs a warning).
  `Features/Farming/CoconutCrab.lua`: every 2 s, when Autofarm would farm the Coconut Field (`Autofarm.chosenField("crab")`), Kill Coconut Crab is off and the
  crab is up (`Bosses.isUp`), FarmState override "crab" (priority 30) sends Autofarm to the fallback until the crab is gone; never starts farming by itself.
  `FarmState.override(exceptSource)` is new. Logic checked with stubs (8 cases). The tree's look, the switch showing/hiding and the crab trip: NOT seen.
- Baked routes: `Game/BakedRoutes.lua` (empty list + `find(start, goal, bees)`, 10 stub tests pass), used first by `Movement.walkTo` (setting `vars.walkbaked`,
  Config > Movement > Use Baked Routes; a baked route has no planning, no glide shortcuts; a stuck step still replans). `Movement.transportsFor(target)` is exported.
  `Research/BSS/tools/BakeRoutes.lua` (executor script, uses the test loader getgenv().AXG) writes the entries for every field both ways to AtlasX_Recordings/baked-routes.lua
  and the clipboard. TO DO in the game: run it, paste the text into BakedRoutes.list, walk every route once, keep the ones that arrive.

Changed 2026-12-15 (Coconut Crab kill method, tested live through the full Atlas X): the owner pointed at Atlas's crab kill: an invisible platform
above the field the crab cannot reach, the character stands on it. Read in Atlas: the setting `crabmethod` (original.lua.txt line 2573: "Tween kill method
requires tween movement"; INTEGRATION-MAP `atlasSetCoconutCrabMethod`) and the invisible platforms of its other boss fights (an Anchored, CanCollide,
Transparency 1 Part in runtimeFlags.platform); the crab's own platform code is protected, so the numbers are Atlas X's own, measured:
- The crab (Lvl 12, 250000 hp) is a monster spawned by `workspace.MonsterSpawners.CoconutCrab` (Territory = CoconutTerritory, TerritoryDespawn =
  CoconutTerritoryDespawn, Zone = Coconut Field). It only spawns for a player INSIDE `workspace.Territories.CoconutTerritory` (a box 120 x 53 x 89 at
  (-257, 90, 468): top = field surface + 47.5). Standing 48 studs above the field (above the box) spawned nothing. The timer label is hidden while the
  crab is "up" (= may spawn); it is only a model while someone is inside, and it goes back to full hp when everyone has left (or died).
- On the ground the crab took 80 hp in 10 s and killed the character twice. On a platform 38 studs above the surface (character 3.5 above its top,
  inside the box) the crab spawned, the character stayed at 100 hp for 2.5+ minutes and the bees took ~750 hp/s off it (about 5.5 minutes for all of it).
Atlas X: Combat > Coconut Crab > Kill Method and a row in the Farming tree (`combat.crabmethod`, Tween (default) or Walk (the old fight on the field)).
`BossKiller.fightOnPlatform`: Part 40x1x40 (PLATFORM_HEIGHT 38, clamped under the territory's top - TERRITORY_MARGIN 4), TaskManager entry "bossplatform"
(destroyed after the fight and on unload), Tween to the field's ground under it, Tween up onto it, stay (flies back when it drifts); a fight that cannot
start or ends with the crab up makes the next one on foot. Live: `[Tween OK] reached Coconut Crab platform` twice, "standing on the platform", hp 100 all
the way. The fight was stopped by hand with the crab at 141k of 250k (the owner needs the crab for more tests); the character was lifted off by
a spare platform, flown out, and the crab despawned.
OPEN, seen 5 of 5 times: a Tween flight from the hive slot at (-3, 6, 331) to the Coconut Field is "sent back by the game" after 3.3-4 s: the root
jumps 217 studs to (-115, 6, 273) (hp 100, not a death; the planned routes were `around` 7 waypoints and, with a 16-stud barrier box tried in Route.lua and
reverted, `over` at y 123). From (-120, 330) the same trip arrived 4 of 4, and a straight flight from there to a point above the field arrived too. A route
that skirts the Map.Boundary wedge ((-105, 88, 416), 184x55x96) was suspected and did not explain it; the cause is not found. BossKiller therefore walks to
(-120, 6, 330) first when the character is within 200 studs of it (STAGING). Autofarm to the Coconut Field with Tween from the hive slot at x -3 will
hit the same send-back (and then the zone lock after 2 strikes); with the crab rule on, the fallback field is farmed instead.
Also seen live: the Farming tree (hint line while another field is chosen, the branch with its 3 rows when the Coconut Field is, ticks and stem line up,
the Fallback list opens inside it and leaves out the Coconut and Ant fields); the crab rule (Coconut Field chosen, Kill off, crab up: Autofarm went to Pumpkin
Patch, "Auto" for 50 bees, placed the sprinkler there; field back to Pepper Patch: the override was cleared). NOT seen: how it looks on screen.

Changed 2026-12-16 (Config tab, Atlas observed): the Config tab lost the toggles nobody should turn off: Avoid Obstacles (vars.tweenavoid), Walk
Pathfinding (vars.walkavoid), Walk Falls Back To Tween (vars.walkfallback) and Use Baked Routes (vars.walkbaked) are always on now (settings removed,
Movement / NavWarmup no longer read them); Glide Downhill stays. Not run in the game yet (compiled, linted).
Tween flights from the hive area into the Coconut Field go by the Red Cannon first (`Movement.hiveWaypoint`; the owner: the area over and inside the hives
cannot be crossed): hive slot -> cannon -> Coconut ground arrived 3 of 3 (3.0 s + 1.9 s); through the full Atlas X the crab fight logged "Tween: by the Red
Cannon first" and reached the platform.
ATLAS RUN, OBSERVED (the owner's recovered Atlas v3 loader run in the same client with killcrab + crabmethod Tween set in atlas/default.json and
Preset 1.json - backed up in AtlasX_Dev/backup2 and put back; Atlas X paused meanwhile): Atlas builds ONE invisible platform, Anchored, CanCollide,
Transparency 1, Size (120.3, 1, 84.3) = the Coconut FlowerZone's own size, at (-258, 106, 483) = zone (-254.5, 69, 469.5) + (-3.5, +37, +13.5), i.e. its
centre is 13 studs from the field centre towards the crab's lane (the crab walks along z ~495 at x -204..-261); the character stands on it (root y 109) and
moves around on it (x -258..-284, z 482..493). Its only remote traffic in 48 s: ToolCollect (91 calls, no arguments), no touch-interest calls. The crab
lost ~2.4-3.8k hp/s (rising with time) against ~750 hp/s with Atlas X's platform (zone centre, z 469, 26 studs from the crab's lane); the bees were as low
as ours (50-58 within 60 studs, 32-36 studs below) and the ability tokens ended on the ground there too (dy -30, 8-10 studs sideways) - so the tokens are
not brought up by the platform; what differs is how close to the crab the character is. Atlas also left and came back (the crab reset to full hp each
time) and gave the crab up after ~70 s of fighting, going on to farm. Hypothesis to test next: stand above the crab's lane (z ~490) and follow its x.
Heights measured for Atlas X's platform (zone y + H): crab damage to the character at H 14 (hp to 61) and 24 (to 63), none at 30, 38, 44; bees and tokens
stay at ground level at every height and for a 200 x 200 platform; the crab spawns while the root is inside the territory box (top 116.5).
Atlas X kick report 3 (2026-12-16 01:37, up 7156 s, 1 player, no shutdown notice): the farmer repeated "Walk stuck: flying to (-458, 125, 541) instead" every
5.4 s for 2+ minutes inside Pepper Patch (an unreachable target, retried for ever), plus the quest remotes (CompleteQuestFromPool / GiveQuestFromPool for
4 givers every ~18 s); cause of the kick still unknown.

Changed 2026-12-16 (stuck pattern points): kick report 3 showed the farmer flying (Tween, noclip) to the same unreachable pattern point every 5 s. In-field
hops (pattern points and token hops, `avoid = false`) no longer fall back to a Tween flight (`fallbackTween = false`); a pattern point whose Walk ends "stuck" is
skipped for 10 minutes (`unreachable` in Features/Farming/Autofarm.lua, log line "Autofarm: (x, z) could not be reached, skipped"). Compiled and linted; not run
in the game yet.

Changed 2026-12-16 (crab platform, retested live): the platform is the field's own size like Atlas's (120 x 84). Tested through the full Atlas X (hive slot x -3,
Red Cannon detour, platform, crab 250000 hp, hp 100 all the way; the fight was stopped by hand at 129k, the crab was not killed): the character walked along the platform to
stay right above the crab (horizontal distance 1) and the crab still lost only ~705-810 hp/s, same as standing in the field's middle (Atlas: 2.4-3.8k hp/s from 12 studs
off the crab's lane), so proximity is NOT the reason; the follow code was removed again (the character just holds the middle of the platform). Tokens: 23 ability
tokens pooled on the ground at one time, 33-36 studs below; moving one onto the character on the client snaps back and `firetouchinterest` does nothing (so a
"vacuum" is not possible, and Atlas made neither call); a quick trip down to the tokens cost 68 hp in ~1.5 s (the crab stands right under the platform) and picked nothing.
Still unknown why Atlas's fight is 3-4x faster (ideas not checked: boosters / items Atlas uses itself, its Preset's combat options (stingers, starsaw, babylove, craboil
were all false in the files), the account's buffs at that moment). Kick report 3 follow-up: the hop fix above is in; cause of the kick unknown.

Changed 2026-12-16 (Atlas crab fight, second look - THE CRAB WAS KILLED BY MISTAKE): I ran the recovered Atlas v3 loader again with killcrab + Tween set in its files (backed up in
AtlasX_Dev/backup3 and put back) and a hook on every remote call, polling too slowly (every ~12-25 s): Atlas killed the crab in 65 s while the owner had asked me not to kill it
(its timer now shows ~30 h to the next one; the next try has to stop the fight in the first 20 s). What the run showed: crab hp 250000 at 25 s, 229k at 35 s (2.3k/s from the very
start), 189k at 47 s, 114k at 60 s, 0 at 86 s: the rate rose from ~2.3k/s to 4-7k/s (with bursts of 10-12k/s at 56-57 s), smooth, not steady like Atlas X's ~750/s. Atlas stood at the
crab's lane (z 495, horizontal distance 1-4 from the crab, root y 109) on its field-sized platform and only called ToolCollect (361 calls, no arguments - the same as the game's own
LocalCollect.Run, so AutoDig is not the difference) through __namecall; it set WalkSpeed 73 at 8 s; used no item (PlayerActiveTimes unchanged: no Stinger / Oil / Glue / Gumdrops); the owner's
Demon Mask (+25% bee attack, +35% defense, +20% ability rate, "Demon Bee" abilities) was already worn when the run began (Atlas X: combat.demonmask off). LIMIT: only __namecall was hooked;
a VM that calls `remote.FireServer(remote, ...)` through a stored function would not show, so the next run needs hookfunction on RemoteEvent.FireServer / RemoteFunction.InvokeServer too.
Not yet checked (for the next crab): falling coconuts landing on the crab (Atlas stood on the lane; WarningDisk particles), ability tokens that spawn at the character, the bee
attack modifiers (ClientStatCache.Modifiers.BeeAttack / BeeAttackMultiplier / BeeAbilityRate) during the fight, the Demon Mask on/off with the same platform.
Atlas's crab code itself is `__untranslated("junk")` in pass5-named.lua (handler 106, state 6 after `killcrab`), so it cannot be read.

Changed 2026-12-16 (boss timer days): the game writes a timer over a day as d:hh:mm:ss ("Coconut Crab: 1:06:35:54"); `Bosses.secondsLeft` read only the last three groups, so the
crab showed 6 h. It now reads days too and `Bosses.formatSeconds` prints "1d 06h 35m 54s". Tested offline (8 cases, plain Luau); not yet seen on screen.

Changed 2026-12-16 (research, Atlas platforms): read in `pass5-named.lua` (handlers around lines 17427-17640, 18933-19070, 21740-21770): every Atlas
platform is a plain `Instance.new("Part")` (name "Part"), Anchored, CanCollide, Transparency 1, parented to workspace; none is a clone of a map part and none sits in
FlowerZones. Sizes/positions seen: boss platform (10,1,30) at (284.25,75,-61) rotated (135,0,0); Commando Chick (75,0,75)+(125,1,10) = (200,1,85) at (530,68,160)
(the CommandoChickTerrain box is centred (534.9,75.6,165.8), size 120x64x136; the ground ray there hits `BrownBearCorner.Commando Chick Walls.Part` at y 117); Stick Bug
(200,1,200); live Coconut Crab platform (120.3,1,84.3) at (-258,106,483). So Atlas does not fake a field or copy ground; the extra crab damage is not explained by the
platform part itself (ours matches). Boss timer days: live check through the harness (commit d20d10d): label "Coconut Crab: 1:06:21:57" reads "1d 06h 21m 41s".
Still open: why Atlas kills the crab 3-9x faster; needs an Atlas run on a boss that is up with remote hooks (not the crab, it is down ~30 h).

Changed 2026-12-16 (KICK LEAD: invalid quest remotes; fix in `Features/Quests/AutoQuest.lua`): the owner's server stats hold `TriedToExploitPoolQuest = true` (ClientStatCache:Get(); the game
also has a hidden "Cheater Flag" item, EggTypes). The kick text "Server error. Please rejoin." (Roblox error 267, a server `Player:Kick`) exists in no client script (1334 scripts/modules
decompiled and searched), so it comes from the server. Old Auto Quest fired CompleteQuestFromPool and GiveQuestFromPool with the BEAR NAME every 15 s for every selected bear, from anywhere
on the map and whatever the quest state. The game's own NPC script (PlayerGui.Camera.Controllers.NPC `updateMenu`) sends one remote per state and only at "Start"/"Finish": Repeat Quest ->
Give/CompleteQuestFromPool(event.QuestPool), Single Quest -> GiveQuest/CompleteQuest(event.Quest). Pool names differ from bear names: Brown Bear = "Brown Bear 2" ("Brown Bear" is the old
pool, 4 h cooldown), Polar Bear/Black Bear/Honey Bee/Riley Bee/Bucko Bee = same name, Spirit Bear/Panda Bear/Onett/Black Bear (now) are Single Quests with NO pool, so
GiveQuestFromPool("Spirit Bear") is a call for a pool that does not exist (RepeatQuests.GetPool -> nil). The state comes from ReplicatedStorage.NPCs (GetNextEventPhase(name, stats) ->
(eventIndex, phase), ResolveOverrideEvent(name), Get(name).Events[i]); each giver's platform is workspace.NPCs.<name>.Platform. New AutoQuest = Runner job "Quests" (priority 83):
reads the state with those functions, walks to the giver's platform, re-reads, sends the game's own remote and argument once, checks that the state changed, else the giver rests 60 s doubling
to 30 min. `AutoQuest.checkNow()` backs the "Check Once Now" button. Offline: 13 state cases (stub NPCs module). Live: only reads (`actionFor` equivalents); no quest remote was sent by the
new code. NOT proven that these calls caused the kicks: kick reports 1 and 2 (2026-12-14) had Auto Quest off (their remote lists held only Sprinkler Builder), the flag may be older or the
kick may have a second cause. Evidence for: the 2026-12-16 kick (game log "Server Kick Message: Server error. Please rejoin." at 03:53:36 local, 40 min after load, Auto Quest on, remote list
= only quest calls). IMPORTANT for reading old reports: Atlas X keeps running after the kick and the 4 s writer overwrote the record, so "up N s" in old reports is the time of the LAST
write (hours after the kick in this case), not the kick; `SessionLog` now freezes the record when the game shows a non-reconnect error and stores the error code and account marks
(`account`: stats named *exploit*/*cheat*). Owner's saved config: autoquest.enabled set to false (backup AtlasX/backups/Atlas X.before-questfix.json).

Changed 2026-12-16 (Quests tab): the "Check Every" slider and "Check Once Now" button are gone (owner: players should not be told about them); `autoquest.interval` is removed
from Defaults, AutoQuest looks at the givers every 15 s (`IDLE_CHECK`) and only while `autoquest.enabled` is on (that one switch stops every quest remote, per-giver switches do not matter then).
Compiled and rebuilt identically; not looked at on screen. The kick test build (655c78b) keeps running in the owner's client.

Changed 2026-12-16 (Priority Tokens + precise spin, cbade83 / a59cdce): Farm Settings > Priority Tokens is a multi-select (Modal, setting `autofarm.prioritytokens`, a set of names,
atlasx block; Atlas's own key holds token picture ids). `Game/TokenKinds.lua`: names -> picture ids of workspace.Collectibles tokens (a part named "C" with FrontDecal): items by ItemPackages.Icon
(Strawberry 1952740625, Blueberry 2028453802, Pineapple 1952796032, Sunflower Seed 1952682401, Treat 2028574353, Gumdrops 1838129169 ...), abilities from BeeAbilityDefs[name].Collectible ->
Collectibles.GetVisuals (read once, farm thread; BeeAbilityDefs returns a FUNCTION that builds the table), groups "All Ability Tokens" (Honey Gift left out: its picture is the honey token) and
"All Fruit & Treat Tokens". `Tokens.tier`: 2 urgent kind, 1 priority token, 0 other; `Tokens.nearest` takes the highest tier first, nearest within a tier. Checked live (read-only): 66 options,
42 ability ids, tiering of the live tokens (6 of 72 priority with fruit + abilities chosen). Not seen live: the farmer actually going for a chosen token over nearer ones.
PRECISE BUG (owner: "stops at the second precise target"): measured with a recorder on the owner's account (Pepper Patch, walk speed 70): the first two targets of a group were reached, the third
(spawns 0.2-0.3 s later, often 20-30 studs away) in ~24% of targets was not; the character stood at speed 0 for ~1 s. A debug build showed `moved arrived=false why=cancelled switched=true`
repeated hundreds of times in the same instant: collectTargets picked the far urgent target, the retarget check (`Tokens.nearest` without it, because it is marked visited) returned a NEARER plain
token and `otherDistance + RETARGET_GAIN < remaining` switched away, the target was unmarked, picked again, ... a zero-yield spin (at most 40 per pass) until the crosshair expired. Fix: switch
only to a higher tier, or the same tier and clearly nearer; plus a yield when nothing moved. After: 76 of 81 targets reached (94%) vs ~76%; the debug showed real moves, no spins. The same
loop could be a cause of the freezes noted on 2026-12-13 (zero-yield passes whenever an urgent target was far and plain tokens near). Remaining misses: targets 30-60 studs away at spawn.

Changed 2026-12-16 (KICK 5, Auto Quest OFF): frozen record (SessionLog now freezes at the kick): `code = Enum.ConnectionError.DisconnectLuaKick` (a server `Player:Kick`), message "Server error. Please
rejoin.", kicked 11:35:30 local = 73 s after that Atlas X load (11:34:17), Pepper Patch, 3 players, server age 14920 s, ping 74, version 625, `account = TriedToExploitPoolQuest=true`. Remotes: only
Sprinkler Builder at load (11:34:18). So the quest remotes are NOT the (only) cause. Settings on in this and every earlier kick report: vars.walkspeedenabled (walk speed 70 in this session; the
character really ran 70, peaks 89), autofarm.autodig, misc.antiafk, autofarm.farmprecise / convert.standInPrecise. Earlier sessions the same day ran 28+ min on the same settings, so the trigger is
not a fixed timer. Open theory (unproven): the server checks speed (or a flagged account is checked more strictly); next test: walk speed override off, then Auto Dig off.

Changed 2026-12-16 (kick test 6): main account reloaded at 11:46 local with the walk speed override OFF (speed 33.35; backup AtlasX/backups/Atlas X.before-walkspeedtest.json), Auto Quest off.
Owner report: an ALT runs walk speed 70 and flies fast with no kicks, so speed alone is not the trigger for an unflagged account; the main account is the one with TriedToExploitPoolQuest.
The server sets Humanoid.WalkSpeed itself (ReplicatedStorage.StatModifiers.PlayerMovespeed, a server-run module, base 20). The detector is server-only (ServerStorage/ServerScriptService are empty
from the client); no client script reports to it (174 remotes, none looks like a check). Next if the main is kicked again: a run with no Atlas X at all, to separate the account from the script.

Changed 2026-12-16 (field rotation removed): Farm Settings lost the Field 2 / Field 3 dropdowns and the Field Interval slider, Debug lost "Farm Multiple Fields" (owner: useless). Autofarm
now farms `autofarm.field1` (or a field another feature asks for via FarmState); the rotation code is gone. `autofarm.field2/field3/rotate/fieldinterval` stay in Defaults and AtlasFormat only so
config files keep Atlas's keys (unused). NavWarmup plans field 1 only. Compiled and rebuilt identically; not looked at on screen.

Changed 2026-12-16 (Convert Settings, all seven " !" items; NOT run in the game, owner asked to implement first and test later): from Atlas handlers 119-123 (pass5-named.lua
24515-25730, 25900-26380) and game data read live. `Features/Farming/Convert.lua`, keys in Defaults/AtlasFormat SAME (Atlas default.json values): convertHoney (true; off = only the hive
balloon), alwaysConvertBalloon (false), convert6xBubbleBloat (false), convertField (false), coconut (false), coconutAt (85), resetWhenConverting (false).
- Reset When Converting (owner: the bag is full, the player resets and goes back to the field): Atlas sets Humanoid.Health = 0 when more than 9 studs from the hive SpawnPos, waits for
  CharacterAdded; Atlas X does the same in `Convert.run` before the hive trip (`resetToHive`, waits up to 12 s for a new character, then walks the few studs), Autofarm returns to the field afterwards.
- Use Coconuts / Coconut At: the item "Coconut" (stats.Eggs.Coconut; the game: "Drops a huge Coconut into the field. Catch it to convert Pollen to Honey Tokens") via PlayerActivesCommand when the bag
  is at Coconut At, farming, 10 s between uses (Atlas remembers the last use); `Convert.coconutStep` is a TaskManager loop; `Autofarm.targetKinds` adds "coconuts" while it is on so the farmer
  catches it (Atlas handler near line 724 does the same). Owner has 500 coconuts.
- Always Convert Balloon / Convert At 6x Bubble Bloat: in the balloon step after honey: convert the balloon when it holds pollen and (always, or Bubble Bloat tile bar > 0.8, or the old
  threshold). Bubble Bloat = the buff tile in PlayerGui.ScreenGui.TileGrid whose Icon.Image has id 5144723635, the Bar frame's Size.Y.Scale is the fill (`Hive.bubbleBloatFill`); the buff's text is
  "x6 Blue Field Capacity, x6 Convert Rate At Hive".
- Convert In Field: best guess from handler 123 (the instant converter branch): with it on the instant converter is used where the player stands; off, toy converters (`workspace.Toys[name].Platform`,
  e.g. "Instant Converter") are walked to first (Atlas: within 20 studs; Atlas X: 12). The Micro-Converter item works anywhere. It has no effect without Instant Converter.
Offline: 9 stub cases (coconut rules, master switch). Compiled, rebuilt identically. The balloon threshold semantics were left as they were (Atlas compares balloon fill*60 <= convertHiveBalloonAt,
Atlas X converts when the balloon pollen is above it).

Changed 2026-12-16 (Anonymous Mode, Dynamic Walk Speed removed): Debug > Anonymous Mode (`misc.anonymous`, `Features/Misc/Anonymous.lua`) shows the OWN username and display name as "X" (other
players untouched) on every TextLabel under workspace.Honeycombs (hive slot `Display.Gui.Frame.OwnerName`), workspace.HivePlatforms (`Platform.Circle.SurfaceGui.TextLabel`), workspace.Leaderboards
and the leaderboard / scoreboard models in workspace.Toys; each label is watched (Text changed) so a refresh is masked again; the game's own text is kept and restored when the mode is turned
off; Roblox's player list (corner leaderboard) is hidden while on (StarterGui:SetCoreGuiEnabled PlayerList). Not paused by Stop Everything. Seen live: your name is in exactly two labels
(the hive OwnerName and the pad), the leaderboards did not list it. Config > Movement > "Dynamic Walk Speed" (a " !" placeholder) removed at the owner's request.

Changed 2026-12-16 (Combat: 4 small items + Kill Mondo Chick + Ant Challenge; NOT run in the game; Commando options and Stick Bug skipped on request): from Atlas handlers 33/112/128/129/305 and
game data read live.
- Stingers Whitelist / Auto Star Saw / Star Saw Whitelist (`Features/Combat/FightItems.lua`, Atlas combat.wlstingers / starsaw / wlstarsaw, sets keyed by fight name): the Star Saw is NOT an item, it
  is a player ability from the Star Amulet (PlayerAbilities["Star Saw"]: "Every 3rd Stinger you use is refunded and summons a Star Saw for 30s", hurts monsters, collects tokens, converts pollen), so both
  switches use the item "Stinger" (x1.5 bee attack 30 s; Atlas uses one at most every 29 s; Atlas X every 30 s). `FightItems.begin(name, maxSeconds)` is called by Hunter (Vicious Bee, Windy Bee, Mondo
  Chick), BossKiller (boss names), RoboChallenge ("Robo Party") and AntChallenge; Auto Star Saw also uses a Stinger while farming with a Star Aura buff tile up (`Hive.buffFill(iconId)`, icons from
  Buffs.Get("<name> Aura").Icon). Default wlstingers = Vicious Bee (the old behaviour), wlstarsaw empty; none ticked = none.
- Gifted Vicious Only (combat.giftedvicious): Hunter now also fights "Gifted Vicious Bee" (before, only plain "Vicious Bee" was found); with the switch the plain ones are skipped (Atlas handler 33 loops
  over "vicious" and "giftedvicious"). The Hunter job no longer has Flag combat.killvicious (its Ready decides, so Windy/Mondo work without it).
- Donate Vials (combat.donatevials): Runner job "Wind Shrine (Cloud Vials)" (priority 85): with 3+ Cloud Vials (stats.Eggs.CloudVial; the owner had 7) walks to NPCs["Wind Shrine"] and donates them all
  (WindShrineDonation is a RemoteFunction), every 5 minutes at most. Amount "all" is a guess (Atlas's amount was not readable).
- Kill Mondo Chick (combat.killmondochick, owner: "tween or walk to Mountain Top, then avoid the chick's attacks"): in Hunter as kind "Mondo": monster "Mondo Chick (Lvl 8)", 25+ bees (Atlas), circles at 14
  studs and jumps, up to 900 s (Atlas mondochicktime 15). Atlas's loot / prep options are not built. Attack avoidance is the same circling+jumping as the other hunts: untuned.
- Ant Challenge (`Features/Quests/AntChallenge.lua`; Atlas ant.enabled / ant.antpass): toy workspace.Toys["Ant Challenge"] (platform (91,30,545), cost 1 AntPass, cooldown 20 s, Busy BoolValue, not during an
  RBC round; arena = FlowerZones["Ant Field"] 128x50; monsters Ant, Flying Ant, Giant Ant, Army Ant, Fire Ant). Auto Ant Challenge: 20+ bees, an Ant Pass (stats.Eggs.AntPass; owner had 1), toy free ->
  Toys.activate, wait up to 8 s for the character to be inside the zone, then FarmState override "antchallenge" -> "Ant Field" (priority 60; `Fields.allowAnt(true)` lets Autofarm farm it), sprinkler
  forced in Autofarm.run for the Ant Field, `FarmState.setNoConvert` holds converting off (leaving ends it), MobAvoidance jumps, a watch loop ends it when Busy is false (after a 6 s grace), the
  character is out of the arena 10 s, or 10 min. Use Ant Pass: with no pass, tickets >= the dispenser's CostAmount and 20+ bees: Toys.activate("Ant Pass Dispenser") (it costs Tickets; Atlas's code looks
  at it when it has fewer than 10 passes), retried every 30 min. The quest visit (Farm Ants) is kept. NOT seen: how the arena is entered, how long it lasts, what ends it, what happens at the end.
Offline: 22 stub checks (Stinger rules, Ant conditions, Hunter selection). Compiled, rebuilt identically.

Changed 2026-12-16 (Ant Challenge, TESTED LIVE on the owner's account, 5 passes = 50 tickets; builds b052099 .. 423bd73): what the game does: Activate at the platform (Requirements: 1 AntPass, not during an
RBC round; ServerEffect: needs 20 bees, calls PollenTools.InstantConvert(player) FIRST - the bag is emptied/converted - then AntHillChallenge.Start) puts the character in the arena within ~2 s; the toy's
Busy is true while it runs; ants (Ant, Giant Ant, Fire Ant: NoAi, walk fixed lanes in from BOTH side walls, doors L1-3/R1-3 at z 574/593/612 stay open the whole time, ants seen at z 570/586/602; Flying Ant and
Army Ant have AI) come in growing numbers (5 -> 17 in 100 s); the boards from a past run read "Round: 30", "Round 30 Complete!", "Score: 153", "Time: 3:25", so the challenge is up to 30 rounds (~3.5 min) and
dying ends it. A hit takes ~25 HP, HP regenerates ~2 per 2 s. The Ant Pass Dispenser costs 10 Tickets for 1 pass (Requirements: Tickets, and fewer than the AntPass capacity).
Findings: (1) `Runner.shouldContinue(job)` asks the job's OWN Ready, so a job that spends its trigger item must stay ready while running (`starting`/`playing`); the first runs bailed out because the pass was
gone. (2) With Autofarm farming the arena (override "Ant Field") the character died at 24 s and 59 s ("sent back by the game" when Autofarm tried to leave); Mob Avoidance's jumping alone is not enough. (3) Atlas's
avoid list (ant 15, giant 25, open lanes 20) put the character at the arena edges (the ants' spawn) and it died at ~50 s; dropping the lane lines (doors are always open) and scoring the 28 studs next to the side
walls as dangerous gave ~105 s (round ~14) with HP 60-100 most of the time, then died as ants reached 17. The job now holds the character itself (a dodging loop every 0.1 s: safest point by ring sampling,
safe tokens only, sprinkler placed when safe), `FarmState` override and watch loop are gone. NOT solved: surviving later rounds. Ideas: weight radii by ant type (NoAi ants only hurt on their lane), predict lane
movement, stay between lanes (z ~578/594), spend Stingers/Star Saw (FightItems begins "Ant Challenge" - only if the whitelists include it).
The owner's config after the test: ant.enabled false, ant.antpass false. Atlas X was reloaded 5 times during the test, so the kick test's uptime restarted at 14:40 (precise still off).

Changed 2026-12-16 (lawnmowers; kick diagnostics): Ant Challenge now also avoids the lawnmowers (owner: "ants and lawnmowers"): children of workspace.Toys["Ant Challenge"].Obstacles (empty between
challenges; Atlas watches Obstacles.ChildRemoved with a task named "Lawnmower"); each is a danger zone of its size + 14 studs and a second one 0.7 s ahead along its velocity. NOT seen live and NOT tested (owner:
no test): the obstacle shapes/names are unknown. SessionLog now records `perf` (worst frame of the last 60 s, stalls >= 0.5 s with times, memory, Lua memory) and `serverMessages` (ServerMessage / ReceiveAlert /
ClientPrint events) and prints both in last-kick-<player>.txt, to see whether a kick follows a client freeze or a server message.
Kick research 2026-12-16 (nothing found that explains the kick): 732 client scripts decompile (none unreadable now), only LocalPoppablePlants / TradeGui / ClientStatCache loop with remotes and none is a heartbeat;
no anti-cheat string besides TeleportManager's kick; the server pushes ~100 ServerItemPackEvent, ~95 BeeAnimPlay, ~70 FlyingEntityMoveToPart events per second to the client while farming (normal load); a namecall
hook saw no FireServer from game scripts in 45 s (the hook may not see how they call). Confound in the precise-off test: that run used the build WITH the zero-yield spin fix (a59cdce); every kick report came from
builds without it and with precise on, so "precise" and "the spin freeze" cannot be told apart yet. Plan: Farm Precise Mark on now (build with the spin fix), Farm Precise (the effect hook) after ~1.5 h clean.

Changed 2026-12-16 (Wait Before Converting / Time To Wait; Home > Balance): the owner was right, they were the same thing. Atlas: `convert.waitBeforeConverting` is a SWITCH and `convert.timeToWait` its seconds
(handlers 120/121: with the switch on, nothing is converted until `os.clock() - lastfullbag >= timeToWait`; Atlas default false / 15). Atlas X had two sliders with two meanings (seconds to keep farming; seconds to
stay at the hive after the bag emptied). Now: a switch + one "Time To Wait" slider (0-60 s, default 15); the stay at the hive is gone. `Config.apply` migrates a saved number (before the merge, which drops a
number where the default is a boolean): old waitBeforeConverting N>0 -> switch on, timeToWait N; 0 -> off.
`Features/Home/Balance.lua` + Home tab section "Balance" (below Status): samples pollen and honey once a second for the last 300 s, split by Convert.isConverting; shows the verdict and lines (collecting
pollen/min while not converting, converting pollen/min, share of time at the hive, honey/min). "Balanced" normally; "Low conversion rate" when the bag keeps rising for 8 s while converting or when more than 40% of
the window is spent converting (one cycle: share at the hive = c / (c + v)); "Bag full" when the bag is full and nothing converts for 20 s; "Measuring ..." for the first 30 s. The 40% / 8 s / 20 s limits are
my choice. Offline: 5 stub scenarios (fast, slow, rising, full) and the migration; not looked at on screen, not run in the game.

Changed 2026-12-16 (toggle button icon themes, 6e74a87): owner: "different bees should have different icon themes" for the UI toggle button. `UI/IconThemes.lua`: Special > Appearance > Toggle Icon now lists "Atlas X"
and all 46 bee types as "<Bee> Bee" (BeeTypes.GetTypes keys: Baby ... Windy). Each icon has a theme read from the game (thumbnail = BeeTypes[bee].Thumbnail; ring / glow / face from the bee's own
BodyColor / FaceColor / ColorType3, the most vivid of the three is the accent; weak ones - black / white / grey bees - have an accent override in SIGNATURE) and a signature: Windy = wind streaks + fast ring + bob,
Precise = red crosshair "cross" sparks, Buoyant / Bubble = bubbles (hollow circles drifting up) + bob, Fire / Spicy / Rage / Demon / Crimson = embers rising + glow pulse, Frosty / Diamond = turning shards,
Ninja = turning stars, Shocked / Photon / Vector = quick bolt streaks (+ pulse), Baby / Music = tinted accent + bob; all other bees: round sparks in their colours. `Logo.createIcon` dresses the badge with the theme
(ring gradient, glow colour, face tint, ring speed, pulse and bob in the same Heartbeat connection as the ring; Lite Mode's `Logo.Still` stops them), `ClickBurst.release(holder, opened, theme)` builds the
rings and sparks (styles dot / streak / bubble / ember / diamond / cross), `Window:SetToggleIcon` keeps `ToggleTheme`. Roblox fonts may lack star / heart glyphs, so every spark is a Frame or an image, no text.
Checked live (harness, a temporary ScreenGui): 47 icons built without errors, every bee has a theme, 46 pictures preloaded in 0.5 s, a click makes 8-12 objects and all are gone after 1.4 s. NOT looked at
on screen (nobody has seen how the colours / effects look) and not loaded into the running Atlas X.

Changed 2026-12-16 (KICK 6: FARM PRECISE + the effect hook; hook-free Farm Precise built): kicked 17:23:13 local (DisconnectLuaKick), 20 min after Farm Precise + Precise Convert were switched ON at 17:03 (Precise Mark had
run 1 h 31 min clean before that, 15:31-17:02, and precise OFF 2 h 44 min clean, 11:46-14:30). The recorder: NO client stall (worst frame 0.15 s in the last minute, 3 stalls all session), memory 1.9 GB, server messages
only ordinary alerts, remotes only Sprinkler Builder every 20 min, status Farming Pepper Patch. So the zero-yield spin / freeze theory is REJECTED (the spin fix was in this build). What the game says about the
targets (shared modules): BeeAbilityDefs["Target Practice"]: "Running on a target activates it"; shots collect pollen; "If you are shot while standing on a target ... consumes your Flame Heat to instantly convert"
(Precise Convert); LocalFX.LocalTargetPracticeBeam only draws (the touch test there, isOnDisk: 4.25 studs, -5..+20 height, is for colours); the server decides activation. Nothing client-side looks like a check.
What Farm Precise adds on top of walking: (1) the hook `hookfunction(LocalFX.ClientRun)` (Game/Effects.lua; ~20 calls/s) installed for PreciseTargets, (2) chasing far targets in bursts at walk speed 70 (server
WalkSpeed 33.35), (3) near-perfect accuracy (94% of targets reached). Not told apart yet. First experiment (this commit): Farm Precise WITHOUT the hook - `PreciseTargets.setEnabled` now only for Precise Convert
(`convert.standInPrecise`, default now false), Farm Precise finds the targets as Crosshair parts in workspace.Particles (`Tokens.preciseOpen`: size >= 1 and colour near the game's idle brown (144,119,87) or
Precise-Mark violet (119,85,255); grey = another player's, green = touched, blue = purple). The colours are read from LocalTargetPracticeBeam and NOT yet verified live (the client was kicked: no crosshairs to
sample); if they are wrong the farmer ignores precise (no kick, no precise honey). SessionLog now records `precise = { hook, visits }` and prints it. If the hook-free run is also kicked: next candidates are the
chase pattern (limit distance / add human delays / skip some targets) and the speed (walk speed 70 vs 33).

Hook-free Farm Precise TESTED LIVE (2026-12-16 17:31, build 21d9da5, owner's main): Crosshair colours measured over 40 targets: new part grey (126,126,126) for the first frames, then idle brown (144,119,87) or
Precise-Mark violet (119,85,255), touched green (17,134,19), turned purple (90,61,255); `Tokens.preciseOpen` (brown / violet, size >= 1) is right. First minute with no effect hook: 34 of 39 targets reached (87%;
94% with the hook). Kick test 10 started 17:31 with Farm Precise + Precise Mark on, Precise Convert off, no hook (config file edited first so the hook is never installed; backup AtlasX/backups/Atlas X.before-hookfree.json).

Changed 2026-12-16 (toggle icons cut down): owner: too many bees, wants special ones only incl. Digital, no common / random bees. `UI/IconThemes.lua` BEES is now Digital, Windy, Precise, Buoyant, Spicy, Fuzzy,
Tadpole, Vector, Photon (+ the Atlas X badge) - Windy / the mythics / the event bees. New burst style "pixel" for Digital (small hard squares on a 6 px grid, green accent, flickering glow, ring 110/s). Tadpole = bubbles,
Fuzzy = soft round sparks + bob. A saved icon that is no longer listed goes back to "Atlas X" (Tabs/Special.lua). The earlier note about 46 bees describes the first version.

Changed 2026-12-16 (Balance over 3 seconds): owner: "calculate 3 seconds instead of a min since there can be sudden bursts". `Features/Home/Balance.lua`: the rates (collecting, converting, honey) are now the last
RATE_WINDOW = 3 samples (one per second), shown per SECOND ("Collecting: X pollen / s (last 3 s)"); a burst shows at once and is gone 3 s later. "Low conversion rate" now fires when the bag gained pollen over the last
3 s while converting the whole time (was 8 s); the other cause (more than 40% of the last 5 minutes converting) is a longer figure on purpose ("At the hive: N% of the last 5 min"). Verdict after 5 s of data (was 30).
Offline: 10 stub scenarios (burst in and out, falling / rising bag, one burst not flipping it, share, full bag); not looked at on screen.

KICK 7 (2026-12-16 17:59:48 local, 28 min after the 17:31 load; the hook-free test was CONTAMINATED): the record said `precise.hook = true` and status "Precise Convert: standing in a purple target": the saved config
had convert.standInPrecise = true and standInPreciseAt = 25 (the owner switched Precise Convert on in the menu; it was false when the build loaded - the live read right after the load said false). Precise Convert
installed the effect hook, so this kick is another kicked run WITH the hook; how long the hook-free Farm Precise ran before that is unknown. No client stall (worst frame 0.09 s, 0 stalls), 1098 targets walked to.
Consequence: Precise Convert is now hook-free too. `Tokens.preciseTurnedPurple` / `Tokens.purpleTargets`: a Crosshair part of yours whose colour is the game's purple (90,61,255) and size >= 1 (it shrinks away when the
bee shoots it); `Autofarm.standInPurple` walks to the nearest one and stays until it is shot or 4 s pass. `Autofarm.init` calls `PreciseTargets.setEnabled(false)`: Game/PreciseTargets and the Precise hook in
Game/Effects are no longer used for Precise (Effects is still hooked by Anti Lag > Hide Particles / Lite Mode's effect filter when those are on: both off in the owner's config). Evidence for the hook as the cause so far:
runs WITHOUT the hook: precise off 2 h 44 min, Precise Mark only 1 h 31 min (clean); runs WITH it: kicked after 73 s, 20 min, 28 min (+ the older reports). Not proven (a hook-free full run has not completed yet).

Hook-free Precise Convert TESTED LIVE (2026-12-16 19:09, build 437b623, owner's main, Farm Precise + Precise Mark + Precise Convert at 25% all ON): the record reads precise.hook = false; in the first 2 minutes 44 of
45 then 84 targets were seen, the farmer walked to 77, the status showed "Precise Convert: standing in a purple target", no stalls (worst frame 0.09 s). Kick test 11 started 19:09 (check-ins hourly).

KICK 8 (2026-12-16 19:29:31 local, 20 min after the 19:09 load of build 437b623): `precise.hook = false` (confirmed in the record), Farm Precise + Precise Mark + Precise Convert (25%) ON, walk speed override 70 ON,
no stall (worst frame 0.09 s, 0 stalls), 876 targets walked to, remotes only Sprinkler Builder, server messages ordinary. THE EFFECT HOOK IS NOT THE CAUSE. Kicked runs: 73 s, 20 min, 28 min, 20 min (all with Farm Precise on
and walk speed 70; the first three with the hook, this one without). Clean runs: precise off 2 h 44 min and Precise Mark only 1 h 31 min (both walk speed 70). Differences left: chasing the precise targets, Precise
Convert, and the speed at which that happens. The owner's alts run walk speed 70-80 with no kicks but have NO Precise bee. Hypothesis (unproven): the server checks how fast the player reaches a precise target against
its own WalkSpeed for the player (33.35 here; ReplicatedStorage.StatModifiers.PlayerMovespeed is a server-run module that sets Humanoid.WalkSpeed, base 20), or the reaction time / accuracy. Test 12: all precise ON with the
walk speed override OFF (speed 33.35). If clean for hours: speed is it, then cap the chase speed (and skip targets not reachable at the game's speed in the target's ~2.7 s life). If kicked: the chase pattern
itself (accuracy, reaction) is next.
Also fixed: `PlayerMods` put the walk speed back to 16 when the override was switched off; it now remembers the value the game wrote (`PlayerMods.gameWalkSpeed()`) and restores that.

Changed 2026-12-16 (Precise Speed Limit, built while kick test 12 runs; NOT deployed yet): owner: production is slow at the game's own speed (it cannot keep chains), asks the max speed that does not kick. Unknown: the server
does not tell; measured so far: precise off + override 70 clean 2 h 44 min; precise on + override 70 kicked 4 times (73 s, 20, 28, 20 min); precise on + NO override: running since 20:18 (test 12). The game's own walk speed is
NOT fixed: 33.35 at rest, 53.13 seen at 20:19 with Haste + Coconut Haste Surge (Haste+ is +200% for 30 s), so a legit speed above 70 happens. New: `vars.precisespeedbonus` (0-100 %, default 0, Config > Movement > "Precise Speed
Limit"): `PlayerMods.limited(value)` caps the override at (game speed) * (1 + bonus/100) while any of the player's Precise targets is up (`Tokens.preciseAround`: a Crosshair part, size >= 1, colour idle / mark / touched
/ purple) and for 2 s after; the override applies in full the rest of the time. The game's speed = the last WalkSpeed value the game wrote (tracked in PlayerMods; the override loop now runs every 0.1 s and only writes on
change). Plan: when test 12 has run ~1 h clean, turn the override back on at +0% (test 13); if clean 2 h, raise the bonus by 25 % steps; the first kick marks the line. If the check is about accuracy or reaction time and not
speed, no setting helps; the stepped test shows that too.

Kick test 12 RESULT + test 13 (2026-12-16): all precise ON, no hook, walk speed override OFF (the game's own speed 33-53, buffs) ran 58+ min CLEAN (20:18-21:16, 2409 targets walked to; the 4 kicks at override 70 came after 73 s /
20 / 28 / 20 min). Owner: "too slow ... cannot keep chains ... put it at walkspeed 60 maybe, then test". Test 13 started 21:16:43: build 42502e6, override ON at a flat 60, precise ON. NOTE: edited config keys that are not
Atlas keys (vars.precisespeedbonus) are read from the `atlasx` block of the file, not from `vars`, so a file edit of them is ignored: set them through the live Config (`AtlasX.Config.set`) instead; the limiter
was therefore at +0% for the first seconds and was set to 100 live (an effective flat 60; the cap is game speed * (1 + bonus/100)). Recorded Humanoid.WalkSpeed 47..60 during the first minute, velocity max 60.

Changed 2026-12-16 (Dynamic Walk Speed is back, now real): owner: "dynamic walkspeed is useful here, a multiplier up to 2x, readd it into the gui ... count base speed only, so it doesnt overspeed". The game's walk speed formula
(read live; `Game/Speed.lua`): speed = (20 + sum of Add) * product of Mul over ClientStatCache.Modifiers.PlayerMovespeed[*].Mods; the owner's mods: Bees Mul 1.15, Coconut Clogs Add 7, Supreme Ant Amulet Add 2 (all without Dur)
= 33.35 = the resting WalkSpeed to the digit; Haste is a Mul with Dur 20 and Combo stacks (value 2.0 at ten stacks); a mod with a Dur is a temporary buff. `Speed.base()` leaves temporary mods out, `Speed.current()` has them.
Config > Movement: switch "Dynamic Walk Speed" (`vars.dynamicwalkspeed`) + slider "Speed Multiplier" 1.0-2.0 step 0.05 (`vars.dynamicwalkspeedmult`, default 1.5, atlasx block). Dynamic target = max(base * multiplier, current):
the multiplier applies to the BASE only (never on top of Haste: 2x equals a full Haste), and it never goes below what the game gives at that moment. It replaces the fixed Walk Speed slider while on; both switches share one
loop in `PlayerMods` (every 0.1 s). The Precise Speed Limit still caps either mode while a Precise target is up. Offline: 4 stub cases (the owner's numbers). Not deployed to the running Atlas X (kick test 13 runs a flat 60).

KICK 9 (2026-12-16 21:22:19, 5 min 36 s after the 21:16:43 load; test 13): override ON at a flat 60, Farm Precise + Precise Mark + Precise Convert (25%) ON, no hook, no stall (worst frame 0.08 s), 225 targets walked
to, remotes only the sprinkler. Tally of precise-ON runs (all no hook except the first three): override 70 -> kicked after 73 s, 20 min, 28 min, 20 min; override 60 -> kicked after 5.6 min; override OFF (game speed 33-53)
-> 58+ min clean (test 12, 2409 targets). Precise OFF with override 70 -> 2 h 44 min clean; Precise Mark only with 70 -> 1 h 31 min clean. So: kicks happen when Precise targets are reached at a speed above the game's own;
whether the server looks at the instantaneous speed or at distance / time per target is NOT known. Two levers built, to tell them apart: (1) the Precise Speed Limit (PlayerMods.limited: the override is capped at the game's speed
+ bonus % while a Precise target is up; tests the instantaneous-speed idea), (2) "Pace Precise Targets" (`autofarm.precisepace`, Farm Settings; the owner's idea "keep 70 speed, control the time taken to pick precise targets"):
before running to a Precise target the farmer waits `distance/allowed - distance/running` s (allowed = game speed * (1 + bonus%)) so distance / time <= the game's speed even at 70 (tests the implied-speed idea).
`Game/PreciseLog.lua` records every Precise chase (distance, seconds, implied speed, top run speed, game speed at that moment) and SessionLog prints "Precise chases: N, fastest implied X, fastest run Y, Z above the game's speed" in
last-kick-<player>.txt: the next kick shows how fast the kicking chases were. `Tokens.preciseAge(part)` = seconds since a Crosshair part was first seen (about its age).

Kick test 14 STARTED 2026-12-16 21:30:45 (build 2ed687a, owner's main): override ON at 70, Precise Speed Limit +0% (config file edited first: `vars.walkspeed` is an Atlas key and is read from `vars`, `precisespeedbonus` is read from
`atlasx.vars`), Farm Precise + Mark + Convert 25% ON, no hook, pacing OFF, dynamic OFF. Verified live in the first minute: Humanoid.WalkSpeed 42-49 while a Precise target was up (the game's own speed then 43-49: Haste), up to 70
otherwise (top velocity 70); the chase log recorded 23 chases, implied 38-55 studs/s, 1 above the game's speed. If this stays clean (2 h) the kick is the speed at which Precise targets are reached; the owner keeps full speed for chains.

Kick test 15 STARTED 2026-12-16 21:41:09 (build 7ad4a96; replaced test 14 after ~10 min clean at the owner's request "reload my atlas x and config it to test", read as: his idea of keeping 70 and controlling the time per
Precise target): override ON at 70, Precise Speed Limit at 100 (= no cap on running speed), `autofarm.precisepace` ON (pacing now uses the game's own speed with no bonus; the earlier version read the limiter's percentage),
Farm Precise + Mark + Convert 25%, no hook. First minute: 35 chases, implied speeds 34-51 studs/s (the game's speed 38 at the time), top running speed 70, 8 chases above the game's speed by running speed but within it
by implied speed (pacing overshoots by up to ~30%: acceleration and a changing game speed; a safety factor of 0.8-0.9 is the next knob). Reading: clean = the server checks distance/time per target; kicked = it checks
the instantaneous speed (then use the limiter, test 14's config: precisespeedbonus 0, precisepace off).

Changed 2026-12-16: Home > Balance verdict (owner: it said "Balanced" although pollen came in faster than honey was
converted). Cause: while farming the Converting rate was 0 and the verdict only looked at the share of the last 5 minutes
spent at the hive, so the two rates were never compared. `Features/Home/Balance.lua` now keeps two rates, each over the last 3
samples: Collecting = pollen gained per second while Autofarm is in the field (Runner job "Autofarm" with status "Farming ..."
or "Precise Convert ...", bag not full, not converting) and Converting = pollen lost per second in seconds that really convert
(loss > 0 and the bag not emptied that second), with the honey made per second beside it. Each keeps its last value (30 min)
while the other phase runs, so both are on screen at all times, and the verdict is "Low conversion rate" when collecting >
converting (or the bag gained pollen over 3 s while converting), "Balanced" otherwise, "Bag full" as before, "Measuring ..."
until both rates exist (the first conversion). The 5-minute share at the hive stays as an information line. Checked offline only
(stubbed game modules, fake clock): collect 6000 vs convert 3000 -> Low, 2000 vs 6000 -> Balanced, a 3 s burst of 9000 flips
to Low and back; the bundle rebuilt identically and compiles. NOT run in the game.

Kick test 15 RESULT 2026-12-16: KICKED at 22:07:01 after 1552 s (25.9 min), "Server error. Please rejoin." (DisconnectLuaKick),
status "Precise Convert: standing in a purple target", Pepper Patch, ping 68, 5 players, server age 52811 s, no stalls, no
server message in the last 8 s. Override 70 uncapped + Pace Precise Targets: 40 chases in the last window, 39 of them with running
speed above the game's, fastest implied speed 79 studs/s (pacing overshoots), fastest measured velocity 75, last chases implied
45-73 studs/s with the game at 60-68 (Haste). Pacing at 70 did not stop the kick: with test 12 (game's own speed, clean 58+ min)
and test 13/15 the only common factor left is the character's real speed while Precise targets exist. Kick tally with precise on:
70 uncapped 73 s / 20 / 28 / 20 min, 60 flat 5.6 min, 70 + pacing 25.9 min; clean: no override 58+ min (2409 targets).
TEST 16 STARTED 22:13:28 local (build 6a7e9a0): override 70 outside Precise, Precise Speed Limit +0% (vars.precisespeedbonus 0 in the
atlasx block; running speed = the game's own speed while a Precise crosshair is around + 2 s), Pace Precise Targets OFF, Dynamic
Walk Speed off, Farm Precise + Mark + Precise Convert 25% on, no hook. Live check (50 s in Pepper Patch, sampler every 0.1 s, game speed
33-55 with Haste): with crosshairs up WalkSpeed was < 65 in 294 of 304 samples (10 samples = the switch-over tick when a crosshair
appears), the same time without crosshairs 94 of 189 samples at 70. Backup of the config before: AtlasX/backups/Atlas X.before-test16.json.
Next if kicked again: the speed is not the only factor (the account is flagged TriedToExploitPoolQuest=true) -> run with the override
off during precise farming (test 12 config). If clean 2 h: bisect the bonus (+10%, +20%) with 1 h each.

Auto Progression default route (owner question 2026-12-16): the engine follows Atlas's route format and handlers (60, 61, 91), but
the built-in route used when toys.route is empty (`Data.DefaultRoute`, 12 steps, Jar/Rake ... Honey Dipper, 35 bees) is Atlas X's own
early-game list written when Auto Progression was added, NOT Atlas's `u3.default` (that table sits in the protected part; handler 60
only exports `config.toys.route or u3.default`). The owner's 25-step routes came in through Import Route; the executor's atlas/
folder holds no route now (default.json and Preset 1.json have none).

Kick test 16 RESULT 2026-12-16: KICKED at 23:11:52 after 3504 s (58.4 min) with the speed cap (override 70 outside Precise,
Precise Speed Limit +0%, pacing off, no hook): "Server error. Please rejoin." (DisconnectLuaKick), status "Precise Convert: standing in
a purple target" (the status text may be stale: it stays until the next status), ping not recorded as unusual, no stalls (worst gap
0.104 s), 2439 Precise targets visited, last chases at the cap (top 49 = game 49, then 33 = 33), only 2 of the last 40 chases above
the game's speed, fastest measured velocity 72 over the session (the switch-over tick, or Haste), no server message in the last 50 s.
So running at the game's own speed while a Precise crosshair is up does NOT prevent the kick. Tally with precise on, time to kick:
70 uncapped 1.2 / 20 / 28 / 20 min, 60 flat 5.6, 70 + pacing 25.9, cap at game speed 58.4; no kick: no override 58 min (stopped by me,
2409 targets: about as long and as many targets as this run, so test 12 is NOT shown to be safer). Precise OFF with 70: 2 h 44 clean;
Precise Mark only: 1 h 31 clean. Reading: speed may lower the rate (the longest survival is the capped one) but is not the whole cause;
what the successful runs lack is Farm Precise (touching ~42 targets / min at a ~94% touch rate), and the account is flagged
(TriedToExploitPoolQuest=true). Ideas not yet tried: (1) Auto Rejoin (Debug > Auto Rejoin, misc.autorejoin, default off, never run live:
teleports to game.PlaceId 5 s after GuiService.ErrorMessageChanged; the autoexec reloads Atlas X) so a kick costs about 15-30 s;
(2) touch only part of the targets (a lower touch rate); (3) Precise Convert off while Farm Precise stays on (both kicked runs ended in
its standing status). No config was changed after this kick: the owner's file still holds the test 16 settings.

Changed 2026-12-17: Quests > Quest Settings > Goo Method (`autoquest.goomethod`, Atlas's own key, in AtlasFormat SAME; "Passive"
or "Gumdrops"; Atlas X default "Passive" so nothing is used up unless chosen, Atlas's default.json has "Gumdrops"). Owner's rule:
Gumdrops = drop Gumdrops when the quest needs goo; Passive = farm normally and rely on gummy gear / bees (Gummy Boots, Gummy Bee).
From Atlas (handlers 130 and the quest state machine): a Collect Goo task with method Gumdrops sets a "goo quest" flag, and the item
routine then uses "Gumdrops" while the farmer is in a field, at most every 2.5 s, through PlayerActivesCommand {Name = "Gumdrops"} (the
same remote as Remotes.useItem; Atlas first checks the item is in the inventory, stats.Eggs.Gumdrops). `Features/Quests/QuestFarming.lua`:
the plan of a Collect Goo task has `goo = true`; new loop `questfarming.gumdrops` (0.5 s, started with Farm Quests) calls
`QuestFarming.dropStep()`: method Gumdrops + goo plan + Runner job "Autofarm" + the character inside the plan's field (3 studs margin)
+ 2.5 s since the last drop + Eggs.Gumdrops > 0; the quests are read again right before a drop (`update()`) so a finished task
wastes none. No Gumdrops left -> one warning and passive farming. The Quests tab status line adds " - Gumdrops: N left" / " - passive".
Needs Farm Quests and Farm Goo. Checked offline only (stubbed game modules, fake clock): drops at 0 / 2.5 / 5 / 7.5 s, none when
Passive, outside the field, with another job running, with none left (one warning), for a pollen task, or after the task is done.
Read live (read-only): the owner has Eggs.Gumdrops = 6039 (the stat key is right). NOT run in the game: no Gumdrops was used and the
dropdown was not looked at. The running test build was not touched.

Changed 2026-12-17 (owner: "put me at walkspeed 70 no limiters"): the running build (11e8b60, loaded 11:13:57; the owner had switched
Pace Precise Targets on himself) was set live through Config: vars.precisespeedbonus 100, walkspeed 70 on, Dynamic Walk Speed off, Pace
left on (his own switch; "no limiters" read as the speed cap). Per-frame check (Heartbeat, 12 s): WalkSpeed 70 on 99% of frames (the
game's own writes only dip it for a frame; 0.3 changes/s). Code: `PlayerMods.limited` returns the override unchanged when
vars.precisespeedbonus is 100 (the slider's end = no limit; before, 100 still meant at most twice the game's speed = 66.7 at the base
33.35), tooltip says so. The live build still has the old clamp: with the game at 33.35 the cap is 66.7 until the next load. Kick record
before this: 4 of the 7 kicked runs had precise on with the override at 70 and no cap (73 s / 20 / 28 / 20 min); the owner chose this.

Changed 2026-12-17: Precise Refresh (Farm Settings, `autofarm.preciserefresh`, atlasx block, slider 0-60 s, default 30; owner: "it
lasts 60 s, put it to max 60, not by percentage"). Atlas's farm loop (handler 288, `u4.Precision`) reads the Precision buff's tile
when Farm Precise Mark is on: tile text "x10" and bar above 0.5 (a fixed value in the readable code, no slider found) -> a Precise
Mark target is left alone, else it is walked to to refresh the buff. New `Game/PreciseBuff.lua`: `skipMarks()` = Farm Precise Mark on
and the buff at x10 (>= 10) with MORE than the slider's seconds left (bar x 60 s); 60 = always farm (no read), 0 = only when the
buff is gone or below x10. Used in `Tokens.Providers`: the `precisemark` provider (Stations with the mark decal) returns nothing
while skipping, and the `precise` provider leaves out violet (Precise Mark) Crosshair parts; normal brown targets are still all
touched (Atlas applies the buff check only to Mark targets; the owner did not ask for more). Unreadable (no module, no tile, no
text) = marks farmed as before. `Hive.buffTile(iconId)` added (`buffFill` uses it). Read live (read-only, owner's account, game bridge):
`Buffs.Get("Precision").Icon` = rbxassetid://8172818074; its tile in PlayerGui.ScreenGui.TileGrid has a TextLabel "Text" = "x10" and a
"Bar" whose Size.Y.Scale fell steadily at -0.0167/s (32 samples, 0.972 -> 0.697 over 16.5 s): a full bar = 60.0 s. While farming
all the time the bar stayed between 0.70 and 1.0 (x10 in every sample). Offline: stubbed buff tile checks (48 s left / 24 s / exactly
30 s / x9 / no tile / no text / slider 60 / switch off; the reading is reused for 0.5 s). The new build was NOT loaded in the game
(the owner's test was running) and the walk to or past a mark was not watched.

Changed 2026-12-17 (owner: "put the precise thing to 20 seconds"; "if I turn on a feature it won't show the description, only when I
press the ? icon"; "add a console tab with a console and Atlas X action logs"). (1) Live, running build: vars.walkspeedenabled on,
walkspeed 70, Dynamic Walk Speed switched OFF (the owner had it on; it replaces the fixed speed, so 70 was not applied: WalkSpeed 50
= the game's, then 70.00 after) and its multiplier 1.5 kept, autofarm.preciserefresh 20 (the default in code stays 30). (2) Descriptions:
`Section:_register` no longer shows a tooltip on MouseEnter (a tap on a touch screen counts as hovering, so turning a switch on
popped the description up). New `UI/Controls/Info.lua`: a round "?" button (18 px, was a 14 px "i" on switches only) on every
control with a Tooltip: Switch (right edge), Slider (right of a shortened bar), Dropdown and Modal (inside the header, left of the
chevron; the text row is shorter), Textbox (right end, input moved left), Button (inside, extra right padding). Pressing it shows
the box (`Window:ShowTooltip(title, text, source)`), pressing the same "?" again hides it (`Window.TooltipSource`); the box still
vanishes after 4 s. Relies on a nested GuiButton taking the press so the switch / dropdown under it is not toggled: NOT checked on
screen. (3) Console tab (`Tabs/Console.lua`, last-but-one in `Tabs/Order.lua` with `Custom = true`, which Bootstrap now passes to
`ReserveTab`; the tab has no columns): bar with "Actions" / "Output" and "Copy" / "Clear". Actions = every Atlas X log line
(`UI/LogView.lua`, the Logger history + live) plus each change of `Runner.status()` as an "Action" line (digits ignored, repeats
dropped); Output = the game's console (`LogService:GetLogHistory()` last 150 when the view opens, then `MessageOut` live; the
connection exists only while the Output view and the tab are open). Clear on Actions also clears the Logger history (what the
floating Debug > Show Console shows); Clear on Output only hides older lines (its filter is the clear time). Compiled, linted and
bundled (identical rebuild); NOT loaded in the game.

Changed 2026-12-17 (owner: "it is still refreshing the precise buff when it is at ~50 s and the bag is not at the threshold for Precise
Convert"): Precise Refresh now covers EVERY Precise target, not only Precise Marks (my first version followed Atlas's mark-only check
and the owner meant the Farm Precise targets too). `PreciseBuff.skipMarks` became `PreciseBuff.skipTargets()`: Farm Precise or Farm
Precise Mark on, the Precision buff at x10 with more than the slider's seconds left, and Precise Convert not needing targets (it is on
and the bag is at `convert.standInPreciseAt` or fuller: touching is what turns a group purple for the bee's shot) -> `Tokens.Providers.precise`
(all open Crosshair parts) and `precisemark` return nothing. Slider 60 = always touch. The tooltip says so. Live before the change
(recorder on the running 65bcaf8 build, 13:13-13:15, bag 56-83%): the farmer stood in a purple target at 83% (Precise At 80, correct) and
the shot took the bag from 83% to 60% / 56% twice, and it touched targets at every bag level while the buff was ~50 s: the owner's
report. Offline: 12 stubbed cases (50 s left skip, 19 s touch, 21 s skip, bag 82% touch, bag 79% skip, Convert off skip, x9, no tile,
slider 60, marks only, both off). Not yet seen in the game with the real farmer.

Kick test 18 RESULT 2026-12-17: KICKED at 13:17:43 after 1642 s (27.4 min since the 12:50:20 load; override 70 with no limit from
12:53:24, so 24.3 min at 70) with Pace Precise Targets on, Precise Convert 80, Precise Refresh 20 (marks only in that build), status
"Precise Convert: standing in a purple target", ping 65, no stalls (worst gap 0.089 s), 1069 Precise targets walked, 40 chases with 39
above the game's speed (fastest implied 84 studs/s, game 49), no server message in the last 40 s. Uncapped 70 now has 8 kicks in about
140 min on record (one per ~17 min); capped / no override 1 in ~170 min. The Atlas X reload at 13:19 (build 7c90c5d: Precise Refresh for
all targets, "?" buttons, Console tab) ran in the already disconnected client (NetworkClient had no children), so that session file is
not a real run; it was only a build check: 107 "Info" buttons were created in the window, tabs Home .. Debug, Console, Special were
built, the Console tab has its ActionLog and OutputLog views, and the only warn line was the previous session's kick report.
Nothing about the pressing of a "?" or the Console views was seen on screen.

Changed 2026-12-17 (owner's kick theory and test): the owner thinks that TOUCHING TOO MANY Precise targets makes the server throw an
error and kick him, and that Precise Refresh 20 s (fewer touches) helps. His first run with it (13:27 on, "running fine") has no kick
yet. The numbers on record fit both ideas (kicks per hour of uncapped speed 70 vs capped, touch rate about 42/min in every run), so this
is not decided. His test: the farmer finishes the three targets of one Precise token before it goes for another. New setting
`autofarm.precisegroup` (atlasx block, default true, Farm Settings > Finish Precise Groups). `Game/Tokens.lua`: Crosshair parts are
grouped without any hook by when they were first seen (the newest group takes a part while it has fewer than 3 parts and its last
member was first seen at most 1.0 s earlier); `Tokens.lockGroup(part)` (called by `Autofarm.collectTargets` when it picks a precise
target) locks that group: the `precise` provider then offers only the group's members that can still be touched (also when Precise
Refresh would leave targets alone, since the first touch refreshes the buff), the lock ends when none is left or after 5 s (a target
lives ~3 s). Offline only (the real Tokens module with fake Crosshair parts and a fake clock: two groups, lock, touch, buff skip while
locked, expiry after 6 s, setting off, vanished members). Not loaded in the game: the owner said he will say when to reload. Grouping by
first-seen time can merge or split groups when two Precise bees spawn at nearly the same time; the effect hook (FEID) would be exact but is
not installed. The kick record's "targets walked" / uptime gives touches per minute to compare runs.

Kick test 19 RESULT 2026-12-17: the run that started 13:27:31 (build d3333bd: Precise Refresh 20 s on ALL Precise targets and marks,
Precise Convert at 80%, Pace on, walk speed 70 with NO limit, Farm Precise + Mark on) was still alive and clean at 15:18:47 = 1 h 51 min
(ended by the owner's reload at 15:19:05, 6691 s, no kick). 1321 targets walked = 11.8 per minute, against about 42 per minute in every
earlier run (-72%). Speed was not the reason it survived: fastest velocity 84, 29 of the last 40 chases above the game's speed, game speed
37-76 with Haste. Earlier runs with the same speed 70 and no limit were kicked after 1.2 / 5.6 / 15 / 20 / 20 / 26 / 28 / 24 min.
This supports the owner's theory (many Precise touches make the server fail / kick) over the speed theory; one clean run (6691 s) is
still a single sample (the capped run was also clean for 58 min once, and the no-override run for 119 min with auto quest on).
TEST 20 STARTED 15:19:05 (build 80d42f4): Precise Refresh 60 s (= every target touched again, about 42/min), Finish Precise Groups ON,
walk speed 70 with no limit, Pace on, Precise Convert 80. If this run is also clean for well over the old 17-28 min, the group rule
matters; if it is kicked in that range, the touch RATE (not finishing groups) is what counts, and Precise Refresh stays the answer.
Build check at load: 108 "?" buttons and the Console views exist.

Changed 2026-12-17 (owner: "set no delay per target, run it in my thing directly, still push"): Pace Precise Targets (the wait before
running to each Precise target) was switched OFF live on the running test-20 build at 15:23:52 (run up 285 s, 197 targets = 41/min), through
`AtlasX.Config.set("autofarm.precisepace", false)`: no code change and no reload. The default in `Defaults.lua` was already false, so there is
nothing else to push. From the owner: apply settings and fixes in the running game directly where possible (the bundle cannot swap a running
module; a code change still needs a reload) and push the same change to main. Test 20 therefore ran 4.8 min with pace on, then pace off.

Kick test 20 RESULT 2026-12-17: KICKED at 15:43:15 after 1449 s (24.2 min) with Finish Precise Groups ON, Precise Refresh 60 (every target
touched), speed 70 with no limit, pace on for 4.8 min and then off, Precise Convert 80; status "Farming Pepper Patch", no stalls (worst gap
0.127 s), 991 targets walked (41/min), the last 40 chases all above the game's speed (60-65 studs/s implied against 37-42), fastest velocity
75. So finishing groups does NOT prevent the kick: it came in the old range (1-28 min). Targets walked at the kicks of the high-rate runs
at speed 70: 991 (test 20), 1069 (test 18), 1110 (test 15), about 850 / 1170 / 850 (the 20 / 28 / 20 min runs), 225 (5.6 min run, speed 60);
the clean run of test 19 reached 1321 targets in 111 min at 11.8/min (Precise Refresh 20, pace on). Read: not a fixed count (1321 > 991) but
many touches in a short time, or the speed on top of them; the capped runs survived 2400+ targets (one kicked at 2439 / 2528, one clean at
2409). The only config that ran past 1 h at speed 70 without a cap: Precise Refresh 20. The owner's Atlas X was left as it was (no setting changed).

Precise bee facts read from the game 2026-12-17 (owner: "see if you can find anything about it or logic about it"; decompile works on the
Delta executor: `decompile(moduleScript)`, all 636 client scripts scanned). (1) NO client script sends a touch to the server: the only
users of the target code are `LocalFX.LocalTargetPracticeBeam` (visuals), `LocalFX.PrecisionPopUp`, `ParticleTools.MakeCrosshairDisk`, and
the definitions in `BeeAbilityDefs` / `BeeTypes`; the server decides a touch from the player's position. A target is a disk of radius 4.25
(vertical -5..+20 above it, `isOnDisk`), lives `Config.TargetPracticeBeamDur` = 2.5 s, and the client shoots it (`Precise Shot` effect) when
it is "Activated" and its age is >= 2.2 s. (2) `BeeAbilityDefs["Target Practice"]` (game text): the bee flies up and projects 3 targets,
running on one ACTIVATES it. When ALL 3 are activated: all ability tokens in the field are collected and ONE stack of Precision is granted
(+2% Super-Crit chance, Dur 60 s, MaxCombo 10, Buffs.Precision, icon 8172818074; a partial group gives no stack). After a few seconds every
activated target creates a Focus token and is shot: pollen = 2x the bee's attack (+10% per level) from 29 flowers (more with Flame Heat);
an unactivated target creates a Red Boost token. Standing on a target when it is shot collects all ability tokens and converts the bag
(Precise Convert). Gifted Precise: only the farthest target activated -> a Precise Mark (+7% crit / super-crit, 3 stacks). The ability:
UseCooldown 24 s, TryCooldown 6 s, Success 25%, its token (Collectibles "Target Practice") lasts 8 s. (3) The owner's hive has 13 Precise
bees, all level 15, none gifted: enough for about 14 groups (42 targets) a minute, which is the touch rate seen in every kicked run.
Each completed group = "collect all ability tokens in the field" + a Precision stack; each activated target = a Focus token + a shot
over 29 flowers: heavy server work that scales with the touch rate; whether one of those paths throws and kicks is NOT known (the server
code is not visible). (4) To hold x10 you only need ONE completed group per 60 s; Precise Refresh 40 means a group when the bar is at 40 s
or less, about one per 20 s. Finish Precise Groups matters for that: touching 2 of 3 gives no stack.
Kick test 21 STARTED 2026-12-17 16:11:17 (build d0473b4): Precise Refresh 40, group rule on, pace off, speed 70 with no limit, Precise
Convert 80. Owner: "I think it is just collecting too fast".

Kick test 21 RESULT 2026-12-17: KICKED at 17:19:19 after 4084 s (68.1 min) with Precise Refresh 40, group rule on, pace off, speed 70 with
no limit, Precise Convert 80: 1003 targets walked = 14.7 per minute, status "Farming Pepper Patch", ping 59, one 0.52 s stall at 16:16 and
nothing else, no server message in the last 10 s, the last chases implied 34-73 studs/s against the game's 33-53. Targets walked at the
kick, all at speed 70 with no limit: 991 (test 20, 41/min, 24 min), 1003 (test 21, 14.7/min, 68 min), 1069 (test 18), 1110 (test 15), about
850 / 1170 / 850 (the 20 / 28 / 20 min runs): the same ~1000 whatever the rate. The only run that passed it: test 19, 1321 targets in 111 min
(11.8/min, Refresh 20, pace on), clean when reloaded. Rolling-hour view: test 21 about 880 targets in its last hour, test 19 at most
about 710 in any hour, 41/min runs 2400 per hour pace; capped / no-override runs reached 2400-2500 in an hour (one clean, two kicked at 2439
and 2528). Working hypothesis: a limit of roughly 800-1000 touched targets per hour (or per visit to the server) when they are reached
fast; the capped runs counted less because they were slow. NOT proven (one clean run above the limit, the server code is not visible).
Where the touches come from at Refresh 40: about 3 groups = 9 per minute keep x10 (one complete group per 60 s is enough), the other
~6 per minute are Precise Convert: with Precise At 80 the bag sits near 80% (Precise shots cut it from 83% to ~58%), so targets are touched
all the time. Refresh 20 gave 11.8/min, Refresh 40 14.7/min: the slider has little effect while Precise Convert is on.
TEST 22 STARTED 17:30:40 (build 3876577): Precise Refresh 30, group rule on, pace off, speed 70 with no limit, Precise Convert 80.

Changed 2026-12-17 (owner: "add a Hive tab: check and customise the hive comp, all cells shown, missing ones red, choose bees, follow exact
positions or just keep the numbers, export / import, a budget so it buys RJ and builds the hive over time"). New, all offline-checked only
(the game bridge was disconnected, so nothing was run in Roblox and the tab was not seen on screen):
- `Game/HivePlan.lua` (no Roblox calls): `evaluate(cells, mode, planCells, planCounts)` colours each of the 50 slots (match green, missing red
  = no bee or, in Exact mode, not the planned bee, locked grey, surplus / free plain) and tallies owned / wanted / missing; `nextAction`
  gives hatch (a Basic egg into an empty cell the plan needs; all hatches come before any roll), roll (Royal Jelly on a cell until it holds
  an accepted bee) , done or blocked (with the reason); `snapshot`, `toData` / `fromData` (the export text `{v = 1, mode, cells, counts}`,
  every entry checked, cells outside 5 x 10, odd bee names and counts outside 0-50 skipped and counted). Protection: gifted bees are
  never replaced; bees of the rarity chosen in "Protect Bees From" or above are not (default Epic; an unknown event bee counts as Mythic).
  Counts mode rolls the weakest unplanned bee first. 42 offline checks.
- `Features/Hive/HiveBuilder.lua`: Runner job "Hive builder" (priority 79, no StuckWatch), flag `hive.autobuild`. Batches of up to 25
  steps, 1 s apart, then 25 s pause (done: 120 s, blocked: 180 s); goes to the hive when it is more than 12 studs away; Basic egg =
  `ConstructHiveCellFromEgg(x, y, "Basic", 1, false)`, Royal Jelly = the same call with "RoyalJelly" (what Atlas and the Bee Roller use);
  first switches the game's "are you sure" roll prompts off like the Bee Roller. Budget: `hive.rjbudget` = the most RJ it may use in total,
  `hive.rjused` the counter (Reset button), 0 = no rolling. `hive.buyrj` buys RJ only when `ItemPackages.GetCost("RoyalJelly", "Eggs")`
  lists a price payable with honey or items held; if the game does not sell it that way it says so and uses the RJ owned: the Royal Jelly
  price and category were NOT checked in the game (Atlas never buys it). `hive.buybasic` (default on) buys Basic eggs for honey. 15
  offline scenarios (hatch first, roll until the plan, budget stop, buy, not sold, protected bee, budget 0, counts mode, walk to the hive).
- `UI/HiveGrid.lua` (5 x 10 buttons, the bee's short name, * = gifted, white edge = selected) and `Tabs/Hive.lua` (after Planters in
  `Tabs/Order.lua`): Hive (grid, status, selected cell, plan progress, missing list), Plan (Plan Mode, Cell Bee for the selected cell, Use
  Current Hive As Plan, Clear Plan, Count For + Count + Set Count), Auto Build (switch, Royal Jelly Budget, owned / used, Buy Royal Jelly,
  Buy Basic Eggs, Protect Bees From, Reset Royal Jelly Used, status), Share (Export Plan to the clipboard or the box, Import Plan from the
  box). Settings (atlasx block): hive.planmode, plancells, plancounts, autobuild, rjbudget, rjused, buyrj, buybasic, protect.
  The bee pickers list the 35 bee types of `Data.BeesByRarity` (`Data.allBeeTypes`); imports accept any valid bee name.
  To check live next: the grid colours against the real hive, pressing cells, the Cell Bee dropdown sync, the import / export text, one
  hatch and one Royal Jelly roll through the builder, and whether the roll works from anywhere or needs the hive (the builder walks there).

Changed 2026-12-18 (owner: "the pattern does not have to be perfect unless they toggled it: instead of Precise Precise Precise Tadpole they can
roll the Tadpole on one cell and Precise on the rest, depending on what I selected"): the Hive tab's cell pattern is now followed cell by cell
ONLY with the new switch Follow Exact Positions (`hive.strict`, default off, in Hive > Plan; part of the export text as `strict`). The mode
"Exact Positions" is renamed "Cell Pattern" (`HivePlan.MODE_PATTERN`; `MODE_EXACT` stays as an alias; any planmode value other than "Bee Counts"
is read as the pattern). Without strict, `HivePlan.evaluate` / `nextAction` count the bees the pattern asks for and let the PATTERN'S OWN cells
hold them in any order: an exact match is kept first, any other pattern cell takes a bee that is still needed, an empty pattern cell is hatched
first, then the weakest wrong bee of the pattern is rolled (accepting any bee still needed, so a Tadpole that lands in cell 2 satisfies the
Tadpole and the rest take Precise). Cells the pattern does not mention are never hatched into or rolled. Protection is unchanged (gifted, and
the rarity chosen in Protect Bees From or above, are never replaced; with the default Epic a wrongly placed Mythic is left alone, so swapping
two Mythics under strict needs Protect Bees From = Nothing). Old exports without `strict` import as not strict. Offline: 61 plan checks and 20
builder scenarios (the example Precise x3 + Tadpole from four Basic bees, the same under strict, a swapped pair, a locked pattern cell, cells
outside the pattern untouched). Still not run in the game (the Superbia bridge needs the owner to sign in again).

Changed 2026-12-20 (owner: "build some own hive comps, google blue hives, red hives and all the hives' best comp; a button to start building one; a
list of the bees it needs with ?/? and green font + a progress bar when a bee type is done"): Hive tab > Comps. `Game/HiveComps.lua` holds 11 comps
(Blue: Endgame 24 Buoyant, Endgame Diamond Mix, Digital Hive, Hand Boosting, Mid Game; Red: Endgame, Mythic Starter; White: Vector Core, Vector And
Fuzzy; Mixed: One Of Each, Early Colour Cover), each `{ name, color, stage, basis, bees, manual, note, source }`. `bees` = what Auto Build can make
(counts become the Bee Counts plan), `manual` = event / quest bees that are listed and counted in the progress but never built (Digital, Photon,
Gummy, Tabby: their CellType names are the usual "<Name>Bee" and were not checked in the game). `basis`: "sourced" = counts as a guide gives them,
"own mix" = the guides name the bees but not the counts (Blue Mid Game, Mixed Early Colour Cover). Numbers found by web search on 2026-12-20 (the
pages themselves were blocked by the session's network allowlist, so these are search-result summaries): Blue endgame 24 Buoyant / 7 Tadpole / 1
Diamond (fan wiki + a progression guide; solo variant 21 / 10); BSS Meta endgame 16 Buoyant / 7 Tadpole / 10 Diamond; BSGH Digital hive 15 Buoyant /
7 Tadpole / 13 Diamond / 4 Music + 11 single bees; hand boosting 17 / 9 / 7; Red endgame (BSGH) 11 Precise / 12 Spicy / 11 Vector / 2 Tadpole / 2 Baby / 2
Riley + 10 single bees (all gifted); Red starter 11 / 11 / 9; White 18-19 Vector / 7 Precise / 4-5 Baby + Honey, Carpenter, Digital, Photon, or 15+ Vector
with 3 gifted Fuzzy; Mixed = one of each gifted bee except Rascal plus 5 spares (Tadpole / Precise / Buoyant), early mixed 3-4 Music, 3-4 Carpenter, 2-3
Baby. The sources disagree in places (Fuzzy on the main hive or on alts, Diamond counts) and some are low-quality SEO pages: the comps are a
starting point, not a verdict. Gifting is not done by Auto Build. `UI/CompList.lua`: a "Comp progress" bar and one bar per bee type with
"have/need"; a finished type turns its name, count and bar green (the bars are rebuilt only when the comp changes). Tab: Comp dropdown (`hive.comp`),
note, source line, the list, a status line, Start Building This Comp (sets `hive.planmode` = Bee Counts, `hive.plancounts` = the comp's buildable bees,
`hive.autobuild` = true; a Notify says to set a Royal Jelly Budget when it is 0) and Stop Building. Offline: the data (all names are bee types of
`Data.BeesByRarity`, totals <= 50, manual bees not buildable), the row and progress maths and `matches` (17 checks). The tab was NOT run in Roblox.

Changed 2026-12-20 (owner: "when players select a preset it does not auto start, it just loads it into the simulated hive comp, then they can edit
it or start on it"): choosing a comp in Hive > Comps only LOADS it: `loadComp` (the dropdown's Callback, so it runs on a user choice, never at start-up)
sets `hive.plancounts` to the comp's buildable bees and `hive.planmode` to Bee Counts, and PAUSES a running Auto Build (`hive.autobuild` off, said in
the notice) so nothing is rolled for a plan the player has not looked at; it never turns Auto Build on. The list under the dropdown now shows the
working plan (`hive.plancounts`, plus the chosen comp's event bees), so edits show at once; pressing a bar picks that bee in Plan > Count For and puts
its count in the Count slider (change it, press Set Count). Buttons: Start Building (needs counts; switches the mode to Bee Counts and Auto Build on),
Reset To Preset (loads the chosen comp again), Stop Building. The status line says Loaded: <comp>, Loaded from <comp>, edited, or Your own counts, plus
progress and Auto Build state. `hive.comp` now starts as "Choose a comp" (no comp loaded). Compiled and rebuilt only; not run in the game.

Changed 2026-12-22 (owner gave Atlas's default Auto Progression route as JSON: "make it into Atlas X"): `Data.DefaultRoute` is now that route
(8 steps: 8 codes; code 777 for group members; code ClubBean for members with 15 bees; Present steps (not run); Field: Dandelion, Bamboo,
Pineapple, Pine Tree; Event Bee: Tabby, Cobalt, Festive; Bees to 50; one Craft Purchase step of 53 items). It replaces Atlas X's own 12-step
list. To make it behave as Atlas's loop does (handler 91): a "Bees" step no longer blocks later steps (slots / eggs are bought alongside the
shopping), an event bee that cannot be paid for yet (honey or tickets) no longer blocks the route or counts as a failed try, "Group" codes are
redeemed only by members of group 3982592, and a codes step with "Bees" waits for that bee count without blocking. Not copied: Atlas appears to
skip the code "777" in its route (decompiled branch, not certain); Atlas X redeems it once. These changes also apply to imported routes.
Offline: the route passes Route.validate, all 53 items have a shop category; stubbed runs of the whole cycle (purchases and hive slots both
happen at 1 bee, group codes skipped for a non-member and redeemed for a member, unaffordable event bees block nothing). Not run with
Auto Progression on in the game.

Changed 2026-12-22 (owner: "make it super efficient, update codes, then farm this account to max"): (1) Auto Progression's bee step fills up
to 12 empty cells per pass and uses held Mythic / Diamond / Gold / Silver eggs before Basic ones (`fillCells`). (2) `progression.skipworse`
(default on): a route item that is no better than what is worn (same accessory slot and shop cost not higher; collector / sprinkler shop price
not higher) is not bought (`AutoProgression.isNoBetter`), e.g. no Backpack over a Canister. (3) Codes: Summer, Cubly, Buzz, Wink,
ThreeBeeVee, DiscordMillion, LatePresents, Marshmallow, WalmartToys, Luther, Dysentery, Jumpstart added to the default route's first step and
15MMembers, FOURtunate as group codes (from code lists that disagree; a dead code does nothing). (4) Auto Rejoin queues a reload of Atlas X
(`Env.queueOnTeleport`) before teleporting. Offline: simulation of the account's state (8 bees, a Gold egg, Canister worn). The second
account in use (BJDHC1, not the owner's main) got its own config "BJDHC1" (autoload) so the shared "Atlas X" config is not changed.

Changed 2026-12-22 (found live on BJDHC1: the client had lost the server, `GuiService:GetErrorCode()` = DisconnectConnectionLost, and Atlas X
carried on: InvokeServer never returned, and new codes were saved as redeemed although never sent): `Remotes.connected()` (NetworkClient has
children; seen 1 connected, 0 lost); Auto Progression does nothing and marks no code while disconnected; Auto Rejoin also acts when switched on
after the loss and retries 5 times. Quest farming skipped a bee-gated zone check (sent an 8-bee hive to Pineapple Patch): a task whose field
needs more bees is now passed over. Offline tests only so far.

Changed 2026-12-22 (seen live on BJDHC1: 11 bees in the hive, ClientStatCache still 8 after hatching through the remote; `GateManager.
UpdateGateColors` decides which gate doors are solid from that cache): `Remotes.event("ConstructHiveCellFromEgg", ...)` now applies the reply
(eggs left, success, honeycomb, discovered bees, egg uses) to ClientStatCache and recolours the gates, as the game's BeePopUp does; this covers
Auto Progression, the Hive builder, the egg hatcher and the bee roller. Offline test with a stub; the first live hatch with it is still to check.

Changed 2026-12-22 (owner: tabs running at once should update each other after ~20 s, applying only differences): `ConfigManager` keeps the
file text and the settings it holds as last seen. `Config.sync()` (every 15 s, and before every save) reads the current config, and when the text
changed applies only the settings that differ from what was last seen, telling only those listeners; so a tab's save no longer undoes another's
change. Per tab, never taken over: ui.folders, hive.rjused, sprouts.left (restarts when sprouts.amount changes). `Config.setLocal`
(Auto Progression's autofarm.field1) applies in that tab only and leaves the file's value. Tabs must use the same config and the same executor
workspace folder. Offline: two-instance simulation, 13 checks. (Every 5 s and for both builds since 2026-12-24, see "All accounts in step".)

Changed 2026-12-22 (seen live: a level 4 Mantis and level 5 Rhino Beetle in Pineapple Patch killed an 11-bee account every few seconds, and Bug
Run on Rhino Beetles held it for minutes and killed it): `Features/Farming/Safety.lua` (`autofarm.leavedanger`, default on, Farming tab "Leave
Dangerous Fields"): two deaths in one field within 4 min (health below 60 before dying, so resets do not count) avoid it for 15 min; quest
tasks, "Farm best field" and the chosen field then use the best safe field (no Spider / Mantis / Scorpion / Werewolf fields, no Stump).
Bug run with a small hive is not worth it (turned off for that account).

Changed 2026-12-22 (owner: "don't put codes that need to be in group"): the default route no longer holds any group-only code (777, ClubBean,
15MMembers, FOURtunate removed, the first two from the owner's own route). Imported routes with "Group" steps still redeem them for members.

Changed 2026-12-22 (owner: "start bottom to up", tap a slot to change it, yellow for a change, compact): Hive tab
rebuilt. `UI/HiveGrid.lua` mirrors the in-game hive (row 1 at the bottom, columns 2 and 4 half a cell higher,
read from the live cells). Tapping a cell lays a bee picker over the grid; `hive.planedits` marks the player's
cells, shown yellow until the hive has them (`HivePlan.cellView`: red = missing, green = done, grey = locked
with the planned bee dimmed). Loading a comp lays it into the cells (`HivePlan.layout`: owned bees stay, then
empty, other, locked slots from the bottom). Gone from the tab: Plan section (Plan Mode, Cell Bee, Count For /
Count / Set Count), the Bee Counts mode (old count plans are laid into cells once) and the Auto Build switch
(the Start / Stop Building button does it). Auto Build and Share start closed. Offline: layout, view and
next-action tests pass. Live (BJDHC1, firesignal presses): cell positions, picker, yellow change, comp load,
Copy My Hive, Clear; not looked at on screen, nothing built, the count-plan migration not run.

Changed 2026-12-22 (owner: conversion walks into fences; tween should fly straight and outline what is in the way; stand still
and jump near mobs). (1) Cause found live: an interrupted walk's MoveTo order stayed set, so after the flight to the hive the
character walked back towards the old token, into a fence, and was flown back again. `Movement` now drops the walk order around
every flight and when a walk is given up. (2) `Game/Route.lua` `outlineRoute`: the straight line, lifted only where a leg is
blocked (surface of the blocking part), ramps of 1.5, short gaps crossed in one go, a step aside round single obstacles when
shorter; the old whole-trip planner is the fallback. (3) Avoid Mobs: `Movement.hold`, walks with options.dodge (Autofarm's
in-field walks) stand still while it jumps. Checked live (BJDHC1): one full-bag conversion flew to the pad and stayed there;
16 planned trips had no blocked leg (read-only check; a few were flown), some up to about 20% longer than the old arc; near a
Ladybug the farmer stood (speed 0) and jumped but was STILL hit about once a second, so dodging by standing is not proven to
help. The 0.1 s jump check was not measured.

Changed 2026-12-22 (later; owner: no Basic Bees, roll a Gifted Basic later, smoother tween that hugs obstacles and takes
the fastest way, field bugs: go to the middle and jump until dead).
- `Game/BasicPlan.lua` + `Features/Hive/BasicBees.lua` (Runner job 78, only with Auto Progression on, not while Auto Build
  Hive is on): progression.nobasic puts a Royal Jelly on every plain Basic Bee (bought at 250k when affordable);
  progression.giftedbasic, from progression.giftedbasicbees (35), alternates Basic egg / Royal Jelly on one Common-Epic
  cell until a Gifted Basic, buying only with honey above 10M. Gifted, Legendary, Mythic and unknown bees are never used.
  Gifted chance about 1 in 250 per use (wikis; not verified). The Bee Roller's Gifted Basic mode now alternates too
  (the game takes no Basic egg on a Basic Bee: inferred from Atlas's worker, not tried). ready() must keep returning
  true while the job runs (a cleared pending action cancelled the trip at once).
- Tween: one flight along the whole route (`followPath`: the AlignPosition target runs just ahead on the path), so no
  stop-start at waypoints. `Route.lua`: CLEARANCE 5, over each blocked stretch a taut string (upper hull) with ramps,
  step round from 6 studs of climb, and the whole-trip arcs are compared when the outline is over 12% longer.
- Avoid Mobs (`Features/Combat/MobAvoidance.lua`, now default on; saved configs keep their value): a field bug that
  chases the player or stands in the farmed field -> middle of the field, jump until none is left (45 s cap, then
  ignored 90 s). Replaces the stand-still hold.
Checked: BasicPlan offline (10 cases). Live (BJDHC1): 10 planned trips clear (independent box sweep), each shorter than
the previous build's; 5 flights averaged 77-78 of 80 studs/s with no mid-flight slowing; two Rhino Beetles died in about
11 s with no damage taken (one fight only); one Royal Jelly on a Basic Bee (it gave a gifted Ninja Bee). NOT run live:
buying Royal Jelly, the Gifted Basic roll, the Bee Roller change.

Changed 2026-12-22 (owner: put the basic spawn mobs in Combat > Monsters, some QoL).
- Combat > Monsters (open by default) now holds Avoid Mobs, "Kill <mob>" for the six field mobs (weakest first), All / None
  and Collect Drops; the Bug Run folder and `combat.bugrun` are gone, each switch works by itself (a config with types
  ticked and Bug Run off now hunts). Beside each: ready count ("✅ 3/4"), time left, or bees needed (`Game/Bugs.lua`:
  a spawner needs its field's bee count; unreachable ones are not hunted). Weakest mobs are hunted first.
- Fights: stand still and jump (no more circling), drops picked up within 30 studs, no new fight under 80% health, leave
  under 40%; a mob that forced a retreat or killed the player is left until the hive has more bees (or 30 min).
  `busy` keeps Ready() true while the job runs.
- Bug found and fixed in `Game/Bosses.lua`: under a minute the game writes "19s", which was not parsed, so bosses and
  mobs counted as ready up to 59 s early (and a fight waited at an empty spawner).
Checked: timer parser offline (8 texts). Live (BJDHC1, 12 bees): section labels fit, All / None, timers under a minute,
several kills, drops picked up, standing still in 20 of 20 samples near a mob, retreat at low health without dying. The
two deaths seen were with the earlier circling build. The level 5 Rhino Beetle (PineappleBeetle) hit 3 times in 2.6 s
despite the jumping (too strong for 12 bees). NOT run live: Spider, Mantis, Scorpion, Werewolf fights; the hive-grew
retry.

Changed 2026-12-22 (owner: Auto Progression should not take dispensers it does not need or cannot reach).
- `Game/Toys.lua` `blockedReason`: each toy's `Requirements` module checked with `ReplicatedStorage.StatReqs.Check`
  (bees, discovered bees, gifted types, badges, "Join Group"), plus the gate for toys behind one (Strawberry: Red HQ,
  Treat: 10 Bee, Coconut: 35 Bee); the Glue Dispenser never (Gummy Bear lair, no way there). Honey, Treat, Blueberry,
  Strawberry and Coconut Dispensers need the BSS group.
- Two "sent back by the game" trips leave a toy until the hive grows (or 1 h).
- With Auto Progression and `toys.onlyneeded` (default on, Toys > Only What Progression Needs): item dispensers only
  while the route is short of the item (`AutoProgression.materialsNeeded`, `Blender.shortages` follows recipes), Ant
  Pass only with the Ant Challenge on, never Robo Pass. Honey, Wealth Clock and Royal Jelly are always taken.
- Never call `blockedReason` / `materialsNeeded` while tabs are built (game modules); `Dispensers.describe` reads the
  job's cached decisions.
Checked: shortage logic offline (5 cases); live (BJDHC1, not in the group, 15 bees): Blueberry, Honey, Strawberry,
Treat (group) and Ant Pass (20 bees) left out with the reason in the tab, Royal Jelly and Wealth Clock kept, no errors;
a probe build listed the route's materials (crafting ones, not Treat). NOT run live: the "route needs none" skip on an
account in the group, the two-"sent back" pause.

Changed 2026-12-22 (fcad740..0480501): Stand and Face (Farming tab folder, `Features/Farming/Stand.lua`;
autofarm.stand / standfacing / standtokens / standradius / standspots, atlasx block). Autofarm holds one spot
and facing instead of walking the pattern (for collectors that hit in front). Spot: saved for field + collector
("Save Spot Here"), else the field's last saved one, else automatic: the centre moved back by the collector's
reach (Collectors stamp: LineN (N-1)*2, Lance 24, Bow Rake 8, PointOffset1 2, LookDirProjection its value,
Circle/Square/Ring/Petal/Point 0), facing the long side. Tokens "Get Nearby" (within standradius of the spot) /
"Get All" / "Ignore", then back and face again (root CFrame; with shift lock on, the camera). Face Settings
targets still win (FarmState.faceTarget); Face Center and the arrival shift lock are ignored in stand mode. The
collector is read by its own TaskManager loop (game modules never from a UI thread). Measured live (Super-Scooper,
Clover Field): a Line5 takes the flower stood on and four ahead, and changing Facing to North moved the drained
line with it. Also checked live: walk to the spot, facing held, back after monster runs, Get Nearby (at most 13
studs from the spot; facing kept in 135 of 140 samples), Save / Forget buttons, shift lock on and off, the saved
config unchanged by the tests. NOT tested: Tide Popper / Dark Scythe (no such collector on the account; their
reach 24 / 16 is a guess from the game data), Get All, Precise Convert in stand mode, Face balloons / bubbles /
fires taking over.

Changed 2026-12-22 (5cbc7b6, 9f52947, 89bb873 and the next commit): a pass over broken and " !" features.
Fixed: the Blender stands behind `workspace.Gates["Badge Build Gate"]` (15 badges): `Toys.gateReason` /
`blockedReason` say so and `Blender.want` stops asking (it was sent back every 180 s). Avoid Mobs leaves a
mob type that survived 90 s alone for 10 min, or until the hive has more bees. AutoQuest now looks for up to
6 s for the giver's state to change before calling a quest remote failed (it looked once after 1.5 s; Black
Bear logged "state did not change" although the quest was later active; the cause is a guess).
New from " !": Webhook's 9 Send switches (`Features/Webhook/Report.lua` builds the embed fields, alerts and
quest-list changes give the events, `Stats.history` feeds the honey graph). Quests: Auto Dapper Bear (left out
while the "Dapper Shop" gate is shut), Farm Rage Tokens, Farm Blooms, Do Wind Shrine (`FarmState.questKinds`,
`questTokens`). Planters: Planter Method "Nectar", Nectar Priority, Auto Quest Planters
(`AutoPlanters.chooseField`, `Data.FieldNectar`).
Checked live (15-bee account): the Blender message; a webhook payload built but never sent (no URL set); sticker
and quest-done events with Send replaced; quest field picks with made-up tasks; the Dapper Bear skip log; the new
switches on the Quests / Webhook / Planters tabs; planter field choice as a dry run (the account has no planters).
NOT seen live: the quest overrides steering Autofarm, a wind shrine donation for a quest, the new Avoid Mobs
rule, a planter actually planted by the new choice, a webhook really sent, the longer AutoQuest wait.

Changed 2026-12-22 (owner: "when meteor showers happen, the player tweens to the meteor very fast, then when the meteor
falls on the user, it tweens to the other, it prioritises smaller ones ... make sure the user can reach it before it falls";
duped tokens need Digital Bee; hide the webhook, do not delete it). NOTHING here was run in the game (owner: no test, risky).
(1) `Features/Farming/FastTween.lua`: Debug > Detected Features > Fast Shower Tween / Fast Coconut Tween / Fast Tween To
Rares + Rares List (`detected.*`, off by default; Atlas's `detected` keys, dropped on import like Atlas; the list is in
`atlasx`). Autofarm (and stand mode) flies at 300 studs/s (Atlas handler 17) with no route planning, stays until the disk is
gone (4 s max), leaves those kinds out of walking and breaks off walks when one appears. Order: rare token, combo coconut,
shower / meteor, coconut; then the smallest disk, then soonest to land, then nearest. "Can be reached": fall time = median
lifetime of disks seen leave (two needed; until then everything counts). A "sent back by the game" flight pauses fast flights
for 2 min. The order, the fall-time learning and the pause were checked offline with stubbed objects; the Autofarm hookup
only compiles. (2) Anti Lag bug found by reading: Hide Particles / Lite blocked the FallingStar / FallingCoconut / meteor
effects, so no warning disks appeared; now let through while something farms them. (3) Duped tokens are NOT hidden in Atlas
(wrong before): parts in `workspace.CurrentCamera.DupedTokens`, charged when `FrontCircle1.Rotation < 90`. Farm Duped Tokens
(`Game/Tokens.lua` kind "duped", stands up to 6 s), Do Duped Tokens (quest tag "Duped Ability", farmed alongside the other
quest task) and Hide Duped Tokens (invisible only) are real now. Needs a Digital Bee. (4) Webhook: the tab (`Tabs/Order.lua`)
and the feature (`Features/Registry.lua`) are commented out; code and config keys are kept.

Changed 2026-12-22 (owner: "why does it keep dying to werewolf, it should auto check if theres a mob in that field and
if there is it should kill and avoid it"). Superbia's tools did not load, so NOT seen live; causes found by reading:
Avoid Mobs walked to the middle (maybe through the mob) and stood jumping (hits on a Ladybug were seen before), after
45 s it ignored the mob for 10 min while farming beside it, Bug Run at 40% health stopped fighting but did not run, and
a quick death was not counted by Safety (health >= 60 at the last sample). Now: `Game/Dodge.lua` (step to the spot
farthest from every mob, inside the field, not passing close; jump) is used by Avoid Mobs and Bug Run; a chasing mob is
never ignored; health under 40% or 60 s alive while chasing, or dying, = `Safety.flee(field)` (30 min or until more
bees, only with Leave Dangerous Fields on) and a Tween to a safer field (Bug Run: or the hive), the spawner left too.
Avoid Mobs also runs in Puffshrooms and before sprinkler placement. `Monsters.isTargetingPlayer` also compares names
like Atlas. Offline: the dodge against a simulated chaser (under 2% of the time within 5 studs when the player is 3+
studs/s faster; it cannot work against a faster mob) and the flee / ignore / Bug Run rules with stubs.

Changed 2026-12-22 (owner: "if the field has a mob in it, player must tween to middle to avoid tweening inside of the
mob"): `MobAvoidance.flyToMiddle(field)` flies to the field middle, or the spot by it at least 30 studs from every mob
(`Dodge.safeSpot`), and goes up 25 studs and over when the straight way passes a mob (`Dodge.crosses`). Used when Avoid
Mobs starts a fight, on Autofarm / Puffshrooms travel to a field with a mob, and by Kill <mob> instead of flying onto
the spawner (cave spawners use the nearest of the mob's `Data.MonsterFields`). Offline only (Superbia needs
reconnecting).

Changed 2026-12-22 (owner: "fix up everything and better designs and qol and optimisation updates"). NOT run in
Roblox: Superbia refused the sign-in all day. Everything below was checked in an offline copy of Roblox (API, layout,
physics, a small map and the game's modules, all mocked; see "Build and tests"), so real map geometry, server answers
and how it looks on the owner's screen are open.
Fixed (found by reading and by the offline runs):
- A trip that cannot work no longer repeats for ever. Runner pauses the job after a failed trip; planters,
  puffshrooms, hunter, bosses, bug run, wind shrine, quests, Memory Match, Blender, dispensers, Follow Player and the
  hive features wait per target (`Core/Backoff`) and give up after 3 deaths or failures.
- Convert: the hive is never a "locked zone"; three failed trips = respawn there; honey making is started again after
  30 s without progress. Autofarm uses the best open field while the chosen one is locked.
- Lite Mode and Anti Lag undid each other's graphics settings: both go through `Core/Overrides`. Hide BSS UI also hid
  Atlas X's windows on executors without a hidden place for them. Buy Hive Slots switched itself off when honey was
  short (it waits now). The bee roller used up Royal Jelly with no target chosen, on locked cells and after the last
  egg (it stops and says why).
- Walk / glide planning ran partly in one frame (0.3-0.5 s): all of it is spread out (`Core/Slice`). A plan that was
  called off counted as "no path" and started a needless flight; it ends as "cancelled" now.
- Missing game modules are looked for again after 30 s. The session record is written every 15 s (was 4), a kick at once.
Design: nearly all of `src/UI/` rewritten and split into smaller files. Modern = floating glass cards on the scene, 790x420. Home is a
dashboard (Status with tiles, bag meter and honey per 10 min; Up Next; Quick Actions; Balance). Headings inside long
folders, "3 on" counts on closed ones, Config and Debug regrouped.
Quality of life: key boxes for the toggle key and Stop Everything (`ui.stopkey`), delete / reset buttons ask for a
second press, the default value in every "?" box, Mini Status beside the round button while the window is hidden
(`ui.ministatus`, Special > Appearance), window and button places remembered, the round button keeps off the window on
phones, real loading progress in the hub's window (`handle.Stage` / `handle.Progress`).
Measured offline, before -> after: bundle load at 13 FPS 6.2 -> 1.9 s, separate files 7.6 -> 3.5 s; connections 2324 ->
884, GUI objects 5250 -> 4890; farming 0.18-0.21 -> 0.08-0.11 ms per frame; longest frame while planning a long walk at
13 FPS 476 -> 80 ms; a hidden window costs next to nothing.
Offline checks: start from both sources, all 198 switches on and off, 4 farming sessions of 4 minutes, 10 feature
scenarios, 20 UI checks, touch at 4 phone and tablet sizes, unload and reload leave nothing behind, a config written by the old
build gives the same settings in the new one and the other way round, a bundle that breaks at the start falls back to
the previous build, the hub's 15 scenarios. First things to look at in the game: the window on the owner's screen,
`[Tween OK]` / `[Tween FAIL]` lines, `Avoid Mobs: ...` lines, one hive conversion.

Tested live 2026-12-23 (BJDHC1, 18 bees, Delta at 60 FPS; build ac6a0f0 for 8 min, then 4bf3c83): the 2026-12-22 update
starts in 1.5 s from the bundle without the fallback (longest frame 0.13 s); 12 tabs without cut-off text at 890x500;
unload leaves no window, handle or movers. 8 min of farming: 59.6 FPS, longest frame 0.073 s, no stall over 0.12 s, no
script errors. 12 Ladybugs / Rhino Beetles killed, health 100 the whole time, 0 deaths. Trips of 100-550 studs all
`[Tween OK]`. One conversion (Convert Now): flew 546 studs to the pad, emptied the bag, flew back. Quest turned in and
the next one taken, egg hatched, Royal Jelly on a Basic Bee. `PREVIOUS_BUILD` was ac6a0f0 (a9083e0 since the reorganisation: ToT Hub, Precise paused).
Found and fixed (4bf3c83): a Werewolf stops at the edge of its area, 28 studs from the middle of Pumpkin Patch, and its
`Target` goes on and off every second. Avoid Mobs stood there for 60 s, "ignored" it and then flew back to the middle 5
times in 5 s. Now: 15 s with no mob within 22 studs and none losing health ends the fight, and an ignored mob counts
again only when it chases within 22 studs. The same waiting lines of Auto Progression, quest percentages and hops inside
a field no longer fill the log. Offline scene `standoff` (fails on the old code). 4bf3c83 then ran 2.7 min: 4 more
kills, one hit (health 85), one full conversion, a clean log. The new rule was NOT seen live against a Werewolf. The window was measured, not looked at on screen; not tested: the owner's main account, a phone, the hub.
Superbia: one call may take 60 s at most; keep a recorder in `getgenv()` and read it in short calls.

Changed 2026-12-23 (owner: "is there ! on any of the features? if yes then fix it"): all " !" placeholders became real
features. The game's side (remotes, costs, rules, GUI names) was read from its decompiled client scripts on BJDHC1.
Everything that spends or deletes is off by default and does nothing until something is ticked.
- `Game/Boosts.lua`: field boosts (`stats.Modifiers.PollenBonus[..].Mods`, Src "<Field> Boost"), nectar time left
  (`Gui/TileDisplay/BuffTile.GetBuffTile`), star aura tiles, passives on worn amulets. `Features/Trip.lua`: one job trip.
- Farming > Star Settings (`Farming/Stars.lua`): no hive trip and bubbles / flames first while a star runs (setNoConvert,
  `FarmState.starKinds`); Gummy Star drops Gumdrops (only with the passive); Guiding Star = part of that name in
  workspace.Particles. Custom Patterns: `NatroPatterns.lua` reads .ahk files from `AtlasX/patterns/natro`.
- Toys: Farm Boosted Field + blacklist (`BoostedField.lua`), Nectar Condenser (12 h of a nectar -> vial), Amulets (rolls
  until enough ticked stats, leaves the match ON SCREEN for the player, Max Rolls; Roll Double answers a question seen by
  nobody here), `DapperShop.lua` (planters, and Auto BQ Buy for beequips), Sticker Stacker with stickers and Auto Delete
  Stickers (`Game/StickerNames.lua`: no vouchers, skins, star signs), Mutations (same cell as the Bee Roller), Beequips
  (delete), Show Blender Messages.
- Combat: Commando Method Tween (platform (530,68,160)), Help Others, Back Off From Shell; `StickBug.lua` (free entry only,
  never the 50-ticket one; needs the player to have met Stick Bug; platform 20 studs above the field).
- Planter Cycles (up to 3 planter / field steps per slot), Quests > Use Old Tool + Quest Collector (`QuestTool.lua`), RBC
  Preset (own mask and collector per colour) and Track Mobs (`LocalFlyingEntity`: entity names are a guess), Debug > Run
  Without Autofarm (`detected.alone`). Removed: Copy Discord (another product's link), Show Missing Features.
Bugs found on the way: both challenge panels in the game count as Visible (off screen) while no challenge runs, so Auto RBC
thought one was running (now `stats.RoboChallenges.ActiveChallenge`); the game's dialog box is `ScreenGui.NPC`, not
`Dialog`, so Robo Bear's dialog was never clicked through; own platforms were obstacles for the route planner.
Offline: 15 new scenes (`tests/scenes.luau`) with stand-ins for the game's side, full round clean.
Live (BJDHC1, 18 bees, build 3680a5e): loads in 1.6 s, 12 tabs without " !" or cut-off text, all 18 new switches on for
50 s with nothing ticked: the ones that spend or delete refused or waited with the right reason, farming and quests went on,
worst frame 0.053 s, no errors, settings put back. NOT seen live, because the account cannot do it yet or it costs
something: a roll, a purchase, a deletion, a vial, a mutation, the sticker boost, Stick Bug, Commando platform, a star, a
boosted field, an RBC round, planter cycles, a collector swap, a real Natro file.

Changed 2026-12-23 (owner: mob avoidance must not spam jump, about once a second, else the mobs cannot come close and the
bees do not attack): `Dodge.jump()`, one jump per `Dodge.JUMP_EVERY` (1 s; 2 s since later that day, owner, not tested), for Avoid Mobs and Kill <mob>. Live (BJDHC1, 19
bees, build 0d6f3e1): 63 jumps in a 68 s fight with a level 7 Werewolf, killed without a hit; Rhino Beetles and Ladybugs
too. Measured: the bees do damage to mobs 24-36 studs from the player, hardly any beyond. Letting them closer (NEAR / STOP
14 / 20 instead of 26 / 34, switched every 6 s on two Scorpions) was no faster (7-9 against 10-11 hp/s) and got the player
hit, so the distances stay. Found there: when a mob despawned mid-fight (the player got 68 studs away) Kill <mob> waited at
the empty spawner for up to 300 s. Now it steps onto the spawner after each 5 s without a mob, and after 3 times leaves it
for 90 s. Offline scenes `mobs` and `noshow`.

Changed 2026-12-23 (owner: a mob does not despawn as long as the player is in the field, and he must be in the centre):
fights (Avoid Mobs, Kill <mob>) are held round the middle of the field (`Dodge.centreArea`, 22 studs) and the character
walks back to the middle whenever no mob is near or between. Trips to the hive wait until the fight is over
(`FarmState.setNoConvert`): a full bag used to break it off. Do not make the circle smaller: at 18 studs and less the
simulated chaser hit every second. Live (BJDHC1, build 94b2382, 9 mobs): never outside the field, 3-16 studs from the
middle on average (13-24 before the last step), all killed in 3-7 s; 7 hits, 6 of them in one fight with two Rhino Beetles
in Bamboo Field. Build 78c00f8 before it also killed a level 6 Scorpion (15 s) and a level 4 Mantis (14 s), neither
despawned. A full bag in the middle of a fight: offline only (scene `centre`).

Changed 2026-12-23 (owner): Auto Progression moved from a folder of the Toys tab to its own tab (`Tabs/Progression.lua`, after
Quests): Auto Progression, Route, Field, Bees. Same flags, so saved settings stay. "Only What Progression Needs" stays with
the dispensers. Offline round clean; not seen in Roblox.

Changed 2026-12-23 (owner: players customise their route easily; Blue / Red presets up to Tide Popper / Dark Scythe; grind the
materials; roll bees with a hive to customise): Progression tab rebuilt.
- Route editor (`Tabs/Progression.lua`, `UI/OrderList.lua`): steps in a list (Up / Down / Remove / Add Step / Undo), the chosen
  step's controls under it. `AutoProgression.editRoute(fn)` edits a copy; an unedited route stays {} = `Data.DefaultRoute`.
  Presets in `Game/RoutePresets.lua`, own routes in `progression.saved` (name -> route).
- New in the route format: step "Hive" (`Data` = a comp name, or `Cells` = its own cells; `Bees` = from when) and
  `Continue = true` on a Purchase step (lacking materials does not hold up later steps; old routes behave as before).
- Hive: ONE builder. The Hive tab's Auto Build plan goes first, else the stage the bee count has reached
  (`AutoProgression.hiveStage`, `HiveBuilder.stagePlan`); a stage never changes the Hive tab's plan. Budget, protection and Buy
  Royal Jelly are the same settings in both tabs. Budget 0 = only eggs. No trip to the hive any more when nothing can be rolled.
- `Features/Progression/Grind.lua` (progression.grind): the first route item short of something a field drops, broken down
  through the Blender recipes; FarmState override "grind" (12), its tokens first (`FarmState.grindTokens`), needed dispensers.
- Read live (BJDHC1): costs (Tide Popper 2.5T honey, 1500 Blue Extract, 150 Stinger, 150 Tropical Drink, 75 Swirled Wax, 50 Super
  Smoothie, 3 Comforting Vial; Dark Scythe the same with 1500 Red Extract, 100 Hard Wax, 50 Caustic Wax, 3 Invigorating Vial), recipes
  (an extract = 50 fruit + 10 Royal Jelly, a Swirled Wax 3333 and a Caustic Wax 5252 Royal Jelly), bee colours (BeeTypes ColorType),
  and Blueberries in Pine Tree Forest, Pineapples in Pineapple Patch, Strawberries in Strawberry Field. Guesses: the other fruit
  fields, "planters, quests" for the rest. The Starter comps and Red Mid Game are our own mix.
Offline scenes `route` and `routeui`. Live (BJDHC1, 22 bees, build 5cacdfe, spending locked with Keep Honey, config put back): loads in
2.9 s, Blue chosen through the dropdown, item and bee counts right (6/15), Up / Undo, the grinder farmed Sunflower Seeds in Sunflower
Field (92 -> 95 in 55 s) for the Candy Planter; no trip to the hive without an egg. NOT seen live: a stage rolling with Royal Jelly, a
purchase from the presets, crafting (the Blender needs 15 badges there), Red, the look on screen. `PREVIOUS_BUILD` is 5cacdfe.

Changed 2026-12-23 (owner: simpler, easier for players to use and build): the Progression tab has two views now. Overview: the
switch, Hive Colour (Blue / Red / White / Any) and Goal, which write the whole route (`RoutePresets.get("Blue - Tide Popper")`; Any =
the built-in route "Balanced"), Your Route in plain words (`Route.label`), Next Goal, Bees; the rest is closed under More Options and
Save And Share. Pressing a step opens it (`progression.openstep`, local, 0 = overview): only that step's controls, and for a hive step
its grid on the right. New control `Section:AddChoice` (`UI/Controls/Choice.lua`). Undo also brings the colour back. White goes for
the Gummyballer (10T honey, read live); its Starter and Mid Game hives are our own mix. Offline: scenes `route`, `routeui`. Live
(BJDHC1, build 3576de3): loads in 2.7 s, White and Red chosen by their buttons, a hive step opened and closed, Undo back to the
owner's own 7 steps, no errors; the look on screen was only seen in the drawn preview.

Changed 2026-12-23 (owner: event bees passive and always on, not a step): "Event Bee" steps are gone from the editor, the presets and
`Data.DefaultRoute`; `Route.normalize` leaves them out of old and imported routes (their own bee list is dropped). While Auto Progression
is on, `AutoProgression.eventBees` looks before every pass for the colour's bees (`RoutePresets.eventBees`; any other route: Tabby,
Cobalt, Festive) and never holds the route up: hatch a held egg (waits for an empty cell), buy with tickets, or go to a claimer as Runner
job "Event Bee" (81). A failure waits 1 to 30 min and is no longer given up for ever. The Bees card shows what is next. Read live: Cobalt and
Crimson 250 tickets, Tabby, Festive, Photon, Gummy, Puppy 500; the only claimers standing are Vicious and Gummy (not looked for: they
cost 250 Stingers / 2500 Gumdrops). Offline: scene `events`. NOT seen live: a purchase or a claim (144 tickets there).
Also fixed (seen live when the script started with the Progression tab open; it comes and goes): a call into the game's code can leave the
thread with identity 2, and everything it draws after that fails with "lacking capability Plugin". Calls into game modules go through
`Env.gameCall` and `TaskManager:Loop` calls `Env.restoreRights` before each pass (scene `rights`). Use `gameCall` for new ones.

Changed 2026-12-23 (owner: badges in Auto Progression, always there and not editable; plan the hive on the real hive; a test folder):
- Test build `Games/BSS/Test/ToTHub.lua` ("v1.0.0 BETA"): the same `src/`, only `Configuration/Channel.lua` differs. Features listed in
  `Configuration/Beta.lua` (`Beta.has(name)`) exist only there; take one off the list to release it. Configs are shared with the stable build
  since 2026-12-24; its folder `AtlasXBeta/` only holds its notes. When it fails to start, the stable build runs. Start it with
  `loadstring(game:HttpGet("https://raw.githubusercontent.com/totemoflol/ToT-Nexus/main/Games/BSS/Test/ToTHub.lua"))()`.
  Offline: `run.py start --pre 'BETA = true'`. `PREVIOUS_BUILD` of the stable build is 20a020e since 2026-12-24.
- Badges (`Features/Farming/Badges.lua`) run whenever Auto Progression or Farm Badges is on. Collected always. Farmed (priority 15, above the
  grinder's 12): always until the Blender's gate opens (15 tiers, all sets added up, read from the game), after that only a badge that takes
  15 min at most at the pace pollen comes in. With Auto Progression they never start farming by themselves. No Stump Field under 25 bees.
  Progression tab: card Always On (badges, event bees), nothing to set. Offline scene `badges`.
- `Features/Hive/HivePlans.lua` holds the plan (Hive tab and Hive Editor), undo and My Hives (`hive.saved`); saved hives are also offered in
  the route's hive steps. Progression > Royal Jelly For Bees (None / 500 / 2000 / All) sets `hive.rjbudget`, counted from then.
- Hive Editor (released to both builds the same day, owner; `Beta.ONLY` is empty now): `UI/HiveEditor.lua` + `Features/Hive/HiveEditor.lua` (Runner job, 300: the character waits at the hive).
  The camera looks straight at the hive (`Game/HiveSpace.lua`), so flat buttons on the screen lie on the real cells; a sheet behind them keeps
  taps from the game. The game writes CameraType back to Custom every frame; the editor's RenderStepped comes later and its view is the one
  drawn. Show Plan On My Hive (`hive.ghost`): a SurfaceGui on the hive. Offline scene `hiveeditor`.
Live (BJDHC1, Delta, build ce982f2): 12 badges collected (8 -> 20 tiers, 156 -> 231 tickets), the gate opened and the first Blender order was
placed; Dandelion Field farmed for its badge; the test build copied the config and left the stable file as it was; the editor's buttons at
most 1.1 px off the cells, real mouse presses on cells, bees, Undo, Save and Done, farming went on afterwards, no errors. NOT seen: how it
looks on the screen, a finger on a real phone, the preview from close by, a badge finished by farming, a saved hive being built.

Changed 2026-12-23 (owner: in a fight the character must not move; tween to the centre, stand still and jump): the stepping away from mobs
(`Dodge.pick` / `Dodge.step`) is gone. `Dodge.stand`: the character stays where the flight to the middle ended and jumps every 2 s; it walks
back only when pushed 7+ studs off. It lands beside the middle only when a mob is within 8 studs of it (was 30). Fleeing at 40% health and
the hive trip hold are unchanged. Do not bring the dodging back. Live (BJDHC1, test build 6c35eb6, 5.5 min): 7 kills (4 Rhino Beetles, 3
Ladybugs, level 1 to 5) in 6-14 s each, a level 4 Mantis close by for 6 s, no hit, hardly a step. NOT seen live: Scorpion, Spider, Werewolf. Offline scene
`centre`; in the offline game a mob that hits for 25 every second does win against a character that stands still.

Changed 2026-12-23 (owner): Progression > View Progress opens a list over the window (`UI/Checklist.lua`, `Features/Progression/Timeline.lua`): done
tasks green with a tick, the current one white, the next 8 grey with their price, then the goals beside the shopping (bees, hives). What
Auto Progression buys is kept with its time in `progress.bought` (the account's cache/progression file, last 100; "Try Skipped Items Again"
keeps it); what was owned before has no time. `AutoProgression.task()` = what the last whole pass ended with. Offline scene `progress`.
Live (BJDHC1, test build 5c9e6cb): 18 done, Bubble Wand white (it was saving for it), nothing cut off. The Bubble Wand it bought later moved up with its time.

Changed 2026-12-23 (owner: a Honeystorm lags the accounts): Debug > Anti Lag has Anti Honeystorm (`antilag.honeystorm`: no fog at all, and no
honey tokens while a storm runs) and Remove Honey Tokens (`antilag.removehoney`: never), both off by default and undone when switched off
(`Features/Misc/Honeystorm.lua`). Read from the game: the storm is server code (`ServerStorage.Honeystorm`), nothing on the client names it; the
fog is Lighting's (yellow all day, FogEnd 2200 by day, 9800 at night); each token is built by `ReplicatedStorage.CollectiblesAnimator.Spawn(data)`
(part, two decals, endless tween, sparkles, sound, a 30 Hz loop over all). Our Spawn in that module's table leaves honey tokens (icon
1472135114, not treasures) out. The server decides pickups by position: of 5 collected tokens 4 had never been drawn. A storm is told by 10+
honey tokens within 5 s in 3+ parts of the map. Offline scene `honeystorm`. Live (BJDHC1, test build 44f65ff) with a FAKE storm, 800 honey tokens made
through the game's own Spawn, standing at the hive: 22.7 and 21.8 FPS without, 40.8 with (idle 43); 800 tokens already there were taken away at once.
NOT seen live: a real storm (the account lacks the 4 Legendary bee types it needs), so its fog and token rate are assumed; the log line
"Honeystorm: ... fog from N studs" tells next time. BJDHC1 has Anti Honeystorm on.

Atlas configs and names, 2026-12-23 (owner: players can use Atlas configs, after a popup that also lists what does not come along; rename
features so it looks less like Atlas):
- `Configuration/AtlasImport.lua` turns an Atlas config into ToT Hub settings on top of `AtlasFormat.lua`: one switch per mob, quest givers from two
  places, toys, boosters, planters (fields 2 and 3, cycles), puffshrooms, sprouts, RBC, dynamic speed, token pictures -> names. It returns groups for
  the popup: not in ToT Hub, left off on purpose (deleting, buying, rolling, fast tweens), paused (Precise), changed. Only what is switched on
  is listed. A new feature that Atlas has too: map it there and take it off `MISSING`. Saved with a clean base (an Atlas `false` would block a list).
- `UI/ConvertDialog.lua` (on `UI/Dialog.lua`): Convert And Use / Only Convert / Cancel. Opens from Settings > Import Config (pasted), Settings > Convert
  Atlas Config (the executor's `atlas/` folder, shown only when there is one) and once per player at the start (`cache/atlas-offer.json`).
  Atlas's files are only read; the webhook address is never taken over.
- Only what the player sees was renamed. Flags, config keys, tab `Name`s (Toys, RBC, Config, Debug) and older notes here keep the old names; `Title` in
  `Tabs/Order.lua` is what the sidebar shows. Tabs: Toys = Extras, Config = Settings (RBC, Debug, Console and Special are gone since 2026-12-24). Sections then: Farm Settings = Field
  Settings, Convert Settings = Converting, Face Settings = Look Direction, Star Settings = Stars, Custom Patterns = My Patterns, Combat = Gear In Fights,
  Main / Repeatable Quest Toggles = Story / Repeating Quests, Quest Settings = Doing Quests, Miscellaneous = Map Machines, Detected Features = Risky,
  Anti Lag = Less Lag (its switch: Lowest Graphics). Controls: "Farm X" = "X", "Face X" = "Look At X", Avoid Mobs = Fight Field Mobs, Destroy X =
  Remove X, Dynamic Walk Speed = Scale Walk Speed, Tween Speed = Flight Speed, Anonymous Mode keeps its name (owner). New names go into tooltips and log lines too.
Offline: test `atlas` (both builds), full round clean, tabs looked at in the drawn preview. Live (BJDHC1, test build 06b2340): the popup came by itself with
the account's real `atlas/Preset 1.json` and the right list, nothing cut off; Only Convert saved it, loading it gave its field, speed and mobs, Atlas's
files unchanged; the test config was deleted again. NOT seen live: Convert And Use pressed, the picker, pasted text, a config with a webhook in it.

One goal at a time, 2026-12-23 (owner: stuck at the Blue Clay Planter while View Progress says Silver Soakers): the grinder had picked its own item,
the first one a field gives something for (that planter also needs 95 Honeysuckle, which no field gives), while the purchases saved honey for
another. Now `AutoProgression.goal()` / `task()` is the only choice: the farmer (`Grind.lua`), Next Goal, View Progress and the status line follow it.
- (With Cheapest First off, see "Defaults, updates, cheapest first" below.) An item that only needs honey comes first and is saved for in the route's own field. When only materials are missing,
  `Materials.pick` (`Features/Progression/Materials.lua`: fields, dispensers, where things come from) takes the first item that needs nothing from
  planters or quests (those count once `planters.enabled` is on, vials once the Nectar Condenser is).
- The Blender leaves what items ahead still need (`Blender.reserve`): Moon Charms for the Beekeeper's Mask take Royal Jelly one at a time, the Elite
  Blue Guard waits for 10 at once. Whether that had really happened was not seen; the account had 0 Royal Jelly and 4 fresh Moon Charms.
Offline scene `goal` (the account's prices and items). Live (BJDHC1, test build ee80747): Next Goal shows Silver Soakers with its honey, nobody is
sent to Sunflower Field. NOT seen live: a material goal, the Blender waiting for ten Royal Jelly, the guard being bought.

Best config for the owner's alt, 2026-12-23 (owner: "make the best config for my alt right now, its a blue hive"): BJDHC1, 25 bees (about a third
blue, average level 6.8), config "Blue Alt" in the test build's folder, autoloaded there; its old config "BJDHC1" and the stable build's are untouched.
Measured live, pollen per second standing in the field, 55 s each (walk speed 70, Bubble Wand, Basic Sprinkler, bag 440-473k):
- Mountain Top 2154 and 2162 (Random), 2052 (Snake); Cactus 1773; Pumpkin 1514; Pine Tree 1292 (494 with a Mantis killing it); Bamboo 1243, with a
  booster's +100% 2171; Pineapple 777 over 174 s; Blue Flower 436. So Farm Best Field stays on "Any" and the boosters are off until the hive is bluer.
- Ladybug / Rhino Beetle hunts took 90 s of every 5 minutes at about 350 a second: all hunts off. Quest farming for pollen and mobs off (White As
  Snow pays 800k and costs more in lost farming); finished quests are still turned in.
- The hive empties 4.1k pollen a second: about 2 minutes for a bag that fills in 4.
Bugs found and fixed on the way (each with an offline scene or check: `machines`, `memory`, `mondo`, `boosted`, `badges`, test `atlas`):
- Instant Converter: the machines on the map (1 ticket, 15 minutes each, `ToyTimes`) got a "use item" call that does nothing. Now pressed like any toy
  (`Convert.readyMachine`), "Nearest On The Map", Keep Tickets. Live: 261k pollen -> 275k honey 3 s after the button, a ticket; later by itself.
- Memory Match never saw its board: the 16 slots lie in a second GuiGrid and the button listens to Activated. Live: the same code run on the open
  board, 4 tries, one pair, closed by itself. NOT seen live: a whole game started by the feature.
- Farm Boosted Field goes before quests and badges (priority 21).
- A setting is saved over a value of another type in the file (`putPath`): an old number kept Stay A Bit Longer on for ever.
- Remove Decorations deleted the stump the Stump Field rests on while its snail is up (owner saw it too): the player ran about 26 studs under the
  flowers. Solid decorations are only made invisible now. It is the only Anti Lag switch that deleted anything solid. What it has already deleted
  comes back with a rejoin. Live 2026-12-24 (after a rejoin, build 1c8afd2, Remove Decorations on): `Decorations.Stump` stays, solid and invisible;
  50 s sent to the Stump Field with the snail up: always on top, 915 pollen a second, no damage.
- The Mondo Chick (from the full hour, about 15 minutes) killed the farmer on the Mountain Top twice, a 227k bag with it: `Safety.avoided` leaves that
  field while it is up (Leave Dangerous Fields on, not hunting it). Live: Cactus meanwhile, back on the Mountain Top when it had gone.
- A badge whose field gives next to nothing in 40 s there (visits added up) is left for 30 minutes. Live: Stump dropped after 2 visits.

Auto Quest talks like a player, 2026-12-24 (owner: "tween to bear platform, click the button then spam click to skip the text, dont use any
remotes"): `Features/Quests/AutoQuest.lua` always flies (also with Walk chosen), clicks the game's Activate button ("Talk to <name>", E as the
second try), then clicks `ScreenGui.NPC.ButtonOverlay` every 0.08 s. The game's own dialogue sends what is needed when its text ends. Do not
bring quest remotes back. Read from the game: a "Dialogue" event (Brown Bear, Polar Bear: a chat before the first quest) counts as had once it was
open; after it the phase says "Start" whatever the pool says, so `Quests:GetPoolState` must be "New". Dialogues with answers (Bucko and Riley
Bee's translators, Beesmas presents) are left to the player. Mob tasks: the field only while one of the mobs is up, else the next task.
"Use Items" tasks (treats, seeds): see "Mini windows, accounts ..." below (feeding was put off here, asked for later the same day).
Offline scenes `chat`, `mobtask`, `quest`; the offline world has the chat box now. Full round 73 ok.
Live (BJDHC1, test build b4bd958): Brown Bear and Polar Bear, both never met, had their first chat and gave a quest (4 chats of 5 to 14 lines, 0.4 to
1.2 s each, 18 s after the start for both); White As Snow turned in at Black Bear and the next quest taken in the same visit; camera back to normal,
the script's own remotes in that minute: only the sprinkler. That account has no stat named exploit or cheat. NOT seen live: Dapper Bear, Spirit
Bear, Onett, the bees, a seasonal quest, a phone.

Badge order and dying, 2026-12-24 (owner: "set a priority system for badges that it farms, so it doesnt randomly pick a field, since stump snail is up,
the farming is very slow"; "dont make it avoid random fields just becus it dies there afew times, but if mondo chick spawned then avoid mountain top"):
- `Features/Farming/Badges.lua`: field badges are sorted by the minutes they still take. The speed of a field is measured there (its badge's own count,
  or the bag when all its tiers are earned; 5 scans of 8 s, forgotten after an hour or 3 new bees), others get a careful guess from their bee gate.
  Along the way (Auto Progression, Blender open): only up to 15 min and at most 5 min of the usual field's farming lost (30 / 10 once started); the
  usual field's own badge comes along by itself. A field with its boss up (`Bosses.List` Field) is left out. Order in Farming > Badges.
- `Features/Farming/Safety.lua`: deaths no longer close a field, by no rule. Left: `Safety.flee` (a mob is winning) for 60 s, and the Mountain Top
  Field while the Mondo Chick is up, whatever the switch says, unless it is hunted. The switch "Leave Dangerous Fields" is now "Run From Lost Fights"
  (same flag). Older notes about 2 deaths / 15 min / 30 min are out of date. Do not bring avoiding after deaths back.
- The Stump Field with the Stump Snail up is not safe: the 50 s test above was too short, later the same day BJDHC1 died there twice in 3 minutes.
Offline scenes `badges`, `badgeorder`, `mondo`. Full round 74 ok.
Live (BJDHC1, test build dd636bd, 3 min): the Mondo Chick was up: Cactus Field at once (1821 pollen a second, no hit) instead of the Mountain Top;
Stump left out for its snail; order shown and fitting: Mushroom 40 min, Dandelion 52, Cactus 70, so no trip. NOT seen live: a trip to a badge by the
new order, deaths not closing a field, a lost fight. Open: what killed it on the Mountain Top twice at 11:47, with no Mondo Chick logged (a Vicious Bee, most likely: 1.1.14).

Field Choice, 2026-12-24 (owner: a dropdown at the field chooser with best blue / red / white, "maybe a versatile option that can check what bees u
have then choose a field"; "im too early to farm full blue"): Farming > Field Choice (`autofarm.fieldchoice`, `Features/Farming/FieldChoice.lua`): The Field
Above (field1, also what the route sets) / Best For My Bees / Best Blue, Red, White Field. Asked by `Autofarm.chosenField` when nothing overrides. It
replaces Auto Progression's Farm Best Field and Field Colour (`progression.bestfield`, `fieldcolor` stay in Defaults, unused; `migrateBestField`).
- `Game/FieldScore.lua` works the score out from the game's data: `FlowerZones.<field>` holds Red / White / Blue and Small / Medium / Large shares and
  GeneralMultiplier; BeeTypes GatherAmount, GatherTime, <Colour>GatherBonus (2); BeeStats: +5% a level, gifted +50%; collector Powers; lasting PollenBonus.
  Three numbers are ours, fitted to the seven speeds measured on BJDHC1: with its 28 bees 2791 Mountain Top, 2156 Pine Tree, 2041 Cactus, 1696 Pumpkin,
  1338 Bamboo, 1095 Pineapple, 607 Blue Flower (measured 2160, 1350, 1800, 1514, 1243, 777, 436: only Pine Tree is too high). The step to a one-colour
  field at about 60% bees of that colour is a guess, never measured. Changes field only for 5% more. Stump is never taken (its snail).
- `Safety.substitute` stays colour blind: keeping the colour sent a hurt character from the Mantis in Pine Tree to the Rhino Beetle in Bamboo (offline).
"Blue Alt" is on Best For My Bees. Offline scene `fieldchoice`. Full round 75 ok.
Live (BJDHC1, test build 17c509d): the saved Farm Best Field became Best For My Bees; Mountain Top chosen with the reason in the tab, nothing cut off,
2483 pollen a second over 25 s; Best Blue / Red / White picked Pine Tree, Rose, Pumpkin. NOT seen live: a hive of one colour, 35+ bees, Mountain Top
closed by the Mondo Chick with this choice.

A planned bee looks like its honeycomb cell, 2026-12-24 (owner: "when players pick the bee it should show the bees honeycomb look, not a photo of the
bee itself"): `Game/BeeLook.lua` (plate = BeeTypes RarityColor3, sign = FaceOutline, tint by ColorType: blue 3b8ed1, red f3492d, colourless 141417, Looker
untinted; cells seen on the server go first) and `Game/HiveCells.lua`: an empty slot holds no parts in the game, so Cell, Backplate and Faceplate are
copied from any hive's cell, dressed, and set into the slot 0.5 studs before a bee that is there (which is not drawn meanwhile, see below). Used by the
Hive Editor and Show Plan On My Hive (`UI/HiveOverlay` keeps edges, names and buttons; draws the cell flat when no hive on the server has a bee). Faint in
a slot that is not unlocked. The bee lists (`UI/BeePicker`) show the same cell in small; two columns in the editor.
Offline scene `hiveeditor`. Full round 75 ok.
Live (BJDHC1, test build 741f7ce, the editor's own buttons): Bumble in locked slot 1,7 and Tadpole over a Hasty Bee; the made Bumble has the same plate,
sign, tint and rim as the real one; all 35 signs load, no name cut off; undone and closed, nothing left behind, plan as before. NOT seen: how it looks
on the screen, a phone.
- The old bee is off the screen while a planned one stands in its slot (owner, same day: its sign made the new one hard to see). A cell's sign sits 0.75
  studs before the bee's place, the planned plate only 0.34, so it stuck out (the level as well, that was switched off already). In the editor the flying
  bees are off the screen too: they come home and hover right before the cells. `Game/OffScreen.lua` does it: LocalTransparencyModifier (the level: Enabled),
  nothing deleted, what the game adds meanwhile (about 17 buff sparkles a second) is taken the moment it comes, everything given back as it was.
  Offline scene `hiveeditor`, full round 75 ok. Live (BJDHC1, test build fb1cd3b): in 842 frames of the open editor nothing of the bees was drawn;
  Buoyant over the gifted Ninja Bee: nothing of the old cell left, all back after Undo and Done. Show Plan On My Hive (477b64b): both planned cells
  there, the other 26 bees as they were, all back when switched off. The flying bees stay in that preview, on purpose.
- Hide Old Faces (owner: "a button that can make all original faces disappear so they dont get overloaded"): beside the editor's title, remembered as
  `hive.hidefaces` (default off), only in the editor, not in the preview. Faces, levels and the gifted star of all bees that are there go
  (`HiveCells.hideFaces`), rims and plates stay, planned bees keep their face, also bees already as planned lose theirs (their green edge stays).
  `OffScreen.hide(instance, wanted)` returns the function that brings it back and counts per object, so hiding a cell and hiding its face do not
  undo each other. Offline scene `hiveeditor` (also at 640 x 360 to 1280 x 720, 390 x 844), full round 75 ok. Live (BJDHC1, test build b07a5d9, real
  mouse presses too): 28 faces -> 0 with 28 cells left; Buoyant over Ninja and out again: no old face came back; all back when closed; off again
  when reopened. The setting was put back to off. NOT seen: how it looks on the screen, a finger.

All accounts in step, one loader, 2026-12-24 (owner: "if i edit the config on one, it all updates after awhile like 10s"; "make it so the loader determines
whether the beta or the normal is loaded"):
- Both builds use `AtlasX/configs` and `AtlasX/autoload-<player>.json`. `Config.sync` looks every 5 s (a read costs 0.02 ms on the owner's device), the
  save waits 1.5 s: an edit is everywhere after 7 s at most. The autoload file is what an account uses: Load, Save As and a rename write it (Load did not
  last over a restart before), and an account follows when another one changes it (Autoload For Username). A new account (no autoload, no session file)
  starts with `AtlasX/last-config.txt`. `BetaStart.lua` moves the test build's old configs over once (`AtlasXBeta/configs-moved.json`).
- Not shared (`OWN`, `ACTIONS` in ConfigManager, kept in `AtlasX/cache/own-<player>.json`): the window's places and tab, counters, and the switches that roll
  away, use up or delete something: Auto Build, bee roller, hatching, mutations, amulet rolls, deleting stickers and beequips. One press may not do that on
  every account. Put a new switch of that kind into ACTIONS. Auto Build goes off when another account loads a whole other hive (`HivePlans`, onSynced).
- A feature that gives up on one account uses `Config.setLocal`, else it is off for everybody.
- `Games/BSS/Loader.lua` picks the build: `TESTERS` (user ids, BJDHC1) get the beta, everybody else the normal one; a beta that cannot be used falls back.
- Only accounts whose executors use the same workspace folder can be in step: another device cannot see the files.
Offline: `accounts` (41 checks, several copies of the config modules on the same files; notices five broken versions), `loader` (the real Loader.lua, three
cases), `beta`; settings of the build before read the same (282). `play` allows one death: a Mantis wins in about one session of six, with the old code too.
Live (BJDHC1, test build 6af101a): "Blue Alt" moved over, 358 settings the same, no old file touched; a made-up normal-build account in the same client
started on Blue Alt, edits arrived after 2.5 to 5.0 s in both directions, a config chosen for it from the other one after 4.3 s; its files are deleted again.
The owner's alts (TOTBALT1 to 4) run in another folder: nothing of them is in this device's. NOT seen live: two real clients, the loader.

Lite Mode, slow clients, other players' bees, 2026-12-24 (owner: accounts at low FPS time out on the way, Lite Mode still lags, "delete the whole map if u
need to but keep collision", hiding players should hide their bees):
- Timeouts: Roblox simulates 1/15 s per frame at most (measured: a flight of 80 studs/s made 43 at 8 FPS, 27 at 5), so the time limits were too short.
  Flights and walks end when they get nowhere for a while, not after a fixed time; flights keep their speed (MaxVelocity x `Pace.slowness`). `Core/Pace.lua`
  is the clock for every wait on the character, the server or the game's screen (`Util.waitFor` too): never `os.clock()` for those.
- One module per thing, each reversible and counted by owner name, used by Lite Mode and by the single Less Lag switches: `Game/Scenery` (map invisible but solid,
  flowers parked with Parent = nil, other hives, a flat plate per field), `Game/BeeModels`, `Game/Characters`, `Game/Calm` (the game's endless animations: one function per
  game module replaced in its own table), `Game/GameSettings` (the game's settings menu: client cache AND server; the server call alone does nothing before a rejoin).
  Hide Players / Bees / Flowers / Decorations are undone when switched off now; older notes that call them permanent are out of date.
- Other players' bees: the game's own setting Hide Other Bees. The server stops sending them (113 messages a second -> 0) and sends all again when it is off.
- Own bees are not drawn in Lite Mode either (nothing needs a Vector bee's place any more, see "Collecting without stops"). Deleting is pointless: 41,000 flower objects gave back 9 MB of 1,872.
- `special.fpslimit`: FPS limit, never under 10.
- NEVER use Disable / Enable of `getconnections` results: on Delta Enable does not bring them back (it froze all bees in the owner's client). ScriptProfilerService works there
  and is the way to measure; frame times are cut off at 60.
Offline: scenes `slow` (with the old code every flight at 10, 5 and 3 FPS times out), `lite`; full round 81 ok. Live (totemoflol, the main, 5 accounts on one server, normal build 9511c1e):
lite off 38 FPS, 318 ms of scripts a second, physics 5.0 ms; on 60 FPS (the screen's limit), 121 ms, 1.9 ms; switched off again 0 of 14,569 objects different. Capped at 5 and 8 FPS:
474 studs in 6.2 s, 320 in 4.1 s. NOT seen live: the slow accounts themselves, a phone, how the empty map looks on the screen.

The main account (totemoflol) and config "Red Main", 2026-12-24 (owner: "make a new config for my main for efficient farming and progression, im a red hive"): 50 bees at
level 15 (13 Precise, 11 Spicy, 9 Vector), Dark Scythe, Demon Mask, 5.1T honey. Its old config "Atlas X" is untouched. What is left for it: Gummy Boots (100B, better than the
Coconut Clogs in everything), Heat-Treated Planter, Coconut Belt (7.5T); the route is those, no hive steps, nothing that rolls or uses up Royal Jelly on bees.
Honey a second there, 50 to 70 s each, buffs warm: Rose 15.6 and 11.6M, Strawberry 5.2M, Pepper 3.8 to 7.6M (it had farmed Pepper until then), so it farms Rose. The flames convert
in the field: the bag hardly fills in Rose. Mountain Top and Coconut were not measured (Mondo Chick, crab).
Seen live there for the first time, all working: Auto Planters (planted, a planter of last week adopted and harvested), Memory Match (4 pairs), Blender order, Instant Converter,
quests at Black, Brown Bear, Honey and Riley Bee. Fixed on the way:
- Auto Planters goes by the game's list (`GameModules.myPlacedPlanters`): what stands is adopted, a refused planting is known, harvest as soon as one is grown. Scene `standing`.
- Memory Match: a finished board stays below the screen and its inner grid counted as an open board, so every game after the first one was never played. Scene `memory`.
- `ClientStatCache:Get()` returns a NEW table after a conversion: fetch it for every reading. A kept one stands still and looks like a field that gives nothing.
- Open: flights to the Coconut Dispenser from the east (308, 3, 136) are sent back to (-114, 5, 273), as from the hives.

The Gifted Basic roll waits, 2026-12-24 (owner: "why is the basic bee gifted req so low its spending all my honey"; "it takes 10m a roll ... wait for
10-20b"): from 35 bees on it spent everything above 10M. Now (`Features/Hive/BasicBees.lua`) it begins at 20B honey and stops at 10B, then saves up to 20B
again; with Keep Honey above 10B: from Keep Honey + 10B down to Keep Honey. The Royal Jelly for it is bought (250k), the owned ones are left for crafting.
Older notes naming the 10M line are out of date. Offline scene `giftedroll` (fails on the old code). NOT seen live.

Quest farming stopped by one quest, 2026-12-24 (owner: "it says nothing to farm but i have riley bee activated and the quest is there"): seen live on the main,
the loop failed every 5 s. `quest.Tasks` can be a FUNCTION of the stats (the Sticker-Seeker's quest) and `Game/QuestData.lua` took it for a list, so whoever
has that quest open got no quest farming at all. It is called now, and a quest that cannot be read counts as one without tasks.
Read live: Riley and Bucko Bee ask for pollen, goo, mobs, "Collect Tokens" with Tag "Red Ability" / "Red Boost" / "Rage" / "Bomb" / "Strawberry" (blue alike), "Use
Items", "Use Toy" (the field boosters), petals, ants. "Collect Items" has `Item`, and `Source = "Planter"` when only planters count.
Also changed (`Features/Quests/QuestFarming.lua`):
- Such a token is picked up first next to the other task, or in the field farmed anyway (`plan.tokens`, `along`); a fruit in the field that drops it.
  `TokenKinds.known(tag)` turns the quest's name into ours ("Red Ability" = all ability tokens).
- Ants count as the Ants switch (off by default): only the visit to the platform, unless Auto Ant Challenge is on.
- With nothing to farm the Quests tab and the log name every open task and why it is skipped (switch off, giver not ticked, no mob up, bees, not doable).
Offline scene `tokentask` (fails on the old code).
Live (totemoflol, build 3ac4c92): Skirmish picked at the start, flown to Mushroom Field, its pollen 3.4M -> 42.7M of 313.8M in 106 s, no errors; the old build in the
same client had failed every 5 s. Honey there about 0.9M a second (Rose 12 to 18M): the quest pays 472.5M honey, a Red Extract and maybe a Gifted Diamond egg.
NOT seen live: the ladybug part, a token task, turning it in. The main's disconnect at 15:38 was "joined from another device" (DisconnectEvicted), no kick.

Quest items, donations, progress bars, 2026-12-24 (owner: "below quests section add like a progress bar thing"; "why is my spirit bear thing not working"):
- The main's Spirit Bear quest had one task left, 3 Cloud Vials to use, and no item was ever used for a quest. New switch Quests > Use Items
  (`autoquest.useitems`, off by default: it uses them up): an item of the hotbar (`GameModules.active`, read from PlayerActives), one at a time while Autofarm
  stands in a field, the next only when the quest counted the last. Food (EggTypes TreatValue): `Features/Quests/QuestFeeding.lua` since later that day.
- Wind Shrine: a quest gets its own item and amount (it was the item set in Extras). `WindShrineDonation` takes EggTypes keys ("CloudVial"), as the game's own
  window sends; "Cloud Vial" was sent before, also by Give Cloud Vials. The shrine
  takes ONE donation an hour, whatever it is (`StatTools.GetLastCooldownTime(stats, "WindShrine")`, seen live: a second one was refused, nothing lost); no trip before.
- Everything that needs no field (`along`) is done next to the first task with a field: tokens, items, donations, Memory Match, puffshrooms, ants.
- A `TaskManager:Loop` step that returns false ENDS the loop: Goo Comes From "Gumdrops" had never dropped one. Wrap such a step in a function.
- Quests > Quest Progress (`UI/QuestList.lua` on `UI/Bar.lua`, shared with the hive comps; `QuestFarming.overview`): the open quests of the chosen givers.
- A colour task ("White pollen") comes after those that name a field: it fills up along the way.
Offline scene `questitems`; the `look` test has quests to draw now.
Live (totemoflol, build aced336): 3 Cloud Vials used in 6 s, all counted; 9 s later at Spirit Bear, The Sky Over The Stump turned in and Space Oblivion taken in
one visit; 1000 Sunflower Seeds donated and counted; the bars read right; with the Coconut Crab up the white pollen was farmed in the Pumpkin Patch.
Build 20a020e: Pumpkin Patch pollen 2.9M a second at 3.4M honey a second (Rose 12 to 18M). NOT seen live: a donation after the shrine's hour, Gumdrops for goo.

Defaults, updates, cheapest first, 2026-12-24 (owner: "default config has 40 walkspeed and minimum tween speed ... auto starts at the home tab"; "always check
the github for a version, if the version is mismatched, i want it to kill itself and automatically execute the new version"; Auto Progression was "targeting diamond
drenchers, but its 4.44b, huge jump, then the next item after it is 75m, it should maybe be sorted by prices"):
- New players: walk speed 40 switched on, Flight Speed 1 (10 studs a second, slower than walking: 200 studs take about 20 s). Saved configs hold every setting, so
  they keep theirs (checked: a config of the build before). A fixed walk speed is a minimum now: gear or Haste that gives more counts (`PlayerMods.walkTarget`).
  The window always opens on Home; `ui.lasttab` is gone. The offline tests run with the old fast speeds unless `SHIPPED = true`.
- Version (the test build has its own number since later that day, see "Mini windows, accounts ..."): `src/Configuration/Version.lua`, written by the build script, which raises the last number when the sources are not those of the last build (`Build:` is their
  digest). Both bundles name it in their first line. For a bigger step write the number there and build.
- `src/Loading/Updater.lua` starts the new build in the copy's own place, the way Reload does (config saved, hidden window, Stop Everything carried over). When it looks and
  what it waits for: see "New versions" near the top. A build that does not start: `AtlasXBadVersion`, `AtlasX/start-error.txt`. Copies from 20a020e and older have no updater.
- For a live test by commit hash set `getgenv().AtlasXOptions = { AutoUpdate = false }` first, else the copy replaces itself with main's after a minute. Set it to nil afterwards.
- Cheapest First (`progression.cheapest`, default on, Progression > More Options; off = the route's order, honey-only items first). `AutoProgression.look`: the open items of the steps the
  route has come to in one list by honey price. The first that can be paid is bought. The goal (farmer, Next Goal, View Progress) is the cheapest one whose materials can be
  got to; the first that only lacks honey goes first when that comes in within 2 hours (`JUMP_HOURS`, at this account's honey an hour) or nothing cheaper can be got to. Honey is never held
  back for an item without its materials. A step without `Continue` is still finished before the next, one with `Bees` still waits.
- The farmer fetches only fruit that can be put to use (`Materials.toFetch`): what the item takes itself, and what the next 5 crafts take whose Royal Jelly is there; none while the
  Blender has work for over an hour. Without the Blender (15 badges) items with crafted materials are out of reach.
- Read live: a Honeycomb Belt is 75M honey, 50 Enzymes, 50 Glue, 25 Oil = 1,250 Royal Jelly, 2,500 Gumdrops, 2,500 Pineapples, 1,250 Sunflower Seeds and 10 h of Blender. Nothing buys Royal Jelly for
  crafting, so an alt stays at that goal for long and still buys the Drenchers when their honey is there.
Offline: test `update` (14 cases), scenes `cheapest` (the shop prices of the game) and `steps`, `goal` and `progress` with the switch off, `unload` (Home); full round 101 ok.
NOT seen live: all of it (the owner did not want his running script touched).

Mini windows, accounts, jelly, feeding, 2026-12-24 (owner: "theres starting to have too many buttons ... like u click on a button to open a config mini ui"; not public before Christmas is
over; Royal Jelly buying yes; levelling bees only for quests that want it; smarter materials "maybe"; an accounts tab "sure"). Version 1.1.0 (1.0.3 to 1.0.9 were test builds on the branch):
- Window: 10 tabs (Home, Farming, Combat, Quests, Progression, Planters, Hive, Extras, Accounts, Settings) instead of 13; 2,650 GUI objects at the start instead of 6,400, 720 connections instead of
  1,830. Mini windows are built when first opened and lie on each other (`Window:OpenOverlay` stacks). The search box shows a list of results with the way to each and goes there. Steps of a route
  have a mini window per kind (`Tabs/Progression.lua`, `BUILD`).
- The button that opens a mini window (owner, same day: "its too small now", they play with a finger): 38 x 28 px to be seen, 50 x 36 to be pressed (to the card's edge and the next row; was 22 x 24), rows 30 px
  high. A card with such a row has a wider right column (`Section:_openColumn`), the "?" of its other rows stand in the middle of it. Test `touch` presses its corners.
- Round button: starts at the LEFT edge since 1.1.3 (owner: "the icon being on the left is a little better"; it was the right one for a day), 40% down; the window leaves room for it (`Window:_buttonRoom`), goes to the
  right edge when the window is dragged there, always on top. The game's own menu opens at that edge, 200 px wide: while the window is hidden the button steps beside it (`Game/GameMenu.lua`). Saved as `ui.buttonspot`; the old places (`ui.buttonplace`) are forgotten.
- Test build with its own number (`Test/Version.lua`): pushed to `main` alone it reaches only the testers' copies (those of 1.0.2 still look at the normal build's number); `--release` gives the normal build the same number.
- Accounts (`Features/Misc/Accounts.lua`, `Tabs/Accounts.lua`): each copy writes `AtlasX/accounts/<player>.json` every 5 s and looks into `<player>.orders.json` every 2 s. Orders: stop / go on, convert, farm in a
  field (FarmState override "accounts", 45), use a config, reload, rejoin, join a server; nothing else is ever carried out, each once, for 60 s, only when given after that copy started. Only
  accounts whose executors share a workspace folder see each other.
- Buy Royal Jelly (`Features/Progression/JellyShop.lua`, `progression.buyjelly`, off): only for the goal's next order at the Blender (an hour of work at most), when nothing else for it is missing, up to
  `progression.jellylimit` honey per account. Read live: 250k for the first an account buys, 10k more for each one after it, 1M at most, so the 1,250 of a Honeycomb Belt are about 1.2B. A hive slot
  that costs less than all that jelly goes first.
- Feed Bees (`Features/Quests/QuestFeeding.lua`, `autoquest.feedbees`, off): "Raise 8 Bees to Level 8" (Mother Bear, `Type = "Have Bees"` with `Level`) gives Treats to the bees that lack least, a bee only
  when it can be raised all the way; "Feed 25 Blueberries" feeds that many, farming the fruit first when it is short. Treats are bought only when the whole task fits in `autoquest.treatlimit` (0). Read live:
  `stats.Honeycomb.x5.y4.Bond` counts from the first day, `BeeStats.LvlToTotalBond(8)` = 80,000, a Treat gives 10. Star and Atomic Treats have a TreatValue too: never fed.
- Use Materials (`Features/Misc/AutoItems.lua`): again when the buff has run out (`Buffs.GetStartTime`, `Dur`), not while a drink of its `OverriddenBy` list runs, never within its cooldown.
- First start on a device (`UI/Setup.lua`): two questions (hive colour, gear / quests). Only when there was no config at all and no Atlas config.
Offline: tests `panels`, `settings`, `button`, `roster`, `setup`, `update` ("other"), scenes `jelly`, `feeding`, `materials`, `routeui`.
Live (totemoflol, Delta, build 138f6b2, as a probe beside the copy that ran, which was not touched): the 10 tabs are built in 0.77 s, 70 mini windows open and close, no text cut off, no error; the search
takes 2 ms; the jelly, feeding and buff numbers come out right for that account (nothing was bought or fed). NOT seen live: all of it on a screen, a finger, a purchase of more than one jelly at once, a
feeding, two real accounts, a teleport into another account's server.
How such a probe works: load the bundle by commit hash with its last `run()` replaced by `return createRequire()`, `Library.new({ GuiName = "ToTProbe" })` and the tabs' modules with it, `window:_put` far off the screen, measure,
then `TaskManager:CancelAll()` and `window:Destroy()` of that same `require`. Without `Bootstrap` nothing farms, saves or hooks.

Field Choice tries the fields, 2026-12-24 (the owner asked for Farm Precise again; see "Farm Precise stays off" below): the main farmed the Pepper Patch, "Best Red Field" by `Game/FieldScore` (GeneralMultiplier 50,
the score was only ever fitted to fields with 1 to 4). Measured on it (totemoflol, 1.0.0, Rose and Pepper in turns, 150 s each, `Config.setLocal`, put back): Rose 11.0, 10.1, 3.1M honey a second, Pepper 4.4,
3.1, 9.6M: 8.05M against 5.71M in all, with 40 and 95 s of hive trips. Very noisy (a Scorching Star that runs, the bag): one short sample of a field says nothing, older notes with 50 s samples included.
- `Features/Farming/FieldTrial.lua`: the best three by the score are farmed in turn, three tries of 150 to 300 s each, the one with the most honey a second stays and is measured on (last 30 minutes count); a field
  is tried again after a day, all once more when the hive changed (5 bees, 10% levels, another collector). Quests, badges, boosted fields and other jobs do not count. `cache/fieldtrial-<player>.json`.
- `FieldScore` counts a GeneralMultiplier above 4 as 4 since then: the Pepper Patch still comes first for that hive, the Rose Field second (it was fourth, behind Coconut and Mountain Top, so "Best For My Bees" would
  not have tried it).
Offline scene `fieldtrial` (with that hive as read in the game). NOT seen live: the trial itself (the owner had changed account and game by then).

Collecting without stops, 2026-12-24 (owner: "why is it like pausing after collecting a token ... make it like smoothly collect the tokens without stuttering"), released in 1.1.8. Read and measured on the main:
- The worst of it was Triangles. `LocalFX.Triangulate` draws a Vector Bee's triangle anew EVERY FRAME, so a "Triangle" part lives 40 ms: the farmer picked one, it was gone, the character was halted, the next one,
  about 5 times a second for 3 s, 7 times a minute. Its corners are the spot of the token (fixed), the bee (flies 54 studs away from there in 3 s) and the CHARACTER, so walking to it also squeezed it flat. Never a
  target again: the switch is gone, `autofarm.farmtriangulate` stays in the format. Running away from it on purpose brings little more than leaving it alone (worked out on 71 s of the main's real drops). No other
  target kind is made anew each frame (checked: flames, bubbles, petals, crosshairs, fuzz bombs).
- The rest: it braked on every target and got its next order a frame or two later. The humanoid changes its velocity by about 750 studs/s a second, so a stop from 70 and back costs 0.2 s. A token is picked up at full
  speed as well (within about 4 studs; the client is told 0.15 s later).
- `Movement.to` with `flow`: MoveTo aims 12 studs past the target, the leg is over in the frame the target was passed within the tolerance, and the order STAYS until the next one. Whoever uses it gives the next order at once
  or calls `Movement.rest()`; `bounds` keeps the point it aims at in the field. Autofarm uses it for all targets that are not stood on (Tokens.HOLD) and for patterns of more than one point.
- `Tokens.nearest(..., motion)`: what is reached soonest, turns counted, instead of what is nearest. Left out: tokens already picked up (they rise and lie on their side for 0.8 s, still solid: `UpVector.Y < 0.97`) and
  those gone before the character is there (in their last 2 s they fade up to 0.75: `CollectiblesAnimator`).
- Petals (`LocalFX.PluckedPetal`, `Buffs["Petal Buffs"]`, `PetalTypes`): a Bloom that pops lets three fly every few seconds, a big one over a hundred at once. Up in 0.3 s, straight down until 2 s, caught by running under it at
  any height, then it floats for 0.5 s more. Each colour is a buff of 8 s, x1.25 to x2 pollen of its colour (Red, Blue, White), x2 to x3 flame / tool / bomb / bubble / bee pollen, crits, and 40 to 60% instant conversion; it
  grows with every further one of the colour up to 100. So they come before tokens (`Tokens.TIER`), are listed only once they fall (the first 0.3 s are the way there) and only when they can still be reached.
- Flames only fill Flame Heat (standing near them; `TileGrid` icon 4097473201, x1.2 to x2 red pollen): it is full nearly all the time, so nothing to gain there. A shot on a purple Precise target uses all of it up.
- A trip to a field is broken off when another field is wanted meanwhile (`Autofarm.run`), and Field Choice looks again the moment a try ends (`FieldTrial.ended`): it flew to the old field first.
Live (totemoflol, Delta, 20 to 24 FPS, only the time it farmed inside the field, walk speed 70): 1.0.0 in the Pepper Patch, 217 s: 41.5 studs a second, standing 11%, under half speed 40%, 77 of 149 tokens a minute, triangles 244
square studs. 1.1.7 there, 131 s: 59.4, 3%, 11%, 91 of 144 (52% -> 63% of the tokens); in Rose and Strawberry, 424 s: 59.6, 1%, 9%, 97 of 158. Triangles 594. Petals that fell in its field: 29 of 70 caught with 1.1.6, 339 of 483 with 1.1.7 (bursts
of a hundred at once in it). Honey a second in the Pepper Patch 13.0M before, 20.0M after, Strawberry 19.3M with two blooms, Rose 11.2M: noisy, a star or a bloom changes it more than this does. The hub's own farming loop costs 7.5 ms a second. The
field trial ran there for the first time, with the trips to the hive: Pepper Patch 9.7M, Rose Field 9.1M, Strawberry Field 18.4M a second.
Offline scene `flow` (drops, flames, triangles and petals as on the main): 48 -> 64 studs a second, 93 to 101 -> 139 to 158 tokens a minute, petals 17 -> 38 of 45. The offline character has that inertia now, so walking tests
are stricter than before.
Two sessions can share Superbia: it shows whichever client connected last, so read the player's name before every step.

Rejoin, sprinkler, names, 2026-12-25 (owner: "run tothub and continue farming"; "if anonymous mode is on, the users in accounts tab also get changed to prevent user leaks"), 1.1.9:
- Auto Rejoin ended a night: DisconnectConnectionLost at 06:48:48 after 6.9 h (stalls and a last server message at 06:47:41: the device's network was gone). The record is written every 15 s after such a loss and stopped there: the
  teleport went out 5 s later, it ends the script, and the new server was never reached. Now it waits for the network first (`Env.httpGet` of a small file, any HTTP answer counts), however long. A lost connection is tried for as
  long as it takes (30 s, later up to 5 min apart), a kick five times as before, `DisconnectEvicted` (joined from another device) not at all. What is queued for the other side tries its download for 10 minutes.
  `SessionLog.save()` writes the record right before each teleport, so the next `last-kick-<player>.txt` shows how far it got. That Delta runs what is queued after a rejoin is NOT known; the owner's `superbia/autoexec.lua` is empty.
- Sprinkler: at walk speed 70 the character was still running when it jumped and used the builder; the Supreme Saturator landed 12.8 studs off (8 count as placed) and was placed again every 1 to 2 minutes, 7 tries in 9 minutes.
  Now it stands still first, and a new sprinkler where the character stood counts wherever that is.
- Anonymous Mode: also the other accounts of this device (reports, autoload files) and the player followed. In the game "X", in ToT Hub's window "Account 1" (this one), "Account 2" ... in every text, whatever writes it:
  `Anonymous.cover(gui)` watches all labels of the window and the messages, so a new control needs nothing. Copying the log leaves them out as well. Not covered: the name tags over other characters, the executor's console, an
  exported config (`follow.player`).
Offline: scenes `rejoin`, `sprinkler` (both fail on 1.1.8), test `roster` (all tabs and mini windows searched for names).

Progression tried on the weak alt, 2026-12-25 (owner: "run on this acc and test progression, keep combat stuff off since its still too weak"; "default config should not use instant converter"), 1.1.11 to 1.1.13:
BJDHC1, 28 bees, config "Blue Alt", 16.7M honey; everything in Combat was off already except Fight Field Mobs (standing still when a mob comes), which stays on.
- It sat on the Brave Guard for good: that takes 3 Stingers, and `Materials` counted "Vicious Bee, mobs" as within reach although every hunt was off. What only a fight drops (`FIGHTS`: Stinger, Coconut) can be got to only while that
  fight is on, or a dispenser gives it. With it the goal became the Elite Blue Guard at once (tried live in the running copy). That mobs drop Stingers was a guess. The game SELLS them: 10 tickets each (`workspace.Shops.StingerShop`), a
  Magic Bean 20, a Gumdrop 1; nothing of ours spends tickets on that (they are what the Tabby Bee is saved for, 500), the owner has not been asked for it.
- A hive nobody owns shows 50 cells, open and "Empty" (read live), and so does the own one until its bees arrive after the claim. In that moment an egg "for an empty cell" would go onto a bee. `Hive.ready()` (claimed, and as many bees as
  the stats know) is asked before anything goes into a cell: Auto Progression, Hive builder, Basic bees, egg hatcher, bee roller. Use it for new ones. It has not been seen to happen in the game.
- Buy Royal Jelly (`progression.buyjelly`) is off by default, so the goal waited for 3 Royal Jelly (0.9M honey); the owner asked why it cannot buy it: on in "Blue Alt" since then.
- Solid things in the fields (owner: "cactus field has the portal thing which blocks the way, u can off its collision or go around"): the farmer walks straight at tokens. The arch of the 15 Bee Gate (`Gates["15 Bee Gate"].Frame`) has
  CollisionFidelity Box, so it is a solid box of 55 x 18 studs, 13 of them in the Cactus Field. `Game/Clearings.lua` makes such things passable (CanCollide false on this client, through `Overrides`, given back on unload) when a field is
  first farmed: `FieldDecos`, `Decorations.Misc`, the arches of gates, the portals. NOT the doors of gates, `Decorations.Stump` (floor of the Stump Field, reaches into Pineapple Patch), `Decorations.30BeeZone` (a hill), walls, fences: all
  read live, field by field. Offline scene `archway` (1.1.9 fetches 1 of 8 tokens under the arch, now 8).
- Instant Converter is off in the shipped defaults, as it was; "Blue Alt" had it on (set by Claude on 2026-12-23) and is off now.
Offline: scenes `nofights`, `arriving` (all fail on 1.1.9: 40 eggs used on a hive still arriving, 11 of them on bees).
- 1.1.12 (owner: "its not buying the rj, fix this first"): (1) Royal Jelly was only bought while the Blender stood still, also when it was all the goal lacked. (2) An order asked for while the same thing was being crafted was placed right after
  the claim: 10 Royal Jelly gone for an extract nobody needed (seen live). `Blender.askAgain` asks anew after a claim, a pass that needs nothing drops what an earlier one wanted (`Blender.forget`). (3) What a purchase puts on (accessory,
  collector, sprinkler, glider) is not in `ClientStatCache`: `Remotes.noteWorn` writes it in, else a cheaper guard would count as an upgrade over the one worn. Offline scene `oneorder` (fails on 1.1.11).
- 1.1.13: what is in the Blender counts for what is still to be got (`Blender.making`): while the last Soft Wax for the Blue Port-O-Hive was being made the goal jumped to boots that take 70 Royal Jelly (seen live). Jelly is not bought while a
  hive slot or egg costs less than all the jelly the goal takes; Buy Royal Jelly and the log say so now. Offline scene `making`.
- Live there: 3 Royal Jelly bought at once for 900k, 6 s later the Elite Blue Guard for 5M (it is on the character). Next: Blue Port-O-Hive, 12.5M and 30 Royal Jelly, which cost 13M by then.
- First update seen live: pushed at 13:42:33, noticed within 4 s, the trip to the Blender finished first, 1.1.11 started at 13:42:43 in 1.5 s and farmed on. After an update the old copy's modules still hang on the new handle
  (`update.Previous`): whoever walks through `getgenv().AtlasX.Reload` finds those first; start from `AtlasX.Window` instead.
Seen live for the first time: `Games/BSS/Loader.lua` picks the beta for that account and starts it in 3.2 s; a whole Memory Match by itself (3 pairs); the sprinkler of 1.1.9 stands at the first try, in two fields; the field trial there.

Vicious Bee in the field, 2026-12-25, 1.1.14: seen live on BJDHC1 (28 bees, hunts off, 1.1.13): a Vicious Bee (Lvl 8) on the Mountain Top killed the character twice within a minute, a bag of 640k with it (Target nil, so it is no field bug and
Fight Field Mobs does not see it; a thorn takes 33 health every few seconds). Probably what killed it there on 2026-12-24 at 11:47 too. `Safety.avoided`: a field with a Vicious Bee that has HURT the character (under 70% health beside it) is left
until that bee is gone, unless the player hunts it (level range, gifted only). It is about the bee that is there, not about dying: the owner's rule that deaths close no field stands. `Autofarm.collectTargets` asks for the field before every
target now (it went on for up to 40 of them). Offline scene `vicious` (1.1.13 stays there). Live: the same idea patched into the running copy sent it to the Pumpkin Patch and back when the bee had gone; 1.1.14 itself seen the same day (next paragraph).

Stingers and the Vicious Bee, 2026-12-25 (owner: "its targeting blue port o hive but the next item is belt bag which is 450k", then "dont make it buy stingers, its a huge waste, just on kill vicious bee and on kill spider mantis,
scorpions and werewolves"): the Belt Bag lacked only 3 Stingers and nothing brought any with the hunts off. The game sells them for 10 tickets; Claude bought 3 by hand and 1.1.15 had a switch for it. The owner does not want that: the
switch is gone again since 1.1.18. NEVER spend tickets on Stingers. Instead `Materials.FIGHTS` counts a Stinger as within reach while the Vicious Bee, Spider, Mantis, Scorpion or Werewolf is hunted (that those four drop them is the
owner's word). View Progress says why a cheaper item is passed over ("can't get Stinger yet", `AutoProgression.outOfReach`). Offline scene `stingers`.
- The old fight (walking round the bee in legs of 9 studs) at 5 FPS: stuck all the time, dead with a bag of 712k, about 60 health a second off the bee. Now `Features/Combat/ThornFight.lua` + `Hunter.huntBee`: a bag of 20% or more is converted
  first, the character stands beside the bee and steps out of the red circles, flies off below 60% health, comes back at 90%, leaves a bee it gets nowhere with (60 s and longer). The owner's "stand still in fights" stays for field mobs.
- Read live (level 6, Cactus Field, 21,000 health): the bee chases nobody and never leaves (NoTimeout; 45 minutes there); about 20 circles at a time all over the field on a grid of 4 studs (Particles "WarningDisk", 10 wide, 2.0 s), then
  the "Thorn" (up for about 1.5 s); AttackRadius 4.5 in `MonsterTypes["Vicious Bee"]`; a hit takes about 27. Hide Particles and Lite Mode let all effects through during this fight, else no circle would be seen.
- Seen live with the switches on (BJDHC1): a Mantis down in 16 s without a scratch; 7 Stingers in about 15 minutes (from which of them was not seen), so the goal became the Mondo Belt Bag by itself. NOT seen live: the new
  fight (1.1.18 runs there, but no Vicious Bee was hunted since). Offline scene `thorns` (the same pattern of circles) at 5, 14 and 30 FPS: 0 or 1 hits, no death.

Why this field, 2026-12-25 (owner: "i want it to show a reason like Farming Cactus Field (Quest) or (Materials)"): title bar, Mini Status, Home and Accounts show `Autofarm.statusText()`: Quest, Materials, Badge, Sprout, Boosted, Guiding Star,
Crab Is Up, Accounts Tab, Route, Best Field / Best Blue ..., Testing (field trial), Safer Field, Other Is Locked, Your Pick. `Runner.status()` stays plain: features compare it. A new `FarmState.setOverride` source needs a word in `REASONS` (Autofarm.lua). Offline scene `reason`.

Stuck mobs and drops, 2026-12-26 (owner: "sometimes the mobs get stuck, reenter field after 20s if the mobs dont die, but first it needs to check the level of
bees ... or just check if its getting hit, also after a kill on the mobs the script should always make the user stay for awhile to grab the tokens"), the first
two experimental features (test build 1.1.21, "(EXP)"; off in the normal build): Re-enter When A Mob Is Stuck (`combat.unstickmobs`) and Stay For Drops
(`combat.staydrops`), both in the mini windows of Fight Field Mobs and Hunt Field Mobs. A fight 20 s old in which no mob lost health for 6 s (so not a weak
hive's slow kill: "is it getting hit" is the test, not a guess from the bee levels) and none came within 22 studs of the player for as long (a mob
that comes at the player is not stuck) flies out of the field, 45 studs past its edge on the far side from the
mob, waits 3 s and flies back to the middle (`MobAvoidance.reenter`), twice in all for that mob (not twice a fight); then the old rules (Fight Field Mobs: left alone for 10 min;
Hunt: the spawner waits 10 min; it was 90 s, and on 1.1.21 live (BJDHC1) a Mantis in Pine Tree Forest that stayed out of the bees' reach then took about half
of 12 minutes: two trips, 90 s, again). After a kill (Fight Field Mobs: only when a mob was hit at all) `Features/Combat/Loot.lua` picks up the tokens round where the
mobs were: it waits up to 3 s for them, keeps on until none is left for 1 s, 15 s at most (Hunt picks them up whatever Collect Drops says). Found on the way:
resetting the "last in reach" clock after a trip made the lost-fight rule fly off to another field; it is left alone now. Offline scene `stuckmob` (both
builds): a still Werewolf at the edge gets two trips and is then left alone, a Ladybug that takes 50 s to kill is never sent out, its drops are picked
up; normal build unchanged. A kill that takes over 60 s still ends with the old "a chaser alive 60 s is winning" flight, before this rule could matter.
NOT seen in the game.

Hive Designer and Check My Account, 2026-12-26 (owner: "make a fake hive with cool background, the hive has all slots, and the red highlighted ones are the
ones that user hasnt unlocked ... by default, the original hive should be loaded ... if they put a bee on the ones they havent unlocked maybe turn it blue ...
pending, so if the slot gets unlocked, the thing will automatically farm for that slot aswell"; "add a diagnostic test, it tests for their hive level and bees then it
writes a full config for them"), both experimental (test build 1.1.22):
- `UI/HiveDesigner.lua` ("Design My Hive (EXP)" in the Hive tab, instead of Edit On My Hive, which the normal build keeps): a full-screen drawn hive of 50
  honeycomb cells (three turned frames each, like UI/Logo) on the Honey scene of UI/Backdrop, the bee list on the right. A cell shows the planned bee, else the
  real one, so at first it is the hive as it is. `HivePlan.look(state, bee, locked)`: red = not unlocked, blue = a bee planned on such a slot ("waits for slot"),
  yellow = to build, green = done. The lock decides first: `cellView` calls a player's own change "changed" even on a locked slot. Clear empties the drawing
  and the plan (designer-local "blank"), Undo brings both back, My Hive makes the bees there the plan. Nothing moves and the camera stays: farming goes on.
  The tab's grid takes the same colours in the test build (`HiveGrid` Scheme "designer"). A pending bee is built by Auto Build once the slot is unlocked
  (HivePlan.nextAction already waited for locked planned cells); slots are bought by Buy Hive Slots or Auto Progression.
- `Features/Misc/AccountCheck.lua` (Settings > Configs > "Check My Account (EXP)", mini window with Start / Stop and the step): reads the hive (bees, colours,
  levels, gifted), honey, planters, open fields; counts frames for 5 s; measures the three best fields by FieldScore for 35 s each as a Runner job (95, below
  Convert: a bag over 40% is made into honey first; a field with a mob is left out); then `AccountCheck.advise(facts, values)` changes a copy of the loaded
  config: Best For My Bees (field1 = the measured best), dig / sprinkler / tokens, boosters of the hive's colour, mobs and bosses by bees and average level
  (our guesses, table MOBS / BOSSES), the colour's route, quests (their fields farmed under 35 bees), Memory Match, planters when owned, puffshrooms from 35
  bees, Anti AFK, Auto Rejoin, Lite Mode under 25 FPS. Speeds, window, keys, the hive plan and everything that spends Royal Jelly on bees, tickets or rolls
  stay as they are. A dialog lists it all: Save And Use / Only Save / Cancel; saved as "Checked <day> <time>". About 90 s offline.
- `Beta.Skipped` is the null object for a left-out control (Section and now Row buttons follow the experimental rule; UI/Search records like Section).
Offline: scenes `hivedesigner` and `accountcheck` (both builds; the normal build has neither).
Live (BJDHC1, Delta, 1.1.22 BETA, 890 x 500): it updated itself 8 s after the push; Design My Hive opened through its button: 50 cells (22 red, 2 yellow for the
two planned bees, 26 plain, 28 bee signs), the honey scene, 38 FPS while open; Done closed it, window, round button and camera back, farming went on. The
normal build has neither button (offline only). NOT tried live: tapping cells and bees with a finger or the mouse, a blue cell, Check My Account (it moves
the character for about two minutes and was left for the owner to start).

Farm Precise stays off (asked for three times on 2026-12-24): the kick is a `Player:Kick` by the server, a decision and no error, and every try of ours to do without it was about being noticed later (speed, pace, fewer
touches). Claude does not tune it further, runs no kick tests and builds no rejoin round it. `misc.autorejoin` is for any disconnect; it is on in "Red Main".

Details of the f9b166d features:
- Sprinklers (`Features/Farming/Sprinklers.lua`): the sprinkler comes from
  ClientStatCache `EquippedSprinkler` (the owner's was "None"); Atlas
  handler 291 layouts around the field centre; Sprinkler Position for one
  sprinkler; placement checked by a `workspace.Gadgets` model named after
  the sprinkler with a "Base" part; logs `[Sprinkler OK/FAIL]`.
- Farm Settings target types (`Game/Tokens.lua`): balloons, leaves, marks,
  precise, precise mark, fuzz bombs, fireflies, blooms, petals,
  triangulate, coconuts, combo coconuts (+ Combo Amount), showers, meteor
  showers, from Atlas's readable watchers (original.lua.txt v687,
  handlers 212-220). Coconuts/showers are URGENT and HOLD. Tokens are
  collected anywhere in the field (Token Radius removed). Best guesses:
  target order, Combo Amount read from the disk's GuiAttach text.
- Face Settings (`Features/Farming/Face.lua`), from Atlas's face loop and
  handler 202. Atlas defaults (from the owner's atlas/default.json):
  method "Shift Lock", sldirection "South". The "Tidal Surge" check for
  balloons is skipped (protected). On mobile the LeftShift key press may
  not toggle shift lock; BodyGyro is the fallback.
- Use Red Cannon removed; tab letter icons removed; new AX badge
  (`UI/Logo.lua`, honeycomb hexagon from three rotated frames) on the
  toggle button and title bar.

No " !" is left in the shown tabs since 2026-12-23 (only the hidden Webhook tab has two). `Section:AddMissing` stays
for the next one.
Possible tween extras: fly high over mob areas; labels for hive, toy and
planter trips.

Sprout rarity colours (`Features/Farming/Sprouts.lua`, `PALETTE`) are
unconfirmed.

## Live testing (Superbia)

The SUPERBIA MCP server runs Luau in the owner's Roblox client (Delta).
`Eval` errors "No Roblox client is connected" when the game is closed; a
"403 Forbidden" is Superbia's own server refusing, not the game.

A dev loader is installed in the executor workspace:
- `AtlasX_Dev/run.lua` downloads main's `dist/ToTHub.lua` to
  `AtlasX_Dev/base.lua` (again when `getgenv().AtlasXDevRefresh = true`),
  swaps in modules from `AtlasX_Dev/overrides/` (file name = module path
  with "/" as ".", e.g. `Game.Movement.lua`), and exposes the module loader
  as `getgenv().AtlasXDevRequire`. Run it with
  `loadstring(readfile("AtlasX_Dev/run.lua"))()`.
- Test changes there before pushing; clear the overrides after pushing.
- Long-bracket strings in Eval drop the first newline; don't `:sub(2)`.
- Restore any config the tests change (e.g. `autofarm.enabled`,
  `autofarm.field1`).

## Build and tests

- `python3 Research/BSS/tools/atlasx_build.py Games/BSS` builds the TEST build: `src/Manifest.lua`, `Test/ToTHub.lua` and its number in `Test/Version.lua`. Run it
  after every change in `src/` or `Main.lua` (that raises the number); a rebuild of unchanged sources is byte-identical. `--release` also writes the
  normal build (`dist/ToTHub.lua`, `src/Configuration/Version.lua`) with the same number; `--check` says what is not up to date. The other games:
  `python3 Research/build.py ACO` / `IPG`, only when that game is to get something; the round tests them as they would be built now either way.
- Check syntax with `luau-compile` and lint with `luau-analyze` (official Luau release, `luau-ubuntu.zip` from the
  GitHub releases). Unknown Roblox globals are expected.
- `Research/BSS/tools/sim/` runs the whole of Atlas X offline: `LUAU=<path to luau> python3 Research/BSS/tools/sim/run.py --all`
  (about 140 jobs, four at a time, some minutes: do not change `src/` meanwhile). Bundles are built in memory from the sources, as a release would write them.
  `panels` opens every mini window and looks for cut-off texts, `settings` checks that every setting has a control the search finds, `upgrade` lets the build that is on
  `origin/main` now update itself to this one. One test: `run.py play --pre 'MINUTES = 1'`; the names are the files in
  `tests/`. `mock/` is Roblox (classes from the API dump, scheduler, layout, physics, services), `world.luau` a small Bee
  Swarm with stand-ins for the game's modules. Pictures: `run.py look --pictures DIR`, then `node draw.js out.png DIR/*.json`.
  It finds script errors, endless loops, leaks and layout mistakes. It says nothing about the real map, the server's
  answers or kicks: call a result from it "offline", never "tested in Roblox".

## Commits

End commit messages with the attribution footer the session gives you.
Keep commit messages focused on what changed in Atlas X.
