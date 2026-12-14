local _, ns = ...
local Toolkit = ns.Toolkit

Toolkit.Define("SettingsPanel", function(lib)
    local T, Skin, UI, Anim, SettingsPage = lib.Theme, lib.Skin, lib.UI, lib.Anim, lib.SettingsPage

    local SettingsPanel = {}

    local WIDTH, HEADER = 480, 80

    -- def: icon, subtitle, build(page)
    function SettingsPanel.New(def)
        local panel = {}
        local window, page

        local function create()
            window = CreateFrame("Frame", lib.name .. "SettingsFrame", UIParent, "BasicFrameTemplateWithInset")
            T.Window(window)
            window:SetSize(WIDTH, 420)
            window:SetPoint("CENTER", 0, 20)
            window:SetFrameStrata("DIALOG")
            window:SetToplevel(true)
            window:SetClampedToScreen(true)
            window:SetMovable(true)
            window:EnableMouse(true)
            window:Hide()
            window.TitleText:SetText("")
            window.TitleText:Hide()
            UI.CloseOnEscape(window)
            UI.MakeDraggable(window)

            local chrome = CreateFrame("Frame", nil, window)
            chrome:SetPoint("TOPLEFT", window, "TOPLEFT", 8, -8)
            chrome:SetPoint("TOPRIGHT", window, "TOPRIGHT", -8, -8)
            chrome:SetHeight(52)
            local shade = chrome:CreateTexture(nil, "BACKGROUND")
            shade:SetAllPoints()
            shade:SetColorTexture(0, 0, 0, 0.32)
            local logo = Skin.Icon(chrome, 36, def.icon)
            logo:SetPoint("LEFT", 8, 0)
            local title = chrome:CreateFontString(nil, "OVERLAY")
            title:SetFontObject(T.fonts.display)
            title:SetPoint("TOPLEFT", logo, "TOPRIGHT", 10, 0)
            title:SetText("Settings")
            T.Register(function()
                local accent = T.Palette().accent
                title:SetTextColor(accent[1], accent[2], accent[3])
            end)
            local subtitle = T.FS(chrome, "GameFontDisableSmall")
            subtitle:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 1, -2)
            subtitle:SetText(def.subtitle)

            local content = CreateFrame("Frame", nil, window)
            content:SetPoint("TOPLEFT", window, "TOPLEFT", 20, -HEADER)
            content:SetPoint("BOTTOMRIGHT", window, "BOTTOMRIGHT", -20, 16)
            page = SettingsPage.NewPage(content, WIDTH - 40)
            def.build(page)
            window:SetHeight(HEADER + page:Height() + 24)

            window:SetScript("OnShow", function()
                page:Sync()
                Anim.Reveal(window, "settingsWindow" .. lib.name)
            end)
            T.Apply()
        end

        function panel.Toggle()
            if not window then create() end
            window:SetShown(not window:IsShown())
        end

        return panel
    end

    return SettingsPanel
end)
