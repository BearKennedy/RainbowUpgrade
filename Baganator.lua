local _, ns = ...

-- Baganator support. Baganator replaces Blizzard's bag frames, so Bags.lua never
-- sees its buttons. We register:
--  * a corner widget: an invisible 1x1 frame whose onUpdate puts our glow on the
--    item button itself (always returns false, so it never takes a corner slot);
--  * an upgrade plugin, so Baganator's own upgrade arrow/search uses our scoring.
-- Uses only Baganator's public API plus hooksecurefunc on its item buttons.

local WIDGET_ID = "rainbowupgrade_glow"
local MAX_TRIES = 20          -- per item link: give up after ~20 retries (0.5s apart)
local registered = false
local counter = 0             -- stable per-button index for /rgu test tier cycling
local tries = {}              -- itemLink -> "not ready" retry count (wiped on gear change)
local retryQueued = false

local function Refresh()
    if registered and Baganator and Baganator.API and Baganator.API.RequestItemButtonsRefresh then
        pcall(Baganator.API.RequestItemButtonsRefresh)
    end
end

local function QueueRetry()
    if retryQueued then return end
    retryQueued = true
    C_Timer.After(0.5, function() retryQueued = false; Refresh() end)
end

-- Item changed (or slot emptied) without our onUpdate seeing the new data yet:
-- drop the old glow. Runs after Baganator's SetItemDetails; if onUpdate already
-- ran synchronously for this item, rguBGR matches and the glow is kept.
local function OnItemDetails(button)
    local f = button.rguCorner
    if f and (button.BGR == nil or button.BGR.itemLink == nil or f.rguBGR ~= button.BGR) then
        ns.SetGlow(button, false)
    end
end

local function OnInit(itemButton)
    local f = CreateFrame("Frame", nil, itemButton)
    f:SetSize(1, 1)
    counter = counter + 1
    f.rguIndex = counter
    f.rguButton = itemButton
    itemButton.rguCorner = f
    if type(itemButton.SetItemDetails) == "function" then
        hooksecurefunc(itemButton, "SetItemDetails", OnItemDetails)
    end
    return f
end

local function OnUpdate(f, details)
    local button = f.rguButton
    if not button then return false end
    f.rguBGR = details
    local link = details and details.itemLink
    if not link or not ns.IsEnabled("bags") then
        ns.SetGlow(button, false)
        return false
    end
    local tier = ns.TierFor(link, f.rguIndex)
    if tier == nil then
        -- Item info not cached yet. Never return nil: Baganator would re-run (and
        -- hide/re-show) every widget in this corner each frame. Retry ourselves.
        local n = (tries[link] or 0) + 1
        tries[link] = n
        if n <= MAX_TRIES then QueueRetry() end
        tier = false
    end
    ns.SetGlow(button, tier or false, button.icon)
    return false
end

local function UpgradeCallback(link)
    if not ns.IsEnabled("bags") then return false end
    local t = ns.IsUpgrade(link)
    if t == nil then return nil end
    return t and true or false
end

local function Register()
    if registered or not (Baganator and Baganator.API and Baganator.API.RegisterCornerWidget) then return end
    registered = true
    local ok, err = pcall(Baganator.API.RegisterCornerWidget, "RainbowUpgrade glow", WIDGET_ID, OnUpdate, OnInit,
        { corner = "top_left", priority = 1 }, true)
    if not ok and ns.debug then ns.Print("Baganator widget: " .. tostring(err)) end
    if Baganator.API.RegisterUpgradePlugin then
        ok, err = pcall(Baganator.API.RegisterUpgradePlugin, "RainbowUpgrade", "rainbowupgrade", UpgradeCallback)
        if not ok and ns.debug then ns.Print("Baganator upgrade plugin: " .. tostring(err)) end
    end
end

-- Settings / test mode / area toggles all call HideAllGlows: re-run Baganator widgets after
local hideAll = ns.HideAllGlows
function ns.HideAllGlows()
    hideAll()
    Refresh()
end

function ns.BaganatorStatus()
    if not (Baganator and Baganator.API) then return "Baganator: not loaded" end
    if not registered then return "Baganator: loaded, integration NOT registered" end
    local ok, active = pcall(Baganator.API.IsCornerWidgetActive, WIDGET_ID)
    return ("Baganator: integration active, glow widget %s"):format(
        not ok and "unknown" or active and "active" or "REMOVED (re-add 'RainbowUpgrade glow' in Baganator settings > Icons)")
end

local events = CreateFrame("Frame")
for _, e in ipairs({ "ADDON_LOADED", "PLAYER_EQUIPMENT_CHANGED", "PLAYER_LEVEL_UP", "PLAYER_SPECIALIZATION_CHANGED",
    "TRAIT_CONFIG_LIST_UPDATED", "TRAIT_CONFIG_UPDATED", "ACTIVE_COMBAT_CONFIG_CHANGED", "PLAYER_ROLES_ASSIGNED" }) do
    pcall(events.RegisterEvent, events, e)
end
events:SetScript("OnEvent", function(_, event, arg)
    if event == "ADDON_LOADED" then
        if arg == "Baganator" then Register() end
    elseif event ~= "PLAYER_SPECIALIZATION_CHANGED" or arg == nil or arg == "player" then
        -- Core clears the score cache on these; Baganator defers the refresh a frame
        wipe(tries)
        Refresh()
    end
end)

Register()
