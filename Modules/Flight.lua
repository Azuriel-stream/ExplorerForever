local ADDON_NAME, NS = ...

-- Flight paths (v0.3.0). Picking a flight (TakeTaxiNode) tells us where it ends; Guide uses that guess only while
-- the player is in the air: the zone the flight lands in gets its route planned from the landing spot, the zones on
-- the way stay quiet. Landing always re-plans from where the player stands, wherever that is (an early landing, a
-- different flight point, a /reload mid-flight), so the guess can be wrong without lasting harm.
local F = NS:RegisterModule("Flight")
local U = NS.Utils

-- The picked flight's end: { name, zone = z (an Explore zone) or false (somewhere else), x, y (on z.map),
-- how = "node" | "position" } or nil (unknown: nothing picked, the lookup failed, or early landing asked for).
F.dest = nil
F.early = false   -- early landing asked for during this flight
F.last = nil      -- for /explorer debug: the last pick { at, slot, name, zone, how } (zone nil = not resolved)

F.TAKE_WAIT = 15  -- seconds a picked flight may take to start before the pick is forgotten

local frame
local onTaxi = false -- the last UnitOnTaxi we acted on
local takenAt = nil  -- GetTime() of the pick, until the flight starts
local nodes = nil    -- C_TaxiMap.GetAllTaxiNodes snapshot from TAXIMAP_OPENED { map, list }

function F:Flying()
    return UnitOnTaxi ~= nil and UnitOnTaxi("player") == true
end

local function TaxiNodes()
    local map = GetTaxiMapID and U.Num(GetTaxiMapID())
    if not (map and C_TaxiMap and C_TaxiMap.GetAllTaxiNodes) then return nil end
    local ok, list = pcall(C_TaxiMap.GetAllTaxiNodes, map)
    if ok and type(list) == "table" and #list > 0 then return { map = map, list = list } end
    return nil
end

local function InMap(x, y)
    return x and y and x >= 0 and x <= 1 and y >= 0 and y <= 1
end

local function XY(pos)
    if type(pos) ~= "table" then return nil end
    local x, y
    if pos.GetXY then x, y = pos:GetXY() else x, y = pos.x, pos.y end
    return U.Num(x), U.Num(y)
end

-- The node's place on an Explore zone map by its nodeID: GetTaxiNodesForMap(zone) lists the zone's flight points
-- with positions on the zone map [docs].
local function ByNodeID(nodeID)
    if not (nodeID and C_TaxiMap and C_TaxiMap.GetTaxiNodesForMap) then return nil end
    for _, z in ipairs(NS.Zones) do
        local ok, list = pcall(C_TaxiMap.GetTaxiNodesForMap, z.map)
        if ok and type(list) == "table" then
            for _, n in ipairs(list) do
                if n.nodeID == nodeID then
                    local x, y = XY(n.position)
                    if InMap(x, y) then return z, x, y end
                end
            end
        end
    end
    return nil
end

-- Else from the node's position on the flight map: the map under that point, then world coordinates → zone map.
-- Returns false for a point outside every Explore zone (a city), nil when the client can't say.
local function ByPosition(map, pos)
    if not (C_Map and C_Map.GetMapInfoAtPosition and C_Map.GetWorldPosFromMapPos and C_Map.GetMapPosFromWorldPos) then
        return nil
    end
    local px, py = XY(pos)
    if not px then return nil end
    local ok, info = pcall(C_Map.GetMapInfoAtPosition, map, px, py)
    local under = ok and type(info) == "table" and U.Num(info.mapID) or nil
    if not under then return nil end
    local z = NS:ZoneOfMap(under)
    if not z then return false end
    local ok2, continent, world = pcall(C_Map.GetWorldPosFromMapPos, map, pos)
    if not ok2 or not continent or not world then return nil end
    local ok3, _, zpos = pcall(C_Map.GetMapPosFromWorldPos, continent, world, z.map)
    local x, y = XY(ok3 and zpos or nil)
    if not InMap(x, y) then return nil end
    return z, x, y
end

-- A flight was picked at slot `slot` of the open flight map.
function F:OnTake(slot)
    F.dest, F.early, takenAt = nil, false, GetTime()
    F.last = { at = GetTime(), slot = slot }
    local snap = TaxiNodes() or nodes
    local node
    for _, n in ipairs(snap and snap.list or {}) do
        if n.slotIndex == slot then node = n break end
    end
    local name = node and U.Str(node.name) or (TaxiNodeName and U.Str(TaxiNodeName(slot))) or "?"
    F.last.name = name
    if not node then return end
    local z, x, y = ByNodeID(U.Num(node.nodeID))
    local how = "node"
    if not z then
        z, x, y = ByPosition(snap.map, node.position)
        how = "position"
    end
    if z == nil then return end -- unknown: the route waits for the landing
    F.dest = { name = name, zone = z, x = x, y = y, how = how }
    F.last.zone, F.last.how = z, how
end

-- Where the flight lands when that's in zone z: x, y, name. nil otherwise (no flight, another zone, unknown).
function F:LandingIn(z)
    local d = F.dest
    if not (d and d.zone and z and d.zone == z and not F.early and F:Flying()) then return nil end
    return d.x, d.y, d.name
end

-- On a flight with no idea where it lands (nothing picked, lookup failed, early landing asked for, /reload).
function F:Unknown()
    return F:Flying() and (F.early or not F.dest)
end

-- Takeoff / landing / a pick that never flew. From the Guide's ticker and the control events.
function F:Check()
    local on = F:Flying()
    if on and not onTaxi then
        onTaxi, takenAt = true, nil
        if NS.Guide then NS.Guide:OnTakeOff() end
    elseif not on and onTaxi then
        onTaxi = false
        F.dest, F.early = nil, false
        if NS.Guide then NS.Guide:OnLanded() end
    elseif not on and takenAt and GetTime() - takenAt > F.TAKE_WAIT then
        takenAt, F.dest = nil, nil -- the flight never started
    end
end

function F:OnEarly()
    if not F:Flying() then return end
    F.early, F.dest = true, nil
    if NS.Guide then NS.Guide:OnEarlyLanding() end
end

function F:OnEnable()
    if type(TakeTaxiNode) == "function" then
        hooksecurefunc("TakeTaxiNode", function(slot) F:OnTake(slot) end)
    end
    if type(TaxiRequestEarlyLanding) == "function" then
        hooksecurefunc("TaxiRequestEarlyLanding", function() F:OnEarly() end)
    end
    frame = CreateFrame("Frame", "EXF_FlightFrame")
    frame:RegisterEvent("TAXIMAP_OPENED")
    frame:RegisterEvent("PLAYER_CONTROL_LOST")
    frame:RegisterEvent("PLAYER_CONTROL_GAINED")
    frame:SetScript("OnEvent", function(_, event)
        if event == "TAXIMAP_OPENED" then
            nodes = TaxiNodes()
        else
            F:Check()
            C_Timer.After(0.5, function() F:Check() end) -- UnitOnTaxi can lag the event
        end
    end)
end

function F:OnDisable()
    if frame then frame:UnregisterAllEvents() end
end
