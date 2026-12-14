local _, ns = ...
local Toolkit = ns.Toolkit

Toolkit.Define("Config", function(lib)
    local Config = {}
    local EMPTY = {}

    Config.Defaults = {
        fontSize = 12,
        animationSpeed = "slow",
        showMinimap = true,
    }

    function Config.Merge(own)
        local merged = {}
        for key, value in pairs(Config.Defaults) do merged[key] = value end
        for key, value in pairs(own) do merged[key] = value end
        return merged
    end

    local function settings()
        return lib.db and lib.db.settings or EMPTY
    end

    function Config.Get(key, fallback)
        local value = settings()[key]
        if value == nil then return fallback end
        return value
    end

    function Config.Set(key, value)
        local saved = settings()
        if saved ~= EMPTY then saved[key] = value end
    end

    function Config.FontSize()
        return math.max(9, math.min(tonumber(Config.Get("fontSize")) or Config.Defaults.fontSize, 20))
    end

    return Config
end)
