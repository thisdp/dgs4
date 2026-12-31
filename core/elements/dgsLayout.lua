--[[
Layout container: draws nothing itself, only lays out the elements inside.

Three usage layers, which can be mixed:
  · DGS3: dgsCreateLayout(x, y, w, h, "horizontal" / "vertical"), spacing spacing, sorted by priority high to low, container size follows content
  · CSS flex: direction, wrap, justify-content, align-items, align-content, gap, padding,
    each element can set flex (flexGrow / flexShrink / flexBasis), alignSelf, order, margin
  · CSS grid: columns / rows as 3, "100px 1fr 2fr", "repeat(3, 1fr)", "repeat(auto-fill, 80px)",
    each element can set gridColumn / gridRow (2, "2 / 4", "span 2"), justifySelf, alignSelf
  You can also write your own layout: layout:setArranger(function(items, w, h, layout) … end)

The result is placed in each element's dt.place = { x, y, width, height }; the element's own position / size is not changed, so it keeps its original size when taken out.
Only elements whose position or size really changed are updated, so changing a button's text does not repaint the whole row.

Where it differs from CSS (all to avoid changing existing DGS habits):
  · By default items do not shrink when out of space; set flexShrink
  · row-reverse / column-reverse / wrap-reverse only reverse the order; layout still starts from the left/top
  · align-items: stretch fills elements that have a fixed height
]]

local max, min, floor = math.max, math.min, math.floor
local AUTO = { u = 1 }

local function lookup(list)
    local map = {}
    for _, name in ipairs(list) do map[name] = name end
    map.start, map["end"], map.left, map.right, map.top, map.bottom = "flex-start", "flex-end", "flex-start", "flex-end", "flex-start", "flex-end"
    return map
end
local ITEM = lookup({ "flex-start", "center", "flex-end", "stretch" })                                        -- How elements are placed inside the cell
local SPACE = lookup({ "flex-start", "center", "flex-end", "space-between", "space-around", "space-evenly", "stretch" })     -- How extra space is distributed
local DIRECTION = { row = "row", ["row-reverse"] = "row-reverse", column = "column", ["column-reverse"] = "column-reverse",
    horizontal = "row", vertical = "column" }
local WRAP = { nowrap = "nowrap", wrap = "wrap", ["wrap-reverse"] = "wrap-reverse", [true] = "wrap", [false] = "nowrap" }
local SHORT = { ["flex-start"] = "start", ["flex-end"] = "end" }

-- There is free space to distribute among count items: return leading space and extra space between each pair
local function distribute(how, free, count)
    if how == "center" then return free / 2, 0 end
    if how == "flex-end" then return free, 0 end
    if free <= 0 then return 0, 0 end
    if how == "space-between" then return 0, count > 1 and free / (count - 1) or 0 end
    if how == "space-around" then return free / count / 2, free / count end
    if how == "space-evenly" then return free / (count + 1), free / (count + 1) end
    return 0, 0
end

local function put(child, x, y, w, h)
    local dt = child.dt
    local place = dt.place
    if not place then
        dt.place = { x, y, w, h }
    elseif place[1] ~= x or place[2] ~= y or place[3] ~= w or place[4] ~= h then
        place[1], place[2], place[3], place[4] = x, y, w, h
    else
        return
    end
    dt.isDirty = true
end

local function alignOne(how, free) return how == "center" and free / 2 or how == "flex-end" and free or 0 end

-- Four sides: 10, { left, top, right, bottom }, or CSS syntax "10 20" (top/bottom, left/right), "top right bottom left"
local function parseSides(value)
    if type(value) == "number" then return { value, value, value, value } end
    if type(value) == "table" then return { value[1] or 0, value[2] or 0, value[3] or 0, value[4] or 0 } end
    if type(value) ~= "string" then return nil end
    local n = {}
    for part in value:gmatch("%S+") do n[#n + 1] = dgsCSSParseLength(part) or 0 end
    if #n == 0 then return nil end
    local top, right = n[1], n[2] or n[1]
    return { n[4] or right, top, right, n[3] or top }
end

-- Grid line: 2, "2 / 4", "span 2", "2 / span 3", { start cell, span }  →  start cell (nil if not written), span
local function parseSpan(value)
    if type(value) == "number" then return { value, 1 } end
    if type(value) == "table" then return { value[1], value[2] or 1 } end
    if type(value) ~= "string" then return nil end
    local from, to = value:match("^%s*(.-)%s*/%s*(.-)%s*$")
    from = from or value
    local start, span = tonumber(from), tonumber(from:match("span%s+(%d+)"))
    if to then
        local finish = tonumber(to)
        span = tonumber(to:match("span%s+(%d+)")) or finish and start and max(1, finish - start) or span
    end
    return { start, span or 1 }
end

-- Widths of one row of cells: "100px 1fr auto", "repeat(3, 1fr)", 3, { 100, "1fr" }  →  { each cell spec…, fill = auto count }
local function parseTracks(value)
    if value == nil or value == false or value == "auto" then return nil end
    local out = {}
    if type(value) == "number" then
        for i = 1, max(1, floor(value)) do out[i] = { u = 4, v = 1 } end
        return out
    end
    local function add(text)
        for _, part in ipairs(dgsCSSSplitTopLevel(text:gsub("%s+", " "), " ")) do
            if part ~= "" then out[#out + 1] = dgsCSSParseUnit(part) end
        end
    end
    if type(value) == "table" then
        for i, one in ipairs(value) do out[i] = dgsCSSParseUnit(one) end
        return out
    end
    local at = 1
    while at <= #value do
        local from, to, inside = value:find("repeat%s*(%b())", at)
        local count, inner = (inside or ""):match("^%(%s*([%w%-]+)%s*,%s*(.-)%s*%)$")
        if from and not count then return nil end
        add(value:sub(at, (from or #value + 1) - 1))
        if not from then break end
        if tonumber(count) then
            for _ = 1, tonumber(count) do add(inner) end
        else
            add(inner)
            out.fill = true
        end
        at = to + 1
    end
    return out[1] and out or nil
end

local function byOrder(a, b)
    local x, y = a.dt.order or 0, b.dt.order or 0
    if x ~= y then return x < y end
    return a.dt.flow.index < b.dt.flow.index
end

local function byPriority(a, b)
    local x, y = a.dt.sortPriority or 0, b.dt.sortPriority or 0
    if x ~= y then return x > y end
    return a.dt.flow.index < b.dt.flow.index
end

--[[
Distribute free space on the main axis proportionally (can be negative). Items exceeding their own min/max are fixed first, then the rest is distributed again, like CSS's algorithm.
info.main starts from info.base and is changed to the distributed size
]]
local function resolveLine(items, first, last, free, side, whole)
    local growing = free > 0
    for i = first, last do items[i].dt.flow.fixed = false end
    for _ = first, last do
        local total, grow = 0, 0
        for i = first, last do
            local info = items[i].dt.flow
            if not info.fixed then
                grow = grow + info.grow
                total = total + (growing and info.grow or info.shrink * info.base)
            end
        end
        if total <= 0 then return end
        local share = growing and grow < 1 and free * grow or free         -- If the sum is under 1, only distribute that much
        local over = 0
        for i = first, last do
            local item = items[i]
            local dt = item.dt
            local info = dt.flow
            if not info.fixed then
                local want = info.base + share * (growing and info.grow or info.shrink * info.base) / total
                local low, high = item:getLimit(dt.minSize, side, whole) or 0, item:getLimit(dt.maxSize, side, whole)
                local real = max(high and min(want, high) or want, low)
                info.main, info.over = real, real - want
                over = over + real - want
            end
        end
        local again = false
        for i = first, last do
            local info = items[i].dt.flow
            if not info.fixed and info.over ~= 0 and (over == 0 or (over > 0) == (info.over > 0)) then
                info.fixed, again = true, true
                free = free - (info.main - info.base)
            end
        end
        if not again then return end
    end
end

class "dgsLayout" { extends = { dgsElement2D },
    dgsLayout = function(self, parent, x, y, w, h, layoutType)
        dgsElement2D.dgsElement2D(self, "dgs-layout")
        local dt = self.dt
        dt.items = {}                       -- In the order they were added (or by priority if set), unrelated to the children's layer order
        dt.flowList, dt.lines, dt.taken = {}, {}, {}        -- Tables reused during layout
        dt.gap = { 5, 5 }                   -- { between rows, between columns }, like CSS gap: row first, then column
        dt.padding = { 0, 0, 0, 0 }         -- { left, top, right, bottom }
        dt.sizeMode = "fixed"
        dt.alignment = { horizontal = "flex-start", vertical = "flex-start" }     -- Used by horizontal / vertical / grid
        dt.flex = { direction = "row", wrap = "nowrap", justify = nil, align = "stretch", content = "stretch" }
        dt.columns, dt.columnTracks, dt.rowTracks = 3, parseTracks(3), nil
        dt.hideInvisible, dt.autoUpdate, dt.childOutsideHit = false, true, true
        w, h = w or 300, h or 200
        dt.given = { type(w) == "number" and w or 300, type(h) == "number" and h or 200 }      -- When size follows content, percentages are computed from the size at creation
        self:setPosition(x or 0, y or 0)
        self:setSize(w, h)
        dt.layoutType = "vertical"
        self:setLayoutType(layoutType or "vertical")
        self:setParent(parent)
        return self
    end,

    -- ==================== Who is inside ====================

    onChildAdded = function(self, child)
        if child.dt.internalPart then return end
        local items = self.dt.items
        items[#items + 1] = child
        self:sortItems()
        if self.dt.fitContent then self:setSizeMode("auto") end
        self:markDirty()
    end,

    onChildRemoved = function(self, child)
        local i = table.find(self.dt.items, child)
        if not i then return end
        table.remove(self.dt.items, i)
        child.dt.place, child.dt.flow = nil, nil
        if self.dt.fitContent then self:setSizeMode("auto") end
        self:markDirty()
    end,

    onChildDirty = function(self) if self.dt.autoUpdate then self:markDirty() end end,

    getItemIndex = function(self, child) return table.find(self.dt.items, child) or false end,

    setItemSortPriority = function(self, child, priority)
        child.dt.sortPriority = priority or nil
        self:sortItems()
        self:markDirty()
        return true
    end,

    -- Larger priority comes first; equal priorities keep their original order
    sortItems = function(self)
        local items, needed = self.dt.items, false
        for i = 1, #items do
            local dt = items[i].dt
            dt.flow = dt.flow or {}
            dt.flow.index = i
            if i > 1 and (dt.sortPriority or 0) > (items[i - 1].dt.sortPriority or 0) then needed = true end
        end
        if needed then table.sort(items, byPriority) end
    end,

    -- Elements to lay out this time: skip those with ignoreLayout, sorted by order
    collect = function(self)
        local dt = self.dt
        local items, list, n, sorted, last = dt.items, dt.flowList, 0, true, nil
        for i = 1, #items do
            local child = items[i]
            local cd = child.dt
            if not cd.ignoreLayout and not (dt.hideInvisible and not cd.visible) then
                n = n + 1
                list[n] = child
                cd.flow.index = i
                local order = cd.order or 0
                if last and order < last then sorted = false end
                last = order
            elseif cd.place then
                cd.place, cd.isDirty = nil, true
            end
        end
        for i = n + 1, #list do list[i] = nil end
        if not sorted then table.sort(list, byOrder) end
        return list, n
    end,

    -- ==================== Layout ====================

    markDirty = function(self)
        self.dt.natural = nil
        dgsElement2D.markDirty(self)
    end,

    update = function(self)
        local cache = self.dt.cache
        local x, y = cache.exactX, cache.exactY
        local changed, onlyMoved = self:layout()
        if onlyMoved and x then
            self:moveChildren(cache.exactX - x, cache.exactY - y)
            changed = false
        end
        if self.dt.autoUpdate or not self.dt.arranged then self:placeItems() end
        self:updateChildren(changed)
    end,

    -- Relayout at the current size (after autoUpdate is off, call refresh yourself)
    placeItems = function(self)
        local cache = self.dt.cache
        self.dt.arranged = true
        self:compute(cache.exactW, cache.exactH, true)
    end,
    refresh = function(self)
        self.dt.arranged = false
        self:markDirty()
        return true
    end,

    -- How big the content is. When w is fixed, wrap by it
    getNaturalSize = function(self, w, h)
        local dt = self.dt
        if w or h then return self:compute(w, h) end
        if not dt.natural then dt.natural = { self:compute() } end
        return dt.natural[1], dt.natural[2]
    end,

    wantedSize = function(self, parentW, parentH)
        local size = self.dt.size
        local autoW, autoH = type(size.w) == "table" and size.w.u == 1, type(size.h) == "table" and size.h.u == 1
        if not autoW and not autoH then return dgsElement2D.wantedSize(self, parentW, parentH) end
        local w = not autoW and self:resolveValue(size.w, parentW, "w") or nil
        local h = not autoH and self:resolveValue(size.h, parentH, "h") or nil
        local contentW, contentH = self:getNaturalSize(w, h)
        return self:clampSize(w or contentW, h or contentH, parentW, parentH)
    end,

    -- How tall after the width is fixed. If the height is hardcoded, return nil
    measureHeight = function(self, w)
        local h = self.dt.size.h
        if type(h) ~= "table" or h.u ~= 1 then return nil end
        local _, contentH = self:getNaturalSize(w)
        return contentH
    end,

    -- If w, h are not given, content decides. Returns the size of the whole container; commit writes positions to each element
    compute = function(self, w, h, commit)
        local dt = self.dt
        local pad = dt.padding
        local padX, padY = pad[1] + pad[3], pad[2] + pad[4]
        local innerW, innerH = w and max(0, w - padX), h and max(0, h - padY)
        local items, n = self:collect()
        local kind = dt.layoutType
        local contentW, contentH = 0, 0
        if dt.arranger then
            contentW, contentH = self:computeCustom(items, n, innerW, innerH, commit)
        elseif kind == "absolute" then
            for i = 1, n do
                local child = items[i]
                local position = child.dt.position
                local cw, ch = child:wantedSize(innerW or dt.given[1], innerH or dt.given[2])
                local x, y = child:resolveValue(position.x, innerW or dt.given[1], "x"), child:resolveValue(position.y, innerH or dt.given[2], "y")
                if commit then put(child, pad[1] + x, pad[2] + y, cw, ch) end
                contentW, contentH = max(contentW, x + cw), max(contentH, y + ch)
            end
        elseif n == 0 then
            contentW, contentH = 0, 0
        elseif kind == "grid" then
            contentW, contentH = self:computeGrid(items, n, innerW, innerH, commit)
        elseif kind == "flex" then
            local flex = dt.flex
            contentW, contentH = self:computeFlex(items, n, innerW, innerH, commit, flex.direction, flex.wrap, flex.justify, flex.align)
        else
            local across, down = dt.alignment.horizontal, dt.alignment.vertical
            if kind == "horizontal" then
                contentW, contentH = self:computeFlex(items, n, innerW, innerH, commit, "row", "nowrap", across, down)
            else
                contentW, contentH = self:computeFlex(items, n, innerW, innerH, commit, "column", "nowrap", down, across)
            end
        end
        return contentW + padX, contentH + padY
    end,

    computeFlex = function(self, items, n, innerW, innerH, commit, direction, wrap, justify, align)
        local dt = self.dt
        local isRow = direction == "row" or direction == "row-reverse"
        local innerMain, innerCross = innerW, innerH
        if not isRow then innerMain, innerCross = innerH, innerW end
        local gapMain, gapCross = dt.gap[isRow and 2 or 1], dt.gap[isRow and 1 or 2]
        local wholeW, wholeH = innerW or dt.given[1], innerH or dt.given[2]
        local axis, side = isRow and "w" or "h", isRow and 1 or 2
        local oneLine = wrap == "nowrap" or not innerMain

        -- 1. How big each element wants to be
        for i = 1, n do
            local child = items[i]
            local cd = child.dt
            local info, margin = cd.flow, cd.margin
            local left, top, right, bottom = 0, 0, 0, 0
            if margin then left, top, right, bottom = margin[1], margin[2], margin[3], margin[4] end
            if isRow then
                info.before, info.after, info.crossBefore, info.crossAfter = left, right, top, bottom
            else
                info.before, info.after, info.crossBefore, info.crossAfter = top, bottom, left, right
            end
            info.align = cd.alignSelf or align
            local w, h = child:wantedSize(wholeW, wholeH)
            if not isRow and oneLine and innerCross and info.align == "stretch" then
                w = max(0, innerCross - left - right)
                h = child.measureHeight and child:measureHeight(w) or h
            end
            local main, cross = isRow and w or h, isRow and h or w
            info.grow, info.shrink = cd.flexGrow or 0, cd.flexShrink or 0
            local own, basis = cd.size[axis], cd.flexBasis
            if type(own) == "table" and own.u == 4 and not basis then            -- Size specified as "2fr": equivalent to flex: 2 1 0
                info.grow, info.shrink, main = own.v, 1, 0
            elseif basis and not (type(basis) == "table" and basis.u == 1) then
                main = child:resolveValue(basis, isRow and wholeW or wholeH, axis)
            end
            local acrossSize = cd.size[isRow and "h" or "w"]
            if type(acrossSize) == "table" and acrossSize.u == 4 then info.align = "stretch" end
            info.base, info.main, info.cross, info.wanted = main, main, cross, isRow and w or h
        end

        -- 2. Break into lines; distribute extra (or missing) space within each line
        local lines, count = dt.lines, 0
        local first, used = 1, 0
        for i = 1, n + 1 do
            local info = items[i] and items[i].dt.flow
            local need = info and info.main + info.before + info.after or 0
            if i > n or not oneLine and i > first and used + gapMain + need > innerMain + 0.01 then
                count = count + 1
                local line = lines[count]
                if not line then line = {}; lines[count] = line end
                line.first, line.last, line.used, line.cross = first, i - 1, used, 0
                first, used = i, need
            else
                used = used + need + (i > first and gapMain or 0)
            end
        end
        local contentMain, contentCross = 0, gapCross * (count - 1)
        for l = 1, count do
            local line = lines[l]
            if innerMain and line.used ~= innerMain then
                resolveLine(items, line.first, line.last, innerMain - line.used, side, isRow and wholeW or wholeH)
                line.used = gapMain * (line.last - line.first)
                for i = line.first, line.last do
                    local info = items[i].dt.flow
                    line.used = line.used + info.main + info.before + info.after
                end
            end
            for i = line.first, line.last do
                local child = items[i]
                local info = child.dt.flow
                if isRow and info.main ~= info.wanted and child.measureHeight then
                    info.cross = child:measureHeight(info.main) or info.cross
                end
                line.cross = max(line.cross, info.cross + info.crossBefore + info.crossAfter)
            end
            contentMain, contentCross = max(contentMain, line.used), contentCross + line.cross
        end
        if not commit then return isRow and contentMain or contentCross, isRow and contentCross or contentMain end

        -- 3. How to arrange the lines
        local crossAt, crossExtra = 0, 0
        if oneLine then
            lines[1].cross = innerCross or lines[1].cross
        elseif innerCross then
            local free = innerCross - contentCross
            if dt.flex.content == "stretch" then
                if free > 0 then for l = 1, count do lines[l].cross = lines[l].cross + free / count end end
            else
                crossAt, crossExtra = distribute(dt.flex.content, free, count)
            end
        end

        -- 4. Write positions
        local pad = dt.padding
        local backwards = direction == "row-reverse" or direction == "column-reverse"
        local step, from, to = 1, 1, count
        if wrap == "wrap-reverse" then step, from, to = -1, count, 1 end
        for l = from, to, step do
            local line = lines[l]
            local at, extra = distribute(justify, (innerMain or contentMain) - line.used, line.last - line.first + 1)
            for k = 0, line.last - line.first do
                local child = items[backwards and line.last - k or line.first + k]
                local info = child.dt.flow
                local room = line.cross - info.crossBefore - info.crossAfter
                local cross = info.align == "stretch" and max(0, room) or info.cross
                local crossPosition = crossAt + info.crossBefore + alignOne(info.align, room - cross)
                local mainPosition = at + info.before
                if isRow then
                    put(child, pad[1] + mainPosition, pad[2] + crossPosition, info.main, cross)
                else
                    put(child, pad[1] + crossPosition, pad[2] + mainPosition, cross, info.main)
                end
                at = mainPosition + info.main + info.after + gapMain + extra
            end
            crossAt = crossAt + line.cross + gapCross + crossExtra
        end
        return isRow and contentMain or contentCross, isRow and contentCross or contentMain
    end,

    -- ---------- Grid ----------

    --[[
    How big each cell in a row/line is, written into out[1..count].
    axis: 1 horizontal, 2 vertical; room: total size (nil = decided by content); need(info) how big each element needs in this direction
    ]]
    sizeTracks = function(self, out, specs, count, items, n, axis, room, gap, justify)
        local fractions, autos, fixed = 0, 0, gap * (count - 1)
        local letter = axis == 1 and "w" or "h"
        for t = 1, count do
            local spec = specs and specs[t] or AUTO
            local unit = type(spec) == "table" and spec.u
            out[t] = 0
            if unit == 4 then fractions = fractions + spec.v elseif unit == 1 then autos = autos + 1
            else out[t] = self:resolveValue(spec, room or self.dt.given[axis], letter) end
        end
        local function flexible(t)
            local spec = specs and specs[t] or AUTO
            local unit = type(spec) == "table" and spec.u
            return unit == 1 or unit == 4 and not room
        end
        for pass = 1, 2 do                                  -- First look at cells spanning one, then how much spanning cells still lack
            for i = 1, n do
                local info = items[i].dt.flow
                local at, span, need = info[axis == 1 and "column" or "row"], info[axis == 1 and "columnSpan" or "rowSpan"], info.need
                if pass == 1 and span == 1 then
                    if flexible(at) then out[at] = max(out[at], need) end
                elseif pass == 2 and span > 1 then
                    local have, open = gap * (span - 1), 0
                    for t = at, at + span - 1 do have, open = have + out[t], open + (flexible(t) and 1 or 0) end
                    if need > have and open > 0 then
                        for t = at, at + span - 1 do if flexible(t) then out[t] = out[t] + (need - have) / open end end
                    end
                end
            end
        end
        for t = 1, count do fixed = fixed + out[t] end
        if fractions > 0 then
            local unit = 0
            if room then
                unit = max(0, room - fixed) / fractions
            else                                            -- No total width: set the ratio by the most crowded cell
                for t = 1, count do
                    local spec = specs[t]
                    if type(spec) == "table" and spec.u == 4 then unit, fixed = max(unit, out[t] / spec.v), fixed - out[t] end
                end
            end
            for t = 1, count do
                local spec = specs[t]
                if type(spec) == "table" and spec.u == 4 then out[t] = unit * spec.v; fixed = fixed + out[t] end
            end
        elseif room and autos > 0 and room > fixed and (justify or "stretch") == "stretch" then
            for t = 1, count do
                local spec = specs and specs[t] or AUTO
                if type(spec) == "table" and spec.u == 1 then out[t] = out[t] + (room - fixed) / autos end
            end
            fixed = room
        end
        -- Where each cell starts
        local at, extra = distribute(justify, room and room - fixed or 0, count)
        for t = 1, count do
            out[-t] = at
            at = at + out[t] + gap + extra
        end
        return fixed
    end,

    computeGrid = function(self, items, n, innerW, innerH, commit)
        local dt = self.dt
        local gapY, gapX = dt.gap[1], dt.gap[2]
        local columns, rows = dt.columnTracks, dt.rowTracks
        if columns.fill then                                -- repeat(auto-fill, …): as many cells as fit
            local size = self:resolveValue(columns[1], innerW or dt.given[1], "w")
            local fit = max(1, floor(((innerW or dt.given[1]) + gapX) / max(1, size + gapX)))
            local list = dt.filled or {}
            dt.filled = list
            for i = 1, fit do list[i] = columns[1] end
            for i = fit + 1, #list do list[i] = nil end
            columns = list
        end
        local count = #columns

        -- 1. Who goes in which cell: those with explicit row/column take it first; the rest find a free cell line by line
        local taken = dt.taken
        for key in pairs(taken) do taken[key] = nil end
        local rowCount = rows and #rows or 0
        local function free(row, column, rowSpan, columnSpan)
            for r = row, row + rowSpan - 1 do
                for c = column, column + columnSpan - 1 do if taken[(r - 1) * count + c] then return false end end
            end
            return true
        end
        for pass = 1, 2 do
            local row, column = 1, 1
            for i = 1, n do
                local cd = items[i].dt
                local info = cd.flow
                local fixedRow, fixedColumn = cd.gridRow and cd.gridRow[1], cd.gridColumn and cd.gridColumn[1]
                if (pass == 1) == (fixedRow ~= nil) then
                    local rowSpan, columnSpan = cd.gridRow and cd.gridRow[2] or 1, min(count, cd.gridColumn and cd.gridColumn[2] or 1)
                    local lastStart = count - columnSpan + 1
                    if fixedColumn then fixedColumn = max(1, min(fixedColumn, lastStart)) end
                    local r, c = fixedRow or row, fixedColumn or (fixedRow and 1 or column)
                    if fixedRow then
                        while not fixedColumn and c < lastStart and not free(r, c, rowSpan, columnSpan) do c = c + 1 end
                    elseif fixedColumn then
                        if c < column then r = r + 1 end
                        while not free(r, c, rowSpan, columnSpan) do r = r + 1 end
                    else
                        while c > lastStart or not free(r, c, rowSpan, columnSpan) do
                            c = c + 1
                            if c > lastStart then r, c = r + 1, 1 end
                        end
                    end
                    if not fixedRow then row, column = r, c end
                    for y = r, r + rowSpan - 1 do for x = c, c + columnSpan - 1 do taken[(y - 1) * count + x] = true end end
                    info.row, info.column, info.rowSpan, info.columnSpan = r, c, rowSpan, columnSpan
                    rowCount = max(rowCount, r + rowSpan - 1)
                end
            end
        end

        -- 2. Column widths, row heights
        for i = 1, n do
            local margin = items[i].dt.margin
            items[i].dt.flow.need = items[i]:wantedSize(nil, nil) + (margin and margin[1] + margin[3] or 0)
        end
        dt.columnSizes, dt.rowSizes = dt.columnSizes or {}, dt.rowSizes or {}
        local widths, heights = dt.columnSizes, dt.rowSizes
        local usedW = self:sizeTracks(widths, columns, count, items, n, 1, innerW, gapX, dt.flex.justify)
        local function span(sizes, at, howMany, gap)
            local total = gap * (howMany - 1)
            for t = at, at + howMany - 1 do total = total + sizes[t] end
            return total
        end
        local across, down = dt.alignment.horizontal, dt.alignment.vertical
        local function widthOf(child, info)
            local cd = child.dt
            local margin = cd.margin
            local cell = span(widths, info.column, info.columnSpan, gapX) - (margin and margin[1] + margin[3] or 0)
            local w, h = child:wantedSize(cell, nil)
            if (cd.justifySelf or across) == "stretch" then w = max(0, cell) end
            return cell, w, child.measureHeight and child:measureHeight(w) or h
        end
        for i = 1, n do
            local info, margin = items[i].dt.flow, items[i].dt.margin
            local _, _, h = widthOf(items[i], info)
            info.need = h + (margin and margin[2] + margin[4] or 0)
        end
        local usedH = self:sizeTracks(heights, rows, rowCount, items, n, 2, innerH, gapY, dt.flex.rowSpace)

        -- 3. Write positions
        if commit then
            local pad = dt.padding
            for i = 1, n do
                local child = items[i]
                local cd = child.dt
                local info, margin = cd.flow, cd.margin
                local left, top = margin and margin[1] or 0, margin and margin[2] or 0
                local cellW, w, h = widthOf(child, info)
                local cellH = span(heights, info.row, info.rowSpan, gapY) - (margin and margin[2] + margin[4] or 0)
                local vertical = cd.alignSelf or down
                if vertical == "stretch" then h = max(0, cellH)
                elseif type(cd.size.h) == "table" and cd.size.h.u == 2 then h = cellH * cd.size.h.v / 100 end
                put(child, pad[1] + widths[-info.column] + left + alignOne(cd.justifySelf or across, cellW - w),
                    pad[2] + heights[-info.row] + top + alignOne(vertical, cellH - h), w, h)
            end
        end
        return usedW, usedH
    end,

    --[[
    Custom layout: arranger(items, w, h, layout)
    items[i] = { element = element, width, height, x, y }; just change x, y (and width, height); w, h are nil when decided by content.
    May return the content width and height; otherwise compute from the rightmost/bottommost element
    ]]
    computeCustom = function(self, items, n, innerW, innerH, commit)
        local dt = self.dt
        local list = {}
        for i = 1, n do
            local w, h = items[i]:wantedSize(innerW or dt.given[1], innerH or dt.given[2])
            list[i] = { element = items[i].dt.element, width = w, height = h, x = 0, y = 0 }
        end
        local contentW, contentH = dt.arranger(list, innerW, innerH, dt.element)
        local right, bottom = 0, 0
        for i = 1, n do
            local item = list[i]
            if commit then put(items[i], dt.padding[1] + item.x, dt.padding[2] + item.y, item.width, item.height) end
            right, bottom = max(right, item.x + item.width), max(bottom, item.y + item.height)
        end
        return tonumber(contentW) or right, tonumber(contentH) or bottom
    end,

    -- ==================== Settings ====================

    setLayoutType = function(self, layoutType)
        local dt = self.dt
        if layoutType == "row" or layoutType == "row-reverse" or layoutType == "column" or layoutType == "column-reverse" then
            return self:setFlexDirection(layoutType)
        end
        if layoutType ~= "horizontal" and layoutType ~= "vertical" and layoutType ~= "grid" and layoutType ~= "absolute" and layoutType ~= "flex" then
            return false
        end
        dt.layoutType, dt.arranger = layoutType, nil
        self:markDirty()
        return true
    end,
    getLayoutType = function(self) return self.dt.layoutType end,

    setArranger = function(self, arranger)
        if arranger and type(arranger) ~= "function" then return false end
        self.dt.arranger = arranger or nil
        self:markDirty()
        return true
    end,

    -- Change one flex item. Switches to flex if not in grid mode
    _setFlex = function(self, key, value)
        if not value then return false end
        local dt = self.dt
        dt.flex[key] = value
        if dt.layoutType ~= "grid" then dt.layoutType = "flex" end
        self:markDirty()
        return true
    end,

    setFlexDirection = function(self, direction)
        if not DIRECTION[direction] then return false end
        self.dt.layoutType, self.dt.arranger = "flex", nil
        return self:_setFlex("direction", DIRECTION[direction])
    end,
    getFlexDirection = function(self) return self.dt.flex.direction end,

    setFlexWrap = function(self, wrap) return self:_setFlex("wrap", WRAP[wrap]) end,
    getFlexWrap = function(self) return self.dt.flex.wrap end,

    -- How extra main-axis space is distributed (horizontal for grid)
    setJustifyContent = function(self, justify) return self:_setFlex("justify", SPACE[justify]) end,
    getJustifyContent = function(self) return self.dt.flex.justify or "flex-start" end,

    -- Cross-axis alignment (in a grid: vertical alignment within each cell)
    setAlignItems = function(self, align)
        align = ITEM[align]
        if align and self.dt.layoutType == "grid" then return self:setVerticalAlignment(align) end
        return self:_setFlex("align", align)
    end,
    getAlignItems = function(self) return self.dt.layoutType == "grid" and self.dt.alignment.vertical or self.dt.flex.align end,

    -- After wrapping, how extra space is distributed between lines/rows (vertical for grid)
    setAlignContent = function(self, how)
        return self:_setFlex(self.dt.layoutType == "grid" and "rowSpace" or "content", SPACE[how])
    end,
    getAlignContent = function(self) return self.dt.flex[self.dt.layoutType == "grid" and "rowSpace" or "content"] or "stretch" end,

    -- Spacing. With two numbers, like CSS: rows first, then columns
    setGap = function(self, rowGap, columnGap)
        if type(rowGap) == "table" then rowGap, columnGap = rowGap[1], rowGap[2] end
        if type(rowGap) == "string" and not tonumber(rowGap) then           -- "10px 20px"
            local row, column = rowGap:match("^%s*(%S+)%s*(%S*)")
            rowGap, columnGap = row and dgsCSSParseLength(row), column and dgsCSSParseLength(column) or columnGap
        end
        rowGap = tonumber(rowGap) or 5
        self.dt.gap = { rowGap, tonumber(columnGap) or rowGap }
        self:markDirty()
        return true
    end,
    getGap = function(self) return self.dt.gap[1], self.dt.gap[2] end,

    setPadding = function(self, left, top, right, bottom)
        if type(left) == "number" and top then left = { left, tonumber(top), tonumber(right), tonumber(bottom) } end
        self.dt.padding = parseSides(left) or { 0, 0, 0, 0 }
        self:markDirty()
        return true
    end,
    getPadding = function(self)
        local p = self.dt.padding
        return p[1], p[2], p[3], p[4]
    end,

    -- fixed: the size from setSize. auto: follows content. fill: same size as the parent
    setSizeMode = function(self, mode)
        local dt = self.dt
        if mode == "auto" then
            local w, h = dt.size.w, dt.size.h
            if not (type(w) == "table" and w.u == 1) then dt.given = { dgsElement2D.getPixelSize(self) } end
            self:setSize("auto", "auto")
        elseif mode == "fill" then self:setSize("100%", "100%")
        elseif mode == "fixed" then
            if dt.sizeMode ~= "fixed" then self:setSize(dt.cache.exactW or dt.given[1], dt.cache.exactH or dt.given[2]) end
        else return false end
        dt.sizeMode = mode
        self:markDirty()
        return true
    end,
    getSizeMode = function(self) return self.dt.sizeMode end,

    setHorizontalAlignment = function(self, align)
        if not ITEM[align] then return false end
        self.dt.alignment.horizontal = ITEM[align]
        self:markDirty()
        return true
    end,
    setVerticalAlignment = function(self, align)
        if not ITEM[align] then return false end
        self.dt.alignment.vertical = ITEM[align]
        self:markDirty()
        return true
    end,
    getHorizontalAlignment = function(self) return SHORT[self.dt.alignment.horizontal] or self.dt.alignment.horizontal end,
    getVerticalAlignment = function(self) return SHORT[self.dt.alignment.vertical] or self.dt.alignment.vertical end,
    setAlignment = function(self, horizontal, vertical)
        if horizontal then self:setHorizontalAlignment(horizontal) end
        if vertical then self:setVerticalAlignment(vertical) end
        return true
    end,

    setColumns = function(self, columns)
        self.dt.columns, self.dt.columnTracks = columns, parseTracks(columns) or parseTracks(1)
        self:markDirty()
        return true
    end,
    getColumns = function(self) return self.dt.columns end,
    setRows = function(self, rows)
        self.dt.rows, self.dt.rowTracks = rows, parseTracks(rows)
        self:markDirty()
        return true
    end,
    getRows = function(self) return self.dt.rows or false end,

    -- Distribute remaining space proportionally, independent of the size written (equals CSS flex: ratio 1 0)
    setChildWeight = function(self, child, weight)
        if not child or not child:isValid() or self.dt.layoutType == "absolute" then return false end
        weight = tonumber(weight) or 0
        child.dt.flexGrow, child.dt.flexBasis = weight, weight > 0 and 0 or nil
        self:markDirty()
        return true
    end,
    getChildWeight = function(self, child) return child.dt.flexGrow or 0 end,

    setAutoUpdate = function(self, enabled)
        self.dt.autoUpdate = enabled and true or false
        return true
    end,
    getAutoUpdate = function(self) return self.dt.autoUpdate end,

    isHit = function() return false end,            -- Clicking an empty spot hits what is behind
    render = function() end,
}

local function forward(setter, getter)
    return {
        dirty = false,
        onSet = function(instance, value, ...) instance[setter](instance, value, ...) end,
        onGet = getter and function(instance) return instance[getter](instance) end,
    }
end

dgsRegisterProperties("dgs-layout", {
    layoutType = forward("setLayoutType", "getLayoutType"),
    flexDirection = forward("setFlexDirection", "getFlexDirection"),
    flexWrap = forward("setFlexWrap", "getFlexWrap"),
    justifyContent = forward("setJustifyContent", "getJustifyContent"),
    alignItems = forward("setAlignItems", "getAlignItems"),
    justifyItems = forward("setHorizontalAlignment", "getHorizontalAlignment"),
    alignContent = forward("setAlignContent", "getAlignContent"),
    gridTemplateColumns = forward("setColumns", "getColumns"),
    gridTemplateRows = forward("setRows", "getRows"),
    columns = forward("setColumns", "getColumns"),
    sizeMode = forward("setSizeMode", "getSizeMode"),
    gap = {
        dirty = false,
        onSet = function(instance, value, second) instance:setGap(value, second) end,
        onGet = function(instance) return { instance:getGap() } end,
    },
    -- DGS3 syntax: { horizontal spacing, vertical spacing }
    spacing = {
        dirty = false,
        onSet = function(instance, value) instance:setGap(type(value) == "table" and { value[2], value[1] } or value) end,
        onGet = function(instance) return { instance.dt.gap[2], instance.dt.gap[1] } end,
    },
    padding = {
        dirty = false,
        onSet = function(instance, ...) instance:setPadding(...) end,
        onGet = function(instance) return { instance:getPadding() } end,
    },
    hideInvisible = { plain = "layout" },           -- Invisible elements take no space
    autoUpdate = { plain = "none" },
    layoutData = { readOnly = true, onGet = function(instance)
        local out = {}
        for i, child in ipairs(instance.dt.items) do out[i] = child.dt.element end
        return out
    end },
})

-- ==================== Properties for elements inside a layout (any component can set them) ====================

local function item(name, parse)
    return {
        onSet = function(instance, value, ...)
            if select("#", ...) > 0 then value = { value, ... } end
            instance.dt[name] = value and parse(value) or nil
        end,
        onGet = function(instance) return instance.dt[name] or false end,
    }
end

dgsRegisterProperties("dgs-element2d", {
    flexGrow = item("flexGrow", tonumber),
    flexShrink = item("flexShrink", tonumber),
    flexBasis = item("flexBasis", dgsCSSParseUnit),
    -- 1、"2 1 100px"、"auto"、"none"
    flex = {
        onSet = function(instance, value, shrink, basis)
            local dt = instance.dt
            if type(value) == "string" and not tonumber(value) then
                if value == "none" then value, shrink, basis = 0, 0, "auto"
                elseif value == "auto" then value, shrink, basis = 1, 1, "auto"
                else
                    local parts = {}
                    for _, part in ipairs(dgsCSSSplitTopLevel(value, " ")) do if part ~= "" then parts[#parts + 1] = part end end
                    value, shrink, basis = parts[1], parts[2], parts[3]
                    if shrink and not tonumber(shrink) then shrink, basis = nil, shrink end      -- "1 100px"
                end
            end
            if not value then dt.flexGrow, dt.flexShrink, dt.flexBasis = nil, nil, nil return end
            dt.flexGrow, dt.flexShrink, dt.flexBasis = tonumber(value), tonumber(shrink) or 1, dgsCSSParseUnit(basis or 0)
        end,
        onGet = function(instance)
            local dt = instance.dt
            return { dt.flexGrow or 0, dt.flexShrink or 0, dt.flexBasis or "auto" }
        end,
    },
    alignSelf = item("alignSelf", function(value) return ITEM[value] end),
    justifySelf = item("justifySelf", function(value) return ITEM[value] end),
    order = item("order", tonumber),
    margin = item("margin", parseSides),
    gridColumn = item("gridColumn", parseSpan),
    gridRow = item("gridRow", parseSpan),
    ignoreLayout = { plain = "layout" },            -- Do not participate in layout; place at its own position (CSS position: absolute)
})
