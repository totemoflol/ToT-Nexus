# Atlas X: brief for ChatGPT, task "Walk mode walks into walls (pathfinding)"

This replaces the earlier brief. The one task is: make Atlas X's **Walk**
movement find its way around obstacles instead of pushing into them. Read all
of this before you change anything.

Atlas X is the owner's private Bee Swarm Simulator script (Roblox, Luau, run
through an executor). Game logic must not be guessed: where a fact is missing
this brief gives a probe script for the owner to run (section 6). Ask for the
output and wait for it; never invent it.

## 0. Hard rules

1. Work only in `Misc/BSS/AtlasX/src/`. `Misc/BSS/AtlasX/` holds Lua only: no
   notes, docs or research files in it. This file lives outside it on purpose.
2. Never edit `src/Manifest.lua` or `dist/AtlasX.lua` by hand. They are
   generated (section 7).
3. Never touch the original Atlas inputs (`Misc/BSS/atlas/original.lua.txt`,
   `pass5-loadspread.lua.txt`, `recovery/`, `recovery-work/` except as reading
   material). Do not copy Atlas code; write Atlas X's own version.
4. Atlas X never reads or writes Atlas's own files (`atlas/` folder,
   `atlas-<player>.json`).
5. User-visible text must not mention the other script. "Atlas X" is the
   product name. Code comments may name Atlas handlers.
6. Put no model names, assistant names or tool names in any file or commit.
7. Say honestly what was checked offline and what was NOT tested in the game.
   You cannot run Roblox. Nothing counts as tested live until the owner has run
   it. Never write "tested" for something that was only compiled.
8. Do not guess game data (object paths, names, remote shapes). Take it from
   this brief, from existing Atlas X modules, or from the owner's probe output.
   Mark anything unverified `UNVERIFIED` in a comment and make the code fail
   soft (fall back to the old behaviour) when the assumption does not hold.

## 1. The problem

`Movement.to(target, { mode = "Walk" })` (file `src/Game/Movement.lua`,
function `walkTo`) calls `Humanoid:MoveTo(Vector3.new(target.X, root.Y,
target.Z))` in a straight line, re-sends it every 2 s or when the character
has stopped, and jumps when less than 2 studs of progress were made in 1.5 s.
It has no path planning, so the character walks into a wall, a fence, the hive
platform edge, a gate or a cliff and keeps pushing (jumping does not help),
until the walk times out. The owner switched to Walk because Tween (AlignPosition
+ noclip, 60-80 studs/s) is suspected of causing server kicks, so Walk must
become reliable.

Where Walk is used (all go through `Movement.to`):

- `vars.movement` (Config tab > Movement, "Tween" or "Walk"): every trip when the
  caller passes no `mode`: hive to field, to toys, to planters, to NPCs, to the
  Blender, Wind Shrine, bosses, boss/bug fights, follow player, claim hive,
  Convert (back to the hive). Callers: `Features/Farming/Autofarm.lua` (field
  trip, line ~312), `Features/Farming/Convert.lua`, `Game/Toys.lua`,
  `Features/Hive/ClaimHive.lua`, `Features/Planters/AutoPlanters.lua`,
  `Features/Progression/Blender.lua`, `Features/Toys/WindShrine.lua`,
  `Features/Combat/*.lua`, `Features/Misc/FollowPlayer.lua`.
- `autofarm.movement` ("Move In Field", Walk or Tween): walking token to token
  and the pattern inside a field (`Autofarm.lua` ~lines 137, 209, 339-351).
- Several callers pass `mode = "Walk"` explicitly for short in-area moves
  (circling a boss, sprinkler spots, puffshroom hunting). Those are short and
  mostly in the open; they must keep working and stay cheap.

## 2. What Atlas does (research; use it for ideas, do not copy)

Atlas does not use Roblox's `PathfindingService` in its readable part. It has its
own **waypoint graph with an A\* search**. Files: `Misc/BSS/atlas/recovery-work/
named/pass5-named.lua` (same program as `original.lua.txt`, partly renamed).
Search for `atlasVmHandlers[N]`.

- **Handler 191** (lines 37976-38229): the search. Inputs: start position, goal
  position, a flag "with jumps", the node table and the edge table. It picks the
  start node as the nearest node within 100 studs that a **raycast** can reach
  from the character (RaycastParams, Include filter of `workspace.Map`,
  `workspace.Gates`, every Model under `workspace.Decorations`, and
  `workspace.Leaderboards` if present), and the goal node as the node nearest to
  the goal. Edge cost is the straight distance; edges whose label is not
  walkable-with-jumps are skipped when the flag is off. It returns a list of
  `{ Position, Label }`, ending with `{ Position = goal, Label = "" }`.
- **Edge labels seen**: `""` (plain walk), `"Jump"`, `"Jump1"`, `"CoconutJump"`,
  `"MultiJump"`, `"Drop"`, `"Wait"`, and action labels that call a function
  (cannons and portals: handlers 143, 166-170, 189 "Fire the Red Cannon",
  "Use the Slingshot", "Enter the Portal"). Atlas's graph data (the node
  positions and edges) is in its protected part and is NOT readable, so it
  cannot be reused; Atlas X needs its own source of paths (section 4).
- **Handler 185** (lines 36917-37105): follows the returned list. For a `""`
  edge it does `Humanoid:MoveTo(position)` and waits until within 4 studs, or
  gives up that step when the character has not moved (< 0.1 studs per frame)
  for 0.1 s. For `"Jump"`/`"Jump1"` it first waits until the character is not in
  the air (Jump, Freefall, Landed, or holding a `Glider`), up to 4 s, jumps if
  the height difference is more than 2 studs or the point is more than 4 studs
  away, then MoveTo. Other labels run their action function. No path found:
  it warns "No path found" and, when the character is more than 9 studs from its
  spawn, resets the character (`Health = 0`, wait for `CharacterAdded`).
  Atlas also has a "precise pathing" variant (handler 282, "No path to precise
  found") for stepping onto Precise targets.
- **Handler 190** (lines 37453-37975, "movetofinished") is the main move helper
  that picks Tween or Walk; **handler 186** (already ported in
  `Movement.caveWaypoint`) routes tweens around `workspace.Cave` via Mountain Top
  Field or above Spider Field.

Lessons worth keeping: a graph/path is checked against real geometry with a
raycast before it is trusted; steps give up quickly when the character is not
moving; jumps are timed (wait until grounded, then jump); there is a last-resort
reset when everything fails.

## 3. Known game facts

- Hive area near `(-3, 5, 331)` for the owner's hive; fields are the parts of
  `workspace.FlowerZones` (`Fields.zone(name)`, `Fields.center(name)`,
  `Fields.size(name)` in `src/Game/Fields.lua`). Field names include
  "Sunflower Field", "Dandelion Field", "Mushroom Field", "Blue Flower Field",
  "Clover Field", "Spider Field", "Strawberry Field", "Bamboo Field",
  "Pineapple Patch", "Pumpkin Patch", "Cactus Field", "Rose Field",
  "Pine Tree Forest", "Stump Field", "Coconut Field", "Pepper Patch",
  "Mountain Top Field", "Hub Field".
- **Bee gates**: `workspace.Gates` ("5 Bee Gate" ... "35 Bee Gate", "Blue HQ
  Gate", "Red HQ Gate", "Badge Build Gate" ...). With too few bees the game
  teleports the character back ("sent back by the game"). `Movement.lua`
  already detects this (a one-frame jump of 30+ studs away from the target),
  remembers the spot and the bee count (`rememberBlocked`, `blockedEntry`,
  `Movement.isBlocked`) and fails later trips at once as "zone locked". The new
  walking must keep reporting these reasons and must not retry a locked zone.
- `workspace.Cave` blocks straight lines to Mountain Top Field (see
  `Movement.caveWaypoint`).
- The owner's device runs the game at about 13-19 FPS while farming, so
  planning must be cheap and must not run per frame.
- Walk speed is often high (70 in the owner's config): paths with sharp corners
  overshoot; arrival tolerance and corner cutting matter.

## 4. What to build

A new module `src/Game/Pathing.lua` and a rewritten `walkTo` in `Movement.lua`
that uses it. Keep `Movement.to`'s signature, its return values `(ok, reason)`
and its reason strings ("cancelled", "timed out", "sent back by the game",
"zone locked", "no character"), its `options` (`tolerance`, `timeout`,
`shouldContinue`, `label`, `mode`, `fallbackTween`, `speed`, `direct`), the
`Movement.lastResult` record and the logging. Add a log tag for Walk results,
for example `[Walk OK] reached X (n studs, t s)` and `[Walk FAIL] <reason>`
(today a Walk trip is logged under the "[Tween ...]" tag).

Recommended design (change it only with a written reason):

1. **Fast path (free).** Before planning, test whether the straight line is
   walkable: a raycast at foot height and one at chest height from the root to
   the target (filter: the character, `workspace.Particles`, `workspace.Collectibles`,
   and anything not collidable), plus a short downward ray at the end point and a
   couple of points along a long line to catch gaps. If clear, behave exactly as
   today (`MoveTo` straight). Most in-field moves and short hops stay on this
   path and cost almost nothing.
2. **Plan with Roblox `PathfindingService`** when the line is blocked or the trip is
   long (hive to field, toys, NPCs): `CreatePath({ AgentRadius = 2, AgentHeight
   = 5, AgentCanJump = true, AgentCanClimb = false, WaypointSpacing = 4..8 })`
   (tune from the probes), `path:ComputeAsync(start, goal)` inside `pcall`,
   `path.Status == Enum.PathStatus.Success`, `path:GetWaypoints()`; each
   `PathWaypoint` has `Position`, `Action` (`Walk`, `Jump`, `Custom`) and
   `Label`. Compute off the movement thread (`task.spawn`) and yield with a
   timeout; never block a frame. Check the probes (section 6) to see whether
   PathfindingService works in this game at all and over what distances; if a
   single long path fails, split the trip into legs through known waypoints
   (see 4).
3. **Known-route table for the hard spots.** Use a small static table of
   hand-checked waypoints for places a navmesh handles badly (leaving the hive
   platform, field entrances, the Cave route that `caveWaypoint` already knows).
   The owner's probe output tells you the real coordinates; do not invent them.
4. **Follow the path.** For each waypoint `MoveTo` and wait until within a small
   tolerance (about 3 studs, 4 for the last) or `Humanoid.MoveToFinished`; skip
   waypoints already passed (cut corners when the next one is already visible by
   raycast); on `Action == Jump` jump when the character is grounded; throttle
   re-issuing `MoveTo` (the old code resends every 2 s or when stopped).
5. **Stuck handling.** If progress stalls (no movement for 0.5-1 s, or distance to
   the next waypoint not shrinking), in order: jump, step a few studs to the side
   then re-send, **re-plan** from the current position (at most 2-3 times), then
   fall back (`options.fallbackTween` when set, else return `false, "stuck"`).
   Keep the existing "sent back" detection so a bee-gate teleport ends the
   trip as "sent back by the game" and is remembered.
6. **`Path.Blocked` event**: when a waypoint further ahead becomes blocked,
   re-plan once. Disconnect it when the trip ends.
7. **Cache** plans for repeated trips (hive to the same field): key by rounded
   start and goal (for example to the nearest 8 studs); reuse while the
   character is near the stored start; drop the entry when a trip along it failed.
   Keep the cache small (about 32 entries).
8. **Cleanup.** Every connection, task and cached `Path` object must be released
   when a trip ends or is cancelled (`Movement.stop()`), and everything on
   unload. A new `Movement.to` must cancel the running walk (the file uses a
   `generation` token for this: check `Movement.isCurrent(token)`).

## 5. Performance and load time

- `init`/require time: `Pathing.lua` must create nothing and call no service
  methods at load. Get `PathfindingService` lazily the first time a trip needs it.
  Never `require` a game ModuleScript from code that can run while the UI is being
  built (this once broke the Toys tab).
- No work per frame except the follow loop, which should poll at 0.05-0.1 s
  (`task.wait`) like the old one, with no table or closure creation per tick.
- At most one `ComputeAsync` in flight; a hard timeout of about 5 s per plan.
- Raycast parameters objects are created once and reused.
- A plan is computed only when the fast path says the line is blocked or the
  trip is longer than a threshold (start with 60 studs).

## 6. Probes the owner must run first (Luau, in the executor)

You cannot see the map. Give the owner these four probe scripts, ask them to run
each in the game while standing in their hive, and wait for the printed output.
Use the output to set the agent parameters, to decide whether PathfindingService
alone is enough, and to fill the known-route table. If the owner's executor lacks
`getgenv`, remove it; nothing else needs an executor API.

Probe A: does PathfindingService work between the hive and every field?

```lua
local PFS = game:GetService("PathfindingService")
local root = game.Players.LocalPlayer.Character.HumanoidRootPart
local params = { AgentRadius = 2, AgentHeight = 5, AgentCanJump = true, AgentCanClimb = false }
for _, zone in ipairs(workspace.FlowerZones:GetChildren()) do
    if zone:IsA("BasePart") then
        local path = PFS:CreatePath(params)
        local t = os.clock()
        local ok, err = pcall(function() path:ComputeAsync(root.Position, zone.Position + Vector3.new(0, 3, 0)) end)
        local waypoints = ok and path.Status == Enum.PathStatus.Success and path:GetWaypoints() or {}
        local jumps = 0
        for _, w in ipairs(waypoints) do if w.Action == Enum.PathWaypointAction.Jump then jumps += 1 end end
        print(("%-20s ok=%s status=%s waypoints=%d jumps=%d time=%.2fs dist=%d"):format(
            zone.Name, tostring(ok), ok and tostring(path.Status) or tostring(err), #waypoints, jumps,
            os.clock() - t, (zone.Position - root.Position).Magnitude))
        task.wait(0.2)
    end
end
```

Probe B: what in the map can block or guide a path?

```lua
local counts = { PathfindingModifier = 0, PathfindingLink = 0, CanCollideParts = 0, Terrain = 0 }
local labels = {}
for _, d in ipairs(workspace:GetDescendants()) do
    if d:IsA("PathfindingModifier") then counts.PathfindingModifier += 1; labels[d.Label ~= "" and d.Label or "(no label)"] = true
    elseif d:IsA("PathfindingLink") then counts.PathfindingLink += 1; labels[d.Label ~= "" and d.Label or "(no label)"] = true
    elseif d:IsA("BasePart") and d.CanCollide then counts.CanCollideParts += 1 end
end
print("StreamingEnabled", workspace.StreamingEnabled, "Gravity", workspace.Gravity)
for k, v in pairs(counts) do print(k, v) end
for label in pairs(labels) do print("label", label) end
for _, child in ipairs(workspace:GetChildren()) do print("workspace child", child.Name, child.ClassName) end
```

Probe C: where does a straight Walk fail today? (run once per target; it uses the
existing straight MoveTo and reports where the character stops)

```lua
local player = game.Players.LocalPlayer
local char = player.Character
local hum, root = char.Humanoid, char.HumanoidRootPart
local zone = workspace.FlowerZones:FindFirstChild("Sunflower Field") -- change the name per run
local target = Vector3.new(zone.Position.X, root.Position.Y, zone.Position.Z)
local start = root.Position
local last, still = root.Position, 0
hum:MoveTo(target)
for _ = 1, 160 do -- 16 s
    task.wait(0.1)
    if (root.Position - last).Magnitude < 0.15 then still += 1 else still = 0 end
    last = root.Position
    if still >= 10 or (root.Position - target).Magnitude < 5 then break end
end
print(("start (%d,%d,%d) stopped (%d,%d,%d) remaining %d studs, stuck=%s"):format(
    start.X, start.Y, start.Z, last.X, last.Y, last.Z, (last - target).Magnitude, tostring(still >= 10)))
local rayParams = RaycastParams.new()
rayParams.FilterDescendantsInstances = { char }
local hit = workspace:Raycast(last + Vector3.new(0, 1, 0), (target - last).Unit * 6, rayParams)
print("blocked by", hit and hit.Instance:GetFullName() or "nothing found by a 6 stud ray")
```

Probe D: gates and platforms near the hive.

```lua
for _, gate in ipairs(workspace.Gates:GetChildren()) do
    local part = gate:IsA("BasePart") and gate or gate:FindFirstChildWhichIsA("BasePart", true)
    if part then print(gate.Name, math.floor(part.Position.X), math.floor(part.Position.Y), math.floor(part.Position.Z), "CanCollide", part.CanCollide) end
end
```

Ask the owner for the output of A, B, D once, and for C for the fields that
fail (the owner knows which; the usual symptom is "walks into the wall").

## 7. Build and checks (offline)

From `Misc/BSS/`:

```
python3 tools/atlasx_build.py AtlasX        # regenerates src/Manifest.lua and dist/AtlasX.lua
```

Run it after every change in `src/`. Rebuilding unchanged sources must give a
byte-identical bundle (`git diff` shows nothing new). Then:

- Syntax: `luau-compile --null AtlasX/dist/AtlasX.lua` must succeed. Lint with
  `luau-analyze` (official Luau release). Unknown Roblox globals are expected;
  anything else you introduced (unused local, typo) is yours to fix.
- A new module is picked up by the build; if other modules should load it, add
  `require("Game/Pathing")` where it is used (modules start with
  `local require = ...`).
- Settings: if you add one, add its default in `Configuration/Defaults.lua`, bind
  a control only if the owner asked for one, and keep `Config.get(path)` calls out
  of per-frame loops (cache or `Config.onChanged`). A setting Atlas also has uses
  Atlas's key (`Configuration/AtlasFormat.lua`); otherwise it goes in the `atlasx`
  block automatically.
- Nothing in `AtlasX/` except `.lua` files.

## 8. Order of work and what to hand back

1. Send the owner the four probes and wait for the output.
2. Write `Game/Pathing.lua` and the new `walkTo`; keep the straight fast path.
3. Keep callers unchanged unless one needs `fallbackTween` or a bigger timeout.
4. Rebuild, compile, lint; commit on `main` with a message about what changed in
   Atlas X; add a "Changed ..." paragraph to the repository's `CLAUDE.md` saying
   what was done, what was only checked offline and what the owner must test live.
5. Report: what changed, what was compiled/linted, and a **live test list** for
   the owner: Walk from the hive to Sunflower, Pepper Patch, Rose and Mountain Top
   fields; walk back to the hive while converting; a toy trip (Wealth Clock);
   confirm the log shows `[Walk OK]` and no `[Walk FAIL] stuck`; confirm a locked
   bee-gate field still ends as "sent back by the game" / "zone locked".

## 9. Definition of done

- Walk reaches the hive, every field the hive's bee count allows, toys, NPCs and
  the Blender without pushing into walls, in the owner's live test.
- The straight-line case costs no more than today and Tween mode is unchanged.
- No work at load; no per-frame allocations; cleaned up on cancel and unload.
- A trip that cannot be completed ends with a clear reason within a bounded time
  and never leaves the character pushing against an obstacle forever.
