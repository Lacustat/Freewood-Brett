-- Freewood-Brett: Reiter "Brett" (Filter oben, Liste links, Einzelheiten rechts) und das Fenster zum Einstellen
local ADDON, NS = ...

local FW = _G.Freewood
local Brett = NS and NS.Brett
if not FW or not Brett then
    return
end

local UI = FW.UI
local ROW_H = 46
local LIST_W = 320

local function Creator() return FW.Creator end

local function CatText(c)
    return FW.L["CREATOR_CAT_" .. tostring(c)] or tostring(c)
end

local function MoneyText(c)
    local C = Creator()
    return C and C.FormatMoney and C.FormatMoney(c or 0) or tostring(c or 0)
end

local function DateText(t)
    if _G.date then return date("%d.%m.%Y", t) end
    return tostring(t)
end

local function ReqText(req)
    local L = FW.L
    local parts = {}
    if req.class then parts[#parts + 1] = L["CREATOR_CLASS_" .. req.class] or req.class end
    if req.faction then parts[#parts + 1] = L["CREATOR_FACTION_" .. req.faction] or req.faction end
    if req.race then parts[#parts + 1] = req.race end
    return table.concat(parts, ", ")
end

local function Settings()
    local s = Brett.db.settings
    return s
end

------------------------------------------------------------------------
-- Reiter
------------------------------------------------------------------------

local function Build(content)
    local L = FW.L
    local f = CreateFrame("Frame", nil, content)
    local rows = {}
    local selected

    -- oben: Filter
    local catDD = UI.CreateDropdown(f, 170, 26, {
        allText = L.BRETT_ALL,
        getOptions = function()
            local list = {}
            for _, c in ipairs(Creator() and Creator().CATEGORIES or {}) do list[#list + 1] = { value = c, text = CatText(c) } end
            return list
        end,
        onChange = function(v) Settings().filterCat = v f.Refresh() end,
    })
    catDD:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
    local mineBox = UI.CreateCheckbox(f, L.BRETT_ONLY_MINE, function() return Settings().filterMine == true end,
        function(v) Settings().filterMine = v and true or false f.Refresh() end)
    mineBox:SetPoint("LEFT", catDD, "RIGHT", 14, 0)
    local fitBox = UI.CreateCheckbox(f, L.BRETT_ONLY_FIT, function() return Settings().filterFit == true end,
        function(v) Settings().filterFit = v and true or false f.Refresh() end)
    fitBox:SetPoint("LEFT", mineBox, "RIGHT", 14, 0)
    local refresh = UI.CreateButton(f, L.BRETT_REFRESH, 120, 26, function()
        Brett.Refresh()
        f.Refresh()
    end, "default")
    refresh:SetPoint("TOPRIGHT", f, "TOPRIGHT", 0, 0)
    local shareBox = UI.CreateCheckbox(f, L.BRETT_SHARE, function() return Brett.Sharing() end, function(v) Brett.SetSharing(v) f.Refresh() end)
    shareBox:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -32)
    local netLabel = UI.CreateLabel(f, "", { size = 11, color = "textDim" })
    netLabel:SetPoint("LEFT", shareBox, "RIGHT", 14, 0)
    local unrevBox = UI.CreateCheckbox(f, L.BRETT_UNREVIEWED_SHOW, function() return Settings().showUnreviewed == true end,
        function(v) Settings().showUnreviewed = v and true or false f.Refresh() end)
    unrevBox:SetPoint("TOPLEFT", f, "TOPLEFT", 420, -32)
    local reqBox = UI.CreateCheckbox(f, L.BRETT_REQUIRE, function() return Brett.RequireOn() end,
        function(v) Brett.SetRequire(v) f.Refresh() end)
    reqBox:SetPoint("LEFT", unrevBox, "RIGHT", 150, 0)
    local reqLabel = UI.CreateLabel(f, "", { size = 11, color = "textDim" })
    reqLabel:SetPoint("LEFT", reqBox, "RIGHT", 110, 0)

    -- links: Liste
    local listScroll = UI.CreateScrollFrame(f)
    listScroll:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -66)
    listScroll:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 0, 0)
    listScroll:SetWidth(LIST_W)
    local empty = UI.CreateLabel(listScroll.child, L.BRETT_EMPTY, { size = 12, color = "textDim", justifyV = "TOP" })
    empty:SetPoint("TOPLEFT", listScroll.child, "TOPLEFT", 4, -6)
    empty:SetPoint("TOPRIGHT", listScroll.child, "TOPRIGHT", -4, -6)
    empty:SetWordWrap(true)

    -- rechts: Einzelheiten
    local detail = UI.CreatePanel(f, "bgDeep", "bronze")
    detail:SetPoint("TOPLEFT", f, "TOPLEFT", LIST_W + 12, -66)
    detail:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 0, 0)
    local dTitle = UI.CreateLabel(detail, "", { font = "heading", size = 16, color = "goldLight" })
    dTitle:SetPoint("TOPLEFT", detail, "TOPLEFT", 14, -12)
    dTitle:SetPoint("TOPRIGHT", detail, "TOPRIGHT", -14, -12)
    dTitle:SetWordWrap(false)
    local dBody = UI.CreateLabel(detail, "", { size = 12, justifyV = "TOP" })
    dBody:SetPoint("TOPLEFT", detail, "TOPLEFT", 14, -44)
    dBody:SetPoint("BOTTOMRIGHT", detail, "BOTTOMRIGHT", -14, 160)
    dBody:SetWordWrap(true)
    local dNone = UI.CreateLabel(detail, L.BRETT_SELECT, { size = 12, color = "textDim" })
    dNone:SetPoint("CENTER", detail, "CENTER", 0, 0)
    local withdraw = UI.CreateButton(detail, L.BRETT_WITHDRAW, 140, 28, function()
        if selected and Brett.IsMine(selected) then
            local ok, name = Brett.Withdraw(selected.oid)
            if ok and FW.Print then FW:Print(string.format(FW.L.BRETT_WITHDRAWN, tostring(name))) end
            selected = nil
            f.Refresh()
        end
    end, "danger")
    withdraw:SetPoint("BOTTOMLEFT", detail, "BOTTOMLEFT", 14, 14)
    local accept = UI.CreateButton(detail, L.BRETT_ACCEPT, 180, 28, function()
        if not selected then return end
        local ok, why = Brett.Claim(selected)
        if not ok and why and FW.Print then
            local L2 = FW.L
            local text = L2["BRETT_ERR_" .. tostring(why)]
            if text then FW:Print(text) end
        end
        f.Refresh()
    end, "primary")
    accept:SetPoint("BOTTOMLEFT", detail, "BOTTOMLEFT", 14, 14)
    -- Dev: pruefen (nur Besitzer und Moderatoren mit dem Dev-Modul)
    local reasonLabel = UI.CreateLabel(detail, L.BRETT_REASON, { size = 11, color = "textDim" })
    reasonLabel:SetPoint("BOTTOMLEFT", detail, "BOTTOMLEFT", 14, 126)
    local reasonBox = UI.CreatePanel(detail, "bgDeep", "bronze")
    reasonBox:SetSize(360, 26)
    reasonBox:SetPoint("LEFT", reasonLabel, "RIGHT", 10, 0)
    local reasonEdit = CreateFrame("EditBox", nil, reasonBox)
    reasonEdit:SetAutoFocus(false)
    reasonEdit:SetPoint("TOPLEFT", reasonBox, "TOPLEFT", 8, -2)
    reasonEdit:SetPoint("BOTTOMRIGHT", reasonBox, "BOTTOMRIGHT", -8, 2)
    reasonEdit:SetMaxLetters(100)
    if not reasonEdit:SetFont(UI.GetFontPath("body"), 12, "") then reasonEdit:SetFont("Fonts\\FRIZQT__.TTF", 12, "") end
    reasonEdit:SetTextColor(UI.Color("text"))
    reasonEdit:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    local approve = UI.CreateButton(detail, L.BRETT_APPROVE, 130, 28, function()
        if not selected then return end
        local ok = Brett.Review(selected, true, "")
        if ok and FW.Print then FW:Print(string.format(FW.L.BRETT_REVIEW_DONE, tostring(selected.name))) end
        f.Refresh()
    end, "primary")
    approve:SetPoint("BOTTOMLEFT", detail, "BOTTOMLEFT", 14, 52)
    local reject = UI.CreateButton(detail, L.BRETT_REJECT, 130, 28, function()
        if not selected then return end
        local ok = Brett.Review(selected, false, reasonEdit:GetText())
        if ok and FW.Print then FW:Print(string.format(FW.L.BRETT_REJECT_DONE, tostring(selected.name))) end
        reasonEdit:SetText("")
        f.Refresh()
    end, "danger")
    reject:SetPoint("LEFT", approve, "RIGHT", 8, 0)
    local takeBack = UI.CreateButton(detail, L.BRETT_TAKE_BACK, 180, 28, function()
        if selected then Brett.TakeBackReview(selected) end
        f.Refresh()
    end, "default")
    takeBack:SetPoint("LEFT", reject, "RIGHT", 8, 0)
    local devDelete = UI.CreateButton(detail, L.BRETT_DEV_DELETE, 150, 28, function()
        if not selected then return end
        local name = selected.name
        local ok, why = Brett.DevDelete(selected, reasonEdit:GetText())
        if ok and FW.Print then FW:Print(string.format(FW.L.BRETT_DEV_DELETE_DONE, tostring(name))) selected = nil
        elseif FW.Print and FW.L["BRETT_ERR_" .. tostring(why)] then FW:Print(FW.L["BRETT_ERR_" .. tostring(why)]) end
        reasonEdit:SetText("")
        f.Refresh()
    end, "danger")
    devDelete:SetPoint("BOTTOMLEFT", detail, "BOTTOMLEFT", 14, 90)
    local devBlock = UI.CreateButton(detail, L.BRETT_DEV_BLOCK, 150, 28, function()
        if not selected then return end
        local giver = selected.giver
        local ok, why = Brett.Block(giver, reasonEdit:GetText(), true)
        if ok and FW.Print then FW:Print(string.format(FW.L.BRETT_DEV_BLOCK_DONE, tostring(giver))) selected = nil
        elseif FW.Print and FW.L["BRETT_ERR_" .. tostring(why)] then FW:Print(FW.L["BRETT_ERR_" .. tostring(why)]) end
        reasonEdit:SetText("")
        f.Refresh()
    end, "danger")
    devBlock:SetPoint("LEFT", devDelete, "RIGHT", 8, 0)
    local report = UI.CreateButton(detail, L.BRETT_REPORT, 100, 24, function()
        if selected then Brett.OpenReport(selected) end
    end, "default")
    report:SetPoint("TOPRIGHT", detail, "TOPRIGHT", -14, -10)
    dTitle:SetPoint("TOPRIGHT", detail, "TOPRIGHT", -124, -12)
    local acceptHint = UI.CreateLabel(detail, "", { size = 11, color = "textDim", justifyV = "TOP" })
    acceptHint:SetPoint("LEFT", accept, "RIGHT", 14, 0)
    acceptHint:SetPoint("RIGHT", detail, "RIGHT", -14, 0)
    acceptHint:SetHeight(32)
    acceptHint:SetWordWrap(true)

    local function Show(order)
        selected = order
        f.Refresh()
    end

    local function Fill()
        local L2 = FW.L
        local o = selected
        dNone:SetShown(o == nil)
        dTitle:SetShown(o ~= nil)
        dBody:SetShown(o ~= nil)
        local mine = o ~= nil and Brett.IsMine(o)
        local canReview = Brett.CanReview()
        local showReview = o ~= nil and not mine and canReview
        approve:SetShown(showReview); reject:SetShown(showReview); takeBack:SetShown(showReview)
        reasonLabel:SetShown(showReview); reasonBox:SetShown(showReview)
        devDelete:SetShown(showReview); devBlock:SetShown(showReview)
        report:SetShown(o ~= nil and not mine)
        withdraw:SetShown(mine)
        accept:SetShown(o ~= nil and not mine)
        acceptHint:SetShown(o ~= nil and not mine)
        if not o then return end
        if not mine then
            local st = Brett.ClaimState(o)
            accept:SetLabel(st == "accepted" and L2.BRETT_ACCEPT_DONE or st == "pending" and L2.BRETT_ACCEPT_PENDING
                or st == "waiting" and L2.BRETT_ACCEPT_WAITING or L2.BRETT_ACCEPT)
            local blocked = st == nil and Brett.RequireOn() and Brett.ReviewOf(o) ~= "approved"
            if accept.SetButtonEnabled then accept:SetButtonEnabled(st == nil and not blocked) end
            acceptHint:SetText(blocked and L2.BRETT_ERR_review or ((st == "waiting" or (st == nil and not Brett.IsOnline(o))) and L2.BRETT_ACCEPT_HINT_OFF or L2.BRETT_ACCEPT_HINT))
        end
        local online = Brett.IsOnline(o)
        local lines = {}
        lines[#lines + 1] = string.format(L2.BRETT_GIVER, o.giver or "?") .. "  " ..
            (online and ("|cff6cc070" .. L2.BRETT_ONLINE .. "|r") or ("|cff909090" .. L2.BRETT_OFFLINE .. "|r")) ..
            (o.verified == false and ("  |cffd0a040(" .. L2.BRETT_RELAYED .. ")|r") or "")
        lines[#lines + 1] = string.format("%s  -  %s  -  %s", CatText(o.cat), string.format(L2.BRETT_LEVEL, o.lvl or 1), o.once and L2.BRETT_ONCE_YES or L2.BRETT_ONCE_NO)
        if (o.money or 0) > 0 then lines[#lines + 1] = string.format(L2.BRETT_REWARD, MoneyText(o.money)) end
        if (o.reward or "") ~= "" then lines[#lines + 1] = string.format(L2.BRETT_REWARD_TEXT, o.reward) end
        local req = ReqText(o.req or {})
        if req ~= "" then lines[#lines + 1] = string.format(L2.BRETT_REQ, req) end
        lines[#lines + 1] = string.format(L2.BRETT_EXPIRES, DateText(o.exp or 0))
        do
            local st, rec = Brett.ReviewOf(o)
            local stale = (not st) and Brett.HasStaleReview and Brett.HasStaleReview(o)
            if st == "approved" then lines[#lines + 1] = "|cff6cc070" .. string.format(L2.BRETT_REVIEW_OK, tostring(rec.by)) .. "|r"
            elseif st == "rejected" then lines[#lines + 1] = "|cffd06050" .. string.format(L2.BRETT_REVIEW_NO, tostring(rec.by), (rec.reason or "") ~= "" and rec.reason or "-") .. "|r"
            else lines[#lines + 1] = "|cffd0a040" .. (stale and L2.BRETT_REVIEW_CHANGED or L2.BRETT_REVIEW_WAIT) .. "|r" end
        end
        do
            local rs, rr = Brett.ReportState(o)
            if rs == "ack" then lines[#lines + 1] = "|cffd0a040" .. string.format(L2.BRETT_REPORT_ACKED, tostring(rr.ack)) .. "|r"
            elseif rs == "sent" then lines[#lines + 1] = "|cffd0a040" .. L2.BRETT_REPORT_SENT .. "|r" end
            if canReview then
                local reps = Brett.ReportsFor(o)
                if #reps > 0 then
                    lines[#lines + 1] = "|cffd06050" .. string.format(L2.BRETT_REPORTS_N, #reps) .. "|r"
                    for i, r in ipairs(reps) do
                        if i > 4 then break end
                        lines[#lines + 1] = "  " .. tostring(r.by or "?") .. ": " .. ((r.reason or "") ~= "" and r.reason or "-")
                    end
                end
            end
        end
        lines[#lines + 1] = ""
        if (o.text or "") ~= "" then lines[#lines + 1] = o.text lines[#lines + 1] = "" end
        lines[#lines + 1] = "|cffd8b866" .. L2.BRETT_GOALS .. "|r"
        for _, ob in ipairs(o.objs or {}) do lines[#lines + 1] = "- " .. Brett.ObjLine(ob, o.giver) end
        dTitle:SetText(o.name)
        dBody:SetText(table.concat(lines, "\n"))
    end

    function f.Refresh()
        local L2 = FW.L
        local S = Settings()
        catDD:SetValue(S.filterCat)
        local list, hidden = Brett.List({ cat = S.filterCat, mine = S.filterMine, fit = S.filterFit,
            reviewed = not S.showUnreviewed, hideRejected = not Brett.CanReview() })
        reqBox:SetShown(Brett.CanReview())
        reqLabel:SetText(Brett.RequireOn() and L2.BRETT_REQUIRE_ON or L2.BRETT_REQUIRE_OFF)
        empty:SetText((hidden or 0) > 0 and L2.BRETT_EMPTY_HIDDEN or L2.BRETT_EMPTY)
        for _, r in ipairs(rows) do r:Hide() end
        empty:SetShown(#list == 0)
        local stillThere = false
        for i, o in ipairs(list) do
            if selected and selected.key == o.key then selected = o stillThere = true end
            local r = rows[i]
            if not r then
                r = UI.CreatePanel(listScroll.child, "card", "bronze")
                r:SetHeight(ROW_H - 4)
                r:EnableMouse(true)
                r.name = UI.CreateLabel(r, "", { size = 12 })
                r.name:SetPoint("TOPLEFT", r, "TOPLEFT", 8, -5)
                r.name:SetPoint("RIGHT", r, "RIGHT", -8, 0)
                r.name:SetWordWrap(false)
                r.sub = UI.CreateLabel(r, "", { size = 10, color = "textDim" })
                r.sub:SetPoint("TOPLEFT", r, "TOPLEFT", 8, -23)
                r.sub:SetPoint("RIGHT", r, "RIGHT", -8, 0)
                r.sub:SetWordWrap(false)
                r:SetScript("OnMouseUp", function(self) Show(self.order) end)
                rows[i] = r
            end
            r.order = o
            r:ClearAllPoints()
            r:SetPoint("TOPLEFT", listScroll.child, "TOPLEFT", 0, -(i - 1) * ROW_H)
            r:SetPoint("TOPRIGHT", listScroll.child, "TOPRIGHT", 0, -(i - 1) * ROW_H)
            local dot = Brett.IsOnline(o) and "|cff6cc070*|r " or "|cff909090*|r "
            local rv = Brett.ReviewOf(o)
            local mark = rv == "approved" and "|TInterface\\AddOns\\Freewood-Core\\Media\\FreeWood_Logo.tga:12|t|TInterface\\RaidFrame\\ReadyCheck-Ready:12|t "
                or rv == "rejected" and "|TInterface\\RaidFrame\\ReadyCheck-NotReady:12|t " or ""
            r.name:SetText(dot .. mark .. o.name .. (Brett.IsMine(o) and ("  " .. L2.BRETT_MINE) or ""))
            local nrep = Brett.CanReview() and #Brett.ReportsFor(o) or 0
            r.sub:SetText(string.format("%s  -  %s  -  %s", o.giver or "?", CatText(o.cat), (o.money or 0) > 0 and MoneyText(o.money) or string.format(L2.BRETT_LEVEL, o.lvl or 1))
                .. (nrep > 0 and ("  |cffd06050" .. string.format(L2.BRETT_REPORTED_ROW, nrep) .. "|r") or ""))
            r:Show()
        end
        if selected and not stillThere then selected = nil end
        listScroll:SetContentHeight(math.max(1, #list * ROW_H))
        local st = Brett.net.channel
        netLabel:SetText(not Brett.Sharing() and L2.BRETT_NET_OFF or (not Brett.ChannelWanted() and L2.BRETT_NET_GROUPS) or (st == "ok" and L2.BRETT_NET_OK) or ((st == "joining" or st == "off") and L2.BRETT_NET_WAIT) or L2.BRETT_NET_NONE)
        Fill()
    end

    f.Select = Show
    FW:On("BRETT_CHANGED", function() if f:IsVisible() then f.Refresh() end end, f)   -- IsVisible: nicht bei geschlossenem Fenster
    return f
end

UI:RegisterTab("board", {
    label = function() return FW.L.BRETT_TAB end,
    order = 56,
    build = Build,
    onShow = function(f) f.Refresh() end,
})

SLASH_FREEWOODBRETT1 = "/fwbrett"
SlashCmdList["FREEWOODBRETT"] = function(msg)
    local L = FW.L
    msg = tostring(msg or "")
    local cmd, rest = msg:match("^%s*(%S+)%s*(.-)%s*$")
    cmd = cmd and cmd:lower()
    if cmd == "sperren" or cmd == "block" or cmd == "entsperren" or cmd == "unblock" then
        local name, reason = rest:match("^(%S+)%s*(.-)$")
        if not name then FW:Print(L.BRETT_CMD_HELP) return end
        local on = (cmd == "sperren" or cmd == "block")
        local ok, why = Brett.Block(name, reason, on)
        if ok then FW:Print(string.format(on and L.BRETT_DEV_BLOCK_DONE or L.BRETT_DEV_UNBLOCK_DONE, name))
        else FW:Print(L["BRETT_ERR_" .. tostring(why)] or L.BRETT_ERR_norights) end
    elseif cmd == "sperrliste" or cmd == "blocklist" then
        if not Brett.CanReview() then FW:Print(L.BRETT_ERR_norights) return end
        local list = Brett.BlockList()
        FW:Print(string.format(L.BRETT_BLOCKLIST_HEAD, #list))
        for _, b in ipairs(list) do FW:Print(string.format(L.BRETT_BLOCKLIST_ROW, tostring(b.name), tostring(b.by), (b.reason or "") ~= "" and b.reason or "-")) end
    elseif cmd == "hilfe" or cmd == "help" then
        FW:Print(L.BRETT_CMD_HELP)
    else
        UI:Toggle("board")
    end
end

------------------------------------------------------------------------
-- Fenster: Quest melden
------------------------------------------------------------------------

local repDlg
local function BuildReport()
    local L = FW.L
    local f = UI.CreatePanel(UIParent, "bgDeep", "gold")
    f:SetSize(480, 330)
    f:SetPoint("CENTER", UIParent, "CENTER", 0, 60)
    f:SetFrameStrata("FULLSCREEN_DIALOG")
    f:EnableMouse(true)
    f.title = UI.CreateLabel(f, L.BRETT_REPORT_TITLE, { font = "heading", size = 16, color = "goldLight" })
    f.title:SetPoint("TOPLEFT", f, "TOPLEFT", 16, -14)
    f.text = UI.CreateLabel(f, "", { size = 12, justifyV = "TOP" })
    f.text:SetPoint("TOPLEFT", f, "TOPLEFT", 16, -42)
    f.text:SetPoint("TOPRIGHT", f, "TOPRIGHT", -16, -42)
    f.text:SetHeight(48)
    f.text:SetWordWrap(true)
    local function MakeEdit(parent, y, h)
        local box = UI.CreatePanel(parent, "bgDeep", "bronze")
        box:SetPoint("TOPLEFT", parent, "TOPLEFT", 16, y)
        box:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -16, y)
        box:SetHeight(h)
        local e = CreateFrame("EditBox", nil, box)
        e:SetAutoFocus(false)
        e:SetPoint("TOPLEFT", box, "TOPLEFT", 8, -4)
        e:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", -8, 4)
        if not e:SetFont(UI.GetFontPath("body"), 12, "") then e:SetFont("Fonts\\FRIZQT__.TTF", 12, "") end
        e:SetTextColor(UI.Color("text"))
        e:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
        return e
    end
    f.reasonLabel = UI.CreateLabel(f, L.BRETT_REPORT_REASON, { size = 12, color = "textDim" })
    f.reasonLabel:SetPoint("TOPLEFT", f, "TOPLEFT", 16, -98)
    f.reason = MakeEdit(f, -118, 28)
    f.reason:SetMaxLetters(100)
    f.send = UI.CreateButton(f, L.BRETT_REPORT_SEND, 190, 28, function()
        local o = f.order
        if not o then return end
        local ok, why = Brett.Report(o, f.reason:GetText())
        if ok then
            FW:Print(string.format(FW.L.BRETT_REPORT_DONE, tostring(o.name)))
        elseif FW.L["BRETT_ERR_" .. tostring(why)] then
            FW:Print(FW.L["BRETT_ERR_" .. tostring(why)])
        end
        f.copy:SetText(Brett.ReportText(o, f.reason:GetText()))
        f.copy:HighlightText()
        f.copy:SetFocus()
        f.send:SetButtonEnabled(false)
    end, "primary")
    f.send:SetPoint("TOPLEFT", f, "TOPLEFT", 16, -156)
    f.copyLabel = UI.CreateLabel(f, L.BRETT_REPORT_TEXT, { size = 11, color = "textDim", justifyV = "TOP" })
    f.copyLabel:SetPoint("TOPLEFT", f, "TOPLEFT", 16, -196)
    f.copyLabel:SetPoint("TOPRIGHT", f, "TOPRIGHT", -16, -196)
    f.copyLabel:SetHeight(44)
    f.copyLabel:SetWordWrap(true)
    f.copy = MakeEdit(f, -244, 28)
    f.copy:SetMaxLetters(300)
    f.close = UI.CreateButton(f, L.BRETT_REPORT_CLOSE, 120, 28, function() f:Hide() end, "default")
    f.close:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -16, 12)
    f:Hide()
    return f
end

function Brett.OpenReport(order)
    if not order then return false end
    repDlg = repDlg or BuildReport()
    local L = FW.L
    repDlg.order = order
    repDlg.text:SetText(string.format(L.BRETT_REPORT_ASK, tostring(order.name), tostring(order.giver)))
    repDlg.reason:SetText("")
    repDlg.copy:SetText(Brett.ReportText(order, ""))
    repDlg.send:SetButtonEnabled(Brett.ReportState(order) == nil)
    repDlg:Show()
    repDlg:Raise()
    return true
end

------------------------------------------------------------------------
-- Fenster: Quest aufs Brett stellen
------------------------------------------------------------------------

local pubDlg
local function BuildPublish()
    local L = FW.L
    local f = UI.CreatePanel(UIParent, "bgDeep", "gold")
    f:SetSize(440, 250)
    f:SetPoint("CENTER", UIParent, "CENTER", 0, 60)
    f:SetFrameStrata("FULLSCREEN_DIALOG")
    f:EnableMouse(true)
    f.title = UI.CreateLabel(f, L.BRETT_PUBLISH_TITLE, { font = "heading", size = 16, color = "goldLight" })
    f.title:SetPoint("TOPLEFT", f, "TOPLEFT", 16, -14)
    f.text = UI.CreateLabel(f, "", { size = 12, justifyV = "TOP" })
    f.text:SetPoint("TOPLEFT", f, "TOPLEFT", 16, -42)
    f.text:SetPoint("TOPRIGHT", f, "TOPRIGHT", -16, -42)
    f.text:SetHeight(64)
    f.text:SetWordWrap(true)
    f.warn = UI.CreateLabel(f, "", { size = 12, color = "danger", justifyV = "TOP" })
    f.warn:SetPoint("TOPLEFT", f, "TOPLEFT", 16, -108)
    f.warn:SetPoint("TOPRIGHT", f, "TOPRIGHT", -16, -108)
    f.warn:SetHeight(20)
    f.daysLabel = UI.CreateLabel(f, L.BRETT_PUBLISH_DAYS, { size = 12, color = "textDim" })
    f.daysLabel:SetPoint("TOPLEFT", f, "TOPLEFT", 16, -142)
    f.days = UI.CreateDropdown(f, 130, 26, {
        getOptions = function()
            local list = {}
            for _, d in ipairs(Brett.DAY_CHOICES) do list[#list + 1] = { value = d, text = d == 1 and FW.L.BRETT_DAY or string.format(FW.L.BRETT_DAYS, d) } end
            return list
        end,
    })
    f.days:SetPoint("LEFT", f.daysLabel, "RIGHT", 10, 0)
    f.days:SetValue(7)
    f.once = UI.CreateDropdown(f, 150, 26, {
        getOptions = function()
            return { { value = "once", text = FW.L.BRETT_ONCE_YES }, { value = "repeat", text = FW.L.BRETT_ONCE_NO } }
        end,
    })
    f.once:SetPoint("LEFT", f.days, "RIGHT", 14, 0)
    f.once:SetValue("repeat")
    f.yes = UI.CreateButton(f, L.BRETT_PUBLISH_YES, 190, 28, function()
        local qid = f.qid
        f:Hide()
        local oid, how = Brett.Publish(qid, { days = f.days:GetValue() or 7, once = f.once:GetValue() == "once" })
        local FWL = FW.L
        local q = Creator() and Creator().Get(qid)
        if not oid then
            if how == "full" then FW:Print(string.format(FWL.BRETT_FULL, Brett.MAX_MINE)) else FW:Print(FWL.BRETT_NOQUEST) end
        else
            FW:Print(string.format(how == "updated" and FWL.BRETT_UPDATED or FWL.BRETT_POSTED, q and q.name or "?"))
        end
    end, "primary")
    f.yes:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 16, 14)
    f.no = UI.CreateButton(f, L.BRETT_PUBLISH_NO, 120, 28, function() f:Hide() end, "default")
    f.no:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -16, 14)
    f:Hide()
    return f
end

-- Das Einstellen fragt nach, ob der Goldwert zur Aufgabe passt
function Brett.OpenPublish(qid)
    local C = Creator()
    local q = C and C.Get(qid)
    if not q then
        FW:Print(FW.L.BRETT_NOQUEST)
        return false
    end
    pubDlg = pubDlg or BuildPublish()
    local L = FW.L
    pubDlg.qid = qid
    local money = q.money or 0
    if money > 0 then
        pubDlg.text:SetText(string.format(L.BRETT_PUBLISH_ASK, q.name, MoneyText(money)))
    else
        pubDlg.text:SetText(string.format(L.BRETT_PUBLISH_NOREWARD, q.name))
    end
    local have = _G.GetMoney and tonumber(GetMoney()) or nil
    pubDlg.warn:SetText((have and have < money) and L.BRETT_PUBLISH_LOWGOLD or "")
    pubDlg:Show()
    pubDlg:Raise()
    return true
end
