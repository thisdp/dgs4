--[[
================================================================================
DGS4 core utility library - basic data structures and global managers
================================================================================
]]

-- ==================== Constant definitions ====================
--Maximum integer that can be stored in a double which can tell apart X ~= X+1.
dgsMaxDoubleInteger = 2^52

-- ==================== ID generator ====================
function dgsIDGenerator(index)
    local selfID = setmetatable({index or 0},{
		__call = function(self)
			self[1] = self[1] + 1
			return self[1]
		end,
		__index = {
			getID = function(self)
				return self[1]
			end
		}
	})
    return selfID
end

-- ==================== Global state management ====================
-- These are the global state tables of the DGS4 core system

-- GUI tree root node list (determines the render order of top-level windows)
gRenderRoots = {}

-- Global render settings (old dgsGetRenderSetting / dgsSetRenderSetting read and write the same table)
gDGSRenderSettings = {
    renderPriority = "normal",
    postGUI = false,
}

-- Dirty element list (elements that need updating)
gDirtyList = {}

-- MTA Element -> DGS instance reverse-lookup table
-- Old APIs pass MTA Elements as handles a lot (the source in onDgs* callbacks is one too),
-- so this table is what lets us get the DGS instance back from an MTA Element.
-- Maintained by dgsElement.lua on create/destroy.
gElementsByMTAElement = {}

-- ==================== Element state management ====================
-- Use one shared table for element state such as focus and hover (see MouseData in old_dgs)
gElementState = {
    hovered = nil,              -- Element currently hovered by the mouse
    focused = nil,              -- Element currently focused
    focusChain = {},            -- Focus chain (from window down to the specific control)
    clickCandidates = {},       -- Clicked element (supports multiple buttons)
    multiClickState = {},       -- Multi-click state tracking (for double-click detection)
}

-- ==================== Input state management ====================
-- Unified input state management (mouse, keyboard, etc.)
gInputState = {
    -- Mouse position
    mousePos = {x = 0, y = 0, screenX = 0, screenY = 0},
    lastMousePos = {x = 0, y = 0},
    
    -- Key state
    keyDown = {},               -- Currently pressed keys
    
    -- Input focus
    textInputFocus = nil,       -- Element with text input focus
}

-- Compatibility interface (so existing code does not break)
function getHoveredElement()
    return gElementState.hovered
end

function setHoveredElement(element)
    gElementState.hovered = element
end

function getFocusedElement()
    return gElementState.focused
end

function setFocusedElement(element)
    gElementState.focused = element
end


-- Per-frame stats; the debug layer (/debugdgs) displays them
gRenderStats = {
    frameCount = 0,             -- Frame number
    elementsUpdated = 0,        -- Elements relaid out this frame
    elementsPainted = 0,        -- Elements redrawn this frame
}

-- ==================== Global Lua macro definitions ====================

--lua 5.1 color macros
--[[
MTA colors are 0xAARRGGBB (see DGS3's white = 0xFFFFFFFF / red = 0xFFFF0000),
so channel extraction must shift by powers of 2: R in bits 16-23, G bits 8-15, B bits 0-7, A bits 24-31.

This used to be written as `(@color / 0xFFFF) % 0xFF` / `(@color / 0xFF) % 0xFF`,
but 0xFFFF = 65535 (not 65536) and 0xFF = 255 (not 256). It is not "a little off":
white (0xFFFFFFFF) would split into R=2, A=1, so every element that multiplies opacity by getA()
ends up with alpha ≈ 1/255 — the whole UI becomes nearly invisible and colors bleed into neighboring channels.
]]
--[[
Channel extraction always uses the integer form "modulo first, then divide", and never nests FLR.
Reason: the preprocessor substitutes macro arguments with string.gsub, and '%' in an argument is eaten as an escape
(for example, writing getR(x) as FLR((x / 0x10000) % 0x100) expands to ((x / 0x10000)  0x100)).
So only expressions that do not produce fractions and do not need floor are used here.
]]
define "getR(@color)" "(((@color % 0x1000000) - (@color % 0x10000)) / 0x10000)"
define "getG(@color)" "(((@color % 0x10000) - (@color % 0x100)) / 0x100)"
define "getB(@color)" "(@color % 0x100)"
define "getA(@color)" "((@color - (@color % 0x1000000)) / 0x1000000)"

-- Build a color from channels / replace alpha (keeping RGB). FLR ensures the result lands on integer channels.
define "dgsColor(@r,@g,@b,@a)" "(FLR(@b) + FLR(@g) * 0x100 + FLR(@r) * 0x10000 + FLR(@a) * 0x1000000)"
define "dgsAlphaColor(@rgb,@a)" "((@rgb - @rgb % 0x1000000) + FLR(@a) * 0x1000000)"
define "FLR(@x)" "(@x-@x%1)"

-- Public type names follow DGS 3: dgs-button → dgs-dxbutton
local legacyNames = {}
function dgsLegacyTypeName(typeName)
	local name = legacyNames[typeName]
	if not name then
		name = typeName:gsub("^dgs%-", "dgs-dx", 1)
		legacyNames[typeName] = name
	end
	return name
end
