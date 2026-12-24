# ToT Hub

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/totemoflol/ToT-Nexus/main/Loader.lua"))()
```

The loader finds the game you are in and runs its script. In any other game it lists the supported ones.
In Bee Swarm it also decides which build an account gets: the beta for the user ids in `TESTERS`
(`Games/BSS/Loader.lua`), the normal one for everybody else. Both use the same configs. Running copies look for a new
version of their build every few minutes and restart into it. A new beta (`Games/BSS/Test/`) on `main` reaches the
testers; a release (`atlasx_build.py --release`, which also writes `Games/BSS/dist/`) reaches every player.

```
Loader.lua            start here; its address must not change
Loader/               the loader's parts
  Catalog.lua           supported games
  Interface.lua         the window
  Whitelist.lua         global whitelist (the admin panel writes to it here)
  Tools/                admin panel, import tool
Games/
  BSS/                  Bee Swarm Simulator
    Loader.lua            what the hub runs; picks the normal or the beta build by account
    dist/ToTHub.lua       the finished script in one file (generated)
    Test/                 the beta, one file and its version number (generated)
    Main.lua, src/        its source
    Hive Monitor/
  IPG/                  Idle Potato Game (MainScript.lua is what the hub runs)
  ACO/                  AFK Clone Obby
    Main.lua              what the hub runs, one file (generated)
    src/                  its source; the window comes from BSS/src/UI
  RB/                   RAGDOLL BEASTS (Fly.lua, run on its own; not in the hub)
Assets/               ToT.png, the badge on the toggle button
Research/             nothing in here is loaded by a player
  BSS/atlas/            recovered script and notes
  BSS/tools/            build script, offline tests (sim/), route recorder
  ACO/build.py          builds Games/ACO/Main.lua
  Idle Dinosaur/        UI and design documents
  Old Loader/           the loader before version 2.0 and its script library
Misc/                 one file that forwards the old Bee Swarm address to the new one
```

## Adding a game

Put its files in `Games/<name>/` and add an entry to `Loader/Catalog.lua`.
