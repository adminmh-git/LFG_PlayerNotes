-- LFG - Player Notes: unit tooltips and right-click menus.
--
-- * Hovering a player you know adds the rating line (and note) to the
--   tooltip (setting "Show rating in unit tooltips").
-- * Right-clicking a player (unit frames, chat names, friends, guild) adds an
--   "LFG Notes" submenu: rate in one click, or open the note.

local _, ns = ...
local Plain = ns.Plain

---------------------------------------------------------------------------
-- Unit tooltip
---------------------------------------------------------------------------

local function OnUnitTooltip(tooltip)
    if tooltip ~= GameTooltip or not ns.db or not ns.Setting("unitTooltip") then return end
    local _, unit = tooltip:GetUnit()
    unit = Plain(unit, "string")
    if not unit or not Plain(UnitIsPlayer(unit), "boolean") or Plain(UnitIsUnit(unit, "player"), "boolean") then return end
    local name = ns.UnitFullName(unit)
    local p = ns.Get(name)
    local gear = ns.Setting("gearShow") and ns.GearInfo(name)
    if p and (ns.IsKnown(p) or (p.count or 0) > 0) then
        tooltip:AddLine(ns.IconMarkup(p, 14) .. " " .. ns.Summary(p, true), 1, 1, 1)
        local tags = ns.TagText(p)
        if tags then tooltip:AddLine(tags, 1, 1, 1, true) end
        if p.note then tooltip:AddLine("\"" .. ns.Escape(p.note) .. "\"", 0.94, 0.89, 0.80, true) end
        if gear then tooltip:AddLine(ns.GearLine(gear), 0.86, 0.82, 0.74) end
        ns.AddGuildLines(tooltip, p, "")
    elseif gear then
        tooltip:AddLine(ns.GearLine(gear), 0.86, 0.82, 0.74)
    end
end

if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Unit, function(tooltip)
        ns.Safe("unit tooltip", OnUnitTooltip, tooltip)
    end)
elseif GameTooltip and GameTooltip.HookScript then
    GameTooltip:HookScript("OnTooltipSetUnit", function(tooltip) ns.Safe("unit tooltip", OnUnitTooltip, tooltip) end)
end

---------------------------------------------------------------------------
-- Right-click menus
---------------------------------------------------------------------------

local MENU_TAGS = {
    "MENU_UNIT_PLAYER", "MENU_UNIT_PARTY", "MENU_UNIT_RAID_PLAYER", "MENU_UNIT_RAID",
    "MENU_UNIT_TARGET", "MENU_UNIT_FOCUS", "MENU_UNIT_FRIEND", "MENU_UNIT_FRIEND_OFFLINE",
    "MENU_UNIT_COMMUNITIES_GUILD_MEMBER", "MENU_UNIT_COMMUNITIES_WOW_MEMBER", "MENU_UNIT_GUILD",
}

-- Only names we can trust to be the full "First Last": from a unit, from the
-- chat target, or a name that already has the surname in it.
local function MenuName(context)
    if type(context) ~= "table" then return nil end
    local unit = Plain(context.unit, "string")
    if unit and Plain(UnitExists(unit), "boolean") then
        if not Plain(UnitIsPlayer(unit), "boolean") or Plain(UnitIsUnit(unit, "player"), "boolean") then return nil end
        return ns.UnitFullName(unit)
    end
    local function Full(name)
        if name and (not ns.IsRegional() or name:find(ns.SEP, 1, true)) then return name end
    end
    return Full(ns.FromListingName(Plain(context.chatTarget, "string")))
        or Full(ns.FromListingName(Plain(context.name, "string")))
end

local function AddEntries(_, root, context)
    if not ns.db then return end
    local name = MenuName(context)
    if not name or ns.IsMine(name) or (ns.me and name:lower() == ns.me:lower()) then return end
    local p = ns.Get(name)
    root:CreateDivider()
    local look = ns.Look(p)
    local sub = root:CreateButton(ns.SHORT .. (p and ("  |T" .. look.icon .. ":12:12|t") or ""))
    for value = 4, 1, -1 do
        local rating = ns.RATINGS[value]
        sub:CreateRadio("|cff" .. rating.hex .. rating.label .. "|r",
            function() local q = ns.Get(name); return q ~= nil and q.rating == value end,
            function()
                local q = ns.Get(name)
                ns.SetRating(name, ns.Toggle(q and q.rating, value))
            end)
    end
    sub:CreateButton("Open note ...", function() ns.List:Open(name, true, true) end)
end

if Menu and Menu.ModifyMenu then
    for _, tag in ipairs(MENU_TAGS) do
        pcall(Menu.ModifyMenu, tag, function(owner, root, context)
            ns.Safe("menu", AddEntries, owner, root, context)
        end)
    end
end
