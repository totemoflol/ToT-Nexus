# IDLE DINOSAUR: MASTER BUILD PROMPT

> **Project:** Idle Dinosaur, a Roblox idle/clicker game
> **Built with:** Roblox Studio and Luau
> **Goal:** a complete, playable game that can keep growing
> **Interface:** already made. Use `Idle-Dinosaur-UI.lua`. Do not design another one.

## Start here

Everything you need is in `Projects/Idle Dinosaur` of https://github.com/totemoflol/ToT-Nexus:

| File | What it is |
|---|---|
| `Idle-Dinosaur-Mega-Prompt.md` | This file: what the game must do |
| `Idle-Dinosaur-UI.lua` | The finished interface, one ModuleScript |
| `Idle-Dinosaur-UI-Guide.txt` | How to install the UI and connect it: state fields, actions, functions |
| `Idle-Dinosaur-UI-Preview.png` | What the UI must look like |

Do these in order:

1. Read this file and the UI guide completely. If a file will not open or is cut off, stop and ask the owner to attach it. Do not guess what it says.
2. Inspect the Roblox project. Report what exists, what works and what is missing.
3. Remove the old interface and install the new one in demo mode (Phase 1 below).
4. Build one phase at a time. Test it, report, then go on to the next.

Keep a progress list in a ModuleScript or text file named `PROGRESS`: the current phase, what is done and tested, what is broken, and decisions still open. Read it first whenever you continue in a new chat. Long chats lose details, and this list does not.

## The five rules that matter most

1. **Use the supplied UI.** Copy `Idle-Dinosaur-UI.lua` in full. Never shorten it, rebuild it or restyle it.
2. **The server decides.** Balances, prices, rolls, timers and limits live on the server. The UI sends requests and shows results.
3. **Working code only.** No pseudocode, no "rest of code here", no buttons that do nothing.
4. **Do not claim what you have not tested.** Say what you ran, what you saw and what you could not check.
5. **Do not publish the game** without the owner's clear yes.

## Messages the owner can paste

**First message:**
> Read Idle-Dinosaur-Mega-Prompt.md and Idle-Dinosaur-UI-Guide.txt from my repository. Inspect my Roblox project, tell me what is there, then do Phase 1. Use Idle-Dinosaur-UI.lua exactly as it is.

**Next phase:**
> Read PROGRESS and the sections for Phase N in Idle-Dinosaur-Mega-Prompt.md. Build Phase N, test it, update PROGRESS, and tell me what you tested.

**When something looks wrong:**
> Compare the screen with Idle-Dinosaur-UI-Preview.png. Fix it inside the IdleDinosaurUI module and keep the style the same.

---

# 1. Your role and how to work

Act as a senior Roblox engineer who also handles economy balance, security and testing. Turn this document into a real Roblox Studio project.

**Idle Dinosaur** is inspired by the general loop of Idle Potato Game: click, collect, sell, upgrade, prestige. It has its own name, art, content and code. Do not copy another game's assets, scripts or branding.

1. Inspect the project before changing it. Keep useful gameplay code, data and assets. Only the old interface is thrown away.
2. Keep the code modular. Server services, client controllers, shared configuration and saving are separate. Do not put the whole game in one script. The supplied UI module is the one file that is meant to stay in one piece.
3. Use clear names. Comment only what is not obvious.
4. Use Roblox's own services. If a third-party library really helps, explain why and make it easy to replace.
5. Build for phone, tablet and desktop.
6. Put correct server logic, safe saving and performance before visual effects.
7. Test in Studio and fix errors before moving on. Use several clients for trading and auctions.
8. Do not drop a requirement silently. If two conflict, say so and keep the owner's explicit decision. If something is undecided, make it configurable and list it (section 28).

Build a small working version first, then extend it without breaking what works.

---

# 2. Product vision and core gameplay loop

The main gameplay loop is:

1. The player enters the game with a Basic Dinosaur.
2. The player clicks/taps the dinosaur in the **Enclosure** tab to collect Fossils.
3. A chance roll may award additional Silver Fossils.
4. The player accumulates Fossils and sells them through the **Economy** tab when prices are favourable.
5. The player spends money on upgrades, eggs, Enclosure crates, potions, and other shop items.
6. The player hatches dinosaur eggs, collects different species, equips dinosaurs, and merges duplicates.
7. Dinosaurs, Enclosures, potions, Crits, combos, upgrades, and other bonuses improve production.
8. The player unlocks more features through XP-based player levels.
9. The player eventually performs **Evolution/Rebirth**, earning Evolution Points to spend on powerful run upgrades.
10. Later, the player performs **Ascension**, resets Evolution upgrades, and chooses a permanent Ascension Perk.
11. The player also collects generators that produce Dino Cells over time. Dino Cells are used to roll permanent DNA mutations.
12. The player can trade with players in the same server and use the global Auction House to buy and sell eligible items across servers.

The game should communicate progress clearly: production rates, bonuses, prices, timers, upgrade costs, inventory counts, active effects, and next milestones should be visible without overwhelming the player.

---

# 3. Interface and navigation

The interface is finished: `Idle-Dinosaur-UI.lua`. This section says which screen each system belongs to. The guide lists the exact state fields and action names.

### Replace the old interface

- Remove every old ScreenGui, menu, HUD and popup, and the scripts that only served them, in StarterGui and wherever else they are created.
- Check references first. If gameplay code is tied to the old UI, separate it and confirm the gameplay still works.
- Do not delete gameplay code, saved data or other assets.

### The fourteen tabs

| Tab | What is on it |
|---|---|
| **Enclosure** | The dinosaur to click, production, combo, potion slots, progress to the next evolution |
| **Inventory** | Dinosaurs, Enclosures, Potions, Eggs, Materials |
| **Upgrades** | The five basic run upgrades |
| **Evolution** | Evolving, Evolution Points and their upgrades |
| **Ascension** | Ascending and permanent perks |
| **Generators** | Buying generators and collecting Dino Cells |
| **DNA** | Mutation slots and the mutation machine |
| **Shop** | Items and Special |
| **Economy** | Market prices and selling |
| **Trading** | Players, Requests, History |
| **Auction House** | Auctions, Listings, My sales |
| **Leaderboards** | Six global rankings |
| **Achievements** | Tiered and hidden achievements |
| **Settings** | Sound, notifications, privacy, performance, help |

Evolution, Ascension, Generators and DNA are separate tabs. Do not move them into Upgrades or combine them. The sidebar scrolls so that all tabs fit.

The header always shows Fossils, Silver Fossils, cash, the level, the alert bell and the profile button. Popups are included for offline rewards, hatching, confirmations, alerts, trades, buying and creating listings, profiles and the tutorial.

### Behaviour

- The dinosaur can only be clicked on the Enclosure tab. Autoclickers and other production keep running on every tab.
- Locked tabs stay visible with a lock and the level they need. Send them in `locks`. When one unlocks, show a special notification and do not move the player there.
- The tutorial is short, optional and skippable. Show it once to new players. It can be opened again from Settings.
- Every button must reach a real server system. Until a system exists, keep its tab locked or answer with a clear message. Do not show made-up numbers.

### Not in the first release

No daily or weekly quests, no live events and no loadouts. Keep the code open for them later.

---

# 4. Fossils, clicking, and basic production

There are at least two collectible types at launch:

| Collectible | Starting reference value |
|---|---:|
| Normal Fossil | Approximately $1 |
| Silver Fossil | Approximately $10 or more |

These are starting balance references, not hardcoded permanent prices. The Economy system controls the actual sell price.

### Manual clicking

- Players begin with a Basic Dinosaur.
- Each manual click/tap produces Normal Fossils.
- Click Power upgrades increase the number of Fossils earned per click.
- Bonuses from the equipped dinosaur, owned species, Enclosure, potions, DNA, Crits, combo, paid products, and future systems must be applied through a consistent bonus calculation pipeline.
- All reward calculations must be validated and awarded by the server. The client may provide responsive visual feedback but must not decide or grant authoritative rewards.

### Silver Fossil chance

- Silver Fossils are bonus drops in addition to Normal Fossils; they do not replace the Normal Fossil reward.
- Roll a probability independently for each eligible click/reward event. Do not use a deterministic rule such as one Silver Fossil every 100 clicks.
- Starting chance should be approximately **1–5%**, configured conservatively to leave room for upgrades.
- The relevant upgrade is called **Silver Fossil Luck**.
- Keep Silver Fossil chance and any chance multiplier clearly defined. Prevent unintended probabilities above 100% and document whether excess chance converts into extra rolls or is capped.

### Autoclicker

- Base autoclicker speed begins at **1 click per second (1 CPS)**.
- Autoclicker Speed upgrades increase CPS.
- Autoclicker production continues while the player is connected, even when viewing another tab.
- The server controls production timing and awards. Do not trust a client-supplied CPS value.
- Manual combo progression is based on consecutive manual clicks. Autoclicker-generated production must not automatically build the manual combo.

---

# 5. Crits and combo system

The game has a Crit system with multiple levels of excitement and reward.

### Crits

Implement:
- Basic Crits: a random chance to multiply the normal reward.
- Higher-tier Crit outcomes (for example, Super Crits) with larger multipliers and lower probabilities.
- Configurable chances, reward multipliers, tier definitions, and visual effects.
- **Crit Chance** and **Crit Multiplier** upgrades.
- Consistent bonus calculation so Crits interact correctly with other boosts.

Do not hardcode balance values throughout scripts. Keep all Crit parameters in configuration.

### Combo

- Consecutive manual clicks build the combo.
- Combo resets after a configurable period without a manual click.
- Combo reward is a direct multiplier that increases gradually as the combo grows.
- No separate milestone reward system is required for the initial implementation.
- Display the current combo and its multiplier clearly.
- Validate combo state server-side and prevent remote-event spam from fabricating rewards.

---

# 6. Basic upgrades

The Upgrades tab has five upgrade types:

1. **Click Power** — increases Fossils earned per manual click.
2. **Autoclicker Speed** — increases automatic production/CPS.
3. **Silver Fossil Luck** — increases the chance of receiving bonus Silver Fossils.
4. **Crit Chance** — increases the chance of a Crit.
5. **Crit Multiplier** — increases Crit reward strength.

These are run-based upgrades, not permanent upgrades. They reset when the player performs the appropriate prestige reset (Evolution/Rebirth or Ascension, according to the reset rules below).

### Purchasing

Provide:
- Individual purchase.
- x1, x10, x100, and Max bulk-buy options.
- Clear current level, next effect, current cost, and affordability indicators.
- Prices rise after each purchase.
- Use **exponential cost scaling**. Avoid linear pricing because progression should become meaningfully harder.
- Configure each upgrade's starting cost and cost multiplier independently. Different upgrades may have different curves.
- Calculate bulk purchases server-side and handle Max purchases safely without negative balances or floating-point errors.
- Make bulk purchases atomic: either the valid purchase completes correctly or no partial/incorrect state is saved.

---

# 7. Economy and market

Combine selling and the market into one **Economy** tab.

### Player selling controls

Allow players to:
- Sell Normal Fossils individually.
- Sell Silver Fossils individually.
- Sell all eligible Fossils.
- Enter a custom quantity.
- See the current price for each Fossil type.
- See estimated earnings before confirming a sale.
- See the final amount received after the server validates the sale.

The server must validate inventory quantities and calculate the authoritative sale value. Never accept a client-calculated payout as truth.

### Market price behaviour

- Prices fluctuate randomly. Do not implement supply-and-demand or a predictable price cycle.
- Each Roblox server has its **own independently fluctuating prices**. A player joining another server may see different prices.
- Refresh market prices every **1 minute**.
- Each Fossil type has its own independently generated price.
- Give each Fossil type configurable minimum and maximum price limits.
- Ensure price generation cannot go outside the configured range.
- Display the current price, percentage change, recent price history chart, market trend, and countdown to the next refresh.
- Make price history server-specific and appropriately bounded so it does not grow forever.
- Clearly explain in the UI that market prices can differ between servers.

Do not assume that Shop rotations are also server-specific; that question is still open. Keep Shop stock/rotation scope configurable separately.

---

# 8. Offline production and rewards

Offline rewards use saved timestamps and server-side calculations. Do not attempt to simulate every offline click individually.

- All eligible production sources use **20% efficiency while the player is offline**.
- Apply this 20% rate to offline production, including autoclicker-related production and eligible generator production.
- Online production runs at its normal configured rate.
- Save enough state to calculate the time since the player's last valid save/leave timestamp.
- Use server time and robust timestamp validation. Do not trust client timestamps.
- Apply a configurable offline time cap. The exact cap is undecided and must be easy to tune.
- Avoid duplicate offline claims if the player rejoins multiple times or data saving retries.
- On rejoin, show the offline rewards popup (`ui:OfflineRewards`) with total rewards and a **toggleable dropdown** containing a detailed breakdown by production source (for example, Normal Fossils, Silver Fossils, and any other eligible system).
- Provide a clear Claim action and ensure each reward is applied exactly once.
- Display the amount of offline time credited.

Timed potions do **not** count down while offline. Their timers pause when the player disconnects and resume when they rejoin.

---

# 9. Dinosaurs, eggs, inventory, and duplicates

### Dinosaur collection

- Start each new player with a **Basic Dinosaur**.
- Add more dinosaur species as the game expands.
- Each species should have a defined role or advantage, such as Click Power, Autoclicker Speed, Silver Fossil Luck, Crit Chance, Crit Multiplier, or another configured benefit.
- Owning at least one copy of a species grants that species' passive collection bonus.
- Owning extra copies of the same species does **not** multiply that species' passive collection bonus.
- The equipped dinosaur receives a stronger equipped/active bonus in addition to the applicable ownership passive.
- Show each dinosaur's name, rarity, stats, buffs, and relevant information in the UI.

### Eggs and hatching

- The Shop offers multiple egg types.
- Different egg types have separate dinosaur pools, rarity distributions, and hatch probabilities.
- All egg pool definitions and probabilities must be configurable.
- Hatching creates individual dinosaur copies in the player's inventory.
- Do not merge duplicates automatically. The player chooses when to merge.
- Show a hatch result screen with the dinosaur, rarity, and relevant stats.
- Server-side RNG and inventory awarding must prevent client manipulation and duplicate rewards.

### Duplicate merging

- Players can merge duplicate dinosaurs to improve rarity, stats, or equipped/active buffs.
- Define a clear data-driven merge recipe and validation system.
- Do not consume the wrong copies or silently lose inventory.
- Make merge requirements, results, and costs configurable.
- Preserve the rule that duplicate count alone does not multiply the passive ownership bonus.

### Inventory categories

The Inventory tab has these categories:
- Dinosaurs
- Enclosures
- Fossils / Materials
- Potions
- Eggs

Provide rarity filters and sorting. The dinosaur category must support inspect, equip, unequip, and merge actions. Other item categories should show quantity, description, and useful item details.

---

# 10. Enclosures

Enclosures are collectible equipment items, not the main dinosaur collection itself.

- Players obtain Enclosures from Enclosure crates in the rotating Shop.
- An Enclosure gives **passive bonuses only**.
- Players may equip an owned Enclosure.
- Each Enclosure is all-purpose: it can grant a combination of several passive bonus types rather than one single-stat identity.
- Possible bonus stats include Click Power, Autoclicker Speed, Silver Fossil Luck, Crit Chance, Crit Multiplier, Fossil production, and Fossil selling value.
- Higher rarity should generally provide stronger bonuses, while keeping all values data-driven and balanceable.

Use these rarity tiers in this order:

1. Common
2. Uncommon
3. Rare
4. Epic
5. Legendary
6. Mythic
7. Ancient
8. Extinct
9. Secret

Keep Enclosure definitions, rarity values, and crate odds configurable.

The global Auction House may allow eligible high-rarity Enclosures to be auctioned. The minimum auction rarity is Mythic.

---

# 11. Shop and rotating stock

The Shop refreshes its rotating stock every **5 minutes**.

### Shop layout

Use two sections:
- **Items** — Potions, Dinosaur Eggs, Enclosure Crates, and other ordinary shop items.
- **Special** — a reserved section for future premium/special stock. Its exact contents are undecided; do not invent a large final system for it.

### Stock and rarity

- Dinosaur Eggs and Enclosure Crates should be common Shop stock, but each item has its own stock amount.
- Special items have lower appearance probabilities.
- Different shop items can have different stock quantities.
- Illustrative stock values only (not final balance): Basic Dinosaur Egg 8, Rare Dinosaur Egg 3, Basic Enclosure Crate 6, Premium Enclosure Crate 2.
- Keep item appearance chance, quantity, price, and rotation settings data-driven.
- Shop rotation sharing is undecided: allow configuration for either server-specific or shared/global rotation without assuming which is final.

### Currencies

Use a hybrid economy:
- Normal money buys basic items.
- Special currencies can buy premium items.
- Make currency types extensible for future Evolution, Ascension, and event currencies.
- Clearly show prices and currency type for each item.
- Validate all purchases server-side.

---

# 12. Potions and temporary effects

Support a hybrid potion system:
- Timed potions.
- Instant-use potions.
- Limited-use or fixed-click effects.

Possible potion effects include:
- Click Power.
- Autoclicker Speed.
- Silver Fossil Luck.
- Crit Chance.
- Crit Multiplier.
- Fossil selling value.

### Stacking and timers

- Potion bonuses stack, including bonuses from different potion types and multiple potions of the same type.
- Add configurable stacking/balance limits so stacking cannot accidentally create unlimited or broken multipliers.
- Timed potion duration counts down only while the player is online.
- Disconnecting pauses the timer; rejoining resumes it.
- Save active potion state and remaining durations reliably.
- Allow activation from Inventory or quick-access slots.
- Start players with **2 quick-access potion slots**. Leave room for possible future slot expansion.
- Display active potion effects and remaining durations clearly.

Make stacking order explicit and deterministic. Document whether effects are additive or multiplicative for each stat.

---

# 13. Player levels, progression, Evolution, and Ascension

### Player level

- Player levels are XP-based.
- Levels unlock features/tabs; they do not directly grant ordinary stat bonuses.
- Locked tabs remain visible with a lock icon and the required level.
- Trading should unlock after a meaningful amount of core gameplay: not immediately, but also not excessively late.
- Auction House unlocks at a somewhat higher level than Trading.
- Exact level thresholds are undecided and must be configurable.
- Once the Auction House tab is unlocked, do not add extra player-level restrictions to individual auctions or listings.

### Evolution / Rebirth

The prestige system is currently referred to as **Evolution** (also called Rebirth in discussion). Keep the internal naming consistent and make display names configurable.

The currency awarded from Evolution is named **Evolution Points (EP)**.

- The player spends a required amount of cash to perform Evolution.
- The amount of cash required must become meaningfully harder to obtain as progression rises.
- Evolution awards EP.
- EP purchases powerful run upgrades in an Evolution upgrade tree/shop.
- Evolution upgrades persist between Evolutions but reset when the player Ascends.
- Basic run upgrades reset when the player Evolves.
- Cash resets when the player Evolves.
- Dinosaurs are retained.
- Enclosures are retained.
- Inventory is retained, including Potions, Eggs, materials, and other items.
- Permanent DNA buffs are retained.
- Make all reset rules explicit and centralised in a reset configuration; never scatter reset behaviour across unrelated scripts.

### Nonlinear EP cost scaling

Prevent Evolution from becoming too easy or allowing runaway EP farming.

- The cost must scale nonlinearly/exponentially.
- The marginal cash gap should increase as the player approaches higher EP rewards. In other words, the next EP should become increasingly more expensive than the previous EP.
- The amount of EP awarded should influence the required cash. A player aiming for more EP in one Evolution must face a substantially larger cash requirement.
- Keep starting costs, cost multipliers, reward thresholds, and formulas configurable.
- In the Evolution tab, show the player the next Evolution reward, cash requirement, and progress.
- Calculate rewards and reset results on the server.
- Do not choose arbitrary final balance numbers without testing. Use sensible initial defaults, then balance through configuration and progression tests.

### Ascension

- Ascension requires a configurable amount of Evolution Points.
- Ascending resets the player's Evolution upgrades.
- Ascension grants **one Ascension Perk per Ascension**. The player chooses the perk they want from the available choices.
- An Ascension Perk is a permanent upgrade and remains after the Ascension reset. Ascension progress/perks are considered permanent for the current design.
- Do not invent a separate Ascension currency system. The confirmed reward is one player-selected permanent Ascension Perk.
- The exact perk catalogue and balance can be data-driven and expanded later.
- Make the Ascension reset sequence safe and atomic. Do not wipe retained inventory, dinosaurs, Enclosures, or DNA buffs unless explicitly specified in a future design update.
- Provide a cinematic Ascension effect: a comet/meteor descends from the sky and impacts on or near the dinosaur, followed by a transformation. It should feel dramatic but must not obstruct or delay the actual server-side transaction. Play it with `ui:Comet()` after the server confirms success.

---

# 14. Generators and DNA mutation system

These are two separate tabs: Generators and DNA.

This is a separate long-term progression system inspired by the idea of passive generators producing a special resource used for permanent mutations.

### Generators

- There are multiple **tiers of generators**. Do not implement one generator that is upgraded into the next tier.
- A player can own multiple copies of the same generator tier.
- Each owned generator operates independently and produces its own resource.
- A basic/low-tier generator should take **a couple of hours to produce one Dino Cell** (working resource name; keep the name configurable).
- Higher-tier generators produce cells faster.
- Generator tiers, production intervals, inventory capacity/limits (if any), and acquisition costs are configurable.
- Generators continue producing while the player is online and offline.
- Offline generator production runs at **20% of the normal production rate**, matching the global offline efficiency rule.
- Use timestamp-based production calculation rather than simulating every second while the player is away.
- Ensure production is calculated exactly once when collecting or loading data. Prevent duplicated cell claims after reconnects, server switches, or save retries.
- Multiple copies of the same tier must all contribute their own production.
- The exact generator acquisition method, costs, and full tier list are still open; make them data-driven rather than inventing unchangeable rules.

### DNA mutation rolls

- Dino Cells are spent on a DNA mutation machine to roll permanent DNA buffs.
- DNA mutations have different rarities and effects. The rarity and mutation pools must be data-driven.
- DNA buffs are permanent and are retained through Evolution and Ascension according to the confirmed reset rules.
- Start the player with **1 DNA slot**.
- The maximum number of DNA slots is **5**.
- Additional slots may be unlocked through special currency or Robux.
- Keep slot unlock prices and monetisation configuration separate from the core mutation logic.
- Make the roll server-authoritative: the client may request a roll and display its result, but the server performs the random roll, deducts cells, and stores the resulting mutation.
- Prevent duplicate roll requests from consuming resources twice.
- Do not assume final mutation names or exact odds. Support rarity tiers and a top DNA rarity one tier above Mythic; keep the exact naming and odds configurable.

---

# 15. Trading

Trading is direct player-to-player trading **within the same Roblox server only**.

### Flow

1. Player A selects Player B and sends a trade request.
2. Player B may accept or decline.
3. Trade requests expire after **30 seconds**.
4. If accepted, open a trade interface for both players.
5. Both players can add and remove eligible items.
6. Both players review the final contents and confirm.
7. Complete the exchange only after both confirmations and a final server-side validation.

### Trading tab

Include:
- Incoming trade requests.
- Outgoing trade requests.
- Trade history.
- A player search by username.
- A list of players currently in the server.
- The active trade interface.

### Security and rules

- Trade eligibility is configurable per item: tradable, untradable, or conditional.
- Keep currency-in-trade support configurable because this detail is not finalised.
- Direct player-to-player trades have **0% tax**.
- Validate item ownership, quantities, player state, and item eligibility on the server immediately before completing a trade.
- Make the trade atomic: both sides receive the agreed contents, or neither side does.
- Handle disconnects, timeouts, cancellations, and duplicate requests safely.
- Include anti-alt and anti-boost protections. Detect suspicious repeated one-sided transfers, coordinated activity, and unusual patterns; use risk flags and admin review rather than automatically banning a player based on one signal.
- Never trust the client to decide that a trade succeeded.

---

# 16. Global Auction House

The Auction House is cross-server and globally shared. Players in different Roblox servers must be able to view and participate in the same global auction/listing system.

The Auction House has two sections:
1. **Dinosaur Auctions** — timed competitive auctions for eligible dinosaurs and Enclosures.
2. **Item Listings** — fixed-price global listings with buyout purchases.

Use Roblox cross-server services appropriately. Design for race conditions, simultaneous bids, server shutdowns, player disconnects, and persistence failures.

## 16A. Dinosaur and Enclosure Auctions

- Only **Mythic rarity and above** can be auctioned: Mythic, Ancient, Extinct, and Secret.
- This applies to both Dinosaurs and Enclosures.
- Base auction capacity is **1 active auction slot**.
- Paid upgrades/Gamepasses can increase capacity, up to a maximum of **3 active auction slots**.
- Each used auction slot has an independent **3-hour cooldown**.
- Cooldowns continue while offline and cannot be reset by switching servers.
- A special Gamepass may allow bundle auctions. By default, an auction contains one Dinosaur or one Enclosure. Bundle capacity must be configurable and should not be assumed unlimited.
- The seller chooses the minimum bid increment.
- Auction durations are short and configurable, with a hard maximum of **5 minutes**.
- The exact duration presets can be chosen during balancing, but never exceed 5 minutes.
- The seller chooses an accepted currency from the configured supported currencies.
- The seller sees a confirmation screen before publishing.
- Once a Dinosaur/Enclosure auction is published, the seller **cannot cancel it**.
- If there are no bids when the auction ends, notify the seller and allow them to retrieve the item or relist it.
- If there are bids, the valid highest bidder wins when the auction closes.
- Auctions continue while the seller is offline. If an auction completes while the seller is disconnected, process it normally and record the outcome.
- Seller earnings are deposited automatically into the seller's balance; no manual claim step.
- When the seller rejoins, show notifications for missed auction events and any deposited earnings.
- High-rarity auctions should be announced globally with a notification. The bell at the top right of the UI shows a red unread count. It opens the alert list, and an alert can open the Auction House. Fill it with `alerts`.
- Do not send unbounded global announcements; use sensible notification controls and rate limits.

### Auction tax

- Charge the seller **20% tax** on successful Dinosaur/Enclosure auction sales.
- Buyers pay no additional fee beyond the winning bid.
- Tax destination should be configurable (for example, removed from circulation, placed in a treasury, or assigned to a future system).

## 16B. Global fixed-price Item Listings

- Players can list eligible items globally across servers.
- Item listings use **fixed buyout prices only**. Do not implement negotiation, offers, or price bargaining.
- Seller chooses a price per item/unit. Allow any valid positive price within numeric and economy-safety limits; do not impose an arbitrary fixed minimum/maximum listing price unless added later by configuration.
- Seller may list multiple units of the same item.
- Listing details include seller, item, rarity/category, unit price, quantity remaining, and listing history.
- Buyer opens a listing and sees a quantity selector:
  - Default quantity is 1.
  - Plus/minus controls.
  - Manual quantity entry.
  - Live total cost calculation.
  - Buy button positioned clearly to the right or in an accessible equivalent layout.
- Buyers may purchase any quantity up to the available stock.
- The transaction history for each listing must show buyer, quantity purchased, total amount paid, and timestamp.
- When stock reaches zero, remove the listing from active results and retain its transaction record/history.
- Seller may cancel an item listing while it is still unsold. On cancellation, return the remaining listed items to the seller safely.
- Base item-listing capacity is **3 active listings**. Gamepasses can increase capacity.
- Each listing slot has its own independent **1-hour cooldown** after use. Cooldowns continue offline and persist across server changes.
- Show **10 listings per page** with pagination.
- Include item search.
- Include filters for:
  - Rarity.
  - Item category: Dinosaurs, Enclosures, Potions, Eggs, Materials.
  - Minimum price and maximum price.
  - Sort low-to-high or high-to-low.
- Seller earnings are deposited automatically after a successful purchase.
- Notify online sellers immediately when an item sells. Store notifications for offline sellers and show them on their next join.
- Seller tax is **10%** on successful item listing sales.
- Buyers pay no additional fee.
- Tax destination is configurable, as with auction tax.

### Auction House transaction integrity

- All listing creation, bid placement, auction closing, buyout purchase, tax calculation, payout, item transfer, and cooldown changes must be authoritative and validated on the server.
- Use a safe cross-server coordination strategy to prevent two buyers from purchasing the same final unit or two bids from both becoming the winner.
- Use transaction IDs/idempotency keys and persistent transaction records to prevent duplicate charges or rewards.
- Design recovery handling for server shutdown, API throttling, transient failure, and partially completed operations.
- Do not rely solely on in-memory data in one live server for global listings or auctions.

---

# 17. Anti-abuse and economy protections

The game has player-to-player value transfer and a global market, so abuse prevention is essential.

Implement:
- Server-side validation for every click reward, purchase, sale, upgrade, hatch, merge, trade, bid, listing, payout, and prestige action.
- Rate limits and sanity checks for RemoteEvents/RemoteFunctions.
- Ownership checks for all items.
- Currency checks before every spending operation.
- Duplicate request protection and transaction IDs for sensitive operations.
- Detection of suspicious repeated one-sided transfers, coordinated auction bidding, fake listings, and unusual price manipulation.
- Logging for high-value economy transactions and privileged actions.
- Risk flags and admin-review pathways rather than automatic bans triggered by a single weak signal.
- Safe recovery and rollback behaviour when a transaction fails.
- Never expose server secrets, DataStore keys, privileged actions, or authoritative economy calculations to clients.

The client should request actions and render results. The server owns balances, inventory, RNG, cooldowns, market prices, trade outcomes, auction state, and permanent progression.

---

# 18. Leaderboards

Provide multiple global leaderboards, including:
- Total Fossils collected.
- Total money earned.
- Highest dinosaur collection value.
- Total Evolutions/Rebirths.
- Total Ascensions.
- Highest production per second.
- Additional useful future rankings.

- Leaderboards refresh every **1 minute**.
- Rankings should be global rather than limited to the current server.
- Use appropriate OrderedDataStore or other Roblox-supported storage patterns.
- Handle unavailable/stale ranking data gracefully.
- Do not let players spoof leaderboard values through the client.
- Keep stat definitions consistent and avoid accidentally counting resets as negative or duplicated progress.

---

# 19. Profiles and achievements

### Player profiles

Provide customisable profiles showing:
- Badges.
- Achievements.
- Stats.
- Equipped items.
- Dinosaur/collection showcase.

Allow players to make their profile private through Settings. Keep privacy controls clear and respect them when other players view the profile.

### Achievements

- Implement normal achievements with multiple tiers.
- Include hidden achievements.
- Track progress and display the next requirement where appropriate.
- Rewards may include money, eggs, potions, special currencies, and cosmetics.
- Achievement rewards must **not** provide permanent gameplay stat bonuses.
- Allow players to showcase achievements on their profile.
- Make definitions, thresholds, and rewards data-driven.

---

# 20. Settings and player preferences

Create a useful Settings tab with:
- Music volume.
- Sound-effects volume.
- Notification preferences.
- Profile privacy.
- Performance settings.
- UI preferences.
- Gameplay preferences.

Save appropriate preferences persistently. Ensure settings work on touch devices and are easy to understand.

---

# 21. Monetisation

Use both **Gamepasses** and **Developer Products**.

The design permits paid players to gain significant advantages. Paid bonuses may stack with potions and other boosts, but stacking must still follow the configured stat rules and server-side calculations.

### Potential Gamepass benefits

Support configurable Gamepasses for:
- Autoclicker Speed.
- Silver Fossil Luck.
- Crit Chance.
- Crit Multiplier.
- Click Power.
- Auction slot capacity.
- Item listing capacity.
- Bundle auctions.
- DNA slot unlocks, where appropriate.
- VIP status.

### VIP Gamepass

VIP should provide:
- Exclusive VIP chat tag.
- Special username colour.
- Exclusive cosmetics.
- Gameplay bonuses defined in configuration.

### Developer Products

Support repeatable Developer Products for:
- Temporary boosts.
- Consumables.
- Instant Fossil/money rewards.
- Other configurable one-time purchases.

### Purchase integrity

- Use Roblox MarketplaceService correctly.
- Process Developer Product receipts server-side.
- Make receipt handling idempotent so retries cannot grant the same product multiple times.
- Verify Gamepass ownership server-side.
- Never trust client-reported purchases.
- Keep product IDs, prices (where applicable), effects, and grants in a dedicated configuration module.
- Do not invent real product IDs. Use explicit configuration placeholders until IDs are provided.
- Provide clear UI before purchase and appropriate feedback after the server confirms the reward.

---

# 22. Data architecture and persistence

Design a robust data layer before implementing the full set of systems.

### Player data

Create a versioned player data schema that can safely store at least:
- Cash and supported currencies.
- XP and player level.
- Evolution count and Evolution Points.
- Evolution upgrades.
- Ascension count and selected permanent Ascension Perks.
- Basic run upgrades.
- Normal Fossil and Silver Fossil inventory.
- Other materials and consumables.
- Owned dinosaurs and their individual copies/unique IDs.
- Equipped dinosaur.
- Owned Enclosures and equipped Enclosure.
- Eggs.
- Potions, active timed effects, and remaining time.
- Generator ownership and each generator's production timestamps/progress.
- DNA mutations and unlocked DNA slots.
- Achievements and progress.
- Statistics used by leaderboards.
- Listing/auction slot cooldown timestamps.
- Notifications and unread notification state.
- Settings and profile privacy.
- Last valid save/leave timestamp and offline reward bookkeeping.

### Persistence requirements

- Use Roblox DataStoreService safely with protected calls, retries with backoff, and appropriate error handling.
- Use versioned schemas and migrations for future updates.
- Prevent concurrent sessions from corrupting the same player's data. Consider session locking or an equivalent robust ownership strategy.
- Use autosaving and PlayerRemoving/BindToClose handling.
- Avoid saving on every click. Batch frequently changing state safely while ensuring important transactions persist.
- Critical purchases, trades, auction settlements, and prestige resets need stronger transactional handling than ordinary UI settings.
- Make saving resilient to throttling and temporary service outages.
- Never silently replace valid player data with defaults after a failed load.
- Log data load/save failures and provide safe player feedback.
- Keep a clear distinction between persistent state, calculated display values, and temporary session state.

### Cross-server data

Use Roblox-supported services appropriately, such as MessagingService, MemoryStoreService, DataStoreService, and OrderedDataStore, where they fit. Global auctions/listings must not depend on one server's memory. Design atomic or conflict-resistant operations and recovery routines.

---

# 23. Technical architecture and code quality

Use a clean project structure. A possible organisation is:

- **ReplicatedStorage**
  - Shared configuration modules.
  - Shared data definitions/types.
  - RemoteEvent/RemoteFunction definitions.
  - The `IdleDinosaurUI` ModuleScript.
  - Remotes: `UIAction`, `UIState`, `UIEvent` (see the UI guide).
- **ServerScriptService**
  - Server bootstrap.
  - Player data/session management.
  - Economy and production services.
  - Upgrade and progression services.
  - Dinosaur, Enclosure, egg, potion, generator, and DNA services.
  - Trading service.
  - Auction/listing service.
  - Achievement and leaderboard services.
  - Monetisation receipt handler.
  - Anti-abuse and transaction logging.
- **StarterPlayer**
  - Client bootstrap/controllers.
  - Input handling.
  - One LocalScript that starts the UI and connects it to the remotes.
  - Client-only visual effects.
- **StarterGui**
  - Empty. The UI module creates its own ScreenGui.
- **Workspace**
  - Only appropriate world content and visual objects. Do not put authoritative economy logic here.

This is a suggested organisation, not a requirement to force an unsuitable structure. Keep client and server responsibilities separate.

### Remote design

- Define and validate every remote action.
- Avoid creating a separate remote for every tiny UI element if a well-designed action interface is cleaner.
- Validate argument types, lengths, ranges, ownership, rate limits, and player state.
- Do not let a client send arbitrary currency rewards, item definitions, sale prices, market prices, or other authoritative values.
- Never rely on the client to enforce cooldowns or purchase limits.

### Numerical correctness

- Choose numeric representations that can safely support the game's intended large idle-game values.
- Avoid precision loss and overflow in costs, balances, multipliers, and production.
- Define display formatting separately from the stored authoritative value.
- Test very large numbers, Max purchases, long offline periods, and nonlinear scaling.
- If a value can exceed safe exact numeric precision, use a deliberate large-number representation or cap and document it. Do not silently allow rounding to create or destroy currency.

---

# 24. Look, feedback, sound and performance

### Look

- The look is set by `Idle-Dinosaur-UI.lua`. Colors and fonts are at the top of that file. Change them only there, and only when the owner asks.
- New screens use the parts already in the module (guide, section 6).
- New species and icons are a line in the `SPECIES` or `ICONS` table. Use original or properly licensed art for anything else.

### Feedback

| Moment | How to show it |
|---|---|
| Fossils, Silver Fossils, Crits, Super Crits | `ui:Reward(amount, kind)` after the server confirms |
| Combo growing or ending | `combo` in the state |
| Buying, selling, market change, restock | New state, plus `ui:Notify` when it helps |
| Hatching | `ui:HatchResult` |
| Offline rewards | `ui:OfflineRewards` |
| Tab unlocked, achievement ready, auction events | `ui:Notify` and an entry in `alerts` |
| Evolution | `ui:Notify` after the reset is saved |
| Ascension | `ui:Comet` after the server confirms |

Ask for confirmation before things that cannot be undone: merging, evolving, ascending, bidding, starting an auction. The UI already does this. Do not add confirmations to routine actions.

Add original or licensed sounds for clicks, crits, buying, hatching and unlocking, and follow the volume settings.

### Performance

- Do not send a RemoteEvent every frame. Group click updates to about 5 to 10 a second.
- Send only the state that changed. Do not resend the inventory on every click.
- No endless loops or connections that are never cleaned up.
- Make the performance setting really turn effects off.
- Test with a large inventory on a weak phone.

---

# 25. Configuration and future expansion

Create central configuration modules for all tunable content and balance values, including:
- Upgrade base costs and exponential multipliers.
- Fossil click rewards and Silver Fossil chance.
- Crit chances and multipliers.
- Combo scaling and timeout.
- Autoclicker speed.
- Offline efficiency and offline time cap.
- Market min/max prices and refresh interval.
- Shop rotation interval, stock amounts, and probabilities.
- Dinosaur species, buffs, rarity, and egg pools.
- Enclosure definitions and crate probabilities.
- Potion effects, stacking limits, and duration.
- Player level thresholds and tab unlocks.
- Evolution cash costs, EP reward formula, and EP upgrade catalogue.
- Ascension requirements and perk catalogue.
- Generator tiers, production times, and acquisition configuration.
- DNA mutation pool, odds, and slot costs.
- Trading eligibility.
- Auction duration, bid increments, rarity rules, fees, and slot capacity/cooldowns.
- Item listing limits, filters, fees, and slot cooldowns.
- Gamepass and Developer Product IDs/effects.
- Achievement conditions/rewards.
- Notification rules.

Avoid hardcoding values in multiple scripts. Each balance change should be possible through configuration without rewriting the system.

---

# 26. Recommended implementation phases

Implement in the following sequence. Do not skip ahead to global auctions before the core data and transaction architecture is reliable.

## Phase 1 — Project foundation
- Inspect the existing place.
- Establish project structure.
- Build shared configuration and data schema.
- Implement server/client bootstrap.
- Implement player data load/save, session safety, and basic error handling.
- Remove the old interface.
- Install `Idle-Dinosaur-UI.lua` and run its demo. Compare it with the preview picture on phone, tablet and desktop sizes. Fix what differs.
- Replace the demo with the real connection: the three remotes, the `Ready` message and the first full state.

**Acceptance:** Nothing of the old interface is left. A player can join, load valid data, see their own values in the new UI, open every unlocked tab, and leave and rejoin without losing saved data. No demo data is shown.

Later phases only connect their screens. The screens themselves already exist.

## Phase 2 — Core clicker vertical slice
- Basic Dinosaur and Enclosure screen.
- Manual clicking and Normal Fossils.
- Silver Fossil random bonus drops.
- Server-controlled balances and inventory.
- Economy tab with selling.
- Random market values, server-specific state, one-minute refresh, and price display.
- Five basic upgrades with exponential costs and bulk buying.

**Acceptance:** The player can click, earn Fossils, see the correct server market, sell selected quantities, and buy upgrades without client-side reward authority.

## Phase 3 — Autoclicking and offline rewards
- Online autoclicker, starting at 1 CPS.
- Offline timestamp calculations at 20% efficiency.
- Offline reward popup with detailed toggleable breakdown.
- Configurable offline cap and exactly-once reward application.

**Acceptance:** Online production functions, offline rewards are calculated correctly, and rejoining repeatedly cannot duplicate rewards.

## Phase 4 — Dinosaurs, eggs, Enclosures, and potions
- Dinosaur inventory and species bonuses.
- Egg pools, hatch probabilities, and server-side hatching.
- Duplicate merge system.
- Enclosure crates, equipment, and passive bonuses.
- Potion inventory, activation, stacking, timers, and quick slots.

**Acceptance:** Players can obtain, inspect, equip, merge, and use these items; all ownership and rewards persist.

## Phase 5 — Crits, combo, XP, and progression
- Crit tiers and multipliers.
- Manual combo system.
- XP and player levels.
- Locked tab display and unlock notifications.
- Evolution/EP progression and reset rules.
- Ascension requirement, chosen permanent perk, and comet transformation effect.

**Acceptance:** Prestige calculations are server-authoritative, resets preserve exactly the specified data, and the player cannot repeat or duplicate a prestige reward.

## Phase 6 — Generators and DNA
- Multiple generator tiers.
- Multiple copies per tier.
- Timestamp-based production at 100% online and 20% offline.
- Dino Cell storage and collection.
- DNA mutation machine, slots, and permanent buffs.

**Acceptance:** All owned generators produce correctly, including offline production, and DNA rolls consume the correct resource exactly once.

## Phase 7 — Multiplayer Trading
- Same-server player search.
- 30-second trade requests.
- Trade UI and two-sided confirmation.
- Server validation, anti-abuse checks, trade history, and disconnect recovery.

**Acceptance:** Multi-client tests prove that both players receive exactly the agreed items or neither does.

## Phase 8 — Global Auction House
- Cross-server global listing and auction storage.
- Dinosaur/Enclosure auctions.
- Global fixed-price item listings.
- Bids, buyout quantity purchases, slot limits/cooldowns, fees, automatic payouts, and notifications.
- Recovery for simultaneous buyers/bids and server shutdowns.

**Acceptance:** Multiple Roblox servers can interact with the same listings and auctions without duplicate sales, duplicate payouts, or item duplication.

## Phase 9 — Leaderboards, profiles, achievements, monetisation
- Global leaderboards refreshed every minute.
- Profiles and privacy.
- Tiered and hidden achievements.
- Gamepasses, Developer Products, VIP, and secure receipt processing.

**Acceptance:** Data is sourced from trusted server state, profile privacy is respected, and purchase receipt retries do not duplicate rewards.

## Phase 10 — Polish, testing, and release readiness
- Check every screen on phone, tablet and desktop sizes.
- Sound/visual feedback.
- Performance and memory checks.
- Exploit-oriented testing of remotes.
- DataStore outage and throttling tests.
- Multi-client and cross-server tests.
- Fix all known critical errors.
- Produce setup, configuration, and testing documentation.

**Acceptance:** The project is playable end-to-end, known limitations are documented, and all critical systems have test evidence.

---

# 27. Testing checklist

At minimum, test the following scenarios:

### Interface
- No old ScreenGui or old UI script is left.
- Every action in the UI guide reaches a server handler, or its tab is locked.
- Every refusal shows a message that says why.
- All screens fit and can be read and pressed on a small phone, a tablet and a desktop.
- Lists scroll, and icons do not stick out of the lists.
- Countdowns match the server.
- Respawning does not create a second copy of the UI.

### Core economy
- New player starts with the correct Basic Dinosaur and starting resources.
- Manual clicks award the correct amount.
- Silver Fossil chance is random and within configured limits.
- Market prices refresh every minute and remain within bounds.
- Two servers can have different market prices.
- Selling one item, custom quantity, and Sell All all validate correctly.
- Upgrade x1, x10, x100, and Max purchases never spend more than the player owns.
- Very large balances and upgrade costs do not overflow or round incorrectly.

### Offline and generators
- Online production uses full rate.
- Offline production uses exactly 20% efficiency.
- Offline reward popup shows correct totals and source breakdown.
- Offline rewards cannot be claimed more than once.
- Timed potion duration pauses offline.
- Multiple same-tier generators all contribute correctly.
- Higher-tier generators produce faster than lower tiers.
- Generator offline collection is not duplicated after repeated reconnects.

### Inventory and progression
- Egg hatches use server-side probabilities and award exactly one valid result.
- Duplicate merges consume the correct copies.
- Duplicate species do not multiply ownership passive bonuses.
- Evolution retains dinosaurs, Enclosures, inventory, and DNA.
- Evolution resets cash and basic run upgrades.
- Ascension resets Evolution upgrades and grants one selected permanent perk.
- DNA slot limits are enforced.

### Multiplayer and global economy
- A trade request expires after 30 seconds.
- Both trade participants must confirm.
- A disconnect during a trade cannot duplicate or destroy items.
- Two buyers attempting to buy the final listed quantity cannot both succeed.
- Simultaneous bids cannot create two winners.
- An auction can finish while the seller is offline.
- Seller payouts and taxes are applied once.
- Auction and listing cooldowns continue offline and across servers.
- Item listing cancellation returns only remaining stock.
- Transaction history records the correct buyer, quantity, amount, and timestamp.

### Security and monetisation
- Modified client values cannot grant currency or items.
- Remote spam is rate-limited.
- Invalid ownership, currency, quantity, and item IDs are rejected.
- Developer Product receipt retries do not duplicate rewards.
- Gamepass benefits are verified server-side.
- Suspicious transfers are logged/flagged without an automatic ban based solely on one signal.

---

# 28. Open decisions — keep configurable, do not silently invent

The following details are intentionally not finalised. Use reasonable temporary configuration defaults only where needed to make a working prototype, and clearly mark them as provisional:

- Exact offline time cap.
- Exact Shop rotation scope (per-server or global/shared).
- Exact contents and purpose of the Shop's Special section.
- Exact player levels for Trading and Auction House unlocks.
- Exact Evolution cash thresholds and nonlinear EP reward curve.
- Exact Evolution upgrade catalogue and costs.
- Exact Ascension EP threshold and available Ascension Perks.
- Exact Dinosaur species, stats, rarity odds, and egg pool contents.
- Exact Enclosure catalogue and crate odds.
- Exact potion catalogue, durations, and stacking limits.
- Exact generator acquisition method, tier names, costs, and production times beyond the low-tier reference of a couple of hours per cell.
- Exact DNA mutation names, odds, and top-rarity name.
- Whether direct trades should support currency.
- Exact item-by-item trading restrictions.
- Exact auction duration presets (maximum 5 minutes).
- Exact bundle-auction Gamepass capacity.
- Exact Gamepass/Developer Product IDs and prices.
- Exact anti-alt thresholds and review tooling.

Never treat a provisional balancing value as a final design decision.

---

# 29. Reporting to the owner

The owner wants the game built, not explained.

- Ask only when a decision really blocks you. Otherwise pick a sensible setting, mark it as provisional and continue.
- Do not ask again about things this document already answers.
- After each phase report briefly: what works now, what you tested and the result, what is still broken, and what comes next.
- Say plainly when something could not be tested.
- Do not say something was uploaded, published or tested unless it was.

**Start now: read both files, inspect the project, report, and do Phase 1.**
