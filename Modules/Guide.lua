local ADDON_NAME, NS = ...

-- The flow: entering an Explore Azeroth zone with unexplored areas plans a route through them and hands it to
-- the Navigator. Each discovery (the achievement criterion completes) takes the area off and points at the next.
-- Silent when the zone is done ("nothing shown = nothing to do"). Outside the zones (cities, instances) the
-- route stays as it was; entering another zone replaces it.
local G = NS:RegisterModule("Guide")
local L, U = NS.L, NS.Utils

G.zone = nil     -- the zone being guided
G.route = {}     -- its missing areas in route order (first = next)
G.read = nil     -- the last Progress:Read of G.zone
G.skipped = {}   -- [criteriaID] = true: skipped during this visit
G.prefer = nil   -- criteriaID the player picked to go to next
G.test = false   -- /explorer test: every area, explored or not

local frame
local pending = false
local lastMissing = nil -- [criteriaID] = area, from the previous update (discoveries = what left it)
local announced = false
local warnedUnknown = false

local ZONE_EVENTS = { "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA", "ZONE_CHANGED", "ZONE_CHANGED_INDOORS" }
local PROGRESS_EVENTS = { "CRITERIA_UPDATE", "CRITERIA_EARNED", "ACHIEVEMENT_EARNED", "MAP_EXPLORATION_UPDATED" }

function NS:ZoneName(z)
    local info = C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(z.map)
    return (type(info) == "table" and U.Str(info.name)) or z.name
end

local function Chat(...)
    if NS.db.chat then NS:Print(...) end
end

local function RefreshWindow()
    if NS.Window and NS.Window.Refresh then NS.Window:Refresh() end
end

-- Yards from the player to an area of the guided zone (rounded), or nil.
function G:Distance(a)
    local px, py = U.PlayerPos(G.zone and G.zone.map)
    if not px then return nil end
    local yd = U.Yards(G.zone.map, px, py, a.x, a.y)
    return yd and math.floor(yd + 0.5) or nil
end

-- " (123 yd)" for chat, or "".
function G:DistanceText(a)
    local yd = G:Distance(a)
    return yd and string.format(L["DIST"], yd) or ""
end

local function Plan(z, missing)
    local w, h = U.MapSize(z.map)
    local px, py = U.PlayerPos(z.map)
    local start = px and { x = px, y = py } or nil
    if G.prefer then
        for i, a in ipairs(missing) do
            if a.criteria == G.prefer then
                local rest = {}
                for j, b in ipairs(missing) do if j ~= i then rest[#rest + 1] = b end end
                local route = NS.Route.Plan(a, rest, w, h)
                table.insert(route, 1, a)
                return route
            end
        end
        G.prefer = nil -- explored or gone
    end
    return NS.Route.Plan(start, missing, w, h)
end

function G:Update(reason)
    local z = G.zone
    if not z then return end
    if not NS.db.enabled and not G.test then
        NS.Navigator:Clear()
        G.route = {}
        RefreshWindow()
        return
    end
    local r = NS.Progress:Read(z)
    G.read = r

    local newly = {}
    if lastMissing and not G.test then
        local still = {}
        for _, a in ipairs(r.missing) do still[a.criteria] = true end
        for c, a in pairs(lastMissing) do
            if not still[c] then newly[#newly + 1] = a end
        end
        table.sort(newly, function(a, b) return a.criteria < b.criteria end)
    end
    lastMissing = {}
    for _, a in ipairs(r.missing) do lastMissing[a.criteria] = a end

    local missing = {}
    for _, a in ipairs(G.test and z.areas or r.missing) do
        if not G.skipped[a.criteria] then missing[#missing + 1] = a end
    end

    if #missing == 0 then
        NS.Navigator:Clear()
        G.route = {}
        if r.complete and #newly > 0 and not G.test then Chat(L["ZONE_DONE"], NS:ZoneName(z)) end
        RefreshWindow()
        return
    end

    -- Keep the planned order while riding (subzone changes, discoveries, skips): the arrow must not jump
    -- between targets as the player moves. A new plan only on entry, Re-route, a picked area or test mode.
    local keep = (reason == "move" or reason == "progress" or reason == "skip") and #G.route > 0
    if keep then
        local want = {}
        for _, a in ipairs(missing) do want[a.criteria] = true end
        local kept, n = {}, 0
        for _, a in ipairs(G.route) do
            if want[a.criteria] then
                kept[#kept + 1] = a
                n = n + 1
            end
        end
        keep = n == #missing
        if keep then G.route = kept end
    end
    if not keep then G.route = Plan(z, missing) end
    NS.Navigator:Show(z, G.route, r)
    local first = G.route[1]
    local name = NS.Progress:Name(first, r)
    if #newly > 0 then
        local names = {}
        for _, a in ipairs(newly) do names[#names + 1] = NS.Progress:Name(a, r) end
        Chat(L["DISCOVERED"], table.concat(names, ", "), #r.missing, name, G:DistanceText(first))
    elseif (reason == "enter" or reason == "enable") and not announced and not G.test then
        Chat(L["ZONE_LEFT"], NS:ZoneName(z), #r.missing, r.total, name, G:DistanceText(first))
    end
    if reason == "enter" or reason == "enable" then announced = true end
    if r.unknown > 0 and not warnedUnknown then
        warnedUnknown = true
        NS:Print(L["UNKNOWN_READ"])
    end
    RefreshWindow()
end

function G:Enter(z)
    G.zone, G.skipped, G.prefer, G.test = z, {}, nil, false
    lastMissing, announced = nil, false
    G:Update("enter")
end

function G:CheckZone()
    local z = NS:CurrentZone()
    if not z then return end
    if z ~= G.zone then
        G:Enter(z)
    else
        G:Update("move") -- a subzone change often is the discovery; the route also re-plans from here
    end
end

function G:Schedule()
    if pending then return end
    pending = true
    C_Timer.After(0.5, function()
        pending = false
        G:Update("progress")
    end)
end

function G:Skip()
    local first = G.route[1]
    if not first then NS:Print(L["SKIP_NONE"]) return end
    G.skipped[first.criteria] = true
    if G.prefer == first.criteria then G.prefer = nil end
    G:Update("skip")
    local nextArea = G.route[1]
    NS:Print(L["SKIPPED"], NS.Progress:Name(first, G.read),
        nextArea and NS.Progress:Name(nextArea, G.read) or "-", nextArea and G:DistanceText(nextArea) or "")
end

function G:OnRemovedByPlayer(c)
    G.skipped[c] = true
    G:Update("skip")
end

function G:Reroute()
    G.skipped, G.prefer = {}, nil
    G:Update("reroute")
end

function G:Prefer(c)
    G.skipped[c] = nil
    G.prefer = c
    G:Update("prefer")
end

function G:ToggleTest()
    if G.test then
        G.test = false
        G:Update("test")
        NS:Print(L["TEST_OFF"])
        return
    end
    local z = NS:CurrentZone()
    if not z then NS:Print(L["TEST_NO_ZONE"]) return end
    if z ~= G.zone then G:Enter(z) end
    G.test, G.skipped, G.prefer = true, {}, nil
    G:Update("test")
    NS:Print(L["TEST_ON"], #z.areas, NS:ZoneName(z))
end

function G:SetEnabled(on)
    NS.db.enabled = on and true or false
    if NS.db.enabled then
        announced = false
        G:CheckZone()
        G:Update("enable")
    else
        G.test = false
        G:Update("disable")
    end
end

local function OnOff(rest)
    rest = (rest or ""):lower()
    if rest == "on" then return true elseif rest == "off" then return false end
    return nil
end

function G:OnInitialize()
    NS:AddCommand("on", function() G:SetEnabled(true) NS:Print(L["GUIDE_SET"], L["ON"]) end)
    NS:AddCommand("off", function() G:SetEnabled(false) NS:Print(L["GUIDE_SET"], L["OFF"]) end)
    NS:AddCommand("skip", function() G:Skip() end)
    NS:AddCommand("route", function()
        G:Reroute()
        NS:Print(L["ROUTE_AGAIN"])
    end)
    NS:AddCommand("test", function() G:ToggleTest() end)
    NS:AddCommand("chat", function(rest)
        local v = OnOff(rest)
        if v == nil then v = not NS.db.chat end
        NS.db.chat = v
        NS:Print(L["CHAT_SET"], v and L["ON"] or L["OFF"])
        RefreshWindow()
    end)
    NS:AddCommand("status", function()
        local b = NS.Navigator:Backend()
        NS:Print(L["STATUS"], NS.version, NS.db.enabled and L["ON"] or L["OFF"], NS.db.chat and L["ON"] or L["OFF"],
            b == "tomtom" and L["BACKEND_TOMTOM"] or b == "blizzard" and L["BACKEND_BLIZZARD"] or L["BACKEND_NONE"],
            G.zone and NS:ZoneName(G.zone) or L["NO_ZONE"])
    end)
    NS:AddCommand("debug", function()
        local z = NS:CurrentZone() or G.zone
        if not z then NS:Print(L["NO_ZONE"]) return end
        local r = NS.Progress:Read(z)
        NS:Print(L["DEBUG_ZONE"], NS:ZoneName(z), z.map, z.ach, tostring(r.complete), r.total, r.byIndex, r.byID,
            r.unknown)
        local px, py = U.PlayerPos(z.map)
        NS:Print(L["DEBUG_POS"], tostring(z.map), px and string.format("%.3f, %.3f", px, py) or "-")
    end)
end

function G:OnEnable()
    frame = CreateFrame("Frame", "EXF_GuideFrame")
    for _, e in ipairs(ZONE_EVENTS) do frame:RegisterEvent(e) end
    for _, e in ipairs(PROGRESS_EVENTS) do frame:RegisterEvent(e) end
    frame:SetScript("OnEvent", function(_, event)
        if event == "PLAYER_ENTERING_WORLD" then
            G:CheckZone()
            C_Timer.After(2, function() G:CheckZone() end) -- the map isn't always known at the event itself
        elseif event == "ZONE_CHANGED_NEW_AREA" or event == "ZONE_CHANGED" or event == "ZONE_CHANGED_INDOORS" then
            G:CheckZone()
        else
            G:Schedule()
        end
    end)
    G:CheckZone()
end

function G:OnDisable()
    if frame then frame:UnregisterAllEvents() end
end
