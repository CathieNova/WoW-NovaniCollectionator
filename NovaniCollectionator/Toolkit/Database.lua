local _, ns = ...
local Toolkit = ns.Toolkit

Toolkit.Define("Database", function(lib, options)
    local Database = {}

    local function fillDefaults(target, defaults)
        for key, value in pairs(defaults) do
            if target[key] == nil then
                target[key] = type(value) == "table" and CopyTable(value) or value
            elseif type(value) == "table" and type(target[key]) == "table" then
                fillDefaults(target[key], value)
            end
        end
    end

    function Database.Init(defaults)
        local db = _G[options.savedVariable]
        if type(db) ~= "table" then
            db = {}
            _G[options.savedVariable] = db
        end
        fillDefaults(db, defaults)
        lib.db = db
        lib.Theme.Apply()
    end

    return Database
end)
