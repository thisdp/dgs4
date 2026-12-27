--[[
================================================================================
DGS4 数学工具库 - 数学函数和变换
================================================================================
]]

-- ==================== 本地加速 ====================
local cos, sin, rad, atan2, deg = math.cos, math.sin, math.rad, math.atan2, math.deg
local pi180 = math.pi / 180

-- ==================== 旋转计算 ====================

--[[
计算二维旋转角度
返回：旋转角度（0-360度）
]]
function findRotation(x1, y1, x2, y2, offsetFix)
    local t = -deg(atan2(x2 - x1, y2 - y1)) + (offsetFix or 0)
    return t < 0 and t + 360 or t
end

--[[
计算三维旋转角度
返回：旋转x角, 旋转y角, 旋转z角
]]
function findRotation3D(x1, y1, z1, x2, y2, z2)
    local dx = x1 - x2
    local dy = y1 - y2
    local rotx = atan2(z2 - z1, (dx * dx + dy * dy) ^ 0.5) / pi180
    local rotz = -atan2(x2 - x1, y2 - y1) / pi180
    rotz = rotz < 0 and rotz + 360 or rotz
    return rotx, 0, rotz
end

-- ==================== 数学函数扩展 ====================

--[[
线性映射：将值从 [in_min, in_max] 映射到 [out_min, out_max]
]]
function math.map(value, in_min, in_max, out_min, out_max)
    return (value - in_min) / (in_max - in_min) * (out_max - out_min) + out_min
end

--[[
夹取值到指定范围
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
检测值是否在范围内
]]
function math.inRange(n_min, n_max, value)
    return value >= n_min and value <= n_max
end

--[[
线性插值：在 a 和 b 之间插值，s 为 [0,1] 之间的插值参数
]]
function math.lerp(s, a, b)
    return a + s * (b - a)
end

--[[
寻找数组中的空位（最小未填充索引）
]]
function math.seekEmpty(list)
    local cnt = 1
    while list[cnt] do
        cnt = cnt + 1
    end
    return cnt
end

--[[
计算组合数 C(n,r)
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

-- ==================== 曲线插值 ====================

--[[
获取贝塞尔曲线上的点
pos: {{x1,y1}, {x2,y2}, ...}  控制点数组
t: [0,1] 参数，0表示起点，1表示终点
返回：x, y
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

-- ==================== 矩阵变换 ====================

--[[
计算 2D 旋转矩阵（针对 GUI 系统）
angle: 旋转角度（度数）
返回：4个矩阵元素 (cos θ, -sin θ, sin θ, cos θ)
对应矩阵：
    | cos  -sin |
    | sin   cos |
]]
function getRotation2DMatrix(angle)
    -- 将角度转换为弧度
    angle = angle * pi180
    local c = cos(angle)
    local s = sin(angle)
    return c, -s, s, c
end

--[[
将 2D 点围绕原点进行旋转变换
x, y: 要变换的点
cosA, negSinA, sinA, cosA: 旋转矩阵元素（来自 getRotation2DMatrix）
返回：变换后的 x, y
]]
function transformPoint2D(x, y, cosA, negSinA, sinA, cosA_2)
    return x * cosA + y * negSinA, x * sinA + y * cosA_2
end

--[[
将 2D 点围绕指定中心进行旋转变换
x, y: 要变换的点（绝对坐标）
centerX, centerY: 旋转中心
angle: 旋转角度（度数）
返回：变换后的 x, y
]]
function rotatePointAroundCenter(x, y, centerX, centerY, angle)
    -- 平移到原点
    local tx = x - centerX
    local ty = y - centerY
    
    -- 获取旋转矩阵
    local cosA, negSinA, sinA, cosA_2 = getRotation2DMatrix(angle)
    
    -- 应用旋转
    local rx = tx * cosA + ty * negSinA
    local ry = tx * sinA + ty * cosA_2
    
    -- 平移回原位置
    return rx + centerX, ry + centerY
end

--[[
计算旋转矩阵（3D 版本，用于兼容旧代码）
返回：9个矩阵元素 (m11, m12, m13, m21, m22, m23, m31, m32, m33)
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
使用旋转矩阵进行坐标变换（3D 版本）
offx, offy, offz: 相对坐标
x, y, z: 基点坐标
m11..m33: 旋转矩阵元素
]]
function getPositionFromOffsetByRotMat(offx, offy, offz, x, y, z, m11, m12, m13, m21, m22, m23, m31, m32, m33)
    return 
        offx * m11 + offy * m21 + offz * m31 + x,
        offx * m12 + offy * m22 + offz * m32 + y,
        offx * m13 + offy * m23 + offz * m33 + z
end

-- ==================== 对齐常数 ====================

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
