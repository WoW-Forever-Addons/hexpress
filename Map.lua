local _, W = ...
local ns = W.HX
local L = ns.L

---------------------------------------------------------------------------
-- Open drivers on the world map (1.1.0, Daniel 31.12.2026: "Option, dass man die Hexerstandorte auf der karte sieht",
-- "standardweise an"). One small mark per place where a driver stands (that is where their summon brings you), with
-- the drivers and fares in its tooltip; a click opens the window with that place in the search. The option mapPins
-- turns it off. Nothing moves, blinks or sounds. The marks are drawn only while the world map is open.
---------------------------------------------------------------------------
local ICON = "Interface\\Icons\\Spell_Shadow_Twilight"
local SIZE, EVERY = 18, 0.5
local pins, ticker, last = {}, nil, 0

local function Canvas()
  local f = rawget(_G, "WorldMapFrame")
  local sc = type(f) == "table" and f.ScrollContainer
  return f, type(sc) == "table" and sc.Child or nil, sc
end

-- a driver's spot on the map shown: x, y in 0..1, or nil when it lies outside
local function PosOn(d, shown)
  local m, x, y = tonumber(d.mapID), tonumber(d.x), tonumber(d.y)
  if not (m and x and y) then return nil end
  if m == shown then return x, y end
  local cont, wx, wy = ns.Call(W.WorldPos, m, x, y)
  if not (cont and wx and wy) then return nil end
  if not (type(C_Map) == "table" and type(C_Map.GetMapPosFromWorldPos) == "function" and type(CreateVector2D) == "function") then return nil end
  local ok, _, mp = pcall(C_Map.GetMapPosFromWorldPos, cont, CreateVector2D(wx, wy), shown)
  if not ok or type(mp) ~= "table" or type(mp.GetXY) ~= "function" then return nil end
  local ok2, sx, sy = pcall(mp.GetXY, mp)
  sx, sy = ok2 and tonumber(sx), ok2 and tonumber(sy)
  if not (sx and sy) or sx < 0 or sx > 1 or sy < 0 or sy > 1 then return nil end
  return sx, sy
end

-- the places to mark on the map `shown`: { { place, x, y, drivers = { d, ... } }, ... }
function ns.MapPoints(shown)
  local out, by = {}, {}
  if not shown or ns.Asleep() or not (ns.db and ns.db.mapPins) then return out end
  for _, d in ipairs(ns.Drivers()) do
    local x, y = PosOn(d, shown)
    if x then
      local place = tostring(d.dest or "?")
      local p = by[place]
      if not p then
        p = { place = place, x = x, y = y, drivers = {} }
        by[place] = p
        out[#out + 1] = p
      end
      p.drivers[#p.drivers + 1] = d
    end
  end
  return out
end

local function Tip(self)
  local p = self.point
  if not (p and GameTooltip) then return end
  GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
  GameTooltip:SetText(p.place, 1, 0.82, 0)
  for _, d in ipairs(p.drivers) do
    GameTooltip:AddDoubleLine(tostring(d.name or d.key), ns.Money(d.price), 1, 1, 1, 1, 1, 1)
  end
  GameTooltip:AddLine(L["Hexpress: click to see these drivers."], 0.6, 0.6, 0.6)
  GameTooltip:Show()
end

local function Pin(i, canvas)
  local pin = pins[i]
  if pin then return pin end
  pin = CreateFrame("Button", nil, canvas)
  pin.tex = pin:CreateTexture(nil, "OVERLAY")
  pin.tex:SetAllPoints(pin)
  pin.tex:SetTexture(ICON)
  if pin.tex.SetTexCoord then pin.tex:SetTexCoord(0.08, 0.92, 0.08, 0.92) end
  pin:SetScript("OnEnter", Tip)
  pin:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
  pin:SetScript("OnClick", function(self)
    if self.point and ns.ShowSearch then ns.SafeCall("map click", ns.ShowSearch, self.point.place) end
  end)
  pins[i] = pin
  return pin
end

function ns.DrawMap()
  local wm, canvas, sc = Canvas()
  local n = 0
  if wm and canvas and ns.Call(wm.IsShown, wm) == true then
    local shown = tonumber(ns.Call(wm.GetMapID, wm))
    local w, h = tonumber(ns.Call(canvas.GetWidth, canvas)) or 0, tonumber(ns.Call(canvas.GetHeight, canvas)) or 0
    local scale = math.max(0.2, sc and sc.GetCanvasScale and tonumber(ns.Call(sc.GetCanvasScale, sc)) or 1)
    local level = (tonumber(ns.Call(canvas.GetFrameLevel, canvas)) or 0) + 2030
    if w > 0 then
      for _, p in ipairs(ns.MapPoints(shown)) do
        n = n + 1
        local pin = Pin(n, canvas)
        pin.point = p
        pin:SetSize(SIZE / scale, SIZE / scale)
        pin:ClearAllPoints()
        pin:SetPoint("CENTER", canvas, "TOPLEFT", p.x * w, -p.y * h)
        if pin.SetFrameLevel then pin:SetFrameLevel(level) end
        pin:Show()
      end
    end
  end
  for i = n + 1, #pins do pins[i]:Hide() end
  return n
end

---------------------------------------------------------------------------
-- The open map looks for drivers too (Daniel 01.01.2027: the marks ran out while only the map was open, and came back
-- only after a click on the window). The engine has a small look for an open map (Net.Discovery "The map look": it
-- listens on the channel and asks a driver now and then, far less than an open window); all it needs is to know for
-- how long the map has been open with the marks on. Marks off: nil, and nothing is asked.
---------------------------------------------------------------------------
local openSince

function ns.MapOpenFor()
  local wm = Canvas()
  if type(wm) ~= "table" or ns.Asleep() or not (ns.db and ns.db.mapPins) or ns.Call(wm.IsShown, wm) ~= true then
    openSince = nil
    return nil
  end
  local t = tonumber(ns.Call(GetTime)) or 0
  openSince = openSince or t
  return t - openSince
end

W.Map = W.Map or {}
W.Map.OpenFor = ns.MapOpenFor

---------------------------------------------------------------------------
-- The switch on the map itself (Daniel 01.01.2027: "ausschalter für hexpress auch auf der weltkarte bitte oben links
-- in die ecke"): a small button in the map's upper left corner, a click turns the marks on or off (the same setting
-- as the option). Off, the icon is grey.
---------------------------------------------------------------------------
local switch

local function PaintSwitch()
  if not switch then return end
  local on = ns.db and ns.db.mapPins and true or false
  if switch.tex.SetDesaturated then switch.tex:SetDesaturated(not on) end
  switch.tex:SetAlpha(on and 1 or 0.55)
end

function ns.ToggleMapPins()
  if not ns.db then return end
  ns.db.mapPins = not ns.db.mapPins
  PaintSwitch()
  ns.SafeCall("map", ns.DrawMap)
  return ns.db.mapPins
end

local function SwitchTip(self)
  if not GameTooltip then return end
  GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
  GameTooltip:SetText("Hexpress", 1, 0.82, 0)
  GameTooltip:AddLine((ns.db and ns.db.mapPins) and L["Drivers on the map: on"] or L["Drivers on the map: off"], 1, 1, 1)
  GameTooltip:AddLine(L["Click to switch them on or off."], 0.6, 0.6, 0.6)
  GameTooltip:Show()
end

local function MakeSwitch(wm)
  if switch then return switch end
  local _, _, sc = Canvas()
  local at = type(sc) == "table" and sc or wm
  switch = CreateFrame("Button", "HexpressMapSwitch", wm)
  switch:SetSize(22, 22)
  switch:SetPoint("TOPLEFT", at, "TOPLEFT", 40, -8)
  if switch.SetFrameStrata then switch:SetFrameStrata("HIGH") end
  switch.tex = switch:CreateTexture(nil, "ARTWORK")
  switch.tex:SetAllPoints(switch)
  switch.tex:SetTexture(ICON)
  if switch.tex.SetTexCoord then switch.tex:SetTexCoord(0.08, 0.92, 0.08, 0.92) end
  switch:SetScript("OnEnter", SwitchTip)
  switch:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
  switch:SetScript("OnClick", function(self)
    ns.SafeCall("map switch", ns.ToggleMapPins)
    if GameTooltip and GameTooltip.IsOwned and GameTooltip:IsOwned(self) then SwitchTip(self) end
  end)
  switch:SetScript("OnShow", PaintSwitch)
  PaintSwitch()
  return switch
end
function ns.MapSwitch() return switch end

-- a child of the world map: its OnUpdate runs only while the map is open
ns.On("PLAYER_LOGIN", function()
  local wm = rawget(_G, "WorldMapFrame")
  if ticker or type(wm) ~= "table" or type(CreateFrame) ~= "function" then return end
  ns.SafeCall("map switch", MakeSwitch, wm)
  ticker = CreateFrame("Frame", nil, wm)
  ticker:SetScript("OnUpdate", function(_, elapsed)
    last = last + (tonumber(elapsed) or 0)
    if last < EVERY then return end
    last = 0
    ns.SafeCall("map", ns.DrawMap)
  end)
end)
