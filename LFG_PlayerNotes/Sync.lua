-- LFG - Player Notes: guild sync.
--
-- Guild mates who also use this addon share their ratings over the guild
-- addon channel (AceComm, prefix "LFGPN1"). Nothing leaves the guild, and no
-- server or /who is involved.
--
-- What is shared: rating, role, tags, class; the note only when you share it
-- (setting "Share notes", or per player). Everything you rate on any of your
-- characters is one voice (a random account id), shown under the name of the
-- character that sent it last. Guild votes never change your own ratings;
-- they are kept apart (LFG_PlayerNotesDB.guild) and only fill in where you
-- have no rating yourself (setting).
--
-- Protocol (all GUILD, fields split by "~", records by "^"):
--   Q~1~<acct>~<version>~<acct:t36,...>   "I am online; this is the newest
--                                         vote I have from each of you"
--   K~1~<acct>~<toAcct>~<t36>             "the newest vote I have from you"
--   D~1~<acct>~<record>^<record>...       votes; record =
--       target~rating~role~tags~t36~class~note   (empty fields = vote removed)
--   G~1~<acct>~<record>^<record>...       gear scores you saw; record =
--       target~gs~ilvl~t36~class~level
-- Q and K carry a second knowledge field for gear (field 6); 0.2.0 clients
-- ignore it and the G messages.
-- Only authors send their own votes (nobody relays others'), so a vote
-- cannot be faked under someone else's name by a relay. When you log in you
-- get every vote newer than what you have from everyone online, and they get
-- yours; later changes are pushed live (a few seconds after the last click).

local _, ns = ...
local S = {}
ns.Sync = S

local PREFIX = "LFGPN1"
local PROTO = "1"
local BATCH = 20         -- records per message (AceComm splits long messages)
local LIVE_DELAY = 4     -- seconds after the last change before it is sent
local GEAR_DELAY = 20    -- gear scores are collected a little longer
local LOGIN_DELAY = 20   -- seconds after login before asking the guild
local MAX_VOTES = 3000   -- per guild mate
local TAG_LETTERS = "abcdefghijklmnopqrstuvwxyz"

local Plain = ns.Plain
local comm
local started = false
local sentSince, sentAt  -- the last bulk send covered own votes newer than sentSince, at sentAt
local DEDUPE_SECONDS = 30  -- several guild mates answering the same login get one bulk send
local outbox = {}      -- messages waiting for the end of a chat lockdown
local pending = {}     -- own changes waiting for LIVE_DELAY
local pendingTimer = false
local gearPending, gearTimer = {}, false
local gearSentSince, gearSentAt
S.peers = {}           -- account -> { name, seen } seen this session

---------------------------------------------------------------------------
-- Encoding
---------------------------------------------------------------------------

local B36 = "0123456789abcdefghijklmnopqrstuvwxyz"
local function To36(n)
    n = math.floor(tonumber(n) or 0)
    if n <= 0 then return "0" end
    local out = {}
    while n > 0 do
        local d = n % 36
        table.insert(out, 1, B36:sub(d + 1, d + 1))
        n = math.floor(n / 36)
    end
    return table.concat(out)
end
local function From36(text) return tonumber(text or "", 36) or 0 end
S.To36, S.From36 = To36, From36

local function Escape(text)
    return (text:gsub("[%%~%^|%c]", function(c) return ("%%%02X"):format(c:byte()) end))
end
local function Unescape(text)
    return (text:gsub("%%(%x%x)", function(h) return string.char(tonumber(h, 16)) end))
end

local ROLE_CODE = { TANK = "T", HEALER = "H", DAMAGER = "D" }
local CODE_ROLE = { T = "TANK", H = "HEALER", D = "DAMAGER" }

local function TagLetters(tags)
    local out = {}
    for i, tag in ipairs(ns.TAGS) do
        if tags and tags[tag.key] then out[#out + 1] = TAG_LETTERS:sub(i, i) end
    end
    return table.concat(out)
end
local function LettersToTags(text)
    local tags, any = {}, false
    for i = 1, #(text or "") do
        local index = TAG_LETTERS:find(text:sub(i, i), 1, true)
        local tag = index and ns.TAGS[index]
        if tag then tags[tag.key] = true; any = true end
    end
    return any and tags or nil
end

local function Split(text, sep)
    local out = {}
    for part in (text .. sep):gmatch("(.-)" .. sep:gsub("%p", "%%%0")) do out[#out + 1] = part end
    return out
end

-- One own opinion as a record (nil when there is nothing to send).
local function OwnRecord(key, p)
    if p then
        local note = ns.SharesNote(p) and p.note or nil
        return table.concat({
            p.name, tostring(p.rating or 0), ROLE_CODE[p.role] or "", TagLetters(p.tags),
            To36(p.ratedAt), p.class or "", note and Escape(note) or "",
        }, "~"), p.ratedAt
    end
    local stone = ns.db.tombstones[key]
    if stone then
        return table.concat({ stone.name, "0", "", "", To36(stone.t), "", "" }, "~"), stone.t
    end
end

-- Own opinions changed after `since`, oldest first: { { record, t }, ... }.
local function OwnRecords(since)
    local list = {}
    for key, p in pairs(ns.db.players) do
        if p.ratedAt and p.ratedAt > since then
            local record, t = OwnRecord(key, p)
            if record then list[#list + 1] = { record, t } end
        end
    end
    for key, stone in pairs(ns.db.tombstones) do
        if stone.t > since and not ns.db.players[key] then
            local record, t = OwnRecord(key, nil)
            if record then list[#list + 1] = { record, t } end
        end
    end
    table.sort(list, function(a, b) return a[2] < b[2] end)
    return list
end

---------------------------------------------------------------------------
-- Sending
---------------------------------------------------------------------------

local function Enabled()
    return ns.db ~= nil and ns.me ~= nil and ns.Setting("syncEnabled") and IsInGuild and IsInGuild() and comm ~= nil
end

local function Locked()
    if C_ChatInfo and C_ChatInfo.InChatMessagingLockdown and C_ChatInfo.InChatMessagingLockdown() then return true end
    if IsEncounterInProgress and IsEncounterInProgress() then return true end
    return false
end

local function Flush()
    if Locked() then return end
    while #outbox > 0 do
        local item = table.remove(outbox, 1)
        comm:SendCommMessage(PREFIX, item[1], "GUILD", nil, item[2])
    end
end

local function Send(text, prio)
    if not Enabled() then return end
    outbox[#outbox + 1] = { text, prio or "NORMAL" }
    Flush()
end

local function SendRecords(list, prio)
    local head = "D~" .. PROTO .. "~" .. ns.db.accountId .. "~"
    local batch = {}
    for _, item in ipairs(list) do
        batch[#batch + 1] = item[1]
        if #batch >= BATCH then
            Send(head .. table.concat(batch, "^"), prio)
            batch = {}
        end
    end
    if #batch > 0 then Send(head .. table.concat(batch, "^"), prio) end
end

-- Sends own votes newer than `since`. Within DEDUPE_SECONDS of a bulk send
-- only the part not covered yet goes out (everyone hears GUILD messages).
local function SendSince(since)
    since = tonumber(since) or 0
    local now = time()
    local recent = sentAt and now - sentAt < DEDUPE_SECONDS
    if recent and since >= sentSince then return end
    local list = OwnRecords(since)
    if recent then
        local filtered = {}
        for _, item in ipairs(list) do if item[2] <= sentSince then filtered[#filtered + 1] = item end end
        list = filtered
    end
    sentSince, sentAt = since, now
    if #list > 0 then SendRecords(list, "BULK") end
end

---------------------------------------------------------------------------
-- Gear scores (own observations only, like votes)
---------------------------------------------------------------------------

local function GearShared()
    return Enabled() and ns.Setting("gearShare")
end

local function GearRecord(entry)
    return table.concat({ entry.name, tostring(entry.gs or 0), tostring(entry.il or 0), To36(entry.t),
        entry.c or "", tostring(entry.lv or 0) }, "~"), entry.t
end

local function SendGearRecords(list, prio)
    local head = "G~" .. PROTO .. "~" .. ns.db.accountId .. "~"
    local batch = {}
    for _, item in ipairs(list) do
        batch[#batch + 1] = item[1]
        if #batch >= BATCH then
            Send(head .. table.concat(batch, "^"), prio)
            batch = {}
        end
    end
    if #batch > 0 then Send(head .. table.concat(batch, "^"), prio) end
end

local function SendGearSince(since)
    if not GearShared() then return end
    since = tonumber(since) or 0
    local now = time()
    local recent = gearSentAt and now - gearSentAt < DEDUPE_SECONDS
    if recent and since >= gearSentSince then return end
    local list = {}
    for _, entry in pairs(ns.db.gear) do
        if type(entry) == "table" and entry.name and (entry.t or 0) > since
            and (not recent or entry.t <= gearSentSince) then
            list[#list + 1] = { GearRecord(entry) }
        end
    end
    table.sort(list, function(a, b) return a[2] < b[2] end)
    gearSentSince, gearSentAt = since, now
    if #list > 0 then SendGearRecords(list, "BULK") end
end

local function QueueGear()
    if gearTimer or not C_Timer then return end
    gearTimer = true
    C_Timer.After(GEAR_DELAY, function()
        gearTimer = false
        if not GearShared() then wipe(gearPending); return end
        local list = {}
        for key in pairs(gearPending) do
            local entry = ns.db.gear[key]
            if entry then list[#list + 1] = { GearRecord(entry) } end
        end
        wipe(gearPending)
        if #list > 0 then SendGearRecords(list, "NORMAL") end
    end)
end

-- "Q": who is online, and what do I already have from each of you?
function S:Hello()
    if not Enabled() then return false end
    local known, gearKnown = {}, {}
    for account, info in pairs(ns.db.guild) do
        if type(info) == "table" and (info.maxT or 0) > 0 then
            known[#known + 1] = account .. ":" .. To36(info.maxT)
        end
        if type(info) == "table" and (info.gmaxT or 0) > 0 then
            gearKnown[#gearKnown + 1] = account .. ":" .. To36(info.gmaxT)
        end
    end
    Send(table.concat({ "Q", PROTO, ns.db.accountId, ns.VERSION, table.concat(known, ","),
        table.concat(gearKnown, ",") }, "~"), "NORMAL")
    S.lastHello = time()
    return true
end

local function QueueLive()
    if pendingTimer or not C_Timer then return end
    pendingTimer = true
    C_Timer.After(LIVE_DELAY, function()
        pendingTimer = false
        if not Enabled() then wipe(pending); return end
        local list = {}
        for key in pairs(pending) do
            local record, t = OwnRecord(key, ns.db.players[key])
            if record then list[#list + 1] = { record, t } end
        end
        wipe(pending)
        if #list > 0 then SendRecords(list, "NORMAL") end
    end)
end

---------------------------------------------------------------------------
-- Receiving
---------------------------------------------------------------------------

local function Author(account, sender)
    local info = ns.db.guild[account]
    if type(info) ~= "table" then
        info = { votes = {}, maxT = 0 }
        ns.db.guild[account] = info
    end
    if type(info.votes) ~= "table" then info.votes = {} end
    info.name = sender
    info.seen = time()
    S.peers[account] = { name = sender, seen = time() }
    return info
end

local function CountVotes(info)
    local n = 0
    for _ in pairs(info.votes) do n = n + 1 end
    return n
end

local function ApplyRecord(info, record)
    local f = Split(record, "~")
    if #f < 7 then return false end
    local name = ns.FromListingName(f[1])
    local t = From36(f[5])
    if not name or #name > 40 or t <= 0 or ns.IsMine(name) or (ns.me and name:lower() == ns.me:lower()) then return false end
    local key = name:lower()
    local old = info.votes[key]
    if old and (old.t or 0) >= t then return false end
    info.maxT = math.max(info.maxT or 0, t)
    local rating = tonumber(f[2])
    if not ns.RATINGS[rating] then rating = nil end
    local role = CODE_ROLE[f[3]]
    local tags = LettersToTags(f[4])
    local note = f[7] ~= "" and Unescape(f[7]):sub(1, 400) or nil
    if not rating and not role and not tags and not note then
        info.votes[key] = nil  -- removed by its author
        return true
    end
    if not old and CountVotes(info) >= MAX_VOTES then return false end
    info.votes[key] = { r = rating, ro = role, tg = tags, n = note, t = t, name = name }
    -- A player the guild knows shows up in your list and the LFG tool too.
    local class = f[6] ~= "" and f[6]:match("^%u+$") or nil
    ns.Touch(name, { class = class })
    return true
end

local function ApplyGear(info, record)
    local f = Split(record, "~")
    if #f < 6 then return false end
    local name = ns.FromListingName(f[1])
    local gs, il, t = tonumber(f[2]), tonumber(f[3]), From36(f[4])
    if not name or #name > 40 or not gs or gs <= 0 or gs > 20000 or t <= 0 or t > time() + 86400
        or ns.IsMine(name) or (ns.me and name:lower() == ns.me:lower()) then return false end
    if type(info.gear) ~= "table" then info.gear = {} end
    local key = name:lower()
    local old = info.gear[key]
    if old and (old.t or 0) >= t then return false end
    info.gmaxT = math.max(info.gmaxT or 0, t)
    info.gear[key] = { name = name, gs = math.floor(gs), il = il and math.floor(il) or nil, t = t,
        c = f[5] ~= "" and f[5]:match("^%u+$") or nil, lv = tonumber(f[6]) }
    return true
end

-- Newest time we have from `account` in a "acct:t36,..." list.
local function KnownFrom(list, account)
    for pair in (list or ""):gmatch("[^,]+") do
        local who, t = pair:match("^([%w]+):([%w]+)$")
        if who == account then return From36(t) end
    end
    return 0
end

local handlers = {}

handlers.Q = function(f, sender)
    local account = f[3]
    local info = Author(account, sender)
    info.version = f[4]
    -- Tell them the newest vote and gear score we have from them ...
    Send(table.concat({ "K", PROTO, ns.db.accountId, account, To36(info.maxT or 0), To36(info.gmaxT or 0) }, "~"),
        "NORMAL")
    -- ... and send ours that they do not have yet. (A 0.2.0 client sends
    -- no gear field and gets all our gear scores, which it ignores.)
    SendSince(KnownFrom(f[5], ns.db.accountId))
    if f[6] ~= nil then SendGearSince(KnownFrom(f[6], ns.db.accountId)) end
end

handlers.K = function(f, sender)
    Author(f[3], sender)
    if f[4] == ns.db.accountId then
        SendSince(From36(f[5]))
        if f[6] ~= nil then SendGearSince(From36(f[6])) end
    end
end

handlers.G = function(f, sender, text)
    local info = Author(f[3], sender)
    if ns.db.guildIgnored[f[3]] then return end
    local body = text:match("^G~[^~]*~[^~]*~(.*)$") or ""
    local changed = false
    for record in (body .. "^"):gmatch("(.-)%^") do
        if record ~= "" and ApplyGear(info, record) then changed = true end
    end
    if changed then ns.Fire("guild") end
end

handlers.D = function(f, sender, text)
    local info = Author(f[3], sender)
    if ns.db.guildIgnored[f[3]] then return end
    local body = text:match("^D~[^~]*~[^~]*~(.*)$") or ""
    local changed = false
    for record in (body .. "^"):gmatch("(.-)%^") do
        if record ~= "" and ApplyRecord(info, record) then changed = true end
    end
    if changed then ns.Fire("guild") end
end

local function OnMessage(prefix, text, distribution, sender)
    if prefix ~= PREFIX or distribution ~= "GUILD" or not ns.db or not ns.Setting("syncEnabled") then return end
    text, sender = Plain(text, "string"), ns.FromListingName(Plain(sender, "string"))
    if not text or not sender or (ns.me and sender:lower() == ns.me:lower()) then return end
    local kind, proto, account = text:match("^(%u)~([^~]*)~([%w]+)")
    if not kind or proto ~= PROTO or account == ns.db.accountId or #account > 16 then return end
    local handler = handlers[kind]
    if handler then
        local f = Split(text, "~")
        handler(f, sender, text)
        ns.Fire("peers")
    end
end
S.OnMessage = OnMessage  -- tests

---------------------------------------------------------------------------
-- Status (minimap tooltip, list footer)
---------------------------------------------------------------------------

-- Guild mates seen online with the addon in the last 30 minutes.
function S:OnlineCount()
    local n, now = 0, time()
    for _, peer in pairs(S.peers) do
        if now - (peer.seen or 0) < 1800 then n = n + 1 end
    end
    return n
end

function S:Status()
    if not ns.Setting("syncEnabled") then return "Guild sync off" end
    if not (IsInGuild and IsInGuild()) then return "Guild sync: not in a guild" end
    if not comm then return "Guild sync unavailable" end
    local authors, votes = 0, 0
    for account, info in pairs(ns.db.guild) do
        if type(info) == "table" and not ns.db.guildIgnored[account] then
            local n = CountVotes(info)
            if n > 0 then authors, votes = authors + 1, votes + n end
        end
    end
    local gear = 0
    for account, info in pairs(ns.db.guild) do
        if type(info) == "table" and type(info.gear) == "table" and not ns.db.guildIgnored[account] then
            for _ in pairs(info.gear) do gear = gear + 1 end
        end
    end
    return ("Guild: %d %s, %d gear %s from %d %s · %d online"):format(votes, ns.Plural(votes, "rating"), gear,
        ns.Plural(gear, "score"), authors, ns.Plural(authors, "member"), self:OnlineCount())
end

-- Guild mates with votes, for the ignore menu: { { account, name, count, ignored } }
function S:Authors()
    local list = {}
    for account, info in pairs(ns.db.guild) do
        if type(info) == "table" then
            list[#list + 1] = { account = account, name = info.name or account, count = CountVotes(info),
                ignored = ns.db.guildIgnored[account] == true }
        end
    end
    table.sort(list, function(a, b) return a.name < b.name end)
    return list
end

function S:SetIgnored(account, ignored)
    ns.db.guildIgnored[account] = ignored and true or nil
    ns.Fire("guild")
end

function S:Forget()
    wipe(ns.db.guild)
    S.peers = {}
    ns.Fire("guild")
end

---------------------------------------------------------------------------
-- Start
---------------------------------------------------------------------------

local function Start()
    if started then return end
    local stub = _G.LibStub
    local ace = stub and stub("AceComm-3.0", true)
    if not ace then return end
    comm = {}
    ace:Embed(comm)
    comm:RegisterComm(PREFIX, function(...) ns.Safe("guild sync", OnMessage, ...) end)
    started = true
end

ns.Listen(function(what, key)
    if what == "login" then
        ns.Safe("guild sync", Start)
        C_Timer.After(LOGIN_DELAY, function() ns.Safe("guild sync", S.Hello, S) end)
    elseif what == "opinion" and key and started then
        pending[key] = true
        QueueLive()
    elseif what == "gear" and key and started then
        gearPending[key] = true
        QueueGear()
    elseif what == "settings" and (key == "syncEnabled" or key == "gearShare") and ns.Setting("syncEnabled") then
        sentSince, sentAt, gearSentSince, gearSentAt = nil, nil, nil, nil
        ns.Safe("guild sync", S.Hello, S)
    elseif what == "settings" and key == "shareNotes" and started then
        -- Notes that follow the setting are shown or hidden now: send those
        -- votes again (newer time, so guild mates take them).
        local now = time()
        for k, p in pairs(ns.db.players) do
            if p.ratedAt and p.note and p.shareNote == nil then
                p.ratedAt = now
                pending[k] = true
            end
        end
        QueueLive()
    end
end)

-- Messages held back during a chat lockdown go out afterwards.
if C_Timer and C_Timer.NewTicker then
    C_Timer.NewTicker(5, function() if #outbox > 0 and comm then ns.Safe("guild sync", Flush) end end)
end
