local ADDON_NAME, NS = ...

-- The Explorer window, in Bulwark's look (UI/Kit.lua): banner, zone list (left), the picked zone's areas in
-- route order (right), settings in the footer. Opened with /explorer; nothing opens by itself.
local W = {}
NS.Window = W
local L, Kit, U = NS.L, NS.Kit, NS.Utils
local C = Kit.C

local WIDTH, HEIGHT = 700, 470
local BANNER_H, FOOTER_H, PAD = 60, 40, 8
local LEFT_W, ROW_H, HEAD_H = 256, 20, 50
local ZONE_INDENT = 16 -- zone names sit under their continent header

local win
local zoneRows, areaRows = {}, {}
local zoneEntries, areaEntries = {}, {}
local zoneOffset, areaOffset = 0, 0
local zoneShown, areaShown = 0, 0
local selected, pickedByPlayer = nil, false
local ticker

local function G() return NS.Guide end

---------------------------------------------------------------------------------------------------------------
-- Entries
---------------------------------------------------------------------------------------------------------------
local function BuildZoneEntries()
    zoneEntries = {}
    local order, byContinent = {}, {}
    for _, z in ipairs(NS.Zones) do
        if not byContinent[z.continent] then
            byContinent[z.continent] = {}
            order[#order + 1] = z.continent
        end
        local r = NS.Progress:Read(z)
        if NS.db.showDone or not r.complete or z == G().zone then
            table.insert(byContinent[z.continent], { zone = z, read = r, name = NS:ZoneName(z) })
        end
    end
    for _, continent in ipairs(order) do
        local list = byContinent[continent]
        if #list > 0 then
            table.sort(list, function(a, b) return a.name < b.name end)
            local left = 0
            for _, e in ipairs(list) do
                if not e.read.complete then left = left + 1 end
            end
            -- A blank row between continents, so each header starts a visible block.
            if #zoneEntries > 0 then zoneEntries[#zoneEntries + 1] = { spacer = true } end
            zoneEntries[#zoneEntries + 1] = { header = continent, left = left }
            for _, e in ipairs(list) do zoneEntries[#zoneEntries + 1] = e end
        end
    end
end

local function BuildAreaEntries(z)
    areaEntries = {}
    if not z then return nil end
    local guided = z == G().zone
    local r = guided and G().read or NS.Progress:Read(z)
    local seen = {}
    if guided then
        for i, a in ipairs(G().route) do
            areaEntries[#areaEntries + 1] = { area = a, kind = "route", n = i }
            seen[a.criteria] = true
        end
    end
    for _, a in ipairs(r.missing) do
        if not seen[a.criteria] then
            local kind = (guided and G().skipped[a.criteria]) and "skipped" or "missing"
            areaEntries[#areaEntries + 1] = { area = a, kind = kind }
            seen[a.criteria] = true
        end
    end
    for _, a in ipairs(z.areas) do
        if not seen[a.criteria] then areaEntries[#areaEntries + 1] = { area = a, kind = "explored" } end
    end
    return r
end

---------------------------------------------------------------------------------------------------------------
-- Painting
---------------------------------------------------------------------------------------------------------------
-- Header name + count fit side by side on the row (unbounded widths; unknown = assume they fit).
local function FitsBoth(row)
    local ok, a, b, w = pcall(function()
        return row.name:GetUnboundedStringWidth(), row.count:GetUnboundedStringWidth(), row:GetWidth()
    end)
    a, b, w = U.Num(a), U.Num(b), U.Num(w)
    if not (ok and a and b and w and w > 0) then return true end
    return 6 + a + 6 + b + 4 <= w
end

local function PaintZones()
    zoneOffset = math.max(0, math.min(zoneOffset, #zoneEntries - zoneShown))
    for i, row in ipairs(zoneRows) do
        local e = zoneEntries[zoneOffset + i]
        row.entry = e
        row:SetShown(e ~= nil)
        if e then
            row.marker:SetShown(false)
            row.bg:SetColorTexture(0, 0, 0, 0)
            -- Continent headers: gold band fading to the right, gold rule underneath, larger gold capitals,
            -- flush left (zone names are indented under them).
            local header = e.header ~= nil
            row.band:SetShown(header)
            row.rule:SetShown(header)
            row.name:SetFont(Kit.FontFile(), header and 13 or 12, header and "OUTLINE" or "")
            row.name:SetPoint("LEFT", row, "LEFT", header and 6 or ZONE_INDENT, 0)
            if e.spacer then
                row.name:SetText("")
                row.count:SetText("")
                row:EnableMouse(false)
            elseif header then
                row.name:SetText(string.upper(e.header))
                Kit.SetTextColor(row.name, C.goldText)
                row.count:SetText(e.left > 0 and string.format(L["ZONES_LEFT_N"], e.left) or L["ZONES_DONE"])
                Kit.SetTextColor(row.count, C.muted)
                -- The capitals must not be cut ("EASTERN KINGD..."): if both texts don't fit, shorten the count.
                if e.left > 0 and not FitsBoth(row) then row.count:SetText(string.format(L["ZONES_N"], e.left)) end
                row:EnableMouse(false)
            else
                row:EnableMouse(true)
                row.name:SetText(e.name)
                Kit.SetTextColor(row.name, e.read.complete and C.muted or C.text)
                if e.read.complete then
                    row.count:SetText(L["DONE"])
                    Kit.SetTextColor(row.count, C.green)
                else
                    row.count:SetText(string.format(L["LEFT_N"], #e.read.missing))
                    Kit.SetTextColor(row.count, C.goldText)
                end
                if e.zone == G().zone then
                    row.marker:SetShown(true)
                    row.marker:SetColorTexture(C.gold[1], C.gold[2], C.gold[3], 1)
                end
                if e.zone == selected then row.bg:SetColorTexture(unpack(C.selected)) end
            end
        end
    end
    win.zoneEmpty:SetShown(#zoneEntries == 0)
    win.zoneBar:Update()
end

local function PaintAreas()
    areaOffset = math.max(0, math.min(areaOffset, #areaEntries - areaShown))
    local guided = selected and selected == G().zone
    local r = guided and G().read
    for i, row in ipairs(areaRows) do
        local e = areaEntries[areaOffset + i]
        row.entry = e
        row:SetShown(e ~= nil)
        if e then
            local a = e.area
            row.name:SetText(NS.Progress:Name(a, r))
            row.marker:SetShown(e.kind == "route" and e.n == 1)
            if e.kind == "route" then
                row.num:SetText(e.n)
                Kit.SetTextColor(row.num, e.n == 1 and C.goldText or C.muted)
                Kit.SetTextColor(row.name, e.n == 1 and C.goldText or C.text)
                local d = G():Distance(a)
                local yd = d and string.format(L["YD"], d) or ""
                row.info:SetText(e.n == 1 and (d and string.format(L["NEXT_YD"], yd) or L["NEXT"]) or yd)
                Kit.SetTextColor(row.info, e.n == 1 and C.goldText or C.muted)
            else
                row.num:SetText("")
                local text = e.kind == "explored" and L["EXPLORED"] or e.kind == "skipped" and L["SKIPPED_TAG"]
                    or L["MISSING"]
                Kit.SetTextColor(row.name, e.kind == "explored" and C.muted or C.text)
                row.info:SetText(text)
                Kit.SetTextColor(row.info, e.kind == "explored" and C.green or C.muted)
            end
        end
    end
    win.areaBar:Update()
end

local function PaintHeader(r)
    local z = selected
    if not z then
        win.zoneTitle:SetText("")
        win.zoneSub:SetText("")
        win.skip:Hide()
        win.reroute:Hide()
        return
    end
    local guided = z == G().zone
    win.zoneTitle:SetText(NS:ZoneName(z))
    if guided and G().test then
        win.zoneSub:SetText(string.format(L["HEAD_TEST"], #z.areas))
    elseif r.complete then
        win.zoneSub:SetText(string.format(L["HEAD_DONE"], r.total))
    elseif guided and G().awaiting then
        win.zoneSub:SetText(L["HEAD_FLIGHT_WAIT"])
    elseif guided and G().fromLanding and NS.Flight:Flying() then
        win.zoneSub:SetText(string.format(L["HEAD_FLIGHT"], #r.missing, r.total, G().fromLanding))
    elseif guided then
        win.zoneSub:SetText(string.format(L["HEAD_HERE"], #r.missing, r.total))
    else
        win.zoneSub:SetText(string.format(L["HEAD_AWAY"], #r.missing, r.total))
    end
    win.skip:SetShown(guided and #G().route > 0)
    win.reroute:SetShown(guided and not r.complete)
end

local function PaintFooter()
    local done, total = NS.Progress:Overall()
    win.subtitle:SetText(string.format(NS.db.enabled and L["SUB"] or L["SUB_OFF"], done, total))
    win.optEnabled:SetChecked(NS.db.enabled)
    win.optChat:SetChecked(NS.db.chat)
    win.optAuto:SetChecked(NS.db.autoReroute)
    win.optDone:SetChecked(NS.db.showDone)
    local b = NS.Navigator:Backend()
    win.backend:SetText(b == "tomtom" and string.format(L["WAYPOINTS"], L["BACKEND_TOMTOM"])
        or b == "blizzard" and L["WAYPOINTS_NO_TOMTOM"] or string.format(L["WAYPOINTS"], L["BACKEND_NONE"]))
end

function W:Refresh()
    if not win or not win:IsShown() then return end
    if not pickedByPlayer and G().zone then selected = G().zone end
    BuildZoneEntries()
    if not selected then
        for _, e in ipairs(zoneEntries) do
            if e.zone then selected = e.zone break end
        end
    end
    local r = BuildAreaEntries(selected)
    PaintZones()
    PaintAreas()
    PaintHeader(r)
    PaintFooter()
end

---------------------------------------------------------------------------------------------------------------
-- Building
---------------------------------------------------------------------------------------------------------------
local function Row(parent, name, i)
    local row = CreateFrame("Button", name .. i, parent)
    row:SetHeight(ROW_H)
    row:SetPoint("TOPLEFT", parent, "TOPLEFT", 4, -4 - (i - 1) * ROW_H)
    row:SetPoint("RIGHT", parent, "RIGHT", -14, 0)
    row.bg = row:CreateTexture(nil, "BACKGROUND")
    row.bg:SetAllPoints()
    row.bg:SetColorTexture(0, 0, 0, 0)
    Kit.Fill(row, C.hover, "HIGHLIGHT")
    row.marker = row:CreateTexture(nil, "ARTWORK")
    row.marker:SetPoint("TOPLEFT")
    row.marker:SetPoint("BOTTOMLEFT")
    row.marker:SetWidth(2)
    row.marker:SetColorTexture(C.gold[1], C.gold[2], C.gold[3], 1)
    row.marker:Hide()
    return row
end

-- A pane with rows and a scroll bar. model: Total, Shown, Offset, SetOffset.
local function ScrollPane(pane, name, count, model)
    local bar = Kit.ScrollBar(pane, name .. "Bar", model)
    bar:SetPoint("TOPRIGHT", pane, "TOPRIGHT", -3, -4)
    bar:SetHeight(count * ROW_H)
    pane:EnableMouseWheel(true)
    pane:SetScript("OnMouseWheel", function(_, delta) model.SetOffset(model.Offset() - delta * 3) end)
    return bar
end

local function CheckRow(parent, name, text, onClick)
    local check = Kit.Check(parent, name, onClick)
    local label = Kit.Text(parent, 12)
    label:SetPoint("LEFT", check, "RIGHT", 6, 0)
    label:SetText(text)
    local hit = CreateFrame("Button", name .. "Label", parent)
    hit:SetPoint("TOPLEFT", label, "TOPLEFT", -2, 2)
    hit:SetPoint("BOTTOMRIGHT", label, "BOTTOMRIGHT", 2, -2)
    hit:SetScript("OnClick", function() check:Click() end)
    check.label = label
    check.hit = hit
    return check
end

local function SavePosition()
    local left, top = win:GetLeft(), win:GetTop()
    if left and top then NS.db.pos = { left, top } end
end

local function Place()
    win:ClearAllPoints()
    local pos = NS.db.pos
    if type(pos) == "table" and pos[1] and pos[2] then
        win:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", pos[1], pos[2])
    else
        win:SetPoint("CENTER", UIParent, "CENTER", 0, 40)
    end
end

local function Build()
    win = CreateFrame("Frame", "ExplorerForeverWindow", UIParent)
    win:Hide()
    win:SetSize(WIDTH, HEIGHT)
    win:SetFrameStrata("HIGH")
    win:SetToplevel(true)
    win:SetClampedToScreen(true)
    win:SetMovable(true)
    win:EnableMouse(true)
    Kit.Fill(win, C.bg)
    Kit.Border(win, C.goldDim, "OVERLAY")
    table.insert(UISpecialFrames, "ExplorerForeverWindow") -- Esc closes it

    -- Banner: logo, name, progress line, close. Drag handle.
    local banner = CreateFrame("Frame", nil, win)
    banner:SetPoint("TOPLEFT", 1, -1)
    banner:SetPoint("TOPRIGHT", -1, -1)
    banner:SetHeight(BANNER_H)
    Kit.Gradient(Kit.Fill(banner, C.bannerBot), "VERTICAL", C.bannerBot, C.bannerTop)
    Kit.FadeLine(win, -BANNER_H - 1, C.gold)
    banner:EnableMouse(true)
    banner:RegisterForDrag("LeftButton")
    banner:SetScript("OnDragStart", function() win:StartMoving() end)
    banner:SetScript("OnDragStop", function()
        win:StopMovingOrSizing()
        SavePosition()
    end)
    local logo = banner:CreateTexture(nil, "ARTWORK")
    logo:SetSize(40, 40)
    logo:SetPoint("LEFT", 10, 0)
    logo:SetTexture(Kit.MEDIA .. "icon")
    local title = Kit.Text(banner, 20, C.goldText)
    title:SetPoint("TOPLEFT", logo, "TOPRIGHT", 10, -3)
    title:SetText(L["ADDON_TITLE"])
    win.subtitle = Kit.Text(banner, 11, C.muted)
    win.subtitle:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 1, -3)
    win.subtitle:SetPoint("RIGHT", banner, "RIGHT", -40, 0)
    win.subtitle:SetWordWrap(false)
    local close = CreateFrame("Button", "ExplorerForeverClose", banner, "UIPanelCloseButtonNoScripts")
    close:SetPoint("TOPRIGHT", -4, -4)
    close:SetScript("OnClick", function() win:Hide() end)

    local top = -BANNER_H - 1 - PAD

    -- Left: zones
    local left = CreateFrame("Frame", "ExplorerForeverZones", win)
    left:SetPoint("TOPLEFT", win, "TOPLEFT", PAD, top)
    left:SetPoint("BOTTOMLEFT", win, "BOTTOMLEFT", PAD, FOOTER_H)
    left:SetWidth(LEFT_W)
    Kit.Fill(left, C.panel)
    Kit.Border(left, C.cardBorder)
    zoneShown = math.floor((HEIGHT - BANNER_H - 1 - PAD - FOOTER_H - 8) / ROW_H)
    for i = 1, zoneShown do
        local row = Row(left, "ExplorerForeverZoneRow", i)
        row.band = row:CreateTexture(nil, "BACKGROUND", nil, 1)
        row.band:SetAllPoints()
        if not Kit.Gradient(row.band, "HORIZONTAL", { C.gold[1], C.gold[2], C.gold[3], 0.22 },
            { C.gold[1], C.gold[2], C.gold[3], 0 }) then
            row.band:SetColorTexture(C.gold[1], C.gold[2], C.gold[3], 0.12) -- no gradient: a flat tint
        end
        row.band:Hide()
        row.rule = row:CreateTexture(nil, "ARTWORK")
        row.rule:SetPoint("BOTTOMLEFT")
        row.rule:SetPoint("BOTTOMRIGHT")
        row.rule:SetHeight(1)
        row.rule:SetColorTexture(C.gold[1], C.gold[2], C.gold[3], 0.55)
        row.rule:Hide()
        row.name = Kit.Text(row, 12)
        row.count = Kit.Text(row, 11, C.goldText)
        row.count:SetPoint("RIGHT", row, "RIGHT", -4, 0)
        row.count:SetJustifyH("RIGHT")
        row.name:SetPoint("LEFT", row, "LEFT", ZONE_INDENT, 0)
        row.name:SetPoint("RIGHT", row.count, "LEFT", -6, 0)
        row.name:SetWordWrap(false)
        row:SetScript("OnClick", function(self)
            local e = self.entry
            if not e or not e.zone then return end
            selected, pickedByPlayer, areaOffset = e.zone, true, 0
            W:Refresh()
        end)
        zoneRows[i] = row
    end
    win.zoneEmpty = Kit.Text(left, 12, C.muted)
    win.zoneEmpty:SetPoint("TOPLEFT", 10, -10)
    win.zoneEmpty:SetPoint("RIGHT", -10, 0)
    win.zoneEmpty:SetText(L["NO_ZONES_LEFT"])
    win.zoneEmpty:Hide()
    win.zoneBar = ScrollPane(left, "ExplorerForeverZone", zoneShown, {
        Total = function() return #zoneEntries end,
        Shown = function() return zoneShown end,
        Offset = function() return zoneOffset end,
        SetOffset = function(n)
            zoneOffset = math.floor(n + 0.5)
            PaintZones()
        end,
    })

    -- Right: the picked zone's areas
    local right = CreateFrame("Frame", "ExplorerForeverAreas", win)
    right:SetPoint("TOPLEFT", left, "TOPRIGHT", PAD, 0)
    right:SetPoint("BOTTOMRIGHT", win, "BOTTOMRIGHT", -PAD, FOOTER_H)
    Kit.Fill(right, C.panel)
    Kit.Border(right, C.cardBorder)
    win.zoneTitle = Kit.Text(right, 15, C.goldText)
    win.zoneTitle:SetPoint("TOPLEFT", 10, -9)
    win.zoneSub = Kit.Text(right, 11, C.muted)
    win.zoneSub:SetPoint("TOPLEFT", win.zoneTitle, "BOTTOMLEFT", 0, -4)
    win.reroute = Kit.Button(right, L["REROUTE"], 80, function() G():Reroute() end, "ExplorerForeverReroute")
    win.reroute:SetPoint("TOPRIGHT", right, "TOPRIGHT", -8, -12)
    Kit.Tooltip(win.reroute, L["REROUTE"], L["REROUTE_TIP"])
    win.skip = Kit.Button(right, L["SKIP"], 64, function() G():Skip() end, "ExplorerForeverSkip")
    win.skip:SetPoint("RIGHT", win.reroute, "LEFT", -6, 0)
    Kit.Tooltip(win.skip, L["SKIP"], L["SKIP_TIP"])
    win.zoneTitle:SetPoint("RIGHT", win.skip, "LEFT", -8, 0)
    win.zoneTitle:SetWordWrap(false)
    Kit.HLine(right, -HEAD_H, C.line, 6)

    local list = CreateFrame("Frame", "ExplorerForeverAreaList", right)
    list:SetPoint("TOPLEFT", right, "TOPLEFT", 0, -HEAD_H)
    list:SetPoint("BOTTOMRIGHT", right, "BOTTOMRIGHT", 0, 0)
    areaShown = math.floor((HEIGHT - BANNER_H - 1 - PAD - FOOTER_H - HEAD_H - 8) / ROW_H)
    for i = 1, areaShown do
        local row = Row(list, "ExplorerForeverAreaRow", i)
        row.num = Kit.Text(row, 11, C.muted)
        row.num:SetPoint("LEFT", row, "LEFT", 6, 0)
        row.num:SetWidth(20)
        row.num:SetJustifyH("RIGHT")
        row.info = Kit.Text(row, 11, C.muted)
        row.info:SetPoint("RIGHT", row, "RIGHT", -4, 0)
        row.info:SetJustifyH("RIGHT")
        row.name = Kit.Text(row, 12)
        row.name:SetPoint("LEFT", row.num, "RIGHT", 8, 0)
        row.name:SetPoint("RIGHT", row.info, "LEFT", -6, 0)
        row.name:SetWordWrap(false)
        row:SetScript("OnClick", function(self)
            local e = self.entry
            if e and e.kind ~= "explored" and selected == G().zone then G():Prefer(e.area.criteria) end
        end)
        row:SetScript("OnEnter", function(self)
            local e = self.entry
            if not (e and e.kind ~= "explored" and selected == G().zone) then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(self.name:GetText(), 1, 1, 1)
            GameTooltip:AddLine(string.format("%.1f, %.1f", e.area.x * 100, e.area.y * 100), nil, nil, nil)
            GameTooltip:AddLine(L["AREA_TIP"], nil, nil, nil, true)
            GameTooltip:Show()
        end)
        row:SetScript("OnLeave", function() GameTooltip:Hide() end)
        areaRows[i] = row
    end
    win.areaBar = ScrollPane(list, "ExplorerForeverArea", areaShown, {
        Total = function() return #areaEntries end,
        Shown = function() return areaShown end,
        Offset = function() return areaOffset end,
        SetOffset = function(n)
            areaOffset = math.floor(n + 0.5)
            PaintAreas()
        end,
    })

    -- Footer: settings, waypoint backend
    win.optEnabled = CheckRow(win, "ExplorerForeverOptEnabled", L["OPT_ENABLED"], function(on)
        G():SetEnabled(on)
        W:Refresh()
    end)
    win.optEnabled:SetPoint("BOTTOMLEFT", win, "BOTTOMLEFT", PAD + 4, 12)
    win.optChat = CheckRow(win, "ExplorerForeverOptChat", L["OPT_CHAT"], function(on)
        NS.db.chat = on
        W:Refresh()
    end)
    win.optChat:SetPoint("LEFT", win.optEnabled.label, "RIGHT", 16, 0)
    win.optAuto = CheckRow(win, "ExplorerForeverOptAuto", L["OPT_AUTO"], function(on)
        G():SetAutoReroute(on)
        W:Refresh()
    end)
    win.optAuto:SetPoint("LEFT", win.optChat.label, "RIGHT", 16, 0)
    Kit.Tooltip(win.optAuto, L["OPT_AUTO"], L["OPT_AUTO_TIP"])
    Kit.Tooltip(win.optAuto.hit, L["OPT_AUTO"], L["OPT_AUTO_TIP"])
    win.optDone = CheckRow(win, "ExplorerForeverOptDone", L["OPT_SHOWDONE"], function(on)
        NS.db.showDone = on
        zoneOffset = 0
        W:Refresh()
    end)
    win.optDone:SetPoint("LEFT", win.optAuto.label, "RIGHT", 16, 0)
    win.backend = Kit.Text(win, 11, C.muted)
    win.backend:SetPoint("BOTTOMRIGHT", win, "BOTTOMRIGHT", -PAD - 4, 14)
    win.backend:SetJustifyH("RIGHT")

    win:SetScript("OnShow", function()
        pickedByPlayer = false
        if ticker then ticker:Cancel() end
        -- Distances in the area list follow the player while the window is open.
        ticker = C_Timer.NewTicker(1, function()
            if selected and selected == G().zone then PaintAreas() end
        end)
    end)
    win:SetScript("OnHide", function()
        if ticker then ticker:Cancel() ticker = nil end
    end)
    Place()
end

function W:Show()
    if not win then Build() end
    win:Show()
    W:Refresh()
end

function W:Hide()
    if win then win:Hide() end
end

function W:Toggle()
    if win and win:IsShown() then W:Hide() else W:Show() end
end

function W:IsShown() return win ~= nil and win:IsShown() end
function W:GetFrame() return win end -- tests

NS:AddCommand("", function() W:Toggle() end)
NS:AddCommand("show", function() W:Show() end)
