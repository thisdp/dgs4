showCursor(true)
local font="default-bold"
local tex=dxCreateTexture(16,16) do local p={} for y=0,15 do for x=0,15 do p[#p+1]=string.char(x*16,y*16,255-x*8,255) end end dxSetTexturePixels(tex,table.concat(p)..string.char(16,0,16,0)) end
local bg=dxCreateTexture(8,8) do local p={} for y=0,7 do for x=0,7 do p[#p+1]=string.char((x+y)%2*200,80,60,255) end end dxSetTexturePixels(bg,table.concat(p)..string.char(8,0,8,0)) end
local function fill(g,n,cols) local rows={} for i=1,n do rows[i]={} for c=1,cols do rows[i][c]="R"..i.." C"..c..(c==2 and " long long text here" or "") end end dgsGridListAddRows(g,0,rows) end
-- 1 basic
local a=dgsCreateGridList(20,20,300,170,false) dgsGridListAddColumn(a,"Name",0.5) dgsGridListAddColumn(a,"Two",0.3,_,"center") dgsGridListAddColumn(a,"Three",0.2,_,"right") fill(a,30,3)
dgsGridListSetSelectedItem(a,3) 
-- 2 horizontal scroll + pixel column widths
local b=dgsCreateGridList(340,20,300,170,false) dgsGridListSetColumnRelative(b,false) for c=1,4 do dgsGridListAddColumn(b,"Column "..c,130,_,({"left","center","right","left"})[c]) end fill(b,5,4)
Sim.step(2) dgsGridListSetHorizontalScrollPosition(b,40)
-- 3 both directions, half-row visible
local c=dgsCreateGridList(660,20,300,170,false) dgsGridListSetColumnRelative(c,false) for i=1,4 do dgsGridListAddColumn(c,"Column "..i,130) end dgsSetProperty(c,"rowHeight",22) fill(c,40,4)
Sim.step(2) dgsGridListSetScrollPosition(c,13,20)
-- 4 header title, colors, images, offset, font
local d=dgsCreateGridList(20,220,300,170,false) dgsGridListAddColumn(d,"Name",0.5) dgsGridListAddColumn(d,"Value",0.45) dgsSetProperty(d,"rowHeight",20) fill(d,7,2)
dgsGridListSetRowAsSection(d,1,true) dgsGridListSetItemColor(d,2,1,255,200,0) dgsGridListSetItemImage(d,3,1,tex,_,120,2,16,16) dgsGridListSetItemTextOffset(d,4,1,20,0,false)
dgsGridListSetItemFont(d,5,1,font) dgsGridListSetItemTextSize(d,6,1,1.2) dgsGridListSetItemBackGroundColor(d,6,2,0xFF336633) dgsGridListSetRowBackGroundColor(d,7,0xFF553333)
dgsGridListSetItemAlignment(d,7,2,"right") dgsGridListSetSortEnabled(d,false)
-- 5 select column / 6 select cell + zebra striping
local e=dgsCreateGridList(340,220,300,170,false) for i=1,3 do dgsGridListAddColumn(e,"C"..i,0.3) end fill(e,6,3) dgsGridListSetSelectionMode(e,2) dgsGridListSetSelectedItem(e,1,2)
local f=dgsCreateGridList(660,220,300,170,false) for i=1,3 do dgsGridListAddColumn(f,"C"..i,0.3) end fill(f,6,3) dgsGridListSetItemBackGroundColorTemplate(f,{{{0xFF223344,0xFF446688,0xFF88AACC}},{{0xFF332222,0xFF664444,0xFFAA8888}}},true)
dgsGridListSetSelectionMode(f,3) dgsGridListSetSelectedItem(f,2,2)
-- 7 adjacent button, clipped after scrolling
local g=dgsCreateGridList(20,420,300,170,false) dgsGridListAddColumn(g,"Name",0.5) dgsGridListAddColumn(g,"Act",0.45) dgsSetProperty(g,"rowHeight",30) fill(g,20,2)
for i=1,20 do local x=dgsCreateButton(5,3,60,24,"B"..i,false) dgsAttachToGridList(x,g,i,2) end
Sim.step(2) dgsGridListSetScrollPosition(g,33)
-- 8 color codes, shadow, row spacing, padding, scrollbar on the left
local h=dgsCreateGridList(340,420,300,170,false) dgsGridListAddColumn(h,"#FF8800Name",0.5) dgsGridListAddColumn(h,"Score",0.4) dgsSetProperty(h,"colorCoded",true) dgsSetProperty(h,"leading",4) dgsSetProperty(h,"itemPadding",{2,1})
dgsSetProperty(h,"rowShadow",{1,1,0xFF000000,true}) dgsSetProperty(h,"columnShadow",{1,1,0xFF000000})
dgsGridListAddRows(h,0,{{"#FF0000red#00FF00green","1"},{"plain","#0088FF2"},{"white#FFFF00yellow","3"}})
-- 9 transparent rows + background image + translucent parent
local p=dgsCreateImage(660,420,310,180,_,false,_,0xFF404040) dgsSetAlpha(p,0.6)
local i=dgsCreateGridList(5,5,300,170,false,p) dgsGridListAddColumn(i,"Name",0.5) dgsGridListAddColumn(i,"X",0.4) dgsSetProperty(i,"rowColor",{0,0x40FFFFFF,0x80FFFFFF}) fill(i,20,2) dgsGridListSetSelectedItem(i,2)
Sim.step(60)
shot("rest")
Sim.move(100,20+20+15*4+4) Sim.step(3) shot("hover")
