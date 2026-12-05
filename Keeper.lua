local _, addon = ...
local Actions = addon.Actions
local frame = CreateFrame("Frame")
local settleTime = 0.75
local layouts
local group
local pending
local timer
local restoring = false
local dirty = {}
local observed = {}
local lastSkipped

local function Message(text)
    print("|cff8fd57fForever Action Bar Keeper:|r " .. text)
end

local function ActiveGroup()
    local active = C_SpecializationInfo.GetActiveSpecGroup()
    if active and active > 0 then return active end
end

local function SaveLayout()
    local layout = {}
    for _, slot in ipairs(Actions.slots) do
        layout[slot] = Actions.Read(slot)
        observed[slot] = layout[slot]
    end
    layouts[group] = layout
    dirty = {}
    lastSkipped = nil
end

local function SaveEdits()
    local layout = layouts[group]
    if not layout then return end
    for slot in pairs(dirty) do
        local current = Actions.Read(slot)
        if not Actions.Same(observed[slot], current) then
            layout[slot] = current
            observed[slot] = current
        end
    end
    dirty = {}
end

local function RestoreLayout()
    local layout = layouts[group]
    lastSkipped = 0
    restoring = true
    for _, slot in ipairs(Actions.slots) do
        local wanted = layout[slot]
        if wanted ~= nil and not Actions.RestoreSlot(slot, wanted) then
            lastSkipped = lastSkipped + 1
        end
        observed[slot] = Actions.Read(slot)
    end
    restoring = false
    if lastSkipped > 0 then
        Message(("Spec %d has %d slot(s) that could not be restored. Fix those slots or retry with /fabk restore."):format(group, lastSkipped))
    end
end

local function UpdateGroup()
    local active = ActiveGroup()
    if active == group then return false end
    group = active
    -- Slot-change events can arrive before the spec signal. Drop that batch so
    -- Blizzard's incoming slot changes cannot overwrite the outgoing layout.
    dirty = {}
    pending = group and (layouts[group] and "restore" or "learn")
    lastSkipped = nil
    return true
end

local function Process()
    timer = nil
    if UpdateGroup() then
        timer = C_Timer.NewTimer(settleTime, Process)
        return
    end
    if not group or not Actions.Safe() then return end

    if pending == "restore" then
        pending = nil
        RestoreLayout()
    elseif pending == "learn" then
        pending = nil
        SaveLayout()
        Message(("Learning bars for spec %d. Arrange them as you like."):format(group))
    else
        SaveEdits()
    end
end

local function Schedule()
    if timer then
        timer:Cancel()
        timer = nil
    end
    if group and (pending or next(dirty)) and not InCombatLockdown() then
        timer = C_Timer.NewTimer(settleTime, Process)
    end
end

frame:SetScript("OnEvent", function(_, event, slot)
    if restoring then return end

    if event == "PLAYER_LOGIN" then
        ForeverActionBarKeeperDB = ForeverActionBarKeeperDB or {}
        ForeverActionBarKeeperDB.layouts = ForeverActionBarKeeperDB.layouts or {}
        layouts = ForeverActionBarKeeperDB.layouts
        return
    end
    if not layouts then return end

    if event == "PLAYER_LOGOUT" then
        if group and not pending and ActiveGroup() == group and Actions.Safe() then SaveEdits() end
        return
    end

    local changed = UpdateGroup()
    if event == "ACTIONBAR_SLOT_CHANGED" and not changed and not pending then
        -- Full-bar refreshes (0) also occur on form and page changes.
        if not Actions.IsManagedSlot(slot) or InCombatLockdown() then return end
        dirty[slot] = true
    end
    Schedule()
end)

for _, event in ipairs({
    "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "PLAYER_LOGOUT",
    "ACTIVE_TALENT_GROUP_CHANGED", "ACTIONBAR_SLOT_CHANGED",
    "PLAYER_REGEN_ENABLED", "CURSOR_CHANGED",
}) do
    frame:RegisterEvent(event)
end
for _, event in ipairs({
    "UPDATE_OVERRIDE_ACTIONBAR", "UPDATE_VEHICLE_ACTIONBAR", "UNIT_EXITED_VEHICLE",
    "UPDATE_POSSESS_BAR", "UPDATE_BONUS_ACTIONBAR", "UPDATE_SHAPESHIFT_FORM",
}) do
    if C_EventUtils.IsEventValid(event) then frame:RegisterEvent(event) end
end

SLASH_FOREVERACTIONBARKEEPER1 = "/fabk"
SlashCmdList.FOREVERACTIONBARKEEPER = function(input)
    local command = input:match("^%s*(%S*)"):lower()
    if not layouts then return end
    if UpdateGroup() then Schedule() end
    if command == "status" then
        if not group then
            Message("Waiting for an active dual-spec group.")
        elseif pending then
            Message(("Spec %d is waiting to %s."):format(group, pending == "learn" and "capture its bars" or "restore its bars"))
        elseif lastSkipped and lastSkipped > 0 then
            Message(("Spec %d is tracked. Its last restore skipped %d slot(s)."):format(group, lastSkipped))
        else
            Message(("Tracking spec %d."):format(group))
        end
    elseif command == "save" then
        if not group or not Actions.Safe() then
            Message("Save while out of combat, on your normal bars, with an empty cursor.")
            return
        end
        pending = nil
        SaveLayout()
        Schedule()
        Message(("Saved bars for spec %d."):format(group))
    elseif command == "restore" then
        if not group or not layouts[group] then
            Message("This spec has no saved bars yet. Arrange its bars and use /fabk save.")
            return
        end
        -- When already tracking this spec, preserve the saved layout rather
        -- than folding an in-flight slot-change batch into a manual restore.
        dirty = {}
        pending = "restore"
        Schedule()
        Message(("Queued restore for spec %d."):format(group))
    else
        Message("/fabk status, /fabk save, /fabk restore")
    end
end
