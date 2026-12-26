-- Sky Islands BN Port - Sidebar Expedition Timer Widget
-- Displays real-time warp pulse countdown, sickness stage, and expedition status in the sidebar.

local sidebar_widget = {}

local EFFECT_WARPCLOAK = EffectTypeId.new("skyisland_warpcloak")

---@param minutes integer
---@return string
local function format_minutes(minutes)
  if minutes <= 0 then
    return locale.gettext("0m")
  end
  local hours = math.floor(minutes / 60)
  local mins = minutes % 60
  if hours > 0 then
    if mins > 0 then
      return string.format(locale.gettext("%dh %dm"), hours, mins)
    end
    return string.format(locale.gettext("%dh"), hours)
  end
  return string.format(locale.gettext("%dm"), mins)
end

---@param raid_type string
---@return string
local function format_raid_type(raid_type)
  if raid_type == "medium" then
    return locale.gettext("Large")
  elseif raid_type == "long" then
    return locale.gettext("Extended")
  end
  return locale.gettext("Quick")
end

---@param difficulty string
---@return string
local function format_difficulty(difficulty)
  if difficulty == "casual" then
    return locale.gettext("Casual")
  elseif difficulty == "hard" then
    return locale.gettext("Hard")
  elseif difficulty == "impossible" then
    return locale.gettext("Impossible")
  end
  return locale.gettext("Normal")
end

-- Optional extra status line providers registered by other modules (e.g. secure container, challenges)
sidebar_widget.extra_providers = {}

---@param id string
---@param fn fun(storage: table): string|nil
function sidebar_widget.register_extra_provider(id, fn)
  sidebar_widget.extra_providers[id] = fn
end

---@param storage table
---@param warp_sickness table
function sidebar_widget.register(storage, warp_sickness)
  if not sidebar or type(sidebar.register_widget) ~= "function" then
    return
  end

  sidebar.register_widget({
    id = "skyisland_expedition_status",
    name = locale.gettext("Sky Island Expedition"),
    height = 3,
    order = 24,
    default_toggle = true,
    panel_visible = function()
      return storage.is_away_from_home == true
    end,
    draw = function()
      local avatar = gapi.get_avatar()
      if not avatar or not storage.is_away_from_home then
        return {}
      end

      local timing = warp_sickness.get_detailed_timing(storage)
      local lines = {}

      if timing.in_grace_period then
        local status_color = "light_green"
        if timing.pulses_remaining == 0 then
          status_color = "light_red"
        elseif timing.pulses_remaining <= 3 then
          status_color = "yellow"
        end

        -- Line 1: Grace status & pulse counter
        table.insert(lines, {
          text = string.format(
            locale.gettext("Warp: %s (P %d/%d)"),
            timing.status_name,
            timing.current_pulse,
            timing.grace_period
          ),
          color = status_color,
        })

        -- Line 2: Exact remaining safe time + next pulse countdown
        if timing.pulses_remaining == 0 then
          table.insert(lines, {
            text = string.format(
              locale.gettext("Sickness in: %s!"),
              format_minutes(timing.minutes_to_sickness)
            ),
            color = "light_red",
          })
        else
          table.insert(lines, {
            text = string.format(
              locale.gettext("Safe: %s (Next: %s)"),
              format_minutes(timing.minutes_to_sickness),
              format_minutes(timing.minutes_to_next_pulse)
            ),
            color = status_color,
          })
        end
      else
        local intensity = timing.current_intensity or 1
        local is_disintegrating = intensity >= timing.max_intensity
        local status_color = "yellow"
        if is_disintegrating or intensity >= 4 then
          status_color = "red"
        elseif intensity >= 2 then
          status_color = "light_red"
        end

        -- Line 1: Sickness stage & intensity
        table.insert(lines, {
          text = string.format(
            locale.gettext("Warp: %s (%d/%d)"),
            timing.status_name,
            intensity,
            timing.max_intensity
          ),
          color = status_color,
        })

        -- Line 2: Disintegration countdown or urgent warning
        if is_disintegrating then
          table.insert(lines, {
            text = locale.gettext("DISINTEGRATING! EXTRACT NOW!"),
            color = "red",
          })
        else
          table.insert(lines, {
            text = string.format(
              locale.gettext("Doom: %s (%dp) | -%d stats"),
              format_minutes(timing.minutes_to_disintegration),
              timing.pulses_to_disintegration,
              intensity * 2
            ),
            color = status_color,
          })
        end
      end

      -- Line 3: Warpcloak timer if active, else expedition metadata (+ optional extras)
      if avatar:has_effect(EFFECT_WARPCLOAK) then
        local dur = avatar:get_effect_dur(EFFECT_WARPCLOAK)
        local secs = dur and dur:to_seconds() or 0
        table.insert(lines, {
          text = string.format(locale.gettext("Warpcloak: %ds"), secs),
          color = "light_cyan",
        })
      else
        local parts = {
          string.format("%s [%s]", format_raid_type(timing.raid_type), format_difficulty(timing.difficulty))
        }
        for _, provider in pairs(sidebar_widget.extra_providers) do
          local ok, snippet = pcall(provider, storage)
          if ok and snippet and snippet ~= "" then
            table.insert(parts, snippet)
          end
        end
        table.insert(lines, {
          text = table.concat(parts, " | "),
          color = "light_gray",
        })
      end

      return lines
    end,
  })
end

return sidebar_widget
