--[[
================================================================================
Debug layer: /debugdgs [0|1|2|3], style follows DGS 3
================================================================================

  1  left: version, memory, per-frame time, mouse and focus, element counts per type and per resource
  2  plus top center: the element under the mouse's position, size, parent, and a box around it
     left-click once to keep inspecting this element; click empty space to cancel
  3  disabled elements can be selected too; it writes which file and line created each element from then on

Differences from DGS 3: text is reassembled only every 0.1 seconds, and the time shown is the average over that interval.
When the old dgs is also installed, /debugdgs responds in both, and this left panel shifts right; /debugdgs4 controls only this set.
This file loads on first use.
]]

local REFRESH = 100         -- How many milliseconds between reassembling text
local LINE = 15
local GREEN, YELLOW, RED = "#00FF00", "#FFFF00", "#FF0000"
local screenW, screenH = guiGetScreenSize()

local mode, pinned = nil, nil
local blocks = {}           -- { text, text without color codes, x, y }
local nextRefresh = 0
local frames, updateMs, drawMs, painted, since = 0, 0, 0, 0, 0      -- Accumulated since the last refresh

local function write(x, y, lines)
    local text = table.concat(lines, "\n")
    blocks[#blocks + 1] = { text, (text:gsub("#%x%x%x%x%x%x", "")), x, y }
end

local function typeName(element) return dgsGetPluginType(element.dt.element) or tostring(element.dt.type) end
local function short(value) return ("%.2f"):format(value or 0):gsub("%.?0+$", "") end
local function show(element) return element and element.dt.valid and ("%s (#%s)"):format(typeName(element), element.dt.uid) or "None" end

-- name -> { total, currently shown }, sorted by count descending
local function tally()
    local total, visible, types, resources = 0, 0, {}, {}
    local function add(list, key, shown)
        local entry = list[key]
        if not entry then
            entry = { key, 0, 0 }
            list[key], list[#list + 1] = entry, entry
        end
        entry[2], entry[3] = entry[2] + 1, entry[3] + (shown and 1 or 0)
    end
    for _, element in pairs(gElements) do
        local dt = element.dt
        if dt.valid and not dt.detached then
            local shown = dt.cache and dt.cache.visible
            total, visible = total + 1, visible + (shown and 1 or 0)
            add(types, typeName(element), shown)
            add(resources, dt.ownerResource and getResourceName(dt.ownerResource) or "?", shown)
        end
    end
    local function more(a, b) return a[2] > b[2] or a[2] == b[2] and a[1] < b[1] end
    table.sort(types, more)
    table.sort(resources, more)
    return total, visible, types, resources
end

local function writeOverview(now)
    local old = getResourceFromName("dgs")
    local left = old and old ~= resource and getResourceState(old) == "running" and 600 or 0
    local top = screenH * 0.4
    local n, state, mouse = math.max(frames, 1), gElementState, gInputState.mousePos
    local all = (updateMs + drawMs) / n
    local x, y = getCursorPosition()
    write(left + 5, top - 175, {
        ("DGS 4 (%s) | Free VMemory: %dM"):format(getResourceName(resource), dxGetStatus().VideoMemoryFreeForMTA),
        ("Memory used: %.2fK"):format(collectgarbage("count")),
        ("%sCPU Time(All-Update-Draw): %.2fms-%.2fms-%.2fms"):format(all <= 8 and GREEN or all <= 20 and YELLOW or RED, all, updateMs / n, drawMs / n),
    })
    write(left + 10, top - 130, {
        "Cursor Pos On Screen: " .. (x and ("%d,%d"):format(x * screenW, y * screenH) or "Hidden"),
        "Cursor Pos DGS: " .. (x and ("%d,%d"):format(mouse.x, mouse.y) or "Hidden"),
        "Focused:", "Enter:", "Click L:", "Click M:", "Click R:",
    })
    write(left + 80, top - 100, { show(state.focused), show(state.hovered), show(state.clickCandidates.left), show(state.clickCandidates.middle), show(state.clickCandidates.right) })

    local total, visible, types, resources = tally()
    write(left + 10, top - 25, { GREEN .. "Rendering: " .. visible, YELLOW .. "Created: " .. total })
    local counts, names = {}, {}
    for i = 1, math.min(#types, math.floor((screenH - top) / LINE) - 2) do counts[i], names[i] = types[i][2], types[i][1] end
    write(left + 15, top + 5, counts)
    write(left + 50, top + 5, names)

    local right = {
        ("FPS: %.0f | Repainted: %.1f per frame"):format(frames * 1000 / math.max(now - since, 1), painted / n),
        "Running Animations: " .. dgsCountAnimations(),
    }
    local orphans = #dgsGetOrphanElements()
    if orphans > 0 then right[#right + 1] = ("%sNot in the tree: %d"):format(RED, orphans) end
    for i = 1, #gDGSBootErrors do right[#right + 1] = RED .. "Failed to load: " .. gDGSBootErrors[i].path end
    right[#right + 1] = "Resource Elements: " .. GREEN .. "Rendering #FFFFFF/ " .. YELLOW .. "Created"
    for i = 1, #resources do
        right[#right + 1] = ("%s : %s%d#FFFFFF/%s%d"):format(resources[i][1], GREEN, resources[i][3], YELLOW, resources[i][2])
    end
    write(left + 300, top - 130, right)
end

local function writeElement(element)
    local center, handle = screenW * 0.5, element.dt.element
    write(center - 200, 10, { element.dt.enabled and "Enabled" or "Disabled", pinned and "Pinned" or nil })
    local absX, absY = dgsGetPosition(handle, false)
    local absW, absH = dgsGetSize(handle, false)
    if absX and absW then
        local relX, relY = dgsGetPosition(handle, true)
        local relW, relH = dgsGetSize(handle, true)
        write(center - 100, 10, {
            "ABS X: " .. short(absX), "ABS Y: " .. short(absY), ("RLT X: %.4f"):format(relX or 0), ("RLT Y: %.4f"):format(relY or 0),
            "ABS W: " .. short(absW), "ABS H: " .. short(absH), ("RLT W: %.4f"):format(relW or 0), ("RLT H: %.4f"):format(relH or 0),
        })
    end
    local parents, item = {}, element
    while item do
        local trace = mode == "3" and " " .. (item.dt.createdAt or "untraceable") or ""
        table.insert(parents, 1, ("↑%s(%s)%s"):format(typeName(item), tostring(item.dt.element), trace))
        item = item.parent
    end
    table.insert(parents, 1, ("DGS Root(%s)"):format(tostring(resourceRoot)))
    write(center + 90, 10, { "Parent List:" })
    write(center + 100, 25, parents)
end

local function find()
    if pinned and pinned.dt.valid then return pinned end
    pinned = nil
    if not isCursorShowing() then return nil end
    gHitDisabled = mode == "3"
    local element = dgsFindElementAt(gInputState.mousePos.screenX or 0, gInputState.mousePos.screenY or 0)
    gHitDisabled = false
    return element
end

local function outline(element, now)
    local cache = element.dt.cache
    if not cache or not cache.position or not cache.size then return end
    local x, y = dgsToScreen(element, cache.position.x, cache.position.y)
    local x2, y2 = dgsToScreen(element, cache.position.x + cache.size.w, cache.position.y + cache.size.h)
    local enabled = element.dt.enabled
    local color = tocolor(dgsHSVToRGB(now % 3600 / 5, enabled and 100 or 0, enabled and 80 or 50))
    local size = math.sin(now / 500 % 2 * math.pi) * 2 + 4
    dxDrawRectangle(x - size, y - size, x2 - x + size * 2, size, color, true)
    dxDrawRectangle(x - size, y2, x2 - x + size * 2, size, color, true)
    dxDrawRectangle(x - size, y, size, y2 - y, color, true)
    dxDrawRectangle(x2, y, size, y2 - y, color, true)
end

-- Called by main.lua after each frame is drawn: how many milliseconds update and draw took
local function afterRender(updateTime, drawTime)
    local now = getTickCount()
    frames, updateMs, drawMs, painted = frames + 1, updateMs + updateTime, drawMs + drawTime, painted + gRenderStats.elementsPainted
    local element = mode ~= "1" and find() or nil
    if element then outline(element, now) end
    if now >= nextRefresh then
        blocks, nextRefresh = {}, now + REFRESH
        writeOverview(now)
        if element then writeElement(element) end
        frames, updateMs, drawMs, painted, since = 0, 0, 0, 0, now
    end
    for i = 1, #blocks do
        local text, plain, x, y = unpack(blocks[i])
        dxDrawText(plain, x + 1, y + 1, screenW, screenH, 0xFF000000, 1, "default", "left", "top", false, false, true)
        dxDrawText(text, x, y, screenW, screenH, 0xFFFFFFFF, 1, "default", "left", "top", false, false, true, true)
    end
end

local function onClick(button, state)
    if button ~= "left" or state ~= "down" or mode == "1" then return end
    pinned = nil
    pinned = find()
end

-- Toggle if omitted. Returns the current mode, nil when off
function dgsSetDebugMode(new)
    if new == nil then new = mode and "0" or "1" end
    if new ~= "2" and new ~= "3" then new = new ~= "0" and "1" or nil end
    if (new == "3") ~= (mode == "3") then dgsSetDebugTracerEnabled(new == "3") end
    if new and not mode then addEventHandler("onClientClick", root, onClick) end
    if mode and not new then removeEventHandler("onClientClick", root, onClick) end
    mode, pinned, blocks, nextRefresh = new, nil, {}, 0
    frames, updateMs, drawMs, painted, since = 0, 0, 0, 0, getTickCount()
    gAfterRender = new and afterRender or nil
    return new
end
