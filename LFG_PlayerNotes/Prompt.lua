-- LFG - Player Notes: "Rate your group" window.
--
--   Rate your group                                         ×
--   Stratholme · 42 min
--   ---------------------------------------------------------
--   Grimbold Axe     [T][H][D]   [x][o][v][*]   [Tags] [Note]
--   ...
--   [v] Ask after dungeons                              [Done]
--
-- Every click is saved at once; clicking the selected rating or role again
-- clears it. "Note" opens the player in the list window.

local _, ns = ...
local W = ns.W
local C = W.C

local P = {}
ns.Prompt = P

local ROW_HEIGHT = 30
local MAX_ROWS = 8
local WIDTH = 540
local NAME_WIDTH = 150

local frame, rows, scroll
local group, offset = nil, 0

local function Members() return group and group.members or {} end

local function UpdateRow(row)
    local member = row.member
    if not member then row:Hide(); return end
    local p = ns.db.players[member.key]
    row.name:SetText("|c" .. ns.ClassHex((p and p.class) or member.class) .. ns.Escape(member.name) .. "|r")
    for _, button in ipairs(row.roles) do
        button:SetSelected(p ~= nil and p.role == button.value)
    end
    for _, button in ipairs(row.ratings) do
        local look = ns.RATINGS[button.value]
        button:SetSelected(p ~= nil and p.rating == button.value, look.color)
    end
    local tagCount = 0
    for _ in pairs(p and p.tags or {}) do tagCount = tagCount + 1 end
    row.tagsButton:SetText(tagCount > 0 and ("Tags (" .. tagCount .. ")") or "Tags")
    row.noteButton:SetText(p and p.note and "Note *" or "Note")
    W.SetTooltip(row.noteButton, "Note", p and p.note or "Open this player in the list to write a note.")
    row:Show()
end

local function Refresh()
    if not frame or not frame:IsShown() then return end
    local members = Members()
    local maxOffset = math.max(0, #members - MAX_ROWS)
    offset = math.min(math.max(0, offset), maxOffset)
    for i, row in ipairs(rows) do
        row.member = members[i + offset]
        UpdateRow(row)
    end
    local visible = math.min(#members, MAX_ROWS)
    scroll:SetShown(#members > MAX_ROWS)
    scroll:SetMinMaxValues(0, maxOffset)
    frame:SetHeight(84 + visible * ROW_HEIGHT + 44)
    frame.autoCheck:SetChecked(ns.Setting("autoPrompt"))
end

local function OpenTags(owner, member)
    W.Menu(owner, function(root)
        root:CreateTitle(member.name)
        for _, tag in ipairs(ns.TAGS) do
            local label = (tag.good and "|cff8fd98f" or "|cffff8073") .. tag.label .. "|r"
            root:CreateCheckbox(label,
                function() local p = ns.db.players[member.key]; return p ~= nil and p.tags[tag.key] == true end,
                function() local p = ns.db.players[member.key]; ns.SetTag(member.name, tag.key, not (p and p.tags[tag.key])) end)
        end
    end)
end

local function MakeRow(index)
    local row = CreateFrame("Frame", nil, frame)
    row:SetHeight(ROW_HEIGHT)
    row:SetPoint("TOPLEFT", 10, -76 - (index - 1) * ROW_HEIGHT)
    row:SetPoint("TOPRIGHT", -20, -76 - (index - 1) * ROW_HEIGHT)
    local stripe = row:CreateTexture(nil, "BACKGROUND")
    stripe:SetAllPoints()
    stripe:SetColorTexture(1, 0.85, 0.6, index % 2 == 0 and 0.035 or 0)
    row.name = W.Text(row, "GameFontHighlight", "")
    row.name:SetPoint("LEFT", 6, 0)
    row.name:SetWidth(NAME_WIDTH)

    row.roles = {}
    local x = NAME_WIDTH + 12
    for i, role in ipairs(ns.ROLES) do
        local b = W.IconButton(row, 22, { atlas = role.atlas }, function(self)
            local m = row.member
            local p = m and ns.db.players[m.key]
            ns.SetRole(m.name, ns.Toggle(p and p.role, self.value))
        end)
        b.value = role.key
        b:SetPoint("LEFT", x + (i - 1) * 24, 0)
        W.SetTooltip(b, role.label)
        row.roles[i] = b
    end

    row.ratings = {}
    x = x + 3 * 24 + 14
    for value = 1, 4 do
        local look = ns.RATINGS[value]
        local b = W.IconButton(row, 24, look.icon, function(self)
            local m = row.member
            local p = m and ns.db.players[m.key]
            ns.SetRating(m.name, ns.Toggle(p and p.rating, self.value))
        end)
        b.value = value
        b:SetPoint("LEFT", x + (value - 1) * 27, 0)
        W.SetTooltip(b, "|cff" .. look.hex .. look.label .. "|r")
        row.ratings[value] = b
    end

    x = x + 4 * 27 + 12
    row.tagsButton = W.Button(row, "Tags", 64, 20, function(self) if row.member then OpenTags(self, row.member) end end)
    row.tagsButton:SetPoint("LEFT", x, 0)
    W.SetTooltip(row.tagsButton, "Tags", "Ninja looter, left early, knows tactics ...")
    row.noteButton = W.Button(row, "Note", 56, 20, function()
        if row.member and ns.List then ns.List:Open(row.member.name, true, true) end
    end)
    row.noteButton:SetPoint("LEFT", row.tagsButton, "RIGHT", 4, 0)
    row:EnableMouseWheel(true)
    row:SetScript("OnMouseWheel", function(_, delta) scroll:SetValue(offset - delta) end)
    return row
end

local function MakeCheck(parent, text, onClick)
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
    return b
end

local function Build()
    frame = W.Window("LFGPlayerNotesPrompt", WIDTH, 200, "Rate your group")
    frame:SetPoint("CENTER", 0, 120)
    frame.subtitle = W.Text(frame, "GameFontHighlightSmall", "", C.muted)
    frame.subtitle:SetPoint("TOPLEFT", 12, -42)
    local hint = W.Text(frame, "GameFontDisableSmall", "Role · Rating (click again to clear) · Tags · Note", C.faint)
    hint:SetPoint("TOPLEFT", 12, -58)

    rows = {}
    for i = 1, MAX_ROWS do rows[i] = MakeRow(i) end
    scroll = W.ScrollBar(frame, function(value) offset = value; Refresh() end)
    scroll:SetPoint("TOPRIGHT", -8, -78)
    scroll:SetPoint("BOTTOMRIGHT", -8, 48)

    frame.autoCheck = MakeCheck(frame, "Ask after dungeons", function(self, value)
        ns.SetSetting("autoPrompt", value)
        self:SetChecked(value)
    end)
    frame.autoCheck:SetPoint("BOTTOMLEFT", 14, 16)
    W.SetTooltip(frame.autoCheck, "Ask after dungeons",
        "Open this window after a dungeon. /lfgnotes rate opens it any time.")
    frame.autoCheck:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(self.tipTitle, 1, 1, 1)
        GameTooltip:AddLine(self.tipText, C.muted[1], C.muted[2], C.muted[3], true)
        GameTooltip:Show()
    end)
    frame.autoCheck:SetScript("OnLeave", function() GameTooltip:Hide() end)

    local done = W.Button(frame, "Done", 90, 22, function() frame:Hide() end)
    done:SetPoint("BOTTOMRIGHT", -14, 12)
    local list = W.Button(frame, "Player list", 90, 22, function() if ns.List then ns.List:Open() end end)
    list:SetPoint("RIGHT", done, "LEFT", -6, 0)

    ns.Listen(function(what) if what == "player" or what == "settings" then Refresh() end end)
end

function P:Open(newGroup)
    if not newGroup or not newGroup.members or #newGroup.members == 0 then return end
    if not frame then Build() end
    group, offset = newGroup, 0
    local parts = {}
    if group.title then parts[#parts + 1] = ns.Escape(group.title) end
    if group.minutes and group.minutes > 0 then parts[#parts + 1] = group.minutes .. " min" end
    if #parts == 0 then parts[1] = "Group from " .. ns.DateText(group.t) end
    frame.subtitle:SetText(table.concat(parts, " · ") .. "  ·  " .. #group.members .. " "
        .. ns.Plural(#group.members, "player"))
    frame:Show()
    scroll:SetValue(0)
    Refresh()
end

function P:IsShown() return frame ~= nil and frame:IsShown() end
