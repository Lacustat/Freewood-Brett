-- Freewood-Brett: Herausforderungen und Erfolge teilen
-- Aus dem Creator lassen sich Herausforderungen und eigene Erfolge aufs Brett stellen. Andere sehen sie im Reiter "Brett: Neues" und uebernehmen
-- sie mit einem Klick in ihre Liste (Core: Reiter "Herausforderungen" / "Erfolge"). Es wird nur DATEN uebertragen, nie Code: Jede
-- Definition wird beim Empfang vom Core gegen die feste Liste geprueft (Rules.Validate / ValidateAch); was nicht passt, wird verworfen.
-- Der Absender einer Addon-Nachricht wird vom Spiel gesetzt; Gesperrte (Brett-Sperre) werden schon vorher ignoriert.
--
-- Nachrichten (siehe Brett.lua):  H|art|oid|rev|i|n|Teil   und   G|art|oid
-- Text einer Definition:  1~art~Feld~Feld~...   (Felder mit %XX gesichert, nie "|", "~", "," oder "=" im Rohtext)
--
-- Inhalt
--   1. Text <-> Definition
--   2. Speicher, Empfang
--   3. Einstellen, Zurueckziehen, Uebernehmen
--   4. Reiter
-- UNGEPRUEFT im Spiel (Forever). Braucht Freewood-Core ab 0.30.0.

local ADDON, NS = ...

local FW = _G.Freewood
local Brett = NS and NS.Brett
if not FW or not Brett or not Brett.T then return end

local T = Brett.T
local CHUNK, MAX_CHUNKS = 200, 8
local MAX_MINE, MAX_PER_GIVER, MAX_TOTAL = 5, 5, 120
local KEEP = 14 * 86400

local function R() return FW.Rules end

------------------------------------------------------------------------
-- 1. Text <-> Definition
------------------------------------------------------------------------

local function Enc(v)
    return (tostring(v == nil and "" or v):gsub("[^%w %-_%.'!%?%(%)]", function(c) return string.format("%%%02X", c:byte()) end))
end

local function Dec(s)
    return ((tostring(s or ""):gsub("%%(%x%x)", function(h) return string.char(tonumber(h, 16)) end)))
end
Brett.ShareEnc, Brett.ShareDec = Enc, Dec

local LETTER = { goal = "g", rule = "r", warn = "w" }
local KIND = { g = "goal", r = "rule", w = "warn" }

local function PackBlock(kind, b)
    local keys = {}
    for k, v in pairs(b) do
        if k ~= "type" and (type(v) == "string" or type(v) == "number" or type(v) == "boolean") then keys[#keys + 1] = k end
    end
    table.sort(keys)
    local parts = { LETTER[kind] .. ":" .. Enc(b.type) }
    for _, k in ipairs(keys) do parts[#parts + 1] = Enc(k) .. "=" .. Enc(b[k]) end
    return table.concat(parts, ",")
end

-- Definition -> Text (art "c" Herausforderung, "a" Erfolg)
function Brett.PackShare(art, def)
    if art == "c" then
        local rw = def.reward or {}
        local parts = { "1", "c", Enc(def.name), Enc(def.desc), tostring(math.floor(tonumber(rw.points) or 0)), Enc(rw.title), Enc(rw.text) }
        for _, kind in ipairs({ "goal", "rule", "warn" }) do
            for _, b in ipairs(def[kind .. "s"] or {}) do parts[#parts + 1] = PackBlock(kind, b) end
        end
        return table.concat(parts, "~")
    elseif art == "a" then
        local th = {}
        for i, v in ipairs(def.t or {}) do th[i] = tostring(math.floor(tonumber(v) or 0)) end
        return table.concat({ "1", "a", Enc(def.name), Enc(def.desc), Enc(def.key), Enc(def.title), table.concat(th, ".") }, "~")
    end
    return nil
end

-- Text -> geprueft saubere Definition, art; oder nil
function Brett.UnpackShare(text)
    local Rules = R()
    if not Rules or type(text) ~= "string" or #text > MAX_CHUNKS * CHUNK then return nil end
    local p = T.Split(text, "~")
    if p[1] ~= "1" then return nil end
    if p[2] == "c" then
        if #p < 8 then return nil end
        local def = { name = Dec(p[3]), desc = Dec(p[4]), goals = {}, rules = {}, warns = {},
            reward = { points = tonumber(p[5]), title = Dec(p[6]), text = Dec(p[7]) } }
        for i = 8, #p do
            local letter, rest = p[i]:match("^(%a):(.*)$")
            local kind = letter and KIND[letter]
            if not kind then return nil end
            local f = T.Split(rest, ",")
            local b = { type = Dec(f[1]) }
            for j = 2, #f do
                local k, v = f[j]:match("^([^=]+)=(.*)$")
                if k then b[Dec(k)] = Dec(v) end
            end
            local list = def[kind .. "s"]
            if #list > 20 then return nil end
            list[#list + 1] = b
        end
        local clean = Rules.Validate(def)
        return clean, "c"
    elseif p[2] == "a" then
        if #p < 7 then return nil end
        local th = {}
        for _, v in ipairs(T.Split(p[7], ".")) do th[#th + 1] = tonumber(v) end
        local clean = Rules.ValidateAch({ name = Dec(p[3]), desc = Dec(p[4]), key = Dec(p[5]), title = Dec(p[6]), t = th })
        return clean, "a"
    end
    return nil
end

------------------------------------------------------------------------
-- 2. Speicher, Empfang
------------------------------------------------------------------------

local buffers = {}
local function Db()
    local db = T.DB()
    db.shared = db.shared or {}
    return db.shared
end
local function Cdb()
    local c = T.CharDB()
    c.shareMine = c.shareMine or {}
    c.nextShare = c.nextShare or 1
    return c
end

local function KeyFor(gkey, art, oid) return gkey .. "#" .. art .. tostring(oid) end

local function Trim(gkey, art)
    local shared = Db()
    local n, oldest, oldKey, tn, tOld, tOldKey = 0, nil, nil, 0, nil, nil
    for key, it in pairs(shared) do
        tn = tn + 1
        if not tOld or (it.seen or 0) < tOld then tOld, tOldKey = it.seen or 0, key end
        if it.gkey == gkey and it.art == art then
            n = n + 1
            if not oldest or (it.seen or 0) < oldest then oldest, oldKey = it.seen or 0, key end
        end
    end
    if n > MAX_PER_GIVER and oldKey then shared[oldKey] = nil end
    if tn > MAX_TOTAL and tOldKey then shared[tOldKey] = nil end
end

local function Store(art, giverName, oid, rev, def, mine)
    local gkey = mine and T.SelfKey() or T.KeyOf(giverName)
    if not gkey then return false end
    local shared = Db()
    local key = KeyFor(gkey, art, oid)
    local cur = shared[key]
    if cur and cur.rev > rev then return false end
    shared[key] = { key = key, gkey = gkey, art = art, oid = oid, rev = rev, giver = T.Clean(giverName), def = def,
        seen = T.Now(), posted = cur and cur.posted or T.Now(), mine = mine and true or nil }
    Trim(gkey, art)
    T.Changed()
    return true
end

local function HandleChunk(skey, sender, f)
    local art = f[2]
    if art ~= "c" and art ~= "a" then return end
    local oid, rev, i, n = T.Num(f[3]), T.Num(f[4]), T.Num(f[5]), T.Num(f[6])
    local part = f[7]
    if not (oid and rev and i and n and part) then return end
    if n < 1 or n > MAX_CHUNKS or i < 1 or i > n or oid < 1 or oid > 1000000 then return end
    oid, rev = math.floor(oid), math.floor(rev)
    local bufKey = table.concat({ skey, art, oid, rev }, "|")
    local buf = buffers[bufKey]
    if not buf then
        local cnt = 0
        for _, b in pairs(buffers) do if b.skey == skey then cnt = cnt + 1 end end
        if cnt >= 8 then return end
        buf = { t = T.Clock(), n = n, parts = {}, got = 0, skey = skey }
        buffers[bufKey] = buf
    end
    if buf.n ~= n then buffers[bufKey] = nil return end
    if not buf.parts[i] then buf.parts[i] = part; buf.got = buf.got + 1 end
    if buf.got < buf.n then return end
    buffers[bufKey] = nil
    local def, got = Brett.UnpackShare(table.concat(buf.parts))
    if not def or got ~= art then return end
    Store(art, T.Clean(sender), oid, rev, def, false)
end

function Brett.OnShareMessage(kind, skey, sender, f)
    if kind == "H" then
        HandleChunk(skey, sender, f)
    elseif kind == "G" then
        local art, oid = f[2], T.Num(f[3])
        if (art == "c" or art == "a") and oid then
            local key = KeyFor(skey, art, math.floor(oid))
            local shared = Db()
            if shared[key] and not shared[key].mine then shared[key] = nil; T.Changed() end
        end
    end
end

-- Alte Eintraege (lange nicht mehr gehoert) entfernen
function Brett.PurgeShares()
    local shared, now = Db(), T.Now()
    for key, it in pairs(shared) do
        if not it.mine and now - (it.seen or 0) > KEEP then shared[key] = nil end
    end
end

-- Eigene Eintraege senden (aus Brett.Announce)
function Brett.AnnounceShares()
    Brett.PurgeShares()
    local mine = Cdb().shareMine
    local list = {}
    for _, m in pairs(mine) do list[#list + 1] = m end
    table.sort(list, function(a, b) if a.art ~= b.art then return a.art < b.art end return a.oid < b.oid end)
    for _, m in ipairs(list) do
        local n = math.ceil(#m.payload / CHUNK)
        for i = 1, n do
            T.Broadcast(string.format("H|%s|%d|%d|%d|%d|%s", m.art, m.oid, m.rev, i, n, m.payload:sub((i - 1) * CHUNK + 1, i * CHUNK)))
        end
    end
end

------------------------------------------------------------------------
-- 3. Einstellen, Zurueckziehen, Uebernehmen
------------------------------------------------------------------------

-- art "c" oder "a"; rid = Kennung im Core. Rueckgabe: oid, "new" | "updated" oder nil, Grund
function Brett.Share(art, rid)
    local Rules = R()
    if not Rules then return nil, "nocore" end
    local def = art == "c" and Rules.Get(rid) or (art == "a" and Rules.GetAch and Rules.GetAch(rid)) or nil
    if not def then return nil, "nodef" end
    if def.src ~= "mine" then return nil, "notmine" end
    local payload = Brett.PackShare(art, def)
    if not payload or #payload > MAX_CHUNKS * CHUNK then return nil, "toolong" end
    local c = Cdb()
    local existing, count = nil, 0
    for _, m in pairs(c.shareMine) do
        if m.art == art then
            count = count + 1
            if m.ref == rid then existing = m end
        end
    end
    if not existing and count >= MAX_MINE then return nil, "full" end
    local m
    if existing then
        existing.rev, existing.payload = existing.rev + 1, payload
        m = existing
    else
        m = { art = art, oid = c.nextShare, rev = 1, ref = rid, payload = payload }
        c.nextShare = c.nextShare + 1
        c.shareMine[art .. m.oid] = m
    end
    local clean = Brett.UnpackShare(payload)
    if clean then Store(art, T.SelfName(), m.oid, m.rev, clean, true) end
    -- eigener Eintrag ist unter dem eigenen Schluessel abgelegt
    if Brett.Sharing() then Brett.AnnounceShares() end
    T.Changed()
    return m.oid, existing and "updated" or "new"
end

function Brett.Unshare(art, oid)
    local c = Cdb()
    local m = c.shareMine[art .. tostring(oid)]
    if not m then return false end
    c.shareMine[art .. tostring(oid)] = nil
    Db()[KeyFor(T.SelfKey() or "?", art, oid)] = nil
    if Brett.Sharing() then T.Broadcast(string.format("G|%s|%d", art, oid)) end
    T.Changed()
    return true
end

local function LocalId(it) return "B" .. string.format("%x", T.Hash(it.gkey)) .. it.art .. tostring(it.oid) end

function Brett.IsTaken(it)
    local Rules = R()
    if not Rules then return false end
    local id = LocalId(it)
    local have = it.art == "c" and Rules.Get(id) or (Rules.GetAch and Rules.GetAch(id))
    return have ~= nil
end

-- In die eigene Liste uebernehmen. Rueckgabe: Kennung oder nil, Fehlerschluessel
function Brett.TakeShared(it)
    local Rules = R()
    if not Rules then return nil, "nocore" end
    if it.mine then return nil, "own" end
    local def = {}
    for k, v in pairs(it.def) do def[k] = v end
    def.author = (it.giver or ""):sub(1, 40)
    local id, err
    if it.art == "c" then id, err = Rules.Import(def, LocalId(it), "board")
    else id, err = Rules.ImportAch(def, LocalId(it), "board") end
    return id, err
end

function Brett.SharedList(filter)
    Brett.PurgeShares()
    local out = {}
    for _, it in pairs(Db()) do
        if not filter or filter == "all" or filter == it.art then out[#out + 1] = it end
    end
    table.sort(out, function(a, b)
        if (a.mine == true) ~= (b.mine == true) then return a.mine == true end
        if a.art ~= b.art then return a.art < b.art end
        return (a.def.name or "") < (b.def.name or "")
    end)
    return out
end

------------------------------------------------------------------------
-- 4. Reiter
------------------------------------------------------------------------

local UI = FW.UI
if not UI or not UI.RegisterTab then return end

local ROW_H = 92

local function Describe(it)
    local Rules = R()
    if it.art == "c" then return Rules.Describe(it.def) end
    local c = Rules.CounterEntry(it.def.key)
    local th = {}
    for i, v in ipairs(it.def.t) do th[i] = tostring(v) end
    return string.format("%s: %s", c and Rules.NameOfEntry(c) or tostring(it.def.key), table.concat(th, " / "))
end

local function Build(content)
    local L = FW.L
    local f = CreateFrame("Frame", nil, content)
    local filter = "all"
    local title = UI.CreateLabel(f, L.BRETT_SHARE_TITLE, { font = "heading", size = 14, color = "goldLight" })
    title:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
    local dd = UI.CreateDropdown(f, 190, 26, {
        getOptions = function()
            return { { value = "all", text = L.BRETT_SHARE_ALL }, { value = "c", text = L.BRETT_SHARE_C }, { value = "a", text = L.BRETT_SHARE_A } }
        end,
        onChange = function(v) filter = v or "all"; f.Render() end,
    })
    dd:SetPoint("TOPRIGHT", f, "TOPRIGHT", 0, 0)
    local hint = UI.CreateLabel(f, L.BRETT_SHARE_HINT, { size = 10, color = "textDim", justifyV = "TOP" })
    hint:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -30)
    hint:SetPoint("RIGHT", f, "RIGHT", -10, 0)
    hint:SetHeight(28); hint:SetWordWrap(true)
    local scroll = UI.CreateScrollFrame(f)
    scroll:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -64)
    scroll:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 0, 0)
    local child = scroll.child
    local pool, used = {}, 0
    local empty = UI.CreateLabel(f, L.BRETT_SHARE_EMPTY, { size = 12, color = "textDim", justifyV = "TOP" })
    empty:SetPoint("TOPLEFT", scroll, "TOPLEFT", 8, -20)
    empty:SetWidth(520); empty:SetWordWrap(true)

    local function Row()
        used = used + 1
        local r = pool[used]
        if r then return r end
        r = UI.CreatePanel(child, "card", "bronze")
        r:SetHeight(ROW_H - 6)
        r.name = UI.CreateLabel(r, "", { size = 13 })
        r.name:SetPoint("TOPLEFT", r, "TOPLEFT", 12, -8)
        r.name:SetWordWrap(false)
        r.by = UI.CreateLabel(r, "", { size = 11, color = "textDim", justify = "RIGHT" })
        r.by:SetPoint("TOPRIGHT", r, "TOPRIGHT", -12, -9)
        r.desc = UI.CreateLabel(r, "", { size = 11, color = "textDim", justifyV = "TOP" })
        r.desc:SetPoint("TOPLEFT", r, "TOPLEFT", 12, -28)
        r.desc:SetHeight(32); r.desc:SetWordWrap(true)
        r.btn = UI.CreateButton(r, "", 150, 26, function(self)
            local it = self.item
            if not it then return end
            if it.mine then
                Brett.Unshare(it.art, it.oid)
            else
                local id, err = Brett.TakeShared(it)
                if not id then FW:Print(FW.L[err] or L["BRETT_SHARE_ERR_" .. tostring(err)] or tostring(err)) end
            end
            f.Render()
        end, "primary")
        r.btn:SetPoint("BOTTOMRIGHT", r, "BOTTOMRIGHT", -12, 6)
        pool[used] = r
        return r
    end

    function f.Render()
        used = 0
        local items = Brett.SharedList(filter)
        local width = (scroll:GetWidth() or 600) - 14
        if width < 300 then width = 600 end
        child:SetWidth(width)
        local y = 0
        for _, it in ipairs(items) do
            local r = Row()
            r:ClearAllPoints()
            r:SetPoint("TOPLEFT", child, "TOPLEFT", 0, -y)
            r:SetWidth(width)
            r.name:SetWidth(width - 220)
            r.name:SetText(string.format("[%s] %s", it.art == "c" and L.BRETT_SHARE_TAG_C or L.BRETT_SHARE_TAG_A, it.def.name))
            r.by:SetText(string.format(L.BRETT_SHARE_BY, it.giver or "?"))
            r.desc:SetWidth(width - 190)
            r.desc:SetText(Describe(it))
            r.btn.item = it
            if it.mine then r.btn:SetLabel(L.BRETT_WITHDRAW); r.btn:SetStyle("default")
            elseif Brett.IsTaken(it) then r.btn:SetLabel(L.BRETT_SHARE_TAKEN); r.btn:SetStyle("ghost")
            else r.btn:SetLabel(L.BRETT_SHARE_TAKE); r.btn:SetStyle("primary") end
            r:Show()
            y = y + ROW_H
        end
        for i = used + 1, #pool do pool[i]:Hide() end
        if #items == 0 then empty:Show() else empty:Hide() end
        scroll:SetContentHeight(math.max(1, y))
    end
    function f.Refresh() dd:SetValue(filter); f.Render() end
    FW:On("BRETT_CHANGED", function() if f:IsVisible() then f.Render() end end, f)
    return f
end

UI:RegisterTab("boardshare", {
    label = function() return FW.L.BRETT_SHARE_TAB end,
    order = 57,
    build = Build,
    onShow = function(f) f.Refresh() end,
})
