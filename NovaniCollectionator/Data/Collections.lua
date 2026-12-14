local _, ns = ...
local lib = ns.lib

local Collections = {}
ns.Collections = Collections

local CLASS_WEAPON, CLASS_ARMOR, CLASS_RECIPE, CLASS_MISC = 2, 4, 9, 15
local SUBCLASS_PET, SUBCLASS_MOUNT = 2, 5

-- No visible appearance
local NO_APPEARANCE = {
    [""] = true,
    INVTYPE_NON_EQUIP = true,
    INVTYPE_NON_EQUIP_IGNORE = true,
    INVTYPE_NECK = true,
    INVTYPE_FINGER = true,
    INVTYPE_TRINKET = true,
    INVTYPE_BAG = true,
    INVTYPE_QUIVER = true,
    INVTYPE_AMMO = true,
    INVTYPE_RELIC = true,
}

-- { profession, skill cap granted }
local SKILL_BOOKS = {
    [16072] = { 185, 225 }, -- Expert Cookbook
    [16083] = { 356, 225 }, -- Expert Fishing
    [16084] = { 129, 225 }, -- Expert First Aid
}

local categories = {}
local identities = {}
local details = {}
local knownItems = {} -- tooltips can drop lines again, so keep what was seen
local readyTooltips = {}

local function classify(itemId)
    local _, _, _, equipSlot, _, classId, subClassId = C_Item.GetItemInfoInstant(itemId)
    if classId == CLASS_RECIPE then return "recipe" end
    if classId == CLASS_MISC and subClassId == SUBCLASS_PET then return "pet" end
    if classId == CLASS_MISC and subClassId == SUBCLASS_MOUNT then return "mount" end
    if C_MountJournal and C_MountJournal.GetMountFromItem and C_MountJournal.GetMountFromItem(itemId) then
        return "mount"
    end
    if (classId == CLASS_WEAPON or classId == CLASS_ARMOR) and not NO_APPEARANCE[equipSlot or ""] then
        return "transmog"
    end
end

function Collections.Candidate(itemId)
    local category = categories[itemId]
    if category == nil then
        category = classify(itemId) or false
        categories[itemId] = category
    end
    return category or nil
end

local function identify(itemId, category)
    local identity = identities[itemId]
    if identity then return identity end

    identity = {}
    if category == "recipe" then
        local data = ns.RecipeData[itemId]
        if data then identity.taught = { spell = data[1], profession = data[2], skill = data[3] } end
    elseif category == "pet" then
        if C_PetJournal and C_PetJournal.GetPetInfoByItemID then
            identity.species = select(13, C_PetJournal.GetPetInfoByItemID(itemId))
        end
    elseif category == "mount" then
        identity.mount = C_MountJournal and C_MountJournal.GetMountFromItem
            and C_MountJournal.GetMountFromItem(itemId)
    elseif category == "transmog" then
        local api = C_TransmogCollection
        if api and api.GetItemInfo then identity.appearance, identity.source = api.GetItemInfo(itemId) end
        if not identity.appearance then return identity end
    end
    identities[itemId] = identity
    return identity
end

local function tooltipLines(itemId)
    local tooltips = C_TooltipInfo
    local data = tooltips and tooltips.GetItemByID and tooltips.GetItemByID(itemId)
    return data and data.lines or {}
end

local function saysKnown(itemId)
    if not ITEM_SPELL_KNOWN then return false end
    for _, line in ipairs(tooltipLines(itemId)) do
        if line.leftText and line.leftText:find(ITEM_SPELL_KNOWN, 1, true) then return true end
    end
    return false
end

-- "Collected (1/1)"
local function saysCollected(itemId)
    if not ITEM_PET_KNOWN then return false end
    local pattern = ITEM_PET_KNOWN:gsub("[%(%)%.%+%-%*%?%[%]%^]", "%%%0"):gsub("%%d", "(%%d+)")
    for _, line in ipairs(tooltipLines(itemId)) do
        local count = (line.leftText or ""):match(pattern)
        if count and tonumber(count) > 0 then return true end
    end
    return false
end

-- "Pattern: Stormcloth Boots" -> "Stormcloth Boots"
local function knowsByName(itemId)
    local name = details[itemId] and details[itemId].name or C_Item.GetItemInfo(itemId)
    local taught = name and name:match(": (.+)$")
    return taught ~= nil and ns.Character.KnowsRecipeNamed(taught)
end

-- "Requires Tailoring (250)"
local function requiredSkill(itemId, profession)
    if not ITEM_MIN_SKILL then return nil end
    local pattern = ITEM_MIN_SKILL:gsub("[%(%)%.%+%-%*%?%[%]%^]", "%%%0"):gsub("%%s", "(.-)"):gsub("%%d", "(%%d+)")
    for _, line in ipairs(tooltipLines(itemId)) do
        local name, rank = (line.leftText or ""):match(pattern)
        if name and name:find(profession, 1, true) then return tonumber(rank) end
    end
end

-- Tooltips fill in late, and "Already known" is one of the late lines
local function tooltipReady(itemId)
    if readyTooltips[itemId] or not (C_TooltipInfo and C_TooltipInfo.GetItemByID) then return true end
    local filled = 0
    for _, line in ipairs(tooltipLines(itemId)) do
        local text = line.leftText
        if text and text:find("%S") and text ~= RETRIEVING_ITEM_INFO then filled = filled + 1 end
    end
    if filled < 2 then return false end
    readyTooltips[itemId] = true
    return true
end

local function ownsAppearance(identity)
    local api = C_TransmogCollection
    if api.PlayerHasTransmogItemModifiedAppearance(identity.source) then return true end
    identity.sources = identity.sources
        or api.GetAllAppearanceSources and api.GetAllAppearanceSources(identity.appearance) or {}
    for _, source in ipairs(identity.sources) do
        if api.PlayerHasTransmogItemModifiedAppearance(source) then return true end
    end
    return false
end

local function ownsPet(species)
    return species ~= nil and C_PetJournal.GetNumCollectedInfo ~= nil
        and (C_PetJournal.GetNumCollectedInfo(species) or 0) > 0
end

local function ownsMount(mountId)
    if not mountId then return false end
    local _, _, _, _, _, _, _, _, _, hidden, collected = C_MountJournal.GetMountInfoByID(mountId)
    return hidden or collected
end

local function learnedRecipe(itemId, identity, loaded)
    local book = SKILL_BOOKS[itemId]
    if book and (ns.Character.SkillCap(book[1]) or 0) >= book[2] then return true end
    if identity.taught and ns.Character.HasRecipe(identity.taught.spell) then return true end
    return loaded and (knowsByName(itemId) or saysKnown(itemId))
end

-- Tooltips are slow to read, but the journals miss some learned items
local function learned(itemId, category, identity, loaded)
    if category == "transmog" then
        return identity.appearance ~= nil and ownsAppearance(identity)
    end
    if knownItems[itemId] then return true end

    local known
    if category == "recipe" then
        known = learnedRecipe(itemId, identity, loaded)
    elseif category == "pet" then
        known = ownsPet(identity.species) or loaded and (saysCollected(itemId) or saysKnown(itemId))
    else
        known = ownsMount(identity.mount) or loaded and saysKnown(itemId)
    end
    if known then knownItems[itemId] = true end
    return known and true or false
end

function Collections.Wanted(itemId, category)
    if category == "transmog" then return true end
    local identity = identify(itemId, category)
    if identity.taught and not ns.Character.Skill(identity.taught.profession) then return false end
    return not learned(itemId, category, identity, false)
end

local function detailsOf(itemId)
    local detail = details[itemId]
    if detail then return detail end
    local name, _, quality, _, minLevel, _, subType, stack, equipSlot, icon = C_Item.GetItemInfo(itemId)
    if not name then return nil end
    detail = {
        name = name, quality = quality or 1, level = minLevel or 0, subType = subType,
        stack = stack or 1, equipSlot = equipSlot, icon = icon,
    }
    details[itemId] = detail
    return detail
end

function Collections.IsReady(itemId)
    if not detailsOf(itemId) then return false end
    return Collections.Candidate(itemId) == "transmog" or knownItems[itemId] or tooltipReady(itemId)
end

local builders = {}

function builders.recipe(itemId, identity, item)
    -- Not in RecipeData: match on the profession name
    local taught = identity.taught
    local profession = taught and taught.profession
    if not taught then
        for line, skill in pairs(ns.Character.skills) do
            if skill.name == item.subType then profession = line end
        end
    end
    local rank = profession and ns.Character.Skill(profession)
    if not rank then return nil end

    local professionName = ns.Character.skills[profession].name
    local needed
    if taught then
        needed = taught.skill
    else
        needed = requiredSkill(itemId, professionName)
    end
    local detail = professionName
    if needed and needed > 0 then detail = detail .. " (" .. needed .. ")" end
    return {
        key = "recipe:" .. (taught and taught.spell or itemId),
        detail = detail,
        group = professionName,
        profession = profession,
        needed = needed,
        learnable = not needed or rank >= needed,
    }
end

function builders.pet(itemId, identity)
    return { key = "pet:" .. (identity.species or itemId), detail = "Companion" }
end

function builders.mount(itemId, identity)
    return { key = "mount:" .. (identity.mount or itemId), detail = "Mount" }
end

function builders.transmog(_, identity, item)
    if not identity.appearance then return nil end
    local api = C_TransmogCollection
    if identity.collectable == nil then
        identity.collectable = true
        if api.PlayerCanCollectSource then
            local hasData, can = api.PlayerCanCollectSource(identity.source)
            identity.collectable = not hasData or can
        end
    end
    local slot = _G[item.equipSlot] or item.equipSlot
    local detail = slot
    if item.subType and item.subType ~= "" and item.subType ~= slot then detail = slot .. ", " .. item.subType end
    return {
        key = "transmog:" .. identity.appearance,
        appearance = identity.appearance,
        detail = detail,
        group = slot,
        collectable = identity.collectable,
    }
end

-- second return: still loading
function Collections.Describe(itemId, category)
    if not Collections.IsReady(itemId) then return nil, true end
    local item = details[itemId]
    local identity = identify(itemId, category)
    if learned(itemId, category, identity, true) then return nil end

    local entry = builders[category](itemId, identity, item)
    if not entry then return nil end
    entry.category = category
    entry.itemId = itemId
    entry.name = item.name
    entry.quality = item.quality
    entry.icon = item.icon
    entry.level = item.level
    entry.stack = item.stack
    entry.equipSlot = item.equipSlot
    return entry
end

function Collections.IsLearned(entry)
    return learned(entry.itemId, entry.category, identify(entry.itemId, entry.category), true)
end

local function changed(category)
    return function() lib.Fire("KNOWLEDGE_CHANGED", category) end
end
local tooltipQueued = false
lib.RegisterEvent("TOOLTIP_DATA_UPDATE", function()
    if tooltipQueued then return end
    tooltipQueued = true
    C_Timer.After(5, function()
        tooltipQueued = false
        for _, category in ipairs({ "recipe", "pet", "mount" }) do lib.Fire("KNOWLEDGE_CHANGED", category) end
    end)
end)
lib.RegisterEvent("NEW_PET_ADDED", changed("pet"))
lib.RegisterEvent("NEW_MOUNT_ADDED", changed("mount"))
lib.RegisterEvent("TRANSMOG_COLLECTION_UPDATED", changed("transmog"))
