-- Sky Islands BN Port - Resident Merchants & Extensible NPC Service Framework
-- Builds merchant stalls on the Sky Island, spawns 3 specialized merchants
-- (Munitions Dealer, Botanist & Decorator, BN Bionics Surgeon), and provides an
-- extensible service registry so custom NPC interactions can be plugged in cleanly.

local merchants = {}
local util = require("util")

-- Prevent re-entering custom menu when delegating to vanilla npc:talk_to_u()
local bypass_custom_menu = false

-- Extensible per-merchant service registry:
-- merchants.register_service(merchant_id_or_all, {
--   id = "unique_id",
--   label = function(npc, storage) return "..." end,
--   condition = function(player, npc, storage) return true end, -- optional
--   handler = function(player, npc, storage) ... end,
-- })
merchants.custom_services = {}

---@param target string Merchant key ("ammo"|"plant"|"bionic") or "all"
---@param def table
function merchants.register_service(target, def)
  if not target or not def or not def.id then return end
  merchants.custom_services[target] = merchants.custom_services[target] or {}
  for i, existing in ipairs(merchants.custom_services[target]) do
    if existing.id == def.id then
      merchants.custom_services[target][i] = def
      return
    end
  end
  table.insert(merchants.custom_services[target], def)
end

-- Compact 9x9 cozy merchant stall blueprint (carved on surface lawns)
local STALL_ROWS = {
  "#########",
  "#B..#..T#",
  "#...+.h.#",
  "#.......#",
  "#.ccccc.#",
  "#.......#",
  "#..t.h..#",
  "#.......#",
  "####+####",
}

local STALL_TER = {
  ["#"] = "t_wall_wood",
  ["+"] = "t_door_c",
  ["."] = "t_floor",
  ["B"] = "t_floor",
  ["T"] = "t_floor",
  ["t"] = "t_floor",
  ["h"] = "t_floor",
  ["c"] = "t_floor",
}

local STALL_FURN = {
  ["B"] = "f_bed",
  ["T"] = "f_table",
  ["t"] = "f_coffee_table",
  ["h"] = "f_chair",
  ["c"] = "f_counter",
}

local MERCHANT_DEFS = {
  ammo = {
    key = "ammo",
    npc_id = "skyisland_merchant_ammo",
    chat_topic = "TALK_SKYISLAND_AMMO_TRADER",
    name = locale.gettext("Carlos (Munitions Dealer)"),
    greeting = locale.gettext("Welcome to the armory stall! Trade Warp Shards or Material Tokens for fresh ammunition and ordnance."),
    stall_cost_tokens = 80,
    stall_cost_shards = 2,
    -- Placed on West Lawn (-1, 0), near the eastern edge close to island core
    omt_dx = -1,
    omt_dy = 0,
    origin_x = 12,
    origin_y = 8,
    catalog = {
      { item_id = "9mm",        qty = 50,  currency = "tokens", cost = 20, stock = 4, label = locale.gettext("9mm FMJ Ammo (x50)") },
      { item_id = "45_acp",     qty = 50,  currency = "tokens", cost = 25, stock = 4, label = locale.gettext(".45 ACP Ammo (x50)") },
      { item_id = "shot_00",    qty = 30,  currency = "tokens", cost = 25, stock = 4, label = locale.gettext("00 Buckshot Shells (x30)") },
      { item_id = "556",        qty = 50,  currency = "shards", cost = 2,  stock = 3, label = locale.gettext("5.56 NATO Ammo (x50)") },
      { item_id = "762_51",     qty = 40,  currency = "shards", cost = 3,  stock = 3, label = locale.gettext("7.62x51mm NATO Ammo (x40)") },
      { item_id = "308",        qty = 40,  currency = "shards", cost = 3,  stock = 3, label = locale.gettext(".308 Winchester Ammo (x40)") },
      { item_id = "gunpowder",  qty = 200, currency = "tokens", cost = 30, stock = 3, label = locale.gettext("Gunpowder (x200)") },
      { item_id = "grenade",    qty = 2,   currency = "shards", cost = 3,  stock = 2, label = locale.gettext("Frag Grenades (x2)") },
    },
  },
  plant = {
    key = "plant",
    npc_id = "skyisland_merchant_plant",
    chat_topic = "TALK_SKYISLAND_PLANT_TRADER",
    name = locale.gettext("Clover (Botanist & Decorator)"),
    greeting = locale.gettext("Fresh seeds, fertilizer, and lighting fixtures for your sanctuary island and greenhouse!"),
    stall_cost_tokens = 80,
    stall_cost_shards = 2,
    -- Placed on North Lawn (0, -1), south edge close to island core
    omt_dx = 0,
    omt_dy = -1,
    origin_x = 8,
    origin_y = 12,
    catalog = {
      { item_id = "seed_wheat",            qty = 10, currency = "tokens", cost = 10, stock = 5, label = locale.gettext("Wheat Seeds (x10)") },
      { item_id = "seed_corn",             qty = 10, currency = "tokens", cost = 10, stock = 5, label = locale.gettext("Corn Seeds (x10)") },
      { item_id = "seed_potato_raw",       qty = 10, currency = "tokens", cost = 10, stock = 5, label = locale.gettext("Seed Potatoes (x10)") },
      { item_id = "seed_tomato",           qty = 10, currency = "tokens", cost = 10, stock = 5, label = locale.gettext("Tomato Seeds (x10)") },
      { item_id = "seed_pumpkin",          qty = 10, currency = "tokens", cost = 10, stock = 5, label = locale.gettext("Pumpkin Seeds (x10)") },
      { item_id = "seed_carrot",           qty = 10, currency = "tokens", cost = 10, stock = 5, label = locale.gettext("Carrot Seeds (x10)") },
      { item_id = "seed_lettuce",          qty = 10, currency = "tokens", cost = 10, stock = 5, label = locale.gettext("Lettuce Seeds (x10)") },
      { item_id = "fertilizer_commercial", qty = 20, currency = "tokens", cost = 15, stock = 5, label = locale.gettext("Commercial Fertilizer (x20)") },
      { item_id = "hoe",                   qty = 1,  currency = "tokens", cost = 15, stock = 2, label = locale.gettext("Farming Hoe") },
      { item_id = "atomic_lamp",           qty = 1,  currency = "shards", cost = 3,  stock = 2, label = locale.gettext("Atomic Lamp") },
      { item_id = "solar_panel",           qty = 1,  currency = "shards", cost = 4,  stock = 2, label = locale.gettext("Solar Panel") },
      { item_id = "small_storage_battery", qty = 1,  currency = "shards", cost = 3,  stock = 2, label = locale.gettext("Small Storage Battery") },
    },
  },
  bionic = {
    key = "bionic",
    npc_id = "skyisland_merchant_bionic",
    chat_topic = "TALK_SKYISLAND_BIONIC_TRADER",
    name = locale.gettext("Dr. Viktor (Bionics Surgeon)"),
    greeting = locale.gettext("Genuine Cataclysm: Bright Nights bionics, power storage, and surgical supplies — all for Warp Shards!"),
    stall_cost_tokens = 120,
    stall_cost_shards = 4,
    -- Placed on East Lawn (+1, 0), west edge close to island core
    omt_dx = 1,
    omt_dy = 0,
    origin_x = 3,
    origin_y = 8,
    catalog = {
      { item_id = "anesthetic_kit",         qty = 1, currency = "shards", cost = 3,  stock = 3, label = locale.gettext("Anesthetic Kit") },
      { item_id = "1st_aid",                qty = 1, currency = "tokens", cost = 25, stock = 4, label = locale.gettext("First Aid Kit") },
      { item_id = "bio_power_storage",      qty = 1, currency = "shards", cost = 5,  stock = 3, label = locale.gettext("Power Storage CBM") },
      { item_id = "bio_power_storage_mkII", qty = 1, currency = "shards", cost = 12, stock = 2, label = locale.gettext("Power Storage Mk. II CBM") },
      { item_id = "bio_batteries",          qty = 1, currency = "shards", cost = 6,  stock = 2, label = locale.gettext("Battery System CBM") },
      { item_id = "bio_ups",                qty = 1, currency = "shards", cost = 8,  stock = 2, label = locale.gettext("Unified Power System CBM") },
      { item_id = "bio_flashlight",         qty = 1, currency = "shards", cost = 4,  stock = 2, label = locale.gettext("Cranial Flashlight CBM") },
      { item_id = "bio_sunglasses",         qty = 1, currency = "shards", cost = 5,  stock = 2, label = locale.gettext("Integrated Shades CBM") },
      { item_id = "bio_ears",               qty = 1, currency = "shards", cost = 5,  stock = 2, label = locale.gettext("Enhanced Hearing CBM") },
      { item_id = "bio_climate",            qty = 1, currency = "shards", cost = 10, stock = 1, label = locale.gettext("Climate Control CBM") },
      { item_id = "bio_purifier",           qty = 1, currency = "shards", cost = 10, stock = 1, label = locale.gettext("Air Filtration System CBM") },
      { item_id = "bio_armor_torso",        qty = 1, currency = "shards", cost = 14, stock = 1, label = locale.gettext("Alloy Plating - Torso CBM") },
      { item_id = "bio_nanobots",           qty = 1, currency = "shards", cost = 18, stock = 1, label = locale.gettext("Repair Nanobots CBM") },
      { item_id = "mutagen",                qty = 1, currency = "shards", cost = 6,  stock = 2, label = locale.gettext("Mutagen") },
      { item_id = "purifier",               qty = 1, currency = "shards", cost = 6,  stock = 2, label = locale.gettext("Purifier") },
    },
  },
}

local TOPIC_TO_KEY = {}
for key, def in pairs(MERCHANT_DEFS) do
  TOPIC_TO_KEY[def.chat_topic] = key
end

merchants.DEFS = MERCHANT_DEFS

-- Inventory helpers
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

-- Grant items cleanly for both stackable (ammo/seeds) and non-stackable (tools/CBMs/grenades)
local function grant_items(player, item_id, qty)
  local tid = ItypeId.new(item_id)
  if not tid then return false end
  qty = qty or 1
  if qty <= 0 then return true end
  local first = player:create_item(tid, -1)
  if not first then return false end
  if first:is_stackable() then
    if qty > 1 then
      -- Replace default stack size with exact requested quantity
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

local function get_current_day()
  if gapi and type(gapi.current_turn) == "function" then
    local ok, turn = pcall(gapi.current_turn)
    if ok and turn and type(turn.to_turn) == "function" then
      return math.floor(turn:to_turn() / 86400)
    end
  end
  return 0
end

local function get_stock_table(storage, mkey)
  storage.merchant_stocks = storage.merchant_stocks or {}
  storage.merchant_restock_day = storage.merchant_restock_day or {}

  local today = get_current_day()
  if storage.merchant_restock_day[mkey] ~= today or not storage.merchant_stocks[mkey] then
    storage.merchant_restock_day[mkey] = today
    storage.merchant_stocks[mkey] = {}
    for idx, entry in ipairs(MERCHANT_DEFS[mkey].catalog) do
      storage.merchant_stocks[mkey][idx] = entry.stock
    end
  end
  return storage.merchant_stocks[mkey]
end

-- Identify whether an NPC is one of our Sky Island resident merchants
function merchants.identify_merchant(npc)
  if not npc then return nil end
  if type(npc.get_value) == "function" then
    local tag = npc:get_value("skyisland_merchant_key")
    if tag and MERCHANT_DEFS[tag] then
      return tag
    end
  end
  if type(npc.get_first_topic) == "function" then
    local topic = npc:get_first_topic()
    if topic and TOPIC_TO_KEY[topic] then
      return TOPIC_TO_KEY[topic]
    end
  end
  return nil
end

-- Carve the merchant stall and spawn the merchant NPC behind the counter
function merchants.build_stall_and_spawn(home_omt, mkey, storage)
  local def = MERCHANT_DEFS[mkey]
  if not def or not home_omt then return false end
  local game_map = gapi.get_map()
  if not game_map then return false end

  local target_omt = TripointAbsOmt.new(home_omt.x + def.omt_dx, home_omt.y + def.omt_dy, home_omt.z)
  local furn_null = FurnId.new("f_null"):int_id()

  for r = 1, #STALL_ROWS do
    local row = STALL_ROWS[r]
    for c = 1, #row do
      local ch = row:sub(c, c)
      local lx = def.origin_x + c - 1
      local ly = def.origin_y + r - 1
      local abs_ms = target_omt:project_combine(PointOmtMs.new(lx, ly))
      local bub_pos = game_map:abs_to_bub(abs_ms)
      if not game_map:is_out_of_bounds(bub_pos) then
        local ter_name = STALL_TER[ch]
        if ter_name then
          local tid = TerId.new(ter_name)
          if tid and tid:is_valid() then
            game_map:set_ter_at(bub_pos, tid:int_id())
          end
        end
        local furn_name = STALL_FURN[ch]
        if furn_name then
          local fid = FurnId.new(furn_name)
          if fid and fid:is_valid() then
            game_map:set_furn_at(bub_pos, fid:int_id())
          end
        else
          game_map:set_furn_at(bub_pos, furn_null)
        end
      end
    end
  end

  storage["skyisland_merchant_built_" .. mkey] = true
  merchants.spawn_or_recall_merchant(home_omt, mkey, storage)
  return true
end

-- Spawn (or recall if missing) a built merchant behind their counter
function merchants.spawn_or_recall_merchant(home_omt, mkey, storage)
  local def = MERCHANT_DEFS[mkey]
  if not def or not home_omt then return false end
  local game_map = gapi.get_map()
  if not game_map then return false end

  local target_omt = TripointAbsOmt.new(home_omt.x + def.omt_dx, home_omt.y + def.omt_dy, home_omt.z)
  -- Behind the counter inside the stall (row 4, col 5 -> offset +4, +3)
  local abs_ms = target_omt:project_combine(PointOmtMs.new(def.origin_x + 4, def.origin_y + 3))
  local bub_pos = game_map:abs_to_bub(abs_ms)
  if game_map:is_out_of_bounds(bub_pos) then
    return false
  end

  -- Check if this merchant already exists on the map; if so, move them back to their stall
  if type(gapi.get_all_npcs) == "function" then
    for _, npc in ipairs(gapi.get_all_npcs()) do
      if merchants.identify_merchant(npc) == mkey then
        npc:set_pos_ms(bub_pos)
        gapi.add_msg(string.format(locale.gettext("%s returned to their stall."), def.name))
        return true
      end
    end
  end

  if type(game_map.place_npc) == "function" then
    local npc = game_map:place_npc(bub_pos, def.npc_id)
    if npc then
      if type(npc.set_value) == "function" then
        npc:set_value("skyisland_merchant_key", mkey)
      end
      gapi.add_msg(string.format(locale.gettext("%s has arrived at the Sky Island!"), def.name))
      util.debug_log("Spawned Sky Island merchant: " .. def.npc_id)
      return true
    end
  end
  return false
end

-- Browse and buy from a merchant's token/shard catalog
local function show_shop_catalog(player, mkey, storage)
  local def = MERCHANT_DEFS[mkey]
  while true do
    local stock = get_stock_table(storage, mkey)
    local tokens = count_items(player, "skyisland_material_token")
    local shards = count_items(player, "skyisland_warp_shard")

    local ui = UiList.new()
    ui:title(string.format(
      locale.gettext("%s — Shop (Tokens: %d | Shards: %d)"),
      def.name, tokens, shards
    ))
    ui:text(locale.gettext("Stock refreshes automatically every day. Select an item to purchase."))

    for idx, entry in ipairs(def.catalog) do
      local left = stock[idx] or 0
      local price_str = entry.currency == "shards"
        and string.format(locale.gettext("%d Shards"), entry.cost)
        or string.format(locale.gettext("%d Tokens"), entry.cost)
      if left > 0 then
        ui:add(idx, string.format(locale.gettext("%s — %s [Stock: %d]"), entry.label, price_str, left))
      else
        ui:add(idx, string.format(locale.gettext("%s — [SOLD OUT]"), entry.label))
      end
    end

    local restock_idx = #def.catalog + 1
    ui:add(restock_idx, locale.gettext("[Refresh Stock Now — 1 Warp Shard]"))
    local back_idx = restock_idx + 1
    ui:add(back_idx, locale.gettext("Back"))

    local choice = ui:query()
    if choice >= 1 and choice <= #def.catalog then
      local entry = def.catalog[choice]
      local left = stock[choice] or 0
      if left <= 0 then
        gapi.add_msg(locale.gettext("That item is currently sold out. Wait until tomorrow or refresh stock."))
      else
        local cur_item = entry.currency == "shards" and "skyisland_warp_shard" or "skyisland_material_token"
        local have = count_items(player, cur_item)
        if have < entry.cost then
          gapi.add_msg(locale.gettext("You don't have enough currency for that item."))
        else
          remove_items(player, cur_item, entry.cost)
          grant_items(player, entry.item_id, entry.qty)
          stock[choice] = left - 1
          gapi.add_msg(string.format(locale.gettext("Purchased: %s!"), entry.label))
        end
      end
    elseif choice == restock_idx then
      if count_items(player, "skyisland_warp_shard") < 1 then
        gapi.add_msg(locale.gettext("You need 1 warp shard to refresh stock immediately."))
      else
        remove_items(player, "skyisland_warp_shard", 1)
        for idx, entry in ipairs(def.catalog) do
          stock[idx] = entry.stock
        end
        gapi.add_msg(locale.gettext("The merchant unpacks a fresh crate of supplies!"))
      end
    else
      return
    end
  end
end

-- Gather all registered custom services for a given merchant
local function collect_services(mkey)
  local list = {}
  if merchants.custom_services[mkey] then
    for _, s in ipairs(merchants.custom_services[mkey]) do table.insert(list, s) end
  end
  if merchants.custom_services["all"] then
    for _, s in ipairs(merchants.custom_services["all"]) do table.insert(list, s) end
  end
  return list
end

-- Open the extensible merchant interaction hub
function merchants.open_merchant_hub(player, npc, mkey, storage)
  local def = MERCHANT_DEFS[mkey]
  if not def then return end

  while true do
    local services = collect_services(mkey)
    local ui = UiList.new()
    ui:title(def.name)
    ui:text(def.greeting)

    local idx = 1
    local SHOP_IDX = idx
    ui:add(SHOP_IDX, locale.gettext("Browse Sky Island Shop (Tokens & Shards)"))
    idx = idx + 1

    local service_map = {}
    for _, svc in ipairs(services) do
      local visible = true
      if type(svc.condition) == "function" then
        visible = svc.condition(player, npc, storage) == true
      end
      if visible then
        local label = type(svc.label) == "function" and svc.label(npc, storage) or tostring(svc.label)
        ui:add(idx, label)
        service_map[idx] = svc
        idx = idx + 1
      end
    end

    local TALK_IDX = idx
    ui:add(TALK_IDX, locale.gettext("Chat normally (Standard NPC dialogue)"))
    idx = idx + 1

    local CLOSE_IDX = idx
    ui:add(CLOSE_IDX, locale.gettext("Leave"))

    local choice = ui:query()
    if choice == SHOP_IDX then
      show_shop_catalog(player, mkey, storage)
    elseif service_map[choice] then
      local svc = service_map[choice]
      if type(svc.handler) == "function" then
        svc.handler(player, npc, storage)
      end
    elseif choice == TALK_IDX then
      if npc and type(npc.talk_to_u) == "function" then
        bypass_custom_menu = true
        pcall(function() npc:talk_to_u() end)
        bypass_custom_menu = false
      end
      return
    else
      return
    end
  end
end

-- Hook: intercept interaction with Sky Island resident merchants
function merchants.on_try_npc_interaction(params, storage)
  if bypass_custom_menu or not params or not params.npc then
    return true
  end
  local mkey = merchants.identify_merchant(params.npc)
  if not mkey then
    return true
  end
  local player = gapi.get_avatar()
  if not player then return true end
  merchants.open_merchant_hub(player, params.npc, mkey, storage)
  return false  -- Suppress vanilla dialog since we handled it (user can choose "Chat normally" inside)
end

-- Submenu for Heart / Construction: Build merchant stalls or recall merchants
function merchants.show_stall_construction_menu(player, storage, home_omt)
  local order = { "ammo", "plant", "bionic" }
  while true do
    local tokens = count_items(player, "skyisland_material_token")
    local shards = count_items(player, "skyisland_warp_shard")

    local ui = UiList.new()
    ui:title(string.format(
      locale.gettext("Merchant Stalls & Residents (Tokens: %d | Shards: %d)"),
      tokens, shards
    ))
    ui:text(locale.gettext("Construct permanent market stalls on your island lawns to invite resident specialists. Built merchants can also be recalled if they wander off."))

    local actions = {}
    local idx = 1
    for _, mkey in ipairs(order) do
      local def = MERCHANT_DEFS[mkey]
      local built = storage["skyisland_merchant_built_" .. mkey] == true
      if not built then
        ui:add(idx, string.format(
          locale.gettext("Build Stall & Invite %s (%d Tokens + %d Shards)"),
          def.name, def.stall_cost_tokens, def.stall_cost_shards
        ))
        actions[idx] = { kind = "build", key = mkey }
      else
        ui:add(idx, string.format(
          locale.gettext("Recall %s to Stall [Built]"),
          def.name
        ))
        actions[idx] = { kind = "recall", key = mkey }
      end
      idx = idx + 1
    end

    ui:add(idx, locale.gettext("Back"))
    local choice = ui:query()
    local act = actions[choice]
    if not act then
      return
    elseif act.kind == "build" then
      local def = MERCHANT_DEFS[act.key]
      if count_items(player, "skyisland_material_token") < def.stall_cost_tokens then
        gapi.add_msg(string.format(locale.gettext("You need %d material tokens to build this stall."), def.stall_cost_tokens))
      elseif count_items(player, "skyisland_warp_shard") < def.stall_cost_shards then
        gapi.add_msg(string.format(locale.gettext("You need %d warp shards to invite this merchant."), def.stall_cost_shards))
      else
        remove_items(player, "skyisland_material_token", def.stall_cost_tokens)
        remove_items(player, "skyisland_warp_shard", def.stall_cost_shards)
        merchants.build_stall_and_spawn(home_omt, act.key, storage)
      end
    elseif act.kind == "recall" then
      merchants.spawn_or_recall_merchant(home_omt, act.key, storage)
    end
  end
end

-- Register built-in signature services (serving also as examples for future custom NPC plugins)
merchants.register_service("ammo", {
  id = "ammo_mystery_crate",
  label = function() return locale.gettext("[Service] Buy Random Ammo Supply Crate (2 Warp Shards)") end,
  handler = function(player)
    if count_items(player, "skyisland_warp_shard") < 2 then
      gapi.add_msg(locale.gettext("You need 2 warp shards for an ammo supply crate."))
      return
    end
    remove_items(player, "skyisland_warp_shard", 2)
    local picks = {
      { id = "9mm", qty = 80 },
      { id = "556", qty = 60 },
      { id = "762_51", qty = 50 },
      { id = "shot_00", qty = 40 },
      { id = "grenade", qty = 3 },
    }
    local prize = picks[gapi.rng(1, #picks)]
    grant_items(player, prize.id, prize.qty)
    gapi.add_msg(locale.gettext("Carlos slides a heavy surplus crate across the counter!"))
  end,
})

merchants.register_service("plant", {
  id = "plant_seed_sampler",
  label = function() return locale.gettext("[Service] Buy Assorted Greenhouse Seed Pack (20 Material Tokens)") end,
  handler = function(player)
    if count_items(player, "skyisland_material_token") < 20 then
      gapi.add_msg(locale.gettext("You need 20 material tokens for an assorted seed pack."))
      return
    end
    remove_items(player, "skyisland_material_token", 20)
    local seeds = { "seed_wheat", "seed_corn", "seed_potato_raw", "seed_tomato", "seed_carrot" }
    for _, sid in ipairs(seeds) do
      grant_items(player, sid, 4)
    end
    gapi.add_msg(locale.gettext("Clover hands you a fragrant bundle of assorted greenhouse seeds!"))
  end,
})

merchants.register_service("bionic", {
  id = "bionic_field_triage",
  label = function() return locale.gettext("[Service] Rapid Trauma & Pain Patch-Up (2 Warp Shards)") end,
  handler = function(player)
    if count_items(player, "skyisland_warp_shard") < 2 then
      gapi.add_msg(locale.gettext("You need 2 warp shards for Dr. Viktor's rapid patch-up."))
      return
    end
    remove_items(player, "skyisland_warp_shard", 2)
    player:set_all_parts_hp_to_max()
    player:set_pain(0)
    gapi.add_msg(locale.gettext("Dr. Viktor administers a quick stimulant and dermal patch. Good as new!"))
  end,
})

return merchants
