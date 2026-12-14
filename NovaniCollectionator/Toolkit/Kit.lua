local _, ns = ...
local Toolkit = ns.Toolkit

Toolkit.Define("Kit", function(lib)
    local T, Skin, UI = lib.Theme, lib.Skin, lib.UI

    local Kit = {}

    function Kit.Panel(parent)
        local panel = CreateFrame("Frame", nil, parent)
        local C = Skin.C
        Skin.Fill(panel, C.sunken, 0.72, "BACKGROUND", -6)
        Skin.Edge(panel, C.bronzeD, 1, "BACKGROUND", -5)
        return panel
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
        for _, option in ipairs(options) do
            local button = CreateFrame("Button", nil, bar, "UIPanelButtonTemplate")
            T.Button(button)
            button.value = option.value
            button:SetText(option.text)
            local width = math.max(58, math.floor((button.GetTextWidth and button:GetTextWidth() or 40) + 28))
            button:SetSize(width, 24)
            button.width = width
            button:SetPoint("LEFT", bar, "LEFT", x, 0)
            x = x + width + 3
            button.line = button:CreateTexture(nil, "OVERLAY")
            button.line:SetHeight(2)
            button.line:SetPoint("BOTTOMLEFT", 3, 3)
            button.line:SetPoint("BOTTOMRIGHT", -3, 3)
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
                button.line:SetShown(active)
                button.line:SetColorTexture(p.select[1], p.select[2], p.select[3], 1)
                local fontString = button:GetFontString()
                if fontString then
                    local tint = active and p.select or p.text
                    fontString:SetTextColor(tint[1], tint[2], tint[3])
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
        -- After SetScript, which would drop the skin's hook
        T.Check(check)
        function check:Sync() self:SetChecked(get() and true or false) end
        return check
    end

    -- opts: hint, width
    function Kit.SearchBox(parent, opts, onChange)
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
        -- Also fires on resize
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
