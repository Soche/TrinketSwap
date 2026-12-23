-- Runs the addon against a small fake game client: lua5.1 tests/run.lua
local G = _G
local now, timers, chat, handler = 0, {}, {}, nil
local worn, bags, locks, cursor = {}, {}, {}, nil
local W  -- world state
local LAG = 0.15  -- a move locks its slots, then lands
local moves = 0

local function L(id, ench, lvl) return ("|cffffffff|Hitem:%d:%s::::::%d:1491::11|h[Item %d]|h|r"):format(id, ench or "", lvl or 60, id) end
local CARROT, DAWN, A, B, X, GLOVES, RGLOVES, BOOTS = L(11122), L(12846), L(100), L(101), L(102), L(200), L(200, "930"), L(300)
local LOC = { [11122]="INVTYPE_TRINKET",[12846]="INVTYPE_TRINKET",[100]="INVTYPE_TRINKET",[101]="INVTYPE_TRINKET",[102]="INVTYPE_TRINKET",[200]="INVTYPE_HAND",[300]="INVTYPE_FEET" }
local function id(l) return l and tonumber(l:match("item:(%d+)")) end

function wipe(t) for k in pairs(t) do t[k] = nil end return t end
tinsert, UISpecialFrames, SlashCmdList = table.insert, {}, {}
DEFAULT_CHAT_FRAME = { AddMessage = function(_, m) chat[#chat+1] = m end }
C_Timer = { After = function(d, f) timers[#timers+1] = { now + d, f } end }
local function Obj() return setmetatable({ s = {} }, { __index = function(_, k)
    if k == "SetScript" then return function(o, e, f) o.s[e] = f if e == "OnEvent" then handler = f end end end
    if k == "CreateTexture" or k == "CreateFontString" then return Obj end
    if k == "GetWidth" then return function() return 140 end end
    if k == "GetName" then return function() return "f" end end
    if k == "IsShown" then return function(o) return o.shown end end
    if k == "SetShown" then return function(o, v) o.shown = v if v and o.s.OnShow then o.s.OnShow(o) end end end
    if k == "Hide" then return function(o) o.shown = false end end
    if type(k) == "string" and k:match("^%u") then return function() end end
end }) end
CreateFrame = function() return Obj() end
UIParent, Minimap, GameTooltip = Obj(), Obj(), Obj()

InCombatLockdown = function() return W.combat end
UnitIsDeadOrGhost = function() return W.dead end
UnitOnTaxi = function() return W.taxi end
IsMounted = function() return W.mounted end
IsInInstance = function() return W.instance ~= nil end
GetInstanceInfo = function() return 0,0,0,0,0,0,0,W.instance end
C_Map = { GetBestMapForUnit = function() return W.map end,
  GetMapInfo = function(m) return { parentMapID = ({ [9999]=1423, [1423]=1415, [1422]=1415, [1420]=1415, [1415]=947 })[m] or 0 } end }
C_Item = { GetItemInfoInstant = function(l) return id(l), 0, 0, LOC[id(l)] end, GetItemIconByID = function() return 1 end }
GetInventoryItemLink = function(_, s) return worn[s] end
GetInventoryItemID = function(_, s) return id(worn[s]) end
IsInventoryItemLocked = function(s) return locks["w"..s] end
CursorHasItem = function() return cursor ~= nil or W.dragging end
ClearCursor = function() cursor = nil end
local function get(p) if p[1] == "w" then return worn[p[2]] end return bags[p[2]] end
local function put(p, v) if p[1] == "w" then worn[p[2]] = v else bags[p[2]] = v end end
local function pick(p)
  if not cursor then if get(p) and not locks[p[1]..p[2]] then cursor = p end return end
  local from = cursor; cursor = nil
  if W.combat then error("swap attempted in combat") end
  if W.casting then return end  -- server refuses
  moves = moves + 1
  locks[p[1]..p[2]], locks[from[1]..from[2]] = true, true
  C_Timer.After(LAG, function() local a, b = get(from), get(p); put(from, b); put(p, a); locks[p[1]..p[2]], locks[from[1]..from[2]] = nil, nil end)
end
PickupInventoryItem = function(s) pick({ "w", s }) end
EquipCursorItem = function(s) if cursor then pick({ "w", s }) end end
C_Container = {
  GetContainerNumSlots = function(b) return b == 0 and 8 or 0 end,
  GetContainerNumFreeSlots = function(b) local n = 0 if b == 0 then for i=1,8 do if not bags[i] then n=n+1 end end end return n, 0 end,
  GetContainerItemInfo = function(_, s) return bags[s] and { itemID = id(bags[s]), hyperlink = bags[s], isLocked = locks["b"..s] } end,
  PickupContainerItem = function(_, s) pick({ "b", s }) end,
}

local function run(t) local stop = now + t
  while true do local best
    for i, x in ipairs(timers) do if x[1] <= stop and (not best or x[1] < timers[best][1]) then best = i end end
    if not best then break end
    local x = table.remove(timers, best); now = x[1]; x[2]()
  end now = stop end
local function ev(e) handler(nil, e) end
local ns
local function load_() timers, locks, cursor = {}, {}, nil; ns = {}
  for _, f in ipairs({ "TrinketSwap.lua", "UI.lua" }) do assert(loadfile(f))("TrinketSwap", ns) end
  -- UI's frames have no OnEvent, so handler is still the addon's
  ev("PLAYER_LOGIN"); ev("PLAYER_ENTERING_WORLD"); run(4) end
local function fresh(b) TrinketSwapDB = nil; W = { map = 1420 }; chat = {}; bags = b or { CARROT, DAWN }
  worn = { [13]=A, [14]=B, [10]=GLOVES, [8]=BOOTS }; load_(); moves = 0 end
local function mount(v) W.mounted = v; ev("PLAYER_MOUNT_DISPLAY_CHANGED"); run(4) end
local function zone(m, i) W.map, W.instance = m, i; ev("ZONE_CHANGED_NEW_AREA"); run(4) end
local pass, fail = 0, 0
local function is(what, a, b) if id(worn[13]) == id(a or nil) and id(worn[14]) == id(b or nil) then pass = pass + 1 else fail = fail + 1
  print("FAIL " .. what, "got", id(worn[13]), id(worn[14]), "want", id(a or nil), id(b or nil)) end end
local function ok(what, c) if c then pass = pass + 1 else fail = fail + 1 print("FAIL " .. what) end end

fresh(); is("login changes nothing", A, B); ok("no moves", moves == 0)
mount(true); is("mounted", A, CARROT); mount(false); is("dismounted", A, B); ok("exactly 2 moves", moves == 2); ok("state cleared", TrinketSwapDB.base == nil)
zone(1422); is("WPL", A, DAWN); zone(1423); is("EPL", A, DAWN); mount(true); is("riding in EPL", A, CARROT); mount(false); is("dismount in EPL", A, DAWN)
zone(nil, 329); is("Stratholme", A, DAWN); zone(nil, 289); is("Scholomance", A, DAWN); zone(nil, 533); is("Naxxramas uses normal gear", A, B)
zone(9999); is("sub-map of EPL", A, DAWN); zone(1420); is("left", A, B)
fresh(); mount(true); zone(1422); is("ride in", A, CARROT); mount(false); is("get off inside", A, DAWN); mount(true); zone(1420); is("ride out", A, CARROT); mount(false); is("normal after riding out", A, B)
-- combat
fresh(); mount(true); W.combat = true; W.mounted = false; ev("PLAYER_REGEN_DISABLED"); ev("PLAYER_MOUNT_DISPLAY_CHANGED"); run(20); is("knocked off in combat: waits", A, CARROT)
W.combat = false; ev("PLAYER_REGEN_ENABLED"); run(4); is("after combat", A, B)
-- quick remount while items move
fresh(); W.mounted = true; ev("PLAYER_MOUNT_DISPLAY_CHANGED"); run(0.05); W.mounted = false; ev("PLAYER_MOUNT_DISPLAY_CHANGED"); run(5); is("mount/dismount mid-swap", A, B)
W.mounted = true; ev("PLAYER_MOUNT_DISPLAY_CHANGED"); run(0.05); W.mounted=false; ev("PLAYER_MOUNT_DISPLAY_CHANGED"); run(0.2); W.mounted=true; ev("PLAYER_MOUNT_DISPLAY_CHANGED"); run(5); is("flicker ends mounted", A, CARROT); mount(false); is("flicker restored", A, B)
-- reload / logout
fresh(); mount(true); load_(); is("reload while mounted", A, CARROT); mount(false); is("dismount after reload", A, B)
mount(true); W.mounted = false; load_(); is("logged out mounted, back on foot", A, B)
-- manual changes
fresh({ CARROT, DAWN, X }); zone(1422); bags[3], worn[14] = worn[14], X; run(5); is("manual swap left alone", A, X); zone(1420); is("manual swap kept as normal", A, X)
fresh({ CARROT, DAWN, X }); mount(true); bags[3], worn[13] = worn[13], X; mount(false); is("other slot changed while riding", X, B)
-- already wearing
fresh({ CARROT, B }); worn[13], worn[14] = DAWN, A; ns.Check(); run(3); zone(1422); is("Commission already on, other slot", DAWN, A); ok("no needless moves", moves == 0); zone(1420); is("still normal", DAWN, A)
-- both slots, crossing over
fresh({ CARROT, B }); worn[13], worn[14] = DAWN, A; ns.SetSlot("mount", 13, CARROT); run(3); zone(1422); mount(true); is("carrot over worn Commission", CARROT, A); mount(false); is("cross restore", DAWN, A); zone(1420); is("cross normal", DAWN, A)
fresh(); ns.SetSlot("mount", 13, CARROT); run(3); zone(1422); mount(true); is("both at once", CARROT, DAWN); mount(false); is("dawn only", A, DAWN); zone(1420); is("both restored", A, B)
-- settings changed while active
fresh(); mount(true); ns.SetSlot("mount", 13, CARROT); run(4); is("moved carrot slot while riding", CARROT, B); mount(false); is("restored after that", A, B)
fresh(); mount(true); ns.SetEnabled(false); run(4); is("turned off while riding", A, B); mount(false); ns.SetEnabled(true); run(4); is("on again", A, B)
fresh(); zone(1422); ns.ClearSet("dawn"); run(4); is("cleared while active", A, B)
-- missing items, empty slots
fresh({}); mount(true); zone(1422); is("don't own them", A, B); ok("quiet about it", #chat == 0); mount(false); zone(1420); is("still normal without them", A, B)
fresh(); worn[14] = nil; mount(true); is("empty slot filled", A, CARROT); mount(false); is("emptied again", A, nil)
fresh(); mount(true); local keep = bags[1]; bags[1] = nil; mount(false); is("normal trinket gone: keep carrot", A, CARROT); ok("says so once", #chat == 1); bags[1] = keep; mount(true); mount(false); is("found again later", A, B)
-- refused by the server, dragging, taxi, death
fresh(); W.casting = true; W.mounted = true; ev("PLAYER_MOUNT_DISPLAY_CHANGED"); run(3); is("casting: refused", A, B); W.casting = false; run(3); is("works after the cast", A, CARROT)
fresh(); W.dragging = true; W.mounted = true; ev("PLAYER_MOUNT_DISPLAY_CHANGED"); run(2); is("dragging: hands off", A, B); W.dragging = false; run(3); is("then swaps", A, CARROT)
fresh(); W.taxi = true; zone(1422); is("flying over WPL", A, B); W.taxi = false; ev("PLAYER_CONTROL_GAINED"); run(3); is("landed in WPL", A, DAWN)
W.dead = true; zone(1420); is("dead: waits", A, DAWN); W.dead = false; ev("PLAYER_UNGHOST"); run(3); is("alive", A, B)
-- gloves: same item, different enchant
fresh({ CARROT, DAWN, RGLOVES }); ns.SetSlot("mount", 10, RGLOVES); run(3); mount(true); ok("riding gloves on", worn[10] == RGLOVES); mount(false); ok("normal gloves back", worn[10] == GLOVES); is("trinkets too", A, B)
ok("wrong slot refused", ns.SetSlot("mount", 10, CARROT) == false)
-- level up changes links
fresh(); mount(true); bags[1] = L(101, "", 61); mount(false); is("link changed by level", A, B)
SlashCmdList.TRINKETSWAP(""); SlashCmdList.TRINKETSWAP("status"); SlashCmdList.TRINKETSWAP("minimap"); SlashCmdList.TRINKETSWAP("help"); TrinketSwap_OnAddonCompartmentEnter(nil, Obj())
ok("no runaway timers", (function() run(30); return #timers == 0 end)())
print(pass .. " passed, " .. fail .. " failed"); os.exit(fail == 0 and 0 or 1)
