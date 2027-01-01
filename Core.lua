local addonName, W = ...
W.HX = W.HX or {}
local ns = W.HX
local L = ns.L
ns.Style = LibStub("DonCore-1.0"):Get("Style", 3) -- shared kit from DonCore (Libs\DonCore\Style.lua)
LibStub("DonCore-1.0"):Get("Settings", 1):Attach(addonName, ns) -- options from DonCore (Libs\DonCore\Settings.lua)

---------------------------------------------------------------------------
-- Hexpress (31.12.2026, Daniel: "bau ein eigenes Addon zur Nutzung von Wuber", then "Wuber Quellcode soll offen sein.
-- Nutzen wir das beste daraus, denn es funktioniert"). Warlock summons as a ride: see the Warlocks who offer one, where
-- to and for how much, ask one with a click; a Warlock can offer rides too. It speaks the network of the addon Wuber
-- 4.2.0 and meets its users there. The network code is Wuber's own (Engine\Core and Engine\Net, GPL-3.0-only, changed
-- as tools/hexpress/patch_engine.py lists); this file and the others outside Engine are Hexpress's own, in W.HX.
-- Daniel's rules for it: the game's look from DonCore, every driver treated alike (Hexpress sorts the list itself: by
-- price, then by name), nothing that comes up by itself (no pop-ups, toasts, sounds, adverts).
-- Own frame only: no hooksecurefunc, no HookScript, no Blizzard frame scripts, no StaticPopup calls.
---------------------------------------------------------------------------
ns.defaults = {
  win = {},            -- place and size of the window (DonCore Kit / Blizz)
  minimapButton = true,
  minimapAngle = 190,
  blizzLook = true,    -- the window in the game's look (DonCore Settings minor 6, ns.LookOption)
  price = 10000,       -- a driver's fare in copper (1g; Wuber clients hide fares under 1g)
  note = "",           -- a driver's short note beside the name (Wuber's field "service")
  eta = 10,            -- seconds a driver promises until the invite
  fareGold = 1,        -- the options' slider: price in whole gold (ns.SetPrice keeps both)
  -- (schema 2, Daniel 31.12.2026: "gruppeneinladung, und austritt immer standart automatisch") both on by default
  autoAccept = true,   -- accept the invite of the driver asked (handed to the engine at login)
  autoLeave = true,    -- leave the driver's group after a paid ride (the same)
  autoSummon = true,   -- accept the summon of the ride's own driver (Auto.lua)
  autoTrade = true,    -- Warlocks: open the trade with a rider who landed (Auto.lua)
  favPlaces = {},      -- places marked as favourites: [place] = true (first in the list)
  closed = {},         -- folded heads of the list: ["place:Ratchet"] = true, recent = true
  recent = {},         -- the last rides taken, newest first: { id, driver, key, dest, price, at }
  mapPins = true,      -- open drivers as marks on the world map (Map.lua)
  lineGreet = true,    -- a driver's whisper to their rider when the summon starts (Lines.lua)
  lineThanks = true,   -- and the thanks after the fare
  lineLang = "auto",   -- the default texts' language: auto (the client's), enUS, deDE
  lineText = {},       -- the driver's own words: [kind] = text
}
ns.SCHEMA = 2
ns.WORDMARK = "|cffffd100Hex|rpress"

-- the engine checks at login that every module another one names is loaded; Hexpress loads Core and Net only
W.partialLoad = true

---------------------------------------------------------------------------
-- Error guard: handlers, timers and UI callbacks run protected.
---------------------------------------------------------------------------
local MAX_ERRORS, MAX_MSG = 10, 160
local errors, warned = {}, false

local function Shorten(msg)
  msg = tostring(msg or "?"):gsub("\\", "/")
  msg = msg:gsub("[^%s:]*/([%w_]+%.[lx][um][al])", "%1")
  if #msg > MAX_MSG then msg = msg:sub(1, MAX_MSG) .. "..." end
  return msg
end

local function Record(context, err)
  if type(err) ~= "string" then err = "(unreadable error)" end
  local ok, msg = pcall(Shorten, err)
  if not ok then msg = "(unreadable error)" end
  for _, e in ipairs(errors) do
    if e.msg == msg and e.context == context then e.count = e.count + 1 return end
  end
  if #errors < MAX_ERRORS then errors[#errors + 1] = { context = context, msg = msg, count = 1 } end
  if not warned then
    warned = true
    print(ns.WORDMARK .. ": " .. L["an error occurred, /hx diag for details"])
  end
end
ns.Record = Record

function ns.Errors() return errors end

local function Done(context, ok, a, b, c)
  if ok then return a, b, c end
  pcall(Record, context, a)
end
function ns.SafeCall(context, fn, ...) return Done(context, pcall(fn, ...)) end
function ns.Guard(context, fn) return function(...) return ns.SafeCall(context, fn, ...) end end

function ns.After(delay, fn)
  if C_Timer and C_Timer.After then C_Timer.After(delay, ns.Guard("timer", fn)) end
end

---------------------------------------------------------------------------
-- Events on our own frame. Several modules may listen to one event.
---------------------------------------------------------------------------
local frame = CreateFrame("Frame")
local listeners, initCallbacks = {}, {}

function ns.On(event, fn)
  if not listeners[event] then
    listeners[event] = {}
    local ok = pcall(frame.RegisterEvent, frame, event) -- unknown events throw
    if not ok then listeners[event] = nil return false end
  end
  table.insert(listeners[event], fn)
  return true
end

function ns.OnInit(fn) table.insert(initCallbacks, fn) end

frame:RegisterEvent("ADDON_LOADED")
frame:SetScript("OnEvent", function(_, event, ...)
  if event == "ADDON_LOADED" then
    local name = ...
    if name ~= addonName then return end
    HexpressDB = type(HexpressDB) == "table" and HexpressDB or {}
    for k, v in pairs(ns.defaults) do
      if type(HexpressDB[k]) ~= type(v) then
        if type(v) == "table" then
          local copy = {}
          for i, x in pairs(v) do copy[i] = x end
          HexpressDB[k] = copy
        else
          HexpressDB[k] = v
        end
      end
    end
    -- schema 2: accepting the invite and leaving the group are on, also over what 0.1 and 0.2 saved as off
    if (tonumber(HexpressDB.schema) or 0) < 2 then HexpressDB.autoAccept, HexpressDB.autoLeave = true, true end
    HexpressDB.schema = ns.SCHEMA
    ns.db = HexpressDB
    for _, fn in ipairs(initCallbacks) do ns.SafeCall("init", fn) end
    return
  end
  if not ns.db then return end
  local list = listeners[event]
  if list then
    for i = 1, #list do ns.SafeCall(event, list[i], event, ...) end
  end
end)

---------------------------------------------------------------------------
-- Helpers
---------------------------------------------------------------------------
function ns.Print(msg) print(ns.WORDMARK .. ": " .. tostring(msg)) end

-- Secret values (Midnight rules) never reach comparisons or table keys in our code.
function ns.Usable(v)
  if type(v) == "nil" then return false end
  if canaccessvalue then
    local ok, r = pcall(canaccessvalue, v)
    if ok then return r and true or false end
    return false
  end
  if issecretvalue then
    local ok, r = pcall(issecretvalue, v)
    if ok then return not r end
    return false
  end
  return true
end

function ns.Str(v)
  if type(v) == "string" and ns.Usable(v) and v ~= "" then return v end
  return nil
end

function ns.Call(fn, ...)
  if type(fn) ~= "function" then return nil end
  local ok, a, b, c = pcall(fn, ...)
  if ok then return a, b, c end
  return nil
end

-- (as Finddon) the kit that builds the window: DonCore's Kit, or with the option blizzLook the same blocks from the
-- game's own templates. Returns the kit, true when it is Blizzard's, the Blizz module and, for the Kit, why (diag).
function ns.LookKit()
  local Core = LibStub("DonCore-1.0")
  local Kit = Core:Get("Kit", 22) or Core:Get("Kit", 10) or Core:Get("Kit", 1)
  if not (ns.db and ns.db.blizzLook) then return Kit, false, nil, "kit" end
  local Bz = Core:Get("Blizz", 5)
  if not Bz then return Kit, false, nil, "kit (no DonCore Blizz)" end
  local kit, miss = Bz.Kit()
  if kit then return kit, true, Bz, "blizzard" end
  return Kit, false, Bz, "kit (missing: " .. tostring(miss) .. ")"
end

-- "5g 25s", "50s", "free" in the client's language
function ns.Money(copper)
  copper = math.floor((tonumber(copper) or 0) + 0.5)
  if copper <= 0 then return L["free"] end
  local g, s, c = math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100
  local parts = {}
  if g > 0 then parts[#parts + 1] = g .. L["g"] end
  if s > 0 then parts[#parts + 1] = s .. L["s"] end
  if c > 0 then parts[#parts + 1] = c .. L["c"] end
  return table.concat(parts, " ")
end

---------------------------------------------------------------------------
-- The engine (Wuber's Core and Net). It sleeps while Wuber itself is loaded: one character must not answer twice.
---------------------------------------------------------------------------
function ns.Asleep() return W.asleep == true end

-- what the engine asks of a window: only whether it is open (it looks for drivers more often then)
W.UI = W.UI or {}
W.UI.IsShown = function() return ns.WindowShown and ns.WindowShown() or false end

-- the engine's news that change what the window shows
ns.OnInit(function()
  local function news()
    ns.SafeCall("recent", ns.NoteRide, ns.Ride()) -- (a ride that ended paid is written down once)
    if ns.RefreshSoon then ns.SafeCall("refresh", ns.RefreshSoon) end
  end
  for _, name in ipairs({ "DRIVERS", "RIDE", "REQUESTS", "SETTINGS", "NETWORK", "CLICKERS" }) do
    ns.SafeCall("listen", W.Listen, name, news)
  end
end)

function Hexpress_OnAddonCompartmentClick()
  if ns.ToggleWindow then ns.SafeCall("compartment", ns.ToggleWindow) end
end

---------------------------------------------------------------------------
-- Slash commands
---------------------------------------------------------------------------
SLASH_HEXPRESS1 = "/hx"
SLASH_HEXPRESS2 = "/hexpress"
ns.COMMANDS = {
  { "/hx", "show or hide the window" },
  { "/hx drive", "Warlocks: offer rides, or stop" },
  { "/hx price <gold>", "Warlocks: your fare, e.g. /hx price 2" },
  { "/hx note <text>", "Warlocks: a short note beside your name" },
  { "/hx greet <text>", "Warlocks: your whisper when the summon starts ({name}, {dest}, {price}; default: the standard text)" },
  { "/hx thanks <text>", "Warlocks: your whisper after the fare" },
  { "/hx click", "say that you can click for Warlocks, or stop" },
  { "/hx cancel", "cancel your ride" },
  { "/hx options", "open the options" },
  { "/hx diag", "report to copy (diag chat: in the chat)" },
  { "/hx help", "this list" },
}

function ns.PrintHelp()
  ns.Print(L["Commands:"])
  for _, c in ipairs(ns.COMMANDS) do print("  |cffebebeb" .. c[1] .. "|r  |cff9ea3ad" .. L[c[2]] .. "|r") end
end

function ns.DiagLines()
  local lines = {}
  local meta = C_AddOns and C_AddOns.GetAddOnMetadata or GetAddOnMetadata
  local version = meta and ns.Call(meta, "Hexpress", "Version")
  local build, toc
  if GetBuildInfo then
    local b, _, _, t = GetBuildInfo()
    build, toc = b, t
  end
  lines[#lines + 1] = ("Hexpress %s (network: Wuber %s), client %s (%s), locale %s"):format(tostring(version or "?"),
    tostring(W.VERSION or "?"), tostring(build or "?"), tostring(toc or "?"), tostring(GetLocale and GetLocale() or "?"))
  lines[#lines + 1] = "engine: " .. (ns.Asleep() and "asleep (Wuber is loaded)" or (W.loggedIn and "running" or "not started"))
  for _, l in ipairs(ns.StatusDiag and ns.StatusDiag() or {}) do lines[#lines + 1] = l end
  local net = ns.Str(ns.Call(W.NetStatus))
  if net then lines[#lines + 1] = "network: " .. net end
  if W.lastError then lines[#lines + 1] = "engine error: " .. Shorten(W.lastError) end
  if ns.WindowLook then lines[#lines + 1] = "window look: " .. tostring(ns.WindowLook()) end
  for _, e in ipairs(errors) do lines[#lines + 1] = ("%dx [%s] %s"):format(e.count, e.context, e.msg) end
  if #errors == 0 then lines[#lines + 1] = L["No errors."] end
  return lines
end

function ns.PrintDiag()
  ns.Print("diag")
  for _, l in ipairs(ns.DiagLines()) do print("  " .. l) end
end

-- the copy window from DonCore's Kit (Blizzard look when it can be built), else the chat
function ns.ShowDiag()
  local ok, shown = pcall(function()
    local title, hint = "Hexpress diag", L["Ctrl+A selects all, Ctrl+C copies."]
    local text = table.concat(ns.DiagLines(), "\n")
    local Core = LibStub("DonCore-1.0")
    local Bz = ns.db and ns.db.blizzLook and Core:Get("Blizz", 5)
    if Bz then
      local kit = Bz.Kit()
      if kit and kit.ShowCopy then
        local okB, d = pcall(kit.ShowCopy, title, hint, text)
        if okB and d then return d end
      end
    end
    local Kit = Core:Get("Kit", 1)
    if not (Kit and Kit.ShowCopy) then return nil end
    return Kit.ShowCopy(title, hint, text)
  end)
  if not ok then Record("diag window", shown) end
  if not (ok and shown) then ns.PrintDiag() end
end

function ns.Slash(msg)
  local raw = tostring(msg or ""):gsub("^%s+", ""):gsub("%s+$", "")
  local low = raw:lower()
  local arg = raw:gsub("^%S+%s*", "")
  if low == "" then
    ns.ToggleWindow()
  elseif low == "options" or low == "optionen" or low == "config" then
    if ns.OpenOptions then ns.OpenOptions() end
  elseif low == "drive" or low == "fahren" then
    ns.ToggleDriving()
  elseif low:match("^price") or low:match("^preis") then
    ns.SetPriceText(arg)
  elseif low:match("^note") or low:match("^notiz") then
    ns.SetNoteText(arg)
  elseif low:match("^greet") or low:match("^gruss") then
    ns.SetLineText("greet", arg)
  elseif low:match("^thanks") or low:match("^dank") then
    ns.SetLineText("thanks", arg)
  elseif low == "click" or low == "klick" then
    ns.SetCanClick(not ns.CanClick())
  elseif low == "cancel" or low == "abbrechen" then
    ns.CancelRide()
  elseif low == "diag" then
    ns.ShowDiag()
  elseif low == "diag chat" then
    ns.PrintDiag()
  else
    ns.PrintHelp()
  end
end

SlashCmdList["HEXPRESS"] = function(msg) ns.SafeCall("slash", ns.Slash, msg) end
