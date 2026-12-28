--[[ DGS4 — global macro definitions; all define() calls are centralized here ]]

-- Global counter + Element ID generator
gDGSElementIndexCounter = 0
gEleIDGen = dgsIDGenerator()

-- Element2D ID generator (inherits from Element)
gEle2DIDGen = dgsIDGenerator(gEleIDGen:getID())

-- Common math.floor optimization: x - x % 1
define "mathFloor(@x)" "@x - @x % 1"
