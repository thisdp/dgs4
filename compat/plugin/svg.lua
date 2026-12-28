--[[
================================================================================
兼容 DGS 3：SVG
================================================================================

MTA 原生 svg element 的可绘制接入层。svg 由引擎 svgCreate 创建（不是 DGS class
实例），所以这里保持【函数式 API】而非 class —— 老版 dgsCreateSVG / dgsSVGGetDocument
等函数同名同签名，让老脚本无痛迁移。

与老版"createElement+dgsSetData 架构"的差异：
  - 不再用 dgsElementData[svg] 存 document 状态，改 module 级弱表（避免泄漏）：
      dgsSVGXMLRef  —— XML 根节点 → svg element（dgsSVGMarkUpdate 反查用）
      dgsSVGState   —— svg element → 缓存的 document
    dgsSVGGetDocument 必须返回同一个 XML 根节点，否则改了节点以后
    dgsSVGMarkUpdate 找不到对应的 svg，画面不会跟着变。
  - 绘制分发：dgsGetPluginType(svg) 回退到 dgsTypeOf(svg) = "svg"，
    因此注册 dgsRegisterCustomTexture("svg", drawer)（老版是 "dgs-dxsvg"）。
  - 节点改完立即 svgSetDocumentXML：DGS 4 会缓存绘制指令，不能等下次重绘才应用。

老版 svg.lua 有 6 处 bug，此处一并修正：
  1. dgsCreateSVG 的 `not(type(w) == "number")` —— not 优先级高于 ==，恒 false
  2. dgsSVGMarkUpdate 的 `not dgsGetPluginType(ele) == "dgs-dxsvg"` —— 同上恒 false
  3. dgsSVGGetSize / dgsSVGSetSize 用未定义的 dgsEle（应为 svg）
  4. dgsSVGNodeGetElementStyle / SetElementStyle 用未定义的 fromStyle / toStyle
     （实际定义的是 svgFromStyle / svgToStyle）
  5. svgFromStyle 用未定义的 split（应为 string.split）
  6. dgsSVGGetRawDocument 依赖老版 dgsTypeOf 的 "xml-node"，新版是 "garbage"，
     改 xmlNodeGetName 探测
================================================================================
]]

local dxDrawImage = dxDrawImage
local dxDrawImageSection = dxDrawImageSection

-- XML 根节点 → svg element（弱 key：svg document 被 svg element 持有，不会提前回收）
local dgsSVGXMLRef = setmetatable({}, {__mode = "k"})
-- svg element → 缓存的 XML document
local dgsSVGState = setmetatable({}, {__mode = "k"})

local function rememberDocument(svg)
    local state = dgsSVGState[svg]
    if state then return state end
    local document = svgGetDocumentXML(svg)
    if not document then return {} end      -- 还没有内容，下次再取
    state = { document = document }
    dgsSVGState[svg] = state
    dgsSVGXMLRef[document] = svg
    return state
end

-- @dgsLazy 首次调用 dgsCreateSVG 才加载
function dgsCreateSVG(...)
    local svg
    if select("#", ...) == 3 then
        local w, h, pathOrRaw = ...
        if type(w) ~= "number" then error(dgsGenAsrt(w, "dgsCreateSVG", 1, "number")) end
        if type(h) ~= "number" then error(dgsGenAsrt(h, "dgsCreateSVG", 2, "number")) end
        if type(pathOrRaw) ~= "string" then error(dgsGenAsrt(pathOrRaw, "dgsCreateSVG", 3, "string")) end
        svg = svgCreate(w, h, pathOrRaw)
    else
        local w, h = ...
        if type(w) ~= "number" then error(dgsGenAsrt(w, "dgsCreateSVG", 1, "number")) end
        if type(h) ~= "number" then error(dgsGenAsrt(h, "dgsCreateSVG", 2, "number")) end
        svg = svgCreate(w, h)
    end
    if not svg then return false end
    rememberDocument(svg)
    dgsTriggerEvent("onDgsPluginCreate", svg, sourceResource)
    return svg
end

function dgsSVGGetDocument(svg)
    if getElementType(svg) ~= "svg" then error(dgsGenAsrt(svg, "dgsSVGGetDocument", 1, "svg")) end
    return rememberDocument(svg).document
end

-- 从 XML 节点向上找到所属 svg element，立刻把改过的 document 同步给引擎
function dgsSVGMarkUpdate(ele)
    local cnt = 0
    while ele do
        cnt = cnt + 1
        if cnt >= 50 then return false end
        if xmlNodeGetName(ele) == "svg" then
            local svg = dgsSVGXMLRef[ele]
            if svg then
                local state = dgsSVGState[svg]
                if state then
                    svgSetDocumentXML(svg, state.document)
                    return true
                end
                return true
            end
            return false
        end
        ele = xmlNodeGetParent(ele)
    end
    return false
end

function dgsSVGGetSize(svg)
    if getElementType(svg) ~= "svg" then error(dgsGenAsrt(svg, "dgsSVGGetSize", 1, "svg")) end
    return svgGetSize(svg)
end

function dgsSVGSetSize(svg, w, h)
    if getElementType(svg) ~= "svg" then error(dgsGenAsrt(svg, "dgsSVGSetSize", 1, "svg")) end
    if type(w) ~= "number" then error(dgsGenAsrt(w, "dgsSVGSetSize", 2, "number")) end
    if type(h) ~= "number" then error(dgsGenAsrt(h, "dgsSVGSetSize", 3, "number")) end
    return svgSetSize(svg, w, h)
end

function dgsSVGNodeGetElementStyle(element)
    local style = xmlNodeGetAttribute(element, "style") or ""
    return svgFromStyle(style)
end

function dgsSVGNodeSetElementStyle(element, styleTable)
    return xmlNodeSetAttribute(element, "style", svgToStyle(styleTable))
end

SVGNodeCreation = {
    rect = function(svgDocument, ...)
        local argCount = select("#", ...)
        local x, y, width, height = 0, 0, 0, 0
        if argCount == 2 then
            width, height = ...
            x, y = 0, 0
        elseif argCount == 4 then
            x, y, width, height = ...
        end
        local newRect = xmlCreateChild(svgDocument, "rect")
        xmlNodeSetAttribute(newRect, "x", x)
        xmlNodeSetAttribute(newRect, "y", y)
        xmlNodeSetAttribute(newRect, "width", width)
        xmlNodeSetAttribute(newRect, "height", height)
        dgsSVGMarkUpdate(svgDocument)
        return newRect
    end,
    circle = function(svgDocument, ...)
        local cx, cy, r = ...
        local newCircle = xmlCreateChild(svgDocument, "circle")
        xmlNodeSetAttribute(newCircle, "cx", cx)
        xmlNodeSetAttribute(newCircle, "cy", cy)
        xmlNodeSetAttribute(newCircle, "r", r)
        dgsSVGMarkUpdate(svgDocument)
        return newCircle
    end,
    ellipse = function(svgDocument, ...)
        local argCount = select("#", ...)
        local newEllipse = xmlCreateChild(svgDocument, "ellipse")
        if argCount == 2 then
            local rx, ry = ...
            xmlNodeSetAttribute(newEllipse, "rx", rx)
            xmlNodeSetAttribute(newEllipse, "ry", ry)
        elseif argCount == 4 then
            local cx, cy, rx, ry = ...
            xmlNodeSetAttribute(newEllipse, "cx", cx)
            xmlNodeSetAttribute(newEllipse, "cy", cy)
            xmlNodeSetAttribute(newEllipse, "rx", rx)
            xmlNodeSetAttribute(newEllipse, "ry", ry)
        end
        dgsSVGMarkUpdate(svgDocument)
        return newEllipse
    end,
    line = function(svgDocument, ...)
        local x1, y1, x2, y2 = ...
        local newLine = xmlCreateChild(svgDocument, "line")
        xmlNodeSetAttribute(newLine, "x1", x1)
        xmlNodeSetAttribute(newLine, "y1", y1)
        xmlNodeSetAttribute(newLine, "x2", x2)
        xmlNodeSetAttribute(newLine, "y2", y2)
        dgsSVGMarkUpdate(svgDocument)
        return newLine
    end,
    polygon = function(svgDocument, ...)
        local points = svgSetPoints(...)
        local newPolygon = xmlCreateChild(svgDocument, "polygon")
        xmlNodeSetAttribute(newPolygon, "points", points)
        dgsSVGMarkUpdate(svgDocument)
        return newPolygon
    end,
    polyline = function(svgDocument, ...)
        local points = svgSetPoints(...)
        local newPolyline = xmlCreateChild(svgDocument, "polyline")
        xmlNodeSetAttribute(newPolyline, "points", points)
        dgsSVGMarkUpdate(svgDocument)
        return newPolyline
    end,
    path = function(svgDocument, ...)
        local path = svgSetPath(...)
        local newPath = xmlCreateChild(svgDocument, "path")
        xmlNodeSetAttribute(newPath, "d", path)
        dgsSVGMarkUpdate(svgDocument)
        return newPath
    end,
    text = function(svgDocument, ...)
        local argCount = select("#", ...)
        local newText = xmlCreateChild(svgDocument, "text")
        if argCount == 1 then
            xmlNodeSetValue(newText, ...)
        elseif argCount == 3 then
            local text, x, y = ...
            xmlNodeSetAttribute(newText, "x", x)
            xmlNodeSetAttribute(newText, "y", y)
            xmlNodeSetValue(newText, text)
        end
        dgsSVGMarkUpdate(svgDocument)
        return newText
    end,
    tspan = function(svgDocument, ...)
        local argCount = select("#", ...)
        local newtSpan = xmlCreateChild(svgDocument, "tspan")
        if argCount == 1 then
            xmlNodeSetValue(newtSpan, ...)
        elseif argCount == 3 then
            local text, dx, dy = ...
            xmlNodeSetAttribute(newtSpan, "dx", dx)
            xmlNodeSetAttribute(newtSpan, "dy", dy)
            xmlNodeSetValue(newtSpan, text)
        end
        dgsSVGMarkUpdate(svgDocument)
        return newtSpan
    end,
    defs = function(svgDocument, ...)
        local newDef = xmlCreateChild(svgDocument, "defs")
        dgsSVGMarkUpdate(svgDocument)
        return newDef
    end,
    g = function(svgDocument, id)
        local newG = xmlCreateChild(svgDocument, "g")
        xmlNodeSetAttribute(newG, "id", id)
        dgsSVGMarkUpdate(svgDocument)
        return newG
    end,
    use = function(svgDocument, ...)
        local newUse = xmlCreateChild(svgDocument, "use")
        local useID, x, y = ...
        local href = svgSetHRef(useID)
        xmlNodeSetAttribute(newUse, "xlink:href", href)
        if x and y then
            xmlNodeSetAttribute(newUse, "x", x)
            xmlNodeSetAttribute(newUse, "y", y)
        end
        dgsSVGMarkUpdate(svgDocument)
        return newUse
    end,
}

function dgsSVGNodeSetAttribute(svgEle, attr, ...)
    local svgType = xmlNodeGetName(svgEle)
    local handleFunction = SVGElementAttribute[svgType] and SVGElementAttribute[svgType][attr] or SVGElementAttribute.default[attr]
    local result = ...
    if handleFunction and handleFunction.set then
        if select("#", ...) ~= 1 or type(result) ~= "string" then
            result = handleFunction.set(...)
        end
    end
    xmlNodeSetAttribute(svgEle, attr, result)
    dgsSVGMarkUpdate(svgEle)
    return true
end

function dgsSVGNodeSetAttributes(svgEle, attributeWithData)
    if type(svgEle) == "table" then
        for i = 1, #svgEle do dgsSVGNodeSetAttributes(svgEle[i], attributeWithData) end
    end
    local svgType = xmlNodeGetName(svgEle)
    for attr, data in pairs(attributeWithData) do
        local handleFunction = SVGElementAttribute[svgType] and SVGElementAttribute[svgType][attr] or SVGElementAttribute.default[attr]
        local result = data
        if handleFunction and handleFunction.set then
            if type(data) == "table" then
                result = handleFunction.set(unpack(data))
            else
                result = handleFunction.set(data)
            end
        end
        xmlNodeSetAttribute(svgEle, attr, result)
    end
    dgsSVGMarkUpdate(svgEle)
    return true
end

function dgsSVGNodeGetAttribute(svgEle, attr, ...)
    local svgType = xmlNodeGetName(svgEle)
    local handleFunction = SVGElementAttribute[svgType] and SVGElementAttribute[svgType][attr] or SVGElementAttribute.default[attr]
    local result = xmlNodeGetAttribute(svgEle, attr)
    if handleFunction and handleFunction.get and result then
        result = handleFunction.get(result, ...)
    end
    return result
end

function dgsSVGNodeGetAttributes(svgEle, attributes)
    local svgType = xmlNodeGetName(svgEle)
    local ret = {}
    if not attributes then
        local attrs = xmlNodeGetAttributes(svgEle)
        for attr, result in pairs(attrs) do
            local handleFunction = SVGElementAttribute[svgType] and SVGElementAttribute[svgType][attr] or SVGElementAttribute.default[attr]
            if handleFunction and handleFunction.get and result then
                ret[attr] = handleFunction.get(result)
            end
        end
    else
        for i, attr in ipairs(attributes) do
            local result = xmlNodeGetAttribute(svgEle, attr)
            local handleFunction = SVGElementAttribute[svgType] and SVGElementAttribute[svgType][attr] or SVGElementAttribute.default[attr]
            if handleFunction and handleFunction.get and result then
                ret[attr] = handleFunction.get(result)
            end
        end
    end
    return ret
end

function dgsSVGCreateNode(svgDoc, eleType, ...)
    if SVGNodeCreation[eleType] then
        return SVGNodeCreation[eleType](svgDoc, ...)
    end
    return false
end

dgsSVGDestroyNode = xmlDestroyNode

function dgsSVGCopyNodeContent(svgNode, xmlNode)
    xmlNodeSetValue(xmlNode, xmlNodeGetValue(svgNode))
    for k, v in pairs(xmlNodeGetAttributes(svgNode)) do
        xmlNodeSetAttribute(xmlNode, k, v)
    end
    local svgChildren = xmlNodeGetChildren(svgNode)
    for i = 1, #svgChildren do
        local xmlChild = xmlCreateChild(xmlNode, xmlNodeGetName(svgChildren[i]))
        dgsSVGCopyNodeContent(svgChildren[i], xmlChild)
    end
end

function dgsSVGGetRawDocument(svgDoc)
    local svgDocType = dgsGetType(svgDoc)
    if svgDocType == "svg" then
        local state = dgsSVGState[svgDoc]
        return dgsSVGGetRawDocument(state and state.document or svgGetDocumentXML(svgDoc))
    elseif svgDocType == "xml-node" then
        -- XML 节点：写到临时文件再读回，得到序列化字符串
        local fName = "tmpSVG" .. getTickCount() .. ".xml"
        local f = xmlCreateFile(fName, xmlNodeGetName(svgDoc))
        dgsSVGCopyNodeContent(svgDoc, f)
        xmlSaveFile(f)
        f = fileOpen(fName)
        local content = fileRead(f, fileGetSize(f))
        fileClose(f)
        fileDelete(fName)
        return content
    end
    return false
end

------ SVG Util

svgGetColor = function(value, retType)
    if not value then value = "#ffffff" end
    retType = retType and string.lower(retType) or "raw"
    if retType == "raw" then return value end
    value = string.gsub(value, "%s+", " ")
    if string.sub(value, 1, 1) == "#" then
        if retType == "rgb" then
            return {getColorFromString(value)}
        elseif retType == "number" then
            return tonumber("0x" .. string.sub(value, 2))
        end
    elseif string.sub(value, 1, 3) == "rgb" then
        local r, g, b = string.match(value, "(%d+),(%d+),(%d+)")
        if retType == "rgb" then
            return {r, g, b}
        elseif retType == "number" then
            return r * 0x10000 + g * 0x100 + b
        end
    end
    return value
end

svgSetColor = function(...)
    local arguments = select("#", ...)
    if arguments == 1 then
        local color = ...
        if type(color) == "number" then
            return string.format("#%.6x", color % 0x1000000)
        end
        if tonumber("0x" .. color) then
            return string.format("#%.6x", color)
        else
            return color
        end
    elseif arguments == 3 then
        return string.format("#%.2x%.2x%.2x", ...)
    end
    return nil
end

svgSetHRef = function(ref)
    if string.sub(ref, 1, 1) ~= "#" then
        return "#" .. ref
    end
    return ref
end

svgGetHRef = function(value, retType)
    retType = retType and string.lower(retType) or "raw"
    if retType == "raw" then return value end
    return string.sub(value, 2)
end

svgGetCoordinate = function(value, retType)
    retType = retType and string.lower(retType) or "raw"
    if retType == "raw" then return value end
    value = string.gsub(value, "%s+", " ")
    local coord = string.match(value, "(%d+)")
    return coord
end

svgSetPoints = function(...)
    local argCount = select("#", ...)
    if argCount == 1 then
        local points = ...
        if type(points) == "string" then
            return points
        elseif type(points) == "table" and #points % 2 == 0 then -- Even number
            local pointsTmp = {}
            for i = 1, #points, 2 do
                pointsTmp[#pointsTmp + 1] = points[i] .. "," .. points[i + 1]
            end
            return table.concat(pointsTmp, " ")
        end
    elseif argCount % 2 == 0 then -- There should be scripter's mistake if the count of arguments is an odd number..
        local points = {...}
        local pointsTmp = {}
        for i = 1, argCount, 2 do
            pointsTmp[#pointsTmp + 1] = points[i] .. "," .. points[i + 1]
        end
        return table.concat(pointsTmp, " ")
    elseif argCount == 0 then
        return ""
    end
    return ...
end

svgGetPoints = function(value, retType)
    retType = retType and string.lower(retType) or "raw"
    if retType == "raw" then return value end
    if retType == "table" then
        local points = {}
        for x, y in string.gmatch(value, "(%d+)%D+(%d+)") do
            points[#points + 1] = x
            points[#points + 1] = y
        end
        return points
    end
    return value
end

local svgPathParaCount = {m = 2, l = 2, h = 1, v = 1, c = 6, s = 4, q = 4, t = 2, a = 7, z = 0}
svgGetPath = function(value, retType)
    retType = retType and string.lower(retType) or "raw"
    if retType == "raw" then return value end
    if retType == "table" then
        local cmds = {index = 0}
        repeat
            cmds.index = cmds.index + 1
            _, cmds.index = string.find(value, "%a", cmds.index)
            if cmds.index then
                local cmd = string.sub(value, cmds.index, cmds.index)
                local lCMD = cmd:lower()
                local parameters = {}
                if svgPathParaCount[lCMD] > 0 then
                    parameters = {string.match(value, "[%s%;%,]*(%-?%d*%.?%d+)" .. string.rep("[%s%;%,]+(%-?%d*%.?%d+)", svgPathParaCount[lCMD] - 1), cmds.index)}
                end
                table.insert(parameters, 1, cmd)
                cmds[#cmds + 1] = parameters
            end
        until(not cmds.index)
        return cmds
    end
    return value
end

svgSetPath = function(path)
    local pathType = type(path)
    if pathType == "string" then
        return path
    elseif pathType == "table" then
        local pathData = ""
        for i = 1, #path do
            pathData = pathData .. table.concat(path[i], " ") .. " "
        end
        return pathData
    end
    return nil
end

svgToStyle = function(t)
    local style = ""
    for k, v in pairs(t) do
        style = style .. k .. ":" .. v .. ";"
    end
    return style
end

svgFromStyle = function(s)
    local t = string.split(s, ";")
    local nTab = {}
    for i = 1, #t do
        local pair = string.split(t[i], ":")
        if #pair == 2 then
            nTab[pair[1]] = pair[2]
        end
    end
    return nTab
end

SVGElementAttribute = {
    svg = {
        viewBox = {
            get = function(value)
                return string.split(string.gsub(value, "%s+", " "), " ")
            end,
            set = function(...)
                if select("#", ...) == 4 then
                    local x, y, w, h = ...
                    return x .. " " .. y .. " " .. w .. " " .. h
                else
                    return ...
                end
            end,
        },
    },
    default = {
        accumulate = nil,
        fill = {
            get = svgGetColor,
            set = svgSetColor,
        },
        stroke = {
            get = svgGetColor,
            set = svgSetColor,
        },
        ["stroke-width"] = {
            get = svgGetCoordinate,
        },
        ["xlink:href"] = {
            get = svgGetHRef,
            set = svgSetHRef,
        },
    },
    polygon = {
        points = {
            get = svgGetPoints,
            set = svgSetPoints,
        }
    },
    polyline = {
        points = {
            get = svgGetPoints,
            set = svgSetPoints,
        }
    },
    path = {
        d = {
            get = svgGetPath,
            set = svgSetPath,
        }
    },
}

--[[
================================================================================
注册为可绘制插件。

dgsGetPluginType(svg) 对原生 svg element 回退到 dgsTypeOf(svg) = "svg"，
所以这里注册名是 "svg"（老版 dgsCustomTexture 里是 "dgs-dxsvg"）。
新版 dgsDrawImage / dgsDrawImageSection 调用 drawer 时第 5~8 参数固定传 nil，
u/v/usize/vsize 恒 nil → 走 dxDrawImage 整图分支；保留 u/v 判断是为将来
dgsDrawImageSection 传 section 参数时能无缝兼容。
]]
dgsRegisterCustomTexture("svg", function(posX, posY, width, height, u, v, usize, vsize, drawable, rotation, rotationX, rotationY, color, postGUI, isInRndTgt)
    local svg = drawable
    if u and v and usize and vsize then
        dxDrawImageSection(posX, posY, width, height, u, v, usize, vsize, svg, rotation, rotationX, rotationY, color, postGUI)
    else
        dxDrawImage(posX, posY, width, height, svg, rotation, rotationX, rotationY, color, postGUI)
    end
    return true
end)
