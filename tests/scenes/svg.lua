-- SVG: add/remove/modify nodes, property conversion, document export; after a node changes the redraw must change; drawing position follows window movement/scrolling
local svg = dgsCreateSVG(96, 96)
local doc = dgsSVGGetDocument(svg)
note("doc", xmlNodeGetName(doc), dgsSVGGetDocument(svg) == doc, #xmlNodeGetChildren(doc))

local rect = dgsSVGCreateNode(doc, "rect", 8, 8, 40, 40)
note("rect", xmlNodeGetName(rect))
note("set attr", dgsSVGNodeSetAttribute(rect, "fill", 0xFF0000), dgsSVGNodeGetAttribute(rect, "fill", "number"))
dgsSVGNodeSetAttributes(rect, { ["stroke-width"] = "4px", stroke = { 0, 0, 255 } })
local attrs = dgsSVGNodeGetAttributes(rect, { "fill", "stroke-width" })
note("get attrs", attrs.fill, attrs["stroke-width"])
local allAttrs = dgsSVGNodeGetAttributes(rect)
note("all attrs", allAttrs.fill, allAttrs["stroke-width"])

dgsSVGCreateNode(doc, "circle", 70, 20, 12)
dgsSVGCreateNode(doc, "path", { { "M", 10, 60 }, { "L", 90, 60 } })
dgsSVGCreateNode(doc, "g", "layer")
dgsSVGCreateNode(doc, "text", "svg", 10, 88)
dgsSVGCreateNode(doc, "use", "layer", 20, 20)

local temp = dgsSVGCreateNode(doc, "line", 0, 0, 10, 10)
local before = #xmlNodeGetChildren(doc)
local destroyed = dgsSVGDestroyNode(temp)
note("destroy node", destroyed, #xmlNodeGetChildren(doc) == before - 1)
note("raw doc has rect", dgsSVGGetRawDocument(svg):find('fill="#ff0000"', 1, true) ~= nil)
note("raw doc node", dgsSVGGetRawDocument(doc) == dgsSVGGetRawDocument(svg))

dgsCreateImage(50, 50, 96, 96, svg, false)
Sim.step(2) shot("svg")
local versionBefore = Sim.info[svg].version or 0
dgsSVGNodeSetAttribute(rect, "fill", 0x00FF00)
Sim.step(2) shot("svg-changed")
local versionAfter = Sim.info[svg].version or 0
note("applied after step", versionAfter > versionBefore, Sim.info[svg].svg:find('fill="#00ff00"', 1, true) ~= nil)

-- Put it in a window; after moving the window, the draw position must follow
local function svgOps(target, width, height)
    local id = Sim.info[target].serial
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
local winSvg = dgsCreateSVG(80, 80)
dgsSVGCreateNode(dgsSVGGetDocument(winSvg), "rect", 0, 0, 80, 80)
dgsCreateImage(10, 10, 311, 199, winSvg, false, window)
Sim.step(4) Sim.step(1)
note("window", svgOps(winSvg, 311, 199))
dgsSetPosition(window, 200, 200, false)
Sim.step(4) Sim.step(1)
note("window moved", svgOps(winSvg, 311, 199))

local pane = dgsCreateScrollPane(0, 0, 300, 200, false)
local paneSvg = dgsCreateSVG(80, 80)
dgsSVGCreateNode(dgsSVGGetDocument(paneSvg), "rect", 0, 0, 80, 80)
dgsCreateImage(0, 0, 281, 603, paneSvg, false, pane)
Sim.step(4) Sim.step(1)
note("pane", svgOps(paneSvg, 281, 603))
dgsScrollPaneSetScrollPosition(pane, 50, 0)
Sim.step(4) Sim.step(1)
note("pane scrolled", svgOps(paneSvg, 281, 603))
