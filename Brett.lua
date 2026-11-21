-- Freewood-Brett: Auftragsbrett.
--
-- Spieler stellen Quests aus dem Creator aufs Brett. Andere sehen sie im Reiter "Brett" und koennen nach Kategorie filtern.
-- Verteilt wird ueber Addon-Nachrichten (Gilde, Gruppe, Schlachtzug und den verborgenen Kanal "FreewoodBrett").
-- Der Absender einer Addon-Nachricht wird vom Spiel gesetzt: Wer eine Quest einstellt (Nachricht "P"), ist der Geber.
-- Weitergegebenes ("R", "Y") zaehlt erst, wenn zwei verschiedene Spieler dasselbe melden.
--
-- Nachrichten (alle Teile durch "|" getrennt, Texte enthalten nie "|", "~" oder ","):
--   P|oid|rev|i|n|Teil         Quest des Absenders (Stand rev), Teil i von n
--   R|Geber|oid|rev|i|n|Teil   dieselbe Quest, von einem Dritten weitergegeben
--   X|oid                      Geber zieht die Quest zurueck
--   Y|Geber|oid                Rueckzug, von einem Dritten weitergegeben (7 Tage lang)
--   O|Anzahl                   "ich bin da" (alle 5 Minuten, solange eingeloggt)
--   Q|                         "was habt ihr?" beim Einloggen; andere antworten mit R und Y
--   C|Geber|oid|rev            Anfrage: "ich moechte diese Quest annehmen" (Absender = Anfragender)
--   A|Name|oid|rev|m|x|y|Summe Geber sagt zu und nennt seinen Ort und die vereinbarte Nachnahme-Summe (Absender muss der Geber sein)
--   D|Name|oid|Grund           Geber lehnt ab (taken, gone, changed, nopos)
--   V|Geber|oid|hash|ok        Pruefung durch einen Besitzer/Moderator: freigegeben (oder ...|no|Grund: abgelehnt)
--   W|Pruefer|Geber|oid|hash|ok[|no|Grund]   dieselbe Pruefung, von einem Dritten weitergegeben (zaehlt bei zwei Meldern)
--   S|an|t                     Pruefpflicht an/aus (nur von Besitzern/Moderatoren)
--   T|Setzer|an|t              dasselbe, weitergegeben (zaehlt bei zwei Meldern)
--   M|Geber|oid|hash|Grund     Meldung eines Spielers an die Dev (wird wiederholt, bis ein Dev mit Z quittiert)
--   Z|Melder|Geber|oid         Dev quittiert die Meldung ("wird geprueft von ...")
--   K|Geber|oid|Grund          Dev loescht eine Quest (nur von Besitzern/Moderatoren)
--   J|Dev|Geber|oid|Grund      dasselbe, weitergegeben (zaehlt bei zwei Meldern)
--   B|Name|an|t|Grund          Dev sperrt (an=1) oder entsperrt (an=0) einen Spieler
--   N|Dev|Name|an|t|Grund      dasselbe, weitergegeben (zaehlt bei zwei Meldern)
--   H|art|oid|rev|i|n|Teil     Herausforderung (art c) oder Erfolg (art a) des Absenders, Teil i von n (BrettShare.lua)
--   G|art|oid                  Absender zieht diese Herausforderung / diesen Erfolg zurueck
--
-- db.orders[schluessel] = { key, giver, oid, rev, name, text, reward, money, cat, lvl, req, once, exp, posted, seen, verified, objs }
-- chardb.mine[oid]      = { qid = Creator-ID, ...wie oben ohne key... }

local ADDON, NS = ...

local FW = _G.Freewood
if not FW or not FW:RequireAPI(1, ADDON) then
    return
end

local L = FW.L

local PREFIX = "FWBrett1"
local GLOBAL_CHANNEL = "FreewoodBrett"
local CHUNK = 200
local MAX_CHUNKS = 8
local MAX_MINE = 5
local MAX_PER_GIVER = 5
local MAX_ORDERS = 300
local MAX_OBJS = 6
local PRESENCE_EVERY = 300
local ONLINE_WINDOW = 720
local REANNOUNCE = 1800
local CANCEL_KEEP = 7 * 86400
local PURGE_EVERY = 600
local MAX_RELAY = 8
local ANSWER_COOLDOWN = 120
local MAX_MSG_MINUTE = 80
local GLOBAL_INTERVAL = 1.5
local MIN_INTERVAL = 1.5
local MAX_INTERVAL = 6
local MAX_QUEUE = 300

local function GetMeta(field)
    local fn = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
    if fn then
        local ok, v = pcall(fn, ADDON, field)
        if ok then return v end
    end
end

local Brett = FW:NewModule("Brett", {
    version = GetMeta("Version") or "dev",
    title = L.BRETT_TITLE,
    description = L.BRETT_DESC,
    defaults = { orders = {}, shared = {}, cancels = {}, reviews = {}, blocks = {}, reports = {}, require = { on = false, t = 0, by = "" }, settings = { share = true } },
    charDefaults = { mine = {}, nextOid = 1, shareMine = {}, nextShare = 1, accepted = {}, claims = {}, reports = {}, deals = {} },
})
NS.Brett = Brett
FW.Brett = Brett

Brett.DAY_CHOICES = { 1, 3, 7, 14, 30 }
Brett.MAX_MINE = MAX_MINE

local function Now() return _G.time and _G.time() or 0 end
local function Clock() return _G.GetTime and _G.GetTime() or 0 end
local function Trust() return FW.Codex and FW.Codex.Trust end
local function Creator() return FW.Creator end

------------------------------------------------------------------------
-- Namen
------------------------------------------------------------------------

local function Clean(sender)
    if type(sender) ~= "string" then return nil end
    if _G.Ambiguate then
        local ok, v = pcall(Ambiguate, sender, "none")
        if ok and v then return v end
    end
    return sender
end

local function KeyOf(name)
    local c = Clean(name)
    if not c or c == "" then return nil end
    local t = Trust()
    if t and t.Key then return t.Key(c) end
    return c:lower()
end
Brett.KeyOf = KeyOf

local function SelfKey()
    local t = Trust()
    local k = t and t.SelfKey and t.SelfKey()
    if k then return k end
    return KeyOf(_G.UnitName and (UnitName("player")) or "")
end
Brett.SelfKey = SelfKey

-- Eigener Name, wie die anderen ihn sehen (Vor- und Nachname)
function Brett.SelfName()
    local name, second
    if _G.UnitFullName then
        local ok, n, r = pcall(UnitFullName, "player")
        if ok then name, second = n, r end
    end
    if not name and _G.UnitName then name = (UnitName("player")) end
    if not name then return "?" end
    -- Realm ueber den Core: leerer Text vom Spiel zaehlt nicht (Forever_Failure F-37)
    local realm = (FW.Util and FW.Util.NormalizedRealm and FW.Util.NormalizedRealm())
        or ((_G.GetNormalizedRealmName and GetNormalizedRealmName() ~= "") and GetNormalizedRealmName())
        or (_G.GetRealmName and GetRealmName()) or ""
    local function Flat(s) return (tostring(s or ""):gsub("[%s%-]", ""):lower()) end
    if second and second ~= "" and Flat(second) ~= Flat(realm) then
        name = name .. " " .. second
    end
    return name
end

local function IsBlocked(name)
    local t = Trust()
    if t and t.RoleOf and t.RoleOf(name) == "blocked" then return true end
    -- Sperrliste des Bretts (von Besitzern/Moderatoren gesetzt)
    local blocks = Brett.db and Brett.db.blocks
    if blocks and t and t.Key then
        local b = blocks[t.Key(Clean(name) or "")]
        if b and b.on then return true end
    end
    return false
end
Brett.IsBlocked = IsBlocked

------------------------------------------------------------------------
-- Texte, Zahlen, Zerlegen
------------------------------------------------------------------------

local function Txt(v, max)
    v = tostring(v == nil and "" or v)
    v = v:gsub("[%c|~,]", " "):gsub("%s+", " "):gsub("^ ", ""):gsub(" $", "")
    return v:sub(1, max or 100)
end

local function Num(v)
    v = tonumber(v)
    return v and v == v and v ~= math.huge and v ~= -math.huge and v or nil
end

local function Split(s, sep)
    local out, pos = {}, 1
    while true do
        local a, b = s:find(sep, pos, true)
        if not a then
            out[#out + 1] = s:sub(pos)
            break
        end
        out[#out + 1] = s:sub(pos, a - 1)
        pos = b + 1
    end
    return out
end
Brett.Split = Split

local function Hash(text)
    local h = 5381
    for i = 1, #text do h = (h * 33 + text:byte(i)) % 99999989 end
    return h
end

------------------------------------------------------------------------
-- Auftrag <-> Text
------------------------------------------------------------------------

local TYPE_CODE = { kill = "k", collect = "c", ["goto"] = "g", talk = "t", cast = "s", mail = "m" }
local CODE_TYPE = {}
for t, c in pairs(TYPE_CODE) do CODE_TYPE[c] = t end

local function CleanObj(o)
    if type(o) ~= "table" then return nil end
    local t = o.type
    if t == "kill" or t == "talk" then
        local name, id = Txt(o.name, 60), Num(o.id)
        if name == "" and not id then return nil end
        return { type = t, name = name ~= "" and name or nil, id = id and math.floor(id) or nil,
            count = t == "kill" and math.max(1, math.min(999, math.floor(Num(o.count) or 1))) or nil }
    elseif t == "collect" then
        local id = Num(o.item)
        if not id or id <= 0 then return nil end
        return { type = t, item = math.floor(id), name = Txt(o.name, 60) ~= "" and Txt(o.name, 60) or nil,
            count = math.max(1, math.min(9999, math.floor(Num(o.count) or 1))) }
    elseif t == "cast" then
        local id, name = Num(o.spell), Txt(o.name, 60)
        if not id and name == "" then return nil end
        local tn, ti = Txt(o.tname, 60), Num(o.tid)
        return { type = t, spell = id and math.floor(id) or nil, name = name ~= "" and name or nil,
            tname = tn ~= "" and tn or nil, tid = ti and math.floor(ti) or nil }
    elseif t == "mail" then
        local to, item = Txt(o.to, 40), Num(o.item)
        if to == "" or not item or item <= 0 then return nil end
        return { type = t, to = to, item = math.floor(item), name = Txt(o.name, 60) ~= "" and Txt(o.name, 60) or nil,
            count = math.max(1, math.min(200, math.floor(Num(o.count) or 1))),
            cod = math.max(0, math.min(1000000000, math.floor(Num(o.cod) or 0))) }
    elseif t == "goto" then
        local m, x, y = Num(o.m), Num(o.x), Num(o.y)
        if not m or not x or not y or x < 0 or x > 1 or y < 0 or y > 1 then return nil end
        local nm = Txt(o.name, 60)
        return { type = t, m = math.floor(m), x = x, y = y, name = nm ~= "" and nm or nil, msg = Txt(o.msg, 120) ~= "" and Txt(o.msg, 120) or nil }
    end
    return nil
end

local function PackObj(o)
    local t = o.type
    local function S(v) return v == nil and "" or tostring(v) end
    if t == "kill" then return table.concat({ "k", Txt(o.name, 60), S(o.id), S(o.count) }, ",")
    elseif t == "collect" then return table.concat({ "c", S(o.item), S(o.count), Txt(o.name, 60) }, ",")
    elseif t == "goto" then return table.concat({ "g", S(o.m), string.format("%.4f", o.x), string.format("%.4f", o.y), Txt(o.name, 60), Txt(o.msg, 120) }, ",")
    elseif t == "talk" then return table.concat({ "t", Txt(o.name, 60), S(o.id) }, ",")
    elseif t == "cast" then return table.concat({ "s", S(o.spell), Txt(o.name, 60), Txt(o.tname, 60), S(o.tid) }, ",")
    elseif t == "mail" then return table.concat({ "m", Txt(o.to, 40), S(o.item), S(o.count), S(o.cod), Txt(o.name, 60) }, ",")
    end
    return nil
end

local function UnpackObj(s)
    local p = Split(s, ",")
    local t = CODE_TYPE[p[1] or ""]
    if not t then return nil end
    if t == "kill" then return CleanObj({ type = t, name = p[2], id = p[3], count = p[4] })
    elseif t == "collect" then return CleanObj({ type = t, item = p[2], count = p[3], name = p[4] })
    elseif t == "goto" then return CleanObj({ type = t, m = p[2], x = p[3], y = p[4], name = p[5], msg = p[6] })
    elseif t == "talk" then return CleanObj({ type = t, name = p[2], id = p[3] })
    elseif t == "cast" then return CleanObj({ type = t, spell = p[2], name = p[3], tname = p[4], tid = p[5] })
    elseif t == "mail" then return CleanObj({ type = t, to = p[2], item = p[3], count = p[4], cod = p[5], name = p[6] })
    end
end

-- Auftrag -> Text:  1~rev~cat~lvl~money~once~exp~class~faction~race~name~text~reward~obj~obj...
function Brett.Pack(o)
    local req = o.req or {}
    local parts = { "1", tostring(math.floor(o.rev or 1)), Txt(o.cat, 12), tostring(math.floor(o.lvl or 1)), tostring(math.floor(o.money or 0)),
        o.once and "1" or "0", tostring(math.floor(o.exp or 0)), Txt(req.class, 12), Txt(req.faction, 12), Txt(req.race, 30),
        Txt(o.name, 60), Txt(o.text, 300), Txt(o.reward, 120) }
    for i, ob in ipairs(o.objs or {}) do
        if i > MAX_OBJS then break end
        local p = PackObj(ob)
        if p then parts[#parts + 1] = p end
    end
    return table.concat(parts, "~")
end

-- Text -> Auftrag (streng geprueft) oder nil
function Brett.Unpack(s)
    if type(s) ~= "string" or #s > MAX_CHUNKS * CHUNK then return nil end
    local p = Split(s, "~")
    if p[1] ~= "1" or #p < 14 then return nil end
    local rev, lvl, money, exp = Num(p[2]), Num(p[4]), Num(p[5]), Num(p[7])
    if not rev or not lvl or not money or not exp then return nil end
    local C = Creator()
    local o = {
        rev = math.max(1, math.min(999999, math.floor(rev))),
        cat = "general",
        lvl = math.max(1, math.min(130, math.floor(lvl))),
        money = math.max(0, math.min(1000000000, math.floor(money))),
        once = p[6] == "1",
        exp = math.floor(exp),
        req = {},
        name = Txt(p[11], 60),
        text = Txt(p[12], 300),
        reward = Txt(p[13], 120),
        objs = {},
    }
    if o.name == "" then return nil end
    local cat = Txt(p[3], 12)
    for _, c in ipairs(C and C.CATEGORIES or {}) do if c == cat then o.cat = c end end
    local cls, fac = Txt(p[8], 12), Txt(p[9], 12)
    for _, c in ipairs(C and C.CLASSES or {}) do if c == cls then o.req.class = c end end
    for _, f in ipairs(C and C.FACTIONS or {}) do if f == fac then o.req.faction = f end end
    if Txt(p[10], 30) ~= "" then o.req.race = Txt(p[10], 30) end
    for i = 14, #p do
        if #o.objs >= MAX_OBJS then break end
        local ob = UnpackObj(p[i])
        if ob then o.objs[#o.objs + 1] = ob end
    end
    if #o.objs == 0 then return nil end
    return o
end

------------------------------------------------------------------------
-- Speicher
------------------------------------------------------------------------

-- Namen aus IDs (Gegenstand, Zauber), wenn der Auftrag keinen mitbringt
local function ResolveItem(id)
    if not id then return nil end
    local nm
    local cx = FW.Codex
    if cx and cx.ItemName then local ok, v = pcall(cx.ItemName, cx, id) if ok and type(v) == "string" and v ~= "" then nm = v end end
    if not nm and _G.GetItemInfo then local ok, v = pcall(GetItemInfo, id) if ok and type(v) == "string" then nm = v end end
    return nm
end

local function ResolveSpell(id)
    if not id then return nil end
    local function Name(v)
        if type(v) == "table" then v = v.name end
        return type(v) == "string" and v ~= "" and v or nil
    end
    local tries = {}
    if _G.C_Spell then
        if C_Spell.GetSpellName then tries[#tries + 1] = C_Spell.GetSpellName end
        if C_Spell.GetSpellInfo then tries[#tries + 1] = C_Spell.GetSpellInfo end
    end
    if _G.GetSpellInfo then tries[#tries + 1] = _G.GetSpellInfo end
    if _G.GetSpellLink then tries[#tries + 1] = function(i) local l = GetSpellLink(i) return l and l:match("%[(.-)%]") end end
    for _, fn in ipairs(tries) do
        local ok, v = pcall(fn, id)
        local nm = ok and Name(v)
        if nm then return nm end
    end
    return nil
end
-- Kreaturen/NPCs aus der Codex-Datenbank (wie im Levelplaner)
local function ResolveUnit(id)
    if not id then return nil end
    local C = FW.Creator
    if not (C and C.UnitNameOf) then return nil end
    local ok, v = pcall(C.UnitNameOf, id)
    if ok and type(v) == "string" and v ~= "" and v:sub(1, 1) ~= "#" then return v end
    return nil
end
Brett.ResolveItem, Brett.ResolveSpell, Brett.ResolveUnit = ResolveItem, ResolveSpell, ResolveUnit

-- Spur fuer das Dev-Log
local function Trace(text) pcall(FW.Fire, FW, "BRETT_TRACE", text) end
Brett.Trace = Trace

local function DB() return Brett.db end
local function CharDB() return Brett.chardb end

local function OrderKey(giverKey, oid) return giverKey .. "#" .. tostring(oid) end

local votes = {}        -- [schluessel] = { [melder] = true }  (nur im Speicher)
local buffers = {}      -- Stuecke noch nicht fertiger Auftraege
local heardRelay = {}   -- [schluessel|rev] = Zeit
local received = {}     -- [absender] = { t, n }
local answered = {}     -- [absender] = Zeit

function Brett.Presence(giverKey)
    local db = DB()
    db.presence = db.presence or {}
    return db.presence[giverKey]
end

function Brett.IsOnline(order)
    if order.key and order.key:match("^(.*)#") == SelfKey() then return true end
    local gk = order.key and order.key:match("^(.*)#")
    local t = gk and Brett.Presence(gk)
    return t ~= nil and Now() - t < ONLINE_WINDOW
end

local function Changed() FW:Fire("BRETT_CHANGED") end

local function CountBy(giverKey)
    local n, oldest, oldKey = 0, nil, nil
    for key, o in pairs(DB().orders) do
        if key:match("^(.*)#") == giverKey then
            n = n + 1
            if not oldest or o.oid < oldest then oldest, oldKey = o.oid, key end
        end
    end
    return n, oldKey
end

local function Trim()
    local db = DB()
    local n, oldest, oldKey = 0, nil, nil
    for key, o in pairs(db.orders) do
        n = n + 1
        if not oldest or (o.seen or 0) < oldest then oldest, oldKey = o.seen or 0, key end
    end
    if n > MAX_ORDERS and oldKey then db.orders[oldKey] = nil end
end

-- Nimmt einen Auftrag auf. direct = der Geber selbst hat ihn gesendet.
local function Store(order, giverName, direct)
    local db = DB()
    local gkey = KeyOf(giverName)
    if not gkey then return false end
    local key = OrderKey(gkey, order.oid)
    local cur = db.orders[key]
    if db.cancels[key] then return false end
    if order.exp <= Now() then return false end
    if cur and cur.rev > order.rev then return false end
    if cur and cur.rev == order.rev and (cur.verified or not direct) then return false end
    order.key, order.giver = key, Clean(giverName)
    order.verified = direct and true or false
    order.seen = Now()
    order.posted = cur and cur.posted or Now()
    if not cur then
        local n, _, oldKey = 0, nil, nil
        n, oldKey = CountBy(gkey)
        if n >= MAX_PER_GIVER and oldKey then db.orders[oldKey] = nil end
    end
    db.orders[key] = order
    Trim()
    Changed()
    return true
end

local function ApplyCancel(giverName, oid, extra)
    local db = DB()
    local gkey = KeyOf(giverName)
    if not gkey then return false end
    local key = OrderKey(gkey, oid)
    if gkey == SelfKey() then return false end
    local rec = { t = Now() }
    if extra then for k, v in pairs(extra) do rec[k] = v end end
    db.cancels[key] = rec
    if db.orders[key] then
        db.orders[key] = nil
        Changed()
    end
    return true
end

function Brett.Purge()
    local db = DB()
    local now = Now()
    local removed = 0
    for key, o in pairs(db.orders) do
        if (o.exp or 0) <= now then db.orders[key] = nil removed = removed + 1 end
    end
    for key, c in pairs(db.cancels) do
        if now - (c.t or 0) > CANCEL_KEEP then db.cancels[key] = nil end
    end
    local mine = CharDB().mine
    for oid, o in pairs(mine) do
        if (o.exp or 0) <= now then mine[oid] = nil end
    end
    for k, d in pairs(CharDB().deals or {}) do
        if (d.exp or 0) <= now then CharDB().deals[k] = nil end
    end
    if Brett.PurgePending then Brett.PurgePending(now) end
    if Brett.PurgeReviews then Brett.PurgeReviews(now) end
    if Brett.PurgeMod then Brett.PurgeMod(now) end
    for k, t in pairs(heardRelay) do
        if Clock() - t > 300 then heardRelay[k] = nil end
    end
    if removed > 0 then Changed() end
    return removed
end

------------------------------------------------------------------------
-- Versand (Warteschlange mit Abstand)
------------------------------------------------------------------------

local state = { queue = {}, nextSend = 0, interval = MIN_INTERVAL, lastGlobal = 0, channel = "off", started = false,
    stats = { tx = 0, rx = 0, throttled = 0, fail = 0, rejected = 0 } }
Brett.net = state

local function InstanceGroup()
    return _G.LE_PARTY_CATEGORY_INSTANCE and IsInGroup and IsInGroup(_G.LE_PARTY_CATEGORY_INSTANCE)
end

local function Distribution(kind)
    if kind == "guild" then
        if IsInGuild and IsInGuild() then return "GUILD" end
    elseif kind == "party" then
        if InstanceGroup() then return "INSTANCE_CHAT" end
        if IsInGroup and IsInGroup() and not (IsInRaid and IsInRaid()) then return "PARTY" end
    elseif kind == "raid" then
        if IsInRaid and IsInRaid() then
            if InstanceGroup() then return "INSTANCE_CHAT" end
            return "RAID"
        end
    elseif kind == "global" then
        if Brett.ChannelWanted() and GetChannelName then
            local id = GetChannelName(GLOBAL_CHANNEL)
            if type(id) == "number" and id > 0 then return "CHANNEL", id end
        end
    end
    return nil
end

local function Raw(dist, target, text)
    local api = _G.C_ChatInfo
    if not (api and api.SendAddonMessage) then return false, false end
    local ok, res = pcall(api.SendAddonMessage, PREFIX, text, dist, target)
    if ok and res ~= false and (type(res) ~= "number" or res == 0) then
        state.stats.tx = state.stats.tx + 1
        return true, false
    end
    if ok and (res == 3 or res == 8) then
        state.stats.throttled = state.stats.throttled + 1
        return false, true
    end
    state.stats.fail = state.stats.fail + 1
    return false, false
end

local function Enqueue(item)
    local q = state.queue
    if #q >= MAX_QUEUE then return false end
    q[#q + 1] = item
    return true
end

local function Broadcast(text, onlyGlobal)
    local used, sent = {}, 0
    for _, kind in ipairs(onlyGlobal and { "global" } or { "guild", "party", "raid", "global" }) do
        local dist, target = Distribution(kind)
        if dist then
            local key = dist .. tostring(target or "")
            if not used[key] then
                used[key] = true
                Enqueue({ dist = dist, target = target, text = text })
                sent = sent + 1
            end
        end
    end
    return sent
end

function Brett.Pump()
    local q = state.queue
    if #q == 0 then return false end
    local now = Clock()
    if now < state.nextSend then return false end
    for i = 1, #q do
        local item = q[i]
        if not (item.dist == "CHANNEL" and now - state.lastGlobal < GLOBAL_INTERVAL) then
            table.remove(q, i)
            if item.dist == "CHANNEL" then state.lastGlobal = now end
            local _, throttled = Raw(item.dist, item.target, item.text)
            if throttled then
                item.tries = (item.tries or 0) + 1
                if item.tries <= 8 then table.insert(q, 1, item) end
                state.interval = math.min(MAX_INTERVAL, state.interval * 1.6)
            else
                state.interval = math.max(MIN_INTERVAL, state.interval * 0.95)
            end
            state.nextSend = now + state.interval
            return true
        end
    end
    return false
end

-- Auftrag in Stuecken senden. via "P": eigener Auftrag; "R": weitergegeben (mit Geber)
local function SendOrder(order, giverName, relay, onlyGlobal)
    local payload = Brett.Pack(order)
    local n = math.ceil(#payload / CHUNK)
    if n > MAX_CHUNKS then return 0 end
    local sent = 0
    for i = 1, n do
        local part = payload:sub((i - 1) * CHUNK + 1, i * CHUNK)
        local text
        if relay then
            text = string.format("R|%s|%d|%d|%d|%d|%s", Txt(giverName, 40), order.oid, order.rev, i, n, part)
        else
            text = string.format("P|%d|%d|%d|%d|%s", order.oid, order.rev, i, n, part)
        end
        sent = sent + Broadcast(text, onlyGlobal)
    end
    return sent
end

------------------------------------------------------------------------
-- Empfang
------------------------------------------------------------------------

local function Allowed(skey)
    local now = Clock()
    local r = received[skey]
    if not r or now - r.t > 60 then
        r = { t = now, n = 0 }
        received[skey] = r
    end
    r.n = r.n + 1
    return r.n <= MAX_MSG_MINUTE
end

local function Vote(voteKey, relayerKey, giverKey)
    local set = votes[voteKey]
    if not set then
        set = {}
        votes[voteKey] = set
    end
    if relayerKey ~= giverKey then set[relayerKey] = true end
    local n = 0
    for _ in pairs(set) do n = n + 1 end
    return n >= 2
end

local function HandleChunk(relay, skey, sender, f)
    local base = relay and 3 or 2
    local giverName = relay and f[2] or Clean(sender)
    local oid, rev, i, n = Num(f[base]), Num(f[base + 1]), Num(f[base + 2]), Num(f[base + 3])
    local part = f[base + 4]
    if not (giverName and giverName ~= "" and oid and rev and i and n and part) then return end
    if n < 1 or n > MAX_CHUNKS or i < 1 or i > n or oid < 1 or oid > 1000000 then return end
    -- ein Rest nach dem Teil (sollte nie vorkommen) wird verworfen
    local bufKey = table.concat({ relay and "R" or "P", skey, KeyOf(giverName) or "?", math.floor(oid), math.floor(rev) }, "|")
    local buf = buffers[bufKey]
    if not buf then
        local cnt = 0
        for k, b in pairs(buffers) do if b.skey == skey then cnt = cnt + 1 end end
        if cnt >= 12 then return end
        buf = { t = Clock(), n = n, parts = {}, got = 0, skey = skey }
        buffers[bufKey] = buf
    end
    if buf.n ~= n then buffers[bufKey] = nil return end
    if not buf.parts[i] then buf.parts[i] = part buf.got = buf.got + 1 end
    if buf.got < buf.n then return end
    buffers[bufKey] = nil
    local order = Brett.Unpack(table.concat(buf.parts))
    if not order then state.stats.rejected = state.stats.rejected + 1 return end
    order.oid = math.floor(oid)
    order.rev = math.floor(rev)
    local gkey = KeyOf(giverName)
    if not gkey or IsBlocked(giverName) then return end
    if not relay then
        Store(order, giverName, true)
        return
    end
    -- weitergegeben: erst gueltig, wenn zwei verschiedene Spieler dasselbe melden
    heardRelay[OrderKey(gkey, order.oid) .. "|" .. order.rev] = Clock()
    local voteKey = table.concat({ "R", OrderKey(gkey, order.oid), order.rev, Hash(Brett.Pack(order)) }, "|")
    if Vote(voteKey, skey, gkey) then
        Store(order, giverName, false)
    end
end

local function SendOwn(onlyGlobal)
    local mine = CharDB().mine
    local self_ = Brett.SelfName()
    local sent = 0
    local list = {}
    for oid, o in pairs(mine) do list[#list + 1] = o end
    table.sort(list, function(a, b) return a.oid < b.oid end)
    for _, o in ipairs(list) do
        sent = sent + SendOrder(o, self_, false, onlyGlobal)
    end
    return sent
end

local function OwnCount()
    local n = 0
    for _ in pairs(CharDB().mine) do n = n + 1 end
    return n
end

function Brett.Announce()
    if not Brett.Sharing() then return 0 end
    local n = SendOwn()
    Broadcast("O|" .. OwnCount())
    if Brett.AnnounceReviews then Brett.AnnounceReviews() end
    if Brett.AnnounceMod then Brett.AnnounceMod() end
    if Brett.AnnounceShares then Brett.AnnounceShares() end
    Trace(string.format("Verkuendet: %d Stuecke eingereiht, Warteschlange %d, Kanal=%s, Gilde=%s", n, #state.queue, tostring(state.channel), tostring(Distribution("guild"))))
    return n
end

local function AnswerQuery(askerKey, asker)
    local now = Clock()
    if answered[askerKey] and now - answered[askerKey] < ANSWER_COOLDOWN then return end
    answered[askerKey] = now
    local db = DB()
    local list = {}
    for key, o in pairs(db.orders) do
        local gk = key:match("^(.*)#")
        if gk ~= askerKey and gk ~= SelfKey() and o.exp > Now() then list[#list + 1] = o end
    end
    table.sort(list, function(a, b) return (a.seen or 0) > (b.seen or 0) end)
    local picked = {}
    for i = 1, math.min(MAX_RELAY, #list) do picked[#picked + 1] = list[i] end
    local cancels = {}
    for key, c in pairs(db.cancels) do
        if #cancels < MAX_RELAY then cancels[#cancels + 1] = key end
    end
    local delay = 2 + math.random() * 6
    local function Send()
        if not Brett.Sharing() then return end
        for _, o in ipairs(picked) do
            local hk = o.key .. "|" .. o.rev
            -- hat schon jemand anderes dasselbe weitergegeben? dann nicht noch einmal
            if not (heardRelay[hk] and Clock() - heardRelay[hk] < delay + 30) then
                SendOrder(o, o.giver, true, true)
            end
        end
        if Brett.RelayReviews then Brett.RelayReviews(askerKey) end
        if Brett.RelayMod then Brett.RelayMod(askerKey) end
        for _, key in ipairs(cancels) do
            local gk, oid = key:match("^(.*)#(%d+)$")
            local giver = gk
            for _, o in pairs(db.orders) do if o.key and o.key:match("^(.*)#") == gk then giver = o.giver end end
            if gk and oid then Broadcast(string.format("Y|%s|%s", Txt(giver, 40), oid), true) end
        end
    end
    if _G.C_Timer and C_Timer.After then C_Timer.After(delay, Send) else Send() end
end

-- Eingang einer Addon-Nachricht (auch fuer Tests aufrufbar)
function Brett.OnMessage(channel, sender, text)
    if type(text) ~= "string" or #text > 255 or text == "" then return end
    local skey = KeyOf(sender)
    if not skey then return end
    state.stats.rx = state.stats.rx + 1
    if skey == SelfKey() then return end
    Trace(string.format("Empfangen von %s ueber %s: %s", tostring(sender), tostring(channel), text:sub(1, 40)))
    if IsBlocked(sender) then return end
    if not Allowed(skey) then return end
    local kind = text:sub(1, 1)
    local f = Split(text, "|")
    if kind == "P" then
        HandleChunk(false, skey, sender, f)
    elseif kind == "R" then
        HandleChunk(true, skey, sender, f)
    elseif kind == "V" or kind == "W" or kind == "S" or kind == "T" then
        if Brett.OnReviewMessage then Brett.OnReviewMessage(kind, skey, sender, f) end
    elseif kind == "M" or kind == "Z" or kind == "K" or kind == "J" or kind == "B" or kind == "N" then
        if Brett.OnModMessage then Brett.OnModMessage(kind, skey, sender, f) end
    elseif kind == "C" then
        if Brett.OnClaim then Brett.OnClaim(skey, sender, f) end
    elseif kind == "A" then
        if Brett.OnAccept then Brett.OnAccept(skey, sender, f) end
    elseif kind == "D" then
        if Brett.OnDeny then Brett.OnDeny(skey, sender, f) end
    elseif kind == "X" then
        local oid = Num(f[2])
        if oid and Brett.OnGiverWithdrew then Brett.OnGiverWithdrew(skey, math.floor(oid)) end
        if oid then ApplyCancel(Clean(sender), math.floor(oid)) end
    elseif kind == "Y" then
        local giver, oid = f[2], Num(f[3])
        local gkey = giver and KeyOf(giver)
        if gkey and oid and gkey ~= skey then
            if Vote(table.concat({ "Y", OrderKey(gkey, math.floor(oid)) }, "|"), skey, gkey) then
                ApplyCancel(giver, math.floor(oid))
            end
        end
    elseif kind == "O" then
        local db = DB()
        db.presence = db.presence or {}
        db.presence[skey] = Now()
        if Brett.OnPresence then Brett.OnPresence(skey) end
        Changed()
    elseif kind == "Q" then
        AnswerQuery(skey, Clean(sender))
    elseif kind == "H" or kind == "G" then
        if Brett.OnShareMessage then Brett.OnShareMessage(kind, skey, sender, f) end
    end
end

function Brett:OnAddonMessage(prefix, text, channel, sender)
    if prefix ~= PREFIX then return end
    Brett.OnMessage(channel, sender, text)
end

------------------------------------------------------------------------
-- Einstellen und Zurueckziehen
------------------------------------------------------------------------

function Brett.Sharing()
    return DB().settings.share ~= false
end

function Brett.MineList()
    local list = {}
    for oid, o in pairs(CharDB().mine) do list[#list + 1] = o end
    table.sort(list, function(a, b) return a.oid < b.oid end)
    return list
end

function Brett.MineCount() return OwnCount() end

-- Aus einer Creator-Quest einen Auftrag machen (ohne Start-/Abgabeort und Wegpunkte: die ergeben sich beim Annehmen)
function Brett.FromQuest(q)
    local mykey = SelfKey()
    local o = { name = q.name, text = q.text, reward = q.reward, money = q.money or 0, cat = q.cat or "general", lvl = q.lvl or 1,
        req = { class = q.req and q.req.class, faction = q.req and q.req.faction, race = q.req and q.req.race }, objs = {} }
    for _, ob in ipairs(q.objs or {}) do
        local c = CleanObj(ob)
        if c then
            -- Brief an den Geber selbst: "@" (beim Annehmen wird daraus der Name des Gebers)
            if c.type == "mail" and mykey and KeyOf(c.to) == mykey then c.to = "@" end
            if (c.type == "kill" or c.type == "talk") and not c.name then c.name = ResolveUnit(c.id) end
            if c.type == "cast" and not c.tname and c.tid then c.tname = ResolveUnit(c.tid) end
            if not c.name then
                if c.type == "collect" or c.type == "mail" then c.name = ResolveItem(c.item)
                elseif c.type == "cast" then
                    c.name = ResolveSpell(c.spell)
                    if not c.name then Trace("Zaubername nicht gefunden: " .. tostring(c.spell)) end
                end
            end
            o.objs[#o.objs + 1] = c
        end
    end
    return o
end

-- opts: { days = 1..30, once = true/false }. Rueckgabe: oid, "new" | "updated" oder nil, Grund
function Brett.Publish(qid, opts)
    opts = opts or {}
    local C = Creator()
    local q = C and C.Get(qid)
    if not q then return nil, "noquest" end
    local cdb = CharDB()
    local existing
    for oid, o in pairs(cdb.mine) do if o.qid == qid then existing = o end end
    if not existing and OwnCount() >= MAX_MINE then return nil, "full" end
    local o = Brett.FromQuest(q)
    if #o.objs == 0 then return nil, "objs" end
    local days = Num(opts.days) or 7
    days = math.max(1, math.min(30, math.floor(days)))
    o.exp = Now() + days * 86400
    o.once = opts.once and true or false
    o.qid = qid
    local status
    if existing then
        o.oid = existing.oid
        o.rev = existing.rev + 1
        status = "updated"
    else
        o.oid = cdb.nextOid
        cdb.nextOid = cdb.nextOid + 1
        o.rev = 1
        status = "new"
    end
    o.posted = existing and existing.posted or Now()
    cdb.mine[o.oid] = o
    -- auch in der eigenen Sicht aufs Brett
    local self_ = Brett.SelfName()
    local shown = Brett.Unpack(Brett.Pack(o))
    if shown then
        shown.oid, shown.rev = o.oid, o.rev
        local db = DB()
        local key = OrderKey(SelfKey() or "?", o.oid)
        shown.key, shown.giver, shown.verified, shown.seen, shown.posted = key, self_, true, Now(), o.posted
        shown.qid = qid
        db.orders[key] = shown
        db.cancels[key] = nil
    end
    if Brett.Sharing() then Brett.Announce() end
    Changed()
    return o.oid, status
end

function Brett.Withdraw(oid)
    local cdb = CharDB()
    local o = cdb.mine[oid]
    if not o then return false end
    cdb.mine[oid] = nil
    local db = DB()
    local key = OrderKey(SelfKey() or "?", oid)
    db.orders[key] = nil
    db.cancels[key] = { t = Now() }
    if Brett.Sharing() then Broadcast("X|" .. oid) end
    Changed()
    return true, o.name
end

------------------------------------------------------------------------
-- Liste fuer die Oberflaeche
------------------------------------------------------------------------

-- Passt der Auftrag zum Spieler? (Klasse, Fraktion, Volk, Stufe)
function Brett.Fits(order)
    local r = order.req or {}
    if r.class and _G.UnitClass then
        local _, token = UnitClass("player")
        if token and token ~= r.class then return false, "class" end
    end
    if r.faction and _G.UnitFactionGroup then
        local f = UnitFactionGroup("player")
        if f and f ~= r.faction then return false, "faction" end
    end
    if r.race and _G.UnitRace then
        local name, token = UnitRace("player")
        local want = r.race:lower()
        if not ((name and name:lower() == want) or (token and token:lower() == want)) then return false, "race" end
    end
    return true
end

-- filter: { cat = "beasts" | nil, mine = bool, fit = bool }
function Brett.List(filter)
    filter = filter or {}
    local list = {}
    local hidden = 0
    local me = SelfKey()
    local now = Now()
    for key, o in pairs(DB().orders) do
        local mine = key:match("^(.*)#") == me
        if (o.exp or 0) > now and (not filter.cat or o.cat == filter.cat) and (not filter.mine or mine) and (not filter.fit or Brett.Fits(o)) then
            local st = Brett.ReviewOf and Brett.ReviewOf(o)
            if mine or not ((filter.hideRejected and st == "rejected") or (filter.reviewed and st ~= "approved")) then
                list[#list + 1] = o
            else
                hidden = hidden + 1
            end
        end
    end
    table.sort(list, function(a, b)
        local am, bm = a.key:match("^(.*)#") == me, b.key:match("^(.*)#") == me
        if am ~= bm then return am end
        local ao, bo = Brett.IsOnline(a), Brett.IsOnline(b)
        if ao ~= bo then return ao end
        if (a.posted or 0) ~= (b.posted or 0) then return (a.posted or 0) > (b.posted or 0) end
        return a.key < b.key
    end)
    return list, hidden
end

function Brett.IsMine(order)
    return order and order.key and order.key:match("^(.*)#") == SelfKey()
end

-- Eine Zeile je Ziel (ohne Fortschritt)
function Brett.ObjLine(ob, giver)
    local L2 = FW.L
    local function Money(c) local C = Creator() return C and C.FormatMoney and C.FormatMoney(c) or tostring(c) end
    local t = ob.type
    if t == "kill" then return string.format(L2.BRETT_OBJ_KILL, ob.name or ResolveUnit(ob.id) or ("#" .. tostring(ob.id)), ob.count or 1)
    elseif t == "collect" then return string.format(L2.BRETT_OBJ_COLLECT, ob.count, ob.name or ResolveItem(ob.item) or ("#" .. tostring(ob.item)))
    elseif t == "goto" then return string.format(L2.BRETT_OBJ_GOTO, ob.name or string.format("%.1f / %.1f", ob.x * 100, ob.y * 100))
    elseif t == "talk" then return string.format(L2.BRETT_OBJ_TALK, ob.name or ResolveUnit(ob.id) or ("#" .. tostring(ob.id)))
    elseif t == "cast" then
        local nm = ob.name or ResolveSpell(ob.spell) or (L2.BRETT_SPELL_ID and string.format(L2.BRETT_SPELL_ID, tostring(ob.spell))) or ("#" .. tostring(ob.spell))
        if ob.tname or ob.tid then return string.format(L2.BRETT_OBJ_CAST_ON, nm, ob.tname or ResolveUnit(ob.tid) or ("#" .. tostring(ob.tid))) end
        return string.format(L2.BRETT_OBJ_CAST, nm)
    elseif t == "mail" then
        local to = ob.to == "@" and (giver or L2.BRETT_ME) or ob.to
        return string.format(L2.BRETT_OBJ_MAIL, ob.count, ob.name or ResolveItem(ob.item) or ("#" .. tostring(ob.item)), to) ..
            ((ob.cod or 0) > 0 and string.format(L2.BRETT_OBJ_MAIL_COD, Money(ob.cod)) or "")
    end
    return "?"
end

------------------------------------------------------------------------
-- Pruefung durch Besitzer und Moderatoren (Dev)
------------------------------------------------------------------------

-- Inhalt ohne Stand und Ablauf: jede Aenderung des Gebers macht die Quest wieder ungeprueft
function Brett.ContentHash(order)
    local c = {}
    for k, v in pairs(order) do c[k] = v end
    c.rev, c.exp = 1, 0
    return Hash(Brett.Pack(c))
end

-- Darf ein Name pruefen? (Besitzer oder Moderator)
local function IsReviewerName(name)
    local t = Trust()
    local r = t and t.RoleOf and t.RoleOf(name)
    return r == "owner" or r == "moderator"
end
Brett.IsReviewerName = IsReviewerName

-- Darf dieser Charakter pruefen? (braucht das Modul Freewood-Dev, nur eine Bequemlichkeit: Empfaenger pruefen den Absender)
function Brett.CanReview()
    local cx = FW.Codex
    if not (cx and cx.DevModule) then return false end
    return IsReviewerName(SelfKey())
end

-- "approved" | "rejected" | nil (keine Pruefung oder Inhalt inzwischen geaendert), dazu der Eintrag
function Brett.ReviewOf(order)
    local r = order and order.key and DB().reviews[order.key]
    if not r or r.hash ~= Brett.ContentHash(order) then return nil end
    return r.ok and "approved" or "rejected", r
end

function Brett.HasStaleReview(order)
    local r = order and order.key and DB().reviews[order.key]
    return r ~= nil and r.hash ~= Brett.ContentHash(order)
end

local function StoreReview(key, rec)
    local db = DB()
    local cur = db.reviews[key]
    if cur and cur.t >= rec.t and cur.hash == rec.hash and cur.ok == rec.ok then return false end
    if cur and cur.t > rec.t then return false end
    db.reviews[key] = rec
    Changed()
    return true
end

local function SendReview(order, rec)
    local gname = order.giver
    local text = string.format("V|%s|%d|%s|%s", Txt(gname, 40), order.oid, tostring(rec.hash), rec.ok and "ok" or ("no|" .. Txt(rec.reason, 100)))
    Broadcast(text)
end

function Brett.Review(order, ok, reason)
    if not Brett.CanReview() then return false, "norights" end
    if not order or not order.key then return false, "none" end
    if Brett.IsMine(order) then return false, "mine" end
    local rec = { hash = Brett.ContentHash(order), ok = ok and true or false, by = Brett.SelfName(), reason = Txt(reason, 100), t = Now() }
    StoreReview(order.key, rec)
    if Brett.Sharing() then SendReview(order, rec) end
    Trace(string.format("Pruefung: %s von %s -> %s", tostring(order.name), tostring(order.giver), ok and "freigegeben" or ("abgelehnt: " .. rec.reason)))
    return true
end

function Brett.TakeBackReview(order)
    if not Brett.CanReview() then return false, "norights" end
    if order and order.key then DB().reviews[order.key] = nil Changed() end
    return true
end

function Brett.RequireOn() return DB().require.on == true end

function Brett.SetRequire(on)
    if not Brett.CanReview() then return false, "norights" end
    local r = DB().require
    r.on, r.t, r.by = on and true or false, Now(), Brett.SelfName()
    if Brett.Sharing() then Broadcast(string.format("S|%d|%d", on and 1 or 0, r.t)) end
    Trace("Pruefpflicht " .. (on and "an" or "aus"))
    Changed()
    return true
end

local function ApplyRequire(by, on, t)
    local r = DB().require
    if t <= (r.t or 0) or t > Now() + 600 then return false end
    r.on, r.t, r.by = on, t, Clean(by)
    Changed()
    return true
end

-- Nachrichten V, W, S, T
function Brett.OnReviewMessage(kind, skey, sender, f)
    local senderName = Clean(sender)
    if kind == "V" then
        if not IsReviewerName(senderName) then return end
        local giver, oid, hash, verdict = f[2], Num(f[3]), Num(f[4]), f[5]
        local gkey = giver and KeyOf(giver)
        if not (gkey and oid and hash and (verdict == "ok" or verdict == "no")) then return end
        StoreReview(OrderKey(gkey, math.floor(oid)), { hash = math.floor(hash), ok = verdict == "ok", by = senderName,
            reason = verdict == "no" and Txt(f[6], 100) or "", t = Now() })
    elseif kind == "W" then
        local reviewer, giver, oid, hash, verdict = f[2], f[3], Num(f[4]), Num(f[5]), f[6]
        local gkey = giver and KeyOf(giver)
        if not (reviewer and IsReviewerName(reviewer) and gkey and oid and hash and (verdict == "ok" or verdict == "no")) then return end
        local reason = verdict == "no" and Txt(f[7], 100) or ""
        if KeyOf(reviewer) == skey then return end
        local vk = table.concat({ "W", KeyOf(reviewer), gkey, math.floor(oid), math.floor(hash), verdict, reason }, "|")
        if Vote(vk, skey, KeyOf(reviewer)) then
            StoreReview(OrderKey(gkey, math.floor(oid)), { hash = math.floor(hash), ok = verdict == "ok", by = Clean(reviewer), reason = reason, t = Now() })
        end
    elseif kind == "S" then
        if not IsReviewerName(senderName) then return end
        local on, t = f[2], Num(f[3])
        if (on == "0" or on == "1") and t then ApplyRequire(senderName, on == "1", math.floor(t)) end
    elseif kind == "T" then
        local by, on, t = f[2], f[3], Num(f[4])
        if not (by and IsReviewerName(by) and (on == "0" or on == "1") and t) then return end
        if KeyOf(by) == skey then return end
        if Vote(table.concat({ "T", KeyOf(by), on, math.floor(t) }, "|"), skey, KeyOf(by)) then
            ApplyRequire(by, on == "1", math.floor(t))
        end
    end
end

-- Pruefer: eigene Entscheidungen und die Pruefpflicht gelegentlich erneut verkuenden, damit Neue sie bekommen
function Brett.AnnounceReviews()
    if not Brett.CanReview() then return end
    local db = DB()
    local me = Brett.SelfName()
    local n = 0
    for key, r in pairs(db.reviews) do
        local o = db.orders[key]
        if o and r.by == me and r.hash == Brett.ContentHash(o) and n < 20 then
            SendReview(o, r)
            n = n + 1
        end
    end
    if (db.require.t or 0) > 0 and db.require.by == me then
        Broadcast(string.format("S|%d|%d", db.require.on and 1 or 0, db.require.t))
    end
end

function Brett.PurgeReviews(now)
    local db = DB()
    for key, r in pairs(db.reviews) do
        if not db.orders[key] and now - (r.t or 0) > CANCEL_KEEP then db.reviews[key] = nil end
    end
end

-- Auf eine Anfrage "Q" hin: bekannte Pruefungen und die Pruefpflicht weitergeben
function Brett.RelayReviews(askerKey)
    local db = DB()
    local sent = 0
    for key, r in pairs(db.reviews) do
        local o = db.orders[key]
        if o and sent < MAX_RELAY and key:match("^(.*)#") ~= askerKey and r.by then
            Broadcast(string.format("W|%s|%s|%d|%s|%s", Txt(r.by, 40), Txt(o.giver, 40), o.oid, tostring(r.hash), r.ok and "ok" or ("no|" .. Txt(r.reason, 100))), true)
            sent = sent + 1
        end
    end
    local q = db.require
    if (q.t or 0) > 0 and (q.by or "") ~= "" then
        Broadcast(string.format("T|%s|%d|%d", Txt(q.by, 40), q.on and 1 or 0, q.t), true)
    end
end

local function Say(text)
    if FW.Print then FW:Print(text) end
end

local function MoneyText(c)
    local C = Creator()
    return C and C.FormatMoney and C.FormatMoney(c or 0) or tostring(c or 0)
end

------------------------------------------------------------------------
-- Melden, Loeschen, Sperren
------------------------------------------------------------------------
-- Jeder kann eine Quest melden. Die Meldung wird wiederholt, bis ein Dev (Besitzer/Moderator) sie quittiert.
-- Nur Besitzer und Moderatoren koennen Quests loeschen und Spieler sperren; Empfaenger pruefen den Absender.

local MAX_REPORTS_OWN = 5
local MAX_REPORTS_DEV = 100
local MAX_BLOCKS = 200
local REPORT_KEEP = 3 * 86400
local REPORT_DEV_KEEP = 14 * 86400
local REPORT_RESEND = 600
local ackSent = {}

local function Blocks()
    local db = DB()
    db.blocks = db.blocks or {}
    return db.blocks
end

local function DevReports()
    local db = DB()
    db.reports = db.reports or {}
    return db.reports
end

local function OwnReports()
    local c = CharDB()
    c.reports = c.reports or {}
    return c.reports
end

-- Eigene Meldung zu einer Quest: nil | "sent" | "ack", dazu der Eintrag
function Brett.ReportState(order)
    local r = order and order.key and OwnReports()[order.key]
    if not r then return nil end
    return r.ack and "ack" or "sent", r
end

-- Meldungen anderer zu einer Quest (nur fuer Pruefer sichtbar): Liste { by, reason, t }
function Brett.ReportsFor(order)
    local out = {}
    if not (order and order.key) then return out end
    for _, r in pairs(DevReports()) do
        if r.okey == order.key then out[#out + 1] = r end
    end
    table.sort(out, function(a, b) return (a.t or 0) < (b.t or 0) end)
    return out
end

local function SendReport(r)
    Broadcast(string.format("M|%s|%d|%s|%s", Txt(r.giver, 40), r.oid, tostring(r.hash), Txt(r.reason, 100)))
end

-- Text zum Einfuegen in eine Blizzard-Meldung (das Spiel erlaubt Addons nicht, diese zu senden)
function Brett.ReportText(order, reason)
    if not order then return "" end
    return string.format("Freewood Brett: Spieler %s, Quest \"%s\" (Nr. %s). %s", tostring(order.giver or "?"), tostring(order.name or "?"),
        tostring(order.oid or "?"), Txt(reason, 100))
end

function Brett.Report(order, reason)
    if not order or not order.key then return false, "none" end
    if Brett.IsMine(order) then return false, "mine" end
    if not Brett.Sharing() then return false, "nosharing" end
    local own = OwnReports()
    if own[order.key] then return false, "reported" end
    local n = 0
    for _ in pairs(own) do n = n + 1 end
    if n >= MAX_REPORTS_OWN then return false, "toomany" end
    local r = { giver = order.giver, oid = order.oid, okey = order.key, name = order.name, hash = Brett.ContentHash(order),
        reason = Txt(reason, 100), t = Now(), sent = Clock() }
    own[order.key] = r
    SendReport(r)
    -- die Quest selbst mitgeben, damit die Dev genau sieht, was gemeint ist
    SendOrder(order, order.giver, true, true)
    Trace(string.format("Gemeldet: %s von %s (%s)", tostring(order.name), tostring(order.giver), r.reason))
    Changed()
    return true
end

local function ApplyBlock(by, name, on, t, reason, local_)
    local key = KeyOf(name)
    if not key or key == SelfKey() then return false end
    if IsReviewerName(name) then return false end
    local b = Blocks()
    local cur = b[key]
    if cur and (cur.t or 0) >= t then return false end
    if t > Now() + 600 then return false end
    b[key] = { name = Clean(name), on = on and true or false, by = Clean(by), t = t, reason = Txt(reason, 100) }
    local count = 0
    for _ in pairs(b) do count = count + 1 end
    if count > MAX_BLOCKS then
        local oldest, ot
        for k, v in pairs(b) do if k ~= key and (not ot or (v.t or 0) < ot) then oldest, ot = k, v.t or 0 end end
        if oldest then b[oldest] = nil end
    end
    if on then
        local db = DB()
        for okey in pairs(db.orders) do
            if okey:match("^(.*)#") == key then db.orders[okey] = nil end
        end
        for rk, r in pairs(DevReports()) do if r.gkey == key then DevReports()[rk] = nil end end
    end
    Changed()
    return true
end

local function RequireDev()
    if not Brett.CanReview() then return false, "norights" end
    return true
end

function Brett.Block(name, reason, on)
    local ok, why = RequireDev()
    if not ok then return false, why end
    if on == nil then on = true end
    local key = KeyOf(name)
    if not key then return false, "none" end
    if key == SelfKey() then return false, "mine" end
    if IsReviewerName(name) then return false, "reviewer" end
    local t = Now()
    local cur = Blocks()[key]
    if cur and (cur.t or 0) >= t then t = cur.t + 1 end
    if not ApplyBlock(Brett.SelfName(), name, on, t, reason) then return false, "none" end
    if Brett.Sharing() then
        Broadcast(string.format("B|%s|%d|%d|%s", Txt(name, 40), on and 1 or 0, t, Txt(reason, 100)))
    end
    Trace(string.format("%s: %s (%s)", on and "Gesperrt" or "Entsperrt", tostring(name), Txt(reason, 100)))
    return true
end

function Brett.Unblock(name) return Brett.Block(name, "", false) end

function Brett.BlockList()
    local out = {}
    for key, b in pairs(Blocks()) do if b.on then out[#out + 1] = b end end
    table.sort(out, function(a, b) return (a.name or "") < (b.name or "") end)
    return out
end

-- Dev loescht eine Quest eines anderen
local function RemoveOwnByDev(oid, by, reason)
    local mine = CharDB().mine
    local o = mine[oid]
    if not o then return end
    mine[oid] = nil
    local key = OrderKey(SelfKey() or "?", oid)
    DB().orders[key] = nil
    Say(string.format(FW.L.BRETT_DEVDELETED, tostring(o.name or "?"), tostring(by or "?"), (reason or "") ~= "" and reason or "-"))
    Changed()
end

function Brett.DevDelete(order, reason)
    local ok, why = RequireDev()
    if not ok then return false, why end
    if not order or not order.key then return false, "none" end
    if Brett.IsMine(order) then return false, "mine" end
    reason = Txt(reason, 100)
    ApplyCancel(order.giver, order.oid, { by = Brett.SelfName(), reason = reason, giver = order.giver })
    DB().reviews[order.key] = nil
    for rk, r in pairs(DevReports()) do if r.okey == order.key then DevReports()[rk] = nil end end
    if Brett.Sharing() then Broadcast(string.format("K|%s|%d|%s", Txt(order.giver, 40), order.oid, reason)) end
    Trace(string.format("Geloescht: %s von %s (%s)", tostring(order.name), tostring(order.giver), reason))
    Changed()
    return true
end

local function ApplyDevDelete(dev, giver, oid, reason)
    local gkey = KeyOf(giver)
    if not gkey then return end
    if gkey == SelfKey() then
        RemoveOwnByDev(oid, dev, reason)
        return
    end
    ApplyCancel(giver, oid, { by = Clean(dev), reason = Txt(reason, 100), giver = Clean(giver) })
    for rk, r in pairs(DevReports()) do if r.okey == OrderKey(gkey, oid) then DevReports()[rk] = nil end end
end

-- Nachrichten M, Z, K, J, B, N
function Brett.OnModMessage(kind, skey, sender, f)
    local senderName = Clean(sender)
    if kind == "M" then
        if not Brett.CanReview() then return end
        local giver, oid, hash, reason = f[2], Num(f[3]), Num(f[4]), Txt(f[5], 100)
        local gkey = giver and KeyOf(giver)
        if not (gkey and oid and hash) then return end
        oid = math.floor(oid)
        local okey = OrderKey(gkey, oid)
        if gkey == skey then return end
        local rk = okey .. "|" .. skey
        local reps = DevReports()
        local cur = reps[rk]
        if not cur then
            local n, total = 0, 0
            for _, r in pairs(reps) do
                total = total + 1
                if r.skey == skey then n = n + 1 end
            end
            if n >= MAX_REPORTS_OWN or total >= MAX_REPORTS_DEV then return end
            local o = DB().orders[okey]
            reps[rk] = { okey = okey, gkey = gkey, giver = Clean(giver), oid = oid, hash = math.floor(hash), reason = reason,
                by = senderName, skey = skey, t = Now(), name = o and o.name or nil }
            Trace(string.format("Meldung von %s: %s von %s (%s)", tostring(senderName), tostring(o and o.name or oid), tostring(giver), reason))
            Changed()
        end
        -- quittieren (hoechstens einmal pro Minute je Melder und Quest)
        local ak = rk
        if not (ackSent[ak] and Clock() - ackSent[ak] < 60) then
            ackSent[ak] = Clock()
            Broadcast(string.format("Z|%s|%s|%d", Txt(senderName, 40), Txt(giver, 40), oid))
        end
    elseif kind == "Z" then
        if not IsReviewerName(senderName) then return end
        local reporter, giver, oid = f[2], f[3], Num(f[4])
        if not (reporter and giver and oid) then return end
        if KeyOf(reporter) ~= SelfKey() then return end
        local gkey = KeyOf(giver)
        local r = gkey and OwnReports()[OrderKey(gkey, math.floor(oid))]
        if r and not r.ack then
            r.ack = senderName
            r.ackT = Now()
            Say(string.format(FW.L.BRETT_REPORT_ACK, tostring(r.name or "?"), tostring(senderName)))
            Changed()
        end
    elseif kind == "K" then
        if not IsReviewerName(senderName) then return end
        local giver, oid = f[2], Num(f[3])
        if not (giver and oid) then return end
        ApplyDevDelete(senderName, giver, math.floor(oid), Txt(f[4], 100))
    elseif kind == "J" then
        local dev, giver, oid = f[2], f[3], Num(f[4])
        if not (dev and giver and oid and IsReviewerName(dev)) then return end
        if KeyOf(dev) == skey then return end
        local reason = Txt(f[5], 100)
        if Vote(table.concat({ "J", KeyOf(dev), KeyOf(giver) or "?", math.floor(oid) }, "|"), skey, KeyOf(dev)) then
            ApplyDevDelete(dev, giver, math.floor(oid), reason)
        end
    elseif kind == "B" then
        if not IsReviewerName(senderName) then return end
        local name, on, t = f[2], f[3], Num(f[4])
        if not (name and (on == "0" or on == "1") and t) then return end
        ApplyBlock(senderName, name, on == "1", math.floor(t), Txt(f[5], 100))
    elseif kind == "N" then
        local dev, name, on, t = f[2], f[3], f[4], Num(f[5])
        if not (dev and name and (on == "0" or on == "1") and t and IsReviewerName(dev)) then return end
        if KeyOf(dev) == skey then return end
        local reason = Txt(f[6], 100)
        if Vote(table.concat({ "N", KeyOf(dev), KeyOf(name) or "?", on, math.floor(t) }, "|"), skey, KeyOf(dev)) then
            ApplyBlock(dev, name, on == "1", math.floor(t), reason)
        end
    end
end

-- Melder: unquittierte Meldungen erneut senden. Dev: eigene Sperren und Loeschungen gelegentlich erneut verkuenden.
function Brett.AnnounceMod()
    local own = OwnReports()
    local now = Clock()
    for key, r in pairs(own) do
        if not r.ack and (not r.sent or now - r.sent >= REPORT_RESEND) then
            r.sent = now
            SendReport(r)
        end
    end
    if not Brett.CanReview() then return end
    local me = Brett.SelfName()
    local n = 0
    for key, b in pairs(Blocks()) do
        if b.by == me and n < 20 then
            Broadcast(string.format("B|%s|%d|%d|%s", Txt(b.name, 40), b.on and 1 or 0, b.t, Txt(b.reason, 100)))
            n = n + 1
        end
    end
    for key, c in pairs(DB().cancels) do
        if c.by == me and c.giver and n < 30 then
            local oid = key:match("#(%d+)$")
            if oid then Broadcast(string.format("K|%s|%s|%s", Txt(c.giver, 40), oid, Txt(c.reason, 100))) n = n + 1 end
        end
    end
end

-- Auf eine Anfrage "Q" hin: bekannte Sperren und Dev-Loeschungen weitergeben
function Brett.RelayMod(askerKey)
    local db = DB()
    local sent = 0
    for key, b in pairs(Blocks()) do
        if sent < MAX_RELAY and b.by and b.name then
            Broadcast(string.format("N|%s|%s|%d|%d|%s", Txt(b.by, 40), Txt(b.name, 40), b.on and 1 or 0, b.t, Txt(b.reason, 100)), true)
            sent = sent + 1
        end
    end
    local n = 0
    for key, c in pairs(db.cancels) do
        if n < MAX_RELAY and c.by and c.giver then
            local oid = key:match("#(%d+)$")
            if oid then Broadcast(string.format("J|%s|%s|%s|%s", Txt(c.by, 40), Txt(c.giver, 40), oid, Txt(c.reason, 100)), true) n = n + 1 end
        end
    end
end

function Brett.PurgeMod(now)
    local own = OwnReports()
    for key, r in pairs(own) do
        local limit = r.ack and (r.ackT or r.t) or r.t
        if now - (limit or 0) > (r.ack and 7 * 86400 or REPORT_KEEP) then own[key] = nil end
    end
    local reps = DevReports()
    for key, r in pairs(reps) do
        if now - (r.t or 0) > REPORT_DEV_KEEP then reps[key] = nil end
    end
    for k, t in pairs(ackSent) do if Clock() - t > 300 then ackSent[k] = nil end end
end

------------------------------------------------------------------------
-- Annehmen (Anfrage an den Geber, "wer zuerst kommt")
------------------------------------------------------------------------

local pending = {}          -- [orderKey] = { order, giver, giverKey, oid, rev, exp, wait }
local CLAIM_WAIT = 45       -- so lange warten wir auf eine Antwort, dann "wartet auf Geber"
local CLAIM_KEEP = 86400    -- so lange bleibt eine wartende Anfrage bestehen

local function SendClaim(p)
    Broadcast(string.format("C|%s|%d|%d", Txt(p.giver, 40), p.oid, p.rev))
end

local function ArmTimeout(p)
    p.wait = false
    if _G.C_Timer and C_Timer.After then
        C_Timer.After(CLAIM_WAIT, function()
            if pending[p.order.key] == p and not p.wait then
                p.wait = true
                Say(string.format(FW.L.BRETT_CLAIM_WAIT, p.giver, p.giver))
                Trace("Anfrage ohne Antwort: " .. tostring(p.giver) .. " / " .. tostring(p.order.name))
                Changed()
            end
        end)
    end
end

-- "angenommen" | "pending" | "waiting" | nil
function Brett.ClaimState(order)
    local cdb = CharDB()
    local acc = cdb.accepted[order.key]
    if acc then
        local C = Creator()
        if C and C.Get and C.Get(acc.qid) then return "accepted", acc.qid end
        cdb.accepted[order.key] = nil   -- die Quest wurde im Creator geloescht: wieder annehmbar
    end
    local p = pending[order.key]
    if p then return p.wait and "waiting" or "pending" end
    return nil
end

function Brett.Claim(order)
    if not order or not order.key then return false, "none" end
    if Brett.IsMine(order) then return false, "mine" end
    if (order.exp or 0) <= Now() then return false, "expired" end
    if not Brett.Sharing() then return false, "nosharing" end
    local C = Creator()
    if not (C and C.Save) then return false, "nocreator" end
    local st = Brett.ClaimState(order)
    if st then return false, st end
    if DB().require.on and Brett.ReviewOf(order) ~= "approved" then return false, "review" end
    local gkey = order.key:match("^(.*)#")
    if not gkey or gkey == SelfKey() then return false, "mine" end
    local p = { order = order, giver = order.giver, giverKey = gkey, oid = order.oid, rev = order.rev, exp = Now() + CLAIM_KEEP }
    pending[order.key] = p
    SendClaim(p)
    ArmTimeout(p)
    Say(string.format(FW.L.BRETT_CLAIM_SENT, tostring(order.giver)))
    Trace(string.format("Anfrage gesendet an %s: %s (Nr. %s, Stand %s)", tostring(order.giver), tostring(order.name), tostring(order.oid), tostring(order.rev)))
    Changed()
    return true
end

function Brett.PurgePending(now)
    for key, p in pairs(pending) do
        if p.exp <= now or (p.order.exp or 0) <= now then pending[key] = nil end
    end
end

-- Der Geber ist (wieder) da: wartende Anfragen noch einmal stellen
function Brett.OnPresence(skey)
    for _, p in pairs(pending) do
        if p.giverKey == skey and p.wait then
            Say(string.format(FW.L.BRETT_CLAIM_BACK, tostring(p.giver), tostring(p.order.name)))
            SendClaim(p)
            ArmTimeout(p)
            Changed()
        end
    end
end

-- Geber: jemand moechte meine Quest
function Brett.OnClaim(skey, sender, f)
    local giverName, oid, rev = f[2], Num(f[3]), Num(f[4])
    if not (giverName and oid and rev) then return end
    if KeyOf(giverName) ~= SelfKey() then return end
    oid, rev = math.floor(oid), math.floor(rev)
    local claimant = Clean(sender)
    local cdb = CharDB()
    local o = cdb.mine[oid]
    local cl = cdb.claims[oid]
    local function Deny(reason)
        Broadcast(string.format("D|%s|%d|%s", Txt(claimant, 40), oid, reason))
        Trace(string.format("Anfrage von %s abgelehnt (%s): Nr. %d", tostring(claimant), reason, oid))
    end
    if cl and cl.key ~= skey then return Deny("taken") end
    if not o and not (cl and cl.key == skey) then return Deny("gone") end
    if o and (o.exp or 0) <= Now() then return Deny("gone") end
    if o and rev ~= o.rev then return Deny("changed") end
    local C = Creator()
    local m, x, y
    if C and C.PlayerPoint then m, x, y = C.PlayerPoint() end
    if not m then return Deny("nopos") end
    if o and o.once and not cl then cdb.claims[oid] = { key = skey, name = claimant, t = Now() } end
    -- Abmachung merken: was dieser Annehmer per Nachnahme verlangen darf (gilt bis zum Ablauf des Auftrags)
    if o then
        local total, per = Brett.CodOf(o)
        cdb.deals = cdb.deals or {}
        cdb.deals[skey .. "#" .. oid] = { key = skey, name = claimant, oid = oid, qname = o.name, total = total, per = per, exp = o.exp, t = Now() }
    end
    local agreed = o and select(1, Brett.CodOf(o)) or 0
    Broadcast(string.format("A|%s|%d|%d|%d|%.4f|%.4f|%d", Txt(claimant, 40), oid, rev, math.floor(m), x, y, agreed))
    Say(string.format(FW.L.BRETT_CLAIMED_BY, tostring(claimant), tostring(o and o.name or "?")))
    Trace(string.format("Zusage an %s: Nr. %d bei Karte %s (%.3f, %.3f)", tostring(claimant), oid, tostring(m), x, y))
    -- einmalige Quest: sie ist vergeben und verschwindet vom Brett
    if o and o.once then Brett.Withdraw(oid) end
end

-- Summe und Einzelbetraege der Nachnahme in einem Auftrag
function Brett.CodOf(order)
    local total, per = 0, {}
    for _, ob in ipairs(order and order.objs or {}) do
        if ob.type == "mail" and (tonumber(ob.cod) or 0) > 0 then
            local c = math.floor(tonumber(ob.cod))
            total = total + c
            per[#per + 1] = c
        end
    end
    return total, per
end

-- Gibt es eine gueltige Abmachung mit diesem Absender (er hat einen meiner Auftraege angenommen)?
function Brett.HasDeal(senderName)
    local skey = KeyOf(senderName)
    if not skey then return false end
    for _, d in pairs(CharDB().deals or {}) do
        if d.key == skey and (d.exp or 0) > Now() then return true end
    end
    return false
end

-- Geber: passt eine eingehende Nachnahme zu dem, was mit diesem Absender vereinbart wurde?
-- "ok" | "high" (mehr als vereinbart) | "nodeal" (keine Abmachung bekannt)
function Brett.CheckCod(senderName, cod)
    cod = math.floor(tonumber(cod) or 0)
    if cod <= 0 then return "ok" end
    local skey = KeyOf(senderName)
    local best, found = 0, false
    for _, d in pairs(CharDB().deals or {}) do
        if d.key == skey and (d.exp or 0) > Now() then
            found = true
            for _, c in ipairs(d.per or {}) do if c > best then best = c end end
        end
    end
    if not found then return "nodeal" end
    return cod <= best and "ok" or "high", best
end

-- Anfragender: Zusage des Gebers
function Brett.OnAccept(skey, sender, f)
    local claimant, oid, rev, m, x, y = f[2], Num(f[3]), Num(f[4]), Num(f[5]), Num(f[6]), Num(f[7])
    if not (claimant and oid and rev and m and x and y) then return end
    if KeyOf(claimant) ~= SelfKey() then return end
    if x < 0 or x > 1 or y < 0 or y > 1 then return end
    local key = OrderKey(skey, math.floor(oid))
    local p = pending[key]
    if not p or p.rev ~= math.floor(rev) then return end
    pending[key] = nil
    -- nennt der Geber eine andere Summe als im Auftrag, wird nichts uebernommen
    local agreed = Num(f[8])
    local shown = Brett.CodOf(p.order)
    if agreed and math.floor(agreed) ~= shown then
        Say(string.format(FW.L.BRETT_PRICE_MISMATCH, tostring(Clean(sender)), tostring(p.order.name), MoneyText(math.floor(agreed)), MoneyText(shown)))
        Trace(string.format("Zusage abgelehnt: Summe %s statt %s", tostring(agreed), tostring(shown)))
        Changed()
        return
    end
    local qid, why = Brett.Import(p.order, Clean(sender), math.floor(m), x, y)
    if qid then
        CharDB().accepted[key] = { qid = qid, t = Now(), giver = Clean(sender), name = p.order.name }
        Say(string.format(FW.L.BRETT_ACCEPTED, tostring(p.order.name), tostring(Clean(sender))))
        Trace(string.format("Quest angenommen: %s (Creator-Nr. %s)", tostring(p.order.name), tostring(qid)))
    else
        Say(string.format(FW.L.BRETT_IMPORT_FAIL, tostring(p.order.name), tostring(why)))
        Trace("Uebernahme fehlgeschlagen: " .. tostring(why))
    end
    Changed()
end

-- Anfragender: Absage des Gebers
function Brett.OnDeny(skey, sender, f)
    local claimant, oid, reason = f[2], Num(f[3]), f[4]
    if not (claimant and oid and reason) then return end
    if KeyOf(claimant) ~= SelfKey() then return end
    local key = OrderKey(skey, math.floor(oid))
    local p = pending[key]
    if not p then return end
    pending[key] = nil
    local text = FW.L["BRETT_DENY_" .. tostring(reason)] or FW.L.BRETT_DENY_gone
    Say(string.format(text, tostring(reason == "nopos" and Clean(sender) or p.order.name)))
    Trace(string.format("Absage von %s: %s", tostring(Clean(sender)), tostring(reason)))
    Changed()
end

-- Der Geber zieht eine Quest zurueck, die ich angenommen habe
function Brett.OnGiverWithdrew(skey, oid)
    local key = OrderKey(skey, oid)
    local acc = CharDB().accepted[key]
    if acc and not acc.told then
        acc.told = true
        Say(string.format(FW.L.BRETT_WITHDREW_ACC, tostring(acc.giver or "?"), tostring(acc.name or "?")))
    end
    if pending[key] then
        Say(string.format(FW.L.BRETT_DENY_gone, tostring(pending[key].order.name), tostring(pending[key].giver)))
        pending[key] = nil
    end
end

-- Die Quest des Gebers als eigene Creator-Quest anlegen: Start und Abgabe sind dort, wo der Geber stand
function Brett.Import(order, giverName, m, x, y)
    local C = Creator()
    if not (C and C.Save) then return nil, "nocreator" end
    local place = { k = "pos", m = m, x = x, y = y, n = giverName }
    local def = {
        name = order.name, text = order.text, endtext = "", reward = order.reward, money = order.money or 0,
        cat = order.cat, lvl = order.lvl,
        req = { class = order.req and order.req.class, faction = order.req and order.req.faction, race = order.req and order.req.race },
        start = place, turn = { k = "pos", m = m, x = x, y = y, n = giverName },
        prec = "normal", objs = {}, way = {}, bf = {}, af = {}, auto = false,
    }
    for _, ob in ipairs(order.objs or {}) do
        local c = {}
        for k, v in pairs(ob) do c[k] = v end
        if c.type == "mail" and c.to == "@" then c.to = giverName end
        def.objs[#def.objs + 1] = c
    end
    return C.Save(nil, def)
end

------------------------------------------------------------------------
-- Kanal, Zeitgeber, Start
------------------------------------------------------------------------

local generation = 0

local function Loop(gen, delay, fn)
    C_Timer.After(delay, function()
        if not state.started or gen ~= generation then return end
        fn()
        Loop(gen, delay, fn)
    end)
end

local joinTries = 0
local CheckChannel

local function ChannelId()
    local id = GetChannelName and GetChannelName(GLOBAL_CHANNEL)
    if type(id) == "number" and id > 0 then return id end
    return nil
end

function CheckChannel(gen, left)
    if gen ~= generation or not state.started then return end
    local id = ChannelId()
    if id then
        if state.channel ~= "ok" then Trace("Kanal verbunden, Nummer " .. id) end
        joinTries = 0
        state.channel = "ok"
        Changed()
        return
    end
    if left <= 0 then
        state.channel = "failed"
        Trace("Kanal nicht gefunden nach Wiederholungen (GetChannelName=" .. tostring(GetChannelName and GetChannelName(GLOBAL_CHANNEL)) .. ")")
        Changed()
        -- Beim Einloggen ist das Chatsystem manchmal noch nicht bereit: spaeter noch einmal ganz neu versuchen
        if joinTries < 8 then
            C_Timer.After(10, function()
                if gen == generation and state.started and state.channel == "failed" then Brett.JoinGlobal() end
            end)
        end
        return
    end
    C_Timer.After(2, function() CheckChannel(gen, left - 1) end)
end

function Brett.ChannelWanted()
    return DB().settings.shareChannel == true
end

function Brett.JoinGlobal()
    if not Brett.Sharing() then return end
    if not Brett.ChannelWanted() then
        -- Kanal nicht gewuenscht (Forever erlaubt dort kein Senden): frueher beigetretenen verlassen
        if ChannelId() then Brett.LeaveGlobal() end
        state.channel = "off"
        return
    end
    if ChannelId() then
        state.channel = "ok"
        return
    end
    if type(JoinChannelByName) ~= "function" then state.channel = "unavailable" Trace("JoinChannelByName fehlt") return end
    joinTries = joinTries + 1
    local ok, a, b = pcall(JoinChannelByName, GLOBAL_CHANNEL)
    Trace(string.format("Kanal beitreten (Versuch %d): ok=%s, Antwort=%s/%s", joinTries, tostring(ok), tostring(a), tostring(b)))
    if not ok then state.channel = "failed" return end
    if type(ChatFrame_RemoveChannel) == "function" then
        for i = 1, (_G.NUM_CHAT_WINDOWS or 10) do
            local frame = _G["ChatFrame" .. i]
            if frame then pcall(ChatFrame_RemoveChannel, frame, GLOBAL_CHANNEL) end
        end
    end
    state.channel = "joining"
    CheckChannel(generation, 6)
end

function Brett.LeaveGlobal()
    if type(LeaveChannelByName) == "function" then pcall(LeaveChannelByName, GLOBAL_CHANNEL) end
    state.channel = "off"
end

function Brett.SetSharing(on)
    DB().settings.share = on and true or false
    if on then
        Brett.Start()
        Brett.JoinGlobal()
        C_Timer.After(3, function() Broadcast("Q|") Brett.Announce() end)
    else
        Brett.LeaveGlobal()
        Brett.Stop()
    end
    Changed()
end

-- "Aktualisieren": alle Auftraege anderer Spieler neu erfragen und die eigenen verkuenden
function Brett.Refresh()
    if not Brett.Sharing() then return false end
    Broadcast("Q|")
    Brett.Announce()
    return true
end

function Brett.Start()
    if state.started or not Brett.Sharing() then return end
    state.started = true
    generation = generation + 1
    local gen = generation
    local api = _G.C_ChatInfo
    if api and api.RegisterAddonMessagePrefix then pcall(api.RegisterAddonMessagePrefix, PREFIX) end
    FW:RegisterEvent("CHAT_MSG_ADDON", Brett.OnAddonMessage, Brett)
    Loop(gen, 0.25, function()
        Brett.Pump()
        local now = Clock()
        for k, b in pairs(buffers) do if now - b.t > 120 then buffers[k] = nil end end
    end)
    Loop(gen, PRESENCE_EVERY, function() if OwnCount() > 0 then Broadcast("O|" .. OwnCount()) end end)
    Loop(gen, REANNOUNCE, function() Brett.Announce() end)
    Loop(gen, PURGE_EVERY, function() Brett.Purge() end)
    C_Timer.After(8, function() if state.started and gen == generation then Brett.JoinGlobal() end end)
    C_Timer.After(10 + math.random() * 15, function()
        if state.started and gen == generation then
            Brett.JoinGlobal()
            Broadcast("Q|")
            Brett.Announce()
        end
    end)
end

function Brett.Stop()
    state.started = false
    generation = generation + 1
    FW:UnregisterEvent("CHAT_MSG_ADDON", Brett)
    state.queue = {}
end

-- Fuer BrettShare.lua (Herausforderungen und Erfolge teilen): die Sende- und Pruefhilfen dieser Datei
Brett.T = { Broadcast = Broadcast, Txt = Txt, Num = Num, Split = Split, KeyOf = KeyOf, Clean = Clean, IsBlocked = IsBlocked,
    Hash = Hash, Changed = Changed, SelfKey = SelfKey, SelfName = Brett.SelfName, Now = Now, Clock = Clock, Trace = Trace, CharDB = CharDB, DB = DB }

function Brett:OnEnable()
    Brett.Purge()
    if Brett.Sharing() then Brett.Start() end
end

function Brett:OnDisable()
    Brett.Stop()
end

-- Anwesenheit unter "name-" (leerer Realm, Forever_Failure F-37) auf den eigenen Realm umschreiben (0.7.5)
function Brett.FixEmptyRealm()
    local raw = FW.db and FW.db.modules and FW.db.modules.Brett
    local t = Trust()
    local realm = t and t.OwnRealm and t.OwnRealm() or ""
    if type(raw) ~= "table" or type(raw.presence) ~= "table" or realm == "" then return 0 end
    local n = 0
    for key, v in pairs(raw.presence) do
        if type(key) == "string" and key:sub(-1) == "-" then
            local newKey = key .. realm
            if type(v) == "number" and (tonumber(raw.presence[newKey]) or 0) < v then raw.presence[newKey] = v end
            raw.presence[key] = nil
            n = n + 1
        end
    end
    return n
end
if FW.Util and FW.Util.OnRealmFix then
    FW.Util.OnRealmFix("Brett", Brett.FixEmptyRealm)
end
