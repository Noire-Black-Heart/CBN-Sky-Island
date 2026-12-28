-- Sky Islands BN Port - Resident Commissions & Bond Quests System
-- Provides role-specific recurring commissions for all Sky Island residents,
-- supports item delivery (including bottled liquids), expedition monster hunting,
-- and safe extraction objectives, integrates with vanilla NPC dialogue, the
-- Heart Resident Manager board, and sidebar widget, and exposes a clean plugin
-- API for optional add-ons (e.g. Sanctuary Plus monster-girl bond quest chains).

local commissions = {}

-- Extension registries for optional add-on mods
local EXT_COMMISSION_PROVIDERS = {}
local EXT_COMPLETION_HOOKS = {}
local EXT_BOARD_SECTIONS = {}
local EXT_STATUS_PROVIDERS = {}

-- Cached helper reference from island_residents
local residents_ref = nil

function commissions.bind_residents(residents_mod)
  residents_ref = residents_mod
end

function commissions.register_commission_provider(fn)
  if type(fn) == "function" then
    table.insert(EXT_COMMISSION_PROVIDERS, fn)
    return true
  end
  return false
end

function commissions.register_completion_hook(fn)
  if type(fn) == "function" then
    table.insert(EXT_COMPLETION_HOOKS, fn)
    return true
  end
  return false
end

function commissions.register_board_section_provider(fn)
  if type(fn) == "function" then
    table.insert(EXT_BOARD_SECTIONS, fn)
    return true
  end
  return false
end

function commissions.register_status_provider(fn)
  if type(fn) == "function" then
    table.insert(EXT_STATUS_PROVIDERS, fn)
    return true
  end
  return false
end

-- ==================== INTERNAL HELPERS ====================

local function get_current_day()
  if residents_ref and residents_ref.helpers and type(residents_ref.helpers.get_current_day) == "function" then
    return residents_ref.helpers.get_current_day()
  end
  if gapi and type(gapi.current_turn) == "function" then
    local ok, turn = pcall(gapi.current_turn)
    if ok and turn and type(turn.to_turn) == "function" then
      return math.floor(turn:to_turn() / 86400)
    end
  end
  return 0
end

local function ensure_comm_state(storage)
  if not storage then return nil end
  storage.resident_commissions = storage.resident_commissions or {
    by_resident = {},
    total_completed = 0,
  }
  storage.resident_commissions.by_resident = storage.resident_commissions.by_resident or {}
  storage.resident_commissions.total_completed = storage.resident_commissions.total_completed or 0
  return storage.resident_commissions
end

local function ensure_resident_record(storage, rid)
  local st = ensure_comm_state(storage)
  if not st or not rid then return nil end
  local rec = st.by_resident[rid]
  if not rec then
    rec = {
      active = nil,
      offered = nil,
      completed_count = 0,
      last_completed_day = -999,
      last_completed_raid_won = -999,
      last_offer_key = nil,
    }
    st.by_resident[rid] = rec
  end
  return rec
end

local function resolve_text(v)
  if type(v) == "function" then
    local ok, res = pcall(v)
    if ok and type(res) == "string" then
      return res
    end
    return ""
  end
  if type(v) == "string" then
    return v
  end
  return ""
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

local function get_worn_set(player)
  local worn = {}
  if player and type(player.get_worn_items) == "function" then
    local ok, list = pcall(function() return player:get_worn_items() end)
    if ok and list then
      for _, it in ipairs(list) do
        if it then worn[it] = true end
      end
    end
  end
  return worn
end

-- Counts available units of item_id on the player (including liquids inside containers),
-- excluding currently worn equipment so players never accidentally surrender worn gear.
function commissions.count_player_item(player, item_id)
  if not player or not item_id or item_id == "" then return 0 end
  local worn = get_worn_set(player)
  local total = 0
  local ok, items = pcall(function() return player:all_items(true) end)
  if not ok or not items then
    ok, items = pcall(function() return player:all_items(false) end)
  end
  if not ok or not items then return 0 end

  for _, item in ipairs(items) do
    if item and not worn[item] and type(item.get_type) == "function" then
      local ok_t, tid = pcall(function() return item:get_type():str() end)
      if ok_t and tid == item_id then
        local stackable = type(item.is_stackable) == "function" and item:is_stackable()
        if stackable then
          total = total + math.max(0, item.charges or 0)
        else
          total = total + 1
        end
      end
    end
  end
  return total
end

-- Consumes qty units of item_id from player inventory (safely draining liquids/charges
-- inside containers while preserving empty bottles, and never stripping worn gear).
function commissions.consume_player_item(player, item_id, qty)
  if not player or not item_id or qty <= 0 then return true end
  local tid = ItypeId.new(item_id)
  if not tid then return false end

  local remaining = math.floor(qty + 0.0001)
  local is_stack = false
  local ok_probe, probe = pcall(function() return gapi.create_item(tid, -1) end)
  if ok_probe and probe and type(probe.is_stackable) == "function" then
    is_stack = probe:is_stackable()
  end

  -- For stackable items & liquids in containers, BN's Character:use_charges recurses
  -- cleanly through nested containers and leaves empty containers intact.
  if is_stack and type(player.use_charges) == "function" then
    local ok_u, used = pcall(function() return player:use_charges(tid, remaining) end)
    if ok_u and used then
      local consumed = 0
      for _, u in ipairs(used) do
        consumed = consumed + math.max(1, (u and u.charges) or 1)
      end
      remaining = math.max(0, remaining - consumed)
      if remaining <= 0 then
        return true
      end
    end
  end

  local worn = get_worn_set(player)
  local ok_i, items = pcall(function() return player:all_items(true) end)
  if not ok_i or not items then
    ok_i, items = pcall(function() return player:all_items(false) end)
  end
  if not ok_i or not items then return remaining <= 0 end

  for _, item in ipairs(items) do
    if remaining <= 0 then break end
    if item and not worn[item] and type(item.get_type) == "function" then
      local ok_t, tstr = pcall(function() return item:get_type():str() end)
      if ok_t and tstr == item_id then
        local stackable = type(item.is_stackable) == "function" and item:is_stackable()
        if stackable then
          local avail = math.max(0, item.charges or 0)
          local take = math.min(avail, remaining)
          if take > 0 then
            pcall(function() item:mod_charges(-take) end)
            remaining = remaining - take
            if (item.charges or 0) <= 0 then
              pcall(function() player:remove_item(item) end)
            end
          end
        else
          pcall(function() player:remove_item(item) end)
          remaining = remaining - 1
        end
      end
    end
  end
  return remaining <= 0
end

local LIQUID_PHASE_CACHE = nil
local function is_liquid_itype(tid)
  if not tid then return false end
  if LIQUID_PHASE_CACHE == nil then
    local ok_w, wraw = pcall(function() return ItypeId.new("water_clean"):obj() end)
    LIQUID_PHASE_CACHE = (ok_w and wraw and wraw.phase) or 2
  end
  local ok_r, raw = pcall(function() return tid:obj() end)
  return ok_r and raw ~= nil and raw.phase == LIQUID_PHASE_CACHE
end

local function resolve_liquid_container_id(tid)
  local ok_r, raw = pcall(function() return tid:obj() end)
  if ok_r and raw and raw.default_container then
    local dc = raw.default_container
    local ok_v, valid = pcall(function()
      return (type(dc.is_null) ~= "function" or not dc:is_null())
        and (type(dc.is_valid) ~= "function" or dc:is_valid())
    end)
    if ok_v and valid then
      return dc
    end
  end
  return ItypeId.new("bottle_plastic")
end

function commissions.grant_items(player, item_id, qty)
  if not player or not item_id or qty <= 0 then return false end
  local tid = ItypeId.new(item_id)
  if not tid then return false end
  if type(tid.is_valid) == "function" then
    local ok_v, valid = pcall(function() return tid:is_valid() end)
    if not ok_v or not valid then return false end
  end

  if is_liquid_itype(tid) then
    local cont_id = resolve_liquid_container_id(tid)
    local remaining = math.max(1, math.floor(qty + 0.0001))
    local granted = false
    local guard = 0
    while remaining > 0 and guard < 64 do
      guard = guard + 1
      local cont = player:create_item(cont_id, -1)
      if not cont then break end
      local cap = remaining
      if type(cont.remaining_capacity_for_id) == "function" then
        local ok_c, cval = pcall(function() return cont:remaining_capacity_for_id(tid, false) end)
        if ok_c and type(cval) == "number" and cval > 0 then
          cap = cval
        end
      end
      local fill = math.min(remaining, math.max(1, cap))
      if type(cont.add_item_with_id) == "function" then
        pcall(function() cont:add_item_with_id(tid, fill) end)
      end
      remaining = remaining - fill
      granted = true
    end
    return granted
  end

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

local function train_npc_skills(npc, skills, amount)
  if not npc or type(skills) ~= "table" then return end
  amount = amount or 45
  for _, sk in ipairs(skills) do
    local sid = SkillId.new(sk)
    if type(npc.practice) == "function" then
      pcall(function() npc:practice(sid, amount, 10, false) end)
    end
  end
end

-- ==================== OBJECTIVE EVALUATION ====================

-- An objective has:
--   kind = "deliver" | "kill" | "expedition"
--   deliver: { kind = "deliver", any_of = { "item_a", "item_b" }, qty = 5, label = "..." }
--   kill:    { kind = "kill", species = { "ZOMBIE" }, species_weights = { BLOB = 3, ZOMBIE = 1 },
--              id_patterns = { "spider" }, any_monster = false, qty = 10, progress = 0, label = "..." }
--   expedition: { kind = "expedition", qty = 1, progress = 0, label = "..." }

local function clone_objectives(objs)
  local out = {}
  for _, o in ipairs(objs or {}) do
    local cp = {
      kind = o.kind,
      qty = o.qty or 1,
      progress = o.progress or 0,
      label = resolve_text(o.label),
      any_monster = o.any_monster == true,
    }
    if type(o.any_of) == "table" then
      cp.any_of = {}
      for _, id in ipairs(o.any_of) do
        table.insert(cp.any_of, id)
      end
    elseif type(o.item_id) == "string" then
      cp.any_of = { o.item_id }
    end
    if type(o.species) == "table" then
      cp.species = {}
      for _, sp in ipairs(o.species) do
        table.insert(cp.species, sp)
      end
    end
    if type(o.species_weights) == "table" then
      cp.species_weights = {}
      for k, v in pairs(o.species_weights) do
        cp.species_weights[k] = v
      end
    end
    if type(o.id_patterns) == "table" then
      cp.id_patterns = {}
      for _, pat in ipairs(o.id_patterns) do
        table.insert(cp.id_patterns, pat)
      end
    end
    table.insert(out, cp)
  end
  return out
end

local function clone_rewards(rewards)
  local out = {}
  for _, r in ipairs(rewards or {}) do
    table.insert(out, {
      id = r.id,
      qty = r.qty or 1,
    })
  end
  return out
end

local function instantiate_commission(spec, prof)
  if not spec then return nil end
  return {
    id = spec.id,
    title = resolve_text(spec.title),
    desc = resolve_text(spec.desc),
    giver_id = prof.id,
    giver_name = prof.name,
    is_special = spec.is_special == true,
    special_kind = spec.special_kind or "",
    species_id = spec.species_id or "",
    chain_id = spec.chain_id or "",
    stage = spec.stage or 0,
    max_stage = spec.max_stage or 0,
    trust_req = spec.trust_req or 0,
    trust_gain = spec.trust_gain or 5,
    skill_train = spec.skill_train or nil,
    objectives = clone_objectives(spec.objectives),
    rewards = clone_rewards(spec.rewards),
    morale_bonus = spec.morale_bonus or 0,
    reward_effect = spec.reward_effect or nil,
    reward_effect_hours = spec.reward_effect_hours or 0,
    offer_line = resolve_text(spec.offer_line),
    progress_line = resolve_text(spec.progress_line),
    complete_line = resolve_text(spec.complete_line),
    accepted_day = get_current_day(),
  }
end

function commissions.get_objective_progress(obj, player)
  if not obj then return 0, 1, false end
  local target = math.max(1, obj.qty or 1)
  if obj.kind == "deliver" then
    local have = 0
    if player and type(obj.any_of) == "table" then
      for _, item_id in ipairs(obj.any_of) do
        have = have + commissions.count_player_item(player, item_id)
      end
    end
    return have, target, have >= target
  else
    local cur = math.max(0, obj.progress or 0)
    return cur, target, cur >= target
  end
end

function commissions.is_commission_ready(comm, player)
  if not comm or type(comm.objectives) ~= "table" or #comm.objectives == 0 then
    return false
  end
  for _, obj in ipairs(comm.objectives) do
    local _, _, done = commissions.get_objective_progress(obj, player)
    if not done then
      return false
    end
  end
  return true
end

local function format_objective_line(obj, player)
  local cur, target, done = commissions.get_objective_progress(obj, player)
  local mark = done and "[OK]" or "[  ]"
  local shown_cur = math.min(cur, target)
  if obj.kind == "deliver" then
    local item_names = {}
    for _, iid in ipairs(obj.any_of or {}) do
      table.insert(item_names, get_item_display_name(iid, 1))
    end
    local label = (obj.label and obj.label ~= "") and obj.label or table.concat(item_names, " / ")
    return string.format("%s %s (%d/%d)", mark, label, cur, target)
  else
    local label = (obj.label and obj.label ~= "") and obj.label or locale.gettext("Complete objective")
    return string.format("%s %s (%d/%d)", mark, label, shown_cur, target)
  end
end

local function format_rewards_summary(comm)
  local parts = {}
  for _, r in ipairs(comm.rewards or {}) do
    table.insert(parts, string.format("%s x%d", get_item_display_name(r.id, r.qty), r.qty))
  end
  if (comm.trust_gain or 0) > 0 then
    table.insert(parts, string.format(locale.gettext("Trust +%d"), comm.trust_gain))
  end
  return table.concat(parts, ", ")
end

local function format_commission_details(comm, player)
  if not comm then return "" end
  local lines = {}
  if comm.stage and comm.stage > 0 and comm.max_stage and comm.max_stage > 0 then
    table.insert(lines, string.format(locale.gettext("[Bond Quest %d/%d] %s"), comm.stage, comm.max_stage, comm.title))
  else
    table.insert(lines, comm.title)
  end
  if comm.desc and comm.desc ~= "" then
    table.insert(lines, comm.desc)
  end
  table.insert(lines, "")
  table.insert(lines, locale.gettext("Objectives:"))
  for _, obj in ipairs(comm.objectives or {}) do
    table.insert(lines, "  " .. format_objective_line(obj, player))
  end
  table.insert(lines, "")
  table.insert(lines, string.format(locale.gettext("Rewards: %s"), format_rewards_summary(comm)))
  return table.concat(lines, "\n")
end

-- ==================== BASE ROLE COMMISSION POOLS (100% CLEAN) ====================

local ROLE_COMMISSIONS = {
  maid = {
    {
      id = "maid_pantry_staples",
      min_trust = 0,
      title = function() return locale.gettext("Kitchen Pantry Restock") end,
      desc = function() return locale.gettext("Bring back baking and seasoning staples so the sanctuary dining table stays warm and fragrant.") end,
      objectives = {
        {
          kind = "deliver",
          any_of = { "flour", "sugar", "salt", "cooking_oil" },
          qty = 8,
          label = function() return locale.gettext("Flour / Sugar / Salt / Cooking Oil (combined)") end,
        },
      },
      rewards = {
        { id = "skyisland_material_token", qty = 18 },
        { id = "skyisland_maid_bento", qty = 1 },
      },
      trust_gain = 5,
      skill_train = { "cooking" },
      morale_bonus = 10,
    },
    {
      id = "maid_laundry_tailor",
      min_trust = 0,
      title = function() return locale.gettext("Sanctuary Linen & Mending Supplies") end,
      desc = function() return locale.gettext("Gather soap, detergent, or fresh rags and thread to keep quarters spotless and expedition armor mended.") end,
      objectives = {
        {
          kind = "deliver",
          any_of = { "soap", "detergent" },
          qty = 4,
          label = function() return locale.gettext("Soap or Detergent") end,
        },
        {
          kind = "deliver",
          any_of = { "rag", "thread" },
          qty = 6,
          label = function() return locale.gettext("Rags or Thread") end,
        },
      },
      rewards = {
        { id = "skyisland_material_token", qty = 22 },
        { id = "skyisland_maid_bento", qty = 1 },
      },
      trust_gain = 6,
      skill_train = { "tailor" },
      morale_bonus = 10,
    },
    {
      id = "maid_tea_coffee",
      min_trust = 0,
      title = function() return locale.gettext("Afternoon Tea & Coffee Service") end,
      desc = function() return locale.gettext("Scavenge raw coffee powder or dried tea leaves from the surface for relaxing cloud-side tea breaks.") end,
      objectives = {
        {
          kind = "deliver",
          any_of = { "coffee_raw", "tea_raw", "tea" },
          qty = 6,
          label = function() return locale.gettext("Coffee Powder / Tea Leaves / Brewed Tea") end,
        },
      },
      rewards = {
        { id = "skyisland_material_token", qty = 20 },
        { id = "skyisland_warp_shard", qty = 1 },
      },
      trust_gain = 6,
      skill_train = { "cooking", "speech" },
      morale_bonus = 12,
    },
    {
      id = "maid_grand_banquet",
      min_trust = 10,
      title = function() return locale.gettext("[Trusted] Grand Homecoming Banquet Prep") end,
      desc = function() return locale.gettext("Collect hearty preserved proteins and clean water for a celebratory feast worthy of our growing island.") end,
      objectives = {
        {
          kind = "deliver",
          any_of = { "meat_canned", "can_spam", "can_tuna", "can_beans", "jerky" },
          qty = 4,
          label = function() return locale.gettext("Canned Meat / Tuna / Beans / Jerky") end,
        },
        {
          kind = "deliver",
          any_of = { "water_clean" },
          qty = 4,
          label = function() return locale.gettext("Clean Water") end,
        },
      },
      rewards = {
        { id = "skyisland_material_token", qty = 35 },
        { id = "skyisland_warp_shard", qty = 2 },
        { id = "skyisland_maid_bento", qty = 2 },
      },
      trust_gain = 8,
      skill_train = { "cooking", "tailor" },
      morale_bonus = 20,
    },
  },

  gardener = {
    {
      id = "gardener_seeds",
      min_trust = 0,
      title = function() return locale.gettext("Heirloom Seed Collection") end,
      desc = function() return locale.gettext("Bring back viable crop seeds from surface farms or homes to diversify the South Greenhouse beds.") end,
      objectives = {
        {
          kind = "deliver",
          any_of = { "seed_tomato", "seed_wheat", "seed_corn", "seed_carrot", "seed_potato_raw", "seed_pumpkin", "seed_lettuce" },
          qty = 6,
          label = function() return locale.gettext("Any Crop Seeds (combined)") end,
        },
      },
      rewards = {
        { id = "skyisland_material_token", qty = 20 },
        { id = "strawberries", qty = 4 },
        { id = "wild_herbs", qty = 4 },
      },
      trust_gain = 5,
      skill_train = { "survival" },
    },
    {
      id = "gardener_fertilizer",
      min_trust = 0,
      title = function() return locale.gettext("Greenhouse Soil Enrichment") end,
      desc = function() return locale.gettext("Recover commercial fertilizer so the sky soil yields lush, fast-growing harvests.") end,
      objectives = {
        {
          kind = "deliver",
          any_of = { "fertilizer_commercial" },
          qty = 10,
          label = function() return locale.gettext("Commercial Fertilizer") end,
        },
      },
      rewards = {
        { id = "skyisland_material_token", qty = 24 },
        { id = "skyisland_warp_shard", qty = 1 },
      },
      trust_gain = 6,
      skill_train = { "survival", "cooking" },
    },
    {
      id = "gardener_jars",
      min_trust = 0,
      title = function() return locale.gettext("Glassware for Preserves & Seedlings") end,
      desc = function() return locale.gettext("Collect intact glass jars or glass bottles for canning berries and propagating delicate herbs.") end,
      objectives = {
        {
          kind = "deliver",
          any_of = { "jar_glass_sealed", "bottle_glass" },
          qty = 3,
          label = function() return locale.gettext("Glass Jars or Glass Bottles") end,
        },
      },
      rewards = {
        { id = "skyisland_material_token", qty = 18 },
        { id = "blueberries", qty = 4 },
        { id = "thyme", qty = 3 },
      },
      trust_gain = 5,
      skill_train = { "survival" },
    },
    {
      id = "gardener_blight_purge",
      min_trust = 10,
      title = function() return locale.gettext("[Trusted] Clear Surface Blight Threats") end,
      desc = function() return locale.gettext("Cull undead and fungal/plant monstrosities during your next expedition to stop blighted spores from spreading.") end,
      objectives = {
        {
          kind = "kill",
          species = { "ZOMBIE", "FUNGUS", "PLANT" },
          species_weights = { FUNGUS = 2, PLANT = 2, ZOMBIE = 1 },
          qty = 10,
          label = function() return locale.gettext("Defeat Surface Threats (Fungal/Plant x2, Zombies x1)") end,
        },
      },
      rewards = {
        { id = "skyisland_material_token", qty = 32 },
        { id = "skyisland_warp_shard", qty = 2 },
      },
      trust_gain = 8,
      skill_train = { "survival", "cooking" },
    },
  },

  technician = {
    {
      id = "tech_electronics",
      min_trust = 0,
      title = function() return locale.gettext("Precision Electronics Salvage") end,
      desc = function() return locale.gettext("Bring back electronic scrap, RAM, processors, or power supplies for workshop upgrades.") end,
      objectives = {
        {
          kind = "deliver",
          any_of = { "e_scrap", "RAM", "processor", "power_supply" },
          qty = 5,
          label = function() return locale.gettext("Electronic Scrap / RAM / Processor / Power Supply") end,
        },
      },
      rewards = {
        { id = "skyisland_material_token", qty = 22 },
        { id = "medium_disposable_cell", qty = 2 },
      },
      trust_gain = 5,
      skill_train = { "electronics" },
    },
    {
      id = "tech_ordnance",
      min_trust = 0,
      title = function() return locale.gettext("Ordnance & Reloading Stock") end,
      desc = function() return locale.gettext("Recover gunpowder or common ammunition so the workshop can calibrate fresh ballistic loads.") end,
      objectives = {
        {
          kind = "deliver",
          any_of = { "gunpowder", "9mm", "556", "shot_00" },
          qty = 30,
          label = function() return locale.gettext("Gunpowder / 9mm / 5.56 / 00 Buckshot (combined)") end,
        },
      },
      rewards = {
        { id = "skyisland_material_token", qty = 25 },
        { id = "skyisland_warp_shard", qty = 1 },
      },
      trust_gain = 6,
      skill_train = { "fabrication", "mechanics" },
    },
    {
      id = "tech_adhesives",
      min_trust = 0,
      title = function() return locale.gettext("Workbench Maintenance Supplies") end,
      desc = function() return locale.gettext("Gather duct tape, solder wire, or scrap metal to keep our fabrication rigs running smoothly.") end,
      objectives = {
        {
          kind = "deliver",
          any_of = { "duct_tape", "solder_wire", "scrap" },
          qty = 20,
          label = function() return locale.gettext("Duct Tape / Solder Wire / Scrap Metal (combined)") end,
        },
      },
      rewards = {
        { id = "skyisland_material_token", qty = 20 },
        { id = "1st_aid", qty = 1 },
      },
      trust_gain = 5,
      skill_train = { "fabrication", "mechanics" },
    },
    {
      id = "tech_medical_cache",
      min_trust = 10,
      title = function() return locale.gettext("[Trusted] Field Trauma & Sterile Kit Assembly") end,
      desc = function() return locale.gettext("Secure antiseptic and bandages from surface clinics so the workshop can assemble sterile expedition kits.") end,
      objectives = {
        {
          kind = "deliver",
          any_of = { "disinfectant", "chem_ethanol" },
          qty = 3,
          label = function() return locale.gettext("Disinfectant or Ethanol") end,
        },
        {
          kind = "deliver",
          any_of = { "bandages", "1st_aid" },
          qty = 3,
          label = function() return locale.gettext("Bandages or First Aid Kits") end,
        },
      },
      rewards = {
        { id = "skyisland_material_token", qty = 35 },
        { id = "skyisland_warp_shard", qty = 2 },
        { id = "1st_aid", qty = 1 },
      },
      trust_gain = 8,
      skill_train = { "firstaid", "electronics" },
    },
  },

  dispatcher = {
    {
      id = "disp_zombie_sweep",
      min_trust = 0,
      title = function() return locale.gettext("Forward Perimeter Sweep") end,
      desc = function() return locale.gettext("Eliminate undead threats during an expedition to keep our warp insertion corridors clear.") end,
      objectives = {
        {
          kind = "kill",
          species = { "ZOMBIE" },
          qty = 10,
          label = function() return locale.gettext("Eliminate Zombies on Expedition") end,
        },
      },
      rewards = {
        { id = "skyisland_material_token", qty = 24 },
        { id = "9mm", qty = 30 },
      },
      trust_gain = 6,
      skill_train = { "gun", "melee" },
    },
    {
      id = "disp_med_kit",
      min_trust = 0,
      title = function() return locale.gettext("Field Med-Pouch Replenishment") end,
      desc = function() return locale.gettext("Bring back painkillers, antibiotics, or bandages for our background dispatch teams.") end,
      objectives = {
        {
          kind = "deliver",
          any_of = { "aspirin", "antibiotics", "bandages", "1st_aid" },
          qty = 6,
          label = function() return locale.gettext("Aspirin / Antibiotics / Bandages / First Aid Kits") end,
        },
      },
      rewards = {
        { id = "skyisland_material_token", qty = 22 },
        { id = "skyisland_warp_shard", qty = 1 },
      },
      trust_gain = 5,
      skill_train = { "firstaid", "survival" },
    },
    {
      id = "disp_safe_recon",
      min_trust = 0,
      title = function() return locale.gettext("Safe Surface Recon & Extraction") end,
      desc = function() return locale.gettext("Complete a successful surface expedition and extract safely back to the Sky Island with fresh recon telemetry.") end,
      objectives = {
        {
          kind = "expedition",
          qty = 1,
          label = function() return locale.gettext("Complete Safe Expedition Extraction") end,
        },
      },
      rewards = {
        { id = "skyisland_material_token", qty = 28 },
        { id = "skyisland_warp_shard", qty = 2 },
      },
      trust_gain = 7,
      skill_train = { "dodge", "survival" },
    },
    {
      id = "disp_elite_hunt",
      min_trust = 10,
      title = function() return locale.gettext("[Trusted] High-Intensity Combat Sweep") end,
      desc = function() return locale.gettext("Cut down 20 hostile creatures on surface raids to chart safer high-tier rift routes.") end,
      objectives = {
        {
          kind = "kill",
          any_monster = true,
          qty = 20,
          label = function() return locale.gettext("Defeat Any Hostile Creatures on Expedition") end,
        },
      },
      rewards = {
        { id = "skyisland_material_token", qty = 40 },
        { id = "skyisland_warp_shard", qty = 3 },
      },
      trust_gain = 9,
      skill_train = { "melee", "gun", "dodge" },
    },
  },

  unassigned = {
    {
      id = "standby_settle_in",
      min_trust = 0,
      title = function() return locale.gettext("Settling-In Rations") end,
      desc = function() return locale.gettext("Help a newly arrived island resident settle in with some clean drinking water or simple rations.") end,
      objectives = {
        {
          kind = "deliver",
          any_of = { "water_clean", "jerky", "can_beans", "oatmeal" },
          qty = 4,
          label = function() return locale.gettext("Clean Water / Jerky / Canned Beans / Oatmeal") end,
        },
      },
      rewards = {
        { id = "skyisland_material_token", qty = 18 },
      },
      trust_gain = 5,
      skill_train = { "survival" },
    },
    {
      id = "standby_cozy_night",
      min_trust = 0,
      title = function() return locale.gettext("Cozy Quarters Comfort") end,
      desc = function() return locale.gettext("Bring a blanket, candle, or warm tea so the island quarters feel truly like home.") end,
      objectives = {
        {
          kind = "deliver",
          any_of = { "blanket", "candle", "tea_raw", "tea" },
          qty = 2,
          label = function() return locale.gettext("Blanket / Candle / Tea") end,
        },
      },
      rewards = {
        { id = "skyisland_material_token", qty = 20 },
      },
      trust_gain = 5,
      skill_train = { "speech" },
    },
    {
      id = "standby_first_raid",
      min_trust = 0,
      title = function() return locale.gettext("Tales From Beyond the Clouds") end,
      desc = function() return locale.gettext("Return safely from an expedition so we can celebrate your homecoming together.") end,
      objectives = {
        {
          kind = "expedition",
          qty = 1,
          label = function() return locale.gettext("Return Safely From an Expedition") end,
        },
      },
      rewards = {
        { id = "skyisland_material_token", qty = 22 },
        { id = "skyisland_warp_shard", qty = 1 },
      },
      trust_gain = 6,
      skill_train = { "survival" },
    },
  },
}

-- ==================== COMMISSION RESOLUTION & OFFERING ====================

-- Cooldown resets either on a new in-game day OR after winning an expedition
local function is_on_cooldown(rec, storage)
  if not rec then return false end
  local today = get_current_day()
  local raids_won = (storage and storage.raids_won) or 0
  if (rec.last_completed_day or -999) < today then
    return false
  end
  if (rec.last_completed_raid_won or -999) < raids_won then
    return false
  end
  return true
end

local function query_extension_offer(npc, prof, storage, force_reroll)
  for _, provider in ipairs(EXT_COMMISSION_PROVIDERS) do
    local ok, spec = pcall(provider, npc, prof, storage, force_reroll)
    if ok and type(spec) == "table" then
      return spec
    end
  end
  return nil
end

local function pick_role_commission_spec(prof, rec, force_reroll)
  local role = (prof and prof.role) or "unassigned"
  local pool = ROLE_COMMISSIONS[role] or ROLE_COMMISSIONS.unassigned
  local trust = (prof and prof.trust) or 0

  local eligible = {}
  for _, spec in ipairs(pool) do
    if trust >= (spec.min_trust or 0) then
      table.insert(eligible, spec)
    end
  end
  if #eligible == 0 then
    eligible = pool
  end

  if force_reroll and #eligible > 1 and rec and rec.last_offer_key then
    local filtered = {}
    for _, spec in ipairs(eligible) do
      if spec.id ~= rec.last_offer_key then
        table.insert(filtered, spec)
      end
    end
    if #filtered > 0 then
      eligible = filtered
    end
  end

  local picked = eligible[gapi.rng(1, #eligible)]
  return picked
end

-- Returns state:
--   "ready"    -> active commission is complete and ready to turn in
--   "active"   -> active commission in progress
--   "locked"   -> extension special quest chain exists, waiting for higher trust (with fallback/info)
--   "cooldown" -> already completed a commission this day/raid cycle
--   "offer"    -> a fresh commission is ready to be accepted
function commissions.get_resident_commission_state(npc, prof, storage, player)
  ensure_comm_state(storage)
  local rec = ensure_resident_record(storage, prof.id)
  if not rec then
    return "cooldown", nil, nil
  end

  if rec.active then
    -- Keep giver display name synchronized
    rec.active.giver_name = prof.name
    if commissions.is_commission_ready(rec.active, player) then
      return "ready", rec.active, nil
    else
      return "active", rec.active, nil
    end
  end

  if is_on_cooldown(rec, storage) then
    return "cooldown", nil, nil
  end

  -- Check optional add-on provider first (e.g. Monster-Girl 3-stage Bond Quest chains)
  local ext_spec = query_extension_offer(npc, prof, storage, false)
  if ext_spec then
    if ext_spec.locked then
      -- Locked special stage (e.g. waiting for higher trust): still allow normal role commission
      -- if ext_spec.allow_daily_fallback is true; otherwise show locked info.
      if not ext_spec.allow_daily_fallback then
        return "locked", nil, ext_spec
      end
    else
      local inst = instantiate_commission(ext_spec, prof)
      rec.offered = inst
      rec.last_offer_key = inst.id
      return "offer", inst, ext_spec
    end
  end

  -- Check cached role offer matches current role
  if rec.offered and rec.offered.role_tag == (prof.role or "unassigned") and not rec.offered.is_special then
    return "offer", rec.offered, ext_spec
  end

  local spec = pick_role_commission_spec(prof, rec, false)
  local inst = instantiate_commission(spec, prof)
  if inst then
    inst.role_tag = prof.role or "unassigned"
    rec.offered = inst
    rec.last_offer_key = inst.id
  end
  return "offer", inst, ext_spec
end

function commissions.reroll_offer(npc, prof, storage)
  ensure_comm_state(storage)
  local rec = ensure_resident_record(storage, prof.id)
  if not rec or rec.active then return nil end

  local ext_spec = query_extension_offer(npc, prof, storage, true)
  if ext_spec and not ext_spec.locked then
    local inst = instantiate_commission(ext_spec, prof)
    rec.offered = inst
    rec.last_offer_key = inst.id
    return inst
  end

  local spec = pick_role_commission_spec(prof, rec, true)
  local inst = instantiate_commission(spec, prof)
  if inst then
    inst.role_tag = prof.role or "unassigned"
    rec.offered = inst
    rec.last_offer_key = inst.id
  end
  return inst
end

function commissions.accept_commission(npc, prof, storage)
  ensure_comm_state(storage)
  local rec = ensure_resident_record(storage, prof.id)
  if not rec then return false, nil end
  if rec.active then return false, rec.active end

  local player = gapi.get_avatar()
  local state, offer = commissions.get_resident_commission_state(npc, prof, storage, player)
  if state ~= "offer" or not offer then
    return false, nil
  end

  offer.accepted_day = get_current_day()
  rec.active = offer
  rec.offered = nil

  gapi.add_msg(string.format(
    locale.gettext("[Commission Accepted] %s — \"%s\""),
    prof.name, offer.title
  ))
  for _, obj in ipairs(offer.objectives or {}) do
    gapi.add_msg("  " .. format_objective_line(obj, player))
  end

  if residents_ref and residents_ref.helpers and type(residents_ref.helpers.sync_npc_talk_vars) == "function" then
    residents_ref.helpers.sync_npc_talk_vars(npc, storage)
  end
  return true, offer
end

function commissions.abandon_commission(npc, prof, storage)
  ensure_comm_state(storage)
  local rec = ensure_resident_record(storage, prof.id)
  if not rec or not rec.active then return false end

  local old_title = rec.active.title or ""
  rec.active = nil
  rec.offered = nil

  gapi.add_msg(string.format(
    locale.gettext("[Commission Abandoned] Cancelled %s's commission \"%s\"."),
    prof.name, old_title
  ))

  if npc and residents_ref and residents_ref.helpers and type(residents_ref.helpers.sync_npc_talk_vars) == "function" then
    residents_ref.helpers.sync_npc_talk_vars(npc, storage)
  end
  return true
end

function commissions.complete_commission(player, npc, prof, storage)
  if not player or not prof or not storage then return false end
  local st = ensure_comm_state(storage)
  local rec = ensure_resident_record(storage, prof.id)
  if not rec or not rec.active then return false end

  local comm = rec.active
  if not commissions.is_commission_ready(comm, player) then
    gapi.add_msg(string.format(
      locale.gettext("[Commission Incomplete] You haven't met all objectives for %s's commission \"%s\" yet."),
      prof.name, comm.title
    ))
    return false
  end

  -- 1. Consume required delivery items across any_of options cleanly
  for _, obj in ipairs(comm.objectives or {}) do
    if obj.kind == "deliver" then
      local remaining = math.max(1, obj.qty or 1)
      for _, iid in ipairs(obj.any_of or {}) do
        if remaining <= 0 then break end
        local avail = commissions.count_player_item(player, iid)
        if avail > 0 then
          local take = math.min(avail, remaining)
          if commissions.consume_player_item(player, iid, take) then
            remaining = remaining - take
          end
        end
      end
      if remaining > 0 then
        gapi.add_msg(locale.gettext("[Commission] Could not consume all required items. Make sure they are not worn or locked."))
        return false
      end
    end
  end

  -- 2. Grant item rewards
  local reward_parts = {}
  for _, r in ipairs(comm.rewards or {}) do
    if commissions.grant_items(player, r.id, r.qty) then
      table.insert(reward_parts, string.format("%s x%d", get_item_display_name(r.id, r.qty), r.qty))
    end
  end

  -- 3. Grant Trust, skill training, morale & optional effect
  local trust_gain = comm.trust_gain or 5
  prof.trust = (prof.trust or 0) + trust_gain
  table.insert(reward_parts, string.format(locale.gettext("Trust +%d"), trust_gain))

  if npc and comm.skill_train then
    train_npc_skills(npc, comm.skill_train, 55)
  end

  if (comm.morale_bonus or 0) > 0 and residents_ref and residents_ref.helpers
    and type(residents_ref.helpers.apply_morale_safe) == "function" then
    residents_ref.helpers.apply_morale_safe(player, "morale_feeling_good", comm.morale_bonus, comm.morale_bonus + 15, 12, 6)
  end

  if comm.reward_effect and comm.reward_effect ~= "" and type(player.add_effect) == "function" then
    local hrs = math.max(1, comm.reward_effect_hours or 6)
    pcall(function()
      player:add_effect(EffectTypeId.new(comm.reward_effect), TimeDuration.from_hours(hrs))
    end)
  end

  -- 4. Update completion counters & cooldown markers
  rec.active = nil
  rec.offered = nil
  rec.completed_count = (rec.completed_count or 0) + 1
  rec.last_completed_day = get_current_day()
  rec.last_completed_raid_won = storage.raids_won or 0
  st.total_completed = (st.total_completed or 0) + 1

  gapi.add_msg(string.format(
    locale.gettext("[Commission Completed!] %s — \"%s\"! Received: %s"),
    prof.name, comm.title, table.concat(reward_parts, ", ")
  ))

  -- 5. Fire optional add-on completion hooks (e.g. Monster-Girl Bond Mastery unlock)
  for _, hook_fn in ipairs(EXT_COMPLETION_HOOKS) do
    pcall(hook_fn, player, npc, prof, comm, storage)
  end

  if npc and residents_ref and residents_ref.helpers and type(residents_ref.helpers.sync_npc_talk_vars) == "function" then
    residents_ref.helpers.sync_npc_talk_vars(npc, storage)
  end

  return true
end

-- ==================== GAME EVENT HOOKS ====================

local function match_kill_objective(obj, mon)
  if not obj or obj.kind ~= "kill" or not mon then return 0 end
  if obj.any_monster then
    return 1
  end

  local best_weight = 0

  -- Check weighted or unweighted BN Monster species via SpeciesTypeId
  if type(mon.in_species) == "function" then
    if type(obj.species_weights) == "table" then
      for sp_name, weight in pairs(obj.species_weights) do
        local ok_sp, matched = pcall(function()
          return mon:in_species(SpeciesTypeId.new(sp_name))
        end)
        if ok_sp and matched and type(weight) == "number" and weight > best_weight then
          best_weight = weight
        end
      end
    end
    if best_weight == 0 and type(obj.species) == "table" then
      for _, sp_name in ipairs(obj.species) do
        local ok_sp, matched = pcall(function()
          return mon:in_species(SpeciesTypeId.new(sp_name))
        end)
        if ok_sp and matched then
          best_weight = 1
          break
        end
      end
    end
  end

  -- Check optional monster type ID substring patterns
  if best_weight == 0 and type(obj.id_patterns) == "table" and type(mon.get_type) == "function" then
    local ok_t, tid = pcall(function() return mon:get_type():str() end)
    if ok_t and type(tid) == "string" then
      local lower_id = tid:lower()
      for _, pat in ipairs(obj.id_patterns) do
        if lower_id:find(pat:lower(), 1, true) then
          best_weight = 1
          break
        end
      end
    end
  end

  return best_weight
end

-- Hook: called on_mon_death during expeditions
function commissions.on_mon_death(params, storage)
  if not params or not params.mon or not storage or not storage.is_away_from_home then
    return nil
  end

  -- Accept kills by player, player's allied NPC companions, or environmental/trap kills while on raid
  local killer = params.killer
  if killer ~= nil then
    local ok_av, is_av = pcall(function() return type(killer.is_avatar) == "function" and killer:is_avatar() end)
    local ok_ally, is_ally = pcall(function()
      return type(killer.is_npc) == "function" and killer:is_npc()
        and killer:as_npc() and killer:as_npc():is_player_ally()
    end)
    if not (ok_av and is_av) and not (ok_ally and is_ally) then
      -- Also allow player-friendly summoned/pet monsters
      local ok_f, is_friendly_mon = pcall(function()
        return type(killer.is_monster) == "function" and killer:is_monster()
          and killer:as_monster() and (killer:as_monster().friendly or 0) > 0
      end)
      if not (ok_f and is_friendly_mon) then
        return nil
      end
    end
  end

  local st = ensure_comm_state(storage)
  local mon = params.mon
  local player = gapi.get_avatar()

  for _, rec in pairs(st.by_resident) do
    local comm = rec and rec.active
    if comm and type(comm.objectives) == "table" then
      for _, obj in ipairs(comm.objectives) do
        if obj.kind == "kill" then
          local target = math.max(1, obj.qty or 1)
          local prev = obj.progress or 0
          if prev < target then
            local gain = match_kill_objective(obj, mon)
            if gain > 0 then
              local now = math.min(target, prev + gain)
              obj.progress = now
              if now >= target then
                if commissions.is_commission_ready(comm, player) then
                  gapi.add_msg(string.format(
                    locale.gettext("[Commission Ready!] %s's \"%s\" hunting goal is complete (%d/%d)! Turn it in back on the Sky Island!"),
                    comm.giver_name or locale.gettext("Resident"), comm.title, now, target
                  ))
                else
                  gapi.add_msg(string.format(
                    locale.gettext("[Commission Progress] %s — %s (%d/%d, Done!)"),
                    comm.giver_name or locale.gettext("Resident"), obj.label, now, target
                  ))
                end
              elseif now == 1 or now % 5 == 0 or (target - now) <= 2 then
                gapi.add_msg(string.format(
                  locale.gettext("[Commission Progress] %s — %s (%d/%d)"),
                  comm.giver_name or locale.gettext("Resident"), obj.label, now, target
                ))
              end
            end
          end
        end
      end
    end
  end

  return nil
end

-- Hook: called when player safely extracts home from an expedition
function commissions.on_expedition_return(storage)
  if not storage then return end
  local st = ensure_comm_state(storage)
  local player = gapi.get_avatar()

  for _, rec in pairs(st.by_resident) do
    local comm = rec and rec.active
    if comm and type(comm.objectives) == "table" then
      for _, obj in ipairs(comm.objectives) do
        if obj.kind == "expedition" then
          local target = math.max(1, obj.qty or 1)
          local prev = obj.progress or 0
          if prev < target then
            local now = math.min(target, prev + 1)
            obj.progress = now
            if now >= target and commissions.is_commission_ready(comm, player) then
              gapi.add_msg(string.format(
                locale.gettext("[Commission Ready!] %s's \"%s\" is ready to turn in!"),
                comm.giver_name or locale.gettext("Resident"), comm.title
              ))
            end
          end
        end
      end
    end
  end
end

-- ==================== SIDEBAR & SUMMARY HELPERS ====================

function commissions.count_active_and_ready(storage, player)
  local st = ensure_comm_state(storage)
  local active_n = 0
  local ready_n = 0
  for _, rec in pairs(st.by_resident) do
    if rec and rec.active then
      active_n = active_n + 1
      if commissions.is_commission_ready(rec.active, player) then
        ready_n = ready_n + 1
      end
    end
  end
  return active_n, ready_n
end

function commissions.get_sidebar_snippet(storage)
  if not storage then return nil end
  local player = gapi.get_avatar()
  local active_n, ready_n = commissions.count_active_and_ready(storage, player)
  if active_n == 0 then return nil end
  if ready_n == active_n then
    return string.format(locale.gettext("Comm:%d READY!"), ready_n)
  elseif ready_n > 0 then
    return string.format(locale.gettext("Comm:%d/%d Ready"), ready_n, active_n)
  else
    return string.format(locale.gettext("Comm:%d Active"), active_n)
  end
end

-- ==================== DIALOGUE INTEGRATION ====================

function commissions.sync_npc_talk_vars(npc, prof, storage)
  if not npc or not prof or not storage or type(npc.set_value) ~= "function" then return end
  local player = gapi.get_avatar()
  local state, comm, ext_meta = commissions.get_resident_commission_state(npc, prof, storage, player)

  -- Map state cleanly into npctalk_var_skyisland_res_* variables
  local comm_state = state
  local is_special = false
  if comm and comm.is_special then
    is_special = true
  elseif ext_meta and ext_meta.is_special then
    is_special = true
  end

  local stage_val = "0"
  if comm and comm.stage and comm.stage > 0 then
    stage_val = tostring(comm.stage)
  elseif ext_meta and ext_meta.stage and ext_meta.stage > 0 then
    stage_val = tostring(ext_meta.stage)
  end

  npc:set_value("npctalk_var_skyisland_res_comm_state", comm_state)
  npc:set_value("npctalk_var_skyisland_res_comm_special", is_special and "yes" or "no")
  npc:set_value("npctalk_var_skyisland_res_comm_stage", stage_val)
end

-- Handles base TALK_SKYISLAND_COMM_* dialogue options inside vanilla BN dialogue UI
function commissions.handle_dialogue_topic(topic, player, npc, prof, storage)
  if not topic or not prof or not storage then return false end

  if topic == "TALK_SKYISLAND_COMM_ENTRY" or topic == "TALK_SKYISLAND_SPECIES_COMM_ENTRY" then
    local state, comm, ext_meta = commissions.get_resident_commission_state(npc, prof, storage, player)
    if state == "offer" and comm then
      gapi.add_msg(string.format(locale.gettext("=== Commission Offered by %s ==="), prof.name))
      gapi.add_msg(format_commission_details(comm, player))
      if comm.offer_line and comm.offer_line ~= "" then
        gapi.add_msg(string.format("%s: \"%s\"", prof.name, comm.offer_line))
      end
    elseif (state == "active" or state == "ready") and comm then
      gapi.add_msg(string.format(locale.gettext("=== Active Commission from %s ==="), prof.name))
      gapi.add_msg(format_commission_details(comm, player))
      if comm.progress_line and comm.progress_line ~= "" then
        gapi.add_msg(string.format("%s: \"%s\"", prof.name, comm.progress_line))
      end
    elseif state == "locked" and ext_meta then
      gapi.add_msg(string.format(
        locale.gettext("[Bond Quest Locked] %s's next personal story quest \"%s\" unlocks at Trust %d (Current Trust: %d)."),
        prof.name, resolve_text(ext_meta.title), ext_meta.trust_req or 15, prof.trust or 0
      ))
    elseif state == "cooldown" then
      gapi.add_msg(string.format(
        locale.gettext("[Commissions] You already completed %s's commission for this cycle. Return from a new expedition or wait until tomorrow for a new request!"),
        prof.name
      ))
    end
    return true
  elseif topic == "TALK_SKYISLAND_COMM_ACCEPT" or topic == "TALK_SKYISLAND_SPECIES_COMM_ACCEPT" then
    commissions.accept_commission(npc, prof, storage)
    return true
  elseif topic == "TALK_SKYISLAND_COMM_REROLL" then
    local new_offer = commissions.reroll_offer(npc, prof, storage)
    if new_offer then
      gapi.add_msg(string.format(locale.gettext("=== New Commission Offered by %s ==="), prof.name))
      gapi.add_msg(format_commission_details(new_offer, player))
    end
    commissions.sync_npc_talk_vars(npc, prof, storage)
    return true
  elseif topic == "TALK_SKYISLAND_COMM_TURNIN" or topic == "TALK_SKYISLAND_SPECIES_COMM_TURNIN" then
    local rec = ensure_resident_record(storage, prof.id)
    local complete_line = rec and rec.active and rec.active.complete_line or ""
    if commissions.complete_commission(player, npc, prof, storage) then
      if complete_line ~= "" then
        gapi.add_msg(string.format("%s: \"%s\"", prof.name, complete_line))
      end
    end
    return true
  elseif topic == "TALK_SKYISLAND_COMM_ABANDON" or topic == "TALK_SKYISLAND_SPECIES_COMM_ABANDON" then
    commissions.abandon_commission(npc, prof, storage)
    return true
  end

  return false
end

-- ==================== HEART RESIDENT COMMISSION BOARD UI ====================

local function show_resident_commission_detail(player, entry, storage)
  local npc = entry.npc
  local prof = entry.profile

  while true do
    local state, comm, ext_meta = commissions.get_resident_commission_state(npc, prof, storage, player)
    local rec = ensure_resident_record(storage, prof.id)

    local ui = UiList.new()
    ui:title(string.format(locale.gettext("Commission — %s (Trust: %d | Completed: %d)"), prof.name, prof.trust or 0, rec.completed_count or 0))
    ui:desc_enabled(true)

    local actions = {}
    local idx = 1

    if state == "ready" and comm then
      ui:text(format_commission_details(comm, player) .. "\n\n" .. locale.gettext("All objectives met! Ready to turn in now."))
      ui:add_w_desc(
        idx,
        locale.gettext("[TURN IN] Complete Commission & Claim Rewards"),
        locale.gettext("Hands over any required items and collects your rewards and Trust gain immediately.")
      )
      actions[idx] = "turnin"
      idx = idx + 1
    elseif state == "active" and comm then
      local extra_quote = (comm.progress_line and comm.progress_line ~= "") and ("\n\n\"" .. comm.progress_line .. "\"") or ""
      ui:text(format_commission_details(comm, player) .. extra_quote)
      ui:add_w_desc(
        idx,
        locale.gettext("Abandon Current Commission"),
        locale.gettext("Cancels this active commission so you can take a different request later.")
      )
      actions[idx] = "abandon"
      idx = idx + 1
    elseif state == "offer" and comm then
      local extra_quote = (comm.offer_line and comm.offer_line ~= "") and ("\n\n\"" .. comm.offer_line .. "\"") or ""
      ui:text(format_commission_details(comm, player) .. extra_quote)
      ui:add_w_desc(
        idx,
        locale.gettext("[ACCEPT] Take On This Commission"),
        locale.gettext("Accepts this resident's commission and begins tracking objectives immediately.")
      )
      actions[idx] = "accept"
      idx = idx + 1

      if not comm.is_special then
        ui:add_w_desc(
          idx,
          locale.gettext("Ask for a Different Request (Reroll)"),
          locale.gettext("Politely asks this resident if they have another task on their workstation list.")
        )
        actions[idx] = "reroll"
        idx = idx + 1
      end
    elseif state == "locked" and ext_meta then
      ui:text(string.format(
        locale.gettext("Next Personal Bond Quest: \"%s\"\nUnlocks at Trust %d (Current Trust: %d).\nKeep completing shifts, chatting, or interacting to deepen your bond!"),
        resolve_text(ext_meta.title), ext_meta.trust_req or 15, prof.trust or 0
      ))
    else
      ui:text(locale.gettext("You have already completed a commission for this resident in the current cycle.\nReturn safely from an expedition or wait until tomorrow to unlock a new request!"))
    end

    ui:add(idx, locale.gettext("Back"))
    local choice = ui:query()
    local act = actions[choice]
    if act == "accept" then
      commissions.accept_commission(npc, prof, storage)
    elseif act == "turnin" then
      local complete_line = comm and comm.complete_line or ""
      if commissions.complete_commission(player, npc, prof, storage) and complete_line ~= "" then
        gapi.add_msg(string.format("%s: \"%s\"", prof.name, complete_line))
      end
    elseif act == "abandon" then
      commissions.abandon_commission(npc, prof, storage)
    elseif act == "reroll" then
      commissions.reroll_offer(npc, prof, storage)
    else
      return
    end
  end
end

function commissions.show_board_menu(player, storage)
  if not residents_ref then return end
  local st = ensure_comm_state(storage)

  while true do
    local entries = residents_ref.get_resident_entries(storage)
    local active_n, ready_n = commissions.count_active_and_ready(storage, player)

    local ui = UiList.new()
    ui:title(string.format(
      locale.gettext("Resident Commission Board (Active: %d | Ready: %d | Total Done: %d)"),
      active_n, ready_n, st.total_completed or 0
    ))
    ui:desc_enabled(true)

    if #entries == 0 then
      ui:text(locale.gettext("No allied residents are currently living on your Sky Island.\nBring allies up to your sanctuary to receive personal commissions, extra tokens, Warp Shards, and Trust!"))
      ui:add(1, locale.gettext("Back"))
      ui:query()
      return
    end

    local status_lines = {
      locale.gettext("Take on personal commissions from your island residents! Cooldowns refresh every new day or whenever you extract safely from an expedition."),
    }
    for _, sp_fn in ipairs(EXT_STATUS_PROVIDERS) do
      local ok_s, line = pcall(sp_fn, storage, entries)
      if ok_s and type(line) == "string" and line ~= "" then
        table.insert(status_lines, line)
      end
    end
    ui:text(table.concat(status_lines, "\n"))

    local actions = {}
    local idx = 1

    -- Quick turn-in button if any commission is ready
    if ready_n > 0 then
      ui:add_w_desc(
        idx,
        string.format(locale.gettext("[CLAIM ALL READY] Turn In %d Completed Commission(s)"), ready_n),
        locale.gettext("Immediately turns in every commission whose objectives are currently fulfilled.")
      )
      actions[idx] = { kind = "claim_all" }
      idx = idx + 1
    end

    -- Optional extension board sections (e.g. Monster-Girl Bond Chronicles)
    for _, sec_fn in ipairs(EXT_BOARD_SECTIONS) do
      local ok_sec, sec = pcall(sec_fn, player, storage, entries)
      if ok_sec and type(sec) == "table" and sec.label and type(sec.handler) == "function" then
        ui:add_w_desc(idx, resolve_text(sec.label), resolve_text(sec.desc))
        actions[idx] = { kind = "ext_section", handler = sec.handler }
        idx = idx + 1
      end
    end

    -- Per-resident entries sorted so Ready -> Active -> Special Offer -> Offer -> Locked -> Cooldown
    local prio = { ready = 1, active = 2, offer = 3, locked = 4, cooldown = 5 }
    local rows = {}
    for _, entry in ipairs(entries) do
      local state, comm, ext_meta = commissions.get_resident_commission_state(entry.npc, entry.profile, storage, player)
      local p = prio[state] or 9
      if state == "offer" and comm and comm.is_special then
        p = 2.5
      end
      table.insert(rows, { entry = entry, state = state, comm = comm, ext_meta = ext_meta, prio = p })
    end
    table.sort(rows, function(a, b)
      if a.prio ~= b.prio then return a.prio < b.prio end
      return (a.entry.profile.name or "") < (b.entry.profile.name or "")
    end)

    for _, row in ipairs(rows) do
      local prof = row.entry.profile
      local state = row.state
      local comm = row.comm
      local tag, detail_title, desc

      if state == "ready" and comm then
        tag = locale.gettext("[READY!]")
        detail_title = comm.title
        desc = format_commission_details(comm, player)
      elseif state == "active" and comm then
        tag = locale.gettext("[IN PROGRESS]")
        detail_title = comm.title
        desc = format_commission_details(comm, player)
      elseif state == "offer" and comm then
        if comm.is_special and comm.stage and comm.stage > 0 then
          tag = string.format(locale.gettext("[BOND %d/%d]"), comm.stage, comm.max_stage or 3)
        else
          tag = locale.gettext("[AVAILABLE]")
        end
        detail_title = comm.title
        desc = format_commission_details(comm, player)
      elseif state == "locked" and row.ext_meta then
        tag = string.format(locale.gettext("[LOCKED: Trust %d]"), row.ext_meta.trust_req or 15)
        detail_title = resolve_text(row.ext_meta.title)
        desc = string.format(
          locale.gettext("Personal Bond Quest unlocks at Trust %d (Current: %d)."),
          row.ext_meta.trust_req or 15, prof.trust or 0
        )
      else
        tag = locale.gettext("[RESTING]")
        detail_title = locale.gettext("Next commission after expedition or tomorrow")
        desc = locale.gettext("You already completed this resident's commission for the current cycle.")
      end

      local label = string.format("%s %s — %s", tag, prof.name, detail_title)
      ui:add_w_desc(idx, label, desc)
      actions[idx] = { kind = "resident", entry = row.entry }
      idx = idx + 1
    end

    ui:add(idx, locale.gettext("Back"))
    local choice = ui:query()
    local act = actions[choice]
    if not act then
      return
    elseif act.kind == "claim_all" then
      local turned = 0
      for _, row in ipairs(rows) do
        if row.state == "ready" then
          local complete_line = row.comm and row.comm.complete_line or ""
          if commissions.complete_commission(player, row.entry.npc, row.entry.profile, storage) then
            turned = turned + 1
            if complete_line ~= "" then
              gapi.add_msg(string.format("%s: \"%s\"", row.entry.profile.name, complete_line))
            end
          end
        end
      end
      if turned == 0 then
        gapi.add_msg(locale.gettext("No ready commissions could be turned in."))
      end
    elseif act.kind == "ext_section" then
      pcall(act.handler, player, storage, entries)
    elseif act.kind == "resident" then
      show_resident_commission_detail(player, act.entry, storage)
    end
  end
end

-- Expose shared utility helpers for optional add-on mods
commissions.helpers = {
  ensure_comm_state = ensure_comm_state,
  ensure_resident_record = ensure_resident_record,
  get_item_display_name = get_item_display_name,
  format_commission_details = format_commission_details,
  format_rewards_summary = format_rewards_summary,
  count_player_item = commissions.count_player_item,
  consume_player_item = commissions.consume_player_item,
  grant_items = commissions.grant_items,
}

return commissions
