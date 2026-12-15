local _, ns = ...

-- Bag glows: a plain scanner that does not depend on any Blizzard hook firing.
-- It walks ContainerFrame1..N (+ ContainerFrameCombinedBags), and is driven by
--  * bag events (mark dirty -> scan next frame), and
--  * a safety poll: every 0.5s, if any container frame is shown, rescan.
-- Slot always comes from button:GetID() (Classic buttons are in reverse slot order).

local GetContainerItemLink = (C_Container and C_Container.GetContainerItemLink) or GetContainerItemLink
local POLL = 0.5

local stats = { frames = 0, buttons = 0, links = 0, tiers = {}, names = {} }
ns.bagStats = stats

local function Frames()
    local list = {}
    local combined = _G.ContainerFrameCombinedBags
    if combined then list[#list + 1] = combined end
    for f = 1, (NUM_CONTAINER_FRAMES or 13) do
        local frame = _G["ContainerFrame" .. f]
        if frame then list[#list + 1] = frame end
    end
    return list
end

-- No table allocation: this runs twice a second even with bags closed
local function AnyShown()
    local combined = _G.ContainerFrameCombinedBags
    if combined and combined:IsShown() then return true end
    for f = 1, (NUM_CONTAINER_FRAMES or 13) do
        local frame = _G["ContainerFrame" .. f]
        if frame and frame:IsShown() then return true end
    end
    return false
end

-- Item buttons of one frame: mixin lists if present, else named buttons
local function Buttons(frame)
    local list, seen = {}, {}
    local function add(b)
        if type(b) == "table" and b.GetID and not seen[b] then
            seen[b] = true
            list[#list + 1] = b
        end
    end
    if type(frame.Items) == "table" then
        for _, b in pairs(frame.Items) do add(b) end
    end
    if #list == 0 and frame.EnumerateValidItems then
        pcall(function() for _, b in frame:EnumerateValidItems() do add(b) end end)
    end
    if #list == 0 then
        local name = frame:GetName()
        if name then
            for i = 1, (frame.size or MAX_CONTAINER_ITEMS or 36) do add(_G[name .. "Item" .. i]) end
        end
    end
    return list
end

local function BagSlot(button)
    local bag
    if button.GetBagID then
        local ok, id = pcall(button.GetBagID, button)
        if ok then bag = id end
    end
    if type(bag) ~= "number" then
        local parent = button:GetParent()
        bag = parent and parent.GetID and parent:GetID()
    end
    return bag, button:GetID()
end

local function IconOf(button)
    local name = button:GetName()
    return button.icon or button.Icon or (name and _G[name .. "IconTexture"])
end

-- Only touch Glow when tier or bag/slot/link changes (the poll runs often);
-- a recycled button showing a different item is always re-applied
local applied = setmetatable({}, { __mode = "k" })
local function Apply(button, tier, key)
    local cur = ns.Glow and ns.Glow.GetTier and ns.Glow.GetTier(button)
    if (tier or nil) == cur and applied[button] == key then return end
    applied[button] = key
    ns.SetGlow(button, tier, IconOf(button))
end

local function Scan()
    stats.frames, stats.buttons, stats.links = 0, 0, 0
    wipe(stats.tiers); wipe(stats.names)
    local enabled = ns.IsEnabled("bags")
    for _, frame in ipairs(Frames()) do
        if frame:IsShown() then
            stats.frames = stats.frames + 1
            stats.names[#stats.names + 1] = (frame:GetName() or "?") .. "(bag " .. tostring(frame:GetID()) .. ")"
            for _, button in ipairs(Buttons(frame)) do
                local ok, err = pcall(function()
                    if not button:IsShown() then return end
                    stats.buttons = stats.buttons + 1
                    local link
                    local bag, slot = BagSlot(button)
                    if enabled and bag and slot and slot > 0 then link = GetContainerItemLink(bag, slot) end
                    local tier = false
                    if link then
                        stats.links = stats.links + 1
                        tier = ns.TierFor(link, stats.links) or false
                        if tier then stats.tiers[tier] = (stats.tiers[tier] or 0) + 1 end
                    end
                    Apply(button, tier, tostring(bag) .. ":" .. tostring(slot) .. ":" .. tostring(link))
                end)
                if not ok and ns.debug then ns.Print("bags: " .. tostring(err)) end
            end
        end
    end
end
ns.ScanBags = Scan
ns.RegisterRefresher(Scan)

-- Driver: events mark dirty; the poller scans on the next frame if dirty,
-- otherwise every POLL seconds while any bag is open. With bags closed it only
-- does a cheap IsShown() check twice a second.
local dirty, acc = true, 0
local poller = CreateFrame("Frame")
poller:SetScript("OnUpdate", function(_, dt)
    acc = acc + dt
    if not dirty and acc < POLL then return end
    acc, dirty = 0, false
    if AnyShown() then
        local ok, err = pcall(Scan)
        if not ok and ns.debug then ns.Print("bags: " .. tostring(err)) end
    end
end)

local function MarkDirty() dirty = true end

local events = CreateFrame("Frame")
for _, e in ipairs({ "BAG_UPDATE_DELAYED", "BAG_UPDATE", "ITEM_LOCK_CHANGED", "PLAYER_EQUIPMENT_CHANGED",
                     "BAG_OPEN", "BAG_CLOSED", "PLAYER_ENTERING_WORLD" }) do
    pcall(events.RegisterEvent, events, e)
end
events:SetScript("OnEvent", MarkDirty)

-- Optional instant reaction; the poll covers us if these never fire
for _, frame in ipairs(Frames()) do pcall(frame.HookScript, frame, "OnShow", MarkDirty) end
if type(ContainerFrame_Update) == "function" then hooksecurefunc("ContainerFrame_Update", MarkDirty) end
