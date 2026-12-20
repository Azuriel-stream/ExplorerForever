local ADDON_NAME, NS = ...

-- Window kit, copied from CourierForever/UI/Kit.lua (Bulwark's look, same author): dark panels, thin gold
-- lines, gold-trimmed buttons, square checks, thin scroll bar. Built from plain textures; nothing taken from
-- other addons. Only the parts Explorer uses (Courier's edit boxes and dropdowns are left out).
local Kit = {}
NS.Kit = Kit

Kit.MEDIA = "Interface\\AddOns\\" .. ADDON_NAME .. "\\Media\\"

-- Colours {r, g, b, a}: Bulwark's palette. Gold matches the icon rim (#d9aa3c), the banner the icon tile.
Kit.C = {
    bg          = { 0.045, 0.050, 0.060, 0.97 },
    panel       = { 0.070, 0.078, 0.090, 1 },
    card        = { 0.095, 0.102, 0.115, 1 },
    cardBorder  = { 1, 1, 1, 0.08 },
    line        = { 1, 1, 1, 0.07 },
    gold        = { 0.85, 0.67, 0.24, 1 },
    goldDim     = { 0.85, 0.67, 0.24, 0.40 },
    goldText    = { 1.00, 0.82, 0.38, 1 },
    text        = { 0.92, 0.92, 0.93, 1 },
    muted       = { 0.58, 0.60, 0.63, 1 },
    bannerTop   = { 0.17, 0.23, 0.29, 1 },
    bannerBot   = { 0.03, 0.035, 0.045, 1 },
    hover       = { 1, 1, 1, 0.05 },
    selected    = { 0.85, 0.67, 0.24, 0.12 },
    button      = { 0.12, 0.11, 0.09, 1 },
    buttonHover = { 0.20, 0.17, 0.10, 1 },
    red         = { 1.00, 0.33, 0.33, 1 },
    redBg       = { 0.85, 0.10, 0.10, 0.16 },
    green       = { 0.25, 0.85, 0.45, 1 },
}
local C = Kit.C

local function Snap(tex)
    if tex.SetSnapToPixelGrid then
        tex:SetSnapToPixelGrid(false)
        tex:SetTexelSnappingBias(0)
    end
end

function Kit.Fill(frame, c, layer, sub)
    local t = frame:CreateTexture(nil, layer or "BACKGROUND", nil, sub or 0)
    t:SetAllPoints()
    t:SetColorTexture(c[1], c[2], c[3], c[4] or 1)
    return t
end

-- VERTICAL: c1 = bottom, c2 = top; HORIZONTAL: c1 = left, c2 = right.
function Kit.Gradient(tex, orientation, c1, c2)
    tex:SetColorTexture(1, 1, 1, 1)
    return pcall(tex.SetGradient, tex, orientation,
        CreateColor(c1[1], c1[2], c1[3], c1[4] or 1), CreateColor(c2[1], c2[2], c2[3], c2[4] or 1))
end

-- 1 px border made of four textures.
function Kit.Border(frame, c, layer)
    local edges = {}
    local function Edge(p1, p2, horizontal)
        local t = frame:CreateTexture(nil, layer or "BORDER")
        t:SetColorTexture(c[1], c[2], c[3], c[4] or 1)
        t:SetPoint(p1)
        t:SetPoint(p2)
        if horizontal then t:SetHeight(1) else t:SetWidth(1) end
        Snap(t)
        edges[#edges + 1] = t
    end
    Edge("TOPLEFT", "TOPRIGHT", true)
    Edge("BOTTOMLEFT", "BOTTOMRIGHT", true)
    Edge("TOPLEFT", "BOTTOMLEFT", false)
    Edge("TOPRIGHT", "BOTTOMRIGHT", false)
    return edges
end

function Kit.SetBorderColor(edges, c)
    for _, t in ipairs(edges) do t:SetColorTexture(c[1], c[2], c[3], c[4] or 1) end
end

function Kit.HLine(parent, y, c, inset)
    c, inset = c or C.line, inset or 0
    local t = parent:CreateTexture(nil, "ARTWORK")
    t:SetColorTexture(c[1], c[2], c[3], c[4] or 1)
    t:SetPoint("TOPLEFT", parent, "TOPLEFT", inset, y)
    t:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -inset, y)
    t:SetHeight(1)
    Snap(t)
    return t
end

-- Gold line that fades out at both ends.
function Kit.FadeLine(parent, y, c)
    c = c or C.gold
    local clear, solid = { c[1], c[2], c[3], 0 }, { c[1], c[2], c[3], c[4] or 1 }
    local left = parent:CreateTexture(nil, "ARTWORK")
    left:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, y)
    left:SetPoint("TOPRIGHT", parent, "TOP", 0, y)
    left:SetHeight(1)
    Kit.Gradient(left, "HORIZONTAL", clear, solid)
    local right = parent:CreateTexture(nil, "ARTWORK")
    right:SetPoint("TOPLEFT", parent, "TOP", 0, y)
    right:SetPoint("TOPRIGHT", parent, "TOPRIGHT", 0, y)
    right:SetHeight(1)
    Kit.Gradient(right, "HORIZONTAL", solid, clear)
    Snap(left); Snap(right)
end

-- The game's own font file, so other client locales keep their glyphs.
local function FontFile()
    local file = GameFontNormal and GameFontNormal.GetFont and GameFontNormal:GetFont()
    return type(file) == "string" and file or "Fonts\\FRIZQT__.TTF"
end
Kit.FontFile = FontFile

function Kit.Text(parent, size, c, flags, layer)
    local fs = parent:CreateFontString(nil, layer or "OVERLAY")
    fs:SetFont(FontFile(), size or 12, flags or "")
    c = c or C.text
    fs:SetTextColor(c[1], c[2], c[3], c[4] or 1)
    fs:SetJustifyH("LEFT")
    fs:SetShadowOffset(1, -1)
    fs:SetShadowColor(0, 0, 0, 0.8)
    return fs
end

function Kit.SetTextColor(fs, c)
    fs:SetTextColor(c[1], c[2], c[3], c[4] or 1)
end

function Kit.Tooltip(frame, title, body)
    frame:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(title, 1, 1, 1)
        if body then GameTooltip:AddLine(body, nil, nil, nil, true) end
        GameTooltip:Show()
    end)
    frame:HookScript("OnLeave", function() GameTooltip:Hide() end)
end

-- Gold-trimmed text button. onClick(button, mouseButton). b:SetActive(enabled) greys it out.
function Kit.Button(parent, text, width, onClick, name)
    local b = CreateFrame("Button", name, parent)
    b:SetSize(width or 120, 24)
    b.bg = Kit.Fill(b, C.button)
    b.edges = Kit.Border(b, C.goldDim)
    b.label = Kit.Text(b, 12, C.goldText)
    b.label:SetPoint("CENTER")
    b.label:SetText(text)
    b:SetScript("OnEnter", function(self)
        if not self:IsEnabled() then return end
        self.bg:SetColorTexture(unpack(C.buttonHover))
        Kit.SetBorderColor(self.edges, C.gold)
    end)
    b:SetScript("OnLeave", function(self)
        self.bg:SetColorTexture(unpack(C.button))
        Kit.SetBorderColor(self.edges, C.goldDim)
    end)
    b:SetScript("OnMouseDown", function(self)
        if self:IsEnabled() then self.label:SetPoint("CENTER", 1, -1) end
    end)
    b:SetScript("OnMouseUp", function(self) self.label:SetPoint("CENTER") end)
    b:SetScript("OnClick", function(self, button)
        if onClick then onClick(self, button) end
    end)
    function b:SetActive(enabled)
        self:SetEnabled(enabled)
        Kit.SetTextColor(self.label, enabled and C.goldText or C.muted)
        if not enabled then
            self.bg:SetColorTexture(unpack(C.button))
            Kit.SetBorderColor(self.edges, C.goldDim)
        end
    end
    function b:SetLabel(t) self.label:SetText(t) end
    function b:GetLabel() return self.label:GetText() end
    return b
end

-- Square checkbox in the kit's style. onClick(checked) after the box flipped.
function Kit.Check(parent, name, onClick)
    local b = CreateFrame("Button", name, parent)
    b:SetSize(16, 16)
    Kit.Fill(b, C.card)
    b.edges = Kit.Border(b, C.goldDim)
    b.mark = b:CreateTexture(nil, "ARTWORK")
    b.mark:SetPoint("TOPLEFT", 3, -3)
    b.mark:SetPoint("BOTTOMRIGHT", -3, 3)
    b.mark:SetColorTexture(C.gold[1], C.gold[2], C.gold[3], 1)
    b.mark:Hide()
    b.checked = false
    function b:SetChecked(on)
        self.checked = on and true or false
        self.mark:SetShown(self.checked)
    end
    function b:GetChecked() return self.checked end
    b:SetScript("OnEnter", function(self) Kit.SetBorderColor(self.edges, C.gold) end)
    b:SetScript("OnLeave", function(self) Kit.SetBorderColor(self.edges, C.goldDim) end)
    b:SetScript("OnClick", function(self)
        self:SetChecked(not self.checked)
        if onClick then onClick(self.checked) end
    end)
    return b
end

local function CursorY(frame)
    local _, y = GetCursorPosition()
    if type(y) ~= "number" then return nil end
    return y / frame:GetEffectiveScale()
end

-- Thin scroll bar: drag the thumb, or click the track to page up/down. The caller sets its height and position.
-- model: Total() entries, Shown() rows visible, Offset() first entry shown (0-based), SetOffset(n) (clamps itself).
-- sb:Update() sizes the thumb and shows the bar only when there is more than fits. Thumb: name .. "Thumb".
function Kit.ScrollBar(parent, name, model)
    local sb = CreateFrame("Button", name, parent)
    sb:SetWidth(8)
    Kit.Fill(sb, C.line)
    local thumb = CreateFrame("Button", name and (name:gsub("Bar$", "") .. "Thumb"), sb)
    thumb:SetWidth(8)
    thumb.tex = thumb:CreateTexture(nil, "ARTWORK")
    thumb.tex:SetPoint("TOPLEFT", 1, 0)
    thumb.tex:SetPoint("BOTTOMRIGHT", -1, 0)
    thumb.tex:SetColorTexture(C.goldDim[1], C.goldDim[2], C.goldDim[3], C.goldDim[4])
    thumb:SetScript("OnEnter", function(self) self.tex:SetColorTexture(C.gold[1], C.gold[2], C.gold[3], 1) end)
    thumb:SetScript("OnLeave", function(self)
        self.tex:SetColorTexture(C.goldDim[1], C.goldDim[2], C.goldDim[3], C.goldDim[4])
    end)
    local function DragUpdate(self)
        local y = CursorY(self)
        if not y or not self.drag then return end
        local range = sb:GetHeight() - self:GetHeight()
        if range <= 0 then return end
        model.SetOffset(self.drag.offset + (self.drag.y - y) * (model.Total() - model.Shown()) / range)
    end
    thumb:SetScript("OnMouseDown", function(self, button)
        if button ~= "LeftButton" then return end
        local y = CursorY(self)
        if not y then return end
        self.drag = { y = y, offset = model.Offset() }
        self:SetScript("OnUpdate", DragUpdate)
    end)
    local function StopDrag(self)
        self.drag = nil
        self:SetScript("OnUpdate", nil)
    end
    thumb:SetScript("OnMouseUp", StopDrag)
    thumb:SetScript("OnHide", StopDrag)
    sb:SetScript("OnMouseDown", function(self)
        local y, top = CursorY(self), thumb:GetTop()
        if not y or not top then return end
        local page = math.max(1, model.Shown() - 1)
        model.SetOffset(model.Offset() + (y > top and -page or page))
    end)
    sb.thumb = thumb
    function sb:Update()
        local total, shown = model.Total(), model.Shown()
        if total <= shown then
            self:Hide()
            return
        end
        local track = self:GetHeight()
        local h = math.max(20, track * shown / total)
        local y = (track - h) * model.Offset() / (total - shown)
        thumb:SetHeight(h)
        thumb:ClearAllPoints()
        thumb:SetPoint("TOP", self, "TOP", 0, -y)
        self:Show()
    end
    return sb
end
