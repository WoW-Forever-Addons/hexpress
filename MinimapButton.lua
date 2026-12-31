local _, W = ...
local ns = W.HX
local L = ns.L

---------------------------------------------------------------------------
-- Minimap button from DonCore (Libs\DonCore\MinimapButton.lua): left click opens the window, right click the menu,
-- drag moves it. The button never glows or counts: it only opens.
---------------------------------------------------------------------------
local function StateLine()
  if ns.Asleep() then return { L["Wuber is loaded: Hexpress rests while Wuber runs."] } end
  local lines = { L["Drivers open: %d"]:format(#ns.Drivers()) }
  local text = ns.RideText(ns.RideShown())
  if text then lines[#lines + 1] = text end
  if ns.Driving() then lines[#lines + 1] = ns.DrivingText() end
  return lines
end

local function MenuItems()
  local items = {
    { text = L["Window"], onClick = function() if ns.ToggleWindow then ns.ToggleWindow() end end },
  }
  if ns.IsWarlock() then
    items[#items + 1] = { text = L["Offer rides"], onClick = function() ns.ToggleDriving() end, isOn = function() return ns.Driving() end }
  end
  items[#items + 1] = { line = true }
  items[#items + 1] = { text = L["All options"], onClick = function() if ns.OpenOptions then ns.OpenOptions() end end }
  return items
end

LibStub("DonCore-1.0"):Get("MinimapButton", 4):Attach(ns, {
  name = "HexpressMinimapButton", addon = "Hexpress",
  icon = "Interface\\Icons\\Spell_Shadow_Twilight",
  angleKey = "minimapAngle", defaultAngle = 190,
  title = ns.WORDMARK,
  lines = function() local ok, t = pcall(StateLine) return ok and t or nil end,
  hint = function() return L["Left click: window. Right click: menu. Drag: move."] end,
  onLeft = function() if ns.ToggleWindow then ns.ToggleWindow() end end,
  menu = { name = "HexpressMinimapMenu", title = ns.WORDMARK, width = 240, items = MenuItems },
})

ns.OnInit(function() ns.SafeCall("minimap button", ns.RefreshMinimapButton) end)
