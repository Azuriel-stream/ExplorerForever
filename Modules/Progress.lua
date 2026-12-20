local ADDON_NAME, NS = ...

-- What's explored: the game's own Explore <zone> achievements (Forever's Legacy Challenges are achievements,
-- Blizzard_LegacySystem reads them with GetAchievementCriteriaInfo [docs]). Criteria IDs come with the data.
local P = NS:RegisterModule("Progress")
local U = NS.Utils

NS.zoneByMap = {}
NS.zoneByAch = {}

function P:OnInitialize()
    for _, z in ipairs(NS.Zones) do
        NS.zoneByMap[z.map] = z
        NS.zoneByAch[z.ach] = z
        z.byCriteria = {}
        for _, a in ipairs(z.areas) do
            -- Data rows are { criteriaID, x, y, name }; named fields for the rest of the addon.
            a.criteria, a.x, a.y, a.enName = a[1], a[2], a[3], a[4]
            a.zone = z
            z.byCriteria[a.criteria] = a
        end
    end
end

-- The Explore Azeroth zone the player is in, or nil (cities, instances, other continents). A sub-map (a cave,
-- a floor) counts as its zone: walk up the parents.
function NS:CurrentZone()
    if IsInInstance and IsInInstance() then return nil end
    if not (C_Map and C_Map.GetBestMapForUnit) then return nil end
    local ok, mapID = pcall(C_Map.GetBestMapForUnit, "player")
    return NS:ZoneOfMap(ok and U.Num(mapID) or nil)
end

-- The Explore Azeroth zone a map belongs to (itself or a parent), or nil.
function NS:ZoneOfMap(mapID)
    for _ = 1, 6 do
        if not mapID then return nil end
        if NS.zoneByMap[mapID] then return NS.zoneByMap[mapID] end
        local info = C_Map.GetMapInfo and C_Map.GetMapInfo(mapID)
        if type(info) ~= "table" then return nil end
        mapID = U.Num(info.parentMapID)
        if mapID == 0 then return nil end
    end
    return nil
end

local function AchievementDone(ach)
    if not GetAchievementInfo then return false end
    local ok, _, _, _, completed = pcall(GetAchievementInfo, ach)
    return ok and completed == true
end

-- [criteriaID] = completed, [criteriaID] = localized name; by criteria index (Blizzard's own call).
local function ReadByIndex(ach)
    local states, names = {}, {}
    if not (GetAchievementNumCriteria and GetAchievementCriteriaInfo) then return states, names end
    local ok, n = pcall(GetAchievementNumCriteria, ach)
    n = ok and U.Num(n) or 0
    for i = 1, n do
        local ok2, text, _, completed, _, _, _, _, _, _, criteriaID = pcall(GetAchievementCriteriaInfo, ach, i)
        criteriaID = ok2 and U.Num(criteriaID) or nil
        if criteriaID and not U.IsSecret(completed) then
            states[criteriaID] = completed and true or false
            names[criteriaID] = U.Str(text)
        end
    end
    return states, names
end

-- Fallback: the call the Wowhead guide's /run lines use. In the client (hidden C function), not in the docs.
local function ReadByID(ach, criteriaID)
    local fn = _G["GetAchievementCriteriaInfoByID"]
    if type(fn) ~= "function" then return nil end
    local ok, text, _, completed = pcall(fn, ach, criteriaID)
    if not ok or U.IsSecret(completed) or completed == nil then return nil end
    return completed and true or false, U.Str(text)
end

-- Zone progress: { complete =, total =, done =, missing = { area, ... } (data order), explored = { [criteria] = true },
-- names = { [criteria] = localized }, byIndex =, byID =, unknown = }. Unknown areas count as missing.
function P:Read(z)
    local r = { total = #z.areas, done = 0, missing = {}, explored = {}, names = {}, byIndex = 0, byID = 0, unknown = 0 }
    r.complete = AchievementDone(z.ach)
    local states, names = {}, {}
    if not r.complete then states, names = ReadByIndex(z.ach) end
    for _, a in ipairs(z.areas) do
        local c = a.criteria
        local done, name
        if r.complete then
            done = true
        elseif states[c] ~= nil then
            done, name = states[c], names[c]
            r.byIndex = r.byIndex + 1
        else
            done, name = ReadByID(z.ach, c)
            if done == nil then r.unknown = r.unknown + 1 else r.byID = r.byID + 1 end
        end
        r.names[c] = name
        if done then
            r.done = r.done + 1
            r.explored[c] = true
        else
            table.insert(r.missing, a)
        end
    end
    if not r.complete and r.done == r.total then r.complete = true end
    return r
end

-- The area's name in the client's language when the game gave one, else the data's English name.
function P:Name(a, r)
    return (r and r.names[a.criteria]) or a.enName
end

-- Explore Azeroth zones done / total.
function P:Overall()
    local done = 0
    for _, z in ipairs(NS.Zones) do
        if AchievementDone(z.ach) then done = done + 1 end
    end
    return done, #NS.Zones
end
