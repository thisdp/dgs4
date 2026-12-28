showCursor(true)
local fails=0
local function eq(name,a,b) if a~=b then fails=fails+1 note("失败",name,"得到",tostring(a),"应为",tostring(b)) end end
local V4 = Sim.resources.dgs.env.dgsGridList ~= nil or Sim.resources.dgs.env.class ~= nil
local g=dgsCreateGridList(100,100,300,200,false)
local events={}
for _,e in ipairs{"onDgsGridListSelect","onDgsGridListHover","onDgsGridListItemDoubleClick","onDgsElementScroll"} do
 addEventHandler(e,g,function(...) if source==g then events[#events+1]=e:gsub("onDgs","").." "..table.concat({(function(...) local t={} for i=1,select("#",...) do t[i]=tostring((select(i,...))) end return unpack(t) end)(...)},",") end end) end
local function ev(name,want) local s=table.concat(events,"|") events={} if want then eq(name,s,want) end return s end
eq("加列",dgsGridListAddColumn(g,"Name",0.6),1) eq("加列2",dgsGridListAddColumn(g,"Score",0.35,_, "right"),2)
eq("加行",dgsGridListAddRow(g,nil,"Bob",12),1)
dgsGridListAddRows(g,nil,{{"Alice","7"},{"Carl","100"},{"Dave","x"}})
eq("行数",dgsGridListGetRowCount(g),4) eq("文字",dgsGridListGetItemText(g,1,2),"12") eq("文字2",dgsGridListGetItemText(g,3,1),"Carl")
Sim.step(3)
-- Hover and click: header height 20, row height 15
Sim.move(150,100+20+15+5) Sim.step(1)
local r,c=dgsGridListGetPreselectedItem(g) eq("悬停行",r,2) eq("悬停列",c,1)
ev()
Sim.click(150,140) Sim.step(2)
eq("选中",dgsGridListGetSelectedItem(g),2)
note("点一下",ev())
Sim.step(40)
Sim.click(150,140) Sim.step(1) Sim.click(150,140) Sim.step(1)
note("双击",ev())
Sim.press("arrow_d") Sim.step(2) eq("下键",dgsGridListGetSelectedItem(g),3)
Sim.press("arrow_u") Sim.step(2) eq("上键",dgsGridListGetSelectedItem(g),2)
-- Click the header to sort
Sim.click(150,105) Sim.step(3)
note("排序后",dgsGridListGetItemText(g,1,1),dgsGridListGetItemText(g,2,1),dgsGridListGetItemText(g,3,1),dgsGridListGetItemText(g,4,1),"选中",dgsGridListGetSelectedItem(g)) 
Sim.step(40) Sim.click(150,105) Sim.step(3)
note("再点",dgsGridListGetItemText(g,1,1),dgsGridListGetItemText(g,2,1),dgsGridListGetItemText(g,3,1),dgsGridListGetItemText(g,4,1),"选中",dgsGridListGetSelectedItem(g))
dgsGridListSetSortColumn(g,nil)
dgsGridListClearRow(g) Sim.step(2) eq("清空",dgsGridListGetRowCount(g),0)
local rows={} for i=1,100 do rows[i]={"row "..i,i} end dgsGridListAddRows(g,0,rows) Sim.step(3)
dgsGridListSetSelectedItem(g,50,1,true) Sim.step(20)
note("滚动",("%.3f"):format(dgsGridListGetVerticalScrollPosition(g)))
Sim.move(150,200) Sim.step(1) ev() Sim.wheel(true) Sim.step(60) note("滚轮后",("%.3f"):format(dgsGridListGetVerticalScrollPosition(g)),"悬停",dgsGridListGetPreselectedItem(g))
dgsGridListSetItemColor(g,1,1,255,0,0) note("颜色",dgsGridListGetItemColor(g,1,1,true))
dgsGridListSetItemData(g,1,1,"k",5) eq("数据",dgsGridListGetItemData(g,1,1,"k"),5)
note("列宽",dgsGridListGetColumnWidth(g,1,false),dgsGridListGetColumnAllWidth(g,2,true))
shot("grid")
note(fails==0 and "全部通过" or (fails.." 项没过"))
