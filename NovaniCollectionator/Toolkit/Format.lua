local _, ns = ...
local Toolkit = ns.Toolkit

Toolkit.Define("Format", function()
    local Format = {}
    local floor = math.floor

    local GOLD = "|TInterface\\MoneyFrame\\UI-GoldIcon:0|t"
    local SILVER = "|TInterface\\MoneyFrame\\UI-SilverIcon:0|t"
    local COPPER = "|TInterface\\MoneyFrame\\UI-CopperIcon:0|t"

    local function group(value)
        local formatted = tostring(floor(value)):reverse():gsub("(%d%d%d)", "%1,"):reverse()
        return (formatted:gsub("^,", ""))
    end

    function Format.Money(copper)
        copper = floor((copper or 0) + 0.5)
        local gold = floor(copper / 10000)
        local silver = floor(copper % 10000 / 100)
        local rest = copper % 100
        if gold > 0 then
            return group(gold) .. GOLD .. (silver > 0 and (" " .. silver .. SILVER) or "")
        elseif silver > 0 then
            return silver .. SILVER .. (rest > 0 and (" " .. rest .. COPPER) or "")
        end
        return rest .. COPPER
    end

    function Format.Count(value)
        return group(value or 0)
    end

    function Format.Age(seconds)
        if not seconds then return "unknown" end
        if seconds < 90 then return "just now" end
        if seconds < 3600 then return string.format("%d minutes ago", floor(seconds / 60 + 0.5)) end
        if seconds < 86400 then
            local hours = floor(seconds / 3600 + 0.5)
            return string.format("%d hour%s ago", hours, hours == 1 and "" or "s")
        end
        local days = floor(seconds / 86400 + 0.5)
        return string.format("%d day%s ago", days, days == 1 and "" or "s")
    end

    function Format.Colored(text, r, g, b)
        return string.format("|cff%02x%02x%02x%s|r", floor(r * 255 + 0.5), floor(g * 255 + 0.5),
            floor(b * 255 + 0.5), text)
    end

    return Format
end)
