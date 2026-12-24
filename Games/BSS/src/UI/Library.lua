--[[
    UI/Library.lua
    The ToT Hub window. Colours, fonts and sizes are in UI/Theme.lua; the parts are

        UI/TitleBar      title, running task, collapse and hide
        UI/Sidebar       search box and tab buttons
        UI/Tab           a tab's button and page
        UI/Section       a folder of controls
        UI/Controls/*    one file per control
        UI/Panel         a mini window over it, with the settings of one feature
        UI/Tooltip       the description box behind every "?"
        UI/Search        what the search box shows
        UI/Chrome        shadow, border and the animated scene behind the window
        UI/ToggleButton  the round button that opens and hides the window
        UI/StatusPill    the running task beside that button while the window is hidden

    Themes come in two styles. "Classic" is the look of Atlas v1.0: layout and behaviour from its
    readable UI code (tab handler 236, tooltip handler 233, the editable UI factories) and from
    screenshots. "Modern" is ToT Hub's own. Both have the same controls in the same places.

        local window = Library.new({ Title = "ToT Hub", Version = "1.0.0" })
        local tab = window:AddTab({ Name = "Farming", Split = true })
        local section = tab:AddSection("Autofarm")              -- left column
        local other = tab:AddSection("Convert", true)           -- right column
        section:AddSwitch({ Text = "Enabled", Flag = "autofarm.enabled" })
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Animate = require("UI/Animate")
local Chrome = require("UI/Chrome")
local Create = require("UI/Create")
local Drag = require("UI/Drag")
local Env = require("Core/Env")
local Logger = require("Core/Logger")
local Logo = require("UI/Logo")
local Maid = require("Core/Maid")
local Notify = require("UI/Notify")
local Search = require("UI/Search")
local Services = require("Core/Services")
local Sidebar = require("UI/Sidebar")
local StatusPill = require("UI/StatusPill")
local Tab = require("UI/Tab")
local Theme = require("UI/Theme")
local TitleBar = require("UI/TitleBar")
local ToggleButton = require("UI/ToggleButton")
local Tooltip = require("UI/Tooltip")

local Library = {}

local Window = {}
Window.__index = Window

local SCREEN_MARGIN = 10 -- px kept free around the window on small screens
local RISE = 10 -- px the window rises when it is shown

local function screenGui(name, order, options, maid)
    local gui = Create("ScreenGui", {
        Name = name,
        ResetOnSpawn = false,
        ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
        IgnoreGuiInset = true,
        DisplayOrder = order,
    })
    Env.protectGui(gui)
    gui.Parent = options.Parent or Env.guiParent()
    return maid:Give(gui)
end

--[[
    options:
        Title, Version
        Size        Vector2 in UI px (default Theme.Sizes.Window)
        Scale       the user's own scale, 1 = 100 %
        State       optional: State.get(kind, key) / State.set(kind, key, value) remember the open
                    tab ("tab"), the folders ("folder") and where the window and its button were
                    put ("place")
]]
function Library.new(options)
    options = options or {}
    local self = setmetatable({}, Window)
    self.Title = options.Title or "ToT Hub"
    self.Version = options.Version and "v" .. options.Version or ""
    self.State = options.State
    self.Maid = Maid.new()
    self.Tabs = {}
    self.TabsByName = {}
    self.Controls = {} -- what the search looks through (UI/Search)
    self.Panels = {} -- every mini window, built or not (UI/Panel)
    self.Layers = {} -- the panels that are open, the top one last
    self.Hidden = {} -- frames hidden on purpose -> true
    self.Query = ""
    self.MissingFrames = {} -- Atlas features ToT Hub lacks ("!" controls and folders)
    self.ShowMissing = true
    self.Visible = true
    self.Minimized = false
    self.ToggleKey = Enum.KeyCode.RightShift
    self.UserScale = math.clamp(options.Scale or 1, 0.5, 1.5)
    local minimum = Theme.Sizes.MinWindow
    self.Size = options.Size and Vector2.new(math.max(options.Size.X, minimum.X), math.max(options.Size.Y, minimum.Y)) or Theme.Sizes.Window

    -- Three layers: the moving scene, the window, and the button and messages on top.
    local name = options.GuiName or "AtlasX"
    local behind = screenGui(name .. "Scene", 49, options, self.Maid)
    local gui = screenGui(name, 50, options, self.Maid)
    local hud = screenGui(name .. "Hud", 51, options, self.Maid)
    self.Gui = gui
    self.Hud = hud

    self.Scale = Create("UIScale", { Scale = 1 })
    self.Main = Create("Frame", {
        Name = "Main",
        Active = true, -- presses between the controls must not reach the game
        BackgroundColor3 = "@Window",
        BorderSizePixel = 0,
        ClipsDescendants = true,
        Size = UDim2.fromOffset(self.Size.X, self.Size.Y),
        Parent = gui,
    }, { Create.corner("WindowCorner"), self.Scale })
    self.Chrome = self.Maid:Give(Chrome.build(self, behind))
    self.Backdrop = self.Chrome.Backdrop
    self.TitleBar = TitleBar.build(self)
    Sidebar.build(self)
    self.Content = Create("Frame", {
        Name = "Content",
        BackgroundTransparency = 1,
        Parent = self.Main,
    })
    Theme.layout(self.Content, function(content, sizes)
        content.Position = UDim2.fromOffset(sizes.SidebarWidth, sizes.TopBarHeight)
        content.Size = UDim2.new(1, -sizes.SidebarWidth, 1, -sizes.TopBarHeight)
    end)
    Search.build(self)
    self:_buildOverlay()
    self:_buildGrip()
    self.Toggle = ToggleButton.build(self, hud)
    self.Pill = StatusPill.build(self, self.Toggle.Button)
    Notify.attach(hud)

    self.Maid:Give(Drag.stopAll)
    self.Maid:Give(Services.UserInputService.InputBegan:Connect(function(input, gameProcessed)
        if gameProcessed or self.Capturing then -- a key setting is waiting for its key
            return
        end
        if input.KeyCode == self.ToggleKey then
            self:SetVisible(not self.Visible)
        elseif self.StopKey and input.KeyCode == self.StopKey and self.OnStopKey then
            task.spawn(self.OnStopKey)
        end
    end))

    self:UpdateScale()
    self:_restorePlaces()
    gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
        self:UpdateScale()
        self:_keepOnScreen()
    end)
    return self
end

-- Panels over the window: mini windows, pickers, questions -----------------------
function Window:_buildOverlay()
    self.ClosedPanels = Create("Frame", { -- mini windows that were opened before wait here
        Name = "ClosedPanels",
        BackgroundTransparency = 1,
        Size = UDim2.fromScale(1, 1),
        Visible = false,
        Parent = self.Main,
    })
end

--[[
    Dims the window and shows the panel build(overlay) makes. One that is opened while another is there
    lies on it. A press beside it closes it. `keep`: it is not destroyed then, but kept for the next time.
    self.OverlayPanel is the top one.
]]
function Window:OpenOverlay(build, onClose, keep)
    self:HideTooltip()
    local layer = { Closed = onClose, Keep = keep }
    layer.Dim = Create("TextButton", {
        Name = "Overlay",
        Active = true,
        AutoButtonColor = false,
        BackgroundColor3 = Color3.new(0, 0, 0),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        Size = UDim2.fromScale(1, 1),
        Text = "",
        ZIndex = 20 + #self.Layers,
        Parent = self.Main,
    }, { Create.corner("WindowCorner") })
    layer.Dim.MouseButton1Click:Connect(function()
        self:CloseOverlay(layer.Panel)
    end)
    Animate.tween(layer.Dim, { BackgroundTransparency = 0.4 }, 0.15)
    table.insert(self.Layers, layer)
    layer.Panel = build(layer.Dim)
    self.OverlayPanel = layer.Panel
end

-- Closes the top panel, or `panel` and whatever lies on it.
function Window:CloseOverlay(panel)
    local first = #self.Layers
    for index, layer in ipairs(self.Layers) do
        if layer.Panel == panel then
            first = index
        end
    end
    for index = #self.Layers, math.max(first, 1), -1 do
        local layer = table.remove(self.Layers)
        local below = self.Layers[index - 1]
        self.OverlayPanel = below and below.Panel or nil
        if layer.Keep and layer.Panel then
            layer.Panel.Parent = self.ClosedPanels
        end
        layer.Dim:Destroy()
        if layer.Closed then
            layer.Closed()
        end
    end
    self:HideTooltip()
end

function Window:CloseOverlays()
    if #self.Layers > 0 then
        self:CloseOverlay(self.Layers[1].Panel)
    end
end

-- Place, size and scale --------------------------------------------------------

-- [Atlas] "resize" drag from the bottom-right corner.
function Window:_buildGrip()
    local grip = Create("TextButton", {
        Name = "Resize",
        AnchorPoint = Vector2.new(1, 1),
        Position = UDim2.fromScale(1, 1),
        Size = UDim2.fromOffset(20, 20),
        BackgroundTransparency = 1,
        Text = "",
        AutoButtonColor = false,
        ZIndex = 30,
        Parent = self.Main,
    })
    self.Grip = grip
    for index = 1, 2 do -- two short strokes across the corner
        Create("Frame", {
            Name = "Stroke",
            BorderSizePixel = 0,
            BackgroundColor3 = "@Text",
            BackgroundTransparency = 0.6,
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.new(1, -4 - index * 2, 1, -4 - index * 2),
            Size = UDim2.fromOffset(index * 4 + 1, 1),
            Rotation = -45,
            ZIndex = 30,
            Parent = grip,
        })
    end
    local startSize
    Drag.attach(grip, {
        Begin = function()
            startSize = self.Size
        end,
        Move = function(delta)
            self:SetSize(startSize + delta / self:PixelScale())
        end,
        End = function(moved)
            if moved and self.OnResized then
                task.spawn(self.OnResized, self.Size)
            end
        end,
    })
end

-- Screen px per UI px.
function Window:PixelScale()
    return math.max(self.Scale.Scale, 0.01)
end

-- px kept free on the right for the round button while it stands there.
function Window:_buttonRoom()
    return self.Toggle.Enabled and not self.Toggle.Chosen and ToggleButton.ROOM or SCREEN_MARGIN
end

-- Shrinks the window to a small screen and applies the user's own scale; its middle stays.
function Window:UpdateScale()
    local screen, size = self.Gui.AbsoluteSize, self.Size
    local fit, most = 1, math.huge
    if screen.X > 1 and screen.Y > 1 then
        local width = screen.X - SCREEN_MARGIN - self:_buttonRoom()
        most = math.min(width / size.X, (screen.Y - SCREEN_MARGIN) / size.Y)
        fit = math.min(1, width / size.X, (screen.Y - 2 * SCREEN_MARGIN) / size.Y)
    end
    local scale = math.max(0.4, math.min(fit * self.UserScale, most))
    local change = (self.Scale.Scale - scale) / 2
    self.Scale.Scale = scale
    if self.Place and change ~= 0 then
        self:_put(self.PlacedByHand and self.Place + UDim2.fromOffset(size.X * change, size.Y * change) or self:_middle())
        self.Toggle:Place()
    end
end

-- The open window on the screen: left, top, right, bottom (px).
function Window:Bounds()
    local screen, size = self.Gui.AbsoluteSize, self.Size * self.Scale.Scale
    local left = self.Place.X.Scale * screen.X + self.Place.X.Offset
    local top = self.Place.Y.Scale * screen.Y + self.Place.Y.Offset
    return left, top, left + size.X, top + size.Y
end

function Window:SetUserScale(scale)
    self.UserScale = math.clamp(scale, 0.5, 1.5)
    self:UpdateScale()
end

-- Window size in UI px, at least Theme.Sizes.MinWindow.
function Window:SetSize(size)
    local minimum = Theme.Sizes.MinWindow
    size = Vector2.new(math.max(math.floor(size.X), minimum.X), math.max(math.floor(size.Y), minimum.Y))
    self.Size = size
    if not self.Minimized then
        self.Main.Size = UDim2.fromOffset(size.X, size.Y)
    end
    self:UpdateScale()
end

function Window:_put(place)
    self.Place = place
    self.Main.Position = place
end

-- The middle of the screen, moved to the left when the round button needs the room.
function Window:_middle()
    local screen, size = self.Gui.AbsoluteSize, self.Size * self.Scale.Scale
    local left = math.min((screen.X - size.X) / 2, screen.X - self:_buttonRoom() - size.X)
    return UDim2.new(0.5, math.floor(left - screen.X / 2), 0.5, -math.floor(size.Y / 2))
end

-- The middle of the screen, or where they were left last time.
function Window:_restorePlaces()
    local places = {}
    if self.State then
        for _, key in ipairs({ "window", "button" }) do
            local stored = self.State.get("place", key)
            if type(stored) == "table" and #stored == 4 then
                places[key] = UDim2.new(stored[1], stored[2], stored[3], stored[4])
            end
        end
    end
    if places.button then
        self.Toggle:Choose(places.button)
        self:UpdateScale() -- it needs no room beside the window
    end
    self.PlacedByHand = places.window ~= nil
    self:_put(places.window or self:_middle())
    self:_keepOnScreen()
end

function Window:_keepOnScreen()
    self:_put(Drag.clamp(self.Main, self.PlacedByHand and self.Place or self:_middle()))
    if self.Toggle.Chosen then
        self.Toggle:Choose(Drag.clamp(self.Toggle.Button, self.Toggle.Button.Position))
    else
        self.Toggle:Place()
    end
end

-- "window" or "button" was dragged somewhere else.
function Window:_rememberPlace(key, frame)
    local place = frame.Position
    if key == "window" then
        self.Place = place
        self.PlacedByHand = true
        self.Toggle:Place()
    end
    if self.State then
        self.State.set("place", key, { place.X.Scale, place.X.Offset, place.Y.Scale, place.Y.Offset })
    end
end

-- Shown, hidden, collapsed -------------------------------------------------------

-- Nothing in the scene moves while it cannot be seen.
function Window:_updateMotion()
    self.Chrome:SetActive(self:IsOpen())
end

-- True while the pages are on screen.
function Window:IsOpen()
    return self.Visible and not self.Minimized
end

function Window:SetVisible(visible)
    if visible == self.Visible then
        return
    end
    self.Visible = visible
    self.Main.Position = self.Place
    self.Main.Visible = visible
    self:HideTooltip()
    if visible then
        self.Main.Position = self.Place + UDim2.fromOffset(0, RISE)
        self.Rising = Animate.tween(self.Main, { Position = self.Place }, 0.2)
        if self.SelectedTab then
            self.SelectedTab:_refresh()
        end
    elseif self.SearchBox:IsFocused() then
        self.SearchBox:ReleaseFocus()
    end
    self:_updateMotion()
    self.Toggle:Update()
    self.Pill:Update()
end

-- The title bar's cross: says how to get the window back.
function Window:HideByUser()
    self:SetVisible(false)
    local ways = {}
    if Services.UserInputService.KeyboardEnabled then
        table.insert(ways, "press " .. self.ToggleKey.Name)
    end
    if self.Toggle.Button.Visible then
        table.insert(ways, "tap the round button")
    end
    local text = table.concat(ways, " or ")
    self:Notify(self.Title, "Hidden, still running. To open it again " .. text .. ".", 4)
end

-- [Atlas shot] collapses the window to its title bar.
function Window:SetMinimized(minimized)
    if minimized == self.Minimized then
        return
    end
    self.Minimized = minimized
    self:HideTooltip()
    self:CloseOverlays()
    self.Grip.Visible = not minimized
    self.TitleBar:SetCollapsed(minimized)
    Animate.tween(self.Main, { Size = UDim2.fromOffset(self.Size.X, minimized and Theme.Sizes.TitleBarHeight or self.Size.Y) }, 0.2)
    if not minimized and self.SelectedTab then
        self.SelectedTab:_refresh()
    end
    self:_updateMotion()
    self.Toggle:Update()
end

-- Lite Mode: no turning rings, no turning border shine (the animated background follows
-- ui.animatedbg and Lite, see UI/Preferences).
function Window:SetLite(enabled)
    Logo.Still = enabled == true
    self.Chrome:SetAnimated(enabled ~= true)
end

-- Keys --------------------------------------------------------------------------
local function keyCode(name)
    local ok, key = pcall(function()
        return Enum.KeyCode[name]
    end)
    return ok and key or nil
end

function Window:SetToggleKey(keyName)
    local key = keyCode(keyName)
    if key then
        self.ToggleKey = key
    end
    return key ~= nil
end

-- Optional key that flips Stop Everything (QoL). nil or "None" clears it.
function Window:SetStopKey(keyName)
    if keyName == nil or keyName == "" or keyName == "None" then
        self.StopKey = nil
        return true
    end
    local key = keyCode(keyName)
    if key then
        self.StopKey = key
    end
    return key ~= nil
end

-- Missing Atlas features ("!" controls and folders) --------------------------------
function Window:_trackMissing(frame)
    table.insert(self.MissingFrames, frame)
    if not self.ShowMissing then
        Search.setShown(self, frame, false)
    end
end

-- Shows or hides every "!" control and folder (ui.showmissing).
function Window:SetShowMissing(show)
    show = show ~= false
    if show == self.ShowMissing then
        return
    end
    self.ShowMissing = show
    for _, frame in ipairs(self.MissingFrames) do
        Search.setShown(self, frame, show)
    end
end

-- Small things ---------------------------------------------------------------------

-- The picture on the toggle button: a name from Logo.Icons.
function Window:SetToggleIcon(name)
    self.Toggle:SetIcon(name)
end

function Window:SetToggleButtonVisible(visible)
    self.Toggle:SetEnabled(visible)
end

-- What is going on, in the title bar and the pill. kind: "run", "pause", "load" or "idle".
function Window:SetStatus(text, kind)
    self.TitleBar:SetStatus(text, kind)
    self.Pill:SetStatus(text, kind)
end

-- The thin loading line under the title bar (0-1); nil removes it.
function Window:SetProgress(alpha)
    self.TitleBar:SetProgress(alpha)
end

function Window:Notify(title, text, duration)
    Notify.show(title, text, duration)
end

function Window:ShowTooltip(title, text, source, note)
    Tooltip.show(self, title, text, source, note)
end

function Window:HideTooltip()
    Tooltip.hide(self)
end

function Window:Filter(query)
    Search.run(self, query)
end

function Window:ClearSearch()
    if self.Query ~= "" then
        self.SearchBox.Text = "" -- (its text runs the search)
    end
end

function Window:Destroy()
    self.Maid:Clean()
end

-- Tabs -------------------------------------------------------------------------------
--[[
    options:
        Name     tab title
        Split    true = two columns (sections choose a column)
        Selected true = open this tab (the first tab is selected automatically)
        Custom   true = no columns; build your own content in tab.Frame
]]
function Window:_createTab(options)
    local tab = Tab.new(self, options)
    table.insert(self.Tabs, tab)
    self.TabsByName[options.Name] = tab
    if options.Selected or #self.Tabs == 1 then
        tab:Select()
    end
    return tab
end

-- [Loading] The sidebar button and the empty page of a tab, so that the whole sidebar appears at
-- once. AddTab with the same name later fills it in.
function Window:ReserveTab(options)
    local tab = self:_createTab(options)
    tab.Built = false
    tab.Placeholder = Create.text({
        Name = "Loading",
        Text = "Loading " .. (options.Title or options.Name) .. "...",
        TextColor3 = "@Hint",
        TextXAlignment = Enum.TextXAlignment.Center,
        Size = UDim2.fromScale(1, 1),
        Parent = tab.Frame,
    })
    return tab
end

function Window:AddTab(options)
    local reserved = self.TabsByName[options.Name]
    if reserved and not reserved.Built then
        reserved.Built = true
        if reserved.Placeholder then
            reserved.Placeholder:Destroy()
            reserved.Placeholder = nil
        end
        return reserved
    end
    local tab = self:_createTab(options)
    tab.Built = true
    return tab
end

Library.Window = Window
Library.Notify = Notify.show
Library.Logger = Logger

return Library
