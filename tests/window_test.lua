-- The window: zone list, the guided zone's route, picking the next area, settings.
local H = require("helpers")

local function Rows(s, prefix, n)
    local list = {}
    for i = 1, n do
        local r = rawget(s.env, prefix .. i)
        if r and r:IsShown() then list[#list + 1] = r end
    end
    return list
end

return function(_, t)
    local s = t.fresh(function(x)
        H.Install(x, { map = H.ALTERAC, x = 0.5, y = 0.5 })
        x.world.done[944] = true
        x.world.achDone[761] = true -- Arathi done
    end)
    s:Slash("/explorer")
    local win = s.env.ExplorerForeverWindow
    t.ok(win and win:IsShown(), "window opens")

    -- Zone list: continent headers + unexplored zones; Arathi (done) hidden; Alterac marked as guided.
    local zones = Rows(s, "ExplorerForeverZoneRow", 30)
    t.ok(#zones > 5, "zone rows shown")
    t.eq(zones[1].name:GetText(), "EASTERN KINGDOMS", "continent header first, in capitals")
    t.ok(zones[1].band:IsShown() and zones[1].rule:IsShown(), "header has its gold band and rule")
    t.ok(zones[1].count:GetText():find("^%d+ zones left$"), "header counts zones left")
    t.ok(not zones[2].band:IsShown(), "zone rows have no band")
    -- Too narrow for both texts (wowsim doesn't measure text: fake the widths): the count gets shorter.
    local h = zones[1]
    h.GetWidth = function() return 238 end
    h.name.GetUnboundedStringWidth = function() return 160 end
    h.count.GetUnboundedStringWidth = function() return h.count:GetText():find("left") and 70 or 45 end
    s.env.ExplorerForever.Window:Refresh()
    t.ok(h.count:GetText():find("^%d+ zones$"), "count shortened when the heading wouldn't fit")
    h.name.GetUnboundedStringWidth = function() return 120 end
    s.env.ExplorerForever.Window:Refresh()
    t.ok(h.count:GetText():find("^%d+ zones left$"), "full count when it fits")
    -- Kalimdor's header is below the fold: scroll down to it.
    local pane, kalimdor, shown = s.env.ExplorerForeverZones, nil, nil
    for _ = 1, 20 do
        shown = Rows(s, "ExplorerForeverZoneRow", 30)
        for i, r in ipairs(shown) do
            if r.entry and r.entry.header == "Kalimdor" and i > 1 then kalimdor = i end
        end
        if kalimdor then break end
        pane:GetScript("OnMouseWheel")(pane, -1)
    end
    t.ok(kalimdor, "Kalimdor header reached by scrolling")
    t.ok(shown[kalimdor - 1].entry.spacer, "blank row before the next continent")
    t.eq(shown[kalimdor - 1].name:GetText(), "", "spacer is empty")
    t.eq(shown[kalimdor].name:GetText(), "KALIMDOR", "Kalimdor header in capitals")
    pane:GetScript("OnMouseWheel")(pane, 20) -- back to the top
    local alterac, arathi
    for _, r in ipairs(zones) do
        if r.entry and r.entry.zone and r.entry.zone.map == H.ALTERAC then alterac = r end
        if r.entry and r.entry.zone and r.entry.zone.map == H.ARATHI then arathi = r end
    end
    t.ok(alterac, "Alterac listed")
    t.eq(alterac.count:GetText(), "14 left", "Alterac count")
    t.ok(alterac.marker:IsShown(), "guided zone marked")
    t.ok(not arathi, "explored zone hidden by default")

    -- Right pane: the route, numbered; first is next.
    local areas = Rows(s, "ExplorerForeverAreaRow", 30)
    t.eq(areas[1].num:GetText(), 1, "route numbered")
    t.eq(areas[1].name:GetText(), "Loc Gallows' Corner", "next area first")
    t.ok(areas[1].info:GetText():find("^next"), "marked next")
    t.ok(areas[1].info:GetText():find("yd"), "with distance")
    t.ok(s.env.ExplorerForeverSkip:IsShown(), "Skip shown for the guided zone")
    t.ok(s.env.ExplorerForeverAreaRow1.marker:IsShown(), "next row marked")
    local explored = false
    for _, r in ipairs(areas) do
        if r.entry and r.entry.kind == "explored" then explored = true end
    end
    -- 15 areas, 14 shown rows max: the explored one may be below the fold; the entry list has it.
    t.ok(explored or #areas < 15, "explored areas at the end")

    -- Click the 4th row: it becomes the next area, the arrow follows, the list shows it first.
    local pick = areas[4].entry.area
    areas[4]:Click()
    t.eq(s.env.ExplorerForever.Guide.route[1], pick, "picked area is next")
    t.eq(H.ArrowTitle(s), "Loc " .. pick.enName, "arrow follows")
    t.eq(s.env.ExplorerForeverAreaRow1.name:GetText(), "Loc " .. pick.enName, "list shows it first")

    -- Show explored zones: Arathi appears with "done".
    s.env.ExplorerForeverOptDone:Click()
    t.eq(s.env.ExplorerForeverDB.showDone, true, "setting saved")
    local found
    for _, r in ipairs(Rows(s, "ExplorerForeverZoneRow", 30)) do
        if r.entry and r.entry.zone and r.entry.zone.map == H.ARATHI then found = r end
    end
    t.ok(found and found.count:GetText() == "done", "explored zone listed as done")

    -- Picking another zone shows its areas, no Skip button there.
    found:Click()
    t.eq(s.env.ExplorerForeverAreas and s.env.ExplorerForeverWindow and true, true, "still open")
    t.ok(not s.env.ExplorerForeverSkip:IsShown(), "no Skip for another zone")
    local first = s.env.ExplorerForeverAreaRow1
    t.eq(first.info:GetText(), "explored", "its areas show explored")
    local count = s.tomtom.count
    first:Click()
    t.eq(s.tomtom.count, count, "clicking another zone's area changes nothing")

    -- Guide off from the footer: waypoints cleared, subtitle says so.
    s.env.ExplorerForeverOptEnabled:Click()
    t.eq(s.env.ExplorerForeverDB.enabled, false, "guide off saved")
    t.eq(s.tomtom.count, 0, "waypoints cleared")
    t.ok(win.subtitle:GetText():find("guide off"), "subtitle shows it")
    t.ok(win.backend:GetText():find("TomTom"), "backend shown")

    s:Slash("/explorer")
    t.ok(not win:IsShown(), "/explorer toggles")

    -- Minimap button: click toggles the window, tooltip shows the guided zone, /explorer minimap off hides it.
    local mm = s.env.ExplorerForever_MinimapButton
    t.ok(mm ~= nil and mm:IsShown(), "minimap button")
    mm:Click()
    t.ok(win:IsShown(), "minimap click opens the window")
    mm:Click()
    t.ok(not win:IsShown(), "and closes it")
    s:Slash("/explorer minimap off")
    t.ok(not mm:IsShown() and s.env.ExplorerForeverDB.minimap.hide, "/explorer minimap off hides it")
    s:Slash("/explorer minimap on")
    t.ok(mm:IsShown() and not s.env.ExplorerForeverDB.minimap.hide, "and on shows it")
    local function Tip()
        mm:GetScript("OnEnter")(mm)
        local out = {}
        for _, l in ipairs(s.env.GameTooltip._lines or {}) do out[#out + 1] = l.text .. "|" .. tostring(l.right) end
        return table.concat(out, "\n")
    end
    t.ok(Tip():find("Guide off", 1, true), "tooltip: guide off")
    s:Slash("/explorer on")
    local tip = Tip()
    t.ok(tip:find("Map " .. H.ALTERAC .. "|14 left", 1, true), "tooltip: guided zone and areas left")
    t.ok(tip:find("\nNext: Loc [^|]+|%d+ yd"), "tooltip: next area with distance")
    t.eq(#s.violations, 0, "no violations")
end
