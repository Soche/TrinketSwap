-- Trinket Swap
-- Wears riding gear while you're mounted and an Argent Dawn trinket in the
-- Plaguelands (and Scholomance / Stratholme), then puts your normal gear back.
--
-- How it works:
--   When a set starts to apply, the gear you're wearing is remembered as your
--   normal gear ("base", saved so it survives a reload or logout). What you
--   should wear is always worked out from there: base, then the Argent Dawn
--   set on top, then the riding set on top of that.
--   Each slot is changed at most once per situation, so if you put something
--   else on yourself, the addon leaves it alone and treats it as normal gear.
--
-- The game doesn't allow changing trinkets, gloves or boots in combat, so swaps
-- that come up during a fight wait until it ends.

local ADDON, ns = ...

local FEET, HANDS, TRINKET1, TRINKET2 = 8, 10, 13, 14
local SLOTS = { TRINKET1, TRINKET2, HANDS, FEET }
ns.FEET, ns.HANDS, ns.TRINKET1, ns.TRINKET2 = FEET, HANDS, TRINKET1, TRINKET2

-- Which slots each set can use.
ns.SET_SLOTS = {
    mount = { TRINKET1, TRINKET2, HANDS, FEET },
    dawn = { TRINKET1, TRINKET2 },
}
ns.SET_NAME = { mount = "Mounted", dawn = "Argent Dawn" }

local CARROT_ON_A_STICK = "item:11122"
local ARGENT_DAWN_COMMISSION = "item:12846"

local DAWN_MAPS = { [1422] = true, [1423] = true }       -- Western / Eastern Plaguelands
local DAWN_INSTANCES = { [289] = true, [329] = true }    -- Scholomance, Stratholme

local RETRY_DELAY, MAX_TRIES = 0.4, 30
local NUM_BAGS = NUM_BAG_SLOTS or 4

local function Print(msg)
    DEFAULT_CHAT_FRAME:AddMessage("|cffc79c6eTrinketSwap:|r " .. msg)
end

local function ItemID(link)
    return link and tonumber(link:match("item:(%d+)"))
end

-- Item ID + enchant + random suffix. The full link also holds things like your
-- level, so links for the same item don't stay equal.
local function Key(link)
    local body = link and link:match("item:([%-%d:]*)")
    if not body then return nil end
    local f, n = {}, 0
    for part in (body .. ":"):gmatch("([^:]*):") do
        n = n + 1
        f[n] = part
        if n == 7 then break end
    end
    local function Field(i) return (f[i] == nil or f[i] == "" or f[i] == "0") and "" or f[i] end
    return f[1] .. ":" .. Field(2) .. ":" .. Field(7)
end

local function DB()
    TrinketSwapDB = TrinketSwapDB or {}
    local db = TrinketSwapDB
    if db.enabled == nil then db.enabled = true end
    if not db.sets then
        -- Both use the bottom trinket slot, so the top one is never touched.
        db.sets = {
            mount = { [TRINKET2] = CARROT_ON_A_STICK },
            dawn = { [TRINKET2] = ARGENT_DAWN_COMMISSION },
        }
    end
    db.minimap = db.minimap or {}
    return db
end

---------------------------------------------------------------------------
-- Looking for items
---------------------------------------------------------------------------

-- Best copy of an item in the bags: same enchant and suffix, else same item.
-- Returns bag, slot, locked, exact.
local function FindInBags(link)
    local id, key = ItemID(link), Key(link)
    local fallback
    for bag = 0, NUM_BAGS do
        for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            if info and info.itemID == id then
                if Key(info.hyperlink) == key then return bag, slot, info.isLocked, true end
                fallback = fallback or { bag, slot, info.isLocked }
            end
        end
    end
    if fallback then return fallback[1], fallback[2], fallback[3], false end
end

local function FindFreeBagSlot()
    for bag = 0, NUM_BAGS do
        local free, family = C_Container.GetContainerNumFreeSlots(bag)
        if free and free > 0 and (family or 0) == 0 then
            for slot = 1, C_Container.GetContainerNumSlots(bag) do
                if not C_Container.GetContainerItemInfo(bag, slot) then return bag, slot end
            end
        end
    end
end

local function Worn(slot)
    return GetInventoryItemLink("player", slot) or false
end

local function Available(link)
    if FindInBags(link) then return true end
    for _, slot in ipairs(SLOTS) do
        if ItemID(Worn(slot) or nil) == ItemID(link) then return true end
    end
    return false
end
ns.Available = Available

local function Satisfied(slot, want)
    local worn = Worn(slot)
    if not want or not worn then return want == worn end
    if Key(worn) == Key(want) then return true end
    if ItemID(worn) ~= ItemID(want) then return false end
    -- Same item, different enchant: fine unless the exact copy is in the bags.
    local _, _, _, exact = FindInBags(want)
    return not exact
end

---------------------------------------------------------------------------
-- Where am I
---------------------------------------------------------------------------

local lastDawn = false

local function InDawnZone()
    local inInstance = IsInInstance()
    if inInstance then
        local instanceID = select(8, GetInstanceInfo())
        lastDawn = DAWN_INSTANCES[instanceID] or false
        return lastDawn
    end
    local mapID = C_Map.GetBestMapForUnit("player")
    if not mapID then return lastDawn end  -- loading; keep the last answer
    lastDawn = false
    for _ = 1, 6 do
        if DAWN_MAPS[mapID] then lastDawn = true break end
        local info = C_Map.GetMapInfo(mapID)
        mapID = info and info.parentMapID
        if not mapID or mapID == 0 then break end
    end
    return lastDawn
end

---------------------------------------------------------------------------
-- Swapping
---------------------------------------------------------------------------

local ready = false
local revision = 0        -- goes up when settings change, to start over
local context             -- what we last worked out targets for
local targets, settled = {}, {}
local failed = false      -- a normal item couldn't be put back
local tries, retryQueued = 0, false
local warned = {}
local Evaluate

local function Warn(id, msg)
    if warned[id] then return end
    warned[id] = true
    Print(msg)
end

local function Retry()
    if retryQueued or tries >= MAX_TRIES then return end
    tries = tries + 1
    retryQueued = true
    C_Timer.After(RETRY_DELAY, function()
        retryQueued = false
        Evaluate()
    end)
end

local function Contains(gear, link)
    for _, slot in ipairs(SLOTS) do
        if gear[slot] and ItemID(gear[slot]) == ItemID(link) and Key(gear[slot]) == Key(link) then return true end
    end
    return false
end

local function AddSet(gear, name, db)
    for _, slot in ipairs(ns.SET_SLOTS[name]) do
        local link = db.sets[name] and db.sets[name][slot]
        -- Already part of what we'd wear (maybe in the other slot): nothing to do.
        if link and not Contains(gear, link) and Available(link) then
            gear[slot] = link
            db.ours[Key(link)] = true
        end
    end
end

-- The situation changed: work out what every slot should hold.
local function StartContext(db, mounted, dawn)
    wipe(targets)
    wipe(settled)
    failed = false

    if not db.base then
        if not (mounted or dawn) then
            for _, slot in ipairs(SLOTS) do settled[slot] = true end
            return
        end
        db.base, db.ours = {}, {}
        for _, slot in ipairs(SLOTS) do db.base[slot] = Worn(slot) end
    else
        db.ours = db.ours or {}
        for _, slot in ipairs(SLOTS) do
            local worn = Worn(slot)
            -- Something we didn't put on: you changed it, so it's normal gear now.
            if not worn then
                db.base[slot] = false
            elseif not db.ours[Key(worn)] and not Contains(db.base, worn) then
                db.base[slot] = worn
            end
        end
    end

    for _, slot in ipairs(SLOTS) do targets[slot] = db.base[slot] end
    if dawn then AddSet(targets, "dawn", db) end
    if mounted then AddSet(targets, "mount", db) end
end

-- Move one slot towards its target. Returns true when there's nothing left to do.
local function Step(slot)
    local want = targets[slot]
    if Satisfied(slot, want) then return true end
    if IsInventoryItemLocked(slot) then return false end

    if not want then
        local bag, bagSlot = FindFreeBagSlot()
        if not bag then
            failed = true
            Warn("space", "no bag space to take off " .. Worn(slot) .. ".")
            return true
        end
        PickupInventoryItem(slot)
        C_Container.PickupContainerItem(bag, bagSlot)
        ClearCursor()
        return false
    end

    local bag, bagSlot, locked = FindInBags(want)
    if bag then
        if not locked then
            C_Container.PickupContainerItem(bag, bagSlot)
            EquipCursorItem(slot)
            ClearCursor()
        end
        return false
    end

    -- Maybe it's in the other trinket slot.
    local other = (slot == TRINKET1 and TRINKET2) or (slot == TRINKET2 and TRINKET1)
    if other and ItemID(Worn(other) or nil) == ItemID(want) and not Satisfied(other, targets[other]) then
        if not IsInventoryItemLocked(other) then
            PickupInventoryItem(other)
            EquipCursorItem(slot)
            ClearCursor()
        end
        return false
    end

    failed = true
    Warn(ItemID(want), "can't find " .. want .. " in your bags.")
    return true
end

function Evaluate()
    if not ready then return end
    -- Events bring us back when these end.
    if InCombatLockdown() or UnitIsDeadOrGhost("player") or UnitOnTaxi("player") then return end
    if CursorHasItem() then return Retry() end  -- you're moving something

    local db = DB()
    local mounted = db.enabled and IsMounted() or false
    local dawn = db.enabled and InDawnZone() or false
    local now = (mounted and "mounted " or "") .. (dawn and "dawn " or "") .. revision

    if now ~= context then
        for _, slot in ipairs(SLOTS) do
            -- Wait for items that are still moving or not loaded yet.
            if IsInventoryItemLocked(slot)
                or (GetInventoryItemID("player", slot) and not Worn(slot)) then
                return Retry()
            end
        end
        context = now
        StartContext(db, mounted, dawn)
    end

    local done = true
    for _, slot in ipairs(SLOTS) do
        if not settled[slot] then
            if Step(slot) then settled[slot] = true else done = false end
        end
    end

    if not done then
        Retry()
    elseif not mounted and not dawn and not failed then
        db.base, db.ours = nil, nil  -- back in normal gear
    end
    if ns.OnChanged then ns.OnChanged() end
end

-- Something happened: look now, and again shortly in case the game's answers
-- (mounted, current map) lag behind the event.
local function Check()
    tries = 0
    Evaluate()
    C_Timer.After(0.5, Evaluate)
    C_Timer.After(2, Evaluate)
end
ns.Check = Check

function ns.Status()
    if not DB().enabled then return "Swapping is off." end
    if InCombatLockdown() then return "|cffff5555In combat: swaps wait until it ends.|r" end
    local active = {}
    if InDawnZone() then active[#active + 1] = ns.SET_NAME.dawn end
    if IsMounted() then active[#active + 1] = ns.SET_NAME.mount end
    if #active == 0 then return "Wearing your normal gear." end
    return "Active: " .. table.concat(active, " + ")
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------

local frame = CreateFrame("Frame")
for _, event in ipairs({
    "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "PLAYER_MOUNT_DISPLAY_CHANGED",
    "ZONE_CHANGED_NEW_AREA", "PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED",
    "PLAYER_ALIVE", "PLAYER_UNGHOST", "PLAYER_CONTROL_GAINED",
}) do
    frame:RegisterEvent(event)
end
frame:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGIN" then
        DB()
        if ns.OnLogin then ns.OnLogin() end
    elseif event == "PLAYER_ENTERING_WORLD" then
        -- Give bags and equipment a moment to load.
        C_Timer.After(1.5, function()
            ready = true
            Check()
        end)
    elseif event == "PLAYER_REGEN_DISABLED" then
        if ns.OnChanged then ns.OnChanged() end
    else
        Check()
    end
end)

---------------------------------------------------------------------------
-- Settings (used by the window and the slash commands)
---------------------------------------------------------------------------

ns.DB, ns.Print, ns.ItemID = DB, Print, ItemID

local GetInstant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
local SLOT_FOR = {
    [TRINKET1] = "INVTYPE_TRINKET", [TRINKET2] = "INVTYPE_TRINKET",
    [HANDS] = "INVTYPE_HAND", [FEET] = "INVTYPE_FEET",
}

local function Changed()
    revision = revision + 1
    Check()
    if ns.OnChanged then ns.OnChanged() end
end

-- link = nil empties the slot. Returns false if the item doesn't fit.
function ns.SetSlot(name, slot, link)
    if link then
        local _, _, _, loc = GetInstant(link)
        if loc ~= SLOT_FOR[slot] then
            Print(link .. " doesn't go in that slot.")
            return false
        end
    end
    local sets = DB().sets
    sets[name] = sets[name] or {}
    -- One item can't be in both trinket slots.
    if link and (slot == TRINKET1 or slot == TRINKET2) then
        local other = (slot == TRINKET1) and TRINKET2 or TRINKET1
        if ItemID(sets[name][other]) == ItemID(link) then sets[name][other] = nil end
    end
    sets[name][slot] = link
    Changed()
    return true
end

function ns.ClearSet(name)
    DB().sets[name] = {}
    Changed()
end

function ns.SetEnabled(enabled)
    DB().enabled = enabled and true or false
    Print(enabled and "enabled." or "disabled. Your normal gear goes back on.")
    Changed()
end

SLASH_TRINKETSWAP1 = "/tswap"
SLASH_TRINKETSWAP2 = "/trinketswap"
SlashCmdList.TRINKETSWAP = function(msg)
    local cmd = (msg or ""):lower():match("^%s*(%S*)")
    if cmd == "" then
        ns.ToggleWindow()
    elseif cmd == "on" or cmd == "off" then
        ns.SetEnabled(cmd == "on")
    elseif cmd == "toggle" then
        ns.SetEnabled(not DB().enabled)
    elseif cmd == "minimap" then
        ns.SetMinimapShown(DB().minimap.hide)
    elseif cmd == "status" then
        Print(ns.Status())
        local base = DB().base
        for _, slot in ipairs(SLOTS) do
            if base and base[slot] then Print("normal gear, slot " .. slot .. ": " .. base[slot]) end
        end
    else
        Print("/tswap - open the settings window")
        Print("/tswap on | off | toggle | status | minimap")
    end
end
