local _, addon = ...

-- Forever 71309 AreaPOI IDs: Alliance controlled, Horde assault, Alliance conflict, destroyed.
local bunkers = {
    { "Stonehearth Bunker", 1347, 1391, 1390, 1389 },
    { "Icewing Bunker", 1251, 1382, 1381, 1380 },
    { "Dun Baldar South Bunker", 1249, 1357, 1356, 1355 },
    { "Dun Baldar North Bunker", 1250, 1354, 1353, 1352 },
}
local mapID, instanceID = 1459, 30
local assaultDuration = 301 -- DBM-PvP #186 measured 300.4–301.3 seconds on Forever.
local rowHeight = 16

addon.RegisterFeature("alteracBunkers", "Alterac bunker timers", function(enabled)
    if not enabled then return end

    local panel = CreateFrame("Frame", nil, UIParent)
    panel:Hide()
    panel:SetSize(190, rowHeight + 4)
    local position = JJSettings.alteracBunkerPosition
    if position then
        local point, relativePoint, x, y = unpack(position)
        panel:SetPoint(point, UIParent, relativePoint, x, y)
    else
        panel:SetPoint("TOP", UIParent, "TOP", 0, -160)
    end
    panel:SetMovable(true)
    panel:SetClampedToScreen(true)
    panel:SetDontSavePosition(true)
    panel:EnableMouse(true)
    panel:RegisterForDrag("RightButton")
    local dragging
    local function StopDragging(self)
        if not dragging then return end
        dragging = nil
        self:StopMovingOrSizing()
        local point, _, relativePoint, x, y = self:GetPoint()
        JJSettings.alteracBunkerPosition = { point, relativePoint, x, y }
    end
    panel:SetScript("OnDragStart", function(self)
        dragging = true
        self:StartMoving()
    end)
    panel:SetScript("OnDragStop", StopDragging)
    panel:SetScript("OnHide", StopDragging)

    local background = panel:CreateTexture(nil, "BACKGROUND")
    background:SetAllPoints()
    background:SetColorTexture(0, 0, 0, 0.6)
    local rows = {}
    for index = 1, #bunkers do
        local row = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row:SetPoint("TOPLEFT", 6, -2 - (index - 1) * rowHeight)
        rows[index] = row
    end

    local events = CreateFrame("Frame")
    local ticker, timers
    local controlled, present = {}, {}
    local function Stop()
        if ticker then ticker:Cancel() end
        ticker = nil
        events:UnregisterEvent("AREA_POIS_UPDATED")
        panel:Hide()
    end

    local function Refresh()
        local complete = C_PvP.IsMatchComplete()
        if not issecretvalue(complete) and complete then
            JJSettings.alteracBunkerTimers = nil
            Stop()
            return
        end

        wipe(present)
        local ids = C_AreaPoiInfo.GetAreaPOIForMap(mapID)
        if not canaccesstable(ids) then
            wipe(controlled)
            panel:Hide()
            return
        end
        for _, id in ipairs(ids) do
            if not issecretvalue(id) then present[id] = true end
        end

        local now, count = GetTime(), 0
        for _, bunker in ipairs(bunkers) do
            local name, home, assault, defense, destroyed = unpack(bunker)
            local timer = timers[assault]
            if timer and timer.expires <= now then timer = nil end
            local defended = present[home] or present[defense]
            if defended or present[destroyed] then
                timer = nil
            elseif present[assault] then
                local seconds = C_AreaPoiInfo.GetAreaPOISecondsLeft(assault)
                if not issecretvalue(seconds) and seconds and seconds > 0 then
                    timer = { expires = now + seconds }
                elseif controlled[assault] then
                    timer = { expires = now + assaultDuration, estimated = true }
                end
                -- A first sighting during an assault cannot start an estimated timer.
                count = count + 1
                if timer then
                    seconds = math.ceil(timer.expires - now)
                    rows[count]:SetFormattedText("%s%d:%02d  %s", timer.estimated and "~" or "", math.floor(seconds / 60), seconds % 60, name)
                else
                    rows[count]:SetFormattedText("--:--  %s", name)
                end
            end
            controlled[assault] = defended
            timers[assault] = timer
        end
        for index, row in ipairs(rows) do row:SetShown(index <= count) end
        panel:SetHeight(4 + count * rowHeight)
        panel:SetShown(count > 0)
    end

    events:RegisterEvent("PLAYER_ENTERING_WORLD")
    events:RegisterEvent("PLAYER_LEAVING_WORLD")
    events:RegisterEvent("PVP_MATCH_COMPLETE")
    events:SetScript("OnEvent", function(self, event, _, reloading)
        if event == "PLAYER_ENTERING_WORLD" then
            Stop()
            -- Only a UI reload can reuse these GetTime deadlines, and each still needs a live assault POI.
            timers = reloading and JJSettings.alteracBunkerTimers or {}
            JJSettings.alteracBunkerTimers = nil
            wipe(controlled)
            local _, instanceType, _, _, _, _, _, id = GetInstanceInfo()
            if issecretvalue(instanceType) or issecretvalue(id) or instanceType ~= "pvp" or id ~= instanceID then return end
            JJSettings.alteracBunkerTimers = timers
            self:RegisterEvent("AREA_POIS_UPDATED")
            ticker = C_Timer.NewTicker(0.5, Refresh)
            Refresh()
        elseif event == "PLAYER_LEAVING_WORLD" then
            Stop()
        elseif event == "PVP_MATCH_COMPLETE" then
            JJSettings.alteracBunkerTimers = nil
            Stop()
        else
            Refresh()
        end
    end)
end)
