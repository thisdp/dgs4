--[[ DGS4 — 全局宏定义，所有 define() 集中于此 ]]

-- 全局计数器 + Element ID 生成器
gDGSElementIndexCounter = 0
gEleIDGen = dgsIDGenerator()

-- Element2D ID 生成器 (继承自 Element)
gEle2DIDGen = dgsIDGenerator(gEleIDGen:getID())

-- 通用 math.floor 优化: x - x % 1
define "mathFloor(@x)" "@x - @x % 1"

-- dgsTextSegment IDs
do
    local idGen = dgsIDGenerator(gEle2DIDGen:getID())
    define "mtsText"            (idGen())
    define "mtsFont"            (idGen())
    define "mtsScaleX"          (idGen())
    define "mtsScaleY"          (idGen())
    define "mtsColor"           (idGen())
    define "mtsColorCoded"      (idGen())
    define "mtsBackgroundColor"  (idGen())   -- 文本段背景色 (nil=透明)
    define "mtsShadow"           (idGen())   -- 阴影 {offsetX, offsetY, color, outline}
    define "mtsRotation"         (idGen())   -- 旋转角度 (度)
    define "mtsRotationCenterX"  (idGen())   -- 旋转中心 X (相对)
    define "mtsRotationCenterY"  (idGen())   -- 旋转中心 Y (相对)
end

-- dgsImageSegment IDs
do
    local idGen = dgsIDGenerator(gEle2DIDGen:getID())
    define "misTexture"         (idGen())
    define "misWidth"           (idGen())
    define "misHeight"          (idGen())
    define "misColor"           (idGen())
    define "misRotation"        (idGen())
    define "misRotationCenter"  (idGen())
end

-- dgsElementSegment IDs
do
    local idGen = dgsIDGenerator(gEle2DIDGen:getID())
    define "mesElement"         (idGen())
    define "mesWidth"           (idGen())
    define "mesHeight"          (idGen())
end

-- dgsTextRenderer IDs
do
    local idGen = dgsIDGenerator(gEle2DIDGen:getID())
    define "mtrSegments"        (idGen())   -- 片段列表
    define "mtrLines"           (idGen())   -- 布局后的行数据
    define "mtrLineHeight"      (idGen())   -- 行高
    define "mtrLineSpacing"     (idGen())   -- 行间距
    define "mtrWordBreak"       (idGen())   -- 换行模式
    define "mtrAlignX"          (idGen())   -- 水平对齐
    define "mtrAlignY"          (idGen())   -- 垂直对齐
    define "mtrClip"            (idGen())   -- 是否裁剪
    define "mtrBackgroundColor" (idGen())   -- 背景色 (nil=透明)
    define "mtrContentWidth"    (idGen())   -- 内容宽度
    define "mtrContentHeight"   (idGen())   -- 内容高度
    define "mtrSelectable"      (idGen())   -- 是否可选择
    define "mtrSelection"       (idGen())   -- 选择状态
    define "mtrCaret"           (idGen())   -- 光标状态
    define "mtrCacheEnabled"    (idGen())   -- 是否启用缓存
    define "mtrCacheDirty"      (idGen())   -- 缓存脏标记
end

-- rtCacheManager IDs
do
    local idGen = dgsIDGenerator()
    define "grtcTexture"      (idGen())   -- RenderTarget 纹理
    define "grtcWidth"        (idGen())   -- 缓存宽度
    define "grtcHeight"       (idGen())   -- 缓存高度
    define "grtcDirty"        (idGen())   -- 脏标记
    define "grtcOwner"        (idGen())   -- 所属元素
    define "grtcLastUsed"     (idGen())   -- 最后使用时间
    define "grtcProperties"   (idGen())   -- 额外属性
    define "grtcCacheLayer"   (idGen())   -- 缓存层级 (2=独立, 3=图集)
    define "grtcAtlasSlot"    (idGen())   -- 图集槽位信息 (第三层)
end

