# CRITICAL FIRST INSTRUCTION — REPLACE THE ENTIRE EXISTING UI

Before implementing gameplay systems or building on top of any existing interface, inspect the Roblox project and **remove all existing user-interface designs and UI instances**. Do not keep, reuse, reskin, or partially patch the old UI. Treat the existing interface as disposable and create a completely new, cohesive Idle Dinosaur UI from the ground up.

This means replacing all existing UI screens and components, including (where present) ScreenGuis, frames, buttons, labels, menus, HUD elements, inventory/shop interfaces, navigation, popups, notifications, and other player-facing interface elements in StarterGui, PlayerGui, or elsewhere. Remove obsolete UI scripts and controllers when they belong only to the discarded interface. Check references and dependencies before removing anything so the new UI does not break gameplay systems.

Build **the complete interface for the whole game**, not just the first screen or a temporary prototype. Every system and feature specified in this prompt must have its own finished, usable UI and fit into one consistent design language: all ten navigation tabs, Enclosure/clicking screen, inventory and category views, upgrades, shop, Economy (selling and market), trading flows, Auction House (auctions and fixed-price listings), leaderboards, achievements, settings, profiles, progression/prestige screens, generators, DNA mutation machine, offline-reward popup, tutorials, confirmations, notifications, and all relevant empty, loading, locked, error, and success states. Include responsive layouts and usable controls for mobile, tablet, and desktop.

Do not leave placeholder buttons, dead tabs, unconnected mockups, or important systems accessible only through developer commands. Connect every UI control to the real underlying game systems and display authoritative player/server state. Keep UI code modular and separate from server-authoritative gameplay logic. Preserve useful non-UI gameplay code, data, assets, and services; this instruction is to replace the interface, **not to wipe the entire game project or erase player data**. If existing gameplay code is tightly coupled to the old UI, refactor the boundary carefully and verify the replacement works.

Make this the first implementation priority: establish the new UI architecture and visual system, then implement and integrate the full set of screens as their corresponding gameplay systems are built. Do not publish the experience without the user's approval.

---

# IDLE DINOSAUR — MASTER BUILD PROMPT

> **Project:** Idle Dinosaur  
> **Platform:** Roblox  
> **Implementation:** Roblox Studio / Luau  
> **Target:** A complete, playable, expandable idle-clicker game.

---

# 1. Your role and the required outcome

Act as a senior Roblox game engineer, systems architect, gameplay designer, UI engineer, economy designer, security engineer, and QA tester. Your job is to turn this specification into a real Roblox Studio project.

**Idle Dinosaur** is a dinosaur-themed idle/clicker game inspired by the broad progression loop of Idle Potato Game. It must have its own identity, visual design, content, code, and progression. Do not copy another game's assets, branding, scripts, or proprietary content.

## Non-negotiable delivery rules

1. Build working Roblox Studio systems in Luau. Do not stop at a design document, mock-up, or pseudocode.
2. Inspect the existing place/project before changing it. Preserve useful existing work and report the current project structure.
3. Work in implementation phases. Establish foundations first, then build gameplay systems, persistence, UI, multiplayer systems, and polish.
4. Keep the code modular, readable, maintainable, and extensible. Use descriptive names, sensible module boundaries, configuration modules, and comments for non-obvious logic.
5. Do not put the entire game in one giant Script or LocalScript. Separate server systems, client controllers, shared configuration/data, UI components, and persistence.
6. Do not leave fake buttons, inert interfaces, TODO-only implementations, or UI that appears functional but does nothing. Clearly label any feature that cannot yet be completed.
7. Test changes in Roblox Studio and fix errors before moving on. Use multi-client tests for trading, auctions, and other multiplayer features.
8. Never claim that a system is complete or tested unless it has actually been implemented and tested. Maintain a checklist of completed, incomplete, and blocked requirements.
9. Do not silently discard a requirement. When requirements conflict, identify the conflict and preserve the user's explicit decisions. When a detail is undecided, make it configurable or record it as a decision needed later.
10. Prefer native Roblox services and APIs. Do not introduce unnecessary external dependencies. If a third-party library is genuinely useful, explain why and make it replaceable.
11. Build for desktop, tablet, and mobile. UI must be usable with mouse, touch, and different screen sizes.
12. Prioritize correctness, secure server logic, persistence integrity, and performance over rushing to add visual effects.

The final goal is an actual playable game with a coherent core loop. Do not attempt to implement every advanced feature in one untested step. Deliver a working vertical slice first, then extend it without breaking earlier systems.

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

# 3. Main UI and navigation

Use a simple, clean interface with a **left-side navigation bar**. Avoid an excessively flashy or cluttered layout. The selected tab replaces the main content area. The dinosaur click target appears only while the player is viewing the Enclosure tab; leaving the Enclosure tab hides it, and returning restores the Enclosure screen.

Create these ten tabs:

1. **Enclosure** — main gameplay screen and current dinosaur click target.
2. **Inventory** — Dinosaurs, Fossils/Materials, Potions, and Eggs.
3. **Upgrades** — the five basic run upgrades.
4. **Shop** — eggs, Enclosure crates, potions, and a reserved Special section.
5. **Economy** — combined market and selling interface.
6. **Trading** — same-server player-to-player trading.
7. **Auction House** — global dinosaur/Enclosure auctions and item listings.
8. **Leaderboards** — multiple global rankings.
9. **Achievements** — tiered and hidden achievements.
10. **Settings** — player preferences and privacy.

Locked tabs should remain visible with a lock icon and the required player level. When a tab unlocks, show a special unlock animation and notification, but do not force the player to navigate to it.

### Enclosure screen

- Show the currently equipped dinosaur prominently as the click/tap target.
- Clicking/tapping the dinosaur awards Fossils based on the player's current stats and bonuses.
- Show current money, Fossil counts, production information, active bonuses, and useful progression indicators.
- Make the main click target responsive on touch devices.
- Do not require the player to remain on the Enclosure tab for autoclickers or other background production systems to function.

### Tutorial and help

Provide a short, optional, skippable tutorial covering clicking, Fossils, selling, upgrades, and the Shop. Make help accessible later through the UI. Do not force the full tutorial on returning players.

### Initial release scope

- Do not add daily/weekly quests to the initial release.
- Do not add live events to the initial release. Keep the architecture extensible for future seasonal or limited-time events.
- Do not implement loadouts in the initial release. Keep them as a possible future feature.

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
- On rejoin, show an offline rewards popup with total rewards and a **toggleable dropdown** containing a detailed breakdown by production source (for example, Normal Fossils, Silver Fossils, and any other eligible system).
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

Create separate inventory categories:
- Dinosaurs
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
- Show the player the next Evolution reward, cash requirement, and progress.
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
- Provide a cinematic Ascension effect: a comet/meteor descends from the sky and impacts on or near the dinosaur, followed by a transformation. It should feel dramatic but must not obstruct or delay the actual server-side transaction. The visual can be client-rendered after the server confirms success.

---

# 14. Generators and DNA mutation system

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
- High-rarity auctions should be announced globally with a notification. Show a floating notification icon with a red circular unread-count badge near the top-right of the UI. Clicking the icon opens the notification list and allows the player to open the corresponding auction.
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
  - UI assets/components that are safe to replicate.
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
  - UI controllers.
  - Client-only visual effects.
- **StarterGui**
  - Main navigation and tab UI.
  - Popups, notifications, tutorial, inventory, and other screens.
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

# 24. UI, visual feedback, audio, and performance

### Visual direction

- Simple, clean, easy-to-read interface.
- Left navigation tabs.
- Clear hierarchy between headings, currencies, buttons, item cards, and information.
- Avoid excessive glow, flashing, clutter, and oversized effects.
- Use a consistent dinosaur-themed visual identity.
- Use original or properly licensed assets. Do not scrape/copy another game's assets.

### Interaction feedback

Give feedback for:
- Clicking and Fossil collection.
- Silver Fossil drops.
- Crits and Super Crits.
- Combo growth and reset.
- Buying upgrades.
- Hatching and merging.
- Selling.
- Market refresh.
- Offline rewards.
- Tab unlocks.
- Evolution and Ascension.
- Trade requests and completed trades.
- Auction bids, wins, failures, and sales.
- Listing purchases and cancellations.
- Achievement unlocks and monetisation purchases.

Important actions should have confirmation screens where appropriate. Avoid forcing repeated confirmation for routine actions that are safe and reversible.

### Mobile and performance

- Build responsive layouts for phone, tablet, and desktop.
- Ensure touch targets are large enough and do not depend on hover.
- Avoid expensive loops, unbounded event listeners, excessive UI instances, and unnecessary per-frame work.
- Avoid firing a RemoteEvent on every visual frame.
- Use efficient updates and clean up connections when UI is destroyed or tabs change.
- Make performance settings meaningful.
- Provide graceful visual fallbacks if an asset fails to load.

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
- Build the main UI shell and left navigation.

**Acceptance:** A player can join, load valid data, see the main tabs, change tabs, and leave/rejoin without losing saved data.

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
- Responsive UI and accessibility checks.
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

# 29. How to work with the user

The user wants the AI to actually build the game, not simply explain how to build it.

At the beginning:
1. Inspect the current Roblox Studio project and any connected repository/files.
2. Report what already exists and what is missing.
3. Present a short phased implementation plan.
4. Start with Phase 1 and continue into the working core loop.

During development:
- Ask only when a decision is genuinely blocking. Otherwise use the configurable/TBD approach above and keep implementing.
- Do not repeatedly ask questions that have already been answered in this specification.
- Preserve the confirmed design decisions.
- Keep progress reports factual: identify changed files, implemented systems, tests run, test results, and known issues.
- Do not claim to have uploaded, published, or tested something unless that action actually succeeded.
- Do not publish the Roblox experience or expose it publicly without explicit approval.
- Make it easy for the user to modify balance, content, and features later.

**Start by inspecting the existing project. Then build Phase 1, test it, and continue through the phases in order. The objective is a functioning, secure, maintainable Roblox game—not a concept document.**
