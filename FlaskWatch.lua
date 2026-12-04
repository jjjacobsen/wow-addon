local _, addon = ...
local events = CreateFrame("Frame")
local capitals = {
    [1453] = "Alliance", [1455] = "Alliance", [1457] = "Alliance",
    [1454] = "Horde", [1456] = "Horde", [1458] = "Horde",
}
local actionEvents = {
    "AUCTION_CANCELED", "OWNED_AUCTIONS_UPDATED", "AUCTION_HOUSE_SHOW_ERROR",
}
local auctionMap, launcher, panel, market, running, snapshot, pending
local status = "Stopped"
local preparation, shownCancelID

local function InSupportedAuctionHouse()
    return auctionMap and panel:IsVisible() and C_Map.GetBestMapForUnit("player") == auctionMap
end

local function Decide()
    if pending or not snapshot then return nil, status end
    local price = snapshot.price
    if not price or price <= 0 or price % 1 ~= 0 then return nil, "No valid competitor price" end
    if addon.FlaskWatchBagCount() == 0 then
        local id = snapshot.cancelIDs[1]
        if id then return "Cancel 1", ("Undercut listings: %d"):format(#snapshot.cancelIDs), id end
        return nil, "No undercut listings. Collect any returns from mail"
    end
    if snapshot.ownLowest and snapshot.ownLowest < price then return nil, "Hold: yours is cheaper" end
    if snapshot.ownLowest == price and not snapshot.competitorFirst then
        return nil, "Hold: no seller shown ahead of you"
    end
    if not C_AuctionHouse.SupportsCopperValues() and price % COPPER_PER_SILVER ~= 0 then
        return nil, "Cannot match this unit price exactly"
    end
    return "Prepare 1", "Review the listing and click Post in Sell"
end

local function Render()
    local action, message, cancelID = Decide()
    shownCancelID = cancelID
    local price = snapshot and snapshot.price
    panel.price:SetText("Lowest competitor: " .. (price and C_CurrencyInfo.GetCoinTextureString(price) or "-"))
    panel.status:SetText(action == "Prepare 1" and preparation or message)
    panel.run:SetText(running and "Stop" or "Start")
    panel.run:SetEnabled(not pending)
    panel.action:SetEnabled(cancelID ~= nil and C_AuctionHouse.IsThrottledMessageSystemReady())
end

local function ClearPending()
    if not pending then return end
    pending.timer:Cancel()
    pending = nil
    for _, event in ipairs(actionEvents) do events:UnregisterEvent(event) end
end

local function Stop(message)
    local wasRunning = running
    running, snapshot, status = false, nil, message or "Stopped"
    ClearPending()
    events:UnregisterEvent("AUCTION_HOUSE_THROTTLED_SYSTEM_READY")
    events:UnregisterEvent("BAG_UPDATE_DELAYED")
    events:UnregisterEvent("AUCTION_HOUSE_AUCTION_CREATED")
    if wasRunning then
        market.Stop()
        addon.ClearWatchPreparation()
    end
    Render()
end

local function LeaveWatch()
    if pending then
        Stop("Check your auctions before restarting")
        StaticPopup_Hide("CANCEL_AUCTION")
    elseif running then
        Stop()
    end
end

local function OnMarketResult(result, message)
    if not running or pending then return end
    snapshot, status = result, message or "Waiting for market"
    preparation = nil
    if result and InSupportedAuctionHouse() and Decide() == "Prepare 1" then
        local ok, reason = addon.PrepareWatchFlask(result)
        preparation = ok and "Ready: review and click Create Auction" or reason
    elseif result then
        addon.ClearWatchPreparation()
    end
    Render()
end

local function ToggleRunning()
    if pending then return end
    if running then
        Stop()
    elseif InSupportedAuctionHouse() then
        market = market or addon.CreateFlaskMarket(OnMarketResult)
        running, status = true, "Waiting for market"
        events:RegisterEvent("AUCTION_HOUSE_THROTTLED_SYSTEM_READY")
        events:RegisterEvent("BAG_UPDATE_DELAYED")
        events:RegisterEvent("AUCTION_HOUSE_AUCTION_CREATED")
        Render()
        market.Start()
    end
end

local function RefreshAfterCancel()
    ClearPending()
    snapshot, status = nil, "Checking remaining listings"
    Render()
    market.Start()
end

local function ConfirmationTimeout()
    if StaticPopup_Visible("CANCEL_AUCTION") then
        pending.timer = C_Timer.NewTimer(2, ConfirmationTimeout)
    else
        RefreshAfterCancel()
    end
end

local function ClickAction()
    if not InSupportedAuctionHouse() then
        Stop("Open a supported faction auction house")
        return
    end
    local action, _, cancelID = Decide()
    if action ~= "Cancel 1" or cancelID ~= shownCancelID then
        Render()
        return
    end

    market.Stop()
    local request = { cancelID = cancelID }
    pending, status = request, "Waiting for auction confirmation"
    for _, event in ipairs(actionEvents) do events:RegisterEvent(event) end
    request.timer = C_Timer.NewTimer(2, ConfirmationTimeout)
    Render()

    local ok = addon.CancelWatchFlask(cancelID)
    if not ok and pending == request then RefreshAfterCancel() end
end

local function HandleActionEvent(event, value)
    if event == "AUCTION_HOUSE_SHOW_ERROR" then
        RefreshAfterCancel()
        return
    elseif event == "OWNED_AUCTIONS_UPDATED" then
        if StaticPopup_Visible("CANCEL_AUCTION") or not C_AuctionHouse.HasFullOwnedAuctionResults() then return end
        for _, row in ipairs(C_AuctionHouse.GetOwnedAuctions()) do
            if row.auctionID == pending.cancelID and row.status == Enum.AuctionStatus.Active then return end
        end
    elseif event ~= "AUCTION_CANCELED" or value ~= pending.cancelID then
        return
    end
    table.remove(snapshot.cancelIDs, 1)
    ClearPending()
    local remaining = snapshot.checkedAt + 10 - GetTime()
    if #snapshot.cancelIDs == 0 or remaining <= 0 then
        RefreshAfterCancel()
    else
        Render()
        market.Start(remaining)
    end
end

local function Text(parent, template, y)
    local text = parent:CreateFontString(nil, "OVERLAY", template)
    text:SetPoint("TOPLEFT", 12, y)
    text:SetPoint("TOPRIGHT", -12, y)
    text:SetJustifyH("LEFT")
    return text
end

local function Button(parent, text, width, onClick)
    local button = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    button:SetSize(width, 22)
    button:SetText(text)
    button:SetScript("OnClick", onClick)
    return button
end

local function ShowLauncher()
    local auction = AuctionHouseFrame
    if not auctionMap or not auction then return end
    if not launcher then
        panel = CreateFrame("Frame", nil, auction, "BasicFrameTemplate")
        panel:Hide()
        panel:SetSize(276, 148)
        panel:SetPoint("TOPLEFT", auction, "TOPRIGHT", 8, 0)
        panel:SetClampedToScreen(true)
        panel:EnableMouse(true)
        panel.TitleText:SetText("Flask Watch")
        panel:SetScript("OnHide", LeaveWatch)
        panel.price = Text(panel, "GameFontHighlight", -34)
        panel.status = Text(panel, "GameFontHighlight", -62)
        panel.run = Button(panel, "Start", 76, ToggleRunning)
        panel.run:SetPoint("BOTTOMLEFT", 12, 12)
        panel.action = Button(panel, "Cancel 1", 106, ClickAction)
        panel.action:SetPoint("BOTTOMRIGHT", -12, 12)
        local title = auction.TitleContainer
        launcher = Button(title, "Flask Watch", 94, function()
            panel:SetShown(not panel:IsShown())
        end)
        launcher:SetPoint("RIGHT", -12, 0)
        launcher:SetHeight(20)
        launcher:SetFrameLevel(title:GetFrameLevel() + 11)
    end
    Render()
    launcher:Show()
end

addon.RegisterFeature("flaskWatch", "Flask Watch", function(enabled)
    if not enabled then return end
    events:RegisterEvent("ADDON_LOADED")
    events:RegisterEvent("AUCTION_HOUSE_SHOW")
    events:RegisterEvent("AUCTION_HOUSE_CLOSED")
    events:RegisterEvent("AUCTION_HOUSE_DISABLED")
    events:SetScript("OnEvent", function(self, event, value)
        if event == "ADDON_LOADED" then
            if value == "Blizzard_AuctionHouseUI" then
                self:UnregisterEvent(event)
                ShowLauncher()
            end
        elseif event == "AUCTION_HOUSE_SHOW" then
            local map = C_Map.GetBestMapForUnit("player")
            local faction = capitals[map]
            auctionMap = faction and faction == UnitFactionGroup("player") and map or nil
            ShowLauncher()
        elseif event == "AUCTION_HOUSE_CLOSED" or event == "AUCTION_HOUSE_DISABLED" then
            auctionMap = nil
            LeaveWatch()
            if launcher then
                panel:Hide()
                launcher:Hide()
            end
        elseif event == "AUCTION_HOUSE_AUCTION_CREATED" and running and not pending then
            market.Stop()
            snapshot, status = nil, "Posted. Checking again in 10 seconds"
            Render()
            market.Start(10)
        elseif event == "BAG_UPDATE_DELAYED" or event == "AUCTION_HOUSE_THROTTLED_SYSTEM_READY" then
            Render()
        elseif pending then
            HandleActionEvent(event, value)
        end
    end)
end)
