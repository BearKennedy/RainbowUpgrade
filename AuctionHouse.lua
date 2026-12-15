local _, ns = ...

local GetItemInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
local IsAddOnLoaded = (C_AddOns and C_AddOns.IsAddOnLoaded) or IsAddOnLoaded

-- Retail (Blizzard_AuctionHouseUI) -------------------------------------------

local function RetailScrollBox()
    local f = AuctionHouseFrame and AuctionHouseFrame.BrowseResultsFrame
    return f and f.ItemList and f.ItemList.ScrollBox
end

local function RetailRowUpgrade(elementData)
    local key = elementData and elementData.itemKey
    if not key or not key.itemID or (key.battlePetSpeciesID or 0) > 0 then return false end
    local _, link = GetItemInfo(key.itemID)
    if not link then return nil end
    local ilvl = (key.itemLevel and key.itemLevel > 0) and key.itemLevel or nil
    return ns.IsUpgrade(link, ilvl)
end

local function RefreshRetail()
    local scrollBox = RetailScrollBox()
    if not scrollBox or not scrollBox.ForEachFrame or not scrollBox:IsVisible() then return end
    local enabled = ns.IsEnabled("auction")
    scrollBox:ForEachFrame(function(row, elementData)
        elementData = elementData or (row.GetElementData and row:GetElementData())
        ns.SetGlow(row, enabled and RetailRowUpgrade(elementData) or false)
    end)
end

local function HookRetail()
    local itemList = AuctionHouseFrame and AuctionHouseFrame.BrowseResultsFrame
        and AuctionHouseFrame.BrowseResultsFrame.ItemList
    local scrollBox = RetailScrollBox()
    if not itemList or not scrollBox then return false end
    if itemList.RefreshScrollFrame then
        hooksecurefunc(itemList, "RefreshScrollFrame", RefreshRetail)
    end
    if scrollBox.RegisterCallback and ScrollBoxListMixin and ScrollBoxListMixin.Event then
        scrollBox:RegisterCallback(ScrollBoxListMixin.Event.OnDataRangeChanged, RefreshRetail, ns)
    end
    return true
end

-- Legacy (Blizzard_AuctionUI) ------------------------------------------------

local function RefreshLegacy()
    if not (AuctionFrameBrowse and AuctionFrameBrowse:IsVisible()) then return end
    local enabled = ns.IsEnabled("auction")
    local offset = (BrowseScrollFrame and FauxScrollFrame_GetOffset(BrowseScrollFrame)) or 0
    for i = 1, (NUM_BROWSE_TO_DISPLAY or 8) do
        local row = _G["BrowseButton" .. i]
        if not row then break end
        local target = _G["BrowseButton" .. i .. "Item"] or row
        local link = enabled and row:IsShown() and GetAuctionItemLink("list", offset + i)
        ns.SetGlow(target, link and ns.IsUpgrade(link) or false)
    end
end

local function HookLegacy()
    if not AuctionFrameBrowse_Update then return false end
    hooksecurefunc("AuctionFrameBrowse_Update", RefreshLegacy)
    return true
end

-- Loading ----------------------------------------------------------------------

local hookedRetail, hookedLegacy = false, false

local function TryHook()
    if not hookedRetail and IsAddOnLoaded and IsAddOnLoaded("Blizzard_AuctionHouseUI") then
        hookedRetail = HookRetail()
    end
    if not hookedLegacy and IsAddOnLoaded and IsAddOnLoaded("Blizzard_AuctionUI") then
        hookedLegacy = HookLegacy()
    end
end

local loader = CreateFrame("Frame")
loader:RegisterEvent("ADDON_LOADED")
loader:SetScript("OnEvent", function(_, _, name)
    if name == "Blizzard_AuctionHouseUI" or name == "Blizzard_AuctionUI" then TryHook() end
end)
TryHook()

ns.RegisterRefresher(function()
    if hookedRetail then RefreshRetail() end
    if hookedLegacy then RefreshLegacy() end
end)
