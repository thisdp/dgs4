-- 图表（line）：标签、数据集、样式、数据增删；数据没变时不重建 SVG；窗口移动/滚动时位置跟着变
local chart = dgsCreateChart(100, 80, 400, 240, "line", false)
note("type", dgsGetType(chart), dgsGetPluginType(chart))
dgsSetProperty(chart, "axisYScaler", { 0, 100 })
dgsSetProperty(chart, "chartPadding", { 30, 40, 40, 20, false })
dgsSetProperty(chart, "gridLineWidth", 2)
dgsSetProperty(chart, "axisLineWidth", 4)
dgsSetProperty(chart, "axisTextOffsetFromGrid", 10)
dgsChartSetLabels(chart, "Month", { "Jan", "Feb", "Mar", "Apr", "May", "Jun" })
local datasetID = dgsChartAddDataset(chart, "Counts")
note("dataset id", datasetID)
note("style", dgsChartDatasetSetStyle(chart, datasetID, {
    color = tocolor(255, 0, 0, 255),
    width = 2,
}))
dgsChartDatasetSetData(chart, datasetID, { 20, 40, 60, 80, 50, 70 })
Sim.step(3) shot("chart")

-- 数据不变的时候不能让 SVG 每帧重建
local svg = dgsGetProperty(chart, "svg")
local version = Sim.info[svg].version or 0
Sim.step(4)
note("stable svg", (Sim.info[svg].version or 0) == version)

dgsChartDatasetSetLabel(chart, datasetID, "Counts+")
dgsChartDatasetAddData(chart, datasetID, 90)
dgsChartSetLabels(chart, "Month", { "Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul" })
Sim.step(3) shot("chart-updated")

local otherID = dgsChartAddDataset(chart, "Other")
dgsChartDatasetSetStyle(chart, otherID, { color = tocolor(0, 255, 0, 255), width = 3 })
dgsChartDatasetSetData(chart, otherID, { 10, 20, 30, 40, 50, 60, 70 })
Sim.step(3) shot("chart-two")
dgsChartDatasetRemoveData(chart, datasetID, 7)
dgsChartDatasetClearData(chart, otherID)
Sim.step(3) shot("chart-cleared")

local function chartOps(target, width, height)
    local chartSvg = dgsGetProperty(target, "svg")
    if not isElement(chartSvg) then return "" end
    local id = Sim.info[chartSvg].serial
    local list = {}
    for _, o in ipairs(Sim.ops) do
        if o.kind == "frame" then
            list = {}
        elseif o.kind == "image" and o.w == width and o.h == height
            and o.material and o.material.texture == id then
            list[#list + 1] = ("%d,%d"):format(math.floor(o.x + 0.5), math.floor(o.y + 0.5))
        end
    end
    return table.concat(list, " | ")
end

local window = dgsCreateWindow(900, 60, 340, 260, "", false)
local winChart = dgsCreateChart(10, 10, 311, 199, "line", false, window)
dgsSetProperty(winChart, "axisYScaler", { 0, 100 })
dgsChartSetLabels(winChart, "Month", { "A", "B", "C", "D" })
local winDataset = dgsChartAddDataset(winChart, "Counts")
dgsChartDatasetSetData(winChart, winDataset, { 10, 50, 30, 80 })
Sim.step(4) Sim.step(1)
note("window", chartOps(winChart, 311, 199))
dgsSetPosition(window, 200, 200, false)
Sim.step(4) Sim.step(1)
note("window moved", chartOps(winChart, 311, 199))

local pane = dgsCreateScrollPane(0, 0, 300, 200, false)
local paneChart = dgsCreateChart(0, 0, 281, 603, "line", false, pane)
dgsSetProperty(paneChart, "axisYScaler", { 0, 100 })
dgsChartSetLabels(paneChart, "Month", { "A", "B", "C", "D" })
local paneDataset = dgsChartAddDataset(paneChart, "Counts")
dgsChartDatasetSetData(paneChart, paneDataset, { 10, 50, 30, 80 })
Sim.step(4) Sim.step(1)
note("pane", chartOps(paneChart, 281, 603))
dgsScrollPaneSetScrollPosition(pane, 50, 0)
Sim.step(4) Sim.step(1)
note("pane scrolled", chartOps(paneChart, 281, 603))

-- 旧版 dgsChartRemoveDataset 把数据表当 SVG 节点传给 dgsSVGDestroyNode 会报错，
-- DGS4 改成销毁 [0]，这里只验证 DGS4 的修正（放在最后，不影响上面的对照）。
if version == "dgs4" then
    local tempID = dgsChartAddDataset(chart, "temp")
    dgsChartDatasetSetData(chart, tempID, { 1, 2, 3 })
    dgsChartRemoveDataset(chart, tempID)
end
