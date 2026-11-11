-- Freewood-Brett: Schutz vor falscher Nachnahme.
-- Das Geld fliesst vom Geber zum Annehmer. Darum prueft der Geber beim Oeffnen des Briefkastens, ob die Nachnahme eines
-- Annehmers zu dem passt, was beim Annehmen vereinbart wurde. Verlangt jemand mehr: rote Warnung, Entnehmen gesperrt.
local ADDON, NS = ...

local FW = _G.Freewood
local Brett = NS and NS.Brett
if not FW or not Brett then
    return
end

local warned = {}
local ATTACH_MAX = 16

local function Say(text)
    if FW.Print then FW:Print(text) end
end

local function Money(c)
    local C = FW.Creator
    return C and C.FormatMoney and C.FormatMoney(c) or tostring(c)
end

-- Ergebnis fuer Brief i: nil (keine Nachnahme oder Pruefung aus) | "ok" | "high" | "nodeal", Sender, Betrag, vereinbart
local function Inspect(i)
    if not _G.GetInboxHeaderInfo then return nil end
    -- Einstellung "Nachnahme pruefen" (Freewood-Mail): aus = keine Pruefung, jeder traegt selbst die Verantwortung
    local M = FW.Mail
    if not (M and M.db and M.db.settings and M.db.settings.codCheck == true) then return nil end
    local ok, _, _, sender, subject, money, cod = pcall(GetInboxHeaderInfo, i)
    if not ok or not sender then return nil end
    cod = tonumber(cod) or 0
    if cod <= 0 then return nil end
    local st, best = Brett.CheckCod(sender, cod)
    return st, sender, cod, best or 0
end
Brett.InspectMail = Inspect

function Brett.ScanInbox()
    if not _G.GetInboxNumItems then return 0 end
    local okn, n = pcall(GetInboxNumItems)
    if not okn then return 0 end
    local flagged = 0
    for i = 1, tonumber(n) or 0 do
        local st, sender, cod, best = Inspect(i)
        if st == "ok" or st == "high" then
            local key = table.concat({ sender, tostring(cod), st }, "|")
            if st == "high" then flagged = flagged + 1 end
            if not warned[key] then
                warned[key] = true
                if st == "high" then
                    Say(string.format(FW.L.BRETT_COD_HIGH, tostring(sender), Money(cod), Money(best)))
                else
                    Say(string.format(FW.L.BRETT_COD_OK, tostring(sender), Money(cod)))
                end
                if Brett.Trace then pcall(FW.Fire, FW, "BRETT_TRACE", string.format("Nachnahme von %s: %s (%s, vereinbart %s)", tostring(sender), tostring(cod), st, tostring(best))) end
            end
        end
    end
    return flagged
end

-- Hinweis im geoeffneten Brief, wenn die Nachnahme zu hoch ist oder kein Auftrag dazu bekannt ist (keine Sperre mehr:
-- der Spieler entscheidet selbst, das Spiel fragt vor dem Bezahlen ohnehin nach)
local note
local function LockOpenMail()
    local id = _G.InboxFrame and InboxFrame.openMailID
    if not id or not _G.OpenMailFrame then return end
    local st, sender, cod, best = Inspect(id)
    if note then note:Hide() end
    if st ~= "high" and st ~= "nodeal" then return end
    if not note and OpenMailFrame.CreateFontString then
        note = OpenMailFrame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        note:SetPoint("TOP", OpenMailFrame, "TOP", 0, -34)
        note:SetTextColor(1, 0.25, 0.2)
    end
    if note then
        if st == "high" then
            note:SetText(string.format(FW.L.BRETT_COD_HIGH, tostring(sender), Money(cod), Money(best)))
        else
            note:SetText(string.format(FW.L.BRETT_COD_NODEAL, tostring(sender), Money(cod)))
        end
        note:SetWidth(300)
        note:Show()
    end
end
Brett.LockOpenMail = LockOpenMail

------------------------------------------------------------------------
-- Wildtier-Daten im Brief (Freewood-Code) uebernehmen und teilen
------------------------------------------------------------------------

local handled = {}
local dataDlg

local function Plain(v, max)
    return (tostring(v == nil and "" or v):gsub("[%c|]", " "):sub(1, max or 40))
end

-- Freewood-Code im Text des geoeffneten Briefs: code, Nutzlast (nur Art "beasts")
function Brett.MailData(id)
    if not (_G.GetInboxText and FW.Export and FW.Export.Decode) then return nil end
    local ok, body = pcall(GetInboxText, id)
    if not ok or type(body) ~= "string" then return nil end
    local code = body:match("(FW%d+:[a-z0-9]+:%x+:[%w%+/=_%-]+)")
    if not code then return nil end
    local payload = FW.Export.Decode(code)
    if not payload or payload.k ~= "beasts" or type(payload.d) ~= "table" or type(payload.d.list) ~= "table" then return nil end
    return code, payload
end

-- Zusammenfassung fuer die Vorschau (Texte aus dem Brief sind fremd: Steuerzeichen entfernen)
function Brett.DataSummary(payload, sender)
    local L = FW.L
    local lines = { string.format(L.BRETT_DATA_ASK, Plain(sender, 40)) }
    for i, it in ipairs(payload.d.list) do
        if i > 6 then break end
        if type(it) == "table" then
            local na = type(it.petAbilities) == "table" and #it.petAbilities or 0
            local ne = type(it.extra) == "table" and #it.extra or 0
            lines[#lines + 1] = string.format(L.BRETT_DATA_ITEM, Plain(it.name, 48), na, ne, (type(it.cells) == "table" and #it.cells > 0) and L.BRETT_DATA_SPOT or "")
        end
    end
    lines[#lines + 1] = ""
    lines[#lines + 1] = L.BRETT_DATA_NOTE
    return table.concat(lines, "\n")
end

function Brett.AcceptMailData(code, payload)
    local ok, stats = FW.Export.Import(code)
    if not ok then
        Say(string.format(FW.L.BRETT_DATA_FAIL, tostring(FW.L[stats] or stats or "?")))
        return false
    end
    local B = FW.Beasts
    if B and B.db then
        B.db.relay = B.db.relay or {}
        for _, it in ipairs(payload.d.list) do
            local id = type(it) == "table" and tonumber(it.id)
            if id and id >= 1 then
                id = math.floor(id)
                B.db.relay[id] = true
                if B.Sync and B.Sync.QueueAnnounce then pcall(B.Sync.QueueAnnounce, B.Sync, id) end
            end
        end
    end
    Say(string.format(FW.L.BRETT_DATA_DONE, tostring(stats)))
    return true
end

local function BuildDataDlg()
    local UI, L = FW.UI, FW.L
    local f = UI.CreatePanel(UIParent, "bgDeep", "gold")
    f:SetSize(460, 250)
    f:SetPoint("CENTER", UIParent, "CENTER", 0, 60)
    f:SetFrameStrata("FULLSCREEN_DIALOG")
    f:EnableMouse(true)
    f.title = UI.CreateLabel(f, L.BRETT_DATA_TITLE, { font = "heading", size = 16, color = "goldLight" })
    f.title:SetPoint("TOPLEFT", f, "TOPLEFT", 16, -14)
    f.text = UI.CreateLabel(f, "", { size = 12, justifyV = "TOP" })
    f.text:SetPoint("TOPLEFT", f, "TOPLEFT", 16, -44)
    f.text:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -16, 56)
    f.text:SetWordWrap(true)
    f.yes = UI.CreateButton(f, L.BRETT_DATA_YES, 160, 28, function()
        local code, payload = f.code, f.payload
        f:Hide()
        if code then handled[code] = true Brett.AcceptMailData(code, payload) end
    end, "primary")
    f.yes:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 16, 14)
    f.no = UI.CreateButton(f, L.BRETT_DATA_NO, 120, 28, function()
        if f.code then handled[f.code] = true end
        f:Hide()
    end, "default")
    f.no:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -16, 14)
    f:Hide()
    return f
end

-- Beim Oeffnen eines Briefs: kommt er von jemandem, der einen meiner Auftraege angenommen hat, und enthaelt er Daten?
function Brett.CheckMailData(id)
    if not (_G.GetInboxHeaderInfo and id) then return false end
    local ok, _, _, sender = pcall(GetInboxHeaderInfo, id)
    if not ok or not sender or not Brett.HasDeal(sender) then return false end
    local code, payload = Brett.MailData(id)
    if not code or handled[code] then return false end
    dataDlg = dataDlg or BuildDataDlg()
    dataDlg.code, dataDlg.payload = code, payload
    dataDlg.text:SetText(Brett.DataSummary(payload, sender))
    dataDlg:Show()
    dataDlg:Raise()
    return true
end

FW:RegisterEvent("MAIL_INBOX_UPDATE", function() pcall(Brett.ScanInbox) end, Brett)
FW:RegisterEvent("MAIL_SHOW", function() pcall(Brett.ScanInbox) end, Brett)
if _G.hooksecurefunc and _G.OpenMail_Update then
    pcall(hooksecurefunc, "OpenMail_Update", function()
        pcall(LockOpenMail)
        pcall(function() Brett.CheckMailData(_G.InboxFrame and InboxFrame.openMailID) end)
    end)
end
