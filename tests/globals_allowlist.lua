-- Globals that are provided from outside the scanned resource and are therefore not
-- definitions inside it. MTA client functions come from tests/sim/builtin.lua, and DGS
-- exports / on-demand (wake=) functions from meta.xml and dgsComponents.xml; only the
-- remaining platform names are listed here.
return {
    -- Lua 5.1 standard globals and libraries (MTA adds utf8 and newproxy)
    "_G", "_VERSION", "assert", "collectgarbage", "dofile", "error", "gcinfo",
    "getfenv", "getmetatable", "ipairs", "load", "loadfile", "loadstring", "module",
    "newproxy", "next", "pairs", "pcall", "print", "rawequal", "rawget", "rawset",
    "require", "select", "setfenv", "setmetatable", "tonumber", "tostring", "type",
    "unpack", "utf8", "xpcall", "coroutine", "debug", "io", "math", "os", "package",
    "string", "table",

    -- MTA globals that are values rather than functions, and the variables supplied to
    -- event handlers by MTA itself.
    "root", "resource", "resourceRoot", "localPlayer", "exports", "source", "this",
    "client", "eventName", "sourceResource", "sourceResourceRoot", "sourceTimer", "guiRoot",
    "get", "hash", "inspect", "fromJSON", "toJSON",
    "Vector2", "Vector3", "Vector4", "Matrix", "Color",

    -- MTA server functions used by update.lua; tests/sim/builtin.lua only lists client functions.
    "aclGetGroup", "getAccountName", "getPlayerAccount", "hasObjectPermissionTo",
    "isObjectInACLGroup",

    -- Supplied to compatibility code by the DGS import function, its custom function
    -- environments, or the object-oriented compatibility layer.
    "dgsImportHead", "attachedFnc", "dgsGetInstance", "dgsGetInstanceByType",

    -- Optional debug switch read by bootloader.lua when a developer sets it.
    "gDGSKeepProcessed",
}
