-- Sky Islands BN Port - Resident Assignments & Population Prosperity System
-- Turns allied NPCs residing on the Sky Island into active sanctuary staff across
-- four workstation roles (Maid/Butler, Greenhouse Gardener, Workshop Technician,
-- Background Dispatcher), scales island-wide prosperity milestones by population,
-- evaluates native BN skills into S/A/B/C aptitudes, tracks trust & dialogue,
-- and provides both a Heart Resident Manager hub and NPC quick-interaction menu.

local residents = {}
local util = require("util")

local ROLES = {
  unassigned = {
    id = "unassigned",
    order = 0,
    name = function() return locale.gettext("Unassigned (Free / Standby)") end,
    short = function() return locale.gettext("Standby") end,
    desc = function()
      return locale.gettext("Rests on the island with no workstation duties. Still counts toward Sky Island population prosperity milestones.")
    end,
  },
  maid = {
    id = "maid",
    order = 1,
    name = function() return locale.gettext("Maid / Butler") end,
    short = function() return locale.gettext("Maid/Butler") end,
    desc = function()
      return locale.gettext("Welcomes you home with hot meals and morale boosts, washes filthy gear, and mends damaged equipment. Assigning 2 or more unlocks Maid Corps Grand Hospitality (full gear masterwork repair + Hearty Sanctuary Bento)!")
    end,
  },
  gardener = {
    id = "gardener",
    order = 2,
    name = function() return locale.gettext("Greenhouse Gardener") end,
    short = function() return locale.gettext("Gardener") end,
    desc = function()
      return locale.gettext("Automatically cultivates and harvests fresh vegetables, fruits, herbs, and seeds each cycle. Scales directly with your South Greenhouse tier (Lv 0-4) and Climate Control!")
    end,
  },
  technician = {
    id = "technician",
    order = 3,
    name = function() return locale.gettext("Workshop Technician") end,
    short = function() return locale.gettext("Technician") end,
    desc = function()
      return locale.gettext("Manufactures ammunition, charged batteries, medical supplies, and crafting parts. Assigning 2 or more triggers collaborative R&D for bonus Material Tokens and Warp Shards!")
    end,
  },
  dispatcher = {
    id = "dispatcher",
    order = 4,
    name = function() return locale.gettext("Background Dispatcher") end,
    short = function() return locale.gettext("Dispatcher") end,
    desc = function()
      return locale.gettext("Undertakes safe off-screen scavenging and rift expeditions on an independent queue, bringing back loot and steadily training native combat and survival skills without friendly-fire risks.")
    end,
  },
}

local ROLE_KEYS_ORDERED = { "unassigned", "maid", "gardener", "technician", "dispatcher" }

local STORAGE_BINS = {
  {
    key = "maid",
    name = function() return locale.gettext("Maid Pantry (Meals & Bentos)") end,
    short = function() return locale.gettext("Maid Pantry") end,
    empty_desc = function() return locale.gettext("Stores drinking water, hot dishes, and Hearty Sanctuary Bentos prepared by your Maid / Butler staff.\n\nCurrently empty.") end,
  },
  {
    key = "gardener",
    name = function() return locale.gettext("Gardener Harvest Bin (Crops, Herbs & Seeds)") end,
    short = function() return locale.gettext("Gardener Harvest Bin") end,
    empty_desc = function() return locale.gettext("Stores fresh vegetables, fruits, herbs, and seeds harvested by your Greenhouse Gardeners.\n\nCurrently empty.") end,
  },
  {
    key = "technician",
    name = function() return locale.gettext("Technician Workshop Bin (Ammo, Batteries, Meds & Parts)") end,
    short = function() return locale.gettext("Technician Workshop Bin") end,
    empty_desc = function() return locale.gettext("Stores ammunition, charged batteries, medical supplies, parts, and R&D tokens/shards crafted by your Workshop Technicians.\n\nCurrently empty.") end,
  },
  {
    key = "dispatcher",
    name = function() return locale.gettext("Dispatcher Expedition Vault (Scavenged & Rift Loot)") end,
    short = function() return locale.gettext("Dispatcher Expedition Vault") end,
    empty_desc = function() return locale.gettext("Stores off-screen scavenging hauls, bio-lab CBMs, and warp rift spoils recovered by your Background Dispatchers.\n\nCurrently empty.") end,
  },
  {
    key = "specialty",
    name = function() return locale.gettext("Mutation Specialty Vault (Honey, Milk, Silk & Gel)") end,
    short = function() return locale.gettext("Specialty Vault") end,
    empty_desc = function() return locale.gettext("Stores unique biological harvests produced by mutated and monster-girl residents (honey, royal jelly, fresh milk, cheese, spider silk, slime gel, berries, and eggs).\n\nCurrently empty.") end,
  },
}

-- Species & mutation specialty definitions (compatible with both vanilla BN and Monster Girls Mutations mod)
local SPECIES_DEFS = {
  {
    id = "bee",
    badge = function() return locale.gettext("Bee-Girl") end,
    harvest_desc = function() return locale.gettext("Honey, Honeycombs, Wax & rare Royal Jelly") end,
    traits = { "BEE", "WINGS_INSECT", "THRESH_INSECT" },
    default_role = "gardener",
    outputs = {
      { id = "honey_bottled", base = 2 },
      { id = "honeycomb", base = 2 },
      { id = "wax", base = 2, chance = 70 },
    },
    rare_trust = 10,
    rare_output = { id = "royal_jelly", qty = 1, chance = 45 },
  },
  {
    id = "cow",
    badge = function() return locale.gettext("Cow-Girl") end,
    harvest_desc = function() return locale.gettext("Fresh Raw Milk, Butter & Cheese") end,
    traits = { "THRESH_COWGIRL", "THRESH_CATTLE", "TAIL_CATTLE", "HORNS", "HORNS_CURLED", "HORNS_POINTED", "BOVINE_BULK" },
    default_role = "maid",
    outputs = {
      { id = "milk_raw", base = 3 },
      { id = "butter", base = 2, chance = 75 },
      { id = "cheese", base = 2, chance = 70 },
    },
    rare_trust = 10,
    rare_output = { id = "milk_raw", qty = 3, chance = 100 },
  },
  {
    id = "spider",
    badge = function() return locale.gettext("Spider-Girl") end,
    harvest_desc = function() return locale.gettext("Silk Thread, Cordage, Cloth & rare Kevlar Silk") end,
    traits = { "THRESH_SPIDERGIRL", "THRESH_SPIDER", "WEB_WEAVER", "WEB_SPINNER", "WEB_ROPE" },
    default_role = "technician",
    outputs = {
      { id = "thread", base = 40 },
      { id = "string_36", base = 2 },
      { id = "rag", base = 4, chance = 80 },
    },
    rare_trust = 10,
    rare_output = { id = "kevlar_plate", qty = 1, chance = 40 },
  },
  {
    id = "slime",
    badge = function() return locale.gettext("Slime-Girl") end,
    harvest_desc = function() return locale.gettext("Pure Slime Gel & rare Mutagen") end,
    traits = { "THRESH_SLIMEGIRL", "THRESH_SLIME", "SLIME_HANDS", "SLIMESPAWNER" },
    default_role = "technician",
    outputs = {
      { id = "slime_scrap", base = 4 },
    },
    rare_trust = 10,
    rare_output = { id = "mutagen", qty = 1, chance = 40 },
  },
  {
    id = "dryad",
    badge = function() return locale.gettext("Dryad") end,
    harvest_desc = function() return locale.gettext("Fresh Berries & Aromatic Herbs") end,
    traits = { "THRESH_DRYAD", "THRESH_PLANT", "LEAVES", "FLOWERS" },
    default_role = "gardener",
    outputs = {
      { id = "strawberries", base = 3 },
      { id = "blueberries", base = 3 },
      { id = "wild_herbs", base = 3, chance = 80 },
    },
  },
  {
    id = "harpy",
    badge = function() return locale.gettext("Harpy") end,
    harvest_desc = function() return locale.gettext("Fresh Eggs & Pristine Feathers") end,
    traits = { "THRESH_HARPY", "THRESH_BIRD", "WINGS_BIRD", "FEATHERS" },
    default_role = "dispatcher",
    outputs = {
      { id = "egg_bird", base = 3 },
      { id = "feather", base = 10 },
    },
  },
}

local SPECIES_BY_ID = {}
for _, sp in ipairs(SPECIES_DEFS) do
  SPECIES_BY_ID[sp.id] = sp
end

local function npc_has_mutation_str(npc, mut_id)
  if not npc or not mut_id or mut_id == "" then return false end
  local ok_id, mid = pcall(function() return MutationBranchId.new(mut_id) end)
  if not ok_id or not mid then return false end
  if type(mid.is_valid) == "function" then
    local ok_v, valid = pcall(function() return mid:is_valid() end)
    if not ok_v or not valid then return false end
  end
  if type(npc.has_trait) == "function" then
    local ok_h, has = pcall(function() return npc:has_trait(mid) end)
    if ok_h and has then return true end
  end
  return false
end

local function detect_npc_species_list(npc)
  local matched = {}
  local seen = {}
  if not npc then return matched end

  -- 1. Check explicit species tag (if assigned on spawn or preservation)
  if type(npc.get_value) == "function" then
    local explicit = npc:get_value("skyisland_species_tag")
    if explicit and explicit ~= "" and SPECIES_BY_ID[explicit] and not seen[explicit] then
      seen[explicit] = true
      table.insert(matched, SPECIES_BY_ID[explicit])
    end
  end

  -- 2. Inspect actual BN mutations (supports both vanilla BN and Monster Girls Mutations)
  local mut_set = {}
  if type(npc.get_mutations) == "function" then
    local ok_m, muts = pcall(function() return npc:get_mutations(false) end)
    if ok_m and type(muts) == "table" then
      for _, m in ipairs(muts) do
        local ms = (type(m.str) == "function" and m:str()) or tostring(m)
        if ms and ms ~= "" then
          mut_set[ms] = true
        end
      end
    end
  end

  for _, sp in ipairs(SPECIES_DEFS) do
    if not seen[sp.id] then
      for _, tid in ipairs(sp.traits) do
        if mut_set[tid] or npc_has_mutation_str(npc, tid) then
          seen[sp.id] = true
          table.insert(matched, sp)
          break
        end
      end
    end
  end

  return matched
end

local function format_species_badges(npc)
  local list = detect_npc_species_list(npc)
  if #list == 0 then return "" end
  local names = {}
  for _, sp in ipairs(list) do
    table.insert(names, sp.badge())
  end
  return "[" .. table.concat(names, "/") .. "]"
end

local function format_species_harvest_summary(npc)
  local list = detect_npc_species_list(npc)
  if #list == 0 then return "" end
  local parts = {}
  for _, sp in ipairs(list) do
    table.insert(parts, string.format("%s: %s", sp.badge(), sp.harvest_desc()))
  end
  return table.concat(parts, "; ")
end

local function apply_mutation_safe(npc, mut_id)
  if not npc or not mut_id or mut_id == "" or type(npc.set_mutation) ~= "function" then
    return false
  end
  local ok_id, mid = pcall(function() return MutationBranchId.new(mut_id) end)
  if not ok_id or not mid then return false end
  if type(mid.is_valid) == "function" then
    local ok_v, valid = pcall(function() return mid:is_valid() end)
    if not ok_v or not valid then return false end
  end
  local ok_set = pcall(function() npc:set_mutation(mid) end)
  return ok_set
end

local BIN_BY_KEY = {}
for _, b in ipairs(STORAGE_BINS) do
  BIN_BY_KEY[b.key] = b
end

local DISPATCH_ROUTES = {
  {
    id = "food",
    turns = 1,
    advanced = false,
    name = function() return locale.gettext("Food & Clean Water Foraging (1 Cycle)") end,
    short = function() return locale.gettext("Food Foraging") end,
    desc = function() return locale.gettext("Scavenges non-perishable rations, dried meat, protein drinks, and clean water. Trains Survival & Dodge.") end,
    skills = { "survival", "dodge" },
    loot = {
      { id = "water_clean", min = 2, max = 5 },
      { id = "jerky", min = 2, max = 4 },
      { id = "can_beans", min = 1, max = 2 },
      { id = "can_tuna", min = 1, max = 2 },
      { id = "protein_drink", min = 1, max = 2 },
    },
  },
  {
    id = "medical",
    turns = 1,
    advanced = false,
    name = function() return locale.gettext("Medical & Triage Run (1 Cycle)") end,
    short = function() return locale.gettext("Medical Run") end,
    desc = function() return locale.gettext("Recovers bandages, disinfectant, painkillers, antibiotics, and first aid kits. Trains First Aid & Survival.") end,
    skills = { "firstaid", "survival" },
    loot = {
      { id = "bandages", min = 2, max = 5 },
      { id = "disinfectant", min = 1, max = 3 },
      { id = "aspirin", min = 4, max = 8 },
      { id = "antibiotics", min = 2, max = 4, chance = 65 },
      { id = "1st_aid", min = 1, max = 1, chance = 45 },
    },
  },
  {
    id = "ammo",
    turns = 1,
    advanced = false,
    name = function() return locale.gettext("Munitions & Ordnance Sweep (1 Cycle)") end,
    short = function() return locale.gettext("Munitions Sweep") end,
    desc = function() return locale.gettext("Secures common and military-grade ammunition along with gunpowder. Trains Marksmanship & Rifles.") end,
    skills = { "gun", "rifle" },
    loot = {
      { id = "9mm", min = 15, max = 30 },
      { id = "shot_00", min = 8, max = 16 },
      { id = "556", min = 12, max = 24, chance = 75 },
      { id = "762_51", min = 8, max = 18, chance = 55 },
      { id = "gunpowder", min = 20, max = 45 },
    },
  },
  {
    id = "parts",
    turns = 1,
    advanced = false,
    name = function() return locale.gettext("Industrial & Electronic Salvage (1 Cycle)") end,
    short = function() return locale.gettext("Parts Salvage") end,
    desc = function() return locale.gettext("Strips machinery for scrap metal, electronic components, duct tape, and circuit modules. Trains Mechanics & Electronics.") end,
    skills = { "mechanics", "electronics" },
    loot = {
      { id = "scrap", min = 4, max = 8 },
      { id = "e_scrap", min = 4, max = 8 },
      { id = "cable", min = 6, max = 14 },
      { id = "duct_tape", min = 25, max = 60 },
      { id = "RAM", min = 1, max = 2, chance = 60 },
      { id = "processor", min = 1, max = 1, chance = 45 },
      { id = "power_supply", min = 1, max = 2, chance = 55 },
    },
  },
  {
    id = "biolab",
    turns = 2,
    advanced = true,
    name = function() return locale.gettext("[5+ Pop] High-Tier Bio-Lab Infiltration (2 Cycles)") end,
    short = function() return locale.gettext("Bio-Lab Infiltration") end,
    desc = function() return locale.gettext("Delves into sealed BN bio-tech vaults for anesthetic kits, mutagens, purifiers, and rare CBMs. Trains Electronics, First Aid & Melee.") end,
    skills = { "electronics", "firstaid", "melee" },
    loot = {
      { id = "anesthetic_kit", min = 1, max = 1, chance = 70 },
      { id = "mutagen", min = 1, max = 2, chance = 65 },
      { id = "purifier", min = 1, max = 2, chance = 65 },
      { id = "skyisland_material_token", min = 12, max = 24 },
    },
    bonus_pool = {
      "bio_power_storage",
      "bio_power_storage_mkII",
      "bio_batteries",
      "bio_armor_torso",
      "bio_nanobots",
    },
  },
  {
    id = "rift",
    turns = 2,
    advanced = true,
    name = function() return locale.gettext("[5+ Pop] High-Risk Warp Rift Expedition (2 Cycles)") end,
    short = function() return locale.gettext("Warp Rift Expedition") end,
    desc = function() return locale.gettext("Braves unstable dimensional fractures to harvest Warp Shards, Material Tokens, and occasional Vortex Tokens. Trains Melee, Dodge & Marksmanship.") end,
    skills = { "melee", "dodge", "gun" },
    loot = {
      { id = "skyisland_warp_shard", min = 2, max = 4 },
      { id = "skyisland_material_token", min = 20, max = 40 },
      { id = "skyisland_vortex_token", min = 1, max = 1, chance = 25 },
    },
  },
}

local ROUTE_BY_ID = {}
for _, r in ipairs(DISPATCH_ROUTES) do
  ROUTE_BY_ID[r.id] = r
end

-- Identify Sky Island resident merchants so they are excluded from ally population
local function is_skyisland_merchant(npc)
  if not npc then return false end
  if type(npc.get_value) == "function" then
    local tag = npc:get_value("skyisland_merchant_key")
    if tag and tag ~= "" then
      return true
    end
  end
  if type(npc.get_first_topic) == "function" then
    local topic = npc:get_first_topic()
    if type(topic) == "string" and topic:sub(1, 15) == "TALK_SKYISLAND_" then
      return true
    end
  end
  return false
end

local function get_current_day()
  if gapi and type(gapi.current_turn) == "function" then
    local ok, turn = pcall(gapi.current_turn)
    if ok and turn and type(turn.to_turn) == "function" then
      return math.floor(turn:to_turn() / 86400)
    end
  end
  return 0
end

local function infer_legacy_bin(item_id)
  if item_id == "skyisland_maid_bento" or item_id == "water_clean" or item_id == "potato_baked" then
    return "maid"
  end
  if item_id:sub(1, 5) == "seed_"
    or item_id == "tomato" or item_id == "potato" or item_id == "carrot" or item_id == "corn"
    or item_id == "pumpkin" or item_id == "lettuce" or item_id == "strawberries"
    or item_id == "blueberries" or item_id == "onion" or item_id == "garlic"
    or item_id == "wild_herbs" or item_id == "thyme" then
    return "gardener"
  end
  return "technician"
end

local function ensure_state(storage)
  storage.resident_profiles = storage.resident_profiles or {}
  storage.resident_bins = storage.resident_bins or {}
  for _, b in ipairs(STORAGE_BINS) do
    storage.resident_bins[b.key] = storage.resident_bins[b.key] or {}
  end
  -- Smoothly migrate any flat legacy resident_inbox items into categorized role bins
  if type(storage.resident_inbox) == "table" then
    for item_id, qty in pairs(storage.resident_inbox) do
      if type(qty) == "number" and qty > 0 then
        local bkey = infer_legacy_bin(item_id)
        storage.resident_bins[bkey][item_id] = (storage.resident_bins[bkey][item_id] or 0) + qty
      end
      storage.resident_inbox[item_id] = nil
    end
  end
  storage.resident_next_id = storage.resident_next_id or 1
  storage.resident_daily_backlog = storage.resident_daily_backlog or 0
  if storage.resident_last_day == nil then
    storage.resident_last_day = get_current_day()
  end
end

local function get_skill(npc, skill_name)
  if not npc or type(npc.get_skill_level) ~= "function" then
    return 0
  end
  local ok, val = pcall(function()
    return npc:get_skill_level(SkillId.new(skill_name))
  end)
  if ok and type(val) == "number" then
    return val
  end
  return 0
end

local function train_npc_skills(npc, skill_list, amount)
  if not npc or not skill_list then return end
  amount = amount or 35
  for _, sk in ipairs(skill_list) do
    local sid = SkillId.new(sk)
    if type(npc.practice) == "function" then
      pcall(function() npc:practice(sid, amount, 10, false) end)
    elseif type(npc.mod_skill_level) == "function" and gapi.rng(1, 4) == 1 then
      local cur = get_skill(npc, sk)
      if cur < 10 then
        pcall(function() npc:mod_skill_level(sid, 1) end)
      end
    end
  end
end

local function get_item_display_name(item_id, qty)
  local tid = ItypeId.new(item_id)
  if tid then
    local ok_raw, raw = pcall(function() return tid:obj() end)
    if ok_raw and raw and type(raw.nname) == "function" then
      local ok_n, name = pcall(function() return raw:nname(qty or 1) end)
      if ok_n and type(name) == "string" and name ~= "" then
        return name
      end
    end
    local ok_tmp, tmp = pcall(function() return gapi.create_item(tid, -1) end)
    if ok_tmp and tmp and type(tmp.display_name) == "function" then
      local ok_d, dname = pcall(function() return tmp:display_name(qty or 1) end)
      if ok_d and type(dname) == "string" and dname ~= "" then
        return dname
      end
    end
  end
  return item_id
end

local function grant_items(player, item_id, qty)
  if not player or not item_id or qty <= 0 then return false end
  local tid = ItypeId.new(item_id)
  if not tid then return false end
  local first = player:create_item(tid, -1)
  if not first then return false end
  if first:is_stackable() then
    if qty > 1 then
      local diff = qty - first.charges
      if diff ~= 0 then
        first:mod_charges(diff)
      end
    end
  else
    for _ = 2, qty do
      player:create_item(tid, -1)
    end
  end
  return true
end

local function add_to_bin(storage, bin_key, item_id, qty)
  if not item_id or not qty or qty <= 0 then return 0 end
  ensure_state(storage)
  local target_key = BIN_BY_KEY[bin_key] and bin_key or "dispatcher"
  local clean_qty = math.max(1, math.floor(qty + 0.0001))
  local bin = storage.resident_bins[target_key]
  bin[item_id] = (bin[item_id] or 0) + clean_qty
  return clean_qty
end

local function count_bin_entries(storage, bin_key)
  ensure_state(storage)
  local bin = storage.resident_bins[bin_key] or {}
  local stacks = 0
  local total_units = 0
  for _, qty in pairs(bin) do
    if qty and qty > 0 then
      stacks = stacks + 1
      total_units = total_units + qty
    end
  end
  return stacks, total_units
end

local function count_inbox_entries(storage)
  ensure_state(storage)
  local stacks = 0
  local total_units = 0
  for _, b in ipairs(STORAGE_BINS) do
    local s, u = count_bin_entries(storage, b.key)
    stacks = stacks + s
    total_units = total_units + u
  end
  return stacks, total_units
end

local function format_bin_contents(storage, bin_key)
  local bdef = BIN_BY_KEY[bin_key]
  local stacks, units = count_bin_entries(storage, bin_key)
  if stacks == 0 or units == 0 then
    return bdef and bdef.empty_desc() or locale.gettext("Currently empty.")
  end
  local bin = storage.resident_bins[bin_key] or {}
  local keys = {}
  for k, v in pairs(bin) do
    if v and v > 0 then table.insert(keys, k) end
  end
  table.sort(keys)
  local lines = {
    string.format(locale.gettext("Stored in %s (%d stacks / %d items):"), bdef and bdef.short() or bin_key, stacks, units),
    "",
  }
  for _, k in ipairs(keys) do
    local q = bin[k]
    table.insert(lines, string.format("• %s x%d", get_item_display_name(k, q), q))
  end
  return table.concat(lines, "\n")
end

-- Trust tier helpers
local function get_trust_tier(trust)
  local t = trust or 0
  if t >= 60 then
    return 4, locale.gettext("Sworn Bond"), 1.20
  elseif t >= 30 then
    return 3, locale.gettext("Devoted"), 1.10
  elseif t >= 10 then
    return 2, locale.gettext("Trusted"), 1.05
  else
    return 1, locale.gettext("Acquaintance"), 1.00
  end
end

-- Evaluate native BN skills into S / A / B / C aptitude for a given workstation role
function residents.evaluate_aptitude(npc, role)
  if role == "unassigned" or not npc then
    return "-", 1.0, 0
  end

  local score = 0
  if role == "maid" then
    local cook = get_skill(npc, "cooking")
    local craft = math.max(get_skill(npc, "tailor"), get_skill(npc, "firstaid"))
    local speech = get_skill(npc, "speech")
    score = cook * 1.0 + craft * 0.65 + speech * 0.35
  elseif role == "gardener" then
    local surv = get_skill(npc, "survival")
    local cook = get_skill(npc, "cooking")
    score = surv * 1.2 + cook * 0.5
  elseif role == "technician" then
    local fab = get_skill(npc, "fabrication")
    local tech = math.max(get_skill(npc, "mechanics"), get_skill(npc, "electronics"))
    score = fab * 1.0 + tech * 0.75
  elseif role == "dispatcher" then
    local combat = math.max(
      get_skill(npc, "melee"),
      get_skill(npc, "gun"),
      get_skill(npc, "rifle"),
      get_skill(npc, "archery"),
      get_skill(npc, "bashing"),
      get_skill(npc, "cutting"),
      get_skill(npc, "stabbing"),
      get_skill(npc, "unarmed")
    )
    local util_sk = math.max(get_skill(npc, "dodge"), get_skill(npc, "survival"))
    score = combat * 1.0 + util_sk * 0.65
  end

  if score >= 9.0 then
    return "S", 2.00, score
  elseif score >= 6.0 then
    return "A", 1.50, score
  elseif score >= 3.0 then
    return "B", 1.25, score
  else
    return "C", 1.00, score
  end
end

local function format_aptitude_summary(npc)
  local m_g = residents.evaluate_aptitude(npc, "maid")
  local g_g = residents.evaluate_aptitude(npc, "gardener")
  local t_g = residents.evaluate_aptitude(npc, "technician")
  local d_g = residents.evaluate_aptitude(npc, "dispatcher")
  return string.format(
    locale.gettext("Maid:%s | Gardener:%s | Tech:%s | Dispatch:%s"),
    m_g, g_g, t_g, d_g
  )
end

-- Bind or retrieve persistent profile for an allied resident NPC
local function ensure_npc_profile(npc, storage)
  ensure_state(storage)
  local rid = nil
  if type(npc.get_value) == "function" then
    rid = npc:get_value("skyisland_resident_id")
    if rid == "" then rid = nil end
  end
  if not rid then
    rid = "res_" .. tostring(storage.resident_next_id)
    storage.resident_next_id = storage.resident_next_id + 1
    if type(npc.set_value) == "function" then
      npc:set_value("skyisland_resident_id", rid)
    end
  end

  local name = (type(npc.get_name) == "function" and npc:get_name()) or locale.gettext("Island Resident")
  local prof = storage.resident_profiles[rid]
  if not prof then
    prof = {
      id = rid,
      name = name,
      role = "unassigned",
      trust = 0,
      shifts = 0,
      last_care_day = -1,
      auto_repeat_dispatch = true,
      dispatch = nil,
    }
    storage.resident_profiles[rid] = prof
  else
    prof.name = name
    if prof.auto_repeat_dispatch == nil then
      prof.auto_repeat_dispatch = true
    end
    if not ROLES[prof.role] then
      prof.role = "unassigned"
    end
  end

  if type(npc.set_value) == "function" then
    npc:set_value("skyisland_resident_role", prof.role)
  end

  return prof
end

local function set_resident_role(npc, prof, new_role)
  if not ROLES[new_role] then return end
  prof.role = new_role
  if new_role ~= "dispatcher" then
    prof.dispatch = nil
  end
  if npc and type(npc.set_value) == "function" then
    npc:set_value("skyisland_resident_role", new_role)
  end
end

-- Return active allied resident NPCs currently present on the map (excluding merchants).
-- Updates cached island population when player is at home on the Sky Island.
function residents.get_resident_entries(storage)
  ensure_state(storage)
  local list = {}
  if not gapi or type(gapi.get_all_npcs) ~= "function" then
    return list
  end

  for _, npc in ipairs(gapi.get_all_npcs()) do
    if npc and not is_skyisland_merchant(npc) then
      local dead = type(npc.is_dead) == "function" and npc:is_dead()
      local ally = type(npc.is_player_ally) == "function" and npc:is_player_ally()
      if not dead and ally then
        local prof = ensure_npc_profile(npc, storage)
        table.insert(list, { npc = npc, profile = prof })
      end
    end
  end

  if not storage.is_away_from_home then
    storage.cached_resident_population = #list
  end

  return list
end

function residents.is_assigned_resident(npc)
  if not npc or is_skyisland_merchant(npc) then return false end
  if type(npc.get_value) == "function" then
    local role = npc:get_value("skyisland_resident_role")
    return role ~= nil and role ~= "" and role ~= "unassigned"
  end
  return false
end

function residents.get_population(storage)
  ensure_state(storage)
  if not storage.is_away_from_home then
    local entries = residents.get_resident_entries(storage)
    return #entries
  end
  return storage.cached_resident_population or 0
end

-- Prosperity milestone calculator (1 / 3 / 5 / 8 / 8+ permanent residents)
function residents.get_prosperity_info(storage)
  local pop = residents.get_population(storage)
  local output_mult = 1.0
  if pop >= 8 then
    output_mult = 1.50 + (pop - 8) * 0.10
  elseif pop >= 3 then
    output_mult = 1.25
  end

  return {
    pop = pop,
    unlocked = pop >= 1,
    output_mult = output_mult,
    output_bonus_pct = math.floor((output_mult - 1.0) * 100 + 0.5),
    morale_aura = pop >= 3,
    return_token_mult = pop >= 5 and 1.20 or 1.00,
    advanced_dispatch = pop >= 5,
    shard_resonance = pop >= 8,
    parting_blessing = pop >= 8,
  }
end

function residents.get_return_token_multiplier(storage)
  ensure_state(storage)
  -- Player has already transitioned back to the Sky Island map when return tokens are tallied,
  -- so scan live island residents first (counting newly rescued allies immediately).
  local entries = residents.get_resident_entries(storage)
  local pop = math.max(#entries, storage.cached_resident_population or 0)
  storage.cached_resident_population = pop
  return pop >= 5 and 1.20 or 1.00
end

-- Contextual NPC voice lines by role and trust tier
local function speak_resident_line(npc, prof, context)
  if not npc or type(npc.say) ~= "function" then return end
  local tier = get_trust_tier(prof.trust)
  local line = nil

  if context == "welcome_corps" then
    line = locale.gettext("Welcome back to the sanctuary! Hot dishes are served and your equipment has been thoroughly polished!")
  elseif context == "welcome_maid" then
    if tier >= 3 then
      line = locale.gettext("Welcome home! Thank goodness you're safe—come warm up while I mend your gear.")
    else
      line = locale.gettext("Welcome back from your expedition. A warm meal and clean gear are ready for you.")
    end
  elseif context == "chat" then
    if prof.role == "maid" then
      line = tier >= 3
        and locale.gettext("Leave all the cooking and maintenance to me. Just promise you'll always come back in one piece!")
        or locale.gettext("The quarters are spotless and the pantry is stocked. Let me know whenever you need care.")
    elseif prof.role == "gardener" then
      line = tier >= 3
        and locale.gettext("Look how lush these crops are! Living up here above the clouds almost makes you forget the apocalypse below.")
        or locale.gettext("The soil and light up here are wonderful. Fresh produce will be waiting in storage for you.")
    elseif prof.role == "technician" then
      line = tier >= 3
        and locale.gettext("I tuned the workbench tolerances twice over—our ammo and warp research output has never been better!")
        or locale.gettext("Tools are calibrated. Keep bringing back materials and I'll keep the ammunition and batteries flowing.")
    elseif prof.role == "dispatcher" then
      line = tier >= 3
        and locale.gettext("I know the safe routes in and out of the rifts now. You focus on the big fights—I've got the supply runs covered!")
        or locale.gettext("Gear checked and routes mapped. Assign me a sector anytime and I'll haul the loot straight back.")
    else
      line = tier >= 3
        and locale.gettext("This floating island really feels like home now. Give the word whenever you have a job for me!")
        or locale.gettext("It's peaceful up here. Let me know if you'd like me assigned to a workstation.")
    end
  end

  if line then
    pcall(function() npc:say(line) end)
  end
end

-- Apply morale safely using vanilla BN morale types
local function apply_morale_safe(player, morale_id, bonus, max_bonus, dur_hours, decay_hours)
  if not player or type(player.add_morale) ~= "function" then return end
  pcall(function()
    player:add_morale(
      MoraleTypeDataId.new(morale_id),
      bonus,
      max_bonus,
      TimeDuration.from_hours(dur_hours),
      TimeDuration.from_hours(decay_hours),
      true
    )
  end)
end

-- Clean filthy flags and mend/reinforce player gear
local function service_player_equipment(player, maid_count, best_grade)
  if not player then return 0, 0 end
  local cleaned = 0
  local repaired = 0
  local filthy_flag = JsonFlagId.new("FILTHY")
  local has_filthy_mechanic = filthy_flag and type(filthy_flag.is_valid) == "function" and filthy_flag:is_valid()
  local grand_corps = maid_count >= 2

  local seen = {}
  local pools = {}
  if type(player.get_worn_items) == "function" then
    table.insert(pools, player:get_worn_items())
  end
  if type(player.all_items) == "function" then
    table.insert(pools, player:all_items(false))
  end

  for _, item_list in ipairs(pools) do
    for _, item in ipairs(item_list or {}) do
      if item and not seen[item] then
        seen[item] = true

        -- Wash away filth (only when a filthy-clothing mod/flag is active in this BN world)
        if has_filthy_mechanic and type(item.has_flag) == "function" and type(item.unset_flag) == "function" then
          local ok_f, is_filthy = pcall(function() return item:has_flag(filthy_flag) end)
          if ok_f and is_filthy then
            pcall(function() item:unset_flag(filthy_flag) end)
            cleaned = cleaned + 1
          end
        end

        -- Mend or masterwork-reinforce armor, clothing, melee/ranged weapons, and tools
        local is_edible = type(item.is_comestible) == "function" and item:is_comestible()
        local is_reading = type(item.is_book) == "function" and item:is_book()
        local max_dmg = (type(item.get_max_damage) == "function" and item:get_max_damage()) or 0
        local repairable = (not is_edible) and (not is_reading) and (max_dmg > 0)

        if repairable and type(item.get_damage) == "function" and type(item.set_damage) == "function" then
          local ok_d, cur_dmg = pcall(function() return item:get_damage() end)
          if ok_d and type(cur_dmg) == "number" then
            if grand_corps then
              -- Maid Corps Grand Hospitality: full repair, plus reinforce eligible armor if best_grade is A/S
              local target_dmg = 0
              if (best_grade == "S" or best_grade == "A")
                and type(item.is_armor) == "function" and item:is_armor()
                and type(item.get_min_damage) == "function" then
                local ok_m, min_d = pcall(function() return item:get_min_damage() end)
                if ok_m and type(min_d) == "number" and min_d < 0 then
                  target_dmg = min_d
                end
              end
              if cur_dmg > target_dmg then
                pcall(function() item:set_damage(target_dmg) end)
                repaired = repaired + 1
              end
            elseif cur_dmg > 0 then
              -- Single Maid/Butler: A/S repairs fully to 0; B/C mends partial damage
              local target_dmg = 0
              if best_grade == "B" then
                target_dmg = math.max(0, cur_dmg - 2000)
              elseif best_grade == "C" then
                target_dmg = math.max(0, cur_dmg - 1000)
              end
              if cur_dmg > target_dmg then
                pcall(function() item:set_damage(target_dmg) end)
                repaired = repaired + 1
              end
            end
          end
        end
      end
    end
  end

  return cleaned, repaired
end

-- Execute Maid / Butler hospitality service (on expedition return or manual request)
function residents.perform_maid_care(player, storage, is_auto_welcome)
  if not player or storage.is_away_from_home then return false end
  local entries = residents.get_resident_entries(storage)
  local maids = {}
  local best_grade = "C"
  local best_mult = 1.0

  for _, entry in ipairs(entries) do
    if entry.profile.role == "maid" then
      table.insert(maids, entry)
      local grade, mult = residents.evaluate_aptitude(entry.npc, "maid")
      if mult > best_mult then
        best_mult = mult
        best_grade = grade
      end
    end
  end

  if #maids == 0 then
    if not is_auto_welcome then
      gapi.add_msg(locale.gettext("You don't have any residents assigned as Maid / Butler yet."))
    end
    return false
  end

  local grand_corps = #maids >= 2

  -- Nourish thirst & reasonable calories without overstuffing
  if type(player.set_thirst) == "function" then
    pcall(function() player:set_thirst(0) end)
  end
  if type(player.get_stored_kcal) == "function" and type(player.set_stored_kcal) == "function" then
    local ok_k, kcal = pcall(function() return player:get_stored_kcal() end)
    local target_floor = grand_corps and 58000 or 54000
    if ok_k and type(kcal) == "number" and kcal < target_floor then
      pcall(function() player:set_stored_kcal(math.min(target_floor, kcal + (grand_corps and 3500 or 2000))) end)
    end
  end

  if grand_corps then
    apply_morale_safe(player, "morale_food_hot", 25, 35, 16, 8)
    apply_morale_safe(player, "morale_support", 15, 25, 16, 8)
    if type(player.mod_healthy) == "function" then
      pcall(function() player:mod_healthy(2) end)
    end
  else
    apply_morale_safe(player, "morale_food_hot", 15, 20, 8, 4)
  end

  local cleaned, repaired = service_player_equipment(player, #maids, best_grade)

  -- Daily manual interaction trust gain
  local today = get_current_day()
  for _, m in ipairs(maids) do
    if m.profile.last_care_day ~= today then
      m.profile.last_care_day = today
      m.profile.trust = (m.profile.trust or 0) + 2
      train_npc_skills(m.npc, { "cooking", "tailor" }, 25)
    end
  end

  local lead = maids[1]
  speak_resident_line(lead.npc, lead.profile, grand_corps and "welcome_corps" or "welcome_maid")

  if grand_corps then
    gapi.add_msg(string.format(
      locale.gettext("[Maid Corps Grand Hospitality] %d staff served a lavish banquet, boosted morale, washed %d item(s), and masterwork-serviced %d piece(s) of gear!"),
      #maids, cleaned, repaired
    ))
  else
    gapi.add_msg(string.format(
      locale.gettext("[Sanctuary Hospitality] %s served a hot meal, washed %d filthy item(s), and mended %d piece(s) of gear."),
      lead.profile.name, cleaned, repaired
    ))
  end

  return true
end

-- Core workstation & dispatch production settlement
function residents.process_settlement(storage, reason)
  ensure_state(storage)
  local entries = residents.get_resident_entries(storage)
  if #entries == 0 then return false end

  local prosperity = residents.get_prosperity_info(storage)
  local pop_mult = prosperity.output_mult

  local maids = {}
  local gardeners = {}
  local technicians = {}
  local dispatchers = {}

  for _, entry in ipairs(entries) do
    local role = entry.profile.role
    if role == "maid" then
      table.insert(maids, entry)
    elseif role == "gardener" then
      table.insert(gardeners, entry)
    elseif role == "technician" then
      table.insert(technicians, entry)
    elseif role == "dispatcher" then
      table.insert(dispatchers, entry)
    end
  end

  local produced_stacks = 0
  local completed_dispatches = 0

  -- 1. Maid / Butler workstation production
  for _, entry in ipairs(maids) do
    local _, apt_mult = residents.evaluate_aptitude(entry.npc, "maid")
    local _, _, trust_mult = get_trust_tier(entry.profile.trust)
    local mult = apt_mult * trust_mult * pop_mult

    add_to_bin(storage, "maid", "water_clean", math.max(1, math.floor(2 * mult + 0.5)))
    add_to_bin(storage, "maid", "potato_baked", math.max(1, math.floor(1.5 * mult + 0.5)))
    produced_stacks = produced_stacks + 2

    entry.profile.shifts = (entry.profile.shifts or 0) + 1
    entry.profile.trust = (entry.profile.trust or 0) + 2
    train_npc_skills(entry.npc, { "cooking", "tailor", "firstaid" }, 30)
  end
  if #maids >= 2 then
    local bento_qty = math.max(1, math.floor((#maids / 2) * pop_mult + 0.5))
    add_to_bin(storage, "maid", "skyisland_maid_bento", bento_qty)
    produced_stacks = produced_stacks + 1
  end

  -- 2. Greenhouse Gardener workstation production
  local gh_tier = storage.skyisland_build_greenhouse or 0
  local gh_mult_table = { [0] = 1.0, [1] = 1.4, [2] = 1.8, [3] = 2.3, [4] = 3.0 }
  local gh_mult = gh_mult_table[gh_tier] or 1.0
  if storage.skyisland_env_climate == true then
    gh_mult = gh_mult * 1.25
  end

  local crops_pool = { "tomato", "potato", "carrot", "corn", "pumpkin", "lettuce", "strawberries", "blueberries", "onion", "garlic" }
  local herbs_pool = { "wild_herbs", "thyme" }
  local seeds_pool = { "seed_tomato", "seed_potato_raw", "seed_carrot", "seed_corn", "seed_wheat", "seed_pumpkin", "seed_lettuce" }

  for _, entry in ipairs(gardeners) do
    local _, apt_mult = residents.evaluate_aptitude(entry.npc, "gardener")
    local _, _, trust_mult = get_trust_tier(entry.profile.trust)
    local mult = apt_mult * trust_mult * gh_mult * pop_mult

    local crop1 = crops_pool[gapi.rng(1, #crops_pool)]
    local crop2 = crops_pool[gapi.rng(1, #crops_pool)]
    local herb = herbs_pool[gapi.rng(1, #herbs_pool)]
    local seed = seeds_pool[gapi.rng(1, #seeds_pool)]

    add_to_bin(storage, "gardener", crop1, math.max(2, math.floor(3 * mult + 0.5)))
    add_to_bin(storage, "gardener", crop2, math.max(1, math.floor(2 * mult + 0.5)))
    add_to_bin(storage, "gardener", herb, math.max(1, math.floor(2 * mult + 0.5)))
    add_to_bin(storage, "gardener", seed, math.max(1, math.floor(1.5 * mult + 0.5)))
    produced_stacks = produced_stacks + 4

    entry.profile.shifts = (entry.profile.shifts or 0) + 1
    entry.profile.trust = (entry.profile.trust or 0) + 2
    train_npc_skills(entry.npc, { "survival", "cooking" }, 35)
  end

  -- 3. Workshop Technician workstation production
  local ammo_pool = {
    { id = "9mm", base = 14 },
    { id = "45_acp", base = 12 },
    { id = "shot_00", base = 8 },
    { id = "556", base = 10 },
    { id = "762_51", base = 8 },
    { id = "308", base = 8 },
  }
  local parts_pool = {
    { id = "scrap", base = 3 },
    { id = "e_scrap", base = 3 },
    { id = "cable", base = 5 },
    { id = "duct_tape", base = 20 },
    { id = "solder_wire", base = 15 },
  }
  local best_tech_mult = 1.0

  for _, entry in ipairs(technicians) do
    local grade, apt_mult = residents.evaluate_aptitude(entry.npc, "technician")
    if apt_mult > best_tech_mult then best_tech_mult = apt_mult end
    local _, _, trust_mult = get_trust_tier(entry.profile.trust)
    local mult = apt_mult * trust_mult * pop_mult

    local ammo = ammo_pool[gapi.rng(1, #ammo_pool)]
    local part = parts_pool[gapi.rng(1, #parts_pool)]
    local batt_id = (grade == "S" or grade == "A") and "medium_disposable_cell" or "light_disposable_cell"
    local med_id = (grade == "S" and gapi.rng(1, 2) == 1) and "1st_aid" or (gapi.rng(1, 2) == 1 and "bandages" or "disinfectant")
    local med_qty = med_id == "1st_aid" and 1 or math.max(1, math.floor(1.5 * mult + 0.5))

    add_to_bin(storage, "technician", ammo.id, math.max(4, math.floor(ammo.base * mult + 0.5)))
    add_to_bin(storage, "technician", batt_id, 1)
    add_to_bin(storage, "technician", med_id, med_qty)
    add_to_bin(storage, "technician", part.id, math.max(2, math.floor(part.base * mult + 0.5)))
    produced_stacks = produced_stacks + 4

    entry.profile.shifts = (entry.profile.shifts or 0) + 1
    entry.profile.trust = (entry.profile.trust or 0) + 2
    train_npc_skills(entry.npc, { "fabrication", "mechanics", "electronics" }, 35)
  end

  -- Collaborative Technician R&D (2+ Technicians)
  if #technicians >= 2 then
    local bonus_tokens = math.max(8, math.floor(8 * #technicians * pop_mult + 0.5))
    add_to_bin(storage, "technician", "skyisland_material_token", bonus_tokens)
    produced_stacks = produced_stacks + 1

    local shard_chance = math.min(95, 30 + (#technicians - 1) * 20 + math.floor((best_tech_mult - 1.0) * 25))
    if gapi.rng(1, 100) <= shard_chance then
      local research_shards = (#technicians >= 4 and gapi.rng(1, 2) == 1) and 2 or 1
      add_to_bin(storage, "technician", "skyisland_warp_shard", research_shards)
      gapi.add_msg(string.format(
        locale.gettext("[Workshop R&D] Your technicians synthesized %d Warp Shard(s) and %d Material Tokens!"),
        research_shards, bonus_tokens
      ))
    end
  end

  -- 4. Background Dispatcher independent queues
  for _, entry in ipairs(dispatchers) do
    local prof = entry.profile
    local disp = prof.dispatch
    if disp and ROUTE_BY_ID[disp.route_id] then
      disp.remaining = (disp.remaining or 1) - 1
      if disp.remaining <= 0 then
        local route = ROUTE_BY_ID[disp.route_id]
        local grade, apt_mult = residents.evaluate_aptitude(entry.npc, "dispatcher")
        local _, _, trust_mult = get_trust_tier(prof.trust)
        local mult = apt_mult * trust_mult * pop_mult

        for _, drop in ipairs(route.loot) do
          local pass = (not drop.chance) or (gapi.rng(1, 100) <= math.min(100, math.floor(drop.chance * apt_mult)))
          if pass then
            local base_qty = gapi.rng(drop.min, drop.max)
            local scaled_qty = math.max(1, math.floor(base_qty * mult + 0.5))
            -- Cap single CBM / rare artifact rolls reasonably
            if drop.id == "skyisland_vortex_token" or drop.id == "anesthetic_kit" or drop.id == "1st_aid" then
              scaled_qty = math.min(2, scaled_qty)
            end
            add_to_bin(storage, "dispatcher", drop.id, scaled_qty)
            produced_stacks = produced_stacks + 1
          end
        end

        if route.bonus_pool and #route.bonus_pool > 0 then
          local cbm_chance = (grade == "S" and 85) or (grade == "A" and 65) or (grade == "B" and 45) or 30
          if gapi.rng(1, 100) <= cbm_chance then
            local pick = route.bonus_pool[gapi.rng(1, #route.bonus_pool)]
            add_to_bin(storage, "dispatcher", pick, 1)
            produced_stacks = produced_stacks + 1
          end
        end

        train_npc_skills(entry.npc, route.skills, 55 * (route.turns or 1))
        prof.shifts = (prof.shifts or 0) + 1
        prof.trust = (prof.trust or 0) + 3
        completed_dispatches = completed_dispatches + 1

        if prof.auto_repeat_dispatch and (not route.advanced or prosperity.advanced_dispatch) then
          prof.dispatch = {
            route_id = route.id,
            remaining = route.turns,
            total = route.turns,
          }
        else
          prof.dispatch = nil
        end
      end
    end
  end

  -- 4.5 Mutation & Monster-Girl Specialty Harvest (stored separately in Specialty Vault)
  local specialty_harvests = 0
  for _, entry in ipairs(entries) do
    local sp_list = detect_npc_species_list(entry.npc)
    if #sp_list > 0 then
      local _, _, trust_mult = get_trust_tier(entry.profile.trust)
      local mult = trust_mult * pop_mult
      for _, sp in ipairs(sp_list) do
        for _, out in ipairs(sp.outputs) do
          local pass = (not out.chance) or (gapi.rng(1, 100) <= out.chance)
          if pass then
            local qty = math.max(1, math.floor(out.base * mult + 0.5))
            add_to_bin(storage, "specialty", out.id, qty)
            produced_stacks = produced_stacks + 1
            specialty_harvests = specialty_harvests + 1
          end
        end
        if sp.rare_output and (entry.profile.trust or 0) >= (sp.rare_trust or 10) then
          if gapi.rng(1, 100) <= (sp.rare_output.chance or 50) then
            add_to_bin(storage, "specialty", sp.rare_output.id, sp.rare_output.qty or 1)
            produced_stacks = produced_stacks + 1
            specialty_harvests = specialty_harvests + 1
          end
        end
      end
    end
  end
  if specialty_harvests > 0 then
    gapi.add_msg(string.format(
      locale.gettext("[Mutation Specialty Harvest] Your mutated residents produced %d fresh specialty batch(es) in the Specialty Vault!"),
      specialty_harvests
    ))
  end

  -- 5. High-Trust Devoted / Sworn Bond extra keepsake gifts on expedition return
  if reason == "expedition" then
    for _, entry in ipairs(entries) do
      local r = entry.profile.role
      if r ~= "unassigned" and BIN_BY_KEY[r] then
        local tier = get_trust_tier(entry.profile.trust)
        local gift_chance = (tier == 4 and 35) or (tier == 3 and 20) or 0
        if gift_chance > 0 and gapi.rng(1, 100) <= gift_chance then
          local gifts = {
            { id = "skyisland_warp_shard", qty = 1 },
            { id = "skyisland_material_token", qty = 15 },
            { id = "skyisland_maid_bento", qty = 1 },
            { id = "1st_aid", qty = 1 },
          }
          local g = gifts[gapi.rng(1, #gifts)]
          add_to_bin(storage, r, g.id, g.qty)
          gapi.add_msg(string.format(
            locale.gettext("[Trust Gift] %s slipped a special %s into the %s for you!"),
            entry.profile.name, get_item_display_name(g.id, g.qty), BIN_BY_KEY[r].short()
          ))
        end
      end
    end
  end

  if produced_stacks > 0 or completed_dispatches > 0 then
    local _, total_units = count_inbox_entries(storage)
    local tag = (reason == "daily")
      and locale.gettext("[Daily Sanctuary Production]")
      or locale.gettext("[Expedition Sanctuary Production]")
    gapi.add_msg(string.format(
      locale.gettext("%s Residents completed their shifts (Dispatches finished: %d). Pending items in Resident Storage: %d. Collect them at the Heart of the Island!"),
      tag, completed_dispatches, total_units
    ))
    return true
  end

  return false
end

-- Hook: right before warping out from the Sky Island
function residents.on_expedition_departure(storage)
  ensure_state(storage)
  -- Refresh resident population cache while still on the Sky Island map
  local entries = residents.get_resident_entries(storage)
  storage.cached_resident_population = #entries

  -- Warn gently if any assigned workstation resident is still set to follow
  local following_staff = 0
  for _, entry in ipairs(entries) do
    if entry.profile.role ~= "unassigned"
      and type(entry.npc.is_following) == "function"
      and entry.npc:is_following() then
      following_staff = following_staff + 1
    end
  end
  if following_staff > 0 then
    gapi.add_msg(string.format(
      locale.gettext("Note: %d assigned island staff member(s) are currently set to Follow. Tell them to Guard on the island via standard dialogue if you want them to stay behind."),
      following_staff
    ))
  end
end

-- Hook: after landing in the expedition dimension
function residents.on_expedition_landed(storage)
  local info = residents.get_prosperity_info(storage)
  if not info.parting_blessing then return end

  local player = gapi.get_avatar()
  if not player or type(player.add_effect) ~= "function" then return end

  pcall(function()
    player:add_effect(
      EffectTypeId.new("skyisland_parting_blessing"),
      TimeDuration.from_minutes(60)
    )
  end)
  gapi.add_msg(string.format(
    locale.gettext("[Prosperity 8+ Milestone] Your %d sanctuary residents send you off with a Sanctuary Parting Blessing (+1 STR/DEX/PER, +10 Speed for 60m)!"),
    info.pop
  ))
end

-- Hook: upon returning home safely from an expedition
function residents.on_expedition_return(storage)
  ensure_state(storage)
  storage.resident_daily_backlog = 0
  storage.resident_last_day = get_current_day()

  -- Deliver any MGS5 Fulton captives extracted during the raid first, so remodeled beauties count immediately!
  residents.deliver_fulton_recruits(storage)

  local player = gapi.get_avatar()
  local info = residents.get_prosperity_info(storage)
  if not info.unlocked then return end

  -- 3+ Population: Long-lasting homecoming high morale
  if info.morale_aura and player then
    apply_morale_safe(player, "morale_feeling_good", 15, 25, 12, 6)
  end

  -- 8+ Population: Triumphant Warp Shard resonance (1~2 shards)
  if info.shard_resonance and player then
    local shards = gapi.rng(1, 2)
    grant_items(player, "skyisland_warp_shard", shards)
    gapi.add_msg(string.format(
      locale.gettext("[Prosperity 8+ Resonance] Your thriving island community resonates with your return, crystallizing %d bonus Warp Shard(s)!"),
      shards
    ))
  end

  -- Auto-trigger Maid / Butler homecoming care if staffed
  if player then
    residents.perform_maid_care(player, storage, true)
  end

  -- Settle 1 full cycle of workstation production & background dispatches
  residents.process_settlement(storage, "expedition")
end

-- Hook: runs every minute while player is home on the Sky Island
function residents.on_home_minute_tick(storage)
  if not storage or storage.is_away_from_home then return end
  ensure_state(storage)

  local today = get_current_day()
  local last_day = storage.resident_last_day or today
  if today <= last_day then
    return
  end

  storage.resident_last_day = today
  if (storage.resident_daily_backlog or 0) >= 3 then
    gapi.add_msg(locale.gettext("[Sanctuary Residents] Daily shift storage backlog is full (3/3 days). Claim pending items at the Heart of the Island or complete an expedition to resume daily auto-shifts."))
    return
  end

  local settled = residents.process_settlement(storage, "daily")
  if settled then
    storage.resident_daily_backlog = (storage.resident_daily_backlog or 0) + 1
  end
end

-- Claim items from a single workstation role bin
function residents.claim_bin(player, storage, bin_key)
  ensure_state(storage)
  local bdef = BIN_BY_KEY[bin_key]
  if not bdef then return false end

  local stacks, units = count_bin_entries(storage, bin_key)
  if stacks == 0 or units == 0 then
    gapi.add_msg(string.format(locale.gettext("%s is currently empty."), bdef.short()))
    return false
  end

  local bin = storage.resident_bins[bin_key]
  local keys = {}
  for item_id, qty in pairs(bin) do
    if qty and qty > 0 then
      table.insert(keys, item_id)
    end
  end
  table.sort(keys)

  local summary_parts = {}
  for _, item_id in ipairs(keys) do
    local qty = bin[item_id]
    if grant_items(player, item_id, qty) then
      bin[item_id] = nil
      table.insert(summary_parts, string.format("%s x%d", get_item_display_name(item_id, qty), qty))
    end
  end

  storage.resident_daily_backlog = 0
  gapi.add_msg(string.format(
    locale.gettext("Claimed %d item stack(s) from %s: %s"),
    #summary_parts, bdef.short(), table.concat(summary_parts, ", ")
  ))
  return true
end

-- Claim all items across all 4 categorized Resident Storage bins
function residents.claim_inbox(player, storage)
  ensure_state(storage)
  local stacks, total_units = count_inbox_entries(storage)
  if stacks == 0 or total_units == 0 then
    gapi.add_msg(locale.gettext("Resident Storage is currently empty."))
    return false
  end

  local summary_parts = {}
  for _, b in ipairs(STORAGE_BINS) do
    local bin = storage.resident_bins[b.key]
    local keys = {}
    for item_id, qty in pairs(bin) do
      if qty and qty > 0 then
        table.insert(keys, item_id)
      end
    end
    table.sort(keys)
    for _, item_id in ipairs(keys) do
      local qty = bin[item_id]
      if grant_items(player, item_id, qty) then
        bin[item_id] = nil
        table.insert(summary_parts, string.format("%s x%d", get_item_display_name(item_id, qty), qty))
      end
    end
  end

  storage.resident_daily_backlog = 0
  gapi.add_msg(string.format(
    locale.gettext("Claimed %d item stack(s) from Resident Storage: %s"),
    #summary_parts, table.concat(summary_parts, ", ")
  ))
  return true
end

-- Submenu: Categorized Resident Storage (4 separate role bins + claim all)
local function show_storage_bins_menu(player, storage)
  ensure_state(storage)
  while true do
    local total_stacks, total_units = count_inbox_entries(storage)
    local _, maid_u = count_bin_entries(storage, "maid")
    local _, gard_u = count_bin_entries(storage, "gardener")
    local _, tech_u = count_bin_entries(storage, "technician")
    local _, disp_u = count_bin_entries(storage, "dispatcher")
    local _, spec_u = count_bin_entries(storage, "specialty")

    local ui = UiList.new()
    ui:title(string.format(locale.gettext("Categorized Resident Storage (%d Total Items)"), total_units))
    ui:desc_enabled(true)
    ui:text(string.format(
      locale.gettext("Each workstation role and mutation specialty stores its output in a separate bin so you can claim supplies right where you organize them.\nMaid: %d | Gardener: %d | Technician: %d | Dispatcher: %d | Specialty: %d"),
      maid_u, gard_u, tech_u, disp_u, spec_u
    ))

    for idx, b in ipairs(STORAGE_BINS) do
      local b_stacks, b_units = count_bin_entries(storage, b.key)
      local label = string.format(locale.gettext("Claim %s (%d stacks / %d items)"), b.name(), b_stacks, b_units)
      ui:add_w_desc(idx, label, format_bin_contents(storage, b.key))
    end

    local ALL_IDX = #STORAGE_BINS + 1
    ui:add_w_desc(
      ALL_IDX,
      string.format(locale.gettext("Claim All 5 Bins at Once (%d stacks / %d items)"), total_stacks, total_units),
      locale.gettext("Withdraws every pending item from all five storage bins (including Mutation Specialties) into your inventory at once.")
    )
    ui:add(ALL_IDX + 1, locale.gettext("Back"))

    local choice = ui:query()
    if choice and STORAGE_BINS[choice] then
      residents.claim_bin(player, storage, STORAGE_BINS[choice].key)
    elseif choice == ALL_IDX then
      residents.claim_inbox(player, storage)
    else
      return
    end
  end
end

-- Submenu: Select dispatch route for a specific Dispatcher resident
local function show_dispatch_route_picker(entry, storage)
  local prof = entry.profile
  local info = residents.get_prosperity_info(storage)
  local grade = residents.evaluate_aptitude(entry.npc, "dispatcher")

  while true do
    local ui = UiList.new()
    ui:title(string.format(
      locale.gettext("Dispatch Assignment: %s (Aptitude: %s)"),
      prof.name, grade
    ))
    ui:desc_enabled(true)

    local cur_text
    if prof.dispatch and ROUTE_BY_ID[prof.dispatch.route_id] then
      local r = ROUTE_BY_ID[prof.dispatch.route_id]
      cur_text = string.format(
        locale.gettext("Current Mission: %s (%d/%d cycle(s) remaining) | Auto-Repeat: %s"),
        r.short(), prof.dispatch.remaining, prof.dispatch.total,
        prof.auto_repeat_dispatch and locale.gettext("ON") or locale.gettext("OFF")
      )
    else
      cur_text = string.format(
        locale.gettext("Current Mission: Idle (Awaiting Orders) | Auto-Repeat: %s"),
        prof.auto_repeat_dispatch and locale.gettext("ON") or locale.gettext("OFF")
      )
    end
    ui:text(cur_text)

    local actions = {}
    local idx = 1
    for _, route in ipairs(DISPATCH_ROUTES) do
      local locked = route.advanced and (not info.advanced_dispatch)
      local active_mark = (prof.dispatch and prof.dispatch.route_id == route.id) and " [ACTIVE]" or ""
      local label = route.name() .. active_mark
      local desc = route.desc()
      if locked then
        label = label .. locale.gettext(" [LOCKED: Needs 5 Residents]")
      end
      ui:add_w_desc(idx, label, desc)
      actions[idx] = { kind = "route", route = route, locked = locked }
      idx = idx + 1
    end

    ui:add_w_desc(
      idx,
      string.format(locale.gettext("Toggle Auto-Repeat Same Route [%s]"), prof.auto_repeat_dispatch and locale.gettext("ON") or locale.gettext("OFF")),
      locale.gettext("When enabled, this dispatcher automatically embarks on the same route again after delivering loot.")
    )
    actions[idx] = { kind = "toggle_repeat" }
    idx = idx + 1

    if prof.dispatch then
      ui:add_w_desc(idx, locale.gettext("Cancel Current Dispatch"), locale.gettext("Aborts the active off-screen mission immediately."))
      actions[idx] = { kind = "cancel" }
      idx = idx + 1
    end

    ui:add(idx, locale.gettext("Back"))
    local choice = ui:query()
    local act = actions[choice]
    if not act then
      return
    elseif act.kind == "route" then
      if act.locked then
        gapi.add_msg(locale.gettext("You need at least 5 permanent Sky Island residents to unlock High-Tier Bio-Lab and Warp Rift dispatches!"))
      else
        prof.dispatch = {
          route_id = act.route.id,
          remaining = act.route.turns,
          total = act.route.turns,
        }
        gapi.add_msg(string.format(
          locale.gettext("%s embarked on background dispatch: %s (%d cycle(s))."),
          prof.name, act.route.short(), act.route.turns
        ))
        return
      end
    elseif act.kind == "toggle_repeat" then
      prof.auto_repeat_dispatch = not prof.auto_repeat_dispatch
    elseif act.kind == "cancel" then
      prof.dispatch = nil
      gapi.add_msg(string.format(locale.gettext("%s is now standing by for new dispatch orders."), prof.name))
    end
  end
end

-- Submenu: Choose workstation role for a single resident
local function show_role_picker_for_entry(entry, storage)
  local npc = entry.npc
  local prof = entry.profile

  local ui = UiList.new()
  ui:title(string.format(locale.gettext("Assign Workstation: %s"), prof.name))
  ui:desc_enabled(true)
  ui:text(format_aptitude_summary(npc))

  local actions = {}
  for idx, rkey in ipairs(ROLE_KEYS_ORDERED) do
    local rdef = ROLES[rkey]
    local grade, mult = residents.evaluate_aptitude(npc, rkey)
    local cur_mark = (prof.role == rkey) and locale.gettext(" [CURRENT]") or ""
    local label
    if rkey == "unassigned" then
      label = rdef.name() .. cur_mark
    else
      label = string.format(locale.gettext("%s [Aptitude: %s | %.2fx]%s"), rdef.name(), grade, mult, cur_mark)
    end
    ui:add_w_desc(idx, label, rdef.desc())
    actions[idx] = rkey
  end
  ui:add(#ROLE_KEYS_ORDERED + 1, locale.gettext("Back"))

  local choice = ui:query()
  local chosen_role = actions[choice]
  if not chosen_role then return end

  set_resident_role(npc, prof, chosen_role)
  gapi.add_msg(string.format(
    locale.gettext("Assigned %s to: %s."),
    prof.name, ROLES[chosen_role].name()
  ))

  if chosen_role ~= "unassigned" and type(npc.is_following) == "function" and npc:is_following() then
    gapi.add_msg(locale.gettext("Tip: This resident is currently following you. Open Standard NPC Dialogue and tell them to guard here so they remain on the island during expeditions."))
  end

  if chosen_role == "dispatcher" and not prof.dispatch then
    show_dispatch_route_picker(entry, storage)
  end
end

-- Submenu: Roster & Workstation Assignment
local function show_roster_menu(storage)
  while true do
    local entries = residents.get_resident_entries(storage)
    local ui = UiList.new()
    ui:title(string.format(locale.gettext("Resident Roster & Workstations (%d Residents)"), #entries))
    ui:desc_enabled(true)

    if #entries == 0 then
      ui:text(locale.gettext("No allied residents are currently on your Sky Island.\nRecruit NPC allies during expeditions and bring them home to unlock workstation production and population prosperity bonuses!"))
      ui:add(1, locale.gettext("Back"))
      ui:query()
      return
    end

    for idx, entry in ipairs(entries) do
      local prof = entry.profile
      local rdef = ROLES[prof.role] or ROLES.unassigned
      local grade = residents.evaluate_aptitude(entry.npc, prof.role)
      local _, trust_name = get_trust_tier(prof.trust)
      local follow_tag = (type(entry.npc.is_following) == "function" and entry.npc:is_following())
        and locale.gettext(" [Following]")
        or locale.gettext(" [Guarding]")

      local role_str = (prof.role == "unassigned")
        and rdef.short()
        or string.format("%s (%s)", rdef.short(), grade)

      if prof.role == "dispatcher" then
        if prof.dispatch and ROUTE_BY_ID[prof.dispatch.route_id] then
          role_str = role_str .. string.format(" -> %s (%d)", ROUTE_BY_ID[prof.dispatch.route_id].short(), prof.dispatch.remaining)
        else
          role_str = role_str .. locale.gettext(" -> Idle")
        end
      end

      local sp_badge = format_species_badges(entry.npc)
      local sp_prefix = (sp_badge ~= "") and (" " .. sp_badge) or ""
      local sp_harvest = format_species_harvest_summary(entry.npc)
      local sp_line = (sp_harvest ~= "")
        and ("\n" .. string.format(locale.gettext("Mutation Specialty: %s"), sp_harvest))
        or ""

      local label = string.format("%s%s — %s | %s (%d)%s", prof.name, sp_prefix, role_str, trust_name, prof.trust or 0, follow_tag)
      local desc = string.format(
        locale.gettext("Aptitudes: %s%s\nCompleted Shifts: %d | Trust: %d (%s)\nSelect to reassign workstation role."),
        format_aptitude_summary(entry.npc), sp_line, prof.shifts or 0, prof.trust or 0, trust_name
      )
      ui:add_w_desc(idx, label, desc)
    end

    ui:add(#entries + 1, locale.gettext("Back"))
    local choice = ui:query()
    if choice and entries[choice] then
      show_role_picker_for_entry(entries[choice], storage)
    else
      return
    end
  end
end

-- Submenu: Background Dispatch Control Board
local function show_dispatch_board_menu(storage)
  while true do
    local entries = residents.get_resident_entries(storage)
    local dispatchers = {}
    for _, e in ipairs(entries) do
      if e.profile.role == "dispatcher" then
        table.insert(dispatchers, e)
      end
    end

    local info = residents.get_prosperity_info(storage)
    local ui = UiList.new()
    ui:title(string.format(locale.gettext("Background Dispatch Control (%d Dispatcher(s))"), #dispatchers))
    ui:desc_enabled(true)

    if #dispatchers == 0 then
      ui:text(locale.gettext("No residents are currently assigned as Background Dispatchers.\nAssign one or more allies to the Background Dispatcher role in the Resident Roster first!"))
      ui:add(1, locale.gettext("Back"))
      ui:query()
      return
    end

    ui:text(string.format(
      locale.gettext("Each Dispatcher operates an independent off-screen scavenging queue and trains native skills upon completion.\nHigh-Tier Bio-Lab & Warp Rift routes: %s"),
      info.advanced_dispatch and locale.gettext("UNLOCKED (5+ Population)") or locale.gettext("LOCKED (Requires 5 Island Residents)")
    ))

    for idx, entry in ipairs(dispatchers) do
      local prof = entry.profile
      local grade, mult = residents.evaluate_aptitude(entry.npc, "dispatcher")
      local status_str
      if prof.dispatch and ROUTE_BY_ID[prof.dispatch.route_id] then
        local r = ROUTE_BY_ID[prof.dispatch.route_id]
        status_str = string.format(
          locale.gettext("%s (%d/%d cycle(s) left, Repeat:%s)"),
          r.short(), prof.dispatch.remaining, prof.dispatch.total,
          prof.auto_repeat_dispatch and locale.gettext("ON") or locale.gettext("OFF")
        )
      else
        status_str = locale.gettext("Idle — Select to assign route")
      end

      local label = string.format("%s [Aptitude: %s | %.2fx] — %s", prof.name, grade, mult, status_str)
      local desc = format_aptitude_summary(entry.npc)
      ui:add_w_desc(idx, label, desc)
    end

    ui:add(#dispatchers + 1, locale.gettext("Back"))
    local choice = ui:query()
    if choice and dispatchers[choice] then
      show_dispatch_route_picker(dispatchers[choice], storage)
    else
      return
    end
  end
end

-- Submenu: Inspect pending inbox contents & prosperity milestone guide
local function show_prosperity_details_menu(storage)
  local info = residents.get_prosperity_info(storage)
  local stacks, units = count_inbox_entries(storage)

  local lines = {
    string.format(locale.gettext("Permanent Resident Population: %d (Excludes 3 specialist merchants)"), info.pop),
    string.format(locale.gettext("Current Island Output Multiplier: %.2fx (+%d%%)"), info.output_mult, info.output_bonus_pct),
    string.format(locale.gettext("Pending Storage Box Items: %d stack(s) (%d total items)"), stacks, units),
    "",
    locale.gettext("=== Population Prosperity Milestones ==="),
    string.format("%s %s", info.pop >= 1 and "[X]" or "[ ]", locale.gettext("1+ Resident: Unlocks Sanctuary Resident Manager & 4 Workstation Roles")),
    string.format("%s %s", info.pop >= 3 and "[X]" or "[ ]", locale.gettext("3+ Residents: +25% Island Workstation Output & Homecoming Long Morale Boost")),
    string.format("%s %s", info.pop >= 5 and "[X]" or "[ ]", locale.gettext("5+ Residents: +20% Expedition Extraction Material Tokens & Unlocks Bio-Lab / Warp Rift Dispatches")),
    string.format("%s %s", info.pop >= 8 and "[X]" or "[ ]", locale.gettext("8+ Residents: +50% Island Output, 1-2 Bonus Warp Shards per Expedition Win & 60m Parting Blessing")),
    string.format("%s %s", info.pop > 8 and "[X]" or "[ ]", locale.gettext("9+ Residents: +10% Additional Island Workstation Output per extra resident (Linear Scaling)")),
  }

  if stacks > 0 then
    table.insert(lines, "")
    table.insert(lines, locale.gettext("=== Pending Items in Resident Storage ==="))
    for _, b in ipairs(STORAGE_BINS) do
      local b_stacks, b_units = count_bin_entries(storage, b.key)
      if b_stacks > 0 then
        table.insert(lines, string.format("[%s — %d]", b.short(), b_units))
        local bin = storage.resident_bins[b.key]
        local keys = {}
        for k, v in pairs(bin) do
          if v and v > 0 then table.insert(keys, k) end
        end
        table.sort(keys)
        for _, k in ipairs(keys) do
          local q = bin[k]
          table.insert(lines, string.format("  • %s x%d", get_item_display_name(k, q), q))
        end
      end
    end
  end

  local ui = UiList.new()
  ui:title(locale.gettext("Prosperity Milestones & Storage Preview"))
  ui:text(table.concat(lines, "\n"))
  ui:add(1, locale.gettext("Back"))
  ui:query()
end

-- Main Heart Submenu: Sky Island Resident Manager
function residents.show_manager_menu(player, storage)
  ensure_state(storage)
  while true do
    local entries = residents.get_resident_entries(storage)
    local info = residents.get_prosperity_info(storage)
    local stacks, total_units = count_inbox_entries(storage)

    local role_counts = { unassigned = 0, maid = 0, gardener = 0, technician = 0, dispatcher = 0 }
    local active_dispatches = 0
    for _, e in ipairs(entries) do
      local r = e.profile.role or "unassigned"
      role_counts[r] = (role_counts[r] or 0) + 1
      if r == "dispatcher" and e.profile.dispatch then
        active_dispatches = active_dispatches + 1
      end
    end

    local gh_tier = storage.skyisland_build_greenhouse or 0
    local _, maid_u = count_bin_entries(storage, "maid")
    local _, gard_u = count_bin_entries(storage, "gardener")
    local _, tech_u = count_bin_entries(storage, "technician")
    local _, disp_u = count_bin_entries(storage, "dispatcher")
    local _, spec_u = count_bin_entries(storage, "specialty")

    local header = string.format(
      locale.gettext("Residents: %d | Prosperity Output: +%d%% | Extraction Tokens: +%d%%\nWorkstations — Maid/Butler: %d | Gardener: %d (Greenhouse Lv.%d) | Technician: %d | Dispatcher: %d (Active: %d)\nStorage Bins — Maid: %d | Gardener: %d | Technician: %d | Dispatcher: %d | Specialty: %d (Total: %d items / %d stacks)"),
      info.pop,
      info.output_bonus_pct,
      math.floor((info.return_token_mult - 1.0) * 100 + 0.5),
      role_counts.maid,
      role_counts.gardener,
      gh_tier,
      role_counts.technician,
      role_counts.dispatcher,
      active_dispatches,
      maid_u,
      gard_u,
      tech_u,
      disp_u,
      spec_u,
      total_units,
      stacks
    )

    local ui = UiList.new()
    ui:title(locale.gettext("Sky Island Resident Manager"))
    ui:text(header)

    ui:add(1, string.format(locale.gettext("Open Categorized Resident Storage (%d pending items)"), total_units))
    ui:add(2, string.format(locale.gettext("Assign Resident Workstations & View Aptitudes (%d residents)"), #entries))
    ui:add(3, string.format(locale.gettext("Background Dispatch Control Board (%d active / %d dispatchers)"), active_dispatches, role_counts.dispatcher))
    if role_counts.maid >= 2 then
      ui:add(4, locale.gettext("Enjoy Maid Corps Grand Hospitality (Banquet + Masterwork Gear Service)"))
    else
      ui:add(4, locale.gettext("Request Maid / Butler Hospitality (Hot Meal + Wash & Mend Gear)"))
    end
    ui:add(5, locale.gettext("View Prosperity Milestones & Pending Storage Details"))
    ui:add(6, locale.gettext("Back"))

    local choice = ui:query()
    if choice == 1 then
      show_storage_bins_menu(player, storage)
    elseif choice == 2 then
      show_roster_menu(storage)
    elseif choice == 3 then
      show_dispatch_board_menu(storage)
    elseif choice == 4 then
      residents.perform_maid_care(player, storage, false)
    elseif choice == 5 then
      show_prosperity_details_menu(storage)
    else
      return
    end
  end
end

-- Helper: find a safe empty tile near center_pos for bringing the second maid over
local function find_nearby_safe_tile(center_pos, max_radius)
  local game_map = gapi.get_map()
  if not game_map or not center_pos then return nil end
  max_radius = max_radius or 3
  for radius = 1, max_radius do
    for dx = -radius, radius do
      for dy = -radius, radius do
        if math.abs(dx) == radius or math.abs(dy) == radius then
          local pos = TripointBubMs.new(center_pos.x + dx, center_pos.y + dy, center_pos.z)
          if not game_map:is_out_of_bounds(pos) and gapi.get_creature_at(pos) == nil then
            local ter_id = game_map:get_ter_at(pos)
            local ter_data = ter_id and ter_id:obj()
            if ter_data and ter_data:get_movecost() > 0
              and (not ter_data:has_flag("DEEP_WATER"))
              and (not ter_data:has_flag("NO_FLOOR")) then
              local furn_id = game_map:get_furn_at(pos)
              local furn_data = furn_id and furn_id:obj()
              if not furn_data or furn_data:get_movecost() >= 0 then
                return pos
              end
            end
          end
        end
      end
    end
  end
  return nil
end

-- Synchronize BN npctalk_var_* flags onto an NPC so vanilla JSON talk_topic conditions & dynamic_line evaluate accurately
local function sync_npc_talk_vars(npc, storage)
  if not npc or type(npc.set_value) ~= "function" then return nil end
  ensure_state(storage)

  local is_valid_ally = (not is_skyisland_merchant(npc))
    and (not (type(npc.is_dead) == "function" and npc:is_dead()))
    and (type(npc.is_player_ally) == "function" and npc:is_player_ally())

  if not is_valid_ally or storage.is_away_from_home then
    npc:set_value("npctalk_var_skyisland_res_active", "no")
    return nil
  end

  local entries = residents.get_resident_entries(storage)
  local prof = ensure_npc_profile(npc, storage)
  local info = residents.get_prosperity_info(storage)

  local maid_count = 0
  for _, e in ipairs(entries) do
    if e.profile.role == "maid" then
      maid_count = maid_count + 1
    end
  end

  local has_bin = false
  if BIN_BY_KEY[prof.role] then
    local _, u = count_bin_entries(storage, prof.role)
    has_bin = u > 0
  end

  local trust = prof.trust or 0
  local persona = "none"
  if type(npc.get_value) == "function" then
    local pv = npc:get_value("skyisland_resident_persona")
    if pv and pv ~= "" then persona = pv end
  end
  local sp_list = detect_npc_species_list(npc)
  local primary_species = (#sp_list > 0) and sp_list[1].id or "none"
  local _, spec_units = count_bin_entries(storage, "specialty")

  npc:set_value("npctalk_var_skyisland_res_active", "yes")
  npc:set_value("npctalk_var_skyisland_res_role", prof.role or "unassigned")
  npc:set_value("npctalk_var_skyisland_res_has_bin", has_bin and "yes" or "no")
  npc:set_value("npctalk_var_skyisland_res_intimate", trust >= 10 and "yes" or "no")
  npc:set_value("npctalk_var_skyisland_res_devoted", trust >= 30 and "yes" or "no")
  npc:set_value("npctalk_var_skyisland_res_dual_maid", maid_count >= 2 and "yes" or "no")
  npc:set_value("npctalk_var_skyisland_res_adv_dispatch", info.advanced_dispatch and "yes" or "no")
  npc:set_value("npctalk_var_skyisland_res_has_dispatch", (prof.dispatch ~= nil) and "yes" or "no")
  npc:set_value("npctalk_var_skyisland_res_auto_repeat", prof.auto_repeat_dispatch and "yes" or "no")
  npc:set_value("npctalk_var_skyisland_res_persona", persona)
  npc:set_value("npctalk_var_skyisland_res_has_species", (#sp_list > 0) and "yes" or "no")
  npc:set_value("npctalk_var_skyisland_res_species", primary_species)
  npc:set_value("npctalk_var_skyisland_res_has_specialty_bin", spec_units > 0 and "yes" or "no")
  return prof
end

-- Find a second Maid / Butler on the island for Dual Maid Night Service
local function find_partner_maid(storage, primary_prof_id)
  local entries = residents.get_resident_entries(storage)
  for _, e in ipairs(entries) do
    if e.profile.role == "maid" and e.profile.id ~= primary_prof_id then
      return e
    end
  end
  return nil
end

-- Settle Morning Afterglow, fatigue recovery, morale, trust, and warm bentos after Night Service
local function settle_pillow_service(player, npc, prof, storage, is_dual)
  if not player or not prof then return end
  ensure_state(storage)

  if type(player.set_fatigue) == "function" then
    pcall(function() player:set_fatigue(0) end)
  end
  if type(player.set_pain) == "function" then
    pcall(function() player:set_pain(0) end)
  end

  if is_dual then
    apply_morale_safe(player, "morale_feeling_good", 45, 60, 24, 12)
    apply_morale_safe(player, "morale_support", 20, 30, 24, 12)
  else
    apply_morale_safe(player, "morale_feeling_good", 30, 45, 24, 12)
  end

  local today = get_current_day()
  if storage.resident_last_pillow_day ~= today then
    storage.resident_last_pillow_day = today

    local dur_hours = is_dual and 18 or 12
    if type(player.add_effect) == "function" then
      pcall(function()
        player:add_effect(
          EffectTypeId.new("skyisland_pillow_afterglow"),
          TimeDuration.from_hours(dur_hours)
        )
      end)
    end

    prof.trust = (prof.trust or 0) + 6
    local partner = is_dual and find_partner_maid(storage, prof.id) or nil
    if partner then
      partner.profile.trust = (partner.profile.trust or 0) + 6
    end

    local bento_qty = is_dual and 2 or 1
    add_to_bin(storage, "maid", "skyisland_maid_bento", bento_qty)
    sync_npc_talk_vars(npc, storage)
    if partner then
      sync_npc_talk_vars(partner.npc, storage)
    end

    if is_dual and partner then
      gapi.add_msg(string.format(
        locale.gettext("[Dual Night Service] After a blissful night pampered by %s and %s, all fatigue vanishes! Gained Morning Afterglow (%dh), Trust +6 with both, and %d Hearty Sanctuary Bentos in the Maid Pantry!"),
        prof.name, partner.profile.name, dur_hours, bento_qty
      ))
    else
      gapi.add_msg(string.format(
        locale.gettext("[Night Service] After a tender night with %s, you awaken completely refreshed! Gained Morning Afterglow (%dh), Trust +6, and a warm Hearty Sanctuary Bento in the Maid Pantry!"),
        prof.name, dur_hours
      ))
    end
  else
    gapi.add_msg(locale.gettext("[Night Service] You share another tender moment of warmth together, washing away all fatigue and lifting your spirits. (Daily Morning Afterglow & bento bonus already claimed today.)"))
  end
end

local TOPIC_TO_ROLE = {
  TALK_SKYISLAND_RES_SET_MAID = "maid",
  TALK_SKYISLAND_RES_SET_GARDENER = "gardener",
  TALK_SKYISLAND_RES_SET_TECH = "technician",
  TALK_SKYISLAND_RES_SET_DISPATCH = "dispatcher",
  TALK_SKYISLAND_RES_SET_STANDBY = "unassigned",
}

local TOPIC_TO_ROUTE = {
  TALK_SKYISLAND_RES_ROUTE_FOOD = "food",
  TALK_SKYISLAND_RES_ROUTE_MEDICAL = "medical",
  TALK_SKYISLAND_RES_ROUTE_AMMO = "ammo",
  TALK_SKYISLAND_RES_ROUTE_PARTS = "parts",
  TALK_SKYISLAND_RES_ROUTE_BIOLAB = "biolab",
  TALK_SKYISLAND_RES_ROUTE_RIFT = "rift",
}

-- Hook: right before vanilla NPC dialogue window opens
-- NOTE: Cataclysm-BN's C++ on_dialogue_start binding unboxes a non-optional std::string
-- (returning nil throws sol::error and crashes). Always return a string (prev/next_topic or "").
function residents.on_dialogue_start(params, storage)
  local fallback_topic = (params and (params.prev or params.next_topic)) or ""
  if type(fallback_topic) ~= "string" then
    fallback_topic = ""
  end
  if not params or not params.npc or not storage then
    return fallback_topic
  end
  sync_npc_talk_vars(params.npc, storage)
  return fallback_topic
end

-- Hook: whenever a dialogue response option is selected inside vanilla NPC dialogue window
function residents.on_dialogue_option(params, storage)
  if not params or not params.npc or not params.next_topic or not storage then
    return nil
  end
  local topic = params.next_topic
  if type(topic) ~= "string" then
    return nil
  end
  if storage.is_away_from_home or is_skyisland_merchant(params.npc) then
    return nil
  end
  if topic == "TALK_FRIEND" then
    sync_npc_talk_vars(params.npc, storage)
    return nil
  end
  if topic:sub(1, 15) ~= "TALK_SKYISLAND_" then
    return nil
  end

  local npc = params.npc
  local player = gapi.get_avatar()
  local prof = sync_npc_talk_vars(npc, storage)
  if not prof then
    return nil
  end

  if topic == "TALK_SKYISLAND_RES_HUB" then
    local rdef = ROLES[prof.role] or ROLES.unassigned
    local grade, mult = residents.evaluate_aptitude(npc, prof.role)
    local _, trust_name = get_trust_tier(prof.trust)
    local role_info = (prof.role == "unassigned")
      and rdef.name()
      or string.format("%s (%s | %.2fx)", rdef.name(), grade, mult)
    gapi.add_msg(string.format(
      locale.gettext("[%s] Current Role: %s | Trust: %d (%s) | Aptitudes — %s"),
      prof.name, role_info, prof.trust or 0, trust_name, format_aptitude_summary(npc)
    ))
  elseif TOPIC_TO_ROLE[topic] then
    local new_role = TOPIC_TO_ROLE[topic]
    set_resident_role(npc, prof, new_role)
    sync_npc_talk_vars(npc, storage)
    gapi.add_msg(string.format(locale.gettext("Assigned %s to: %s."), prof.name, ROLES[new_role].name()))
    if new_role ~= "unassigned" and type(npc.is_following) == "function" and npc:is_following() then
      gapi.add_msg(locale.gettext("Tip: Tell this resident to guard here in regular dialogue if you want them to stay on the island during expeditions."))
    end
  elseif TOPIC_TO_ROUTE[topic] then
    local route = ROUTE_BY_ID[TOPIC_TO_ROUTE[topic]]
    local info = residents.get_prosperity_info(storage)
    if route and (not route.advanced or info.advanced_dispatch) then
      if prof.role ~= "dispatcher" then
        set_resident_role(npc, prof, "dispatcher")
      end
      prof.dispatch = {
        route_id = route.id,
        remaining = route.turns,
        total = route.turns,
      }
      sync_npc_talk_vars(npc, storage)
      gapi.add_msg(string.format(
        locale.gettext("%s embarked on background dispatch: %s (%d cycle(s))."),
        prof.name, route.short(), route.turns
      ))
    end
  elseif topic == "TALK_SKYISLAND_RES_ROUTE_TOGGLE_REPEAT" then
    prof.auto_repeat_dispatch = not prof.auto_repeat_dispatch
    sync_npc_talk_vars(npc, storage)
  elseif topic == "TALK_SKYISLAND_RES_ROUTE_CANCEL" then
    prof.dispatch = nil
    sync_npc_talk_vars(npc, storage)
    gapi.add_msg(string.format(locale.gettext("%s is now standing by for new dispatch orders."), prof.name))
  elseif topic == "TALK_SKYISLAND_RES_CLAIM_ROLE_BIN" then
    if player and BIN_BY_KEY[prof.role] then
      residents.claim_bin(player, storage, prof.role)
      sync_npc_talk_vars(npc, storage)
    end
  elseif topic == "TALK_SKYISLAND_RES_CHAT" then
    local today = get_current_day()
    if prof.last_chat_day ~= today then
      prof.last_chat_day = today
      prof.trust = (prof.trust or 0) + 2
      sync_npc_talk_vars(npc, storage)
      gapi.add_msg(string.format(locale.gettext("You spend a warm moment chatting with %s. (Trust +2)"), prof.name))
    end
  elseif topic == "TALK_SKYISLAND_MAID_CARE" then
    if player then
      residents.perform_maid_care(player, storage, false)
      sync_npc_talk_vars(npc, storage)
    end
  elseif topic == "TALK_SKYISLAND_MAID_NIGHT_ENTRY" then
    if (prof.trust or 0) < 10 then
      -- Keep npctalk_var_skyisland_res_intimate == "no" for this turn so the shy refusal dynamic_line renders cleanly
      local today = get_current_day()
      local gained = false
      if prof.last_shy_tease_day ~= today then
        prof.last_shy_tease_day = today
        prof.trust = (prof.trust or 0) + 1
        gained = true
      end
      if (prof.trust or 0) >= 10 then
        gapi.add_msg(string.format(
          locale.gettext("[Night Service] %s's heart raced at your bold invitation! (Trust %d/10 — Trusted status unlocked! Ask again whenever you're ready.)"),
          prof.name, prof.trust
        ))
      else
        gapi.add_msg(string.format(
          locale.gettext("[Night Service] Reach Trusted status (10+ Trust) with %s to unlock Night Service. (Current Trust: %d/10%s)"),
          prof.name, prof.trust or 0, gained and ", +1" or ""
        ))
      end
    end
  elseif topic == "TALK_SKYISLAND_MAID_DUAL_1" then
    local partner = find_partner_maid(storage, prof.id)
    if partner and player then
      local ppos = player:get_pos_ms()
      local npos = partner.npc:get_pos_ms()
      if ppos and npos and (math.abs(ppos.x - npos.x) > 3 or math.abs(ppos.y - npos.y) > 3 or ppos.z ~= npos.z) then
        local dest = find_nearby_safe_tile(ppos, 3)
        if dest then
          pcall(function() partner.npc:set_pos_ms(dest) end)
        end
      end
      if type(partner.npc.say) == "function" then
        local is_male_partner = partner.npc.male == true
        local partner_line = is_male_partner
          and locale.gettext("Summoning both of us to your bedside at once? Very well—allow me to take the other side and attend you properly.")
          or locale.gettext("E-eh?! Me too, in the same bed?! You're so greedy… f-fine, scoot over and make room for me on the other side!")
        pcall(function() partner.npc:say(partner_line) end)
      end
    end
  elseif topic == "TALK_SKYISLAND_MAID_MORNING" then
    settle_pillow_service(player, npc, prof, storage, false)
  elseif topic == "TALK_SKYISLAND_MAID_DUAL_MORNING" then
    settle_pillow_service(player, npc, prof, storage, true)
  elseif topic == "TALK_SKYISLAND_SPECIES_CHAT" then
    local today = get_current_day()
    if prof.last_species_chat_day ~= today then
      prof.last_species_chat_day = today
      prof.trust = (prof.trust or 0) + 2
      sync_npc_talk_vars(npc, storage)
      gapi.add_msg(string.format(locale.gettext("You chat warmly with %s about her special harvest. (Trust +2)"), prof.name))
    end
  elseif topic == "TALK_SKYISLAND_SPECIES_CLAIM" then
    if player then
      residents.claim_bin(player, storage, "specialty")
      sync_npc_talk_vars(npc, storage)
    end
  end

  return nil
end

-- Hook: when vanilla NPC dialogue window closes
function residents.on_dialogue_end(params, storage)
  if params and params.npc and storage then
    sync_npc_talk_vars(params.npc, storage)
  end
  return nil
end

-- ==================== MGS5-STYLE WARP FULTON EXTRACTOR & ASTRAL REMODELING ====================
local FULTON_RANGE = 15
local FULTON_SKILL_KEYS = {
  "cooking", "tailor", "firstaid", "speech", "survival",
  "fabrication", "mechanics", "electronics",
  "melee", "gun", "rifle", "archery", "bashing", "cutting", "stabbing", "unarmed", "dodge",
}

local FULTON_UNIQUE_RECRUITS = {
  {
    id = "noelle",
    template_id = "skyisland_recruit_noelle",
    default_role = "maid",
    persona = "gentle",
    title = function() return locale.gettext("Noelle (Head Maid)") end,
    greeting = function() return locale.gettext("Oh my… what a wondrous sky sanctuary! From today on, please leave your meals, quarters, and care to me, Master.") end,
  },
  {
    id = "reina",
    template_id = "skyisland_recruit_reina",
    default_role = "maid",
    persona = "tsundere",
    title = function() return locale.gettext("Reina (Tsundere Maid)") end,
    greeting = function() return locale.gettext("H-hey! Kidnapping people up into the clouds with a glowing balloon?! …F-fine, since this place is actually super cozy, I'll serve as your maid—just don't get cocky!") end,
  },
  {
    id = "lilia",
    template_id = "skyisland_recruit_lilia",
    default_role = "maid",
    persona = "shy",
    title = function() return locale.gettext("Lilia (Attendant Maid)") end,
    greeting = function() return locale.gettext("Eek… I'm floating above the clouds! And these maid clothes are so soft… I'll do my very best to look after you!") end,
  },
  {
    id = "flora",
    template_id = "skyisland_recruit_flora",
    default_role = "gardener",
    persona = "shy",
    title = function() return locale.gettext("Flora (Cloud Gardener)") end,
    greeting = function() return locale.gettext("The sunlight up here is so gentle and pure! Let me tend the greenhouse—I'll grow the sweetest fruits and herbs for you!") end,
  },
  {
    id = "iris",
    template_id = "skyisland_recruit_iris",
    default_role = "gardener",
    persona = "gentle",
    title = function() return locale.gettext("Iris (Starlight Herbalist)") end,
    greeting = function() return locale.gettext("What extraordinary soil and crisp air. Your sanctuary greenhouse will flourish in no time under my care.") end,
  },
  {
    id = "mira",
    template_id = "skyisland_recruit_mira",
    default_role = "technician",
    persona = "tsundere",
    title = function() return locale.gettext("Mira (Workshop Prodigy)") end,
    greeting = function() return locale.gettext("Whoa, that dimensional Fulton rig was wild tech! Hmph, don't expect me to praise you—just point me to the workshop so I can build something even cooler!") end,
  },
  {
    id = "claire",
    template_id = "skyisland_recruit_claire",
    default_role = "technician",
    persona = "gentle",
    title = function() return locale.gettext("Claire (Cyber Artificer)") end,
    greeting = function() return locale.gettext("Warp-field remodeling… fascinating! Leave the ammunition, batteries, and shard research to me—you won't be disappointed.") end,
  },
  {
    id = "sera",
    template_id = "skyisland_recruit_sera",
    default_role = "dispatcher",
    persona = "tsundere",
    title = function() return locale.gettext("Sera (Rift Huntress)") end,
    greeting = function() return locale.gettext("Tch, caught off guard by a sky balloon… Alright, you win. Point me at a dispatch sector and I'll clear it cleaner than anyone down there.") end,
  },
}

local FULTON_GENERIC_RECRUITS = {
  {
    template_id = "skyisland_recruit_generic_maid",
    default_role = "maid",
    persona = "shy",
    greeting = function() return locale.gettext("Reporting for sanctuary maid duty! Everything up here feels like a dream!") end,
  },
  {
    template_id = "skyisland_recruit_generic_gardener",
    default_role = "gardener",
    persona = "gentle",
    greeting = function() return locale.gettext("Such a peaceful sky garden… I'd love to help tend the crops for you!") end,
  },
  {
    template_id = "skyisland_recruit_generic_tech",
    default_role = "technician",
    persona = "tsundere",
    greeting = function() return locale.gettext("Not bad for a floating hideout! Let me at the workbench—I'll keep your ammo bins overflowing!") end,
  },
  {
    template_id = "skyisland_recruit_generic_scout",
    default_role = "dispatcher",
    persona = "gentle",
    greeting = function() return locale.gettext("Ready for background dispatch whenever you say the word, Commander!") end,
  },
}

local function snapshot_npc_skills(npc)
  local snap = {}
  for _, sk in ipairs(FULTON_SKILL_KEYS) do
    local lvl = get_skill(npc, sk)
    if lvl > 0 then
      snap[sk] = lvl
    end
  end
  return snap
end

local function snapshot_npc_mutations(npc)
  local list = {}
  if not npc or type(npc.get_mutations) ~= "function" then return list end
  local ok, muts = pcall(function() return npc:get_mutations(false) end)
  if ok and type(muts) == "table" then
    for _, m in ipairs(muts) do
      local ms = (type(m.str) == "function" and m:str()) or tostring(m)
      if ms and ms ~= "" then
        table.insert(list, ms)
      end
    end
  end
  return list
end

local function get_item_type_str(it)
  if not it then return "" end
  if type(it.get_type) == "function" then
    local ok, tid = pcall(function() return it:get_type():str() end)
    if ok and type(tid) == "string" then return tid end
  end
  return ""
end

local function snapshot_npc_worn(npc)
  local list = {}
  if not npc or type(npc.get_worn_items) ~= "function" then return list end
  local ok, worn = pcall(function() return npc:get_worn_items() end)
  if ok and type(worn) == "table" then
    for _, it in ipairs(worn) do
      local tid = get_item_type_str(it)
      if tid ~= "" then
        table.insert(list, tid)
      end
    end
  end
  return list
end

local function is_npc_incapacitated(npc)
  if not npc then return false end
  if type(npc.in_sleep_state) == "function" then
    local ok_s, sleeping = pcall(function() return npc:in_sleep_state() end)
    if ok_s and sleeping then return true end
  end
  if type(npc.has_effect) == "function" then
    for _, eid in ipairs({ "skyisland_sedated", "sleep", "lying_down", "stunned", "downed", "unconscious" }) do
      local ok_e, has = pcall(function() return npc:has_effect(EffectTypeId.new(eid)) end)
      if ok_e and has then return true end
    end
  end
  return false
end

local function extract_old_npc_to_sky(npc)
  if not npc then return end
  if type(gapi.remove_npc_follower) == "function" then
    pcall(function() gapi.remove_npc_follower(npc) end)
  end
  if type(npc.set_attitude) == "function" then
    pcall(function() npc:set_attitude(NpcAttitude.NPCATT_NULL) end)
  end
  if type(npc.set_faction_id) == "function" then
    pcall(function() npc:set_faction_id(FactionId.new("no_faction")) end)
  end
  if type(npc.get_pos_ms) == "function" and type(npc.set_pos_ms) == "function" then
    local npos = npc:get_pos_ms()
    if npos then
      local dx = math.min(50000, math.max(-50000, npos.x + 500))
      local dy = math.min(50000, math.max(-50000, npos.y + 500))
      pcall(function() npc:set_pos_ms(TripointBubMs.new(dx, dy, npos.z)) end)
    end
  end
end

local function pick_next_fulton_recruit(storage)
  storage.fulton_recruited_unique = storage.fulton_recruited_unique or {}
  for _, spec in ipairs(FULTON_UNIQUE_RECRUITS) do
    if not storage.fulton_recruited_unique[spec.id] then
      storage.fulton_recruited_unique[spec.id] = true
      return spec
    end
  end
  storage.fulton_generic_serial = (storage.fulton_generic_serial or 0) + 1
  local idx = ((storage.fulton_generic_serial - 1) % #FULTON_GENERIC_RECRUITS) + 1
  return FULTON_GENERIC_RECRUITS[idx]
end

local function finalize_loyal_resident(new_npc, captive, storage, role_to_assign, persona, base_trust)
  if type(new_npc.set_faction_id) == "function" then
    pcall(function() new_npc:set_faction_id(FactionId.new("your_followers")) end)
  end
  if type(new_npc.set_attitude) == "function" then
    pcall(function() new_npc:set_attitude(NpcAttitude.NPCATT_NULL) end)
  end
  if new_npc.op_of_u then
    pcall(function()
      new_npc.op_of_u.trust = math.max(10, new_npc.op_of_u.trust or 0)
      new_npc.op_of_u.value = math.max(10, new_npc.op_of_u.value or 0)
      new_npc.op_of_u.anger = 0
      new_npc.op_of_u.fear = 0
    end)
  end

  if type(captive.skills) == "table" and type(new_npc.set_skill_level) == "function" then
    for sk, lvl in pairs(captive.skills) do
      if type(lvl) == "number" and lvl > get_skill(new_npc, sk) then
        pcall(function() new_npc:set_skill_level(SkillId.new(sk), math.min(10, lvl)) end)
      end
    end
  end

  -- Carry over mutations & species tags so specialty harvests always work seamlessly
  if type(captive.mutations) == "table" then
    for _, mid in ipairs(captive.mutations) do
      apply_mutation_safe(new_npc, mid)
    end
  end
  if type(new_npc.set_value) == "function" then
    if captive.species_tag and captive.species_tag ~= "" then
      new_npc:set_value("skyisland_species_tag", captive.species_tag)
    end
    new_npc:set_value("skyisland_resident_persona", persona or "gentle")
  end

  local prof = ensure_npc_profile(new_npc, storage)
  set_resident_role(new_npc, prof, role_to_assign)
  local target_trust = math.max(base_trust or 0, captive.preserve_trust or 0)
  if target_trust > (prof.trust or 0) then
    prof.trust = target_trust
  end
  sync_npc_talk_vars(new_npc, storage)
  return prof
end

-- Spawn 1:1 preserved body (either friendly transfer or tranquilized-and-conditioned maid)
local function spawn_preserved_body(storage, captive, player)
  local game_map = gapi.get_map()
  if not game_map or not player or type(game_map.place_npc) ~= "function" then
    return false
  end

  local ppos = player:get_pos_ms()
  local dest = find_nearby_safe_tile(ppos, 5)
  if not dest then
    return false
  end

  local new_npc = game_map:place_npc(dest, "skyisland_fulton_body_shell")
  if not new_npc then
    return false
  end

  if captive.old_name and captive.old_name ~= "" then
    pcall(function() new_npc.name = captive.old_name end)
  end
  if captive.male ~= nil then
    pcall(function() new_npc.male = captive.male end)
  end

  -- Re-equip original worn clothing/gear (or maid uniform if conditioned without clothes)
  local worn_count = 0
  if type(captive.worn_items) == "table" and type(new_npc.wear_detached) == "function" then
    for _, item_id in ipairs(captive.worn_items) do
      local ok_tid, tid = pcall(function() return ItypeId.new(item_id) end)
      if ok_tid and tid then
        local ok_sp, detached = pcall(function() return gapi.create_item(tid, -1) end)
        if ok_sp and detached then
          pcall(function() new_npc:wear_detached(detached, false) end)
          worn_count = worn_count + 1
        end
      end
    end
  end
  if captive.mode == "preserve_corrupt" and worn_count == 0 and type(new_npc.wear_detached) == "function" then
    for _, item_id in ipairs({ "maid_hat", "dress", "stockings", "dress_shoes" }) do
      local ok_sp, detached = pcall(function() return gapi.create_item(ItypeId.new(item_id), -1) end)
      if ok_sp and detached then
        pcall(function() new_npc:wear_detached(detached, false) end)
      end
    end
  end

  local is_corrupt = (captive.mode == "preserve_corrupt")
  local sp_def = captive.species_tag and SPECIES_BY_ID[captive.species_tag] or nil
  local role_to_assign = (captive.preserve_role and ROLES[captive.preserve_role] and captive.preserve_role ~= "unassigned")
    and captive.preserve_role
    or (is_corrupt and "maid" or (sp_def and sp_def.default_role or "unassigned"))
  local persona = captive.persona or (is_corrupt and "tsundere" or "gentle")
  local base_trust = is_corrupt and 6 or 4

  if type(new_npc.set_value) == "function" then
    new_npc:set_value("skyisland_fulton_remodeled", is_corrupt and "yes" or "preserved")
  end

  finalize_loyal_resident(new_npc, captive, storage, role_to_assign, persona, base_trust)

  local new_name = (type(new_npc.get_name) == "function" and new_npc:get_name()) or captive.old_name or locale.gettext("Resident")
  local badge = format_species_badges(new_npc)
  local badge_str = (badge ~= "") and (" " .. badge) or ""

  if type(new_npc.say) == "function" then
    if is_corrupt then
      pcall(function()
        new_npc:say(locale.gettext("Nngh… my head feels so hazy and warm… Wait—why does serving you up here feel so irresistible?! F-fine… from now on, I'm your devoted Sky Island maid, Master…"))
      end)
    else
      pcall(function()
        new_npc:say(locale.gettext("Whoa, that sky-warp ride was unbelievable! So this is your floating sanctuary? Count me in—just assign me a workstation whenever you're ready!"))
      end)
    end
  end

  if is_corrupt then
    gapi.add_msg(string.format(
      locale.gettext("[Fulton Maid Conditioning] Sedated captive %s%s arrived with their original body & mutations intact—and swore absolute devotion as your Sky Island Maid! (Assigned: %s)"),
      new_name, badge_str, ROLES[role_to_assign].name()
    ))
  else
    gapi.add_msg(string.format(
      locale.gettext("[Fulton Body Transfer] %s%s arrived safely on your Sky Island with their original body, gear, skills, and mutations intact! (Assigned: %s)"),
      new_name, badge_str, ROLES[role_to_assign].name()
    ))
  end
  return true
end

local function spawn_remodeled_beauty(storage, captive, player)
  local game_map = gapi.get_map()
  if not game_map or not player or type(game_map.place_npc) ~= "function" then
    return false
  end

  local ppos = player:get_pos_ms()
  local dest = find_nearby_safe_tile(ppos, 5)
  if not dest then
    return false
  end

  local spec = pick_next_fulton_recruit(storage)
  local new_npc = game_map:place_npc(dest, spec.template_id)
  if not new_npc then
    return false
  end

  if type(new_npc.set_value) == "function" then
    new_npc:set_value("skyisland_fulton_remodeled", "yes")
  end

  local role_to_assign = (captive.preserve_role and ROLES[captive.preserve_role] and captive.preserve_role ~= "unassigned")
    and captive.preserve_role
    or spec.default_role
  finalize_loyal_resident(new_npc, captive, storage, role_to_assign, spec.persona or "gentle", 4)

  local new_name = (type(new_npc.get_name) == "function" and new_npc:get_name()) or locale.gettext("Sky Island Beauty")
  local badge = format_species_badges(new_npc)
  local badge_str = (badge ~= "") and (" " .. badge) or ""
  if type(new_npc.say) == "function" and spec.greeting then
    pcall(function() new_npc:say(spec.greeting()) end)
  end
  gapi.add_msg(string.format(
    locale.gettext("[Fulton Astral Remodeling] Captive \"%s\" passed through the sky veil and arrived as loyal Sky Island resident %s%s! (Auto-assigned: %s)"),
    captive.old_name or locale.gettext("Stranger"),
    new_name,
    badge_str,
    ROLES[role_to_assign].name()
  ))
  return true
end

-- Deliver all Fulton-extracted captives queued during expeditions once back on the Sky Island
function residents.deliver_fulton_recruits(storage)
  if not storage or storage.is_away_from_home then return 0 end
  ensure_state(storage)
  local queue = storage.fulton_captives
  if type(queue) ~= "table" or #queue == 0 then return 0 end

  local player = gapi.get_avatar()
  if not player then return 0 end

  local delivered = 0
  local remaining = {}
  for _, captive in ipairs(queue) do
    local ok
    if captive.mode == "preserve_corrupt" or captive.mode == "preserve_friendly" then
      ok = spawn_preserved_body(storage, captive, player)
    else
      ok = spawn_remodeled_beauty(storage, captive, player)
    end
    if ok then
      delivered = delivered + 1
    else
      table.insert(remaining, captive)
    end
  end
  storage.fulton_captives = remaining

  if delivered > 0 then
    residents.get_resident_entries(storage)
  end
  return delivered
end

-- Use item action: Dual-mode Warp Fulton Extractor
-- * Hostile NPCs must first be sedated/sleeping (use the Sky Island Tranquilizer Pistol!), then conditioned as maids (keep original body+mutations OR astral remodel).
-- * Friendly/Neutral NPCs can be directly transferred with their original body+mutations intact, OR astral remodeled.
function residents.use_fulton_extractor(who, item, pos, storage)
  local player = gapi.get_avatar()
  if not player or not storage then return 0 end
  ensure_state(storage)

  if not storage.home_location then
    gapi.add_msg(locale.gettext("You need to establish your Sky Island home first before deploying the Fulton extractor."))
    return 0
  end

  local ppos = player:get_pos_ms()
  if not ppos then return 0 end

  local candidates = {}
  if type(gapi.get_all_npcs) == "function" then
    for _, npc in ipairs(gapi.get_all_npcs()) do
      if npc and not is_skyisland_merchant(npc) then
        local dead = type(npc.is_dead) == "function" and npc:is_dead()
        local already_remodeled = (not storage.is_away_from_home)
          and (type(npc.get_value) == "function" and npc:get_value("skyisland_fulton_remodeled") == "yes")
        if not dead and not already_remodeled then
          local npos = type(npc.get_pos_ms) == "function" and npc:get_pos_ms() or nil
          if npos and npos.z == ppos.z then
            local dist = math.max(math.abs(npos.x - ppos.x), math.abs(npos.y - ppos.y))
            if dist <= FULTON_RANGE then
              table.insert(candidates, { npc = npc, dist = dist })
            end
          end
        end
      end
    end
  end

  if #candidates == 0 then
    if storage.is_away_from_home then
      gapi.add_msg(string.format(locale.gettext("No extractable NPCs found within %d tiles."), FULTON_RANGE))
    else
      gapi.add_msg(string.format(locale.gettext("No unremodeled NPCs found within %d tiles on the Sky Island."), FULTON_RANGE))
    end
    return 0
  end

  table.sort(candidates, function(a, b) return a.dist < b.dist end)

  local ui = UiList.new()
  ui:title(storage.is_away_from_home
    and locale.gettext("Warp Fulton Extractor — Select Surface Target")
    or locale.gettext("Warp Fulton Extractor — Astral Remodel Island NPC"))
  ui:text(storage.is_away_from_home
    and locale.gettext("Hostile targets must be tranquilized/asleep (Zzz) before Fulton extraction! Friendly or neutral targets can be transferred straight to the Sky Island with their original body and mutations intact.")
    or locale.gettext("Select a wasteland NPC on your island to immediately remodel them into a loyal Sky Island beauty (preserving their best skills, mutations, and trust)!"))

  for idx, c in ipairs(candidates) do
    local npc = c.npc
    local name = (type(npc.get_name) == "function" and npc:get_name()) or locale.gettext("Stranger")
    local badge = format_species_badges(npc)
    local badge_str = (badge ~= "") and (" " .. badge) or ""
    local is_hostile = type(npc.is_enemy) == "function" and npc:is_enemy()
    local is_sedated = is_npc_incapacitated(npc)
    local stance
    if type(npc.is_player_ally) == "function" and npc:is_player_ally() then
      stance = locale.gettext("Ally")
    elseif is_hostile then
      stance = is_sedated
        and locale.gettext("Hostile - SEDATED Zzz! [READY]")
        or locale.gettext("Hostile - AWAKE [Tranq First!]")
    else
      stance = is_sedated
        and locale.gettext("Neutral - Sleeping")
        or locale.gettext("Neutral / Friendly [Direct Transfer]")
    end
    ui:add(idx, string.format(locale.gettext("[%d tiles] %s%s (%s)"), c.dist, name, badge_str, stance))
  end
  ui:add(#candidates + 1, locale.gettext("Cancel"))

  local choice = ui:query()
  local picked = candidates[choice]
  if not picked then
    gapi.add_msg(locale.gettext("Fulton extraction cancelled."))
    return 0
  end

  local target = picked.npc
  local old_name = (type(target.get_name) == "function" and target:get_name()) or locale.gettext("Stranger")
  local is_hostile = type(target.is_enemy) == "function" and target:is_enemy()
  local is_sedated = is_npc_incapacitated(target)

  -- MGS5 rule: awake hostile targets actively resist Fulton lock-on until tranquilized!
  if storage.is_away_from_home and is_hostile and not is_sedated then
    gapi.add_msg(string.format(
      locale.gettext("[Fulton Blocked] %s is hostile and actively resisting! Knock them out with the Warp Tranquilizer Pistol (Zzz) first!"),
      old_name
    ))
    return 0
  end

  local sp_list = detect_npc_species_list(target)
  local primary_sp = (#sp_list > 0) and sp_list[1].id or ""
  local captive = {
    old_name = old_name,
    male = (target.male == true),
    skills = snapshot_npc_skills(target),
    mutations = snapshot_npc_mutations(target),
    worn_items = snapshot_npc_worn(target),
    species_tag = primary_sp,
    mode = "remodel_beauty",
  }

  -- On Sky Island home: immediate Astral Remodel in place (preserving mutations, skills, trust, role)
  if not storage.is_away_from_home then
    local old_rid = type(target.get_value) == "function" and target:get_value("skyisland_resident_id") or ""
    if old_rid ~= "" and storage.resident_profiles[old_rid] then
      captive.preserve_trust = storage.resident_profiles[old_rid].trust or 0
      captive.preserve_role = storage.resident_profiles[old_rid].role
      storage.resident_profiles[old_rid] = nil
    end
    extract_old_npc_to_sky(target)
    if spawn_remodeled_beauty(storage, captive, player) then
      residents.get_resident_entries(storage)
      return 1
    else
      gapi.add_msg(locale.gettext("Not enough open space nearby to complete Astral Remodeling! Queued for next arrival."))
      storage.fulton_captives = storage.fulton_captives or {}
      table.insert(storage.fulton_captives, captive)
      return 1
    end
  end

  -- Expedition surface: choose extraction protocol!
  local mode_ui = UiList.new()
  mode_ui:desc_enabled(true)
  local sp_info = format_species_harvest_summary(target)
  local sp_note = (sp_info ~= "")
    and ("\n" .. string.format(locale.gettext("Detected Mutation Specialty: %s"), sp_info))
    or ""

  if is_hostile then
    mode_ui:title(string.format(locale.gettext("Fulton Protocol — Sedated Hostile: %s"), old_name))
    mode_ui:text(locale.gettext("Target is fast asleep (Zzz) and defenseless! Choose how the sky veil will process this captive:") .. sp_note)
    mode_ui:add_w_desc(
      1,
      locale.gettext("[Maid Conditioning] Keep Original Body & Mutations -> Devoted Maid"),
      locale.gettext("Preserves their exact name, appearance, clothing, skills, and every mutation (ideal for Bee-Girls, Cow-Girls, Spider-Girls, Slime-Girls, and unique NPCs), while erasing hostility and conditioning them into a devoted Sky Island Maid!")
    )
    mode_ui:add_w_desc(
      2,
      locale.gettext("[Astral Remodeling] Remodel into Sky Island Beauty Maid (Inherits Skills & Mutations)"),
      locale.gettext("Reshapes a generic wasteland raider into a brand-new, loyal Sky Island beauty while still inheriting their best skills and any mutations they had!")
    )
    mode_ui:add(3, locale.gettext("Cancel"))
    local mc = mode_ui:query()
    if mc == 1 then
      captive.mode = "preserve_corrupt"
    elseif mc == 2 then
      captive.mode = "remodel_beauty"
    else
      gapi.add_msg(locale.gettext("Fulton extraction cancelled."))
      return 0
    end
  else
    mode_ui:title(string.format(locale.gettext("Fulton Protocol — Friendly/Neutral: %s"), old_name))
    mode_ui:text(locale.gettext("Choose how to bring this target up to your Sky Island sanctuary:") .. sp_note)
    mode_ui:add_w_desc(
      1,
      locale.gettext("[Direct Body Transfer] Keep Original Body, Gear, Skills & Mutations"),
      locale.gettext("Invites them directly to your Sky Island with their exact name, appearance, outfit, skills, and every mutation preserved—joining your island workstation and specialty harvest system!")
    )
    mode_ui:add_w_desc(
      2,
      locale.gettext("[Astral Remodeling] Remodel into Sky Island Beauty (Inherits Skills & Mutations)"),
      locale.gettext("Passes them through the Astral Remodeling veil to arrive as a Sky Island beauty while preserving their best skills and mutations.")
    )
    mode_ui:add(3, locale.gettext("Cancel"))
    local mc = mode_ui:query()
    if mc == 1 then
      captive.mode = "preserve_friendly"
    elseif mc == 2 then
      captive.mode = "remodel_beauty"
    else
      gapi.add_msg(locale.gettext("Fulton extraction cancelled."))
      return 0
    end
  end

  storage.fulton_captives = storage.fulton_captives or {}
  table.insert(storage.fulton_captives, captive)
  extract_old_npc_to_sky(target)

  if captive.mode == "preserve_corrupt" then
    gapi.add_msg(string.format(
      locale.gettext("WHOOSH! A crimson-violet Fulton balloon yanks the sedated %s into the clouds for Maid Conditioning! (Queued: %d)"),
      old_name, #storage.fulton_captives
    ))
  elseif captive.mode == "preserve_friendly" then
    gapi.add_msg(string.format(
      locale.gettext("WHOOSH! A gentle sky-blue warp balloon lifts %s safely toward your Sky Island sanctuary! (Queued: %d)"),
      old_name, #storage.fulton_captives
    ))
  else
    gapi.add_msg(string.format(
      locale.gettext("WHOOSH! A violet warp balloon unfurls and yanks %s skyward for Astral Remodeling! (Queued: %d)"),
      old_name, #storage.fulton_captives
    ))
  end
  return 1
end

-- ==================== TRANQUILIZER PISTOL HOOK ====================
local function is_wielding_tranq_pistol(char)
  if not char or type(char.wielded_items) ~= "function" then return false end
  local ok, items = pcall(function() return char:wielded_items() end)
  if not ok or type(items) ~= "table" then return false end
  for _, it in ipairs(items) do
    if get_item_type_str(it) == "skyisland_tranq_pistol" then
      return true
    end
  end
  return false
end

function residents.on_creature_attacked_by_character(params, storage)
  if not params or not params.char or not params.target then return nil end
  if params.success == false then return nil end
  if not is_wielding_tranq_pistol(params.char) then return nil end

  local target = params.target
  local is_npc = type(target.is_npc) == "function" and target:is_npc()
  if not is_npc then
    -- Still apply mild drowsiness to monsters hit by tranquilizer darts
    if type(target.add_effect) == "function" then
      pcall(function()
        target:add_effect(EffectTypeId.new("skyisland_tranq_buildup"), TimeDuration.from_minutes(2))
      end)
    end
    return nil
  end

  local npc = target:as_npc()
  if not npc or (type(npc.is_dead) == "function" and npc:is_dead()) then return nil end

  local name = (type(npc.get_name) == "function" and npc:get_name()) or locale.gettext("Target")
  local buildup_id = EffectTypeId.new("skyisland_tranq_buildup")
  local sedated_id = EffectTypeId.new("skyisland_sedated")

  -- Keep tranquilizer darts strictly non-lethal by gently mending minor dart sting
  if type(npc.healall) == "function" then
    pcall(function() npc:healall(2) end)
  end

  -- Check close-range precision shot (<= 4 tiles) or already drowsy (2nd dart knock-out!)
  local dist = 99
  if type(params.char.get_pos_ms) == "function" and type(npc.get_pos_ms) == "function" then
    local p1 = params.char:get_pos_ms()
    local p2 = npc:get_pos_ms()
    if p1 and p2 then
      dist = math.max(math.abs(p1.x - p2.x), math.abs(p1.y - p2.y))
    end
  end

  local already_buildup = type(npc.has_effect) == "function" and npc:has_effect(buildup_id)
  if already_buildup or dist <= 4 then
    if type(npc.remove_effect) == "function" then
      pcall(function() npc:remove_effect(buildup_id) end)
    end
    if type(npc.add_effect) == "function" then
      pcall(function() npc:add_effect(sedated_id, TimeDuration.from_minutes(30)) end)
    end
    if type(npc.fall_asleep) == "function" then
      pcall(function() npc:fall_asleep(TimeDuration.from_minutes(30)) end)
    end
    gapi.add_msg(string.format(
      locale.gettext("[Tranquilizer] %s sways dizzily and collapses into a deep sleep! (Zzz… Ready for Fulton extraction!)"),
      name
    ))
  else
    if type(npc.add_effect) == "function" then
      pcall(function() npc:add_effect(buildup_id, TimeDuration.from_minutes(5)) end)
    end
    gapi.add_msg(string.format(
      locale.gettext("[Tranquilizer] A warp dart hits %s! Their eyelids grow heavy and steps stumble… (Sedation 1/2 — 1 more dart to knock out!)"),
      name
    ))
  end

  return nil
end

-- ==================== WILD MONSTER-GIRL LANDMARK SPAWNER ====================
local LANDMARK_SPAWNERS = {
  {
    species = "bee",
    patterns = { "hive", "beehive" },
    template_id = "skyisland_wild_bee_girl",
    optional_mg_traits = {},
  },
  {
    species = "cow",
    patterns = { "farm_dairy", "dairy_farm" },
    template_id = "skyisland_wild_cow_girl",
    optional_mg_traits = { "THRESH_COWGIRL" },
  },
  {
    species = "spider",
    patterns = { "spider_pit" },
    template_id = "skyisland_wild_spider_girl",
    optional_mg_traits = { "THRESH_SPIDERGIRL" },
  },
  {
    species = "slime",
    patterns = { "slimepit" },
    template_id = "skyisland_wild_slime_girl",
    optional_mg_traits = { "THRESH_SLIMEGIRL" },
  },
}

local function find_safe_omt_tile(mg_map)
  if not mg_map or type(mg_map.get_ter_at) ~= "function" then
    return PointOmtMs.new(12, 12)
  end
  for r = 0, 9 do
    for dx = -r, r do
      for dy = -r, r do
        if math.abs(dx) == r or math.abs(dy) == r then
          local x = 12 + dx
          local y = 12 + dy
          if x >= 2 and x <= 21 and y >= 2 and y <= 21 then
            local pt = PointOmtMs.new(x, y)
            local ok_t, tid = pcall(function() return mg_map:get_ter_at(pt) end)
            if ok_t and tid then
              local ok_o, tobj = pcall(function() return tid:obj() end)
              if ok_o and tobj and tobj:get_movecost() > 0
                and (not tobj:has_flag("DEEP_WATER"))
                and (not tobj:has_flag("NO_FLOOR")) then
                local ok_f, fid = pcall(function() return mg_map:get_furn_at(pt) end)
                local fobj = ok_f and fid and fid:obj() or nil
                if not fobj or fobj:get_movecost() >= 0 then
                  return pt
                end
              end
            end
          end
        end
      end
    end
  end
  return PointOmtMs.new(12, 12)
end

function residents.on_mapgen_postprocess(params, storage)
  if not params or not params.map or not params.omt or not storage then return nil end
  if not storage.is_away_from_home then return nil end
  if not overmapbuffer or type(overmapbuffer.ter) ~= "function" then return nil end

  local ok_ter, oter = pcall(function() return overmapbuffer.ter(params.omt) end)
  if not ok_ter or not oter then return nil end
  local ok_s, oter_str = pcall(function() return oter:str() end)
  if not ok_s or type(oter_str) ~= "string" or oter_str == "" then return nil end
  local lower_id = oter_str:lower()

  local matched_rule = nil
  for _, rule in ipairs(LANDMARK_SPAWNERS) do
    for _, pat in ipairs(rule.patterns) do
      if lower_id:find(pat, 1, true) then
        matched_rule = rule
        break
      end
    end
    if matched_rule then break end
  end
  if not matched_rule then return nil end

  -- Limit to 1 rare monster-girl spawn per species per raid dimension to prevent OMT-cluster flooding
  local dim_key = tostring(storage.current_raid_dimension_id or storage.raid_dimension_serial or "expedition")
  storage.wild_monstergirl_spawned = storage.wild_monstergirl_spawned or {}
  storage.wild_monstergirl_spawned[dim_key] = storage.wild_monstergirl_spawned[dim_key] or {}
  if storage.wild_monstergirl_spawned[dim_key][matched_rule.species] then
    return nil
  end

  if type(params.map.place_npc) ~= "function" then return nil end
  local pt = find_safe_omt_tile(params.map)
  local ok_p, spawned = pcall(function() return params.map:place_npc(pt, matched_rule.template_id) end)
  if ok_p and spawned then
    storage.wild_monstergirl_spawned[dim_key][matched_rule.species] = true
    if type(spawned.set_value) == "function" then
      pcall(function() spawned:set_value("skyisland_species_tag", matched_rule.species) end)
    end
    -- Soft-compat: automatically grant Monster Girls Mutations mod thresholds if loaded!
    for _, mg_trait in ipairs(matched_rule.optional_mg_traits) do
      apply_mutation_safe(spawned, mg_trait)
    end
    util.debug_log(string.format(
      "Spawned rare %s monster-girl (%s) at landmark OMT %s",
      matched_rule.species, matched_rule.template_id, oter_str
    ))
  end

  return nil
end

return residents
