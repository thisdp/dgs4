--[[
================================================================================
dgsHTMLLoader — HTML string → DGS rich text table converter

Standalone HTML parsing tool. Converts an HTML markup string into the segment table accepted by setText().

Usage:
  local segments = dgsHTMLLoader.parse("<b>Bold</b> <font color='#FF0000'>Red</font>")
  label:setText(segments)

  -- or directly:
  label:setText(dgsHTMLLoader.parse(htmlString))
================================================================================
]]

-- Parse XML-like attribute string:  color='#FF0000' size="12" bold
-- Returns {name=value, ...}
local function parseAttrs(attrStr)
    local attrs = {}
    for k, v in attrStr:gmatch("(%w+)%s*=%s*\"([^\"]*)\"") do attrs[k] = v end
    for k, v in attrStr:gmatch("(%w+)%s*=%s*'([^']*)'") do attrs[k] = v end
    for k in attrStr:gmatch("%s+(%w+)%s*") do
        if not attrs[k] and k ~= "=" then attrs[k] = true end
    end
    return attrs
end

-- color parsing goes through utils/color.lua
local function parseColor(colorStr)
    if not colorStr then return nil end
    local c = dgsCSSParseColor(colorStr)
    if not c then return nil end
    return fromcolor(c)
end

-- Apply a tag's style on top of the base style, returning a new style table
local function applyTagStyle(tag, attrs, base)
    local s = {}
    for k, v in pairs(base) do s[k] = v end
    tag = tag:lower()

    if tag == "font" then
        if attrs.color then
            local r, g, b, a = parseColor(attrs.color)
            if r then s.color = tocolor(r, g, b, a or 255) end
        end
        if attrs.size then s.scale = tonumber(attrs.size) or s.scale end
        if attrs.font then s.font = attrs.font end
    elseif tag == "b" or tag == "bold" or tag == "strong" then
        s.bold = true
    elseif tag == "i" or tag == "italic" or tag == "em" then
        s.italic = true
    elseif tag == "h1" then
        s.scale = 2; s.bold = true
    elseif tag == "h2" then
        s.scale = 1.5; s.bold = true
    elseif tag == "h3" then
        s.scale = 1.25; s.bold = true
    elseif tag == "code" then
        s.color = tocolor(200, 200, 200, 255)
        s.font = "monospace"
    end
    return s
end

-- Tokenize HTML into {type, tag, attrs} or {type, content} tokens.
-- Uses string.find to jump between <tags>, O(tags) not O(chars).
local function tokenize(html)
    local tokens = {}
    local pos = 1

    while pos <= #html do
        local tagStart = html:find("<", pos, true)
        if tagStart then
            if tagStart > pos then
                tokens[#tokens + 1] = { type = "text", content = html:sub(pos, tagStart - 1) }
            end
            local tagEnd = html:find(">", tagStart + 1, true)
            if not tagEnd then
                tokens[#tokens + 1] = { type = "text", content = html:sub(tagStart) }
                break
            end
            local inner = html:sub(tagStart + 1, tagEnd - 1)

            if inner:sub(-1) == "/" then  -- self-closing
                inner = inner:sub(1, -2)
                local tag = inner:match("^(%w+)") or ""
                tokens[#tokens + 1] = { type = "tag_self_closing", tag = tag,
                    attrs = parseAttrs(inner:sub(#tag + 1)) }
            elseif inner:sub(1, 1) == "/" then  -- closing
                local tag = inner:sub(2):match("^(%w+)") or ""
                tokens[#tokens + 1] = { type = "tag_close", tag = tag }
            else  -- opening
                local tag = inner:match("^(%w+)") or ""
                tokens[#tokens + 1] = { type = "tag_open", tag = tag,
                    attrs = parseAttrs(inner:sub(#tag + 1)) }
            end
            pos = tagEnd + 1
        else
            tokens[#tokens + 1] = { type = "text", content = html:sub(pos) }
            break
        end
    end
    return tokens
end

--[[
================================================================================
dgsHTMLLoader — Public API
================================================================================
]]
dgsHTMLLoader = {}

-- Parse an HTML string into a table of segment descriptors.
-- Returns a table suitable for label:setText().
--
-- Supported tags:
--   <b>, <strong>       bold text
--   <i>, <em>           italic text
--   <font color= scale= font=>  styled text
--   <h1>, <h2>, <h3>    headings
--   <code>              monospace
--   <br/>               line break
--
-- Example:
--   dgsHTMLLoader.parse("<b>Hello</b> <font color='#FF0000'>World</font>")
--   → {
--       { text = "Hello", bold = true },
--       { text = " ",     color = tocolor(255,255,255,255) },
--       { text = "World", color = tocolor(255,0,0,255) },
--     }
function dgsHTMLLoader.parse(html)
    if not html or #html == 0 then return {} end

    local tokens = tokenize(html)
    local segments = {}
    local styleStack = {{
        color = tocolor(255, 255, 255, 255),
        font = "default",
        scale = 1,
        bold = false,
        italic = false,
    }}

    for _, token in ipairs(tokens) do
        if token.type == "text" then
            local style = styleStack[#styleStack]
            if #token.content > 0 then
                segments[#segments + 1] = {
                    text = token.content,
                    color = style.color,
                    font = style.font,
                    scale = style.scale,
                    bold = style.bold,
                    italic = style.italic,
                }
            end
        elseif token.type == "tag_open" then
            local newStyle = applyTagStyle(token.tag, token.attrs, styleStack[#styleStack])
            styleStack[#styleStack + 1] = newStyle
        elseif token.type == "tag_close" then
            if #styleStack > 1 then
                styleStack[#styleStack] = nil
            end
        elseif token.type == "tag_self_closing" then
            if token.tag == "br" then
                segments[#segments + 1] = { text = "\n" }
            end
        end
    end

    return segments
end

-- Check if a string contains HTML markup
function dgsHTMLLoader.isHTML(text)
    return type(text) == "string" and text:find("<[%w/][^>]*>") ~= nil
end
