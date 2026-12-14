local _, ns = ...
local Toolkit = ns.Toolkit

Toolkit.Define("Events", function(lib)
    local prefix = string.format("|cff4ec9ff%s:|r ", lib.title)

    function lib.Print(message)
        print(prefix .. message)
    end

    local listeners = {}

    function lib.On(event, callback)
        local list = listeners[event]
        if not list then
            list = {}
            listeners[event] = list
        end
        list[#list + 1] = callback
    end

    function lib.Fire(event, ...)
        local list = listeners[event]
        if not list then return end
        for i = 1, #list do
            local ok, err = pcall(list[i], ...)
            if not ok then geterrorhandler()(err) end
        end
    end

    local frame = CreateFrame("Frame")
    local handlers = {}

    function lib.RegisterEvent(event, handler)
        local list = handlers[event]
        if not list then
            list = {}
            handlers[event] = list
            pcall(frame.RegisterEvent, frame, event)
        end
        list[#list + 1] = handler
    end

    frame:SetScript("OnEvent", function(_, event, ...)
        local list = handlers[event]
        if not list then return end
        for i = 1, #list do
            local ok, err = pcall(list[i], ...)
            if not ok then geterrorhandler()(err) end
        end
    end)

    function lib.OnLoaded(fn)
        lib.RegisterEvent("ADDON_LOADED", function(name)
            if name == lib.name then fn() end
        end)
    end
end)
