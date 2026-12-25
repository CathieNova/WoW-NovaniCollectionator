local _, ns = ...
local Toolkit = ns.Toolkit

Toolkit.Define("Theme", function(lib)
    local Skin, Config = lib.Skin, lib.Config

    local T = {}
    local registry = {}
    local palette
    local fonts = {}
    T.fonts = fonts

    local FONT_KEYS = { "text", "small", "large", "header", "headerSmall", "dim", "dimSmall", "dimLarge", "display" }
    for _, key in ipairs(FONT_KEYS) do
        fonts[key] = CreateFont(lib.name .. "Font_" .. key)
        fonts[key]:SetFont(STANDARD_TEXT_FONT, 12, "")
    end

    local FONT_FOR_TEMPLATE = {
        GameFontHighlight = "text", GameFontHighlightSmall = "small",
        GameFontNormal = "header", GameFontNormalSmall = "headerSmall", GameFontNormalLarge = "large",
        GameFontDisable = "dim", GameFontDisableSmall = "dimSmall", GameFontDisableLarge = "dimLarge",
    }

    function T.Font(template)
        return fonts[FONT_FOR_TEMPLATE[template] or template] or fonts.text
    end

    function T.FS(parent, template, layer)
        local fs = parent:CreateFontString(nil, layer or "OVERLAY")
        fs:SetFontObject(T.Font(template))
        return fs
    end

    local function buildPalette()
        local built = {
            accent = { 1, 0.82, 0, 1 },
            select = { 1, 0.82, 0, 1 },
            line = { 0.55, 0.50, 0.40, 1 },
            track = { 0.16, 0.16, 0.16, 1 },
            text = { 1, 1, 1, 1 },
            dim = { 0.65, 0.65, 0.65, 1 },
            font = STANDARD_TEXT_FONT,
        }
        local name, pack = Skin.Pack()
        if name then
            local r, g, b = pack.accent[1], pack.accent[2], pack.accent[3]
            built.select = { r, g, b, 1 }
            if name ~= "elvui" then built.accent = { r, g, b, 1 } end
            built.line = { pack.line[1], pack.line[2], pack.line[3], 1 }
            built.font = pack.font or built.font
        end
        return built
    end

    function T.Reset()
        palette = nil
        T.Apply()
    end

    function T.Palette()
        palette = palette or buildPalette()
        return palette
    end

    function T.Register(fn)
        registry[#registry + 1] = fn
        if palette then pcall(fn) end
    end

    function T.Apply()
        T.Palette()
        local size = Config.FontSize()
        local function setFont(object, fontSize, tint)
            if not object:SetFont(palette.font, fontSize, "") then
                object:SetFont(STANDARD_TEXT_FONT, fontSize, "") end
            object:SetTextColor(tint[1], tint[2], tint[3])
        end
        setFont(fonts.text, size, palette.text)
        setFont(fonts.small, size - 1, palette.text)
        setFont(fonts.large, size + 3, palette.text)
        setFont(fonts.header, size, palette.accent)
        setFont(fonts.headerSmall, size - 1, palette.accent)
        setFont(fonts.dim, size, palette.dim)
        setFont(fonts.dimSmall, size - 1, palette.dim)
        setFont(fonts.dimLarge, size + 3, palette.dim)
        setFont(fonts.display, size + 6, palette.accent)
        for _, fn in ipairs(registry) do pcall(fn) end
    end

    function T.Window(frame)
        Skin.Window(frame)
        if frame.TitleText then frame.TitleText:SetFontObject(fonts.header) end
    end

    function T.Button(button)
        Skin.Button(button)
        if button.SetNormalFontObject then
            button:SetNormalFontObject(fonts.header)
            button:SetHighlightFontObject(fonts.text)
            button:SetDisabledFontObject(fonts.dim)
        end
    end

    function T.Check(check)
        Skin.Check(check)
    end

    function T.Edit(editBox, rightPad)
        Skin.Edit(editBox)
        T.Register(function()
            editBox:SetFontObject(fonts.text)
            editBox:SetTextInsets(2, rightPad or 2, 0, 0)
        end)
    end

    return T
end)
