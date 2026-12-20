local ADDON_NAME, NS = ...

-- Minimap button (as Courier's and Bulwark's): drag along the minimap edge, click opens/closes the window.
-- The tooltip says where the guide stands: the guided zone, areas left, the next area and its distance.
local Mini = NS:RegisterModule("MinimapButton")
local L, Kit = NS.L, NS.Kit
local button

local atan2 = math.atan2

local function Shape()
    local fn = rawget(_G, "GetMinimapShape")   -- defined by minimap addons, not by Blizzard
    if type(fn) == "function" then
        local ok, shape = pcall(fn)
        if ok and type(shape) == "string" then return shape end
    end
    return "ROUND"
end

local function Place()
    local angle = math.rad(NS.db.minimap.angle or 175)
    local x, y = math.cos(angle), math.sin(angle)
    local w = (Minimap:GetWidth() or 140) / 2
    local h = (Minimap:GetHeight() or 140) / 2
    if Shape() == "SQUARE" then
        local m = math.max(math.abs(x), math.abs(y))
        x, y = x / m * (w + 4), y / m * (h + 4)
    else
        x, y = x * (w + 10), y * (h + 10)
    end
    button:ClearAllPoints()
    button:SetPoint("CENTER", Minimap, "CENTER", x, y)
end

local function ShowTooltip(self)
    if self.dragging then return end
    local G = NS.Guide
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:SetText(L["ADDON_TITLE"], 1, 0.82, 0.38)
    local done, total = NS.Progress:Overall()
    GameTooltip:AddLine(string.format(L["MINIMAP_TIP_OVERALL"], done, total), 0.6, 0.6, 0.6)
    local z = G.zone
    if z and G.read then
        GameTooltip:AddLine(" ")
        local r = G.read
        if r.complete then
            GameTooltip:AddDoubleLine(NS:ZoneName(z), L["DONE"], 1, 1, 1, 0.25, 0.85, 0.45)
        else
            GameTooltip:AddDoubleLine(NS:ZoneName(z), string.format(L["LEFT_N"], #r.missing), 1, 1, 1, 1, 0.82, 0.38)
        end
        local first = G.route[1]
        if first and NS.db.enabled then
            local d = G:Distance(first)
            GameTooltip:AddDoubleLine(string.format(L["MINIMAP_TIP_NEXT"], NS.Progress:Name(first, r)),
                d and string.format(L["YD"], d) or "", 1, 0.82, 0.38, 0.6, 0.6, 0.6)
        elseif not NS.db.enabled then
            GameTooltip:AddLine(L["MINIMAP_TIP_OFF"], 0.6, 0.6, 0.6)
        end
    end
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine(L["MINIMAP_TIP_LEFT"], 1, 1, 1)
    GameTooltip:AddLine(L["MINIMAP_TIP_DRAG"], 0.6, 0.6, 0.6)
    GameTooltip:Show()
end

local function Create()
    button = CreateFrame("Button", "ExplorerForever_MinimapButton", Minimap)
    button:SetSize(31, 31)
    button.dragging = false
    button:SetFrameStrata("MEDIUM")
    button:SetFrameLevel((Minimap:GetFrameLevel() or 0) + 8)
    button:RegisterForClicks("LeftButtonUp")
    button:RegisterForDrag("LeftButton")
    button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetSize(20, 20)
    icon:SetPoint("TOPLEFT", 6, -5)
    icon:SetTexture(Kit.MEDIA .. "minimap")
    local border = button:CreateTexture(nil, "OVERLAY")
    border:SetSize(53, 53)
    border:SetPoint("TOPLEFT")
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")

    button:SetScript("OnClick", function() NS.Window:Toggle() end)
    button:SetScript("OnEnter", ShowTooltip)
    button:SetScript("OnLeave", function() GameTooltip:Hide() end)
    button:SetScript("OnDragStart", function(self)
        self.dragging = true
        GameTooltip:Hide()
        self:SetScript("OnUpdate", function()
            local mx, my = Minimap:GetCenter()
            local scale = Minimap:GetEffectiveScale()
            local cx, cy = GetCursorPosition()
            if not (mx and my and scale and cx and cy) then return end
            NS.db.minimap.angle = math.deg(atan2(cy / scale - my, cx / scale - mx)) % 360
            Place()
        end)
    end)
    button:SetScript("OnDragStop", function(self)
        self:SetScript("OnUpdate", nil)
        self.dragging = false
    end)
    if Minimap.HookScript then Minimap:HookScript("OnSizeChanged", Place) end
    Place()
end

function Mini:SetEnabled(show)
    NS.db.minimap.hide = not show
    if show and not button and Minimap then Create() end
    if button then button:SetShown(show) end
end

function Mini:GetButton() return button end

function Mini:OnInitialize()
    NS:AddCommand("minimap", function(rest)
        rest = strtrim(rest or ""):lower()
        local show
        if rest == "on" then show = true elseif rest == "off" then show = false else show = NS.db.minimap.hide end
        Mini:SetEnabled(show)
        NS:Print(L["MINIMAP_SET"], show and L["ON"] or L["OFF"])
    end)
end

function Mini:OnEnable()
    if Minimap and not NS.db.minimap.hide then Create() end
end
