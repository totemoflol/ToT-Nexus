# Atlas X

Atlas X is a readable, editable Bee Swarm Simulator script that keeps the
Atlas layout: a 30px top bar, a 95px icon sidebar, two-column tabs made of
folders (sections), and the same switch / slider / dropdown / modal controls.
Every file is plain Luau. Nothing is obfuscated and nothing is downloaded
from third parties at run time.

## Running it

Paste one of these into your executor while in Bee Swarm Simulator.

**Single file (recommended).** `dist/AtlasX.lua` holds every module:

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/totemoflol/ToT-Nexus/main/Misc/BSS/AtlasX/dist/AtlasX.lua"))()
```

**Module by module.** `Main.lua` downloads each file from `src/` (8 at a time):

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/totemoflol/ToT-Nexus/main/Misc/BSS/AtlasX/Main.lua"))()
```

**Your own edited copy.** Copy `src/` to your executor's workspace as
`workspace/AtlasX/src/`, then run `Main.lua` with:

```lua
getgenv().AtlasXOptions = { Source = "local" }  -- LocalFolder defaults to "AtlasX/src/"
loadstring(readfile("AtlasX/Main.lua"))()
```

`AtlasXOptions.BaseUrl` points remote mode at a fork.

Running it again while it is loaded unloads the old copy first. Running it
while it is still loading does nothing and shows a notice. Press
**Right Shift** (change it in Config, Interface) or the draggable **AX** button
to show or hide the window. `getgenv().AtlasX.Unload()` and
`getgenv().AtlasX.Reload()` work from the console too.

Settings live in `workspace/AtlasX/configs/<profile>.json` (with a `.bak`
copy). Timers live in `workspace/AtlasX/cache/`, and custom patterns in
`workspace/AtlasX/patterns/`.

> **Compatibility:** tested only offline, against the mock Roblox
> environment in `tests/`. It has **not** been run in Delta or any other real
> executor yet. Executor functions are reached through `src/Core/Env.lua`,
> which falls back when a function is missing.

## Layout

```
Main.lua                 entry point: module loader, duplicate-run guard
dist/AtlasX.lua          generated single-file build (tools/build.py)
src/Manifest.lua         generated module list (used by Main.lua remote mode)
src/Core/                Env (executor shims), Services, Maid, TaskManager, Logger, Util, FileSystem
src/Configuration/       Info, Defaults (every setting + default), ConfigManager (profiles, autosave)
src/Loading/             Bootstrap (start / unload / reload), Pacer (spreads UI work over frames)
src/UI/                  Theme, Library (window, tabs, sections), Controls/*, Console, Notify
src/Game/                BSS knowledge: Data (fields, toys, bees...), Remotes, Hive, Fields,
                         Movement, Tokens, Monsters, Toys, Input, Player
src/Features/            one file per feature, plus Runner (job priorities) and Binder
src/Tabs/                one file per tab; Order.lua sets the sidebar order
tools/build.py           regenerates Manifest.lua and dist/AtlasX.lua
tests/                   mock Roblox world + offline tests (tests/run.sh)
```

## Making changes

- **Labels, sections, tab order:** `src/Tabs/<Tab>.lua` and `src/Tabs/Order.lua`.
- **Defaults:** `src/Configuration/Defaults.lua`. Saved profiles are merged over
  the defaults, so a new setting appears with its default in old profiles.
- **Behaviour:** `src/Features/<Area>/<Feature>.lua`. Features that move the
  character register a job with `Features/Runner.lua`. The job with the
  highest priority that is ready gets the character: claim hive 200,
  convert 100, toys 90, wind shrine 85, planters 80, hunter 70, bug run 60,
  autofarm 10. Background loops go through `Binder.toggle(flag, start, stop)`
  so they start and stop with their switch.
- **Add a feature:** create the module with `init(app)`, add it to
  `src/Features/Registry.lua`, add its settings to `Defaults.lua` and its
  controls to a tab.
- **Game data** (fields, toy cooldowns, planters, bees): `src/Game/Data.lua`.
- After editing, run `python3 tools/build.py` to regenerate the bundle and
  manifest, then `tests/run.sh`.

Each module begins with `local require = ...`. The loader passes in its own
`require`, which resolves names like `"Core/Logger"` and caches modules per
launch, so a reload always starts clean.

## Loading behaviour

The window appears first, with a loading status. Tabs are built one at a time
(about 0.12 s apart). Inside a tab, every 6th control waits a frame
(`Loading/Pacer.lua`). Features start one by one with a yield between them.
No configuration file is written until startup has finished, which stops a
half-built UI from overwriting a profile. A 60 s watchdog finishes the
startup if something stalls. Errors in a tab or feature are logged to the
Console tab and the rest keeps loading. Unload cancels every task, stops
movement, restores walk speed and jump power, saves the config and destroys
the GUI.

## Features

### Implemented

| Tab | Feature |
| --- | --- |
| Home | Live status (task, field, honey, honey gained, honey/hour, pollen, conversions, uptime), quick switches, Stop Everything, Convert Now, Reset Session Stats |
| Farming | Autofarm with 8 built-in patterns (Snake, Circle, Square, Diamond, CornerXSnake, Spiral, Random, Stationary) plus imported custom patterns; pattern size; auto dig; field rotation over 3 fields; token, bubble, flame and cloud collection with a radius; auto sprinkler placement; convert at a % of capacity, wait / stay timers, hive balloon converting, instant converters, Honey Mask while converting |
| Combat | Mob avoidance (jump), Vicious Bee and Windy Bee hunting with level limits, Stinger on Vicious, Demon Mask while fighting, timed bug runs over chosen fields |
| Quests | Turns in quests from chosen quest givers on a timer, or once on demand |
| Planters | 3 planter slots (planter, field, hours), planting, harvesting, timers kept between sessions |
| Toys | Dispensers and toys with cooldown tracking (kept between sessions), field boosters, Sticker Stacker, Wind Shrine donations, timed use of items (Gumdrops, Glue, Jelly Beans...) |
| Hive | Auto claim hive, buy hive slots (logs `Purchasing hive slot` for the Atlas Hive Monitor), hatch eggs into empty cells, Royal Jelly roller with bee / rarity targets, gifted requirement and a use limit, Gifted Basic mode |
| Misc | Tween or walk travel with speed, walk speed and jump power, anti-AFK, auto rejoin, disable dangerous touch triggers, disable pollen pop-ups, hide particles, code redeeming, Discord webhook reports with a test button |
| Config | Profiles (load, save, create, delete, autoload per player), import and export via clipboard, reset to defaults, theme accents, toggle key, UI scale, AX button, notifications, debug log, Reload, Unload |
| Console | Timestamped log with Clear and Copy |

### Best effort (game names not confirmed from the source material)

These use the standard Bee Swarm names but could not be confirmed from the
recovered Atlas data: the `GiveQuestFromPool`, `ClaimHive`, `ToyEvent`,
`PlayerHiveCommand("ToggleHoneyMaking")` and `ToolCollect` remotes. Toys are
used by walking to the platform and pressing E first; the remote is only a
fallback. If a remote is missing, the feature logs a warning instead of
failing. `src/Game/Remotes.lua` marks which names are confirmed.

### Not included

Atlas had these, but the recovered material doesn't hold enough working
logic to rebuild them faithfully, so Atlas X leaves them out rather than
show controls that don't work: Auto Progression, Memory Match, Blender,
Robo Bear Challenge, Auto Mutations, Star / Moon amulets, Beesmas events,
Puffshrooms, Sprouts, Stick Bug, Commando Chick / Mondo Chick / boss
specifics, quest-directed farming (farming the field a quest asks for) and
the online dashboard.

## Where the behaviour comes from

The original Atlas is Luraph-protected. It was **not** decrypted,
devirtualised or bypassed for this project. The earlier recovery passes in
`Misc/BSS/atlas/` were used only as a reference for things a user can see:
UI geometry and control types, the settings categories, feature names and
groupings, game remote names and paths. They also described small routines
such as the activate-button press, number abbreviation and the hive balloon
reader, which were rewritten here. The recovered Pass 5 output can't run
(about 135 of 439 functions are missing, including the main chunk), so none
of it is copied. Everything else (movement, patterns, the job runner,
planters, rolling and so on) is original code.

## Tests

```
LUAU_BIN_DIR=/path/to/luau/bin tests/run.sh
```

The script runs 4 steps:

1. Checks the bundle is up to date.
2. Compiles every file with `luau-compile` (syntax check).
3. Lints the bundle with `luau-analyze`.
4. Runs 24 offline tests. They load the real `dist/AtlasX.lua` (or `Main.lua`)
   into a mock Roblox world with simulated time.

The tests cover progressive loading, claiming a hive, farming and converting,
switches, dropdowns and modals, config autosave and restore, fallback to the
backup when the config file is damaged, duplicate and concurrent runs,
unload, reload, toy cooldowns, the bee roller, the egg hatcher, buying hive
slots, Stop Everything, the webhook, the Vicious Bee hunter, planters, and
all three `Main.lua` modes. The mock is a simulation, not Roblox. Passing
tests mean the code paths run as designed, not that every game remote
behaves as assumed.
