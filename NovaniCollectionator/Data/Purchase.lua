local _, ns = ...
local lib = ns.lib

-- purchases need a click, so fetch ahead
local Purchase = {}
ns.Purchase = Purchase

local SEARCH_TIMEOUT, BUY_TIMEOUT, QUOTE_EXPIRY = 10, 5, 10
local TICK, KEY_WAIT, READ_DELAY, RESEND_AFTER = 0.1, 1.5, 0.25, 0.4
local LAST_WAIT = 3
-- double clicks
local AFTER_PURCHASE = 0.4
-- older than ~10s gets no reply
local OFFER_REFRESH, OFFER_FRESH, MISSED_FOR = 3.5, 6, 30

local current
local ticket = 0
local ticker
local boughtAt = 0
local offers = {}
local missed = {}
local sold = {}

local function changed()
    lib.Fire("PURCHASE_CHANGED")
end

local function note(text, isError)
    lib.Fire("PURCHASE_NOTE", text, isError)
end

local function stopSearching()
    if ticker then
        ticker:Cancel()
        ticker = nil
    end
end

local function clear()
    stopSearching()
    if current and current.commodity and current.phase ~= "buying" and C_AuctionHouse.CancelCommoditiesPurchase then
        C_AuctionHouse.CancelCommoditiesPurchase()
    end
    current = nil
    ticket = ticket + 1
end

local function expire(seconds, callback)
    ticket = ticket + 1
    local mine = ticket
    C_Timer.After(seconds, function()
        if mine == ticket and current then callback() end
    end)
end

local function giveUp()
    if current.phase == "searching" then
        missed[current.entry.itemId] = GetTime()
        if current.check then note("No reply from the Auction House for " .. current.entry.name .. ".", true) end
    end
    clear()
    changed()
end

function Purchase.IsBuying(entry)
    return current ~= nil and current.phase == "buying" and (not entry or current.entry.itemId == entry.itemId)
end

function Purchase.Cancel()
    if not current or current.phase == "buying" then return end
    clear()
    changed()
end

-- highest price a purchase may go through at
function Purchase.Limit(entry)
    local limit = math.huge
    local percent = lib.db.settings.priceLimit or 10
    if percent >= 0 then limit = math.floor((entry.listed or entry.price) * (100 + percent) / 100) end
    local maximum = lib.db.maxPrice[entry.category] or 0
    if maximum > 0 then limit = math.min(limit, maximum) end
    return limit
end

local function ready(price, auctionId)
    stopSearching()
    current.phase = "ready"
    current.price = price
    current.auctionId = auctionId
    if current.check then
        current.check = nil
        if price <= Purchase.Limit(current.entry) then
            current.entry.listed = current.entry.listed or current.entry.price
            ns.Listings.Reprice(current.entry, price)
        end
    end
    if auctionId then
        offers[current.entry.itemId] = { price = price, auctionId = auctionId, at = GetTime() }
    end
    expire(QUOTE_EXPIRY, giveUp)
    changed()
end

local function matches(entry, result)
    if not (result.buyoutAmount and result.buyoutAmount > 0) then return false end
    if result.containsOwnerItem or result.containsAccountItem then return false end
    if result.auctionID and sold[result.auctionID] then return false end
    if entry.appearance and result.itemLink then
        local appearance = C_TransmogCollection.GetItemInfo(result.itemLink)
        if appearance and appearance ~= entry.appearance then return false end
    end
    return true
end

local function cheapest(entry, itemKey)
    local best
    for index = 1, C_AuctionHouse.GetNumItemSearchResults(itemKey) or 0 do
        local result = C_AuctionHouse.GetItemSearchResultInfo(itemKey, index)
        if result and matches(entry, result) and (not best or result.buyoutAmount < best.buyoutAmount) then
            best = result
        end
    end
    return best
end

-- bare item id often finds nothing
local function queries(entry)
    local base = C_AuctionHouse.MakeItemKey(entry.itemId)
    local exact = {
        key = C_AuctionHouse.MakeItemKey(entry.itemId, entry.itemLevel, entry.itemSuffix),
        send = C_AuctionHouse.SendSearchQuery,
    }
    local variants = C_AuctionHouse.SendSellSearchQuery and { key = base, send = C_AuctionHouse.SendSellSearchQuery }
    local list = {}
    if entry.category == "transmog" then
        list[#list + 1] = variants
        list[#list + 1] = exact
    else
        list[#list + 1] = exact
        list[#list + 1] = variants
    end
    list[#list + 1] = { key = base, send = C_AuctionHouse.SendSearchQuery }
    for index = 1, #list do list[#list + 1] = list[index] end
    return list
end

local function gone()
    local entry, check = current.entry, current.check
    current.check = nil
    if check then
        note(entry.name .. " is no longer listed.", true)
        ns.Listings.Remove(entry)
    end
    giveUp()
end

-- every key form came back, none with a usable auction
local function allAnswered()
    if not C_AuctionHouse.HasSearchResults then return false end
    for _, query in ipairs(current.queries) do
        if not C_AuctionHouse.HasSearchResults(query.key) then return false end
    end
    return true
end

-- throttled queries just vanish
local function drive()
    if not (current and current.phase == "searching") then
        stopSearching()
        return
    end
    local now = GetTime()
    local sent = current.sends > 0
    if sent and now - current.sentAt >= READ_DELAY
        and C_AuctionHouse.HasSearchResults and C_AuctionHouse.HasSearchResults(current.key) then
        local best = cheapest(current.entry, current.key)
        if best then
            ready(best.buyoutAmount, best.auctionID)
            return
        end
        if current.sends < #current.queries then current.sentAt = 0 end
    end
    if current.sends >= #current.queries then
        if now - current.sentAt >= LAST_WAIT then
            if allAnswered() then gone() else giveUp() end
        end
        return
    end
    if sent and now - current.sentAt < RESEND_AFTER then return end
    if C_AuctionHouse.IsThrottledMessageSystemReady and not C_AuctionHouse.IsThrottledMessageSystemReady() then return end
    local query = current.queries[current.sends + 1]
    if C_AuctionHouse.GetItemKeyInfo and not C_AuctionHouse.GetItemKeyInfo(query.key)
        and now - current.startedAt < KEY_WAIT then
        return
    end
    current.sends, current.sentAt, current.key = current.sends + 1, now, query.key
    query.send(query.key, { { sortOrder = Enum.AuctionHouseSortOrder.Buyout, reverseSort = false } }, false)
end

local function lookUp(entry, check)
    clear()
    current = { entry = entry, phase = "searching", commodity = entry.stack > 1, check = check, sends = 0,
        startedAt = GetTime() }
    expire(SEARCH_TIMEOUT, giveUp)
    if current.commodity then
        C_AuctionHouse.StartCommoditiesPurchase(entry.itemId, 1)
    else
        current.queries = queries(entry)
        ticker = C_Timer.NewTicker(TICK, drive)
        drive()
    end
    changed()
end

local function succeeded()
    local entry, price = current.entry, current.price
    offers[entry.itemId] = nil
    boughtAt = GetTime()
    clear()
    note("Bought " .. entry.name .. ".")
    if lib.db.settings.printPurchases then
        local _, link = C_Item.GetItemInfo(entry.itemId)
        lib.Print(string.format("Bought %s for %s.", link or entry.name, lib.Format.Money(price)))
    end
    ns.Listings.MarkBought(entry)
    changed()
end

-- no reply, check if the money was spent
local function unanswered()
    if GetMoney() <= current.money - current.price then
        succeeded()
        return
    end
    lookUp(current.entry, true)
end

local function buy()
    if GetMoney() < current.price then
        note("You do not have enough money for this purchase.", true)
        return
    end
    current.phase = "buying"
    current.money = GetMoney()
    offers[current.entry.itemId] = nil
    expire(BUY_TIMEOUT, unanswered)
    if current.commodity then
        C_AuctionHouse.ConfirmCommoditiesPurchase(current.entry.itemId, 1)
    else
        C_AuctionHouse.PlaceBid(current.auctionId, current.price)
    end
    changed()
end

local function fresh(itemId)
    local offer = offers[itemId]
    if offer and GetTime() - offer.at < OFFER_FRESH and not sold[offer.auctionId] then return offer end
end

local function needsLookUp(entry)
    local offer = fresh(entry.itemId)
    if offer and GetTime() - offer.at < OFFER_REFRESH then return false end
    local empty = missed[entry.itemId]
    if empty and GetTime() - empty < MISSED_FOR then return false end
    return GetMoney() >= entry.price
end

local function quoted(entry)
    return current ~= nil and current.commodity and current.phase == "ready" and current.entry.itemId == entry.itemId
end

-- third return: needs confirm
function Purchase.Ready(entry)
    if Purchase.IsBuying() or GetTime() - boughtAt < AFTER_PURCHASE then return false end
    -- stackables only quote from a click
    if entry.stack > 1 then
        if quoted(entry) then return true, current.price, true end
        return not (current and current.phase == "searching" and current.entry.itemId == entry.itemId)
    end
    local offer = fresh(entry.itemId)
    if offer then return true, offer.price end
    return missed[entry.itemId] ~= nil
end

function Purchase.Click(entry, accepted)
    if not Purchase.Ready(entry) or ns.Scanner.State() then return end
    local offer = entry.stack == 1 and fresh(entry.itemId)
    if offer then
        clear()
        current = { entry = entry, phase = "ready", price = offer.price, auctionId = offer.auctionId }
    elseif not quoted(entry) then
        missed[entry.itemId] = nil
        entry.over = nil
        lookUp(entry, true)
        return
    end
    if current.price > math.max(entry.price, accepted or 0) or current.price > Purchase.Limit(entry) then
        changed()
        return
    end
    buy()
end

-- uncached keys often get no reply
local function loadDetails(entry)
    if C_AuctionHouse.GetItemKeyInfo then
        C_AuctionHouse.GetItemKeyInfo(C_AuctionHouse.MakeItemKey(entry.itemId, entry.itemLevel, entry.itemSuffix))
        C_AuctionHouse.GetItemKeyInfo(C_AuctionHouse.MakeItemKey(entry.itemId))
    end
end

function Purchase.LookUp(selected, queue)
    if current and (current.phase == "buying" or current.check or current.commodity) then return end
    if ns.Scanner.State() then return end
    local searching = current and current.phase == "searching" and current.entry.itemId
    for _, entry in ipairs(queue) do loadDetails(entry) end

    if selected and selected.stack == 1 and needsLookUp(selected) then
        if searching ~= selected.itemId then lookUp(selected) end
        return
    end
    if searching then return end
    local oldest, age
    for _, entry in ipairs(queue) do
        if entry.stack == 1 and needsLookUp(entry) then
            local offer = fresh(entry.itemId)
            local held = offer and GetTime() - offer.at or math.huge
            if not age or held > age then oldest, age = entry, held end
        end
    end
    if oldest then lookUp(oldest) end
end

local function answered(itemKey)
    if not (current and current.phase == "searching" and not current.commodity) then return end
    if not (type(itemKey) == "table" and itemKey.itemID == current.entry.itemId) then return end

    local best = cheapest(current.entry, itemKey)
    if best then
        ready(best.buyoutAmount, best.auctionID)
    elseif current.sends >= #current.queries
        and (not C_AuctionHouse.HasFullItemSearchResults or C_AuctionHouse.HasFullItemSearchResults(itemKey)) then
        gone()
    end
end

lib.RegisterEvent("ITEM_SEARCH_RESULTS_UPDATED", answered)
lib.RegisterEvent("ITEM_SEARCH_RESULTS_ADDED", answered)

lib.RegisterEvent("COMMODITY_PRICE_UPDATED", function(_, totalPrice)
    if not (current and current.commodity) or current.phase == "buying" then return end
    ready(totalPrice)
end)
lib.RegisterEvent("COMMODITY_PRICE_UNAVAILABLE", function()
    if not (current and current.commodity) then return end
    gone()
end)

local function lost()
    if current.auctionId then sold[current.auctionId] = true end
    note("The purchase failed. The auction may have been sold.", true)
    lookUp(current.entry, true)
end

lib.RegisterEvent("AUCTION_HOUSE_PURCHASE_COMPLETED", function(auctionId)
    if Purchase.IsBuying() and current.auctionId == auctionId then succeeded() end
end)
lib.RegisterEvent("COMMODITY_PURCHASE_SUCCEEDED", function()
    if Purchase.IsBuying() and current.commodity then succeeded() end
end)
lib.RegisterEvent("COMMODITY_PURCHASE_FAILED", function()
    if Purchase.IsBuying() and current.commodity then lost() end
end)
lib.RegisterEvent("AUCTION_HOUSE_SHOW_ERROR", function()
    if Purchase.IsBuying() then lost() end
end)
lib.RegisterEvent("AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED", function()
    if not (current and current.phase == "searching" and current.sends > 0) then return end
    current.sends, current.sentAt = current.sends - 1, 0
end)

lib.On("SCAN_STARTED", function() wipe(offers) wipe(missed) end)

lib.RegisterEvent("AUCTION_HOUSE_CLOSED", function()
    wipe(offers)
    clear()
    changed()
end)
