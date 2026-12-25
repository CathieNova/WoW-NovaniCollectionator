local _, ns = ...
local lib = ns.lib

local Listings = {
    entries = {},
    busy = false,
    startedAt = 0,
    built = false,
    waiting = 0,
}
ns.Listings = Listings

local BUDGET_MS = 4
local IN_FLIGHT, POLL_STEP = 40, 0.05
local REQUEST_AGAIN, GIVE_UP = 2, 8
local LOAD_SHARE = 0.85
local LATE_STEP, LATE_ROUNDS = 1, 120

local bought = {} -- still in the mail
local run = 0
local dirty = true
local recheckAfterBuild = {}
local active = false
local skip = false
local complete, intact = false, false
local paused = {}

local function later(delay, fn)
    C_Timer.After(delay, function()
        if active then fn() else paused[#paused + 1] = fn end
    end)
end

function Listings.Invalidate()
    dirty = true
    lib.Fire("LISTINGS_STALE")
end

function Listings.IsDirty()
    return dirty
end

local function empty()
    local entries = {}
    for _, category in ipairs(ns.CATEGORIES) do entries[category.value] = {} end
    entries.best = {}
    return entries
end

local function describe(listing)
    local entry, loading = ns.Collections.Describe(listing.itemId, listing.category)
    if not entry or bought[entry.key] then return nil, loading end

    entry.price = listing.price
    entry.supply = listing.supply
    entry.itemLevel = listing.level
    entry.itemSuffix = listing.suffix
    return entry
end

local function spread(ticket, list, work, onProgress, done)
    local index = 1
    local function step()
        if ticket ~= run then return end
        local deadline = debugprofilestop() + BUDGET_MS
        while index <= #list do
            work(list[index])
            index = index + 1
            if debugprofilestop() >= deadline then break end
        end
        if index <= #list then
            if onProgress then onProgress((index - 1) / #list) end
            later(0, step)
        else
            done()
        end
    end
    step()
end

-- Requesting everything at once stalls the client
local function load(ticket, ids, done)
    local flight, nextIndex, arrived = {}, 1, 0
    local lastArrival = GetTime()
    local lastRequest = lastArrival
    local function step()
        if ticket ~= run then return end
        if skip then return done() end
        local now = GetTime()
        for index = #flight, 1, -1 do
            if ns.Collections.IsReady(flight[index]) then
                table.remove(flight, index)
                arrived, lastArrival = arrived + 1, now
            end
        end
        if now - lastArrival > GIVE_UP then
            arrived, lastArrival = arrived + #flight, now
            wipe(flight)
        elseif now - lastArrival > REQUEST_AGAIN and now - lastRequest > REQUEST_AGAIN then
            lastRequest = now
            for _, itemId in ipairs(flight) do C_Item.RequestLoadItemDataByID(itemId) end
        end
        while #flight < IN_FLIGHT and nextIndex <= #ids do
            flight[#flight + 1] = ids[nextIndex]
            C_Item.RequestLoadItemDataByID(ids[nextIndex])
            nextIndex = nextIndex + 1
        end
        if #flight > 0 then
            lib.Fire("LISTINGS_PROGRESS", LOAD_SHARE * arrived / #ids, arrived, #ids)
            later(POLL_STEP, step)
        else
            done()
        end
    end
    step()
end

-- cheapest only
local function insert(entries, entry)
    local list, best = entries[entry.category], entries.best
    local other = best[entry.key]
    if other then
        if entry.price >= other.price then return false end
        for index = 1, #list do
            if list[index] == other then
                best[entry.key], list[index] = entry, entry
                return true
            end
        end
    end
    best[entry.key] = entry
    list[#list + 1] = entry
    return true
end

local function follow(ticket, pending)
    local rounds = 0
    local function step()
        if ticket ~= run then return end
        rounds = rounds + 1
        local added = false
        for index = #pending, 1, -1 do
            local listing = pending[index]
            if ns.Collections.IsReady(listing.itemId) then
                table.remove(pending, index)
                local entry = describe(listing)
                if entry and insert(Listings.entries, entry) then added = true end
            else
                C_Item.RequestLoadItemDataByID(listing.itemId)
            end
        end
        Listings.waiting = #pending
        if added then lib.Fire("LISTINGS_CHANGED") end
        if #pending > 0 and rounds < LATE_ROUNDS then later(LATE_STEP, step) end
    end
    if #pending > 0 then later(LATE_STEP, step) end
end

function Listings.Restore()
    if intact then
        dirty, intact = false, false
        complete = true
    end
end

function Listings.Cancel()
    intact = intact or (complete and not dirty)
    complete = false
    run = run + 1
    Listings.busy = false
    dirty = true
end

function Listings.Skip()
    if Listings.busy then skip = true end
end

function Listings.Build()
    run = run + 1
    local ticket = run
    dirty = false
    Listings.busy = true
    Listings.startedAt = GetTime()

    skip, complete, intact = false, false, false
    ns.Character.RefreshSkills()
    local listings = ns.Scanner.Listings()
    local current = lib.db.category
    local first, rest = {}, {}

    local function classify(listing)
        local category = ns.Collections.Candidate(listing.itemId)
        if not (category and ns.Collections.Wanted(listing.itemId, category)) then return end
        listing.category = category
        local queue = category == current and first or rest
        queue[#queue + 1] = listing
    end

    local entries = empty()
    local pending = {}

    local function add(listing)
        local entry, loading = describe(listing)
        if loading then
            pending[#pending + 1] = listing
        elseif entry then
            insert(entries, entry)
        end
    end

    local function fetch(queue, done)
        local missing = {}
        for _, listing in ipairs(queue) do
            if not ns.Collections.IsReady(listing.itemId) then missing[#missing + 1] = listing.itemId end
        end
        load(ticket, missing, function()
            local from = #missing > 0 and LOAD_SHARE or 0
            spread(ticket, queue, add, function(fraction)
                lib.Fire("LISTINGS_PROGRESS", from + (1 - from) * fraction)
            end, done)
        end)
    end

    local function publish()
        Listings.entries = entries
        lib.Fire("LISTINGS_CHANGED")
    end

    local function others()
        if #rest == 0 then
            complete = true
            return follow(ticket, pending)
        end
        skip = false
        Listings.waiting = #pending + #rest
        fetch(rest, function()
            Listings.waiting = #pending
            complete = true
            publish()
            follow(ticket, pending)
        end)
    end

    lib.Fire("LISTINGS_PROGRESS", 0)
    spread(ticket, listings, classify, nil, function()
        fetch(first, function()
            Listings.busy, Listings.built = false, true
            Listings.waiting = #pending
            publish()
            for category in pairs(recheckAfterBuild) do Listings.Recheck(category) end
            wipe(recheckAfterBuild)
            others()
        end)
    end)
end

function Listings.Recheck(category)
    -- don't restart mid-build
    if Listings.busy then
        recheckAfterBuild[category] = true
        return
    end
    local list = Listings.entries[category]
    if not list or #list == 0 then return end

    local learned, altered = {}, false
    spread(run, list, function(entry)
        entry.usable = nil
        if ns.Collections.IsLearned(entry) then
            learned[entry] = true
            altered = true
        elseif entry.profession then
            if ns.Collections.FillRequirement(entry) then altered = true end
            local rank = ns.Character.Skill(entry.profession)
            local learnable = rank ~= nil and (not entry.needed or rank >= entry.needed)
            if learnable ~= entry.learnable then
                entry.learnable = learnable
                altered = true
            end
        end
    end, nil, function()
        if not altered then return end
        for index = #list, 1, -1 do
            if learned[list[index]] then table.remove(list, index) end
        end
        lib.Fire("LISTINGS_CHANGED")
    end)
end

function Listings.MarkBought(entry)
    local key = entry.key
    bought[key] = true
    ns.Scanner.Consume(entry.itemId)
    for _, category in ipairs(ns.CATEGORIES) do
        local list = Listings.entries[category.value] or {}
        for index = #list, 1, -1 do
            if list[index].key == key then table.remove(list, index) end
        end
    end
    lib.Fire("LISTINGS_CHANGED")
end

function Listings.Reprice(entry, price)
    if entry.price == price then return end
    entry.price = price
    ns.Scanner.Reprice(entry.itemId, price)
    lib.Fire("LISTINGS_CHANGED")
end

function Listings.Remove(entry)
    ns.Scanner.Consume(entry.itemId, true)
    if Listings.entries.best then Listings.entries.best[entry.key] = nil end
    local list = Listings.entries[entry.category]
    for index = #(list or {}), 1, -1 do
        if list[index].key == entry.key then table.remove(list, index) end
    end
    lib.Fire("LISTINGS_CHANGED")
end

local function passes(entry, filters, search, level, maxPrice)
    if search ~= "" and not entry.name:lower():find(search, 1, true) then return false end
    if maxPrice > 0 and entry.price > maxPrice then return false end
    if entry.category == "recipe" then
        if filters.learnableOnly and not entry.learnable then return false end
    else
        if filters.usableOnly and not ns.Collections.IsUsable(entry, level) then return false end
        if entry.category == "transmog" and filters.collectableOnly and not entry.collectable then return false end
    end
    return true
end

local SORT_VALUE = {
    name = function(entry) return entry.name end,
    detail = function(entry) return entry.detail end,
    price = function(entry) return entry.price end,
    supply = function(entry) return entry.supply end,
}

function Listings.Count(category)
    return #(Listings.entries[category] or {})
end

function Listings.Select(view)
    local result = {}
    local level = UnitLevel("player") or 1
    for _, entry in ipairs(Listings.entries[view.category] or {}) do
        ns.Collections.FillRequirement(entry)
        if passes(entry, view.filters, view.search, level, view.maxPrice or 0)
            and (not view.group or entry.group == view.group)
            and (not view.matches or view.matches(entry))
            and not (view.hiddenQualities and view.hiddenQualities[entry.quality]) then
            result[#result + 1] = entry
        end
    end

    local value = SORT_VALUE[view.sort.key] or SORT_VALUE.price
    local descending = view.sort.descending
    table.sort(result, function(a, b)
        local left, right = value(a), value(b)
        if left ~= right then
            if descending then return left > right end
            return left < right
        end
        return a.itemId < b.itemId
    end)
    return result
end

function Listings.Professions()
    local crafts, names = {}, {}
    for _, data in pairs(ns.RecipeData) do crafts[data[2]] = true end
    for line, skill in pairs(ns.Character.skills) do
        if crafts[line] and skill.name then names[#names + 1] = skill.name end
    end
    table.sort(names)
    return names
end

local changed = {}
local queued = false

local function flush()
    queued = false
    if not active then return end
    for category in pairs(changed) do Listings.Recheck(category) end
    wipe(changed)
end

local function schedule()
    if queued or not (active and next(changed)) then return end
    queued = true
    C_Timer.After(0.5, flush)
end

local function queueRecheck(category)
    changed[category] = true
    schedule()
end

function Listings.SetActive(value)
    active = value
    if not active then return end
    local resume = paused
    paused = {}
    for _, fn in ipairs(resume) do fn() end
    schedule()
end

lib.On("KNOWLEDGE_CHANGED", queueRecheck)
lib.On("PROFESSIONS_CHANGED", Listings.Invalidate)
lib.On("SCAN_FINISHED", Listings.Invalidate)
