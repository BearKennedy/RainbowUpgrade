local _, ns = ...

-- Vendor (merchant) glows. Buttons: MerchantItem<i>ItemButton, i = 1..MERCHANT_ITEMS_PER_PAGE.

local MAX_BUTTONS = 12 -- the buyback tab reuses up to 12 buttons

local function PerPage()
    return MERCHANT_ITEMS_PER_PAGE or 10
end

local function HideAll()
    for i = 1, math.max(PerPage(), MAX_BUTTONS) do
        local b = _G["MerchantItem" .. i .. "ItemButton"]
        if b then ns.SetGlow(b, false) end
    end
end

local function Refresh()
    if not (MerchantFrame and MerchantFrame:IsShown()) then return end
    -- Tab 2 is buyback: those items are already ours, never glow them
    if not ns.IsEnabled("merchant") or (MerchantFrame.selectedTab or 1) ~= 1 then
        HideAll()
        return
    end
    local perPage = PerPage()
    local page = MerchantFrame.page or 1
    local numItems = GetMerchantNumItems and GetMerchantNumItems() or 0
    for i = 1, math.max(perPage, MAX_BUTTONS) do
        local b = _G["MerchantItem" .. i .. "ItemButton"]
        if b then
            local index = (page - 1) * perPage + i
            local link = i <= perPage and index <= numItems and b:IsVisible()
                and GetMerchantItemLink and GetMerchantItemLink(index)
            ns.SetGlow(b, link and ns.IsUpgrade(link) or false, _G["MerchantItem" .. i .. "ItemButtonIconTexture"])
        end
    end
end
ns.RegisterRefresher(Refresh)

if MerchantFrame_UpdateMerchantInfo then hooksecurefunc("MerchantFrame_UpdateMerchantInfo", Refresh) end
if MerchantFrame_Update then hooksecurefunc("MerchantFrame_Update", Refresh) end
if MerchantFrame_UpdateBuybackInfo then hooksecurefunc("MerchantFrame_UpdateBuybackInfo", HideAll) end

local events = CreateFrame("Frame")
for _, e in ipairs({ "MERCHANT_SHOW", "MERCHANT_UPDATE" }) do
    pcall(events.RegisterEvent, events, e)
end
events:SetScript("OnEvent", function()
    Refresh()
    ns.RequestRefresh() -- retry after item data arrives
end)
