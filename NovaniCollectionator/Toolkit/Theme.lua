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
        local C = Skin.C
        local built = {
            bg = { C.ink[1], C.ink[2], C.ink[3], 0.97 },
            panel = { C.panel[1], C.panel[2], C.panel[3], 0.82 },
            border = { C.bronzeD[1], C.bronzeD[2], C.bronzeD[3], 1 },
            control = { C.panel2[1], C.panel2[2], C.panel2[3], 0.96 },
            accent = { C.gold[1], C.gold[2], C.gold[3], 1 },
            select = { C.teal[1], C.teal[2], C.teal[3], 1 },
            bronze = { C.bronze[1], C.bronze[2], C.bronze[3], 1 },
            text = { C.text[1], C.text[2], C.text[3], 1 },
            dim = { C.text3[1], C.text3[2], C.text3[3], 1 },
            font = "Fonts\\FRIZQT__.TTF",
            titleFont = "Fonts\\MORPHEUS.TTF",
        }
        return built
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
        local function setFont(object, fontSize, tint, path)
            if not object:SetFont(path or palette.font, fontSize, "") then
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
        setFont(fonts.display, size + 9, palette.accent, palette.titleFont)
        for _, fn in ipairs(registry) do pcall(fn) end
    end

    function T.MakeBox(frame, level)
        level = level or -7
        local box = { edges = {} }
        box.bg = frame:CreateTexture(nil, "BACKGROUND", nil, level)
        box.bg:SetAllPoints()

        local function edge(point1, point2, width, height)
            local texture = frame:CreateTexture(nil, "BORDER", nil, level + 1)
            texture:SetPoint(point1)
            texture:SetPoint(point2)
            if width then texture:SetWidth(width) end
            if height then texture:SetHeight(height) end
            box.edges[#box.edges + 1] = texture
        end
        edge("TOPLEFT", "TOPRIGHT", nil, 1)
        edge("BOTTOMLEFT", "BOTTOMRIGHT", nil, 1)
        edge("TOPLEFT", "BOTTOMLEFT", 1, nil)
        edge("TOPRIGHT", "BOTTOMRIGHT", 1, nil)

        -- One physical pixel, otherwise borders vanish at some scales
        function box.snap()
            local _, height = GetPhysicalScreenSize()
            local scale = frame:GetEffectiveScale()
            if not (height and height > 0 and scale and scale > 0) then return end
            local pixel = (768 / height) / scale
            box.edges[1]:SetHeight(pixel)
            box.edges[2]:SetHeight(pixel)
            box.edges[3]:SetWidth(pixel)
            box.edges[4]:SetWidth(pixel)
        end

        function box.set(bg, border)
            box.bg:SetColorTexture(bg[1], bg[2], bg[3], bg[4] or 1)
            for _, texture in ipairs(box.edges) do
                texture:SetColorTexture(border[1], border[2], border[3], border[4] or 1) end
        end
        return box
    end

    local function hideTextures(frame)
        for _, region in ipairs({ frame:GetRegions() }) do
            if region.GetObjectType and region:GetObjectType() == "Texture" then region:Hide() end
        end
    end

    local function clearStates(button, getters)
        for _, getter in ipairs(getters) do
            local texture = button[getter] and button[getter](button)
            if texture then texture:SetAlpha(0) end
        end
    end

    local BUTTON_STATES = { "GetNormalTexture", "GetPushedTexture", "GetDisabledTexture", "GetHighlightTexture" }
    local CHECK_STATES = {
        "GetNormalTexture", "GetPushedTexture", "GetHighlightTexture", "GetCheckedTexture", "GetDisabledCheckedTexture",
    }

    function T.Window(frame)
        hideTextures(frame)
        for _, key in ipairs({ "NineSlice", "Inset", "TitleBg", "TopTileStreaks" }) do
            if frame[key] then frame[key]:Hide() end
        end
        Skin.Window(frame)
        if frame.TitleText then frame.TitleText:SetFontObject(fonts.header) end

        local close = frame.CloseButton or (frame.GetName and frame:GetName() and _G[frame:GetName() .. "CloseButton"])
        if close then
            close:ClearAllPoints()
            close:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -12, -14)
        end
    end

    function T.Button(button)
        hideTextures(button)
        clearStates(button, BUTTON_STATES)
        Skin.Control(button)
        if button.SetNormalFontObject then
            button:SetNormalFontObject(fonts.header)
            button:SetHighlightFontObject(fonts.text)
            button:SetDisabledFontObject(fonts.dim)
        end
    end

    function T.Check(check)
        hideTextures(check)
        clearStates(check, CHECK_STATES)

        local square = CreateFrame("Frame", nil, check)
        square:SetSize(16, 16)
        square:SetPoint("LEFT", check, "LEFT", 4, 0)
        square:EnableMouse(false)
        local box = T.MakeBox(square, -6)
        local p = T.Palette()
        box.set(p.control, p.border)
        local fill = square:CreateTexture(nil, "ARTWORK")
        fill:SetPoint("TOPLEFT", 3, -3)
        fill:SetPoint("BOTTOMRIGHT", -3, 3)
        fill:SetColorTexture(p.accent[1], p.accent[2], p.accent[3], 1)

        local function syncMark()
            fill:SetShown(check:GetChecked() and true or false)
        end
        syncMark()
        hooksecurefunc(check, "SetChecked", syncMark)
        check:HookScript("OnClick", syncMark)
    end

    function T.Edit(editBox, rightPad)
        hideTextures(editBox)
        local holder = CreateFrame("Frame", nil, editBox)
        holder:SetPoint("TOPLEFT", editBox, "TOPLEFT", -4, 2)
        holder:SetPoint("BOTTOMRIGHT", editBox, "BOTTOMRIGHT", 2, -2)
        holder:EnableMouse(false)
        holder:SetFrameLevel(math.max(0, editBox:GetFrameLevel() - 1))
        Skin.Fill(holder, Skin.C.sunken, 0.95, "BACKGROUND", -6)
        Skin.Edge(holder, Skin.C.bronzeD, 1, "BACKGROUND", -5)
        T.Register(function()
            editBox:SetFontObject(fonts.text)
            editBox:SetTextInsets(6, rightPad or 6, 0, 0)
        end)
    end

    return T
end)
