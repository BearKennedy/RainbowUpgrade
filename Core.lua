local addonName, ns = ...

ns.defaults = {
    enabled = true, bags = true, quests = true, auction = true, merchant = true, loot = true, tooltip = true, sound = true,
    sounds = {}, -- [tier] = sound kit ID, see ns.SOUNDS in Loot.lua
    glow = { topStyle = "divine", intensity = 0.9, speed = 1, fill = true, bloom = true, sparkles = true, size = 6 },
}
ns.testMode = false

local AREAS = { bags = true, quests = true, auction = true, merchant = true, loot = true, tooltip = true, sound = true }

-- Cycled by /rgu test so every tier look can be previewed
ns.TEST_TIERS = { "bronze", "silver", "gold", "rainbow" }
local THROTTLE = 0.25

function ns.Print(msg)
    DEFAULT_CHAT_FRAME:AddMessage("|cffff66ccRainbowUpgrade|r: " .. tostring(msg))
end

function ns.IsEnabled(area)
    local db = RainbowUpgradeDB or ns.defaults
    if not db.enabled then return false end
    return area == nil or db[area] ~= false
end

-- Safe wrappers around the glow API owned by Glow.lua
-- tier: "bronze" | "silver" | "gold" | "rainbow" (true = "rainbow"); falsy hides
-- region (optional): the icon texture to glow over
function ns.SetGlow(button, tier, region)
    if not button or not ns.Glow then return end
    if tier then
        ns.Glow.Show(button, type(tier) == "string" and tier or "rainbow", region)
    else
        ns.Glow.Hide(button)
    end
end

-- Tier for a link, honouring /rgu test (n cycles the preview tiers)
function ns.TierFor(link, n)
    if not link then return false end
    if ns.testMode then
        local t = ns.TEST_TIERS
        return t[((n or 1) - 1) % #t + 1]
    end
    return ns.IsUpgrade(link)
end

function ns.HideAllGlows()
    if ns.Glow and ns.Glow.HideAll then ns.Glow.HideAll() end
end

-- Fill missing keys (recursively) from defaults without overwriting saved values
function ns.MergeDefaults(dst, src)
    for k, v in pairs(src) do
        if type(v) == "table" then
            if type(dst[k]) ~= "table" then dst[k] = {} end
            ns.MergeDefaults(dst[k], v)
        elseif dst[k] == nil then
            dst[k] = v
        end
    end
    return dst
end

-- Push saved glow options into Glow.lua (call after any option change)
function ns.ApplyGlowStyle()
    local db = RainbowUpgradeDB
    if db and db.glow and ns.Glow and ns.Glow.SetStyle then
        local ok, err = pcall(ns.Glow.SetStyle, db.glow)
        if not ok and ns.debug then ns.Print(err) end
    end
end

-- Refresh plumbing ---------------------------------------------------------

local refreshers = {}
local pending, elapsed = false, 0
local throttleFrame = CreateFrame("Frame")
throttleFrame:Hide()

function ns.RegisterRefresher(fn)
    refreshers[#refreshers + 1] = fn
end

local function RunRefreshers()
    for _, fn in ipairs(refreshers) do
        local ok, err = pcall(fn)
        if not ok and ns.debug then ns.Print(err) end
    end
end

throttleFrame:SetScript("OnUpdate", function(self, dt)
    elapsed = elapsed + dt
    if elapsed >= THROTTLE then
        self:Hide()
        pending = false
        RunRefreshers()
    end
end)

function ns.RequestRefresh()
    if pending then return end
    pending, elapsed = true, 0
    throttleFrame:Show()
end

-- Events -------------------------------------------------------------------

local events = CreateFrame("Frame")

local function SafeRegister(event)
    pcall(events.RegisterEvent, events, event)
end

local function InvalidateScores()
    if ns.ClearScoreCache then ns.ClearScoreCache() end
end

local function ScoresChanged() InvalidateScores(); ns.RequestRefresh() end

local handlers = {
    ADDON_LOADED = function(name)
        if name ~= addonName then return end
        RainbowUpgradeDB = ns.MergeDefaults(RainbowUpgradeDB or {}, ns.defaults)
        if not RainbowUpgradeDB.divineAdded then -- once: move everyone to the new top tier look
            RainbowUpgradeDB.divineAdded = true
            RainbowUpgradeDB.glow.topStyle = "divine"
        end
        ns.debug = RainbowUpgradeDB.debug and true or false
        ns.ApplyGlowStyle()
    end,
    PLAYER_LOGIN = ScoresChanged,
    PLAYER_EQUIPMENT_CHANGED = ScoresChanged,
    PLAYER_LEVEL_UP = ScoresChanged,
    PLAYER_SPECIALIZATION_CHANGED = function(unit)
        if unit == nil or unit == "player" then ScoresChanged() end
    end,
    -- Forever: talents decide the spec; the group role decides cat vs bear
    TRAIT_CONFIG_LIST_UPDATED = ScoresChanged, -- talents finished loading after login
    TRAIT_CONFIG_UPDATED = ScoresChanged,
    ACTIVE_COMBAT_CONFIG_CHANGED = ScoresChanged,
    PLAYER_ROLES_ASSIGNED = ScoresChanged,
    BAG_UPDATE_DELAYED = function() ns.RequestRefresh() end,
    -- Only on success: failed/nonexistent lookups would re-request every refresh and loop
    GET_ITEM_INFO_RECEIVED = function(_, success) if success then ns.RequestRefresh() end end,
}

for event in pairs(handlers) do SafeRegister(event) end
events:SetScript("OnEvent", function(_, event, ...)
    local fn = handlers[event]
    if fn then fn(...) end
end)

-- Slash command ------------------------------------------------------------

local function Apply()
    ns.HideAllGlows()
    ns.RequestRefresh()
end

local function Status()
    local db = RainbowUpgradeDB
    local function s(v) return v and "|cff00ff00on|r" or "|cffff0000off|r" end
    ns.Print(("addon %s, bags %s, quests %s, auction %s, merchant %s, loot %s, tooltip %s, sound %s%s"):format(
        s(db.enabled), s(db.bags), s(db.quests), s(db.auction), s(db.merchant), s(db.loot), s(db.tooltip), s(db.sound),
        ns.testMode and " (test mode)" or ""))
end

SLASH_RAINBOWUPGRADE1 = "/rgu"
SlashCmdList.RAINBOWUPGRADE = function(msg)
    local db = RainbowUpgradeDB
    if not db then return end
    local cmd, arg = strsplit(" ", strlower(strtrim(msg or "")), 2)

    if cmd == "" or cmd == "toggle" then
        db.enabled = not db.enabled
    elseif cmd == "on" or cmd == "off" then
        if arg and AREAS[arg] then
            db[arg] = (cmd == "on")
        else
            db.enabled = (cmd == "on")
        end
    elseif AREAS[cmd] then
        db[cmd] = not db[cmd]
    elseif cmd == "test" then
        ns.testMode = not ns.testMode
        ns.Print(ns.testMode and "test mode ON: every bag/loot item cycles bronze/silver/gold/top (open your bags)"
            or "test mode off")
    elseif cmd == "diag" then
        if ns.ScanBags then
            local ok, err = pcall(ns.ScanBags)
            if not ok then ns.Print("bag scan error: " .. tostring(err)) end
        end
        local st = ns.bagStats
        if st then
            local t = st.tiers
            ns.Print(("bags: %d frame(s) shown, %d button(s), %d link(s); bronze %d, silver %d, gold %d, top %d%s"):format(
                st.frames, st.buttons, st.links, t.bronze or 0, t.silver or 0, t.gold or 0, t.rainbow or 0,
                ns.testMode and " (test mode)" or ""))
            if st.frames > 0 then ns.Print("frames: " .. table.concat(st.names, ", ")) end
            if st.frames == 0 and not (Baganator and Baganator.API) then
                ns.Print("no Blizzard bag frame is open: open your bags first (a bag addon replaces them?)")
            end
        end
        ns.Print(("bags area %s, glow API %s"):format(ns.IsEnabled("bags") and "enabled" or "DISABLED",
            ns.Glow and ns.Glow.Show and "ok" or "MISSING"))
        if ns.BaganatorStatus then ns.Print(ns.BaganatorStatus()) end
        if ns.DialogueUIStatus then ns.Print(ns.DialogueUIStatus()) end
        return
    elseif cmd == "debug" then
        db.debug = not db.debug
        ns.debug = db.debug
        ns.Print("debug " .. (db.debug and "on (errors print to chat)" or "off"))
        return
    elseif cmd == "config" or cmd == "options" then
        if ns.OpenOptions then ns.OpenOptions() end
        return
    elseif cmd == "status" then
        -- fall through to Status()
    else
        ns.Print("/rgu [toggle | on | off | on <area> | off <area> | <area> | test | diag | status | config | debug]")
        ns.Print("/rgu config (or options): open the glow settings panel")
        ns.Print("areas: bags, quests, auction, merchant, loot, tooltip, sound")
        return
    end
    Apply()
    Status()
end

-- Minimap AddOn compartment (wired up by the TOC's AddonCompartment* fields) --

function RainbowUpgrade_OnCompartmentClick(_, button)
    if button == "RightButton" then -- silent: the glows themselves show it's on
        ns.testMode = not ns.testMode
        Apply()
    elseif ns.OpenOptions then
        ns.OpenOptions()
    end
end

function RainbowUpgrade_OnCompartmentEnter(_, menuButton)
    local db = RainbowUpgradeDB
    local tt = GameTooltip
    local getMeta = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
    local version = getMeta and getMeta(addonName, "Version") or ""
    local KEY_R, KEY_G, KEY_B = 0.25, 0.65, 1    -- blue action keys (left column)
    local function Row(key, action) tt:AddDoubleLine(key, action, KEY_R, KEY_G, KEY_B, 1, 1, 1) end

    tt:SetOwner(menuButton or UIParent, "ANCHOR_LEFT")
    tt:AddDoubleLine("RainbowUpgrade", "v" .. version, 1, 0.82, 0, 1, 1, 1)
    tt:AddDoubleLine(" ", db and db.enabled and "|cff00ff00Enabled|r" or "|cffff0000Disabled|r")
    tt:AddLine(" ")
    Row("Left Click", "Options")
    Row("Right Click", "Test Mode")
    tt:Show()
end

function RainbowUpgrade_OnCompartmentLeave()
    GameTooltip:Hide()
end
