# Atlas X: brief for ChatGPT, task "Walk mode walks into walls (pathfinding)"

> **Status 2026-12-15: the core of this task is DONE by Claude** (`src/Game/WalkPath.lua`, `Movement.walkTo`; see the
> "Changed 2026-12-15: Walk pathfinding" paragraph in the repository's `CLAUDE.md`). Roblox's PathfindingService returned NoPath
> to every field in this game, so the planner is an own grid A* over the real collision geometry with ramps, jump edges and
> replanning, tested live on 9 routes. What follows is the original brief; treat sections 1-3 as background. Open work, if
> wanted: (a) a saved navigation graph built by a background builder/recorder (section 4.2) to avoid per-trip planning cost
> on a slow device, (b) the optional "Show Path" preview, (c) test the untested long routes (Pumpkin, Pineapple, Stump, Pine
> Tree, Bamboo, Mountain Top), (d) tuning constants at the top of `WalkPath.lua` from the owner's live logs.


This replaces the earlier brief. The one task is: make Atlas X's **Walk**
movement find its way around obstacles instead of pushing into them. Read all
of this before you change anything.

Aim high: the owner wants the best solution, not the smallest, and runs a powerful
executor (Astra 6.3). Build a layered navigation system (section 4), but keep it
lean at load time and per frame (section 5).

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

Note: `src/Game/Route.lua` (the Tween flight planner: character-sized `Blockcast`
sweeps in segments of at most 900 studs, surface probing, over/around routes,
4 ms time slices, a route cache) already exists and was checked read-only in the
game. Reuse its ideas and helpers for the Walk planner, but Walk needs ground
paths (jumps, ramps, steps), not flight.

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

## 4. What to build (a full navigation system, not a patch)

The owner runs a powerful executor (Astra 6.3) and wants the best result, not the
smallest one. Build a layered navigation system. Keep `Movement.to`'s signature,
its return values `(ok, reason)` and its reason strings ("cancelled", "timed out",
"sent back by the game", "zone locked", "no character", plus new "stuck" and
"no path"), its `options` (`tolerance`, `timeout`, `shouldContinue`, `label`,
`mode`, `fallbackTween`, `speed`, `direct`), `Movement.lastResult` and the
logging. A Walk trip is currently logged under the "[Tween ...]" tag; give it its
own: `[Walk OK] reached X (n studs, t s, via <planner>)` and
`[Walk FAIL] <reason>`.

### 4.1 Layers (try in this order, stop at the first that works)

0. **Fast path (free).** Straight line check: raycasts at foot and chest height from
   the root to the target (filter: the character, `workspace.Particles`,
   `workspace.Collectibles`, non-collidable parts), a downward ray at the end point,
   and downward rays every ~12 studs along long lines to catch gaps and drops. If
   clear: the old straight `MoveTo` (most in-field moves and short hops).
1. **Own navigation graph (the strongest layer).** A saved graph of ground nodes and
   typed edges, like Atlas's own, searched with A\* at runtime. Section 4.2.
2. **Roblox `PathfindingService`** for trips the graph does not cover or when the
   graph file is missing: `CreatePath({ AgentRadius, AgentHeight, AgentCanJump =
   true, AgentCanClimb = false, WaypointSpacing, Costs })`, `ComputeAsync` in
   `pcall` with a timeout, `GetWaypoints()` (`Position`, `Action`, `Label`).
   Tune parameters from the probes. If one long path fails, split the trip into
   legs through graph nodes or the route table.
3. **Route table** (small, static, hand-checked from the owner's probe output) for
   the hard spots: leaving the hive platform, field entrances, the Cave route that
   `Movement.caveWaypoint` already knows, gates. Never invent coordinates.
4. **Recovery ladder** when a leg stalls: jump; step sideways/back then re-send;
   re-plan from the current spot (at most 3 times, each with the blocked segment
   penalised so the next plan differs); `options.fallbackTween` if set; finally
   `false, "stuck"` with the position logged. Never leave the character pushing
   against an obstacle: a stall is detected within about 1 s.

### 4.2 The navigation graph and how it is made

Atlas's own graph is protected, so Atlas X records its own from the real map.

- **Node**: a ground point (`Vector3`, standing height). **Edge**: `{ to, cost,
  kind }` with kind `walk`, `jump`, `drop`, `step`, `gate`, `wait`, or `action`
  for special transport (cannon, portal, slingshot; the existing Atlas X code for
  those is `Game/Toys.lua` and the Red/Blue cannon handlers 143 and 166-170 in the
  Atlas file; implement an edge kind only when the owner asks).
- **Builder (in game, background, spread over frames, off by default)**: a Debug
  or Config button "Build Nav Graph". It samples ground on a grid across the
  walkable area (use the bounds from probe E), keeps points where a downward
  raycast lands on collidable ground not in `workspace.Gates`/water, connects
  neighbours when a character-sized capsule sweep (raycast fan or
  `workspace:Blockcast`/`Spherecast` if available; check at runtime) is clear,
  marks `jump` edges where the height difference is within the jump height, `drop`
  edges where the character can fall safely, and rejects steep or blocked links.
  It must work in small time slices (about 4 ms per frame, as `Loading/Pacer.lua`
  does), show progress in the UI, be cancellable, and never run unless the owner
  starts it.
- **Recorder (optional, cheap, high value)**: a switch "Record Route" saves
  positions while the owner walks by hand (one node per ~4 studs, jump flagged
  when the humanoid jumps), merging them into the graph. Successful Walk trips can
  also feed the graph (store the followed waypoints), so it improves with use.
- **Storage**: one compact JSON file `AtlasX/nav/graph.json` through
  `Core/FileSystem.lua` (arrays of numbers, not nested objects with string keys;
  positions rounded to 0.5 stud). Guard every executor call (`isfile`, `readfile`,
  `writefile`, `makefolder`) and fall back to layers 0, 2, 3 when files are not
  available. Version the file.
- **Loading**: lazily on the first Walk trip, decoded in slices on a background
  task (never a single long decode); build a spatial hash (cell about 24 studs)
  for nearest-node queries. Do not touch the file at startup.
- **Search**: A\* with a binary heap, a hash grid for the start and goal snap
  (nearest node reachable by raycast within 100 studs, like Atlas handler 191), a
  straight-line heuristic, edge costs from distance plus a penalty for jumps and a
  large penalty for edges flagged blocked in this session. Reuse tables between
  searches to keep garbage near zero. Cache whole results for repeated trips (hive
  to the same field), about 32 entries, dropped when a trip along one fails.
- **Gates and bee counts**: edges through `workspace.Gates` carry the gate's bee
  requirement (the gate names say it: "5 Bee Gate" ... "35 Bee Gate"). With too few
  bees (`Hive.beeCount()`) those edges are not used, so the character does not run
  into a closed gate; a trip that needs one fails as "zone locked" without walking.
  The existing "sent back" detection stays as the safety net.

### 4.3 Following a route well

- Per waypoint `MoveTo` and wait until within a small tolerance (about 3 studs,
  the caller's `tolerance` for the last one) or `Humanoid.MoveToFinished`; skip
  waypoints already passed; cut corners when the next waypoint is already visible
  by raycast (important at high walk speeds, the owner uses 70, where sharp
  corners overshoot).
- Jumps are timed like Atlas's (handler 185): wait until grounded, jump when the
  next waypoint is higher than about 2 studs or flagged, and re-issue `MoveTo`
  after landing.
- **Unstuck detection** from velocity and progress together (not only distance):
  no movement for 0.5 s, or the distance to the next waypoint not shrinking over
  1 s, starts the recovery ladder. Record where the character got stuck (rounded)
  and the kind of obstacle (the raycast hit's full name) in the log and in
  `Movement.lastResult`; `Features/Misc/SessionLog.lua` already writes recent log
  lines, so a bad spot can be fixed later from a kick/stuck report.
- `Path.Blocked`, if layer 2 is in use: re-plan once when a waypoint ahead gets
  blocked; disconnect it when the trip ends.
- Dynamic obstacles (monsters, other players, moving platforms): a short sideways
  step and re-plan, not a long detour; do not path through the hive/field of
  another player's balloon or the like (unknown; use the probes).
- Optional **path preview** for debugging: draw the waypoints as small neon parts
  or beams in `workspace` while a Debug switch "Show Path" is on (default off,
  cleaned up on trip end and on unload; never created when the switch is off).

### 4.4 Settings and UI

Add only what is needed, each with a default in `Configuration/Defaults.lua`
(Atlas X-only keys go in the `atlasx` block automatically) and a tooltip:

- `walk.pathfinding` (switch, default true): turn the whole system off to get the old
  straight walk.
- `walk.showpath` (switch, default false) and the buttons "Build Nav Graph",
  "Clear Nav Data" and the switch "Record Route", in a Debug (or Config >
  Movement) section. Replace no existing control; use the section API
  (`AddSwitch`, `AddButton`, `AddLabel`) so every control goes through the load
  pacer.
- A status label for the graph ("not built", "n nodes, built DD HH:MM",
  "building 42%").

### 4.5 Files (suggested split; keep each file focused)

`Game/Nav/Graph.lua` (store, spatial hash, load/save), `Game/Nav/Search.lua`
(A\*, heap), `Game/Nav/Builder.lua` (sampler and recorder), `Game/Pathing.lua`
(facade: `Pathing.plan(from, to, options)` returns waypoints or nil, reason),
`Game/Walker.lua` (follows a route with the recovery ladder), and `walkTo` in
`Movement.lua` reduced to a call into the walker. Any new module goes through
`require("Game/...")`; `Features/Registry.lua` is only for feature modules with an
`init()`; navigation modules are libraries and are loaded by `Movement.lua`.

### 4.6 The executor

The owner's executor is Astra 6.3 and is described as very capable. Do not rely on
memory about its API: detect every function at runtime with guarded checks
(`typeof(writefile) == "function"`, `pcall`) and give each a fallback. The code
must still work, with fewer layers, when a function is missing. `Core/Env.lua` and
`Core/FileSystem.lua` already wrap the common ones; extend them rather than
calling executor globals everywhere.

## 5. Performance and load time

- Nothing at load: no file reads, no service calls, no raycasts, no graph decode.
  `Pathing` and the nav modules create nothing until the first Walk trip.
  Get `PathfindingService` lazily. Never `require` a game ModuleScript from code
  that can run while the UI is being built (this once broke the Toys tab).
- The graph file is decoded and indexed on a background task in slices of about
  3-4 ms per frame; a trip that starts before it is ready uses layers 0, 2, 3 and
  the graph joins in when ready.
- The follow loop polls at 0.05-0.1 s with no table or closure creation per tick;
  raycast parameter objects and A\* scratch tables are created once and reused.
- At most one `ComputeAsync` and one graph search in flight; hard timeouts (about
  5 s for a plan, 1 s for a graph search).
- A plan is made only when the fast path says the line is blocked or the trip is
  longer than a threshold (start with 60 studs). Short in-area moves (circling a
  boss, sprinkler spots, puffshroom hunting) must stay on the free path.
- Builder and recorder work only while they are switched on; the graph in memory is
  freed when `walk.pathfinding` is turned off.

## 6. Probes the owner must run first (A to E, Luau, in the executor)

You cannot see the map. Give the owner these five probe scripts, ask them to run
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


Probe E: map size and ground coverage (to size the navigation graph).

```lua
local map = workspace:FindFirstChild("Map")
local zones = workspace.FlowerZones
local minX, minZ, maxX, maxZ = math.huge, math.huge, -math.huge, -math.huge
for _, zone in ipairs(zones:GetChildren()) do
    if zone:IsA("BasePart") then
        minX = math.min(minX, zone.Position.X - zone.Size.X / 2); maxX = math.max(maxX, zone.Position.X + zone.Size.X / 2)
        minZ = math.min(minZ, zone.Position.Z - zone.Size.Z / 2); maxZ = math.max(maxZ, zone.Position.Z + zone.Size.Z / 2)
    end
end
print(("field bounds X %d..%d Z %d..%d"):format(minX, maxX, minZ, maxZ))
local params = RaycastParams.new()
params.FilterDescendantsInstances = { game.Players.LocalPlayer.Character }
local step, samples, hits, t = 50, 0, 0, os.clock()
local minY, maxY = math.huge, -math.huge
for x = minX - 200, maxX + 200, step do
    for z = minZ - 200, maxZ + 200, step do
        samples += 1
        local hit = workspace:Raycast(Vector3.new(x, 600, z), Vector3.new(0, -1200, 0), params)
        if hit and hit.Instance.CanCollide and hit.Material ~= Enum.Material.Water then
            hits += 1; minY = math.min(minY, hit.Position.Y); maxY = math.max(maxY, hit.Position.Y)
        end
    end
    task.wait()
end
print(("samples %d ground hits %d (%.0f%%) height %d..%d in %.1fs, Map exists: %s"):format(
    samples, hits, hits / samples * 100, minY, maxY, os.clock() - t, tostring(map ~= nil)))
print("Blockcast", pcall(function() return workspace.Blockcast end), "Spherecast", pcall(function() return workspace.Spherecast end))
print("executor:", identifyexecutor and identifyexecutor() or "unknown",
    "writefile", typeof(writefile), "isfile", typeof(isfile), "makefolder", typeof(makefolder))
```

Ask the owner for the output of A, B, D and E once, and for C for the fields that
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

1. Send the owner the five probes and wait for the output.
2. Build in this order, committing each step so it can be tested on its own:
   (a) layer 0 plus layer 2 (`Pathing`, `Walker`, recovery ladder, `[Walk OK/FAIL]`
   logs), which already fixes most wall hits; (b) the route table for the spots
   the probes show are bad; (c) the navigation graph (store, search, builder,
   recorder, UI), which is the largest part; (d) the path preview and polish.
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
- With `walk.pathfinding` off the old straight walk is back; with the graph file
  missing or unreadable the system still works through layers 0, 2 and 3.
- The live test list names exactly what the owner should press and what the log
  must show, and says plainly which layers could only be compiled, not run.
