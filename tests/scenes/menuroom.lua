-- 菜单在 3D 面板/缩放面板里时，翻边用的边界是所在画布的分辨率，不是面板在屏幕上的大小。
-- dgsScalePane 在屏幕上只有 300x200，但画布是 800x600；鼠标在画布 (500,300) 时，
-- 旧代码把菜单翻到 (400,232)，因为 getRoom 用了 dt.size。3D 面板两种写法都得到
-- 画布分辨率，这里放一起做回归（画布坐标由鼠标状态和菜单位置印证）。
if version ~= "dgs4" then return end
showCursor(true)
local dgs = Sim.resources.dgs.env

local pane = dgs.dgsScalePane(nil, 100, 100, 300, 200, 800, 600)
pane:setScale(0.5)
local paneBg = dgs.dgsButton(pane, 0, 0, 800, 600, "")
local paneMenu = dgs.dgsMenu(pane, 0, 0, 100)
paneMenu:addItem("A")
paneMenu:addItem("B")
paneMenu:addItem("C")
Sim.step(5)
local sx, sy = pane:fromCanvas(500, 300)
Sim.move(sx, sy) Sim.step(3)
note("pane mouse", dgs.gInputState.mousePos.x, dgs.gInputState.mousePos.y)
paneMenu:show()
Sim.step(3)
note("pane menu", paneMenu.dt.visible, paneMenu.dt.cache.position.x, paneMenu.dt.cache.position.y)

local board = dgs.dgs3DInterface(-1.5, 10, 5.5, 4, 2, 800, 600, tocolor(255, 255, 255, 255))
local boardBg = dgs.dgsButton(board, 0, 0, 800, 600, "")
local boardMenu = dgs.dgsMenu(board, 0, 0, 100)
boardMenu:addItem("A")
boardMenu:addItem("B")
boardMenu:addItem("C")
Sim.step(6)
local function onBoard(px, py) return getScreenFromWorldPosition(-1.5 - 2 + px / 800 * 4, 10, 5.5 + 1 - py / 600 * 2) end
local bx, by = onBoard(500, 300)
Sim.move(bx, by) Sim.step(3)
note("board mouse", dgs.gInputState.mousePos.x, dgs.gInputState.mousePos.y)
boardMenu:show()
Sim.step(3)
note("board menu", boardMenu.dt.visible, boardMenu.dt.cache.position.x, boardMenu.dt.cache.position.y)

Sim.step(2)
shot("menuroom")
