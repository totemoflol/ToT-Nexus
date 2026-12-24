--[[
    UI/HiveOverlay.lua
    The plan drawn over the real hive, cell on cell: the honeycomb cell of the planned bee where it is
    still missing, a green edge where it is there already. `parent` is something exactly as large as the hive's front
    (Game/HiveSpace): a frame on the screen (Hive Editor) or a SurfaceGui in the world (preview).

        local overlay = HiveOverlay.new(parent, wall, {
            CellHeight = 40,
            OnPress = function(key) end,
            Cells = HiveCells.new(wall),     -- the cells themselves stand in the world (the caller destroys
        })                                   -- them); nil: drawn flat
        overlay:Update(HivePlans.view())     -- OnPress nil: only what is missing is shown
        overlay:Select("3,4")
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Create = require("UI/Create")
local HivePlan = require("Game/HivePlan")
local BeeLook = require("Game/BeeLook")
local Theme = require("UI/Theme")

local HiveOverlay = {}
HiveOverlay.__index = HiveOverlay

local DARK = Color3.fromRGB(12, 12, 16)
local GREY = Color3.fromRGB(70, 70, 78)
local WHITE = Color3.new(1, 1, 1)
local NAME_SHARE = 0.27 -- of the cell's height
local MIN_NAME = 8 -- px; smaller names are left out, the cell says it

function HiveOverlay.new(parent, wall, options)
    local self = setmetatable({ Cells = {}, Press = options.OnPress, World = options.Cells }, HiveOverlay)
    local nameSize = math.floor(math.min(options.CellHeight * NAME_SHARE, 18))
    for key, place in pairs(wall.cells) do
        local cell = Create("TextButton", {
            Name = "Cell_" .. key,
            Active = self.Press ~= nil,
            AutoButtonColor = false,
            BorderSizePixel = 0,
            BackgroundColor3 = DARK,
            BackgroundTransparency = 1,
            Text = "",
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.fromScale(place.x, place.y),
            Size = UDim2.fromScale(wall.cellWidth / wall.width, wall.cellHeight / wall.height),
            Parent = parent,
        }, { Create("UICorner", { CornerRadius = UDim.new(0.22, 0) }) })
        local entry = {
            Button = cell,
            Edge = Create("UIStroke", { ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Transparency = 1, Parent = cell }),
            Ghost = Create("ImageLabel", {
                Name = "Ghost",
                BackgroundTransparency = 1,
                ScaleType = Enum.ScaleType.Fit,
                AnchorPoint = Vector2.new(0.5, 0.5),
                Position = UDim2.fromScale(0.5, nameSize >= MIN_NAME and 0.42 or 0.5),
                Size = UDim2.fromScale(0.8, 0.8),
                Visible = false,
                Parent = cell,
            }),
            Label = Create("TextLabel", {
                Name = "Bee",
                BackgroundTransparency = 1,
                Font = Theme.Fonts.Bold,
                TextSize = math.max(nameSize, MIN_NAME),
                TextColor3 = WHITE,
                TextStrokeColor3 = DARK,
                TextStrokeTransparency = 0.3,
                Text = "",
                AnchorPoint = Vector2.new(0.5, 1),
                Position = UDim2.new(0.5, 0, 1, -1),
                Size = UDim2.new(1, 0, 0, math.max(nameSize, MIN_NAME) + 2),
                Parent = cell,
            }),
            Names = nameSize >= MIN_NAME,
        }
        self.Cells[key] = entry
        if self.Press then
            cell.MouseButton1Click:Connect(function()
                self.Press(key)
            end)
        end
    end
    return self
end

-- background transparency, edge colour and transparency, transparency of the planned cell (nil: none)
local function look(view, colors, editing)
    local state, bee = view.state, view.bee
    if state == "done" then
        return 1, colors.Good, editing and 0 or 1
    elseif state == "changed" or (state == "missing" and bee) then
        return 0.1, state == "changed" and colors.Caution or colors.Bad, 0, 0
    elseif state == "locked" and bee then
        return 0.6, GREY, 0.2, 0.5
    elseif not editing then
        return 1, WHITE, 1
    elseif state == "locked" then
        return 0.5, GREY, 0.6
    end
    return state == "missing" and 0.65 or 1, WHITE, 0.65 -- empty, or a bee the plan does not mention
end

function HiveOverlay:_draw(key)
    local entry, view = self.Cells[key], self.Views and self.Views[key]
    if not view then
        return
    end
    local colors = Theme.Colors
    local background, edge, edgeTransparency, ghost = look(view, colors, self.Press ~= nil)
    local selected = self.Selected == key
    local locked = view.state == "locked"
    local standing = self.World ~= nil and self.World:Show(key, ghost and view.bee or nil, view.cell and view.cell.instance, not view.cell or view.cell.locked == true)
    local flat = ghost and not standing and BeeLook.of(view.bee) or nil
    entry.Button.BackgroundColor3 = flat and flat.Plate or locked and GREY or DARK
    entry.Button.BackgroundTransparency = standing and not locked and 1 or background
    entry.Edge.Color = selected and colors.Accent or edge
    entry.Edge.Transparency = selected and 0 or edgeTransparency
    entry.Edge.Thickness = selected and 3 or 1.5
    entry.Ghost.Visible = flat ~= nil
    if flat then
        entry.Ghost.Image, entry.Ghost.ImageColor3, entry.Ghost.ImageTransparency = flat.Symbol, flat.Tint, ghost
    end
    entry.Label.Text = ghost and (entry.Names or not (standing or flat)) and HivePlan.shortName(view.bee, 9) or ""
    entry.Label.TextTransparency = view.state == "locked" and 0.4 or 0
end

function HiveOverlay:Update(views)
    self.Views = views
    for key in pairs(self.Cells) do
        self:_draw(key)
    end
end

function HiveOverlay:Select(key)
    local before = self.Selected
    self.Selected = key
    for _, changed in pairs({ before, key }) do
        if self.Cells[changed] then
            self:_draw(changed)
        end
    end
end

return HiveOverlay
