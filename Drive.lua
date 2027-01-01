local _, W = ...
local ns = W.HX

---------------------------------------------------------------------------
-- A driver's steps said by themselves (0.2.0). In Wuber the steps of a ride reach the rider from its driver window;
-- Hexpress has buttons for them (Window.lua) and says the two a Warlock should not have to click:
--   "summoning"  when Ritual of Summoning goes out at a rider whose request was accepted
--   "paid"       when a trade with that rider completes and brought at least the fare; the engine then takes the
--                request off the list
-- Only own events, read only: no cast, no trade and no click is made here. Nothing is printed.
-- Events and the spell as Wuber's own driver code reads them on Forever (UNIT_SPELLCAST_SENT with the target's name,
-- spell 698; the trade partner is the unit "NPC"; "Trade complete." comes as UI_INFO_MESSAGE).
---------------------------------------------------------------------------
local RITUAL = 698

local function Short(name)
  name = ns.Str(name)
  if not name then return nil end
  return (name:gsub("%-.*$", "")):lower()
end

-- the accepted request of the rider with this name, or nil
local function RequestOf(name)
  local short = Short(name)
  if not short then return nil end
  for _, r in ipairs(ns.Requests()) do
    if type(r) == "table" and r.state == "accepted" and (Short(r.name) == short or Short(r.buyer) == short) then return r end
  end
  return nil
end
ns.RequestOf = RequestOf

local function Said(r, stage)
  if ns.Stage(r, stage) and ns.Refresh then ns.Refresh() end
end

-- the group unit of a request's rider, or nil
local function UnitOf(r)
  if type(r) ~= "table" then return nil end
  local a, b = Short(r.name), Short(r.buyer)
  local n = tonumber(ns.Call(GetNumGroupMembers)) or 0
  local raid = ns.Call(IsInRaid) == true
  for i = 1, raid and n or n - 1 do
    local unit = (raid and "raid" or "party") .. i
    local name = Short(ns.Call(UnitName, unit))
    if name and (name == a or name == b) then return unit end
  end
  return nil
end
function ns.InMyGroup(r) return UnitOf(r) ~= nil end

-- takes the rider out of the group. The client wants a real click for it, so it is a button of the window
-- (Wuber: "UninviteUnit is hardware-required"), never a step that runs by itself.
function ns.Kick(r)
  local unit = UnitOf(r)
  local name = unit and ns.Str(ns.Call(UnitName, unit))
  if not name then return false end
  local fn = type(C_PartyInfo) == "table" and C_PartyInfo.UninviteUnit or UninviteUnit
  if type(fn) ~= "function" then return false end
  return pcall(fn, name) and true or false
end

-- what came in by trade today (ns.db.earned = { day, sum, rides })
local function Today() return date and date("%Y-%m-%d") or "?" end
function ns.NoteEarned(copper)
  local e = ns.db.earned
  if type(e) ~= "table" or e.day ~= Today() then
    e = { day = Today(), sum = 0, rides = 0 }
    ns.db.earned = e
  end
  e.sum, e.rides = e.sum + (tonumber(copper) or 0), e.rides + 1
end
function ns.EarnedToday()
  local e = ns.db and ns.db.earned
  if type(e) ~= "table" or e.day ~= Today() then return 0, 0 end
  return tonumber(e.sum) or 0, tonumber(e.rides) or 0
end

ns.On("UNIT_SPELLCAST_SENT", function(_, unit, target, _, spellID)
  if not (ns.Usable(unit) and unit == "player" and ns.Usable(spellID) and spellID == RITUAL) then return end
  if not ns.Driving() then return end
  local r = RequestOf(target) or RequestOf(ns.Call(UnitName, "target"))
  if r and (r.stage == nil or r.stage == "invited") then
    Said(r, "summoning")
    ns.SafeCall("greet", ns.Line, "greet", r)
  end
end)

---------------------------------------------------------------------------
-- The fare by trade
---------------------------------------------------------------------------
local trade -- { name, money, at }: the trade that is open or just closed

local function TheirMoney()
  local m = ns.Call(GetTargetTradeMoney)
  return type(m) == "number" and ns.Usable(m) and m or 0
end

ns.On("TRADE_SHOW", function()
  trade = { name = ns.Str(ns.Call(UnitName, "NPC")), money = 0 }
end)

local function Look()
  if not trade then return end
  local m = TheirMoney()
  if m > trade.money then trade.money = m end
end
ns.On("TRADE_MONEY_CHANGED", Look)
ns.On("TRADE_ACCEPT_UPDATE", Look)

ns.On("TRADE_CLOSED", function()
  if trade then trade.at = GetTime and GetTime() or 0 end
end)

ns.On("UI_INFO_MESSAGE", function(_, _, message)
  if not (trade and ns.Usable(message) and message == ERR_TRADE_COMPLETE) then return end
  local t = trade
  trade = nil
  -- (the line belongs to the trade that just closed, not to one left open and forgotten a while ago)
  if t.at and (GetTime and GetTime() or 0) - t.at > 5 then return end
  if not ns.Driving() then return end
  local r = RequestOf(t.name)
  if not r then return end
  local fare = tonumber(r.price) or 0
  if t.money > 0 and t.money >= fare then
    ns.SafeCall("thanks", ns.Line, "thanks", r) -- (before "paid": the ride is still this driver's accepted one)
    ns.NoteEarned(t.money)
    Said(r, "paid")
  end
end)
