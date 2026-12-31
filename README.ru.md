# DGS 4

[English](README.md) | [简体中文](README.zh-CN.md) | [العربية](README.ar.md) | **Русский**

Библиотека dxGUI для [Multi Theft Auto: San Andreas](https://multitheftauto.com/), автор — thisdp. Это преемник [DGS 3](https://github.com/thisdp/dgs): скрипты для DGS 3 продолжают работать, а отрисовка, раскладка и вывод текста написаны заново.

![Окно, форматированный текст, тень и раскладка](docs/example.png)

*Изображение создано офлайн-симулятором из `tests/sim` по примерам ниже; в игре шрифты выглядят немного иначе.*

## Возможности

- **Элементы**: окно, кнопка, надпись, изображение, однострочное и многострочное поле ввода, таблица, выпадающий список, вкладки, меню, панель прокрутки, масштабируемая панель, флажок, переключатель, тумблер, индикатор выполнения, селектор, браузер, а также изображения, линии, текст и целые интерфейсы в трёхмерном мире.
- **Перерисовываются только изменения**: элемент запоминает свои вызовы отрисовки и повторяет их, пока в нём ничего не изменилось.
- **Значения как в CSS**: позиции и размеры в `%`, `vw`, `vh`, `em`, `rem` и `fr`; цвета `"#73E2C9"`, `"rgba(...)"` или `"gold"`; синтаксис `text-shadow` и `box-shadow`; раскладки flex и grid.
- **Таблицы стилей**: правила CSS с классами, `:hover`, переменными и переходами; скруглённые углы, рамки и градиенты у любого элемента.
- **Форматированный текст**: цвет, шрифт, размер, фон, тень, изображения и кликабельные ссылки внутри одного текста.
- **Арабский и двунаправленный текст**: DGS сам соединяет буквы и расставляет их по порядку. Передавайте текст в обычном порядке.
- **Загрузка по необходимости**: код компонента выполняется, когда скрипт впервые его использует.

## Установка

1. Скачайте репозиторий и поместите его в папку `resources` сервера под именем `dgs`. Не меняйте это имя: по нему DGS находят другие скрипты.
2. Выполните `refresh`, затем `start dgs`.
3. Если нужны обновления: `aclrequest allow dgs function.fetchRemote`

Требуется MTA:SA 1.6.0 (сборка 21938) или новее.

## Быстрый старт

В клиентском скрипте вашего ресурса:

```lua
loadstring(exports.dgs:dgsImportFunction())()
showCursor(true)

local window = dgsCreateWindow(40, 40, 320, 210, "Hello DGS", false)
local button = dgsCreateButton(0.25, 0.6, 0.5, 0.2, "Click me", true, window)
addEventHandler("onDgsMouseClickUp", button, function(mouse)
    if mouse == "left" then dgsSetText(button, "Clicked!") end
end, false)
```

Имена функций и аргументы такие же, как в DGS 3, поэтому подходит и [вики DGS](https://wiki.mtasa.com/wiki/Resource:DGS).

### Форматированный текст

```lua
local title = dgsCreateLabel(400, 40, 320, 40, "", false)
dgsSetText(title, {
    { text = "Rich ", color = "#73E2C9" },
    { text = "text", bold = true, background = "rgba(255, 255, 255, .15)" },
    { text = "  مرحبا بالعالم", color = "gold" },
})
dgsSetProperty(title, "shadow", "0 2px 6px rgba(0, 0, 0, .8)")
```

#### Ссылки

```lua
local help = dgsCreateLabel(400, 80, 320, 24, "", false)
dgsSetText(help, {
    { text = "Открыть " },
    { text = "руководство", link = "manual:start" },
    { text = " или " },
    { text = "нажмите здесь", link = "manual:keys" },
})
dgsSetProperty(help, "linkColor", "#73E2C9")    -- или link-color в таблице стилей
addEventHandler("onDgsTextLinkClick", help, function(target, mouseButton)
    if mouseButton == "left" then dgsSetText(help, "Нажато " .. target) end
end, false)
```

Фрагмент с `link = "target"` — это ссылка. При наведении курсор становится рукой и ссылка подчёркивается; щелчок вызывает `onDgsTextLinkClick(target, mouseButton)` на этом элементе (`mouseButton` — `"left"`, `"right"` или `"middle"`). Ссылка работает на каждой строке после переноса, в панели прокрутки щёлкается только видимая часть, а для арабского текста справа налево используется та же раскладка, что и для отрисовки. Ссылка сохраняет свой `color`, если он задан; иначе используется `linkColor` элемента (в CSS — `link-color`), а затем обычный цвет текста. `:link` не является селектором — таблица стилей задаёт свойства элемента, поэтому используйте `link-color` у метки или `color` у фрагмента-ссылки.

### Цвета, тени и единицы измерения

```lua
local card = dgsCreateButton(400, 100, 320, 60, "Shadow", false)
dgsSetProperty(card, "color", { "#2B303D", "#3A4152", "#1E222B" })     -- обычный, при наведении, при нажатии
dgsSetProperty(card, "boxShadow", "0 8px 22px 2px rgba(0, 0, 0, .6)")
dgsSetPosition(card, 400, "35%", false)
```

### Раскладка

```lua
local box = dgsCreateLayout(400, 200, 320, 50, "row", false)
dgsSetProperty(box, "gap", 8)
for i, size in ipairs({ "1fr", 60, "2fr" }) do
    local item = dgsCreateButton(0, 0, 50, 50, tostring(size), false, box)
    dgsSetSize(item, size, 50, false)
end
```

`"row"` и `"column"` работают как CSS flex, `"grid"` — как CSS grid. `"horizontal"` и `"vertical"` ведут себя как в DGS 3.

### Таблицы стилей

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

![Карточка, оформленная с помощью CSS](docs/css.png)

В селекторах можно использовать тип, `.class`, `#id` (свойство `id`), `[name=value]`, `>`, `+`, `~`, `:hover`, `:active`, `:focus`, `:checked`, `:disabled`, `:nth-child()` и `:not()`. Объявление задаёт свойство DGS с тем же именем в camelCase: `row-height` — это `rowHeight`. Когда правило перестаёт действовать, свойство получает прежнее значение. В селекторах атрибутов работают также `^=`, `$=`, `*=`, `~=` и `|=`. Длины: `px`, `%`, `em`, `rem`, `vw`, `vh`, `calc()`, `min()`, `max()` и `clamp()`; `margin`, `padding` и `gap` не принимают проценты. `font-weight: bold` и `bold = true` в форматированном тексте работают с любым шрифтом: шрифты из `dgsCreateFont` загружаются ещё раз как жирные, а шрифты, файл которых DGS не знает, рисуются несколько раз с небольшим сдвигом.

`dgsAddStyleSheet` принимает и путь к файлу `.css`. Правила действуют на элементы, созданные вашим ресурсом, а если второй аргумент равен `true` — на элементы всех ресурсов. Свойства `borderRadius`, `border`, `backgroundColor` и `backgroundImage` можно задавать и через `dgsSetProperty`.

## Переход с DGS 3

Замените папку `dgs` и перезапустите ресурс. Некоторые отличия сделаны намеренно:

- При замене всего текста в многострочном поле курсор и прокрутка остаются на месте.
- Отключённый или скрытый элемент теряет фокус клавиатуры.
- Панель прокрутки скрывает полосы, когда содержимое помещается целиком.
- Консольного окна `/dgscmd` нет.

## Обновления

Каждые два часа DGS проверяет на GitHub, нет ли новой версии, и сообщает о ней строкой в журнале сервера. Установка начинается, только когда администратор введёт `/updatedgs`; после неё перезапустите DGS. Каждый файл сверяется с хешем, а запись начинается, когда загружены все файлы.

При обновлении сохраняются значения настроек в `meta.xml`, файл `styleManager/styleMapper.lua` и файлы, перечисленные в `meta.xml` между двумя строками `Add Your Styles Here`. Настройки находятся в группе `Updater` панели администратора. `/dgsver` показывает установленную версию.

Чтобы выпустить новую версию, увеличьте число в `update.cfg`.

## Отладка

`/debugdgs 1` показывает память, время кадра и количество элементов. `/debugdgs 2` добавляет элемент под курсором: позицию, размер и родителей. `/debugdgs 3` позволяет выбирать и отключённые элементы и показывает, в какой строке какого файла элемент создан. `/debugdgs 0` выключает отладку.

## Структура проекта

| Путь | Содержимое |
|---|---|
| `core/elements/` | элементы, по одному файлу на каждый |
| `core/functions/` | свойства, отрисовка, раскладка текста, анимация, стили, перетаскивание |
| `compat/` | функции и плагины DGS 3 |
| `plugin/` | новые плагины, например вставка изображений |
| `utils/` | арабский и двунаправленный текст, значения CSS, QR-коды |
| `styleManager/` | стили |
| `dgsComponents.xml` | какие файлы выполняются и в каком порядке |
| `meta.xml` | какие файлы скачиваются |
| `tests/` | симулятор, тесты и примеры сцен |

Новый файл нужно добавить и в `dgsComponents.xml`, и в `meta.xml`. С `wake="имяФункции"` он загружается при первом использовании этой функции.

## Тесты

Симулятор запускает DGS без игры; нужны Lua 5.1 и Python 3:

```sh
lua5.1 tests/test.lua                                       # модульные тесты
lua5.1 tests/sim/run.lua tests/scenes/readme.lua dgs4 out   # запустить сцену
python3 tests/sim/render.py out                             # нарисовать её в PNG
```

## Производительность

Время Lua в сравнении с DGS 3, измерено в офлайн-симуляторе. Работа видеокарты не учитывается, поэтому это не частота кадров.

| Сцена | Насколько меньше времени Lua, чем в DGS 3 |
|---|---|
| Кнопки | 52.9% |
| Таблица без движения | 67.4% |
| Таблица при прокрутке | 16.0% |
| Чат | 19.6% |
| Скрытые элементы | 6.4% |
| Создание элементов | 39.4% |

Чат и создание элементов выделяют больше памяти, чем в DGS 3.

## Ссылки

[Вики DGS](https://wiki.mtasa.com/wiki/Resource:DGS) · [Discord](https://discord.gg/QEs8q6W) · [DGS 3](https://github.com/thisdp/dgs)
