--[[
================================================================================
DGS4 3D lines: a set of connected or independent line segments, movable, rotatable, and able to follow an element
================================================================================

Each segment is { start X, Y, Z, end X, Y, Z, thickness, color, whether coordinates are relative }:
  omitting the start continues from the previous end (the first starts at the center); relative coordinates move and rotate with the line element.
lineType: plane is a flat line always facing the camera, cylinder is a volumetric cylinder.
]]
dgsNeed("dgsElement3D")

local dxDrawLine3D = dxDrawLine3D
local cylinder

local function drawCylinder(x1, y1, z1, x2, y2, z2, color, width)
    if not isElement(cylinder) then
        cylinder = dxCreateShader("shader/line3D.fx")
        if not cylinder then return dxDrawLine3D(x1, y1, z1, x2, y2, z2, color, width) end
        dxSetShaderTessellation(cylinder, 1, 16)
    end
    local w, h = guiGetScreenSize()
    dxSetShaderValue(cylinder, "shapeConfig", x1, y1, z1, x2, y2, z2, width, 0, 0)
    dxDrawImage(0, 0, w, h, cylinder, 0, 0, 0, color)
end

class "dgs3DLine" { extends = { dgsElement3D },
    dgs3DLine = function(self, x, y, z, rx, ry, rz, width, color, maxDistance)
        dgsElement3D.dgsElement3D(self, "dgs-3dline", x, y, z, maxDistance)
        local dt = self.dt
        dt.color, dt.lineWidth, dt.lineType = color or 0xFFFFFFFF, width or 1, "plane"
        dt.rotation3D = { rx or 0, ry or 0, rz or 0 }
        dt.lineData = {}
        return self
    end,

    DEFAULT_OFFSETS = { 0, 0, 0, 0, 0, 0 },     -- Position, plus rotation
    onFollow = function(self, offsets)
        local rx, ry, rz = getElementRotation(offsets[1])
        if not rx then return end
        local r = self.dt.rotation3D
        r[1], r[2], r[3] = rx + offsets[5], ry + offsets[6], rz + offsets[7]
    end,

    setRotation = function(self, rx, ry, rz)
        self.dt.rotation3D = { rx, ry, rz }
        return true
    end,
    getRotation = function(self)
        local r = self.dt.rotation3D
        return r[1], r[2], r[3]
    end,
    setLineType = function(self, kind)
        if kind ~= "plane" and kind ~= "cylinder" then return false end
        self.dt.lineType = kind
        return true
    end,
    getLineType = function(self) return self.dt.lineType end,

    -- ==================== Line segments ====================

    addItem = function(self, sx, sy, sz, ex, ey, ez, width, color, relative)
        local list = self.dt.lineData
        list[#list + 1] = { sx, sy, sz, ex, ey, ez, width, color, relative or false }
        return #list
    end,
    itemAt = function(self, index)
        local list = self.dt.lineData
        local item = type(index) == "number" and list[index]
        if not item then error("[DGS] Line item " .. tostring(index) .. " is out of range (1~" .. #list .. ")", 4) end
        return item
    end,
    removeItem = function(self, index)
        self:itemAt(index)
        table.remove(self.dt.lineData, index)
        return true
    end,
    setItemPosition = function(self, index, sx, sy, sz, ex, ey, ez)
        local item = self:itemAt(index)
        item[1], item[2], item[3], item[4], item[5], item[6] = sx, sy, sz, ex, ey, ez
        return true
    end,
    getItemPosition = function(self, index) return unpack(self:itemAt(index), 1, 6) end,
    setItemWidth = function(self, index, width) self:itemAt(index)[7] = width return true end,
    getItemWidth = function(self, index) return self:itemAt(index)[7] end,
    setItemColor = function(self, index, color) self:itemAt(index)[8] = color return true end,
    getItemColor = function(self, index) return self:itemAt(index)[8] end,

    drawWorld = function(self, _, alpha)
        local dt = self.dt
        local list, p, r = dt.lineData, dt.worldPosition, dt.rotation3D
        if not list[1] then return end
        local a1, a2, a3, b1, b2, b3, c1, c2, c3 = getRotationMatrix(r[1], r[2], r[3])
        local function place(x, y, z)
            return x * a1 + y * b1 + z * c1 + p[1], x * a2 + y * b2 + z * c2 + p[2], x * a3 + y * b3 + z * c3 + p[3]
        end
        local line = dt.lineType == "cylinder" and drawCylinder or dxDrawLine3D
        local lastX, lastY, lastZ = p[1], p[2], p[3]
        for i = 1, #list do
            local item = list[i]
            local x1, y1, z1, x2, y2, z2 = item[1], item[2], item[3], item[4], item[5], item[6]
            if not x1 then x1, y1, z1 = lastX, lastY, lastZ
            elseif item[9] then x1, y1, z1 = place(x1, y1, z1) end
            if item[9] then x2, y2, z2 = place(x2, y2, z2) end
            lastX, lastY, lastZ = x2, y2, z2
            line(x1, y1, z1, x2, y2, z2, applyColorAlpha(item[8] or dt.color, alpha), item[7] or dt.lineWidth)
        end
    end,
}

dgsRegisterProperties("dgs-3dline", dgsMergeProperties(dgsPlainProperties("none", "lineWidth", "lineData"), {
    lineType = { onSet = function(instance, kind) instance:setLineType(kind) end, onGet = function(instance) return instance.dt.lineType end, dirty = false },
    rotation = { dirty = false,
        onSet = function(instance, rx, ry, rz)
            if type(rx) == "table" then rx, ry, rz = rx[1], rx[2], rx[3] end
            instance:setRotation(rx, ry, rz)
        end,
        onGet = function(instance) return { instance:getRotation() } end },
}))
