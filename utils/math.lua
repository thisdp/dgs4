--[[
================================================================================
DGS4 math utility library - math functions and transforms
================================================================================
]]

-- ==================== Local acceleration ====================
local cos, sin, rad, atan2, deg = math.cos, math.sin, math.rad, math.atan2, math.deg
local pi180 = math.pi / 180

-- ==================== Rotation calculation ====================

--[[
Compute a two-dimensional rotation angle
Returns: rotation angle (0-360 degrees)
]]
function findRotation(x1, y1, x2, y2, offsetFix)
    local t = -deg(atan2(x2 - x1, y2 - y1)) + (offsetFix or 0)
    return t < 0 and t + 360 or t
end

--[[
Compute a three-dimensional rotation angle
Returns: rotation x angle, rotation y angle, rotation z angle
]]
function findRotation3D(x1, y1, z1, x2, y2, z2)
    local dx = x1 - x2
    local dy = y1 - y2
    local rotx = atan2(z2 - z1, (dx * dx + dy * dy) ^ 0.5) / pi180
    local rotz = -atan2(x2 - x1, y2 - y1) / pi180
    rotz = rotz < 0 and rotz + 360 or rotz
    return rotx, 0, rotz
end

-- ==================== Math function extensions ====================

--[[
Linear mapping: map a value from [in_min, in_max] to [out_min, out_max]
]]
function math.map(value, in_min, in_max, out_min, out_max)
    return (value - in_min) / (in_max - in_min) * (out_max - out_min) + out_min
end

--[[
Clamp a value to a range
]]
function math.clamp(value, n_min, n_max)
    if value <= n_min then
        return n_min
    elseif value >= n_max then
        return n_max
    else
        return value
    end
end

--[[
Check whether a value is in a range
]]
function math.inRange(n_min, n_max, value)
    return value >= n_min and value <= n_max
end

--[[
Linear interpolation: interpolate between a and b; s is the interpolation parameter in [0,1]
]]
function math.lerp(s, a, b)
    return a + s * (b - a)
end

--[[
Find a free slot in an array (the smallest unfilled index)
]]
function math.seekEmpty(list)
    local cnt = 1
    while list[cnt] do
        cnt = cnt + 1
    end
    return cnt
end

--[[
Compute the binomial coefficient C(n,r)
]]
function math.c(n, r)
    local up, down = 1, 1
    for i = n - r + 1, n do
        up = up * i
    end
    for i = 1, r do
        down = down * i
    end
    return up / down
end

-- ==================== Curve interpolation ====================

--[[
Get a point on a Bézier curve
pos: {{x1,y1}, {x2,y2}, ...}  array of control points
t: [0,1] parameter, 0 is the start point, 1 is the end point
Returns: x, y
]]
function math.getBezierPoint(pos, t)
    local retX, retY = 0, 0
    local n = #pos - 1
    for i = 1, n + 1 do
        local index = i - 1
        local factor = (t) ^ index * (1 - t) ^ (n - index) * math.c(n, index)
        retX = retX + factor * pos[i][1]
        retY = retY + factor * pos[i][2]
    end
    return retX, retY
end

-- ==================== Matrix transforms ====================

--[[
Compute a 2D rotation matrix (for the GUI system)
angle: rotation angle (degrees)
Returns: 4 matrix elements (cos θ, -sin θ, sin θ, cos θ)
Corresponding matrix:
    | cos  -sin |
    | sin   cos |
]]
function getRotation2DMatrix(angle)
    -- Convert an angle to radians
    angle = angle * pi180
    local c = cos(angle)
    local s = sin(angle)
    return c, -s, s, c
end

--[[
Rotate a 2D point around the origin
x, y: point to transform
cosA, negSinA, sinA, cosA: rotation matrix elements (from getRotation2DMatrix)
Returns: transformed x, y
]]
function transformPoint2D(x, y, cosA, negSinA, sinA, cosA_2)
    return x * cosA + y * negSinA, x * sinA + y * cosA_2
end

--[[
Rotate a 2D point around a given center
x, y: point to transform (absolute coordinates)
centerX, centerY: center of rotation
angle: rotation angle (degrees)
Returns: transformed x, y
]]
function rotatePointAroundCenter(x, y, centerX, centerY, angle)
    -- Translate to the origin
    local tx = x - centerX
    local ty = y - centerY
    
    -- Get the rotation matrix
    local cosA, negSinA, sinA, cosA_2 = getRotation2DMatrix(angle)
    
    -- Apply the rotation
    local rx = tx * cosA + ty * negSinA
    local ry = tx * sinA + ty * cosA_2
    
    -- Translate back to the original position
    return rx + centerX, ry + centerY
end

--[[
Compute a rotation matrix (3D version, for compatibility with old code)
Returns: 9 matrix elements (m11, m12, m13, m21, m22, m23, m31, m32, m33)
]]
function getRotationMatrix(rx, ry, rz)
    rx, ry, rz = rx * pi180, ry * pi180, rz * pi180
    local rxCos, ryCos, rzCos = cos(rx), cos(ry), cos(rz)
    local rxSin, rySin, rzSin = sin(rx), sin(ry), sin(rz)
    
    return 
        rzCos * ryCos - rzSin * rxSin * rySin,
        ryCos * rzSin + rzCos * rxSin * rySin,
        -rxCos * rySin,
        -rxCos * rzSin,
        rzCos * rxCos,
        rxSin,
        rzCos * rySin + ryCos * rzSin * rxSin,
        rzSin * rySin - rzCos * ryCos * rxSin,
        rxCos * ryCos
end

--[[
Transform coordinates with a rotation matrix (3D version)
offx, offy, offz: relative coordinates
x, y, z: base point coordinates
m11..m33: rotation matrix elements
]]
function getPositionFromOffsetByRotMat(offx, offy, offz, x, y, z, m11, m12, m13, m21, m22, m23, m31, m32, m33)
    return 
        offx * m11 + offy * m21 + offz * m31 + x,
        offx * m12 + offy * m22 + offz * m32 + y,
        offx * m13 + offy * m23 + offz * m33 + z
end

-- ==================== Alignment constants ====================

HorizontalAlign = {
    left = "left",
    center = "center",
    right = "right",
}

VerticalAlign = {
    top = "top",
    center = "center",
    bottom = "bottom",
}
