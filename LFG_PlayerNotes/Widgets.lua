-- LFG - Player Notes: small UI kit in the warm dark look of
-- "LFG - How It Should Be" (brown panels, gold borders and headings).

local _, ns = ...
local W = {}
ns.W = W

local WHITE = "Interface\\Buttons\\WHITE8x8"

W.C = {
    bg = { 0.075, 0.062, 0.050, 0.97 },
    panel = { 0.115, 0.095, 0.078, 1 },
    field = { 0.055, 0.045, 0.038, 1 },
    border = { 0.54, 0.42, 0.29, 1 },
    borderDim = { 0.33, 0.26, 0.19, 1 },
    gold = { 1, 0.82, 0 },
    heading = { 0.96, 0.73, 0.37 },
    text = { 0.94, 0.89, 0.80 },
    muted = { 0.72, 0.66, 0.58 },
    faint = { 0.52, 0.48, 0.42 },
    hover = { 1, 0.79, 0.51, 0.16 },
    selected = { 0.96, 0.73, 0.37, 0.22 },
    good = { 0.30, 0.62, 0.32, 1 },
    bad = { 0.70, 0.26, 0.22, 1 },
}
local C = W.C

function W.Backdrop(frame, bg, border)
    if not frame.SetBackdrop then Mixin(frame, BackdropTemplateMixin) end
    frame:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
    bg, border = bg or C.panel, border or C.border
    frame:SetBackdropColor(bg[1], bg[2], bg[3], bg[4] or 1)
    frame:SetBackdropBorderColor(border[1], border[2], border[3], border[4] or 1)
end

function W.Text(parent, font, text, color, size)
    local fs = parent:CreateFontString(nil, "ARTWORK", font or "GameFontHighlightSmall")
    if size then
        local file, _, flags = fs:GetFont()
        if file then fs:SetFont(file, size, flags) end
    end
    fs:SetJustifyH("LEFT")
    fs:SetWordWrap(false)
    if text then fs:SetText(text) end
    color = color or C.text
    fs:SetTextColor(color[1], color[2], color[3])
    return fs
end

local function SetTooltip(frame, title, text)
    frame.tipTitle, frame.tipText = title, text
end
W.SetTooltip = SetTooltip

local function ShowTip(self)
    if not self.tipTitle then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(self.tipTitle, 1, 1, 1)
    if self.tipText then GameTooltip:AddLine(self.tipText, C.muted[1], C.muted[2], C.muted[3], true) end
    GameTooltip:Show()
end
local function HideTip(self)
    if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
end

-- Flat text button.
function W.Button(parent, text, width, height, onClick)
    local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
    b:SetSize(width or 80, height or 22)
    W.Backdrop(b, { 0.19, 0.155, 0.125, 1 }, C.border)
    b.label = W.Text(b, "GameFontNormalSmall", text, C.gold)
    b.label:SetPoint("CENTER")
    b.label:SetJustifyH("CENTER")
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetPoint("TOPLEFT", 1, -1)
    hl:SetPoint("BOTTOMRIGHT", -1, 1)
    hl:SetColorTexture(C.hover[1], C.hover[2], C.hover[3], 0.22)
    b:SetScript("OnClick", function(self, button) if onClick then onClick(self, button) end end)
    b:SetScript("OnEnter", ShowTip)
    b:SetScript("OnLeave", HideTip)
    b:SetScript("OnEnable", function(self) self.label:SetTextColor(C.gold[1], C.gold[2], C.gold[3]) end)
    b:SetScript("OnDisable", function(self) self.label:SetTextColor(C.faint[1], C.faint[2], C.faint[3]) end)
    function b:SetText(t) self.label:SetText(t) end
    return b
end

-- Square icon button that can be "selected" (gold frame, full colour) or not
-- (dim frame, faded icon). icon = file path, or { atlas = "name" }.
function W.IconButton(parent, size, icon, onClick)
    local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
    b:SetSize(size, size)
    W.Backdrop(b, C.field, C.borderDim)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetPoint("TOPLEFT", 3, -3)
    b.icon:SetPoint("BOTTOMRIGHT", -3, 3)
    if type(icon) == "table" and icon.atlas then
        b.icon:SetAtlas(icon.atlas, false)
    else
        b.icon:SetTexture(icon)
    end
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(C.hover[1], C.hover[2], C.hover[3], 0.25)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:SetScript("OnClick", function(self, button) if onClick then onClick(self, button) end end)
    b:SetScript("OnEnter", ShowTip)
    b:SetScript("OnLeave", HideTip)
    function b:SetSelected(on, color)
        self.selected = on and true or false
        local border = on and (color or C.heading) or C.borderDim
        self:SetBackdropBorderColor(border[1], border[2], border[3], 1)
        local bg = on and { 0.24, 0.18, 0.11, 1 } or C.field
        self:SetBackdropColor(bg[1], bg[2], bg[3], 1)
        self.icon:SetAlpha(on and 1 or 0.4)
        if self.icon.SetDesaturated then self.icon:SetDesaturated(not on) end
    end
    b:SetSelected(false)
    return b
end

-- Toggle chip with a text label (tags).
function W.Chip(parent, text, good, onClick)
    local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
    b:SetHeight(20)
    W.Backdrop(b, C.field, C.borderDim)
    b.label = W.Text(b, "GameFontHighlightSmall", text, C.muted)
    b.label:SetPoint("CENTER")
    b.label:SetJustifyH("CENTER")
    b:SetWidth(math.max(60, math.ceil(b.label:GetUnboundedStringWidth() or 60) + 14))
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(C.hover[1], C.hover[2], C.hover[3], 0.2)
    b:SetScript("OnClick", function(self) if onClick then onClick(self) end end)
    function b:SetSelected(on)
        self.selected = on and true or false
        local tint = good and C.good or C.bad
        if on then
            self:SetBackdropColor(tint[1] * 0.55, tint[2] * 0.55, tint[3] * 0.55, 1)
            self:SetBackdropBorderColor(tint[1], tint[2], tint[3], 1)
            self.label:SetTextColor(1, 1, 1)
        else
            self:SetBackdropColor(C.field[1], C.field[2], C.field[3], 1)
            self:SetBackdropBorderColor(C.borderDim[1], C.borderDim[2], C.borderDim[3], 1)
            self.label:SetTextColor(C.muted[1], C.muted[2], C.muted[3])
        end
    end
    b:SetSelected(false)
    return b
end

-- Single-line or multi-line edit box with the field look.
function W.EditBox(parent, width, height, multiLine)
    local box = CreateFrame("EditBox", nil, parent, "BackdropTemplate")
    box:SetSize(width, height)
    W.Backdrop(box, C.field, C.borderDim)
    box:SetFontObject("ChatFontNormal")
    box:SetTextColor(C.text[1], C.text[2], C.text[3])
    box:SetAutoFocus(false)
    box:SetTextInsets(6, 6, multiLine and 5 or 0, multiLine and 5 or 0)
    if multiLine then
        box:SetMultiLine(true)
        box:SetMaxLetters(400)
    else
        box:SetMaxLetters(80)
    end
    box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    box:SetScript("OnEditFocusGained", function(self) self:SetBackdropBorderColor(C.heading[1], C.heading[2], C.heading[3], 1) end)
    box:SetScript("OnEditFocusLost", function(self) self:SetBackdropBorderColor(C.borderDim[1], C.borderDim[2], C.borderDim[3], 1) end)
    -- Grey hint text while empty.
    box.hint = W.Text(box, "GameFontDisableSmall", "", C.faint)
    box.hint:SetPoint("TOPLEFT", 7, multiLine and -6 or 0)
    if not multiLine then box.hint:SetPoint("BOTTOMLEFT", 7, 0) end
    local function UpdateHint(self) self.hint:SetShown((self:GetText() or "") == "" and not self:HasFocus()) end
    box:HookScript("OnTextChanged", UpdateHint)
    box:HookScript("OnEditFocusGained", UpdateHint)
    box:HookScript("OnEditFocusLost", UpdateHint)
    function box:SetHint(text) self.hint:SetText(text); UpdateHint(self) end
    return box
end

-- Small check box with a label on its right. onClick(self, newValue).
function W.Check(parent, text, onClick)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(16, 16)
    local box = CreateFrame("Frame", nil, b, "BackdropTemplate")
    box:SetAllPoints()
    W.Backdrop(box, C.field, C.border)
    local check = b:CreateTexture(nil, "OVERLAY")
    check:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
    check:SetPoint("TOPLEFT", -3, 3)
    check:SetPoint("BOTTOMRIGHT", 3, -3)
    b.label = W.Text(b, "GameFontHighlightSmall", text, C.muted)
    b.label:SetPoint("LEFT", b, "RIGHT", 6, 0)
    function b:SetChecked(on) self.checked = on and true or false; check:SetShown(self.checked) end
    b:SetScript("OnClick", function(self) onClick(self, not self.checked) end)
    b:SetScript("OnEnter", ShowTip)
    b:SetScript("OnLeave", HideTip)
    b:SetChecked(false)
    return b
end

-- Movable dark window with a title and a close button; closes with Escape.
function W.Window(name, width, height, title)
    local f = CreateFrame("Frame", name, UIParent, "BackdropTemplate")
    f:SetSize(width, height)
    f:SetPoint("CENTER")
    f:SetFrameStrata("HIGH")
    f:SetToplevel(true)
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    W.Backdrop(f, C.bg, C.border)
    f.title = W.Text(f, "GameFontNormal", title, C.heading)
    f.title:SetPoint("TOPLEFT", 12, -10)
    -- Version tag after the title, so everyone sees which version they run
    -- (other windows also name the add-on).
    local tag = "v" .. (ns.VERSION or "?")
    if title ~= ns.TITLE then tag = ns.TITLE .. " " .. tag end
    f.version = W.Text(f, "GameFontDisableSmall", tag, C.faint)
    f.version:SetPoint("LEFT", f.title, "RIGHT", 8, 0)
    local close = CreateFrame("Button", nil, f)
    close:SetSize(20, 20)
    close:SetPoint("TOPRIGHT", -6, -6)
    close.label = W.Text(close, "GameFontNormal", "×", C.muted, 18)
    close.label:SetPoint("CENTER", 0, 1)
    close:SetScript("OnEnter", function(self) self.label:SetTextColor(1, 1, 1) end)
    close:SetScript("OnLeave", function(self) self.label:SetTextColor(C.muted[1], C.muted[2], C.muted[3]) end)
    close:SetScript("OnClick", function() f:Hide() end)
    f.close = close
    local rule = f:CreateTexture(nil, "ARTWORK")
    rule:SetPoint("TOPLEFT", 1, -32)
    rule:SetPoint("TOPRIGHT", -1, -32)
    rule:SetHeight(1)
    rule:SetColorTexture(C.border[1], C.border[2], C.border[3], 0.5)
    if name and UISpecialFrames then tinsert(UISpecialFrames, name) end
    f:Hide()
    return f
end

-- Thin vertical scroll bar (core Slider, no template).
function W.ScrollBar(parent, onChange)
    local s = CreateFrame("Slider", nil, parent, "BackdropTemplate")
    s:SetOrientation("VERTICAL")
    s:SetWidth(8)
    W.Backdrop(s, C.field, C.borderDim)
    local thumb = s:CreateTexture(nil, "OVERLAY")
    thumb:SetColorTexture(C.border[1], C.border[2], C.border[3], 1)
    thumb:SetSize(6, 30)
    s:SetThumbTexture(thumb)
    s:SetMinMaxValues(0, 0)
    s:SetValueStep(1)
    s:SetObeyStepOnDrag(true)
    s:SetValue(0)
    s:SetScript("OnValueChanged", function(_, value) if onChange then onChange(math.floor(value + 0.5)) end end)
    return s
end

-- Context menu (Blizzard_Menu). build(root) adds the entries.
function W.Menu(owner, build)
    if MenuUtil and MenuUtil.CreateContextMenu then
        MenuUtil.CreateContextMenu(owner, function(_, root) build(root) end)
        return true
    end
    return false
end
