local _, addon = ...

addon.RegisterFeature("actionBarPageReminder", "Action bar page reminder", function(enabled)
    if not enabled then return end

    local frame = CreateFrame("Frame", nil, UIParent)
    frame:SetSize(50, 24)
    local position = JJSettings.actionBarPagePosition or { "CENTER", "CENTER", 0, -70 }
    frame:SetPoint(position[1], UIParent, position[2], position[3], position[4])
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("RightButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, relativePoint, x, y = self:GetPoint()
        JJSettings.actionBarPagePosition = { point, relativePoint, x, y }
    end)

    local label = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    label:SetPoint("CENTER")

    local function Update()
        local page = C_ActionBar.GetActionBarPage()
        if page == 1 then
            frame:Hide()
        else
            label:SetFormattedText("Bar %d", page)
            frame:Show()
        end
    end
    frame:RegisterEvent("PLAYER_ENTERING_WORLD")
    frame:RegisterEvent("ACTIONBAR_PAGE_CHANGED")
    frame:SetScript("OnEvent", Update)
    Update()
end)
