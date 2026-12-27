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
        page:Checkbox("Auto-Scan", "Runs a quick scan of each tab as you open it.",
            function() return settings.autoScan end,
            function(value) settings.autoScan = value end)
        page:Checkbox("Print purchases", "Writes each item you buy and its price to chat.",
            function() return settings.printPurchases end,
            function(value) settings.printPurchases = value end)
        page:Dropdown("Price increase limit", {
            { value = -1, text = "Off" },
            { value = 0, text = "0%" },
            { value = 5, text = "5%" },
            { value = 10, text = "10%" },
            { value = 15, text = "15%" },
            { value = 20, text = "20%" },
            { value = 25, text = "25%" },
            { value = 50, text = "50%" },
            { value = 75, text = "75%" },
            { value = 100, text = "100%" },
        }, function() return settings.priceLimit or 10 end,
            function(value) settings.priceLimit = value end,
            "Skips an item when its price has risen by more than this.")
        page:Window({
            get = function() return settings.showMinimap end,
            set = function(value) settings.showMinimap = value end,
        })
    end,
})
