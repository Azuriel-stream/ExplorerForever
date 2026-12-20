local ADDON_NAME, NS = ...

NS.L = setmetatable({}, {
    __index = function(_, key)
        -- Fallback to the raw key if translation is missing
        return key
    end
})

local currentLocale = GetLocale and GetLocale() or "enUS"

function NS:NewLocale(locale)
    if locale == "enUS" or locale == currentLocale then
        return NS.L
    end
    return nil
end
