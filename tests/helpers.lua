-- Fake world for ExplorerForever wowsim tests (require("helpers")): the player's map and position, the Explore
-- achievements' criteria (from the addon's own data), TomTom, and the game's user waypoint (map pin).
local H = {}

H.ALTERAC, H.ARATHI, H.HILLSBRAD = 1416, 1417, 1424
H.CITY, H.CAVE = 9001, 9002 -- a map that isn't a zone (parent 0), and a sub-map of Alterac

local function NS(s) return s.env.ExplorerForever end

-- opts: map, x, y (player), done = { [criteriaID] = true }, achDone = { [ach] = true }, tomtom = false (none),
--       noIndex = true (criteria by index give no criteriaID: the by-ID fallback), noByID = true.
function H.Install(s, opts)
    opts = opts or {}
    local env = s.env
    local w = { map = opts.map or H.ALTERAC, x = opts.x or 0.5, y = opts.y or 0.5, done = opts.done or {},
                achDone = opts.achDone or {}, instance = false, pin = nil, pins = 0 }
    s.world = w
    local parents = { [H.CAVE] = H.ALTERAC, [H.CITY] = 0 }

    local function ZoneOf(m)
        while m and m ~= 0 do
            if NS(s) and NS(s).zoneByMap[m] then return m end
            m = parents[m]
        end
        return nil
    end
    env.IsInInstance = function() return w.instance end
    env.C_Map = {
        GetBestMapForUnit = function() return w.map end,
        GetMapInfo = function(m) return { mapID = m, name = "Map " .. m, parentMapID = parents[m] or 1415 } end,
        GetPlayerMapPosition = function(m)
            if ZoneOf(w.map) ~= m then return nil end
            return { GetXY = function() return w.x, w.y end }
        end,
        GetMapWorldSize = function() return 3000, 2000 end,
        CanSetUserWaypointOnMap = function() return true end,
        SetUserWaypoint = function(p) w.pin = p w.pins = w.pins + 1 return true end,
        ClearUserWaypoint = function() w.pin = nil end,
        HasUserWaypoint = function() return w.pin ~= nil end,
        GetUserWaypoint = function() return w.pin end,
    }
    env.UiMapPoint = {
        CreateFromCoordinates = function(m, x, y) return { uiMapID = m, position = { x = x, y = y } } end,
    }
    env.C_SuperTrack = { SetSuperTrackedUserWaypoint = function(on) w.superTracked = on end }

    local function AreasOf(ach)
        local z = NS(s).zoneByAch[ach]
        return z and z.areas or {}
    end
    env.GetAchievementInfo = function(ach)
        return ach, "Explore", 10, w.achDone[ach] == true
    end
    env.GetAchievementNumCriteria = function(ach) return #AreasOf(ach) end
    env.GetAchievementCriteriaInfo = function(ach, i)
        local a = AreasOf(ach)[i]
        if not a then return nil end
        local id = (not opts.noIndex) and a.criteria or nil
        return "Loc " .. a.enName, 43, w.done[a.criteria] == true, 0, 1, "", 0, 0, "", id
    end
    if not opts.noByID then
        env.GetAchievementCriteriaInfoByID = function(ach, c)
            for _, a in ipairs(AreasOf(ach)) do
                if a.criteria == c then return "ByID " .. a.enName, 43, w.done[c] == true end
            end
        end
    end

    if opts.tomtom ~= false then
        local tt = { waypoints = {}, count = 0, arrow = nil, profile = { arrow = { arrival = 15 } }, callbacks = {} }
        function tt:AddWaypoint(m, x, y, o)
            local uid = { m, x, y, title = o.title, opts = o }
            self.waypoints[uid] = true
            self.count = self.count + 1
            return uid
        end
        function tt:RemoveWaypoint(uid)
            if not self.waypoints[uid] then return end
            self.waypoints[uid] = nil
            self.count = self.count - 1
            if self.arrow == uid then self.arrow = nil end
            for _, fn in pairs(self.callbacks) do fn("WaypointRemoved", uid) end
        end
        function tt:SetCrazyArrow(uid) self.arrow = uid end
        function tt:IsCrazyArrowEmpty() return self.arrow == nil end
        function tt.RegisterCallback(owner, event, fn)
            if event == "WaypointRemoved" then tt.callbacks[owner] = fn end
        end
        env.TomTom = tt
        s.tomtom = tt
    end
end

-- TomTom waypoint titles (sorted) and the arrow's title.
function H.Titles(s)
    local list = {}
    for uid in pairs(s.tomtom.waypoints) do list[#list + 1] = uid.title end
    table.sort(list)
    return list
end

function H.ArrowTitle(s)
    return s.tomtom.arrow and s.tomtom.arrow.title
end

-- Mark an area explored (by criteria ID) and let the debounced update run.
function H.Discover(s, criteria)
    s.world.done[criteria] = true
    s:Fire("CRITERIA_UPDATE")
    s:Advance(1)
end

-- Criteria ID of an area of a zone by its English name.
function H.Criteria(s, map, name)
    for _, a in ipairs(NS(s).zoneByMap[map].areas) do
        if a.enName == name then return a.criteria end
    end
    error("no area " .. name)
end

function H.Enter(s, map, x, y)
    s.world.map = map
    if x then s.world.x, s.world.y = x, y end
    s:Fire("ZONE_CHANGED_NEW_AREA")
end

function H.Printed(s, pattern)
    for _, line in ipairs(s.output) do
        if tostring(line):find(pattern) then return line end
    end
    return nil
end

return H
