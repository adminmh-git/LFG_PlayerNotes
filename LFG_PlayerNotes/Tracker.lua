-- LFG - Player Notes: who did we play with?
--
-- * Every player in your party or raid gets one "played together" entry per
--   group (session), with the place: the zone, replaced by the dungeon or raid
--   name once you enter one together.
-- * After a dungeon (leaving it, or the group ending inside) that lasted at
--   least a few minutes, the rating window opens for the people who were
--   there (setting; raids are off by default; never in combat).
-- * The running group is kept in the saved data, so /reload in a dungeon does
--   not lose it.
-- * Once per character, the runs ForeverDungeonJournal logged before this
--   addon was installed are imported, so the list is not empty on day one.

local _, ns = ...
local T = {}
ns.Tracker = T

local Plain = ns.Plain
local pendingPrompt     -- prompt waiting for the end of combat
local rescanQueued = false

local function Now() return time() end

local function InGroup()
    return IsInGroup and Plain(IsInGroup(), "boolean") == true
end

local function GroupUnits()
    local units = {}
    if IsInRaid and IsInRaid() then
        for i = 1, (GetNumGroupMembers() or 0) do units[#units + 1] = "raid" .. i end
    else
        local count = GetNumSubgroupMembers and GetNumSubgroupMembers() or math.max(0, (GetNumGroupMembers() or 1) - 1)
        for i = 1, count do units[#units + 1] = "party" .. i end
    end
    return units
end

local function CurrentInstance()
    local inside, kind = IsInInstance()
    if Plain(inside, "boolean") ~= true then return nil end
    kind = Plain(kind, "string")
    if kind ~= "party" and kind ~= "raid" then return nil end
    local name = Plain((GetInstanceInfo()), "string")
    return name and name ~= "" and name or nil, kind
end

local function CurrentZone()
    local zone = Plain(GetRealZoneText and GetRealZoneText(), "string") or Plain(GetZoneText and GetZoneText(), "string")
    return zone ~= "" and zone or nil
end

local function Session(create)
    local db = ns.db
    if not db then return nil end
    if type(db.session) ~= "table" and create then
        db.session = { id = Now(), members = {} }
    end
    return db.session
end

-- Updates the place of this session's entry for one player.
local function SetRunPlace(key, session, place, isInstance)
    local p = ns.db.players[key]
    if not p or not place then return end
    for i = #p.runs, 1, -1 do
        local run = p.runs[i]
        if run.s == session.id then
            if isInstance then
                if not run.inst then
                    run.place, run.inst = place, true
                elseif run.place ~= place and not run.place:find(place, 1, true) and #run.place < 60 then
                    run.place = run.place .. ", " .. place
                end
            elseif not run.place then
                run.place = place
            end
            return
        end
    end
end

---------------------------------------------------------------------------
-- Group scan
---------------------------------------------------------------------------

function T:Scan()
    if not ns.db or not ns.me then return end
    if not InGroup() then
        if ns.db.session then self:EndSession() end
        return
    end
    local session = Session(true)
    session.restored = nil  -- still grouped after login/reload
    local now = Now()
    local instance, kind = CurrentInstance()
    if instance and not session.visit then
        -- The group formed inside the dungeon.
        session.visit = { name = instance, kind = kind, enter = now, members = {} }
    end
    local visit = session.visit
    local present, unknown = {}, false
    for _, unit in ipairs(GroupUnits()) do
        if Plain(UnitExists(unit), "boolean") and not Plain(UnitIsUnit(unit, "player"), "boolean") then
            local name = ns.UnitFullName(unit)
            if not name then
                unknown = true
            elseif not ns.IsMine(name) then
                local key = name:lower()
                present[key] = true
                local _, class = UnitClass(unit)
                local level = Plain(UnitLevel(unit), "number")
                local role = UnitGroupRolesAssigned and Plain(UnitGroupRolesAssigned(unit), "string")
                if role == "NONE" or role == "" then role = nil end
                ns.Touch(name, { class = Plain(class, "string"), level = level })
                local member = session.members[key]
                if not member then
                    member = { name = name, joined = now }
                    session.members[key] = member
                    ns.AddRun(name, { t = now, place = instance or CurrentZone(), inst = instance and true or nil,
                        by = ns.me, s = session.id })
                end
                member.left = nil
                member.class = Plain(class, "string") or member.class
                member.role = role or member.role
                local p = ns.db.players[key]
                if p and role and not p.roleSet then p.role = role end
                if visit and instance and visit.name == instance then
                    visit.members[key] = true
                    SetRunPlace(key, session, instance, true)
                end
            end
        end
    end
    for key, member in pairs(session.members) do
        if not present[key] and not member.left then member.left = now end
    end
    -- Names that were not loaded yet: look again shortly.
    if unknown and not rescanQueued and C_Timer then
        rescanQueued = true
        C_Timer.After(3, function()
            rescanQueued = false
            ns.Safe("scan", T.Scan, T)
        end)
    end
    if kind then session.kind = kind end
end

function T:EndSession()
    local session = ns.db and ns.db.session
    if not session then return end
    local visit = session.visit
    if visit then
        visit.exit = Now()
        session.visit = nil
        -- A group from before a logout that is gone by now: rateable via
        -- "/lfgnotes rate", but no popup.
        if session.restored then visit.prompted = true end
        self:VisitEnded(visit, session, true)
    end
    -- Keep the roster for "/lfgnotes rate".
    if next(session.members) then
        ns.db.lastGroup = self:GroupFromSession(session, nil)
    end
    ns.db.session = nil
    ns.Fire("session")
end

---------------------------------------------------------------------------
-- Dungeon visits and the rating prompt
---------------------------------------------------------------------------

function T:ZoneCheck()
    if not ns.db or not ns.me then return end
    local session = ns.db.session
    local instance, kind = CurrentInstance()
    local visit = session and session.visit
    if visit and visit.name ~= instance then
        visit.exit = Now()
        session.visit = nil
        if session.restored then visit.prompted = true end  -- no popup right at login
        self:VisitEnded(visit, session, false)
        visit = nil
    end
    if instance and session and not visit then
        session.visit = { name = instance, kind = kind, enter = Now(), members = {} }
    end
    self:Scan()
end

-- members = { key, ... } of a session, optionally only those in `onlyKeys`.
function T:GroupFromSession(session, visit)
    local group = { title = visit and visit.name or nil, t = visit and visit.enter or session.id,
        minutes = visit and visit.exit and math.floor((visit.exit - visit.enter) / 60) or nil, members = {} }
    for key, member in pairs(session.members) do
        if not visit or visit.members[key] then
            group.members[#group.members + 1] = { key = key, name = member.name, class = member.class, role = member.role }
        end
    end
    table.sort(group.members, function(a, b) return a.name < b.name end)
    return group
end

function T:VisitEnded(visit, session, groupEnded)
    if not next(visit.members) then return end
    local group = self:GroupFromSession(session, visit)
    ns.db.lastGroup = group
    if visit.prompted or not ns.Setting("autoPrompt") then return end
    if visit.kind == "raid" and not ns.Setting("promptRaids") then return end
    local minutes = (visit.exit - visit.enter) / 60
    if minutes < (ns.Setting("minMinutes") or 0) then return end
    if ns.Setting("skipRated") then
        local anyUnrated = false
        for _, member in ipairs(group.members) do
            local p = ns.db.players[member.key]
            if not p or not p.rating then anyUnrated = true; break end
        end
        if not anyUnrated then return end
    end
    visit.prompted = true
    self:ShowPrompt(group)
end

function T:ShowPrompt(group)
    if not ns.Prompt then return end
    if InCombatLockdown and InCombatLockdown() then
        pendingPrompt = group
        return
    end
    ns.Prompt:Open(group)
end

-- "/lfgnotes rate": the current group (everyone so far), else the last one.
function T:OpenManualPrompt()
    local session = ns.db and ns.db.session
    local group
    if session and next(session.members) then
        group = self:GroupFromSession(session, nil)
        local instance = CurrentInstance()
        group.title = instance or group.title
        group.current = true
        -- Gear check: look at everyone in range now.
        if ns.GearScore then ns.GearScore:CheckGroup() end
    else
        group = ns.db and ns.db.lastGroup
    end
    if not group or not group.members or #group.members == 0 then
        ns.Print("no group to rate yet.")
        return
    end
    if ns.Prompt then ns.Prompt:Open(group) end
end

---------------------------------------------------------------------------
-- ForeverDungeonJournal import
---------------------------------------------------------------------------

-- Reads ForeverDungeonJournalCharacterDB.runLog.runs (this character only;
-- it is per-character data). Runs from before this addon was installed only:
-- later ones are tracked live. Returns the number of new entries, or nil when
-- the journal is not loaded.
function T:ImportJournal(force)
    local db = ns.db
    if not db or not ns.me then return nil end
    local journal = Plain(_G.ForeverDungeonJournalCharacterDB, "table")
    local log = journal and Plain(journal.runLog, "table")
    local runs = log and Plain(log.runs, "table")
    if not runs then return nil end
    local mark = "journal:" .. ns.me:lower()
    if db.imported[mark] and not force then return 0 end
    local cutoff = db.installedAt or Now()
    local added = 0
    for _, run in ipairs(runs) do
        if type(run) == "table" and type(run.party) == "table" then
            local t = tonumber(run.created) or tonumber(run.firstTrash) or tonumber(run.firstKill) or tonumber(run.lastSeen)
            local place = Plain(run.instanceName, "string") or Plain(run.dungeon, "string")
            if t and t < cutoff then
                for rawName, class in pairs(run.party) do
                    local name = ns.FromJoinedName(rawName)
                    if name and name:lower() ~= ns.me:lower() and not ns.IsMine(name) then
                        ns.Touch(name, { class = type(class) == "string" and class or nil })
                        if ns.AddRun(name, { t = t, place = place, inst = place and true or nil, by = ns.me, src = "journal" }) then
                            added = added + 1
                        end
                    end
                end
            end
        end
    end
    db.imported[mark] = Now()
    if added > 0 then ns.Fire("import") end
    return added
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------

ns.Listen(function(what)
    if what ~= "login" then return end
    if ns.db.session then ns.db.session.restored = true end
    -- Group data is complete a moment after login.
    C_Timer.After(2, function()
        ns.Safe("start", function()
            T:ZoneCheck()
            local added = T:ImportJournal(false)
            if added and added > 0 then
                ns.Print("imported " .. added .. " group " .. ns.Plural(added, "entry", "entries")
                    .. " from ForeverDungeonJournal. /lfgnotes opens the list.")
            end
        end)
    end)
end)

ns.On("GROUP_ROSTER_UPDATE", function() if ns.me then T:Scan() end end)
ns.On("PLAYER_ENTERING_WORLD", function() if ns.me then T:ZoneCheck() end end)
ns.On("ZONE_CHANGED_NEW_AREA", function() if ns.me then T:ZoneCheck() end end)
ns.On("PLAYER_REGEN_ENABLED", function()
    if not ns.me then return end
    T:Scan()
    if pendingPrompt then
        local group = pendingPrompt
        pendingPrompt = nil
        T:ShowPrompt(group)
    end
end)
