local _, ns = ...
local lib = ns.lib

local Scanner = {}
ns.Scanner = Scanner

local TICK, STALL_SECONDS, MAX_RETRIES = 0.2, 6, 4
local NEUTRAL_MAPS = { [1446] = true, [1434] = true, [1452] = true }

local CLASS_WEAPON, CLASS_ARMOR, CLASS_RECIPE, CLASS_MISC = 2, 4, 9, 15
local SUBCLASS_PET, SUBCLASS_MOUNT = 2, 5
local TAB_CLASSES = {
    recipe = { [CLASS_RECIPE] = true },
    pet = { [CLASS_MISC] = true },
    mount = { [CLASS_MISC] = true },
    transmog = { [CLASS_WEAPON] = true, [CLASS_ARMOR] = true },
}

local ahOpen = false
local scan -- nil when idle

-- GetRealmName is sometimes empty on this client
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
    local saved = lib.db.scans[key]
    if not saved and create then
        saved = { items = {} }
        lib.db.scans[key] = saved
    end
    return saved
end

function Scanner.Listings()
    local saved = store()
    local list = {}
    for itemId, item in pairs(saved and saved.items or {}) do
        list[#list + 1] = { itemId = itemId, price = item[1], supply = item[2], level = item[3], suffix = item[4] }
    end
    return list
end

-- Age in seconds
function Scanner.Age(tab)
    local saved = store()
    if not saved then return nil end
    local read = saved.time
    local classes = tab and saved.classTimes and TAB_CLASSES[tab]
    if classes then
        local oldest
        for classId in pairs(classes) do
            local at = saved.classTimes[classId] or saved.time
            if at and (not oldest or at < oldest) then oldest = at end
        end
        read = oldest or read
    end
    return read and (time() - read) or nil
end

-- running, received, expected, quick
function Scanner.State()
    if not scan then return false end
    return true, scan.rows, scan.expected, scan.quick
end

function Scanner.Reprice(itemId, price)
    local saved = store()
    local item = saved and saved.items[itemId]
    if item then item[1] = price end
end

function Scanner.Consume(itemId, all)
    local saved = store()
    local item = saved and saved.items[itemId]
    if not item then return end
    item[2] = item[2] - 1
    if all or item[2] <= 0 then saved.items[itemId] = nil end
end

local function close()
    scan.ticker:Cancel()
    scan = nil
end

local function stop(message)
    if not scan then return end
    close()
    lib.Fire("SCAN_ENDED", message)
end

local function finish()
    if not next(scan.found) then
        stop("No listings were received. The previous results are kept.")
        return
    end
    local saved = store(true)
    local count = 0
    for _ in pairs(scan.found) do count = count + 1 end
    saved.classRows = saved.classRows or {}
    saved.classTimes = saved.classTimes or {}
    for classId, rows in pairs(scan.classRows) do
        saved.classRows[classId], saved.classTimes[classId] = rows, time()
    end
    local kind = "Scan"
    if scan.quick then
        kind = "Quick scan"
        for itemId in pairs(saved.items) do
            local classId = select(6, C_Item.GetItemInfoInstant(itemId))
            if scan.classRows[classId] then saved.items[itemId] = nil end
        end
        for itemId, item in pairs(scan.found) do saved.items[itemId] = item end
        saved.time = saved.time or time()
    else
        saved.items, saved.time, saved.rows = scan.found, time(), scan.rows
    end
    close()
    -- Fired first so the old list never flashes
    lib.Fire("SCAN_FINISHED")
    lib.Fire("SCAN_ENDED", string.format("%s complete: %s items found.", kind, lib.Format.Count(count)))
end

local function add(results)
    local classId = scan.passes[scan.pass][1].classID
    for _, result in ipairs(results) do
        local key, price, quantity = result.itemKey, result.minPrice, result.totalQuantity or 0
        if key and price and price > 0 and quantity > 0 then
            scan.rows = scan.rows + 1
            scan.classRows[classId] = (scan.classRows[classId] or 0) + 1
            local item = scan.found[key.itemID]
            if not item then
                scan.found[key.itemID] = { price, quantity, key.itemLevel or 0, key.itemSuffix or 0 }
            else
                -- Same item under another level or suffix
                item[2] = item[2] + quantity
                if price < item[1] then
                    item[1], item[3], item[4] = price, key.itemLevel or 0, key.itemSuffix or 0
                end
            end
        end
    end
end

-- Classes only match through their subclasses
local function passes(wanted)
    local list = {}
    local function add(classId, subClasses)
        if wanted and not wanted[classId] then return end
        local filters = {}
        for _, subClassId in ipairs(subClasses or {}) do
            filters[#filters + 1] = { classID = classId, subClassID = subClassId }
        end
        if #filters > 0 then list[#list + 1] = filters end
    end
    add(CLASS_RECIPE, C_AuctionHouse.GetAuctionItemSubClasses(CLASS_RECIPE))
    add(CLASS_MISC, { SUBCLASS_PET, SUBCLASS_MOUNT })
    add(CLASS_WEAPON, C_AuctionHouse.GetAuctionItemSubClasses(CLASS_WEAPON))
    add(CLASS_ARMOR, C_AuctionHouse.GetAuctionItemSubClasses(CLASS_ARMOR))
    return list
end

local function query()
    C_AuctionHouse.SendBrowseQuery({
        searchString = "",
        sorts = { { sortOrder = Enum.AuctionHouseSortOrder.Price, reverseSort = false } },
        filters = {},
        itemClassFilters = scan.passes[scan.pass],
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
    if not (scan and scan.waiting and not scan.started) then return end
    scan.started = true
    add(C_AuctionHouse.GetBrowseResults() or {})
    advance()
end)

lib.RegisterEvent("AUCTION_HOUSE_BROWSE_RESULTS_ADDED", function(results)
    if not (scan and scan.started) then return end
    add(results or {})
    advance()
end)

function Scanner.Start(tab)
    if not ahOpen then return false, "Open the Auction House first." end
    if scan then return false, "A scan is already running." end
    if ns.Purchase.IsBuying() then return false, "Wait for the purchase to finish." end

    local previous = store()
    local wanted = tab and TAB_CLASSES[tab]
    local expected = previous and previous.rows
    if wanted then
        expected = nil
        for classId in pairs(wanted) do
            local rows = previous and previous.classRows and previous.classRows[classId]
            if rows then expected = (expected or 0) + rows end
        end
    end
    scan = { found = {}, rows = 0, classRows = {}, retries = 0, pass = 1,
        quick = wanted ~= nil, expected = expected, passes = passes(wanted) }
    scan.ticker = C_Timer.NewTicker(TICK, drive)
    drive()
    lib.Fire("SCAN_STARTED")
    return true
end

function Scanner.Cancel()
    stop("Scan stopped. The previous results are kept.")
end

lib.RegisterEvent("AUCTION_HOUSE_SHOW", function() ahOpen = true end)
lib.RegisterEvent("AUCTION_HOUSE_CLOSED", function()
    Scanner.Cancel()
    ahOpen = false
end)
