# Atlas X

Atlas X is a readable, editable Bee Swarm Simulator script. It is a separate
script, not a copy of Atlas, but it follows Atlas closely:

- **Same config files.** Configs are read from and written to
  `workspace/atlas/<name>.json` in Atlas's layout (`autofarm`, `convert`,
  `combat`, `toys`, `vars`, ...), autoload uses Atlas's
  `atlas-<player>.json`, and imports follow Atlas's rules. An Atlas config
  can be loaded by Atlas X and the keys Atlas X shares with Atlas are written
  back where Atlas reads them. See [Config files](#config-files).
- **Same Auto Progression route format.** Routes are Atlas's list of
  `{Type, Data}` steps (`Purchase`, `Bees`, `Field`, `Codes`, ...) kept in
  `toys.route`, and route import/export uses the same JSON. See
  [Auto Progression routes](#auto-progression-routes).
- **Same UI layout.** A 30 px top bar, a 95 px icon sidebar, two-column tabs
  made of folders, and Atlas's control sizes, fonts, tab transparencies,
  tween timings, check marks, dropdown and modal layout, and tooltip. See
  [How the UI matches Atlas](#how-the-ui-matches-atlas).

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

Configs live in `workspace/atlas/<name>.json`, the same folder Atlas uses.
The first config is called `Atlas X`. Before each write the old file is
copied to `workspace/AtlasX/backups/<name>.json.bak`. Timers live in
`workspace/AtlasX/cache/`, and custom patterns in `workspace/AtlasX/patterns/`.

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
src/Configuration/       Info, Defaults (every setting + default), ConfigManager (configs, autoload,
                         autosave), AtlasFormat (Atlas config file layout <-> Atlas X settings)
src/Loading/             Bootstrap (start / unload / reload), Pacer (spreads UI work over frames)
src/UI/                  Theme, Library (window, tabs, sections), Controls/*, Console, Notify
src/Game/                BSS knowledge: Data (fields, toys, bees...), Remotes, Hive, Fields,
                         Movement, Tokens, Monsters, Toys, Input, Player,
                         GameModules (the game's own ReplicatedStorage modules), QuestData
src/Features/            one file per feature, plus Runner (job priorities) and Binder;
                         Progression/Route.lua reads and checks Atlas routes
src/Tabs/                one file per tab; Order.lua sets the sidebar order
tools/build.py           regenerates Manifest.lua and dist/AtlasX.lua
tests/                   mock Roblox world + offline tests (tests/run.sh)
```

## Making changes

- **Labels, sections, tab order:** `src/Tabs/<Tab>.lua` and `src/Tabs/Order.lua`.
- **Defaults:** `src/Configuration/Defaults.lua`. Saved configs are merged over
  the defaults, so a new setting appears with its default in old configs.
- **Which settings are shared with Atlas:** `src/Configuration/AtlasFormat.lua`
  (`SAME`, `RENAMED`, `SET_MEMBERS`). A setting that isn't listed there is
  saved in the config's `atlasx` block.
- **Behaviour:** `src/Features/<Area>/<Feature>.lua`. Features that move the
  character register a job with `Features/Runner.lua`. The job with the
  highest priority that is ready gets the character: claim hive 200,
  convert 100, Robo Bear Challenge 95, toys 90, Memory Match 88, wind shrine
  85, planters 80, hunter 70, puffshrooms 65, bug run 60, autofarm 10.
  Quest farming and Auto Progression don't move the character themselves:
  they choose Autofarm's field through `Features/Farming/FarmState.lua`. Background loops go through `Binder.toggle(flag, start, stop)`
  so they start and stop with their switch.
- **Add a feature:** create the module with `init(app)`, add it to
  `src/Features/Registry.lua`, add its settings to `Defaults.lua` and its
  controls to a tab.
- **Game data** (fields, toy cooldowns, planters, bees, field colours and
  bee gates, Memory Match games, RBC mobs, the default progression route and
  the progression item table):
  `src/Game/Data.lua`.
- After editing, run `python3 tools/build.py` to regenerate the bundle and
  manifest, then `tests/run.sh`.

Each module begins with `local require = ...`. The loader passes in its own
`require`, which resolves names like `"Core/Logger"` and caches modules per
launch, so a reload always starts clean.

## Loading behaviour

The window appears first, with a loading status. Tabs are built one at a time
(about 0.12 s apart). Inside a tab, controls are built until the frame has
used about 4 ms of CPU time, then the build waits a frame
(`Loading/Pacer.lua`: at least 6 and at most 24 controls a frame). Features
start one by one with a yield between them.
No configuration file is written until startup has finished, which stops a
half-built UI from overwriting a config. A 60 s watchdog finishes the
startup if something stalls. In remote mode the module downloads give up
after 60 s and report the failure. A load that has been stuck for over
2 minutes no longer blocks a new run: the new run takes over and the stuck
one stops before building anything. Reload goes through the same guarded
entry as a normal run, so a failed reload is reported and cleaned up.
Config names are checked before they are used as file names (load, delete,
autoload), and a config whose file is missing or damaged but whose `.bak`
copy exists is restored from the backup. Errors in a tab or feature are logged to the
Console tab and the rest keeps loading. Unload cancels every task, stops
movement, restores walk speed and jump power, saves the config and destroys
the GUI.

## Features

### Implemented

| Tab | Feature |
| --- | --- |
| Home | Live status (task, field, honey, honey gained, honey/hour, pollen, conversions, uptime), quick switches, Stop Everything, Convert Now, Reset Session Stats |
| Farming | Autofarm with 8 built-in patterns (Snake, Circle, Square, Diamond, CornerXSnake, Spiral, Random, Stationary) plus imported custom patterns; pattern size; auto dig; field rotation over 3 fields; token, bubble, flame and cloud collection with a radius; auto sprinkler placement; convert at a % of capacity, wait / stay timers, hive balloon converting, instant converters, Honey Mask while converting |
| Combat | Mob avoidance (jump), Vicious Bee and Windy Bee hunting with level limits, Stinger on Vicious, Demon Mask while fighting, timed bug runs over chosen fields; Puffshrooms (rarity filter, level range, highest level first, priority field, ignored fields, give-up timer, skips Coconut Field while the Coconut Crab is alive) |
| RBC | Robo Bear Challenge: fight Gold Cogmowers, Cogmowers, Cogturrets, Mega Mechsquitos and Mechsquitos (switch each), collect tokens between waves, auto start via Robo Bear, Auto RBC Mask and Auto RBC Tool, Auto Buy Upgrades and Auto Use Materials from a priority list |
| Quests | Turns in quests from chosen quest givers on a timer, or once on demand; Quest Farming (pollen, goo, defeat monsters, tokens, Memory Match and Puffshroom tasks, with a field choice per flower colour); Auto Progression on an Atlas-format route (Purchase steps buy and equip items, Bees steps buy hive slots and basic eggs up to a bee count, Field steps pick the farming field, Codes redeems promo codes; optional honey reserve and best-field-for-your-bees mode; route import, export and reset with Atlas's JSON and messages) |
| Planters | 3 planter slots (planter, field, hours), planting, harvesting, timers kept between sessions |
| Toys | Dispensers and toys with cooldown tracking (kept between sessions), Memory Match / Mega / Night / Extreme / Winter Memory Match with a solver, field boosters, Sticker Stacker, Wind Shrine donations, timed use of items (Gumdrops, Glue, Jelly Beans...) |
| Hive | Auto claim hive, buy hive slots (logs `Purchasing hive slot` for the Atlas Hive Monitor), hatch eggs into empty cells, Royal Jelly roller with bee / rarity targets, gifted requirement and a use limit, Gifted Basic mode |
| Misc | Tween or walk travel with speed, walk speed and jump power, anti-AFK, auto rejoin, disable dangerous touch triggers, disable pollen pop-ups, hide particles, code redeeming, Discord webhook reports with a test button |
| Config | Atlas-format configs in `workspace/atlas/` (load, save, create, Create Preset, delete with a second click to confirm), autoload for any username via `atlas-<player>.json`, import as `Preset N` and export via clipboard, reset to defaults, theme accents, toggle key, UI scale, window size, AX button, notifications, debug log, Reload, Unload |
| Console | Timestamped log with Clear and Copy |

### Best effort (game names not confirmed from the source material)

These use the standard Bee Swarm names but could not be confirmed from the
recovered Atlas data: the `GiveQuestFromPool`, `ClaimHive`, `ToyEvent`,
`PlayerHiveCommand("ToggleHoneyMaking")` and `ToolCollect` remotes. Toys are
used by walking to the platform and pressing E first; the remote is only a
fallback. If a remote is missing, the feature logs a warning instead of
failing. `src/Game/Remotes.lua` marks which names are confirmed.

The newer features also depend on details of the game that come from the
recovered Atlas data but have not been checked in a live server:

- **Quest Farming and Auto Progression** read the game's own modules in
  ReplicatedStorage (`ClientStatCache`, `Quests`, `ItemPackages`), as Atlas
  did. If the game changes them, quest farming logs a warning and does
  nothing, and Auto Progression tries the purchase without knowing the
  price. The built-in route and the progression item table (which item is a
  tool, sprinkler, glider, planter or accessory) are from general game
  knowledge, because Atlas's own default route is inside the protected code.
  An item that fails to buy 3 times is skipped.
- **Memory Match** looks for the board (a `GuiGrid` with `MemoryMatchGuiSlot`
  tiles and a `ChancesFrame.CountLabel`) and clicks tiles with `firesignal` /
  `getconnections` when the executor has them, or a mouse click otherwise.
  It reads what each tile shows from the tile's images and text.
- **Puffshrooms** are looked for in `workspace.Happenings.Puffshrooms`, with
  rarity and level read from the label text (`Epic Puffshroom`, `Lvl 12`).
- **RBC** uses the `RoundLabel` text to tell that a challenge is running and
  clicks through Robo Bear's dialog and start prompt. Upgrade and material
  names are typed in on the RBC tab, because the recovered data doesn't have
  the lists.

### Not included

Atlas had these, but the recovered material doesn't hold enough working
logic to rebuild them faithfully, so Atlas X leaves them out rather than
show controls that don't work: Blender, Auto Mutations, Star / Moon
amulets, Beesmas events (including Robo Party and Auto Progression's present
delivery), Sprouts, Stick Bug, Commando Chick / Mondo Chick / boss specifics,
Ant Challenge, and the online dashboard. Quest Farming skips quest tasks it
has no handler for (for example Wind Shrine donations, feeding and crafting).

In Auto Progression, `Event Bee` and `Present` steps are kept in the route
(so a route exported from Atlas X still works in Atlas) but are passed over
with a one-time warning, and a Purchase step that needs materials waits and
reports `Missing x<n>` instead of crafting them in the Blender. The Blue and
Red config presets, which Atlas downloads from its own server, are not
offered; Create Preset copies `atlas/default.json` (or Atlas X's defaults)
instead.

## Config files

Atlas X uses Atlas's files, folders and rules:

| File | What it holds |
| --- | --- |
| `workspace/atlas/<name>.json` | one config, as a JSON object in Atlas's layout |
| `workspace/atlas/default.json` | Atlas's template. It is never listed as a config and never written; a new config and Create Preset start from it when it exists |
| `workspace/atlas-<player>.json` | autoload: the text `"<name>.json"`, as Atlas writes it |
| `workspace/atlascache-<player>.json` | Atlas's cache. Atlas X doesn't touch it |
| `workspace/AtlasX/backups/<name>.json.bak` | Atlas X only: the previous copy of each config |

Rules taken from Atlas:

- **Names.** A name can't be empty, can't be `default` in any case, and can
  be at most 50 characters (`Invalid config name`, `Config name too long`).
  Atlas X also refuses `/ \ : * ? " < > |`, `..` and a leading `.`, so a
  name is always a plain file name.
- **Import.** The text must contain `{` and `}` and decode as JSON (`Invalid
  config data`, `Failed to import config`). `webhook`, `detected`,
  `toys.stackselect` and `toys.discardselect` are removed. The config is
  saved as the first free `Preset N` (`Imported config as Preset N`).
- **Delete.** The loaded config can't be deleted (`Cannot delete currently
  loaded config`), and Delete has to be clicked a second time within
  5 seconds.
- **Autoload.** Set Autoload writes `atlas-<player>.json` for the username in
  the box (your own by default). An empty username gives `Invalid username`.
- **Saving.** Nothing is written until startup has finished. A new config
  is written as soon as it has, so it shows in the list straight away.

How the settings map:

- **Shared with Atlas.** 42 settings use the same key in both scripts:
  - `autofarm.enabled`, `field1`, `pattern`, `farmbubbles`, `farmclouds` and `autosprinkler`;
  - Atlas's `convert.*` settings, and `combat.*`;
  - `autoquest.enabled`, `puffshrooms.enabled`, `memorymatch.mega` and `extreme`;
  - `rbc.*`, `planters.enabled`, `toys.stickerstacker` and `toys.windshrine`;
  - `vars.movement`, `tweenspeed` and `walkspeed`;
  - `webhook.enabled` and `url`.
- **Renamed.** Four Atlas X settings are written under Atlas's name:
  - `farmflames` → `autofarm.farmfires`;
  - the sticker method → `toys.stackmethod`;
  - the wind shrine item and amount → `toys.shrineitem` and `toys.shrineamount`.
- **Toy list.** Atlas X's toy list is written as Atlas's separate switches:
  - `toys.wealthclock`, `toys.sproutsummoner`, `toys.honeystorm` and `toys.meteor`;
  - `dispensers.*`;
  - `beesmas.stockings`, `snowmachine`, `candles`, `beesmasfeast` and `gingerbreadhouse`.
  The full list is in `src/Configuration/AtlasFormat.lua`.
- **Route.** The Auto Progression route is `toys.route`. `false` means the
  built-in route, as in Atlas.
- **Atlas X only.** Every other Atlas X setting goes in one `atlasx` block,
  which Atlas ignores.
- **Atlas only.** Keys Atlas X doesn't know (for example `beesmas.*` extras,
  `planters.method` or `face`) are kept and written back unchanged. Atlas X
  never writes a value over an Atlas value of a different type.

The first run copies any old Atlas X profiles from `workspace/AtlasX/configs/`
into `workspace/atlas/` in this format. `Default` becomes `Atlas X`, the old
autoload entry is carried over, and the old files are left in place.

## Auto Progression routes

A route is Atlas's JSON array of steps, kept in the config at `toys.route`.
`Data` is one value or a list:

```json
[
  {"Type": "Purchase", "Data": ["Jar", "Rake"]},
  {"Type": "Bees", "Data": 10},
  {"Type": "Purchase", "Data": ["Basic Boots", "Backpack"], "Bees": 10},
  {"Type": "Field", "Data": ["Sunflower Field", "Clover Field"]},
  {"Type": "Codes", "Data": ["somecode"]}
]
```

The route is walked in order and stops at the first step that still has work:

- **`Purchase`** buys each item that isn't owned yet, then equips it if
  "Equip after buying" is on. With `Bees`, the step waits until the hive has
  that many bees.
  - The item's category (tool, sprinkler, glider, planter or accessory) comes
    from the progression item table, and ownership from the player's stats.
  - An unknown item logs `Unknown progression item: <name>` and turns Auto
    Progression off, as Atlas does.
  - An item that costs materials waits with `Auto Progression (<item>): Missing x<n> <material>`.
- **`Bees`** hatches basic eggs into empty cells, buying them when there are
  none (`Buying basic eggs`), and buys hive slots (`Purchasing hive slot`)
  until the hive has that many bees.
- **`Field`** sets Autofarm's field to the last field in the list your bee
  count allows.
- **`Codes`** redeems each code once, in the main Bee Swarm place only.
- **`Event Bee`** and **`Present`** steps are kept but not run (see
  [Not included](#not-included)).

**Import** (Quests tab, Progression Route):

- It uses Atlas's checks and messages (`Route imported`, `Failed to import route`, `Invalid route data`).
- It accepts a bare route, a whole Atlas config (it takes `toys.route`), or `{"route": [...]}`.
- Importing clears the saved progress, as Atlas does.

**Export** copies the route in use (the built-in one if none was imported).
**Reset Route** goes back to the built-in route.

Routes from older Atlas X versions (`{"Type": "Rake", "Category": "Collector"}`
and `{"Category": "HiveSlot", "Until": 25}`) are converted on load.

## How the UI matches Atlas

These are read from Atlas's readable UI code and match it:

- **Window.** Tab content starts 30 px from the top and 95 px from the left,
  with split left/right panes. The scroll bar is 5 px and transparent.
- **Tab buttons.** White, at 0.96 transparency, 0.93 when hovered and 0.85
  when selected, with 0.15 s linear tweens. The tab name is indented after
  the icon.
- **Folders.**
  - A 25 px header with a three-space indent.
  - A coloured bar and an arrow that turns 90° / 180°, collapsing in 0.1 s.
  - `_G.uicolor` recolours folders and `_G.background` makes them
    translucent, as in Atlas.
- **Controls.**
  - Controls are 20 px high and 5 px apart; labels are 17 px.
  - GothamBold 13 buttons with a 4 px corner and a ripple on click.
  - Switches show a ✓ check mark.
  - Sliders have a 20 px bar whose indicator tweens in 0.08 s.
- **Dropdowns.** Items are grey GothamBold 14 with a three-space indent, and a
  selected item reads `   ✓ name`.
- **Selection window.** It sits at Atlas's position and size on a
  `27, 27, 29` background, with a 6 px scroll bar and Select all / Clear /
  Close buttons.
- **Tooltip.** Bottom right, dark and 0.3 transparent. The title is
  GothamBold 14 and the description GothamSemibold 13. It is removed after
  4 seconds.
- **Notifications** use the same dark box.
- **Console.** Ubuntu 14 text, with Atlas's red for errors and yellow for
  warnings.

Atlas builds most of its controls by cloning templates from its protected UI
library, so some exact colours (top bar, sidebar, folder and button
backgrounds), the default accent and the default window size couldn't be
read. In `src/UI/Theme.lua` those values are marked `[Atlas X]` (Atlas X's
closest match) and the read ones `[Atlas]`. The tab icons are letters chosen
by Atlas X.
The window can be resized from the bottom-right corner, and its size is
saved in the config.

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

The Atlas formats and UI values come from the readable handlers in
`Misc/BSS/atlas/recovery-work/named/pass5-named.lua`:

| Handlers | What they gave |
| --- | --- |
| 32 | config import |
| 33 | presets |
| 35, 39 | autoload |
| 36 | delete |
| 38 | name checks |
| 263 | the config and cache paths |
| 60, 61 | route export and import |
| 91 | the route walk, step types, the progression item table's categories and the messages |
| 233 | tooltip |
| 236 | building tabs, folders and the selection window (scroll bars, tab-button tweens) |

UI values also come from the editable UI factories in
`Misc/BSS/atlas/recovery-work/`. The code that uses them in Atlas X is new;
only the formats, names, messages and numbers follow Atlas.

## Tests

```
LUAU_BIN_DIR=/path/to/luau/bin tests/run.sh
```

The script runs 4 steps:

1. Checks the bundle is up to date.
2. Compiles every file with `luau-compile` (syntax check).
3. Lints the bundle with `luau-analyze`.
4. Runs 48 offline tests. They load the real `dist/AtlasX.lua` (or `Main.lua`)
   into a mock Roblox world with simulated time.

The tests cover progressive loading, claiming a hive, farming and converting,
switches, dropdowns and modals, config autosave and restore, fallback to the
backup when the config file is damaged, duplicate and concurrent runs,
unload, reload, toy cooldowns, the bee roller, the egg hatcher, buying hive
slots, Stop Everything, the webhook, the Vicious Bee hunter, planters, quest
farming (field tasks, colour tasks, Match Pairs), the Memory Match solver and
its cooldown, puffshroom filtering and farming, Auto Progression (buying in
order, equipping, best field, Bees steps buying basic eggs and hive slots,
Atlas route import/export and messages, unknown items turning it off,
skipping), the Robo Bear
Challenge (start, fight, upgrade pick, mask), and all three `Main.lua` modes,
plus download timeouts, invalid options, stuck-load takeover, guarded
reload, config-name checks, the missing-file backup restore, loop interval
errors, the startup pacer and number formatting. The Atlas-format tests load
an Atlas config and check that its Atlas keys are written back:
- the key mapping, the `atlasx` block and `toys.route`;
- import as `Preset N`, Create Preset, and refusing to delete the loaded config;
- `atlas-<player>.json` autoload;
- copying old Atlas X profiles into `atlas/`;
- the window's Atlas geometry (content offsets, tab transparencies, check
  marks, dropdown and selection-window layout).

The mock is a simulation, not Roblox. Passing
tests mean the code paths run as designed, not that every game remote
behaves as assumed.

## Change log

**Atlas formats and Atlas UI.** Every item was checked offline with
`tests/run.sh`: all 48 tests passed, the syntax check passed and lint was
clean. None of it has been run live.

| Files | What changed | Why |
| --- | --- | --- |
| `src/Configuration/AtlasFormat.lua` (new), `src/Configuration/ConfigManager.lua` | Configs are read and written as `atlas/<name>.json` in Atlas's layout. Autoload uses `atlas-<player>.json`. Import, names, delete and presets follow Atlas's rules. Old Atlas X profiles are copied over. A new config is written once startup finishes | Use the same config files as Atlas (handlers 32-39, 263) |
| `src/Features/Progression/Route.lua` (new), `src/Features/Progression/AutoProgression.lua`, `src/Game/Data.lua` | Auto Progression runs Atlas's `{Type, Data}` routes from `toys.route` (Purchase, Bees, Field, Codes) with Atlas's messages, and the progression item table is added | Use the same route format as Atlas (handlers 60, 61, 91) |
| `src/Tabs/Config.lua`, `src/Tabs/Quests.lua`, `src/Configuration/Defaults.lua` | Config tab gains Create Preset, autoload for any user, the delete confirmation and window size; route section gains Reset Route and a format note | Atlas's config and route controls |
| `src/UI/Theme.lua`, `src/UI/Library.lua`, `src/UI/Controls/*`, `src/UI/Notify.lua`, `src/UI/Console.lua`, `src/Core/Logger.lua` | Sizes, fonts, tab transparencies, tweens, folders, check marks, dropdown and modal layout, tooltip, console colours, resizable window | Match Atlas's UI (handlers 233, 236 and the editable UI factories) |
| `tests/mock/Roblox.luau`, `tests/run_tests.luau` | The mock gains basic eggs and accessories; tests are moved to the Atlas formats and 6 new ones are added | Cover the new behaviour |
