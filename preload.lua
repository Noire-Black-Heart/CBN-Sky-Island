-- Sky Islands BN Port - Proof of Concept
-- preload.lua - Hook and iuse registration

local mod = game.mod_runtime[game.current_mod]
local util = require("util")

-- Register item use functions
game.iuse_functions["SKYISLAND_WARP_OBELISK"] = {
  use = function(params) return mod.use_warp_obelisk(params.user, params.item, params.pos) end
}

game.iuse_functions["SKYISLAND_RETURN_OBELISK"] = {
  use = function(params) return mod.use_return_obelisk(params.user, params.item, params.pos) end
}

-- Furniture examine functions call Lua directly so dimension travel does not
-- invalidate the temporary fake item used by use_furn_fake_item.
game.examine_functions["SKYISLAND_WARP_OBELISK"] = function(params)
  return mod.use_warp_obelisk(params.user, nil, params.pos)
end

game.examine_functions["SKYISLAND_RETURN_OBELISK"] = function(params)
  return mod.use_return_obelisk(params.user, nil, params.pos)
end

game.iuse_functions["SKYISLAND_HEART_MENU"] = {
  use = function(params) return mod.use_heart_menu(params.user, params.item, params.pos) end
}

-- Upgrade item activations
game.iuse_functions["SKYISLAND_UPGRADE_STABILITY1"] = {
  use = function(params) return mod.use_upgrade_stability1(params.user, params.item, params.pos) end
}

game.iuse_functions["SKYISLAND_UPGRADE_STABILITY2"] = {
  use = function(params) return mod.use_upgrade_stability2(params.user, params.item, params.pos) end
}

game.iuse_functions["SKYISLAND_UPGRADE_STABILITY3"] = {
  use = function(params) return mod.use_upgrade_stability3(params.user, params.item, params.pos) end
}

for _, spec in ipairs({
  { action = "SKYISLAND_UPGRADE_STABILITY4", key = "stability4" },
  { action = "SKYISLAND_UPGRADE_STABILITY5", key = "stability5" },
  { action = "SKYISLAND_UPGRADE_STABILITY6", key = "stability6" },
  { action = "SKYISLAND_UPGRADE_STABILITY7", key = "stability7" },
  { action = "SKYISLAND_UPGRADE_SCOUTING3", key = "scouting3" },
  { action = "SKYISLAND_UPGRADE_SCOUTING4", key = "scouting4" },
  { action = "SKYISLAND_UPGRADE_SCOUTING5", key = "scouting5" },
  { action = "SKYISLAND_UPGRADE_SCOUTING6", key = "scouting6" },
  { action = "SKYISLAND_UPGRADE_SCOUTING7", key = "scouting7" },
  { action = "SKYISLAND_UPGRADE_SCOUTING8", key = "scouting8" },
  { action = "SKYISLAND_UPGRADE_EXITS2", key = "exits2" },
  { action = "SKYISLAND_UPGRADE_EXITS3", key = "exits3" },
  { action = "SKYISLAND_UPGRADE_EXITS4", key = "exits4" },
  { action = "SKYISLAND_UPGRADE_LANDING1", key = "landing1" },
  { action = "SKYISLAND_UPGRADE_LANDING2", key = "landing2" },
  { action = "SKYISLAND_UPGRADE_LANDING3", key = "landing3" },
  { action = "SKYISLAND_UPGRADE_LANDING4", key = "landing4" },
  { action = "SKYISLAND_UPGRADE_LANDING5", key = "landing5" },
  { action = "SKYISLAND_UPGRADE_LANDING6", key = "landing6" },
  { action = "SKYISLAND_UPGRADE_LANDING7", key = "landing7" },
  { action = "SKYISLAND_UPGRADE_LANDING8", key = "landing8" },
}) do
  game.iuse_functions[spec.action] = {
    use = function(params) return mod.use_upgrade_by_key(params.user, params.item, params.pos, spec.key) end
  }
end

game.iuse_functions["SKYISLAND_UPGRADE_SCOUTING1"] = {
  use = function(params) return mod.use_upgrade_scouting1(params.user, params.item, params.pos) end
}

game.iuse_functions["SKYISLAND_UPGRADE_SCOUTING2"] = {
  use = function(params) return mod.use_upgrade_scouting2(params.user, params.item, params.pos) end
}

game.iuse_functions["SKYISLAND_UPGRADE_EXITS1"] = {
  use = function(params) return mod.use_upgrade_exits1(params.user, params.item, params.pos) end
}

game.iuse_functions["SKYISLAND_UPGRADE_RAIDLENGTH1"] = {
  use = function(params) return mod.use_upgrade_raidlength1(params.user, params.item, params.pos) end
}

game.iuse_functions["SKYISLAND_UPGRADE_RAIDLENGTH2"] = {
  use = function(params) return mod.use_upgrade_raidlength2(params.user, params.item, params.pos) end
}

game.iuse_functions["SKYISLAND_UPGRADE_BASEMENTS"] = {
  use = function(params) return mod.use_upgrade_basements(params.user, params.item, params.pos) end
}

game.iuse_functions["SKYISLAND_UPGRADE_ROOFS"] = {
  use = function(params) return mod.use_upgrade_roofs(params.user, params.item, params.pos) end
}

game.iuse_functions["SKYISLAND_UPGRADE_LABS"] = {
  use = function(params) return mod.use_upgrade_labs(params.user, params.item, params.pos) end
}

game.iuse_functions["SKYISLAND_UPGRADE_SCOUTING_CLAIRVOYANCE1"] = {
  use = function(params) return mod.use_upgrade_scouting_clairvoyance1(params.user, params.item, params.pos) end
}

game.iuse_functions["SKYISLAND_UPGRADE_SCOUTING_CLAIRVOYANCE2"] = {
  use = function(params) return mod.use_upgrade_scouting_clairvoyance2(params.user, params.item, params.pos) end
}

game.iuse_functions["SKYISLAND_UPGRADE_BONUSMISSIONS1"] = {
  use = function(params) return mod.use_upgrade_bonusmissions1(params.user, params.item, params.pos) end
}

game.iuse_functions["SKYISLAND_UPGRADE_BONUSMISSIONS2"] = {
  use = function(params) return mod.use_upgrade_bonusmissions2(params.user, params.item, params.pos) end
}

game.iuse_functions["SKYISLAND_UPGRADE_BONUSMISSIONS3"] = {
  use = function(params) return mod.use_upgrade_bonusmissions3(params.user, params.item, params.pos) end
}

game.iuse_functions["SKYISLAND_UPGRADE_BONUSMISSIONS4"] = {
  use = function(params) return mod.use_upgrade_bonusmissions4(params.user, params.item, params.pos) end
}

game.iuse_functions["SKYISLAND_UPGRADE_BONUSMISSIONS5"] = {
  use = function(params) return mod.use_upgrade_bonusmissions5(params.user, params.item, params.pos) end
}

game.iuse_functions["SKYISLAND_UPGRADE_HARDMISSIONS1"] = {
  use = function(params) return mod.use_upgrade_hardmissions1(params.user, params.item, params.pos) end
}

game.iuse_functions["SKYISLAND_UPGRADE_HARDMISSIONS2"] = {
  use = function(params) return mod.use_upgrade_hardmissions2(params.user, params.item, params.pos) end
}

game.iuse_functions["SKYISLAND_UPGRADE_SLAUGHTER"] = {
  use = function(params) return mod.use_upgrade_slaughter(params.user, params.item, params.pos) end
}

game.iuse_functions["SKYISLAND_UPGRADE_LANDING_FLIGHT"] = {
  use = function(params) return mod.use_upgrade_landing_flight(params.user, params.item, params.pos) end
}

game.iuse_functions["SKYISLAND_UPGRADE_SECURE_ALPHA"] = {
  use = function(params) return mod.use_upgrade_secure_alpha(params.user, params.item, params.pos) end
}

game.iuse_functions["SKYISLAND_UPGRADE_SECURE_BETA"] = {
  use = function(params) return mod.use_upgrade_secure_beta(params.user, params.item, params.pos) end
}

game.iuse_functions["SKYISLAND_UPGRADE_SECURE_GAMMA"] = {
  use = function(params) return mod.use_upgrade_secure_gamma(params.user, params.item, params.pos) end
}

game.iuse_functions["SKYISLAND_UPGRADE_SECURE_EPSILON"] = {
  use = function(params) return mod.use_upgrade_secure_epsilon(params.user, params.item, params.pos) end
}

game.iuse_functions["SKYISLAND_UPGRADE_SECURE_KAPPA"] = {
  use = function(params) return mod.use_upgrade_secure_kappa(params.user, params.item, params.pos) end
}

game.iuse_functions["SKYISLAND_OPEN_SECURE_CONTAINER"] = {
  use = function(params) return mod.use_open_secure_container(params.user, params.item, params.pos) end
}

game.iuse_functions["SKYISLAND_UPGRADE_LANDING_WATERWALK"] = {
  use = function(params) return mod.use_upgrade_landing_waterwalk(params.user, params.item, params.pos) end
}

game.iuse_functions["SKYISLAND_UPGRADE_LANDING_PHASE"] = {
  use = function(params) return mod.use_upgrade_landing_phase(params.user, params.item, params.pos) end
}

game.iuse_functions["SKYISLAND_UPGRADE_CHALLENGE_MODE"] = {
  use = function(params) return mod.use_upgrade_challenge_mode(params.user, params.item, params.pos) end
}

game.iuse_functions["SKYISLAND_PROOF_DETERMINATION"] = function(...)
  return mod.use_proof_determination(...)
end

game.iuse_functions["SKYISLAND_PROOF_MASTERY"] = function(...)
  return mod.use_proof_mastery(...)
end

-- Utility item activations
game.iuse_functions["SKYISLAND_QUICKHEAL"] = {
  use = function(params) return mod.use_quickheal(params.user, params.item, params.pos) end
}

game.iuse_functions["SKYISLAND_EARTHBOUND_PILL"] = {
  use = function(params) return mod.use_earthbound_pill(params.user, params.item, params.pos) end
}

game.iuse_functions["SKYISLAND_SKYWARD_BEACON"] = {
  use = function(params) return mod.use_skyward_beacon(params.user, params.item, params.pos) end
}

game.iuse_functions["SKYISLAND_WARP_CRYSTAL"] = {
  use = function(params) return mod.use_warp_crystal(params.user, params.item, params.pos) end
}

game.iuse_functions["SKYISLAND_ANIMAL_TELEPORTER"] = {
  use = function(params) return mod.use_animal_teleporter(params.user, params.item, params.pos) end
}

game.iuse_functions["SKYISLAND_WARP_FOCUS"] = {
  use = function(params) return mod.use_warp_focus(params.user, params.item, params.pos) end
}

game.iuse_functions["SKYISLAND_IMPRINT_AUTODOC"] = {
  use = function(params) return mod.use_imprint_autodoc(params.user, params.item, params.pos) end
}

game.iuse_functions["SKYISLAND_IMPRINT_AUTODOC_COUCH"] = {
  use = function(params) return mod.use_imprint_autodoc_couch(params.user, params.item, params.pos) end
}

game.iuse_functions["SKYISLAND_IMPRINT_NANOFAB_BODY"] = {
  use = function(params) return mod.use_imprint_nanofab_body(params.user, params.item, params.pos) end
}

game.iuse_functions["SKYISLAND_IMPRINT_NANOFAB_PANEL"] = {
  use = function(params) return mod.use_imprint_nanofab_panel(params.user, params.item, params.pos) end
}

game.iuse_functions["SKYISLAND_IMPRINT_CVD_BODY"] = {
  use = function(params) return mod.use_imprint_cvd_body(params.user, params.item, params.pos) end
}

game.iuse_functions["SKYISLAND_IMPRINT_CVD_PANEL"] = {
  use = function(params) return mod.use_imprint_cvd_panel(params.user, params.item, params.pos) end
}

game.iuse_functions["SKYISLAND_FULTON_EXTRACTOR"] = {
  use = function(params) return mod.use_fulton_extractor(params.user, params.item, params.pos) end
}

-- Register hooks
game.add_hook("on_game_started", function(...)
  return mod.on_game_started(...)
end)

game.add_hook("on_game_load", function(...)
  return mod.on_game_load(...)
end)

game.add_hook("on_game_save", function(...)
  return mod.on_game_save(...)
end)

game.add_hook("on_character_death", function(...)
  return mod.on_character_death(...)
end)

game.add_hook("on_player_try_move", function(...)
  return mod.on_player_try_move(...)
end)

game.add_hook("on_try_npc_interaction", function(...)
  return mod.on_try_npc_interaction(...)
end)

game.add_hook("on_dialogue_start", function(...)
  return mod.on_dialogue_start(...)
end)

game.add_hook("on_dialogue_option", function(...)
  return mod.on_dialogue_option(...)
end)

game.add_hook("on_dialogue_end", function(...)
  return mod.on_dialogue_end(...)
end)

game.add_hook("on_creature_attacked_by_character", function(...)
  return mod.on_creature_attacked_by_character(...)
end)

game.add_hook("on_mapgen_postprocess", function(...)
  return mod.on_mapgen_postprocess(...)
end)

-- Register Action Menu entry for quick Secure Container access
if type(gapi.register_action_menu_entry) == "function" then
  gapi.register_action_menu_entry({
    id = "skyisland_secure_container",
    name = locale.gettext("Sky Island: Secure Container"),
    category = "inventory",
    fn = function()
      return mod.open_secure_container()
    end,
  })
end

util.debug_log("Sky Islands PoC preload complete")
