-- Sky Islands BN Port - Island Construction Engine & Menu
-- Non-destructive Lua blueprint carver supporting both Pocket Dimension (z=0/-1)
-- and Legacy Overworld (z=10/9) Sky Islands across the full 3x3 OMT sanctuary.

local construction = {}
local blueprints = require("island_blueprints")
local island_env = require("island_environment")
local merchants = require("merchants")
local util = require("util")

-- Material token / shard costs
local COSTS = {
  basement = 50,
  bigroom = { 75, 100, 150, 200 },
  skylight = { 40, 60, 80, 100 },
  wing = { 80, 100, 125, 150 },
  wing_sides = 120,
  greenhouse = { 80, 100, 125, 150 },
  pond = 60,
  env_climate = { tokens = 100, shards = 4 },
  env_weather = { tokens = 80, shards = 3 },
  env_rad = { tokens = 100, shards = 5 },
}

-- Resolve the center surface OMT of the Sky Island (z=0 in Pocket Dimension, z=10 in legacy)
local function resolve_home_omt(storage, player)
  if storage.home_omt and storage.home_omt.x and storage.home_omt.y and storage.home_omt.z then
    return { x = storage.home_omt.x, y = storage.home_omt.y, z = storage.home_omt.z }
  end
  if storage.home_location and storage.home_location.x and storage.home_location.y and storage.home_location.z then
    local abs_ms = TripointAbsMs.new(storage.home_location.x, storage.home_location.y, storage.home_location.z)
    local omt = abs_ms:to_omt()
    return { x = omt.x, y = omt.y, z = omt.z }
  end
  local game_map = gapi.get_map()
  if game_map and player then
    local abs_ms = game_map:bub_to_abs(player:get_pos_ms())
    local omt = abs_ms:to_omt()
    -- If standing in the basement, shift z up to surface level
    local z = omt.z
    if z == -1 or z == 9 then
      z = z + 1
    end
    return { x = omt.x, y = omt.y, z = z }
  end
  return nil
end

-- Pick a terrain ID string from a palette entry (string or weighted list)
local function resolve_palette_terrain(entry)
  if type(entry) == "string" then
    return entry
  end
  if type(entry) == "table" then
    local total = 0
    for _, pair in ipairs(entry) do
      total = total + (pair[2] or 1)
    end
    local roll = gapi.rng(1, math.max(1, total))
    local acc = 0
    for _, pair in ipairs(entry) do
      acc = acc + (pair[2] or 1)
      if roll <= acc then
        return pair[1]
      end
    end
    return entry[1] and entry[1][1] or nil
  end
  return nil
end

-- Set a single tile relative to the Sky Island center OMT
local function set_island_tile(home_omt, dx_omt, dy_omt, dz, local_x, local_y, terrain_id)
  local game_map = gapi.get_map()
  if not game_map or not home_omt then return false end

  local ter_str = TerId.new(terrain_id)
  if not ter_str or not ter_str:is_valid() then
    gdebug.log_error("Sky Island construction: invalid terrain ID: " .. tostring(terrain_id))
    return false
  end
  local ter_int = ter_str:int_id()

  local target_omt = TripointAbsOmt.new(home_omt.x + dx_omt, home_omt.y + dy_omt, home_omt.z + dz)
  local abs_ms = target_omt:project_combine(PointOmtMs.new(local_x, local_y))
  local bub_pos = game_map:abs_to_bub(abs_ms)

  if game_map:is_out_of_bounds(bub_pos) then
    return false
  end
  return game_map:set_ter_at(bub_pos, ter_int)
end

-- Carve a 24x24 blueprint non-destructively onto an island OMT
local function carve_blueprint(home_omt, dx_omt, dy_omt, dz, bp_key, palette)
  local rows = blueprints.MAPS[bp_key]
  if not rows then
    gdebug.log_error("Sky Island construction: unknown blueprint: " .. tostring(bp_key))
    return false
  end

  local game_map = gapi.get_map()
  if not game_map then return false end

  local target_omt = TripointAbsOmt.new(home_omt.x + dx_omt, home_omt.y + dy_omt, home_omt.z + dz)
  local ter_cache = {}
  local carved = 0
  local oob = 0

  for y = 0, 23 do
    local row = rows[y + 1]
    for x = 0, 23 do
      local ch = row:sub(x + 1, x + 1)
      local entry = palette[ch]
      if entry then
        local ter_name = resolve_palette_terrain(entry)
        if ter_name then
          local ter_int = ter_cache[ter_name]
          if not ter_int then
            local tid = TerId.new(ter_name)
            if tid and tid:is_valid() then
              ter_int = tid:int_id()
              ter_cache[ter_name] = ter_int
            end
          end
          if ter_int then
            local abs_ms = target_omt:project_combine(PointOmtMs.new(x, y))
            local bub_pos = game_map:abs_to_bub(abs_ms)
            if game_map:is_out_of_bounds(bub_pos) then
              oob = oob + 1
            else
              if game_map:set_ter_at(bub_pos, ter_int) then
                carved = carved + 1
              end
            end
          end
        end
      end
    end
  end

  util.debug_log(string.format(
    "Carved blueprint '%s' at OMT offset (%d,%d,%d): %d tiles set, %d OOB",
    bp_key, dx_omt, dy_omt, dz, carved, oob
  ))
  return carved > 0
end

-- Guarantee doorways between center basement and any built wings/greenhouse remain open
-- even if the player builds Expansion 4 (solid perimeter walls) after building wings.
local function ensure_wing_connections(storage, home_omt)
  if not home_omt then return end
  if (storage.skyisland_build_north or 0) >= 1 then
    set_island_tile(home_omt, 0, 0, -1, 12, 0, "t_door_metal_c")
  end
  if (storage.skyisland_build_east or 0) >= 1 then
    set_island_tile(home_omt, 0, 0, -1, 23, 8, "t_door_metal_c")
  end
  if (storage.skyisland_build_west or 0) >= 1 then
    set_island_tile(home_omt, 0, 0, -1, 0, 8, "t_door_metal_c")
  end
  if (storage.skyisland_build_greenhouse or 0) >= 1 then
    set_island_tile(home_omt, 0, 0, -1, 12, 23, "t_door_metal_c")
  end
end

-- Helper: Count items by ID in player inventory
local function count_items(player, item_id)
  local total = 0
  for _, item in ipairs(player:all_items(false)) do
    if item:get_type():str() == item_id then
      total = total + (item:is_stackable() and item.charges or 1)
    end
  end
  return total
end

-- Helper: Remove items by ID from player inventory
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

local function pay_tokens_and_shards(player, token_cost, shard_cost)
  token_cost = token_cost or 0
  shard_cost = shard_cost or 0
  local have_tokens = count_items(player, "skyisland_material_token")
  local have_shards = count_items(player, "skyisland_warp_shard")
  if have_tokens < token_cost then
    gapi.add_msg(string.format(locale.gettext("You need %d material tokens for this construction."), token_cost))
    return false
  end
  if have_shards < shard_cost then
    gapi.add_msg(string.format(locale.gettext("You need %d warp shards for this facility."), shard_cost))
    return false
  end
  if token_cost > 0 then remove_items(player, "skyisland_material_token", token_cost) end
  if shard_cost > 0 then remove_items(player, "skyisland_warp_shard", shard_cost) end
  return true
end

-- Helper to migrate legacy bigroom booleans into numeric tier 0..4
local function get_main_hall_level(storage)
  if storage.skyisland_build_bigroom4 then return 4 end
  if storage.skyisland_build_bigroom3 then return 3 end
  if storage.skyisland_build_bigroom2 then return 2 end
  if storage.skyisland_build_bigroom1 then return 1 end
  return 0
end

-- Submenu 1: Core Basement, Central Hall (1-4), and Dome Skylights (1-4)
local function show_core_menu(player, storage, home_omt)
  while true do
    local has_base = storage.skyisland_build_base == true
    local hall_lvl = get_main_hall_level(storage)
    local sky_lvl = storage.skyisland_build_skylight or (hall_lvl >= 1 and 1 or 0)

    local ui = UiList.new()
    ui:title(locale.gettext("Core Bunker & Central Skylight"))

    local actions = {}
    local idx = 1

    if not has_base then
      ui:add(idx, string.format(locale.gettext("Build Basement Entrance (%d Material Tokens)"), COSTS.basement))
      actions[idx] = "base"
    else
      ui:add(idx, locale.gettext("Basement Entrance [Built]"))
    end
    idx = idx + 1

    if has_base then
      if hall_lvl < 4 then
        local next_lvl = hall_lvl + 1
        ui:add(idx, string.format(locale.gettext("Expand Central Hall to Tier %d (%d Material Tokens)"), next_lvl, COSTS.bigroom[next_lvl]))
        actions[idx] = "hall"
      else
        ui:add(idx, locale.gettext("Central Hall [MAX - Tier 4]"))
      end
      idx = idx + 1

      if hall_lvl >= 1 then
        if sky_lvl < 4 then
          local next_sky = sky_lvl + 1
          ui:add(idx, string.format(locale.gettext("Expand Central Skylight to Tier %d (%d Material Tokens)"), next_sky, COSTS.skylight[next_sky]))
          actions[idx] = "skylight"
        else
          ui:add(idx, locale.gettext("Central Dome Skylight [MAX - Tier 4]"))
        end
        idx = idx + 1
      end
    end

    ui:add(idx, locale.gettext("Back"))
    local choice = ui:query()
    local act = actions[choice]

    if not act then
      if choice == idx or choice < 0 then return end
    elseif act == "base" then
      if pay_tokens_and_shards(player, COSTS.basement, 0) then
        set_island_tile(home_omt, 0, 0, 0, 12, 21, "t_stairs_down")
        carve_blueprint(home_omt, 0, 0, -1, "base1", blueprints.BUNKER_PALETTE)
        storage.skyisland_build_base = true
        gapi.add_msg(locale.gettext("A basement entrance has been carved into the island's depths!"))
      end
    elseif act == "hall" then
      local next_lvl = hall_lvl + 1
      if pay_tokens_and_shards(player, COSTS.bigroom[next_lvl], 0) then
        carve_blueprint(home_omt, 0, 0, -1, "a" .. tostring(next_lvl), blueprints.BUNKER_PALETTE)
        storage["skyisland_build_bigroom" .. tostring(next_lvl)] = true
        if next_lvl == 1 and (storage.skyisland_build_skylight or 0) < 1 then
          carve_blueprint(home_omt, 0, 0, 0, "skylight1", blueprints.SKYLIGHT_PALETTE)
          storage.skyisland_build_skylight = 1
        end
        ensure_wing_connections(storage, home_omt)
        gapi.add_msg(string.format(locale.gettext("Central Hall expanded to Tier %d!"), next_lvl))
      end
    elseif act == "skylight" then
      local next_sky = sky_lvl + 1
      if pay_tokens_and_shards(player, COSTS.skylight[next_sky], 0) then
        carve_blueprint(home_omt, 0, 0, 0, "skylight" .. tostring(next_sky), blueprints.SKYLIGHT_PALETTE)
        storage.skyisland_build_skylight = next_sky
        gapi.add_msg(string.format(locale.gettext("Central Skylight expanded to Tier %d! Natural light pours into the hall."), next_sky))
      end
    end
  end
end

-- Submenu 2: North / East / West Wings (Tier 1-4 + Side Galleries each)
local function show_wings_menu(player, storage, home_omt)
  local wings = {
    { key = "north", label = locale.gettext("North Hall (Panoramic Glass)"), prefix = "n", dx = 0, dy = -1 },
    { key = "east",  label = locale.gettext("East Hall"),                    prefix = "e", dx = 1, dy = 0 },
    { key = "west",  label = locale.gettext("West Hall"),                    prefix = "w", dx = -1, dy = 0 },
  }

  while true do
    local hall_lvl = get_main_hall_level(storage)
    local ui = UiList.new()
    ui:title(locale.gettext("North / East / West Wing Expansions"))
    if hall_lvl < 1 then
      ui:text(locale.gettext("Build Central Hall Tier 1 first to connect the side wings."))
    end

    local actions = {}
    local idx = 1

    for _, w in ipairs(wings) do
      local lvl = storage["skyisland_build_" .. w.key] or 0
      local has_sides = storage["skyisland_build_" .. w.key .. "_sides"] == true

      if hall_lvl < 1 then
        ui:add(idx, string.format(locale.gettext("%s [Requires Central Hall Tier 1]"), w.label))
      elseif lvl < 4 then
        local next_lvl = lvl + 1
        ui:add(idx, string.format(
          locale.gettext("Expand %s to Tier %d (%d Material Tokens)"),
          w.label, next_lvl, COSTS.wing[next_lvl]
        ))
        actions[idx] = { kind = "wing", wing = w, next_lvl = next_lvl }
      else
        ui:add(idx, string.format(locale.gettext("%s [MAX - Tier 4]"), w.label))
      end
      idx = idx + 1

      if lvl >= 1 then
        if not has_sides then
          ui:add(idx, string.format(
            locale.gettext("  Build %s Side Galleries (%d Material Tokens)"),
            w.label, COSTS.wing_sides
          ))
          actions[idx] = { kind = "sides", wing = w }
        else
          ui:add(idx, string.format(locale.gettext("  %s Side Galleries [Built]"), w.label))
        end
        idx = idx + 1
      end
    end

    ui:add(idx, locale.gettext("Back"))
    local choice = ui:query()
    local act = actions[choice]

    if not act then
      if choice == idx or choice < 0 then return end
    elseif act.kind == "wing" then
      local w = act.wing
      local nl = act.next_lvl
      if pay_tokens_and_shards(player, COSTS.wing[nl], 0) then
        carve_blueprint(home_omt, w.dx, w.dy, -1, w.prefix .. tostring(nl), blueprints.BUNKER_PALETTE)
        storage["skyisland_build_" .. w.key] = nl
        ensure_wing_connections(storage, home_omt)
        gapi.add_msg(string.format(locale.gettext("%s expanded to Tier %d!"), w.label, nl))
      end
    elseif act.kind == "sides" then
      local w = act.wing
      if pay_tokens_and_shards(player, COSTS.wing_sides, 0) then
        carve_blueprint(home_omt, w.dx, w.dy, -1, w.prefix .. "_sides", blueprints.BUNKER_PALETTE)
        storage["skyisland_build_" .. w.key .. "_sides"] = true
        gapi.add_msg(string.format(locale.gettext("%s Side Galleries carved out!"), w.label))
      end
    end
  end
end

-- Submenu 3: South 4-Tier Greenhouse & Surface Natural Pond
local function show_greenhouse_landscape_menu(player, storage, home_omt)
  while true do
    local has_base = storage.skyisland_build_base == true
    local gh_lvl = storage.skyisland_build_greenhouse or 0
    local has_pond = storage.skyisland_build_pond == true

    local ui = UiList.new()
    ui:title(locale.gettext("South Greenhouse & Surface Landscape"))
    ui:text(locale.gettext("The South Greenhouse connects to the south wall of your basement entrance, with overhead glass skylights. Pair with Climate Control for year-round indoor farming!"))

    local actions = {}
    local idx = 1

    if not has_base then
      ui:add(idx, locale.gettext("South Greenhouse [Requires Basement Entrance]"))
    elseif gh_lvl < 4 then
      local next_gh = gh_lvl + 1
      local gh_descs = {
        locale.gettext("Tier 1 - Front Soil Beds (50 plots)"),
        locale.gettext("Tier 2 - Tilled Greenhouse & Front Skylights"),
        locale.gettext("Tier 3 - Rear Soil Beds (100 plots total)"),
        locale.gettext("Tier 4 - Full Tilled Greenhouse & Dual Skylights"),
      }
      ui:add(idx, string.format(
        locale.gettext("Build South Greenhouse: %s (%d Material Tokens)"),
        gh_descs[next_gh], COSTS.greenhouse[next_gh]
      ))
      actions[idx] = "greenhouse"
    else
      ui:add(idx, locale.gettext("South Greenhouse [MAX - 100 Plots & Dual Skylights]"))
    end
    idx = idx + 1

    if not has_pond then
      ui:add(idx, string.format(locale.gettext("Create Natural Surface Pond (SE Lawn) (%d Material Tokens)"), COSTS.pond))
      actions[idx] = "pond"
    else
      ui:add(idx, locale.gettext("Natural Surface Pond [Built]"))
    end
    idx = idx + 1

    ui:add(idx, locale.gettext("Back"))
    local choice = ui:query()
    local act = actions[choice]

    if not act then
      if choice == idx or choice < 0 then return end
    elseif act == "greenhouse" then
      local next_gh = gh_lvl + 1
      if pay_tokens_and_shards(player, COSTS.greenhouse[next_gh], 0) then
        carve_blueprint(home_omt, 0, 1, -1, "s" .. tostring(next_gh), blueprints.BUNKER_PALETTE)
        if next_gh == 2 then
          carve_blueprint(home_omt, 0, 1, 0, "greenhouse_skylight1", blueprints.SKYLIGHT_PALETTE)
        elseif next_gh == 4 then
          carve_blueprint(home_omt, 0, 1, 0, "greenhouse_skylight2", blueprints.SKYLIGHT_PALETTE)
        end
        storage.skyisland_build_greenhouse = next_gh
        ensure_wing_connections(storage, home_omt)
        gapi.add_msg(string.format(locale.gettext("South Greenhouse upgraded to Tier %d!"), next_gh))
      end
    elseif act == "pond" then
      if pay_tokens_and_shards(player, COSTS.pond, 0) then
        carve_blueprint(home_omt, 1, 1, 0, "pond", blueprints.POND_PALETTE)
        storage.skyisland_build_pond = true
        gapi.add_msg(locale.gettext("A serene natural pond shimmers into existence on the southeast lawn!"))
      end
    end
  end
end

-- Submenu 4: Sanctuary Environmental Facilities
local function show_environment_menu(player, storage)
  while true do
    local has_climate = storage.skyisland_env_climate == true
    local has_weather = storage.skyisland_env_weather == true
    local has_rad = storage.skyisland_env_rad == true

    local ui = UiList.new()
    ui:title(locale.gettext("Sanctuary Environmental Facilities"))
    ui:text(locale.gettext("Permanent sanctuary upgrades that automatically activate whenever you are home on the Sky Island."))

    local actions = {}
    local idx = 1

    if not has_climate then
      ui:add(idx, string.format(
        locale.gettext("Install Climate Control Core - 22C Year-Round (%d Tokens + %d Shards)"),
        COSTS.env_climate.tokens, COSTS.env_climate.shards
      ))
      actions[idx] = "climate"
    else
      ui:add(idx, locale.gettext("Climate Control Core (22C Bunker & Greenhouse) [Active]"))
    end
    idx = idx + 1

    if not has_weather then
      ui:add(idx, string.format(
        locale.gettext("Install Weather Shield - Sun/Rain/Wind Auras (%d Tokens + %d Shards)"),
        COSTS.env_weather.tokens, COSTS.env_weather.shards
      ))
      actions[idx] = "weather"
    else
      ui:add(idx, locale.gettext("Weather Shield (Sunblock & Windblock Auras) [Active]"))
    end
    idx = idx + 1

    if not has_rad then
      ui:add(idx, string.format(
        locale.gettext("Install Radiation Scrubber - Auto-Purge Rad (%d Tokens + %d Shards)"),
        COSTS.env_rad.tokens, COSTS.env_rad.shards
      ))
      actions[idx] = "rad"
    else
      ui:add(idx, locale.gettext("Radiation Scrubber (Auto-Purge on Island) [Active]"))
    end
    idx = idx + 1

    ui:add(idx, locale.gettext("Back"))
    local choice = ui:query()
    local act = actions[choice]

    if not act then
      if choice == idx or choice < 0 then return end
    elseif act == "climate" then
      if pay_tokens_and_shards(player, COSTS.env_climate.tokens, COSTS.env_climate.shards) then
        storage.skyisland_env_climate = true
        island_env.apply_climate_control(player, storage)
        gapi.add_msg(locale.gettext("Climate Control Core online! Your bunker and greenhouse will maintain a comfortable 22C year-round."))
      end
    elseif act == "weather" then
      if pay_tokens_and_shards(player, COSTS.env_weather.tokens, COSTS.env_weather.shards) then
        storage.skyisland_env_weather = true
        island_env.sync_weather_shield(player, storage)
        gapi.add_msg(locale.gettext("Weather Shield online! You are shielded from sun, rain, and wind while on your island."))
      end
    elseif act == "rad" then
      if pay_tokens_and_shards(player, COSTS.env_rad.tokens, COSTS.env_rad.shards) then
        storage.skyisland_env_rad = true
        island_env.apply_radiation_scrubber(player, storage)
        gapi.add_msg(locale.gettext("Radiation Scrubber online! Radiation will automatically be purged whenever you return home."))
      end
    end
  end
end

-- Main Island Construction Hub Menu (called from heart.lua)
function construction.show_menu(player, storage)
  if storage.is_away_from_home then
    gapi.add_msg(locale.gettext("You can only construct island expansions while at your Sky Island sanctuary."))
    return "main"
  end

  local home_omt = resolve_home_omt(storage, player)
  if not home_omt then
    gapi.add_msg(locale.gettext("ERROR: Could not determine Sky Island center coordinates."))
    return "main"
  end

  while true do
    local mat_tokens = count_items(player, "skyisland_material_token")
    local shards = count_items(player, "skyisland_warp_shard")

    local ui = UiList.new()
    ui:title(string.format(
      locale.gettext("Island Construction (Tokens: %d | Shards: %d)"),
      mat_tokens, shards
    ))
    ui:add(1, locale.gettext("Core Bunker & Central Skylight (Tiers 1-4)"))
    ui:add(2, locale.gettext("North / East / West Wings & Side Galleries"))
    ui:add(3, locale.gettext("South Greenhouse (Tiers 1-4) & Natural Pond"))
    ui:add(4, locale.gettext("Environmental Facilities (Climate / Weather / Rad)"))
    ui:add(5, locale.gettext("Merchant Stalls & Resident Specialists"))
    ui:add(6, locale.gettext("Back"))

    local choice = ui:query()
    if choice == 1 then
      show_core_menu(player, storage, home_omt)
    elseif choice == 2 then
      show_wings_menu(player, storage, home_omt)
    elseif choice == 3 then
      show_greenhouse_landscape_menu(player, storage, home_omt)
    elseif choice == 4 then
      show_environment_menu(player, storage)
    elseif choice == 5 then
      merchants.show_stall_construction_menu(player, storage, home_omt)
    else
      return "main"
    end
  end
end

return construction
