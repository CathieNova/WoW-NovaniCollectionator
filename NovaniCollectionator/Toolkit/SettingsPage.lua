local _, ns = ...
local Toolkit = ns.Toolkit

Toolkit.Define("SettingsPage", function(lib)
    local T, Dropdown, UI, Anim, Config = lib.Theme, lib.Dropdown, lib.UI, lib.Anim, lib.Config

    local SettingsPage = {}

    local LABEL_WIDTH = 190
    local CONTROL_WIDTH = 210

    local FONT_OPTIONS = {}
    for _, size in ipairs({ 10, 11, 12, 13, 14, 15, 16, 18 }) do
        FONT_OPTIONS[#FONT_OPTIONS + 1] = { value = size, text = size .. " pt" .. (size == 12 and " (default)" or "") }
    end

    local function nearestSize()
        local current, best = Config.FontSize(), FONT_OPTIONS[1].value
        for _, option in ipairs(FONT_OPTIONS) do
            if math.abs(option.value - current) < math.abs(best - current) then best = option.value end
        end
        return best
    end

    local Page = {}
    Page.__index = Page

    function SettingsPage.NewPage(parent, width)
        return setmetatable({ parent = parent, width = width, y = -4, controls = {}, dropdowns = {} }, Page)
    end

    function Page:Change(restyle)
        if restyle then T.Apply() end
        lib.Fire("SETTINGS_CHANGED")
    end

    function Page:Section(text)
        local fs = T.FS(self.parent, "GameFontNormal")
        fs:SetPoint("TOPLEFT", self.parent, "TOPLEFT", 8, self.y)
        fs:SetText(text)
        local line = self.parent:CreateTexture(nil, "ARTWORK")
        line:SetPoint("TOPLEFT", fs, "BOTTOMLEFT", 0, -3)
        line:SetWidth(self.width - 12)
        line:SetHeight(1)
        T.Register(function()
            local accent = T.Palette().accent
            line:SetColorTexture(accent[1], accent[2], accent[3], 0.35)
        end)
        self.y = self.y - 28
        return self
    end

    function Page:Checkbox(text, tip, get, set)
        local check = CreateFrame("CheckButton", nil, self.parent, "UICheckButtonTemplate")
        check:SetSize(24, 24)
        check:SetPoint("TOPLEFT", self.parent, "TOPLEFT", 6, self.y + 2)
        check.text:SetFontObject(T.Font("GameFontHighlight"))
        check.text:SetText(text)
        check:SetScript("OnClick", function(button)
            set(button:GetChecked() and true or false)
            self:Change()
        end)
        T.Check(check)
        -- Label is clickable
        check:SetHitRectInsets(0, -math.ceil((check.text:GetStringWidth() or 0) + 6), 0, 0)
        if tip then UI.Tooltip(check, text, tip, "ANCHOR_TOPLEFT") end
        self.controls[#self.controls + 1] = function() check:SetChecked(get()) end
        self.y = self.y - 28
        return self
    end

    function Page:Dropdown(text, options, get, set, tip, restyle)
        local label = T.FS(self.parent, "GameFontHighlight")
        label:SetPoint("TOPLEFT", self.parent, "TOPLEFT", 12, self.y - 4)
        label:SetText(text)

        local control = Dropdown.New(self.parent, CONTROL_WIDTH, {
            options = function() return options end,
            getValue = get,
            setValue = function(value)
                set(value)
                self:Change(restyle)
            end,
        })
        control:SetPoint("TOPLEFT", self.parent, "TOPLEFT", LABEL_WIDTH, self.y)
        self.dropdowns[#self.dropdowns + 1] = control

        if tip then
            local hit = CreateFrame("Frame", nil, self.parent)
            hit:SetPoint("TOPLEFT", self.parent, "TOPLEFT", 8, self.y)
            hit:SetPoint("TOPRIGHT", control, "TOPLEFT", -4, 0)
            hit:SetHeight(24)
            hit:EnableMouse(true)
            UI.Tooltip(hit, text, tip, "ANCHOR_TOPLEFT")
        end
        self.y = self.y - 32
        return self
    end

    -- minimap: { get, set }
    function Page:Window(minimap)
        self:Section("Window")
        self:Dropdown("Font size", FONT_OPTIONS, nearestSize,
            function(value) Config.Set("fontSize", value) end, nil, true)
        self:Dropdown("Animation speed", Anim.Options,
            function() return Config.Get("animationSpeed", "slow") end,
            function(value) Config.Set("animationSpeed", value) end,
            "How fast windows and lists fade in.")
        return self:Checkbox("Show minimap button", nil, minimap.get, minimap.set)
    end

    function Page:Height()
        return 10 - self.y
    end

    function Page:Sync()
        for _, fn in ipairs(self.controls) do fn() end
        for _, control in ipairs(self.dropdowns) do control:Sync() end
    end

    return SettingsPage
end)
