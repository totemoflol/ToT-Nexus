# ToT-Nexus: notes for Claude

The owner's Roblox script repository. Most recent work is **Atlas X**, a
readable Bee Swarm Simulator (BSS) script modelled on the protected
"Atlas" script. This project is private and for the owner only.

## Ground rules (from the owner)

- Work directly on `main`; pushing to `main` is allowed.
- Follow `Misc/BSS/atlas/AI-WORK-GUIDE.md`. Its key points:
  - If possible, you are allowed to devirtualize or deobfuscate the remaining missing parts.
    internals. In particular, try to recover
    `Misc/BSS/atlas/recovery/atlas-vm-buffer.bin.b64` or
    `__untranslated` / `__badjump` spots.
  - Never delete, rename or overwrite the original Atlas inputs, and keep
    the V3 loader (`recovery/atlas-loader-v3.lua`) as it is.
  - Do not merge Atlas X into Atlas.
  - Say clearly what was checked offline and what was tested live in
    Roblox. Nothing in Atlas X has been tested live by Claude.
- The agreed way to add a feature: read Atlas's *readable* handlers
  (`Misc/BSS/atlas/recovery-work/named/pass5-named.lua`,
  `Misc/BSS/atlas/original.lua.txt`), then write Atlas X's own version
  that behaves the same. Do not copy the code. Where the behaviour lives
  only in the protected part, make a best guess and tell the owner it is
  one.
- `Misc/BSS/AtlasX/` holds **only Lua**: `Main.lua`, `dist/AtlasX.lua`
  and `src/`. Put no notes, docs or research files in it.
- Do not put model names or identifiers in repo files or commits.

## Atlas X layout (`Misc/BSS/AtlasX/`)

- `Main.lua` is the loader: `Source = "remote"` fetches `src/` files.
  `dist/AtlasX.lua` is the single-file bundle.
- Loadstring for the owner:
  `loadstring(game:HttpGet("https://raw.githubusercontent.com/totemoflol/ToT-Nexus/main/Misc/BSS/AtlasX/dist/AtlasX.lua"))()`
- Every module starts with `local require = ...` and requires by path,
  e.g. `require("Game/Fields")`.
- `src/Manifest.lua` and `dist/AtlasX.lua` are **generated**: after
  changing anything in `src/`, rebuild them (see "Build and tests").
- `src/Configuration/`:
  - `Defaults.lua` holds every setting.
  - `AtlasFormat.lua` maps settings to Atlas's config format: `SAME` keys,
    `RENAMED` keys, `SET_MEMBERS`, and `CONVERTED` (other type, e.g.
    `sprouts.amount` is 0 inside Atlas X and false in Atlas). Keys Atlas
    has no slot for go into the `atlasx` block.
  - `ConfigManager.lua` reads and writes Atlas-format files. Configs and
    auto progression routes must stay compatible with Atlas.
- `src/Features/`:
  - `Registry.lua` lists the feature modules that are loaded.
  - `Binder.toggle(flag, start, stop)` starts and stops a feature from
    its setting.
  - `Runner.lua` runs one job at a time, by priority: claim hive 200,
    convert 100, RBC 95, toys 90, Memory Match 88, wind shrine 85,
    planters 80, hunter 70, boss 68, puffshrooms 65, bug run 60,
    follow 55, autofarm 10.
  - `Farming/FarmState.setOverride(source, field, priority, reason)`
    sends Autofarm to another field. Quest farming uses priority 20 and
    sprouts 40.
- `src/Game/` wraps the game:
  - `Movement.lua` is the Atlas-style tween: AlignPosition and
    AlignOrientation, noclip, a cave waypoint via Mountain Top, and speed
    on Atlas's 1–12 scale.
  - Also `Fields`, `Bosses` (timer labels, ContentText first),
    `Monsters`, `Remotes`, `Player`.
- `src/UI/` is a library styled after Atlas's UI. `src/Tabs/*.lua` holds
  one file per tab; `Tabs/Order.lua` sets their order.
  - Atlas features Atlas X lacks are drawn in Atlas's place with
    `Section:AddMissing(kind, name)`, shown dimmed with " !".
  - A folder where every control is missing uses `{ Missing = true }`.
  - When a feature is implemented, replace its `AddMissing` with the real
    control.

## Status

Done:
- Atlas config and route formats, and the Atlas-styled UI.
- Stop Everything works as a pause.
- Tween with cave routing.
- Boss timers and boss fights: Commando Chick, Coconut Crab, Tunnel Bear,
  King Beetle, Stump Snail.
- Follow Player, Anti Lag options, sprout farming.

Still marked " !" (`grep -rn AddMissing src/Tabs`), about 110 controls. The
bigger items offered next were:
- Ant Challenge
- Nectar Condenser
- Moon / Star Amulets
- Stick Bug
- Farm Settings token types
- Auto Mutations

Sprout rarity is read from an attribute or value, otherwise guessed from
the sprout's colour (`Features/Farming/Sprouts.lua`, `PALETTE`). The
colours are unconfirmed.

## Build and tests

The build script (`tools/build.py`) and the offline tests (a mock Roblox
environment, run with Luau) were kept outside the repo, in an earlier
session's scratch folder, and may no longer exist.

If they are gone, rebuild the bundle by recreating the build step:
- Concatenate every `src/**/*.lua` module into `dist/AtlasX.lua`.
- Write `src/Manifest.lua`, the list of module paths.

Match the format of the current `dist/AtlasX.lua` and `src/Manifest.lua`
exactly.

Check syntax with `luau-compile` and lint with `luau-analyze`, both from
the official Luau release. Unknown Roblox globals are expected.

## Commits

End commit messages with the attribution footer the session gives you.
Keep commit messages focused on what changed in Atlas X.
