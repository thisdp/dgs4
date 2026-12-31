# DGS 4

[English](README.md) | [简体中文](README.zh-CN.md) | **العربية** | [Русский](README.ru.md)

<div dir="rtl">

مكتبة واجهات dxGUI للعبة [Multi Theft Auto: San Andreas](https://multitheftauto.com/) من تطوير thisdp. وهي خليفة [DGS 3](https://github.com/thisdp/dgs): السكربتات المكتوبة لـ DGS 3 تستمر في العمل، أما الرسم والتخطيط وعرض النصوص فقد أُعيدت كتابتها.

![نافذة ونص منسّق وظل وتخطيط](docs/example.png)

*رسم المحاكي الموجود في `tests/sim` هذه الصورة من الأمثلة أدناه، وتختلف الخطوط قليلًا داخل اللعبة.*

## المزايا

- **العناصر**: نافذة، زر، تسمية، صورة، حقل نص، حقل متعدد الأسطر، جدول، قائمة منسدلة، ألسنة تبويب، قائمة، لوحة تمرير، لوحة تحجيم، مربع اختيار، زر اختيار، مفتاح تبديل، شريط تقدّم، محدِّد قيمة، متصفح، إضافةً إلى صور وخطوط ونصوص وواجهات كاملة داخل العالم ثلاثي الأبعاد.
- **إعادة رسم ما تغيّر فقط**: يحفظ كل عنصر أوامر رسمه ويكررها إلى أن يتغيّر فيه شيء.
- **قيم بأسلوب CSS**: المواضع والأحجام بوحدات `%` و`vw` و`vh` و`em` و`rem` و`fr`، والألوان مثل `"#73E2C9"` أو `"rgba(...)"` أو `"gold"`، والظلال بصيغة `text-shadow` و`box-shadow`، والتخطيط بنظامي flex وgrid.
- **أوراق الأنماط**: قواعد CSS مع الأصناف و`:hover` والمتغيّرات والانتقالات، وزوايا مستديرة وحدود وتدرّجات لونية لكل عنصر تحكّم.
- **نص منسّق**: لون وخط وحجم وخلفية وظل وصور وروابط قابلة للنقر داخل نص واحد.
- **العربية والنص ثنائي الاتجاه**: يتولى DGS وصل الحروف وترتيبها. مرّر النص بترتيبه الطبيعي.
- **التحميل عند الحاجة**: لا يُنفَّذ كود أي مكوّن إلا عند أول استخدام له.

## التثبيت

1. نزّل المستودع وضعه في مجلد `resources` على خادمك باسم `dgs`. لا تغيّر هذا الاسم، فالسكربتات الأخرى تبحث عنه.
2. نفّذ `refresh` ثم `start dgs`.
3. اختياري، لتفعيل التحديثات: `aclrequest allow dgs function.fetchRemote`

يتطلب MTA:SA 1.6.0 (الإصدار 21938) أو أحدث.

## بداية سريعة

في سكربت العميل داخل موردك:

<div dir="ltr">

```lua
loadstring(exports.dgs:dgsImportFunction())()
showCursor(true)

local window = dgsCreateWindow(40, 40, 320, 210, "Hello DGS", false)
local button = dgsCreateButton(0.25, 0.6, 0.5, 0.2, "Click me", true, window)
addEventHandler("onDgsMouseClickUp", button, function(mouse)
    if mouse == "left" then dgsSetText(button, "Clicked!") end
end, false)
```

</div>

أسماء الدوال ومعاملاتها هي نفسها في DGS 3، لذلك يمكنك الاعتماد على [ويكي DGS](https://wiki.mtasa.com/wiki/AR/Resource:DGS).

### النص المنسّق

<div dir="ltr">

```lua
local title = dgsCreateLabel(400, 40, 320, 40, "", false)
dgsSetText(title, {
    { text = "Rich ", color = "#73E2C9" },
    { text = "text", bold = true, background = "rgba(255, 255, 255, .15)" },
    { text = "  مرحبا بالعالم", color = "gold" },
})
dgsSetProperty(title, "shadow", "0 2px 6px rgba(0, 0, 0, .8)")
```

</div>

#### الروابط

<div dir="ltr">

```lua
local help = dgsCreateLabel(400, 80, 320, 24, "", false)
dgsSetText(help, {
    { text = "Open " },
    { text = "the manual", link = "manual:start" },
    { text = " or " },
    { text = "press here", link = "manual:keys" },
})
dgsSetProperty(help, "linkColor", "#73E2C9")    -- or `link-color` in a style sheet
addEventHandler("onDgsTextLinkClick", help, function(target, mouseButton)
    if mouseButton == "left" then dgsSetText(help, "Clicked " .. target) end
end, false)
```

</div>

الجزء الذي يحمل `link = "الهدف"` هو رابط. عند وضع المؤشر فوقه يتحول المؤشر إلى يد ويظهر تحته خط، والنقر يُطلق `onDgsTextLinkClick(target, mouseButton)` على العنصر نفسه (`mouseButton` مثل `"left"` أو `"right"` أو `"middle"`). يعمل الرابط على كل سطر بعد التفاف النص، وفي لوحة التمرير لا يُقبل النقر إلا على الجزء الظاهر، ويستخدم النص العربي من اليمين إلى اليسار نفس التخطيط المستخدم في الرسم. يحتفظ الرابط بلون `color` الخاص به إن وُجد، وإلا يستخدم `linkColor` للعنصر (في CSS: `link-color`)، ثم لون النص العادي. `:link` ليس محدِّدًا — فورقة الأنماط تضع خصائص للعناصر، لذا استخدم `link-color` على التسمية أو `color` على جزء الرابط.

### الألوان والظلال والوحدات

<div dir="ltr">

```lua
local card = dgsCreateButton(400, 100, 320, 60, "Shadow", false)
dgsSetProperty(card, "color", { "#2B303D", "#3A4152", "#1E222B" })     -- normal, hover, click
dgsSetProperty(card, "boxShadow", "0 8px 22px 2px rgba(0, 0, 0, .6)")
dgsSetPosition(card, 400, "35%", false)
```

</div>

### التخطيط

<div dir="ltr">

```lua
local box = dgsCreateLayout(400, 200, 320, 50, "row", false)
dgsSetProperty(box, "gap", 8)
for i, size in ipairs({ "1fr", 60, "2fr" }) do
    local item = dgsCreateButton(0, 0, 50, 50, tostring(size), false, box)
    dgsSetSize(item, size, 50, false)
end
```

</div>

يعمل `"row"` و`"column"` مثل CSS flex، ويعمل `"grid"` مثل CSS grid. أما `"horizontal"` و`"vertical"` فكما في DGS 3.

### أوراق الأنماط

<div dir="ltr">

```lua
dgsAddStyleSheet([[
    :root             { --accent: #73E2C9; --panel: #1B2030; color: #D8DEE9 }
    .card             { background-color: var(--panel); border: 1px solid #3A4152; border-radius: 14px;
                        padding: 14px; gap: 10px; box-shadow: 0 8px 22px rgba(0, 0, 0, .6) }
    .card label       { font-size: 1.4em; height: 28px }
    .card button      { height: 36px; border-radius: 8px; background-color: #2B303D;
                        transition: background-color 150ms }
    .card button:hover    { background-color: #3A4152 }
    .card button.primary  { background: linear-gradient(90deg, #73E2C9, #3BA7FF); color: #10131A }
    button:disabled   { opacity: .4 }
]])

local card = dgsCreateLayout(40, 40, 260, 200, "column", false)
dgsAddClass(card, "card")
dgsCreateLabel(0, 0, 0, 0, "Join the race?", false, card)
local join = dgsCreateButton(0, 0, 0, 0, "Join", false, card)
dgsAddClass(join, "primary")
dgsCreateButton(0, 0, 0, 0, "Spectate", false, card)
dgsSetEnabled(dgsCreateButton(0, 0, 0, 0, "Leave", false, card), false)
dgsSetCSS(dgsCreateButton(340, 60, 200, 40, "one element", false), "border: 2px solid gold; border-radius: 20px 4px")
```

</div>

![بطاقة منسّقة باستخدام CSS](docs/css.png)

يمكن أن تستخدم المحدِّدات النوع و`.class` و`#id` (الخاصية `id`) و`[name=value]` و`>` و`+` و`~` و`:hover` و`:active` و`:focus` و`:checked` و`:disabled` و`:nth-child()` و`:not()`. يضبط كل تصريح خاصية DGS التي تحمل الاسم نفسه بصيغة camelCase، فمثلًا `row-height` هي `rowHeight`. وعندما لا يعود التصريح منطبقًا تستعيد الخاصية قيمتها السابقة. تدعم محدِّدات الخصائص أيضًا `^=` و`$=` و`*=` و`~=` و`|=`. ويمكن كتابة الأطوال بـ`px` و`%` و`em` و`rem` و`vw` و`vh` و`calc()` و`min()` و`max()` و`clamp()`، ولا تقبل `margin` و`padding` و`gap` النسب المئوية. تعمل `font-weight: bold` وكذلك `bold = true` في النص المنسق مع كل الخطوط: خطوط `dgsCreateFont` تُحمَّل مرة ثانية بنسخة عريضة، أما الخطوط التي لا يعرف DGS ملفها فتُرسم عدة مرات بإزاحة بسيطة.

تقبل `dgsAddStyleSheet` أيضًا مسار ملف `.css`. وهي تشمل العناصر التي ينشئها موردك فقط، وتشمل عناصر جميع الموارد إذا كان الوسيط الثاني `true`. ويمكن ضبط `borderRadius` و`border` و`backgroundColor` و`backgroundImage` بواسطة `dgsSetProperty` كذلك.

## الانتقال من DGS 3

استبدل مجلد `dgs` وأعد التشغيل. بعض الاختلافات مقصودة:

- عند تغيير نص الحقل متعدد الأسطر بالكامل يبقى المؤشر وموضع التمرير في مكانهما.
- العنصر المعطّل أو المخفي يتخلى عن تركيز لوحة المفاتيح.
- تخفي لوحة التمرير أشرطتها عندما يتسع المكان للمحتوى.
- نافذة الأوامر `/dgscmd` غير موجودة.

## التحديثات

يبحث DGS عن إصدار جديد على GitHub كل ساعتين ويكتب سطرًا في سجل الخادم عند توفره. لا يُثبَّت شيء قبل أن يكتب مشرف الأمر `/updatedgs`، وبعدها أعد تشغيل DGS. يُطابَق كل ملف مع بصمته (hash)، ولا تبدأ الكتابة إلا بعد وصول كل الملفات.

يحافظ التحديث على قيم الإعدادات في `meta.xml`، وعلى الملف `styleManager/styleMapper.lua`، وعلى الملفات التي تضيفها في `meta.xml` بين سطري `Add Your Styles Here`. تجد الإعدادات في مجموعة `Updater` في لوحة الإدارة. ويعرض `/dgsver` الإصدار المثبّت.

لنشر إصدار جديد، ارفع الرقم في `update.cfg`.

## تتبّع الأخطاء

يعرض `/debugdgs 1` الذاكرة وزمن الإطار وعدد العناصر. ويضيف `/debugdgs 2` العنصر الموجود تحت المؤشر: موضعه وحجمه والعناصر التي تحتويه. ويتيح `/debugdgs 3` أيضًا اختيار العناصر المعطّلة ويبيّن الملف والسطر اللذين أنشآ العنصر. ويوقف `/debugdgs 0` هذا العرض.

## بنية المشروع

| المسار | المحتوى |
|---|---|
| `core/elements/` | العناصر، لكل عنصر ملف |
| `core/functions/` | الخصائص والرسم وتخطيط النص والحركة والأنماط والسحب والإفلات |
| `compat/` | دوال DGS 3 وإضافاته |
| `plugin/` | إضافات جديدة، مثل لصق الصور |
| `utils/` | النص العربي وثنائي الاتجاه وقيم CSS ورموز QR |
| `styleManager/` | الأنماط |
| `dgsComponents.xml` | الملفات التي تُنفَّذ وترتيبها |
| `meta.xml` | الملفات التي تُنزَّل |
| `tests/` | المحاكي والاختبارات ومشاهد الأمثلة |

أضف كل ملف جديد إلى `dgsComponents.xml` و`meta.xml` معًا. وإذا كتبت `wake="اسم الدالة"` فلن يُحمَّل إلا عند أول استخدام لتلك الدالة.

## الاختبارات

يشغّل المحاكي DGS من دون اللعبة، ويحتاج إلى Lua 5.1 وPython 3:

<div dir="ltr">

```sh
lua5.1 tests/test.lua                                       # unit tests
lua5.1 tests/sim/run.lua tests/scenes/readme.lua dgs4 out   # run a scene
python3 tests/sim/render.py out                             # draw it to PNG files
```

</div>

## الأداء

زمن Lua مقارنةً بـ DGS 3، مقيسًا في المحاكي. لا يشمل عمل بطاقة الرسوميات، فهو ليس معدل الإطارات.

| المشهد | مقدار انخفاض زمن Lua عن DGS 3 |
|---|---|
| الأزرار | 52.9% |
| جدول ثابت | 67.4% |
| جدول أثناء التمرير | 16.0% |
| صندوق المحادثة | 19.6% |
| العناصر المخفية | 6.4% |
| إنشاء العناصر | 39.4% |

يستهلك صندوق المحادثة وإنشاء العناصر ذاكرة أكثر مما في DGS 3.

## روابط

[ويكي DGS](https://wiki.mtasa.com/wiki/AR/Resource:DGS) · [Discord](https://discord.gg/QEs8q6W) · [DGS 3](https://github.com/thisdp/dgs)

</div>
