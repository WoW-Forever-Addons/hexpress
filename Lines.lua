local _, W = ...
local ns = W.HX
local L = ns.L

---------------------------------------------------------------------------
-- The driver's two whispers to their own rider (1.1.0, Daniel 31.12.2026: "automatische nachrichten des hexers mit
-- preis", "danach einen dank per whisper", "einstellbar was man schreibt mit einem vorausgewähltem standart text"):
--   greet    when the summon for that rider starts: where it goes and what it costs
--   thanks   when the fare came by trade
-- Each has its switch (ns.db.lineGreet, lineThanks) and its text. A whisper only, only to a rider whose request this driver accepted,
-- once per ride and kind, never in a fight or an instance (the game refuses chat from addons there: W.Restricted).
-- The text is the driver's: a default in English or German (ns.db.lineLang; the game does not say which language a
-- stranger plays), or their own words ("/hx greet <text>", "/hx thanks <text>"). {name}, {dest}, {price} are filled in.
-- Wuber does the same (Drive/AutoLines.lua: C_ChatInfo.SendChatMessage, whisper only).
---------------------------------------------------------------------------
ns.LINE_KINDS = { "greet", "thanks" }
ns.LINE_DEFAULT = {
  enUS = {
    greet = "Hexpress: summoning you to {dest} now, please accept the summon. The ride is {price}, I open the trade when you land.",
    thanks = "Thank you, {name}! Enjoy {dest}.",
  },
  deDE = {
    greet = "Hexpress: ich beschwöre dich jetzt nach {dest}, bitte nimm die Beschwörung an. Die Fahrt kostet {price}, ich öffne den Handel, sobald du da bist.",
    thanks = "Danke, {name}! Viel Spaß in {dest}.",
  },
}

local function Lang()
  local lang = ns.db and ns.db.lineLang
  if lang == "enUS" or lang == "deDE" then return lang end
  return (GetLocale and GetLocale() == "deDE") and "deDE" or "enUS"
end

-- the text of a line as it is set: the driver's own words, else the default of the chosen language
function ns.LineTemplate(kind)
  local own = ns.db and type(ns.db.lineText) == "table" and ns.Str(ns.db.lineText[kind])
  if own then return own, true end
  return ns.LINE_DEFAULT[Lang()][kind], false
end

local function PlainMoney(copper)
  copper = math.floor((tonumber(copper) or 0) + 0.5)
  local g, s = math.floor(copper / 10000), math.floor(copper % 10000 / 100)
  if g > 0 and s > 0 then return g .. "g " .. s .. "s" end
  if g > 0 then return g .. "g" end
  return s .. "s"
end

function ns.LineText(kind, r)
  local text = ns.LineTemplate(kind)
  if not text or type(r) ~= "table" then return nil end
  local name = tostring(r.name or r.buyer or ""):gsub("%-.*$", "")
  local fill = { name = name, dest = tostring(r.dest or ns.Place() or "?"), price = PlainMoney(r.price) }
  text = text:gsub("{(%a+)}", function(k) return fill[k] end)
  text = text:gsub("[%c|]", "")
  if #text > 255 then text = text:sub(1, 255) end
  return text
end

-- "/hx greet <text>", "/hx thanks <text>": the driver's own words; "default" or nothing goes back to the default
function ns.SetLineText(kind, text)
  text = ns.Str(text)
  if text then text = text:gsub("^%s+", ""):gsub("%s+$", "") end
  if text == "" or text == "default" or text == "standard" then text = nil end
  ns.db.lineText[kind] = text
  ns.Print(L[kind == "greet" and "Your greeting: %s" or "Your thanks: %s"]:format(ns.LineTemplate(kind)))
end

local SWITCH = { greet = "lineGreet", thanks = "lineThanks" }
function ns.LineOn(kind) return ns.db ~= nil and SWITCH[kind] ~= nil and ns.db[SWITCH[kind]] == true end
function ns.SetLineOn(kind, on) if SWITCH[kind] then ns.db[SWITCH[kind]] = on and true or false end end

local sent = {} -- [ride id .. kind] = true

local function Send(line, target)
  local ci = rawget(_G, "C_ChatInfo")
  local fn = type(ci) == "table" and ci.SendChatMessage or SendChatMessage
  if type(fn) ~= "function" then return false end
  fn(line, "WHISPER", nil, target)
  return true
end

-- the line `kind` to the rider of the accepted request r, when its switch is on; true when it went out
function ns.Line(kind, r)
  if type(r) ~= "table" or not ns.LineOn(kind) then return false end
  if not ns.Driving() or r.state ~= "accepted" then return false end
  local id = tostring(r.id or r.buyer or r.name) .. "/" .. kind
  if sent[id] then return false end
  if ns.Call(W.Restricted) == true then return false end
  local target = ns.Str(r.buyer) or ns.Str(r.name)
  local line = ns.LineText(kind, r)
  if not (target and line and line ~= "") then return false end
  sent[id] = true -- (before the call: an error never sends the same line twice)
  local ok, went = pcall(Send, line, target)
  if not ok then ns.Record("line", went) return false end
  return went == true
end
