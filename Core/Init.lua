local ADDON_NAME, NS = ...

_G["ExplorerForever"] = NS

NS.name = ADDON_NAME
NS.version = "0.2.0"
NS.modules = {}
NS.moduleOrder = {}
NS.isInitialized = false

local eventFrame = CreateFrame("Frame", "EXF_EventFrame")

-- Security Action Interceptor: records blocked/forbidden actions for /explorer debug.
local securityFrame = CreateFrame("Frame", "EXF_SecurityFrame")
pcall(securityFrame.RegisterEvent, securityFrame, "ADDON_ACTION_BLOCKED")
pcall(securityFrame.RegisterEvent, securityFrame, "ADDON_ACTION_FORBIDDEN")
securityFrame:SetScript("OnEvent", function(_, event, addonName, functionName)
    if addonName ~= ADDON_NAME then return end
    local stack = (debugstack and debugstack(2, 8, 8)) or "No stack available"
    if ExplorerForeverDB then
        ExplorerForeverDB._lastBlockedEvent = event
        ExplorerForeverDB._lastBlockedFunction = functionName
        ExplorerForeverDB._lastBlockedStack = stack
    end
end)

function NS:Print(msg, ...)
    if select("#", ...) > 0 then
        msg = string.format(msg, ...)
    end
    print("|cff59C3C3[Explorer]|r " .. tostring(msg))
end

-- Module Registration (initialized in registration order)
function NS:RegisterModule(name)
    local module = { name = name }
    NS.modules[name] = module
    NS[name] = module
    table.insert(NS.moduleOrder, name)
    return module
end

local function CallModules(method)
    for _, name in ipairs(NS.moduleOrder) do
        local mod = NS.modules[name]
        if type(mod[method]) == "function" then
            local ok, err = pcall(mod[method], mod)
            if not ok then
                NS:Print("|cffFF4444Error in %s:%s:|r %s", name, method, tostring(err))
            end
        end
    end
end

-- Slash commands: modules add handlers with NS:AddCommand(word, fn(rest))
NS.commands = {}
function NS:AddCommand(word, fn)
    NS.commands[word] = fn
end

local function OnSlash(msg)
    msg = strtrim(msg or "")
    local word, rest = msg:match("^(%S*)%s*(.-)$")
    word = (word or ""):lower()
    local L = NS.L
    if word == "help" or (word == "" and not NS.commands[""]) then
        NS:Print(L["HELP"])
    elseif word == "debug" and NS.commands.debug then
        local db = NS.db
        if db and db._lastBlockedEvent then
            NS:Print(L["DEBUG_LAST"], tostring(db._lastBlockedEvent), tostring(db._lastBlockedFunction))
            print(tostring(db._lastBlockedStack))
        else
            NS:Print(L["DEBUG_NONE"])
        end
        NS.commands.debug(rest)
    elseif NS.commands[word] then
        NS.commands[word](rest)
    else
        NS:Print(L["UNKNOWN_COMMAND"])
    end
end

SLASH_EXPLORERFOREVER1 = "/explorer"
SLASH_EXPLORERFOREVER2 = "/exf"
SlashCmdList["EXPLORERFOREVER"] = OnSlash

local function OnEvent(_, event, arg1)
    if event == "ADDON_LOADED" and arg1 == ADDON_NAME then
        if not NS.isInitialized then
            NS.isInitialized = true
            NS:InitConfig()
            CallModules("OnInitialize")
        end
        eventFrame:UnregisterEvent("ADDON_LOADED")
    elseif event == "PLAYER_LOGIN" then
        eventFrame:UnregisterEvent("PLAYER_LOGIN")
        CallModules("OnEnable")
        NS:Print(NS.L["ADDON_LOADED"], NS.version)
    end
end

eventFrame:RegisterEvent("ADDON_LOADED")
eventFrame:RegisterEvent("PLAYER_LOGIN")
eventFrame:SetScript("OnEvent", OnEvent)
