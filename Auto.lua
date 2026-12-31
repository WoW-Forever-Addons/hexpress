local _, W = ...
local ns = W.HX
local L = ns.L

---------------------------------------------------------------------------
-- What runs by itself around a ride (0.3.0, Daniel 31.12.2026), each with a switch in the options:
--   rider    the summon of the ride's own driver is accepted (autoSummon)
--   driver   a rider who landed beside the Warlock is told "arrived", and the Warlock's side opens the trade
--            (autoTrade). Only the driver opens it; a rider's Hexpress never does.
--   both     beside the game's trade window a text says what belongs into the trade. The gold is put in and the
--            trade confirmed by the player: this client lets no addon set trade money or accept a trade
--            (Wuber: "SetTradeMoney is forbidden in this client", trade-accept only on a real click).
-- The invite and leaving the group are the engine's own (W.db.autoAccept, W.db.autoLeave).
---------------------------------------------------------------------------
local function Now() return GetTime and GetTime() or 0 end
local function InCombat() return ns.Call(InCombatLockdown) == true end
local function Short(name)
  name = ns.Str(name)
  return name and (name:gsub("%-.*$", "")):lower() or nil
end

-- whether this name is the ride's driver (or of the driver's crew, as the engine knows it)
local function IsDriver(r, name)
  if type(r) ~= "table" or not ns.Str(name) then return false end
  if type(W.RideTrader) == "function" then return ns.Call(W.RideTrader, r, name) == true end
  return Short(name) == Short(r.driver)
end

-- the group unit of a name, or nil
local function UnitOf(name)
  local short = Short(name)
  if not short then return nil end
  for i = 1, 40 do
    for _, u in ipairs({ i <= 4 and ("party" .. i) or false, "raid" .. i }) do
      if u and Short(ns.Call(UnitName, u)) == short then return u end
    end
  end
  return nil
end

---------------------------------------------------------------------------
-- Rider: the summon
---------------------------------------------------------------------------
local function Summoner()
  local SI = rawget(_G, "C_SummonInfo")
  return ns.Str(ns.Call(type(SI) == "table" and SI.GetSummonConfirmSummoner or rawget(_G, "GetSummonConfirmSummoner")))
end

ns.On("CONFIRM_SUMMON", function()
  if ns.Asleep() or ns.db.autoSummon ~= true or not ns.RideActive() then return end
  if not IsDriver(ns.Ride(), Summoner()) then return end
  ns.After(1, function()
    if InCombat() or not ns.RideActive() or not IsDriver(ns.Ride(), Summoner()) then return end
    -- (the game's own box stays up when the call did not go through)
    if ns.Call(W.AcceptSummon) == true then ns.Call(rawget(_G, "StaticPopup_Hide"), "CONFIRM_SUMMON") end
  end)
end)

---------------------------------------------------------------------------
-- Driver: arrival and the trade
---------------------------------------------------------------------------
local tradeOpen = false
local asked = {} -- [request id] = { n = tries, at = time of the last, landed = time the arrival was seen }
local LANDED, AGAIN, TRIES = 1, 20, 2

local function Near(unit) return ns.Call(CheckInteractDistance, unit, 2) == true end

function ns.DriverPump()
  if ns.Asleep() or not ns.Driving() or ns.db.autoTrade ~= true then return end
  local t = Now()
  for _, r in ipairs(ns.Requests()) do
    if type(r) == "table" and r.state == "accepted" and r.id then
      local unit = UnitOf(r.name or r.buyer)
      local a = asked[r.id]
      if unit and Near(unit) then
        if r.stage == "summoning" then
          if ns.Stage(r, "arrived") and ns.RefreshSoon then ns.RefreshSoon() end
          asked[r.id] = { n = 0, at = -100, landed = t }
        elseif r.stage == "arrived" and (tonumber(r.price) or 0) > 0 and not tradeOpen and not InCombat() then
          a = a or { n = 0, at = -100, landed = t - LANDED }
          asked[r.id] = a
          if a.n < TRIES and t - a.landed >= LANDED and t - a.at >= AGAIN and type(InitiateTrade) == "function" then
            a.n, a.at = a.n + 1, t
            ns.Call(InitiateTrade, unit)
            return
          end
        end
      end
    end
  end
end

local function Loop()
  ns.SafeCall("driver pump", ns.DriverPump)
  ns.After(1, Loop)
end
ns.On("PLAYER_LOGIN", function() if not ns.Asleep() then ns.After(1, Loop) end end)

---------------------------------------------------------------------------
-- Both: the text beside the trade window
---------------------------------------------------------------------------
-- what belongs into the trade with this partner: title and line, or nil when the trade is not about a ride
function ns.TradeHintText(partner)
  if ns.Asleep() or not ns.Str(partner) then return nil end
  if ns.RideActive() and IsDriver(ns.Ride(), partner) then
    local r = ns.Ride()
    local fare = tonumber(r.price) or 0
    if fare <= 0 then return L["Hexpress"], L["This ride is free. Nothing to pay."] end
    return L["Fare: %s"]:format(ns.Money(fare)),
      L["Put %s into your side for %s and confirm the trade. Hexpress does not touch your gold."]:format(ns.Money(fare), tostring(r.driver or partner))
  end
  -- no ride of Hexpress's own (asked by whisper, or before a reload): a driver heard on the network still has a fare
  if not ns.Driving() then
    for _, d in ipairs(ns.Drivers()) do
      if Short(d.name) == Short(partner) or Short(d.key) == Short(partner) then
        local fare = tonumber(d.price) or 0
        if fare > 0 then
          return L["Fare: %s"]:format(ns.Money(fare)),
            L["Put %s into your side for %s and confirm the trade. Hexpress does not touch your gold."]:format(ns.Money(fare), tostring(d.name or partner))
        end
      end
    end
  end
  local q = ns.Driving() and ns.RequestOf and ns.RequestOf(partner)
  if q then
    return L["Fare: %s"]:format(ns.Money(q.price)),
      L["%s pays you %s for the ride to %s. Confirm once the gold is in."]:format(tostring(q.name or partner), ns.Money(q.price), tostring(q.dest or "?"))
  end
  return nil
end

local hint
local function Hint()
  if hint then return hint end
  local anchor = rawget(_G, "TradeFrame")
  local f = CreateFrame("Frame", "HexpressTradeHint", anchor or UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
  f:SetSize(220, 110)
  f:SetFrameStrata("HIGH")
  if f.SetClampedToScreen then f:SetClampedToScreen(true) end
  if anchor then f:SetPoint("TOPLEFT", anchor, "TOPRIGHT", 2, -14) else f:SetPoint("CENTER", UIParent, "CENTER", 260, 60) end
  if f.SetBackdrop then
    f:SetBackdrop({ bgFile = "Interface\\Tooltips\\UI-Tooltip-Background", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
      tile = true, tileSize = 16, edgeSize = 16, insets = { left = 4, right = 4, top = 4, bottom = 4 } })
    f:SetBackdropColor(0, 0, 0, 0.85)
  end
  f.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
  f.title:SetPoint("TOPLEFT", 12, -12)
  f.title:SetPoint("RIGHT", -12, 0)
  f.title:SetJustifyH("LEFT")
  f.text = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  f.text:SetPoint("TOPLEFT", f.title, "BOTTOMLEFT", 0, -6)
  f.text:SetPoint("RIGHT", -12, 0)
  f.text:SetJustifyH("LEFT")
  f:Hide()
  hint = f
  return f
end
function ns.TradeHintFrame() return hint end

ns.On("TRADE_SHOW", function()
  tradeOpen = true
  local title, line = ns.TradeHintText(ns.Call(UnitName, "NPC"))
  if not title then return end
  ns.SafeCall("trade hint", function()
    local f = Hint()
    f.title:SetText(title)
    f.text:SetText(line)
    f:Show()
  end)
end)

ns.On("TRADE_CLOSED", function()
  tradeOpen = false
  if hint then hint:Hide() end
end)
