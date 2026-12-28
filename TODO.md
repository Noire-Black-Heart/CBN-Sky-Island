# Sky Island BN Port - Project Status & Sub-Mod Index

## 1. Core Mod (`CBN_Sky_Island`) — Implemented

### Core Loop & Dimensions
- [x] Pocket dimension sanctuary (`sky_island_home`) + legacy overworld fallback (`z=10/9`)
- [x] Fresh per-expedition raid dimensions (`sky_island_raid_*`) with automatic cleanup on return/death
- [x] Warp obelisk expeditions & return obelisk extraction (red-room serialized item transfer)
- [x] Warp sickness system (pulse timer, escalating debuffs, disintegration)
- [x] Sidebar expedition timer widget (`sidebar_widget.lua`)
- [x] Death protection & token preservation (warp shards, material tokens, vortex tokens)

### Upgrades, Progression & Difficulty
- [x] Heart of the Island hub (services, healing, stats, upgrade viewer, information)
- [x] Rank-up progression & milestones
- [x] Difficulty settings menu (warp pulse timing, return behavior, emergency return modes)
- [x] Expedition length unlocks (Quick / Large / Extended)
- [x] Stability upgrades (up to 7 tiers), Scouting upgrades (up to 8 tiers + Clairvoyance), Landing upgrades (up to 8 tiers), Multiple exits (up to 5 return obelisks)
- [x] Alternative raid start locations (Field, Basement, Rooftop, Science Lab with catalyst)
- [x] Landing abilities while warpcloaked (Flight cleanup, Water Walking, Wall Phasing — `landing_abilities.lua`)
- [x] Secure containers (`Alpha` through `Kappa` — death-persistent serialized storage in `secure_container.lua`)
- [x] Dedicated `CC_WARP` Sky Island crafting category & subcategories
- [x] Challenge Mode & Mutated Dimensions (`challenge_mode.lua` — 6 modifiers including Endless Megacity, Scorching Heat, Bitter Cold, Relentless Horde, Accelerated Warp, Heavy Gravity)

### Sanctuary Base Building, Residents & World
- [x] Infinity nodes (tree, stone, ore) & material token economy
- [x] Copyplate imprinting for special facilities (Autodoc, Nanofabricator, CVD Machine — `iuse.lua`)
- [x] Non-destructive Lua 3x3 OMT island construction engine (`island_construction.lua`, `island_blueprints.lua`)
- [x] Island environmental facilities (`island_environment.lua` — Climate Control, Weather Shield, Radiation Scrubber)
- [x] Resident merchants & extensible NPC service registry (`merchants.lua` — Munitions Dealer, Botanist & Decorator, BN Bionics Surgeon)
- [x] Cross-dimension NPC companion coordination (`npc_companions.lua`)
- [x] Island Residents & Population Prosperity system (`island_residents.lua` — Maid/Butler, Greenhouse Gardener, Workshop Technician, Background Dispatcher, skill aptitudes, trust, Heart manager, plugin API)
- [x] Resident Commissions & Bond Quest Framework (`resident_commissions.lua` — 19 role-based & Trusted recurring commissions across 5 roles, bottled liquid delivery, `on_mon_death` hunting & safe extraction tracking, vanilla NPC dialogue integration, Heart Commission Board, sidebar status snippet, and extensible commission plugin API)
- [x] Major BN mod integrations (`mod_integrations.lua` & `mod_interactions/` — Aftershock, Arcana, Cata++, MagicalNights, Jake's Squirrel Mod)
- [x] Localization (`lang/zh_CN.po` / `.mo`, `lang/ru_RU.po` / `.mo`)

---

## 2. Companion Sub-Mods (Optional Add-ons)

| Sub-Mod ID | Folder (`mod_repo/` & `game0/mods/`) | Status | Summary |
| :--- | :--- | :--- | :--- |
| `CBN_Sky_Island_Sanctuary_Plus` | `CBN-Sky-Island-Sanctuary-Plus` | Implemented | Decoupled via resident & commission plugin APIs. Adds Warp Tranquilizer Pistol, Dual-Mode Warp Fulton Extractor (Maid Conditioning, Astral Remodeling, 1:1 Direct Body Transfer), 8 unique + 4 generic Sky Island beauties, Maid Night Service dialogue, 10 globally-unique mutated monster-girl landmark guardians (with kindred monster factions, wild survival ward, 10 unique 2-stage dialogue trees, and **30 handcrafted 3-stage Bond Quests + 10 repeatable wishes** unlocking permanent Mastery Stars `★`, +50% specialty yield, +35% rare rate & Tier I–V Expedition Bond Resonance aura), and a 5th Mutation Specialty Vault. Includes `zh_CN` translation. |
| `CBN_Sky_Island_Warp_Vehicles` | `CBN-Sky-Island-Warp-Vehicles` | Implemented | 4-tier **Warp Vehicle Engineering** engram progression (`I` → `IV`) adding **19 compact, space-compressed `FOLDABLE` functional vehicle parts** (enhanced motor, V8 engine, 100k battery, quantum solar, minireactor, all-in-one omni-workshop, galley & chemlab, 200L freezer, tactical bunk seat, 500L cargo space, 60L fluid tank, armored off-road wheel for foldable light/steerable mounts, armored omnicam, tactical autopilot/camera hub, turret fire-control core, turret autoloader, armored roof, composite plating, heavy ram). Designed to pair with vanilla foldable carbon frames/doors and all 67 vanilla foldable turrets (incl. M2 Browning) without bloating the vehicle install UI. Includes `zh_CN` translation. |

---

## 3. Remaining / Future TODO

### Polish & Minor Parity
- [ ] **Heartseed consumption**: Ensure heartseed disappears cleanly after building the Heart (verify edge cases)
- [ ] **Portal storm cancellation**: Verify/expand Heart service to clear active portal storms if enabled
- [ ] **In-game balance & playtest pass**:
  - Verify `CBN_Sky_Island_Warp_Vehicles` folded vehicle weight/volume feel with M2 Browning + full expedition loadout
  - Tune Warp Shard / Material Token costs across Tier I–IV Vehicle Engrams based on playtesting

### Engine-Dependent / Long-Term Wishlist
- [ ] **True "Capsule Corp" Arbitrary Vehicle Serialization**: Requires Cataclysm-BN C++ Lua bindings for `vehicle::serialize` / `deserialize` + `map::add_vehicle` / `destroy_vehicle` (currently BN only exposes `WrappedVehicle` read/fuel/replace APIs).

## Notes
- BN lacks DDA EOCs; core logic uses Lua hooks, iuse handlers, and serialized item/storage state.
- Sub-mods live in `g:\games\CDDA\bn\mod_repo\<SubMod>` and are junction-linked into `g:\games\CDDA\bn\game0\mods\<SubMod>`.
