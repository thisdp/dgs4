--[[
================================================================================
DGS4 3D panel: a UI board placed in the world; it can hold any 2D component and be operated with the mouse
================================================================================

  local board = dgs3DInterface(x, y, z, width, height, canvasWidth, canvasHeight)     width/height in game meters, canvas in pixels
  local button = dgsButton(board, 10, 10, 100, 30, "OK")            child coordinates are canvas pixels

Children are drawn on its own canvas, and the canvas is mapped into the world:
  the canvas is redrawn only when its content changes; a static panel only blits once per frame.
  Not drawn when too far or invisible; after some time without drawing the canvas is released and rebuilt when needed.

Mouse: when no 2D UI is in the way, find the nearest panel along the ray from the camera toward the mouse and convert the position to canvas coordinates;
after that it uses the same input path as the 2D UI (core/functions/input.lua). Elements inside receive x, y in canvas coordinates.

Facing setFaceTo(fx, fy, fz, relative):
  omitted             always face the camera
  "self" (default)    face this direction
  "world"             face this world point
]]
dgsNeed("dgsElement3D")

local dxDrawMaterialLine3D, getWorldFromScreenPosition = dxDrawMaterialLine3D, getWorldFromScreenPosition
local cos, sin = math.cos, math.sin

-- The scene's color filter (weather color) tints the panel; remove it first so UI colors are accurate
local filterFrame, filterR, filterG, filterB = -1, 1, 1, 1
local function readColorFilter()
    local frame = gRenderStats.frameCount
    if frame == filterFrame then return end
    filterFrame = frame
    local r1, g1, b1, a1, r2, g2, b2, a2 = getColorFilter(false)
    filterR = 127 / 255 + (r1 * a1 + r2 * a2) / 65535 * 0.5
    filterG = 127 / 255 + (g1 * a1 + g2 * a2) / 65535 * 0.5
    filterB = 127 / 255 + (b1 * a1 + b2 * a2) / 65535 * 0.5
end

class "dgs3DInterface" { extends = { dgsElement3D },
    dgs3DInterface = function(self, x, y, z, w, h, resX, resY, color, fx, fy, fz, distance, roll)
        dgsElement3D.dgsElement3D(self, "dgs-3dinterface", x, y, z, distance or 200)
        local dt = self.dt
        dt.fadeDistance = distance or 180
        dt.color = color or 0xFFFFFFFF
        dt.worldSize, dt.size = { w or 2, h or 1 }, { w = resX or 256, h = resY or 128 }
        dt.faceTo, dt.faceRelativeTo, dt.roll = { fx, fy, fz }, "self", roll or 0
        dt.doublesided, dt.enableColorFilter = true, false
        dt.ownsChildren = true          -- Children are drawn by itself; it does not enter the 2D draw list
        local cache = dt.cache
        cache.exactX, cache.exactY, cache.alpha = 0, 0, 1
        self.basis = {}                 -- The panel's position and orientation in the world, updated every frame
        self.stale = true               -- Children's draw list needs rebuilding
        self.redraw = true              -- Canvas needs redrawing
        self.shown = false              -- Drawn this frame
        self.lastShown = 0
        gSurfaces[#gSurfaces + 1] = self
        gCanvases[#gCanvases + 1] = self
        self:markDirty()
        return self
    end,

    destroy = function(self)
        for _, list in ipairs({ gSurfaces, gCanvases }) do
            local index = table.find(list, self)
            if index then table.remove(list, index) end
        end
        dgsReleaseCanvas(self)
        if isElement(self.shader) then destroyElement(self.shader) end
        return dgsElement3D.destroy(self)
    end,

    onChildAdded = function(self) self.stale = true end,
    onChildRemoved = function(self) self.stale = true end,

    -- ==================== Settings ====================

    -- The panel's size in the world. Use setResolution for the canvas size
    setSize = function(self, w, h) self.dt.worldSize = { w, h } return true end,
    getSize = function(self) return self.dt.worldSize[1], self.dt.worldSize[2] end,
    getPixelSize = function(self) return self.dt.size.w, self.dt.size.h end,

    setResolution = function(self, w, h)
        self.dt.size = { w = w, h = h }
        dgsReleaseCanvas(self)
        self:markDirty()
        return true
    end,
    getResolution = function(self) return self:getPixelSize() end,

    setFaceTo = function(self, x, y, z, relativeTo)
        self.dt.faceTo = { x, y, z }
        if x then self.dt.faceRelativeTo = relativeTo == "world" and "world" or "self" end
        return true
    end,
    getFaceTo = function(self)
        local face = self.dt.faceTo
        return face[1], face[2], face[3], self.dt.faceRelativeTo
    end,

    DEFAULT_OFFSETS = { 0, 0, 0, 0, 1, 0 },     -- Position, plus orientation (relative to the element itself)
    onFollow = function(self, offsets, m)
        local x, y, z, face = offsets[5], offsets[6], offsets[7], self.dt.faceTo
        for i = 1, 3 do face[i] = x * m[1][i] + y * m[2][i] + z * m[3][i] end
        self.dt.faceRelativeTo = "self"
    end,

    -- ==================== Position in the world ====================

    -- Compute center, front, right and down directions. Returns false when the panel has no thickness
    orient = function(self)
        local dt, b = self.dt, self.basis
        local p, face, camera = dt.worldPosition, dt.faceTo, gCamera
        local x, y, z = p[1], p[2], p[3]
        local nx, ny, nz = face[1], face[2], face[3]
        if not (nx and ny and nz) then nx, ny, nz = camera.x - x, camera.y - y, camera.z - z
        elseif dt.faceRelativeTo == "world" then nx, ny, nz = nx - x, ny - y, nz - z end
        local length = (nx * nx + ny * ny + nz * nz) ^ 0.5
        if length == 0 then return false end
        nx, ny, nz = nx / length, ny / length, nz / length

        local flat = (nx * nx + ny * ny) ^ 0.5          -- When facing straight up or down, the picture's top faces north
        local sinZ, cosZ = flat > 0 and nx / flat or 0, flat > 0 and ny / flat or 1
        local sinR, cosR = sin(dt.roll), cos(dt.roll)
        local dx, dy, dz = nz * cosR * sinZ + cosZ * sinR, nz * cosR * cosZ - sinZ * sinR, -flat * cosR
        b.x, b.y, b.z, b.nx, b.ny, b.nz, b.dx, b.dy, b.dz = x, y, z, nx, ny, nz, dx, dy, dz
        b.rx, b.ry, b.rz = ny * dz - nz * dy, nz * dx - nx * dz, nx * dy - ny * dx
        return true
    end,

    -- Intersection of the ray with the panel's plane: intersection coordinates, and its position on the panel (top-left 0,0, bottom-right 1,1)
    intersect = function(self, sx, sy, sz, ex, ey, ez)
        local b, size = self.basis, self.dt.worldSize
        local rx, ry, rz = ex - sx, ey - sy, ez - sz
        local toward = rx * b.nx + ry * b.ny + rz * b.nz
        if toward == 0 then return end          -- Parallel
        local t = ((b.x - sx) * b.nx + (b.y - sy) * b.ny + (b.z - sz) * b.nz) / toward
        if t <= 0 then return end               -- Behind
        local x, y, z = sx + rx * t, sy + ry * t, sz + rz * t
        local px, py, pz = x - b.x, y - b.y, z - b.z
        return x, y, z, 0.5 + (px * b.rx + py * b.ry + pz * b.rz) / size[1], 0.5 + (px * b.dx + py * b.dy + pz * b.dz) / size[2]
    end,

    -- Whether the ray hit the panel. Returns hit, intersection x, y, z, u, v on the panel
    processLineOfSight = function(self, sx, sy, sz, ex, ey, ez)
        if not self:orient() then return false end
        local x, y, z, u, v = self:intersect(sx, sy, sz, ex, ey, ez)
        if not x then return false end
        return u >= 0 and u <= 1 and v >= 0 and v <= 1, x, y, z, u, v
    end,

    -- Screen coordinates → canvas coordinates, plus distance from the camera. Positions outside the panel are converted too (dragging can go outside)
    toCanvas = function(self, sx, sy)
        local camera, size = gCamera, self.dt.size
        local wx, wy, wz = getWorldFromScreenPosition(sx, sy, 1)
        if not wx or not self.basis.x then return end
        local x, y, z, u, v = self:intersect(camera.x, camera.y, camera.z, wx, wy, wz)
        if not x then return end
        local dx, dy, dz = x - camera.x, y - camera.y, z - camera.z
        u, v = u * size.w, v * size.h
        return u - u % 1, v - v % 1, (dx * dx + dy * dy + dz * dz) ^ 0.5
    end,

    -- ==================== Canvas ====================

    update = function(self)
        local dt, cache = self.dt, self.dt.cache
        cache.exactW, cache.exactH, cache.size.w, cache.size.h = dt.size.w, dt.size.h, dt.size.w, dt.size.h
        cache.enabled, cache.visible, cache.alpha = dt.enabled, dt.visible, 1
        dt.isDirty = false
        self.stale = true
        self:updateChildren(true)
    end,

    prepare = function(self)
        if self.shown then dgsPrepareCanvas(self, self.dt.size.w, self.dt.size.h) end
    end,
    refresh = function(self)
        if self.shown and self.list then dgsRefreshCanvas(self, self.dt.size.w, self.dt.size.h, "mirror") end
    end,
    onCanvasCreated = function(self)
        if not isElement(self.shader) then self.shader = dxCreateShader("shader/surface3D.fx") end
        if self.shader then dxSetShaderValue(self.shader, "sourceTexture", self.canvas) end
    end,

    onDisappear = function(self) self.shown = false end,

    drawWorld = function(self, _, alpha)
        self.shown = false
        if not self:orient() then return end
        local dt, b, camera = self.dt, self.basis, gCamera
        local w, h = dt.worldSize[1], dt.worldSize[2]
        local x, y, z = b.x - camera.x, b.y - camera.y, b.z - camera.z
        if not dt.doublesided and x * b.nx + y * b.ny + z * b.nz >= 0 then return end      -- Looking at the back
        local reach = (w * w + h * h) ^ 0.5 / 2
        if x * camera.fx + y * camera.fy + z * camera.fz < -reach * (camera.fx ^ 2 + camera.fy ^ 2 + camera.fz ^ 2) ^ 0.5 then return end   -- Behind the camera
        self.shown = true
        local canvas, shader = self.canvas, self.shader
        if not isElement(canvas) then return end        -- First frame not drawn yet
        if shader then
            readColorFilter()
            local r, g, blue = filterR, filterG, filterB
            if dt.enableColorFilter then r, g, blue = 1, 1, 1 end
            if self.filterR ~= r or self.filterG ~= g or self.filterB ~= blue then
                self.filterR, self.filterG, self.filterB = r, g, blue
                dxSetShaderValue(shader, "colorFilter", r, g, blue)
            end
        end
        local dx, dy, dz = b.dx * h / 2, b.dy * h / 2, b.dz * h / 2
        dxDrawMaterialLine3D(b.x - dx, b.y - dy, b.z - dz, b.x + dx, b.y + dy, b.z + dz, shader or canvas, w,
            applyColorAlpha(dt.color, alpha), b.x + b.nx, b.y + b.ny, b.z + b.nz)
    end,

    hitChildren = function(self, x, y)
        local children = self.children
        for i = children and #children or 0, 1, -1 do
            local hit = dgsHitTest(children[i], x, y)
            if hit then return hit end
        end
        return self
    end,
}
dgsPlainMethods(dgs3DInterface, "none", "doublesided", "roll", "blendMode")

-- The nearest panel under the mouse: returns element, canvas x, y, panel
function dgsFindOnSurfaces(sx, sy)
    local nearest, best, bx, by
    for i = 1, #gSurfaces do
        local surface = gSurfaces[i]
        local size = surface.dt.size
        if surface.shown and surface.dt.enabled then
            local x, y, distance = surface:toCanvas(sx, sy)
            if x and x >= 0 and y >= 0 and x < size.w and y < size.h and (not nearest or distance < nearest) then
                nearest, best, bx, by = distance, surface, x, y
            end
        end
    end
    if not best then return end
    return best:hitChildren(bx, by), bx, by, best
end

dgsRegisterProperties("dgs-3dinterface", dgsMergeProperties(
    dgsPlainProperties("none", "faceTo", "faceRelativeTo", "roll", "doublesided", "enableColorFilter", "blendMode"), {
        size = { dirty = false,
            onSet = function(instance, w, h)
                if type(w) == "table" then w, h = w[1], w[2] end
                instance:setSize(w, h)
            end,
            onGet = function(instance) return { instance:getSize() } end },
        resolution = { dirty = false,
            onSet = function(instance, w, h)
                if type(w) == "table" then w, h = w[1], w[2] end
                instance:setResolution(w, h)
            end,
            onGet = function(instance) return { instance:getResolution() } end },
        mainRT = { readOnly = true, onGet = function(instance) return instance.canvas or false end },
    }))
