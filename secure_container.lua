-- Sky Islands BN Port - Secure Container System (Alpha -> Kappa)
-- Portable death-persistent secure storage using engine-serialized item variables.

local secure_container = {}
local util = require("util")

local SECURE_BOX_VAR = "skyisland_secure_box"

local TIERS = {
  { tier = 1, key = "alpha",   name = "Alpha",   capacity_ml = 500,  aura_id = "skyisland_secure_aura_alpha" },
  { tier = 2, key = "beta",    name = "Beta",    capacity_ml = 750,  aura_id = "skyisland_secure_aura_beta" },
  { tier = 3, key = "gamma",   name = "Gamma",   capacity_ml = 1000, aura_id = "skyisland_secure_aura_gamma" },
  { tier = 4, key = "epsilon", name = "Epsilon", capacity_ml = 1500, aura_id = "skyisland_secure_aura_epsilon" },
  { tier = 5, key = "kappa",   name = "Kappa",   capacity_ml = 2000, aura_id = "skyisland_secure_aura_kappa" },
}

local AURA_ITEM_IDS = {}
for _, t in ipairs(TIERS) do
  AURA_ITEM_IDS[t.aura_id] = true
end

secure_container.VAR_NAME = SECURE_BOX_VAR
secure_container.TIERS = TIERS

---@param item any
---@return boolean
function secure_container.is_aura_item(item)
  if not item or type(item.get_type) ~= "function" then
    return false
  end
  local id = item:get_type():str()
  return AURA_ITEM_IDS[id] == true
end

-- Ensure the player is wearing exactly one weightless Secure Container aura matching
-- their unlocked tier, upgrading in-place via Item:convert when advancing tiers.
---@param player any
---@param storage table
function secure_container.sync_aura(player, storage)
  if not player then return end
  local info = secure_container.get_tier_info(storage)
  local target_id = info and info.aura_id or nil

  -- Clean up any stray non-worn aura copies from inventory first.
  if type(player.all_items) == "function" and type(player.remove_item) == "function" then
    local stray = {}
    for _, item in ipairs(player:all_items(false)) do
      if secure_container.is_aura_item(item) then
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

  if not target_id then
    return
  end

  -- Check currently worn items for an existing secure container aura.
  if type(player.get_worn_items) == "function" then
    for _, worn in ipairs(player:get_worn_items()) do
      if secure_container.is_aura_item(worn) then
        local cur_id = worn:get_type():str()
        if cur_id == target_id then
          return
        end
        if type(worn.convert) == "function" then
          worn:convert(ItypeId.new(target_id))
          util.debug_log(string.format("Upgraded worn secure container aura: %s -> %s", cur_id, target_id))
          return
        end
      end
    end
  end

  -- Not worn yet: create and equip silently with zero move cost.
  if type(gapi.create_item) == "function" then
    local aura = gapi.create_item(ItypeId.new(target_id), 1)
    if aura then
      if type(player.wear_detached) == "function" then
        player:wear_detached(aura, false)
        util.debug_log("Equipped secure container aura via wear_detached: " .. target_id)
      elseif type(player.add_item) == "function" and type(player.wear) == "function" then
        player:add_item(aura)
        for _, item in ipairs(player:all_items(false)) do
          if item:get_type():str() == target_id then
            player:wear(item, false)
            break
          end
        end
      end
    end
  end
end

---@param item any
---@return boolean
function secure_container.is_protected(item)
  if not item or type(item.get_var_str) ~= "function" then
    return false
  end
  return item:get_var_str(SECURE_BOX_VAR, "") == "1"
end

---@param item any
---@param enabled boolean
function secure_container.set_protected(item, enabled)
  if not item then return end
  if enabled then
    if type(item.set_var_str) == "function" then
      item:set_var_str(SECURE_BOX_VAR, "1")
    end
  else
    if type(item.erase_var) == "function" then
      item:erase_var(SECURE_BOX_VAR)
    elseif type(item.set_var_str) == "function" then
      item:set_var_str(SECURE_BOX_VAR, "")
    end
  end
end

---@param storage table
---@return integer
function secure_container.get_tier(storage)
  if not storage then return 0 end
  local tier = storage.secure_container_tier or 0
  if tier < 0 then return 0 end
  if tier > #TIERS then return #TIERS end
  return tier
end

---@param storage table
---@return table|nil
function secure_container.get_tier_info(storage)
  local tier = secure_container.get_tier(storage)
  if tier <= 0 then return nil end
  return TIERS[tier]
end

---@param storage table
---@return integer
function secure_container.get_capacity_ml(storage)
  local info = secure_container.get_tier_info(storage)
  return info and info.capacity_ml or 0
end

---@param item any
---@return integer
function secure_container.get_item_volume_ml(item)
  if not item or type(item.volume) ~= "function" then
    return 0
  end
  local vol = item:volume(false)
  if type(vol) == "number" then
    return math.max(0, math.floor(vol))
  end
  if vol and type(vol.to_milliliter) == "function" then
    return math.max(0, vol:to_milliliter())
  end
  return 0
end

---@param item any
---@return string
local function item_label(item)
  if type(item.display_name) == "function" then
    return item:display_name(1)
  end
  if type(item.tname) == "function" then
    return item:tname(1, false, 0)
  end
  if type(item.get_type) == "function" then
    return item:get_type():str()
  end
  return locale.gettext("Unknown item")
end

---@param player any
---@return table
function secure_container.get_protected_items(player)
  local result = {}
  if not player or type(player.all_items) ~= "function" then
    return result
  end
  for _, item in ipairs(player:all_items(false)) do
    if secure_container.is_protected(item) then
      table.insert(result, item)
    end
  end
  return result
end

---@param player any
---@return integer
function secure_container.get_used_volume_ml(player)
  local total = 0
  for _, item in ipairs(secure_container.get_protected_items(player)) do
    total = total + secure_container.get_item_volume_ml(item)
  end
  return total
end

---@param storage table
---@return string|nil
function secure_container.get_sidebar_snippet(storage)
  local cap = secure_container.get_capacity_ml(storage)
  if cap <= 0 then return nil end
  local player = gapi.get_avatar()
  if not player then return nil end
  local used = secure_container.get_used_volume_ml(player)
  return string.format(locale.gettext("Box: %d/%dml"), used, cap)
end

---@param player any
---@param item any
---@return boolean
local function is_worn_or_wielded(player, item)
  if type(player.is_wielding) == "function" and player:is_wielding(item) then
    return true
  end
  if type(player.get_worn_items) == "function" then
    for _, worn in ipairs(player:get_worn_items()) do
      if worn == item then
        return true
      end
    end
  end
  return false
end

-- Store a whole item or split charges from a stackable item into the secure container.
local function store_item_flow(player, storage, item, free_ml)
  local total_vol = secure_container.get_item_volume_ml(item)
  local stackable = type(item.is_stackable) == "function" and item:is_stackable() and (item.charges or 1) > 1

  if stackable then
    local total_charges = item.charges
    local per_charge_vol = total_vol / math.max(1, total_charges)
    local max_fit_charges = total_charges
    if per_charge_vol > 0 then
      max_fit_charges = math.min(total_charges, math.floor(free_ml / per_charge_vol))
    end
    if max_fit_charges <= 0 then
      gapi.add_msg(string.format(
        locale.gettext("Not enough space in your secure container (%d ml free)."),
        free_ml
      ))
      return
    end

    local ask = PopupInputStr.new()
    ask:title(locale.gettext("Amount to store:"))
    ask:desc(string.format(
      locale.gettext("%s\nAvailable: %d | Max that fits: %d (%d ml free)\nEnter 0 to cancel."),
      item_label(item),
      total_charges,
      max_fit_charges,
      free_ml
    ))
    local amount = ask:query_int()
    if not amount or amount <= 0 then
      return
    end
    if amount > max_fit_charges then
      gapi.add_msg(string.format(
        locale.gettext("Only up to %d can fit in the remaining %d ml."),
        max_fit_charges,
        free_ml
      ))
      return
    end

    if amount >= total_charges then
      secure_container.set_protected(item, true)
      gapi.add_msg(string.format(
        locale.gettext("Secured %s (%d ml) in your secure container."),
        item_label(item),
        total_vol
      ))
      return
    end

    -- Split stackable charges into a separate protected stack
    local split_item = gapi.create_item(item:get_type(), amount)
    if not split_item then
      gapi.add_msg(locale.gettext("Failed to split item stack."))
      return
    end
    local split_vol = secure_container.get_item_volume_ml(split_item)
    if split_vol > free_ml then
      gapi.add_msg(string.format(
        locale.gettext("Selected amount (%d ml) exceeds remaining space (%d ml)."),
        split_vol,
        free_ml
      ))
      return
    end
    item:mod_charges(-amount)
    secure_container.set_protected(split_item, true)
    local name_str = item_label(split_item)
    player:add_item(split_item)
    gapi.add_msg(string.format(
      locale.gettext("Secured %s (%d ml) in your secure container."),
      name_str,
      split_vol
    ))
    return
  end

  if total_vol > free_ml then
    gapi.add_msg(string.format(
      locale.gettext("%s (%d ml) is too large for remaining space (%d ml)."),
      item_label(item),
      total_vol,
      free_ml
    ))
    return
  end

  secure_container.set_protected(item, true)
  gapi.add_msg(string.format(
    locale.gettext("Secured %s (%d ml) in your secure container."),
    item_label(item),
    total_vol
  ))
end

-- Submenu: pick an inventory item to place into the secure container.
local function show_store_menu(player, storage)
  local capacity_ml = secure_container.get_capacity_ml(storage)
  local used_ml = secure_container.get_used_volume_ml(player)
  local free_ml = math.max(0, capacity_ml - used_ml)

  local candidates = {}
  for _, item in ipairs(player:all_items(false)) do
    if not secure_container.is_protected(item)
      and not secure_container.is_aura_item(item)
      and not is_worn_or_wielded(player, item) then
      table.insert(candidates, item)
    end
  end

  if #candidates == 0 then
    gapi.add_msg(locale.gettext("No eligible inventory items to store. Unequip worn or wielded items first."))
    return
  end

  local ui = UiList.new()
  ui:title(string.format(
    locale.gettext("Store Item in Secure Container (%d / %d ml used, %d ml free)"),
    used_ml, capacity_ml, free_ml
  ))

  for idx, item in ipairs(candidates) do
    local vol = secure_container.get_item_volume_ml(item)
    local stackable = type(item.is_stackable) == "function" and item:is_stackable() and (item.charges or 1) > 1
    local suffix = ""
    if vol > free_ml then
      if stackable then
        suffix = locale.gettext(" [Split]")
      else
        suffix = locale.gettext(" [Too large]")
      end
    end
    ui:add(idx, string.format("%s (%d ml)%s", item_label(item), vol, suffix))
  end
  local back_idx = #candidates + 1
  ui:add(back_idx, locale.gettext("Back"))

  local choice = ui:query()
  if choice >= 1 and choice <= #candidates then
    store_item_flow(player, storage, candidates[choice], free_ml)
  end
end

-- Interactive secure container management menu.
function secure_container.open_menu(storage)
  local player = gapi.get_avatar()
  if not player then return end

  local info = secure_container.get_tier_info(storage)
  if not info then
    gapi.add_msg(locale.gettext("You have not unlocked a Secure Container yet. Craft and activate an Alpha Secure Container Core near the Heart of the Island to unlock it (500 ml)."))
    return
  end

  secure_container.sync_aura(player, storage)

  while true do
    local capacity_ml = info.capacity_ml
    local protected = secure_container.get_protected_items(player)
    local used_ml = 0
    for _, item in ipairs(protected) do
      used_ml = used_ml + secure_container.get_item_volume_ml(item)
    end
    local free_ml = math.max(0, capacity_ml - used_ml)

    local ui = UiList.new()
    ui:title(string.format(
      locale.gettext("%s Secure Container [%d / %d ml] (%d ml free)"),
      info.name, used_ml, capacity_ml, free_ml
    ))
    ui:text(locale.gettext("Items secured here survive death during expeditions. Select a secured item below to remove protection."))

    local STORE_ACTION = 1
    ui:add(STORE_ACTION, locale.gettext("[+] Store item from inventory"))

    local item_start_idx = 2
    for i, item in ipairs(protected) do
      local vol = secure_container.get_item_volume_ml(item)
      ui:add(item_start_idx + i - 1, string.format(
        locale.gettext("[Secured] %s (%d ml)"),
        item_label(item),
        vol
      ))
    end

    local clear_idx = -1
    local next_idx = item_start_idx + #protected
    if #protected > 0 then
      clear_idx = next_idx
      ui:add(clear_idx, locale.gettext("[x] Unsecure all items"))
      next_idx = next_idx + 1
    end

    local close_idx = next_idx
    ui:add(close_idx, locale.gettext("Close"))

    local choice = ui:query()
    if choice == STORE_ACTION then
      show_store_menu(player, storage)
    elseif choice >= item_start_idx and choice < item_start_idx + #protected then
      local target = protected[choice - item_start_idx + 1]
      if target then
        local label = item_label(target)
        secure_container.set_protected(target, false)
        gapi.add_msg(string.format(
          locale.gettext("Removed %s from your secure container."),
          label
        ))
      end
    elseif choice == clear_idx then
      for _, item in ipairs(protected) do
        secure_container.set_protected(item, false)
      end
      gapi.add_msg(string.format(
        locale.gettext("Removed %d item(s) from your secure container."),
        #protected
      ))
    else
      break
    end
  end
end

util.debug_log("Sky Islands secure_container.lua loaded")
return secure_container
