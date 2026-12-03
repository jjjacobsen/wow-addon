local _, addon = ...

local function FormatDuration(seconds)
    if seconds >= 86400 then
        return ("%dd %dh"):format(math.floor(seconds / 86400), math.floor(seconds / 3600) % 24)
    elseif seconds >= 3600 then
        return ("%dh %dm"):format(math.floor(seconds / 3600), math.floor(seconds / 60) % 60)
    elseif seconds >= 60 then
        return ("%dm"):format(math.floor(seconds / 60))
    end
    return ("%ds"):format(seconds)
end

function addon.CreateProfessionCooldownReminder()
    local cooldowns, timer = {}
    local badge = CreateFrame("Frame", nil, Minimap)
    badge:Hide()
    badge:SetSize(32, 32)
    badge:SetPoint("TOPRIGHT", Minimap, "TOPLEFT", -2, 0)
    badge:SetFrameLevel(Minimap:GetFrameLevel() + 5)
    badge:EnableMouse(true)

    local icon = badge:CreateTexture(nil, "ARTWORK")
    icon:SetSize(24, 24)
    icon:SetPoint("CENTER")
    local mask = badge:CreateMaskTexture()
    mask:SetAllPoints(icon)
    mask:SetAtlas("ui-hud-minimap-frame-generic-mask")
    icon:AddMaskTexture(mask)
    local border = badge:CreateTexture(nil, "OVERLAY")
    border:SetAllPoints()
    border:SetAtlas("UI-HUD-Minimap-Frame-Cycle")

    local count = badge:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    count:SetPoint("BOTTOMRIGHT")
    count:SetTextColor(0.2, 1, 0.2)
    local countdown = badge:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    countdown:SetPoint("TOP", badge, "BOTTOM", 0, 1)

    local function Refresh()
        if timer then
            timer:Cancel()
            timer = nil
        end
        if #cooldowns == 0 then
            badge:Hide()
            return
        end

        local now = GetServerTime()
        local firstReady, nextCooldown, nextSeconds
        local readyCount = 0
        local hovered = GameTooltip:GetOwner() == badge
        if hovered then
            GameTooltip:ClearLines()
            GameTooltip:SetText("Profession cooldowns")
        end
        for _, cooldown in ipairs(cooldowns) do
            local seconds = cooldown.readyAt and math.ceil(cooldown.readyAt - now)
            if seconds then
                if seconds <= 0 then
                    firstReady = firstReady or cooldown
                    readyCount = readyCount + 1
                elseif not nextSeconds or seconds < nextSeconds then
                    nextCooldown, nextSeconds = cooldown, seconds
                end
            end
            if hovered then
                local status = seconds and (seconds <= 0 and "Ready" or FormatDuration(seconds)) or "Unknown"
                GameTooltip:AddDoubleLine(cooldown.name, status, 1, 1, 1, 1, 1, 1)
            end
        end
        icon:SetTexture((firstReady or nextCooldown or cooldowns[1]).icon)
        icon:SetDesaturated(not firstReady)
        count:SetText(readyCount > 0 and readyCount or "")
        countdown:SetText(nextSeconds and FormatDuration(nextSeconds) or (firstReady and "" or "?"))
        badge:Show()
        if hovered then
            GameTooltip:Show()
        end

        if nextSeconds then
            -- Refresh at the next minute boundary, or every second for the last minute and on hover.
            local delay = (hovered or nextSeconds <= 60) and 1 or nextSeconds % 60 + 1
            timer = C_Timer.NewTimer(delay, function()
                timer = nil
                Refresh()
            end)
        end
    end

    local function HideTooltip()
        if GameTooltip:GetOwner() == badge then
            GameTooltip:Hide()
        end
    end
    badge:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        Refresh()
    end)
    badge:SetScript("OnLeave", HideTooltip)
    badge:SetScript("OnHide", HideTooltip)

    return function(snapshot)
        cooldowns = snapshot
        Refresh()
    end
end
