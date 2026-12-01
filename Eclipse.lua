local _, addon = ...

local size = 36
local defaultPosition = { "CENTER", "CENTER", -42, -100 }

local function Place(frame, position)
    local point, relativePoint, x, y = unpack(position)
    frame:ClearAllPoints()
    frame:SetPoint(point, UIParent, relativePoint, x, y)
end

addon.RegisterFeature("eclipse", "Eclipse buff icon", function(enabled)
    if not enabled then
        return
    end
    local _, class = UnitClass("player")
    if class ~= "DRUID" then
        return
    end

    local anchor = CreateFrame("Frame", nil, UIParent)
    anchor:SetSize(size, size)
    anchor:SetClampedToScreen(true)
    Place(anchor, JJSettings.eclipsePosition or defaultPosition)

    C_AddOns.LoadAddOn("Blizzard_AuraContainer")
    local countFormatter = C_StringUtil.CreateNumericRuleFormatter()
    countFormatter:AddBreakpoint({ threshold = 0, min = 1, format = "%.0f" })

    local container = CreateFrame("AuraContainer", nil, UIParent, "CustomAuraContainerTemplate")
    container:SetAllPoints(UIParent)
    container:EnableMouse(false)
    container:SetUnit("player")
    container:AddAuraSlot("Eclipse", "HELPFUL", {
        -- 408255 is the active buff. 408248 is the passive talent.
        candidateFilters = { includeSpellIDs = { [408255] = true } },
        initializeFrame = function(button)
            button:SetAllPoints(anchor)
            button:SetMouseClickEnabled(false)
            button:SetMouseMotionEnabled(true)

            local icon = button:CreateTexture(nil, "ARTWORK")
            icon:SetAllPoints()
            button:SetIcon(icon)

            local swipe = CreateFrame("Cooldown", nil, button, "CooldownFrameTemplate")
            swipe:SetAllPoints(icon)
            swipe:EnableMouse(false)
            swipe:SetDrawSwipe(true)
            swipe:SetReverse(false)
            swipe:SetHideCountdownNumbers(true)
            button:SetDurationCooldown(swipe)

            local count = swipe:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
            count:SetPoint("BOTTOMRIGHT", -2, 2)
            button:SetApplicationCount(count, { formatter = countFormatter })

            local duration = button:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
            duration:SetPoint("TOP", button, "BOTTOM", 0, -2)
            button:SetDurationText(duration)
        end,
    })

    local marker = CreateFrame("Frame", nil, UIParent)
    marker:SetSize(size, size)
    marker:SetFrameStrata("DIALOG")
    marker:SetClampedToScreen(true)
    marker:SetMovable(true)
    marker:EnableMouse(true)
    marker:RegisterForDrag("RightButton")
    marker:Hide()

    local background = marker:CreateTexture(nil, "BACKGROUND")
    background:SetAllPoints()
    background:SetColorTexture(0.08, 0.12, 0.28, 1)
    local label = marker:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    label:SetPoint("CENTER")
    label:SetText("E")

    marker:SetScript("OnDragStart", marker.StartMoving)
    marker:SetScript("OnHide", marker.StopMovingOrSizing)
    marker:SetScript("OnDragStop", function(self)
        self:Hide()
        if not InCombatLockdown() then
            local point, _, relativePoint, x, y = self:GetPoint()
            local position = { point, relativePoint, x, y }
            Place(anchor, position)
            JJSettings.eclipsePosition = position
        end
    end)
    marker:RegisterEvent("PLAYER_REGEN_DISABLED")
    marker:SetScript("OnEvent", function(self)
        self:Hide()
    end)

    SLASH_JJECLIPSE1 = "/jjeclipse"
    SlashCmdList.JJECLIPSE = function()
        if InCombatLockdown() then
            print("Eclipse: Move the icon out of combat.")
        elseif marker:IsShown() then
            marker:Hide()
        else
            Place(marker, JJSettings.eclipsePosition or defaultPosition)
            marker:Show()
            print("Eclipse: Right-drag the E marker to move the icon.")
        end
    end
end)
