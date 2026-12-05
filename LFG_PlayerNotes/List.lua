-- LFG - Player Notes: the player list (/lfgnotes).
--
--   LFG - Player Notes                                              ×
--   [Search...........] [Filter: All] [Sort: Last seen] [+]  [Settings]
--   +--------------------------------------+ +------------------------+
--   | * Grimbold Axe    T  3x  Dec 02 ...  | | Grimbold Axe           |
--   | v Lyra Dawn       H  1x  today ...   | | Warrior · 60 · 3x      |
--   | ...                                  | | Rating [x][o][v][*]    |
--   |                                      | | Role   [T][H][D]       |
--   |                                      | | Tags   chips ...       |
--   |                                      | | Note   [............]  |
--   |                                      | | History ...            |
--   |                                      | | [Whisper][Invite][Friend][Delete]
--   +--------------------------------------+ +------------------------+
--   123 players · 40 rated

local _, ns = ...
local W = ns.W
local C = W.C

local L = {}
ns.List = L

local WIDTH, HEIGHT = 760, 604
local LIST_WIDTH = 410
local ROW_HEIGHT = 22
local VISIBLE_ROWS = 21

local FILTERS = {
    { key = "all", label = "All players" },
    { key = "rated", label = "Rated" },
    { key = "r4", label = "Great", rating = 4 },
    { key = "r3", label = "Good", rating = 3 },
    { key = "r2", label = "OK", rating = 2 },
    { key = "r1", label = "Avoid", rating = 1 },
    { key = "unrated", label = "Not rated" },
    { key = "guild", label = "Rated by guild" },
    { key = "met", label = "Played with me" },
}
local SORTS = {
    { key = "last", label = "Last seen" },
    { key = "name", label = "Name" },
    { key = "rating", label = "Rating" },
    { key = "count", label = "Times together" },
    { key = "gear", label = "Gear score" },
}

local frame, rows, scroll, detail
local entries = {}
local offset = 0
local selectedKey
local filterKey, sortKey, searchText = "all", "last", ""
local classFilter = {}  -- [CLASS] = true; empty = all classes

local CLASS_ORDER = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID",
    "DEATHKNIGHT", "MONK", "DEMONHUNTER", "EVOKER" }

-- Classes that occur in your list, in the usual order (unknown ones last).
local function ListClasses()
    local present = {}
    for _, p in pairs(ns.db.players) do
        if type(p.class) == "string" and p.class ~= "" then present[p.class] = (present[p.class] or 0) + 1 end
    end
    local list, seen = {}, {}
    for _, class in ipairs(CLASS_ORDER) do
        if present[class] then list[#list + 1] = class; seen[class] = true end
    end
    local rest = {}
    for class in pairs(present) do if not seen[class] then rest[#rest + 1] = class end end
    table.sort(rest)
    for _, class in ipairs(rest) do list[#list + 1] = class end
    return list, present
end

local function ClassFilterText()
    local chosen = {}
    for _, class in ipairs(CLASS_ORDER) do if classFilter[class] then chosen[#chosen + 1] = class end end
    for class in pairs(classFilter) do
        local known = false
        for _, c in ipairs(CLASS_ORDER) do if c == class then known = true end end
        if not known then chosen[#chosen + 1] = class end
    end
    if #chosen == 0 then return "Class: All" end
    if #chosen == 1 then return "Class: |c" .. ns.ClassHex(chosen[1]) .. (ns.ClassName(chosen[1]) or chosen[1]) .. "|r" end
    return "Class: " .. #chosen .. " selected"
end

local function Option(list, key)
    for _, item in ipairs(list) do if item.key == key then return item end end
    return list[1]
end

---------------------------------------------------------------------------
-- List data
---------------------------------------------------------------------------

local function Matches(p)
    if next(classFilter) and not (p.class and classFilter[p.class]) then return false end
    local filter = Option(FILTERS, filterKey)
    local rating = ns.Effective(p)
    if filter.rating and rating ~= filter.rating then return false end
    if filter.key == "rated" and not rating then return false end
    if filter.key == "unrated" and rating then return false end
    if filter.key == "guild" and #ns.GuildVotes(p) == 0 then return false end
    if filter.key == "met" and (p.count or 0) == 0 then return false end
    if searchText ~= "" then
        local hay = (p.name or ""):lower() .. "\n" .. (p.note or ""):lower()
        local last = ns.LastRun(p)
        if last and last.place then hay = hay .. "\n" .. last.place:lower() end
        if not hay:find(searchText, 1, true) then return false end
    end
    return true
end

local function Rebuild()
    wipe(entries)
    local rated = 0
    local total = 0
    for key, p in pairs(ns.db.players) do
        total = total + 1
        if p.rating then rated = rated + 1 end
        if Matches(p) then entries[#entries + 1] = { key = key, p = p } end
    end
    local sort = sortKey
    table.sort(entries, function(a, b)
        local pa, pb = a.p, b.p
        if sort == "name" then return a.key < b.key end
        if sort == "rating" then
            local ra, rb = ns.Effective(pa) or 0, ns.Effective(pb) or 0
            if ra ~= rb then return ra > rb end
        elseif sort == "count" then
            local ca, cb = pa.count or 0, pb.count or 0
            if ca ~= cb then return ca > cb end
        elseif sort == "gear" then
            local ga, gb = ns.GearInfo(pa), ns.GearInfo(pb)
            ga, gb = ga and ga.gs or 0, gb and gb.gs or 0
            if ga ~= gb then return ga > gb end
        end
        local la, lb = pa.last or 0, pb.last or 0
        if la ~= lb then return la > lb end
        return a.key < b.key
    end)
    frame.footer:SetText(("%d %s · %d rated%s   |cff857a6b%s|r"):format(total, ns.Plural(total, "player"), rated,
        (#entries ~= total) and (" · " .. #entries .. " shown") or "", ns.Sync and ns.Sync:Status() or ""))
end

---------------------------------------------------------------------------
-- Rows
---------------------------------------------------------------------------

local function UpdateRows()
    local maxOffset = math.max(0, #entries - VISIBLE_ROWS)
    offset = math.min(math.max(0, offset), maxOffset)
    scroll:SetMinMaxValues(0, maxOffset)
    scroll:SetShown(maxOffset > 0)
    for i, row in ipairs(rows) do
        local entry = entries[i + offset]
        row.entry = entry
        if entry then
            local p = entry.p
            local look, fromGuild = ns.Look(p)
            row.icon:SetTexture(look.icon)
            row.icon:SetAlpha(fromGuild and 0.6 or 1)
            row.name:SetText(ns.ColoredName(p))
            row.role:SetText(p.role and ns.RoleMarkup(p.role, 14) or "")
            row.count:SetText((p.count or 0) > 0 and (p.count .. "×") or "")
            local run = ns.LastRun(p)
            local when = run and ns.DateText(run.t) or ""
            local place = run and run.place and (" · " .. ns.Escape(run.place)) or ""
            row.last:SetText(when .. place)
            row.note:SetShown(p.note ~= nil)
            row.selected:SetShown(entry.key == selectedKey)
            row:Show()
        else
            row:Hide()
        end
    end
    frame.empty:SetShown(#entries == 0)
end

local function MakeRow(parent, index)
    local row = CreateFrame("Button", nil, parent)
    row:SetHeight(ROW_HEIGHT)
    row:SetPoint("TOPLEFT", 4, -24 - (index - 1) * ROW_HEIGHT)
    row:SetPoint("TOPRIGHT", -14, -24 - (index - 1) * ROW_HEIGHT)
    local stripe = row:CreateTexture(nil, "BACKGROUND")
    stripe:SetAllPoints()
    stripe:SetColorTexture(1, 0.85, 0.6, index % 2 == 0 and 0.03 or 0)
    row.selected = row:CreateTexture(nil, "BACKGROUND", nil, 1)
    row.selected:SetAllPoints()
    row.selected:SetColorTexture(C.selected[1], C.selected[2], C.selected[3], C.selected[4])
    row.selected:Hide()
    local hl = row:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(C.hover[1], C.hover[2], C.hover[3], C.hover[4])
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(14, 14)
    row.icon:SetPoint("LEFT", 4, 0)
    row.name = W.Text(row, "GameFontHighlightSmall", "")
    row.name:SetPoint("LEFT", 24, 0)
    row.name:SetWidth(132)
    row.note = row:CreateTexture(nil, "ARTWORK")
    row.note:SetSize(12, 12)
    row.note:SetPoint("LEFT", 158, 0)
    row.note:SetTexture("Interface\\FriendsFrame\\UI-FriendsFrame-Note")
    row.note:SetVertexColor(1, 0.82, 0)
    row.role = W.Text(row, "GameFontHighlightSmall", "")
    row.role:SetPoint("LEFT", 174, 0)
    row.role:SetWidth(18)
    row.count = W.Text(row, "GameFontHighlightSmall", "", C.muted)
    row.count:SetPoint("LEFT", 196, 0)
    row.count:SetWidth(28)
    row.last = W.Text(row, "GameFontHighlightSmall", "", C.muted)
    row.last:SetPoint("LEFT", 226, 0)
    row.last:SetPoint("RIGHT", -4, 0)
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    row:SetScript("OnClick", function(self, button)
        if not self.entry then return end
        L:Select(self.entry.key)
        if button == "RightButton" then L:OpenActions(self, self.entry.p) end
    end)
    row:SetScript("OnEnter", function(self)
        if not self.entry then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(ns.ColoredName(self.entry.p))
        ns.AddTooltipLines(GameTooltip, self.entry.p, false)
        GameTooltip:Show()
    end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    row:EnableMouseWheel(true)
    row:SetScript("OnMouseWheel", function(_, delta) scroll:SetValue(offset - delta * 3) end)
    return row
end

---------------------------------------------------------------------------
-- Actions
---------------------------------------------------------------------------

local function Whisper(p)
    if ChatFrame_SendTell then
        ChatFrame_SendTell(p.name)
    elseif ChatFrameUtil and ChatFrameUtil.SendTell then
        ChatFrameUtil.SendTell(p.name)
    end
end

local function Invite(p)
    local invite = (C_PartyInfo and C_PartyInfo.InviteUnit) or InviteUnit
    if invite then invite(p.name) end
end

local function AddFriend(p)
    if C_FriendList and C_FriendList.AddFriend then
        local note = ns.RATINGS[p.rating] and ("LFG: " .. ns.RATINGS[p.rating].label) or nil
        C_FriendList.AddFriend(p.name, note)
    elseif AddFriend then
        _G.AddFriend(p.name)
    end
end

StaticPopupDialogs.LFG_PLAYER_NOTES_DELETE = {
    text = "Forget %s?\nRating, note and group history are removed.",
    button1 = YES or "Yes",
    button2 = NO or "No",
    OnAccept = function(_, name) ns.Delete(name) end,
    timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
}

StaticPopupDialogs.LFG_PLAYER_NOTES_ADD = {
    text = "Add a player (\"First Last\"):",
    button1 = ADD or "Add",
    button2 = CANCEL or "Cancel",
    hasEditBox = true,
    maxLetters = 60,
    OnAccept = function(self)
        local box = self.editBox or self.EditBox or (self.GetEditBox and self:GetEditBox())
        local name = box and box:GetText()
        if name and name:find("%S") then L:Open(name, true, true) end
    end,
    EditBoxOnEnterPressed = function(self)
        local parent = self:GetParent()
        local name = self:GetText()
        if name and name:find("%S") then L:Open(name, true, true) end
        parent:Hide()
    end,
    EditBoxOnEscapePressed = function(self) self:GetParent():Hide() end,
    timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
}

function L:OpenActions(owner, p)
    W.Menu(owner, function(root)
        root:CreateTitle(p.name)
        root:CreateButton(WHISPER or "Whisper", function() Whisper(p) end)
        root:CreateButton(INVITE or "Invite", function() Invite(p) end)
        root:CreateButton(ADD_FRIEND or "Add Friend", function() AddFriend(p) end)
        local rate = root:CreateButton("Rating")
        for value = 4, 1, -1 do
            local look = ns.RATINGS[value]
            rate:CreateRadio("|cff" .. look.hex .. look.label .. "|r",
                function() return p.rating == value end,
                function() ns.SetRating(p.name, ns.Toggle(p.rating, value)) end)
        end
        root:CreateButton(DELETE or "Delete", function()
            StaticPopup_Show("LFG_PLAYER_NOTES_DELETE", p.name, nil, p.name)
        end)
    end)
end

---------------------------------------------------------------------------
-- Detail panel
---------------------------------------------------------------------------

local function UpdateDetail()
    local p = selectedKey and ns.db.players[selectedKey]
    detail.content:SetShown(p ~= nil)
    detail.placeholder:SetShown(p == nil)
    if not p then return end
    detail.name:SetText(ns.ColoredName(p))
    local info = {}
    if p.class then info[#info + 1] = ns.ClassName(p.class) end
    if p.level then info[#info + 1] = "Level " .. p.level end
    info[#info + 1] = (p.count or 0) .. "× together"
    if p.first then info[#info + 1] = "since " .. ns.DateText(p.first) end
    local gear = ns.GearInfo(p)
    if gear then
        info[#info + 1] = "GS " .. ns.GearShort(gear, false) .. " |cff8f8578(" .. ns.DateText(gear.t)
            .. (gear.source and (", " .. ns.Escape(gear.source)) or "") .. ")|r"
    end
    detail.info:SetText(table.concat(info, " · "))
    for value, button in ipairs(detail.ratings) do
        button:SetSelected(p.rating == value, ns.RATINGS[value].color)
    end
    local look, fromGuild = ns.Look(p)
    detail.ratingLabel:SetText("|cff" .. look.hex .. look.label .. "|r" .. (fromGuild and " |cff9d9488(guild)|r" or ""))
    local votes = ns.GuildVotes(p)
    if #votes > 0 then
        local names = {}
        for i, item in ipairs(votes) do
            if i > 3 then names[#names + 1] = "+" .. (#votes - 3); break end
            names[#names + 1] = "|T" .. (ns.RATINGS[item.vote.r] or ns.SEEN).icon .. ":12:12|t " .. ns.Escape(item.author)
        end
        detail.guild.text:SetText("|cff9d9488Guild:|r " .. table.concat(names, ", "))
    else
        detail.guild.text:SetText("")
    end
    detail.share:SetChecked(ns.SharesNote(p))
    for _, button in ipairs(detail.roles) do button:SetSelected(p.role == button.value) end
    local role = p.role and ns.ROLE_BY_KEY[p.role]
    detail.roleLabel:SetText(role and role.label or "|cff857a6bnot set|r")
    for _, chip in ipairs(detail.chips) do chip:SetSelected(p.tags[chip.value] == true) end
    if not detail.note:HasFocus() then detail.note:SetText(p.note or "") end
    if p.ratedAt then
        detail.rated:SetText("Changed " .. ns.DateText(p.ratedAt) .. (p.ratedBy and (" by " .. ns.Escape(p.ratedBy)) or ""))
    else
        detail.rated:SetText("")
    end
    local lines = {}
    for i = #p.runs, math.max(1, #p.runs - 3), -1 do
        local run = p.runs[i]
        local by = run.by and run.by ~= ns.me and ("  |cff857a6b(" .. ns.Escape(run.by) .. ")|r") or ""
        lines[#lines + 1] = "|cffb8ad9c" .. ns.DateText(run.t) .. "|r  " .. ns.Escape(run.place or "?") .. by
    end
    if #p.runs > 4 then lines[#lines + 1] = "|cff857a6b+" .. (#p.runs - 4) .. " more|r" end
    detail.history:SetText(#lines > 0 and table.concat(lines, "\n") or "|cff857a6bNo groups recorded yet.|r")
end

local function SaveNote()
    local p = selectedKey and ns.db.players[selectedKey]
    if p then ns.SetNote(p.name, detail.note:GetText()) end
end

local function Label(parent, text, y)
    local fs = W.Text(parent, "GameFontNormalSmall", text, C.heading)
    fs:SetPoint("TOPLEFT", 0, y)
    return fs
end

local function BuildDetail(parent)
    detail = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    W.Backdrop(detail, C.panel, C.borderDim)
    detail.placeholder = W.Text(detail, "GameFontDisableSmall", "Select a player on the left.", C.faint)
    detail.placeholder:SetPoint("CENTER")

    local c = CreateFrame("Frame", nil, detail)
    c:SetPoint("TOPLEFT", 12, -10)
    c:SetPoint("BOTTOMRIGHT", -12, 10)
    detail.content = c

    detail.name = W.Text(c, "GameFontNormalLarge", "")
    detail.name:SetPoint("TOPLEFT", 0, 0)
    detail.name:SetPoint("RIGHT", 0, 0)
    detail.info = W.Text(c, "GameFontHighlightSmall", "", C.muted)
    detail.info:SetPoint("TOPLEFT", 0, -22)
    detail.info:SetPoint("RIGHT", 0, 0)
    -- "Guild: [icon] Bren Harrow, [icon] Mira Holt"; hover for details.
    local guild = CreateFrame("Frame", nil, c)
    guild:SetPoint("TOPLEFT", 0, -36)
    guild:SetPoint("RIGHT", 0, 0)
    guild:SetHeight(14)
    guild:EnableMouse(true)
    guild.text = W.Text(guild, "GameFontHighlightSmall", "", C.muted)
    guild.text:SetPoint("LEFT", 0, 0)
    guild.text:SetPoint("RIGHT", 0, 0)
    guild:SetScript("OnEnter", function(self)
        local p = ns.db.players[selectedKey]
        if not p or #ns.GuildVotes(p) == 0 then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText("Guild ratings", 1, 0.82, 0)
        ns.AddGuildLines(GameTooltip, p, "")
        GameTooltip:Show()
    end)
    guild:SetScript("OnLeave", function() GameTooltip:Hide() end)
    detail.guild = guild

    Label(c, "Rating", -58)
    detail.ratings = {}
    for value = 1, 4 do
        local look = ns.RATINGS[value]
        local b = W.IconButton(c, 28, look.icon, function(self)
            local p = ns.db.players[selectedKey]
            if p then ns.SetRating(p.name, ns.Toggle(p.rating, self.value)) end
        end)
        b.value = value
        b:SetPoint("TOPLEFT", (value - 1) * 32, -74)
        W.SetTooltip(b, "|cff" .. look.hex .. look.label .. "|r", "Click again to clear.")
        detail.ratings[value] = b
    end
    detail.ratingLabel = W.Text(c, "GameFontHighlight", "")
    detail.ratingLabel:SetPoint("LEFT", detail.ratings[4], "RIGHT", 10, 0)

    Label(c, "Role", -110)
    detail.roles = {}
    for i, role in ipairs(ns.ROLES) do
        local b = W.IconButton(c, 24, { atlas = role.atlas }, function(self)
            local p = ns.db.players[selectedKey]
            if p then ns.SetRole(p.name, ns.Toggle(p.role, self.value)) end
        end)
        b.value = role.key
        b:SetPoint("TOPLEFT", (i - 1) * 28, -126)
        W.SetTooltip(b, role.label, "Click again to clear.")
        detail.roles[i] = b
    end
    detail.roleLabel = W.Text(c, "GameFontHighlightSmall", "")
    detail.roleLabel:SetPoint("LEFT", detail.roles[3], "RIGHT", 10, 0)

    Label(c, "Tags", -158)
    detail.chips = {}
    local x, y = 0, -174
    local maxWidth = WIDTH - LIST_WIDTH - 24 - 24
    for _, tag in ipairs(ns.TAGS) do
        local chip = W.Chip(c, tag.label, tag.good, function(self)
            local p = ns.db.players[selectedKey]
            if p then ns.SetTag(p.name, self.value, not p.tags[self.value]) end
        end)
        chip.value = tag.key
        local width = chip:GetWidth()
        if x > 0 and x + width > maxWidth then x, y = 0, y - 24 end
        chip:SetPoint("TOPLEFT", x, y)
        x = x + width + 4
        detail.chips[#detail.chips + 1] = chip
    end

    local noteY = y - 30
    Label(c, "Note", noteY)
    detail.share = W.Check(c, "Share with guild", function(_, value)
        local p = ns.db.players[selectedKey]
        if p then ns.SetShareNote(p.name, value) end
    end)
    detail.share:SetPoint("TOPRIGHT", -104, noteY + 2)
    W.SetTooltip(detail.share, "Share note with guild",
        "Guild mates who use this addon see this note with your rating. Rating, role and tags are always shared while guild sync is on.")
    detail.note = W.EditBox(c, maxWidth, 50, true)
    detail.note:SetPoint("TOPLEFT", 0, noteY - 16)
    detail.note:SetHint("e.g. ninja-looted the Felstriker, great tank ...")
    detail.note:HookScript("OnEditFocusLost", SaveNote)
    detail.note:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    detail.note:SetScript("OnEnterPressed", function(self)
        if IsShiftKeyDown() then self:Insert("\n") else self:ClearFocus() end
    end)
    detail.rated = W.Text(c, "GameFontDisableSmall", "", C.faint)
    detail.rated:SetPoint("TOPLEFT", detail.note, "BOTTOMLEFT", 0, -3)

    local historyY = noteY - 16 - 50 - 22
    Label(c, "Played together", historyY)
    detail.history = W.Text(c, "GameFontHighlightSmall", "", C.text)
    detail.history:SetPoint("TOPLEFT", 0, historyY - 16)
    detail.history:SetPoint("RIGHT", 0, 0)
    detail.history:SetWordWrap(true)
    detail.history:SetJustifyV("TOP")
    detail.history:SetSpacing(2)

    local buttons = {
        { WHISPER or "Whisper", Whisper, "Open a whisper to this player." },
        { INVITE or "Invite", Invite, "Invite to your group." },
        { "Add friend", AddFriend, "Add to your friend list (with the rating as friend note)." },
        { DELETE or "Delete", function(p) StaticPopup_Show("LFG_PLAYER_NOTES_DELETE", p.name, nil, p.name) end,
            "Forget this player." },
    }
    local bw = math.floor((maxWidth - 3 * 4) / 4)
    for i, info in ipairs(buttons) do
        local b = W.Button(c, info[1], bw, 22, function()
            local p = ns.db.players[selectedKey]
            if p then info[2](p) end
        end)
        b:SetPoint("BOTTOMLEFT", (i - 1) * (bw + 4), 0)
        W.SetTooltip(b, info[1], info[3])
    end
    return detail
end

---------------------------------------------------------------------------
-- Window
---------------------------------------------------------------------------

local function Refresh()
    if not frame or not frame:IsShown() then return end
    Rebuild()
    UpdateRows()
    UpdateDetail()
    frame.filterButton:SetText("Filter: " .. Option(FILTERS, filterKey).label)
    frame.sortButton:SetText("Sort: " .. Option(SORTS, sortKey).label)
    frame.classButton:SetText(ClassFilterText())
end

-- Settings entries, shared by the list's Settings button and the minimap menu.
function ns.BuildSettingsMenu(root)
    local function Check(menu, text, key)
        menu:CreateCheckbox(text, function() return ns.Setting(key) == true end,
            function() ns.SetSetting(key, not ns.Setting(key)) end)
    end
    local settings = root:CreateButton("Settings")
    settings:CreateTitle(ns.TITLE .. " " .. ns.VERSION)
    Check(settings, "Ask to rate after dungeons", "autoPrompt")
    Check(settings, "Also ask after raids", "promptRaids")
    Check(settings, "Don't ask when everyone is rated", "skipRated")
    Check(settings, "Show icons in LFG - How It Should Be", "lfgBadges")
    Check(settings, "Mark players I grouped with but did not rate", "showSeen")
    Check(settings, "Show rating in unit tooltips", "unitTooltip")
    settings:CreateDivider()
    settings:CreateTitle("Gear score")
    Check(settings, "Check gear of group members in range", "gearInspect")
    Check(settings, "Also check players I mouse over or target", "gearMouseover")
    Check(settings, "Show last known gear score (with date)", "gearShow")
    if ns.Minimap then
        settings:CreateCheckbox("Show minimap button", function() return ns.Minimap:IsShown() end,
            function() ns.Minimap:SetShown(not ns.Minimap:IsShown()) end)
    end
    settings:CreateDivider()
    settings:CreateButton("Import ForeverDungeonJournal runs", function()
        local added = ns.Tracker:ImportJournal(true)
        ns.Print(added and ("imported " .. added .. " group " .. ns.Plural(added, "entry", "entries") .. ".")
            or "ForeverDungeonJournal is not loaded on this character.")
    end)

    if not ns.Sync then return end
    local guild = root:CreateButton("Guild sync")
    guild:CreateTitle(ns.Sync:Status())
    Check(guild, "Share ratings with my guild", "syncEnabled")
    Check(guild, "Share my notes too", "shareNotes")
    Check(guild, "Share gear scores I saw", "gearShare")
    Check(guild, "Show guild ratings and gear scores", "useGuild")
    guild:CreateButton("Sync now", function()
        if ns.Sync:Hello() then ns.Print("asked your guild for new ratings.")
        else ns.Print("guild sync is off, or you are not in a guild.") end
    end)
    local authors = ns.Sync:Authors()
    if #authors > 0 then
        local members = guild:CreateButton("Guild members")
        members:CreateTitle("Untick to ignore someone's ratings")
        for _, author in ipairs(authors) do
            members:CreateCheckbox(ns.Escape(author.name) .. " |cff9d9488(" .. author.count .. ")|r",
                function() return not ns.db.guildIgnored[author.account] end,
                function() ns.Sync:SetIgnored(author.account, not ns.db.guildIgnored[author.account]) end)
        end
    end
    guild:CreateButton("Forget all guild ratings", function() ns.Sync:Forget() end)
end

local function OpenSettings(owner)
    W.Menu(owner, function(root)
        root:CreateTitle(ns.TITLE .. " " .. ns.VERSION)
        ns.BuildSettingsMenu(root)
        root:CreateDivider()
        root:CreateButton("Check / rate current group", function() ns.Tracker:OpenManualPrompt() end)
    end)
end

local function OpenClassMenu(owner)
    W.Menu(owner, function(root)
        root:CreateTitle("Show classes")
        root:CreateRadio("All classes", function() return next(classFilter) == nil end,
            function() wipe(classFilter); offset = 0; Refresh() end)
        local classes, counts = ListClasses()
        for _, class in ipairs(classes) do
            local label = "|c" .. ns.ClassHex(class) .. (ns.ClassName(class) or class) .. "|r |cff8f8578("
                .. counts[class] .. ")|r"
            root:CreateCheckbox(label, function() return classFilter[class] == true end,
                function()
                    classFilter[class] = not classFilter[class] or nil
                    offset = 0
                    Refresh()
                end)
        end
    end)
end

local function Build()
    frame = W.Window("LFGPlayerNotesList", WIDTH, HEIGHT, ns.TITLE)

    local search = W.EditBox(frame, 160, 22, false)
    search:SetPoint("TOPLEFT", 12, -42)
    search:SetHint("Search name, note, place")
    search:SetScript("OnTextChanged", function(self)
        searchText = (self:GetText() or ""):lower():match("^%s*(.-)%s*$")
        offset = 0
        Refresh()
    end)
    search:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    frame.search = search

    frame.filterButton = W.Button(frame, "Filter", 118, 22, function(self)
        W.Menu(self, function(root)
            for _, item in ipairs(FILTERS) do
                local label = item.label
                if item.rating then label = ns.IconMarkup({ rating = item.rating }, 12) .. " " .. label end
                root:CreateRadio(label, function() return filterKey == item.key end,
                    function() filterKey = item.key; offset = 0; Refresh() end)
            end
        end)
    end)
    frame.filterButton:SetPoint("LEFT", search, "RIGHT", 6, 0)
    frame.classButton = W.Button(frame, "Class: All", 112, 22, function(self, button)
        if button == "RightButton" then
            wipe(classFilter); offset = 0; Refresh()
        else
            OpenClassMenu(self)
        end
    end)
    frame.classButton:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    frame.classButton:SetPoint("LEFT", frame.filterButton, "RIGHT", 6, 0)
    W.SetTooltip(frame.classButton, "Class filter", "Tick one or more classes. Right-click: all classes.")
    frame.sortButton = W.Button(frame, "Sort", 126, 22, function(self)
        W.Menu(self, function(root)
            for _, item in ipairs(SORTS) do
                root:CreateRadio(item.label, function() return sortKey == item.key end,
                    function() sortKey = item.key; offset = 0; Refresh() end)
            end
        end)
    end)
    frame.sortButton:SetPoint("LEFT", frame.classButton, "RIGHT", 6, 0)
    local add = W.Button(frame, "+", 24, 22, function() StaticPopup_Show("LFG_PLAYER_NOTES_ADD") end)
    add:SetPoint("LEFT", frame.sortButton, "RIGHT", 6, 0)
    W.SetTooltip(add, "Add a player", "Type a name to rate someone you did not group with.")
    local settings = W.Button(frame, "Settings", 70, 22, function(self) OpenSettings(self) end)
    settings:SetPoint("TOPRIGHT", -12, -42)
    local rate = W.Button(frame, "Your group", 80, 22, function() ns.Tracker:OpenManualPrompt() end)
    rate:SetPoint("RIGHT", settings, "LEFT", -6, 0)
    W.SetTooltip(rate, "Your group", "Gear scores and ratings of your current group (or the last one).")

    local list = CreateFrame("Frame", nil, frame, "BackdropTemplate")
    list:SetPoint("TOPLEFT", 12, -72)
    list:SetPoint("BOTTOMLEFT", 12, 30)
    list:SetWidth(LIST_WIDTH)
    W.Backdrop(list, C.panel, C.borderDim)
    local headers = { { "Player", 24 }, { "Role", 172 }, { "×", 198 }, { "Last group", 228 } }
    for _, h in ipairs(headers) do
        local fs = W.Text(list, "GameFontNormalSmall", h[1], C.heading)
        fs:SetPoint("TOPLEFT", h[2] + 4, -6)
    end
    rows = {}
    for i = 1, VISIBLE_ROWS do rows[i] = MakeRow(list, i) end
    scroll = W.ScrollBar(list, function(value) offset = value; UpdateRows() end)
    scroll:SetPoint("TOPRIGHT", -3, -24)
    scroll:SetPoint("BOTTOMRIGHT", -3, 4)
    list:EnableMouseWheel(true)
    list:SetScript("OnMouseWheel", function(_, delta) scroll:SetValue(offset - delta * 3) end)
    frame.empty = W.Text(list, "GameFontDisableSmall", "Nobody here yet. Group up, or change the filter.", C.faint)
    frame.empty:SetPoint("CENTER")

    BuildDetail(frame)
    detail:SetPoint("TOPLEFT", list, "TOPRIGHT", 10, 0)
    detail:SetPoint("BOTTOMRIGHT", -12, 30)

    frame.footer = W.Text(frame, "GameFontDisableSmall", "", C.muted)
    frame.footer:SetPoint("BOTTOMLEFT", 14, 10)
    local hint = W.Text(frame, "GameFontDisableSmall", "Right-click a player for Whisper / Invite / Friend", C.faint)
    hint:SetPoint("BOTTOMRIGHT", -14, 10)
    hint:SetJustifyH("RIGHT")

    frame:SetScript("OnShow", Refresh)
    frame:SetScript("OnHide", function() if detail.note:HasFocus() then detail.note:ClearFocus() end end)
    ns.Listen(function(what)
        if what == "player" or what == "import" or what == "settings" or what == "guild" or what == "peers"
            or what == "gear" then
            Refresh()
        end
    end)
end

function L:Select(key)
    if detail and detail.note:HasFocus() then detail.note:ClearFocus() end
    selectedKey = key
    UpdateRows()
    UpdateDetail()
end

function L:Toggle()
    if not frame then Build() end
    frame:SetShown(not frame:IsShown())
end

-- Opens the list with `name` selected. create = add the player when unknown;
-- focusNote = put the cursor into the note box.
function L:Open(name, create, focusNote)
    if not frame then Build() end
    local key
    if name and name ~= "" then
        local p = ns.Get(name)
        if not p and create then
            local clean = ns.FromListingName(name)
            if clean and ns.IsMine(clean) then
                ns.Print("that is one of your own characters.")
                return
            end
            p = ns.Ensure(name)
            if p then ns.Fire("player", p.name:lower()) end
        end
        if not p then
            ns.Print("no player called \"" .. ns.Escape(name) .. "\".")
        else
            key = p.name:lower()
        end
    end
    frame:Show()
    if key then
        -- Make sure the player is visible in the list.
        filterKey, searchText = "all", ""
        wipe(classFilter)
        frame.search:SetText("")
        Refresh()
        for index, entry in ipairs(entries) do
            if entry.key == key then
                if index <= offset or index > offset + VISIBLE_ROWS then
                    scroll:SetValue(math.max(0, index - math.floor(VISIBLE_ROWS / 2)))
                end
                break
            end
        end
        self:Select(key)
        if focusNote then detail.note:SetFocus() end
    end
end
