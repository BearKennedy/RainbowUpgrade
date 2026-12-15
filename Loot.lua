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

local events = CreateFrame("Frame")
for _, e in ipairs({ "LOOT_OPENED", "LOOT_SLOT_CLEARED", "LOOT_CLOSED", "START_LOOT_ROLL", "CANCEL_LOOT_ROLL" }) do
    pcall(events.RegisterEvent, events, e)
end
events:SetScript("OnEvent", function(_, event)
    if event == "LOOT_CLOSED" then HideLoot() else Soon() end
end)

-- Tooltip line ------------------------------------------------------------------

local COLORS = { bronze = "cd7f32", silver = "c0c0c0", gold = "ffd700" }
local LABELS = { bronze = "Bronze", silver = "Silver", gold = "Gold", rainbow = "Top" }

local function Hex(r, g, b)
    return ("%02x%02x%02x"):format(math.floor(r * 255 + 0.5), math.floor(g * 255 + 0.5), math.floor(b * 255 + 0.5))
end

local function RainbowText(text)
    local out, len = {}, #text
    for i = 1, len do
        local r, g, b = 1, 0.5, 1
        if ns.Glow and ns.Glow.HSVtoRGB then r, g, b = ns.Glow.HSVtoRGB((i - 1) / len, 0.75, 1) end
        out[i] = "|cff" .. Hex(r, g, b) .. text:sub(i, i) .. "|r"
    end
    return table.concat(out)
end

local function LineFor(tier, pct)
    local text = ("RainbowUpgrade: %s upgrade (%s)"):format(LABELS[tier] or tier,
        pct and ("+%d%%"):format(math.floor(pct + 0.5)) or "empty slot")
    if COLORS[tier] then return "|cff" .. COLORS[tier] .. text .. "|r" end
    local db = RainbowUpgradeDB
    if db and db.glow and db.glow.topStyle == "rainbow" then return RainbowText(text) end
    local _, class = UnitClass("player")
    local c = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    if c then return "|cff" .. Hex(c.r, c.g, c.b) .. text .. "|r" end
    return "|cffff80ff" .. text .. "|r"
end

-- [tooltip] = { link, line count after our line }: skip if that tooltip still holds our line
local added = setmetatable({}, { __mode = "k" })

local function OnItem(tt)
    if not (tt and tt.GetItem and ns.IsEnabled("tooltip")) then return end
    local _, link = tt:GetItem()
    if not link then return end
    local prev = added[tt]
    if prev and prev[1] == link and tt:NumLines() >= prev[2] then return end
    local tier, pct = ns.GetUpgradeInfo(link)
    if not tier then return end
    tt:AddLine(LineFor(tier, pct))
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
