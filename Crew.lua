local _, W = ...
local ns = W.HX
local L = ns.L

---------------------------------------------------------------------------
-- Clickers (1.1.0, Daniel 31.12.2026: "iteriere wie man sich als klicker anbieten kann, bzw. wie hexer suchen können
-- nach klickern", "50% hexer und 25% je klicker, den er braucht. kann er selber einen stellen, gehen 75% an den hexer,
-- kann er beide stellen 100%").
-- The network part is the engine's own (Engine/Net/Clickers.lua, kind H, as Wuber speaks it): a Warlock who is short
-- asks for clickers, any player says "I can click", a clicker offers by whisper. The engine asks a driver module for
-- the crew; Wuber's is not here, so tools/hexpress/patch_engine.py points it at ns.Crew below:
--   the crew is the Warlock's group: who is in it and is no rider counts as an own clicker (two are needed).
--   the split goes out with the ask as a suggestion: the Warlock's percent is 50 plus 25 per own clicker, each
--   clicker taken from the network gets 25. No addon moves gold: it is a text.
---------------------------------------------------------------------------
local NEED = 2 -- clickers a Ritual of Summoning needs beside the Warlock

local function GroupUnits()
  local out = {}
  local n = tonumber(ns.Call(GetNumGroupMembers)) or 0
  if n <= 1 then return out end
  if ns.Call(IsInRaid) == true then
    for i = 1, n do out[#out + 1] = "raid" .. i end
  else
    for i = 1, n - 1 do out[#out + 1] = "party" .. i end
  end
  return out
end

-- group members who are no riders of this Warlock (and not the Warlock): the own clickers, at most two
function ns.OwnClickers()
  local n = 0
  for _, unit in ipairs(GroupUnits()) do
    if ns.Call(UnitIsUnit, unit, "player") ~= true then
      local name = ns.Str(ns.Call(UnitName, unit))
      if name and not (ns.RequestOf and ns.RequestOf(name)) then n = n + 1 end
    end
  end
  return math.min(NEED, n)
end

local Crew = { CREW_NEED = NEED + 1 }
ns.Crew = Crew
setmetatable(Crew, { __index = function(_, k) if k == "on" then return ns.Driving() end end })
function Crew.IsWarlock() return ns.IsWarlock() end
function Crew.CantSummon(key)
  if type(key) == "string" and key:sub(1, 5) == "unit:" then return false end -- (a group member of Roster below)
  if type(IsSpellKnown) ~= "function" then return false end
  return ns.Call(IsSpellKnown, 698) == false
end
function Crew.Role() return nil end
function Crew.Summoners() return {} end
function Crew.HelpersToTake() return {} end
function Crew.CrewHere() return 1 + ns.OwnClickers() end
function Crew.Mode() return "sell" end
function Crew.Lock() return nil end
function Crew.IsCaptain() return true end
function Crew.WantedBy() return nil end
function Crew.CrewStops() return nil end
function Crew.CrewOnCall() return true end -- (a Hexpress driver is listed while they ask: riders still find them)
function Crew.Busy() return false end
function Crew.NetBeacon() return nil end
function Crew.IsOpen() return ns.Driving() end
function Crew.char() return {} end
function Crew.Roster()
  local out = {}
  for _, unit in ipairs(GroupUnits()) do
    if ns.Call(UnitIsUnit, unit, "player") ~= true then
      local _, class = ns.Call(UnitClass, unit)
      out[#out + 1] = { key = "unit:" .. tostring(ns.Call(UnitName, unit)), class = class }
    end
  end
  return out
end
function Crew.Opt(key)
  if key == "cutRule" then return "clicks" end
  if key == "cutCaster" then return ns.MyShare() end
  return nil
end

-- the Warlock's own percent: 50, 75 with one own clicker, 100 with both
function ns.MyShare() return 100 - 25 * (NEED - ns.OwnClickers()) end

---------------------------------------------------------------------------
-- What the window asks
---------------------------------------------------------------------------
local function CL()
  if ns.Asleep() then return nil end
  return type(W.Clickers) == "table" and W.Clickers or nil
end

local WHY = {
  off = "Offer rides first: only a Warlock who offers rides asks for clickers.",
  class = "Only Warlocks can offer rides.",
  captain = "That did not work.",
  crew = "Your group already has both clickers.",
  ride = "That did not work.",
  listed = "That did not work.",
  asking = "You are asking for clickers yourself.",
  driving = "You offer rides: a driver is no clicker for others.",
  group = "You are in a group with a Warlock already.",
}
local function Why(why) return L[WHY[why] or "That did not work."] end

function ns.CanClick() local c = CL() return c and ns.Call(c.IsAvailable) == true or false end
function ns.CanClickLeft() local c = CL() return c and tonumber((ns.Call(c.AvailLeft))) or nil end
function ns.Asking() local c = CL() return c and ns.Call(c.Asking) == true or false end
function ns.AskingLeft() local c = CL() return c and tonumber((ns.Call(c.MinutesLeft))) or nil end
function ns.ClickerHere() local c = CL() return c and ns.Str(ns.Call(c.Here)) or ns.Place() or "?" end

local function List(name)
  local c = CL()
  local list = c and ns.Call(c[name])
  return type(list) == "table" and list or {}
end
function ns.ClickerBoard() return List("List") end       -- Warlocks who look for clickers
function ns.ClickerOffers() return List("Offers") end    -- players who offered to click for me
function ns.ClickersFree() return List("AvailList") end  -- players who said "I can click"

local function Switch(name, on)
  local c = CL()
  if not c then return false, L["Wuber is loaded: Hexpress rests while Wuber runs."] end
  local ok, done, why = pcall(c[name], on and true or false)
  if not ok then ns.Record("clickers", done) return false, L["That did not work."] end
  if on and done ~= true then return false, Why(why) end
  return true
end

-- "I can click" on or off; true, or false and the reason in words
function ns.SetCanClick(on)
  local ok, why = Switch("Available", on)
  if not ok then ns.Print(why) end
  if ns.Refresh then ns.Refresh() end
  return ok
end

function ns.SetAsking(on)
  local ok, why = Switch("Ask", on)
  if not ok then ns.Print(why) end
  if ns.Refresh then ns.Refresh() end
  return ok
end

-- offers to click for a Warlock on the board (one whisper of the engine's, at most one a minute)
function ns.OfferClick(key)
  local c = CL()
  if not c then return false end
  local ok, done, why = pcall(c.Offer, key)
  if ok and done == true then return true end
  ns.Print(L[why == "wait" and "You offered a moment ago. Wait a minute." or (why == "gone" and "That Warlock no longer asks." or "That did not work.")])
  return false
end

-- invites a clicker (the Warlock's click)
function ns.InviteClicker(name)
  name = ns.Str(name)
  if not name then return false end
  local fn = type(C_PartyInfo) == "table" and C_PartyInfo.InviteUnit or InviteUnit
  if type(fn) ~= "function" then return false end
  return pcall(fn, name) and true or false
end

-- "Warlock 50%, each clicker 25%": a heard split and how many clickers that Warlock still needs
function ns.SplitText(split, need)
  if type(split) ~= "table" then return nil end
  if split.rule == "equal" then return L["equal shares"] end
  local caster = tonumber(split.caster)
  if not caster then return nil end
  need = math.max(1, tonumber(need) or 1)
  return L["Warlock %d%%, each clicker %d%%"]:format(caster, math.floor((100 - caster) / need + 0.5))
end

-- the driving Warlock's own split in words
function ns.MySplitText()
  local own = ns.OwnClickers()
  if own >= NEED then return L["Both clickers are yours: the fare is yours."] end
  return L["You keep %d%% of a fare, each clicker you take gets 25%%. A suggestion: Hexpress moves no gold."]:format(ns.MyShare())
end
