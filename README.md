# ToT Hub

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/totemoflol/ToT-Nexus/main/Loader.lua"))()
```

The loader finds the game you are in and runs its script. In any other game it lists the supported ones.

```
Loader.lua            start here; its address must not change
Loader/               the loader's parts
  Catalog.lua           supported games
  Interface.lua         the window
  Whitelist.lua         global whitelist (the admin panel writes to it here)
  Tools/                admin panel, import tool
Games/
  BSS/                  Bee Swarm Simulator
    Loader.lua            what the hub runs
    dist/ToTHub.lua       the finished script in one file (generated)
    Test/ToTHub.lua       the same with the beta features and its own settings (generated)
    Main.lua, src/        its source
    Hive Monitor/
  IPG/                  Idle Potato Game (MainScript.lua is what the hub runs)
  ACO/                  AFK Clone Obby (Main.lua: panel; Brain.lua: what to run and buy; Course.lua: finds and walks the courses)
  RB/                   RAGDOLL BEASTS (Fly.lua, run on its own; not in the hub)
Research/             nothing in here is loaded by a player
  BSS/atlas/            recovered script and notes
  BSS/tools/            build script, offline tests (sim/), route recorder
  Idle Dinosaur/        UI and design documents
  Old Loader/           the loader before version 2.0 and its script library
Misc/                 one file that forwards the old Bee Swarm address to the new one
```

## Adding a game

Put its files in `Games/<name>/` and add an entry to `Loader/Catalog.lua`.
