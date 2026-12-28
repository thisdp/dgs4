--[[
================================================================================
DGS4 drawable object layer (shared low-level layer L1)
================================================================================

Responsibility: answer two questions uniformly —
  1. "What is this handle?" (a DGS instance? a native MTA resource? or a plugin object?)
  2. "Which function should draw it?"

Things in DGS that can be drawn to the screen fall into four categories:

  1. DGS instances        —— have their own render() method, called directly by the render tree
  2. Native MTA resources  —— shader / texture / material / renderTarget / screenSource
                          dxDrawImage / dxDrawImageSection can consume them directly
  3. Atlas section tables  —— {texture, u, v, w, h}, handled by dxDrawImageSection
  4. Plugin objects       —— custom drawable types registered by third parties, need a registry lookup

Category 4 needs a "plugin name -> draw function" registry. The old version called this table dgsCustomTexture,
and element data dgsElementData (a global table keyed by MTA element). The old design had two problems:

  a) dgsElementData duplicated the element's own data; easy to miss on destroy, so long runs must leak;
  b) type and field names were scattered with no single source of truth — the "dgs-dxcustomrenderer"
     fixed this round was a mismatch against the new type name "dgs-customrenderer",
     and it failed silently: dgsDrawImage indexed nil directly and only blew up when actually drawing.

New design:
  - element data always goes through instance.dt (single source of truth), no second table
  - the plugin registry is gDGSCustomTexture, writable only via dgsRegisterCustomTexture
  - elements declare their plugin name in dt.asPlugin
  - resolution goes through dgsResolveDrawableInstance (strict version, see below)
]]

-- ==================== Plugin registry ====================

-- plugin name -> draw function
-- Draw function signature (same as old dgsCustomTexture, for easy migration of old plugins):
--   function(posX, posY, width, height, _, _, _, _, drawable,
--            rotation, rotationX, rotationY, color, postGUI, isInRndTgt)
gDGSCustomTexture = {}

-- Register a custom drawable type.
-- pluginName: unique name; elements use it via dt.asPlugin = pluginName
-- drawFunction: see the signature above
function dgsRegisterCustomTexture(pluginName, drawFunction)
	if type(pluginName) ~= "string" then return false end
	if type(drawFunction) ~= "function" then return false end
	gDGSCustomTexture[pluginName] = drawFunction
	return true
end

function dgsUnregisterCustomTexture(pluginName)
	if type(pluginName) ~= "string" then return false end
	if gDGSCustomTexture[pluginName] == nil then return false end
	gDGSCustomTexture[pluginName] = nil
	return true
end

-- Get the plugin draw function; nil if unregistered (caller falls back to native drawing)
function dgsGetCustomTextureDrawer(pluginName)
	if type(pluginName) ~= "string" then return nil end
	return gDGSCustomTexture[pluginName]
end

-- ==================== Handle resolution ====================

-- Strict resolution: only accepts "this handle is itself a DGS instance", no walk up the parent chain.
--
-- The difference from dgsResolveInstance is fundamental here, not a style issue:
-- during drawing, walking the parent chain would make a native shader that happens to be parented under a DGS element
-- via setElementParent be misjudged as that DGS instance, so what should go through dxDrawImage
-- goes through custom drawing instead — showing up as "image drawn wrong/not drawn", and extremely hard to locate.
-- Event semantics are "bubbling", so walking the parent chain is right; draw semantics are "what is it itself", so it is not.
--
-- The implementation lives in dgsResolveInstanceStrict in function.lua: the property system needs the same semantics,
-- and two copies would drift sooner or later. This name is kept as a [call-site marker] —
-- seeing dgsResolveDrawableInstance tells you strict resolution is required here and cannot be swapped for the walking version.
dgsResolveDrawableInstance = dgsResolveInstanceStrict

-- Get the handle's plugin type name.
-- Same semantics as old dgsGetPluginType: if the element declared asPlugin use it,
-- otherwise fall back to dgsTypeOf (native resources get "shader"/"texture"/... etc.).
function dgsGetPluginType(mixed)
	local instance = dgsResolveDrawableInstance(mixed)
	if instance and instance.dt.asPlugin then
		return instance.dt.asPlugin
	end
	return dgsTypeOf(mixed)
end

-- Whether this drawable has custom drawing disabled (falls back to dxDrawImage)
function dgsIsCustomTextureDisabled(mixed)
	local instance = dgsResolveDrawableInstance(mixed)
	return (instance and instance.dt.disableCustomTexture) and true or false
end

-- ==================== Self-check ====================

-- Flatten the resolution result of a drawable handle into one readable line, for commands like /dgsdebugdraw.
-- Such "resolution result visible" tools are provided deliberately: many bugs this round were
-- "resolution failed but nobody noticed"; printing the process anytime is far cheaper than adding logs afterward.
function dgsDescribeDrawable(mixed)
	local instance = dgsResolveDrawableInstance(mixed)
	local pluginType = dgsGetPluginType(mixed)
	local drawer = dgsGetCustomTextureDrawer(pluginType)
	return string.format(
		"type=%s plugin=%s drawer=%s disabled=%s isInstance=%s",
		tostring(dgsTypeOf(mixed)),
		tostring(pluginType),
		drawer and "yes" or "no",
		dgsIsCustomTextureDisabled(mixed) and "yes" or "no",
		instance and "yes" or "no")
end

-- Should this thing use a registered draw method? Normal textures return nil. Asked on every draw, so reject the most common case first.
-- When other places (compat layer) also have their own registrations, put them in gDrawerFinders.
gDrawerFinders = {}
function dgsFindDrawer(image)
	local instance = type(image) == "table" and image or gElementsByMTAElement[image]
	if instance then
		if instance.dt.disableCustomTexture then return nil end
		return gDGSCustomTexture[instance.dt.asPlugin or instance.dt.type]
	end
	for i = 1, #gDrawerFinders do
		local drawer = gDrawerFinders[i](image)
		if drawer then return drawer end
	end
	return next(gDGSCustomTexture) and isElement(image) and gDGSCustomTexture[getElementType(image)] or nil
end
