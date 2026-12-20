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
G.awaiting = false -- on a flight that lands who knows where: no route until the landing (Flight:Unknown)
G.fromLanding = nil -- name of the flight point the current route was planned from, while flying there

local frame, autoTicker
local pending = false
local plannedAt = -math.huge -- GetTime() of the last full plan (entry, Re-route, pick, test, auto re-route)

-- Auto re-route: every AUTO_EVERY seconds, plan afresh from the player and switch when that route saves at least
-- AUTO_MIN_YD of riding over the rest of the current one (measured from where the player stands), at most once per
-- AUTO_COOLDOWN. An absolute saving, not a share of the route: 320 yd saved is worth it on a 5800 yd route too
-- (in-game 2026-12-20, Darkshore: a 15% bar kept the far target). A plain "nearest area wins" would undo the planned
-- order (dead-end corners first) and zigzag.
G.AUTO_EVERY, G.AUTO_COOLDOWN, G.AUTO_MIN_YD = 2, 10, 30 -- 150 in round 2, 50 in round 3; lowered at the user's request
-- For /explorer debug: the last measured check { at, result, now, fresh, gain } and, if a later check was skipped,
-- why { at, result }.
G.lastAuto, G.autoSkip = nil, nil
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

-- Where a plan starts: on a flight that lands in z, the landing spot; else the player.
local function Start(z)
    local lx, ly, name = NS.Flight:LandingIn(z)
    if lx then return { x = lx, y = ly }, name end
    local px, py = U.PlayerPos(z.map)
    return px and { x = px, y = py } or nil, nil
end

-- Yards from the landing spot to an area, as " (N yd from there)", or "".
local function FromLandingText(z, a)
    local lx, ly = NS.Flight:LandingIn(z)
    local yd = lx and U.Yards(z.map, lx, ly, a.x, a.y)
    return yd and string.format(L["DIST_FROM"], math.floor(yd + 0.5)) or ""
end

local function Plan(z, missing)
    local w, h = U.MapSize(z.map)
    local start, landing = Start(z)
    G.fromLanding = landing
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
    if G.awaiting then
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
    if not keep then
        G.route = Plan(z, missing)
        plannedAt = GetTime()
    end
    NS.Navigator:Show(z, G.route, r)
    local first = G.route[1]
    local name = NS.Progress:Name(first, r)
    if #newly > 0 then
        local names = {}
        for _, a in ipairs(newly) do names[#names + 1] = NS.Progress:Name(a, r) end
        Chat(L["DISCOVERED"], table.concat(names, ", "), #r.missing, name, G:DistanceText(first))
    elseif (reason == "enter" or reason == "enable" or reason == "landed") and not announced and not G.test then
        if G.fromLanding then
            Chat(L["ZONE_LEFT_FLIGHT"], NS:ZoneName(z), #r.missing, r.total, G.fromLanding, name,
                FromLandingText(z, first))
        else
            Chat(L["ZONE_LEFT"], NS:ZoneName(z), #r.missing, r.total, name, G:DistanceText(first))
        end
    end
    if reason == "enter" or reason == "enable" or reason == "landed" then announced = true end
    if r.unknown > 0 and not warnedUnknown then
        warnedUnknown = true
        NS:Print(L["UNKNOWN_READ"])
    end
    RefreshWindow()
end

-- For /explorer debug: the nearest area of the route and what starting there would cost over the whole route
-- (yards, + = longer than the current order). nil when there's nothing to compare.
function G:NearestCost()
    local z = G.zone
    if not z or #G.route < 2 then return nil end
    local w, h = U.MapSize(z.map)
    local px, py = U.PlayerPos(z.map)
    if not px or (w == 1 and h == 1) then return nil end
    local here = { x = px, y = py }
    local best, bestD
    for _, a in ipairs(G.route) do
        local d = U.Yards(z.map, px, py, a.x, a.y)
        if d and (not bestD or d < bestD) then best, bestD = a, d end
    end
    if not best then return nil end
    if best == G.route[1] then return best, bestD, 0 end
    local rest = {}
    for _, a in ipairs(G.route) do if a ~= best then rest[#rest + 1] = a end end
    local alt = NS.Route.Plan(best, rest, w, h)
    table.insert(alt, 1, best)
    return best, bestD, NS.Route.Length(here, alt, w, h) - NS.Route.Length(here, G.route, w, h)
end

-- One auto re-route check. Returns true when the route changed. Every check is kept in G.lastAuto.
function G:AutoCheck()
    local function Done(result, now, fresh, gain)
        if now then
            G.lastAuto = { at = GetTime(), result = result, now = now, fresh = fresh, gain = gain }
            G.autoSkip = nil
        else
            G.autoSkip = { at = GetTime(), result = result }
        end
        return result == "switched"
    end
    local z = G.zone
    if not z then return false end -- nothing guided: keep the last record
    if not NS.db.autoReroute then return Done("off") end
    if not NS.db.enabled then return Done("guide off") end
    if G.test then return Done("test mode") end
    if G.prefer then return Done("picked area") end
    if #G.route < 2 then return Done("fewer than 2 areas") end
    if GetTime() - plannedAt < G.AUTO_COOLDOWN then return Done("cooldown") end
    if UnitOnTaxi and UnitOnTaxi("player") then return Done("flying") end
    if IsInInstance and IsInInstance() then return Done("instance") end
    local w, h = U.MapSize(z.map)
    if w == 1 and h == 1 then return Done("no map size") end -- no yards to compare
    local px, py = U.PlayerPos(z.map)
    if not px then return Done("no position") end
    local here = { x = px, y = py }
    local now = NS.Route.Length(here, G.route, w, h)
    local fresh = NS.Route.Plan(here, G.route, w, h)
    local freshLen = NS.Route.Length(here, fresh, w, h)
    local gain = now - freshLen
    if gain < G.AUTO_MIN_YD then return Done("kept", now, freshLen, gain) end
    local oldFirst = G.route[1]
    G.route, plannedAt = fresh, GetTime()
    NS.Navigator:Show(z, G.route, G.read)
    if fresh[1] ~= oldFirst then
        Chat(L["AUTO_REROUTED"], NS.Progress:Name(fresh[1], G.read), G:DistanceText(fresh[1]))
    end
    RefreshWindow()
    return Done("switched", now, freshLen, gain)
end

function G:SetAutoReroute(on)
    NS.db.autoReroute = on and true or false
end

function G:Enter(z)
    G.zone, G.skipped, G.prefer, G.test, G.awaiting = z, {}, nil, false, false
    lastMissing, announced = nil, false
    G:Update("enter")
end

function G:CheckZone()
    local z = NS:CurrentZone()
    if not z then return end
    if NS.Flight:Flying() and not NS.Flight:LandingIn(z) then
        -- In the air over a zone the flight doesn't land in (or no idea where it lands): stay quiet, keep the
        -- current route; the landing decides.
        if NS.Flight:Unknown() then G:Await() end
        return
    end
    if z ~= G.zone then
        G:Enter(z)
    else
        G:Update("move") -- a subzone change often is the discovery; the route also re-plans from here
    end
end

-- Flight path, landing spot unknown: no arrow until the landing (the old one would point who knows where).
function G:Await()
    if G.awaiting then return end
    G.awaiting = true
    G:Update("await")
end

function G:OnTakeOff()
    local F = NS.Flight
    if F:Unknown() then
        G:Await()
    elseif G.zone and F:LandingIn(G.zone) then
        -- A flight within the guided zone: plan from where it lands.
        local before = G.route[1]
        G:Update("flight")
        local first = G.route[1]
        if first and first ~= before then
            Chat(L["FLIGHT_PLANNED"], G.fromLanding, NS.Progress:Name(first, G.read), FromLandingText(G.zone, first))
        end
    end
    -- Else the flight lands in another zone: the current route stays until that zone comes up.
end

function G:OnEarlyLanding()
    G:Await()
end

-- Landed (where the flight was going or not): plan from where the player stands, no cooldown.
function G:OnLanded()
    local wasAwaiting = G.awaiting
    G.awaiting, G.fromLanding = false, nil
    local z = NS:CurrentZone()
    if z and z ~= G.zone then
        G:Enter(z) -- a zone we flew over quietly, or the one we waited for
        return
    end
    if not G.zone then return end
    if wasAwaiting and z == G.zone then announced = false end -- say where things stand, as on entry
    local before = G.route[1]
    G:Update("landed")
    local first = G.route[1]
    if not wasAwaiting and first and first ~= before then
        Chat(L["LANDED"], NS.Progress:Name(first, G.read), G:DistanceText(first))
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
    NS:AddCommand("auto", function(rest)
        local v = OnOff(rest)
        if v == nil then v = not NS.db.autoReroute end
        G:SetAutoReroute(v)
        NS:Print(L["AUTO_SET"], v and L["ON"] or L["OFF"])
        RefreshWindow()
    end)
    NS:AddCommand("chat", function(rest)
        local v = OnOff(rest)
        if v == nil then v = not NS.db.chat end
        NS.db.chat = v
        NS:Print(L["CHAT_SET"], v and L["ON"] or L["OFF"])
        RefreshWindow()
    end)
    NS:AddCommand("status", function()
        local b = NS.Navigator:Backend()
        NS:Print(L["STATUS"], NS.version, NS.db.enabled and L["ON"] or L["OFF"],
            NS.db.autoReroute and L["ON"] or L["OFF"], NS.db.chat and L["ON"] or L["OFF"],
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
        local a, skip = G.lastAuto, G.autoSkip
        if a then NS:Print(L["DEBUG_AUTO"], GetTime() - a.at, a.result, a.now, a.fresh, a.gain, G.AUTO_MIN_YD) end
        if skip then NS:Print(L["DEBUG_AUTO_SKIP"], GetTime() - skip.at, skip.result) end
        if not a and not skip then NS:Print(L["DEBUG_AUTO_NONE"]) end
        local fl = NS.Flight
        if fl:Flying() then
            local d = fl.dest
            if d and not fl.early then
                NS:Print(L["DEBUG_FLIGHT"], d.name, d.zone and NS:ZoneName(d.zone) or L["DEBUG_NOT_A_ZONE"], d.how)
            else
                NS:Print(L["DEBUG_FLIGHT_UNKNOWN"], fl.early and L["DEBUG_EARLY"] or L["DEBUG_NO_DEST"])
            end
        end
        local last = fl.last
        if last then
            NS:Print(L["DEBUG_FLIGHT_LAST"], GetTime() - last.at, last.name or "?", last.zone and NS:ZoneName(last.zone)
                or last.zone == false and L["DEBUG_NOT_A_ZONE"] or L["DEBUG_UNRESOLVED"], last.how or "-")
        end
        local near, nearD, cost = G:NearestCost()
        if near and near == G.route[1] then
            NS:Print(L["DEBUG_NEAREST_IS_NEXT"], NS.Progress:Name(near, G.read), nearD)
        elseif near then
            NS:Print(L["DEBUG_NEAREST"], NS.Progress:Name(near, G.read), nearD, cost)
        end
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
    autoTicker = C_Timer.NewTicker(G.AUTO_EVERY, function()
        NS.Flight:Check()
        G:AutoCheck()
    end)
end

function G:OnDisable()
    if frame then frame:UnregisterAllEvents() end
    if autoTicker then autoTicker:Cancel() autoTicker = nil end
end
