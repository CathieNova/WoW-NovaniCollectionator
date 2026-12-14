local addonName, ns = ...
local lib = ns.lib

local function open()
    if not ns.AuctionTab.Select() then
        lib.Print("Open the Auction House to use the Collections tab.")
    end
end

local function click(mouseButton)
    if mouseButton == "RightButton" then
        ns.Settings.Toggle()
    else
        open()
    end
end

lib.OnLoaded(function()
    lib.Database.Init(ns.DEFAULTS)
    ns.Character.Init()

    local hints = { { "Left-click", "Show the Collections tab" }, { "Right-click", "Settings" } }
    lib.Minimap.New({
        icon = ns.Toolkit.MEDIA .. "emblem",
        hints = hints,
        onClick = click,
        getAngle = function() return lib.db.minimap.angle end,
        setAngle = function(angle) lib.db.minimap.angle = angle end,
        isShown = function() return lib.db.settings.showMinimap end,
    })
    lib.Minimap.Compartment(addonName, { hints = hints, onClick = click })

    lib.Commands.New({
        slash = { "/ncol", "/collectionator" },
        default = open,
        defaultDescription = "Show the Collections tab",
        commands = {
            { name = "settings", description = "Open the settings", run = function() ns.Settings.Toggle() end },
        },
    })
end)
