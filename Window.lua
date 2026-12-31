local _, W = ...
local ns = W.HX
local L = ns.L
local Core = LibStub("DonCore-1.0")
local Kit = Core:Get("Kit", 22) or Core:Get("Kit", 10) or Core:Get("Kit", 1)

---------------------------------------------------------------------------
-- The window (as Finddon's: DonCore's Kit, or with the option blizzLook the same blocks from the game's own templates,
-- "HexpressPanelBlizz"). A search box and one list: your ride, for a Warlock who offers rides the riders who asked,
-- the open drivers under a head per place (favourite places first), the last rides. Under it the buttons for what is picked, and for Warlocks the switch to offer
-- rides. It opens only by /hx, the minimap button or the addon list; nothing here opens it, flashes or sounds.
---------------------------------------------------------------------------
local UI = Kit
local lookNote = nil
local Win
local pick = { kind = nil, key = nil } -- "driver" + the driver's key, or "request" + the ride id
local search = ""                       -- what the search box holds, lower case (not saved)
local BAR, GAP, BTN_W, SEARCH_H = 30, 6, 150, 24
local WIN_W, WIN_H, BZ_W, BZ_H = 460, 420, 440, 430
local ICON = "Interface\\Icons\\Spell_Shadow_Twilight" -- Ritual of Summoning

local function Width(b, w)
  if b.Layout then b:Layout(w) else b:SetWidth(w) end
end

local function Label(b, text)
  if text then
    b:SetText(text)
    Width(b, BTN_W)
    b:Show()
  else
    b:Hide()
  end
end

local function PickedDriver()
  if pick.kind ~= "driver" then return nil end
  for _, d in ipairs(ns.Drivers()) do if d.key == pick.key then return d end end
  return nil
end

local function PickedRequest()
  if pick.kind ~= "request" then return nil end
  for _, r in ipairs(ns.Requests()) do if r.id == pick.key then return r end end
  return nil
end

-- what the two buttons do now: { text, fn } each, or nil
local function Actions()
  local r = PickedRequest()
  if r then
    if r.state ~= "accepted" then
      return { L["Accept and invite"], function() ns.Accept(r) end }, { L["Decline"], function() ns.Decline(r) end }
    end
    local stage, word = ns.NextStage(r)
    if stage then return { L[word], function() ns.Stage(r, stage) end } end
    return nil
  end
  if ns.RideActive() then
    -- (from "arrived" on the engine cancels nothing: the ride ends with the payment)
    local state = ns.Ride() and ns.Ride().state
    if state == "arrived" or state == "paying" then return nil end
    return { L["Cancel ride"], function() ns.CancelRide() end }
  end
  local d = PickedDriver()
  if d then
    return { L["Request ride"], function()
      local ok, why = ns.RequestRide(d.key)
      if not ok and why then ns.Print(why) end
    end }
  end
  return nil
end

local function StatusText()
  if ns.Asleep() then return L["Wuber is loaded: Hexpress rests while Wuber runs."] end
  local ride = ns.RideShown()
  if ride then
    local text = ns.RideText(ride)
    if ns.RideActive() or ride.state == "arrived" or ride.state == "paying" then
      return text .. "  " .. L["Fare: %s"]:format(ns.Money(ride.price))
    end
    return text
  end
  if ns.Driving() then return ns.DrivingText() end
  if not ns.Connected() then return L["Not on the ride network yet."] end
  if PickedDriver() then return L["Pick a driver, then Request ride."] end
  return L["Right click a place: favourite."]
end

-- the text of the search box in a driver's place, name or note
local function Matches(d)
  if search == "" then return true end
  for _, v in ipairs({ d.dest, d.name, d.service }) do
    v = ns.Str(v)
    if v and v:lower():find(search, 1, true) then return true end
  end
  -- the zone the place lies in and the short names players use ("plaguelands" and "lhc" find Light's Hope Chapel)
  local p = ns.PlaceInfo(d.dest)
  if p then
    for _, v in ipairs({ p.zone, p.short }) do
      v = ns.Str(v)
      if v and v:lower():find(search, 1, true) then return true end
    end
    for _, v in ipairs(type(p.names) == "table" and p.names or {}) do
      if type(v) == "string" and v:lower() == search then return true end
    end
  end
  return false
end

local function HeadTip(row)
  local it = row and row.item
  return it and it.text or "", nil, L["Left click: fold. Right click: favourite place."]
end
local function NoClick() end -- (a head with onClick is not folded by the list itself: the click comes to the list's onClick with its button)

-- right of a place's head: the zone it lies in, and whether it is a favourite
local function HeadRight(place)
  local p = ns.PlaceInfo(place)
  local zone = p and ns.Str(p.zone)
  if zone == place then zone = nil end
  if ns.IsFavPlace(place) then return zone and (L["Favourite"] .. "  ·  " .. zone) or L["Favourite"] end
  return zone
end

local function DriverRow(d)
  local parts = {}
  local note = ns.Str(d.service)
  if note and note ~= d.name then parts[#parts + 1] = note end
  if d.state ~= "open" then parts[#parts + 1] = L[d.state == "busy" and "busy" or "pausing"] end
  return { driver = d.key, title = tostring(d.name or d.key), sub = table.concat(parts, "  ·  "),
    right = ns.Money(d.price), icon = ICON, active = pick.kind == "driver" and pick.key == d.key }
end

local function Draw()
  if not (Win and Win.built) then return end
  local items = {}
  local closed = ns.db.closed
  if ns.Asleep() then
    items[#items + 1] = { title = L["Hexpress rests"], sub = L["Wuber is loaded: Hexpress rests while Wuber runs."], static = true }
  else
    local ride = ns.RideShown()
    if ride then
      items[#items + 1] = { kind = "group", text = L["Your ride"], right = tostring(ride.dest or "?"), static = true }
      items[#items + 1] = { title = tostring(ride.driver or "?"), sub = ns.RideText(ride),
        right = ns.Money(ride.price), icon = ICON, static = true }
    end
    -- a Warlock who offers rides: the riders who asked come first
    if ns.Driving() then
      local reqs = ns.Requests()
      items[#items + 1] = { kind = "group", text = L["Riders asking you"], count = #reqs, static = true }
      for _, r in ipairs(reqs) do
        items[#items + 1] = { request = r.id, title = tostring(r.name or r.buyer or "?"),
          sub = L["to %s"]:format(tostring(r.dest or "?")) .. "  ·  " .. ns.RequestText(r), right = ns.Money(r.price),
          active = pick.kind == "request" and pick.key == r.id }
      end
    end
    -- the drivers under a head per place: favourite places first, then by name; inside a place by fare, then by
    -- name (ns.Drivers' order). A search shows what matches, folded or not.
    local all = ns.Drivers()
    local places, byPlace, online, shown = {}, {}, {}, 0
    for _, d in ipairs(all) do
      online[d.key] = d
      if Matches(d) then
        shown = shown + 1
        local place = tostring(d.dest or "?")
        if not byPlace[place] then
          byPlace[place] = {}
          places[#places + 1] = place
        end
        table.insert(byPlace[place], d)
      end
    end
    table.sort(places, function(x, y)
      local fx, fy = ns.IsFavPlace(x), ns.IsFavPlace(y)
      if fx ~= fy then return fx end
      return x < y
    end)
    if #all == 0 then
      items[#items + 1] = { kind = "group", text = L["Drivers"], count = 0, static = true }
      items[#items + 1] = { title = L["No driver is open right now."], static = true,
        sub = ns.Connected() and L["The list fills by itself as drivers are heard."] or L["Not on the ride network yet."] }
    elseif shown == 0 then
      items[#items + 1] = { title = L["No open driver for \"%s\" right now."]:format(search), static = true,
        sub = L["%d drivers are open elsewhere. Clear the search to see them."]:format(#all) }
    end
    for _, place in ipairs(places) do
      local key = "place:" .. place
      local folded = search == "" and closed[key] == true
      items[#items + 1] = { kind = "group", place = place, text = place, count = #byPlace[place], collapsed = folded,
        right = HeadRight(place), plainCase = true, onClick = NoClick, tooltipFn = HeadTip }
      if not folded then
        for _, d in ipairs(byPlace[place]) do items[#items + 1] = DriverRow(d) end
      end
    end
    -- the last rides taken; one whose driver is open right now can be picked again
    local recent = ns.Recent()
    if #recent > 0 and search == "" then
      items[#items + 1] = { kind = "group", group = "recent", text = L["Last rides"], count = #recent, collapsed = closed.recent == true }
      if not closed.recent then
        for _, e in ipairs(recent) do
          local d = e.key and online[e.key]
          local sub = tostring(e.driver) .. "  ·  " .. tostring(date and date("%d.%m.", e.at) or "")
          if d then sub = sub .. "  ·  " .. L["online now"] end
          items[#items + 1] = { driver = d and d.key or nil, title = tostring(e.dest), sub = sub, right = ns.Money(e.price),
            static = not d, dim = not d, active = d and pick.kind == "driver" and pick.key == d.key or false }
        end
      end
    end
  end
  Win.list:SetItems(items)
  local a, b = Actions()
  Win.actFn, Win.act2Fn = a and a[2] or nil, b and b[2] or nil
  Label(Win.act, a and a[1] or nil)
  Label(Win.act2, b and b[1] or nil)
  if ns.IsWarlock() and not ns.Asleep() then
    Label(Win.drive, ns.Driving() and L["Stop offering rides"] or L["Offer rides"])
  else
    Label(Win.drive, nil)
  end
  if Win.SetStatus then Win:SetStatus(StatusText()) end
end

function ns.Refresh()
  if Win and Win:IsShown() then Draw() end
end

-- for the engine's news: several in one moment draw once (a busy network says DRIVERS many times a second)
local due = false
function ns.RefreshSoon()
  if due or not (Win and Win:IsShown()) then return end
  if not (C_Timer and C_Timer.After) then Draw() return end
  due = true
  ns.After(0.1, function()
    due = false
    ns.Refresh()
  end)
end

local function Place(win, w, h)
  if not win.built then return end
  win.search:ClearAllPoints()
  win.search:SetPoint("TOPLEFT", win.body, "TOPLEFT", win.blizz and 6 or 0, 0)
  win.search:Layout(math.max(60, w - (win.blizz and 8 or 0)))
  win.list:ClearAllPoints()
  win.list:SetPoint("TOPLEFT", win.body, "TOPLEFT", 0, -(SEARCH_H + GAP))
  local lw, lh = math.max(60, w), math.max(20, h - BAR - GAP - SEARCH_H - GAP)
  if win.list.sizedW ~= lw or win.list.sizedH ~= lh then
    win.list.sizedW, win.list.sizedH = lw, lh
    win.list:Resize(lw, lh)
  end
  win.act:ClearAllPoints()
  win.act:SetPoint("BOTTOMLEFT", win.body, "BOTTOMLEFT", 0, 2)
  win.act2:ClearAllPoints()
  win.act2:SetPoint("LEFT", win.act, "RIGHT", GAP, 0)
  win.drive:ClearAllPoints()
  win.drive:SetPoint("BOTTOMRIGHT", win.body, "BOTTOMRIGHT", 0, 2)
end

local function Build()
  local blizz = UI ~= Kit
  Win = UI.Window(blizz and "HexpressPanelBlizz" or "HexpressPanel", { title = "Hexpress", logo = ICON,
    options = "Hexpress", hint = "/hx options", footer = true, store = ns.db.win,
    width = blizz and BZ_W or WIN_W, height = blizz and BZ_H or WIN_H,
    min = { 380, 260 }, max = { 800, 900 },
    onLayout = function(win, w, h) Place(win, w, h) end })
  Win:Hide()
  Win.search = UI.SearchBox(Win.body, { placeholder = L["Place or driver"], onChange = function(text)
    local t = tostring(text or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
    if t == search then return end
    search = t
    Draw()
  end })
  Win.list = UI.List(Win.body, { onClick = function(it, button)
    if it.place then
      -- a place's head: right click marks the place as a favourite, left click folds it
      if button == "RightButton" then
        ns.ToggleFavPlace(it.place)
        return
      end
      local key = "place:" .. it.place
      ns.db.closed[key] = (not ns.db.closed[key]) or nil
    elseif it.driver then
      pick.kind, pick.key = "driver", it.driver
    elseif it.request then
      pick.kind, pick.key = "request", it.request
    else
      return
    end
    Draw()
  end, onToggle = function(it)
    if it.group then ns.db.closed[it.group] = it.collapsed and true or nil end
    Draw()
  end })
  Win.act = UI.Button(Win.body, "", { onClick = function()
    if Win.actFn then ns.SafeCall("button", Win.actFn) end
    Draw()
  end })
  Win.act2 = UI.Button(Win.body, "", { onClick = function()
    if Win.act2Fn then ns.SafeCall("button", Win.act2Fn) end
    Draw()
  end })
  Win.drive = UI.Button(Win.body, "", { onClick = function() ns.ToggleDriving() end })
  Win:SetScript("OnShow", function()
    ns.SafeCall("draw", Draw)
    -- the engine's own record of when a window was open (as Wuber's window writes it); that the window is open it
    -- reads from W.UI.IsShown (Core.lua) and looks for drivers more often then
    if W.FindLog and type(W.FindLog.Window) == "function" then ns.SafeCall("findlog", W.FindLog.Window, true) end
  end)
  Win:SetScript("OnHide", function()
    if W.FindLog and type(W.FindLog.Window) == "function" then ns.SafeCall("findlog", W.FindLog.Window, false) end
  end)
  Win.built = true
  Win:Layout()
end

local function PickUI()
  local kit, blizz, _, note = ns.LookKit()
  UI, lookNote = blizz and kit or Kit, note
end

local said
local function Create()
  PickUI()
  if UI == Kit then Build() return end
  -- Blizzard's blocks: any error while building leaves the half-built window hidden and the Kit builds it
  local ok, err = pcall(Build)
  if ok then return end
  if Win and Win.Hide then pcall(Win.Hide, Win) end
  Win = nil
  UI, lookNote = Kit, "kit (error: " .. tostring(err) .. ")"
  if not said then
    said = true
    ns.Print(L["The window could not be built in the game's look, it opens in the Don look. /hx diag says why."])
  end
  Build()
end

local function Ensure()
  if Win then return true end
  if not Kit then ns.Print("DonCore Kit?") return false end
  Create()
  return true
end

function ns.ToggleWindow()
  if not Ensure() then return end
  if Win:IsShown() then Win:Hide() else Win:Show() end
end

function ns.WindowShown() return Win ~= nil and Win:IsShown() and true or false end
function ns.WindowLook() return lookNote end
function ns.WindowState() return pick, Win end -- (tests, diag)

-- the option blizzLook changed: the window is built again in the other look the next time it opens (it was open: now)
function ns.WindowReset()
  if not Win then return end
  local open = Win:IsShown()
  Win:Hide()
  Win = nil
  if open then ns.ToggleWindow() end
end
