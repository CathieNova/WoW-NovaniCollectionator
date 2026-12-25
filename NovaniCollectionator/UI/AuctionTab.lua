local _, ns = ...
local lib = ns.lib

local AuctionTab = {}
ns.AuctionTab = AuctionTab

local TAB_ID = "NovaniCollectionator"
local TAB_TEXT = "Collections"
local TAB_TITLE = "Novani Collectionator (v" .. ns.VERSION .. ")"

local holder, button, shared

local function createHolder()
    holder = CreateFrame("Frame", nil, AuctionHouseFrame)
    holder:SetPoint("TOPLEFT", AuctionHouseFrame, "TOPLEFT", 4, -26)
    holder:SetPoint("BOTTOMRIGHT", AuctionHouseFrame, "BOTTOMRIGHT", -6, 30)
    holder:Hide()

    local panel = lib.Kit.Panel(holder)
    panel:SetAllPoints()

    local page = ns.Page.Create(panel)
    page:SetPoint("TOPLEFT", panel, "TOPLEFT", 10, -10)
    page:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -10, 6)
    local function tab()
        return shared and shared:GetButton(TAB_ID) or button
    end
    holder:SetScript("OnShow", function()
        page:Show()
        lib.Skin.Select(tab(), true)
    end)
    holder:SetScript("OnHide", function()
        page:Hide()
        lib.Skin.Select(tab(), false)
    end)
end

local function deselect()
    holder:Hide()
    PanelTemplates_DeselectTab(button)
end

local function selectOwn()
    AuctionHouseFrame:SetDisplayMode({})
    AuctionHouseFrame.displayMode = nil
    for _, tab in ipairs(AuctionHouseFrame.Tabs) do PanelTemplates_DeselectTab(tab) end
    PanelTemplates_SelectTab(button)
    AuctionHouseFrame:SetTitle(TAB_TITLE)
    holder:Show()
end

local function createOwnTab()
    local last = AuctionHouseFrame.Tabs[#AuctionHouseFrame.Tabs]
    button = CreateFrame("Button", TAB_ID .. "AuctionTab", AuctionHouseFrame, "AuctionHouseFrameDisplayModeTabTemplate")
    button:SetText(TAB_TEXT)
    PanelTemplates_TabResize(button, 20, nil, 70)
    local name, pack = lib.Skin.Pack()
    local gap = 3
    if name == "elvui" then gap = pack.modern and -5 or -19 end
    button:SetPoint("TOPLEFT", last, "TOPRIGHT", gap, 0)
    lib.Skin.Tab(button)
    PanelTemplates_DeselectTab(button)
    button:SetScript("OnClick", selectOwn)
    hooksecurefunc(AuctionHouseFrame, "SetDisplayMode", function(_, mode)
        if mode ~= nil and #mode > 0 then deselect() end
    end)
end

local function create()
    if button or shared or not AuctionHouseFrame then return end
    lib.Skin.Apply()
    createHolder()
    -- Share Auctionator's tab library so the tabs don't overlap
    local tabs = LibStub and LibStub("LibAHTab-1-0", true)
    if tabs then
        shared = tabs
        shared:CreateTab(TAB_ID, holder, TAB_TEXT, TAB_TITLE)
        lib.Skin.Tab(shared:GetButton(TAB_ID))
    else
        createOwnTab()
    end
end

function AuctionTab.IsAvailable()
    return (button or shared) ~= nil and AuctionHouseFrame:IsShown()
end

function AuctionTab.Select()
    if not AuctionTab.IsAvailable() then return false end
    if shared then shared:SetSelected(TAB_ID) else selectOwn() end
    return true
end

lib.RegisterEvent("AUCTION_HOUSE_SHOW", function()
    -- Let other addons add their tabs first
    C_Timer.After(0, function()
        create()
        if lib.db.settings.openOnAuctionHouse then AuctionTab.Select() end
    end)
end)
