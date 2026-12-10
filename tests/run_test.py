"""Offline tests for LFG_PlayerNotes: Lua syntax check of every file, then a run
of the addon against a mock of the WoW API (strict: unknown widget methods fail)
and of the "LFG - How It Should Be" parts it hooks.

    pip install lupa luaparser
    python tests/run_test.py [extra-site-packages-dir]
"""
import sys, pathlib
if len(sys.argv) > 1 and sys.argv[1]:
    sys.path.insert(0, sys.argv[1])
from luaparser import ast
from lupa.lua54 import LuaRuntime

ROOT = pathlib.Path(__file__).resolve().parent.parent / "LFG_PlayerNotes"
toc = (ROOT / "LFG_PlayerNotes.toc").read_text(encoding="utf-8")
# Embedded libraries (Libs\\) are upstream code; the mock provides fakes for them.
files = [l.strip() for l in toc.splitlines() if l.strip() and not l.startswith("#") and not l.startswith("Libs")]
sources = {}
for name in files:
    src = (ROOT / name).read_text(encoding="utf-8")
    ast.parse(src)
    sources[name] = src
for lib in [l.strip() for l in toc.splitlines() if l.startswith("Libs")]:
    assert (ROOT / lib.replace("\\", "/")).exists(), "missing library file " + lib
print("syntax OK:", ", ".join(files))

MOCK = r'''
NOW = 1796000000
time = function(t) if t then return os.time(t) end return NOW end
date = os.date
function wipe(t) for k in pairs(t) do t[k] = nil end return t end
tinsert = table.insert
unpack = table.unpack
printed = {}
print = function(...) local t = {} for i = 1, select("#", ...) do t[#t+1] = tostring(select(i, ...)) end printed[#printed+1] = table.concat(t, " ") end
UNKNOWNOBJECT = "Unknown"
YES, NO, ADD, CANCEL, WHISPER, INVITE, ADD_FRIEND, DELETE = "Yes", "No", "Add", "Cancel", "Whisper", "Invite", "Add Friend", "Delete"
RAID_CLASS_COLORS = { WARRIOR = { r = 0.78, g = 0.61, b = 0.43, colorStr = "ffc79c6e" },
  PRIEST = { r = 1, g = 1, b = 1, colorStr = "ffffffff" }, MAGE = { r = 0.25, g = 0.78, b = 0.92 } }
LOCALIZED_CLASS_NAMES_MALE = { WARRIOR = "Warrior", PRIEST = "Priest", MAGE = "Mage" }
function CreateAtlasMarkup(atlas, w, h) return "|A:" .. atlas .. ":" .. w .. ":" .. h .. "|a" end
function RegionalUniqueNamesEnabled() return true end
C_AddOns = { GetAddOnMetadata = function(_, key) if key == "Version" then return "0.1.0-test" end end }
function IsShiftKeyDown() return false end
combat = false
function InCombatLockdown() return combat end
SlashCmdList = {}
UISpecialFrames = {}

---------------------------------------------------------------- widgets
local VALID = {}
for name in ([[Show Hide SetShown IsShown IsVisible SetPoint ClearAllPoints GetPoint SetAllPoints SetWidth GetWidth
  SetHeight GetHeight SetSize GetParent SetParent SetAlpha GetAlpha EnableMouse EnableMouseWheel SetScript GetScript HookScript
  IsMouseOver GetObjectType CreateFontString CreateTexture RegisterEvent UnregisterEvent UnregisterAllEvents SetFrameStrata
  SetFrameLevel GetFrameLevel SetToplevel SetClampedToScreen SetMovable RegisterForDrag StartMoving StopMovingOrSizing
  GetChildren SetBackdrop SetBackdropColor SetBackdropBorderColor Raise RegisterForClicks Click SetEnabled IsEnabled Enable
  Disable SetText GetText SetFont GetFont SetFontObject GetFontObject SetJustifyH SetJustifyV SetWordWrap SetMaxLines
  SetTextColor GetTextColor GetUnboundedStringWidth GetStringWidth GetStringHeight SetSpacing SetTexture SetAtlas
  SetColorTexture SetVertexColor SetTexCoord SetDesaturated SetAutoFocus SetTextInsets SetMultiLine SetMaxLetters
  HasFocus SetFocus ClearFocus Insert SetOrientation SetThumbTexture SetMinMaxValues GetMinMaxValues SetValueStep
  SetObeyStepOnDrag SetValue GetValue]]):gmatch("%S+") do VALID[name] = true end

local Widget = {}
local function strictIndex(self, key)
  local v = Widget[key]
  if v ~= nil then return v end
  if type(key) == "string" and key:match("^[A-Z]") and not VALID[key] then
    error("unknown widget method " .. key, 2)
  end
  if type(key) == "string" and key:match("^[A-Z]") then return function() end end
  return nil
end
local META = { __index = strictIndex }
allFrames = {}
local function newWidget(kind, parent)
  local w = setmetatable({ kind = kind, parent = parent, shown = true, scripts = {}, points = {}, children = {} }, META)
  if parent and parent.children then table.insert(parent.children, w) end
  table.insert(allFrames, w)
  return w
end
function Widget:Show() local was = self.shown; self.shown = true; if not was and self.scripts.OnShow then self.scripts.OnShow(self) end end
function Widget:Hide() local was = self.shown; self.shown = false; if was and self.scripts.OnHide then self.scripts.OnHide(self) end end
function Widget:SetShown(v) if v then self:Show() else self:Hide() end end
function Widget:IsShown() return self.shown end
function Widget:IsVisible()
  local w = self
  while w do if not w.shown then return false end w = w.parent end
  return true
end
function Widget:SetPoint(p, rel, rp, x, y)
  if type(rel) == "number" then rel, rp, x, y = self.parent, p, rel, rp end
  for i, q in ipairs(self.points) do if q[1] == p then table.remove(self.points, i) break end end
  table.insert(self.points, { p, rel or self.parent, rp or p, x or 0, y or 0 })
end
function Widget:ClearAllPoints() self.points = {} end
function Widget:GetPoint(i) local q = self.points[i or 1]; if q then return table.unpack(q) end end
function Widget:SetWidth(w) self.width = w end
function Widget:GetWidth() return self.width or 0 end
function Widget:SetHeight(h) self.height = h end
function Widget:GetHeight() return self.height or 0 end
function Widget:SetSize(w, h) self.width, self.height = w, h end
function Widget:GetParent() return self.parent end
function Widget:SetScript(k, fn) self.scripts[k] = fn end
function Widget:GetScript(k) return self.scripts[k] end
function Widget:HookScript(k, fn)
  local old = self.scripts[k]
  self.scripts[k] = function(...) if old then old(...) end fn(...) end
end
function Widget:GetFrameLevel() return self.level or 1 end
function Widget:SetFrameLevel(l) self.level = l end
function Widget:CreateFontString(_, _, font) local f = newWidget("FontString", self); f.font = font; return f end
function Widget:CreateTexture() return newWidget("Texture", self) end
function Widget:RegisterEvent(e) self.events = self.events or {}; self.events[e] = true end
function Widget:UnregisterEvent(e) if self.events then self.events[e] = nil end end
function Widget:UnregisterAllEvents() self.events = {} end
function Widget:GetChildren() return table.unpack(self.children) end
function Widget:SetBackdrop(b) self.backdrop = b end
function Widget:RegisterForClicks(...) self.clicks = { ... } end
function Widget:Click(button) if self.scripts.OnClick then self.scripts.OnClick(self, button or "LeftButton") end end
function Widget:SetText(t) self.text = t; if self.kind == "EditBox" and self.scripts.OnTextChanged then self.scripts.OnTextChanged(self, true) end end
function Widget:GetText() return self.text end
function Widget:GetFont() return "Fonts\\FRIZQT__.TTF", 12, "" end
function Widget:GetUnboundedStringWidth()
  local plain = (self.text or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", "XX"):gsub("||", "|")
  return #plain * 6
end
function Widget:GetStringWidth() return self:GetUnboundedStringWidth() end
function Widget:SetTexture(f) self.file, self.atlas = f, nil end
function Widget:SetAtlas(a) self.atlas, self.file = a, nil end
function Widget:SetAlpha(a) self.alpha = a end
function Widget:HasFocus() return self.focus == true end
function Widget:SetFocus() self.focus = true; if self.scripts.OnEditFocusGained then self.scripts.OnEditFocusGained(self) end end
function Widget:ClearFocus() if self.focus then self.focus = false; if self.scripts.OnEditFocusLost then self.scripts.OnEditFocusLost(self) end end end
function Widget:SetMinMaxValues(a, b) self.min, self.max = a, b end
function Widget:GetMinMaxValues() return self.min or 0, self.max or 0 end
function Widget:SetValue(v)
  v = math.max(self.min or 0, math.min(self.max or 0, v))
  local changed = self.value ~= v
  self.value = v
  if changed and self.scripts.OnValueChanged then self.scripts.OnValueChanged(self, v) end
end
function Widget:GetValue() return self.value or 0 end
function Widget:IsMouseOver() return false end

BackdropTemplateMixin = {}
function Mixin(obj, ...) for _, m in ipairs({ ... }) do for k, v in pairs(m) do obj[k] = v end end return obj end
named = {}
function CreateFrame(kind, name, parent, template)
  local f = newWidget(kind, parent)
  f.template = template
  if name then _G[name] = f; named[name] = f end
  return f
end
function FireEvent(event, ...)
  local list = {}
  for _, f in ipairs(allFrames) do if f.events and f.events[event] and f.scripts.OnEvent then list[#list+1] = f end end
  for _, f in ipairs(list) do f.scripts.OnEvent(f, event, ...) end
end
function hooksecurefunc(tbl, name, fn)
  if type(tbl) == "string" then tbl, name, fn = _G, tbl, name end
  local orig = tbl[name]
  tbl[name] = function(...) local r = table.pack(orig(...)); fn(...); return table.unpack(r, 1, r.n) end
end
timers = {}
C_Timer = { After = function(_, fn) table.insert(timers, fn) end, NewTicker = function(_, fn) return {} end }
inGuild, lockdown = true, false
function IsInGuild() return inGuild end
C_ChatInfo = { InChatMessagingLockdown = function() return lockdown end }

---------------------------------------------------------------- fake libraries
netOut, commHandlers = {}, {}
local libs = {}
libs["LibDataBroker-1.1"] = { objects = {},
  NewDataObject = function(self, name, obj) self.objects[name] = obj; return obj end,
  GetDataObjectByName = function(self, name) return self.objects[name] end }
libs["LibDBIcon-1.0"] = { registered = {},
  Register = function(self, name, obj, db) self.registered[name] = { obj = obj, db = db, shown = not db.hide } end,
  Show = function(self, name) self.registered[name].shown = true end,
  Hide = function(self, name) self.registered[name].shown = false end }
libs["AceComm-3.0"] = { Embed = function(_, target)
  function target:RegisterComm(prefix, fn) commHandlers[prefix] = fn end
  function target:SendCommMessage(prefix, text, dist, to, prio)
    assert(prio == "BULK" or prio == "NORMAL" or prio == "ALERT")
    table.insert(netOut, { prefix = prefix, text = text, dist = dist })
  end
end }
LibStub = setmetatable({}, { __call = function(_, name, silent)
  local lib = libs[name]
  if not lib and not silent then error("no library " .. name) end
  return lib
end })
function Deliver(prefix, text, dist, sender) local fn = commHandlers[prefix]; if fn then fn(prefix, text, dist, sender) end end
function TakeOut() local out = netOut; netOut = {}; return out end
function RunTimers() local list = timers; timers = {}; for _, fn in ipairs(list) do fn() end end

---------------------------------------------------------------- tooltip, menus, popups
GameTooltip = newWidget("GameTooltip", nil)
GameTooltip.lines = {}
function GameTooltip:SetOwner(o) self.owner = o; self.lines = {} end
function GameTooltip:SetText(t) self.lines = { t } end
function GameTooltip:AddLine(t) table.insert(self.lines, t) end
function GameTooltip:AddDoubleLine(a, b) table.insert(self.lines, a .. " || " .. b) end
function GameTooltip:IsOwned(o) return self.owner == o end
function GameTooltip:GetUnit() return self.unitName, self.unit end
function GameTooltip:ClearLines() self.lines = {} end
function GameTooltip:AddTexture() end
function TooltipText(tt) return table.concat(tt.lines or {}, "\n") end

local function newMenu()
  local m = { items = {} }
  function m:CreateTitle(t) table.insert(self.items, { kind = "title", text = t }) end
  function m:CreateDivider() table.insert(self.items, { kind = "divider" }) end
  function m:CreateButton(t, fn) local sub = newMenu(); sub.kind = "button"; sub.text = t; sub.fn = fn; table.insert(self.items, sub); return sub end
  function m:CreateRadio(t, isSel, setSel, data) local it = { kind = "radio", text = t, isSel = function() return isSel(data) end, select = function() setSel(data) end }; table.insert(self.items, it); return it end
  function m:CreateCheckbox(t, isSel, setSel, data) local it = { kind = "check", text = t, isSel = function() return isSel(data) end, select = function() setSel(data) end }; table.insert(self.items, it); return it end
  return m
end
function FindItem(menu, pattern)
  for _, it in ipairs(menu.items) do if it.text and it.text:find(pattern) then return it end end
end
MenuUtil = { CreateContextMenu = function(owner, gen) local root = newMenu(); gen(owner, root); LastMenu = root; return root end }
menuMods = {}
Menu = { ModifyMenu = function(tag, fn) menuMods[tag] = fn end }
postCalls = {}
Enum = { TooltipDataType = { Unit = 2 } }
TooltipDataProcessor = { AddTooltipPostCall = function(kind, fn) postCalls[kind] = fn end }
StaticPopupDialogs = {}
function StaticPopup_Show(which, a, b, data) LastPopup = { which = which, a = a, data = data } end
calls = {}
function ChatFrame_SendTell(name) calls.tell = name end
C_PartyInfo = { InviteUnit = function(name) calls.invite = name end }
C_FriendList = { AddFriend = function(name, note) calls.friend = name; calls.friendNote = note end }

---------------------------------------------------------------- units and group
units = {}       -- unit -> { first, surname, class, level, role }
grouped, raid = false, false
instance = nil   -- { name, kind }
zone = "Eastern Plaguelands"
function UnitExists(u) return u == "player" or units[u] ~= nil end
function UnitIsUnit(a, b) return a == b end
function UnitIsPlayer(u) return UnitExists(u) end
ME = { "Aldric", "Stone" }
function UnitName(u)
  if u == "player" then return ME[1], ME[2] end
  local x = units[u]; if x then return x[1], x[2] end
end
function UnitClass(u) local x = units[u]; if x then return x[3], x[3] end; if u == "player" then return "Paladin", "PALADIN" end end
function UnitLevel(u) local x = units[u]; return x and x[4] or 60 end
function UnitGroupRolesAssigned(u) local x = units[u]; return x and x[5] or "NONE" end
function IsInGroup() return grouped end
CLOCK = 1000
function GetTime() return CLOCK end
function UnitGUID(u)
  if u == "player" then return "Player-me" end
  local x = units[u]; if x then return "Player-" .. x[1] .. x[2] end
end
inspectRange = {}      -- unit -> true when in inspect range
inspectCalls, cleared = {}, 0
function CanInspect(u) return UnitExists(u) end
function CheckInteractDistance(u, i) return inspectRange[u] == true end
function NotifyInspect(u) table.insert(inspectCalls, u) end
function ClearInspectPlayer() cleared = cleared + 1 end
ITEMS = {}             -- link -> { quality, level, equipLoc }
unitGear = {}          -- unit -> { [slot] = link }
function GetInventoryItemLink(u, slot) local g = unitGear[u]; return g and g[slot] end
function GetInventoryItemID(u, slot) local g = unitGear[u]; return g and g[slot] and 1 or nil end
function GetItemInfo(link) local i = ITEMS[link]; if i then return link, link, i[1], i[2], 1, "", "", 1, i[3] end end
C_Item = { GetItemInfo = GetItemInfo, RequestLoadItemDataByID = function() end }
-- Gives a unit a full set: every slot the same quality and item level.
function GiveGear(u, quality, level)
  local locs = { [1] = "INVTYPE_HEAD", [2] = "INVTYPE_NECK", [3] = "INVTYPE_SHOULDER", [5] = "INVTYPE_CHEST",
    [6] = "INVTYPE_WAIST", [7] = "INVTYPE_LEGS", [8] = "INVTYPE_FEET", [9] = "INVTYPE_WRIST", [10] = "INVTYPE_HAND",
    [11] = "INVTYPE_FINGER", [12] = "INVTYPE_FINGER", [13] = "INVTYPE_TRINKET", [14] = "INVTYPE_TRINKET",
    [15] = "INVTYPE_CLOAK", [16] = "INVTYPE_2HWEAPON", [18] = "INVTYPE_RANGED" }
  unitGear[u] = {}
  for slot, loc in pairs(locs) do
    local link = "item:" .. u .. ":" .. slot .. ":" .. level
    ITEMS[link] = { quality, level, loc }
    unitGear[u][slot] = link
  end
end
function IsInRaid() return raid end
function GetNumGroupMembers() local n = 1; for _ in pairs(units) do n = n + 1 end; return grouped and n or 0 end
function GetNumSubgroupMembers() local n = 0; for _ in pairs(units) do n = n + 1 end; return grouped and n or 0 end
function IsInInstance() if instance then return true, instance[2] end return false, "none" end
function GetInstanceInfo() if instance then return instance[1], instance[2] end return zone, "none" end
function GetRealZoneText() return instance and instance[1] or zone end
function GetZoneText() return GetRealZoneText() end

---------------------------------------------------------------- host mock (LFG - How It Should Be 1.9.12)
function MakeHost()
  LFGEnhanced = {}
  local addon = LFGEnhanced
  addon.Locale = { map = {} }                                   -- Locale.lua: translated or the key
  function addon.Locale.Text(key) return addon.Locale.map[key] or key end
  function addon.CreateRoleBadge(parent, size) return CreateFrame("Frame", nil, parent) end
  function addon.PopulateListingTooltip(tooltip, entry)        -- Details.lua
    tooltip:ClearLines(); tooltip:SetText("Player location"); tooltip:AddLine("Stratholme")
    if entry.bosses then
      tooltip:AddLine(" ")
      tooltip:AddLine("Bosses defeated: 1", 1, 0.82, 0)
      tooltip:AddLine("Baron Rivendare", 1, 0.2, 0.2, true)
    end
    if entry.name and not entry.isWhisper and not entry.isDelisted then
      tooltip:AddLine(" ")
      if entry.fail then error("host tooltip broke") end
      if not entry.hasSelf then
        tooltip:AddLine(addon.Locale.Text(entry.isGroup and "Shift + click to request invite" or "Shift + click to invite"), 0.6, 0.6, 0.6)
        tooltip:AddLine(addon.Locale.Text("Ctrl + click to hide listing"), 0.6, 0.6, 0.6)
      end
      tooltip:AddLine(addon.Locale.Text("Right click for more options"), 0.6, 0.6, 0.6)
    end
    return true
  end
  function addon.GroupRosterMemberDetails(member, level) return level and tostring(level) or "" end
  addon.MemberDetailsCaptured = addon.GroupRosterMemberDetails  -- Browse.lua: local MemberDetails = ...
  function addon.CreateListingDetails(parent, options) return { options = options } end
  -- Listings.lua CreateRow (browse or whisper)
  function addon.MakeRow(isWhisper)
    local row = CreateFrame("Button", nil, nil)
    row.name = row:CreateFontString()
    row.newPlayerFriendlyIcon = CreateFrame("Button", nil, row); row.newPlayerFriendlyIcon:SetSize(14, 14); row.newPlayerFriendlyIcon:Hide()
    if not isWhisper then row.nameClassIcon = row:CreateTexture(); row.nameClassIcon:SetSize(14, 14); row.nameClassIcon:Hide() end
    row.roleBar = CreateFrame("Frame", nil, row)
    row.isWhisper = isWhisper
    addon.CreateRoleBadge(row.roleBar, 18)
    row.nameAvailableWidth = 200
    return row
  end
  -- Listings.lua SetListing + UpdateNameIcons
  function addon.SetListing(row, entry, friendly)
    row.entry = entry
    row.name:SetText(entry and entry.name or "")
    row.newPlayerFriendlyIcon:SetShown(friendly == true)
    local reserved = friendly and 17 or 0
    local width = row.nameAvailableWidth
    if reserved > 0 then width = math.min(math.ceil(row.name:GetUnboundedStringWidth()), width - reserved) end
    row.name:SetWidth(width)
  end
end
'''

def make_runtime(first="Aldric", last="Stone", seed=1):
    rt = LuaRuntime(unpack_returned_tuples=True)
    rt.execute(MOCK)
    rt.execute('ME = { "%s", "%s" }; math.randomseed(%d)' % (first, last, seed))
    return rt

lua = make_runtime()
G = lua.globals()

def load_addon(ns_table=None, rt=None):
    rt = rt or lua
    ns = ns_table or rt.table()
    for name in files:
        chunk = rt.eval("function(src, name) local f, err = load(src, '@' .. name); if not f then error(err) end; return f end")(sources[name], name)
        chunk("LFG_PlayerNotes", ns)
    return ns

def check(cond, msg):
    if not cond:
        raise AssertionError(msg)
    print("  ok -", msg)

def run(code):
    return lua.execute(code)

# ---------------------------------------------------------------- 1. load + journal import
print("1. load, login, ForeverDungeonJournal import")
run('''
MakeHost()
ForeverDungeonJournalCharacterDB = { runLog = { runs = {
  { created = NOW - 86400 * 3, instanceName = "Blackfathom Deeps", party = { ["Tilly-Brook"] = "WARLOCK", ["Aldric-Stone"] = "PALADIN", ["Oren-Vale"] = "DRUID" } },
  { created = NOW - 86400, dungeon = "Stratholme", party = { ["Tilly-Brook"] = "WARLOCK", ["Aldric-Stone"] = "PALADIN" } },
} } }
''')
ns = load_addon()
G.ns = ns
run('FireEvent("ADDON_LOADED", "LFG_PlayerNotes"); FireEvent("PLAYER_LOGIN"); RunTimers()')
check(ns.me == "Aldric Stone", "own name is 'First Last'")
check(lua.eval('ns.db.players["tilly brook"] ~= nil and ns.db.players["tilly brook"].count == 2'), "journal: Tilly Brook imported with 2 runs")
check(lua.eval('ns.db.players["aldric stone"] == nil'), "journal: own character skipped")
check(lua.eval('ns.db.players["oren vale"].runs[1].place == "Blackfathom Deeps"'), "journal: place from instanceName")
check(lua.eval('ns.db.players["tilly brook"].class == "WARLOCK"'), "journal: class kept")
check(lua.eval('ns.Tracker:ImportJournal(false) == 0'), "journal: second import adds nothing")
check(any("imported 3 group entries" in str(p) for p in G.printed.values()), "journal: chat note printed")

# ---------------------------------------------------------------- 2. group tracking + dungeon prompt
print("2. group tracking and the rating prompt")
run('''
grouped = true
units.party1 = { "Grimbold", "Axe", "WARRIOR", 60, "TANK" }
units.party2 = { "Lyra", "Dawn", "PRIEST", 59, "NONE" }
FireEvent("GROUP_ROSTER_UPDATE")
''')
check(lua.eval('ns.db.session ~= nil'), "session started")
check(lua.eval('ns.db.players["grimbold axe"].count == 1 and ns.db.players["grimbold axe"].role == "TANK"'), "member recorded with assigned role")
check(lua.eval('ns.db.players["lyra dawn"].runs[1].place == "Eastern Plaguelands"'), "run place = zone before the dungeon")
run('FireEvent("GROUP_ROSTER_UPDATE")')
check(lua.eval('ns.db.players["grimbold axe"].count == 1'), "second roster update: no extra run")
run('instance = { "Stratholme", "party" }; FireEvent("PLAYER_ENTERING_WORLD")')
check(lua.eval('ns.db.session.visit and ns.db.session.visit.name == "Stratholme"'), "dungeon visit started")
check(lua.eval('ns.db.players["lyra dawn"].runs[1].place == "Stratholme"'), "run place replaced by the dungeon")
run('units.party2 = nil; FireEvent("GROUP_ROSTER_UPDATE")')
check(lua.eval('ns.db.session.members["lyra dawn"].left ~= nil'), "leaver marked")
run('NOW = NOW + 30; instance = nil; FireEvent("ZONE_CHANGED_NEW_AREA")')
check(lua.eval('not (LFGPlayerNotesPrompt and LFGPlayerNotesPrompt:IsShown())'), "short visit (30 s): no prompt")
run('instance = { "Scholomance", "party" }; FireEvent("PLAYER_ENTERING_WORLD"); NOW = NOW + 1500; combat = true; instance = nil; FireEvent("ZONE_CHANGED_NEW_AREA")')
check(lua.eval('not (LFGPlayerNotesPrompt and LFGPlayerNotesPrompt:IsShown())'), "in combat: prompt waits")
run('combat = false; FireEvent("PLAYER_REGEN_ENABLED")')
check(lua.eval('LFGPlayerNotesPrompt and LFGPlayerNotesPrompt:IsShown()'), "after combat: prompt opens")
check(lua.eval('LFGPlayerNotesPrompt.subtitle:GetText():find("Scholomance") and LFGPlayerNotesPrompt.subtitle:GetText():find("25 min")'), "prompt subtitle names dungeon and time")
check(lua.eval('LFGPlayerNotesPrompt.version:GetText() == "LFG - Player Notes v0.1.0-test"'), "prompt header shows add-on name and version")
check(lua.eval('ns.db.players["grimbold axe"].runs[#ns.db.players["grimbold axe"].runs].place == "Stratholme, Scholomance"'), "two dungeons in one group are joined")

# ---------------------------------------------------------------- 3. prompt interactions
print("3. prompt clicks")
run('''
local frame = LFGPlayerNotesPrompt
promptRow = nil
for _, child in ipairs({ frame:GetChildren() }) do
  if child.ratings and child.member and child.member.key == "grimbold axe" then promptRow = child end
end
''')
check(lua.eval('promptRow ~= nil'), "row for Grimbold Axe")
run('promptRow.ratings[4]:Click()')
check(lua.eval('ns.db.players["grimbold axe"].rating == 4 and promptRow.ratings[4].selected'), "Great saved and shown")
run('promptRow.ratings[4]:Click()')
check(lua.eval('ns.db.players["grimbold axe"].rating == nil'), "second click clears")
check(lua.eval('promptRow.roles[1].selected and not ns.db.players["grimbold axe"].roleSet'), "assigned role pre-selected")
run('promptRow.roles[1]:Click()')
check(lua.eval('ns.db.players["grimbold axe"].role == nil'), "click on the selected role clears it")
run('promptRow.ratings[1]:Click(); promptRow.roles[1]:Click()')
check(lua.eval('ns.db.players["grimbold axe"].rating == 1 and ns.db.players["grimbold axe"].role == "TANK" and ns.db.players["grimbold axe"].roleSet'), "Avoid + Tank")
run('promptRow.tagsButton:Click(); FindItem(LastMenu, "Ninja"):select()')
check(lua.eval('ns.db.players["grimbold axe"].tags.ninja == true and promptRow.tagsButton.label:GetText() == "Tags (1)"'), "tag via menu")
run('promptRow.noteButton:Click()')
check(lua.eval('LFGPlayerNotesList:IsShown()'), "Note opens the player list")
check(lua.eval('LFGPlayerNotesList.version:GetText() == "v0.1.0-test"'), "list header shows the version")

# ---------------------------------------------------------------- 4. list window
print("4. player list")
run('''
listRows, detailPanel = {}, nil
local function walk(f)
  for _, c in ipairs({ f:GetChildren() }) do
    if c.icon and c.last then table.insert(listRows, c) end
    if c.ratings and c.chips then detailPanel = c end
    walk(c)
  end
end
walk(LFGPlayerNotesList)
for _, c in ipairs(allFrames) do if c.chips and c.note then detailPanel = c end end
''')
check(lua.eval("#listRows == 21"), "21 list rows")
check(lua.eval('listRows[1].entry ~= nil'), "list filled")
check(lua.eval('detailPanel ~= nil and detailPanel.name:GetText():find("Grimbold Axe")'), "detail shows the selected player")
check(lua.eval('detailPanel.note:HasFocus()'), "note box focused")
run('detailPanel.note:SetText("ninja-looted the Felstriker"); detailPanel.note:ClearFocus()')
check(lua.eval('ns.db.players["grimbold axe"].note == "ninja-looted the Felstriker"'), "note saved on focus loss")
run('detailPanel.chips[2]:Click()')
check(lua.eval('ns.db.players["grimbold axe"].tags.friendly == true'), "chip toggles a tag")
run('detailPanel.ratings[3]:Click()')
check(lua.eval('ns.db.players["grimbold axe"].rating == 3'), "detail rating click")
run('LFGPlayerNotesList.search:SetText("felstriker")')
check(lua.eval('listRows[1].entry and listRows[1].entry.key == "grimbold axe" and not listRows[2].entry'), "search finds the note")
run('LFGPlayerNotesList.search:SetText("")')
run('LFGPlayerNotesList.filterButton:Click(); FindItem(LastMenu, "Not rated"):select()')
check(lua.eval('listRows[1].entry and listRows[1].entry.p.rating == nil'), "filter: not rated")
run('LFGPlayerNotesList.filterButton:Click(); FindItem(LastMenu, "All players"):select()')
run('LFGPlayerNotesList.classButton:Click(); FindItem(LastMenu, "Warrior"):select()')
check(lua.eval('listRows[1].entry and listRows[1].entry.p.class == "WARRIOR" and (not listRows[2].entry or listRows[2].entry.p.class == "WARRIOR")'), "class filter: only warriors")
check(lua.eval('LFGPlayerNotesList.classButton.label:GetText():find("Warrior")'), "class button names the class")
run('LFGPlayerNotesList.classButton:Click(); FindItem(LastMenu, "Priest"):select()')
check(lua.eval('LFGPlayerNotesList.classButton.label:GetText():find("2 selected")'), "two classes ticked")
run('LFGPlayerNotesList.classButton:Click("RightButton")')
check(lua.eval('LFGPlayerNotesList.classButton.label:GetText() == "Class: All" and listRows[3].entry ~= nil'), "right-click resets the class filter")
run('LFGPlayerNotesList.classButton:Click(); FindItem(LastMenu, "Warrior"):select(); LFGPlayerNotesList.classButton:Click(); FindItem(LastMenu, "All classes"):select()')
check(lua.eval('LFGPlayerNotesList.classButton.label:GetText() == "Class: All"'), "'All classes' resets too")
run('LFGPlayerNotesList.sortButton:Click(); FindItem(LastMenu, "Rating"):select()')
check(lua.eval('listRows[1].entry.key == "grimbold axe"'), "sort by rating")
run('listRows[1]:Click("RightButton")')
run('FindItem(LastMenu, "Whisper").fn(); FindItem(LastMenu, "Invite").fn(); FindItem(LastMenu, "Add Friend").fn()')
check(lua.eval('calls.tell == "Grimbold Axe" and calls.invite == "Grimbold Axe" and calls.friend == "Grimbold Axe" and calls.friendNote == "LFG: Good"'), "whisper, invite, add friend use 'First Last'")
check(lua.eval('LFGPlayerNotesList.footer:GetText():find("rated")'), "footer count")
run('ns.List:Open("Fresh Face", true)')
check(lua.eval('ns.db.players["fresh face"] ~= nil'), "add a player by name")
run('ns.List:Open("Aldric Stone", true)')
check(lua.eval('ns.db.players["aldric stone"] == nil'), "own character cannot be added")
run('StaticPopupDialogs.LFG_PLAYER_NOTES_DELETE.OnAccept(nil, "Fresh Face")')
check(lua.eval('ns.db.players["fresh face"] == nil'), "delete")
run('LFGPlayerNotesList.close:Click()')

# ---------------------------------------------------------------- 5. LFG host integration
print("5. LFG - How It Should Be")
run('''
row = LFGEnhanced.MakeRow(false)
LFGEnhanced.SetListing(row, { name = "Somebody Else-Realm", leader = { name = "Somebody Else" },
  members = { { name = "Somebody Else", isLeader = true }, { name = "Grimbold Axe" }, { name = "Tilly Brook" } } }, true)
''')
check(lua.eval('row.lfgPlayerNotes ~= nil and row.lfgPlayerNotes:IsShown()'), "badge on a group row with known members")
check(lua.eval('row.lfgPlayerNotes.item.p.name == "Grimbold Axe"'), "badge shows the best-rated member (leader unknown)")
check(lua.eval('row.lfgPlayerNotes:GetPoint(1) == "LEFT" and select(2, row.lfgPlayerNotes:GetPoint(1)) == row.newPlayerFriendlyIcon'), "badge after the host's name icon")
check(lua.eval('row.name:GetWidth() <= 200 - 17 - 18'), "name shrunk to leave room")
run('ns.SetRating("Tilly Brook", 1)')
check(lua.eval('row.lfgPlayerNotes.item.p.name == "Tilly Brook" and row.lfgPlayerNotes.icon.file:find("NotReady")'), "an Avoid member wins and rows refresh on change")
run('row.lfgPlayerNotes.scripts.OnEnter(row.lfgPlayerNotes)')
check(lua.eval('TooltipText(GameTooltip):find("Tilly Brook") and TooltipText(GameTooltip):find("Grimbold Axe")'), "badge tooltip lists known members")
run('row.lfgPlayerNotes:Click("RightButton"); FindItem(LastMenu, "Great"):select()')
check(lua.eval('ns.db.players["tilly brook"].rating == 4'), "right-click rates")
run('LFGEnhanced.SetListing(row, { name = "Nobody Known", members = { { name = "Nobody Known" } } }, false)')
check(lua.eval('not row.lfgPlayerNotes:IsShown()'), "no badge for strangers")
run('wrow = LFGEnhanced.MakeRow(true); LFGEnhanced.SetListing(wrow, { name = "Lyra Dawn", isWhisper = true }, false)')
check(lua.eval('wrow.lfgPlayerNotes:IsShown() and wrow.lfgPlayerNotes.icon.file:find("Gray")'), "whisper row: unrated player gets the grey dot")
run('ns.SetSetting("showSeen", false)')
check(lua.eval('not wrow.lfgPlayerNotes:IsShown()'), "grey dot follows the setting")
run('ns.SetSetting("showSeen", true)')
run('''
hostAddLine, hostAddDouble = rawget(GameTooltip, "AddLine"), rawget(GameTooltip, "AddDoubleLine")
-- host in another language: the hints are matched in that language
LFGEnhanced.Locale.map = { ["Shift + click to request invite"] = "Umschalt + Klick: Einladung anfragen",
  ["Ctrl + click to hide listing"] = "Strg + Klick: ausblenden", ["Right click for more options"] = "Rechtsklick: mehr Optionen" }
function TipIndex(text) for i, l in ipairs(GameTooltip.lines) do if l == text then return i end end end
function TipLast() return GameTooltip.lines[#GameTooltip.lines] end
function TipShow(entry)
  GameTooltip:ClearLines()
  return LFGEnhanced.PopulateListingTooltip(GameTooltip, entry)
end
known = { { name = "Grimbold Axe", isLeader = true } }
TipShow({ name = "Grimbold Axe", isGroup = true, bosses = true, members = known })
''')
check(lua.eval('TooltipText(GameTooltip):find("Played with") and TooltipText(GameTooltip):find("Good")'), "host tooltip gets a Played with section")
check(lua.eval('TipIndex("Played with") > TipIndex("Baron Rivendare") and TipIndex("Played with") < TipIndex("Umschalt + Klick: Einladung anfragen")'),
      "Played with sits between the host's info and its click hints (translated hints)")
check(lua.eval('GameTooltip.lines[TipIndex("Umschalt + Klick: Einladung anfragen") - 1] == " " and GameTooltip.lines[TipIndex("Played with") - 1] == " "'),
      "blank line kept before the hints and before Played with")
check(lua.eval('TipLast() == "Rechtsklick: mehr Optionen" and GameTooltip.lines[TipIndex("Bosses defeated: 1") - 1] == " "'),
      "hints stay last, the earlier blank line stays in place")
check(lua.eval('rawget(GameTooltip, "AddLine") == hostAddLine and rawget(GameTooltip, "AddDoubleLine") == hostAddDouble'), "tooltip line methods restored")
run('LFGEnhanced.Locale.map = {}; TipShow({ name = "Grimbold Axe", hasSelf = true, members = known })')
check(lua.eval('TipIndex("Played with") < TipIndex("Right click for more options") and TipLast() == "Right click for more options"'),
      "own listing: Played with before the only hint (English)")
run('TipShow({ name = "Grimbold Axe", isWhisper = true, bosses = true, members = known })')
check(lua.eval('TipIndex("Played with") == TipIndex("Baron Rivendare") + 2 and GameTooltip.lines[TipIndex("Played with") - 1] == " " and not TipIndex("Right click for more options")'),
      "no hints (whisper): Played with at the end as before")
run('TipShow({ name = "Stranger Danger", members = { { name = "Stranger Danger", isLeader = true } } })')
check(lua.eval('TooltipText(GameTooltip) == "Player location\\nStratholme\\n \\nShift + click to invite\\nCtrl + click to hide listing\\nRight click for more options"'),
      "strangers: host tooltip unchanged")
run('tipOk, tipErr = pcall(TipShow, { name = "Grimbold Axe", fail = true, members = known })')
check(lua.eval('not tipOk and tostring(tipErr):find("host tooltip broke") and rawget(GameTooltip, "AddLine") == hostAddLine'),
      "host error passes through, methods restored")
run('details = LFGEnhanced.CreateListingDetails(nil, { memberDetails = LFGEnhanced.MemberDetailsCaptured })')
check(lua.eval('details.options.memberDetails({ name = "Grimbold Axe" }, 60):find("^60 |T")'), "details roster: icon after level")
check(lua.eval('details.options.memberDetails({ name = "Stranger Danger" }, 60) == "60"'), "details roster: strangers unchanged")
check(lua.eval('LFGEnhanced.GroupRosterMemberDetails({ name = "Tilly Brook" }):find("UI%-RaidTargetingIcon_1")'), "invite popup: icon")

# ---------------------------------------------------------------- 6. unit tooltip + menus
print("6. unit tooltip and right-click menu")
run('GameTooltip:SetOwner(nil); GameTooltip.unit = "party1"; postCalls[2](GameTooltip)')
check(lua.eval('TooltipText(GameTooltip):find("Good") and TooltipText(GameTooltip):find("Felstriker")'), "unit tooltip line + note")
run('root = { items = {} }; setmetatable(root, { __index = MenuUtil }); root = (function() local r; MenuUtil.CreateContextMenu(nil, function(_, x) r = x end); return r end)()')
run('menuMods.MENU_UNIT_PARTY(nil, root, { unit = "party1" })')
check(lua.eval('FindItem(root, "LFG Notes") ~= nil'), "menu entry on party unit")
run('FindItem(FindItem(root, "LFG Notes"), "Avoid").select()')
check(lua.eval('ns.db.players["grimbold axe"].rating == 1'), "menu radio rates")
run('root2 = (function() local r; MenuUtil.CreateContextMenu(nil, function(_, x) r = x end); return r end)(); menuMods.MENU_UNIT_FRIEND(nil, root2, { name = "Shortname" })')
check(lua.eval('FindItem(root2, "LFG Notes") == nil'), "no entry for a first name without surname")
run('root3 = (function() local r; MenuUtil.CreateContextMenu(nil, function(_, x) r = x end); return r end)(); menuMods.MENU_UNIT_FRIEND(nil, root3, { chatTarget = "Lyra Dawn-Realm" })')
check(lua.eval('FindItem(root3, "LFG Notes") ~= nil'), "entry from chat target")

# ---------------------------------------------------------------- 7. slash commands
print("7. slash commands")
run('SlashCmdList.LFGPLAYERNOTES("")')
check(lua.eval('LFGPlayerNotesList:IsShown()'), "/lfgnotes opens the list")
run('SlashCmdList.LFGPLAYERNOTES("")')
check(lua.eval('not LFGPlayerNotesList:IsShown()'), "/lfgnotes closes it")
run('LFGPlayerNotesPrompt:Hide(); SlashCmdList.LFGPLAYERNOTES("rate")')
check(lua.eval('LFGPlayerNotesPrompt:IsShown()'), "/lfgnotes rate")
run('SlashCmdList.LFGPLAYERNOTES("lyra dawn")')
check(lua.eval('LFGPlayerNotesList:IsShown()'), "/lfgnotes <name>")

# ---------------------------------------------------------------- 8. reload in a group, then group ends
print("8. /reload keeps the group")
saved = lua.eval('LFG_PlayerNotesDB')
run('''
saved = LFG_PlayerNotesDB
allFrames = {}
timers = {}
for n in pairs(named) do _G[n] = nil end
LibStub("LibDataBroker-1.1").objects = {}; LibStub("LibDBIcon-1.0").registered = {}; commHandlers = {}
named = {}
UISpecialFrames = {}
MakeHost()
LFG_PlayerNotesDB = saved
instance = { "Stratholme", "party" }
units.party2 = { "Lyra", "Dawn", "PRIEST", 59, "NONE" }
''')
ns2 = load_addon()
G.ns = ns2
run('FireEvent("ADDON_LOADED", "LFG_PlayerNotes"); FireEvent("PLAYER_LOGIN"); FireEvent("PLAYER_ENTERING_WORLD"); RunTimers()')
check(lua.eval('ns.db.session ~= nil and not ns.db.session.restored'), "session continues after reload")
check(lua.eval('ns.db.players["grimbold axe"].count == 1'), "no duplicate run after reload")
run('NOW = NOW + 900; grouped = false; units = {}; FireEvent("GROUP_ROSTER_UPDATE")')
check(lua.eval('ns.db.session == nil and ns.db.lastGroup ~= nil'), "group ended: last group kept")
check(lua.eval('LFGPlayerNotesPrompt and LFGPlayerNotesPrompt:IsShown()'), "group ended inside the dungeon: prompt")

print("9. stale group after logout: no popup")
run('''
saved = LFG_PlayerNotesDB
saved.session = { id = NOW - 5000, members = { ["lyra dawn"] = { name = "Lyra Dawn" } },
  visit = { name = "Stratholme", kind = "party", enter = NOW - 4000, members = { ["lyra dawn"] = true } } }
allFrames = {}
timers = {}
for n in pairs(named) do _G[n] = nil end
LibStub("LibDataBroker-1.1").objects = {}; LibStub("LibDBIcon-1.0").registered = {}; commHandlers = {}
named = {}
UISpecialFrames = {}
MakeHost()
LFG_PlayerNotesDB = saved
instance = nil
grouped = false
''')
ns3 = load_addon()
G.ns = ns3
run('FireEvent("ADDON_LOADED", "LFG_PlayerNotes"); FireEvent("PLAYER_LOGIN"); FireEvent("PLAYER_ENTERING_WORLD"); RunTimers()')
check(lua.eval('ns.db.session == nil'), "stale session closed")
check(lua.eval('not (LFGPlayerNotesPrompt and LFGPlayerNotesPrompt:IsShown())'), "no popup at login")
check(lua.eval('ns.db.lastGroup and ns.db.lastGroup.members[1].name == "Lyra Dawn"'), "still rateable via /lfgnotes rate")

errors = lua.eval('LFG_PlayerNotes_LastError')
check(errors is None, "no addon errors reported (" + str(errors) + ")")

# ---------------------------------------------------------------- 10. minimap button
print("10. minimap button")
check(lua.eval('LibStub("LibDBIcon-1.0").registered.LFG_PlayerNotes ~= nil'), "LibDBIcon button registered")
run('obj = LibStub("LibDataBroker-1.1").objects.LFG_PlayerNotes; ns.List:Toggle(); LFGPlayerNotesList:Hide(); obj.OnClick(nil, "LeftButton")')
check(lua.eval('LFGPlayerNotesList:IsShown()'), "left-click opens the list")
run('obj.OnClick(nil, "LeftButton")')
check(lua.eval('not LFGPlayerNotesList:IsShown()'), "left-click again closes it")
run('obj.OnClick(nil, "RightButton")')
check(lua.eval('FindItem(LastMenu, "rate current") ~= nil and FindItem(LastMenu, "Guild sync") ~= nil and FindItem(LastMenu, "^Settings") ~= nil'), "right-click menu: check/rate group, guild sync, settings")
run('tt = { lines = {}, AddLine = function(self, t) table.insert(self.lines, t) end }; obj.OnTooltipShow(tt)')
check(lua.eval('TooltipText(tt):find("players") and TooltipText(tt):find("Guild")'), "tooltip shows counts and guild status")
run('FindItem(LastMenu, "Hide minimap").fn()')
check(lua.eval('ns.db.minimap.hide == true and not LibStub("LibDBIcon-1.0").registered.LFG_PlayerNotes.shown'), "hide from the menu")
run('SlashCmdList.LFGPLAYERNOTES("minimap")')
check(lua.eval('ns.db.minimap.hide == false and LibStub("LibDBIcon-1.0").registered.LFG_PlayerNotes.shown'), "/lfgnotes minimap brings it back")

# ---------------------------------------------------------------- 11. guild sync between two players
print("11. guild sync (two players)")
A = make_runtime("Aldric", "Stone", 11)
B = make_runtime("Bren", "Harrow", 22)
for rt in (A, B):
    rt.execute('MakeHost()')
    rt.globals().ns = load_addon(rt=rt)
    rt.execute('FireEvent("ADDON_LOADED", "LFG_PlayerNotes"); FireEvent("PLAYER_LOGIN")')

def pump(online_a=True, online_b=True, rounds=30):
    """Runs timers and delivers GUILD messages until nothing moves."""
    for _ in range(rounds):
        moved = False
        for rt in (A, B):
            rt.execute('RunTimers()')
        for src, dst, sender, src_on, dst_on in ((A, B, "Aldric Stone-93", online_a, online_b),
                                                 (B, A, "Bren Harrow", online_b, online_a)):
            out = list(src.eval('TakeOut()').values())
            for m in out:
                moved = True
                if src_on and dst_on:
                    dst.globals().Deliver(m.prefix, m.text, m.dist, sender)
        if not moved:
            break

A.execute('''
ns.SetRating("Tilly Brook", 4); ns.SetTag("Tilly Brook", "tactics", true); ns.SetNote("Tilly Brook", "private note")
ns.SetRating("Grim Reaper", 1); ns.SetShareNote("Grim Reaper", true); ns.SetNote("Grim Reaper", "ninja-looted~the|sword^twice")
''')
B.execute('ns.SetRating("Lyra Dawn", 3); ns.SetRole("Lyra Dawn", "HEALER")')
pump()
accA, accB = A.eval('ns.db.accountId'), B.eval('ns.db.accountId')
check(accA != accB, "different account ids")
vote = B.eval('ns.db.guild["%s"] and ns.db.guild["%s"].votes["tilly brook"]' % (accA, accA))
check(vote is not None and vote.r == 4 and vote.tg.tactics and vote.n is None, "B got A's rating and tag, not the private note")
check(B.eval('ns.db.guild["%s"].votes["grim reaper"].n' % accA) == "ninja-looted~the|sword^twice", "shared note survives ~ | ^")
check(B.eval('ns.db.guild["%s"].name' % accA) == "Aldric Stone", "author shown without the realm suffix")
check(A.eval('ns.db.guild["%s"].votes["lyra dawn"].r == 3 and ns.db.guild["%s"].votes["lyra dawn"].ro == "HEALER"' % (accB, accB)), "A got B's rating and role")
check(B.eval('ns.db.players["grim reaper"] ~= nil and ns.db.players["grim reaper"].count == 0'), "guild-only player appears in B's list")
check(B.eval('select(1, ns.Effective(ns.db.players["grim reaper"])) == 1 and select(2, ns.Effective(ns.db.players["grim reaper"]))'), "B's effective rating comes from the guild")
check(B.eval('ns.db.players["grim reaper"].rating == nil'), "guild votes never change own ratings")

# live change
A.execute('NOW = NOW + 5; ns.SetRating("Tilly Brook", 3)')
pump()
check(B.eval('ns.db.guild["%s"].votes["tilly brook"].r' % accA) == 3, "live change arrives")
# delete -> tombstone
A.execute('NOW = NOW + 5; ns.Delete("Tilly Brook")')
pump()
check(B.eval('ns.db.guild["%s"].votes["tilly brook"] == nil' % accA), "deleted rating is removed for the guild")
check(A.eval('ns.db.tombstones["tilly brook"] ~= nil'), "tombstone kept")
A.execute('NOW = NOW + 5; ns.SetRating("Tilly Brook", 2)')
check(A.eval('ns.db.tombstones["tilly brook"] == nil'), "re-rating clears the tombstone")
pump()
check(B.eval('ns.db.guild["%s"].votes["tilly brook"].r' % accA) == 2, "re-rated player is shared again")

# B offline: A rates two more, then B logs in again
A.execute('NOW = NOW + 60; ns.SetRating("Offline Guy", 4); ns.SetRating("Second Guy", 2)')
pump(online_b=False)
check(B.eval('ns.db.guild["%s"].votes["offline guy"] == nil' % accA), "nothing arrives while B is offline")
B.execute('NOW = NOW + 3600')
A.execute('NOW = NOW + 3600')
B.execute('ns.Sync:Hello()')
pump()
check(B.eval('ns.db.guild["%s"].votes["offline guy"].r == 4 and ns.db.guild["%s"].votes["second guy"].r == 2' % (accA, accA)), "catch-up after B comes back online")

# nothing new: A answers B's hello with K only
A.execute('NOW = NOW + 3600')
B.execute('NOW = NOW + 3600; ns.Sync:Hello()')
for rt in (A, B):
    rt.execute('RunTimers()')
q = list(B.eval('TakeOut()').values())
A.globals().Deliver(q[0].prefix, q[0].text, q[0].dist, "Bren Harrow")
sent = [m.text for m in A.eval('TakeOut()').values()]
check(any(t.startswith("K~") for t in sent) and not any(t.startswith("D~") for t in sent), "nothing new: A answers with K only, no records")

# ignore a guild mate
B.execute('ns.Sync:SetIgnored("%s", true)' % accA)
check(B.eval('#ns.GuildVotes(ns.db.players["grim reaper"]) == 0 and ns.Effective(ns.db.players["grim reaper"]) == nil'), "ignored guild mate's votes are hidden")
B.execute('ns.Sync:SetIgnored("%s", false)' % accA)

# LFG badge from a guild vote only
B.execute('''
brow = LFGEnhanced.MakeRow(false)
LFGEnhanced.SetListing(brow, { name = "Grim Reaper", members = { { name = "Grim Reaper", isLeader = true } } }, false)
''')
check(B.eval('brow.lfgPlayerNotes:IsShown() and brow.lfgPlayerNotes.icon.file:find("NotReady") and brow.lfgPlayerNotes.icon.alpha == 0.7'), "LFG row: guild Avoid shown (faded)")
B.execute('GameTooltip:ClearLines(); LFGEnhanced.PopulateListingTooltip(GameTooltip, { name = "Grim Reaper", members = { { name = "Grim Reaper", isLeader = true } } })')
check(B.eval('TooltipText(GameTooltip):find("Guild:") and TooltipText(GameTooltip):find("Aldric Stone") and TooltipText(GameTooltip):find("ninja")'), "tooltip names the guild mate and the shared note")
B.execute('ns.SetSetting("useGuild", false)')
check(B.eval('not brow.lfgPlayerNotes:IsShown() or brow.lfgPlayerNotes.icon.file:find("Gray")'), "guild ratings can be switched off")
B.execute('ns.SetSetting("useGuild", true)')

# share-notes setting resends notes
A.execute('NOW = NOW + 100; ns.SetNote("Second Guy", "slow but nice")')
pump()
check(B.eval('ns.db.guild["%s"].votes["second guy"].n == nil' % accA), "note not shared by default")
A.execute('NOW = NOW + 100; ns.SetSetting("shareNotes", true)')
pump()
check(B.eval('ns.db.guild["%s"].votes["second guy"].n' % accA) == "slow but nice", "switching on 'share notes' sends existing notes")

# robustness
B.execute('Deliver("LFGPN1", "D~1~zzzz~", "GUILD", "Evil Guy"); Deliver("LFGPN1", "D~1~zzzz~" .. string.rep("x", 50) .. "~a", "GUILD", "Evil Guy"); Deliver("LFGPN1", "garbage", "GUILD", "Evil Guy"); Deliver("LFGPN1", "D~1~zzzz~Bren Harrow~4~~~zz~~", "GUILD", "Evil Guy")')
check(B.eval('ns.db.guild.zzzz == nil or next(ns.db.guild.zzzz.votes) == nil'), "malformed records and votes about yourself are ignored")
B.execute('Deliver("LFGPN1", "D~1~' + accB + '~Foo Bar~4~~~zz~~", "GUILD", "Fake Me")')
check(B.eval('ns.db.guild["%s"] == nil' % accB), "messages claiming your own account are ignored")
B.execute('Deliver("LFGPN1", "D~1~yyyy~Foo Bar~4~~~zz~~", "WHISPER", "Some One")')
check(B.eval('ns.db.guild.yyyy == nil'), "only GUILD messages are used")

# lockdown queues
A.execute('lockdown = true; NOW = NOW + 10; ns.SetRating("Lock Down", 4); RunTimers()')
check(len(list(A.eval('TakeOut()').values())) == 0, "nothing sent during a chat lockdown")
A.execute('lockdown = false; NOW = NOW + 10; ns.SetRating("Lock Downtwo", 3); RunTimers()')
out = [m.text for m in A.eval('TakeOut()').values()]
check(any("Lock Down~4" in t for t in out) and any("Lock Downtwo~3" in t for t in out), "queued messages go out after the lockdown")

# ---------------------------------------------------------------- 12. gear score
print("12. gear score")
for rt in (A, B):
    rt.execute('RunTimers(); TakeOut()')
# formula: epic ilvl 66 chest (Forever epic table), rare ilvl 60 chest, green ilvl 50 feet
A.execute('ITEMS["e66"] = { 4, 66, "INVTYPE_CHEST" }; ITEMS["r60"] = { 3, 60, "INVTYPE_CHEST" }; ITEMS["g50"] = { 2, 50, "INVTYPE_FEET" }')
check(A.eval('(ns.GearScore.ItemScore("e66"))') == 75, "epic ilvl 66 chest = 75")
check(A.eval('(ns.GearScore.ItemScore("r60"))') == 61, "rare ilvl 60 chest = 61")
check(A.eval('(ns.GearScore.ItemScore("g50"))') == 29, "green ilvl 50 feet = 29")
check(A.eval('ns.GearScore.ItemScore("missing")') is None, "uncached item gives nil")

# group member comes into range -> inspected automatically
A.execute('''
grouped = true
units.party1 = { "Tor", "Grimm", "WARRIOR", 60, "TANK" }
units.party2 = { "Sela", "Moon", "PRIEST", 60, "HEALER" }
GiveGear("party1", 4, 70); GiveGear("party2", 3, 62)
FireEvent("GROUP_ROSTER_UPDATE")
''')
check(len(list(A.eval('inspectCalls').values())) == 0, "out of range: no inspect")
A.execute('inspectRange.party1 = true; inspectRange.party2 = true; CLOCK = CLOCK + 5; ns.GearScore:CheckGroup()')
calls = list(A.eval('inspectCalls').values())
check(calls == ["party1"], "first member in range is inspected")
A.execute('ns.GearScore:CheckGroup()')
check(len(list(A.eval('inspectCalls').values())) == 1, "throttle: no second request at once")
A.execute('FireEvent("INSPECT_READY", "Player-TorGrimm")')
g = A.eval('ns.db.gear["tor grimm"]')
check(g is not None and g.gs > 0 and g.il == 70 and g.t == A.eval('NOW'), "gear score recorded with the date")
check(A.eval('cleared') == 1, "own inspection is cleared afterwards")
expected = A.eval('ns.GearScore.UnitScore("party1")')
check(g.gs == expected[0], "stored score = unit score (" + str(g.gs) + ")")
A.execute('CLOCK = CLOCK + 2; ns.GearScore:CheckGroup()')
check(list(A.eval('inspectCalls').values())[-1] == "party2", "next member after the throttle")
A.execute('FireEvent("INSPECT_READY", "Player-SelaMoon"); CLOCK = CLOCK + 2; ns.GearScore:CheckGroup()')
check(len(list(A.eval('inspectCalls').values())) == 2, "fresh values are not inspected again")
A.execute('combat = true; CLOCK = CLOCK + 5; NOW = NOW + 3600; ns.GearScore:CheckGroup(); combat = false')
check(len(list(A.eval('inspectCalls').values())) == 2, "never inspects in combat")

# someone else's inspection (tooltip addon) is picked up, item data loading late
A.execute('''
units.mouse = nil
inspectCalls = {}
local before = cleared
UnitGUID_orig = UnitGUID
function UnitTokenFromGUID(guid) if guid == "Player-StrangerOne" then return "target" end end
units.target = { "Stranger", "One", "MAGE", 58, "NONE" }
GiveGear("target", 4, 64)
local link = unitGear.target[1]; local saved = ITEMS[link]; ITEMS[link] = nil
FireEvent("INSPECT_READY", "Player-StrangerOne")
ITEMS[link] = saved
RunTimers()
clearedAfterForeign = cleared - before
''')
check(A.eval('ns.db.gear["stranger one"] ~= nil and ns.db.gear["stranger one"].il == 64'), "foreign inspection recorded after item data loaded")
check(A.eval('clearedAfterForeign') == 0, "foreign inspection is not cleared")
check(A.eval('ns.db.players["stranger one"] == nil'), "gear alone does not add players to the list")

# LFG row shows the gear score with its age
A.execute('''
grow = LFGEnhanced.MakeRow(false)
LFGEnhanced.SetListing(grow, { name = "Stranger One", isGroup = false, leader = { name = "Stranger One" }, members = { { name = "Stranger One", isLeader = true } } }, false)
''')
check(A.eval('grow.lfgPlayerNotes:IsShown() and grow.lfgPlayerNotes.gs.shown and grow.lfgPlayerNotes.gs.text:find("today")'), "LFG row: gear score with 'today'")
check(A.eval('not grow.lfgPlayerNotes.icon.shown'), "no rating icon for a player you never rated")
A.execute('NOW = NOW + 86400 * 3; ns.LFG.Refresh()')
check(A.eval('grow.lfgPlayerNotes.gs.text:find("3d")'), "age shows as 3d three days later")
A.execute('grow.lfgPlayerNotes.scripts.OnEnter(grow.lfgPlayerNotes)')
check(A.eval('TooltipText(GameTooltip):find("GS") and TooltipText(GameTooltip):find("iLvl 64") and TooltipText(GameTooltip):find("seen")'), "row tooltip: GS, iLvl and the date")
A.execute('details = LFGEnhanced.CreateListingDetails(nil, { memberDetails = LFGEnhanced.MemberDetailsCaptured })')
check(A.eval('details.options.memberDetails({ name = "Tor Grimm" }, 60):find("3d")'), "details roster: gear score with age")
A.execute('ns.SetSetting("gearShow", false); ns.LFG.Refresh()')
check(A.eval('not grow.lfgPlayerNotes:IsShown()'), "gear display can be switched off")
A.execute('ns.SetSetting("gearShow", true)')
A.execute('GameTooltip:SetOwner(nil); GameTooltip.unit = "target"; postCalls[2](GameTooltip)')
check(A.eval('TooltipText(GameTooltip):find("GS")'), "unit tooltip shows the stored gear score")

# group check window
A.execute('SlashCmdList.LFGPLAYERNOTES("rate")')
check(A.eval('LFGPlayerNotesPrompt:IsShown() and LFGPlayerNotesPrompt.title:GetText() == "Your group"'), "manual window is titled 'Your group'")
A.execute('''
gearRow = nil
for _, child in ipairs({ LFGPlayerNotesPrompt:GetChildren() }) do
  if child.member and child.member.key == "tor grimm" then gearRow = child end
end
''')
check(A.eval('gearRow and gearRow.gear:GetText():find("GS")'), "group window shows each member's gear score")

# ---------------------------------------------------------------- 13. gear score guild sync
print("13. gear score guild sync")
for rt in (A, B):
    rt.execute('RunTimers()')
pump()
accA = A.eval('ns.db.accountId')
check(B.eval('ns.db.guild["%s"].gear and ns.db.guild["%s"].gear["stranger one"] ~= nil' % (accA, accA)), "B got A's gear score")
info = B.eval('ns.GearInfo("Stranger One")')
check(info is not None and info.source == "Aldric Stone" and info.il == 64, "B sees it with the source")
B.execute('''
brow2 = LFGEnhanced.MakeRow(false)
LFGEnhanced.SetListing(brow2, { name = "Stranger One", leader = { name = "Stranger One" }, members = { { name = "Stranger One", isLeader = true } } }, false)
''')
check(B.eval('brow2.lfgPlayerNotes.gs.shown'), "B's LFG row shows the guild's gear score")
# B sees the player later itself: own newer value wins
B.execute('''
NOW = NOW + 86400 * 10
units.target = { "Stranger", "One", "MAGE", 60, "NONE" }
GiveGear("target", 4, 72)
function UnitTokenFromGUID(guid) if guid == "Player-StrangerOne" then return "target" end end
FireEvent("INSPECT_READY", "Player-StrangerOne")
''')
check(B.eval('ns.GearInfo("Stranger One").il == 72 and ns.GearInfo("Stranger One").source == nil'), "own newer observation wins")
A.execute('NOW = %d' % B.eval('NOW'))  # both clients' clocks agree (future values are rejected)
pump()
check(A.eval('ns.GearInfo("Stranger One").il == 72'), "and goes back to A")
# a 0.2.0 client (no gear field in Q) gets no gear records
A.execute('TakeOut()')
A.globals().Deliver("LFGPN1", "Q~1~old020~0.2.0~", "GUILD", "Old Client")
sent = [m.text for m in A.eval('TakeOut()').values()]
check(not any(t.startswith("G~") for t in sent), "0.2.0 clients get no gear messages")
# switching gear sharing off
A.execute('ns.SetSetting("gearShare", false); NOW = NOW + 5; units.target = { "Other", "Guy", "ROGUE", 60, "NONE" }; GiveGear("target", 3, 60)')
A.execute('function UnitTokenFromGUID(guid) if guid == "Player-OtherGuy" then return "target" end end; FireEvent("INSPECT_READY", "Player-OtherGuy")')
pump()
check(B.eval('ns.db.guild["%s"].gear["other guy"] == nil' % accA), "gear sharing off: nothing sent")
A.execute('ns.SetSetting("gearShare", true)')
# bad gear records
B.execute('Deliver("LFGPN1", "G~1~qqqq~Bad Guy~abc~1~zz~~1^Neg Guy~-5~1~zz~~1^Future Guy~100~1~zzzzzzzz~~1", "GUILD", "Evil Guy")')
check(B.eval('ns.db.guild.qqqq == nil or ns.db.guild.qqqq.gear == nil or next(ns.db.guild.qqqq.gear) == nil'), "malformed gear records are ignored")

for rt, label in ((A, "A"), (B, "B")):
    err = rt.eval('LFG_PlayerNotes_LastError')
    check(err is None, "no addon errors on " + label + " (" + str(err) + ")")
print("ALL TESTS PASSED")


