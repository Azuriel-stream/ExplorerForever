local ADDON_NAME, NS = ...

local Utils = {}
NS.Utils = Utils

function Utils.IsSecret(val)
    if val == nil then return false end
    if issecretvalue then
        local ok, secret = pcall(issecretvalue, val)
        if ok then return secret == true end
    end
    -- Fallback: secrets refuse comparison and concatenation.
    if not pcall(function() return val == "" end) then return true end
    if not pcall(function() return val .. "" end) then return true end
    return false
end

-- A plain (non-secret) number, else nil.
function Utils.Num(v)
    if type(v) == "number" and not Utils.IsSecret(v) then return v end
    return nil
end

-- A plain non-empty string, else nil.
function Utils.Str(v)
    if type(v) == "string" and not Utils.IsSecret(v) and v ~= "" then return v end
    return nil
end

-- The player's position on a map (0-1), or nil (instances, or the map doesn't hold the player).
function Utils.PlayerPos(mapID)
    if not (C_Map and C_Map.GetPlayerMapPosition and mapID) then return nil end
    local ok, pos = pcall(C_Map.GetPlayerMapPosition, mapID, "player")
    if not ok or type(pos) ~= "table" or not pos.GetXY then return nil end
    local x, y = pos:GetXY()
    x, y = Utils.Num(x), Utils.Num(y)
    if not x or not y or (x == 0 and y == 0) then return nil end
    return x, y
end

-- Yards per map unit (width, height); 1, 1 if the client doesn't say (distances are then only relative).
local sizeCache = {}
function Utils.MapSize(mapID)
    local s = sizeCache[mapID]
    if s then return s[1], s[2] end
    local w, h
    if C_Map and C_Map.GetMapWorldSize then
        local ok, a, b = pcall(C_Map.GetMapWorldSize, mapID)
        if ok then w, h = Utils.Num(a), Utils.Num(b) end
    end
    if not w or not h or w <= 0 or h <= 0 then
        return 1, 1
    end
    sizeCache[mapID] = { w, h }
    return w, h
end

-- Yards between two points on a map, or nil when the map has no size.
function Utils.Yards(mapID, x1, y1, x2, y2)
    local w, h = Utils.MapSize(mapID)
    if w == 1 and h == 1 then return nil end
    local dx, dy = (x2 - x1) * w, (y2 - y1) * h
    return math.sqrt(dx * dx + dy * dy)
end
