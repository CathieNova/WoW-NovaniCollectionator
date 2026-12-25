local _, ns = ...
local Toolkit = ns.Toolkit

Toolkit.Define("Kit", function(lib)
    local T, Skin, UI = lib.Theme, lib.Skin, lib.UI

    local Kit = {}

    function Kit.Panel(parent)
        return Skin.Panel(parent)
    end

    -- tip: { title, text }
    function Kit.Button(parent, width, text, onClick, tip)
        local button = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
        T.Button(button)
        button:SetSize(width, 24)
        button:SetText(text)
        if onClick then button:SetScript("OnClick", onClick) end
        if tip then UI.Tooltip(button, tip[1], tip[2]) end
        return button
    end

    -- options: { value, text }
    function Kit.Segmented(parent, options, get, set)
        local bar = CreateFrame("Frame", nil, parent)
        local buttons = {}
        local x = 0
        local plain = not lib.Skin.Pack()
        for _, option in ipairs(options) do
            local button = CreateFrame("Button", nil, bar, not plain and "UIPanelButtonTemplate" or nil)
            if plain then
                local art = button:CreateTexture(nil, "BACKGROUND")
                art:SetAtlas("auctionhouse-nav-button")
                art:SetPoint("TOPLEFT", -2, 0)
                art:SetPoint("BOTTOMRIGHT", 2, -12)
                local hover = button:CreateTexture(nil, "HIGHLIGHT")
                hover:SetAtlas("auctionhouse-nav-button-highlight")
                hover:SetAllPoints()
                button:SetNormalFontObject("GameFontNormalSmall")
                button:SetHighlightFontObject("GameFontHighlightSmall")
            else
                T.Button(button)
            end
            button.value = option.value
            button:SetText(option.text)
            local width = math.max(58, math.floor((button.GetTextWidth and button:GetTextWidth() or 40) + 28))
            button:SetSize(width, 24)
            button.width = width
            button:SetPoint("LEFT", bar, "LEFT", x, 0)
            x = x + width + 3
            button.lit = button:CreateTexture(nil, "ARTWORK")
            if plain then
                button.lit:SetAtlas("auctionhouse-nav-button-select")
                button.lit:SetBlendMode("ADD")
                button.lit:SetAllPoints()
            else
                button.lit:SetPoint("TOPLEFT", 2, -2)
                button.lit:SetPoint("BOTTOMRIGHT", -2, 2)
            end
            button.lit:Hide()
            button:SetScript("OnClick", function()
                set(option.value)
                bar:Sync()
            end)
            buttons[#buttons + 1] = button
        end
        bar:SetSize(x - 3, 24)

        function bar:Sync()
            local p = T.Palette()
            local current = get()
            for _, button in ipairs(buttons) do
                local active = button.value == current
                button.lit:SetShown(active)
                if plain then
                    button:SetNormalFontObject(active and "GameFontHighlightSmall" or "GameFontNormalSmall")
                else
                    button.lit:SetColorTexture(p.select[1], p.select[2], p.select[3], 0.22)
                    local fontString = button:GetFontString()
                    if fontString then
                        local tint = active and p.select or p.text
                        fontString:SetTextColor(tint[1], tint[2], tint[3])
                    end
                end
            end
        end
        T.Register(function() bar:Sync() end)
        return bar
    end

    function Kit.Check(parent, text, get, set)
        local check = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
        check:SetSize(24, 24)
        check.text:SetFontObject(T.Font("GameFontHighlight"))
        check.text:SetText(text)
        check:SetScript("OnClick", function(self) set(self:GetChecked() and true or false) end)
        -- SetScript would drop the skin's hook
        T.Check(check)
        function check:Sync() self:SetChecked(get() and true or false) end
        return check
    end

    -- opts: hint, width
    local function gameSearchBox(parent, opts, onChange)
        local box = CreateFrame("EditBox", nil, parent, "SearchBoxTemplate")
        box:SetSize(opts.width, 24)
        box:SetAutoFocus(false)
        box:SetMaxLetters(60)
        if type(box.Instructions) == "table" then box.Instructions:SetText(opts.hint) end
        local pending, current = 0, ""
        box:HookScript("OnTextChanged", function(self)
            local text = self:GetText() or ""
            pending = pending + 1
            local ticket = pending
            C_Timer.After(0.15, function()
                if ticket ~= pending then return end
                local wanted = string.lower(text)
                if wanted == current then return end
                current = wanted
                onChange(wanted)
            end)
        end)
        return box
    end

    function Kit.SearchBox(parent, opts, onChange)
        if lib.Skin.Native() then
            local box = gameSearchBox(parent, opts, onChange)
            lib.Skin.Edit(box)
            return box
        end
        local box = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
        box:SetHeight(24)
        box:SetWidth(opts.width)
        box:SetFontObject(T.Font("GameFontHighlight"))
        box:SetAutoFocus(false)
        box:SetMaxLetters(60)
        T.Edit(box, 26)

        local hint = T.FS(box, "GameFontDisable")
        hint:SetPoint("LEFT", 8, 0)
        hint:SetText(opts.hint)

        local clear = CreateFrame("Button", nil, box)
        clear:SetSize(20, 20)
        clear:SetPoint("RIGHT", box, "RIGHT", -4, 0)
        local cross = T.FS(clear, "GameFontHighlight")
        cross:SetPoint("CENTER", 0, 1)
        cross:SetText("x")
        clear:SetScript("OnEnter", function()
            local accent = T.Palette().accent
            cross:SetTextColor(accent[1], accent[2], accent[3])
        end)
        clear:SetScript("OnLeave", function()
            local text = T.Palette().text
            cross:SetTextColor(text[1], text[2], text[3])
        end)
        clear:SetScript("OnClick", function()
            box:SetText("")
            box:ClearFocus()
        end)
        clear:Hide()

        local pending, current = 0, ""
        box:SetScript("OnEditFocusGained", function() hint:Hide() end)
        box:SetScript("OnEditFocusLost", function(self) hint:SetShown(self:GetText() == "") end)
        box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
        box:SetScript("OnTextChanged", function(self)
            local text = self:GetText() or ""
            hint:SetShown(text == "" and not self:HasFocus())
            clear:SetShown(text ~= "")
            pending = pending + 1
            local ticket = pending
            C_Timer.After(0.15, function()
                if ticket ~= pending then return end
                local wanted = string.lower(text)
                if wanted == current then return end
                current = wanted
                onChange(wanted)
            end)
        end)

        return box
    end

    return Kit
end)
