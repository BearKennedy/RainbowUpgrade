local _, ns = ...

-- DialogueUI support. DialogueUI replaces the quest window with its own unnamed, pooled
-- reward buttons, so Quests.lua never sees them. We:
--  * hook its item button mixin. Buttons copy the mixin when they are created, so this file
--    must run after DialogueUI loads and before its first quest (OptionalDeps in the TOC);
--  * register as its item evaluator, so its upgrade arrow and tooltip use our scoring.

local hooked = false
local evaluator = "not registered"

local function Update(button)
    local kind, link = button.type, nil
    if ns.IsEnabled("quests") and button.objectType == "item" and (kind == "choice" or kind == "reward") then
        link = GetQuestItemLink(kind, button.index)
    end
    ns.SetGlow(button, ns.TierFor(link, button.index) or false, button.Icon)
end

local mixin = DUIDialogItemButtonMixin
if mixin and mixin.SetItem and mixin.OnRelease then
    hooked = true
    hooksecurefunc(mixin, "SetItem", function(button) pcall(Update, button) end)
    hooksecurefunc(mixin, "OnRelease", function(button) ns.SetGlow(button, false) end)
end

-- Item data arrived, gear changed or an option was toggled while the window is open
ns.RegisterRefresher(function()
    local pool = hooked and DUIQuestFrame and DUIQuestFrame:IsShown() and DUIQuestFrame.itemButtonPool
    if pool then pool:ProcessActiveObjects(Update) end
end)

-- Upgrade arrow and tooltip ------------------------------------------------------

-- Which tiers also get DialogueUI's upgrade arrow, next to our glow.
-- tier: "bronze" | "silver" | "gold" | "rainbow", or false for no upgrade
local function WantsArrow(tier)
    -- TODO(human): choose which tiers deserve an arrow. Default: every upgrade.
    return tier and true or false
end

-- Returns isUpgrade, isDataReady (DialogueUI asks again shortly if the data isn't ready)
local function IsItemUpgrade(link)
    if not link then return false, false end
    if not ns.IsEnabled("quests") then return false, true end
    local tier = ns.IsUpgrade(link)
    return WantsArrow(tier), tier ~= nil
end

local function WriteTooltip(tooltip, link)
    local line = ns.IsEnabled("tooltip") and ns.UpgradeLine(link)
    if not line then return false end
    tooltip:AddLine(line)
    return true
end

-- At login every addon is loaded, so we can tell whether Pawn wants the single evaluator slot
local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:SetScript("OnEvent", function()
    if not (DialogueUIAPI and DialogueUIAPI.AddItemEvaluator) then return end
    if PawnIsItemAnUpgrade then
        evaluator = "left to Pawn"
        return
    end
    local ok, result = pcall(DialogueUIAPI.AddItemEvaluator, "RainbowUpgrade", IsItemUpgrade, WriteTooltip)
    if ok and result then evaluator = "active" end
    if not ok and ns.debug then ns.Print("DialogueUI evaluator: " .. tostring(result)) end
end)

function ns.DialogueUIStatus()
    if not DialogueUIAPI then return "DialogueUI: not loaded" end
    return ("DialogueUI: reward glow %s, upgrade arrow %s"):format(hooked and "active" or "NOT hooked", evaluator)
end
