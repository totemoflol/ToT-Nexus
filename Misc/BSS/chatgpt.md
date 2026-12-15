# Atlas X: brief for ChatGPT

Two parts. **Part A** sets up a live link between you and the owner's Roblox game on
the owner's Ubuntu VPS, so you can run code in the game and see the result. **Part B**
is what you need to know to work on Atlas X once the link works. Read all of this
before you touch anything, and do Part A in order.

Atlas X is the owner's private Bee Swarm Simulator script (Roblox, Luau, run through an
executor). The repository is `totemoflol/ToT-Nexus` (private). The source of truth for
rules, layout, status and every past change is **`CLAUDE.md` at the repository root**:
read it first. This file is a short entry point, not a replacement.

Honesty rule for everything you do: say what you only compiled or read, and what you ran
in the game. Do not write "tested" for something you did not run. Do not guess game data;
find it with the link or ask the owner.

---

# Part A. The live link on the Ubuntu VPS

## A.1 What is being built

```
 ChatGPT ──https──▶  VPS (Ubuntu): reverse proxy ──▶ MCP server (Node) ◀──wss── Lua script
                     (TLS + secret)   127.0.0.1 only                          in the owner's
                                                                               Roblox client
```

- The **MCP server** runs on the VPS. It offers tools to ChatGPT (run Lua in the game,
  read the result) and talks to the game over a WebSocket.
- The **Lua script** runs inside the owner's Roblox client (executor: Delta, on the
  owner's PC or phone, never on the VPS) and connects *out* to the VPS.
- The VPS never runs Roblox and must never hold the owner's Roblox login, cookies or
  tokens.
- As far as is known, ChatGPT can only use MCP servers that have a public HTTPS URL (no
  local stdio servers). The menu for adding one is in ChatGPT's settings under
  connectors and needs Developer Mode and a plan that allows custom connectors; the
  names of those menus change, so follow what the owner's screen shows.

## A.2 What is verified and what is not

Verified on 2026-12-15, on the owner's client (`identifyexecutor()` = `Delta 1.0.750.2046`):
`WebSocket.connect`, `request`, `http_request`, `loadstring`, `readfile`, `writefile`,
`listfiles`, `isfolder`, `setclipboard`, `getconnections`, `firesignal`, `hookfunction`,
`getgc`, `decompile`, `cloneref`, `queue_on_teleport` all exist.

**Not verified** (you must find out, do not assume):
- Which MCP server project the owner wants to use. A public project called "Roblox
  Executor MCP" (listed on LobeHub as `notpoiu-roblox-executor-mcp`) was named, but its
  repository could not be read from the earlier sessions (the guessed GitHub address
  returned 404). Ask the owner for the exact repository URL.
- Which transports it supports (stdio only, or HTTP / SSE / streamable HTTP).
- The exact URL, host and port its Lua script connects to, and whether they can be
  changed. Many such projects hard-code `localhost`; on a VPS that line has to change.
- Whether `WebSocket.connect` in Delta can send custom headers. Assume it cannot (it
  takes a URL only), so a secret for the WebSocket has to be in the URL path (A.4).

## A.3 Step 1: read the project, answer five questions

Before installing anything, read the server project's README and its source. Write down
the answers (quote the lines) to:

1. Transports supported by the server (stdio / HTTP / SSE / streamable HTTP).
2. Where the Lua script connects (URL, host, port); how to change it.
3. Install and run commands (Node version, build step, entry file, config).
4. Any authentication it offers.
5. Which executor functions the Lua script needs.

If a question has no answer in the project, say so. Tell the owner the answers before
you continue.

## A.4 Step 2: install on Ubuntu (a checklist, adapt to what A.3 found)

Run as a sudo user, not as root. Commands are the usual Ubuntu ones; check that each
does what you expect before running it.

```bash
# 1. basics and firewall (SSH stays open first, then enable the firewall)
sudo apt update && sudo apt install -y git curl ufw
sudo ufw allow OpenSSH
sudo ufw allow 80,443/tcp
sudo ufw enable

# 2. Node.js 18 or newer (or use nvm); check the version the project asks for
node -v || (curl -fsSL https://deb.nodesource.com/setup_20.x | sudo -E bash - && sudo apt install -y nodejs)

# 3. a service user that owns the server
sudo adduser --system --group --home /opt/rbxmcp rbxmcp

# 4. get the project and build it exactly as its README says
sudo -u rbxmcp git clone <REPOSITORY_URL> /opt/rbxmcp/app
cd /opt/rbxmcp/app && sudo -u rbxmcp npm install && sudo -u rbxmcp npm run build   # if the README says so
```

**Network design (do it this way):**

1. The server listens on **127.0.0.1 only**, never on a public address. If it has a
   setting for the bind address, set it to 127.0.0.1.
2. A reverse proxy on the same VPS (Caddy is the simplest; it gets the TLS certificate
   by itself) is the only thing that listens on 443. It needs a domain name that points
   to the VPS. Without a domain use a tunnel service that provides an HTTPS address.
3. A **long random secret** is part of the URL path, for both the MCP address ChatGPT
   uses and the WebSocket address the Lua script uses. Every other path answers 404.

```
# /etc/caddy/Caddyfile  (replace the domain, the secret and the port)
mcp.example.com {
    @bridge path /s/<LONG_RANDOM_SECRET>/*
    handle @bridge {
        uri strip_prefix /s/<LONG_RANDOM_SECRET>
        reverse_proxy 127.0.0.1:<SERVER_PORT>
    }
    handle {
        respond 404
    }
}
```

Generate the secret with `openssl rand -hex 24`. Caddy proxies WebSockets without extra
settings. Keep the secret out of the repository, out of logs and out of chat messages
that are saved elsewhere; give it to the owner directly.

If the server only supports stdio (A.3 question 1), put a stdio-to-HTTP bridge in front
of it, bound to 127.0.0.1 (tools such as `supergateway` or `mcp-proxy` do this; read their
current documentation first, this has not been checked against the project). If a bridge
is added, the secret path must still protect it.

**Run it as a service:**

```ini
# /etc/systemd/system/rbxmcp.service
[Unit]
Description=Roblox executor MCP server
After=network.target

[Service]
User=rbxmcp
WorkingDirectory=/opt/rbxmcp/app
ExecStart=/usr/bin/node <ENTRY_FILE_FROM_THE_README>
Restart=on-failure
NoNewPrivileges=true
ProtectSystem=full

[Install]
WantedBy=multi-user.target
```

```bash
sudo systemctl daemon-reload && sudo systemctl enable --now rbxmcp
sudo systemctl status rbxmcp --no-pager
```

## A.5 Step 3: connect the two ends

1. **ChatGPT:** add the server as a custom connector with the URL
   `https://<domain>/s/<LONG_RANDOM_SECRET>/<mcp path from the README>` (the path after the
   secret is whatever the server serves for MCP; check A.3).
2. **Game:** the owner runs the project's Lua script in the executor with the connection
   line changed from `localhost` to `wss://<domain>/s/<LONG_RANDOM_SECRET>/<ws path>`.
   Tell the owner exactly which line to change and what to put there; the owner should
   not have to read the project's code.
3. **Check the link** with harmless calls, in this order, and report each result:
   `return identifyexecutor()`, then `return game.PlaceId`, then
   `return #workspace.FlowerZones:GetChildren()` (read-only).

## A.6 Safety (not optional)

This server runs Lua inside the owner's game client. Anyone who can reach it can run code
there. Therefore:

- It must answer **nothing** without the secret path. Test it from outside: a request to
  `https://<domain>/` and to a wrong secret path must return 404 or fail; show the owner the
  `curl -i` output.
- No plain `http://` address and no open port other than 22, 80 and 443 (`sudo ufw status`).
- Keep the server and the proxy updated; read its logs for connections you do not recognise.
- Give the owner the stop command: `sudo systemctl stop rbxmcp`. To rotate the secret,
  change it in the Caddyfile and in the Lua line, then `sudo systemctl reload caddy`.
- Never run, and never ask the owner to run, code from a source you have not read.

If the link cannot be made to work, say so plainly and use the fallback in Part B.6.

---

# Part B. Working on Atlas X

## B.1 Ground rules (full text in `CLAUDE.md`)

1. `Misc/BSS/AtlasX/` holds **only Lua**: `Main.lua`, `dist/AtlasX.lua` and `src/`. No
   notes, docs or research files in it (this file is outside it on purpose).
2. `src/Manifest.lua` and `dist/AtlasX.lua` are **generated**. Never edit them by hand;
   rebuild after every change in `src/` (B.3).
3. Never touch the original Atlas inputs (`Misc/BSS/atlas/original.lua.txt`,
   `pass5-loadspread.lua.txt`, `recovery/`, `recovery-work/` except to read). Atlas X
   must not copy Atlas code: read Atlas's readable handlers
   (`Misc/BSS/atlas/recovery-work/named/pass5-named.lua`), then write Atlas X's own
   version that behaves the same.
4. Atlas X never reads or writes Atlas's own files (the `atlas/` folder,
   `atlas-<player>.json`). Its configs live in `AtlasX/` in the executor workspace.
5. User-visible text must not mention the other script. "Atlas X" is the product name.
6. Put no model names or identifiers in repository files or commits (the owner's rule).
7. Work directly on `main`; pushing to `main` is allowed (owner's decision).
8. Never `require` a game module from code that runs while the tabs are built (it lowered
   thread permissions once and broke the Toys tab). Modules are `local require = ...` and
   require by path, for example `require("Game/Fields")`.
9. Nothing in Atlas X may do work at load time that blocks, and per-frame work must not
   allocate (the owner's device runs the game at 13-19 FPS).

## B.2 Where things are (movement stack, the part worked on most)

`Misc/BSS/AtlasX/src/Game/`:
- `Movement.lua`: `Movement.to(target, options)`; Walk (`walkTo`: plan, legs, stuck handling,
  jumps, recorded routes, cannon trips, glide steps) and Tween (`tweenTo`).
- `WalkPath.lua`: the walk planner (grid A* over the real collision geometry, ramps, jump
  edges from flight physics, transports, memos). Roblox's PathfindingService is useless in
  this game (NoPath everywhere).
- `Route.lua`: the Tween flight planner (over / around, Blockcast checked).
- `RecordedRoutes.lua`: hand-recorded routes the planner may use as an edge (the Pepper Patch
  climb). Recorded with `Misc/BSS/tools/RouteRecorder.lua`.
- `Glide.lua`: the glider: opens it, steers it, plans bent flights, glide steps for walks.
- `Features/Misc/NavWarmup.lua` pre-plans hive to field routes in the background.

Facts measured in the game (2026-12-15, owner's account):
- Owner: Walk Speed 33.35, Jump Power 77, gravity 192.5, 50 bees, glider "Glider" equipped.
  Hive spawn (-186.6, 5.9, 332). Pepper Patch is a plateau at y 120 (centre about
  (-489, 120.7, 536)).
- Glider: jump twice in the air (0.2 s of Freefall, presses at least 0.15 s apart); the game's
  Controls script then sets a BodyVelocity "SteeringVelocity" every 0.1 s to
  (look.X * 70, -24, look.Z * 70): 70 studs/s across, 24 down, steered by facing. Landing
  closes it. Flight time = drop / 24 s whatever the distance.
- Red Cannon (needs 25 bees): throws from (-233, 28, 331); the top of the throw is about
  (14, 250, -85) 1.65 s later, not where a plain ballistic arc would put it. From there the
  glider reaches every field of the main map except Pepper Patch, Coconut and Ant.
- Walk to Pepper Patch uses the recorded route (8 jumps, 472 studs, about 14 s).
- Stump Field has no walking route; it is reached by the cannon + glider, or Tween.

## B.3 Build and checks (offline)

From the repository root:

```
python3 Misc/BSS/tools/atlasx_build.py Misc/BSS/AtlasX    # regenerates Manifest.lua and dist/AtlasX.lua
luau-compile --null Misc/BSS/AtlasX/dist/AtlasX.lua        # must succeed
luau-analyze <file>                                        # unknown Roblox globals are expected
```

Rebuilding unchanged sources must give a byte-identical bundle. Settings you add need a
default in `Configuration/Defaults.lua`; a control is added only when the owner asked for one
(`Tabs/*.lua`).

## B.4 Testing in the game through the link

The method that worked (use it, and say what you ran):
- Load only the modules under test **by commit hash** from
  `https://raw.githubusercontent.com/totemoflol/ToT-Nexus/<hash>/Misc/BSS/AtlasX/src/<path>.lua`
  (raw.githubusercontent.com caches branch names for minutes; a hash is always fresh) with a
  small `require` of your own and stubs for `Core/Logger` and `Configuration/ConfigManager`.
  The stand-in `require` must hand Roblox `Instance`s to the real `require`, because
  `Game/GameModules` calls `require(<ModuleScript>)`.
- A call that takes long (a walk, a flight) runs inside `task.spawn`, writes its result into a
  table in `getgenv()`, and is read back with short calls; check the link's own time limit.
- Keep the character from being kicked for idling: Roblox disconnects after 20 minutes without
  input and scripted movement does not count (`Features/Misc/AntiAfk.lua` or a VirtualUser nudge).
- Do not load the full Atlas X while the owner plays with another script. Do not leave settings
  changed; put back what a test changed. A raised Walk Speed (80) is only for tests, only when
  the owner agrees, and is restored to the owner's value afterwards.
- Do not spend or buy anything in the game, and do not redeem or equip anything, in a test.

## B.5 Open work

- Stump Field on foot (record it with `RouteRecorder.lua`, or improve the planner).
- Run the movement changes through the whole Atlas X (UI, Runner jobs, Autofarm): so far only
  the movement code was run in the game.
- The cause of the "Server error. Please rejoin." kicks is unknown; `Features/Misc/SessionLog.lua`
  writes `AtlasX/last-kick-<player>.txt` after one.
- Features still drawn dimmed with " !" (`grep -rn AddMissing Misc/BSS/AtlasX/src/Tabs`).

## B.6 Without the live link

Write a short probe script, give it to the owner to run, and wait for the output; never invent
the result. Keep each probe read-only. A change that was only compiled is reported as "compiled,
not run".

## B.7 What to hand back

Commit on `main` with a message about what changed in Atlas X. Add a "Changed ..." paragraph to
`CLAUDE.md` (what changed, what was checked offline, what was run in the game with the real
numbers, what was not). Then report: what changed, what you ran, what you did not, and a short
live test list for the owner.
