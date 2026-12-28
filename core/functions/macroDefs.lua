--[[ DGS4 — 全局宏定义，所有 define() 集中于此 ]]

-- 全局计数器 + Element ID 生成器
gDGSElementIndexCounter = 0
gEleIDGen = dgsIDGenerator()

-- Element2D ID 生成器 (继承自 Element)
gEle2DIDGen = dgsIDGenerator(gEleIDGen:getID())

-- 通用 math.floor 优化: x - x % 1
define "mathFloor(@x)" "@x - @x % 1"
