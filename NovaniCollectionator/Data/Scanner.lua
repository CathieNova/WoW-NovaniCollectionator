local _, ns = ...
local lib = ns.lib

local Scanner = {}
ns.Scanner = Scanner

local TICK, STALL_SECONDS, MAX_RETRIES = 0.2, 6, 4
local RECENT = 40
local NEUTRAL_MAPS = { [1446] = true, [1434] = true, [1452] = true }

local CLASS_CONSUMABLE, CLASS_WEAPON, CLASS_ARMOR, CLASS_RECIPE, CLASS_MISC = 0, 2, 4, 9, 15
local SUBCLASS_PET, SUBCLASS_MOUNT = 2, 5
local TAB_GROUPS = {
    recipe = { recipe = true },
    pet = { companion = true },
    mount = { companion = true },
    transmog = { gear = true },
    toy = { toy = true },
}

local function groupOf(itemId)
    local _, _, _, _, _, classId, subClassId = C_Item.GetItemInfoInstant(itemId)
    if classId == CLASS_RECIPE then return "recipe" end
    if classId == CLASS_WEAPON or classId == CLASS_ARMOR then return "gear" end
    if classId == CLASS_MISC and (subClassId == SUBCLASS_PET or subClassId == SUBCLASS_MOUNT) then return "companion" end
    return "toy"
end

local ahOpen = false
local lastRecent = {}
local scan
local changes = {} -- local edits to Auctionator's results

local function external()
    local api = NovaniAuctionator and NovaniAuctionator.API and NovaniAuctionator.API.v1
    return api and api.StartScan and api.GetListings and api.GetListingsAge and api.CancelScan and api or nil
end

local function change(itemId)
    changes[itemId] = changes[itemId] or { taken = 0 }
    return changes[itemId]
end

-- GetRealmName can be empty
local function realm()
    local id = GetRealmID and GetRealmID()
    if id and id > 0 then return id end
    return GetRealmName()
end

local function house()
    if ahOpen then
        local map = C_Map.GetBestMapForUnit("player")
        if map and NEUTRAL_MAPS[map] then return "Neutral" end
    end
    return UnitFactionGroup("player") or "Neutral"
end

local function store(create)
    local key = realm() .. "-" .. house()
    local saved = ns.account.scans[key]
    if not saved and create then
        saved = { items = {} }
        ns.account.scans[key] = saved
    end
    return saved
end

-- class filters need subclasses
local function passes(wanted)
    local list = {}
    local function add(group, classId, only)
        if wanted and not wanted[group] then return end
        local filters = { group = group, classId = classId }
        for _, subClassId in ipairs(only or C_AuctionHouse.GetAuctionItemSubClasses(classId) or {}) do
            local companion = classId == CLASS_MISC and (subClassId == SUBCLASS_PET or subClassId == SUBCLASS_MOUNT)
            if group ~= "toy" or not companion then
                filters[#filters + 1] = { classID = classId, subClassID = subClassId }
            end
        end
        if #filters > 0 then list[#list + 1] = filters end
    end
    add("recipe", CLASS_RECIPE)
    add("companion", CLASS_MISC, { SUBCLASS_PET, SUBCLASS_MOUNT })
    add("toy", CLASS_MISC)
    add("toy", CLASS_CONSUMABLE)
    add("gear", CLASS_WEAPON)
    add("gear", CLASS_ARMOR)
    return list
end

local function externalListings(api)
    local byItem, list = {}, {}
    for _, found in ipairs(api.GetListings() or {}) do
        local item = byItem[found.itemID]
        if not item then
            item = { itemId = found.itemID, price = found.price, supply = 0, level = found.itemLevel,
                suffix = found.itemSuffix }
            byItem[found.itemID] = item
        elseif found.price < item.price then
            item.price, item.level, item.suffix = found.price, found.itemLevel, found.itemSuffix
        end
        item.supply = item.supply + found.quantity
    end
    for itemId, item in pairs(byItem) do
        local seen = changes[itemId]
        if seen then
            item.price = seen.price or item.price
            item.supply = item.supply - seen.taken
        end
        if not (seen and seen.gone) and item.supply > 0 then list[#list + 1] = item end
    end
    return list
end

function Scanner.Listings()
    local api = external()
    if api then return externalListings(api) end
    local saved = store()
    local list = {}
    for itemId, item in pairs(saved and saved.items or {}) do
        list[#list + 1] = { itemId = itemId, price = item[1], supply = item[2], level = item[3], suffix = item[4] }
    end
    return list
end

function Scanner.Age(tab)
    local api = external()
    if api then
        local filters = {}
        for _, pass in ipairs(passes(tab and TAB_GROUPS[tab])) do
            for _, filter in ipairs(pass) do filters[#filters + 1] = filter end
        end
        return api.GetListingsAge(filters)
    end
    local saved = store()
    if not saved then return nil end
    local read = saved.time
    local groups = tab and saved.classTimes and TAB_GROUPS[tab]
    if groups then
        for group in pairs(groups) do read = saved.classTimes[group] or read end
    end
    return read and (time() - read) or nil
end

function Scanner.State()
    if not scan then return false end
    return true, scan.rows, scan.expected, scan.quick
end

function Scanner.Recent()
    return scan and scan.recent or lastRecent
end

function Scanner.Reprice(itemId, price)
    if external() then
        change(itemId).price = price
        return
    end
    local saved = store()
    local item = saved and saved.items[itemId]
    if item then item[1] = price end
end

function Scanner.Consume(itemId, all)
    if external() then
        local seen = change(itemId)
        seen.taken, seen.gone = seen.taken + 1, seen.gone or all
        return
    end
    local saved = store()
    local item = saved and saved.items[itemId]
    if not item then return end
    item[2] = item[2] - 1
    if all or item[2] <= 0 then saved.items[itemId] = nil end
end

local function close()
    if scan.ticker then scan.ticker:Cancel() end
    scan = nil
end

local function stop(message)
    if not scan then return end
    lastRecent = {}
    close()
    lib.Fire("SCAN_ENDED", message)
end

local function finish()
    if not next(scan.found) then
        stop("No auctions were received. The previous results are kept.")
        return
    end
    local saved = store(true)
    local count = 0
    for _ in pairs(scan.found) do count = count + 1 end
    saved.classRows = saved.classRows or {}
    saved.classTimes = saved.classTimes or {}
    for group in pairs(scan.groups) do
        saved.classRows[group], saved.classTimes[group] = scan.classRows[group] or 0, time()
    end
    local kind = "Scan"
    if scan.quick then
        kind = "Quick scan"
        for itemId in pairs(saved.items) do
            if scan.groups[groupOf(itemId)] then saved.items[itemId] = nil end
        end
        for itemId, item in pairs(scan.found) do saved.items[itemId] = item end
        saved.time = saved.time or time()
    else
        saved.items, saved.time, saved.rows = scan.found, time(), scan.rows
    end
    lastRecent = scan.recent
    close()
    -- before close, or the old list flashes
    lib.Fire("SCAN_FINISHED")
    lib.Fire("SCAN_ENDED", string.format("%s complete: %s items found.", kind, lib.Format.Count(count)))
end

local function listed(itemId)
    for _, item in ipairs(scan.recent) do
        if item.id == itemId then return true end
    end
    return false
end

local function note(results)
    for _, result in ipairs(results) do
        local category = result.itemKey and (result.minPrice or 0) > 0
            and ns.Collections.Candidate(result.itemKey.itemID)
        if category and (not scan.tab or category == scan.tab) and not listed(result.itemKey.itemID) then
            table.insert(scan.recent, 1, { id = result.itemKey.itemID, price = result.minPrice })
            scan.recent[RECENT + 1] = nil
        end
    end
end

local function add(results)
    note(results)
    local group = scan.passes[scan.pass].group
    for _, result in ipairs(results) do
        local key, price, quantity = result.itemKey, result.minPrice, result.totalQuantity or 0
        if key and price and price > 0 and quantity > 0 then
            scan.rows = scan.rows + 1
            scan.classRows[group] = (scan.classRows[group] or 0) + 1
            local item = scan.found[key.itemID]
            if not item then
                scan.found[key.itemID] = { price, quantity, key.itemLevel or 0, key.itemSuffix or 0 }
            else
                item[2] = item[2] + quantity
                if price < item[1] then
                    item[1], item[3], item[4] = price, key.itemLevel or 0, key.itemSuffix or 0
                end
            end
        end
    end
end

local STOPPED = {
    cancelled = "Scan stopped.",
    search = "Scan stopped by a search.",
    closed = "Scan stopped.",
    failed = "Scan failed.",
    timeout = "The Auction House stopped answering.",
}

local function requestPass(api)
    local filters = {}
    for index, filter in ipairs(scan.passes[scan.pass]) do filters[index] = filter end
    scan.requested = true
    if api.StartScan(filters, true) then return true end
    scan.requested = false
    return false
end

local function externalFinished()
    local api = external()
    if not (scan and scan.requested) then
        -- started from Auctionator
        wipe(changes)
        lib.Fire("SCAN_FINISHED")
        return
    end
    scan.requested = false
    local classId = scan.passes[scan.pass].classId
    ns.account.counts[classId] = scan.current
    scan.done, scan.current = scan.done + scan.current, 0
    scan.rows = scan.done
    if scan.pass < #scan.passes then
        scan.pass = scan.pass + 1
        local mine = scan
        C_Timer.After(0, function()
            if scan == mine and not requestPass(api) then stop(STOPPED.failed) end
        end)
        return
    end
    local kind, count = scan.quick and "Quick scan" or "Scan", scan.done
    wipe(changes)
    lastRecent = scan.recent
    close()
    lib.Fire("SCAN_FINISHED")
    lib.Fire("SCAN_ENDED", string.format("%s complete: %s items found.", kind, lib.Format.Count(count)))
end

lib.RegisterEvent("PLAYER_LOGIN", function()
    local api = external()
    if not api then return end
    api.RegisterCallback("ScanFinished", externalFinished)
    api.RegisterCallback("ScanProgress", function(count)
        if scan and scan.requested then
            scan.current = count
            scan.rows = scan.done + count
        end
    end)
    api.RegisterCallback("ScanStopped", function(reason)
        if scan and scan.requested then stop(STOPPED[reason] or STOPPED.failed) end
    end)
end)

local function query()
    C_AuctionHouse.SendBrowseQuery({
        searchString = "",
        sorts = { { sortOrder = Enum.AuctionHouseSortOrder.Price, reverseSort = false } },
        filters = {},
        itemClassFilters = { unpack(scan.passes[scan.pass]) },
    })
end

local function drive()
    if not scan then return end
    local now = GetTime()
    if scan.waiting then
        if now - scan.sentAt < STALL_SECONDS then return end
        scan.retries = scan.retries + 1
        if scan.retries > MAX_RETRIES then
            stop("The Auction House stopped answering. The previous results are kept.")
            return
        end
        scan.waiting = false
    end
    if C_AuctionHouse.IsThrottledMessageSystemReady and not C_AuctionHouse.IsThrottledMessageSystemReady() then return end
    scan.waiting, scan.sentAt = true, now
    if scan.started then
        C_AuctionHouse.RequestMoreBrowseResults()
    else
        query()
    end
end

local function advance()
    scan.waiting, scan.retries = false, 0
    if not C_AuctionHouse.HasFullBrowseResults() then return end
    if scan.pass < #scan.passes then
        scan.pass, scan.started = scan.pass + 1, false
    else
        finish()
    end
end

lib.RegisterEvent("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED", function()
    if scan and scan.requested then note(C_AuctionHouse.GetBrowseResults() or {}) end
    if not (scan and scan.waiting and not scan.started) then return end
    scan.started = true
    add(C_AuctionHouse.GetBrowseResults() or {})
    advance()
end)

lib.RegisterEvent("AUCTION_HOUSE_BROWSE_RESULTS_ADDED", function(results)
    if scan and scan.requested then note(results or {}) end
    if not (scan and scan.started) then return end
    add(results or {})
    advance()
end)

function Scanner.Start(tab)
    if not ahOpen then return false, "Open the Auction House first." end
    if scan then return false, "A scan is already running." end
    if ns.Purchase.IsBuying() then return false, "Wait for the purchase to finish." end

    local api = external()
    local wanted = tab and TAB_GROUPS[tab]
    local list = passes(wanted)
    local previous = store()
    local expected
    if api then
        for _, pass in ipairs(list) do
            local count = ns.account.counts[pass.classId]
            if count then expected = (expected or 0) + count end
        end
    elseif wanted then
        for group in pairs(wanted) do
            local rows = previous and previous.classRows and previous.classRows[group]
            if rows then expected = (expected or 0) + rows end
        end
    else
        expected = previous and previous.rows
    end
    scan = { found = {}, rows = 0, classRows = {}, retries = 0, pass = 1, done = 0, current = 0,
        tab = tab, quick = wanted ~= nil, recent = {}, expected = expected, passes = list, groups = {} }
    for _, pass in ipairs(list) do scan.groups[pass.group] = true end
    if api then
        if not requestPass(api) then
            scan = nil
            return false, "Novani Auctionator is already scanning."
        end
    else
        scan.ticker = C_Timer.NewTicker(TICK, drive)
        drive()
    end
    lib.Fire("SCAN_STARTED")
    return true
end

function Scanner.Covers(tab)
    if not scan then return false end
    for group in pairs(TAB_GROUPS[tab]) do
        if not scan.groups[group] then return false end
    end
    return true
end

function Scanner.Cancel()
    if not scan then return end
    local requested = scan.requested
    stop("Scan stopped. The previous results are kept.")
    -- keep last, ignores its stop event
    local api = requested and external()
    if api then api.CancelScan() end
end

lib.RegisterEvent("AUCTION_HOUSE_SHOW", function() ahOpen = true end)
lib.RegisterEvent("AUCTION_HOUSE_CLOSED", function()
    Scanner.Cancel()
    ahOpen = false
end)
