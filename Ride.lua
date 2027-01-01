local _, W = ...
local ns = W.HX
local L = ns.L

---------------------------------------------------------------------------
-- Rides, both sides, on the engine's calls (Engine\Net): no window here, so the tests run it without one.
-- Rider: ns.Drivers() (every open driver, sorted by Hexpress alone: price, then name; nobody first for who they are),
--   ns.RequestRide(key), ns.CancelRide(), ns.Ride(), ns.RideText(ride).
-- Driver (Warlocks): ns.Driving(), ns.SetDriving(on), ns.SetPrice(copper), ns.Requests(), ns.Accept(r) (says yes and
--   invites), ns.Stage(r, stage), ns.Decline(r). The beacon others hear comes from ns.Beacon through W.SetLocalDriver.
-- Nothing here whispers in plain chat, plays a sound or opens anything.
---------------------------------------------------------------------------
local MIN = 10000 -- the network's lowest fare (W.MIN_PRICE): the engine sends no beacon below it, so there is no free fare

local function Num(v) return type(v) == "number" and ns.Usable(v) and v or nil end

---------------------------------------------------------------------------
-- Rider
---------------------------------------------------------------------------
-- the open drivers as the engine holds them (its own tables: read only), in Hexpress's order
function ns.Drivers()
  local list = ns.Call(W.DriversSorted, true)
  if type(list) ~= "table" then return {} end
  local out = {}
  for _, d in ipairs(list) do
    if type(d) == "table" and type(d.key) == "string" then out[#out + 1] = d end
  end
  table.sort(out, function(a, b)
    local pa, pb = tonumber(a.price) or 0, tonumber(b.price) or 0
    if pa ~= pb then return pa < pb end
    return tostring(a.name or a.key) < tostring(b.name or b.key)
  end)
  return out
end

-- the ride under way or just ended (the engine's table), or nil
function ns.Ride()
  local r = W.ride
  return type(r) == "table" and r or nil
end

function ns.RideActive() return ns.Call(W.RideActive) and true or false end

-- the ride worth showing: one under way, or one that ended less than a minute ago (the engine keeps the last ride
-- for good; a window that still says "Ride cancelled." an hour later says nothing useful)
local ENDED = { done = true, declined = true, cancelled = true, timeout = true, failed = true }
local KEEP = 60
local endedRide, endedAt
function ns.RideShown()
  local r = ns.Ride()
  if not r then return nil end
  if not ENDED[r.state] then
    endedRide = nil
    return r
  end
  local t = GetTime and GetTime() or 0
  if endedRide ~= r then
    endedRide, endedAt = r, t
    ns.After(KEEP + 1, function() if ns.RefreshSoon then ns.RefreshSoon() end end)
  end
  if t - endedAt > KEEP then return nil end
  return r
end

-- the last rides taken (ns.db.recent, newest first): a ride that ended paid is written down once
local RECENT_MAX = 30
function ns.NoteRide(r)
  if type(r) ~= "table" or r.state ~= "done" or type(ns.db) ~= "table" then return false end
  local list = ns.db.recent
  local id = ns.Str(r.id) or (tostring(r.driver) .. "/" .. tostring(r.dest))
  for _, e in ipairs(list) do if e.id == id then return false end end
  table.insert(list, 1, { id = id, driver = ns.Str(r.driver) or "?", key = ns.Str(r.driverKey), dest = ns.Str(r.dest) or "?",
    price = tonumber(r.price) or 0, at = time and time() or 0 })
  while #list > RECENT_MAX do table.remove(list) end
  local sum, n = ns.Spent()
  ns.db.spent, ns.db.taken = sum + (tonumber(r.price) or 0), n + 1
  return true
end

-- what all rides cost so far and how many they were (counted from 1.1.0 on; before that from the list)
function ns.Spent()
  local db = ns.db
  if type(db) ~= "table" then return 0, 0 end
  if db.taken == nil then
    local sum = 0
    for _, e in ipairs(db.recent or {}) do sum = sum + (tonumber(e.price) or 0) end
    db.spent, db.taken = sum, #(db.recent or {})
  end
  return tonumber(db.spent) or 0, tonumber(db.taken) or 0
end

function ns.Recent() return type(ns.db) == "table" and ns.db.recent or {} end

-- what the engine knows of a place by its name: { name, zone, names (short forms), short }, or nil
function ns.PlaceInfo(place)
  if not ns.Str(place) then return nil end
  local p = ns.Call(W.PlaceNamed, place)
  return type(p) == "table" and p or nil
end

-- favourite places
function ns.IsFavPlace(place) return type(ns.db) == "table" and ns.db.favPlaces[place] == true end
function ns.ToggleFavPlace(place)
  if type(place) ~= "string" or place == "" then return end
  ns.db.favPlaces[place] = (not ns.db.favPlaces[place]) or nil
  if ns.Refresh then ns.Refresh() end
end

-- whether the engine sits on the ride network's channel (drivers are heard there)
function ns.Connected()
  if ns.Asleep() then return false end
  return ns.Call(W.ChannelIndex) ~= nil
end

local WHY = {
  gone = "This driver is no longer listed.",
  self = "That is you.",
  active = "You already have a ride. Cancel it first.",
  paused = "This driver is pausing.",
  here = "You are there already.",
  group = "You are in another group. Leave it first.",
  purse = "You do not have enough gold for this fare.",
}

-- asks the driver for a ride; true, or false and the reason in the player's language
function ns.RequestRide(key)
  if ns.Asleep() then return false, L["Wuber is loaded: Hexpress rests while Wuber runs."] end
  local ok, r, why = pcall(W.RequestRide, key)
  if not ok then ns.Record("request", r) return false, L["The request could not be sent."] end
  if r then return true end
  return false, L[WHY[why] or "The request could not be sent."]
end

function ns.CancelRide()
  if not ns.RideActive() then return false end
  return ns.Call(W.CancelRide) and true or false
end

local STATE = {
  requesting = "Asking %s ...",
  accepted = "%s said yes. Wait for the invite.",
  invited = "%s invited you. Accept the invite.",
  ingroup = "In %s's group. Wait for the summon.",
  summoning = "%s is summoning you now.",
  portal = "The portal is up: you are being summoned.",
  arrived = "You arrived. Pay %s the fare by trade.",
  paying = "Paying %s ...",
  done = "Ride done. Thank you, %s!",
  declined = "%s said no.",
  cancelled = "Ride cancelled.",
  timeout = "%s did not answer.",
  failed = "The ride with %s did not work out.",
}

-- one line about the ride: where it stands, and the fare
function ns.RideText(r)
  if type(r) ~= "table" then return nil end
  local who = tostring(r.driver or "?")
  local text = L[STATE[r.state] or "Ride: %s"]:format(who)
  if r.state == "arrived" and (tonumber(r.price) or 0) <= 0 then text = L["You arrived. This ride was free."] end
  return text
end

---------------------------------------------------------------------------
-- Driver
---------------------------------------------------------------------------
function ns.IsWarlock() return ns.Call(W.IsWarlock) and true or false end

function ns.Driving()
  if ns.Asleep() or not W.db then return false end
  local c = ns.Call(W.Char)
  return type(c) == "table" and c.drive == true
end

-- the place this character stands at, as the network names it (the engine's word, else the game's zone), or nil
function ns.Place()
  local dest = ns.Str(ns.Call(W.DestHere))
  return dest or ns.Str(ns.Call(GetZoneText))
end

-- "You offer rides to Ratchet for 2g." (window, options, minimap button)
function ns.DrivingText()
  return L["You offer rides to %s for %s."]:format(ns.Place() or "?", ns.Money(ns.db.price))
end

-- what the network hears of this driver (W.SetLocalDriver): the place the character stands at, the fare, the note
function ns.Beacon()
  if not ns.Driving() then return nil end
  local dest = ns.Place()
  if not dest then return nil end
  local m = C_Map and ns.Call(C_Map.GetBestMapForUnit, "player")
  m = Num(m)
  local pos = m and ns.Call(C_Map.GetPlayerMapPosition, m, "player")
  local x, y
  if type(pos) == "table" then
    if type(pos.GetXY) == "function" then x, y = ns.Call(pos.GetXY, pos) else x, y = pos.x, pos.y end
  end
  local note = ns.Str(ns.db.note)
  local queue = 0
  for _, r in ipairs(ns.Requests()) do if r.state == "accepted" then queue = queue + 1 end end
  return { dest = dest, mapID = m, x = Num(x), y = Num(y), price = ns.db.price, service = note or ns.Call(W.Me),
    state = "open", team = 1, seats = 4, queue = queue }
end

-- true, or false and the reason
function ns.SetDriving(on)
  if ns.Asleep() then return false, L["Wuber is loaded: Hexpress rests while Wuber runs."] end
  if on and not ns.IsWarlock() then return false, L["Only Warlocks can offer rides."] end
  local ok, done, why = pcall(W.SetDriving, on and true or false)
  if not ok then ns.Record("drive", done) return false, L["That did not work."] end
  if not done then return false, L[why == "provider" and "Another addon drives for you." or "Only Warlocks can offer rides."] end
  return true
end

function ns.ToggleDriving()
  local on = not ns.Driving()
  local ok, why = ns.SetDriving(on)
  if not ok then ns.Print(why) return end
  if on then
    ns.Print(L["You offer rides to %s for %s. /hx drive stops it."]:format(ns.Place() or "?", ns.Money(ns.db.price)))
  else
    ns.Print(L["You no longer offer rides."])
  end
  if ns.Refresh then ns.Refresh() end
end

-- the fare: from 1g up, in whole copper; says the news to the network when driving
function ns.SetPrice(copper)
  copper = math.floor((tonumber(copper) or 0) + 0.5)
  if copper < MIN then copper = MIN end
  if copper > 9999999 then copper = 9999999 end
  ns.db.price = copper
  ns.db.fareGold = math.floor(copper / 10000)
  if ns.Driving() then ns.Call(W.SendBeacon) end
  if ns.Refresh then ns.Refresh() end
  return copper
end

-- "/hx price 2", "2,5"
function ns.SetPriceText(text)
  text = tostring(text or ""):lower():gsub("%s+", ""):gsub(",", "."):gsub("g$", "")
  local gold = tonumber(text)
  if not gold or gold < 0 then ns.Print(L["Your fare: %s. Change it with /hx price <gold>, e.g. /hx price 2."]:format(ns.Money(ns.db.price))) return end
  local set = ns.SetPrice(gold * 10000)
  ns.Print(L["Your fare: %s."]:format(ns.Money(set)))
  if gold * 10000 < MIN then ns.Print(L["The network takes no fare under 1g."]) end
end

-- the short note riders read beside the name (Wuber's field "service", at most 24 letters); "" takes it away.
-- Returns the note kept, or nil and true when the network's word filter refuses it.
function ns.SetNote(text)
  text = tostring(text or ""):gsub("%s+", " "):gsub("^ ", ""):gsub(" $", "")
  if text ~= "" then
    local clean, why = ns.Call(W.CleanService, text, ns.Call(W.Me))
    if why or type(clean) ~= "string" then return nil, true end
    text = clean
  end
  ns.db.note = text
  if ns.Driving() then ns.Call(W.SendBeacon) end
  if ns.Refresh then ns.Refresh() end
  return text
end

function ns.SetNoteText(text)
  local note, refused = ns.SetNote(text)
  if refused then ns.Print(L["The network does not take this note."]) return end
  if note == "" then ns.Print(L["Note removed."]) else ns.Print(L["Your note: %s"]:format(note)) end
end

-- the riders who asked (the engine's list: read only)
function ns.Requests()
  local list = W.incoming
  return type(list) == "table" and list or {}
end

-- says yes to a request and invites the rider (one click for the driver)
function ns.Accept(r)
  if type(r) ~= "table" then return false end
  if not ns.Call(W.AcceptRequest, r.id, ns.db.eta, r.buyer) then return false end
  if ns.Call(W.Invite, r.buyer) then ns.Call(W.SendStage, r.id, "invited", r.buyer) end
  return true
end

function ns.Decline(r)
  if type(r) ~= "table" then return false end
  return ns.Call(W.DeclineRequest, r.id, "busy", r.buyer) and true or false
end

-- tells the rider how the ride goes: "summoning", "portal", "arrived", "done"
function ns.Stage(r, stage)
  if type(r) ~= "table" then return false end
  return ns.Call(W.SendStage, r.id, stage, r.buyer) and true or false
end

-- the next step a driver can say for a request: the stage and its button text
local NEXT = {
  { "summoning", "Summoning" },
  { "arrived", "Arrived" },
  { "done", "Done" },
}
function ns.NextStage(r)
  if type(r) ~= "table" or r.state ~= "accepted" then return nil end
  local at = r.stage
  if at == nil or at == "invited" then return NEXT[1][1], NEXT[1][2] end
  if at == "summoning" or at == "portal" then return NEXT[2][1], NEXT[2][2] end
  if at == "done" or at == "failed" then return nil end
  return NEXT[3][1], NEXT[3][2]
end

function ns.RequestText(r)
  local at = r.state == "accepted" and (r.stage or "accepted") or "asks"
  local words = { asks = "asks for a ride", accepted = "accepted", invited = "invited", summoning = "summoning", portal = "portal up",
    arrived = "arrived", paid = "paid", done = "Done" }
  return L[words[at] or "accepted"]
end

function ns.StatusDiag()
  local lines = {}
  lines[#lines + 1] = ("drivers %d, ride %s, driving %s, requests %d, fare %s, connected %s"):format(#ns.Drivers(),
    tostring(ns.Ride() and ns.Ride().state or "none"), tostring(ns.Driving()), #ns.Requests(), tostring(ns.db and ns.db.price),
    tostring(ns.Connected()))
  return lines
end

---------------------------------------------------------------------------
-- Start: the beacon's source; nobody drives by a saved switch (a Warlock goes online by their own click each session)
---------------------------------------------------------------------------
ns.On("PLAYER_LOGIN", function()
  if ns.Asleep() then return end
  ns.SafeCall("local driver", W.SetLocalDriver, function()
    local ok, b = pcall(ns.Beacon)
    if ok then return b end
    ns.Record("beacon", b)
    return nil
  end)
  -- the two switches of the options that the engine acts on
  if type(W.db) == "table" then
    W.db.autoAccept = ns.db.autoAccept == true
    W.db.autoLeave = ns.db.autoLeave == true
  end
  local c = W.db and ns.Call(W.Char)
  if type(c) == "table" and c.drive == true then
    c.drive = false
    if W.loggedIn then ns.Call(W.SendBeacon) end
  end
end)
