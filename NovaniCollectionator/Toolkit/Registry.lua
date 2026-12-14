local addonName, ns = ...

local Toolkit = {
    MEDIA = "Interface\\AddOns\\" .. addonName .. "\\Media\\",
}
ns.Toolkit = Toolkit

local builders, order = {}, {}

-- Load order matters
function Toolkit.Define(name, builder)
    builders[name] = builder
    order[#order + 1] = name
end

function Toolkit.New(name, options)
    local lib = { name = name, title = options.title, options = options }
    for _, key in ipairs(order) do
        lib[key] = builders[key](lib, options)
    end
    return lib
end
