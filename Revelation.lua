local _, addon = ...

-- Active Revelation buffs, from ProcDoc v4.22.0.
local procIDs = {
    [1248808] = true,
    [1323377] = true,
    [1323392] = true,
    [1323400] = true,
    [1323410] = true,
    [1323418] = true,
    [1323419] = true,
}
local size = 36
local defaultPosition = { "CENTER", "CENTER", 42, -100 }

local function Place(frame, position)
    local point, relativePoint, x, y = unpack(position)
    frame:ClearAllPoints()
    frame:SetPoint(point, UIParent, relativePoint, x, y)
end

addon.RegisterFeature("revelation", "Revelation proc icon", function(enabled)
    if not enabled then
        return
    end

    local anchor = CreateFrame("Frame", nil, UIParent)
    anchor:SetSize(size, size)
    anchor:SetClampedToScreen(true)
    Place(anchor, JJSettings.revelationPosition or defaultPosition)

    C_AddOns.LoadAddOn("Blizzard_AuraContainer")
    local container = CreateFrame("AuraContainer", nil, UIParent, "CustomAuraContainerTemplate")
    container:SetAllPoints(UIParent)
    container:EnableMouse(false)
    container:SetUnit("player")
    container:AddAuraSlot("Revelation", "HELPFUL", {
        candidateFilters = { includeSpellIDs = procIDs },
        -- Set up the slot before Blizzard restricts access to it.
        initializeFrame = function(button)
            button:SetAllPoints(anchor)
            button:EnableMouse(false)
            local icon = button:CreateTexture(nil, "ARTWORK")
            icon:SetAllPoints()
            button:SetIcon(icon)
        end,
    })

    -- The handle is independent of the aura frames and visible only during placement.
    local handle = CreateFrame("Frame", nil, UIParent)
    handle:SetSize(size, size)
    handle:SetFrameStrata("DIALOG")
    handle:SetClampedToScreen(true)
    handle:SetMovable(true)
    handle:EnableMouse(true)
    handle:RegisterForDrag("RightButton")
    handle:Hide()

    local background = handle:CreateTexture(nil, "BACKGROUND")
    background:SetAllPoints()
    background:SetColorTexture(0.2, 0.12, 0.02, 1)
    local label = handle:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    label:SetPoint("CENTER")
    label:SetText("R")

    handle:SetScript("OnDragStart", function(self)
        self:StartMoving()
    end)
    handle:SetScript("OnHide", handle.StopMovingOrSizing)
    handle:SetScript("OnDragStop", function(self)
        self:Hide()
        if not InCombatLockdown() then
            local point, _, relativePoint, x, y = self:GetPoint()
            local position = { point, relativePoint, x, y }
            Place(anchor, position)
            JJSettings.revelationPosition = position
        end
    end)
    handle:RegisterEvent("PLAYER_REGEN_DISABLED")
    handle:SetScript("OnEvent", function(self)
        self:Hide()
    end)

    SLASH_JJREVELATION1 = "/jjrevelation"
    SlashCmdList.JJREVELATION = function()
        if InCombatLockdown() then
            print("Revelation: Place the icon out of combat.")
        elseif handle:IsShown() then
            handle:Hide()
        else
            Place(handle, JJSettings.revelationPosition or defaultPosition)
            handle:Show()
            print("Revelation: Right-drag the R marker to set the icon position.")
        end
    end
end)
