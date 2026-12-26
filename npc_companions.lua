-- Sky Islands BN Port - NPC Companions Cross-Dimension Support
-- Coordinates allied NPC followers across expedition warp jumps, applies
-- landing warpcloak protection, prevents stranding on return/resurrection,
-- and provides a Heart management & rally menu.

local companions = {}
local util = require("util")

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

local function is_tile_safe_for_npc(game_map, pos)
  if game_map:is_out_of_bounds(pos) then return false end
  local ter_id = game_map:get_ter_at(pos)
  if not ter_id then return false end
  local ter_data = ter_id:obj()
  if not ter_data or ter_data:get_movecost() <= 0 then return false end
  for _, flag in ipairs({ "DEEP_WATER", "NO_FLOOR" }) do
    if ter_data:has_flag(flag) then return false end
  end
  local furn_id = game_map:get_furn_at(pos)
  if furn_id then
    local furn_data = furn_id:obj()
    if furn_data and furn_data:get_movecost() < 0 then return false end
  end
  if gapi.get_creature_at(pos) ~= nil then
    return false
  end
  return true
end

local function find_adjacent_safe_tile(center_pos, max_radius)
  local game_map = gapi.get_map()
  if not game_map or not center_pos then return nil end
  max_radius = max_radius or 5
  for radius = 1, max_radius do
    for dx = -radius, radius do
      for dy = -radius, radius do
        if math.abs(dx) == radius or math.abs(dy) == radius then
          local pos = TripointBubMs.new(center_pos.x + dx, center_pos.y + dy, center_pos.z)
          if is_tile_safe_for_npc(game_map, pos) then
            return pos
          end
        end
      end
    end
  end
  return nil
end

--- Return allied NPCs (excluding Sky Island resident merchants).
---@param following_only boolean? If true, only NPCs currently following the player.
function companions.get_allies(following_only)
  local result = {}
  if not gapi or type(gapi.get_all_npcs) ~= "function" then
    return result
  end
  for _, npc in ipairs(gapi.get_all_npcs()) do
    if npc and not is_skyisland_merchant(npc) then
      local dead = type(npc.is_dead) == "function" and npc:is_dead()
      local ally = type(npc.is_player_ally) == "function" and npc:is_player_ally()
      local following = type(npc.is_following) == "function" and npc:is_following()
      if not dead and ally then
        if not following_only or following then
          table.insert(result, npc)
        end
      end
    end
  end
  return result
end

local function gather_around_player(npcs, max_radius)
  local player = gapi.get_avatar()
  if not player then return 0 end
  local center = player:get_pos_ms()
  local moved = 0
  for _, npc in ipairs(npcs) do
    local dest = find_adjacent_safe_tile(center, max_radius or 5)
    if dest then
      npc:set_pos_ms(dest)
      moved = moved + 1
    end
  end
  return moved
end

-- Called right before launching an expedition warp jump
function companions.on_expedition_start(storage)
  local followers = companions.get_allies(true)
  if #followers == 0 then
    storage.last_expedition_companion_count = 0
    return 0
  end
  -- Pull active followers tight around player so the engine transfers all of them cleanly
  gather_around_player(followers, 3)
  storage.last_expedition_companion_count = #followers
  gapi.add_msg(string.format(
    locale.gettext("%d allied companion%s prepare to warp with you!"),
    #followers, #followers > 1 and "s" or ""
  ))
  util.debug_log(string.format("NPC companions departing with player: %d", #followers))
  return #followers
end

-- Called after landing in the expedition dimension
function companions.on_expedition_landed(storage, cloak_seconds)
  local followers = companions.get_allies(true)
  if #followers == 0 then return 0 end

  gather_around_player(followers, 4)

  local dur_sec = cloak_seconds or 60
  local warpcloak_id = EffectTypeId.new("skyisland_warpcloak")
  local duration = TimeDuration.from_seconds(dur_sec)
  for _, npc in ipairs(followers) do
    npc:add_effect(warpcloak_id, duration)
  end

  gapi.add_msg(string.format(
    locale.gettext("Warpcloak shields %d companion%s on landing (%ds)."),
    #followers, #followers > 1 and "s" or "", dur_sec
  ))
  util.debug_log(string.format("Protected %d companions on landing (%ds)", #followers, dur_sec))
  return #followers
end

-- Called after returning home safely
function companions.on_return_home(storage)
  local followers = companions.get_allies(true)
  if #followers == 0 then return 0 end

  local warpcloak_id = EffectTypeId.new("skyisland_warpcloak")
  for _, npc in ipairs(followers) do
    if type(npc.remove_effect) == "function" then
      npc:remove_effect(warpcloak_id)
    end
  end
  gather_around_player(followers, 5)
  gapi.add_msg(string.format(
    locale.gettext("%d companion%s returned safely to the Sky Island with you!"),
    #followers, #followers > 1 and "s" or ""
  ))
  return #followers
end

-- Called after player death resurrection back at home
function companions.on_death_resurrect(storage)
  local followers = companions.get_allies(true)
  if #followers == 0 then return 0 end

  local warpcloak_id = EffectTypeId.new("skyisland_warpcloak")
  for _, npc in ipairs(followers) do
    if type(npc.remove_effect) == "function" then
      npc:remove_effect(warpcloak_id)
    end
  end
  gather_around_player(followers, 5)
  gapi.add_msg(string.format(
    locale.gettext("%d companion%s were pulled back to the Sky Island alongside you!"),
    #followers, #followers > 1 and "s" or ""
  ))
  return #followers
end

-- Helper: count/remove warp shards for companion triage
local function count_shards(player)
  local total = 0
  for _, item in ipairs(player:all_items(false)) do
    if item:get_type():str() == "skyisland_warp_shard" then
      total = total + (item:is_stackable() and item.charges or 1)
    end
  end
  return total
end

local function remove_shards(player, count)
  local remaining = count
  for _, item in ipairs(player:all_items(false)) do
    if remaining <= 0 then break end
    if item:get_type():str() == "skyisland_warp_shard" then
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

-- Interactive companion management submenu in Heart Services
function companions.show_menu(player, storage)
  while true do
    local allies = companions.get_allies(false)
    local followers = companions.get_allies(true)
    local raids_won = storage.raids_won or 0
    local heal_cost = raids_won < 10 and 0 or 2

    local ui = UiList.new()
    ui:title(locale.gettext("Island Companions"))
    ui:text(string.format(
      locale.gettext("Allied companions on map: %d (Following: %d)\nActive followers automatically warp with you on expeditions and receive landing Warpcloak protection."),
      #allies, #followers
    ))

    ui:add(1, locale.gettext("Rally all allied companions to my side"))
    if heal_cost == 0 then
      ui:add(2, locale.gettext("Heal all allied companions (Free at Novice rank)"))
    else
      ui:add(2, string.format(locale.gettext("Heal all allied companions (%d Warp Shards)"), heal_cost))
    end
    ui:add(3, locale.gettext("List allied companions"))
    ui:add(4, locale.gettext("Back"))

    local choice = ui:query()
    if choice == 1 then
      if #allies == 0 then
        gapi.add_msg(locale.gettext("No allied companions are currently on this map."))
      else
        local moved = gather_around_player(allies, 5)
        gapi.add_msg(string.format(locale.gettext("Rallied %d allied companion%s to your position."), moved, moved > 1 and "s" or ""))
      end
    elseif choice == 2 then
      if #allies == 0 then
        gapi.add_msg(locale.gettext("No allied companions to heal."))
      elseif heal_cost > 0 and count_shards(player) < heal_cost then
        gapi.add_msg(string.format(locale.gettext("You need %d warp shards to heal your companions."), heal_cost))
      else
        if heal_cost > 0 then remove_shards(player, heal_cost) end
        for _, npc in ipairs(allies) do
          if type(npc.set_all_parts_hp_to_max) == "function" then
            npc:set_all_parts_hp_to_max()
          end
          if type(npc.clear_effects) == "function" then
            npc:clear_effects()
          end
        end
        gapi.add_msg(string.format(locale.gettext("Restored %d allied companion%s to full health!"), #allies, #allies > 1 and "s" or ""))
      end
    elseif choice == 3 then
      if #allies == 0 then
        gapi.add_msg(locale.gettext("You don't have any allied companions on the island yet."))
      else
        gapi.add_msg(locale.gettext("=== Allied Companions ==="))
        for i, npc in ipairs(allies) do
          local name = type(npc.get_name) == "function" and npc:get_name() or locale.gettext("Companion")
          local status = (type(npc.is_following) == "function" and npc:is_following())
            and locale.gettext("Following")
            or locale.gettext("Guarding / Waiting")
          gapi.add_msg(string.format("%d. %s [%s]", i, name, status))
        end
      end
    else
      return
    end
  end
end

return companions
