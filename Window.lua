local _, W = ...
local ns = W.HX
local L = ns.L
local Core = LibStub("DonCore-1.0")
local Kit = Core:Get("Kit", 22) or Core:Get("Kit", 10) or Core:Get("Kit", 1)

---------------------------------------------------------------------------
-- The window (as Finddon's: DonCore's Kit, or with the option blizzLook the same blocks from the game's own templates,
-- "HexpressPanelBlizz"). One list under four tabs (1.1.0): Rides (search box, the open drivers under a head per
-- place, favourite places first), My rides (the last rides, what they cost), Clickers (say "I can click", Warlocks
-- who look for clickers; for a driving Warlock who offered and who is free), Drive (Warlocks only: the offer, the
-- riders who asked, today's fares, the two whispers). The ride that runs stands above every tab. Under the list the
-- buttons for what is picked. It opens only by /hx, the minimap button or the addon list; nothing here opens it, flashes or sounds.
---------------------------------------------------------------------------
local UI = Kit
local lookNote = nil
local Win
local pick = { kind = nil, key = nil } -- "driver" + the driver's key, or "request" + the ride id
local search = ""                       -- what the search box holds, lower case (not saved)
local tab = "rides"                     -- the tab shown: rides, mine, clickers, drive (not saved)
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

local function PickedAsk()
  if pick.kind ~= "ask" then return nil end
  for _, a in ipairs(ns.ClickerBoard()) do if a.key == pick.key then return a end end
  return nil
end

-- what the two buttons on the left do now: { text, fn } each, or nil
local function Actions()
  local r = PickedRequest()
  if r then
    if r.state ~= "accepted" then
      return { L["Accept and invite"], function() ns.Accept(r) end }, { L["Decline"], function() ns.Decline(r) end }
    end
    -- (taking a rider out of the group needs a real click in this client: it is this button, never by itself)
    local out = ns.InMyGroup(r) and { L["Remove from group"], function() ns.Kick(r) end } or nil
    local stage, word = ns.NextStage(r)
    if stage and r.stage ~= "paid" then return { L[word], function() ns.Stage(r, stage) end }, out end
    return out
  end
  if tab == "clickers" then
    local a = PickedAsk()
    if a then return { L["Offer to click"], function() ns.OfferClick(a.key) end } end
    if pick.kind == "clicker" then
      local name = pick.key
      return { L["Invite"], function() ns.InviteClicker(name) end }
    end
    return nil
  end
  if tab == "drive" then
    if not ns.IsWarlock() then return nil end
    return { L["Fare -1g"], function() ns.SetPrice((tonumber(ns.db.price) or 0) - 10000) end },
      { L["Fare +1g"], function() ns.SetPrice((tonumber(ns.db.price) or 0) + 10000) end }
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

-- the button on the right: text and what it does, or nil
local function RightAction()
  if ns.Asleep() then return nil end
  if tab == "clickers" then
    if ns.Driving() then
      local on = ns.Asking()
      return L[on and "Stop asking" or "Ask for clickers"], function() ns.SetAsking(not on) end
    end
    local on = ns.CanClick()
    return L[on and "Stop: I can click" or "I can click"], function() ns.SetCanClick(not on) end
  end
  if ns.IsWarlock() and (tab == "drive" or tab == "rides") then
    return L[ns.Driving() and "Stop offering rides" or "Offer rides"], function() ns.ToggleDriving() end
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
  if tab == "clickers" then return L["Shares are a suggestion. Hexpress moves no gold."] end
  if tab == "drive" then return ns.Driving() and ns.DrivingText() or L["Click a message to switch it on or off."] end
  if tab == "mine" then return L["A ride whose place has an open driver can be asked again."] end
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

local function Head(items, text, count)
  items[#items + 1] = { kind = "group", text = text, count = count, static = true }
end
local function Note(items, title, sub, right)
  items[#items + 1] = { title = title, sub = sub, right = right, static = true }
end

-- tab "Rides": the open drivers under a head per place (favourite places first, then by name; inside a place by fare,
-- then by name: ns.Drivers' order). A search shows what matches, folded or not.
local function DrawRides(items)
  local closed = ns.db.closed
  local all = ns.Drivers()
  local places, byPlace, shown = {}, {}, 0
  for _, d in ipairs(all) do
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
    Head(items, L["Drivers"], 0)
    Note(items, L["No driver is open right now."],
      ns.Connected() and L["The list fills by itself as drivers are heard."] or L["Not on the ride network yet."])
  elseif shown == 0 then
    Note(items, L["No open driver for \"%s\" right now."]:format(search),
      L["%d drivers are open elsewhere. Clear the search to see them."]:format(#all))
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
end

-- tab "My rides": the last rides taken; one whose place has an open driver right now can be asked again
local function DrawMine(items)
  local recent = ns.Recent()
  Head(items, L["Last rides"], #recent)
  if #recent == 0 then
    Note(items, L["No ride yet."], L["Rides you paid for are listed here."])
    return
  end
  local open = {}
  for _, d in ipairs(ns.Drivers()) do
    local place = tostring(d.dest or "?")
    if d.state == "open" and not open[place] then open[place] = d end -- (the cheapest: ns.Drivers' order)
  end
  for _, e in ipairs(recent) do
    local d = open[tostring(e.dest)]
    local sub = tostring(e.driver) .. "  ·  " .. tostring(date and date("%d.%m.", e.at) or "")
    if d then sub = sub .. "  ·  " .. L["open now: %s for %s"]:format(tostring(d.name or d.key), ns.Money(d.price)) end
    items[#items + 1] = { driver = d and d.key or nil, title = tostring(e.dest), sub = sub, right = ns.Money(e.price),
      static = not d, dim = not d, active = d and pick.kind == "driver" and pick.key == d.key or false }
  end
  local sum, n = ns.Spent()
  Head(items, L["In all"])
  Note(items, L["Spent on rides"], L["%d rides"]:format(n), ns.Money(sum))
end

-- tab "Drive" (Warlocks): the offer, the riders who asked, what came in today, the two whispers
local function DrawDrive(items)
  if not ns.IsWarlock() then
    Note(items, L["Only Warlocks can offer rides."])
    return
  end
  Head(items, L["Your offer"])
  Note(items, ns.Place() or "?", ns.Driving() and L["Open: riders see you at this place and can ask."]
    or L["Closed. Offer rides and riders see you at this place."], ns.Money(ns.db.price))
  local reqs = ns.Requests()
  Head(items, L["Riders asking you"], #reqs)
  if #reqs == 0 then Note(items, L["Nobody asks right now."]) end
  for _, r in ipairs(reqs) do
    items[#items + 1] = { request = r.id, title = tostring(r.name or r.buyer or "?"),
      sub = L["to %s"]:format(tostring(r.dest or "?")) .. "  ·  " .. ns.RequestText(r), right = ns.Money(r.price),
      active = pick.kind == "request" and pick.key == r.id }
  end
  local sum, n = ns.EarnedToday()
  Head(items, L["Today"])
  Note(items, L["Earned today"], L["%d rides"]:format(n), ns.Money(sum))
  Head(items, L["Whispers to your rider"])
  for _, kind in ipairs(ns.LINE_KINDS) do
    items[#items + 1] = { line = kind, title = L[kind == "greet" and "Greeting when the summon starts" or "Thanks after the fare"],
      sub = ns.LineTemplate(kind), right = L[ns.LineOn(kind) and "on" or "off"], dim = not ns.LineOn(kind) }
  end
end

-- tab "Clickers": say "I can click", the Warlocks who look for clickers, and for a Warlock who offers rides the
-- players who offered and who are free
local function DrawClickers(items)
  local function Ago(sec) return L["%d min ago"]:format(math.floor((tonumber(sec) or 0) / 60)) end
  if ns.Driving() then
    Head(items, L["Your crew"])
    local own = ns.OwnClickers()
    if ns.Asking() then
      Note(items, L["You are asking for clickers"], ns.MySplitText(), L["%d min left"]:format(ns.AskingLeft() or 0))
    else
      Note(items, L["Clickers in your group: %d of 2"]:format(own), ns.MySplitText())
    end
    local offers = ns.ClickerOffers()
    Head(items, L["Offered to click for you"], #offers)
    for _, o in ipairs(offers) do
      items[#items + 1] = { clicker = o.name, title = tostring(o.name), sub = Ago(o.age),
        active = pick.kind == "clicker" and pick.key == o.name }
    end
    local free = ns.ClickersFree()
    Head(items, L["Players who can click"], #free)
    for _, c in ipairs(free) do
      items[#items + 1] = { clicker = c.name, title = tostring(c.name),
        sub = tostring(c.place) .. (c.here and ("  ·  " .. L["in your zone"]) or ""),
        active = pick.kind == "clicker" and pick.key == c.name }
    end
    if #offers + #free == 0 then Note(items, L["Nobody yet."], L["Ask for clickers and players who can click see you."]) end
    return
  end
  Head(items, L["You as a clicker"])
  if ns.CanClick() then
    Note(items, L["You can click"], L["Warlocks who are short see you at %s and can invite you."]:format(ns.ClickerHere()),
      L["%d min left"]:format(ns.CanClickLeft() or 0))
  else
    Note(items, L["You do not offer to click"], L["Press \"I can click\" and Warlocks who need a clicker can invite you. Any class."])
  end
  local board = ns.ClickerBoard()
  Head(items, L["Warlocks looking for clickers"], #board)
  if #board == 0 then Note(items, L["No Warlock asks right now."]) end
  for _, a in ipairs(board) do
    local parts = { tostring(a.place), L["needs %d"]:format(tonumber(a.need) or 1) }
    local split = ns.SplitText(a.split, a.need)
    if split then parts[#parts + 1] = split end
    items[#items + 1] = { ask = a.key, title = tostring(a.name), sub = table.concat(parts, "  ·  "),
      right = a.offered and L["offered"] or nil, active = pick.kind == "ask" and pick.key == a.key }
  end
end

local DRAW = { rides = DrawRides, mine = DrawMine, drive = DrawDrive, clickers = DrawClickers }

local function Draw()
  if not (Win and Win.built) then return end
  local items = {}
  if ns.Asleep() then
    Note(items, L["Hexpress rests"], L["Wuber is loaded: Hexpress rests while Wuber runs."])
  else
    -- the ride that runs stands above every tab
    local ride = ns.RideShown()
    if ride then
      items[#items + 1] = { kind = "group", text = L["Your ride"], right = tostring(ride.dest or "?"), static = true }
      items[#items + 1] = { title = tostring(ride.driver or "?"), sub = ns.RideText(ride),
        right = ns.Money(ride.price), icon = ICON, static = true }
    end
    DRAW[tab](items)
  end
  Win.list:SetItems(items)
  local a, b = Actions()
  Win.actFn, Win.act2Fn = a and a[2] or nil, b and b[2] or nil
  Label(Win.act, a and a[1] or nil)
  Label(Win.act2, b and b[1] or nil)
  local text, fn = RightAction()
  Win.driveFn = fn
  Label(Win.drive, text)
  if Win.tabDrive and Win.tabDrive.SetShown then pcall(Win.tabDrive.SetShown, Win.tabDrive, ns.IsWarlock()) end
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
  win.lw, win.lh = w, h
  local top = 0
  if tab == "rides" then
    win.search:Show()
    win.search:ClearAllPoints()
    win.search:SetPoint("TOPLEFT", win.body, "TOPLEFT", win.blizz and 6 or 0, 0)
    win.search:Layout(math.max(60, w - (win.blizz and 8 or 0)))
    top = SEARCH_H + GAP
  else
    win.search:Hide()
  end
  win.list:ClearAllPoints()
  win.list:SetPoint("TOPLEFT", win.body, "TOPLEFT", 0, -top)
  local lw, lh = math.max(60, w), math.max(20, h - BAR - GAP - top)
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

local TABS = { { "rides", "Rides" }, { "mine", "My rides" }, { "clickers", "Clickers" }, { "drive", "Drive" } }

local function Build()
  local blizz = UI ~= Kit
  Win = UI.Window(blizz and "HexpressPanelBlizz" or "HexpressPanel", { title = "Hexpress", logo = ICON,
    options = "Hexpress", hint = "/hx options", footer = true, store = ns.db.win,
    width = blizz and BZ_W or WIN_W, height = blizz and BZ_H or WIN_H,
    min = { 380, 260 }, max = { 800, 900 },
    onLayout = function(win, w, h) Place(win, w, h) end,
    onTab = function(key)
      if not (Win and Win.built) then return end
      tab = DRAW[key] and key or "rides"
      if pick.kind ~= "driver" then pick.kind, pick.key = nil, nil end -- (a picked driver stays: Rides and My rides share it)
      if Win.lw then Place(Win, Win.lw, Win.lh) end
      ns.SafeCall("draw", Draw)
    end })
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
    elseif it.ask then
      pick.kind, pick.key = "ask", it.ask
    elseif it.clicker then
      pick.kind, pick.key = "clicker", it.clicker
    elseif it.line then
      ns.SetLineOn(it.line, not ns.LineOn(it.line))
    else
      return
    end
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
  Win.drive = UI.Button(Win.body, "", { onClick = function()
    if Win.driveFn then ns.SafeCall("button", Win.driveFn) end
    Draw()
  end })
  Win:SetScript("OnShow", function()
    ns.SafeCall("draw", Draw)
    -- the engine's own record of when a window was open (as Wuber's window writes it); that the window is open it
    -- reads from W.UI.IsShown (Core.lua) and looks for drivers more often then
    if W.FindLog and type(W.FindLog.Window) == "function" then ns.SafeCall("findlog", W.FindLog.Window, true) end
  end)
  Win:SetScript("OnHide", function()
    if W.FindLog and type(W.FindLog.Window) == "function" then ns.SafeCall("findlog", W.FindLog.Window, false) end
  end)
  for _, t in ipairs(TABS) do
    local b = Win:AddTab(t[1], L[t[2]])
    if t[1] == "drive" then Win.tabDrive = b end
  end
  Win.built = true
  if not DRAW[tab] then tab = "rides" end
  Win:SelectTab(tab)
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
function ns.WindowState() return pick, Win, tab end -- (tests, diag)

function ns.SelectTab(key)
  if not Ensure() then return end
  Win:SelectTab(key)
end

-- the window with this place in the search (a click on the world map's mark)
function ns.ShowSearch(text)
  if not Ensure() then return end
  if not Win:IsShown() then Win:Show() end
  Win:SelectTab("rides")
  search = tostring(text or ""):lower()
  if Win.search and Win.search.SetText then Win.search:SetText(tostring(text or "")) end
  ns.Refresh()
end

-- the option blizzLook changed: the window is built again in the other look the next time it opens (it was open: now)
function ns.WindowReset()
  if not Win then return end
  local open = Win:IsShown()
  Win:Hide()
  Win = nil
  if open then ns.ToggleWindow() end
end
