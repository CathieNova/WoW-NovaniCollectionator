local addonName, ns = ...

local lib = ns.Toolkit.New(addonName, {
    title = "Novani Collectionator",
    savedVariable = "NovaniCollectionatorCharDB",
})
ns.lib = lib

ns.VERSION = C_AddOns.GetAddOnMetadata(addonName, "Version")

ns.CATEGORIES = {
    { value = "recipe", text = "Recipes" },
    { value = "pet", text = "Pets" },
    { value = "mount", text = "Mounts" },
    { value = "toy", text = "Toys" },
    { value = "transmog", text = "Transmog" },
}

ns.DEFAULTS = {
    category = "recipe",
    sort = { key = "price", descending = false },
    filters = {
        learnableOnly = false,
        usableOnly = false,
        collectableOnly = true,
    },
    maxPrice = {}, -- copper, per tab
    minimap = { angle = 215 },
    settings = lib.Config.Merge({
        openOnAuctionHouse = false,
        autoScan = true,
        printPurchases = true,
        priceLimit = 10, -- percent, -1 is off
        showMinimap = false,
    }),
}
