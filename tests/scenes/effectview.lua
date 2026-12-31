-- Effect panel: contents are drawn onto a canvas first, then a shader is applied to the whole
showCursor(true)
local back = dgsCreateImage(40, 40, 400, 300, nil, false, nil, tocolor(120, 60, 40))
local view = dgsCreateEffectView(60, 60, 340, 240, false)
local log = {}
local function on(e, name, ...) for _, event in ipairs({ ... }) do addEventHandler(event, e, function(...) local a = { ... } for i = 1, #a do a[i] = tostring(a[i]) end log[#log + 1] = name .. ":" .. event .. " " .. table.concat(a, ",") end, false) end end
local first, second = dgsCreateButton(20, 20, 160, 60, "First", false, view), dgsCreateButton(100, 50, 160, 60, "Second", false, view)
dgsCreateLabel(20, 150, 300, 30, "Label 文字 in the view", false, view) dgsCreateImage(0.5, 0.7, 0.6, 0.2, nil, true, view, tocolor(0, 160, 255, 160))
on(first, "first", "onDgsMouseClickDown", "onDgsMouseClickUp", "onDgsMouseEnter", "onDgsMouseLeave") on(second, "second", "onDgsMouseClickDown", "onDgsMouseMove") on(view, "view", "onDgsMouseClickDown")
Sim.step(4) Sim.move(5, 5) Sim.step(4) shot("plain")
local function at(x, y) Sim.move(x, y) Sim.step(3) Sim.click(x, y) Sim.step(2) note("click", x, y, table.concat(log, " | ")) log = {} end
at(100, 100) at(200, 130) at(70, 290) note("where", dgsGetPosition(second, false, true)) note("type", dgsGetType(view), getElementType(view))
Sim.step(2) local shader = dxCreateShader([[
texture sourceTexture; bool textureLoad = false;
sampler2D s = sampler_state { Texture = <sourceTexture>; };
float4 main(float2 tex : TEXCOORD0, float4 color : COLOR0) : COLOR0 { float4 c = tex2D(s, tex); c.rgb = c.a - c.rgb; return c; }
technique t { pass p { PixelShader = compile ps_2_0 main(); } }]])
note("set", dgsEffectViewSetEffectShader(view, shader)) Sim.move(5, 5) Sim.step(4) shot("shader")
dgsSetAlpha(view, 0.5) Sim.step(4) shot("faded")
dgsEffectViewSetEffectShader(view) dgsSetAlpha(view, 1) dgsSetPosition(view, 120, 90, false) Sim.step(4) shot("moved") at(160, 130)
note("bad", pcall(dgsEffectViewSetEffectShader, view, view) and "ok" or "error")
if version ~= "dgs4" then return end
dgsSetAlpha(view, 0.5) Sim.step(3) shot("group") dgsSetAlpha(view, 1)       -- Without a shader, everything fades as a whole; overlapping parts do not show through
Sim.step(5) local painted = Sim.lastCount Sim.step(1) note("static", Sim.lastCount == painted)
dgsSetSize(view, 250, 200, false) dgsSetText(first, "Changed") Sim.step(3) shot("resized")
local pane = dgsCreateScalePane(500, 60, 400, 300, false, nil, 800, 600) dgsSetProperty(pane, "bgColor", tocolor(20, 60, 40)) dgsSetProperty(pane, "scale", { 0.5, 0.5 })
dgsSetParent(view, pane) dgsSetPosition(view, 200, 100, false) Sim.step(4) Sim.move(5, 5) Sim.step(2) shot("nested") log = {} local x, y = dgsGetPosition(first, false, true) note("deep", x, y) at(x + 10, y + 10)
destroyElement(view) Sim.step(3) shot("gone")
