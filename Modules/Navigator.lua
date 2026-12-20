local ADDON_NAME, NS = ...

-- Puts the route on screen. With TomTom: a waypoint per missing area (pins on the map and minimap), the arrow on
-- the next one. Without TomTom: the game's own map pin (user waypoint, super-tracked) on the next area only.
-- Our TomTom waypoints are not saved (persistent = false) and never clear by distance (cleardistance = 0): an
-- area leaves the route when the game marks it explored, not when the player passes its centre point.
local N = NS:RegisterModule("Navigator")
local P = NS.Progress

local active = {}    -- [criteriaID] = TomTom uid
local removing = false
local arrowFor = nil -- criteriaID we last put the arrow on
local pin = nil      -- { map, x, y } of the map pin we set

local function TT()
    local t = _G["TomTom"]
    if type(t) == "table" and type(t.AddWaypoint) == "function" and type(t.RemoveWaypoint) == "function" then
        return t
    end
    return nil
end

function N:Backend()
    if TT() then return "tomtom" end
    if C_Map and C_Map.SetUserWaypoint and UiMapPoint and UiMapPoint.CreateFromCoordinates then return "blizzard" end
    return nil
end

function N:OnEnable()
    local tt = TT()
    if tt and tt.RegisterCallback then
        -- The player removed one of our waypoints (right-click on the arrow or a pin): skip that area for now.
        pcall(tt.RegisterCallback, N, "WaypointRemoved", function(_, uid)
            if removing then return end
            for c, u in pairs(active) do
                if u == uid then
                    active[c] = nil
                    if arrowFor == c then arrowFor = nil end
                    if NS.Guide then NS.Guide:OnRemovedByPlayer(c) end
                    return
                end
            end
        end)
    end
end

local function RemoveTomTom(c)
    local tt, uid = TT(), active[c]
    active[c] = nil
    if arrowFor == c then arrowFor = nil end
    if tt and uid then
        removing = true
        pcall(tt.RemoveWaypoint, tt, uid)
        removing = false
    end
end

local function ClearPin()
    if not pin then return end
    local own = pin
    pin = nil
    if not (C_Map and C_Map.HasUserWaypoint and C_Map.HasUserWaypoint()) then return end
    -- Only clear the pin if it's still ours (the player may have placed their own since).
    local p = C_Map.GetUserWaypoint and C_Map.GetUserWaypoint()
    local pos = p and p.position
    if p and p.uiMapID == own.map and pos and math.abs((pos.x or 0) - own.x) < 0.0005
        and math.abs((pos.y or 0) - own.y) < 0.0005 then
        pcall(C_Map.ClearUserWaypoint)
    end
end

local function SetPin(z, a)
    if pin and pin.map == z.map and pin.x == a.x and pin.y == a.y then return end
    ClearPin()
    if C_Map.CanSetUserWaypointOnMap and not C_Map.CanSetUserWaypointOnMap(z.map) then return end
    local ok = pcall(C_Map.SetUserWaypoint, UiMapPoint.CreateFromCoordinates(z.map, a.x, a.y))
    if not ok then return end
    pin = { map = z.map, x = a.x, y = a.y }
    if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then
        pcall(C_SuperTrack.SetSuperTrackedUserWaypoint, true)
    end
end

local function ArrowDistance(tt)
    local arrow = tt.profile and tt.profile.arrow
    return (arrow and type(arrow.arrival) == "number") and arrow.arrival or 15
end

-- route: areas in order (first = next); r: the Progress:Read result (for localized names).
function N:Show(z, route, r)
    local tt = TT()
    if tt then
        ClearPin()
        local want = {}
        for _, a in ipairs(route) do want[a.criteria] = true end
        for c in pairs(active) do
            if not want[c] then RemoveTomTom(c) end
        end
        for _, a in ipairs(route) do
            if not active[a.criteria] then
                local ok, uid = pcall(tt.AddWaypoint, tt, z.map, a.x, a.y, {
                    title = P:Name(a, r), from = ADDON_NAME, persistent = false, minimap = true, world = true,
                    crazy = false, silent = true, cleardistance = 0,
                })
                if ok and type(uid) == "table" then active[a.criteria] = uid end
            end
        end
        local first = route[1]
        local uid = first and active[first.criteria]
        local empty = tt.IsCrazyArrowEmpty and tt:IsCrazyArrowEmpty()
        if uid and tt.SetCrazyArrow and (arrowFor ~= first.criteria or empty) then
            pcall(tt.SetCrazyArrow, tt, uid, ArrowDistance(tt), P:Name(first, r))
            arrowFor = first.criteria
        end
    elseif N:Backend() == "blizzard" and route[1] then
        SetPin(z, route[1])
    end
end

function N:Clear()
    for c in pairs(active) do RemoveTomTom(c) end
    arrowFor = nil
    ClearPin()
end

-- Tests / debug
function N:Active() return active end
function N:Pin() return pin end
