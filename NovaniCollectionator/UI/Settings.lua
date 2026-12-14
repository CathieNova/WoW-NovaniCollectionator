local _, ns = ...
local lib = ns.lib

ns.Settings = lib.SettingsPanel.New({
    icon = ns.Toolkit.MEDIA .. "emblem",
    subtitle = "Version " .. ns.VERSION,
    build = function(page)
        local settings = lib.db.settings
        page:Section("Auction House")
        page:Checkbox("Open on this tab", "Selects the Collections tab when the Auction House opens.",
            function() return settings.openOnAuctionHouse end,
            function(value) settings.openOnAuctionHouse = value end)
        page:Checkbox("Auto-Scan", "Scans the Auction House when you open the Collections tab.",
            function() return settings.autoScan end,
            function(value) settings.autoScan = value end)
        page:Checkbox("Print purchases", "Writes each item you buy and its price to chat.",
            function() return settings.printPurchases end,
            function(value) settings.printPurchases = value end)
        page:Window({
            get = function() return settings.showMinimap end,
            set = function(value) settings.showMinimap = value end,
        })
    end,
})
