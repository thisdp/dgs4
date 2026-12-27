--[[
================================================================================
DGS4 Chart Element - dgsChart
================================================================================

SVG-based chart component supporting line, bar, pie, and area chart types.
Renders coordinate axes, grid lines, data series, and legend.

Inheritance chain: dgsElement -> dgsElement2D -> dgsChart
]]

-- @dgsLazy 首次调用 dgsChart 才加载
class "dgsChart" { extends = {dgsElement2D},
--[[
================================================================================
Constructor
================================================================================
]]
    dgsChart = function(self, parent, x, y, w, h, chartType)
        dgsElement2D.dgsElement2D(self, "dgs-chart")

        x = x or 0
        y = y or 0
        w = w or 400
        h = h or 300

        self:setPosition(x, y)
        self:setSize(w, h)

        -- Chart-specific properties
        self.dt.chartType = chartType or "line"   -- "line", "bar", "pie", "area"
        self.dt.title = ""
        self.dt.labels = {}                        -- X-axis labels
        self.dt.datasets = {}                      -- {{name="S1", values={...}, color=...}, ...}
        self.dt.colors = {                         -- Default color palette
            tocolor(65, 131, 215, 255),
            tocolor(235, 88, 88, 255),
            tocolor(88, 193, 88, 255),
            tocolor(240, 173, 78, 255),
            tocolor(138, 94, 191, 255),
            tocolor(86, 194, 194, 255),
            tocolor(230, 130, 180, 255),
            tocolor(180, 180, 180, 255),
        }

        -- Axis configuration
        self.dt.axisLineColor = tocolor(255, 255, 255, 255)
        self.dt.axisLineWidth = 2
        self.dt.axisTextColor = tocolor(255, 255, 255, 255)
        self.dt.axisTextSize = {1, 1}
        self.dt.axisTextFont = "default"
        self.dt.axisTextOffset = 10

        -- Grid configuration
        self.dt.gridLineColor = tocolor(200, 200, 200, 200)
        self.dt.gridLineWidth = 1
        self.dt.enableGridHorizontal = true
        self.dt.enableGridVertical = true
        self.dt.axisYLines = 5

        -- Chart padding (top, bottom, left, right, relative flag)
        self.dt.chartPadding = {30, 40, 50, 20, false}

        -- Legend
        self.dt.showLegend = true
        self.dt.legendPosition = "bottom"           -- "top", "bottom", "left", "right"

        -- Bar specific
        self.dt.barMode = "grouped"                 -- "grouped" or "stacked"
        self.dt.barSpacing = 0.1

        -- Animation (optional)
        self.dt.animationProgress = 1.0
        self.dt.animationEnabled = false

        -- SVG rendering resources
        self.dt.svg = nil
        self.dt.svgDoc = nil
        self.dt.renderDirty = true

        self:setParent(parent)

        return self
    end,

--[[
================================================================================
Destruction
================================================================================
]]
    destroy = function(self)
        if isElement(self.dt.svg) then
            destroyElement(self.dt.svg)
        end
        self.dt.svg = nil
        self.dt.svgDoc = nil
        self.dt.datasets = nil
        self.dt.labels = nil
        dgsElement2D.destroy(self)
    end,

--[[
================================================================================
Chart Type
================================================================================
]]
    setChartType = function(self, chartType)
        local valid = {line = true, bar = true, pie = true, area = true}
        if not valid[chartType] then return false end
        self.dt.chartType = chartType
        self:markDirty()
        return true
    end,

    getChartType = function(self)
        return self.dt.chartType
    end,

--[[
================================================================================
Title
================================================================================
]]
    setTitle = function(self, title)
        self.dt.title = title or ""
        self:markDirty()
        return true
    end,

    getTitle = function(self)
        return self.dt.title
    end,

--[[
================================================================================
Data Management
================================================================================
]]
    -- Set all datasets at once.
    -- data format: {{name="Series1", values={10,20,30}}, {name="Series2", values={5,15,25}}}
    setData = function(self, data)
        if type(data) ~= "table" then return false end
        self.dt.datasets = {}
        for i, ds in ipairs(data) do
            local dataset = {
                name = ds.name or ("Series " .. i),
                values = ds.values or {},
                color = ds.color or self.dt.colors[i] or tocolor(255, 255, 255, 255),
                width = ds.width or 2,
            }
            table.insert(self.dt.datasets, dataset)
        end
        self:markDirty()
        return true
    end,

    getData = function(self)
        return self.dt.datasets
    end,

    -- Add a single dataset.
    addDataset = function(self, name, values, color)
        local dataset = {
            name = name or ("Series " .. (#self.dt.datasets + 1)),
            values = values or {},
            color = color or self.dt.colors[#self.dt.datasets + 1] or tocolor(255, 255, 255, 255),
            width = 2,
        }
        table.insert(self.dt.datasets, dataset)
        self:markDirty()
        return #self.dt.datasets
    end,

    removeDataset = function(self, index)
        if not self.dt.datasets[index] then return false end
        table.remove(self.dt.datasets, index)
        self:markDirty()
        return true
    end,

    clearDatasets = function(self)
        self.dt.datasets = {}
        self:markDirty()
        return true
    end,

--[[
================================================================================
Labels (X-Axis)
================================================================================
]]
    setLabels = function(self, labels)
        self.dt.labels = labels or {}
        self:markDirty()
        return true
    end,

    getLabels = function(self)
        return self.dt.labels
    end,

--[[
================================================================================
Colors
================================================================================
]]
    setColors = function(self, colors)
        self.dt.colors = colors or {}
        self:markDirty()
        return true
    end,

    getColors = function(self)
        return self.dt.colors
    end,

--[[
================================================================================
Axis Configuration
================================================================================
]]
    setAxisLineColor = function(self, r, g, b, a)
        self.dt.axisLineColor = tocolor(r, g, b, a or 255)
        self:markDirty()
        return true
    end,

    getAxisLineColor = function(self)
        return self.dt.axisLineColor
    end,

    setAxisLineWidth = function(self, width)
        self.dt.axisLineWidth = width
        self:markDirty()
        return true
    end,

    getAxisLineWidth = function(self)
        return self.dt.axisLineWidth
    end,

    setAxisTextColor = function(self, r, g, b, a)
        self.dt.axisTextColor = tocolor(r, g, b, a or 255)
        self:markDirty()
        return true
    end,

    getAxisTextColor = function(self)
        return self.dt.axisTextColor
    end,

    setAxisTextSize = function(self, scaleX, scaleY)
        self.dt.axisTextSize = {scaleX or 1, scaleY or 1}
        self:markDirty()
        return true
    end,

    getAxisTextSize = function(self)
        return self.dt.axisTextSize[1], self.dt.axisTextSize[2]
    end,

    setAxisTextFont = function(self, font)
        self.dt.axisTextFont = font
        self:markDirty()
        return true
    end,

    getAxisTextFont = function(self)
        return self.dt.axisTextFont
    end,

--[[
================================================================================
Grid Configuration
================================================================================
]]
    setGridLineColor = function(self, r, g, b, a)
        self.dt.gridLineColor = tocolor(r, g, b, a or 255)
        self:markDirty()
        return true
    end,

    getGridLineColor = function(self)
        return self.dt.gridLineColor
    end,

    setGridLineWidth = function(self, width)
        self.dt.gridLineWidth = width
        self:markDirty()
        return true
    end,

    getGridLineWidth = function(self)
        return self.dt.gridLineWidth
    end,

    setGridHorizontalEnabled = function(self, enabled)
        self.dt.enableGridHorizontal = enabled and true or false
        self:markDirty()
        return true
    end,

    isGridHorizontalEnabled = function(self)
        return self.dt.enableGridHorizontal
    end,

    setGridVerticalEnabled = function(self, enabled)
        self.dt.enableGridVertical = enabled and true or false
        self:markDirty()
        return true
    end,

    isGridVerticalEnabled = function(self)
        return self.dt.enableGridVertical
    end,

    setAxisYLines = function(self, lines)
        self.dt.axisYLines = math.max(1, lines or 5)
        self:markDirty()
        return true
    end,

    getAxisYLines = function(self)
        return self.dt.axisYLines
    end,

--[[
================================================================================
Padding
================================================================================
]]
    setChartPadding = function(self, top, bottom, left, right, relative)
        self.dt.chartPadding = {top or 30, bottom or 40, left or 50, right or 20, relative or false}
        self:markDirty()
        return true
    end,

    getChartPadding = function(self)
        local p = self.dt.chartPadding
        return p[1], p[2], p[3], p[4], p[5]
    end,

--[[
================================================================================
Legend
================================================================================
]]
    setShowLegend = function(self, show)
        self.dt.showLegend = show and true or false
        self:markDirty()
        return true
    end,

    isShowLegend = function(self)
        return self.dt.showLegend
    end,

    setLegendPosition = function(self, position)
        local valid = {top = true, bottom = true, left = true, right = true}
        if not valid[position] then return false end
        self.dt.legendPosition = position
        self:markDirty()
        return true
    end,

    getLegendPosition = function(self)
        return self.dt.legendPosition
    end,

--[[
================================================================================
Bar Mode
================================================================================
]]
    setBarMode = function(self, mode)
        if mode ~= "grouped" and mode ~= "stacked" then return false end
        self.dt.barMode = mode
        self:markDirty()
        return true
    end,

    getBarMode = function(self)
        return self.dt.barMode
    end,

--[[
================================================================================
Update - Rebuild SVG when dirty
================================================================================
]]
    update = function(self)
        dgsElement2D.update(self)

        local cache = self.dt.cache
        local w, h = cache.size.w, cache.size.h
        if w <= 0 or h <= 0 then return end

        -- Destroy old SVG if resized
        if self.dt.svg and isElement(self.dt.svg) then
            destroyElement(self.dt.svg)
        end

        -- Create new SVG
        self.dt.svg = dxCreateSVG(w, h)
        if not isElement(self.dt.svg) then return end
        self.dt.svgDoc = dxGetSVGDocument(self.dt.svg)

        local doc = self.dt.svgDoc
        local ct = self.dt.chartType

        -- Calculate chart area
        local p = self.dt.chartPadding
        local bT = p[5] and p[1] * h or p[1]
        local bB = h - (p[5] and p[2] * h or p[2])
        local bL = p[5] and p[3] * w or p[3]
        local bR = w - (p[5] and p[4] * w or p[4])
        local chartW = bR - bL
        local chartH = bB - bT

        if ct == "pie" then
            self:buildPieChart(doc, bL, bT, chartW, chartH)
        else
            self:buildAxisChart(doc, bL, bT, bR, bB, chartW, chartH)
        end
    end,

--[[
================================================================================
Build Axis-Based Chart (line, bar, area)
================================================================================
]]
    buildAxisChart = function(self, doc, bL, bT, bR, bB, chartW, chartH)
        local ct = self.dt.chartType
        local labels = self.dt.labels
        local datasets = self.dt.datasets
        local numLabels = #labels

        -- Compute Y range
        local yMin, yMax = self:computeYRange()

        if not yMin or not yMax or numLabels == 0 then
            -- Draw axis lines only
            self:drawAxisLines(doc, bL, bT, bR, bB)
            return
        end

        local yRange = yMax - yMin
        if yRange == 0 then yRange = 1 end

        -- Draw grid lines (horizontal)
        if self.dt.enableGridHorizontal then
            local axisYLines = self.dt.axisYLines
            for i = 0, axisYLines do
                local gy = bB - (i / axisYLines) * chartH
                local gridNode = dxSVGCreateNode(doc, "line",
                    bL, gy, bR, gy)
                dxSVGNodeSetAttribute(gridNode, "stroke", self.dt.gridLineColor)
                dxSVGNodeSetAttribute(gridNode, "stroke-width", self.dt.gridLineWidth)
            end
        end

        -- Draw grid lines (vertical)
        if self.dt.enableGridVertical and numLabels > 1 then
            for i = 0, numLabels - 1 do
                local gx = bL + (i / (numLabels - 1)) * chartW
                local gridNode = dxSVGCreateNode(doc, "line",
                    gx, bT, gx, bB)
                dxSVGNodeSetAttribute(gridNode, "stroke", self.dt.gridLineColor)
                dxSVGNodeSetAttribute(gridNode, "stroke-width", self.dt.gridLineWidth)
            end
        end

        -- Draw data series
        if ct == "bar" then
            self:drawBarSeries(doc, bL, bT, chartW, chartH, yMin, yRange)
        else
            -- line or area
            for di, ds in ipairs(datasets) do
                local vals = ds.values
                if #vals > 0 then
                    local points = {}
                    for i = 1, math.min(#vals, numLabels) do
                        local px, py
                        if numLabels > 1 then
                            px = bL + ((i - 1) / (numLabels - 1)) * chartW
                        else
                            px = bL + chartW / 2
                        end
                        py = bB - ((vals[i] - yMin) / yRange) * chartH
                        points[#points + 1] = px
                        points[#points + 1] = py
                    end

                    if ct == "area" then
                        -- Draw filled area polygon
                        local areaPoints = {}
                        -- Top line
                        for i = 1, #points, 2 do
                            areaPoints[#areaPoints + 1] = points[i]
                            areaPoints[#areaPoints + 1] = points[i + 1]
                        end
                        -- Bottom edge
                        areaPoints[#areaPoints + 1] = points[#points - 1] -- last X
                        areaPoints[#areaPoints + 1] = bB
                        areaPoints[#areaPoints + 1] = points[1]          -- first X
                        areaPoints[#areaPoints + 1] = bB

                        local areaNode = dxSVGCreateNode(doc, "polygon", unpack(areaPoints))
                        dxSVGNodeSetAttribute(areaNode, "fill", ds.color)
                        dxSVGNodeSetAttribute(areaNode, "fill-opacity", 0.3)
                        dxSVGNodeSetAttribute(areaNode, "stroke", "none")
                    end

                    -- Draw line
                    if #points >= 4 then
                        local lineNode = dxSVGCreateNode(doc, "polyline", unpack(points))
                        dxSVGNodeSetAttribute(lineNode, "fill", "none")
                        dxSVGNodeSetAttribute(lineNode, "stroke", ds.color)
                        dxSVGNodeSetAttribute(lineNode, "stroke-width", ds.width)
                    end

                    -- Draw data points for line chart
                    if ct == "line" then
                        local pointRadius = 3
                        for i = 1, #points, 2 do
                            local cx, cy = points[i], points[i + 1]
                            local circleNode = dxSVGCreateNode(doc, "circle",
                                cx, cy, pointRadius)
                            dxSVGNodeSetAttribute(circleNode, "fill", ds.color)
                            dxSVGNodeSetAttribute(circleNode, "stroke", "none")
                        end
                    end
                end
            end
        end

        -- Draw axis lines
        self:drawAxisLines(doc, bL, bT, bR, bB)
    end,

--[[
================================================================================
Draw Bar Series
================================================================================
]]
    drawBarSeries = function(self, doc, bL, bT, chartW, chartH, yMin, yRange)
        local datasets = self.dt.datasets
        local numLabels = #self.dt.labels
        local numDatasets = #datasets
        local barMode = self.dt.barMode
        local spacing = self.dt.barSpacing

        if numDatasets == 0 or numLabels == 0 then return end

        -- Calculate bar width
        local totalSpacing = spacing * (numLabels - 0)
        local groupWidth = chartW / (numLabels > 1 and numLabels or 1)
        local barWidth

        if barMode == "stacked" then
            barWidth = groupWidth * (1 - spacing)
        else
            barWidth = groupWidth * (1 - spacing) / numDatasets
        end

        for li = 1, numLabels do
            local groupX = bL + ((li - 1) / (numLabels > 1 and numLabels or 1)) * chartW
            if numLabels <= 1 then groupX = bL end

            local stackedY = 0

            for di = 1, numDatasets do
                local ds = datasets[di]
                local val = ds.values[li] or 0

                local barH = ((val - yMin) / yRange) * chartH
                if barH < 0 then barH = 0 end

                local barX, barY

                if barMode == "stacked" then
                    barX = groupX + (groupWidth * spacing / 2)
                    barY = bB - stackedY - barH
                    stackedY = stackedY + barH
                else
                    barX = groupX + (groupWidth * spacing / 2) + (di - 1) * barWidth
                    barY = bB - barH
                end

                if barH > 0 then
                    local rectNode = dxSVGCreateNode(doc, "rect",
                        barX, barY, barWidth, barH)
                    dxSVGNodeSetAttribute(rectNode, "fill", ds.color)
                    dxSVGNodeSetAttribute(rectNode, "stroke", "none")
                end
            end
        end
    end,

--[[
================================================================================
Build Pie Chart
================================================================================
]]
    buildPieChart = function(self, doc, bL, bT, chartW, chartH)
        local datasets = self.dt.datasets
        if #datasets == 0 then return end

        local ds = datasets[1]
        local vals = ds.values
        local labels = self.dt.labels

        local total = 0
        for _, v in ipairs(vals) do
            total = total + v
        end
        if total == 0 then return end

        local cx = bL + chartW / 2
        local cy = bT + chartH / 2
        local radius = math.min(chartW, chartH) / 2 * 0.85

        local startAngle = -90 -- Start from top
        for i, v in ipairs(vals) do
            local sweep = (v / total) * 360
            if sweep > 0 then
                local endAngle = startAngle + sweep

                -- Calculate arc path
                local startRad = math.rad(startAngle)
                local endRad = math.rad(endAngle)
                local x1 = cx + radius * math.cos(startRad)
                local y1 = cy + radius * math.sin(startRad)
                local x2 = cx + radius * math.cos(endRad)
                local y2 = cy + radius * math.sin(endRad)

                local largeArc = sweep > 180 and 1 or 0

                -- Use path for pie slice
                local pathData = string.format(
                    "M %f %f L %f %f A %f %f 0 %d 1 %f %f Z",
                    cx, cy, x1, y1, radius, radius, largeArc, x2, y2)

                local color = self.dt.colors[i] or tocolor(255, 255, 255, 255)
                local pathNode = dxSVGCreateNode(doc, "path")
                dxSVGNodeSetAttribute(pathNode, "d", pathData)
                dxSVGNodeSetAttribute(pathNode, "fill", color)
                dxSVGNodeSetAttribute(pathNode, "stroke", tocolor(40, 40, 40, 255))
                dxSVGNodeSetAttribute(pathNode, "stroke-width", 1)

                -- Percentage label
                local pct = math.floor(v / total * 100 + 0.5)
                if pct > 0 then
                    local midAngle = math.rad(startAngle + sweep / 2)
                    local labelR = radius * 0.65
                    local lx = cx + labelR * math.cos(midAngle)
                    local ly = cy + labelR * math.sin(midAngle)
                    local textNode = dxSVGCreateNode(doc, "text", lx, ly)
                    dxSVGNodeSetAttribute(textNode, "fill", tocolor(255, 255, 255, 255))
                    dxSVGNodeSetAttribute(textNode, "font-size", 11)
                    dxSVGNodeSetAttribute(textNode, "text-anchor", "middle")
                    dxSVGNodeSetAttribute(textNode, "alignment-baseline", "middle")
                    -- SVG text content
                end

                startAngle = endAngle
            end
        end
    end,

--[[
================================================================================
Draw Axis Lines
================================================================================
]]
    drawAxisLines = function(self, doc, bL, bT, bR, bB)
        local axisNode = dxSVGCreateNode(doc, "polyline",
            bL, bT, bL, bB, bR, bB)
        dxSVGNodeSetAttribute(axisNode, "stroke", self.dt.axisLineColor)
        dxSVGNodeSetAttribute(axisNode, "stroke-width", self.dt.axisLineWidth)
        dxSVGNodeSetAttribute(axisNode, "fill", "none")
    end,

--[[
================================================================================
Compute Y-Axis Range
================================================================================
]]
    computeYRange = function(self)
        local yMin, yMax
        for _, ds in ipairs(self.dt.datasets) do
            for _, v in ipairs(ds.values) do
                if yMin == nil or v < yMin then yMin = v end
                if yMax == nil or v > yMax then yMax = v end
            end
        end
        if yMin == nil then return nil, nil end

        -- Add 10% padding to range
        local paddedRange = (yMax - yMin) * 0.1
        if paddedRange == 0 then paddedRange = math.max(1, yMax * 0.1) end
        yMin = yMin - paddedRange
        yMax = yMax + paddedRange

        -- Round to nice numbers if zero is in range
        if yMin > 0 then yMin = 0 end

        return yMin, yMax
    end,

--[[
================================================================================
Render
================================================================================
]]
    render = function(self)
        if not self:isVisible() then return end

        local cache = self.dt.cache
        local x, y = cache.position.x, cache.position.y
        local w, h = cache.size.w, cache.size.h

        if not (x and y and w and h) then return end

        -- Compute tint color with transparency
        local r = getR(self.dt.color)
        local g = getG(self.dt.color)
        local b = getB(self.dt.color)
        local a = math.floor(getA(self.dt.color) * self.dt.transparent)
        local color = tocolor(r, g, b, a)

        -- Render SVG
        if isElement(self.dt.svg) then
            local rot = self.dt.rotation or 0
            local rcX, rcY = self:getRotationCenter()
            local rox = w * rcX
            local roy = h * rcY

            dxDrawImage(x, y, w, h,
                self.dt.svg, rot, rox, roy, color, self.dt.postGUI)
        end

        -- Draw axis labels (X-axis and Y-axis)
        self:drawAxisLabels(x, y, w, h)

        -- Draw title
        if self.dt.title ~= "" then
            local p = self.dt.chartPadding
            local titleY = y + 5
            local titleX = x + w / 2
            dxDrawText(self.dt.title,
                titleX, titleY, titleX, titleY,
                self.dt.axisTextColor, 1.2, 1.2, self.dt.axisTextFont,
                "center", "top", false, false, self.dt.postGUI)
        end

        -- Draw legend
        if self.dt.showLegend and #self.dt.datasets > 0 then
            self:drawLegend(x, y, w, h)
        end

        gRenderStats.elementsRendered = gRenderStats.elementsRendered + 1
    end,

--[[
================================================================================
Draw Axis Labels
================================================================================
]]
    drawAxisLabels = function(self, originX, originY, originW, originH)
        local labels = self.dt.labels
        local p = self.dt.chartPadding
        local w = originW
        local h = originH
        local bT = p[5] and p[1] * h or p[1]
        local bB = h - (p[5] and p[2] * h or p[2])
        local bL = p[5] and p[3] * w or p[3]
        local bR = w - (p[5] and p[4] * w or p[4])
        local chartW = bR - bL
        local chartH = bB - bT

        local textColor = self.dt.axisTextColor
        local textSizeX, textSizeY = self.dt.axisTextSize[1], self.dt.axisTextSize[2]
        local textFont = self.dt.axisTextFont

        -- X-axis labels
        local numLabels = #labels
        for i = 1, numLabels do
            local lx, ly
            if numLabels > 1 then
                lx = originX + bL + ((i - 1) / (numLabels - 1)) * chartW
            else
                lx = originX + bL + chartW / 2
            end
            ly = originY + bB + self.dt.axisTextOffset
            dxDrawText(labels[i],
                lx, ly, lx, ly,
                textColor, textSizeX, textSizeY, textFont,
                "center", "top", false, false, self.dt.postGUI)
        end

        -- Y-axis labels
        if self.dt.enableGridHorizontal then
            local yMin, yMax = self:computeYRange()
            if yMin and yMax then
                local yRange = yMax - yMin
                if yRange == 0 then yRange = 1 end
                local axisYLines = self.dt.axisYLines
                for i = 0, axisYLines do
                    local scaleVal = yMin + (i / axisYLines) * yRange
                    local ly = originY + bB - (i / axisYLines) * chartH
                    local lx = originX + bL - self.dt.axisTextOffset
                    local labelText = string.format("%.1f", scaleVal)
                    dxDrawText(labelText,
                        lx, ly, lx, ly,
                        textColor, textSizeX, textSizeY, textFont,
                        "right", "center", false, false, self.dt.postGUI)
                end
            end
        end
    end,

--[[
================================================================================
Draw Legend
================================================================================
]]
    drawLegend = function(self, originX, originY, originW, originH)
        local datasets = self.dt.datasets
        local legendX = originX + originW / 2
        local legendY

        local lp = self.dt.legendPosition
        if lp == "bottom" then
            legendY = originY + originH - 15
        elseif lp == "top" then
            legendY = originY + 5
        else
            legendY = originY + originH - 15
        end

        -- Calculate total width to center
        local swatchSize = 10
        local gap = 5
        local totalW = 0
        local labelWidths = {}
        for i, ds in ipairs(datasets) do
            local tw = dxGetTextWidth(ds.name, self.dt.axisTextSize[1], self.dt.axisTextFont)
            tw = tw + swatchSize + gap + 10
            labelWidths[i] = tw
            totalW = totalW + tw
        end

        local curX = legendX - totalW / 2
        for i, ds in ipairs(datasets) do
            local r = getR(ds.color)
            local g = getG(ds.color)
            local b = getB(ds.color)
            local a = getA(ds.color)

            -- Draw color swatch
            dxDrawRectangle(curX, legendY - swatchSize / 2,
                swatchSize, swatchSize, ds.color, self.dt.postGUI)

            -- Draw label
            dxDrawText(ds.name,
                curX + swatchSize + 3, legendY - 6,
                curX + swatchSize + 3, legendY + 6,
                self.dt.axisTextColor, self.dt.axisTextSize[1], self.dt.axisTextSize[2],
                self.dt.axisTextFont, "left", "center",
                false, false, self.dt.postGUI)

            curX = curX + labelWidths[i]
        end
    end,
}


-- 类型标记：声明本组件为插件（位于 plugin/ 目录），区别于 core/ 的核心元素。
-- 运行时用 dgsIsPluginType(name) 或 instance:isPlugin() 查询。
dgsRegisterType("dgs-chart", { plugin = true })
