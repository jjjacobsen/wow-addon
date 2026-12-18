local _, addon = ...

local upper, lower = 13, 14
-- Forever 1.60.1.71139 ItemSparse / ItemXItemEffect / ItemEffect.
-- Only manual activation can replace unrelated gear. Bank and lower-slot items are ignored.
-- Native equip restrictions and lockouts still apply. This feature never uses items.
local talismans = { 20072, 21115, 21116, 21120 } -- Highest rank first
local shieldDuration = 15
local equipLockout = 30
local insignia = 274444
local useDuration = { [insignia] = 300 }
for _, id in ipairs(talismans) do useDuration[id] = 180 end
local inWorld, swapPending, timer, queued, attempted, initialEquip

function addon.IsPvPTrinketsEnabled()
    return JJPvPTrinketsEnabled == true
end

local function CancelRefresh()
    if timer then timer:Cancel() end
    timer, queued = nil, nil
end

local function SetEnabled(enabled)
    if JJPvPTrinketsEnabled == enabled then return end
    JJPvPTrinketsEnabled = enabled
    if not enabled then CancelRefresh() end
    EventRegistry:TriggerEvent("wow-addon.PvPTrinketsEnabledChanged", enabled)
end

local function IsWearingPvPSet()
    local equippedName
    for _, setID in ipairs(C_EquipmentSet.GetEquipmentSetIDs()) do
        local name, _, _, isEquipped = C_EquipmentSet.GetEquipmentSetInfo(setID)
        if isEquipped then
            if equippedName then return false end -- Multiple matches are ambiguous.
            equippedName = name
        end
    end
    return equippedName ~= nil and equippedName:lower() == "pvp"
end

local function ReadCooldown(id, worn, carried, now, serverNow)
    local start, duration, enabled
    if worn == id then
        start, duration, enabled = GetInventoryItemCooldown("player", upper)
    elseif carried then
        start, duration, enabled = C_Container.GetContainerItemCooldown(carried.bag, carried.slot)
    else
        return
    end

    local cache = JJPvPTrinketCooldowns
    local cached = cache[id] and cache[id] - serverNow
    if cached and cached <= 0 then
        cache[id], cached = nil, nil
    end
    if issecretvalue(start) or issecretvalue(duration) or issecretvalue(enabled) then return end
    if enabled == 1 and duration > 0 then
        local elapsed = now - start
        -- A cooldown that started before a reboot can wrap the millisecond clock.
        local wrap = 2 ^ 32 / 1000
        if elapsed < -wrap / 2 then elapsed = elapsed + wrap end
        if elapsed < 0 then return end
        local remaining = duration - elapsed
        if remaining > 0 then
            if duration == useDuration[id] then
                cache[id] = serverNow + math.ceil(remaining)
                return "personal", remaining
            end
            -- Equip lockouts, GCDs, and shorter shared cooldowns are not uses.
            return nil, remaining
        end
    end
    -- A bag read can lose the personal timer. Keep observed expiries over reloads
    -- and logouts. A known same-length category cooldown is indistinguishable.
    if cached then return "personal", cached end
    if enabled == 1 then return "ready" end
end

local function FindCarried(worn, other)
    local carried = {}
    for bag = Enum.BagIndex.Backpack, Enum.BagIndex.Bag_4 do
        for slot = 1, C_Container.GetContainerNumSlots(bag) do
            local id = C_Container.GetContainerItemID(bag, slot)
            if useDuration[id] and id ~= worn and id ~= other then
                carried[id] = { bag = bag, slot = slot }
            end
        end
    end
    return carried
end

local Refresh
local function ScheduleRefresh(delay)
    CancelRefresh()
    queued = delay == 0
    timer = C_Timer.NewTimer(delay, Refresh)
end

Refresh = function()
    CancelRefresh()
    if not inWorld or swapPending or not addon.IsPvPTrinketsEnabled() then return end
    local worn = GetInventoryItemID("player", upper)
    if worn and not useDuration[worn] then
        if not initialEquip then
            attempted = nil
            return
        end
    else
        initialEquip = nil
    end
    local other = GetInventoryItemID("player", lower)
    local carried = FindCarried(worn, other)
    local talisman = worn ~= insignia and useDuration[worn] and worn
    if not talisman then
        for _, id in ipairs(talismans) do
            if carried[id] then talisman = id break end
        end
    end
    JJPvPTrinketCooldowns = JJPvPTrinketCooldowns or {}
    local now, serverNow = GetTime(), GetServerTime()
    local talismanState, talismanWait = ReadCooldown(talisman, worn, carried[talisman], now, serverNow)
    local insigniaState, insigniaWait = ReadCooldown(insignia, worn, carried[insignia], now, serverNow)
    -- Overlap the equip lockout with the final seconds of the Insignia's use cooldown.
    local equipEarly = insigniaState == "personal" and insigniaWait <= equipLockout
    if insigniaState == "personal" and not equipEarly then
        insigniaWait = insigniaWait - equipLockout
    end
    local wait = talismanWait and insigniaWait and math.min(talismanWait, insigniaWait)
        or talismanWait or insigniaWait
    if wait then ScheduleRefresh(wait) end

    local desired
    if insigniaState == "ready" or equipEarly then
        if talisman and worn == talisman and talismanState ~= "ready" then
            if talismanState ~= "personal" then return end
            -- Removing the Talisman cancels the absorb. Use its cooldown start
            -- so leaving combat or reloading does not restart the shield timer.
            local shieldWait = talismanWait - useDuration[talisman] + shieldDuration
            if shieldWait > 0 then
                ScheduleRefresh(shieldWait)
                return
            end
        end
        desired = insignia
    elseif insigniaState == "personal" or (worn ~= insignia and not carried[insignia]) then
        desired = talisman
    end
    if not desired or desired == worn then
        attempted = nil
        return
    end
    if attempted == desired or InCombatLockdown() or UnitAffectingCombat("player")
        or UnitIsDeadOrGhost("player") or GetCursorInfo() or IsInventoryItemLocked(upper) then return end

    local source = carried[desired]
    local item = C_Container.GetContainerItemInfo(source.bag, source.slot)
    if not item or item.itemID ~= desired or item.isLocked or not C_PlayerInfo.CanUseItem(desired) then return end
    -- Do not repeat a rejected request on every cooldown event.
    attempted = desired
    initialEquip = nil
    C_Container.PickupContainerItem(source.bag, source.slot)
    if C_PaperDollInfo.CursorCanGoInSlot(upper) then PickupInventoryItem(upper) end
    ClearCursor()
end

function addon.TogglePvPTrinkets()
    initialEquip = not addon.IsPvPTrinketsEnabled()
    SetEnabled(initialEquip)
    attempted = nil
    Refresh()
end

local frame = CreateFrame("Frame")
for _, event in ipairs({
    "PLAYER_ENTERING_WORLD", "PLAYER_LEAVING_WORLD", "PLAYER_EQUIPMENT_CHANGED",
    "PLAYER_REGEN_ENABLED", "PLAYER_ALIVE", "PLAYER_UNGHOST", "BAG_UPDATE_DELAYED",
    "BAG_UPDATE_COOLDOWN", "ITEM_UNLOCKED", "CURSOR_CHANGED",
    "EQUIPMENT_SWAP_PENDING", "EQUIPMENT_SWAP_FINISHED",
}) do
    frame:RegisterEvent(event)
end
frame:SetScript("OnEvent", function(_, event, arg, setID)
    if event == "PLAYER_LEAVING_WORLD" then
        inWorld = false
        CancelRefresh()
        return
    elseif event == "PLAYER_ENTERING_WORLD" then
        inWorld = true
        attempted = nil
    elseif event == "EQUIPMENT_SWAP_PENDING" then
        swapPending = true
        initialEquip = nil
        CancelRefresh()
        return
    elseif event == "EQUIPMENT_SWAP_FINISHED" then
        -- Forever 71139: PENDING has no payload. FINISHED carries result and set ID.
        swapPending = nil
        attempted = nil
        if arg and setID then
            local name = C_EquipmentSet.GetEquipmentSetInfo(setID)
            if name and name ~= "" then SetEnabled(name:lower() == "pvp") end
        end
    elseif event == "PLAYER_REGEN_ENABLED" or event == "BAG_UPDATE_DELAYED" then
        attempted = nil
    elseif event == "PLAYER_EQUIPMENT_CHANGED" then
        if arg ~= upper and arg ~= lower then return end
        attempted = nil
    end
    if not inWorld or swapPending then return end
    if JJPvPTrinketsEnabled == nil then SetEnabled(IsWearingPvPSet()) end
    if addon.IsPvPTrinketsEnabled() and not queued then ScheduleRefresh(0) end
end)
