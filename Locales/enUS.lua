local _, W = ...
-- Hexpress's own part lives in W.HX: the addon's table W itself belongs to the engine (Engine\Core, Engine\Net, from
-- Wuber), which keeps W.L, W.db, W.On and many more names of its own.
W.HX = W.HX or {}
local ns = W.HX

-- Keys are the English texts; missing translations fall back to the key.
ns.L = setmetatable({}, { __index = function(_, k) return k end })
