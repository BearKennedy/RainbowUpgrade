local _, ns = ...

local MAX_REWARDS = 10

-- Collect every known reward button across Retail and Classic quest UIs
local function CollectButtons()
    local list, seen = {}, {}
    local function add(button, fromLog)
        if button and not seen[button] then
            seen[button] = true
            list[#list + 1] = { button = button, fromLog = fromLog }
        end
    end
    local function addTable(frame, fromLog)
        if frame and type(frame.RewardButtons) == "table" then
            for _, b in ipairs(frame.RewardButtons) do add(b, fromLog) end
        end
    end

    local infoIsLog = QuestInfoFrame and QuestInfoFrame.questLog and true or false
    addTable(QuestInfoRewardsFrame, infoIsLog)
    addTable(MapQuestInfoRewardsFrame, true)

    for i = 1, MAX_REWARDS do
        add(_G["QuestInfoRewardsFrameQuestInfoItem" .. i], infoIsLog)
        add(_G["MapQuestInfoRewardsFrameQuestInfoItem" .. i], true)
        add(_G["QuestInfoItem" .. i], infoIsLog)
        add(_G["QuestLogItem" .. i], true)
        add(_G["QuestRewardItem" .. i], false)
        add(_G["QuestDetailItem" .. i], false)
    end
    return list
end

local function ButtonLink(button, fromLog)
    if not button:IsShown() then return nil end
    if button.objectType and button.objectType ~= "item" then return nil end
    local kind, index = button.type, button:GetID()
    if (kind ~= "choice" and kind ~= "reward") or not index or index == 0 then return nil end
    if fromLog then
        return GetQuestLogItemLink and GetQuestLogItemLink(kind, index)
    end
    return GetQuestItemLink and GetQuestItemLink(kind, index)
end

local function Refresh()
    local enabled = ns.IsEnabled("quests")
    for _, entry in ipairs(CollectButtons()) do
        local link = enabled and ButtonLink(entry.button, entry.fromLog)
        local b, name = entry.button, entry.button:GetName()
        local icon = (name and _G[name .. "IconTexture"]) or b.Icon or b.icon
        ns.SetGlow(b, link and ns.IsUpgrade(link) or false, icon)
    end
end
ns.RegisterRefresher(Refresh)

if QuestInfo_Display then
    hooksecurefunc("QuestInfo_Display", Refresh)
end
if QuestFrameItems_Update then -- Classic Era quest frames
    hooksecurefunc("QuestFrameItems_Update", Refresh)
end
for _, name in ipairs({ "QuestFrameRewardPanel", "QuestFrameDetailPanel", "QuestLogFrame" }) do
    local f = _G[name]
    if f then f:HookScript("OnShow", function() ns.RequestRefresh() end) end
end
