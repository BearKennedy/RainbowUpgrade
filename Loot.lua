local _, ns = ...

-- World/raid/dungeon drops: loot window, group Need/Greed rolls, and a tooltip
-- line that works anywhere an item tooltip is shown (chat links, other UIs).

local function Icon(button)
    local name = button:GetName()
    return (name and _G[name .. "IconTexture"]) or button.icon or button.Icon
end

-- Loot window -------------------------------------------------------------------

local function RefreshLoot()
    if not (LootFrame and LootFrame:IsShown()) then return end
    local enabled = ns.IsEnabled("loot")
    local n = 0

    -- Retail-style ScrollBox loot window
    local box = LootFrame.ScrollBox
    if box and box.ForEachFrame then
        pcall(box.ForEachFrame, box, function(frame)
            local slot = (frame.GetSlotIndex and frame:GetSlotIndex()) or frame.slotIndex
            local item = frame.Item or frame
            local link = enabled and slot and GetLootSlotLink(slot)
            if link then n = n + 1 end
            ns.SetGlow(item, ns.TierFor(link, n) or false, Icon(item))
        end)
    end

    -- Classic LootButton1..N
    local per = LOOTFRAME_NUMBUTTONS or 4
    for i = 1, per do
        local b = _G["LootButton" .. i]
        if b then
            local slot = b.slot or ((LootFrame.page or 1) - 1) * per + i
            local link = enabled and b:IsShown() and GetLootSlotLink and GetLootSlotLink(slot)
            if link then n = n + 1 end
            ns.SetGlow(b, ns.TierFor(link, n) or false, Icon(b))
        end
    end
end

local function HideLoot()
    for i = 1, (LOOTFRAME_NUMBUTTONS or 4) do
        local b = _G["LootButton" .. i]
        if b then ns.SetGlow(b, false) end
    end
end

-- Group loot rolls --------------------------------------------------------------

local function RefreshRolls()
    local enabled = ns.IsEnabled("loot")
    for i = 1, (NUM_GROUP_LOOT_FRAMES or 4) do
        local f = _G["GroupLootFrame" .. i]
        if f then
            local name = f:GetName()
            local target = f.IconFrame or _G[name .. "IconFrame"]
            if target then
                local region = target.Icon or _G[name .. "IconFrameIcon"]
                local link = enabled and f:IsShown() and f.rollID and GetLootRollItemLink
                    and GetLootRollItemLink(f.rollID)
                ns.SetGlow(target, ns.TierFor(link, i) or false, region)
            end
        end
    end
end

local function RefreshAll()
    pcall(RefreshLoot)
    pcall(RefreshRolls)
end
ns.RegisterRefresher(RefreshAll)

-- Deferred too: Blizzard may fill the frames after our event handler runs
local function Soon()
    RefreshAll()
    ns.RequestRefresh()
end

if type(LootFrame_Update) == "function" then hooksecurefunc("LootFrame_Update", function() pcall(RefreshLoot) end) end
if LootFrame then pcall(LootFrame.HookScript, LootFrame, "OnShow", Soon) end
for _, fn in ipairs({ "GroupLootFrame_OpenNewFrame", "GroupLootFrame_OnShow" }) do
    if type(_G[fn]) == "function" then hooksecurefunc(fn, function() pcall(RefreshRolls) end) end
end
for i = 1, (NUM_GROUP_LOOT_FRAMES or 4) do
    local f = _G["GroupLootFrame" .. i]
    if f then pcall(f.HookScript, f, "OnShow", Soon) end
end

-- Upgrade drop sound ------------------------------------------------------------

-- Choices per tier, shown in the options panel; the first is the default. IDs are Blizzard sound
-- kits, all present in Forever 1.60.1's SoundKitConstants. id 0 = no sound.
ns.SOUNDS = {
    bronze = {
        { id = 3175, name = "Map ping" }, { id = 120, name = "Coins" }, { id = 1204, name = "Gems" },
        { id = 3081, name = "Whisper" }, { id = 18019, name = "Friend online" }, { id = 0, name = "None" },
    },
    silver = {
        { id = 10590, name = "Gem cut" }, { id = 5274, name = "Auction house" }, { id = 44294, name = "Mission complete" },
        { id = 79739, name = "Social pop-up" }, { id = 31581, name = "Bonus roll" }, { id = 0, name = "None" },
    },
    gold = {
        { id = 51402, name = "Item won" }, { id = 878, name = "Quest complete" }, { id = 17316, name = "Dungeon reward" },
        { id = 50893, name = "Loot banner" }, { id = 73919, name = "Recipe learned" }, { id = 0, name = "None" },
    },
    rainbow = {
        { id = 63971, name = "Legendary" }, { id = 31578, name = "Epic" }, { id = 118238, name = "Empowered item" },
        { id = 51561, name = "Warforged" }, { id = 77003, name = "Prestige rank" }, { id = 0, name = "None" },
    },
}
local RANK = { bronze = 1, silver = 2, gold = 3, rainbow = 4 }
local WAIT = 5 -- seconds to wait for item data before giving up on a drop

-- The chosen sound for a tier and its position in the list
function ns.GetTierSound(tier)
    local list = ns.SOUNDS[tier]
    local saved = RainbowUpgradeDB and RainbowUpgradeDB.sounds and RainbowUpgradeDB.sounds[tier]
    for i, s in ipairs(list) do
        if s.id == saved then return s, i end
    end
    return list[1], 1
end

function ns.PlayTierSound(tier)
    local id = ns.GetTierSound(tier).id
    if id > 0 then pcall(PlaySound, id) end
end

local drops, heard = {}, {} -- drops still to be scored; drops already queued from the open loot window

local function QueueDrop(link)
    if link then drops[#drops + 1] = { link = link, expires = GetTime() + WAIT } end
end

-- Links are stored right away: auto-loot can empty the window before we score them
local function QueueLoot()
    for slot = 1, (GetNumLootItems and GetNumLootItems() or 0) do
        local link = GetLootSlotLink(slot)
        if link and not heard[slot] then
            heard[slot] = true
            QueueDrop(link)
        end
    end
end

-- Runs on the throttled refresh, so several drops at once make one sound: the best tier's
ns.RegisterRefresher(function()
    local best
    for i = #drops, 1, -1 do
        local tier = ns.TierFor(drops[i].link, i)
        if tier and RANK[tier] > (RANK[best] or 0) then best = tier end
        if tier ~= nil or GetTime() > drops[i].expires then table.remove(drops, i) end
    end
    if best and ns.IsEnabled("sound") then ns.PlayTierSound(best) end
end)

local events = CreateFrame("Frame")
for _, e in ipairs({ "LOOT_READY", "LOOT_OPENED", "LOOT_SLOT_CLEARED", "LOOT_CLOSED", "START_LOOT_ROLL", "CANCEL_LOOT_ROLL" }) do
    pcall(events.RegisterEvent, events, e)
end
events:SetScript("OnEvent", function(_, event, rollID)
    if event == "LOOT_CLOSED" then
        wipe(heard)
        HideLoot()
        return
    elseif event == "LOOT_READY" or event == "LOOT_OPENED" then
        pcall(QueueLoot)
    elseif event == "START_LOOT_ROLL" and GetLootRollItemLink then
        QueueDrop(GetLootRollItemLink(rollID))
    end
    Soon()
end)

-- Tooltip line ------------------------------------------------------------------

local COLORS = { bronze = "cd7f32", silver = "c0c0c0", gold = "ffd700" }
local LABELS = { bronze = "Bronze", silver = "Silver", gold = "Gold", rainbow = "Top" }

local function Hex(r, g, b)
    return ("%02x%02x%02x"):format(math.floor(r * 255 + 0.5), math.floor(g * 255 + 0.5), math.floor(b * 255 + 0.5))
end

local function LineFor(tier, pct)
    local text = ("RainbowUpgrade: %s upgrade (%s)"):format(LABELS[tier] or tier,
        pct and ("+%d%%"):format(math.floor(pct + 0.5)) or "empty slot")
    if COLORS[tier] then return "|cff" .. COLORS[tier] .. text .. "|r" end
    local db = RainbowUpgradeDB
    if not (db and db.glow and db.glow.topStyle == "class") then return "|cfffff3c4" .. text .. "|r" end -- holy white-gold
    return "|cff" .. Hex(unpack(ns.Glow.ClassColor())) .. text .. "|r"
end

-- Our tooltip line for a link, or nil if it is no upgrade
function ns.UpgradeLine(link)
    local tier, pct = ns.GetUpgradeInfo(link)
    return tier and LineFor(tier, pct) or nil
end

-- [tooltip] = { link, line count after our line }: skip if that tooltip still holds our line
local added = setmetatable({}, { __mode = "k" })

local function OnItem(tt)
    if not (tt and tt.GetItem and ns.IsEnabled("tooltip")) then return end
    local _, link = tt:GetItem()
    if not link then return end
    local prev = added[tt]
    if prev and prev[1] == link and tt:NumLines() >= prev[2] then return end
    local line = ns.UpgradeLine(link)
    if not line then return end
    tt:AddLine(line)
    added[tt] = { link, tt:NumLines() }
    tt:Show() -- resize to fit the new line
end

local function Cleared(tt) added[tt] = nil end

local hookedScript = false
for _, tt in ipairs({ GameTooltip, ItemRefTooltip }) do
    if tt and tt.HasScript and tt:HasScript("OnTooltipSetItem") then
        tt:HookScript("OnTooltipSetItem", function(self) pcall(OnItem, self) end)
        if tt:HasScript("OnTooltipCleared") then tt:HookScript("OnTooltipCleared", Cleared) end
        hookedScript = true
    end
end
if not hookedScript and TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall
    and Enum and Enum.TooltipDataType and Enum.TooltipDataType.Item then
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tt)
        pcall(OnItem, tt)
    end)
    for _, tt in ipairs({ GameTooltip, ItemRefTooltip }) do
        if tt and tt.HasScript and tt:HasScript("OnTooltipCleared") then tt:HookScript("OnTooltipCleared", Cleared) end
    end
end
