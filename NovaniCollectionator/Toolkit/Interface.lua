local _, ns = ...
local Toolkit = ns.Toolkit

Toolkit.Define("UI", function()
    local UI = {}

    function UI.MakeDraggable(frame)
        local driver = CreateFrame("Frame")
        driver:Hide()
        local point, relativePoint, offsetX, offsetY, startX, startY

        driver:SetScript("OnUpdate", function(self)
            if not IsMouseButtonDown("LeftButton") then
                self:Hide()
                return
            end
            local x, y = GetCursorPosition()
            local scale = frame:GetEffectiveScale()
            frame:ClearAllPoints()
            frame:SetPoint(point, UIParent, relativePoint,
                offsetX + (x - startX) / scale, offsetY + (y - startY) / scale)
        end)

        local function press(_, button)
            if button ~= "LeftButton" then return end
            point, _, relativePoint, offsetX, offsetY = frame:GetPoint(1)
            startX, startY = GetCursorPosition()
            driver:Show()
        end
        frame:EnableMouse(true)
        frame:SetScript("OnMouseDown", press)

        local handle = CreateFrame("Frame", nil, frame)
        handle:SetPoint("TOPLEFT", 8, -4)
        handle:SetPoint("TOPRIGHT", -50, -4)
        handle:SetHeight(64)
        handle:EnableMouse(true)
        handle:SetScript("OnMouseDown", press)
    end

    function UI.Tooltip(widget, title, text, anchor)
        widget:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, anchor or "ANCHOR_TOP")
            GameTooltip:SetText(title, 1, 0.82, 0)
            if text then GameTooltip:AddLine(text, 1, 1, 1, true) end
            GameTooltip:Show()
        end)
        widget:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end

    function UI.QualityRGB(quality)
        local color = quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
        if color then return color.r, color.g, color.b end
        return 0.9, 0.9, 0.9
    end

    function UI.ShowItemTooltip(owner, itemId)
        GameTooltip:SetOwner(owner, "ANCHOR_LEFT")
        GameTooltip:SetHyperlink("item:" .. itemId)
        GameTooltip:Show()
    end

    function UI.ItemClick(itemId)
        local _, link = C_Item.GetItemInfo(itemId)
        if IsShiftKeyDown() then
            if link then ChatEdit_InsertLink(link) end
        elseif IsControlKeyDown() then
            DressUpItemLink(link or ("item:" .. itemId))
        end
    end

    function UI.CloseOnEscape(frame)
        local name = frame:GetName()
        if name then table.insert(UISpecialFrames, name) end
    end

    return UI
end)
