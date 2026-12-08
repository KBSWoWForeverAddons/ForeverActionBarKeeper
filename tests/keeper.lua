-- Run from the repository root with Lua 5.1.
local events, messages, timers, buttons = {}, {}, {}, {}
local bars, cursor, active = {}, nil, 1
local combat, vehicle, writes = false, false, 0
local zone = "Training Grounds"
local unavailable, macros = {}, { [1] = "Heal", [121] = "Travel" }
local minimapTicker
local function InspectSecret() error("secret value inspected") end
local secret = setmetatable({}, {
    __lt = InspectSecret, __index = InspectSecret, __tostring = InspectSecret,
    __add = InspectSecret, __mul = InspectSecret,
})
issecretvalue = function(value) return rawequal(value, secret) end

local function Fire(event, ...)
    for _, frame in ipairs(events[event] or {}) do
        frame.scripts.OnEvent(frame, event, ...)
    end
end

local function Set(slot, action)
    bars[slot] = action
    Fire("ACTIONBAR_SLOT_CHANGED", slot)
end

local function Spell(id)
    return { kind = "spell", id = id }
end

local function Tick()
    local batch = timers
    timers = {}
    for _, timer in ipairs(batch) do
        if not timer.cancelled then timer.callback() end
    end
end

local function Command(command)
    SlashCmdList.FOREVERACTIONBARKEEPER(command)
end

local function CheckSlot(slot, id)
    assert((bars[slot] and bars[slot].id) == id, ("unexpected action in slot %d"):format(slot))
end

local function Write()
    writes = writes + 1
    assert(not combat and not vehicle, "bar mutation during combat or a vehicle override")
end

local function Pickup(kind, id)
    Write()
    if not unavailable[id] then cursor = { kind = kind, id = id } end
    Fire("CURSOR_CHANGED")
end

local function False() return false end
InCombatLockdown = function() return combat end
GetCursorInfo = function()
    if issecretvalue(cursor) then return cursor end
    return cursor and cursor.kind
end
GetActionInfo = function(slot)
    assert(slot <= 120 or slot >= 145, "read temporary bar")
    local action = bars[slot]
    if action then return action.kind, action.id end
end
GetActionText = function(slot) return bars[slot] and macros[bars[slot].id] end
GetNumMacros = function() return 1, 1 end
GetMacroInfo = function(index) return macros[index] end
PickupMacro = function(index) Pickup("macro", index) end
PickupAction = function(slot)
    Write()
    cursor = bars[slot]
    Set(slot, nil)
    Fire("CURSOR_CHANGED")
end
PlaceAction = function(slot)
    Write()
    local previous = bars[slot]
    Set(slot, assert(cursor))
    cursor = previous
    Fire("CURSOR_CHANGED")
end
ClearCursor = function()
    Write()
    cursor = nil
    Fire("CURSOR_CHANGED")
end
local Widget = {}
function Widget:SetScript(event, script) self.scripts[event] = script end
function Widget:HookScript(event, hook)
    local script = self.scripts[event]
    self.scripts[event] = function(...)
        if script then script(...) end
        hook(...)
    end
end
function Widget:RegisterEvent(event)
    events[event] = events[event] or {}
    table.insert(events[event], self)
end
function Widget:Show()
    self.shown = true
    if self.scripts.OnShow then self.scripts.OnShow(self) end
end
function Widget:Hide()
    self.shown = false
    if self.scripts.OnHide then self.scripts.OnHide(self) end
end
function Widget:IsShown() return self.shown end
function Widget:SetShown(shown)
    if shown then self:Show() else self:Hide() end
end
function Widget:SetText(text)
    self.text = text
    if self.kind == "Button" then buttons[text] = self end
    if self.kind == "EditBox" and self.scripts.OnTextChanged then self.scripts.OnTextChanged(self) end
end
function Widget:Click()
    assert(self.shown and self.enabled ~= false, "clicked a hidden or disabled button")
    self.scripts.OnClick(self)
end
function Widget:SetEnabled(enabled) self.enabled = enabled end
function Widget:GetText() return self.text or "" end
function Widget:GetParent() return self.parent end
function Widget:SetFrameStrata(strata) self.strata = strata end
function Widget:SetToplevel(topLevel) self.topLevel = topLevel end
function Widget:Raise() self.raises = (self.raises or 0) + 1 end
function Widget:SetMovable(movable) self.movable = movable end
function Widget:StartMoving() self.moving = true end
function Widget:StopMovingOrSizing() self.moving = false end
function Widget:GetCenter() return self.x or 960, self.y or 540 end
function Widget:SetPoint(...)
    if self.name == "ForeverActionBarKeeperMinimapButton" then
        assert(not combat, "minimap button anchored during combat")
    end
    self.point = { ... }
end
local function Noop() end
for _, method in ipairs({
    "SetSize", "SetBackdrop", "SetBackdropColor", "SetBackdropBorderColor",
    "EnableMouse", "SetAllPoints", "SetColorTexture", "SetWidth", "SetJustifyH",
    "RegisterForClicks", "RegisterForDrag", "SetHighlightTexture", "SetTexture",
    "SetTexCoord", "SetClampedToScreen", "ClearAllPoints", "SetAutoFocus", "SetMaxLetters",
    "ClearFocus", "SetWordWrap", "SetMaxLines", "EnableMouseWheel", "SetDontSavePosition",
}) do
    Widget[method] = Noop
end
CreateFrame = function(kind, name, parent)
    local frame = setmetatable({ kind = kind, name = name, parent = parent, shown = true, scripts = {} }, { __index = Widget })
    if name then _G[name] = frame end
    return frame
end
function Widget:CreateFontString()
    local label = CreateFrame("FontString", nil, self)
    self.labels = self.labels or {}
    table.insert(self.labels, label)
    return label
end
function Widget:CreateTexture() return CreateFrame("Texture") end
local minimapX = 800
UIParent = { GetEffectiveScale = function() return 1 end, GetCenter = Widget.GetCenter }
Minimap = {
    IsVisible = function() return true end,
    GetCenter = function() return minimapX, 500 end,
    GetWidth = function() return 140 end,
    GetHeight = function() return 140 end,
    GetEffectiveScale = UIParent.GetEffectiveScale,
}
GetCursorPosition = function() return minimapX, 574 end
GetRealZoneText = function() return zone end
C_Timer = { NewTimer = function(_, callback)
    local timer = { callback = callback, Cancel = function(self) self.cancelled = true end }
    timers[#timers + 1] = timer
    return timer
end, NewTicker = function(_, callback) minimapTicker = callback end }
C_ActionBar = {
    HasVehicleActionBar = function() return vehicle end,
    HasOverrideActionBar = False,
    HasTempShapeshiftActionBar = False,
    IsPossessBarVisible = False,
}
C_EventUtils = { IsEventValid = function(event) return event ~= "UPDATE_POSSESS_BAR" end }
C_SpecializationInfo = { GetActiveSpecGroup = function() return active end }
C_Spell = { PickupSpell = function(id) Pickup("spell", id) end }
C_Item = { PickupItem = function(id) Pickup("item", id) end }
Constants = { MacroConsts = { MAX_ACCOUNT_MACROS = 120 } }
SlashCmdList = {}
UISpecialFrames = {}
local originalPrint = print
print = function(message) messages[#messages + 1] = message end

local function Login()
    events, buttons = {}, {}
    UISpecialFrames = {}
    local addon = {}
    assert(loadfile("Actions.lua"))("ForeverActionBarKeeper", addon)
    assert(loadfile("Keeper.lua"))("ForeverActionBarKeeper", addon)
    assert(loadfile("UI.lua"))("ForeverActionBarKeeper", addon)
    Fire("PLAYER_LOGIN")
    Fire("PLAYER_ENTERING_WORLD")
    Tick()
    return addon
end

bars[1], bars[73], bars[85], bars[97], bars[145] = Spell(11), Spell(13), Spell(14), Spell(15), Spell(16)
bars[4] = { kind = "macro", id = 121 }
Login()
assert(writes == 0, "first visit should only learn")
assert(not events.UPDATE_POSSESS_BAR, "skip optional events that the client does not expose")
local layouts = ForeverActionBarKeeperDB.layouts

-- A cursor drag records the final action or intentional blank. Page and form
-- refreshes leave the caster and bonus pages in the same dual-spec group.
cursor = bars[1]
Set(1, nil)
Tick()
assert(layouts[1][1].id == 11)
Set(2, cursor)
cursor = nil
Fire("CURSOR_CHANGED")
Fire("UPDATE_SHAPESHIFT_FORM")
Fire("ACTIONBAR_SLOT_CHANGED", 0)
Fire("ACTIONBAR_SLOT_CHANGED", -1)
Tick()
assert(layouts[1][1] == false and layouts[1][2].id == 11)
assert(layouts[1][73].id == 13 and layouts[1][85].id == 14 and layouts[1][97].id == 15)

-- Some native swaps send slot notifications before updating the active group.
Set(2, Spell(22))
active = 2
Fire("ACTIVE_TALENT_GROUP_CHANGED")
Set(73, Spell(23))
Set(85, Spell(24))
Set(97, Spell(25))
Set(4, nil)
Tick()
assert(layouts[1][2].id == 11 and layouts[2][2].id == 22)

-- If Blizzard leaves the wrong group's bars in place, recover the original
-- physical slots, including hidden Druid and extra action bars.
active = 1
Fire("ACTIVE_TALENT_GROUP_CHANGED")
Set(1, Spell(21))
Set(145, Spell(26))
Tick()
CheckSlot(1, nil)
CheckSlot(2, 11)
CheckSlot(4, 121)
CheckSlot(73, 13)
CheckSlot(85, 14)
CheckSlot(97, 15)
CheckSlot(145, 16)

-- Combat, vehicle and a held cursor all defer an automatic restore.
local before = writes
combat = true
active = 2
Fire("ACTIVE_TALENT_GROUP_CHANGED")
Tick()
combat, vehicle = false, true
Fire("PLAYER_REGEN_ENABLED")
Tick()
vehicle, cursor = false, Spell(99)
Fire("UPDATE_VEHICLE_ACTIONBAR")
Tick()
assert(writes == before and cursor.id == 99)
cursor = nil
Fire("CURSOR_CHANGED")
Tick()
CheckSlot(2, 22)
CheckSlot(4, nil)
CheckSlot(73, 23)

-- Unsupported actions and unavailable spells leave the current slot alone.
-- An unchanged notification after a partial restore cannot erase the backup.
unavailable[11] = true
bars[7] = { kind = "unsupported", id = 70 }
active = 1
Fire("ACTIVE_TALENT_GROUP_CHANGED")
Tick()
CheckSlot(2, 22)
CheckSlot(7, 70)
Fire("ACTIONBAR_SLOT_CHANGED", 2)
Set(3, Spell(31))
Tick()
assert(layouts[1][2].id == 11 and layouts[1][3].id == 31)
unavailable[11] = nil
Command("restore")
Tick()
CheckSlot(2, 11)

-- Never apply a queued restore for the group the player just left.
active = 2
Fire("ACTIVE_TALENT_GROUP_CHANGED")
active = 1
Fire("ACTIVE_TALENT_GROUP_CHANGED")
Set(2, Spell(88))
Tick()
CheckSlot(2, 11)

-- A reload uses the saved layout for the current character and group.
bars[2] = Spell(99)
Login()
CheckSlot(2, 11)
CheckSlot(3, 31)

-- The minimap opens the panel. Both entry points use the same live state.
local minimapButton = assert(ForeverActionBarKeeperMinimapButton)
assert(minimapButton.shown and minimapButton.parent == UIParent and minimapButton.point[2] == UIParent)
minimapButton.scripts.OnDragStart()
minimapButton.scripts.OnDragStop()
local minimapAngle = assert(ForeverActionBarKeeperDB.minimapAngle)
assert(math.abs(minimapAngle - math.pi / 2) < 0.001)
minimapButton.scripts.OnClick()
local save = assert(buttons["Save Current Bars"])
local restore = assert(buttons["Restore Saved Bars"])
local panel = assert(ForeverActionBarKeeperPanel)
local title = assert(ForeverActionBarKeeperPanelTitle)
local function PanelHasText(text)
    for _, label in ipairs(panel.labels) do
        if label.text and label.text:find(text, 1, true) then return true end
    end
    return false
end
assert(panel.shown and save.enabled and restore.enabled)
assert(panel.movable and panel.topLevel and panel.strata == "FULLSCREEN_DIALOG" and panel.raises > 0)
local raises = panel.raises
title.scripts.OnMouseDown(title, "LeftButton")
assert(panel.raises > raises, "clicking the title should bring the panel forward")
title.scripts.OnDragStart(title)
assert(panel.moving)
panel.x, panel.y = 1020, 510
title.scripts.OnDragStop(title)
assert(not panel.moving and panel.point[4] == 60 and panel.point[5] == -30)
-- WoW's Escape handler closes shown frames registered in UISpecialFrames.
for _, name in ipairs(UISpecialFrames) do
    if name == panel.name then _G[name]:Hide() end
end
assert(not panel.shown)
Command("")
assert(panel.shown)
Command("")
assert(not panel.shown)
Command("")
assert(panel.shown)
local profileName = ForeverActionBarKeeperProfileName
profileName.scripts.OnEscapePressed(profileName)
assert(not panel.shown, "Escape should also close the panel while editing a profile name")
Command("")
assert(panel.shown)

before = writes
combat = true
Fire("PLAYER_REGEN_DISABLED")
minimapX = 700
minimapButton.scripts.OnDragStart()
minimapTicker()
assert(ForeverActionBarKeeperDB.minimapAngle == minimapAngle)
assert(not save.enabled and restore.enabled and PanelHasText("Combat is active"))
bars[2] = Spell(99)
restore.scripts.OnClick()
Tick()
assert(not restore.enabled and writes == before)
combat, vehicle = false, true
Fire("PLAYER_REGEN_ENABLED")
Tick()
assert(not save.enabled and not restore.enabled and writes == before)
assert(PanelHasText("Restore queued") and PanelHasText("Waiting for normal action bars"))
vehicle = false
Fire("UPDATE_VEHICLE_ACTIONBAR")
Tick()
CheckSlot(2, 11)
assert(save.enabled and restore.enabled)

-- A secret slot, cursor, or group cannot replace a backup or mutate the bars.
before = writes
minimapX = secret
minimapTicker()
Fire("ACTIONBAR_SLOT_CHANGED", secret)
bars[2] = Spell(secret)
Fire("ACTIONBAR_SLOT_CHANGED", 2)
Tick()
assert(layouts[1][2].id == 11)
save.scripts.OnClick()
assert(layouts[1][2].id == 11)
restore.scripts.OnClick()
Tick()
assert(writes == before and issecretvalue(bars[2].id))
cursor = secret
Fire("CURSOR_CHANGED")
assert(not save.enabled)
restore.scripts.OnClick()
Tick()
assert(not restore.enabled and writes == before and issecretvalue(cursor))
active, cursor = secret, nil
Fire("ACTIVE_TALENT_GROUP_CHANGED")
bars[2] = Spell(99)
Tick()
assert(not save.enabled and not restore.enabled and writes == before)
active = 1
Fire("ACTIVE_TALENT_GROUP_CHANGED")
Tick()
CheckSlot(2, 11)

before = writes
Command("restore")
Tick()
assert(writes == before, "already correct bars should not be rewritten")

Set(2, Spell(44))
Fire("PLAYER_LOGOUT")
assert(layouts[1][2].id == 44, "logout must flush a pending user edit")

-- Named snapshots are explicit and keep the automatically tracked spec layout.
local Keeper = Login().Keeper
Command("")
assert(ForeverActionBarKeeperPanel.point[4] == 60 and ForeverActionBarKeeperPanel.point[5] == -30,
    "the panel should remember where it was moved")
ForeverActionBarKeeperProfileName:SetText("Raid")
buttons.Create:Click()
Keeper.SaveProfile("Exploring")
local profiles = Keeper.GetProfiles()
assert(#profiles == 2 and profiles[1] == "Exploring" and profiles[2] == "Raid")
ForeverActionBarKeeperProfileRow2:Click()
buttons.Apply:Click()
Tick()
assert(Keeper.GetStatus().activeProfile == "Raid")
Set(2, Spell(95))
Tick()
assert(layouts[1][2].id == 44, "edits to a named profile must not overwrite spec bars")
Keeper.SaveProfile("Raid")
Keeper.ApplyProfile(nil)
Tick()
Keeper.ApplyProfile("Raid")
Tick()
CheckSlot(2, 44)

Set(2, Spell(95))
Keeper.SaveProfile("Raid", true)
Keeper.ApplyProfile(nil)
Tick()
CheckSlot(2, 44)
before, combat = writes, true
Fire("PLAYER_REGEN_DISABLED")
assert(not buttons.Create.enabled and not buttons.Update.enabled and buttons.Apply.enabled)
Keeper.SaveProfile("Combat")
buttons.Apply:Click()
Tick()
assert(#Keeper.GetProfiles() == 2 and writes == before and not Keeper.GetStatus().activeProfile)
combat = false
Fire("PLAYER_REGEN_ENABLED")
Tick()
CheckSlot(2, 95)
assert(Keeper.GetStatus().activeProfile == "Raid")

-- A spec change replaces a profile request deferred for the outgoing spec.
ForeverActionBarKeeperBindSpec2:Click()
assert(Keeper.GetBoundProfile("spec", 2) == "Raid")
combat = true
Fire("PLAYER_REGEN_DISABLED")
Keeper.ApplyProfile("Exploring")
active = 2
Fire("ACTIVE_TALENT_GROUP_CHANGED")
combat = false
Fire("PLAYER_REGEN_ENABLED")
Tick()
CheckSlot(2, 95)
assert(Keeper.GetStatus().activeProfile == "Raid")
ForeverActionBarKeeperClearSpec2:Click()

-- Zone changes use readable names, and combat-end rules wait for normal bars.
Keeper.SetBinding("zone", "  library  ", "Exploring")
zone = secret
Fire("ZONE_CHANGED_NEW_AREA")
Tick()
CheckSlot(2, 95)
zone = "Library"
Fire("ZONE_CHANGED_NEW_AREA")
Tick()
CheckSlot(2, 44)
assert(Keeper.GetStatus().activeProfile == "Exploring")
Keeper.SetBinding("combatEnd", nil, "Raid")
combat = true
Fire("PLAYER_REGEN_DISABLED")
combat, vehicle = false, true
Fire("PLAYER_REGEN_ENABLED")
Tick()
CheckSlot(2, 44)
vehicle = false
Fire("UPDATE_VEHICLE_ACTIONBAR")
Tick()
CheckSlot(2, 95)
assert(Keeper.GetStatus().activeProfile == "Raid")

ForeverActionBarKeeperProfileRow1:Click()
buttons.Delete:Click()
assert(#Keeper.GetProfiles() == 2)
buttons["Confirm Delete"]:Click()
assert(#Keeper.GetProfiles() == 1 and not Keeper.GetBoundProfile("zone", "Library"))
originalPrint("Forever Action Bar Keeper regression tests passed")
