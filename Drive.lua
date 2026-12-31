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

ns.On("UNIT_SPELLCAST_SENT", function(_, unit, target, _, spellID)
  if not (ns.Usable(unit) and unit == "player" and ns.Usable(spellID) and spellID == RITUAL) then return end
  if not ns.Driving() then return end
  local r = RequestOf(target) or RequestOf(ns.Call(UnitName, "target"))
  if r and (r.stage == nil or r.stage == "invited") then Said(r, "summoning") end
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
  if t.money > 0 and t.money >= fare then Said(r, "paid") end
end)
