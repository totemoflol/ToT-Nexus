-- A phone or tablet: small screen, fingers only. Needs TOUCH, VIEWX and VIEWY.
SIM.boot()
SIM.run(4)
local config = SIM.settings("ui.theme=" .. (THEME or "Galaxy"))
local window = SIM.window()
local round = window.Toggle.Button

local function tap(object, wait)
    SIM.press(object, true)
    SIM.run(wait or 0.5)
end
local function openByTouch(tab, text)
    tap(window.TabsByName[tab].Button)
    SIM.check("the tab " .. tab .. " opens", window.SelectedTab == window.TabsByName[tab])
    return SIM.open(tab, text)
end
local function overlap(a, b)
    if not a.Visible then
        return false
    end
    local p, s, q, t = a.AbsolutePosition, a.AbsoluteSize, b.AbsolutePosition, b.AbsoluteSize
    return p.X < q.X + t.X and q.X < p.X + s.X and p.Y < q.Y + t.Y and q.Y < p.Y + s.Y
end

SIM.run(1)
local size = window.Main.AbsoluteSize
SIM.check("the window fits the screen", size.X <= VIEWX and size.Y <= VIEWY)
SIM.check("the round button is off the window", not overlap(round, window.Main))

local list = SIM.find(openByTouch("Farming", "Field"), function(object)
    return object:IsA("TextButton")
end)
tap(list)
tap(list)
local switchFrame = openByTouch("Farming", "Make Honey")
local switch = SIM.find(switchFrame, function(object)
    return object:IsA("TextButton") and object.Name ~= "Info"
end) or switchFrame
local before = config.get("convert.convertHoney")
tap(switch)
SIM.check("a switch turns", config.get("convert.convertHoney") ~= before)
tap(switch)

-- the button of a feature's row: a finger beside it, up to the next row, still opens the mini window
do
    local row = openByTouch("Farming", "Make Honey")
    local open, scale = SIM.named(row, "Open"), window.Scale.Scale
    local at, wide = open.AbsolutePosition, open.AbsoluteSize
    SIM.print(("the button takes %.0f x %.0f px"):format(wide.X, wide.Y))
    SIM.check("it is as big as it was made", wide.X >= 49 * scale and wide.Y >= 35 * scale)
    for index, corner in ipairs({ Vector2.new(0.04, 0.05), Vector2.new(0.96, 0.05), Vector2.new(0.04, 0.95), Vector2.new(0.96, 0.95) }) do
        SIM.click(at.X + wide.X * corner.X, at.Y + wide.Y * corner.Y, true)
        SIM.run(0.5)
        SIM.check("corner " .. index .. " opens it", window.OverlayPanel ~= nil and SIM.find(window.OverlayPanel, function(object)
            return object:IsA("TextLabel") and object.Text == "Make Honey"
        end) ~= nil)
        window:CloseOverlays()
        SIM.run(0.5)
    end
    local rows = {}
    for _, column in ipairs({ window.SelectedTab.Left, window.SelectedTab.Right }) do
        for _, object in ipairs(column:GetDescendants()) do
            if object.Name == "Open" or object.Name == "Power" or object.Name == "Info" then
                table.insert(rows, object)
            end
        end
    end
    local touching = 0
    for index, one in ipairs(rows) do
        for other = index + 1, #rows do
            local p, s, q, t = one.AbsolutePosition, one.AbsoluteSize, rows[other].AbsolutePosition, rows[other].AbsoluteSize
            if p.X + 0.5 < q.X + t.X and q.X + 0.5 < p.X + s.X and p.Y + 0.5 < q.Y + t.Y and q.Y + 0.5 < p.Y + s.Y then
                touching += 1
            end
        end
    end
    SIM.check(("none of the %d small buttons lies on another"):format(#rows), #rows > 25 and touching == 0)
end

tap(round.Visible and round or SIM.named(window.TitleBar.Frame, "Hide"), 0.8)
SIM.check("the window hides", not window.Visible)
SIM.check("the round button is there then", round.Visible)
tap(round, 0.8)
SIM.check("and brings it back", window.Visible)

local place = window.Main.AbsolutePosition
SIM.drag(place.X + size.X * 0.4, place.Y + 12, place.X + size.X * 0.4 + 40, place.Y + 32, 8, true)
SIM.run(0.5)
SIM.check("the window moves with the finger", (window.Main.AbsolutePosition - place).Magnitude > 20)
local place, right = round.AbsolutePosition, window.Main.AbsolutePosition + window.Main.AbsoluteSize
local room = math.max(window.Main.AbsolutePosition.X, VIEWX - right.X) >= 62
SIM.check("the round button is still off it, or on top at the side with more room", not overlap(round, window.Main) or not room
    and window.Hud.DisplayOrder > window.Gui.DisplayOrder and (place.X < VIEWX / 2) == (window.Main.AbsolutePosition.X > VIEWX - right.X))

window:SetVisible(false)
SIM.run(0.5)
local x, y = SIM.centre(round)
SIM.drag(x, y, VIEWX / 2, VIEWY / 2, 8, true)
SIM.run(0.5)
window:SetVisible(true)
SIM.run(0.5)
SIM.check("put somewhere by hand, it stays there", window.Toggle.Chosen == true and round.Visible)
config.set("ui.mobilebutton", false)
SIM.run(0.3)
SIM.check("it can be switched off", not round.Visible)
window:SetVisible(false)
SIM.run(0.3)
SIM.check("but not while it is the only way back", round.Visible)
SIM.report()
