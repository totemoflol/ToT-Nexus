# ToT Hub

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/totemoflol/ToT-Nexus/main/Loader.lua"))()
```

The loader finds the game you are in and runs its script. In any other game it lists the supported ones.
In Bee Swarm it also decides which build an account gets: the beta for the user ids in `TESTERS`
(`Games/BSS/Loader.lua`), the normal one for everybody else. Both use the same configs. A new beta
(`Games/BSS/Test/`) on `main` reaches the testers; a release (`atlasx_build.py --release`, which also writes
`Games/BSS/dist/`) reaches every player.

Every game has its own version number. Running copies look at `main` every 20 seconds and restart when the number of
their own game (and build) is another one, so a push for one game leaves the others alone.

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
  IPG/                  Idle Potato Game
    MainScript.lua        what the hub runs, one file (generated)
    Version.lua           its number (generated)
    src/                  its source
  ACO/                  AFK Clone Obby
    Main.lua              what the hub runs, one file (generated)
    Version.lua           its number (generated)
    src/                  its source; the window comes from BSS/src/UI
  FTF/                  Flee the Facility
    Main.lua              what the hub runs, one file (generated)
    Version.lua           its number (generated)
    src/                  its source; the window comes from BSS/src/UI
  LT2/                  Lumber Tycoon 2 (started again: Home, Player, Game, Property, Auto Buy, item teleport)
    Main.lua, Version.lua, src/   as above
  RB/                   RAGDOLL BEASTS (Fly.lua, run on its own; not in the hub)
Assets/               ToT.png, the badge on the toggle button
Research/             nothing in here is loaded by a player
  BSS/atlas/            recovered script and notes
  BSS/tools/            build script, offline tests (sim/), route recorder
  build.py              builds the scripts of ACO, FTF, LT2 and IPG and raises their numbers
  Idle Dinosaur/        UI and design documents
  Old Loader/           the loader before version 2.0 and its script library
Misc/                 one file that forwards the old Bee Swarm address to the new one
```

## Adding a game

Put its source in `Games/<name>/src/`, add it to `GAMES` in `Research/build.py` and to `Loader/Catalog.lua`. For updates by
itself it starts `Loading/VersionWatch` like `Games/IPG/src/Main.lua` does.
