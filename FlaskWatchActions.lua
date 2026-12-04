local _, addon = ...
local flaskID = 13512
local duration = 1 -- Forever Sell duration index for 2 hours
local postWarning = "AUCTION_HOUSE_POST_WARNING"
local postError = "AUCTION_HOUSE_POST_ERROR"

addon.FlaskWatchItemID = flaskID

local function IsFlask(info)
    return info and info.itemID == flaskID and info.stackCount > 0 and not info.isBound
end

local function FindFlask()
    for bag = Enum.BagIndex.Backpack, NUM_TOTAL_EQUIPPED_BAG_SLOTS do
        for slot = 1, C_Container.GetContainerNumSlots(bag) do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            if IsFlask(info) and not info.isLocked then
                local item = ItemLocation:CreateFromBagAndSlot(bag, slot)
                if C_AuctionHouse.IsSellItemValid(item, false) then
                    local status = C_AuctionHouse.GetItemCommodityStatus(item)
                    if status ~= Enum.ItemCommodityStatus.Unknown and C_AuctionHouse.GetAvailablePostCount(item) > 0 then
                        return item, status
                    end
                end
            end
        end
    end
end

function addon.FlaskWatchBagCount()
    return C_Item.GetItemCount(flaskID)
end

local function AuctionHouseForAction()
    local frame = AuctionHouseFrame
    if not frame or not frame:IsVisible() then return nil, "Open the auction house first" end
    if StaticPopup_Visible(postWarning) or StaticPopup_Visible(postError) or StaticPopup_Visible("CANCEL_AUCTION") then
        return nil, "Close the current auction dialog first"
    end
    if not C_AuctionHouse.IsThrottledMessageSystemReady() then return nil, "The auction house is busy" end
    return frame
end

local preparedForm, preparedItem

function addon.ClearWatchPreparation()
    if preparedForm and preparedForm:IsVisible() and preparedForm:GetItem() == preparedItem
        and not StaticPopup_Visible(postWarning) and not AuctionHouseMultisellProgressFrame:IsShown() then
        AuctionHouseFrame:ClearPostItem()
    end
    preparedForm, preparedItem = nil, nil
end

-- Prepare the native Sell form. Only Blizzard's Post button submits the auction.
function addon.PrepareWatchFlask(snapshot)
    local frame, reason = AuctionHouseForAction()
    if not frame then return false, reason end
    if AuctionHouseMultisellProgressFrame:IsShown() then return false, "An auction post is in progress" end
    local item, status = FindFlask()
    if not item then return false, "No flask in your bags can be posted" end
    local sell = status == Enum.ItemCommodityStatus.Commodity and frame.CommoditiesSellFrame or frame.ItemSellFrame
    local current = sell:IsVisible() and sell:GetItem()
    if not current or not current:IsValid() or C_Item.GetItemID(current) ~= flaskID then
        frame:SetPostItem(item)
        if not sell:IsVisible() or sell:GetItem() ~= item then return false, "Select the flask in the Sell tab" end
    end
    preparedForm, preparedItem = sell, sell:GetItem()
    if sell:GetQuantity() ~= 1 then sell.QuantityInput:SetQuantity(1) end
    if sell:GetDuration() ~= duration then sell.Duration:SetDuration(duration) end
    if sell.PriceInput:GetAmount() ~= snapshot.price then sell.PriceInput:SetAmount(snapshot.price) end
    if sell.SecondaryPriceInput then sell.SecondaryPriceInput:SetAmount(0) end
    sell:UpdatePostState()
    return true
end

-- Native cancel always asks for confirmation and shows any bid cancellation fee.
function addon.CancelWatchFlask(auctionID)
    local frame, reason = AuctionHouseForAction()
    if not frame then return false, reason end
    for _, auction in ipairs(C_AuctionHouse.GetOwnedAuctions()) do
        if auction.auctionID == auctionID and auction.itemKey.itemID == flaskID
            and auction.status == Enum.AuctionStatus.Active and C_AuctionHouse.CanCancelAuction(auctionID) then
            local dialog = StaticPopup_Show("CANCEL_AUCTION", nil, nil, { auctionID = auctionID })
            if not dialog then return false, "Cannot show the auction cancel confirmation" end
            return true
        end
    end
    return false, "No matching active flask auction can be cancelled"
end
