local _, addon = ...
local flaskID = addon.FlaskWatchItemID
local refreshInterval, timeout = 10, 15
local auction = C_AuctionHouse
local events = {
    "ITEM_KEY_ITEM_INFO_RECEIVED",
    "AUCTION_HOUSE_THROTTLED_SYSTEM_READY",
    "AUCTION_HOUSE_NEW_RESULTS_RECEIVED",
    "COMMODITY_SEARCH_RESULTS_UPDATED", "COMMODITY_SEARCH_RESULTS_ADDED",
    "ITEM_SEARCH_RESULTS_UPDATED", "ITEM_SEARCH_RESULTS_ADDED",
    "OWNED_AUCTIONS_UPDATED",
}

local function SameKey(left, right)
    return left and left.itemID == right.itemID and left.itemLevel == right.itemLevel
        and left.itemSuffix == right.itemSuffix and left.battlePetSpeciesID == right.battlePetSpeciesID
end

local function Active(row)
    return row.quantity > 0 and (not row.timeLeftSeconds or row.timeLeftSeconds > 0)
end

local function UnitBuyout(row)
    -- Item and owned results quote the stack buyout, unlike commodity search tiers.
    if row.buyoutAmount and row.buyoutAmount > 0 then
        return row.buyoutAmount / row.quantity
    end
end

local function ReadMarket(itemKey, commodity)
    local key = commodity and flaskID or itemKey
    local count = commodity and auction.GetNumCommoditySearchResults or auction.GetNumItemSearchResults
    local getRow = commodity and auction.GetCommoditySearchResultInfo or auction.GetItemSearchResultInfo
    local price, competitorIndex, ownPrice, ownIndex
    for index = 1, count(key) do
        local row = getRow(key, index)
        if not row then return false end
        -- A row's intrinsic item level can differ from the search key's level.
        local id = commodity and row.itemID or row.itemKey.itemID
        if id ~= flaskID then return false end
        if Active(row) then
            local unit = commodity and row.unitPrice or (row.quantity == 1 and UnitBuyout(row))
            if unit and unit > 0 then
                -- The Sell list separates our rows. Keep the first row at each side's best price.
                local ours = row.containsOwnerItem or (commodity and row.numOwnerItems > 0)
                local theirs = commodity and row.quantity > row.numOwnerItems
                    or (not commodity and not ours and not row.containsAccountItem)
                if ours and (not ownPrice or unit < ownPrice) then ownPrice, ownIndex = unit, index end
                if theirs and (not price or unit < price) then price, competitorIndex = unit, index end
            end
        end
    end
    return true, price, price and price == ownPrice and competitorIndex < ownIndex
end

local function ReadOwned(price, itemKey, commodity, competitorFirst)
    local snapshot = { price = price, competitorFirst = competitorFirst, cancelIDs = {}, commodity = commodity, itemKey = itemKey, itemID = flaskID }
    for index = 1, auction.GetNumOwnedAuctions() do
        local row = auction.GetOwnedAuctionInfo(index)
        if not row then return end
        if row.itemKey.itemID == flaskID and row.status == Enum.AuctionStatus.Active and Active(row)
            and (commodity or row.quantity == 1) then
            local unit = UnitBuyout(row)
            if unit then
                if not snapshot.ownLowest or unit < snapshot.ownLowest then snapshot.ownLowest = unit end
                if price and unit > price then
                    table.insert(snapshot.cancelIDs, row.auctionID)
                end
            end
        end
    end
    -- Owned results have no posting timestamp. Lower auction IDs approximate older listings.
    table.sort(snapshot.cancelIDs)
    snapshot.checkedAt = GetTime()
    return snapshot
end

function addon.CreateFlaskMarket(onResult)
    local frame = CreateFrame("Frame")
    local itemKey = auction.MakeItemKey(flaskID)
    local sorts = { { sortOrder = Enum.AuctionHouseSortOrder.Price, reverseSort = false } }
    local running, stage, timer, deadline
    local commodity, price, competitorFirst, keyedUpdate
    local Begin, Advance

    local function Schedule(delay, callback)
        if timer then timer:Cancel() end
        timer = C_Timer.NewTimer(delay, function()
            timer = nil
            callback()
        end)
    end

    local pendingSnapshot
    local function Finish(snapshot)
        stage, pendingSnapshot = nil, nil
        Schedule(refreshInterval, Begin)
        onResult(snapshot, not snapshot and "Flask prices unavailable" or nil)
    end

    local function Wake()
        Schedule(0, Advance)
    end

    function Begin()
        stage, deadline = "prepare", GetTime() + timeout
        Wake()
        onResult(nil, "Refreshing flask prices")
    end

    function Advance()
        local remaining = deadline - GetTime()
        if remaining <= 0 then
            Finish()
            return
        end
        Schedule(remaining, Advance)
        if stage == "prepare" then
            local info = auction.GetItemKeyInfo(itemKey)
            if info and auction.IsThrottledMessageSystemReady() then
                commodity, stage, keyedUpdate = info.isCommodity, "search", false
                auction.SendSearchQuery(itemKey, sorts, true)
            end
        elseif stage == "more" and auction.IsThrottledMessageSystemReady() then
            stage = "page"
            if commodity then
                auction.RequestMoreCommoditySearchResults(flaskID)
            else
                auction.RequestMoreItemSearchResults(itemKey)
            end
        elseif stage == "queryOwned" and auction.IsThrottledMessageSystemReady() then
            stage = "owned"
            auction.QueryOwnedAuctions(sorts)
        elseif stage == "publish" and auction.IsThrottledMessageSystemReady() then
            Finish(pendingSnapshot)
        end
    end

    local function MarketUpdated()
        if not auction.HasSearchResults(itemKey) then return end
        local full
        if commodity then
            full = auction.HasFullCommoditySearchResults(flaskID)
        else
            full = auction.HasFullItemSearchResults(itemKey)
        end
        if full then
            local complete
            complete, price, competitorFirst = ReadMarket(itemKey, commodity)
            if not complete then return end
            stage = "queryOwned"
        else
            stage = "more"
        end
        Wake()
    end

    frame:SetScript("OnEvent", function(_, event, key, auctionID)
        if event == "ITEM_KEY_ITEM_INFO_RECEIVED" then
            if stage == "prepare" and key == flaskID then Wake() end
        elseif event == "AUCTION_HOUSE_THROTTLED_SYSTEM_READY" then
            if stage == "prepare" or stage == "more" or stage == "queryOwned" or stage == "publish" then Wake() end
        elseif event == "AUCTION_HOUSE_NEW_RESULTS_RECEIVED" then
            -- The AH can update old commodity rows later as seller names load.
            -- Wait for the new-result signal before accepting the first keyed update.
            if stage == "search" and (SameKey(key, itemKey) or commodity and key and key.itemID == flaskID) then
                stage = "results"
                if keyedUpdate then MarketUpdated() end
            end
        elseif event == "COMMODITY_SEARCH_RESULTS_UPDATED" then
            if commodity and key == flaskID then
                keyedUpdate = true
                if stage == "results" then MarketUpdated() end
            end
        elseif event == "ITEM_SEARCH_RESULTS_UPDATED" then
            if not commodity and not auctionID and SameKey(key, itemKey) then
                keyedUpdate = true
                if stage == "results" then MarketUpdated() end
            end
        elseif event == "COMMODITY_SEARCH_RESULTS_ADDED" then
            if (stage == "page" or stage == "more") and commodity and key == flaskID then MarketUpdated() end
        elseif event == "ITEM_SEARCH_RESULTS_ADDED" then
            if (stage == "page" or stage == "more") and not commodity and SameKey(key, itemKey) then MarketUpdated() end
        elseif event == "OWNED_AUCTIONS_UPDATED" and stage == "owned" then
            if auction.HasFullOwnedAuctionResults() then
                pendingSnapshot = ReadOwned(price, itemKey, commodity, competitorFirst)
                if pendingSnapshot then
                    -- Owned results can arrive before the AH releases the request throttle.
                    -- Keep the result instead of starting another query before Sell can use it.
                    stage = "publish"
                    Wake()
                end
            end
        end
    end)

    return {
        Start = function(delay)
            if running then return end
            running = true
            for _, event in ipairs(events) do frame:RegisterEvent(event) end
            if delay then Schedule(delay, Begin) else Begin() end
        end,
        Stop = function()
            running, stage, pendingSnapshot = nil, nil, nil
            frame:UnregisterAllEvents()
            if timer then timer:Cancel() end
            timer = nil
        end,
    }
end
