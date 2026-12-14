local _, ns = ...
local Toolkit = ns.Toolkit

Toolkit.Define("Commands", function(lib)
    local Commands = {}

    -- def: slash = { "/myaddon" }, default(), defaultDescription, commands = { { name, description, run } }
    function Commands.New(def)
        local key = lib.name:upper()

        local function help()
            local main = def.slash[1]
            lib.Print("Commands:")
            lib.Print(main .. " - " .. def.defaultDescription)
            for _, entry in ipairs(def.commands) do
                lib.Print(main .. " " .. entry.name .. " - " .. entry.description)
            end
        end

        for index, word in ipairs(def.slash) do
            _G["SLASH_" .. key .. index] = word
        end
        SlashCmdList[key] = function(input)
            local command = (input or ""):match("^%s*(%S*)"):lower()
            if command == "" then
                def.default()
                return
            end
            for _, entry in ipairs(def.commands) do
                if entry.name == command then
                    entry.run()
                    return
                end
            end
            help()
        end
    end

    return Commands
end)
