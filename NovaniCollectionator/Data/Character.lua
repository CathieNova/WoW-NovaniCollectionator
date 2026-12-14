local _, ns = ...
local lib = ns.lib

local Character = { skills = {}, recipeNames = {} }
ns.Character = Character

function Character.Init()
    if type(NovaniCollectionatorCharDB) ~= "table" then NovaniCollectionatorCharDB = {} end
    local saved = NovaniCollectionatorCharDB
    saved.recipes = saved.recipes or {}
    saved.scanned = saved.scanned or {}
    Character.saved = saved
    for _, name in pairs(saved.recipes) do
        if type(name) == "string" then Character.recipeNames[name] = true end
    end
end

local function remember(spell, name)
    Character.saved.recipes[spell] = name or true
    if name then Character.recipeNames[name] = true end
end

function Character.RefreshSkills()
    local skills = {}
    if GetProfessions and GetProfessionInfo then
        -- GetProfessions can return gaps
        local slots = { GetProfessions() }
        for slot = 1, 6 do
            if slots[slot] then
                local name, _, rank, maxRank, _, _, skillLine = GetProfessionInfo(slots[slot])
                if skillLine then skills[skillLine] = { name = name, rank = rank or 0, max = maxRank or 0 } end
            end
        end
    end
    local ranked, replaced = false, false
    for line, skill in pairs(skills) do
        local old = Character.skills[line]
        if not old then
            replaced = true
        elseif old.rank ~= skill.rank or old.max ~= skill.max then
            ranked = true
        end
    end
    for line in pairs(Character.skills) do
        if not skills[line] then replaced = true end
    end
    Character.skills = skills
    return ranked, replaced
end

function Character.Skill(profession)
    local skill = Character.skills[profession]
    return skill and skill.rank
end

function Character.SkillCap(profession)
    local skill = Character.skills[profession]
    return skill and skill.max
end

function Character.KnowsRecipeNamed(name)
    return Character.recipeNames[name] == true
end

function Character.HasRecipe(spell)
    if Character.saved and Character.saved.recipes[spell] then return true end
    return IsPlayerSpell ~= nil and IsPlayerSpell(spell) == true
end

local function openProfession()
    local api = C_TradeSkillUI
    if not api then return end
    if api.IsNPCCrafting and api.IsNPCCrafting() then return end
    local info = api.GetBaseProfessionInfo and api.GetBaseProfessionInfo()
    return info and info.professionID
end

local READ_BUDGET_MS = 2
local reading = false
local readThisWindow = {}

function Character.ReadRecipes()
    local api = C_TradeSkillUI
    if reading or not (Character.saved and api and api.GetAllRecipeIDs and api.GetRecipeInfo) then return end
    if api.IsTradeSkillReady and not api.IsTradeSkillReady() then return end
    -- Linked and guild windows list someone else's recipes
    if api.IsTradeSkillLinked and api.IsTradeSkillLinked() then return end
    if api.IsTradeSkillGuild and api.IsTradeSkillGuild() then return end

    local profession = openProfession()
    if profession and readThisWindow[profession] then return end
    local ids = api.GetAllRecipeIDs() or {}
    if #ids == 0 then return end
    reading = true

    local known = Character.saved.recipes
    local index, added = 1, false
    local function step()
        local deadline = debugprofilestop() + READ_BUDGET_MS
        while index <= #ids do
            local spell = ids[index]
            index = index + 1
            if type(known[spell]) ~= "string" then
                local info = api.GetRecipeInfo(spell)
                if info and info.learned then
                    remember(spell, info.name)
                    added = true
                end
                if debugprofilestop() >= deadline then break end
            end
        end
        if index <= #ids then
            C_Timer.After(0, step)
            return
        end
        reading = false
        if profession then
            readThisWindow[profession] = true
            Character.saved.scanned[profession] = true
        end
        if added then lib.Fire("KNOWLEDGE_CHANGED", "recipe") end
    end
    step()
end

local queued = false
local function queueRead()
    if queued then return end
    queued = true
    C_Timer.After(0.3, function()
        queued = false
        Character.ReadRecipes()
    end)
end

lib.RegisterEvent("TRADE_SKILL_SHOW", queueRead)
lib.RegisterEvent("TRADE_SKILL_LIST_UPDATE", queueRead)
lib.RegisterEvent("TRADE_SKILL_CLOSE", function() wipe(readThisWindow) end)
lib.RegisterEvent("NEW_RECIPE_LEARNED", function(spell)
    if Character.saved and spell then
        remember(spell, C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(spell))
        lib.Fire("KNOWLEDGE_CHANGED", "recipe")
    end
end)
lib.RegisterEvent("SKILL_LINES_CHANGED", function()
    local ranked, replaced = Character.RefreshSkills()
    if replaced then
        lib.Fire("PROFESSIONS_CHANGED")
    elseif ranked then
        lib.Fire("KNOWLEDGE_CHANGED", "recipe")
    end
end)
