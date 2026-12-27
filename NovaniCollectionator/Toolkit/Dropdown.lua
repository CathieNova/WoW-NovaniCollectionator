local _, ns = ...
local Toolkit = ns.Toolkit

Toolkit.Define("Dropdown", function(lib)
    local T, Skin, Anim = lib.Theme, lib.Skin, lib.Anim

    local Dropdown = {}
    local ROW_HEIGHT = 22
    local MAX_ROWS = 16
    local MAX_MENU_WIDTH = 380
    local menu, catcher, openOwner
    local renderMenu
    local rowPool = {}

    local function closeMenu()
        if menu then menu:Hide() end
        if catcher then catcher:Hide() end
        openOwner = nil
    end

    local function ensureMenu()
        if menu then return end
        catcher = CreateFrame("Button", nil, UIParent)
        catcher:SetAllPoints(UIParent)
        catcher:SetFrameStrata("FULLSCREEN")
        catcher:RegisterForClicks("AnyUp")
        catcher:SetScript("OnClick", closeMenu)
        catcher:Hide()

        local name = lib.name .. "Menu"
        menu = CreateFrame("Frame", name, UIParent, nil)
        menu:SetFrameStrata("TOOLTIP")
        menu:SetClampedToScreen(true)
        menu:EnableMouse(true)
        menu:Hide()
        Skin.Menu(menu)
        menu:SetScript("OnHide", function()
            if catcher then catcher:Hide() end
            openOwner = nil
        end)
        table.insert(UISpecialFrames, name)

        menu.track = CreateFrame("Button", nil, menu)
        menu.track:SetWidth(10)
        menu.track:SetPoint("TOPRIGHT", menu, "TOPRIGHT", -1, -4)
        menu.track:SetPoint("BOTTOMRIGHT", menu, "BOTTOMRIGHT", -1, 4)
        menu.track:SetFrameLevel(menu:GetFrameLevel() + 20)
        menu.track:Hide()
        menu.measure = T.FS(menu, "GameFontHighlightSmall")
        menu.measure:SetAlpha(0)
        menu.thumb = menu.track:CreateTexture(nil, "OVERLAY")
        menu.thumb:SetWidth(4)

        local function scrub()
            local entries = menu.entries
            if not entries then return end
            local trackHeight = menu.track:GetHeight()
            local thumbHeight = menu.thumb:GetHeight()
            local travel = trackHeight - thumbHeight
            local top = menu.track:GetTop()
            if travel <= 0 or not top then return end

            local _, cursorY = GetCursorPosition()
            local y = cursorY / menu.track:GetEffectiveScale()
            local fraction = math.max(0, math.min(1, (top - y - thumbHeight / 2) / travel))
            local offset = math.floor(fraction * (#entries - MAX_ROWS) + 0.5)
            if offset ~= menu.offset then
                menu.offset = offset
                renderMenu(menu.dropdown)
            end
        end
        menu.track:SetScript("OnMouseDown", function(self)
            scrub()
            self:SetScript("OnUpdate", scrub)
        end)
        menu.track:SetScript("OnMouseUp", function(self) self:SetScript("OnUpdate", nil) end)
        menu.track:SetScript("OnHide", function(self) self:SetScript("OnUpdate", nil) end)
        menu:EnableMouseWheel(true)
        menu:SetScript("OnMouseWheel", function(self, delta)
            if not (self.entries and self.dropdown) then return end
            self.offset = (self.offset or 0) - delta * 3
            renderMenu(self.dropdown)
        end)
    end

    local function getRow(index)
        local row = rowPool[index]
        if row then return row end

        row = CreateFrame("Button", nil, menu)
        row:SetHeight(ROW_HEIGHT)
        row.highlight = row:CreateTexture(nil, "BACKGROUND")
        row.highlight:SetAllPoints()
        row.highlight:SetColorTexture(1, 1, 1, 0.08)
        row.highlight:Hide()
        row.check = row:CreateTexture(nil, "OVERLAY")
        row.check:SetSize(14, 14)
        row.check:SetPoint("LEFT", row, "LEFT", 6, 0)
        row.check:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
        row.label = T.FS(row, "GameFontHighlightSmall")
        row.label:SetPoint("TOPLEFT", row, "TOPLEFT", 26, 0)
        row.label:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -8, 0)
        row.label:SetJustifyH("LEFT")
        row.label:SetJustifyV("MIDDLE")
        row.label:SetWordWrap(false)
        row:SetScript("OnEnter", function(self) self.highlight:Show() end)
        row:SetScript("OnLeave", function(self) self.highlight:Hide() end)
        rowPool[index] = row
        return row
    end

    local function textFor(opts, value)
        for _, option in ipairs(opts.options()) do
            if option.value == value then return option.text end
        end
    end

    function renderMenu(dropdown)
        local opts = dropdown.opts
        local entries = opts.options()

        menu.entries, menu.dropdown = entries, dropdown
        local visible = math.min(#entries, MAX_ROWS)
        menu.offset = math.max(0, math.min(menu.offset or 0, #entries - visible))

        local accent = T.Palette().accent
        for index = 1, visible do
            local entry = entries[menu.offset + index]
            local row = getRow(index)
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", menu, "TOPLEFT", 4, -4 - (index - 1) * ROW_HEIGHT)
            row:SetPoint("RIGHT", menu, "RIGHT", -4, 0)
            row.label:SetText(entry.text)

            local ticked
            if opts.toggle then ticked = opts.isChecked(entry.value) else ticked = opts.getValue() == entry.value end
            row.check:SetShown(ticked)
            row.check:SetVertexColor(accent[1], accent[2], accent[3])

            row:SetScript("OnClick", function()
                if opts.toggle then
                    opts.toggle(entry.value)
                    renderMenu(dropdown)
                    return
                end
                opts.setValue(entry.value)
                dropdown:Sync()
                closeMenu()
            end)
            row:Show()
        end
        for index = visible + 1, #rowPool do rowPool[index]:Hide() end
        if not menu.textWidth then
            local widest = 0
            for _, entry in ipairs(entries) do
                menu.measure:SetText(entry.text)
                widest = math.max(widest, menu.measure:GetStringWidth())
            end
            menu.textWidth = widest
        end
        local margins = 30 + 8 + (#entries > visible and 14 or 4) + 4
        local width = math.min(MAX_MENU_WIDTH,
            math.max(dropdown:GetWidth(), 110, menu.textWidth + margins))
        menu:SetSize(math.ceil(width), visible * ROW_HEIGHT + 8)

        local scrolls = #entries > visible
        menu.track:SetShown(scrolls)
        if scrolls then
            local track = visible * ROW_HEIGHT
            local height = math.max(14, track * visible / #entries)
            menu.thumb:SetHeight(height)
            menu.thumb:ClearAllPoints()
            menu.thumb:SetPoint("TOP", menu.track, "TOP", 0, -(track - height) * menu.offset / (#entries - visible))
            menu.thumb:SetColorTexture(accent[1], accent[2], accent[3], 0.8)
        end
        for index = 1, visible do rowPool[index]:SetPoint("RIGHT", menu, "RIGHT", scrolls and -14 or -4, 0) end
    end

    local function openMenu(dropdown)
        ensureMenu()
        if openOwner == dropdown then
            closeMenu()
            return
        end
        openOwner = dropdown
        menu.offset = 0
        menu.textWidth = nil
        menu:SetScale(dropdown:GetEffectiveScale() / UIParent:GetEffectiveScale())
        menu:ClearAllPoints()
        menu:SetPoint("TOPLEFT", dropdown, "BOTTOMLEFT", 0, -2)
        renderMenu(dropdown)
        catcher:Show()
        menu:Show()

        menu:SetAlpha(0)
        Anim.Tween("menu" .. lib.name, 0.12, function(progress) menu:SetAlpha(progress) end)
    end

    function Dropdown.Close()
        closeMenu()
    end

    -- opts: options(), getValue(), setValue(value)
    local function gameDropdown(parent, width, opts)
        local dropdown = CreateFrame("DropdownButton", nil, parent, "WowStyle1FilterDropdownTemplate")
        dropdown.resizeToText = false
        dropdown:SetWidth(width)
        dropdown:SetupMenu(function(_, root)
            if opts.generate then return opts.generate(root) end
            root:SetScrollMode(ROW_HEIGHT * MAX_ROWS)
            if opts.title then root:CreateTitle(opts.title) end
            for _, option in ipairs(opts.options()) do
                if opts.toggle then
                    root:CreateCheckbox(option.text,
                        function() return opts.isChecked(option.value) end,
                        function() opts.toggle(option.value) end)
                else
                    root:CreateRadio(option.text,
                        function() return opts.getValue() == option.value end,
                        function()
                            opts.setValue(option.value)
                            dropdown:Sync()
                        end)
                end
            end
        end)
        function dropdown:Sync()
            self:SetText(opts.label and opts.label() or textFor(opts, opts.getValue()) or "")
            self:GenerateMenu()
        end
        dropdown:Sync()
        return dropdown
    end

    function Dropdown.New(parent, width, opts)
        if Skin.Native() then
            local native = gameDropdown(parent, width, opts)
            Skin.Dropdown(native)
            return native
        end
        local dropdown = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
        dropdown:SetSize(width, 24)
        dropdown.opts = opts

        Skin.Button(dropdown)

        dropdown.label = T.FS(dropdown, "GameFontHighlightSmall")
        dropdown.label:SetPoint("TOPLEFT", dropdown, "TOPLEFT", 8, 0)
        dropdown.label:SetPoint("BOTTOMRIGHT", dropdown, "BOTTOMRIGHT", -22, 0)
        dropdown.label:SetJustifyH("LEFT")
        dropdown.label:SetJustifyV("MIDDLE")
        dropdown.label:SetWordWrap(false)

        dropdown.arrow = dropdown:CreateTexture(nil, "OVERLAY")
        dropdown.arrow:SetSize(10, 10)
        dropdown.arrow:SetPoint("CENTER", dropdown, "RIGHT", -13, 0)
        dropdown.arrow:SetTexture("Interface\\ChatFrame\\ChatFrameExpandArrow")
        dropdown.arrow:SetRotation(-math.pi / 2)

        local tint = T.Palette().select or T.Palette().accent
        dropdown.arrow:SetVertexColor(tint[1], tint[2], tint[3])

        dropdown:SetScript("OnClick", function(self)
            if opts.generate then
                closeMenu()
                MenuUtil.CreateContextMenu(self, function(_, root) opts.generate(root) end)
            else
                openMenu(self)
            end
        end)
        function dropdown:Sync()
            local text = opts.label and opts.label() or textFor(opts, opts.getValue())
            self.label:SetText(text or "")
        end

        dropdown:Sync()
        return dropdown
    end

    return Dropdown
end)
