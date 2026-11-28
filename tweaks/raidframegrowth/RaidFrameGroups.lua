local _, core = ...;

-- unit assignment stays in blizzard's secure event handler but its layout callback must not move these buttons
local function suppressGroupLayout() end;

local layout = [[
    if updating then return; end;
    updating = true;

    local independent = self:GetAttribute("enabled");
    local horizontal = self:GetAttribute("horizontal");
    local offset = 0;
    for i = 1, 8 do
        local group = self:GetFrameRef("group" .. i);
        local members = newtable();
        for j = 1, 5 do
            members[j] = self:GetFrameRef("member" .. i .. "-" .. j);
        end;
        if group and members[1] and members[5] and members[1]:IsVisible() then
            -- once the members are anchored to the root the group frames lose their implicit protection, so in combat they can't be touched
            local groupUsable = group:IsProtected() or not PlayerInCombat();
            local title, border;
            if groupUsable then
                local frames = newtable();
                group:GetChildList(frames);
                for _, frame in ipairs(frames) do
                    local name = frame:GetName();
                    if name and name:match("Title$") then
                        title = frame;
                    elseif name and name:match("BorderFrame$") then
                        border = frame;
                    end;
                end;
            end;

            local header = self:GetFrameRef("header" .. i);
            local count = 0;
            for j = 1, 5 do
                if header:GetFrameRef("child" .. j):GetAttribute("unit") then
                    count = count + 1;
                end;
            end;
            if self:GetAttribute("forced-shown") then count = 5; end;
            count = math.max(1, count);

            local first = members[1];
            local width, height = first:GetWidth(), first:GetHeight();
            local titleHeight = self:GetAttribute("group" .. i .. "-title-height");
            local bordered = self:GetAttribute("bordered");
            local groupWidth = horizontal and width * count or width;
            local groupHeight = titleHeight + (horizontal and height or height * count);
            if bordered then
                groupWidth = groupWidth + (horizontal and 4 or 8);
                if not horizontal then groupHeight = groupHeight + 2; end;
            end;
            if groupUsable then
                group:SetWidth(groupWidth);
                group:SetHeight(groupHeight);
            end;

            if independent then
                first:ClearAllPoints();
                first:SetPoint("TOPRIGHT", self, "TOPRIGHT", -offset - (bordered and 4 or 0), -titleHeight);
                if title then
                    title:ClearAllPoints();
                    title:SetPoint("BOTTOM", first, "TOP", 0, 0);
                end;
                offset = offset + groupWidth + self:GetAttribute("spacing");
            elseif groupUsable then
                first:ClearAllPoints();
                if title then title:ClearAllPoints(); end;
                if horizontal then
                    first:SetPoint("TOPLEFT", group, "TOPLEFT", 0, -titleHeight);
                    if title then title:SetPoint("TOPLEFT", group, "TOPLEFT", 0, 0); end;
                else
                    first:SetPoint("TOP", group, "TOP", 0, -titleHeight);
                    if title then title:SetPoint("TOP", group, "TOP", 0, 0); end;
                end;
            end;

            for j = 2, 5 do
                members[j]:ClearAllPoints();
                if horizontal then
                    members[j]:SetPoint("LEFT", members[j - 1], "RIGHT", 0, 0);
                else
                    members[j]:SetPoint("TOP", members[j - 1], "BOTTOM", 0, 0);
                end;
            end;
            if bordered then
                local marker = self:GetFrameRef("marker" .. i);
                marker:ClearAllPoints();
                marker:SetPoint("BOTTOMRIGHT", members[count], "BOTTOMRIGHT", 2, -3);
                if border then
                    border:ClearAllPoints();
                    border:SetPoint("TOPLEFT", first, "TOPLEFT", -2, 2);
                    border:SetPoint("BOTTOMRIGHT", marker, "BOTTOMRIGHT", 0, 0);
                end;
            end;
        end;
    end;
    updating = nil;
]];

local refreshUnit = [[
    local header = self:GetParent();
    local next = header:GetFrameRef("child" .. (self:GetID() + 1));
    if not next or not next:GetAttribute("unit") then
        header:GetParent():RunAttribute("layout");
    end;
]];

local unitChanged = [[
    if name == "unit" and not value then control:RunAttribute("layout"); end;
]];

function core:initializeRaidFrameGroups(container)
    if InCombatLockdown() then return; end;

    -- headers must stay visible even when the raid container or ui parent is hidden
    local root = CreateFrame("Frame", "GoobyFrameTweaksRaidGroupLayout", nil, "SecureHandlerBaseTemplate");
    root:SetParent(nil);
    root:SetScale(container:GetEffectiveScale());
    root:Hide();
    root:SetSize(1, 1);
    root:SetAttribute("layout", layout);
    root:SetAttribute("spacing", 0);
    root:Show();

    local headers, markers = {}, {};
    for i = 1, MAX_RAID_GROUPS do
        local marker = CreateFrame("Frame", nil, root, "SecureFrameTemplate");
        marker:SetSize(1, 1);
        root:SetFrameRef("marker" .. i, marker);
        root:SetAttribute("group" .. i .. "-title-height", 14);
        markers[i] = marker;

        local header = CreateFrame("Frame", "GoobyFrameTweaksRaidGroupHeader" .. i, root, "SecureGroupHeaderTemplate");
        header:SetAttribute("_ignore", true);
        header:SetAttribute("showRaid", true);
        header:SetAttribute("showParty", true);
        header:SetAttribute("showPlayer", true);
        header:SetAttribute("showSolo", true);
        header:SetAttribute("groupFilter", tostring(i));
        header:SetAttribute("sortMethod", "INDEX");
        header:SetAttribute("template", "SecureFrameTemplate");
        header:SetAttribute("templateType", "Frame");
        header:SetAttribute("unitsPerColumn", MEMBERS_PER_RAID_GROUP);
        header:SetAttribute("maxColumns", 1);
        header:SetAttribute("initialConfigFunction", "self:SetWidth(1); self:SetHeight(1);");
        header:SetAttribute("startingIndex", 1 - MEMBERS_PER_RAID_GROUP);
        header:SetPoint("TOPLEFT", root, "TOPLEFT");
        root:SetFrameRef("header" .. i, header);
        -- allocate every slot before combat, including groups that are still empty
        header:SetAttribute("_ignore", nil);
        header:Show();
        header:SetAttribute("startingIndex", 1);
        header:SetAttribute("showSolo", false);
        headers[i] = header;
    end;
    for _, header in ipairs(headers) do
        for i = 1, MEMBERS_PER_RAID_GROUP do
            local child = header:GetAttribute("child" .. i);
            child:SetID(i);
            child:SetAttribute("refreshUnitChange", refreshUnit);
            SecureHandlerWrapScript(child, "OnAttributeChanged", root, unitChanged);
        end;
        header:Show();
    end;

    local function configureDecorations(group, index)
        local first = group.memberUnitFrames[1];
        if group.title:CanChangeProtectedState() then
            group.title:ClearAllPoints();
            if root:GetAttribute("horizontal") then
                group.title:SetPoint("TOPLEFT", group, "TOPLEFT");
            else
                group.title:SetPoint("BOTTOM", first, "TOP");
            end;
        end;
        if group.borderFrame:CanChangeProtectedState() then
            group.borderFrame:ClearAllPoints();
            group.borderFrame:SetPoint("TOPLEFT", first, "TOPLEFT", -2, 2);
            group.borderFrame:SetPoint("BOTTOMRIGHT", markers[index], "BOTTOMRIGHT");
        end;
        if not InCombatLockdown() then
            root:SetFrameRef("group" .. index, group);
            for j = 1, MEMBERS_PER_RAID_GROUP do
                root:SetFrameRef("member" .. index .. "-" .. j, group.memberUnitFrames[j]);
            end;
            root:SetAttribute("group" .. index .. "-title-height", group.title:GetHeight());
        end;
    end;

    for i = 1, MAX_RAID_GROUPS do
        local group = _G["CompactRaidGroup" .. i];
        if group then
            group.updateLayoutFunc = suppressGroupLayout;
            configureDecorations(group, i);
        end;
    end;
    hooksecurefunc("CompactRaidGroup_GenerateForGroup", function(index)
        local group = _G["CompactRaidGroup" .. index];
        group.updateLayoutFunc = suppressGroupLayout;
        configureDecorations(group, index);
    end);

    local controller = { active = false };
    function controller:Refresh(anchor, origin)
        if InCombatLockdown() then return; end;

        local manager = EditModeManagerFrame;
        if not manager:IsInitialized() then return; end;
        root:SetScale(container:GetEffectiveScale());
        local enabled = anchor and not manager:IsEditModeActive()
            and manager:GetSettingValue(Enum.EditModeSystem.UnitFrame, Enum.EditModeUnitFrameSystemIndices.Raid,
                Enum.EditModeUnitFrameSetting.RaidGroupDisplayType) == Enum.RaidGroupDisplayType.SeparateGroupsVertical;

        root:SetAttribute("enabled", not not enabled);
        root:SetAttribute("horizontal", manager:ShouldRaidFrameUseHorizontalRaidGroups(CompactRaidGroupTypeEnum.Raid));
        root:SetAttribute("bordered", manager:ShouldRaidFrameDisplayBorder(CompactRaidGroupTypeEnum.Raid));
        root:SetAttribute("forced-shown", manager:AreRaidFramesForcedShown());
        root:SetAttribute("spacing", container.flowHorizontalSpacing or 0);
        for i = 1, MAX_RAID_GROUPS do
            local group = _G["CompactRaidGroup" .. i];
            if group then configureDecorations(group, i); end;
        end;

        root:ClearAllPoints();
        if enabled then
            root:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", anchor.x - (origin and origin.x or 0),
                anchor.y + (origin and origin.y or 0));
        else
            root:SetPoint("TOPLEFT", container, "TOPLEFT");
        end;
        self.active = not not enabled;
        root:Show();
        for _, header in ipairs(headers) do
            header:SetAttribute("gft-refresh", not header:GetAttribute("gft-refresh"));
        end;
        root:Execute(layout);
    end;

    return controller;
end;
