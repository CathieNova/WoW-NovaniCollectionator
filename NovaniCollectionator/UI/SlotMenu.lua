local _, ns = ...

local SlotMenu = {}
ns.SlotMenu = SlotMenu

local CLASS_WEAPON, CLASS_ARMOR = 2, 4

local WEAPON_ICONS = {
    [0] = "INV_Axe_02", [1] = "INV_Axe_09", [2] = "INV_Weapon_Bow_07", [3] = "INV_Weapon_Rifle_01",
    [4] = "INV_Mace_01", [5] = "INV_Hammer_04", [6] = "INV_Spear_06", [7] = "INV_Sword_04",
    [8] = "INV_Sword_27", [10] = "INV_Staff_08", [13] = "INV_Gauntlets_04", [14] = "INV_Misc_Wrench_01",
    [15] = "INV_Weapon_ShortBlade_05", [16] = "INV_ThrowingKnife_02", [18] = "INV_Weapon_Crossbow_02",
    [19] = "INV_Wand_07", [20] = "INV_Fishingpole_02",
}

local ARMOR_ICONS = {
    [0] = "INV_Jewelry_Ring_03", [1] = "INV_Chest_Cloth_21", [2] = "INV_Chest_Leather_08",
    [3] = "INV_Chest_Chain", [4] = "INV_Chest_Plate02", [6] = "INV_Shield_04",
}

-- { label, icon, equip locations }
local SLOTS = {
    { "Head", "INV_Helmet_03", "INVTYPE_HEAD" }, { "Shoulder", "INV_Shoulder_02", "INVTYPE_SHOULDER" },
    { "Chest", "INV_Chest_Chain", "INVTYPE_CHEST", "INVTYPE_ROBE" }, { "Waist", "INV_Belt_03", "INVTYPE_WAIST" },
    { "Legs", "INV_Pants_03", "INVTYPE_LEGS" }, { "Feet", "INV_Boots_05", "INVTYPE_FEET" },
    { "Wrist", "INV_Bracer_07", "INVTYPE_WRIST" }, { "Hands", "INV_Gauntlets_05", "INVTYPE_HAND" },
    { "Back", "INV_Misc_Cape_02", "INVTYPE_CLOAK" }, { "Off hand", "INV_Misc_Orb_01", "INVTYPE_HOLDABLE" },
    { "Shirt", "INV_Shirt_01", "INVTYPE_BODY" }, { "Tabard", "INV_Shirt_GuildTabard_01", "INVTYPE_TABARD" },
}

local function choice(label, icon, classID, subClassID, slot)
    local locations
    if slot then
        locations = {}
        for index = 3, #slot do locations[slot[index]] = true end
    end
    return { label = label, icon = icon, classID = classID, subClassID = subClassID, locations = locations }
end

local ALL = choice("All slots", "INV_Misc_Coin_02")

local function subClasses(classID)
    local list = {}
    for _, id in ipairs(C_AuctionHouse.GetAuctionItemSubClasses(classID) or {}) do
        local name = C_Item.GetItemSubClassInfo(classID, id)
        if name then list[#list + 1] = { id = id, name = name } end
    end
    return list
end

local function text(option, label)
    return string.format("|TInterface\\Icons\\%s:16:16:0:0:64:64:5:59:5:59|t  %s", option.icon, label or option.label)
end

local chosen = ALL

function SlotMenu.Label()
    return chosen.label
end

function SlotMenu.Matches(entry)
    if chosen.classID and entry.classID ~= chosen.classID then return false end
    if chosen.subClassID and entry.subClassID ~= chosen.subClassID then return false end
    return not chosen.locations or chosen.locations[entry.equipSlot] == true
end

local function add(menu, option, label, onPick)
    local key = option.label
    menu:CreateRadio(text(option, label), function() return chosen.label == key end, function()
        chosen = option
        onPick()
    end)
end

function SlotMenu.Fill(root, onPick)
    add(root, ALL, nil, onPick)

    local weapons = root:CreateButton(text({ icon = "INV_Sword_04" }, "Weapons"))
    add(weapons, choice("All weapons", "INV_Sword_04", CLASS_WEAPON), nil, onPick)
    for _, sub in ipairs(subClasses(CLASS_WEAPON)) do
        add(weapons, choice(sub.name, WEAPON_ICONS[sub.id] or "INV_Sword_04", CLASS_WEAPON, sub.id), nil, onPick)
    end

    local armor = root:CreateButton(text({ icon = "INV_Chest_Chain" }, "Armor"))
    add(armor, choice("All armor", "INV_Chest_Chain", CLASS_ARMOR), nil, onPick)
    for _, sub in ipairs(subClasses(CLASS_ARMOR)) do
        local icon = ARMOR_ICONS[sub.id] or "INV_Chest_Chain"
        if sub.id >= 0 and sub.id <= 4 then
            local menu = armor:CreateButton(text({ icon = icon }, sub.name))
            add(menu, choice(sub.name, icon, CLASS_ARMOR, sub.id), "All " .. sub.name:lower(), onPick)
            for _, slot in ipairs(SLOTS) do
                local option = choice(sub.name .. ", " .. slot[1]:lower(), slot[2], CLASS_ARMOR, sub.id, slot)
                add(menu, option, slot[1], onPick)
            end
        else
            add(armor, choice(sub.name, icon, CLASS_ARMOR, sub.id), nil, onPick)
        end
    end
end
