# ToT Hub

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/totemoflol/ToT-Nexus/main/Loader.lua"))()
```

The loader finds the game you are in and runs its script. In any other game it
lists the supported ones.

| Game | Script | File |
|---|---|---|
| Bee Swarm Simulator | ToT Hub | `Games/BSS/Atlas X Loader.lua` |
| Idle Potato Game | ToT Hub | `Games/Idle Potato Game/MainScript.lua` |

## Where things are

| Path | What it is |
|---|---|
| `Loader.lua` | The loader. Its address must not change. |
| `Loader/` | `Catalog.lua` (supported games) and `Interface.lua` (the window) |
| `Games/<name>/` | The scripts of each game |
| `Misc/BSS/AtlasX/` | The Bee Swarm script itself. Its address must not change. |
| `Misc/BSS/atlas/`, `Misc/BSS/tools/` | Atlas research, its build tools and its offline tests (`tools/sim/`) |
| `Projects/Idle Dinosaur/` | UI and design documents of the Idle Dinosaur game |
| `tools/` | Developer tools, and the old script library |
| `Whitelist.lua` | Global whitelist; the admin panel writes to it here |
| `Archive/Old Loader/` | The loader before version 2.0 |

## Adding a game

Put its files in `Games/<name>/` and add an entry to `Loader/Catalog.lua`.
