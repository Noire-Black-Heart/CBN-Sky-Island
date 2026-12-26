-- Sky Islands BN Port - Landing Abilities (Flight cleanup, Water Walking, Wall Phasing)
-- Active while the player has the arrival warpcloak effect.

local landing_abilities = {}
local util = require("util")

local EFFECT_WARPCLOAK = EffectTypeId.new("skyisland_warpcloak")
local MUT_FLIGHT = MutationBranchId.new("SKYISLAND_WARP_FLIGHT")
local MUT_WATERWALK = MutationBranchId.new("SKYISLAND_WARP_WATERWALK")

---@param game_map any
---@param pos any
---@return boolean
local function is_tile_blocked(game_map, pos)
  if game_map:is_out_of_bounds(pos) then
    return true
  end
  local ter_id = game_map:get_ter_at(pos)
  local ter = ter_id and ter_id:obj() or nil
  if ter and ter:get_movecost() == 0 then
    return true
  end
  local furn_id = game_map:get_furn_at(pos)
  local furn = furn_id and furn_id:obj() or nil
  if furn and furn:get_movecost() < 0 then
    return true
  end
  return false
end

---@param game_map any
---@param pos any
---@return boolean
local function is_safe_phase_destination(game_map, pos)
  if game_map:is_out_of_bounds(pos) then
    return false
  end
  if game_map:has_flag_at("NO_FLOOR", pos) then
    return false
  end
  local ter_id = game_map:get_ter_at(pos)
  local ter = ter_id and ter_id:obj() or nil
  if not ter or ter:get_movecost() <= 0 then
    return false
  end
  if ter:str_id():str() == "t_skyisland_open_air" then
    return false
  end
  local furn_id = game_map:get_furn_at(pos)
  local furn = furn_id and furn_id:obj() or nil
  if furn and furn:get_movecost() < 0 then
    return false
  end
  if gapi.get_creature_at(pos) ~= nil then
    return false
  end
  return true
end

---@param game_map any
---@param pos any
---@return boolean
local function is_water_tile(game_map, pos)
  return game_map:has_flag_at("SWIMMABLE", pos) or game_map:has_flag_at("DEEP_WATER", pos)
end

-- Remove temporary landing mutations (force=true on return/death; force=false on load check).
function landing_abilities.cleanup_temporary_mutations(player, force)
  if not player then return end
  if not force and player:has_effect(EFFECT_WARPCLOAK) then
    return
  end
  if type(player.has_trait) == "function" then
    if player:has_trait(MUT_FLIGHT) then
      player:unset_mutation(MUT_FLIGHT)
      util.debug_log("Cleaned up residual SKYISLAND_WARP_FLIGHT mutation")
    end
    if player:has_trait(MUT_WATERWALK) then
      player:unset_mutation(MUT_WATERWALK)
      util.debug_log("Cleaned up residual SKYISLAND_WARP_WATERWALK mutation")
    end
  end
end

-- Apply water-walking and phasing notifications/mutations on arrival.
function landing_abilities.apply_on_landing(player, storage, cloak_duration)
  if not player then return end

  if storage.landing_waterwalk_unlocked then
    player:set_mutation(MUT_WATERWALK)
    gapi.add_msg(locale.gettext("Warp energy buoys your steps over water!"))
    util.debug_log("Applied landing water-walking mutation")

    gapi.add_on_every_x_hook(cloak_duration, function()
      local p = gapi.get_avatar()
      if p and (not p:has_effect(EFFECT_WARPCLOAK)) then
        if type(p.has_trait) == "function" and p:has_trait(MUT_WATERWALK) then
          p:unset_mutation(MUT_WATERWALK)
          gapi.add_msg(locale.gettext("The warp buoyancy beneath your feet fades."))
        end
      end
      return false
    end)
  end

  if storage.landing_phase_unlocked then
    gapi.add_msg(locale.gettext("Your form shimmers out of phase — you can walk straight through walls while cloaked!"))
    util.debug_log("Landing wall phasing active during warpcloak")
  end
end

-- Movement hook for water-walking and wall-phasing during warpcloak.
function landing_abilities.on_player_try_move(params, storage)
  if not params or params.mounted then return true end
  local player = params.player or gapi.get_avatar()
  if not player then return true end
  if not player:has_effect(EFFECT_WARPCLOAK) then return true end

  local from = params.from
  local to = params.to
  if not from or not to or from.z ~= to.z then return true end

  local dx = to.x - from.x
  local dy = to.y - from.y
  if math.abs(dx) > 1 or math.abs(dy) > 1 or (dx == 0 and dy == 0) then
    return true
  end

  local game_map = gapi.get_map()
  if not game_map or game_map:is_out_of_bounds(to) then return true end

  -- 1. Water Walking: glide cleanly over water tiles without swimming penalty or submersion
  if storage.landing_waterwalk_unlocked and is_water_tile(game_map, to) then
    if gapi.get_creature_at(to) == nil then
      gapi.place_player_local_at(to)
      if type(player.set_underwater) == "function" then
        player:set_underwater(false)
      end
      if type(player.mod_moves) == "function" then
        player:mod_moves(-100)
      end
      return false
    end
  end

  -- 2. Wall Phasing: step cleanly through 1- or 2-tile-thick obstacles into safe open space
  if storage.landing_phase_unlocked and is_tile_blocked(game_map, to) then
    local ter_id = game_map:get_ter_at(to)
    local ter = ter_id and ter_id:obj() or nil
    if ter and ter:str_id():str() == "t_skyisland_open_air" then
      return true
    end
    if game_map:has_flag_at("NO_FLOOR", to) then
      return true
    end

    for step = 1, 2 do
      local candidate = TripointBubMs.new(to.x + dx * step, to.y + dy * step, to.z)
      if is_safe_phase_destination(game_map, candidate) then
        gapi.place_player_local_at(candidate)
        if type(player.mod_moves) == "function" then
          player:mod_moves(-100)
        end
        gapi.add_msg(locale.gettext("You phase straight through the obstacle!"))
        return false
      end
    end
  end

  return true
end

return landing_abilities
