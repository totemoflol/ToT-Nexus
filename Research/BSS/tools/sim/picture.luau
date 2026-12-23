--[[
    picture.luau
    SIM.snap("name") writes what is on the screen as drawing instructions; draw.js makes a PNG of them.
]]

do
    local realprint = SIM.print
    local function rgb(c)
        return { mathfloor(c.R * 255 + 0.5), mathfloor(c.G * 255 + 0.5), mathfloor(c.B * 255 + 0.5) }
    end
    local function gradOf(rec)
        local g
        for _, c in ipairs(rec.ch) do
            if c.cls.name == "UIGradient" and P(c, "Enabled") then
                g = c
            end
        end
        if not g then
            return nil
        end
        local out = { c = {}, t = {}, rot = P(g, "Rotation"), ox = P(g, "Offset").X, oy = P(g, "Offset").Y }
        for _, k in ipairs(P(g, "Color").Keypoints) do
            table.insert(out.c, { k.Time, rgb(k.Value) })
        end
        for _, k in ipairs(P(g, "Transparency").Keypoints) do
            table.insert(out.t, { k.Time, k.Value })
        end
        return out
    end
    local function node(rec, px, py)
        local S = rec.S or 1
        local o = {
            k = rec.cls.name,
            n = P(rec, "Name"),
            x = rec.ax - px,
            y = rec.ay - py,
            w = rec.aw,
            h = rec.ah,
            z = P(rec, "ZIndex"),
            ch = {},
        }
        local rot = P(rec, "Rotation")
        if rot ~= 0 then
            o.rot = rot
        end
        if P(rec, "ClipsDescendants") or rec.cls.isa.ScrollingFrame then
            o.clip = true
        end
        o.bg, o.bt = rgb(P(rec, "BackgroundColor3")), P(rec, "BackgroundTransparency")
        o.grad = gradOf(rec)
        for _, c in ipairs(rec.ch) do
            if c.cls.name == "UICorner" then
                local r = P(c, "CornerRadius")
                o.corner = r.Scale * mathmin(rec.aw, rec.ah) + r.Offset * S
            elseif c.cls.name == "UIStroke" and P(c, "Enabled") then
                o.strokes = o.strokes or {}
                table.insert(
                    o.strokes,
                    {
                        c = rgb(P(c, "Color")),
                        t = P(c, "Transparency"),
                        th = P(c, "Thickness") * S,
                        border = P(c, "ApplyStrokeMode").Name == "Border"
                            or rec.cls.isa.TextLabel ~= true
                                and rec.cls.isa.TextButton ~= true
                                and rec.cls.isa.TextBox ~= true,
                        grad = gradOf(c),
                    }
                )
            end
        end
        if rec.cls.isa.ImageLabel or rec.cls.isa.ImageButton then
            o.img, o.ic, o.it = P(rec, "Image"), rgb(P(rec, "ImageColor3")), P(rec, "ImageTransparency")
            o.st = P(rec, "ScaleType").Name
        end
        if rec.cls.isa.TextLabel or rec.cls.isa.TextButton or rec.cls.isa.TextBox then
            local text = P(rec, "Text")
            local tc = P(rec, "TextColor3")
            if rec.cls.name == "TextBox" and text == "" then
                text, tc = P(rec, "PlaceholderText"), P(rec, "PlaceholderColor3")
            end
            if text ~= "" then
                local size = P(rec, "TextSize")
                if P(rec, "TextScaled") then
                    size = mathmin(rec.h, 40)
                end
                local f, fs = fontOf(P(rec, "Font"))
                o.text, o.tc, o.tt, o.font, o.ts, o.em =
                    text,
                    rgb(tc),
                    P(rec, "TextTransparency"),
                    P(rec, "Font").Name,
                    size * S,
                    size * S / (f.asc + f.desc) * fs
                o.xa, o.ya, o.wrap, o.trunc, o.rich =
                    P(rec, "TextXAlignment").Name,
                    P(rec, "TextYAlignment").Name,
                    P(rec, "TextWrapped"),
                    P(rec, "TextTruncate").Name ~= "None",
                    P(rec, "RichText")
                local l, r, t, b = padOf(rec, rec.w, rec.h)
                o.pad = { l * S, r * S, t * S, b * S }
            end
        end
        if
            o.clip
            and rec.cls.isa.ScrollingFrame
            and P(rec, "ScrollBarThickness") > 0
            and (rec.canvasH or 0) > rec.ah + 0.5
        then
            local th = P(rec, "ScrollBarThickness") * S
            local cp = P(rec, "CanvasPosition").Y
            o.bar = {
                w = th,
                y = cp / rec.canvasH * rec.ah,
                h = rec.ah * rec.ah / rec.canvasH,
                c = rgb(P(rec, "ScrollBarImageColor3")),
                t = P(rec, "ScrollBarImageTransparency"),
            }
        end
        for i, c in ipairs(rec.ch) do
            if c.cls.isa.GuiObject and P(c, "Visible") and c.ax then
                table.insert(o.ch, node(c, rec.ax, rec.ay))
            end
        end
        return o
    end
    -- everything on screen, or only `guiName`
    function SIM.snap(name, filter)
        layoutAll()
        local guis = {}
        for _, root in ipairs(GUIROOTS) do
            for _, g in ipairs(root.ch) do
                if g.cls.name == "ScreenGui" and P(g, "Enabled") and P(g, "Name") ~= "ScreenGui" then
                    table.insert(guis, g)
                end
            end
        end
        table.sort(guis, function(a, b)
            return P(a, "DisplayOrder") < P(b, "DisplayOrder")
        end)
        local out = { w = VIEW.X, h = VIEW.Y, ch = {} }
        for order, g in ipairs(guis) do
            local layer = {
                k = "ScreenGui",
                n = P(g, "Name"),
                x = 0,
                y = 0,
                w = VIEW.X,
                h = VIEW.Y,
                z = order,
                bg = { 0, 0, 0 },
                bt = 1,
                ch = {},
            }
            for _, c in ipairs(g.ch) do
                if c.cls.isa.GuiObject and P(c, "Visible") and c.ax then
                    table.insert(layer.ch, node(c, 0, -36))
                end
            end
            table.insert(out.ch, layer)
        end
        realprint("@@SNAP " .. name .. " " .. SIM.json(out))
    end
end
