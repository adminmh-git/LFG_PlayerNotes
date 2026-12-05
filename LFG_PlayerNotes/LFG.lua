-- LFG - Player Notes: "LFG - How It Should Be" integration.
--
-- * Rows (Groups, Solo Players, Whispers): an icon right after the name.
--   Groups: the most notable member (anyone rated Avoid first, else the
--   leader, else the best-rated member); hover lists everyone you know in
--   the group, click opens the player.
-- * Row hover tooltip (the host's "Player location" tooltip): a "Played
--   with" section for every known player in the listing.
-- * Details panel title and roster, invite popup: the icon after the name.
--
-- Nothing in the host is edited; everything is hooked at runtime:
--   LFGEnhanced.CreateRoleBadge      new rows (row.roleBar == parent)
--   row.name SetText / SetWidth      fill / place the icon
--   LFGEnhanced.PopulateListingTooltip
--   LFGEnhanced.CreateListingDetails options.memberDetails (title + roster)
--   LFGEnhanced.GroupRosterMemberDetails (invite popup)
-- If the host renames these, this part stays off (one chat note) and the
-- rest of the addon keeps working.

local _, ns = ...
local HOST_NAME = "LFG - How It Should Be"
local Plain = ns.Plain

local host
local installed = false
local rows = setmetatable({}, { __mode = "k" })

local BADGE_SIZE = 14
local BADGE_GAP = 4
local ICON_GAP = 3  -- the host's gap between name and its own name icons

---------------------------------------------------------------------------
-- Who is in a listing?
---------------------------------------------------------------------------

local function Field(tbl, key, kind)
    tbl = Plain(tbl, "table")
    if not tbl then return nil end
    local ok, value = pcall(function() return tbl[key] end)
    return ok and Plain(value, kind) or nil
end

-- Players of a listing (or whisper) we know anything about, leader first:
-- { { name, p = record or nil, gear = gear info or nil, leader = bool }, ... }
local function KnownPlayers(entry)
    local known, seen = {}, {}
    local showGear = ns.Setting("gearShow")
    local function Add(name, isLeader)
        local clean = name and ns.FromListingName(name)
        if not clean then return end
        local key = clean:lower()
        if seen[key] then
            if isLeader then seen[key].leader = true end
            return
        end
        local p = ns.Get(clean)
        local gear = showGear and ns.GearInfo(clean) or nil
        if not p and not gear then return end
        local item = { name = p and p.name or clean, p = p, gear = gear, leader = isLeader }
        seen[key] = item
        known[#known + 1] = item
    end
    local leader = Field(entry, "leader", "table")
    Add(Field(leader, "name", "string") or Field(entry, "name", "string"), true)
    for _, member in ipairs(Field(entry, "members", "table") or {}) do
        Add(Field(member, "name", "string"), Field(member, "isLeader", "boolean") == true)
    end
    return known
end

-- The one player whose rating icon the row shows (own ratings first, then the
-- guild's where you have none).
local function Notable(known)
    local best, bestRating
    for _, item in ipairs(known) do
        if item.p and ns.Effective(item.p) == 1 then return item end
    end
    for _, item in ipairs(known) do
        if item.p and item.leader and ns.IsKnown(item.p) then return item end
    end
    for _, item in ipairs(known) do
        local rating = item.p and ns.Effective(item.p)
        if rating and (not best or rating > bestRating) then best, bestRating = item, rating end
    end
    if best then return best end
    for _, item in ipairs(known) do
        if item.p and ns.IsKnown(item.p) then return item end
    end
    if ns.Setting("showSeen") then
        for _, item in ipairs(known) do if item.p and item.leader then return item end end
        for _, item in ipairs(known) do if item.p then return item end end
    end
end

-- The player whose gear score the row shows: the solo player or the leader.
local function GearSubject(known)
    for _, item in ipairs(known) do
        if item.leader and item.gear then return item end
    end
end

-- One player's lines in a tooltip.
local function AddPlayerLines(tooltip, item)
    if item.p then
        ns.AddTooltipLines(tooltip, item.p, true)
    elseif item.gear then
        tooltip:AddDoubleLine("|c" .. ns.ClassHex(item.gear.c) .. ns.Escape(item.name) .. "|r",
            ns.GearLine(item.gear), 1, 1, 1, 0.86, 0.82, 0.74)
    end
end

---------------------------------------------------------------------------
-- Row icon + gear score
---------------------------------------------------------------------------

local function ShownWidth(region)
    if type(region) == "table" and region.IsShown and region:IsShown() then
        local width = region:GetWidth()
        return (type(width) == "number" and width or 0) + ICON_GAP
    end
    return 0
end

-- Lays out icon and "1850 2d" inside the badge; returns its width (0 = empty).
local function LayoutBadge(badge)
    local x = 0
    badge.icon:SetShown(badge.item ~= nil)
    if badge.item then x = BADGE_SIZE end
    if badge.gearItem then
        badge.gs:SetText(ns.GearShort(badge.gearItem.gear, true))
        badge.gs:ClearAllPoints()
        badge.gs:SetPoint("LEFT", badge, "LEFT", x > 0 and x + 3 or 0, 0)
        badge.gs:Show()
        x = (x > 0 and x + 3 or 0) + math.ceil(badge.gs:GetUnboundedStringWidth() or 0)
    else
        badge.gs:Hide()
    end
    badge:SetWidth(math.max(1, x))
    return x
end

local function PlaceBadge(row)
    local badge = row.lfgPlayerNotes
    local width = LayoutBadge(badge)
    if width <= 0 then
        badge:Hide()
        return
    end
    local name = row.name
    local anchor = name
    if row.newPlayerFriendlyIcon and row.newPlayerFriendlyIcon:IsShown() then
        anchor = row.newPlayerFriendlyIcon
    elseif row.nameClassIcon and row.nameClassIcon:IsShown() then
        anchor = row.nameClassIcon
    end
    -- Shrink the name to its text so the icons follow right after it, and
    -- keep name + icons + badge inside the host's name column.
    local available = Plain(row.nameAvailableWidth, "number")
    if available then
        local reserved = ShownWidth(row.nameClassIcon) + ShownWidth(row.newPlayerFriendlyIcon) + width + BADGE_GAP
        local text = math.ceil(name:GetUnboundedStringWidth() or 0)
        badge.applying = true
        name:SetWidth(math.max(1, math.min(text, available - reserved)))
        badge.applying = false
    end
    badge:ClearAllPoints()
    badge:SetPoint("LEFT", anchor, "RIGHT", BADGE_GAP, 0)
    badge:Show()
end

local function UpdateBadge(row)
    local badge = row.lfgPlayerNotes
    local entry = Plain(row.entry, "table")
    badge.known, badge.item, badge.gearItem = nil, nil, nil
    if entry and ns.db and ns.Setting("lfgBadges") then
        badge.known = KnownPlayers(entry)
        badge.item = Notable(badge.known)
        badge.gearItem = GearSubject(badge.known)
    end
    if badge.item then
        local look, fromGuild = ns.Look(badge.item.p)
        badge.icon:SetTexture(look.icon)
        badge.icon:SetAlpha(fromGuild and 0.7 or 1)
    end
    PlaceBadge(row)
end

local function ShowBadgeTooltip(badge)
    local known = badge.known
    if not known or #known == 0 then return end
    GameTooltip:SetOwner(badge, "ANCHOR_RIGHT")
    GameTooltip:SetText(ns.TITLE, 1, 0.82, 0)
    for _, item in ipairs(known) do AddPlayerLines(GameTooltip, item) end
    GameTooltip:AddLine("Click to open, right-click to rate.", 0.55, 0.52, 0.47)
    GameTooltip:Show()
end

local function OnBadgeClick(badge, button)
    local item = badge.item or badge.gearItem
    if not item then return end
    GameTooltip:Hide()
    local name = item.name
    if button == "RightButton" then
        ns.W.Menu(badge, function(root)
            root:CreateTitle(name)
            for value = 4, 1, -1 do
                local look = ns.RATINGS[value]
                root:CreateRadio("|cff" .. look.hex .. look.label .. "|r",
                    function() local p = ns.Get(name); return p ~= nil and p.rating == value end,
                    function() local p = ns.Get(name); ns.SetRating(name, ns.Toggle(p and p.rating, value)) end)
            end
            root:CreateButton("Open note ...", function() ns.List:Open(name, true, true) end)
        end)
    else
        ns.List:Open(name, true)
    end
end

local function Safe(fn, row)
    local ok, err = pcall(fn, row)
    if not ok then
        pcall(function() row.lfgPlayerNotes:Hide() end)
        ns.ReportError("LFG rows", err)
    end
end

local function Attach(row)
    if row.lfgPlayerNotes then return end
    local name = row.name
    if type(name) ~= "table" or type(name.SetText) ~= "function" or type(name.SetWidth) ~= "function" then return end
    local badge = CreateFrame("Button", nil, row)
    badge:SetSize(BADGE_SIZE, BADGE_SIZE)
    badge:SetFrameLevel(row:GetFrameLevel() + 3)
    badge.icon = badge:CreateTexture(nil, "OVERLAY")
    badge.icon:SetSize(BADGE_SIZE, BADGE_SIZE)
    badge.icon:SetPoint("LEFT", badge, "LEFT", 0, 0)
    badge.gs = badge:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    badge.gs:SetJustifyH("LEFT")
    badge.gs:SetWordWrap(false)
    badge.gs:Hide()
    badge:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    badge:SetScript("OnClick", OnBadgeClick)
    badge:SetScript("OnEnter", ShowBadgeTooltip)
    badge:SetScript("OnLeave", function(self) if GameTooltip:IsOwned(self) then GameTooltip:Hide() end end)
    badge:Hide()
    row.lfgPlayerNotes = badge
    rows[row] = true
    -- The host sets row.entry, then the name text; its name icons resize the
    -- name afterwards (UpdateNameIcons), and so does the row layout.
    hooksecurefunc(name, "SetText", function() Safe(UpdateBadge, row) end)
    hooksecurefunc(name, "SetWidth", function()
        if not badge.applying and (badge.item or badge.gearItem) then Safe(PlaceBadge, row) end
    end)
end

local function OnRoleBadge(parent)
    local ok, err = pcall(function()
        local row = type(parent) == "table" and type(parent.GetParent) == "function" and parent:GetParent()
        if type(row) == "table" and row.roleBar == parent then Attach(row) end
    end)
    if not ok then ns.ReportError("LFG rows", err) end
end

local function RefreshRows()
    for row in pairs(rows) do
        if row.entry ~= nil and row.lfgPlayerNotes then Safe(UpdateBadge, row) end
    end
end

---------------------------------------------------------------------------
-- Host tooltip, details, invite popup
---------------------------------------------------------------------------

local function AppendTooltip(tooltip, entry)
    if not ns.db or not ns.Setting("lfgBadges") then return end
    local known = KnownPlayers(entry)
    if #known == 0 then return end
    tooltip:AddLine(" ")
    tooltip:AddLine("Played with", 1, 0.82, 0)
    for _, item in ipairs(known) do AddPlayerLines(tooltip, item) end
end

local function WrapTooltip()
    local original = host.PopulateListingTooltip
    if type(original) ~= "function" then return end
    host.PopulateListingTooltip = function(tooltip, entry, ...)
        local result = original(tooltip, entry, ...)
        if result then
            local ok, err = pcall(AppendTooltip, tooltip, entry)
            if not ok then ns.ReportError("LFG tooltip", err) end
        end
        return result
    end
end

-- "60 [roles]" -> "60 [roles] [icon] 1850 2d" for players you know.
local function WithIcon(details, member)
    if not ns.db or not ns.Setting("lfgBadges") then return details end
    local name = Field(member, "name", "string")
    local p = ns.Get(name)
    local extra = {}
    if p and (ns.IsKnown(p) or ns.Setting("showSeen")) then extra[#extra + 1] = ns.IconMarkup(p, 14) end
    local gear = ns.Setting("gearShow") and ns.GearInfo(name)
    if gear then extra[#extra + 1] = ns.GearShort(gear, true) end
    if #extra == 0 then return details end
    if type(details) ~= "string" or details == "" then return table.concat(extra, " ") end
    return details .. " " .. table.concat(extra, " ")
end

local function WrapMemberDetails(original)
    return function(member, ...)
        local details = original(member, ...)
        local ok, result = pcall(WithIcon, details, member)
        if ok then return result end
        ns.ReportError("LFG details", result)
        return details
    end
end

local function WrapDetails()
    local original = host.CreateListingDetails
    if type(original) ~= "function" then return end
    host.CreateListingDetails = function(parent, options, ...)
        if type(options) == "table" and type(options.memberDetails) == "function" then
            options.memberDetails = WrapMemberDetails(options.memberDetails)
        end
        return original(parent, options, ...)
    end
    if type(host.GroupRosterMemberDetails) == "function" then
        host.GroupRosterMemberDetails = WrapMemberDetails(host.GroupRosterMemberDetails)
    end
end

---------------------------------------------------------------------------
-- Install
---------------------------------------------------------------------------

local function Install()
    if installed then return true end
    host = Plain(_G.LFGEnhanced, "table")
    if not host or type(host.CreateRoleBadge) ~= "function" then return false end
    installed = true
    hooksecurefunc(host, "CreateRoleBadge", OnRoleBadge)
    WrapTooltip()
    WrapDetails()
    return true
end

ns.Listen(function(what)
    if what == "player" or what == "import" or what == "settings" or what == "guild" or what == "gear" then
        RefreshRows()
    end
end)

if not Install() then
    local events = CreateFrame("Frame")
    events:RegisterEvent("ADDON_LOADED")
    events:RegisterEvent("PLAYER_LOGIN")
    events:SetScript("OnEvent", function(self, event, name)
        if (event == "ADDON_LOADED" and name == HOST_NAME) or event == "PLAYER_LOGIN" then
            if Install() or event == "PLAYER_LOGIN" then self:UnregisterAllEvents() end
        end
    end)
end

ns.LFG = { Install = Install, KnownPlayers = KnownPlayers, Notable = Notable, Refresh = RefreshRows }
