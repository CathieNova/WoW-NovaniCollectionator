local _, ns = ...
local lib = ns.lib
local T, Kit, UI, Anim, Dropdown, Format = lib.Theme, lib.Kit, lib.UI, lib.Anim, lib.Dropdown, lib.Format

local Page = {}
ns.Page = Page

local BUY_WIDTH = 128
local TOP_QUALITY = 5 -- Legendary
local LOADING_DELAY = 0.3
local PREVIEW_ROWS, PREVIEW_ROW, PREVIEW_WIDTH = 24, 22, 360
local PREVIEW_CHROME = 118

local frame, list, categories, search, slotDropdown, groupDropdown, qualityDropdown, status, scanButton, quickButton
local checks = {}
local loading
local searchText, group = "", nil
local hiddenQualities = {}
local selectedKey, selectedIndex = nil, 1
local bar, selection, updateBar
local openedAt = 0
local priceBoxes, showMaxPrice = {}, nil

local function category()
    return lib.db.category
end

local function categoryLabel()
    for _, option in ipairs(ns.CATEGORIES) do
        if option.value == category() then return option.text:lower() end
    end
end

local function setStatus(text, isError, steady)
    if not status then return end
    status:SetText(text or "")
    local palette = T.Palette()
    if isError then
        status:SetTextColor(1, 0.45, 0.35)
    else
        status:SetTextColor(palette.dim[1], palette.dim[2], palette.dim[3])
    end
    if not steady then Anim.Fade(status, "status" .. lib.name, 0.2, 1, 0.25) end
end

local function summary()
    local age = ns.Scanner.Age(category())
    if not age then return "No scan data yet. Press Full Scan to read the Auction House." end
    local count = #list:Data()
    local text = string.format("%s %s shown", Format.Count(count), count == 1 and "item" or "items")
    local hidden = ns.Listings.Count(category()) - count
    if hidden > 0 then text = text .. string.format(", %s hidden by filters", Format.Count(hidden)) end
    if ns.Listings.waiting > 0 then
        text = text .. string.format(", %s still loading", Format.Count(ns.Listings.waiting))
    end
    text = text .. string.format(". Last scan %s.", Format.Age(age))
    if category() == "recipe" then
        local unread = {}
        for profession, skill in pairs(ns.Character.skills) do
            if not ns.Character.saved.scanned[profession] then unread[#unread + 1] = skill.name end
        end
        if #unread > 0 then
            table.sort(unread)
            text = text .. " Open your profession window to read: " .. table.concat(unread, ", ") .. "."
        end
    end
    return text
end

local function createLoading(parent, area)
    local panel = Kit.Panel(parent)
    panel:SetPoint("TOPLEFT", area, "TOPLEFT")
    panel:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT")

    local palette = T.Palette()
    local title = T.FS(panel, "GameFontNormalLarge")
    title:SetPoint("TOP", panel, "TOP", 0, -10)

    local track = panel:CreateTexture(nil, "ARTWORK")
    track:SetSize(320, 6)
    track:SetPoint("TOP", title, "BOTTOM", 0, -12)
    track:SetColorTexture(0, 0, 0, 0.55)

    local fill = panel:CreateTexture(nil, "OVERLAY")
    fill:SetPoint("LEFT", track, "LEFT")
    fill:SetHeight(6)
    fill:SetColorTexture(palette.accent[1], palette.accent[2], palette.accent[3], 1)

    local pulse = fill:CreateAnimationGroup()
    pulse:SetLooping("BOUNCE")
    local alpha = pulse:CreateAnimation("Alpha")
    alpha:SetFromAlpha(1)
    alpha:SetToAlpha(0.55)
    alpha:SetDuration(0.8)

    local detail = T.FS(panel, "GameFontDisableSmall")
    detail:SetPoint("TOP", track, "BOTTOM", 0, -10)

    local cancel = Kit.Button(panel, 96, "Cancel", function()
        if ns.Scanner.State() then ns.Scanner.Cancel() else ns.Listings.Skip() end
    end)
    cancel:SetPoint("BOTTOM", panel, "BOTTOM", 0, 6)

    local rows = {}
    for index = 1, PREVIEW_ROWS do
        local row = CreateFrame("Frame", nil, panel)
        row:SetSize(PREVIEW_WIDTH, PREVIEW_ROW)
        row:SetPoint("TOP", detail, "BOTTOM", 0, -10 - (index - 1) * PREVIEW_ROW)
        row.icon = row:CreateTexture(nil, "ARTWORK")
        row.icon:SetSize(18, 18)
        row.icon:SetPoint("LEFT")
        row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        row.price = T.FS(row, "GameFontHighlightSmall")
        row.price:SetPoint("RIGHT")
        row.name = T.FS(row, "GameFontHighlightSmall")
        row.name:SetPoint("LEFT", 26, 0)
        row.name:SetPoint("RIGHT", row.price, "LEFT", -10, 0)
        row.name:SetJustifyH("LEFT")
        row.name:SetWordWrap(false)
        row:Hide()
        rows[index] = row
    end

    local function preview()
        local used = 0
        local fits = math.floor(((panel:GetHeight() or 0) - PREVIEW_CHROME) / PREVIEW_ROW)
        fits = math.max(1, math.min(PREVIEW_ROWS, fits))
        for _, item in ipairs(ns.Scanner.Recent()) do
            if used == fits then break end
            local name = C_Item.GetItemNameByID(item.id)
            if name then
                used = used + 1
                local row = rows[used]
                local _, _, quality = C_Item.GetItemInfo(item.id)
                local r, g, b = UI.QualityRGB(quality or 1)
                row:SetAlpha(1 - (used - 1) / fits * 0.7)
                row.icon:SetTexture(select(5, C_Item.GetItemInfoInstant(item.id)))
                row.name:SetText(Format.Colored(name, r, g, b))
                row.price:SetText(Format.Money(item.price))
                row:Show()
            elseif not item.asked then
                item.asked = true
                C_Item.RequestLoadItemDataByID(item.id)
            end
        end
        for index = used + 1, PREVIEW_ROWS do rows[index]:Hide() end
    end

    local shown, target = 0, 0
    panel:SetScript("OnUpdate", function(_, elapsed)
        shown = shown + (target - shown) * math.min(1, elapsed * 8)
        fill:SetWidth(math.max(1, 320 * shown))
    end)

    function panel:Reset()
        shown, target = 0, 0
        cancel:Hide()
        for _, row in ipairs(rows) do row:Hide() end
        fill:SetWidth(1)
        title:SetText("Loading auctions")
        detail:SetText("Reading scan results")
    end

    function panel:SetScan(rows, expected)
        title:SetText("Scanning the Auction House")
        cancel:Show()
        preview()
        if expected and expected > 0 then
            detail:SetText(string.format("%s of about %s auctions", Format.Count(rows), Format.Count(expected)))
            -- can exceed last time
            target = math.max(target, math.min(0.99, rows / expected))
        else
            detail:SetText(string.format("%s auctions received", Format.Count(rows)))
            target = math.max(target, rows / (rows + 1500))
        end
    end

    function panel:Set(fraction, arrived, total)
        title:SetText("Loading items")
        cancel:Show()
        preview()
        target = math.max(target, fraction)
        if total then
            detail:SetText(string.format("Fetching item details: %s of %s", Format.Count(arrived), Format.Count(total)))
        elseif fraction > 0 then
            detail:SetText(string.format("Checking your collection: %d%%", fraction * 100))
        end
    end

    panel:SetScript("OnShow", function() pulse:Play() end)
    panel:SetScript("OnHide", function() pulse:Stop() end)
    panel:Reset()
    panel:Hide()
    return panel
end

local function loadingDue()
    if not ns.Listings.busy then return false end
    return not ns.Listings.built or GetTime() - ns.Listings.startedAt > LOADING_DELAY
end

local function setLoading(busy)
    if busy == loading:IsShown() then return end
    if busy then
        loading:Reset()
        list.frame:Hide()
        bar:Hide()
        loading:Show()
        Anim.Fade(loading, "loading" .. lib.name, 0, 1, 0.2)
    else
        loading:Hide()
        list.frame:Show()
        Anim.Fade(list.frame, "list" .. lib.name, 0, 1, 0.35)
    end
end

local function refresh(animate)
    if not (frame and frame:IsVisible()) then return end
    local scanning, rows, expected = ns.Scanner.State()
    if ns.Listings.busy and not scanning and not loadingDue() then return end
    setLoading(scanning or ns.Listings.busy)
    if scanning then loading:SetScan(rows, expected) end
    if scanning or ns.Listings.busy then
        setStatus("")
        return
    end
    list:SetData(ns.Listings.Select({
        category = category(),
        search = searchText,
        group = group,
        matches = category() == "transmog" and ns.SlotMenu.Matches or nil,
        hiddenQualities = hiddenQualities,
        filters = lib.db.filters,
        maxPrice = lib.db.maxPrice[category()],
        sort = lib.db.sort,
    }))
    setStatus(summary())
    selection()
    list:Fill()
    updateBar()
    if animate then Anim.Fade(list.frame, "list" .. lib.name, 0, 1, 0.25) end
end

local function groupOptions()
    local options = { { value = false, text = "All professions" } }
    for _, name in ipairs(ns.Listings.Professions()) do options[#options + 1] = { value = name, text = name } end
    return options
end

local function qualityOptions()
    local options = {}
    for value = 0, TOP_QUALITY do
        local name = _G["ITEM_QUALITY" .. value .. "_DESC"] or tostring(value)
        local color = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[value]
        options[#options + 1] = { value = value, text = color and color.hex .. name .. "|r" or name }
    end
    return options
end

local function qualityLabel()
    local shown = 0
    for value = 0, TOP_QUALITY do
        if not hiddenQualities[value] then shown = shown + 1 end
    end
    if shown > TOP_QUALITY then return "All qualities" end
    return shown == 1 and "1 quality" or shown .. " qualities"
end

local PORTRAIT_ROOM = 48

-- The default portrait covers the top left corner
local function portraitShown()
    local house = AuctionHouseFrame
    local container = house and house.PortraitContainer
    local portrait = container and container.portrait or house and house.portrait
    if not (portrait and portrait:IsVisible()) then return false end
    return portrait:GetAlpha() > 0 and (not container or container:GetAlpha() > 0)
end

local function syncFilters()
    local current = category()
    local grouped = current == "recipe" or current == "transmog"
    local top = lib.Skin.Native() and -35 or -32
    local picker = current == "transmog" and slotDropdown or groupDropdown
    groupDropdown:SetShown(current == "recipe")
    slotDropdown:SetShown(current == "transmog")
    if grouped then picker:Sync() end
    groupDropdown:ClearAllPoints()
    groupDropdown:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -2, top)
    slotDropdown:ClearAllPoints()
    slotDropdown:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -2, top)
    qualityDropdown:ClearAllPoints()
    if grouped then
        qualityDropdown:SetPoint("RIGHT", picker, "LEFT", -8, 0)
    else
        qualityDropdown:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -2, top)
    end

    local x = 2
    for _, check in ipairs(checks) do
        local show = check.categories[current] == true
        check:SetShown(show)
        if show then
            check:Sync()
            check:ClearAllPoints()
            check:SetPoint("TOPLEFT", frame, "TOPLEFT", x, -62)
            x = x + 24 + math.ceil(check.text:GetStringWidth() or 100) + 22
        end
    end
end

local function startScan(tab)
    ns.Purchase.Cancel()
    local ok, reason = ns.Scanner.Start(tab)
    if ok then ns.Listings.Cancel() else setStatus(reason, true) end
end

local function freshen()
    if not lib.db.settings.autoScan or ns.Scanner.Covers(category()) then return end
    local age = ns.Scanner.Age(category())
    if age and age < time() - openedAt then return end
    ns.Scanner.Cancel()
    startScan(category())
end

local function selectCategory(value)
    if value == category() then return end
    -- tabs don't steal focus
    for _, box in ipairs(priceBoxes) do box:ClearFocus() end
    lib.db.category = value
    group = nil
    selectedKey, selectedIndex = nil, 1
    ns.Purchase.Cancel()
    syncFilters()
    showMaxPrice()
    list:ScrollTo(1)
    -- stop the old tab's scan when switching tab
    if not ns.Scanner.Covers(value) then ns.Scanner.Cancel() end
    freshen()
    refresh(true)
end

function selection()
    local data = list:Data()
    local found
    for index, entry in ipairs(data) do
        if entry.key == selectedKey then
            found = index
            break
        end
    end
    selectedIndex = found or math.max(1, math.min(selectedIndex, #data))
    local entry = data[selectedIndex]
    selectedKey = entry and entry.key
    return entry
end

local skip

function updateBar()
    local entry = list.frame:IsShown() and selection() or nil
    bar:SetShown(entry ~= nil)
    if not entry then return end

    local r, g, b = UI.QualityRGB(entry.quality)
    bar.name:SetText(string.format("|T%s:20:20:0:0:64:64:5:59:5:59|t  %s", tostring(entry.icon),
        Format.Colored(entry.name, r, g, b)))

    local ready, price, confirm = ns.Purchase.Ready(entry)
    local buying = ns.Purchase.IsBuying(entry)
    local text, enabled, raised = "Buy", ready, false
    local over = false
    if price and not buying then
        over = price > ns.Purchase.Limit(entry)
        if not over then
            entry.over = nil
        elseif not entry.over then
            entry.over = price
            lib.Fire("PURCHASE_NOTE", string.format("Skipped %s. The price is now %s.", entry.name,
                Format.Money(price)), true)
            -- not from inside a list refresh
            C_Timer.After(0, function()
                if selectedKey == entry.key then skip() end
            end)
        end
    end
    if buying then
        text = "Buying"
    elseif over then
        text, enabled, raised = "Over limit", false, false
    elseif GetMoney() < (price or entry.price) then
        text, enabled = "Not enough", false
    elseif price and price > entry.price then
        raised = true
    elseif confirm then
        text = "Confirm"
    end
    if raised or over then
        bar.price:SetText(string.format("|cffff7259Price went up|r from %s to %s",
            Format.Money(entry.listed or entry.price), Format.Money(price)))
    else
        bar.price:SetText(Format.Money(price or entry.price))
    end

    local button = bar.buy
    button.entry, button.quoted = entry, raised and price or nil
    button:SetText(raised and "Buy for " .. Format.Money(price) or text)
    button:SetEnabled(enabled)
    button:SetAlpha(enabled and 1 or 0.4)
    bar.skip:SetEnabled(#list:Data() > 1)
end

local function selectEntry(entry, index)
    selectedKey, selectedIndex = entry.key, index
    ns.Purchase.Cancel()
    list:Fill()
    updateBar()
end

function skip()
    local data = list:Data()
    if #data < 2 then return end
    selection()
    local index = selectedIndex % #data + 1
    selectEntry(data[index], index)
    list:ScrollTo(math.max(1, index - 2))
end

local function createBar(parent)
    local panel = Kit.Panel(parent)
    panel:SetPoint("BOTTOMLEFT", parent, "BOTTOMLEFT", 0, 20)
    panel:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", 0, 20)
    panel:SetHeight(36)

    local button = Kit.Button(panel, BUY_WIDTH, "Buy", function(self) ns.Purchase.Click(self.entry, self.quoted) end)
    button:SetPoint("RIGHT", panel, "RIGHT", -6, 0)
    panel.buy = button

    panel.skip = Kit.Button(panel, 80, "Skip", skip, { "Skip", "Selects the next item without buying this one." })
    panel.skip:SetPoint("RIGHT", button, "LEFT", -6, 0)

    panel.price = T.FS(panel, "GameFontHighlight")
    panel.price:SetPoint("RIGHT", panel.skip, "LEFT", -14, 0)
    panel.name = T.FS(panel, "GameFontHighlight")
    panel.name:SetPoint("LEFT", panel, "LEFT", 10, 0)
    panel.name:SetPoint("RIGHT", panel.price, "LEFT", -12, 0)
    panel.name:SetJustifyH("LEFT")
    panel.name:SetWordWrap(false)
    panel:Hide()
    return panel
end

local PRICED_ROWS = 3
local NOTICE_SECONDS = 8

local queue = {}

local function lookUpOffers()
    if not list.frame:IsVisible() then return end
    local entry = selection()
    if not entry then return end
    local data = list:Data()
    wipe(queue)
    for index = selectedIndex, math.min(#data, selectedIndex + PRICED_ROWS - 1) do queue[#queue + 1] = data[index] end
    ns.Purchase.LookUp(entry, queue)
end

local function fillRow(row, entry)
    if entry.key == selectedKey then
        if lib.Skin.Pack() then
            local tint = T.Palette().select
            row.stripe:SetColorTexture(tint[1], tint[2], tint[3], 0.24)
        else
            row.stripe:SetAtlas("auctionhouse-ui-row-select")
        end
    end
end

local function cell(_, column, entry)
    if column.key == "name" then
        local r, g, b = UI.QualityRGB(entry.quality)
        return string.format("|T%s:20:20:0:0:64:64:5:59:5:59|t  %s", tostring(entry.icon), Format.Colored(entry.name, r, g, b))
    elseif column.key == "detail" then
        if entry.category == "recipe" and not entry.learnable then return "|cffff7259" .. entry.detail .. "|r" end
        return entry.detail
    elseif column.key == "price" then
        return Format.Money(entry.price)
    elseif column.key == "supply" then
        return Format.Count(entry.supply)
    end
    return ""
end

local function updateButtons()
    local scanning, _, _, quick = ns.Scanner.State()
    local enabled = not scanning and not ns.Purchase.IsBuying()
    scanButton:SetEnabled(enabled)
    scanButton:SetAlpha(enabled and 1 or 0.4)
    quickButton:SetAlpha(enabled and 1 or 0.4)
    scanButton:SetText(scanning and not quick and "Scanning" or "Full Scan")
    quickButton:SetEnabled(enabled)
    quickButton:SetText(scanning and quick and "Scanning" or "Quick Scan")
end

local function maxPriceInput(parent)
    local units = {
        { size = 10000, width = 62, letters = 6, icon = "Gold" },
        { size = 100, width = 40, letters = 2, icon = "Silver" },
        { size = 1, width = 40, letters = 2, icon = "Copper" },
    }
    local boxes = priceBoxes

    local function apply()
        local total = 0
        for index, unit in ipairs(units) do total = total + (tonumber(boxes[index]:GetText()) or 0) * unit.size end
        if total == (lib.db.maxPrice[category()] or 0) then return end
        lib.db.maxPrice[category()] = total
        refresh(true)
    end

    local anchor
    for index = #units, 1, -1 do
        local unit = units[index]
        local coin = parent:CreateTexture(nil, "ARTWORK")
        coin:SetSize(13, 13)
        coin:SetTexture("Interface\\MoneyFrame\\UI-" .. unit.icon .. "Icon")
        if anchor then
            coin:SetPoint("RIGHT", anchor, "LEFT", -10, 0)
        else
            coin:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -2, -68)
        end

        local box = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
        box:SetSize(unit.width, 24)
        box:SetPoint("RIGHT", coin, "LEFT", -3, 0)
        box:SetAutoFocus(false)
        box:SetNumeric(true)
        box:SetMaxLetters(unit.letters)
        box:SetFontObject(T.Font("GameFontHighlight"))
        T.Edit(box)
        box:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
        box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
        box:SetScript("OnEditFocusLost", apply)
        box:SetScript("OnTabPressed", function() boxes[index % #units + 1]:SetFocus() end)
        UI.Tooltip(box, "Maximum price", "Hides items above this price. Leave all three empty for no limit.", "ANCHOR_TOP")
        boxes[index] = box
        anchor = box
    end

    showMaxPrice = function()
        local total = lib.db.maxPrice[category()] or 0
        for index, unit in ipairs(units) do
            local value = math.floor(total / unit.size)
            if index > 1 then value = value % 100 end
            boxes[index]:SetText(value > 0 and tostring(value) or "")
        end
    end
    showMaxPrice()

    local label = T.FS(parent, "GameFontNormalSmall")
    label:SetPoint("RIGHT", anchor, "LEFT", -10, 0)
    label:SetText("Max price")
end

local function check(text, key, tip, shownFor)
    local widget = Kit.Check(frame, text, function() return lib.db.filters[key] end, function(value)
        lib.db.filters[key] = value
        refresh(true)
    end)
    widget.categories = shownFor
    UI.Tooltip(widget, text, tip, "ANCHOR_TOP")
    checks[#checks + 1] = widget
end

function Page.Create(parent)
    if frame then return frame end
    frame = CreateFrame("Frame", nil, parent)
    Page.frame = frame

    categories = Kit.Segmented(frame, ns.CATEGORIES, category, selectCategory)
    categories:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)

    scanButton = Kit.Button(frame, 96, "Full Scan", function() startScan() end,
        { "Full Scan", "Reads the current recipes, pets, mounts, toys and equipment on the Auction House." })
    scanButton:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 0, 0)

    quickButton = Kit.Button(frame, 96, "Quick Scan", function() startScan(category()) end,
        { "Quick Scan", "Updates the auctions for the tab you are on." })
    quickButton:SetPoint("RIGHT", scanButton, "LEFT", -6, 0)

    local settings = Kit.Button(frame, 80, "Settings", function() ns.Settings.Toggle() end)
    settings:SetPoint("RIGHT", quickButton, "LEFT", -6, 0)

    search = Kit.SearchBox(frame, { hint = "Search by name", width = 340 }, function(text)
        searchText = text
        refresh()
    end)
    search:SetPoint("TOPLEFT", frame, "TOPLEFT", 6, -32)

    qualityDropdown = Dropdown.New(frame, 136, {
        options = qualityOptions,
        title = RARITY or "Rarity",
        label = qualityLabel,
        isChecked = function(value) return not hiddenQualities[value] end,
        toggle = function(value)
            hiddenQualities[value] = not hiddenQualities[value] or nil
            qualityDropdown:Sync()
            refresh(true)
        end,
    })

    slotDropdown = Dropdown.New(frame, 156, {
        options = function() return {} end,
        getValue = function() end,
        label = ns.SlotMenu.Label,
        generate = function(root)
            ns.SlotMenu.Fill(root, function()
                slotDropdown:Sync()
                refresh(true)
            end)
        end,
    })

    groupDropdown = Dropdown.New(frame, 136, {
        options = groupOptions,
        getValue = function() return group or false end,
        setValue = function(value)
            group = value or nil
            groupDropdown:Sync()
            refresh(true)
        end,
    })
    groupDropdown:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -2, -32)

    maxPriceInput(frame)

    check("Learnable now", "learnableOnly", "Only recipes your current skill is high enough for.", { recipe = true })
    check("Usable at my level", "usableOnly", "Hides items that require a higher level.", { pet = true, mount = true, toy = true, transmog = true })
    check("Collectable by this character", "collectableOnly", "Hides appearances this character cannot collect.", { transmog = true })

    list = Kit.Table(frame, {
        rowHeight = 32,
        zebra = true,
        columns = {
            { key = "name", label = "Item", flex = 1.6, minWidth = 200, sortable = true, descFirst = false,
              tooltip = function(row, entry) UI.ShowItemTooltip(row, entry.itemId) end },
            { key = "detail", label = "Type", flex = 1, minWidth = 120, sortable = true, descFirst = false, hideBelow = 2 },
            { key = "supply", label = "Listed", width = 54, align = "right", sortable = true, hideBelow = 3 },
            { key = "price", label = "Price", width = 108, align = "right", sortable = true, descFirst = false },
        },
        cell = cell,
        fill = fillRow,
        sort = {
            get = function() return lib.db.sort.key, lib.db.sort.descending end,
            set = function(key, descending)
                lib.db.sort.key, lib.db.sort.descending = key, descending
                refresh(true)
            end,
        },
        onClick = function(row, entry)
            if IsModifiedClick() then
                UI.ItemClick(entry.itemId)
            else
                selectEntry(entry, row.index)
            end
        end,
        empty = function()
            return "No unlearned " .. categoryLabel() .. " match these filters."
        end,
    })
    list.frame:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, -92)
    list.frame:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, 60)

    loading = createLoading(frame, list.frame)
    bar = createBar(frame)

    status = T.FS(frame, "GameFontDisableSmall")
    status:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 4, 2)
    local notice = T.FS(frame, "GameFontDisableSmall")
    notice:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -4, 2)
    notice:SetJustifyH("RIGHT")
    status:SetPoint("BOTTOMRIGHT", notice, "BOTTOMLEFT", -12, 0)

    local shown = 0
    lib.On("PURCHASE_NOTE", function(text, isError)
        shown = shown + 1
        local mine = shown
        notice:SetText(isError and "|cffff7259" .. text .. "|r" or text)
        C_Timer.After(NOTICE_SECONDS, function()
            if mine == shown then notice:SetText("") end
        end)
    end)
    status:SetJustifyH("LEFT")
    status:SetWordWrap(false)

    local since, sinceLookUp = 0, 0
    frame:SetScript("OnUpdate", function(_, elapsed)
        sinceLookUp = sinceLookUp + elapsed
        if sinceLookUp >= 0.05 then
            sinceLookUp = 0
            lookUpOffers()
        end
        since = since + elapsed
        if since < 0.2 then return end
        since = 0
        local scanning, rows, expected = ns.Scanner.State()
        if scanning then
            setLoading(true)
            loading:SetScan(rows, expected)
        end
        if ns.Listings.busy then refresh() end
        if not loading:IsShown() then updateBar() end
        updateButtons()
    end)
    frame:SetScript("OnShow", function()
        ns.Listings.SetActive(true)
        categories:Sync()
        categories:ClearAllPoints()
        categories:SetPoint("TOPLEFT", frame, "TOPLEFT", portraitShown() and PORTRAIT_ROOM or 0, 0)
        ns.Character.RefreshSkills()
        syncFilters()
        updateButtons()
        openedAt = time()
        freshen()
        if not ns.Scanner.State() and ns.Listings.IsDirty() then ns.Listings.Build() end
        refresh()
        Anim.Fade(frame, "page" .. lib.name, 0, 1, 0.25)
    end)
    frame:SetScript("OnHide", function()
        ns.Listings.SetActive(false)
        ns.Scanner.Cancel()
        ns.Purchase.Cancel()
        Dropdown.Close()
    end)
    frame:Hide()
    return frame
end

lib.On("LISTINGS_CHANGED", function()
    if not frame then return end
    syncFilters()
    refresh()
end)

lib.On("LISTINGS_PROGRESS", function(fraction, arrived, total)
    if not (frame and frame:IsVisible()) then return end
    if ns.Scanner.State() then return end
    if not loadingDue() then return end
    setLoading(true)
    setStatus("", false, true)
    loading:Set(fraction, arrived, total)
end)

local queued = false
lib.On("LISTINGS_STALE", function()
    if queued then return end
    queued = true
    C_Timer.After(1, function()
        queued = false
        if frame and frame:IsVisible() and ns.Listings.IsDirty() then ns.Listings.Build() end
    end)
end)

lib.On("PURCHASE_CHANGED", function()
    if not (frame and frame:IsVisible()) then return end
    if not loading:IsShown() then updateBar() end
end)

lib.On("SCAN_FINISHED", function()
    if frame and frame:IsVisible() then ns.Listings.Build() end
end)

lib.On("SCAN_STARTED", function()
    if not frame then return end
    updateButtons()
    loading:Reset()
    setLoading(true)
    refresh()
end)

lib.On("SCAN_ENDED", function(message)
    if not frame then return end
    updateButtons()
    ns.Listings.Restore()
    if ns.Listings.IsDirty() and frame:IsVisible() then ns.Listings.Build() end
    refresh()
    if not ns.Listings.busy then setStatus(message) end
end)

lib.On("SETTINGS_CHANGED", function() refresh() end)
