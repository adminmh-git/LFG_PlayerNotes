-- LFG - Player Notes: gear score.
--
-- Forever's Group Finder sends no item level, and gear can only be inspected
-- near a player. So the addon remembers the last gear score it saw for
-- everyone, with the date, and shows that in the LFG tool:
-- * group members are checked automatically when they are in inspect range
--   (out of combat, a few seconds apart);
-- * players you mouse over or target are checked too (setting);
-- * inspections other addons trigger (tooltips, GearScore addons, the inspect
--   window) are picked up as well;
-- * guild mates share what they saw (Sync.lua), so the value may come from
--   them; the newest one wins and names its source.
--
-- The score is GearScoreLite's (Mirrikat45), with the extra table GearScore
-- Forever uses for epics below item level 100, so the numbers match what
-- GearScore Forever and TacoTip show:
--   item  = floor((ilvl - A) / B * 1.8618 * SlotMOD * QualityScale)
--   total = sum over slots 1-18 without the shirt; for hunters the hand
--           slots x0.3164, the ranged slot x5.3224; two two-handers count half
--
-- Saved: LFG_PlayerNotesDB.gear[key] = { name, gs, il, lv, c, t, by }
-- (own observations; guild ones live in LFG_PlayerNotesDB.guild[acct].gear).

local _, ns = ...
local G = {}
ns.GearScore = G

local Plain = ns.Plain
local THROTTLE = 1.5       -- seconds between own inspect requests
local TIMEOUT = 4          -- give up on a request after this long
local RETRY_DELAY = 0.4    -- item data of an inspected unit may still load
local MAX_RETRIES = 6
local FRESH = 30 * 60      -- do not inspect someone again within 30 minutes
local KEEP_SECONDS = 90 * 86400
local MAX_ENTRIES = 4000

---------------------------------------------------------------------------
-- Score
---------------------------------------------------------------------------

local SLOT_MOD = {
    INVTYPE_RELIC = 0.3164, INVTYPE_TRINKET = 0.5625, INVTYPE_2HWEAPON = 2.0,
    INVTYPE_WEAPONMAINHAND = 1.0, INVTYPE_WEAPONOFFHAND = 1.0, INVTYPE_RANGED = 0.3164,
    INVTYPE_THROWN = 0.3164, INVTYPE_RANGEDRIGHT = 0.3164, INVTYPE_SHIELD = 1.0,
    INVTYPE_WEAPON = 1.0, INVTYPE_HOLDABLE = 1.0, INVTYPE_HEAD = 1.0, INVTYPE_NECK = 0.5625,
    INVTYPE_SHOULDER = 0.75, INVTYPE_CHEST = 1.0, INVTYPE_ROBE = 1.0, INVTYPE_WAIST = 0.75,
    INVTYPE_LEGS = 1.0, INVTYPE_FEET = 0.75, INVTYPE_WRIST = 0.5625, INVTYPE_HAND = 0.75,
    INVTYPE_FINGER = 0.5625, INVTYPE_CLOAK = 0.5625, INVTYPE_BODY = 0,
}
-- [quality] = { A, B }
local HIGH = { [4] = { 91.45, 0.65 }, [3] = { 81.375, 0.8125 }, [2] = { 73.0, 1.0 } }
local LOW = { [4] = { 26.0, 1.2 }, [3] = { 0.75, 1.8 }, [2] = { 8.0, 2.0 }, [1] = { 0.0, 2.25 } }
local EPIC_UNDER_100 = { [4] = { 0.25, 1.6275 } }


local function ItemInfo(link)
    local getInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    if not getInfo then return nil end
    local _, _, quality, level, _, _, _, _, equipLoc = getInfo(link)
    quality, level = Plain(quality, "number"), Plain(level, "number")
    if not quality or not level then return nil end
    local detailed = (C_Item and C_Item.GetDetailedItemLevelInfo) or GetDetailedItemLevelInfo
    if detailed then
        local ok, effective = pcall(detailed, link)
        effective = ok and Plain(effective, "number")
        if effective and effective > 0 then level = effective end
    end
    return quality, level, Plain(equipLoc, "string")
end

-- Score of one item: score, item level, equip slot; nil while not cached.
function G.ItemScore(link)
    local quality, level, equipLoc = ItemInfo(link)
    if not quality then return nil end
    local mod = SLOT_MOD[equipLoc]
    if not mod then return 0, 0, equipLoc end
    local scale = 1
    if quality == 5 or quality == 6 then
        scale, quality = 1.3, 4
    elseif quality == 7 then
        quality = 3
    elseif quality <= 1 then
        scale, quality = 0.005, 2
    end
    local tbl
    if quality == 4 and level < 100 then tbl = EPIC_UNDER_100
    elseif (quality == 4 and level < 168) or (quality == 3 and level < 148)
        or (quality == 2 and level < 138) or level <= 120 then tbl = LOW
    else tbl = HIGH end
    local f = tbl[quality] or LOW[quality]
    if not f then return 0, level, equipLoc end
    local score = math.floor((level - f[1]) / f[2] * 1.8618 * mod * scale)
    return math.max(0, score), level, equipLoc
end

local function RequestItem(unit, slot)
    local id = GetInventoryItemID and Plain(GetInventoryItemID(unit, slot), "number")
    if id and C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
end

-- Gear score of a unit you can see the gear of (yourself or an inspected
-- unit): score, average item level, complete (false while items load).
function G.UnitScore(unit)
    local _, class = UnitClass(unit)
    local hunter = class == "HUNTER"
    local links, locs = {}, {}
    local complete = true
    for slot = 1, 18 do
        if slot ~= 4 then
            local link = Plain(GetInventoryItemLink(unit, slot), "string")
            if link then
                links[slot] = link
                local _, _, loc = ItemInfo(link)
                locs[slot] = loc
            elseif GetInventoryItemID and Plain(GetInventoryItemID(unit, slot), "number") then
                complete = false
                RequestItem(unit, slot)
            end
        end
    end
    local halve = links[16] and links[17]
        and (locs[16] == "INVTYPE_2HWEAPON" or locs[17] == "INVTYPE_2HWEAPON")
    local total, count, levels = 0, 0, 0
    for slot, link in pairs(links) do
        local score, level = G.ItemScore(link)
        if score then
            if hunter then
                -- by slot, like GearScoreLite: hand slots count little, the ranged slot a lot
                if slot == 16 or slot == 17 then score = score * 0.3164
                elseif slot == 18 then score = score * 5.3224 end
            end
            if halve and (slot == 16 or slot == 17) then score = score * 0.5 end
            total, count, levels = total + score, count + 1, levels + level
        else
            complete = false
            RequestItem(unit, slot)
        end
    end
    return math.floor(total), count > 0 and math.floor(levels / count) or 0, complete
end

---------------------------------------------------------------------------
-- Colours (GearScoreLite's gradient; the step widens with the best score
-- seen, like GearScore Forever: Classic 200 per step, pink above 2000)
---------------------------------------------------------------------------

local QUALITY = {
    [6] = { { 0.94, 5, 0.00006, 1 }, { 0, 0, 0, 0 }, { 0.47, 5, 0.00047, -1 } },
    [5] = { { 0.69, 4, 0.00025, 1 }, { 0.97, 4, 0.00096, -1 }, { 0.28, 4, 0.00019, 1 } },
    [4] = { { 0.0, 3, 0.00069, 1 }, { 1, 3, 0.00003, -1 }, { 0.5, 3, 0.00022, -1 } },
    [3] = { { 0.12, 2, 0.00012, -1 }, { 0, 2, 0.001, 1 }, { 1, 2, 0.00050, -1 } },
    [2] = { { 1, 1, 0.00088, -1 }, { 1, 1, 0.001, -1 }, { 1, 0, 0, 0 } },
    [1] = { { 0.55, 0, 0.00045, 1 }, { 0.55, 0, 0.00045, 1 }, { 0.55, 0, 0.00045, 1 } },
}

local function Step()
    local best = ns.db and tonumber(ns.db.gsBest) or 0
    local size = math.ceil(best / 5.5 / 25) * 25
    return math.min(325, math.max(200, size))
end

function G.ColorHex(score)
    score = tonumber(score) or 0
    if score <= 0 then return "ff8c8c8c" end
    if score > 2000 then return "ffff69b4" end
    local step = Step()
    score = math.min(score, step * 6 - 1)
    local q = QUALITY[math.ceil(score / step)]
    local function C(c)
        local v = c[1] + (score - c[2] * step) * c[3] * c[4]
        return math.floor(math.max(0, math.min(1, v)) * 255 + 0.5)
    end
    -- GearScoreLite's "green" and "blue" rows are swapped; kept as is.
    return ("ff%02x%02x%02x"):format(C(q[1]), C(q[3]), C(q[2]))
end

---------------------------------------------------------------------------
-- Lookup and text
---------------------------------------------------------------------------

-- Newest known gear for a player (name or record): { gs, il, lv, t, by, source }
-- source = guild mate's name when it came from the guild.
function ns.GearInfo(who)
    local db = ns.db
    if not db or not who then return nil end
    local name = type(who) == "table" and who.name or who
    local clean = type(name) == "string" and ns.FromListingName(name)
    if not clean then return nil end
    local key = clean:lower()
    local best = db.gear[key]
    local source
    if ns.Setting("useGuild") then
        for account, info in pairs(db.guild) do
            local g = type(info) == "table" and type(info.gear) == "table" and info.gear[key]
            if g and not db.guildIgnored[account] and (not best or (g.t or 0) > (best.t or 0)) then
                best, source = g, info.name
            end
        end
    end
    if not best or not best.gs then return nil end
    return { gs = best.gs, il = best.il, lv = best.lv, t = best.t, c = best.c, source = source }
end

-- "today", "3d", "2w", "4mo": how old a value is.
function ns.AgeText(t)
    if type(t) ~= "number" then return "" end
    if ns.DateText(t) == "today" then return "today" end
    local days = math.max(1, math.floor((time() - t) / 86400))
    if days < 14 then return days .. "d" end
    if days < 60 then return math.floor(days / 7) .. "w" end
    return math.floor(days / 30) .. "mo"
end

-- "|cff..1850|r" (+ " today" in grey with age = true)
function ns.GearShort(info, age)
    if not info then return "" end
    local text = "|c" .. G.ColorHex(info.gs) .. info.gs .. "|r"
    if age then text = text .. " |cff8f8578" .. ns.AgeText(info.t) .. "|r" end
    return text
end

-- "GS 1850 · iLvl 58 · seen Dec 03 (Bren Harrow)"
function ns.GearLine(info)
    if not info then return nil end
    local parts = { "GS |c" .. G.ColorHex(info.gs) .. info.gs .. "|r" }
    if info.il and info.il > 0 then parts[#parts + 1] = "iLvl " .. info.il end
    parts[#parts + 1] = "seen " .. ns.DateText(info.t) .. (info.source and (" by " .. ns.Escape(info.source)) or "")
    return table.concat(parts, " · ")
end

---------------------------------------------------------------------------
-- Inspecting
---------------------------------------------------------------------------

local pending        -- { guid, unit, at } of our own request
local lastRequest = -100

local function Now() return GetTime() end

local function InspectWindowOpen()
    return InspectFrame and InspectFrame.IsShown and InspectFrame:IsShown()
end

local function UnitGUIDPlain(unit) return Plain(UnitGUID(unit), "string") end

local function Record(unit, gs, il)
    local name = ns.UnitFullName(unit)
    if not name or ns.IsMine(name) or (ns.me and name:lower() == ns.me:lower()) then return end
    local key = name:lower()
    local _, class = UnitClass(unit)
    ns.db.gear[key] = { name = name, gs = gs, il = il, lv = Plain(UnitLevel(unit), "number"),
        c = Plain(class, "string"), t = time(), by = ns.me }
    if gs > (tonumber(ns.db.gsBest) or 0) then ns.db.gsBest = gs end
    local p = ns.db.players[key]
    if p and class then p.class = p.class or class end
    ns.Fire("gear", key)
end

local function Finish(guid, unit, attempt, ours)
    if UnitGUIDPlain(unit) ~= guid then
        if ours and pending and pending.guid == guid then pending = nil end
        return
    end
    local gs, il, complete = G.UnitScore(unit)
    if not complete and attempt < MAX_RETRIES and C_Timer then
        C_Timer.After(RETRY_DELAY, function() ns.Safe("gear", Finish, guid, unit, attempt + 1, ours) end)
        return
    end
    if gs > 0 then Record(unit, gs, il) end
    if ours and pending and pending.guid == guid then
        pending = nil
        if not InspectWindowOpen() and ClearInspectPlayer then ClearInspectPlayer() end
    end
end

-- Is this unit worth (and able to be) inspected now?
local function Eligible(unit, force)
    if not ns.db or not Plain(UnitExists(unit), "boolean") or not Plain(UnitIsPlayer(unit), "boolean")
        or Plain(UnitIsUnit(unit, "player"), "boolean") then return false end
    local name = ns.UnitFullName(unit)
    if not name or ns.IsMine(name) then return false end
    local known = ns.db.gear[name:lower()]
    if known and not force and time() - (known.t or 0) < FRESH then return false end
    if CanInspect then
        local ok, can = pcall(CanInspect, unit)
        if not ok or not Plain(can, "boolean") then return false end
    end
    if CheckInteractDistance then
        local ok, near = pcall(CheckInteractDistance, unit, 1)
        if not ok or not Plain(near, "boolean") then return false end
    end
    return true
end

-- Asks for this unit's gear if allowed now. Returns true when a request went out.
function G:Inspect(unit, force)
    if not ns.Setting("gearInspect") or (InCombatLockdown and InCombatLockdown()) or InspectWindowOpen() then return false end
    if pending and Now() - pending.at < TIMEOUT then return false end
    if Now() - lastRequest < THROTTLE then return false end
    if not Eligible(unit, force) or not NotifyInspect then return false end
    pending = { guid = UnitGUIDPlain(unit), unit = unit, at = Now() }
    lastRequest = Now()
    NotifyInspect(unit)
    return true
end

local function GroupUnits()
    local units = {}
    if IsInRaid and IsInRaid() then
        for i = 1, (GetNumGroupMembers() or 0) do units[#units + 1] = "raid" .. i end
    elseif IsInGroup and IsInGroup() then
        for i = 1, (GetNumSubgroupMembers and GetNumSubgroupMembers() or 0) do units[#units + 1] = "party" .. i end
    end
    return units
end

-- One group member per call (the throttle spaces them out).
function G:CheckGroup()
    for _, unit in ipairs(GroupUnits()) do
        if self:Inspect(unit) then return true end
    end
    return false
end

-- Which unit token is this GUID right now?
local function UnitForGUID(guid)
    if pending and pending.guid == guid and UnitGUIDPlain(pending.unit) == guid then return pending.unit, true end
    if UnitTokenFromGUID then
        local ok, unit = pcall(UnitTokenFromGUID, guid)
        unit = ok and Plain(unit, "string")
        if unit then return unit, false end
    end
    for _, unit in ipairs({ "target", "mouseover", "focus" }) do
        if UnitGUIDPlain(unit) == guid then return unit, false end
    end
    for _, unit in ipairs(GroupUnits()) do
        if UnitGUIDPlain(unit) == guid then return unit, false end
    end
end

ns.On("INSPECT_READY", function(_, guid)
    guid = Plain(guid, "string")
    if not guid or not ns.db or not ns.me then return end
    local unit, ours = UnitForGUID(guid)
    if not unit then
        if pending and pending.guid == guid then pending = nil end
        return
    end
    -- Someone else's inspection: use the data, leave the request alone.
    Finish(guid, unit, 1, ours)
end)

ns.On("UPDATE_MOUSEOVER_UNIT", function()
    if ns.me and ns.Setting("gearMouseover") then G:Inspect("mouseover") end
end)
ns.On("PLAYER_TARGET_CHANGED", function()
    if ns.me and ns.Setting("gearMouseover") then G:Inspect("target") end
end)
ns.On("GROUP_ROSTER_UPDATE", function() if ns.me then G:CheckGroup() end end)
ns.On("PLAYER_REGEN_ENABLED", function() if ns.me then G:CheckGroup() end end)

---------------------------------------------------------------------------
-- Housekeeping
---------------------------------------------------------------------------

-- Drops observations older than 90 days and keeps at most MAX_ENTRIES.
function G.Prune(store)
    if type(store) ~= "table" then return end
    local cutoff = time() - KEEP_SECONDS
    local list = {}
    for key, entry in pairs(store) do
        if type(entry) ~= "table" or (entry.t or 0) < cutoff then
            store[key] = nil
        else
            list[#list + 1] = { key, entry.t }
        end
    end
    if #list > MAX_ENTRIES then
        table.sort(list, function(a, b) return a[2] < b[2] end)
        for i = 1, #list - MAX_ENTRIES do store[list[i][1]] = nil end
    end
end

ns.Listen(function(what)
    if what ~= "login" then return end
    G.Prune(ns.db.gear)
    for _, info in pairs(ns.db.guild) do
        if type(info) == "table" then G.Prune(info.gear) end
    end
    -- While grouped, keep looking for members who come into range.
    if C_Timer and C_Timer.NewTicker then
        C_Timer.NewTicker(3, function()
            if ns.me and IsInGroup and IsInGroup() then ns.Safe("gear", G.CheckGroup, G) end
        end)
    end
end)
