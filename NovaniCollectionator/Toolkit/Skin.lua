local addonName, ns = ...
local Toolkit = ns.Toolkit

local ellesmere
if EllesmereUI and EllesmereUI.RegisterSkin then
    EllesmereUI.RegisterSkin(addonName, function(S) ellesmere = S end)
end

Toolkit.Define("Skin", function(lib)
    local Skin = {}

    local WHITE = "Interface\\Buttons\\WHITE8X8"
    local pack, applied = {}, false

    local function elvui()
        local E = unpack(ElvUI)
        local media = E.media
        local S = E:GetModule("Skins")
        pack.name, pack.modern = "elvui", E.Modern
        pack.back = media.backdropfadecolor or media.backdropcolor
        pack.line = media.bordercolor
        pack.accent = media.rgbvaluecolor
        pack.font = media.normFont
        pack.tab = function(button) S:HandleTab(button) end
        pack.button = function(button) S:HandleButton(button) end
        pack.check = function(check) S:HandleCheckBox(check) end
        pack.edit = function(box) S:HandleEditBox(box) end
        pack.window = function(frame) S:HandleFrame(frame, true) end
        pack.close = function(button) S:HandleCloseButton(button) end
        pack.native = true
        pack.dropdown = function(dropdown) S:HandleDropDownBox(dropdown, dropdown:GetWidth()) end
        pack.scrollbar = function(bar) S:HandleTrimScrollBar(bar) end
        pack.panel = function(frame) frame:SetTemplate("Transparent") end
        pack.header = function(header, last)
            header:DisableDrawLayer("BACKGROUND")
            header:CreateBackdrop("Transparent")
            if header.backdrop then header.backdrop:SetPoint("BOTTOMRIGHT", last and 0 or -5, -2) end
        end
        pack.style = function(frame)
            local general = E.db and E.db.benikui and E.db.benikui.general
            if frame.BuiStyle and general and general.benikuiStyle then frame:BuiStyle() end
        end
    end

    local function ellesmereui()
        local S = ellesmere
        local r, g, b, a = S.GetPanelColor()
        pack.name = "ellesmere"
        pack.back = { r, g, b, a }
        pack.line = { 0, 0, 0 }
        pack.accent = { S.GetAccentColor() }
        pack.font = (S.GetFont())
        pack.tab = function(button) S.Tab(button) end
        pack.select = function(button, on) S.SetTabSelection(button, on) end
        pack.button = function(button) S.Button(button) end
        pack.check = function(check) S.Checkbox(check, { borderInset = 4 }) end
        pack.edit = function(box) S.EditBox(box) end
        pack.window = function(frame) S.Shell(frame) end
        pack.close = function(button) S.CloseButton(button) end
    end

    -- follow their AH skin setting
    local function elvuiOn()
        if not ElvUI then return false end
        local E = unpack(ElvUI)
        local skins = E.private and E.private.skins and E.private.skins.blizzard
        return not skins or (skins.enable ~= false and skins.auctionhouse ~= false)
    end

    local function ellesmereOn()
        if not ellesmere then return false end
        if EllesmereUI.BlizzWindowSkinsKilled and EllesmereUI.BlizzWindowSkinsKilled() then return false end
        return not EllesmereUIDB or EllesmereUIDB.reskinAuctionHouse ~= false
    end

    -- ElvUI isn't ready before login
    function Skin.Apply()
        if applied then return end
        applied = true
        local use = elvuiOn() and elvui or ellesmereOn() and ellesmereui
        if not use then return end
        local ok, err = pcall(use)
        if not ok then
            wipe(pack)
            geterrorhandler()(err)
        end
        lib.Theme.Reset()
    end

    function Skin.Pack()
        return pack.name, pack
    end

    function Skin.Native()
        return not pack.name or pack.native == true
    end

    local function run(name, ...)
        if not pack[name] then return end
        local ok, err = pcall(pack[name], ...)
        if not ok then geterrorhandler()(err) end
    end

    function Skin.Tab(button) run("tab", button) end
    function Skin.Select(button, on) run("select", button, on) end
    function Skin.Button(button) run("button", button) end
    function Skin.Check(check) run("check", check) end
    function Skin.Edit(box) run("edit", box) end
    function Skin.Dropdown(dropdown) run("dropdown", dropdown) end
    function Skin.ScrollBar(bar) run("scrollbar", bar) end
    function Skin.Header(header, last) run("header", header, last) end

    function Skin.Window(frame)
        if not pack.name then return end
        run("window", frame)
        run("style", frame)
        if frame.CloseButton then run("close", frame.CloseButton) end
    end

    local function flat(frame, alpha)
        local back, line = pack.back, pack.line
        local fill = frame:CreateTexture(nil, "BACKGROUND", nil, -6)
        fill:SetAllPoints()
        fill:SetTexture(WHITE)
        fill:SetVertexColor(back[1], back[2], back[3], alpha or back[4] or 0.8)
        for _, side in ipairs({ { "TOPLEFT", "TOPRIGHT" }, { "BOTTOMLEFT", "BOTTOMRIGHT" },
            { "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" } }) do
            local edge = frame:CreateTexture(nil, "BORDER")
            edge:SetPoint(side[1])
            edge:SetPoint(side[2])
            edge:SetColorTexture(line[1], line[2], line[3], 1)
            if side[1]:sub(1, 3) == side[2]:sub(1, 3) then edge:SetHeight(1) else edge:SetWidth(1) end
        end
    end

    function Skin.Panel(parent)
        if pack.name then
            local panel = CreateFrame("Frame", nil, parent)
            if pack.panel then run("panel", panel) else flat(panel) end
            return panel
        end
        return CreateFrame("Frame", nil, parent, "InsetFrameTemplate")
    end

    function Skin.Menu(frame)
        flat(frame, 1)
    end

    return Skin
end)
