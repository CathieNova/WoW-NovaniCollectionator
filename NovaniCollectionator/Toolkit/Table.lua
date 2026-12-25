local _, ns = ...
local Toolkit = ns.Toolkit

Toolkit.Define("Table", function(lib)
    local T, Anim, Kit = lib.Theme, lib.Anim, lib.Kit

    local PAD = 8
    local HEADER_HEIGHT = 26
    local BAR_ROOM = 16
    local DEFAULT_MIN = 90

    local rowCount = 0

    -- def: rowHeight, columns, cell(), fill(), sort = { get, set }, empty(), zebra, onClick
    -- column: key, label, flex, width, minWidth, align, sortable, descFirst, hideBelow, tooltip
    function Kit.Table(parent, def)
        local native = lib.Skin.Native()
        local GAP = native and 14 or 6
        local rowHeight = def.rowHeight or 32
        local columns = def.columns
        local data = {}
        local rows = {}
        local self = {}

        local frame = CreateFrame("Frame", nil, parent)
        self.frame = frame

        local header = CreateFrame("Frame", nil, frame)
        header:SetPoint("TOPLEFT", frame, "TOPLEFT")
        header:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 0, 0)
        header:SetHeight(HEADER_HEIGHT)
        header.bg = header:CreateTexture(nil, "BACKGROUND")
        header.bg:SetAllPoints()
        header.line = header:CreateTexture(nil, "BORDER")
        header.line:SetPoint("BOTTOMLEFT")
        header.line:SetPoint("BOTTOMRIGHT")
        header.line:SetHeight(1)

        local scroller = Kit.Scroller(frame, function() self:Fill() end)
        scroller.frame:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 0, -2)
        scroller.frame:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, 0)
        self.scroller = scroller
        self.header = header

        scroller.onBar = function(shown)
            local room = shown and BAR_ROOM or 0
            header:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -room, 0)
            scroller.frame:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -room, 0)
            self:Relayout()
        end

        local empty = T.FS(frame, "GameFontDisable")
        empty:SetPoint("CENTER", scroller.frame, "CENTER", 0, 0)
        empty:SetWidth(360)
        empty:SetJustifyH("CENTER")
        empty:Hide()

        for _, column in ipairs(columns) do
            local button = CreateFrame("Button", nil, header, native and "ColumnDisplayButtonShortTemplate" or nil)
            button:SetHeight(native and 19 or HEADER_HEIGHT)
            if native then lib.Skin.Header(button, column == columns[#columns]) end
            button.label = T.FS(button, "GameFontNormalSmall")
            button.label:SetText(column.label or "")
            button.label:SetWordWrap(false)
            button.arrow = button:CreateTexture(nil, "OVERLAY")
            button.arrow:SetSize(9, 9)
            if native then
                button.arrow:SetAtlas("auctionhouse-ui-sortarrow", true)
            else
                button.arrow:SetTexture("Interface\\ChatFrame\\ChatFrameExpandArrow")
            end
            button.arrow:Hide()
            if column.sortable and def.sort then
                button:SetScript("OnClick", function()
                    local key, descending = def.sort.get()
                    if key == column.key then
                        def.sort.set(key, not descending)
                    else
                        def.sort.set(column.key, column.descFirst ~= false)
                    end
                    self:Refresh()
                end)
            end
            column.button = button
        end

        local function minimum(column)
            return column.width or column.minWidth or DEFAULT_MIN
        end

        local function layout(width)
            local visible = {}
            for _, column in ipairs(columns) do
                column.shown = true
                visible[#visible + 1] = column
            end

            local function needed()
                local total = PAD * 2 + GAP * math.max(0, #visible - 1)
                for _, column in ipairs(visible) do total = total + minimum(column) end
                return total
            end
            while needed() > width do
                local drop
                for index, column in ipairs(visible) do
                    if column.hideBelow and (not drop or column.hideBelow >= visible[drop].hideBelow) then
                        drop = index end
                end
                if not drop then break end
                visible[drop].shown = false
                table.remove(visible, drop)
            end

            local free = width - PAD * 2 - GAP * math.max(0, #visible - 1)
            local flexible = {}
            for _, column in ipairs(visible) do
                if column.width then
                    column.w = column.width
                    free = free - column.width
                else
                    flexible[#flexible + 1] = column
                end
            end
            local settled = true
            repeat
                settled = true
                local weight = 0
                for _, column in ipairs(flexible) do weight = weight + (column.flex or 1) end
                for index = #flexible, 1, -1 do
                    local column = flexible[index]
                    local share = weight > 0 and free * (column.flex or 1) / weight or 0
                    if share < minimum(column) then
                        column.w = minimum(column)
                        free = free - column.w
                        table.remove(flexible, index)
                        settled = false
                        break
                    end
                end
                if settled then
                    for _, column in ipairs(flexible) do column.w = free * (column.flex or 1) / weight end
                end
            until settled or #flexible == 0

            local x = PAD
            for _, column in ipairs(visible) do
                column.x = x
                x = x + column.w + GAP
            end
        end

        local function styleHeader()
            local palette = T.Palette()
            local sortKey, descending
            if def.sort then sortKey, descending = def.sort.get() end
            header.bg:SetShown(not native)
            header.line:SetShown(not native)
            header.bg:SetColorTexture(0, 0, 0, 0.28)
            header.line:SetColorTexture(palette.line[1], palette.line[2], palette.line[3], 0.6)
            local first, last
            for _, column in ipairs(columns) do
                if column.shown then first, last = first or column, column end
            end
            for _, column in ipairs(columns) do
                local button = column.button
                button:SetShown(column.shown)
                if column.shown then
                    local active = sortKey == column.key
                    button:ClearAllPoints()
                    local left, right = column.x, column.x + column.w
                    if native then
                        left = column == first and 0 or column.x - GAP / 2
                        right = column == last and header:GetWidth() or right + GAP / 2
                    end
                    button:SetPoint("TOPLEFT", header, "TOPLEFT", left, native and -3 or 0)
                    button:SetWidth(math.max(1, right - left))
                    local tint = active and palette.select or palette.accent
                    if native then tint = lib.Skin.Pack() and palette.text or { 1, 0.82, 0 } end
                    button.label:SetTextColor(tint[1], tint[2], tint[3])
                    button.label:ClearAllPoints()
                    local align = column.align or "left"
                    local room = active and 14 or 0
                    if align == "right" then
                        button.label:SetPoint("RIGHT", button, "RIGHT", column.x + column.w - right - room, 0)
                    else
                        button.label:SetPoint("LEFT", button, "LEFT", column.x - left, 0)
                    end
                    button.arrow:SetShown(active)
                    if active then
                        button.arrow:SetVertexColor(tint[1], tint[2], tint[3])
                        if native then
                            if not lib.Skin.Pack() then button.arrow:SetVertexColor(1, 1, 1) else button.arrow:SetVertexColor(1, 0.82, 0) end
                            button.arrow:SetRotation(descending and 0 or math.pi)
                        else
                            button.arrow:SetRotation(descending and -math.pi / 2 or math.pi / 2)
                        end
                        button.arrow:ClearAllPoints()
                        button.arrow:SetPoint("LEFT", button.label, "RIGHT", 4, 0)
                    end
                end
            end
        end

        local function newRow()
            rowCount = rowCount + 1
            local id = rowCount
            local row = CreateFrame("Button", nil, scroller.content)
            row:SetHeight(rowHeight)
            row:RegisterForClicks("AnyUp")
            row.stripe = row:CreateTexture(nil, "BACKGROUND")
            row.stripe:SetAllPoints()
            row.hover = row:CreateTexture(nil, "BACKGROUND", nil, 1)
            row.hover:SetAllPoints()
            row.hover:SetAlpha(0)
            row.cells = {}

            for _, column in ipairs(columns) do
                local cell = T.FS(row, "GameFontHighlight")
                cell:SetWordWrap(false)
                cell:SetJustifyV("MIDDLE")
                row.cells[column.key] = cell
            end

            local function fade(target)
                local from = row.hover:GetAlpha() or 0
                Anim.Tween("tableRow" .. lib.name .. id, 0.12, function(progress)
                    row.hover:SetAlpha(Anim.Lerp(from, target, progress))
                end)
            end
            local function columnAt(me)
                local x = GetCursorPosition() / me:GetEffectiveScale() - (me:GetLeft() or 0)
                for _, column in ipairs(columns) do
                    if column.shown and x >= column.x and x <= column.x + column.w then return column end
                end
            end

            local function leaveCell(me)
                if me.hoverColumn and me.hoverColumn.tooltip then GameTooltip:Hide() end
                me.hoverColumn = nil
            end

            local function trackCell(me)
                local column = columnAt(me)
                if column == me.hoverColumn then return end
                leaveCell(me)
                me.hoverColumn = column
                if column and column.tooltip and me.entry then column.tooltip(me, me.entry) end
            end

            row:SetScript("OnEnter", function(me)
                fade(1)
                me:SetScript("OnUpdate", trackCell)
            end)
            row:SetScript("OnLeave", function(me)
                fade(0)
                me:SetScript("OnUpdate", nil)
                leaveCell(me)
            end)
            row:SetScript("OnClick", function(me, button)
                if me.entry then def.onClick(me, me.entry, button) end
            end)
            rows[#rows + 1] = row
            return row
        end

        local function styleRow(row, index)
            local select = T.Palette().select
            if native then
                row.hover:SetAtlas("auctionhouse-ui-row-highlight")
            else
                row.hover:SetColorTexture(select[1], select[2], select[3], 0.14)
            end
            if native and def.zebra and index % 2 == 0 then
                row.stripe:SetAtlas("auctionhouse-rowstripe-1")
            elseif def.zebra and index % 2 == 0 then
                row.stripe:SetColorTexture(1, 1, 1, 0.03)
            else
                row.stripe:SetColorTexture(0, 0, 0, 0)
            end
        end

        function self:Fill()
            local total = #data
            local viewHeight = scroller.frame:GetHeight() or 0
            if viewHeight <= 0 then return end
            local needed = math.ceil(viewHeight / rowHeight) + 2
            local first = math.floor((scroller.value or 0) / rowHeight) + 1
            for i = 1, needed do
                local index = first + i - 1
                local row = rows[i] or newRow()
                if index <= total then
                    local entry = data[index]
                    row.index, row.entry = index, entry
                    row.hoverColumn = nil
                    row:ClearAllPoints()
                    row:SetPoint("TOPLEFT", scroller.content, "TOPLEFT", 0, -(index - 1) * rowHeight)
                    row:SetPoint("RIGHT", scroller.content, "RIGHT", 0, 0)
                    styleRow(row, index)
                    for _, column in ipairs(columns) do
                        local cell = row.cells[column.key]
                        cell:SetShown(column.shown)
                        if column.shown then
                            cell:ClearAllPoints()
                            cell:SetPoint("LEFT", row, "LEFT", column.x, 0)
                            cell:SetWidth(column.w)
                            cell:SetJustifyH(column.align or "left")
                            if def.cell then
                                local text = def.cell(row, column, entry)
                                if text ~= nil then cell:SetText(text) end
                            end
                        end
                    end
                    if def.fill then def.fill(row, entry, index) end
                    row:Show()
                else
                    row.index, row.entry = nil, nil
                    row:Hide()
                end
            end
            for i = needed + 1, #rows do
                rows[i].entry = nil
                rows[i]:Hide()
            end
        end

        function self:Relayout(width)
            width = width or scroller.frame:GetWidth() or 0
            if width <= 0 then return end
            layout(width)
            styleHeader()
            self:Fill()
        end

        function self:Refresh()
            self:Relayout()
            local total = #data
            scroller.content:SetHeight(math.max(1, total * rowHeight))
            scroller:Update()
            local text = total == 0 and def.empty and def.empty() or nil
            empty:SetShown(text ~= nil)
            if text then empty:SetText(text) end
        end

        function self:SetData(list)
            data = list or {}
            self:Refresh()
        end

        function self:Data() return data end

        function self:ScrollTo(index)
            scroller:Position((index - 1) * rowHeight)
        end

        scroller.frame:HookScript("OnSizeChanged", function(_, width) self:Relayout(width) end)
        frame:HookScript("OnShow", function() self:Relayout() end)
        T.Register(function() self:Relayout() end)
        return self
    end
end)
