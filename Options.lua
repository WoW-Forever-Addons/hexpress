local _, W = ...
local ns = W.HX
local L = ns.L

---------------------------------------------------------------------------
-- Options, built with ns.BuildSettings (DonCore Settings.lua): Hexpress's page in DonCore's options window and the
-- short page in the game's AddOns list with a button to it. The engine's own switches that could be intrusive stay
-- off (tools/hexpress/patch_engine.py); the two a rider may want are here, off by default.
---------------------------------------------------------------------------
local category

-- an engine switch (W.db) shown as an option of ours: kept in ns.db under the same name and handed on
local function Engine(key)
  return function(v)
    if type(W.db) == "table" then
      W.db[key] = v and true or false
      ns.Call(W.Fire, "SETTINGS", key)
    end
  end
end

local PAGES = {
  { title = "General", tip = "Rides, your fare as a Warlock, the look of the window.", items = {
    { header = "Hexpress" },
    { key = "minimapButton", name = "Minimap button", tip = "A button at the minimap that opens the window.",
      onChange = function() if ns.RefreshMinimapButton then ns.RefreshMinimapButton() end end },
    ns.LookOption({ addon = "Hexpress", onChange = function() if ns.WindowReset then ns.WindowReset() end end }),
    { header = "As a rider" },
    { key = "autoAccept", name = "Accept the invite of the driver you asked",
      tip = "On: Hexpress accepts the invite of the one driver whose ride you asked for, nobody else's. Off: the game's own invite window comes up and you accept it yourself.",
      onChange = Engine("autoAccept") },
    { key = "autoLeave", name = "Leave the driver's group after the ride",
      tip = "On: a moment after a paid ride Hexpress leaves the driver's group for you. Off: you stay in the group.",
      onChange = Engine("autoLeave") },
    { key = "autoSummon", name = "Accept the summon of your driver",
      tip = "On: Hexpress accepts the summon of the driver whose ride you asked for, nobody else's. Off: you click the game's summon box yourself." },
    { header = "As a driver (Warlocks)" },
    { key = "autoTrade", name = "Open the trade after the summon",
      tip = "On: when a rider you summoned stands beside you, Hexpress tells them they arrived and opens the trade. The gold and the confirm stay with the two of you." },
    { key = "fareGold", kind = "slider", name = "Your fare", min = 1, max = 50, step = 1,
      format = function(v) return v .. L["g"] end,
      tip = "What a ride with you costs. Riders pay by trade after the summon. The network takes no fare under 1g. Other fares: /hx price 2.5",
      onChange = function(v) ns.SetPrice((tonumber(v) or 0) * 10000) end },
    { kind = "button", name = "Offer rides", button = "Switch", tip = "Warlocks: go online as a driver at the place you stand, or stop. /hx drive",
      onClick = function() ns.ToggleDriving() end },
  } },
}

local function Status()
  local lines = {}
  local version = (C_AddOns and C_AddOns.GetAddOnMetadata or GetAddOnMetadata)
  version = version and ns.Call(version, "Hexpress", "Version")
  if type(version) == "string" and version ~= "" then lines[#lines + 1] = L["Version %s"]:format(version) end
  if ns.Asleep() then
    lines[#lines + 1] = L["Wuber is loaded: Hexpress rests while Wuber runs."]
  else
    lines[#lines + 1] = L["Drivers open: %d"]:format(#ns.Drivers())
    if not ns.Connected() then lines[#lines + 1] = L["Not on the ride network yet."] end
    if ns.Driving() then lines[#lines + 1] = ns.DrivingText() end
  end
  return lines
end

local TOOLS = {
  { "Window", "Show", function() ns.ToggleWindow() end, "Shows or hides the window. /hx" },
  { "Commands", "Show", function() ns.PrintHelp() end, "Lists the chat commands. /hx help" },
}
for _, t in ipairs(TOOLS) do t[3] = ns.Guard("tool", t[3]) end

local function Help()
  local lines = {}
  for _, c in ipairs(ns.COMMANDS or {}) do lines[#lines + 1] = c[1] .. "  " .. L[c[2]] end
  return table.concat(lines, "\n")
end

local function Build()
  if (tonumber(ns.db.price) or 0) < 10000 then ns.db.price = 10000 end
  ns.db.fareGold = math.floor(ns.db.price / 10000)
  category = ns.BuildSettings({ name = "Hexpress", status = Status, tools = TOOLS, pages = PAGES, help = Help })
end

function ns.OpenOptions()
  if ns.OpenDonOptions and ns.OpenDonOptions() then return end
  if InCombatLockdown and InCombatLockdown() then
    ns.Print(L["Options cannot be opened in combat."])
    return
  end
  if category and Settings and Settings.OpenToCategory then
    Settings.OpenToCategory(category:GetID())
  else
    ns.PrintHelp()
  end
end

ns.OnInit(Build)
