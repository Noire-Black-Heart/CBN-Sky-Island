-- Sky Islands BN Port - Challenge Mode & Mutated Dimensions
-- Unlocks high-risk / high-reward expeditions (1.5x single modifier, 2.0x double modifiers)
-- with 6 mutated dimension modifiers: Endless Megacity, Scorching Heat, Bitter Cold,
-- Relentless Horde, Accelerated Warp, and Heavy Gravity.

local challenge = {}
local util = require("util")

local EFFECT_HEAT = EffectTypeId.new("skyisland_challenge_heat")
local EFFECT_COLD = EffectTypeId.new("skyisland_challenge_cold")
local EFFECT_SLOW = EffectTypeId.new("skyisland_challenge_slow")
local EFFECT_WARPCLOAK = EffectTypeId.new("skyisland_warpcloak")

local MODIFIERS = {
  {
    id = "megacity",
    name = locale.gettext("Endless Megacity"),
    short = locale.gettext("Megacity"),
    desc = locale.gettext("Generates an unending urban sprawl dimension packed with buildings and threats."),
    world_type = "skyisland_megacity",
  },
  {
    id = "heat",
    name = locale.gettext("Scorching Heat"),
    short = locale.gettext("Heat"),
    desc = locale.gettext("Blistering 48C heatwave under relentless sun. Bring cooling gear and plenty of water."),
    incompatible = { cold = true },
  },
  {
    id = "cold",
    name = locale.gettext("Bitter Cold"),
    short = locale.gettext("Cold"),
    desc = locale.gettext("Freezing -28C snowstorm. Warm clothing or heat sources are essential to survive."),
    incompatible = { heat = true },
  },
  {
    id = "horde",
    name = locale.gettext("Relentless Horde"),
    short = locale.gettext("Horde"),
    desc = locale.gettext("Hunting packs of zombies periodically spawn around your perimeter after warpcloak fades."),
  },
  {
    id = "fast_pulse",
    name = locale.gettext("Accelerated Warp"),
    short = locale.gettext("FastWarp"),
    desc = locale.gettext("Warp pulses strike 35% faster than normal, dramatically tightening your extraction clock."),
  },
  {
    id = "slow",
    name = locale.gettext("Heavy Gravity"),
    short = locale.gettext("Slow"),
    desc = locale.gettext("Crushing dimensional gravity reduces your speed by 25 for the entire expedition."),
  },
}

local MOD_BY_ID = {}
for _, m in ipairs(MODIFIERS) do
  MOD_BY_ID[m.id] = m
end

challenge.MODIFIERS = MODIFIERS

-- Cached temperature mode detection for Map:set_temperature (Fahrenheit vs Celsius)
local cached_uses_celsius = nil

local function detect_celsius_mode(game_map, probe_pos)
  if cached_uses_celsius ~= nil then
    return cached_uses_celsius
  end
  if type(game_map.set_temperature) ~= "function" or type(game_map.get_temperature_c) ~= "function" then
    cached_uses_celsius = false
    return false
  end
  local before = game_map:get_temperature_c(probe_pos)
  game_map:set_temperature(probe_pos, 72)
  local after = game_map:get_temperature_c(probe_pos)
  cached_uses_celsius = (after ~= nil and after > 45)
  if before then
    game_map:set_temperature(probe_pos, cached_uses_celsius and math.floor(before) or math.floor(before * 9 / 5 + 32))
  end
  return cached_uses_celsius
end

local function apply_ambient_temp_c(game_map, center_pos, target_c)
  if not game_map or not center_pos or type(game_map.set_temperature) ~= "function" then
    return
  end
  local uses_c = detect_celsius_mode(game_map, center_pos)
  local arg = uses_c and target_c or math.floor(target_c * 9 / 5 + 32)
  for dx = -36, 36, 12 do
    for dy = -36, 36, 12 do
      local pos = TripointBubMs.new(center_pos.x + dx, center_pos.y + dy, center_pos.z)
      if not game_map:is_out_of_bounds(pos) then
        game_map:set_temperature(pos, arg)
      end
    end
  end
end

---@param storage table
---@param mod_id string
---@return boolean
function challenge.has_modifier(storage, mod_id)
  if not storage or type(storage.active_challenge_modifiers) ~= "table" then
    return false
  end
  for _, id in ipairs(storage.active_challenge_modifiers) do
    if id == mod_id then
      return true
    end
  end
  return false
end

---@param storage table
---@return boolean
function challenge.is_active(storage)
  return storage ~= nil
    and type(storage.active_challenge_modifiers) == "table"
    and #storage.active_challenge_modifiers > 0
end

---@param storage table
---@return number
function challenge.get_reward_multiplier(storage)
  if not challenge.is_active(storage) then
    return 1.0
  end
  return storage.active_challenge_multiplier or 1.5
end

---@param storage table
---@return number
function challenge.get_pulse_speed_factor(storage)
  if challenge.has_modifier(storage, "fast_pulse") then
    return 0.65
  end
  return 1.0
end

---@param storage table
---@return string
function challenge.get_raid_world_type(storage)
  if challenge.has_modifier(storage, "megacity") then
    return "skyisland_megacity"
  end
  return "default"
end

-- Roll or select challenge modifiers right before creating a raid dimension.
function challenge.prepare_raid(storage)
  storage.active_challenge_modifiers = {}
  storage.active_challenge_multiplier = 1.0
  storage.challenge_horde_minutes = 0

  if not storage.challenge_mode_unlocked then
    return
  end

  local setting = storage.challenge_mode_setting or "off"
  if setting == "off" then
    return
  end

  if setting == "random" then
    local pick = MODIFIERS[gapi.rng(1, #MODIFIERS)]
    storage.active_challenge_modifiers = { pick.id }
    storage.active_challenge_multiplier = 1.5
  elseif setting == "double" then
    local first = MODIFIERS[gapi.rng(1, #MODIFIERS)]
    local pool = {}
    for _, m in ipairs(MODIFIERS) do
      if m.id ~= first.id and not (first.incompatible and first.incompatible[m.id]) then
        table.insert(pool, m)
      end
    end
    local second = pool[gapi.rng(1, #pool)]
    storage.active_challenge_modifiers = { first.id, second.id }
    storage.active_challenge_multiplier = 2.0
  elseif MOD_BY_ID[setting] then
    storage.active_challenge_modifiers = { setting }
    storage.active_challenge_multiplier = 1.5
  end

  util.debug_log(string.format(
    "Prepared Challenge Mode raid: setting=%s, modifiers=%s, mult=%.1fx",
    setting,
    table.concat(storage.active_challenge_modifiers, ","),
    storage.active_challenge_multiplier
  ))
end

-- Apply initial challenge announcements, weather overrides, and effects upon landing.
function challenge.on_raid_landed(storage, dest_omt)
  if not challenge.is_active(storage) then
    return
  end

  local player = gapi.get_avatar()
  local mult = challenge.get_reward_multiplier(storage)
  local names = {}
  for _, id in ipairs(storage.active_challenge_modifiers) do
    local def = MOD_BY_ID[id]
    if def then
      table.insert(names, def.name)
    end
  end

  gapi.add_msg(string.format(
    locale.gettext("<color_light_red>=== CHALLENGE MODE ACTIVE (%.1fx Rewards) ===</color>"),
    mult
  ))
  gapi.add_msg(string.format(
    locale.gettext("<color_yellow>Active Dimension Modifiers: %s</color>"),
    table.concat(names, " + ")
  ))

  if dest_omt and type(gapi.set_omt_weather_override) == "function" then
    if challenge.has_modifier(storage, "heat") then
      gapi.set_omt_weather_override(dest_omt, 40, "sunny")
    elseif challenge.has_modifier(storage, "cold") then
      gapi.set_omt_weather_override(dest_omt, 40, "snowstorm")
    end
  end

  if player then
    local game_map = gapi.get_map()
    local ppos = player:get_pos_ms()
    if challenge.has_modifier(storage, "heat") then
      player:add_effect(EFFECT_HEAT, TimeDuration.from_hours(24))
      apply_ambient_temp_c(game_map, ppos, 48)
    end
    if challenge.has_modifier(storage, "cold") then
      player:add_effect(EFFECT_COLD, TimeDuration.from_hours(24))
      apply_ambient_temp_c(game_map, ppos, -28)
    end
    if challenge.has_modifier(storage, "slow") then
      player:add_effect(EFFECT_SLOW, TimeDuration.from_hours(24))
    end
  end
end

-- Spawn a small hunting pack around the player's perimeter for Relentless Horde.
local function spawn_hunting_pack(player, storage)
  local game_map = gapi.get_map()
  if not game_map then return end
  local ppos = player:get_pos_ms()
  if not ppos then return end

  local raids_won = storage.raids_won or 0
  local pool
  if raids_won >= 20 then
    pool = { "mon_zombie_runner", "mon_zombie_tough", "mon_zombie_hunter", "mon_zombie_brute", "mon_zombie_soldier" }
  elseif raids_won >= 10 then
    pool = { "mon_zombie", "mon_zombie_runner", "mon_zombie_tough", "mon_zombie_fat" }
  else
    pool = { "mon_zombie", "mon_zombie_crawler", "mon_zombie_runner", "mon_zombie_fat" }
  end

  local pack_size = gapi.rng(2, 4)
  local spawned = 0
  for _ = 1, pack_size do
    for _attempt = 1, 10 do
      local angle = gapi.rng(0, 359) * math.pi / 180
      local dist = gapi.rng(16, 24)
      local tx = ppos.x + math.floor(math.cos(angle) * dist)
      local ty = ppos.y + math.floor(math.sin(angle) * dist)
      local pos = TripointBubMs.new(tx, ty, ppos.z)
      if not game_map:is_out_of_bounds(pos) and gapi.get_creature_at(pos) == nil then
        local ter_id = game_map:get_ter_at(pos)
        local ter = ter_id and ter_id:obj() or nil
        if ter and ter:get_movecost() > 0 and not game_map:has_flag_at("NO_FLOOR", pos) then
          local mtype = MonsterTypeId.new(pool[gapi.rng(1, #pool)])
          if gapi.place_monster_at(mtype, pos) then
            spawned = spawned + 1
            break
          end
        end
      end
    end
  end

  if spawned > 0 then
    gapi.add_msg(locale.gettext("<color_light_red>[Challenge: Horde] You hear shambling footsteps closing in from the shadows...</color>"))
    util.debug_log(string.format("Challenge Horde spawned %d hunters around player", spawned))
  end
end

-- Per-minute tick while away on a Challenge Mode raid.
function challenge.on_raid_minute_tick(storage)
  if not storage or not storage.is_away_from_home or not challenge.is_active(storage) then
    return
  end
  local player = gapi.get_avatar()
  if not player then return end
  local game_map = gapi.get_map()
  local ppos = player:get_pos_ms()

  if challenge.has_modifier(storage, "heat") then
    if not player:has_effect(EFFECT_HEAT) then
      player:add_effect(EFFECT_HEAT, TimeDuration.from_hours(24))
    end
    apply_ambient_temp_c(game_map, ppos, 48)
  end

  if challenge.has_modifier(storage, "cold") then
    if not player:has_effect(EFFECT_COLD) then
      player:add_effect(EFFECT_COLD, TimeDuration.from_hours(24))
    end
    apply_ambient_temp_c(game_map, ppos, -28)
  end

  if challenge.has_modifier(storage, "slow") then
    if not player:has_effect(EFFECT_SLOW) then
      player:add_effect(EFFECT_SLOW, TimeDuration.from_hours(24))
    end
  end

  if challenge.has_modifier(storage, "horde") then
    -- Do not ambush the player while arrival warpcloak is still active
    if not player:has_effect(EFFECT_WARPCLOAK) then
      storage.challenge_horde_minutes = (storage.challenge_horde_minutes or 0) + 1
      if storage.challenge_horde_minutes >= 3 then
        storage.challenge_horde_minutes = 0
        spawn_hunting_pack(player, storage)
      end
    end
  end
end

-- Clean up all active challenge effects, weather overrides, and raid state.
function challenge.cleanup(storage)
  local player = gapi.get_avatar()
  if player then
    player:remove_effect(EFFECT_HEAT)
    player:remove_effect(EFFECT_COLD)
    player:remove_effect(EFFECT_SLOW)
  end
  if type(gapi.clear_all_omt_weather_overrides) == "function" then
    gapi.clear_all_omt_weather_overrides()
  end
  if storage then
    storage.active_challenge_modifiers = {}
    storage.active_challenge_multiplier = 1.0
    storage.challenge_horde_minutes = 0
  end
end

-- Compact sidebar status snippet for sidebar_widget.lua
function challenge.get_sidebar_snippet(storage)
  if not challenge.is_active(storage) then
    return nil
  end
  local shorts = {}
  for _, id in ipairs(storage.active_challenge_modifiers) do
    local def = MOD_BY_ID[id]
    if def then
      table.insert(shorts, def.short)
    end
  end
  if #shorts == 0 then return nil end
  return string.format(locale.gettext("Chal:%s"), table.concat(shorts, "+"))
end

-- Human-readable label for current Challenge Mode setting (shown in Heart menu)
function challenge.get_setting_label(storage)
  if not storage.challenge_mode_unlocked then
    return locale.gettext("Locked (Craft Challenge Sigil)")
  end
  local setting = storage.challenge_mode_setting or "off"
  if setting == "off" then
    return locale.gettext("Off (1.0x Rewards)")
  elseif setting == "random" then
    return locale.gettext("Random Modifier (1.5x Rewards)")
  elseif setting == "double" then
    return locale.gettext("Double Nightmare (2.0x Rewards)")
  elseif MOD_BY_ID[setting] then
    return string.format(locale.gettext("%s (1.5x Rewards)"), MOD_BY_ID[setting].name)
  end
  return locale.gettext("Off (1.0x Rewards)")
end

-- Interactive configuration menu (called from Heart Difficulty Settings)
function challenge.show_config_menu(storage)
  if not storage.challenge_mode_unlocked then
    gapi.add_msg(locale.gettext("Challenge Mode is locked. Craft and activate a Challenge Sigil near the Heart of the Island to unlock mutated high-reward expeditions!"))
    return "difficulty"
  end

  local current = storage.challenge_mode_setting or "off"
  local ui = UiList.new()
  ui:title(locale.gettext("Configure Challenge Mode"))
  ui:desc_enabled(true)

  local options = {
    {
      id = "off",
      name = locale.gettext("Off (Standard Expeditions)"),
      desc = locale.gettext("Normal expedition rules and standard 1.0x rewards."),
    },
    {
      id = "random",
      name = locale.gettext("Random Challenge (1.5x Rewards)"),
      desc = locale.gettext("Each expedition rolls 1 random mutated dimension modifier for 1.5x tokens & warp shards."),
    },
    {
      id = "double",
      name = locale.gettext("Double Nightmare (2.0x Rewards)"),
      desc = locale.gettext("Each expedition rolls 2 compatible mutated dimension modifiers simultaneously for DOUBLE (2.0x) tokens & warp shards!"),
    },
  }
  for _, m in ipairs(MODIFIERS) do
    table.insert(options, {
      id = m.id,
      name = string.format(locale.gettext("Fixed: %s (1.5x Rewards)"), m.name),
      desc = m.desc,
    })
  end

  for i, opt in ipairs(options) do
    local marker = (opt.id == current) and locale.gettext(" [CURRENT]") or ""
    ui:add_w_desc(i, opt.name .. marker, opt.desc)
  end
  local back_idx = #options + 1
  ui:add(back_idx, locale.gettext("Back"))

  local choice = ui:query()
  if choice and choice >= 1 and choice <= #options then
    local sel = options[choice]
    storage.challenge_mode_setting = sel.id
    gapi.add_msg(string.format(locale.gettext("Challenge Mode set to: %s"), sel.name))
  end
  return "difficulty"
end

return challenge
