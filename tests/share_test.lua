-- Test: Herausforderungen und Erfolge teilen (texlua tests/share_test.lua; Core unter ../freewood-forever-core oder FW_CORE)
local CORE = os.getenv("FW_CORE") or "../freewood-forever-core"
local fails, n = 0, 0
local function eq(a, b, m) n = n + 1; if a ~= b then fails = fails + 1; print("FEHLER " .. m, tostring(a), tostring(b)) end end
local function Frame()
    return setmetatable({ text = "" }, { __index = function(t, k)
        if k == "child" or k == "scroll" then local c = Frame(); rawset(t, k, c); return c end
        if k == "GetWidth" then return function() return 600 end end
        return function() return Frame() end
    end })
end
_G.CreateFrame = function() return Frame() end
_G.UIParent = Frame()
_G.C_Timer = { After = function() end }
local now = 1000
_G.time = function() return now end
_G.GetTime = function() return now end
_G.UnitName = function() return "Spieler" end
local sentMsgs = {}
local UI = setmetatable({ RegisterTab = function() end, Color = function() return 1, 1, 1 end }, { __index = function() return function() return Frame() end end })
local FW = { UI = UI, activeLocale = "enUS", modules = {}, locales = {}, chardb = {}, Util = { IsSecret = function() return false end },
    Print = function() end, Fire = function() end, RegisterEvent = function() end, UnregisterEvent = function() end, On = function() end,
    RequireAPI = function() return true end }
FW.L = setmetatable({}, { __index = function(_, k) return FW.locales[k] or k end })
function FW:AddLocale(loc, t) if loc == "enUS" then for k, v in pairs(t) do FW.locales[k] = v end end end
function FW:NewModule(name, opts)
    opts.db = {}
    for k, v in pairs(opts.defaults or {}) do opts.db[k] = type(v) == "table" and {} or v end
    opts.db.require = { on = false, t = 0, by = "" }; opts.db.settings = { share = true }
    opts.chardb = {}
    for k, v in pairs(opts.charDefaults or {}) do opts.chardb[k] = type(v) == "table" and {} or v end
    self.modules[name] = opts
    if name == "Rules" then FW.chardb = opts.chardb end
    return opts
end
_G.Freewood = FW
local NS = {}
local function CoreLoad(f) assert(loadfile(CORE .. "/" .. f))("Freewood-Core", FW) end
CoreLoad("Stats/StatsData.lua"); CoreLoad("Stats/AchData.lua")
CoreLoad("Core/RulesLocales.lua"); CoreLoad("Core/RulesData.lua"); CoreLoad("Core/Rules.lua")
assert(loadfile("Locales.lua"))("Freewood-Brett", NS)
assert(loadfile("Brett.lua"))("Freewood-Brett", NS)
assert(loadfile("BrettShare.lua"))("Freewood-Brett", NS)
local Brett, R = NS.Brett, FW.Rules
-- Senden abfangen
local out = {}
_G.C_ChatInfo = { SendAddonMessage = function(_, text) out[#out + 1] = text; return 0 end, RegisterAddonMessagePrefix = function() end }
_G.IsInGuild = function() return true end
_G.IsInGroup = function() return false end
FW.chardb = FW.modules.Rules.chardb
FW.chardb.rules = nil

-- Text <-> Definition
eq(Brett.ShareDec(Brett.ShareEnc("a|b~c,d=e%f äöü")), "a|b~c,d=e%f äöü", "Kodierung rund")
eq(Brett.ShareEnc("x|y~z,=%"):find("[|~,=]") , nil, "keine Trennzeichen im Text")
local def = {
    name = "Wehklagen solo", desc = "Ohne Gruppe, bitte.",
    goals = { { type = "kill", id = 3654, name = "Mutanus der Verschlinger", count = 1, inst = 43 } },
    rules = { { type = "nogroup" }, { type = "levelbelow", n = 25 } },
    warns = { { type = "level", n = 24, text = "Gleich Stufe 25, Vorsicht!" } },
    reward = { points = 20, title = "Solist", text = "Gut gemacht, 100% sicher" },
}
local rid = R.Save(def)
local payload = Brett.PackShare("c", R.Get(rid))
eq(payload:find("|", 1, true), nil, "kein Trennstrich im Text")
local back, art = Brett.UnpackShare(payload)
eq(art, "c", "Art Herausforderung"); eq(back ~= nil and back.name, "Wehklagen solo", "Name zurueck")
eq(back.goals[1].id, 3654, "Ziel-Kennung"); eq(back.goals[1].name, "Mutanus der Verschlinger", "Zielname")
eq(back.rules[2].n, 25, "Regelzahl"); eq(back.warns[1].text, "Gleich Stufe 25, Vorsicht!", "Warntext mit Komma")
eq(back.reward.text, "Gut gemacht, 100% sicher", "Belohnungstext mit Prozent")
eq(R.Describe(back), R.Describe(R.Get(rid)), "Klartext gleich")
-- Verfaelschtes wird verworfen
eq(Brett.UnpackShare("1~c~Name~d~5~t~x~g:evil,x=1"), nil, "unbekannter Baustein")
eq(Brett.UnpackShare("2~c~x"), nil, "falsche Fassung")
eq(Brett.UnpackShare("1~c~Name~d~5~t~x~g:level,n=999"), nil, "Zahl ausser Bereich")
eq(Brett.UnpackShare("1~c~Name~d~5~t~x~q:level,n=10"), nil, "unbekannte Bausteinart")
eq(Brett.UnpackShare(string.rep("x", 2000)), nil, "zu lang")

-- Erfolg
local aid = R.SaveAch({ name = "Huepfer", desc = "Springe {n} mal.", key = "jumps", t = { 10, 100, 1000 }, title = "der Springer" })
local ap = Brett.PackShare("a", R.GetAch(aid))
local ab, aart = Brett.UnpackShare(ap)
eq(aart, "a", "Art Erfolg"); eq(ab.t[3], 1000, "Schwelle"); eq(ab.key, "jumps", "Zaehler"); eq(ab.title, "der Springer", "Titel")
eq(Brett.UnpackShare("1~a~X~d~nope~t~1"), nil, "Erfolg mit unbekanntem Zaehler")
eq(Brett.UnpackShare("1~a~X~d~jumps~t~5.5"), nil, "Schwellen muessen steigen")

-- Einstellen
local oid, status = Brett.Share("c", rid)
eq(oid, 1, "erste Kennung"); eq(status, "new", "neu")
eq(#Brett.SharedList("c"), 1, "eigene in der Liste"); eq(Brett.SharedList("c")[1].mine, true, "als eigene markiert")
for _ = 1, 60 do now = now + 10; Brett.Pump() end
local hs = 0
for _, m in ipairs(out) do if m:sub(1, 2) == "H|" then hs = hs + 1 end end
eq(hs >= 1, true, "H-Nachricht eingereiht (Warteschlange)")
local _, st2 = Brett.Share("c", rid)
eq(st2, "updated", "zweites Mal: aktualisiert")
eq(select(2, Brett.Share("c", "nope")), "nodef", "unbekannte Definition")
local oa = Brett.Share("a", aid); eq(oa, 2, "Erfolg eingestellt (gemeinsamer Zaehler)")
eq(#Brett.SharedList("all"), 2, "zwei eigene")

-- Empfang von anderen
local function Rx(sender, text) Brett.OnMessage("GUILD", sender, text) end
local function Chunks(art, oid, rev, payload, sender)
    local total = math.ceil(#payload / 200)
    for i = 1, total do Rx(sender, string.format("H|%s|%d|%d|%d|%d|%s", art, oid, rev, i, total, payload:sub((i - 1) * 200 + 1, i * 200))) end
end
Chunks("c", 7, 1, payload, "Anna")
local list = Brett.SharedList("c")
local found
for _, it in ipairs(list) do if it.giver == "Anna" then found = it end end
eq(found ~= nil, true, "fremde Herausforderung angekommen")
eq(found.def.name, "Wehklagen solo", "Inhalt")
-- gleiche Fassung desselben Absenders wird neu eingelesen (ohne Fehler)
Chunks("c", 7, 1, Brett.PackShare("c", { name = "Anders", desc = "", goals = { { type = "level", n = 20 } }, rules = {}, warns = {}, reward = {} }), "Anna")
-- Muell wird nicht gespeichert
local before = #Brett.SharedList("all")
Rx("Bert", "H|c|1|1|1|1|1~c~Name~d~5~t~x~g:evil,x=1")
Rx("Bert", "H|z|1|1|1|1|x")
Rx("Bert", "H|c|1|1|99|99|x")
eq(#Brett.SharedList("all"), before, "ungueltige Daten nicht gespeichert")
-- Uebernehmen
local ok, err = Brett.TakeShared(found)
eq(ok ~= nil, true, "uebernommen"); eq(err, nil, "kein Fehler")
eq(Brett.IsTaken(found), true, "als uebernommen erkannt")
eq(R.Get(ok).src, "board", "Quelle Brett"); eq(R.Get(ok).author, "Anna", "Urheber")
eq(R.Describe(R.Get(ok)), R.Describe(R.Get(rid)), "gleicher Klartext")
eq(select(2, Brett.TakeShared(Brett.SharedList("c")[1])), "own", "eigene nicht uebernehmbar")
-- Zurueckziehen durch Absender
Rx("Anna", "G|c|7")
local still = false
for _, it in ipairs(Brett.SharedList("c")) do if it.giver == "Anna" then still = true end end
eq(still, false, "Rueckzug durch den Absender")
-- Fremder Rueckzug trifft nur eigene Eintraege des Absenders
Chunks("c", 8, 1, payload, "Anna")
Rx("Bert", "G|c|8")
local again = false
for _, it in ipairs(Brett.SharedList("c")) do if it.giver == "Anna" then again = true end end
eq(again, true, "fremder Rueckzug wirkt nicht")
-- Eigene zurueckziehen
eq(Brett.Unshare("c", 1), true, "eigene zurueckgezogen")
eq(#Brett.SharedList("a"), 1, "Erfolg bleibt")

print(string.format("%d Pruefungen, %d Fehler", n, fails))
os.exit(fails == 0 and 0 or 1)
