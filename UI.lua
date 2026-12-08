local _, addon = ...
local Actions = addon.Actions
local Keeper = addon.Keeper
local UI = {}
addon.UI = UI

local panel
local panelName = "ForeverActionBarKeeperPanel"

local function PublicNumber(value)
    if not Actions.IsSecret(value) and type(value) == "number" and value == value and math.abs(value) < math.huge then
        return value
    end
end

local function Label(parent, font, point, x, y)
    local label = parent:CreateFontString(nil, "ARTWORK", font)
    label:SetPoint(point, parent, point, x, y)
    return label
end

local function RaisePanel()
    panel:Raise()
end

local function Button(text, width, x, y, onClick, name)
    local button = CreateFrame("Button", name, panel, "UIPanelButtonTemplate")
    button:SetSize(width, 25)
    button:SetPoint("TOPLEFT", x, y)
    button:SetText(text)
    button:HookScript("OnMouseDown", RaisePanel)
    button:SetScript("OnClick", onClick)
    return button
end

local function EditBox(name, width, x, y, maxLetters, prompt)
    local edit = CreateFrame("EditBox", name, panel, "InputBoxTemplate")
    edit:SetSize(width, 25)
    edit:SetPoint("TOPLEFT", x, y)
    edit:SetAutoFocus(false)
    edit:SetMaxLetters(maxLetters)
    edit:HookScript("OnMouseDown", RaisePanel)
    edit:SetScript("OnEscapePressed", function() panel:Hide() end)
    edit:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    edit.prompt = Label(edit, "GameFontDisableSmall", "LEFT", 2, 0)
    edit.prompt:SetText(prompt)
    return edit
end

local function Text(edit)
    local value = edit:GetText()
    if not Actions.IsSecret(value) and type(value) == "string" then return value end
    return ""
end

local function CreatePanel()
    panel = CreateFrame("Frame", panelName, UIParent, "BackdropTemplate")
    panel:Hide()
    panel:SetSize(636, 508)
    panel:SetFrameStrata("FULLSCREEN_DIALOG")
    panel:SetToplevel(true)
    panel:SetMovable(true)
    panel:SetDontSavePosition(true)
    panel:SetClampedToScreen(true)
    panel:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        edgeSize = 14,
        insets = { left = 4, right = 4, top = 4, bottom = 4 },
    })
    panel:SetBackdropColor(0.055, 0.07, 0.065, 0.98)
    panel:SetBackdropBorderColor(0.43, 0.56, 0.43)
    panel:EnableMouse(true)
    panel:SetScript("OnMouseDown", RaisePanel)

    local db = ForeverActionBarKeeperDB
    panel:SetPoint("CENTER", UIParent, "CENTER", PublicNumber(db.panelX) or 0, PublicNumber(db.panelY) or 0)

    local moving
    local function StopMoving()
        if not moving then return end
        moving = false
        panel:StopMovingOrSizing()
        local x, y = panel:GetCenter()
        local parentX, parentY = UIParent:GetCenter()
        x, y, parentX, parentY = PublicNumber(x), PublicNumber(y), PublicNumber(parentX), PublicNumber(parentY)
        if not x or not y or not parentX or not parentY then return end
        db.panelX, db.panelY = x - parentX, y - parentY
        panel:ClearAllPoints()
        panel:SetPoint("CENTER", UIParent, "CENTER", db.panelX, db.panelY)
    end

    local title = CreateFrame("Frame", panelName .. "Title", panel)
    title:SetSize(586, 40)
    title:SetPoint("TOPLEFT", 8, -6)
    title:EnableMouse(true)
    title:RegisterForDrag("LeftButton")
    title:SetScript("OnMouseDown", RaisePanel)
    title:SetScript("OnDragStart", function()
        moving = true
        panel:StartMoving()
    end)
    title:SetScript("OnDragStop", StopMoving)
    Label(title, "GameFontNormalLarge", "TOPLEFT", 12, -12):SetText("Forever Action Bar Keeper")

    local close = CreateFrame("Button", nil, panel, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -3, -3)
    close:HookScript("OnMouseDown", RaisePanel)
    close:SetScript("OnClick", function() panel:Hide() end)

    local registered
    for _, frameName in ipairs(UISpecialFrames) do
        if frameName == panelName then registered = true end
    end
    if not registered then table.insert(UISpecialFrames, panelName) end

    Label(panel, "GameFontNormal", "TOPLEFT", 20, -53):SetText("Current Layout")
    local rows = {}
    for group = 1, 2 do
        local row = CreateFrame("Frame", nil, panel)
        row:SetSize(276, 27)
        row:SetPoint("TOPLEFT", 20, -77 - (group - 1) * 30)
        local background = row:CreateTexture(nil, "BACKGROUND")
        background:SetAllPoints()
        background:SetColorTexture(0.11, 0.15, 0.13, 1)
        rows[group] = {
            label = Label(row, "GameFontHighlight", "LEFT", 10, 0),
            state = Label(row, "GameFontHighlightSmall", "RIGHT", -10, 0),
        }
    end

    local activeText = Label(panel, "GameFontHighlight", "TOPLEFT", 20, -141)
    activeText:SetWidth(276)
    activeText:SetJustifyH("LEFT")
    activeText:SetWordWrap(false)
    local statusText = Label(panel, "GameFontHighlightSmall", "TOPLEFT", 20, -163)
    statusText:SetWidth(276)
    statusText:SetJustifyH("LEFT")
    local feedback = Label(panel, "GameFontHighlightSmall", "BOTTOMLEFT", 20, 16)
    feedback:SetWidth(596)
    feedback:SetJustifyH("LEFT")
    local saveButton = Button("Save Current Bars", 135, 20, -214, function()
        feedback:SetText(Keeper.Save())
    end)
    local restoreButton = Button("Restore Saved Bars", 135, 161, -214, function()
        feedback:SetText("")
        Keeper.Restore()
    end)
    local useSpec = Button("Use Spec Bars", 276, 20, -245, function()
        feedback:SetText(Keeper.ApplyProfile(nil))
    end)

    Label(panel, "GameFontNormal", "TOPLEFT", 316, -53):SetText("Profiles")
    local profileRows = {}
    local page, pageSize = 1, 4
    local currentPage = Label(panel, "GameFontHighlightSmall", "TOPLEFT", 422, -177)
    currentPage:SetWidth(88)
    local selected, confirmingDelete
    for index = 1, pageSize do
        local row = CreateFrame("Button", "ForeverActionBarKeeperProfileRow" .. index, panel)
        row:SetSize(300, 22)
        row:SetPoint("TOPLEFT", 316, -77 - (index - 1) * 22)
        row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
        row.background = row:CreateTexture(nil, "BACKGROUND")
        row.background:SetAllPoints()
        row.label = Label(row, "GameFontHighlightSmall", "LEFT", 8, 0)
        row.label:SetWidth(284)
        row.label:SetJustifyH("LEFT")
        row.label:SetWordWrap(false)
        row:HookScript("OnMouseDown", RaisePanel)
        row:SetScript("OnClick", function(self)
            selected = self.profile
            confirmingDelete = nil
            feedback:SetText("")
            UI.Refresh()
        end)
        profileRows[index] = row
    end

    local function GoToPage(target)
        page = target
        selected, confirmingDelete = nil, nil
        feedback:SetText("")
        UI.Refresh()
    end
    local previous = Button("Previous", 82, 316, -171, function()
        GoToPage(page - 1)
    end)
    local nextPage = Button("Next", 82, 534, -171, function()
        GoToPage(page + 1)
    end)
    local name = EditBox("ForeverActionBarKeeperProfileName", 210, 321, -206, 64, "New profile name")
    local create = Button("Create", 78, 538, -206, function()
        feedback:SetText(Keeper.SaveProfile(Text(name), false))
        name:ClearFocus()
    end)
    local apply = Button("Apply", 94, 316, -239, function()
        if selected then feedback:SetText(Keeper.ApplyProfile(selected)) end
    end)
    local update = Button("Update", 94, 416, -239, function()
        if selected then feedback:SetText(Keeper.SaveProfile(selected, true)) end
    end)
    local delete = Button("Delete", 100, 516, -239, function()
        if not selected then return end
        if confirmingDelete == selected then
            confirmingDelete = nil
            feedback:SetText(Keeper.DeleteProfile(selected))
            UI.Refresh()
        else
            confirmingDelete = selected
            feedback:SetText(("Delete profile %q? Click Confirm Delete."):format(selected))
            UI.Refresh()
        end
    end)

    Label(panel, "GameFontNormal", "TOPLEFT", 20, -291):SetText("Profile Bindings")
    local zone = EditBox("ForeverActionBarKeeperZoneName", 140, 119, -383, 100, "Zone name")
    local bindings = {
        { title = "Spec 1", id = "Spec1", trigger = "spec", key = 1 },
        { title = "Spec 2", id = "Spec2", trigger = "spec", key = 2 },
        { title = "Enter Zone", id = "Zone", trigger = "zone" },
        { title = "Leave Combat", id = "CombatEnd", trigger = "combatEnd" },
    }
    for index, binding in ipairs(bindings) do
        local y = -317 - (index - 1) * 33
        Label(panel, "GameFontHighlight", "TOPLEFT", 20, y - 6):SetText(binding.title)
        binding.label = Label(panel, "GameFontHighlightSmall", "TOPLEFT", 274, y - 7)
        binding.label:SetWidth(150)
        binding.label:SetJustifyH("LEFT")
        binding.label:SetWordWrap(false)
        binding.bind = Button("Bind Selected", 110, 434, y, function()
            if selected then feedback:SetText(Keeper.SetBinding(binding.trigger, binding.key, selected)) end
        end, "ForeverActionBarKeeperBind" .. binding.id)
        binding.clear = Button("Clear", 66, 550, y, function()
            feedback:SetText(Keeper.SetBinding(binding.trigger, binding.key, nil))
        end, "ForeverActionBarKeeperClear" .. binding.id)
    end

    local function Refresh()
        if not panel:IsShown() then return end
        local status = Keeper.GetStatus()
        for group, row in ipairs(rows) do
            local label = ("Spec %d"):format(group)
            if status.group == group then label = label .. "  |cff8fd57fActive|r" end
            row.label:SetText(label)
            row.state:SetText(status.saved[group] and "Saved" or "No saved bars")
        end
        activeText:SetText(status.activeProfile and ("Profile: " .. status.activeProfile) or "Using spec bars")
        statusText:SetText(status.text)
        saveButton:SetEnabled(status.canSave)
        restoreButton:SetEnabled(status.canRestore)
        useSpec:SetEnabled(status.group ~= nil and status.saved[status.group])

        local profiles = Keeper.GetProfiles()
        local hasSelection
        for _, profile in ipairs(profiles) do
            if profile == selected then hasSelection = true end
        end
        if not hasSelection then selected, confirmingDelete = nil, nil end

        local lastPage = math.max(1, math.ceil(#profiles / pageSize))
        page = math.max(1, math.min(page, lastPage))
        for index, row in ipairs(profileRows) do
            local profile = profiles[(page - 1) * pageSize + index]
            row.profile = profile
            if profile then
                local isSelected = profile == selected
                row.label:SetText(profile)
                row.background:SetColorTexture(isSelected and 0.22 or 0.11, isSelected and 0.33 or 0.15, 0.15, 1)
                row:Show()
            else
                row:Hide()
            end
        end
        currentPage:SetText(#profiles > 0 and ("%d / %d"):format(page, lastPage) or "No profiles")
        previous:SetEnabled(page > 1)
        nextPage:SetEnabled(page < lastPage)
        local nameText = Text(name)
        name.prompt:SetShown(nameText == "")
        create:SetEnabled(status.canManageProfiles and nameText:find("%S") ~= nil)
        apply:SetEnabled(selected ~= nil and status.group ~= nil)
        update:SetEnabled(status.canManageProfiles and selected ~= nil)
        delete:SetEnabled(status.canManageProfiles and selected ~= nil)
        delete:SetText(confirmingDelete and "Confirm Delete" or "Delete")

        bindings[3].key = Text(zone)
        zone.prompt:SetShown(bindings[3].key == "")
        for _, binding in ipairs(bindings) do
            local hasKey = binding.trigger ~= "zone" or binding.key:find("%S") ~= nil
            local bound = hasKey and Keeper.GetBoundProfile(binding.trigger, binding.key)
            binding.label:SetText(bound or "No binding")
            binding.bind:SetEnabled(hasKey and selected ~= nil)
            binding.clear:SetEnabled(not not bound)
        end
    end

    UI.Refresh = Refresh
    name:HookScript("OnTextChanged", Refresh)
    zone:HookScript("OnTextChanged", Refresh)
    panel:SetScript("OnShow", function()
        RaisePanel()
        feedback:SetText("")
        Refresh()
    end)
    panel:SetScript("OnHide", function()
        StopMoving()
        confirmingDelete = nil
        name:ClearFocus()
        zone:ClearFocus()
    end)
end

function UI.Refresh() end

function UI.Toggle()
    if not panel then CreatePanel() end
    if panel:IsShown() then
        panel:Hide()
    else
        panel:Show()
    end
end

function UI.Initialize()
    if not Minimap then return end
    -- Keep the button out of Blizzard's minimap anchor and parent chains.
    local button = CreateFrame("Button", "ForeverActionBarKeeperMinimapButton", UIParent)
    button:SetSize(32, 32)
    button:SetFrameStrata("HIGH")
    button:SetClampedToScreen(true)
    button:Hide()
    button:RegisterForClicks("LeftButtonUp")
    button:RegisterForDrag("LeftButton")
    button:SetScript("OnClick", UI.Toggle)
    button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

    local icon = button:CreateTexture(nil, "BACKGROUND")
    icon:SetSize(19, 19)
    icon:SetPoint("CENTER")
    icon:SetTexture("Interface\\Icons\\INV_Misc_Note_01")
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    local border = button:CreateTexture(nil, "OVERLAY")
    border:SetSize(53, 53)
    border:SetPoint("TOPLEFT")
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")

    local dragging = false
    local function StopDrag()
        if not dragging then return end
        dragging = false
        button:SetScript("OnUpdate", nil)
    end

    local tooltip = CreateFrame("Frame", nil, button, "BackdropTemplate")
    tooltip:SetSize(196, 28)
    tooltip:SetPoint("RIGHT", button, "LEFT", -4, 0)
    tooltip:SetFrameStrata("TOOLTIP")
    tooltip:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8" })
    tooltip:SetBackdropColor(0.055, 0.07, 0.065, 0.98)
    Label(tooltip, "GameFontHighlightSmall", "CENTER", 0, 0):SetText("Forever Action Bar Keeper")
    tooltip:Hide()
    button:SetScript("OnEnter", function() tooltip:Show() end)
    button:SetScript("OnLeave", function() tooltip:Hide() end)
    button:SetScript("OnHide", function()
        tooltip:Hide()
        StopDrag()
    end)

    local db = ForeverActionBarKeeperDB
    local angle = PublicNumber(db.minimapAngle) or math.rad(200)
    local lastX, lastY

    local function PositionButton()
        if Actions.InCombat() then
            StopDrag()
            return
        end
        local parent = button:GetParent()
        if Actions.IsSecret(parent) or parent ~= UIParent then
            lastX, lastY = nil, nil
            StopDrag()
            return
        end
        local visible = Minimap:IsVisible()
        if Actions.IsSecret(visible) then return end
        if not visible then
            button:Hide()
            return
        end
        local centerX, centerY = Minimap:GetCenter()
        centerX, centerY = PublicNumber(centerX), PublicNumber(centerY)
        local width = PublicNumber(Minimap:GetWidth())
        local height = PublicNumber(Minimap:GetHeight())
        local scale = PublicNumber(Minimap:GetEffectiveScale())
        local parentScale = PublicNumber(UIParent:GetEffectiveScale())
        if not centerX or not centerY or not width or not height or not scale or not parentScale
            or scale <= 0 or parentScale <= 0 then return end

        local ratio = scale / parentScale
        local radiusX, radiusY = width * ratio / 2 + 4, height * ratio / 2 + 4
        centerX, centerY = centerX * ratio, centerY * ratio
        if dragging then
            local cursorX, cursorY = GetCursorPosition()
            cursorX, cursorY = PublicNumber(cursorX), PublicNumber(cursorY)
            if cursorX and cursorY then
                local x = (cursorX / parentScale - centerX) / radiusX
                local y = (cursorY / parentScale - centerY) / radiusY
                if x ~= 0 or y ~= 0 then
                    angle = math.atan2(y, x)
                    db.minimapAngle = angle
                end
            end
        end

        local x, y = math.cos(angle), math.sin(angle)
        local shape = GetMinimapShape and GetMinimapShape()
        if not Actions.IsSecret(shape) and shape == "SQUARE" then
            local edge = math.max(math.abs(x), math.abs(y))
            x, y = x / edge, y / edge
        end
        x, y = centerX + x * radiusX, centerY + y * radiusY
        if x ~= lastX or y ~= lastY then
            button:ClearAllPoints()
            button:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x, y)
            lastX, lastY = x, y
        end
        button:Show()
    end

    button:SetScript("OnDragStart", function()
        if Actions.InCombat() then return end
        dragging = true
        PositionButton()
        if dragging then button:SetScript("OnUpdate", PositionButton) end
    end)
    button:SetScript("OnDragStop", function()
        PositionButton()
        StopDrag()
    end)

    PositionButton()
    C_Timer.NewTicker(0.25, PositionButton)
end
