# 4. Atlas component and function map

## 4.1 Restoration-chain components

| Component | Responsibility | Evidence |
| --- | --- | --- |
| Wrapper guards | Single-load guard and executor identity gate; the only duplicate-initialisation protection in the chain | `_G.loading` occurs twice in the wrapper, zero times in the VM source and zero times in the clean source `[VERIFIED]` |
| Decompressor `j` (original) | Decodes the embedded streams, slices the 232,646-byte source and 1,859,437-byte buffer, compiles and asserts, returns `chunk(buffer)` | Wrapper state machine, state 17, read verbatim `[VERIFIED]` |
| Interpreter table | Luraph interpreter: dispatch loop `ul`, handler loops, register-level global resolution | Source anatomy in [03](03-vm-boot-and-buffer.md) `[VERIFIED]` |
| Bytecode buffer | The virtualised Atlas program (opaque) | Entropy and string analysis in [03](03-vm-boot-and-buffer.md) `[VERIFIED]` |

## 4.2 Program components (from the clean reference source)

The clean reference source is the only readable view of the program, so
the program map is derived from it. The reference version is adjacent to —
but not the same as — the captured build `[INFERRED]`, so the map is
representative rather than exact. Evidence: direct string and call counts
measured from the reference source `[VERIFIED]`.

| Component | Evidence (counts) | Responsibility |
| --- | --- | --- |
| UI library | Button ×171, Notify ×127, Icon ×68, Label ×52, TextBox ×35, Toggle ×8, Dropdown ×5, Slider ×1, Window ×3, Tab ×7 | In-game interface (Elerium-based per wrapper credits; Lucide-style icons) |
| Farm & automation | Autofarm ×25, Auto Royal Jelly ×27, Auto Mutations ×21, Auto Sticker Stacker ×18, Auto Star Amulet ×11, Auto Moon Amulet ×9, Auto Planters ×11, Custom Pattern ×17 | Field and hive automation features |
| Field & event logic | Coconut Field ×20, Mountain Top Field ×19, Pine Tree Forest ×11, Sprout ×19, Stick Bug ×15, Wind Shrine ×12, Commando Chick ×9, Mondo Chick handler, Gummy Lair references | Per-field and per-event behaviour |
| Amulet & converter flow | Demon Mask ×22, Red Cannon ×22, RBC Materials ×19, RBC Upgrades ×19, Royal Jelly ×21 | Rooftop-cannon and amulet workflows |
| Remote endpoints | chris12089.github.io/atlas, raw.githubusercontent.com/Chris12089/atlasbss/main, http://88.99.190.15, api.gumtune.net | Asset/config fetch tiers and telemetry (§4.3) |
| Hook manager | hookfunction ×19, isfunctionhooked ×17, restorefunction ×6, getconnections, firesignal | Hooks BSS client functions (for example Spawn, AnimateCollect, ClientCall) with no-op replacements and tracks hook state |
| Config system | writefile ×8, readfile, isfile ×4, `.json` ×13, "Imported config" notify | JSON config import/export through the executor filesystem |
| Game remotes | PlayerSettingsEvent ×14, ItemPackageEvent ×10 | BSS remote events used by features |

## 4.3 Remote endpoints and telemetry

The reference source contacts four kinds of remote endpoints
`[VERIFIED strings]`:

| Endpoint | Role |
| --- | --- |
| `https://chris12089.github.io/atlas/` | Default asset/config base |
| `https://raw.githubusercontent.com/Chris12089/atlasbss/main/` | AtlasBSS repository assets |
| `http://88.99.190.15/` | Fallback resource server |
| `http://192.168.0.18:8080/` | Development leftover — only special-cases the filenames `script.lua` and `hivehub.lua` |
| `https://api.gumtune.net/logs/batch_new` (plus `/accounts`) | Telemetry dashboard API |

The telemetry POST is wrapped in `pcall` with a notification on failure
("Failed to send logs to dashboard:") `[VERIFIED]`; the batch body includes
the player's Roblox account identifier (`roblox_account_id`) together with
activity logs `[VERIFIED string]`. Resource fetching is tiered:
`_G.serverurl` and `_G.weburl` overrides take precedence, then the GitHub
Pages default, then the IP fallback `[VERIFIED]`. Users should be aware
that successful execution implies outbound telemetry to a third-party
dashboard `[INFERRED]`.

## 4.4 External control interface

The `_G.*` globals the program reads before boot (reference source)
`[VERIFIED presence]`:

| Global | Purpose | Notes |
| --- | --- | --- |
| `_G.weburl` / `_G.serverurl` / `_G.githuburl` | Override the remote resource bases | Read before fetching assets/configs; usable for mirroring |
| `_G.hive` / `_G.disablehive` | Hive-related controls | Present in reference source; exact semantics untested `[INFERRED]` |
| `_G.uicolor` / `_G.background` / `_G.unlocktween` | UI overrides | Present in reference source |
| `_G.atlas` | Program handle | Written, not read, by the program `[VERIFIED]` |
