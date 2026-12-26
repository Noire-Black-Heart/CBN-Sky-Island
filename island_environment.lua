-- Sky Islands BN Port - Island Environmental Facilities
-- Handles Climate Control (22C bunker & greenhouse), Weather Shield (sunblock/windblock auras),
-- and Radiation Scrubber while the player is on the Sky Island.

local island_env = {}
local util = require("util")

local WEATHER_AURA_IDS = {
  skyisland_sunblock = true,
  skyisland_windblock = true,
}

-- Cached temperature argument value for Map:set_temperature (auto-probed between 72 F and 22 C).
local cached_temp_arg = nil

---@param item any
---@return boolean
function island_env.is_env_aura_item(item)
  if not item or type(item.get_type) ~= "function" then
    return false
  end
  return WEATHER_AURA_IDS[item:get_type():str()] == true
end

---@param game_map any
---@param probe_pos any
---@return integer
local function resolve_comfortable_temp_arg(game_map, probe_pos)
  if cached_temp_arg then
    return cached_temp_arg
  end
  if type(game_map.set_temperature) ~= "function" then
    return 72
  end
  -- Cataclysm C++ map::set_temperature traditionally expects Fahrenheit (72F ~= 22C).
  -- Probe once with 72 and verify via get_temperature_c so we never overheat if a build expects Celsius.
  game_map:set_temperature(probe_pos, 72)
  if type(game_map.get_temperature_c) == "function" then
    local read_c = game_map:get_temperature_c(probe_pos)
    if read_c and read_c > 45 then
      cached_temp_arg = 22
      game_map:set_temperature(probe_pos, 22)
      util.debug_log(string.format("Island climate probe: detected Celsius set_temperature (read %.1fC for 72 -> using 22)", read_c))
      return cached_temp_arg
    end
  end
  cached_temp_arg = 72
  util.debug_log("Island climate probe: detected Fahrenheit set_temperature (using 72F ~= 22C)")
  return cached_temp_arg
end

-- Keep the island bunker, greenhouse, and player at a comfortable ~22C while home.
function island_env.apply_climate_control(player, storage)
  if not storage or not storage.skyisland_env_climate then return end
  if storage.is_away_from_home then return end
  if not player then return end

  -- Keep player body temperature comfortable on the island
  if type(gapi.bodytemp_norm) == "function" and type(player.set_temp_btu) == "function" then
    player:set_temp_btu(gapi.bodytemp_norm())
  end

  local game_map = gapi.get_map()
  if not game_map or type(game_map.set_temperature) ~= "function" then
    return
  end

  local ppos = player:get_pos_ms()
  if not ppos then return end

  local temp_arg = resolve_comfortable_temp_arg(game_map, ppos)

  -- Temperature is stored per submap (12x12 tiles). Sample across the 3x3 island OMTs on both
  -- surface and basement z-levels (step 12) so the bunker and south greenhouse stay warm year-round.
  local z_levels = { ppos.z }
  if storage.home_omt and storage.home_omt.z then
    local sz = storage.home_omt.z
    z_levels = { sz, sz - 1 }
  else
    table.insert(z_levels, ppos.z - 1)
  end

  for _, z in ipairs(z_levels) do
    for dx = -36, 36, 12 do
      for dy = -36, 36, 12 do
        local pos = TripointBubMs.new(ppos.x + dx, ppos.y + dy, z)
        if not game_map:is_out_of_bounds(pos) then
          game_map:set_temperature(pos, temp_arg)
        end
      end
    end
  end
end

-- Remove radiation when standing on the Sky Island with Radiation Scrubber unlocked.
function island_env.apply_radiation_scrubber(player, storage)
  if not storage or not storage.skyisland_env_rad then return end
  if storage.is_away_from_home then return end
  if not player then return end

  if type(player.get_rad) == "function" and type(player.set_rad) == "function" then
    local rad = player:get_rad()
    if rad and rad > 0 then
      player:set_rad(0)
      gapi.add_msg(locale.gettext("The island's radiation scrubber purges all radiation from your body."))
      util.debug_log(string.format("Island radiation scrubber cleared %d rad", rad))
    end
  end
end

-- Equip sunblock & windblock auras when home and unlocked; remove when away or locked.
function island_env.sync_weather_shield(player, storage)
  if not player or not storage then return end
  local should_wear = (storage.skyisland_env_weather == true) and (not storage.is_away_from_home)

  -- Remove stray inventory copies first
  if type(player.all_items) == "function" and type(player.remove_item) == "function" then
    local stray = {}
    for _, item in ipairs(player:all_items(false)) do
      if island_env.is_env_aura_item(item) then
        local worn = type(player.is_wearing) == "function" and player:is_wearing(item)
        if not worn then
          table.insert(stray, item)
        end
      end
    end
    for _, item in ipairs(stray) do
      player:remove_item(item)
    end
  end

  if not should_wear then
    -- Strip worn weather shield auras when leaving the island (or while Weather Shield is locked)
    if type(player.get_worn_items) == "function" then
      local to_remove = {}
      for _, worn in ipairs(player:get_worn_items()) do
        if island_env.is_env_aura_item(worn) then
          table.insert(to_remove, worn)
        end
      end
      if #to_remove > 0 then
        if type(player.remove_worn) == "function" then
          for _, worn in ipairs(to_remove) do
            player:remove_worn(worn)
          end
        elseif type(player.remove_items_if) == "function" then
          player:remove_items_if({
            type = {
              ItypeId.new("skyisland_sunblock"),
              ItypeId.new("skyisland_windblock"),
            },
            worn = true,
          })
        elseif type(player.takeoff) == "function" then
          for _, worn in ipairs(to_remove) do
            player:takeoff(worn)
          end
        end
      end
    end
    return
  end

  -- Collect which weather auras are already worn
  local worn_ids = {}
  if type(player.get_worn_items) == "function" then
    for _, worn in ipairs(player:get_worn_items()) do
      local id = worn:get_type():str()
      if WEATHER_AURA_IDS[id] then
        worn_ids[id] = true
      end
    end
  end

  for aura_id in pairs(WEATHER_AURA_IDS) do
    if not worn_ids[aura_id] and type(gapi.create_item) == "function" then
      local aura = gapi.create_item(ItypeId.new(aura_id), 1)
      if aura then
        if type(player.wear_detached) == "function" then
          player:wear_detached(aura, false)
        elseif type(player.add_item) == "function" and type(player.wear) == "function" then
          player:add_item(aura)
          for _, item in ipairs(player:all_items(false)) do
            if item:get_type():str() == aura_id then
              player:wear(item, false)
              break
            end
          end
        end
        util.debug_log("Equipped island weather shield aura: " .. aura_id)
      end
    end
  end
end

-- Periodic 1-minute tick (called from warp_sickness global hook while home)
function island_env.on_home_minute_tick(storage)
  if not storage or storage.is_away_from_home then return end
  local player = gapi.get_avatar()
  if not player then return end

  island_env.apply_climate_control(player, storage)
  island_env.apply_radiation_scrubber(player, storage)
end

-- Sync all island environmental effects (on load, return home, depart, or facility unlock)
function island_env.sync_all(storage)
  local player = gapi.get_avatar()
  if not player or not storage then return end
  island_env.sync_weather_shield(player, storage)
  if not storage.is_away_from_home then
    island_env.apply_climate_control(player, storage)
    island_env.apply_radiation_scrubber(player, storage)
  end
end

return island_env
