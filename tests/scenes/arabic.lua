local G = Sim.resources.dgs.env
local dgsNeedElement, dgsLineCaretX, dgsLineHit = G.dgsNeedElement, G.dgsLineCaretX, G.dgsLineHit
showCursor(true)
local bad=0
local function eq(name,got,want) if got~=want then bad=bad+1 note("FAIL",name,string.format("%q",tostring(got)),string.format("%q",tostring(want))) end end
local img = dxCreateTexture(16,16)
dxSetTexturePixels(img, string.rep(string.char(40,200,255,255),256)..string.char(16,0,16,0))
local rows = {
	"السلام عليكم ورحمة الله", "مرحبا Hello كيف 123 الحال؟", "سلام، چطور هستید؟ (خوبم)", "Name: محمد (12) end", "שלום עולם 42", "قَالَ مُحَمَّدٌ لا إله إلا الله", "عمر 25.5% و 3/4 و +90 555",
}

local y = 20
for i, text in ipairs(rows) do
	-- Top: whole string drawn directly; bottom: laid out here
	dxt = dxt or {} dxt[#dxt+1]={text,20,y}
	local e = dgsCreateEdit(20,y+18,330,26,text,false)
	local m = dgsCreateMemo(370,y,300,44,text.."\nabc "..text,false)
	y = y + 56
end
addEventHandler("onClientRender",root,function() for _,t in ipairs(dxt) do dxDrawText(t[1],t[2],t[3],t[2]+330,t[3]+16,0xFFFFFFFF,1,1,"default-bold","left","top") end end)
-- Round-trip conversion of cursor and click positions in Arabic
local e = dgsCreateEdit(20,y,330,26,"",false)
Sim.click(100,y+10)
Sim.type("سلام") eq("打字",dgsGetText(e),"سلام") Sim.type(" abc") Sim.press("home") Sim.type("X") eq("行首",dgsGetText(e),"Xسلام abc")
dgsSetText(e,"abc سلام def") 
local inst = dgsNeedElement(e,"t")
note("类型", tostring(inst))
Sim.step(1)
local _,_,p,line,base = inst:textOrigin()
local xs = {}
for i=0,12 do xs[#xs+1]=dgsLineCaretX(p,line,i,base) end note("光标横坐标",table.concat(xs," "))
local fail=0
for i=0,12 do local hit=dgsLineHit(p,line,dgsLineCaretX(p,line,i,base),base) if hit~=i then fail=fail+1 note("点击换算",i,hit) end end
-- Walk with the arrow key; the cursor should always move right
dgsEditSetCaretPosition(e,0) local trail={} for i=1,12 do Sim.press("arrow_r") trail[i]=dgsEditGetCaretPosition(e) end note("一直按右",table.concat(trail," "))
Sim.press("home") Sim.press("shift+end") Sim.step(1)
-- Emoji and colors
local m = dgsCreateMemo(700,20,300,150,"",false) inst = dgsNeedElement(m,"t")
dgsMemoSetWordWrapState(m,2)
inst:setText({ {text="Hi "}, {image=img,width=20,height=20,alt=":smile:"}, {text=" red",color=0xFFFF4040}, {text=" and then a long sentence that wraps around "}, {image=img,width=48,height=48,alt=":big:"}, {text=" مرحبا بالعالم"} })
eq("取文字",dgsGetText(m),"Hi :smile: red and then a long sentence that wraps around :big: مرحبا بالعالم")
Sim.click(800,100) Sim.press("ctrl+home") Sim.press("arrow_r") Sim.press("arrow_r") Sim.press("arrow_r") Sim.press("delete") eq("删表情",dgsGetText(m):sub(1,8),"Hi  red ") Sim.press("ctrl+z") eq("撤销回来",dgsGetText(m):sub(1,14),"Hi :smile: red")
Sim.press("ctrl+a") Sim.press("ctrl+c") eq("复制带表情",Sim.clipboard:sub(1,14),"Hi :smile: red") Sim.press("ctrl+home")
Sim.type("Z") eq("前面打字后样式跟着走",#inst:getRichText()[2] == 0 and inst:getRichText()[2].alt,":smile:")
local e3 = dgsCreateEdit(700,190,120,30,"",false) inst=dgsNeedElement(e3,"t") inst:setText({ {text="long long text "}, {image=img,width=20,height=20,alt=":a:"},{image=img,width=20,height=20,alt=":b:"},{text=" tail"} })
local m2 = dgsCreateMemo(700,240,300,100,"",false) inst=dgsNeedElement(m2,"t") inst:setShowLineNumbers(true) for i=1,30 do inst:appendLine("chat line "..i, 20) end eq("只留 20 行",dgsMemoGetLineCount(m2),20)
Sim.click(760,200)
note(bad==0 and "全部通过" or bad.." 项没过") Sim.step(3) shot("arabic")
