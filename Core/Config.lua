local ADDON_NAME, NS = ...

-- ExplorerForeverDB is account-wide (settings only; progress comes from the game's achievements).
NS.DefaultConfig = {
    enabled = true,   -- guide on zone entry
    chat = true,      -- zone summary, discoveries, zone done
    autoReroute = true, -- switch to a clearly shorter route when the player is elsewhere (Guide:AutoCheck)
    showDone = false, -- the window also lists explored zones
    pos = nil,        -- { left, top } of the window after the player dragged it
    minimap = { angle = 175, hide = false }, -- button position (degrees, 0 = east) and visibility
}

local function CopyTable(src)
    if type(src) ~= "table" then return src end
    local copy = {}
    for k, v in pairs(src) do
        copy[k] = type(v) == "table" and CopyTable(v) or v
    end
    return copy
end
NS.CopyTable = CopyTable

-- Merge defaults recursively without overwriting existing user values
local function MergeDefaults(target, source)
    for k, v in pairs(source) do
        if target[k] == nil then
            target[k] = type(v) == "table" and CopyTable(v) or v
        elseif type(target[k]) == "table" and type(v) == "table" then
            MergeDefaults(target[k], v)
        end
    end
end

function NS:InitConfig()
    if type(ExplorerForeverDB) ~= "table" then
        ExplorerForeverDB = CopyTable(NS.DefaultConfig)
    else
        MergeDefaults(ExplorerForeverDB, NS.DefaultConfig)
    end
    NS.db = ExplorerForeverDB
end
