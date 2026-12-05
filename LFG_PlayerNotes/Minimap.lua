-- LFG - Player Notes: minimap button, a LibDataBroker launcher shown by
-- LibDBIcon (both embedded in Libs\). EllesmereUI's minimap collects it into
-- its addon-button bar like any other LibDBIcon button, and broker displays
-- (Titan Panel, data texts, ...) pick up the same launcher.
--   Left-click: open / close the player list
--   Right-click: menu (rate group, guild sync, settings)
--   Drag: move it around the minimap

local _, ns = ...
local M = {}
ns.Minimap = M

local NAME = "LFG_PlayerNotes"
local ICON = "Interface\\Icons\\INV_Misc_Note_02"
local GREY = "|cff9d9d9d"

local function Libs()
    local stub = _G.LibStub
    if not stub then return nil end
    return stub("LibDataBroker-1.1", true), stub("LibDBIcon-1.0", true)
end

local function Counts()
    local total, rated = 0, 0
    for _, p in pairs(ns.db.players) do
        total = total + 1
        if p.rating then rated = rated + 1 end
    end
    return total, rated
end

function M.FillTooltip(tt)
    tt:AddLine(ns.TITLE)
    local total, rated = Counts()
    tt:AddLine(("%d %s · %d rated"):format(total, ns.Plural(total, "player"), rated), 1, 1, 1)
    if ns.Sync then tt:AddLine(ns.Sync:Status(), 0.8, 0.8, 0.8) end
    local gear = 0
    for _ in pairs(ns.db.gear) do gear = gear + 1 end
    tt:AddLine(gear .. " gear " .. ns.Plural(gear, "score") .. " seen yourself", 0.8, 0.8, 0.8)
    local last = ns.db.lastGroup
    if ns.db.session or (last and last.members and #last.members > 0) then
        tt:AddLine(" ")
        tt:AddLine(ns.db.session and "In a group: right-click to rate it" or
            ("Last group: " .. (last.title and ns.Escape(last.title) or ns.DateText(last.t))), 1, 0.82, 0)
    end
    tt:AddLine(" ")
    tt:AddLine(GREY .. "Left-click:|r player list", 1, 1, 1)
    tt:AddLine(GREY .. "Right-click:|r rate group, guild sync, settings", 1, 1, 1)
    tt:AddLine(GREY .. "Drag:|r move it", 1, 1, 1)
end

function M.ShowMenu(owner)
    ns.W.Menu(owner, function(root)
        root:CreateTitle(ns.TITLE)
        root:CreateButton("Open player list", function() ns.List:Open() end)
        root:CreateButton("Check / rate current group", function() ns.Tracker:OpenManualPrompt() end)
        root:CreateDivider()
        ns.BuildSettingsMenu(root)
        root:CreateDivider()
        root:CreateButton("Hide minimap button", function() M:SetShown(false) end)
    end)
end

function M.OnClick(frame, button)
    if button == "RightButton" then
        GameTooltip:Hide()
        M.ShowMenu(frame)
    else
        ns.List:Toggle()
    end
end

function M:Setup()
    if self.registered then return end
    local ldb, icon = Libs()
    if not ldb or not icon then return end
    self.object = ldb:GetDataObjectByName(NAME) or ldb:NewDataObject(NAME, {
        type = "launcher",
        label = ns.SHORT,
        icon = ICON,
        OnClick = function(frame, button) ns.Safe("minimap click", M.OnClick, frame, button) end,
        OnTooltipShow = function(tt) ns.Safe("minimap tooltip", M.FillTooltip, tt) end,
    })
    icon:Register(NAME, self.object, ns.db.minimap)
    self.registered = true
end

function M:IsShown()
    return not ns.db.minimap.hide
end

function M:SetShown(show)
    ns.db.minimap.hide = not show
    local _, icon = Libs()
    if icon and self.registered then
        if show then icon:Show(NAME) else icon:Hide(NAME) end
    end
    ns.Print("minimap button " .. (show and "|cff00ff00on|r" or "|cffff5555off|r (/lfgnotes minimap brings it back)"))
end

ns.Listen(function(what)
    if what == "login" then ns.Safe("minimap", M.Setup, M) end
end)
