-- The round button that opens and hides the window: never under the window, on any screen (UI/ToggleButton).
-- VIEWX, VIEWY = the screen; TOUCH = a phone. OLD = true: a place saved by an earlier version.
SIM.layoutEvery = 0
local PLAYER = game:GetService("Players").LocalPlayer.Name
if OLD then
    FOLDERS["AtlasX"], FOLDERS["AtlasX/cache"], FOLDERS["AtlasX/configs"] = true, true, true
    FILESYS["AtlasX/configs/ToT Hub.json"] = '{"autofarm":{"enabled":false}}'
    FILESYS["AtlasX/cache/own-" .. PLAYER .. ".json"] = '{"ui.buttonplace":[0.5,-24,0,52]}'
end
SIM.boot()
SIM.layoutEvery = 1
SIM.run(2)
local config = SIM.settings("ui.animations=false")
local window = SIM.window()
local round = window.Toggle.Button
local function box(object)
    local place, size = object.AbsolutePosition, object.AbsoluteSize
    return place.X, place.Y, place.X + size.X, place.Y + size.Y
end
local function apart()
    local a, b, c, d = box(round)
    local e, f, g, h = box(window.Main)
    return c <= e or a >= g or d <= f or b >= h
end
local function onScreen(object)
    local left, top, right, bottom = box(object)
    local inset = window.Hud.AbsolutePosition.Y
    return left >= 0 and right <= VIEWX and top >= inset and bottom <= VIEWY + inset
end
local function state(what)
    local left, top, right, bottom = box(round)
    SIM.print(what, ("button %d,%d - %d,%d"):format(left, top, right, bottom), ("window %d,%d - %d,%d"):format(box(window.Main)))
end
state("at the start")
SIM.check("it is there, at the left side", round.Visible and onScreen(round) and select(1, box(round)) < 10)
SIM.check("not near the top", select(2, box(round)) > VIEWY * 0.2)
SIM.check("not under the window, nor over it", apart())
SIM.check("the window is on the screen", onScreen(window.Main))
for _, scale in ipairs({ 150, 50, 100 }) do
    config.set("ui.scale", scale)
    SIM.run(0.5)
    state("scale " .. scale)
    SIM.check(("at %d %% too"):format(scale), apart() and onScreen(round) and onScreen(window.Main))
end
-- the window over its place: it goes to the other side
local x, y = window.Main.AbsolutePosition.X + 120, window.Main.AbsolutePosition.Y + 12
SIM.drag(x, y, x - VIEWX, y, 10, TOUCH)
SIM.run(1)
state("window to the left")
SIM.check("the window dragged over there: the button is on the right, or on top of all", (apart() or not TOUCH and window.Hud.DisplayOrder > window.Gui.DisplayOrder) and onScreen(round))
SIM.check("it lies on top of the window", window.Hud.DisplayOrder > window.Gui.DisplayOrder)
-- it hides and shows
SIM.press(round, TOUCH)
SIM.run(1)
SIM.check("a press hides the window", not window.Visible and round.Visible)
SIM.press(round, TOUCH)
SIM.run(1)
SIM.check("another one brings it back", window.Visible)
-- the game's own menu opens at the left edge (its pages wait outside of the screen)
do
    window:_put(window:_middle())
    window.PlacedByHand = false
    window.Toggle:Place()
    SIM.run(0.5)
    local menus = SIM.w.mk("Frame", { Name = "Menus", Position = UDim2.fromOffset(0, 20), Size = UDim2.fromOffset(200, 275), BackgroundTransparency = 1 }, SIM.w.screenGui)
    local pages = SIM.w.mk("Frame", { Name = "Children", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1 }, menus)
    local quests = SIM.w.mk("Frame", { Name = "Quests", Position = UDim2.fromScale(-1.01, 0), Size = UDim2.fromOffset(200, 275) }, pages)
    SIM.run(1)
    local home = select(1, box(round))
    SIM.check("a closed menu moves nothing", home < 10)
    window:SetVisible(false)
    quests.Position = UDim2.fromScale(0, 0)
    SIM.run(1)
    state("the game's menu open")
    SIM.check("an open one pushes it aside", select(1, box(round)) >= 200 and onScreen(round))
    SIM.press(round, TOUCH)
    SIM.run(1)
    state("and the window")
    SIM.check("not onto the window", window.Visible and apart() and onScreen(round))
    window:SetVisible(false)
    quests.Position = UDim2.fromScale(-1.01, 0)
    SIM.run(1)
    SIM.check("closed again: back at the edge", select(1, box(round)) == home)
    menus:Destroy()
    window:SetVisible(true)
    SIM.run(1)
end
-- put somewhere by hand it stays there, also next time
local cx, cy = SIM.centre(round)
SIM.drag(cx, cy, VIEWX * 0.3, VIEWY * 0.8, 8, TOUCH)
SIM.run(3)
local left, top = box(round)
getgenv().AtlasX.Reload()
SIM.run(12)
local again = SIM.window().Toggle.Button
SIM.check("where it was put", math.abs(again.AbsolutePosition.X - left) < 2 and math.abs(again.AbsolutePosition.Y - top) < 2)
SIM.report()
