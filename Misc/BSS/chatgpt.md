# Atlas X: brief for ChatGPT

You are implementing the features that Atlas X still shows dimmed with a " !"
(missing). This file tells you what is known about each one, how the code is
laid out, and what "done" means. Read all of it before you change anything.

Everything is for the owner's private use. The game is Bee Swarm Simulator
(Roblox, Luau, run through an executor).

## 0. Hard rules

1. Work only in `Misc/BSS/AtlasX/src/`. `Misc/BSS/AtlasX/` holds Lua only: no
   notes, docs or research files in it. This file lives outside it on purpose.
2. Never edit `src/Manifest.lua` or `dist/AtlasX.lua` by hand. They are
   generated (section 5).
3. Never touch the original Atlas inputs: `Misc/BSS/atlas/original.lua.txt`,
   `pass5-loadspread.lua.txt`, `recovery/`, `recovery-work/` (except as
   reading material), and the V3 loader `recovery/atlas-loader-v3.lua`.
   Atlas X is never merged into Atlas.
4. Do not copy Atlas code. Read what it does, then write Atlas X's own version
   that behaves the same. Where the behaviour is only in the protected part of
   Atlas (section 3), design it from the game itself and say plainly that it is
   a best guess.
5. Atlas X never reads or writes Atlas's own files (`atlas/` folder,
   `atlas-<player>.json`). Settings are saved only in `AtlasX/configs/`.
6. User-visible text must not mention the other script. "Atlas X" is the
   product name and may appear. Code comments may name Atlas handlers.
7. Put no model names, assistant names or tool names in any file or commit.
8. State honestly what you checked offline and what you did NOT test in the
   game. You cannot run Roblox. Nothing you write counts as tested live until
   the owner runs it. Never write "tested" for something that was only
   compiled.
9. Do not guess game data (remote names, argument shapes, object paths,
   property names). Take them from the readable Atlas handlers (section 3),
   from existing Atlas X modules that already use them, or mark the value as
   UNVERIFIED in a comment and make the feature fail soft (log a warning, do
   nothing) when the object is not there.

## 1. Load time and speed (the owner's main concern)

Atlas X must not freeze the game when it loads, and must not stutter while it
runs. The owner's device runs the game at 13-19 FPS while farming, so every
millisecond counts.

- `init()` of a feature only REGISTERS things (a Runner job, a
  `Binder.toggle`, a `Config.onChanged` listener). No scanning of workspace,
  no waiting, no remote calls, no file reads at init.
- Build UI only through the section API. Every control creation calls
  `Pacer.step()` for you (`src/Loading/Pacer.lua`), which spreads the work
  over frames. Do not create Instances yourself in a loop outside that API,
  and do not build big lists at load; fill dropdowns lazily or from a static
  table in `Game/Data` style modules.
- Never `require` a game module (ReplicatedStorage ModuleScripts) in code that
  can run while tabs are being built. It lowered the thread's permissions once
  and broke the Toys tab ("lacking capability Plugin"). Require game modules
  lazily, inside a feature's run function, wrapped in `pcall`.
- No `workspace:GetDescendants()` in loops or per frame. Find the one folder
  you need once, cache it, listen to `ChildAdded`/`ChildRemoved` if you must
  track changes, and re-validate cached instances with `.Parent`.
- Loops: use `task.wait` with a sensible interval (0.1 s or more unless a
  feature really needs a frame). Never busy-loop. Prefer events to polling.
- Avoid garbage in hot paths: no tables or closures created per frame, no
  string concatenation per frame, no `ipairs(list:GetChildren())` every frame.
  Cache results for 0.1-0.5 s where freshness does not matter.
- Every feature must clean up when switched off: `Binder.toggle(flag, start,
  stop)` calls `stop`; disconnect connections, cancel tasks, destroy what you
  made. `TaskManager` (`Core/TaskManager.lua`) accepts threads, connections,
  Instances, tables with `Disconnect`/`Destroy`, and functions.
- Total budget: a feature may spend at most about 1 ms per call in the
  farming loop. Measure by reasoning about the work, not by guessing.

## 2. How Atlas X is built (read the code, these are the entry points)

All paths are under `Misc/BSS/AtlasX/src/`.

- Every module starts with `local require = ...` and requires by path:
  `local Config = require("Configuration/ConfigManager")`. A module returns a
  table. Add a new module = add the file; the build picks it up.
- `Features/Registry.lua` lists the feature modules that are loaded (in start
  order). A new feature module needs a line there and an `init()` function.
- `Features/Runner.lua`: priority job runner. A feature that MOVES the
  character registers a job: `Runner.register({ Name, Priority, Flag, Ready,
  Run, StuckWatch })`. Only one job controls the character at a time. `Run`
  must call `Runner.shouldContinue(job)` between steps and return when it is
  false. Priorities in use: claim hive 200, convert 100, RBC 95, toys 90,
  Memory Match 88, wind shrine 85, Blender 82, planters 80, hunter 70, boss 68,
  puffshrooms 65, bug run 60, follow 55, autofarm 10. Trip jobs (walking to a
  toy or NPC) should set `StuckWatch = true` and use exponential back-off after
  a failed trip (see `Features/Toys/Dispensers.lua`, `MemoryMatch.lua`).
- Features that do NOT move the character (item use, rolling, webhooks) run as
  loops started by `Binder.toggle(flag, start, stop)` (`Features/Binder.lua`)
  and kept in `TaskManager`. Examples: `Features/Hive/BeeRoller.lua`,
  `Features/Misc/AutoItems.lua`.
- `Features/Farming/FarmState.setOverride(source, field, priority, reason)`
  sends Autofarm to another field (quests use priority 20, sprouts 40).
- Settings: `Configuration/Defaults.lua` holds every setting under
  `category.key`. A control's `Flag = "category.key"` binds it. Read with
  `Config.get("a.b")`, react with `Config.onChanged("a.b", fn)`. Every new
  setting needs a default in `Defaults.lua`, or the UI check ("all UI flags
  have defaults") fails.
- Config file format: `Configuration/AtlasFormat.lua` maps Atlas X settings to
  Atlas's config keys (`SAME`, `RENAMED`, `SET_MEMBERS`, `CONVERTED`). A
  setting that Atlas also has should use Atlas's key (the table in section 4
  gives the key where it is known). A setting with no Atlas slot goes into the
  `atlasx` block automatically, so you only touch `AtlasFormat` when you are
  using an Atlas key. Keep value types equal to Atlas's; a differing type needs
  `CONVERTED`.
- Game access: `Game/Remotes.lua` (`Remotes.event(name, ...)`, `purchase`,
  `equip`, `useItem`, `setPlayerSetting`), `Game/Movement.lua`
  (`Movement.to(position, options)` tween, with `options.shouldContinue`),
  `Game/Player.lua`, `Game/Fields.lua`, `Game/Bosses.lua` (timer labels),
  `Game/Monsters.lua`, `Game/Tokens.lua`, `Game/Toys.lua` (walk to a toy and
  activate it).
- UI: `src/Tabs/<Tab>.lua`, one file per tab. A missing control is drawn by
  `section:AddMissing(kind, name)` (shown dimmed with " !"); a folder where
  every control is missing is `{ Missing = true }` in `AddSection`. To
  implement a feature, REPLACE its `AddMissing` with the real control
  (`AddSwitch`, `AddDropdown`, `AddSlider`, `AddButton`, `AddTextbox`,
  `AddLabel`; see neighbouring controls for the exact options) and remove
  `{ Missing = true }` when the folder now works. Keep the Atlas order of
  controls.
- Logging: `Logger.info/success/warn/error`. Use `[Name OK]` / `[Name FAIL]`
  style messages for actions that can fail, like `[Sprinkler OK]`.
- Look at `Features/Toys/WindShrine.lua` (a Runner job) and
  `Features/Hive/BeeRoller.lua` (a Binder loop) first. Match their style.

## 3. Where Atlas's own logic is (the research)

Atlas's readable handlers are in
`Misc/BSS/atlas/recovery-work/named/pass5-named.lua` (65k lines; the same
program as `original.lua.txt` with some variables renamed). Each handler is
`atlasVmHandlers[N] = function(...)`, with a comment line above it naming it.
Search `atlasVmHandlers[N]`.

What is NOT available: the protected part. In the named file it shows up as
`__untranslated("junk")`, `__badjump(...)`, `coroutine.wrap(U)(__vm(E), ...)`
and `u4`/`u5` upvalues that are workers defined elsewhere. For many toggles
the handler is only a wrapper: it checks that no conflicting worker runs,
turns "Stop Everything" on, and starts the worker `u4`, whose body is
protected. Do not try to defeat that protection; the repo rules forbid it.
What a handler's string literals and config keys tell you (game object names,
remote names, messages) is fair to use, and is listed below.

Three levels of evidence are used in section 4:

- READABLE: the handler body is mostly translated. Read it and port the
  behaviour.
- PARTIAL: wrapper and string literals are readable, the main body is not.
  Use the names found, design the loop yourself from the game.
- PROTECTED: nothing useful; design from the game. Say so in the comment.

To inspect the game live you need the owner; ask them for exact dumps (a short
Luau snippet that prints the object, its children and properties, or the text
of a remote call recorded while they do the thing by hand). Write the
snippet, say what it prints, and wait. Never invent the result.

## 4. The features, with what is known

Config keys are Atlas's, found in the named file (`config.<group>.<key>`). If a
key is listed, use it for the setting (see `AtlasFormat`); otherwise choose a
new Atlas X key.

Group the work by tab. Do the cheap, well-evidenced ones first.

### 4.1 Toys tab

| " !" control | Evidence | What is known |
| --- | --- | --- |
| Wind Shrine Favour | READABLE, handler 66 (line 2887) | Reads the shrine's favour from `WindShrine` / `WindyFavor` and shows `Favour: <value>` in a label. Atlas X already has the shrine donation; add a label that updates cheaply (event or 5 s poll). Handler 128 (line 29393) is the donation, which Atlas X already mirrors. |
| Stickers To Stack, Auto Delete Stickers, Stickers To Delete | PARTIAL: handlers 294 (stacker, line 53834), 293 (delete, line 53789), 62 (list builder, line 2781), 64 | Config keys `config.toys.stackselect`, `toys.stackmethod`, `toys.discardselect`, `toys.stickerstacker`, `toys.discardstickers`. Delete uses remote `StickerDiscard`, stickers named like `Star Sign`, `Cub Skin`; message `No stickers selected`. The list of stickers comes from the game's sticker stats. Atlas X's stacker is in `Features/Toys/StickerStacker.lua`; extend it. |
| Booster Field Blacklist | PARTIAL: handlers 125 (line 27792), 327, 328 | `config.boosters.allowed` is a set of fields the field boosters may use (`Blue Field Booster`, `Red Field Booster`, `Field Booster`). Atlas X's dispensers are in `Features/Toys/Dispensers.lua`. |
| Nectar Condenser (Auto Nectar Condenser, Nectars) | PARTIAL: handler 126 (line 28888) | Keys `config.toys.nectars` (a set of nectar names, must have at least one, else notify "You must select at least one nectar" and switch it off) and `config.toys.nectarcondenser`. It runs at most once per 60 s (`time.condenser`), then handles each nectar in its own task. The per-nectar body is protected: find the condenser toy, its remote and the nectar amounts in the game. Nectar names: Comforting, Motivating, Satisfying, Refreshing, Invigorating (see handler 131 and 71). |
| Auto Moon Amulet, Moon Amulet Stats | PARTIAL: handler 312 (line 60356), wrapper 58 | Keys `config.amulet.moon`, `config.amulet.star`. Uses "Moon Amulet Generator"; messages "Found Moon Amulet", "Failed to get info for Moon Amulet", "No amulet config set", "You need ... Moon Amulet". Stat parsing (e.g. "+Passive:", percentages) is in handlers 314-316 (amulet types: King Beetle, Cog, Stick Bug, Shell, Ant). Loop: generate, read the result's stats, keep it if the chosen stats match, else regenerate. |
| Auto Star Amulet, Star Amulet Stats | PARTIAL: handler 313 (line 60503), wrapper 57 | Same as Moon, with "Star Amulet Generator" and "Supreme Star Amulet" ("Supreme"); `config.misc.rolldouble` (Roll Double) is read here. |
| Auto Mutations | PARTIAL: handler 306 (line 58562), wrapper 53 | Wrapper rule: refuses to start while Auto Moon Amulet, Auto Star Amulet, Auto Royal Jelly or Auto Gifted Basic runs (notify "Auto X is still running", switch itself off) and turns Stop Everything on while it runs. Literals: `PlayerSettingsEvent` with `RollToMutation`, `Honeycomb`, `Bitterberry`, `Neonberry`, `ConstructHiveCellFromEgg`, `DiscoveredBees`, `EggUses`, `Totals`, messages "No mutations selected", "No bees selected", "Bee is not radioactive", "Failed to feed bee", "Not enough ..." . Atlas X already has Royal Jelly and Gifted Basic in `Features/Hive/BeeRoller.lua` and `EggHatcher.lua`; reuse the same helpers and the same mutual-exclusion rule for all hive-roll jobs. |
| Roll Double | PARTIAL | `config.misc.rolldouble`, read by the Star Amulet handler (313). |
| Auto BQ Delete, Auto BQ Buy | PARTIAL: 50 hits for "BQ" | Keys `config.misc.bqdel`, `bqdelconf`, `bqbuy`, `bqbuyconf`; handler 235 (lines 42195-43606; RBC materials/upgrades/BQ list UI) builds the BQ list UI; handler 95 (line 9020) is Auto Buy Upgrades / Use Materials (RBC). Find the Beequip rules in handler 235 and the game's Beequip inventory. |
| Dapper Bear Shop | PARTIAL: 17 hits | Handler 308 (line 59789) lists gates (`5 Bee Gate` ... `35 Bee Gate`, `Dapper Shop`, `Blue HQ Gate`, `Red HQ Gate`); webhook key `dappershop`. The shop contents and purchase remote are not in the readable part; the owner must dump them. |
| Show Blender Messages, Copy Discord, Dashboard | PROTECTED / not available | Leave as " !" with a Note. |

### 4.2 Combat tab

| " !" control | Evidence | What is known |
| --- | --- | --- |
| Stingers Whitelist, Auto Star Saw, Star Saw Whitelist | PARTIAL: used inside handlers 110 (line 18210), 129 (line 29714) | Keys `config.combat.stingers`, `wlstingers`, `starsaw`, `wlstarsaw`. The whitelists are sets of mob/boss names the item may be used against. Material use is handler 130 (line 30410; names Stinger, Gumdrops, Snowflake, Enzymes, Oil). Atlas X's use of items is in `Features/Misc/AutoItems.lua` and the boss fights in `Features/Combat/BossKiller.lua`. |
| Gifted Vicious Only, Donate Vials | PARTIAL | Keys `config.combat.giftedvicious`, `donatevials`, `viciousmin`, `viciousmax`. Vials are donated to the Wind Shrine as `Cloud Vial` (handler 128). |
| Kill Mondo Chick | PARTIAL: handlers 109, 223 (line 40473), 224 | Targets `Mondo Chick (Lvl 8)`. Handler 109 is empty; the fight is protected. Look at `Features/Combat/BossKiller.lua` (how other bosses are fought) and design the Mondo fight from the game. Timer: `Game/Bosses.lua`. |
| Commando Method, Help Others, Use Shell | READABLE: handler 110 (lines 18210-19808) | Keys `config.combat.commandomethod` (values include "Emote", "Hide", "Skip" per literals), `commandohelp`, `commandoshell`. Read the handler for the exact behaviour of each method and port it into the existing Commando fight. |
| Auto Ant Challenge, Use Ant Pass | READABLE (large): handler 129 (lines 29714-30409) | Keys `config.ant.enabled`, `config.ant.antpass`, `config.autoquest.ants`. Literals: `Ant Challenge`, `Ant Pass`, `Ant Field`, `Ant Pass Dispenser`, `Giant Ant`, `Lawnmower`/`LawnmowerRemove`, "Failed to activate Ant Challenge", "Doing Ant Challenge", `Demon Mask` whitelist, stingers/star saw use. Port the flow: get/use pass, enter the challenge, fight, leave. |
| Auto Stick Bug, Collect Loot | READABLE (large): handler 113 (lines 20846-22964) | Keys `config.stickbug.loot`, `config.vars.movement`. Literals: `SystemTimes` / `StickBugFreeEntry` (free entry timer), `Sticknymph Platform`, `Stickbug Platform`, `Splinter Trap`, `Mountain Top Field`, NPC dialog ("Hey there"), "Doing Stick Bug Challenge", timer formats `%d+:%d+:%d+`. Read it fully. |

### 4.3 Farming tab

| " !" control | Evidence | What is known |
| --- | --- | --- |
| Pattern Start | READABLE: handler 141 (lines 34798-35882) | `config.autofarm.patternstart`, values `Top Left` (start corner 1), `Top Right` (2), `Bottom Left` (3), `Bottom Right` (4); any other value (e.g. a centre option) is start 5. The start point is the field's corner offset by the pattern's own first offsets (`pattern[3]`, `pattern[4]`), at the character's height. Port it into how `Features/Farming/Autofarm.lua` starts a pattern. |
| Priority Tokens | PARTIAL: `config.autofarm.prioritytokens`, handler 125 (lines 28686-28761) and the autofarm state machine (handler 101) | A table keyed by the token's picture id (as a string, e.g. `"1472135114"` is the honey token icon, `"6087969886"` another icon) that marks which token types are collected first. Atlas X identifies tokens by their `FrontDecal` picture in `Game/Tokens.lua` (see `ignoreHoney`); add a priority set that is checked first. Which pictures are offered in the dropdown has to be decided from the tokens seen in the field. |
| Farm Duped Tokens, Do Duped Tokens, Hide Duped Tokens | PARTIAL: handlers 82, 83 (line 3361), 218, 319, 322 | Keys `config.autofarm.farmdupedtokens`, `config.autoquest.dupedtokens`. Atlas keeps lists `dupedbear`, `dupedsmiley`, `dupedtokens` and draws a marker (decal) on duped tokens. Which token IS duped is decided in the protected part; the readable part shows only the lists and the marker. What makes a token "duped" in the game is not in the readable part: ask the owner to dump the token Instances (names, attributes, children) while duped tokens are on the field, and do not guess. |
| Convert Honey | PARTIAL: handler 120 (line 24937) | `config.convert.convertHoney`, `convertHoneyAt`. |
| Always Convert Balloon, Convert At 6x Bubble Bloat, Convert In Field, Use Coconuts, Coconut At, Reset When Converting | READABLE: handler 120 (lines 24937-25863) | Keys `config.convert.alwaysConvertBalloon`, `convert6xBubbleBloat`, `convertField`, `coconut` (+ "Coconut At"), `resetWhenConverting`, `waitBeforeConverting`, `timeToWait`, `convertHiveBalloon`, `convertHiveBalloonAt`, `autoHoneyMask`, `instantType`, `instantToggle`. The handler decides when to convert and which aura/item to use (Honey Mask, Coconut, Tidal Surge, Whirligig, Snowflake, star auras). Atlas X's conversion is `Features/Farming/Convert.lua`. Port each switch's condition. |
| Guiding Star Settings (Auto Guiding Star, Gummy Star, Pop Star, Scorching Star) | PARTIAL: handlers 120, 130 | Keys `config.autofarm.autopopstar`, `autoscorchingstar`, `autogummystar`; items `Pop Star Aura`, `Scorching Star Aura`, `Gummy Star Aura` (materials, handler 130). Guiding Star has no readable key; the owner must dump its game object. |
| Load Natro Patterns | PARTIAL: handlers 74-76 | Atlas copies, lists, deletes and imports custom patterns from JSON (names like Diamond, Square, CornerXSnake). Natro patterns are Natro Macro's pattern files (AutoHotkey); converting them needs a pattern format decision from the owner. Skip unless the owner asks. |
| Farm Badges | PARTIAL: handler 234 (pool/badge UI) | Unknown logic; owner dump needed. |

### 4.4 Quests tab

| " !" control | Evidence | What is known |
| --- | --- | --- |
| Auto Dapper Bear | PARTIAL: `config.autoquest.dapperbear` (handler 101, line 10451) | See Dapper above. Other bears in the same handler (Black, Brown, Honey Bee, Gummy, Buckobee, Bee Bear) show how the quest NPCs are handled; Atlas X's are in `Features/Quests/AutoQuest.lua`. |
| Goo Method | PARTIAL: `config.autoquest.goomethod` (handler 101, line 14582; handler 101 is lines 10157-15510) | Atlas's main farm state machine, which handles the goo, rage, mob and quest tokens. Atlas X's quest farming is `Features/Quests/QuestFarming.lua`; read how the method is used in handler 101. |
| Farm Ants, Farm Rage Tokens, Farm Blooms, Do Duped Tokens, Do Wind Shrine, Use Old Tool | PARTIAL: handler 101 | Keys `config.autoquest.ants` (line 10682), `autoquest.ragetokens` (10980, "Collect Tokens" quests of type Rage), `autoquest.blooms` (11073), `autoquest.dupedtokens` (10965), `autoquest.oldtool` (7762 and 11239), and `toys.windshrine`. Blooms are tracked in handler 213 (line 39589). Each switch widens what a quest may ask the farmer to do; Atlas X's quest layer is `Features/Quests/`. |

### 4.5 Planters tab

Handler 131 (lines 30838-33022, large) is the planter engine: cycles, "Auto
Plant"/"Auto Harvest", "Manual", "None", planter types (Ticket Planter, Sticker
Planter, Festive Planter), nectars (comforting, motivating, satisfying,
refreshing, invigorating), `lastfield`, messages "You must select at least one
planter" and "You must select a harvest condition". Controls missing: Planter
Method, Auto Quest Planters, Nectar Priority, Planter Cycles. Read the handler
and `Features/Planters/AutoPlanters.lua`, then add cycles and the nectar
priority. Handlers 133/134 are plant and harvest actions (Atlas X mirrors them
already).

### 4.6 RBC, Webhook, Debug, Config

- RBC: Track Mobs (`config.rbc.trackmobs`), RBC Preset, Red Mask
  (`config.rbc.mask`; handler 98 activates masks/tools), materials
  (`config.rbc.materials`, `materialsenabled`; handler 95).
- Webhook: Send Items, Planters, Nectars, Stickers, Dapper Shop, Drives,
  Balloon, Honey Graph, Quest Done: keys `config.webhook.items`, `planters`,
  `nectars`, `stickers`, `dappershop`, `drives`, `graph`, `questdone`. Handlers
  299-303 build the graph data, honey stats, image and embed. Atlas X's
  webhook is `Features/Webhook/Webhook.lua`. Each switch adds a field to the
  embed or enables a message; do not send anything unless the owner has set a
  URL and switched the webhook on. Dashboard (handler 298, an external
  account service): leave missing.
- Debug: Anonymous Mode, Run without autofarm, Fast Shower/Coconut Tween, Fast
  Tween To Rares, Rares List (handler 16, 227: fast-tween movement to combo
  coconuts, showers and coconuts), Hide Precise Targets (Atlas X already has
  Hide Precise; reuse the `Game/Effects.lua` filter), Hide Duped Tokens.
- Config: Dynamic Walk Speed (handler 44 is a walk-speed modifier cache).

## 5. Build and checks (offline)

From `Misc/BSS/`:

```
python3 tools/atlasx_build.py AtlasX        # regenerates src/Manifest.lua and dist/AtlasX.lua
```

Run it after every change in `src/`. Rebuilding unchanged sources must give a
byte-identical bundle (`git diff` shows nothing). Then check:

- Syntax: `luau-compile --null AtlasX/dist/AtlasX.lua` must succeed. Lint with
  `luau-analyze` (official Luau release). Unknown Roblox globals are expected;
  anything else (unused variable you introduced, typo'd local) is yours to fix.
- Every `Flag = "x.y"` you add has a default in `Defaults.lua`.
- Every `AddMissing` you replace is really replaced and the control's text and
  position match the original (Atlas order).
- No `require` of a game module at load time (section 1).
- `grep -rn "Atlas" AtlasX/src/Tabs` shows no visible text about the other
  script.
- Nothing in `AtlasX/` except `.lua` files.

## 6. How to work

1. Start with the READABLE rows (Commando options, convert switches, wind
   shrine favour, Ant Challenge, Stick Bug, sticker rules), then PARTIAL ones
   that need only small decisions (stinger/star saw whitelists, priority
   tokens, pattern start, webhook switches).
2. For each feature, in this order: find the handler, write down in a comment
   what it does and which Atlas handler it came from, write Atlas X's version,
   add the setting default, replace the `AddMissing`, rebuild, check.
3. Commit per feature or small group, on `main`, with a message about what
   changed in Atlas X. Do not add model names. Then update the "Changed ..."
   notes in the repository's `CLAUDE.md` with what was done, what was only
   checked offline, and what the owner should test live.
4. When a feature needs a game fact you do not have, stop that feature, write
   the exact dump request for the owner, and go on to the next one. A
   half-guessed feature that silently does nothing is worse than a feature
   left as " !".
5. Do not delete a feature to make something pass. Do not skip or quarantine a
   check to get green.

## 7. Definition of done, per feature

- It works only when its switch is on, and stops cleanly when switched off.
- It does nothing at load time except register.
- It yields to higher-priority jobs (Convert, RBC) through the Runner, and does
  not fight Autofarm for the character.
- It fails soft: missing objects log a warning once (not every loop) and back
  off.
- Its setting is saved and loaded (default, and Atlas key where one exists).
- The final report lists: features implemented, features left " !" and why,
  what was compiled/linted, and a list "to test live" naming the exact
  switches and what the owner should see.
