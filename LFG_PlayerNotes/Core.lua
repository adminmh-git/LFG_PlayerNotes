-- LFG - Player Notes: core (saved data, names, player records, events)
--
-- Remembers everyone you grouped with and lets you rate them (Avoid / OK /
-- Good / Great), pick their role, tick tags and keep a note. The rating shows
-- up in "LFG - How It Should Be" (rows, tooltips, details, invites), in unit
-- tooltips and in this addon's own player list (/lfgnotes).
--
-- Saved data (account-wide, all characters share it): LFG_PlayerNotesDB
--   players[key] = {
--     name, class, level,             -- last known
--     rating = 1..4, role, tags = { [tag] = true }, note,
--     ratedAt, ratedBy,               -- when / by which own character
--     first, last, count,             -- first/last time grouped, number of groups
--     runs = { { t, place, by, src, s }, ... }  -- newest last, at most MAX_RUNS
--   }
--   key = the name in lower case ("first last"). WoW Forever names are
--   "First Last" and unique per region, so no realm is stored.
--   guild[accountId] = { name, seen, version, maxT, votes = { [key] = vote } }
--     ratings guild mates shared (Sync.lua); vote = { r, ro, tg, n, t, name }
--   tombstones[key] = { t, name }   own opinions you deleted (so the guild
--     forgets them too)

local ADDON_NAME, ns = ...
LFG_PlayerNotes = ns  -- public table (debugging, other addons)

ns.TITLE = "LFG - Player Notes"
ns.SHORT = "LFG Notes"
ns.MAX_RUNS = 25

local GetMeta = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
ns.VERSION = (GetMeta and GetMeta(ADDON_NAME, "Version")) or "?"

---------------------------------------------------------------------------
-- Constants
---------------------------------------------------------------------------

ns.RATINGS = {
    [1] = { key = "avoid", label = "Avoid", hex = "ff5a4d", color = { 1, 0.35, 0.30 },
        icon = "Interface\\RAIDFRAME\\ReadyCheck-NotReady" },
    [2] = { key = "ok", label = "OK", hex = "ffd133", color = { 1, 0.82, 0.20 },
        icon = "Interface\\COMMON\\Indicator-Yellow" },
    [3] = { key = "good", label = "Good", hex = "59e666", color = { 0.35, 0.90, 0.40 },
        icon = "Interface\\RAIDFRAME\\ReadyCheck-Ready" },
    [4] = { key = "great", label = "Great", hex = "ffd640", color = { 1, 0.84, 0.25 },
        icon = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_1" },
}
ns.SEEN = { label = "Not rated", hex = "b3b3b3", color = { 0.70, 0.70, 0.70 },
    icon = "Interface\\COMMON\\Indicator-Gray" }

ns.ROLES = {
    { key = "TANK", label = "Tank", atlas = "groupfinder-icon-role-micro-tank" },
    { key = "HEALER", label = "Healer", atlas = "groupfinder-icon-role-micro-heal" },
    { key = "DAMAGER", label = "DPS", atlas = "groupfinder-icon-role-micro-dps" },
}
ns.ROLE_BY_KEY = {}
for _, role in ipairs(ns.ROLES) do ns.ROLE_BY_KEY[role.key] = role end

ns.TAGS = {
    { key = "tactics", label = "Knows tactics", good = true },
    { key = "friendly", label = "Friendly", good = true },
    { key = "strong", label = "Strong player", good = true },
    { key = "fairloot", label = "Fair looter", good = true },
    { key = "ninja", label = "Ninja looter" },
    { key = "leaver", label = "Left early" },
    { key = "toxic", label = "Toxic" },
    { key = "afk", label = "AFK" },
    { key = "pulls", label = "Reckless pulls" },
    { key = "weak", label = "Weak player" },
}
ns.TAG_BY_KEY = {}
for _, tag in ipairs(ns.TAGS) do ns.TAG_BY_KEY[tag.key] = tag end

ns.DEFAULTS = {
    autoPrompt = true,    -- ask to rate the group after a dungeon
    promptRaids = false,  -- ... and after raids
    minMinutes = 5,       -- only after this long inside
    skipRated = true,     -- no prompt when everyone is already rated
    showSeen = true,      -- grey dot in LFG lists for players you grouped with but did not rate
    unitTooltip = true,   -- rating line in unit tooltips
    lfgBadges = true,     -- icons in "LFG - How It Should Be"
    syncEnabled = true,   -- share ratings with guild mates who use the addon
    shareNotes = false,   -- share notes too (each player can override this)
    useGuild = true,      -- show guild ratings for players you did not rate
    gearInspect = true,   -- check the gear of group members in range (gear score)
    gearMouseover = true, -- ... and of players you mouse over or target
    gearShow = true,      -- show the last known gear score in LFG lists and tooltips
    gearShare = true,     -- share gear scores you saw with the guild
}

---------------------------------------------------------------------------
-- Small helpers
---------------------------------------------------------------------------

-- WoW Forever can hand out "secret" values (protected content); never compare
-- or index those.
local function Plain(value, kind)
    if value == nil then return nil end
    if issecretvalue and issecretvalue(value) then return nil end
    if canaccessvalue and not canaccessvalue(value) then return nil end
    if kind and type(value) ~= kind then return nil end
    return value
end
ns.Plain = Plain

function ns.Print(text)
    print("|cffe8c47f" .. ns.SHORT .. ":|r " .. tostring(text))
end

function ns.Escape(text)
    return (tostring(text):gsub("|", "||"))
end

local reported = {}
function ns.ReportError(where, err)
    LFG_PlayerNotes_LastError = tostring(where) .. ": " .. tostring(err)
    if reported[where] then return end
    reported[where] = true
    ns.Print("something went wrong in " .. tostring(where) .. " (" .. tostring(err) .. ").")
end

-- Runs fn in pcall; reports the first error per place.
function ns.Safe(where, fn, ...)
    local ok, err = pcall(fn, ...)
    if not ok then ns.ReportError(where, err) end
    return ok, err
end

function ns.ClassHex(class)
    local color = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    if not color then return "ffd9cfbf" end
    if type(color.colorStr) == "string" then return color.colorStr end
    return ("ff%02x%02x%02x"):format(math.floor(color.r * 255 + 0.5), math.floor(color.g * 255 + 0.5),
        math.floor(color.b * 255 + 0.5))
end

function ns.ClassName(class)
    local names = LOCALIZED_CLASS_NAMES_MALE
    return (class and names and names[class]) or (class and (class:sub(1, 1) .. class:sub(2):lower())) or nil
end

function ns.ColoredName(p)
    return "|c" .. ns.ClassHex(p and p.class) .. ns.Escape(p and p.name or "?") .. "|r"
end

function ns.DateText(t)
    if type(t) ~= "number" then return "" end
    local now = time()
    local today = date("*t", now)
    local then_ = date("*t", t)
    if today.year == then_.year and today.yday == then_.yday then return "today" end
    if today.year == then_.year and today.yday - then_.yday == 1 then return "yesterday" end
    if today.year == then_.year then return date("%b %d", t) end
    return date("%b %d %Y", t)
end

-- The new value of a click-to-select control: clicking the selected value
-- again clears it.
function ns.Toggle(current, value)
    if current == value then return nil end
    return value
end

function ns.Plural(n, one, many)
    return n == 1 and one or (many or one .. "s")
end

---------------------------------------------------------------------------
-- Names
---------------------------------------------------------------------------

local SEP = (Constants and Constants.CharacterNameSeparatorConsts
    and Constants.CharacterNameSeparatorConsts.CHARACTERNAME_SURNAME_SEPARATOR) or " "
ns.SEP = SEP

-- WoW Forever: names are "First Last", unique per region, no realm.
function ns.IsRegional()
    if type(RegionalUniqueNamesEnabled) == "function" then
        local ok, value = pcall(RegionalUniqueNamesEnabled)
        if ok and value ~= nil then return value == true end
    end
    return true
end

local function Clean(name)
    name = Plain(name, "string")
    if not name then return nil end
    name = name:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):match("^%s*(.-)%s*$")
    if name == "" or name:find("[|%c]") or name == UNKNOWNOBJECT or name == UKNOWNBEING then return nil end
    return name
end

-- Group Finder, whisper and chat names: "First Last", sometimes with an
-- internal "-Realm" suffix on Forever that is not part of the name.
function ns.FromListingName(name)
    name = Clean(name)
    if not name then return nil end
    if ns.IsRegional() then return name:match("^([^-]+)%-.+$") or name end
    return name
end

-- "Name-Second" as other addons store it (ForeverDungeonJournal joins
-- UnitName's two values with "-"; on Forever the second one is the surname).
function ns.FromJoinedName(name)
    name = Clean(name)
    if not name then return nil end
    if ns.IsRegional() then
        if name:find(SEP, 1, true) then return name:match("^([^-]+)%-.+$") or name end
        local first, second = name:match("^([^-]+)%-(.+)$")
        if first then return first .. SEP .. second end
    end
    return name
end

-- Full name of a unit: "First Last" on Forever (UnitName's second value is
-- the surname there), "Name-Realm" elsewhere.
function ns.UnitFullName(unit)
    if not unit or not UnitExists or not Plain(UnitExists(unit), "boolean") then return nil end
    local getName = UnitNameUnmodified or UnitName
    local first, second = getName(unit)
    first, second = Clean(first), Plain(second, "string")
    if not first then return nil end
    if second and second ~= "" then
        if ns.IsRegional() then
            local tail = SEP .. second
            if first:sub(-#tail) == tail then return first end
            return first .. tail
        end
        return first .. "-" .. second:gsub("%s", "")
    end
    return first
end

function ns.Key(name)
    return type(name) == "string" and name:lower() or nil
end

function ns.IsMine(name)
    local key = ns.Key(name)
    return key ~= nil and ns.db ~= nil and ns.db.myChars[key] ~= nil
end

---------------------------------------------------------------------------
-- Saved data
---------------------------------------------------------------------------

function ns.InitDB()
    local db = LFG_PlayerNotesDB
    if type(db) ~= "table" then
        db = {}
        LFG_PlayerNotesDB = db
    end
    db.version = 1
    if type(db.players) ~= "table" then db.players = {} end
    if type(db.settings) ~= "table" then db.settings = {} end
    for key, value in pairs(ns.DEFAULTS) do
        if db.settings[key] == nil then db.settings[key] = value end
    end
    if type(db.myChars) ~= "table" then db.myChars = {} end
    if type(db.imported) ~= "table" then db.imported = {} end
    if type(db.guild) ~= "table" then db.guild = {} end
    if type(db.guildIgnored) ~= "table" then db.guildIgnored = {} end
    if type(db.tombstones) ~= "table" then db.tombstones = {} end
    if type(db.minimap) ~= "table" then db.minimap = {} end
    if type(db.gear) ~= "table" then db.gear = {} end
    db.installedAt = db.installedAt or time()
    if type(db.accountId) ~= "string" or #db.accountId < 6 then
        -- Random id for this WoW account: guild mates see all your characters'
        -- ratings as one voice.
        local chars, id = "0123456789abcdefghijklmnopqrstuvwxyz", {}
        for i = 1, 8 do
            local n = math.random(1, #chars)
            id[i] = chars:sub(n, n)
        end
        db.accountId = table.concat(id)
    end
    ns.db = db
    return db
end

function ns.Setting(key)
    local settings = ns.db and ns.db.settings
    if settings and settings[key] ~= nil then return settings[key] end
    return ns.DEFAULTS[key]
end

function ns.SetSetting(key, value)
    ns.db.settings[key] = value
    ns.Fire("settings", key)
end

---------------------------------------------------------------------------
-- Change notifications
---------------------------------------------------------------------------

local listeners = {}
function ns.Listen(fn) listeners[#listeners + 1] = fn end
function ns.Fire(what, key)
    for _, fn in ipairs(listeners) do ns.Safe("update", fn, what, key) end
end

---------------------------------------------------------------------------
-- Player records
---------------------------------------------------------------------------

-- Looks up a player by any name form (display name, key, listing name).
function ns.Get(name)
    if not ns.db or type(name) ~= "string" then return nil end
    local players = ns.db.players
    local p = players[name:lower()]
    if p then return p end
    local clean = ns.FromListingName(name)
    return clean and players[clean:lower()] or nil
end

function ns.Ensure(name)
    local clean = ns.FromListingName(name)
    if not clean or ns.IsMine(clean) then return nil end
    local key = clean:lower()
    local p = ns.db.players[key]
    if not p then
        p = { name = clean, runs = {}, count = 0, tags = {} }
        ns.db.players[key] = p
    end
    if type(p.runs) ~= "table" then p.runs = {} end
    if type(p.tags) ~= "table" then p.tags = {} end
    return p, key
end

-- Remembers what we know about a player (class, level) without changing
-- ratings. Creates the record.
function ns.Touch(name, info)
    local p = ns.Ensure(name)
    if not p then return nil end
    if info then
        if Plain(info.class, "string") and info.class ~= "" then p.class = info.class end
        local level = Plain(info.level, "number")
        if level and level > 0 then p.level = level end
    end
    return p
end

-- Adds one "played together" entry. A second entry for the same group (same
-- place within two minutes, or the same session id) is ignored.
function ns.AddRun(name, run)
    local p, key = ns.Ensure(name)
    if not p or type(run) ~= "table" or type(run.t) ~= "number" then return false end
    for _, old in ipairs(p.runs) do
        if (run.s and old.s == run.s) or (math.abs((old.t or 0) - run.t) < 120 and old.place == run.place) then
            return false
        end
    end
    local index = #p.runs + 1
    for i, old in ipairs(p.runs) do
        if (old.t or 0) > run.t then index = i; break end
    end
    table.insert(p.runs, index, run)
    while #p.runs > ns.MAX_RUNS do table.remove(p.runs, 1) end
    p.count = (p.count or 0) + 1
    p.first = math.min(p.first or run.t, run.t)
    p.last = math.max(p.last or run.t, run.t)
    ns.Fire("player", key)
    return true
end

local function Rated(p)
    p.ratedAt = time()
    p.ratedBy = ns.me
    ns.db.tombstones[p.name:lower()] = nil
end

function ns.SetRating(name, rating)
    local p, key = ns.Ensure(name)
    if not p then return end
    if rating ~= nil and not ns.RATINGS[rating] then return end
    p.rating = rating
    Rated(p)
    ns.Fire("player", key)
    ns.Fire("opinion", key)
end

function ns.SetRole(name, role)
    local p, key = ns.Ensure(name)
    if not p then return end
    if role ~= nil and not ns.ROLE_BY_KEY[role] then return end
    p.role = role
    p.roleSet = role ~= nil or nil
    Rated(p)
    ns.Fire("player", key)
    ns.Fire("opinion", key)
end

function ns.SetTag(name, tag, on)
    local p, key = ns.Ensure(name)
    if not p or not ns.TAG_BY_KEY[tag] then return end
    p.tags[tag] = on and true or nil
    Rated(p)
    ns.Fire("player", key)
    ns.Fire("opinion", key)
end

function ns.SetNote(name, text)
    local p, key = ns.Ensure(name)
    if not p then return end
    text = type(text) == "string" and text:match("^%s*(.-)%s*$") or ""
    local note = text ~= "" and text or nil
    if p.note == note then return end
    p.note = note
    Rated(p)
    ns.Fire("player", key)
    ns.Fire("opinion", key)
end

-- Per-player override of the "share notes" setting (nil = use the setting).
function ns.SetShareNote(name, value)
    local p, key = ns.Ensure(name)
    if not p then return end
    p.shareNote = value
    Rated(p)
    ns.Fire("player", key)
    ns.Fire("opinion", key)
end

function ns.SharesNote(p)
    if p.shareNote ~= nil then return p.shareNote == true end
    return ns.Setting("shareNotes") == true
end

function ns.Delete(name)
    local p = ns.Get(name)
    if not p then return end
    local key = p.name:lower()
    if p.ratedAt then ns.db.tombstones[key] = { t = time(), name = p.name } end
    ns.db.players[key] = nil
    ns.Fire("player", key)
    ns.Fire("opinion", key)
end

function ns.HasOpinion(p)
    return p ~= nil and (p.rating ~= nil or (p.note ~= nil and p.note ~= "") or next(p.tags or {}) ~= nil)
end

---------------------------------------------------------------------------
-- Display helpers
---------------------------------------------------------------------------

---------------------------------------------------------------------------
-- Guild votes (filled by Sync.lua)
---------------------------------------------------------------------------

-- Votes guild mates shared for one player, newest first:
-- { { account, author, vote }, ... }. Ignored guild mates are left out.
function ns.GuildVotes(p)
    local list = {}
    local db = ns.db
    if not p or not db then return list end
    local key = p.name:lower()
    for account, info in pairs(db.guild) do
        local vote = type(info) == "table" and type(info.votes) == "table" and info.votes[key]
        if vote and not db.guildIgnored[account] then
            list[#list + 1] = { account = account, author = info.name or "?", vote = vote }
        end
    end
    table.sort(list, function(a, b) return (a.vote.t or 0) > (b.vote.t or 0) end)
    return list
end

-- The guild's verdict: Avoid as soon as one guild mate says so, else the
-- rounded average. nil without guild ratings.
function ns.GuildRating(p)
    local sum, count = 0, 0
    for _, item in ipairs(ns.GuildVotes(p)) do
        local r = item.vote.r
        if r == 1 then return 1, true end
        if ns.RATINGS[r] then sum, count = sum + r, count + 1 end
    end
    if count == 0 then return nil end
    return math.floor(sum / count + 0.5)
end

-- The rating to show: yours, else the guild's (setting). Second value is
-- true when it comes from the guild.
function ns.Effective(p)
    if not p then return nil end
    if p.rating then return p.rating, false end
    if ns.Setting("useGuild") then
        local r = ns.GuildRating(p)
        if r then return r, true end
    end
    return nil
end

-- Anything worth showing: own opinion or (setting) a guild vote.
function ns.IsKnown(p)
    if ns.HasOpinion(p) then return true end
    return p ~= nil and ns.Setting("useGuild") and #ns.GuildVotes(p) > 0
end

-- The rating's look, or the grey "seen" look for unrated players.
function ns.Look(p)
    local rating, fromGuild = ns.Effective(p)
    return ns.RATINGS[rating] or ns.SEEN, fromGuild
end

function ns.IconMarkup(p, size)
    size = size or 14
    return ("|T%s:%d:%d|t"):format(ns.Look(p).icon, size, size)
end

function ns.RoleMarkup(role, size)
    local info = ns.ROLE_BY_KEY[role]
    if not info then return "" end
    size = size or 14
    if CreateAtlasMarkup then return CreateAtlasMarkup(info.atlas, size, size) end
    return info.label
end

-- "Great · Tank · 3× together"
function ns.Summary(p, withCount)
    local parts = {}
    local look, fromGuild = ns.Look(p)
    parts[#parts + 1] = "|cff" .. look.hex .. look.label .. "|r" .. (fromGuild and " |cff9d9488(guild)|r" or "")
    local role = p.role and ns.ROLE_BY_KEY[p.role]
    if role then parts[#parts + 1] = role.label end
    if withCount ~= false and (p.count or 0) > 0 then
        parts[#parts + 1] = p.count .. "× together"
    end
    return table.concat(parts, " · ")
end

-- "Ninja looter, Left early" (bad tags first, coloured)
function ns.TagText(p)
    local bad, good = {}, {}
    for _, tag in ipairs(ns.TAGS) do
        if p.tags and p.tags[tag.key] then
            if tag.good then
                good[#good + 1] = "|cff8fd98f" .. tag.label .. "|r"
            else
                bad[#bad + 1] = "|cffff8073" .. tag.label .. "|r"
            end
        end
    end
    for _, text in ipairs(good) do bad[#bad + 1] = text end
    return #bad > 0 and table.concat(bad, ", ") or nil
end

function ns.LastRun(p)
    local runs = p and p.runs
    return runs and runs[#runs] or nil
end

-- "last: Stratholme, Dec 02"
function ns.LastText(p)
    local run = ns.LastRun(p)
    if not run then return nil end
    local place = run.place and (ns.Escape(run.place) .. ", ") or ""
    return "last: " .. place .. ns.DateText(run.t)
end

-- Adds this addon's lines for one player to a tooltip.
function ns.AddTooltipLines(tooltip, p, withName)
    if withName then
        tooltip:AddDoubleLine(ns.IconMarkup(p, 14) .. " " .. ns.ColoredName(p), ns.Summary(p, true), 1, 1, 1, 1, 1, 1)
    else
        tooltip:AddLine(ns.IconMarkup(p, 14) .. " " .. ns.Summary(p, true), 1, 1, 1)
    end
    local tags = ns.TagText(p)
    if tags then tooltip:AddLine("   " .. tags, 1, 1, 1, true) end
    if p.note then tooltip:AddLine("   \"" .. ns.Escape(p.note) .. "\"", 0.94, 0.89, 0.80, true) end
    local last = ns.LastText(p)
    if last then tooltip:AddLine("   " .. last, 0.62, 0.58, 0.52) end
    if ns.Setting("gearShow") and ns.GearLine then
        local gear = ns.GearLine(ns.GearInfo(p))
        if gear then tooltip:AddLine("   " .. gear, 0.86, 0.82, 0.74) end
    end
    ns.AddGuildLines(tooltip, p, "   ")
end

-- "Guild: [icon] Bren Harrow (Tank) "great healer"" per guild vote.
function ns.AddGuildLines(tooltip, p, indent)
    indent = indent or ""
    local votes = ns.GuildVotes(p)
    for i, item in ipairs(votes) do
        if i > 4 then
            tooltip:AddLine(indent .. "|cff9d9488+" .. (#votes - 4) .. " more guild ratings|r", 1, 1, 1)
            break
        end
        local vote = item.vote
        local look = ns.RATINGS[vote.r] or ns.SEEN
        local extra = {}
        if vote.ro and ns.ROLE_BY_KEY[vote.ro] then extra[#extra + 1] = ns.ROLE_BY_KEY[vote.ro].label end
        for _, tag in ipairs(ns.TAGS) do
            if vote.tg and vote.tg[tag.key] then extra[#extra + 1] = tag.label end
        end
        local text = indent .. "|cff9d9488Guild:|r |T" .. look.icon .. ":12:12|t " .. ns.Escape(item.author)
            .. (#extra > 0 and (" |cffb8ad9c(" .. table.concat(extra, ", ") .. ")|r") or "")
        tooltip:AddLine(text, 1, 1, 1, true)
        if vote.n then tooltip:AddLine(indent .. "   \"" .. ns.Escape(vote.n) .. "\"", 0.80, 0.76, 0.69, true) end
    end
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------

local handlers = {}
local eventFrame = CreateFrame("Frame")
eventFrame:SetScript("OnEvent", function(_, event, ...)
    for _, fn in ipairs(handlers[event] or {}) do
        ns.Safe(event, fn, event, ...)
    end
end)

function ns.On(event, fn)
    if not handlers[event] then
        handlers[event] = {}
        eventFrame:RegisterEvent(event)
    end
    table.insert(handlers[event], fn)
end

ns.On("ADDON_LOADED", function(_, name)
    if name ~= ADDON_NAME then return end
    ns.InitDB()
    ns.Fire("loaded")
end)

ns.On("PLAYER_LOGIN", function()
    if not ns.db then ns.InitDB() end
    ns.me = ns.UnitFullName("player")
    if ns.me then ns.db.myChars[ns.me:lower()] = time() end
    ns.Fire("login")
end)

---------------------------------------------------------------------------
-- Slash commands
---------------------------------------------------------------------------

local function Help()
    ns.Print("v" .. ns.VERSION .. " commands:")
    print("  /lfgnotes - open or close the player list")
    print("  /lfgnotes rate - rate your current or last group")
    print("  /lfgnotes <name> - open a player (\"First Last\")")
    print("  /lfgnotes import - read this character's ForeverDungeonJournal runs again")
    print("  /lfgnotes sync - ask your guild for new ratings now")
    print("  /lfgnotes minimap - show or hide the minimap button")
end

SLASH_LFGPLAYERNOTES1 = "/lfgnotes"
SLASH_LFGPLAYERNOTES2 = "/playernotes"
SlashCmdList.LFGPLAYERNOTES = function(message)
    message = (message or ""):match("^%s*(.-)%s*$")
    local command = message:lower()
    if command == "" then
        if ns.List then ns.List:Toggle() end
    elseif command == "rate" then
        if ns.Tracker then ns.Tracker:OpenManualPrompt() end
    elseif command == "import" then
        if ns.Tracker then
            local added = ns.Tracker:ImportJournal(true)
            ns.Print(added and ("imported " .. added .. " " .. ns.Plural(added, "group entry", "group entries")
                .. " from ForeverDungeonJournal.") or "ForeverDungeonJournal is not loaded on this character.")
        end
    elseif command == "minimap" then
        if ns.Minimap then ns.Minimap:SetShown(not ns.Minimap:IsShown()) end
    elseif command == "sync" then
        if ns.Sync and ns.Sync:Hello() then
            ns.Print("asked your guild for new ratings. " .. ns.Sync:Status())
        else
            ns.Print("guild sync is off, or you are not in a guild.")
        end
    elseif command == "help" or command == "?" then
        Help()
    else
        if ns.List then ns.List:Open(message, true) end
    end
end
