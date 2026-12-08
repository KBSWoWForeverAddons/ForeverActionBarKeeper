local _, addon = ...
local Actions = addon.Actions
local Keeper = {}
addon.Keeper = Keeper
local frame = CreateFrame("Frame")
local settleTime = 0.75
local layouts
local profiles
local bindings
local group
local groupReadable
local pending
local pendingProfile
local activeProfile
local lastZone
local checkZone
local timer
local restoring = false
local dirty = {}
local observed = {}
local lastSkipped
local lastUnreadable

local function Message(text)
    print("|cff8fd57fForever Action Bar Keeper:|r " .. text)
end

local function ActiveGroup()
    local active = C_SpecializationInfo.GetActiveSpecGroup()
    if Actions.IsSecret(active) then return nil, false end
    if active == 1 or active == 2 then return active, true end
    return nil, true
end

local function CaptureLayout(layout, track)
    local unreadable = 0
    for _, slot in ipairs(Actions.slots) do
        local current = Actions.Read(slot)
        if current == nil then
            unreadable = unreadable + 1
        else
            layout[slot] = current
            if track then observed[slot] = current end
        end
    end
    return unreadable
end

local function SaveLayout()
    local layout = activeProfile and profiles[activeProfile] or layouts[group] or {}
    lastUnreadable = CaptureLayout(layout, not activeProfile)
    if not activeProfile and next(layout) then layouts[group] = layout end
    dirty = {}
    lastSkipped = nil
end

local function SaveEdits()
    local layout = layouts[group]
    if not layout then return end
    for slot in pairs(dirty) do
        local current = Actions.Read(slot)
        if current ~= nil then
            local previous = observed[slot]
            -- A newly readable slot with an existing backup needs a baseline.
            if (previous ~= nil or layout[slot] == nil) and not Actions.Same(previous, current) then
                layout[slot] = current
            end
            observed[slot] = current
            dirty[slot] = nil
        end
    end
end

local function RestoreLayout(layout)
    lastSkipped = 0
    restoring = true
    for _, slot in ipairs(Actions.slots) do
        local wanted = layout[slot]
        if wanted ~= nil and not Actions.RestoreSlot(slot, wanted) then
            lastSkipped = lastSkipped + 1
        end
        if Actions.Safe() then observed[slot] = Actions.Read(slot) end
    end
    restoring = false
    if lastSkipped > 0 then
        local label = activeProfile or ("Spec %d"):format(group)
        Message(("%s has %d slot(s) that could not be restored. Retry with Restore Saved Bars or /fabk restore."):format(label, lastSkipped))
    end
end

local function QueueRestore(name)
    dirty = {}
    pending = "restore"
    pendingProfile = name
end

local function UpdateGroup()
    local wasReadable = groupReadable
    local active
    active, groupReadable = ActiveGroup()
    if not groupReadable then return false end
    if active == group then return not wasReadable end
    group = active
    -- Slot-change events can arrive before the spec signal. Drop that batch so
    -- Blizzard's incoming slot changes cannot overwrite the outgoing layout.
    dirty = {}
    observed = {}
    activeProfile = nil
    pendingProfile = group and bindings.spec[group]
    pending = group and ((pendingProfile or layouts[group]) and "restore" or "learn")
    lastSkipped = nil
    lastUnreadable = nil
    return true
end

local function CleanText(value)
    if Actions.IsSecret(value) or type(value) ~= "string" then return end
    local trimmed = value:match("^%s*(.-)%s*$")
    if trimmed ~= "" then return trimmed end
end

local function UpdateZone()
    if not checkZone or not groupReadable or not group or not GetRealZoneText then return end
    local zone = CleanText(GetRealZoneText())
    if not zone then return end
    checkZone = false
    zone = zone:lower()
    if zone == lastZone then return end
    lastZone = zone
    local target = bindings.zone[zone]
    if target and profiles[target] then QueueRestore(target) end
end

local function RefreshUI()
    if addon.UI then addon.UI.Refresh() end
end

local function Process()
    timer = nil
    if UpdateGroup() then
        if group and not Actions.InCombat() then timer = C_Timer.NewTimer(settleTime, Process) end
        RefreshUI()
        return
    end
    if not groupReadable or not group or not Actions.Safe() then
        RefreshUI()
        return
    end

    UpdateZone()
    if pending == "restore" then
        local target = pendingProfile
        pendingProfile = nil
        pending = nil
        -- Preserve the new spec's own bars before the first profile is applied.
        if target and not layouts[group] then SaveLayout() end
        if layouts[group] then
            activeProfile = target and profiles[target] and target or nil
            observed = {}
            lastUnreadable = nil
            RestoreLayout(activeProfile and profiles[activeProfile] or layouts[group])
        end
    elseif pending == "learn" then
        pending = nil
        SaveLayout()
        Message(("Learning bars for spec %d. Arrange them as you like."):format(group))
    elseif not activeProfile then
        SaveEdits()
    end
    RefreshUI()
end

local function Schedule()
    if timer then
        timer:Cancel()
        timer = nil
    end
    if groupReadable and group and (pending or next(dirty)) and not Actions.InCombat() then
        timer = C_Timer.NewTimer(settleTime, Process)
    end
end

frame:SetScript("OnEvent", function(_, event, slot)
    if restoring then return end

    if event == "PLAYER_LOGIN" then
        ForeverActionBarKeeperDB = ForeverActionBarKeeperDB or {}
        local db = ForeverActionBarKeeperDB
        db.layouts = db.layouts or {}
        db.profiles = db.profiles or {}
        db.bindings = db.bindings or {}
        db.bindings.spec = db.bindings.spec or {}
        db.bindings.zone = db.bindings.zone or {}
        layouts, profiles, bindings = db.layouts, db.profiles, db.bindings
        if addon.UI then addon.UI.Initialize() end
        return
    end
    if not layouts then return end

    if event == "PLAYER_LOGOUT" then
        if group and not pending and not activeProfile and ActiveGroup() == group and Actions.Safe() then SaveEdits() end
        return
    end

    if event == "PLAYER_SPECIALIZATION_CHANGED" and (Actions.IsSecret(slot) or slot ~= "player") then return end
    local changed = UpdateGroup()
    if event == "ZONE_CHANGED_NEW_AREA" or event == "PLAYER_ENTERING_WORLD" then checkZone = true end
    UpdateZone()
    if event == "PLAYER_REGEN_ENABLED" and groupReadable and group and not pending and profiles[bindings.combatEnd] then
        QueueRestore(bindings.combatEnd)
    end
    if event == "ACTIONBAR_SLOT_CHANGED" and groupReadable and group and not changed and not pending and not activeProfile
        and Actions.IsManagedSlot(slot) and Actions.CanTrackEdits() then
        -- Full-bar refreshes (0) also occur on form and page changes.
        dirty[slot] = true
    end
    Schedule()
    RefreshUI()
end)

for _, event in ipairs({
    "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "PLAYER_LOGOUT",
    "ACTIVE_TALENT_GROUP_CHANGED", "ACTIONBAR_SLOT_CHANGED", "ZONE_CHANGED_NEW_AREA",
    "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "CURSOR_CHANGED",
}) do
    frame:RegisterEvent(event)
end
for _, event in ipairs({
    "UPDATE_OVERRIDE_ACTIONBAR", "UPDATE_VEHICLE_ACTIONBAR", "UNIT_EXITED_VEHICLE",
    "UPDATE_POSSESS_BAR", "UPDATE_BONUS_ACTIONBAR", "UPDATE_SHAPESHIFT_FORM",
    "PLAYER_SPECIALIZATION_CHANGED",
}) do
    if C_EventUtils.IsEventValid(event) then frame:RegisterEvent(event) end
end

function Keeper.GetStatus()
    local active = groupReadable and group or nil
    local saved = {
        layouts and layouts[1] ~= nil or false,
        layouts and layouts[2] ~= nil or false,
    }
    local blocker = active and Actions.Blocker()
    local status
    if not active then
        status = "Waiting for an active dual-spec group."
    elseif pendingProfile then
        status = ("Restore queued for %s."):format(pendingProfile)
    elseif pending then
        status = pending == "learn" and "First capture queued." or "Restore queued."
    elseif lastSkipped and lastSkipped > 0 then
        status = ("Last restore skipped %d slot(s)."):format(lastSkipped)
    elseif lastUnreadable and lastUnreadable > 0 then
        status = ("Last capture could not read %d slot(s)."):format(lastUnreadable)
    elseif activeProfile then
        status = ("%s is active. Save to keep changes."):format(activeProfile)
    elseif saved[active] then
        status = "Tracking changes to this spec's bars."
    else
        status = "No bars saved for this spec."
    end
    local canSave = active ~= nil and not blocker and not pending
    return {
        group = active,
        saved = saved,
        activeProfile = activeProfile,
        text = blocker and (status .. " " .. blocker) or status,
        canSave = canSave,
        canManageProfiles = canSave,
        canRestore = active ~= nil and (activeProfile ~= nil or saved[active]) and pending ~= "restore",
    }
end

function Keeper.Save()
    if not layouts then return "Waiting for the addon to load." end
    if UpdateGroup() then Schedule() end
    local status = Keeper.GetStatus()
    if not status.canSave then
        RefreshUI()
        return status.text
    end
    SaveLayout()
    Schedule()
    RefreshUI()
    local label = activeProfile or ("spec %d"):format(group)
    if lastUnreadable > 0 then
        return ("Capture finished for %s. %d slot(s) could not be read."):format(label, lastUnreadable)
    end
    return ("Saved bars for %s."):format(label)
end

function Keeper.Restore()
    if not layouts then return "Waiting for the addon to load." end
    if UpdateGroup() then Schedule() end
    local status = Keeper.GetStatus()
    if not status.canRestore then
        RefreshUI()
        return status.text
    end
    -- Keep the saved layout intact when a slot-change batch is still in flight.
    QueueRestore(activeProfile)
    Schedule()
    RefreshUI()
    return ("Queued restore for %s."):format(activeProfile or ("spec %d"):format(group))
end

function Keeper.GetProfiles()
    local names = {}
    for name in pairs(profiles or {}) do names[#names + 1] = name end
    table.sort(names)
    return names
end

function Keeper.SaveProfile(name, overwrite)
    if not profiles then return "Waiting for the addon to load." end
    name = CleanText(name)
    if not name or #name > 64 or name:find("[|%c]") then return "Enter a profile name of up to 64 bytes." end
    local existing = profiles[name]
    if existing and not overwrite then return "A profile already has that name. Select it to update it." end
    if not existing and overwrite then return "Select an existing profile to update." end

    if UpdateGroup() then Schedule() end
    local status = Keeper.GetStatus()
    if not status.canManageProfiles then return status.text end
    local layout = existing or {}
    local unreadable = CaptureLayout(layout, false)
    if not next(layout) then return "The action bars could not be read." end
    profiles[name] = layout
    RefreshUI()
    if unreadable > 0 then return ("Saved %s. %d slot(s) could not be read."):format(name, unreadable) end
    return ("Saved %s."):format(name)
end

function Keeper.ApplyProfile(name)
    if not profiles then return "Waiting for the addon to load." end
    if Actions.IsSecret(name) or (name ~= nil and not profiles[name]) then return "Select a saved profile." end
    if UpdateGroup() then Schedule() end
    if not groupReadable or not group then return Keeper.GetStatus().text end
    if not name and not layouts[group] then return "This spec has no saved bars yet." end
    if name and not activeProfile and not pending and Actions.Safe() then SaveEdits() end
    QueueRestore(name)
    Schedule()
    RefreshUI()
    return ("Queued restore for %s."):format(name or ("spec %d"):format(group))
end

function Keeper.DeleteProfile(name)
    if not profiles or Actions.IsSecret(name) or not profiles[name] then return "Select a saved profile." end
    if name == activeProfile or name == pendingProfile then
        return "Apply a different layout before deleting this profile."
    end
    for _, rules in ipairs({ bindings.spec, bindings.zone }) do
        for key, target in pairs(rules) do
            if target == name then rules[key] = nil end
        end
    end
    if bindings.combatEnd == name then bindings.combatEnd = nil end
    profiles[name] = nil
    RefreshUI()
    return ("Deleted %s and its event bindings."):format(name)
end

local function BindingSlot(trigger, key)
    if not bindings or Actions.IsSecret(trigger) or Actions.IsSecret(key) then return end
    if trigger == "spec" and (key == 1 or key == 2) then return bindings.spec, key end
    if trigger == "zone" then
        local zone = CleanText(key)
        if zone then return bindings.zone, zone:lower() end
    elseif trigger == "combatEnd" then
        return bindings, "combatEnd"
    end
end

function Keeper.GetBoundProfile(trigger, key)
    local rules, index = BindingSlot(trigger, key)
    if rules then return rules[index] end
end

function Keeper.SetBinding(trigger, key, name)
    local rules, index = BindingSlot(trigger, key)
    if not rules then return "Choose an event and enter a zone name when required." end
    if Actions.IsSecret(name) or (name ~= nil and not profiles[name]) then return "Select a saved profile." end
    rules[index] = name
    RefreshUI()
    if name then return ("Event bound to %s."):format(name) end
    return "Event binding cleared."
end

SLASH_FOREVERACTIONBARKEEPER1 = "/fabk"
SlashCmdList.FOREVERACTIONBARKEEPER = function(input)
    local command = input:match("^%s*(%S*)"):lower()
    if command == "" and addon.UI then
        addon.UI.Toggle()
    elseif command == "status" then
        if layouts and UpdateGroup() then Schedule() end
        local status = Keeper.GetStatus()
        Message(status.group and ("Spec %d: %s"):format(status.group, status.text) or status.text)
    elseif command == "save" then
        Message(Keeper.Save())
    elseif command == "restore" then
        Message(Keeper.Restore())
    else
        Message("/fabk, /fabk status, /fabk save, /fabk restore")
    end
end
