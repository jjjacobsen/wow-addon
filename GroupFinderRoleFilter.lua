local _, addon = ...

addon.RegisterFeature("groupFinderRoleFilter", "Group finder role filter", function(enabled)
    if not enabled then
        return
    end

    EventUtil.ContinueOnAddOnLoaded("Blizzard_GroupFinder_VanillaStyle", function()
        local browse = LFGBrowseFrame
        local roles = {}
        local classes = {}
        local hideGroups = false
        local filteringSuspended = false

        local function HasActiveFilters()
            return hideGroups or next(roles) ~= nil or next(classes) ~= nil
        end

        local function UpdateResults()
            if not C_ChatInfo.InChatMessagingLockdown() then
                -- Render cached IDs without starting a search
                browse:UpdateResults()
            end
        end

        local function HideResult(resultID)
            local info = C_LFGList.GetSearchResultInfo(resultID)
            if not info then
                return
            end
            if info.hasSelf then
                return false
            end
            if info.numMembers > 1 then
                return hideGroups
            end
            if not next(roles) and not next(classes) then
                return false
            end
            local player = C_LFGList.GetSearchResultPlayerInfo(resultID, 1)
            if not player or (next(classes) and not classes[player.classFilename]) then
                return true
            end
            if not next(roles) then
                return false
            end
            for role in pairs(roles) do
                if player.lfgRoles and player.lfgRoles[role] then
                    return false
                end
            end
            return true
        end

        local function FilterResults()
            -- Both search-info APIs return secret fields during chat lockdown
            if filteringSuspended or C_ChatInfo.InChatMessagingLockdown() or not HasActiveFilters() then
                return
            end
            local provider = browse.ScrollBox:GetDataProvider()
            if not provider then
                return
            end

            local changed = false
            for _, node in provider:EnumerateEntireRange() do
                local data = node:GetData()
                if data.resultID and HideResult(data.resultID) then
                    node:GetParent():Remove(node, TreeDataProviderConstants.SkipInvalidation)
                    changed = true
                end
            end
            local headers = provider:GetChildrenNodes()
            for index = #headers, 1, -1 do
                local node = headers[index]
                if node:GetData().dividerType and node:GetSize() == 0 then
                    node:GetParent():Remove(node, TreeDataProviderConstants.SkipInvalidation)
                    changed = true
                end
            end
            if changed then
                provider:Invalidate()
            end
            browse.NoResultsFound:SetShown(provider:IsEmpty())
        end

        hooksecurefunc(browse, "UpdateResults", FilterResults)

        browse:RegisterEvent("LFG_LIST_SEARCH_RESULT_UPDATED")
        browse:RegisterEvent("ADDON_RESTRICTION_STATE_CHANGED")
        browse:HookScript("OnEvent", function(self, event, resultID, state)
            if event == "ADDON_RESTRICTION_STATE_CHANGED" then
                if resultID == Enum.AddOnRestrictionType.Chat then
                    filteringSuspended = state ~= Enum.AddOnRestrictionState.Inactive
                    -- This event runs before activation or after deactivation
                    if self:IsShown() and HasActiveFilters() then
                        UpdateResults()
                    end
                end
                return
            end
            if event ~= "LFG_LIST_SEARCH_RESULT_UPDATED" or filteringSuspended or C_ChatInfo.InChatMessagingLockdown() or not HasActiveFilters() or not self:IsShown() then
                return
            end
            local provider = self.ScrollBox:GetDataProvider()
            if not provider or not tContains(self.results, resultID) then
                return
            end
            local visible = provider:ContainsByPredicate(function(node)
                return node:GetData().resultID == resultID
            end, TreeDataProviderConstants.IncludeCollapsed)
            local hidden = HideResult(resultID)
            if hidden ~= nil and visible == hidden then
                browse:UpdateResults()
            end
        end)

        local classNames = LocalizedClassList()
        local function AddFilterCheckbox(menu, label, selection, key)
            menu:CreateCheckbox(label, function() return selection[key] ~= nil end, function()
                selection[key] = not selection[key] or nil
                UpdateResults()
            end)
        end

        -- Blizzard shares this tag with the listing tab's options menu
        Menu.ModifyMenu("MENU_LFG_LISTING_SETTINGS", function(owner, root)
            if owner ~= browse.OptionsButton then
                return
            end
            root:CreateDivider()
            local roleMenu = root:CreateButton("Roles")
            AddFilterCheckbox(roleMenu, TANK, roles, "tank")
            AddFilterCheckbox(roleMenu, HEALER, roles, "healer")
            AddFilterCheckbox(roleMenu, DAMAGER, roles, "dps")

            local classMenu = root:CreateButton("Classes")
            for _, class in ipairs(CLASS_SORT_ORDER) do
                AddFilterCheckbox(classMenu, classNames[class], classes, class)
            end
            root:CreateCheckbox("Hide groups", function() return hideGroups end, function()
                hideGroups = not hideGroups
                UpdateResults()
            end)
        end)
    end)
end, false)
