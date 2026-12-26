-- Sky Islands BN Port - Major BN Mod Integrations
-- Bridges BN's native mod_interactions/<mod_id>/ JSON patches with dynamic Lua
-- features: merchant specialty catalogs (via merchants.register_service),
-- Heart of the Island mana restoration, bonus mission pool extensions, and a
-- live status viewer in the Heart Information menu.

local integrations = {}
local util = require("util")

local MOD_SPECS = {
  {
    key = "magical_nights",
    mod_id = "MagicalNights",
    name = locale.gettext("Magical Nights"),
    sig_item = "crystallized_mana",
    sig_mon = "mon_demon_spider",
    merchant = "plant",
    merchant_label = locale.gettext("[Magical Nights] Arcane Mana & Spellcraft Supplies"),
    merchant_subtitle = locale.gettext("Clover has stocked enchanted reagents and grimoires attuned to Magical Nights."),
    summary = locale.gettext("Heart heals restore full Mana; heart recipes for Crystallized Mana & Mana Potions; Clover's Arcane catalog; Demon Spider & Black Dragon bounties."),
    catalog = {
      { item_id = "crystallized_mana",       qty = 3, currency = "shards", cost = 2,  label = locale.gettext("Crystallized Mana (x3)") },
      { item_id = "mana_potion",             qty = 2, currency = "shards", cost = 3,  label = locale.gettext("Mana Potion (x2)") },
      { item_id = "potion_starter_superior", qty = 2, currency = "tokens", cost = 30, label = locale.gettext("Superior Potion Starter (x2)") },
      { item_id = "alumentum",               qty = 5, currency = "tokens", cost = 25, label = locale.gettext("Alumentum (x5)") },
      { item_id = "rune_magus",              qty = 1, currency = "shards", cost = 4,  label = locale.gettext("Magus Rune") },
      { item_id = "rune_druid",              qty = 1, currency = "shards", cost = 4,  label = locale.gettext("Druid Rune") },
      { item_id = "rune_technomancer",       qty = 1, currency = "shards", cost = 4,  label = locale.gettext("Technomancer Rune") },
      { item_id = "rune_biomancer",          qty = 1, currency = "shards", cost = 4,  label = locale.gettext("Biomancer Rune") },
      { item_id = "alchemy_basic",           qty = 1, currency = "shards", cost = 5,  label = locale.gettext("A Beginner's Guide to Alchemy") },
      { item_id = "techno_basic",            qty = 1, currency = "shards", cost = 5,  label = locale.gettext("Magitek Illustrated") },
    },
    missions = {
      { tier = 1, id = "MISSION_BONUS_MN_DEMON_SPIDERS", reward_name = "RAID: Purge demon spider brood", name = locale.gettext("Purge demon spider brood"), reward = 22, weight = 8 },
      { tier = 2, id = "MISSION_BONUS_MN_BLACK_DRAGON",  reward_name = "RAID: Slay young black dragon",  name = locale.gettext("Slay young black dragon"),  reward = 32, weight = 8 },
    },
  },
  {
    key = "arcana",
    mod_id = "Arcana",
    name = locale.gettext("Arcana and Magic Items"),
    sig_item = "essence_pure",
    sig_mon = "mon_spirit_of_fire",
    merchant = "plant",
    merchant_label = locale.gettext("[Arcana] Essence, Elixirs & Occult Tomes"),
    merchant_subtitle = locale.gettext("Clover gathered rare Arcana essences, potions, and occult study texts."),
    summary = locale.gettext("Heart recipes for Dull/Regular/Blood/Pure Essence & Silver Potions; Clover's Arcana catalog; Fire Spirit & Archon bounties."),
    catalog = {
      { item_id = "essence_dull",           qty = 30, currency = "tokens", cost = 20, label = locale.gettext("Dull Essence (x30)") },
      { item_id = "essence",                qty = 10, currency = "shards", cost = 2,  label = locale.gettext("Arcane Essence (x10)") },
      { item_id = "essence_blood",          qty = 10, currency = "shards", cost = 3,  label = locale.gettext("Blood Essence (x10)") },
      { item_id = "essence_pure",           qty = 3,  currency = "shards", cost = 5,  label = locale.gettext("Crystallized Essence (x3)") },
      { item_id = "arcana_mana_potion",     qty = 1,  currency = "shards", cost = 3,  label = locale.gettext("Silver Potion (Mana)") },
      { item_id = "healing_potion",         qty = 1,  currency = "shards", cost = 3,  label = locale.gettext("Red Potion (Healing)") },
      { item_id = "speed_potion",           qty = 1,  currency = "shards", cost = 3,  label = locale.gettext("Yellow Potion (Speed)") },
      { item_id = "book_magicfordummies",   qty = 1,  currency = "shards", cost = 4,  label = locale.gettext("Apprentice's Notes") },
      { item_id = "book_potioncraft",       qty = 1,  currency = "shards", cost = 6,  label = locale.gettext("History of Alchemy") },
      { item_id = "bio_essence_surge_cell", qty = 1,  currency = "shards", cost = 12, label = locale.gettext("Essence Surge Cell CBM") },
    },
    missions = {
      { tier = 1, id = "MISSION_BONUS_ARCANA_FIRE",   reward_name = "RAID: Banish fire spirits",      name = locale.gettext("Banish fire spirits"),      reward = 20, weight = 8 },
      { tier = 2, id = "MISSION_BONUS_ARCANA_ARCHON", reward_name = "RAID: Slay host of the archon",  name = locale.gettext("Slay host of the archon"),  reward = 30, weight = 8 },
    },
  },
  {
    key = "aftershock",
    mod_id = "aftershock",
    name = locale.gettext("Aftershock"),
    sig_item = "afs_bio_skullgun",
    sig_mon = "afs_mon_sentinel_lx",
    merchant = "bionic",
    merchant_label = locale.gettext("[Aftershock] Sci-Fi Bionics & Frontier Gear"),
    merchant_subtitle = locale.gettext("Dr. Viktor acquired Aftershock frontier cybernetics, titanium gear, and high-tech ordnance."),
    summary = locale.gettext("Heart recipes for Titanium, Nutriment Pills, Sundew & Electroshock Grenades; Dr. Viktor's Aftershock catalog; Wraitheon Sentinel & Brain Blaster bounties."),
    catalog = {
      { item_id = "afs_titanium_small",          qty = 5, currency = "tokens", cost = 40, label = locale.gettext("Titanium Ingots (x5)") },
      { item_id = "afs_calorie_pill",            qty = 6, currency = "tokens", cost = 20, label = locale.gettext("Nutriment Pills (x6)") },
      { item_id = "afs_sundew",                  qty = 2, currency = "shards", cost = 3,  label = locale.gettext("Sundew Stimulant (x2)") },
      { item_id = "afs_electroshock_grenade_1",  qty = 2, currency = "shards", cost = 4,  label = locale.gettext("Electroshock Grenade (x2)") },
      { item_id = "afs_bio_wind_turbine",        qty = 1, currency = "shards", cost = 8,  label = locale.gettext("Wind Turbine CBM") },
      { item_id = "afs_bio_precision_solderers", qty = 1, currency = "shards", cost = 8,  label = locale.gettext("Precision Solderers CBM") },
      { item_id = "afs_bio_skullgun",            qty = 1, currency = "shards", cost = 14, label = locale.gettext("Skullgun CBM") },
      { item_id = "afs_titanium_vest",           qty = 1, currency = "shards", cost = 10, label = locale.gettext("Titanium Vest") },
      { item_id = "afs_hardlight_longbow",       qty = 1, currency = "shards", cost = 12, label = locale.gettext("Hard-Light Longbow") },
      { item_id = "afs_bag_of_holding",          qty = 1, currency = "shards", cost = 18, label = locale.gettext("Bag of Holding") },
    },
    missions = {
      { tier = 1, id = "MISSION_BONUS_AFS_SENTINELS", reward_name = "RAID: Destroy Wraitheon sentinels", name = locale.gettext("Destroy Wraitheon sentinels"), reward = 22, weight = 8 },
      { tier = 2, id = "MISSION_BONUS_AFS_TURRETS",   reward_name = "RAID: Neutralize brain blasters",   name = locale.gettext("Neutralize brain blasters"),   reward = 26, weight = 8 },
    },
  },
  {
    key = "catapp",
    mod_id = "Cata++",
    name = locale.gettext("Cataclysm++"),
    sig_item = "bio_laser_armgun",
    sig_mon = "mon_zombie_bio_reanimated",
    merchant = "bionic",
    merchant_label = locale.gettext("[Cataclysm++] Bio-Weapon CBMs & Super-Soldier Gear"),
    merchant_subtitle = locale.gettext("Dr. Viktor decrypted Cataclysm++ bio-weapon schematics and high-grade combat bionics."),
    summary = locale.gettext("Heart recipes for Bio-Ampoules & Hemoampoules; Dr. Viktor's Cataclysm++ CBM catalog; Augmented Soldier & Abomination bounties."),
    catalog = {
      { item_id = "c_bioampoule",                qty = 3, currency = "shards", cost = 2,  label = locale.gettext("Bio-Ampoule (x3)") },
      { item_id = "mutagenic_ampoule",           qty = 1, currency = "shards", cost = 4,  label = locale.gettext("Mutagenic Hemoampoule") },
      { item_id = "purified_ampoule",            qty = 1, currency = "shards", cost = 4,  label = locale.gettext("Purified Hemoampoule") },
      { item_id = "iv_mutagen_super_soldier",    qty = 1, currency = "shards", cost = 10, label = locale.gettext("Nano-Mutagenic Serum") },
      { item_id = "bio_power_storage_sentinel",  qty = 1, currency = "shards", cost = 12, label = locale.gettext("Sentinel Power Storage CBM") },
      { item_id = "bio_hazard_shield",           qty = 1, currency = "shards", cost = 12, label = locale.gettext("Hazard Stabilizer System CBM") },
      { item_id = "bio_sword",                   qty = 1, currency = "shards", cost = 14, label = locale.gettext("Monomolecular Sword CBM") },
      { item_id = "bio_flamethrower",            qty = 1, currency = "shards", cost = 15, label = locale.gettext("Dual-Hand Flamethrower CBM") },
      { item_id = "bio_laser_armgun",            qty = 1, currency = "shards", cost = 18, label = locale.gettext("Laser Gatling Arm CBM") },
      { item_id = "surv_armor_suit_superalloy",  qty = 1, currency = "shards", cost = 16, label = locale.gettext("Survivor's Superalloy Scout Suit") },
    },
    missions = {
      { tier = 1, id = "MISSION_BONUS_CPP_BIO_SQUAD",   reward_name = "RAID: Eliminate augmented soldiers",  name = locale.gettext("Eliminate augmented soldiers"),  reward = 22, weight = 8 },
      { tier = 2, id = "MISSION_BONUS_CPP_ABOMINATION", reward_name = "RAID: Destroy augmented abomination", name = locale.gettext("Destroy augmented abomination"), reward = 30, weight = 8 },
    },
  },
  {
    key = "packrat",
    mod_id = "Jake's_Squirrel_mod",
    name = locale.gettext("Project: Packrat"),
    sig_item = "sq_hardlight_matrix",
    sig_mon = "mon_sq_gun_drone_2",
    merchant = "ammo",
    merchant_label = locale.gettext("[Project: Packrat] High-Tech Armory & Packrat Gear"),
    merchant_subtitle = locale.gettext("Carlos sourced Project: Packrat depleted uranium rounds, hardlight cores, and legendary packs."),
    summary = locale.gettext("Heart recipes for Nanopack Bandages, Stimpacks, Stamina Juice, Hardlight Matrices & Fusion Cores; Carlos's Packrat high-tech catalog; Rogue Drone bounties."),
    catalog = {
      { item_id = "sq_nanobandages",         qty = 3,  currency = "shards", cost = 2,  label = locale.gettext("Nanopackaged Bandages (x3)") },
      { item_id = "sq_stimpack",             qty = 2,  currency = "shards", cost = 3,  label = locale.gettext("Combat Stimulant (x2)") },
      { item_id = "sq_healingfactor",        qty = 1,  currency = "shards", cost = 5,  label = locale.gettext("Healing Factor Injector") },
      { item_id = "sq_556_du",               qty = 40, currency = "shards", cost = 4,  label = locale.gettext("5.56x45mm HVP DU Ammo (x40)") },
      { item_id = "sq_762_51_du",            qty = 40, currency = "shards", cost = 5,  label = locale.gettext("7.62x51mm HVP DU Ammo (x40)") },
      { item_id = "sq_du_rail",              qty = 20, currency = "shards", cost = 6,  label = locale.gettext("Depleted Uranium Rails (x20)") },
      { item_id = "sq_hardlight_matrix",     qty = 1,  currency = "shards", cost = 6,  label = locale.gettext("Photon Solidification Matrix") },
      { item_id = "sq_fusion_core",          qty = 1,  currency = "shards", cost = 8,  label = locale.gettext("Fusion Core") },
      { item_id = "sq_typeboy",              qty = 1,  currency = "shards", cost = 8,  label = locale.gettext("Type-Boy Smart Wrist Device") },
      { item_id = "sq_squirrel_pack",        qty = 1,  currency = "shards", cost = 12, label = locale.gettext("Rat-Pack (120L Fireproof)") },
      { item_id = "sq_dimension_pack",       qty = 1,  currency = "shards", cost = 24, label = locale.gettext("Dimensional Stabilizer Pack (300L)") },
      { item_id = "sq_recipe_lab_hardlight", qty = 1,  currency = "shards", cost = 12, label = locale.gettext("Lab Journal - Mizuno (Hardlight)") },
      { item_id = "sq_recipe_lab_fusion",    qty = 1,  currency = "shards", cost = 14, label = locale.gettext("Lab Journal - Red (Gauss)") },
    },
    missions = {
      { tier = 1, id = "MISSION_BONUS_SQ_DRONES",     reward_name = "RAID: Scrap rogue striker drones", name = locale.gettext("Scrap rogue striker drones"), reward = 22, weight = 8 },
      { tier = 2, id = "MISSION_BONUS_SQ_JUGGERNAUT", reward_name = "RAID: Destroy drone juggernaut",   name = locale.gettext("Destroy drone juggernaut"),   reward = 30, weight = 8 },
    },
  },
}

local function check_item_valid(item_id)
  if not item_id or not ItypeId then return false end
  local ok, tid = pcall(ItypeId.new, item_id)
  if not ok or not tid or type(tid.is_valid) ~= "function" then return false end
  return tid:is_valid()
end

local function check_mon_valid(mon_id)
  if not mon_id or not MonsterTypeId then return false end
  local ok, mid = pcall(MonsterTypeId.new, mon_id)
  if not ok or not mid or type(mid.is_valid) ~= "function" then return false end
  return mid:is_valid()
end

function integrations.is_spec_active(spec)
  if not spec then return false end
  return check_item_valid(spec.sig_item) and check_mon_valid(spec.sig_mon)
end

function integrations.is_active(key)
  for _, spec in ipairs(MOD_SPECS) do
    if spec.key == key then
      return integrations.is_spec_active(spec)
    end
  end
  return false
end

function integrations.get_active_specs()
  local list = {}
  for _, spec in ipairs(MOD_SPECS) do
    if integrations.is_spec_active(spec) then
      table.insert(list, spec)
    end
  end
  return list
end

-- Inventory helpers for integration specialty shops
local function count_items(player, item_id)
  local total = 0
  for _, item in ipairs(player:all_items(false)) do
    if item:get_type():str() == item_id then
      total = total + (item:is_stackable() and item.charges or 1)
    end
  end
  return total
end

local function remove_items(player, item_id, count)
  if count <= 0 then return true end
  local remaining = count
  for _, item in ipairs(player:all_items(false)) do
    if remaining <= 0 then break end
    if item:get_type():str() == item_id then
      if item:is_stackable() then
        local take = math.min(item.charges, remaining)
        item:mod_charges(-take)
        remaining = remaining - take
        if item.charges <= 0 then
          player:remove_item(item)
        end
      else
        player:remove_item(item)
        remaining = remaining - 1
      end
    end
  end
  return remaining == 0
end

local function grant_items(player, item_id, qty)
  if not check_item_valid(item_id) then return false end
  local tid = ItypeId.new(item_id)
  qty = qty or 1
  if qty <= 0 then return true end
  local first = player:create_item(tid, -1)
  if not first then return false end
  if first:is_stackable() then
    local diff = qty - first.charges
    if diff ~= 0 then
      first:mod_charges(diff)
    end
  else
    for _ = 2, qty do
      player:create_item(tid, -1)
    end
  end
  return true
end

local function open_specialty_shop(player, spec)
  while true do
    local tokens = count_items(player, "skyisland_material_token")
    local shards = count_items(player, "skyisland_warp_shard")

    local ui = UiList.new()
    ui:title(string.format(
      locale.gettext("%s Specialty Supply (Tokens: %d | Shards: %d)"),
      spec.name, tokens, shards
    ))
    ui:text(spec.merchant_subtitle)

    local valid_entries = {}
    local idx = 1
    for _, entry in ipairs(spec.catalog) do
      if check_item_valid(entry.item_id) then
        local price_str = entry.currency == "shards"
          and string.format(locale.gettext("%d Shards"), entry.cost)
          or string.format(locale.gettext("%d Tokens"), entry.cost)
        ui:add(idx, string.format(locale.gettext("%s — %s"), entry.label, price_str))
        valid_entries[idx] = entry
        idx = idx + 1
      end
    end

    ui:add(idx, locale.gettext("Back"))
    local choice = ui:query()
    local entry = valid_entries[choice]
    if not entry then
      return
    end

    local cur_item = entry.currency == "shards" and "skyisland_warp_shard" or "skyisland_material_token"
    if count_items(player, cur_item) < entry.cost then
      gapi.add_msg(locale.gettext("You don't have enough currency for that item."))
    else
      remove_items(player, cur_item, entry.cost)
      if grant_items(player, entry.item_id, entry.qty) then
        gapi.add_msg(string.format(locale.gettext("Purchased: %s!"), entry.label))
      end
    end
  end
end

-- Register conditional merchant specialty services via Phase 5A plugin hook
function integrations.register_merchant_services()
  local ok, merchants = pcall(require, "merchants")
  if not ok or not merchants or type(merchants.register_service) ~= "function" then
    return
  end

  for _, spec in ipairs(MOD_SPECS) do
    local captured = spec
    merchants.register_service(captured.merchant, {
      id = "mod_integration_" .. captured.key,
      condition = function()
        return integrations.is_spec_active(captured)
      end,
      label = function()
        return captured.merchant_label
      end,
      handler = function(player)
        open_specialty_shop(player, captured)
      end,
    })
  end
  util.debug_log("Registered conditional mod integration merchant services")
end

-- Restore mana pool when healing at Heart of the Island (MagicalNights / Arcana)
function integrations.on_heart_heal(player)
  if not player or type(player.get_magic) ~= "function" then return end
  local ok, magic = pcall(function() return player:get_magic() end)
  if not ok or not magic then return end
  if type(magic.max_mana) == "function" and type(magic.set_mana) == "function" then
    local max_m = magic:max_mana(player)
    if max_m and max_m > 0 then
      local cur_m = type(magic.available_mana) == "function" and magic:available_mana() or 0
      if cur_m < max_m then
        magic:set_mana(max_m)
        gapi.add_msg(locale.gettext("The Heart of the Island also refills your mana pool to full!"))
      end
    end
  end
end

-- Return all mod integration mission reward entries so missions.lua can register them
function integrations.get_all_mission_rewards()
  local out = {}
  for _, spec in ipairs(MOD_SPECS) do
    for _, m in ipairs(spec.missions or {}) do
      table.insert(out, { name = m.reward_name, reward = m.reward })
    end
  end
  return out
end

-- Append active mod integration missions into the weighted bonus mission pool
function integrations.append_bonus_missions(mission_pool, hard_tier)
  if not mission_pool or (hard_tier or 0) < 1 then return end
  for _, spec in ipairs(MOD_SPECS) do
    if integrations.is_spec_active(spec) then
      for _, m in ipairs(spec.missions or {}) do
        if hard_tier >= m.tier then
          table.insert(mission_pool, {
            id = m.id,
            weight = m.weight,
            name = m.name,
            has_target = true,
          })
        end
      end
    end
  end
end

-- Display active/available mod integrations in Heart Information menu
function integrations.show_status_menu()
  local active_count = 0
  local ui = UiList.new()
  ui:title(locale.gettext("Mod Integrations Status"))
  ui:desc_enabled(true)

  local idx = 1
  for _, spec in ipairs(MOD_SPECS) do
    local active = integrations.is_spec_active(spec)
    if active then
      active_count = active_count + 1
      ui:add_w_desc(idx, string.format(locale.gettext("%s [ACTIVE]"), spec.name), spec.summary)
    else
      ui:add_w_desc(idx, string.format(locale.gettext("%s [Not Loaded]"), spec.name), spec.summary)
    end
    idx = idx + 1
  end

  ui:text(string.format(
    locale.gettext("Detected %d/%d supported major Bright Nights mods.\nNative mod_interactions recipes, bounties, and merchant specialties activate automatically."),
    active_count, #MOD_SPECS
  ))
  ui:add(idx, locale.gettext("Back"))
  ui:query()
end

return integrations
