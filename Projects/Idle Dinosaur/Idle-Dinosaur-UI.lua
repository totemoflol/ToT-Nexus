--!nonstrict
--[==[
	IDLE DINOSAUR UI  (ModuleScript, client only)

	The complete player interface for Idle Dinosaur in one file. Every icon, the
	background and the dinosaur are drawn with ordinary Frames, so there is
	nothing to upload and no asset id to fill in.

	Put this file in ReplicatedStorage as a ModuleScript named "IdleDinosaurUI".

	Try it with made-up data (LocalScript in StarterPlayerScripts):
		require(game.ReplicatedStorage.IdleDinosaurUI).Demo()

	Use it for real:
		local UI = require(game.ReplicatedStorage.IdleDinosaurUI)
		local ui = UI.new({ OnAction = function(name, data) --[[ ask the server ]] end })
		ui:SetState(snapshotFromServer)

	The UI only draws what SetState gives it and reports what the player pressed
	through OnAction. It never works out a price, a reward or a balance.
	Read Idle-Dinosaur-UI-Guide.txt for the state fields and the action list.
]==]

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")
local GuiService = game:GetService("GuiService")

local UI = {}
UI.__index = UI

--------------------------------------------------------------------------------
-- THEME: change the look here, nowhere else
--------------------------------------------------------------------------------
local function hex(value)
	return Color3.fromHex(value)
end

local C = {
	Night = hex("0B1311"), -- behind everything
	Panel = hex("14201C"), -- sidebar and content panel
	Inset = hex("0F1916"), -- wells, inputs, chips
	Card = hex("1E2F29"),
	CardHigh = hex("29403A"),
	Line = hex("35524A"),
	Moss = hex("2B463D"), -- idle nav button
	MossLip = hex("182A24"),

	Bone = hex("F6EEDC"), -- main text
	Muted = hex("A3B8AD"), -- secondary text
	Faint = hex("6C8479"),
	Ink = hex("22180A"), -- text on amber

	Amber = hex("F5AE3D"), -- the one accent
	AmberLip = hex("A8681B"),
	Leaf = hex("55B868"), -- buy, yes, gain
	LeafLip = hex("2C7A43"),
	Ember = hex("E45B45"), -- no, loss, alerts
	EmberLip = hex("98301F"),
	Stone = hex("3B4D46"), -- cannot do this right now
	StoneLip = hex("25332D"),
	Iris = hex("8B73E6"), -- evolution, ascension, premium
	IrisLip = hex("5442A6"),
	Silver = hex("CFDCE4"),
	Sky = hex("59AEDD"),
}

local BUTTON = {
	amber = { C.Amber, C.AmberLip, C.Ink },
	leaf = { C.Leaf, C.LeafLip, C.Bone },
	ember = { C.Ember, C.EmberLip, C.Bone },
	stone = { C.Stone, C.StoneLip, C.Muted },
	moss = { C.Moss, C.MossLip, C.Bone },
	iris = { C.Iris, C.IrisLip, C.Bone },
}

local RARITY = {
	Common = hex("A9B8B0"),
	Uncommon = hex("6CC777"),
	Rare = hex("59AEDD"),
	Epic = hex("A87BEA"),
	Legendary = hex("F5AE3D"),
	Mythic = hex("F0607F"),
	Ancient = hex("3FD0B6"),
	Extinct = hex("FF7A3C"),
	Secret = hex("F6EEDC"),
}
local RARITY_ORDER = { "Common", "Uncommon", "Rare", "Epic", "Legendary", "Mythic", "Ancient", "Extinct", "Secret" }

-- Display = chunky headings, buttons and numbers. Text = everything you read.
local DISPLAY = Font.new("rbxasset://fonts/families/FredokaOne.json", Enum.FontWeight.Regular)
local TEXT = Font.new("rbxasset://fonts/families/Nunito.json", Enum.FontWeight.Bold)
local STRONG = Font.new("rbxasset://fonts/families/Nunito.json", Enum.FontWeight.ExtraBold)

-- The layout is designed on a 1280 x 590 canvas and scaled to the screen.
local DESIGN_WIDTH, DESIGN_HEIGHT = 1180, 590

UI.Theme = { Colors = C, Rarity = RARITY, RarityOrder = RARITY_ORDER }

--------------------------------------------------------------------------------
-- SMALL HELPERS
--------------------------------------------------------------------------------
local function new(class, props, parent)
	local object = Instance.new(class)
	if object:IsA("GuiObject") then
		object.BorderSizePixel = 0
	end
	for key, value in props do
		object[key] = value
	end
	object.Parent = parent
	return object
end

local function corner(parent, radius)
	return new("UICorner", { CornerRadius = UDim.new(0, radius) }, parent)
end

local function round(parent)
	return new("UICorner", { CornerRadius = UDim.new(0.5, 0) }, parent)
end

local function stroke(parent, color, thickness, transparency)
	return new("UIStroke", {
		Color = color,
		Thickness = thickness or 2,
		Transparency = transparency or 0,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	}, parent)
end

local function padding(parent, left, top, right, bottom)
	return new("UIPadding", {
		PaddingLeft = UDim.new(0, left),
		PaddingTop = UDim.new(0, top),
		PaddingRight = UDim.new(0, right or left),
		PaddingBottom = UDim.new(0, bottom or top),
	}, parent)
end

local function list(parent, direction, gap, alignX, alignY)
	return new("UIListLayout", {
		FillDirection = direction == "x" and Enum.FillDirection.Horizontal or Enum.FillDirection.Vertical,
		Padding = UDim.new(0, gap or 0),
		HorizontalAlignment = alignX or Enum.HorizontalAlignment.Left,
		VerticalAlignment = alignY or Enum.VerticalAlignment.Top,
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, parent)
end

local function frame(parent, position, size, color, radius)
	local object = new("Frame", {
		Position = position or UDim2.new(),
		Size = size or UDim2.fromScale(1, 1),
		BackgroundColor3 = color or C.Card,
		BackgroundTransparency = color and 0 or 1,
	}, parent)
	if radius then
		corner(object, radius)
	end
	return object
end

local function label(parent, text, size, color, props)
	local object = new("TextLabel", {
		BackgroundTransparency = 1,
		FontFace = TEXT,
		Text = text,
		TextSize = size,
		TextColor3 = color or C.Bone,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Center,
		Size = UDim2.new(1, 0, 0, size + 6),
	}, nil)
	for key, value in props or {} do
		object[key] = value
	end
	object.Parent = parent
	return object
end

local function title(parent, text, size, color, props)
	props = props or {}
	props.FontFace = DISPLAY
	return label(parent, text, size, color, props)
end

local function tween(object, seconds, goal, style, direction)
	local info = TweenInfo.new(seconds, style or Enum.EasingStyle.Quad, direction or Enum.EasingDirection.Out)
	local animation = TweenService:Create(object, info, goal)
	animation:Play()
	return animation
end

local SUFFIX = { "", "K", "M", "B", "T", "Qa", "Qi", "Sx", "Sp", "Oc", "No", "Dc" }

-- 1234.5 -> "1,234.5"    5600000 -> "5.6M"
local function short(value)
	if type(value) ~= "number" then
		return tostring(value or 0)
	end
	local sign = value < 0 and "-" or ""
	value = math.abs(value)
	if value < 1000 then
		local text = string.format("%.2f", value)
		return sign .. (text:gsub("%.?0+$", ""))
	elseif value < 1e6 then
		local whole = tostring(math.floor(value))
		return sign .. (whole:reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", ""))
	end
	local tier = math.min(math.floor(math.log10(value) / 3), #SUFFIX - 1)
	return sign .. string.format("%.2f", value / 10 ^ (tier * 3)) .. SUFFIX[tier + 1]
end

local function money(value)
	if type(value) == "number" and math.abs(value) < 1000 and value % 1 ~= 0 then
		return string.format("$%.2f", value)
	end
	return "$" .. short(value)
end

local function clock(seconds)
	seconds = math.max(0, math.floor(seconds or 0))
	if seconds >= 3600 then
		return string.format("%dh %02dm", seconds // 3600, seconds % 3600 // 60)
	end
	return string.format("%d:%02d", seconds // 60, seconds % 60)
end

-- Timers arrive as server timestamps (workspace:GetServerTimeNow()).
local function left(endsAt)
	return math.max(0, (endsAt or 0) - workspace:GetServerTimeNow())
end

UI.Format = { Short = short, Money = money, Clock = clock }

--------------------------------------------------------------------------------
-- ICONS: drawn on a 24 x 24 grid with round-ended lines
--   L x y x y ...  line      D x y r  dot
--   C x y r        ring      R x y w h r  rounded outline
--   a leading number changes the line width for that shape, e.g. "4L"
--------------------------------------------------------------------------------
local ICONS = {
	footprint = "D 12 16 5;D 5.5 10 2.5;D 12 6.5 2.8;D 18.5 10 2.5",
	crate = "R 4 8 16 12 2;L 4 8 7 4 17 4 20 8;L 10 13 14 13",
	upgrades = "3L 5 12 12 5 19 12;3L 5 20 12 13 19 20",
	bag = "R 4.5 8 15 13 3;L 8.5 11 8.5 7 10 4 14 4 15.5 7 15.5 11",
	market = "L 3 17 9 11 13 14 21 6;L 15 6 21 6 21 12",
	trade = "L 3 8 20 8 16 4;L 21 16 4 16 8 20",
	gavel = "5L 10 5 17 12;3L 12 10 4 18;3L 12 21 20 21",
	podium = "4L 5 20 5 14;4L 12 20 12 5;4L 19 20 19 10",
	medal = "C 12 9 5.5;L 8.5 14.5 7 21 12 18.5 17 21 15.5 14.5;D 12 9 1.8",
	sliders = "L 3 6 21 6;L 3 12 21 12;L 3 18 21 18;D 8 6 2.8;D 16 12 2.8;D 10 18 2.8",
	cash = "C 12 12 9;L 15 9 13 7.5 10.5 7.8 9.3 9.8 12 12 14.7 14.2 13.5 16.2 11 16.5 9 15;L 12 6 12 18",
	claw = "L 5 4 6.5 11 6 20;L 11.5 3 13 11 12.5 21;L 18 4 19.5 11 19 20",
	bolt = "L 13.5 2.5 5 13.5 11.5 13.5 10.5 21.5 19 10.5 12.5 10.5 13.5 2.5",
	sparkle = "L 12 2.5 14 10 21.5 12 14 14 12 21.5 10 14 2.5 12 10 10 12 2.5",
	target = "C 12 12 7;D 12 12 2.4;L 12 2 12 5.5;L 12 18.5 12 22;L 2 12 5.5 12;L 18.5 12 22 12",
	burst = "3L 7 7 17 17;3L 17 7 7 17;L 12 2.5 12 6;L 12 18 12 21.5;L 2.5 12 6 12;L 18 12 21.5 12",
	potion = "L 10 3 10 9 5 17.5 6.8 21 17.2 21 19 17.5 14 9 14 3;L 8.5 3 15.5 3;L 7.5 15 16.5 15",
	egg = "L 12 2.8 9.6 4.2 7.3 7.4 5.8 11.2 5.6 14.8 6.8 18 9 20.2 12 21 15 20.2 17.2 18 18.4 14.8 18.2 11.2 16.7 7.4 14.4 4.2 12 2.8;L 6.5 14 9.5 11.5 12 14 14.5 11.5 17.5 14",
	dna = "L 7 3 8.5 7 15.5 12 17 17 16.5 21;L 17 3 15.5 7 8.5 12 7 17 7.5 21;L 9 5 15 5;L 9 18.5 15 18.5",
	generator = "L 3 20 3 10 9 14 9 10 15 14 15 10 21 14 21 20 3 20;L 7 17 8 17;L 12 17 13 17",
	evolve = "L 12 21 12 4;L 5.5 10.5 12 4 18.5 10.5;L 5 16 8 19 12 21 16 19 19 16",
	comet = "D 7.5 16.5 4.5;L 12 12 20 4;L 8.5 9.5 13 5;L 14.5 15.5 19 11",
	lock = "R 5 11 14 10 2.5;L 8 11 8 7 10 4.2 14 4.2 16 7 16 11;D 12 16 1.5",
	bell = "L 6 17 6 11 8 6.5 12 4.5 16 6.5 18 11 18 17;L 4 17 20 17;D 12 20.8 1.7",
	check = "3L 5 12.5 10 17.5 19 7",
	cross = "3L 6 6 18 18;3L 18 6 6 18",
	search = "C 10.5 10.5 6.5;3L 15.5 15.5 20.5 20.5",
	clock = "C 12 12 9;L 12 7 12 12 15.5 14",
	person = "C 12 7.5 4;L 4.5 20.5 5.5 16.5 9 14.8 15 14.8 18.5 16.5 19.5 20.5",
	plus = "3L 12 5 12 19;3L 5 12 19 12",
	minus = "3L 5 12 19 12",
	moon = "L 15 3.5 10 5 7 9 7 14 10 18.5 15.5 20 11.8 16 11 11 12.5 6.5 15 3.5",
	bone = "L 7 17 17 7;D 5 17 2.6;D 7.5 19.5 2.6;D 16.5 4.8 2.6;D 19.2 7.5 2.6;4L 7.5 16.5 16.5 7.5",
	fossil = "SPIRAL",
}

local function line(parent, unit, x1, y1, x2, y2, width, color)
	local length = math.sqrt((x2 - x1) ^ 2 + (y2 - y1) ^ 2) + width
	local object = new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset((x1 + x2) / 2 * unit, (y1 + y2) / 2 * unit),
		Size = UDim2.fromOffset(length * unit, width * unit),
		Rotation = math.deg(math.atan2(y2 - y1, x2 - x1)),
		BackgroundColor3 = color,
	}, parent)
	round(object)
	return object
end

local function icon(parent, name, size, color, position, anchor)
	local holder = new("Frame", {
		Name = "Icon",
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(size, size),
		Position = position or UDim2.fromScale(0.5, 0.5),
		AnchorPoint = anchor or Vector2.new(0.5, 0.5),
	}, parent)
	local unit = size / 24
	local spec = ICONS[name] or ICONS.footprint
	if spec == "SPIRAL" then -- an ammonite: the shell curls in, ribs point out
		local px, py
		for step = 0, 30 do
			local angle = step / 30 * math.pi * 4.4
			local radius = 1 + 8.6 * (step / 30) ^ 1.15
			local x, y = 12 + math.cos(angle) * radius, 12 + math.sin(angle) * radius
			if px then
				line(holder, unit, px, py, x, y, 1.3 + step / 20, color)
			end
			px, py = x, y
		end
		return holder
	end
	for shape in spec:gmatch("[^;]+") do
		local width, kind, rest = shape:match("^([%d%.]*)(%a)%s+(.+)$")
		local n = {}
		for value in rest:gmatch("[%d%.]+") do
			table.insert(n, tonumber(value))
		end
		local w = tonumber(width) or 2.2
		if kind == "L" then
			for i = 1, #n - 3, 2 do
				line(holder, unit, n[i], n[i + 1], n[i + 2], n[i + 3], w, color)
			end
		elseif kind == "D" then
			round(frame(holder, UDim2.fromOffset((n[1] - n[3]) * unit, (n[2] - n[3]) * unit), UDim2.fromOffset(n[3] * 2 * unit, n[3] * 2 * unit), color))
		else
			local x, y, wide, high, r = n[1], n[2], n[3], n[4], n[5]
			if kind == "C" then
				x, y, wide, high, r = n[1] - n[3], n[2] - n[3], n[3] * 2, n[3] * 2, n[3]
			end
			local inset = w / 2
			local ring = frame(holder, UDim2.fromOffset((x + inset) * unit, (y + inset) * unit), UDim2.fromOffset((wide - w) * unit, (high - w) * unit))
			new("UICorner", { CornerRadius = UDim.new(0, r * unit) }, ring)
			stroke(ring, color, w * unit)
		end
	end
	return holder
end

local function recolor(holder, color)
	for _, object in holder:GetDescendants() do
		if object:IsA("UIStroke") then
			object.Color = color
		elseif object:IsA("Frame") and object.BackgroundTransparency < 1 then
			object.BackgroundColor3 = color
		end
	end
end

UI.Icons = ICONS

--------------------------------------------------------------------------------
-- DINOSAUR: built from circles, so one drawing works at every size.
-- Add a species by adding a line here. crest: spikes, horns, sail, plates, none
--------------------------------------------------------------------------------
local SPECIES = {
	basic = { skin = hex("6FC46B"), shade = hex("3F8F55"), belly = hex("E9E3A8"), crest = "spikes", trim = hex("F5AE3D") },
	raptor = { skin = hex("F08A4B"), shade = hex("BC5530"), belly = hex("FBE3B8"), crest = "spikes", trim = hex("4A3A5C") },
	trike = { skin = hex("6AA9DE"), shade = hex("3D72B0"), belly = hex("DCEBF2"), crest = "horns", trim = hex("F6EEDC") },
	stego = { skin = hex("A58BE0"), shade = hex("6C54B0"), belly = hex("EADCF7"), crest = "plates", trim = hex("F0607F") },
	spino = { skin = hex("3FBFA8"), shade = hex("22817A"), belly = hex("D8F3DD"), crest = "sail", trim = hex("F0607F") },
	rex = { skin = hex("D9564E"), shade = hex("97302F"), belly = hex("F7D9B0"), crest = "none", trim = hex("F5AE3D") },
	fossilrex = { skin = hex("E9DFC6"), shade = hex("B3A27F"), belly = hex("FFFFFF"), crest = "spikes", trim = hex("59AEDD") },
}
UI.Species = SPECIES

local OUTLINE = hex("14211C")

-- chain = { x, y, r, x, y, r, ... } on a 100 x 100 board
local function blob(parent, chain, color, zindex, grow, dx, dy, view)
	local function dot(x, y, r)
		r += grow or 0
		if r <= 0 then
			return
		end
		x, y = x + (dx or 0), y + (dy or 0)
		local far = view.size
		if x + r < view.x or y + r < view.y or x - r > view.x + far or y - r > view.y + far then
			return -- outside the picture
		end
		local circle = new("Frame", {
			Position = UDim2.fromScale((x - r - view.x) / view.size, (y - r - view.y) / view.size),
			Size = UDim2.fromScale(2 * r / view.size, 2 * r / view.size),
			BackgroundColor3 = color,
			ZIndex = zindex,
		}, parent)
		round(circle)
	end
	for i = 1, #chain, 3 do
		local x, y, r = chain[i], chain[i + 1], chain[i + 2]
		local nx, ny, nr = chain[i + 3], chain[i + 4], chain[i + 5]
		dot(x, y, r)
		if nx then
			local distance = math.sqrt((nx - x) ^ 2 + (ny - y) ^ 2)
			local steps = math.ceil(distance / math.max(0.7, math.min(r, nr) * view.step))
			for s = 1, steps - 1 do
				local t = s / steps
				dot(x + (nx - x) * t, y + (ny - y) * t, r + (nr - r) * t)
			end
		end
	end
end

local FULL = { x = 0, y = 0, size = 100, step = 0.3 }
local HEAD = { x = 40, y = 1, size = 56, step = 0.55 }

-- headOnly draws a light portrait for lists and tiles
local function dinosaur(parent, species, headOnly)
	local look = SPECIES[species] or SPECIES.basic
	local view = headOnly and HEAD or FULL
	local holder = frame(parent)
	holder.Name = "Dinosaur"
	holder.ClipsDescendants = headOnly == true
	new("UIAspectRatioConstraint", { AspectRatio = 1 }, holder)

	local function part(chain, color, z, grow, dx, dy)
		blob(holder, chain, color, z, grow, dx, dy, view)
	end
	-- outline underneath, then shade, then skin nudged toward the light
	local function solid(chain, z, skin, shade)
		part(chain, OUTLINE, z, 1.5)
		part(chain, shade or look.shade, z + 1)
		part(chain, skin or look.skin, z + 2, -1.3, -0.5, -1.1)
	end

	local head = { 62, 28, 16.5, 76, 32, 12.5, 85, 33.5, 10 }
	local jaw = { 65, 38, 10, 80, 41, 7 }

	local crest
	if look.crest == "spikes" then
		crest = { { 54, 11, 4.5 }, { 45, 20, 5 }, { 40, 32, 5 }, { 33, 43, 5 }, { 25.5, 50.5, 4.6 }, { 17, 53, 3.8 } }
	elseif look.crest == "plates" then
		crest = { { 50, 12, 5, 45, 5, 2 }, { 42, 25, 7, 33, 16, 2.6 }, { 34, 40, 7.5, 23, 31, 2.8 }, { 24, 53, 5.5, 15, 45, 2 } }
	elseif look.crest == "sail" then
		crest = { { 50, 14, 5, 47, 26, 9, 36, 32, 15, 29, 45, 13, 22, 55, 6 } }
	else
		crest = {}
	end
	for _, piece in crest do
		solid(piece, 1, look.trim, look.trim:Lerp(OUTLINE, 0.35))
	end

	if not headOnly then
		round(frame(holder, UDim2.fromScale(0.16, 0.9), UDim2.fromScale(0.66, 0.09), hex("08100D"))).Parent.BackgroundTransparency = 0.55
		solid({ 57, 78, 8, 63, 88, 6, 70, 90.5, 4 }, 4, look.shade, look.shade:Lerp(OUTLINE, 0.3)) -- far leg
		solid({ 62, 55, 4.4, 72, 57, 3.6, 76, 54, 2.6 }, 4, look.shade, look.shade:Lerp(OUTLINE, 0.3)) -- far arm
	end

	-- tail, body and neck share one outline so no seams show
	local body = { 6, 44, 1.6, 9, 54, 3.6, 18, 62, 6.5, 30, 66, 12, 45, 66, 18.5, 51, 56, 17, 56, 42, 14 }
	part(body, OUTLINE, 8, 1.5)
	part(head, OUTLINE, 8, 1.5)
	part(jaw, OUTLINE, 8, 1.5)
	part(body, look.shade, 9)
	part(jaw, look.shade, 9)
	part(body, look.skin, 10, -1.6, -0.6, -1.3)
	part({ 58, 47, 7.5, 57, 58, 9.5, 52, 69, 11 }, look.belly, 11, 0, 1.5, 0)
	part({ 68, 38.5, 7.5, 80, 41, 5.2 }, look.belly, 11, 0, 0, 0.4)
	part(head, look.shade, 12)
	part(head, look.skin, 13, -1.5, -0.4, -1.2)

	if not headOnly then
		solid({ 40, 74, 11.5, 42, 86, 7.5, 50, 90.5, 4.6 }, 14) -- near leg
		part({ 47, 91.5, 1.1 }, look.belly, 18)
		part({ 50.5, 91.8, 1.1 }, look.belly, 18)
		part({ 53.5, 91, 1 }, look.belly, 18)
		solid({ 54, 56, 5, 62, 63, 4, 68, 61, 3 }, 14) -- near arm
		for _, spot in { { 34, 59, 2.6 }, { 41, 54, 3.4 }, { 30, 66, 1.8 }, { 46, 46, 2.2 } } do
			part(spot, look.shade, 11)
		end
	end

	if look.crest == "horns" then
		solid({ 60, 14, 3.8, 66, 5, 1.5 }, 14, look.trim, look.trim:Lerp(OUTLINE, 0.3))
		solid({ 88, 25, 3.2, 92, 17, 1.2 }, 14, look.trim, look.trim:Lerp(OUTLINE, 0.3))
		solid({ 47, 18, 6, 44, 30, 6.5, 48, 42, 6 }, 7, look.trim:Lerp(look.skin, 0.45))
	end

	-- face
	part({ 69, 24.5, 6.3 }, OUTLINE, 17)
	part({ 69, 24.5, 5.4 }, hex("FFFFFF"), 18)
	part({ 70.6, 25, 3.7 }, OUTLINE, 19)
	part({ 72, 23.3, 1.4 }, hex("FFFFFF"), 20)
	part({ 90, 28.5, 1.1 }, OUTLINE, 17)
	part({ 63, 36, 3.2 }, look.skin:Lerp(hex("FF7F7A"), 0.75), 16)
	part({ 70, 41, 0.8, 78, 43, 0.8, 86, 42, 0.8, 92, 38.5, 0.8 }, OUTLINE, 17)
	part({ 82, 43.6, 1.3 }, hex("FFFFFF"), 18)
	return holder
end

local function egg(parent, tint)
	local view = { x = 0, y = 0, size = 100, step = 0.22 }
	local shell = hex("F6EEDC")
	round(frame(parent, UDim2.fromScale(0.24, 0.86), UDim2.fromScale(0.52, 0.09), C.Night))
	blob(parent, { 50, 59, 29, 50, 36, 18 }, OUTLINE, 2, 2.6, 0, 0, view)
	blob(parent, { 50, 59, 29, 50, 36, 18 }, shell:Lerp(tint, 0.55), 3, 0, 0, 0, view)
	blob(parent, { 50, 59, 29, 50, 36, 18 }, shell, 4, -2.6, -1, -2.4, view)
	for _, spot in { { 40, 46, 6 }, { 60, 37, 4.4 }, { 62, 60, 8 }, { 36, 69, 5 }, { 53, 76, 4 } } do
		blob(parent, spot, tint, 5, 0, 0, 0, view)
	end
end

--------------------------------------------------------------------------------
-- COMPONENTS
--------------------------------------------------------------------------------
-- A chunky button with a lip that gets pushed down.
local function button(parent, options)
	local style = BUTTON[options.color or "amber"]
	local object = new("TextButton", {
		Name = options.name or options.text or "Button",
		Text = "",
		AutoButtonColor = false,
		Position = options.position or UDim2.new(),
		AnchorPoint = options.anchor or Vector2.zero,
		Size = options.size or UDim2.fromOffset(140, 52),
		BackgroundColor3 = style[2],
		LayoutOrder = options.order or 0,
	}, parent)
	local radius = options.radius or 12
	corner(object, radius)
	local face = frame(object, UDim2.new(), UDim2.new(1, 0, 1, -5), style[1], radius)
	local iconHolder
	local text = title(face, options.text or "", options.textSize or 20, style[3], {
		Size = UDim2.fromScale(1, options.sub and 0.56 or 1),
		Position = UDim2.fromScale(0, options.sub and 0.06 or 0),
		TextXAlignment = Enum.TextXAlignment.Center,
		TextTruncate = Enum.TextTruncate.AtEnd,
	})
	local sub = label(face, options.sub or "", options.subSize or 16, style[3], {
		FontFace = STRONG,
		Size = UDim2.fromScale(1, 0.4),
		Position = UDim2.fromScale(0, 0.53),
		TextXAlignment = Enum.TextXAlignment.Center,
		Visible = options.sub ~= nil,
	})
	if options.icon then
		if (options.text or "") == "" then
			iconHolder = icon(face, options.icon, options.iconSize or 24, style[3])
		else
			iconHolder = icon(face, options.icon, options.iconSize or 24, style[3], UDim2.new(0, 13, 0.5, 0), Vector2.new(0, 0.5))
			text.Position = UDim2.new(0, 44, 0, 0)
			text.Size = UDim2.new(1, -48, 1, 0)
			text.TextXAlignment = Enum.TextXAlignment.Left
		end
	end

	local api = { Object = object, Face = face, Icon = iconHolder, Text = text }
	local currentColor = options.color or "amber"
	function api.Set(newText, newSub, colorName)
		if newText then
			text.Text = newText
		end
		if newSub then
			sub.Text = newSub
		end
		if colorName and colorName ~= currentColor then
			currentColor = colorName
			local now = BUTTON[colorName]
			face.BackgroundColor3, object.BackgroundColor3 = now[1], now[2]
			text.TextColor3, sub.TextColor3 = now[3], now[3]
			if iconHolder then
				recolor(iconHolder, now[3])
			end
		end
	end

	object.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			face.Position = UDim2.fromOffset(0, 4)
		end
	end)
	local function release()
		face.Position = UDim2.new()
	end
	object.InputEnded:Connect(release)
	object.MouseLeave:Connect(release)
	if options.onClick then
		object.Activated:Connect(function()
			options.onClick(api)
		end)
	end
	return api
end

-- A small rounded label that fits its text.
local function chip(parent, text, color, order, background)
	local object = new("TextLabel", {
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, 28),
		BackgroundColor3 = background or C.Inset,
		FontFace = STRONG,
		Text = text,
		TextSize = 16,
		TextColor3 = color or C.Bone,
		LayoutOrder = order or 0,
	}, parent)
	corner(object, 8)
	padding(object, 10, 0)
	return object
end

local function chipRow(parent, position, size)
	local row = frame(parent, position, size or UDim2.new(1, 0, 0, 28))
	list(row, "x", 6)
	return row
end

local function bar(parent, position, size, color)
	local track = frame(parent, position, size, C.Inset)
	round(track)
	local fill = frame(track, nil, UDim2.fromScale(0, 1), color or C.Amber)
	round(fill)
	local shown
	return function(fraction)
		fraction = math.clamp(fraction or 0, 0, 1)
		if fraction == shown then
			return
		end
		shown = fraction
		fill.Visible = fraction > 0.01
		tween(fill, 0.2, { Size = UDim2.fromScale(math.max(fraction, 0.03), 1) })
	end, track, fill
end

-- Square icon well used at the left of every card
local function well(parent, name, size, color, position)
	local object = frame(parent, position or UDim2.fromOffset(12, 12), UDim2.fromOffset(size, size), C.Inset, 14)
	icon(object, name, size * 0.56, color or C.Amber)
	return object
end

local function scroller(parent, position, size, gap)
	local object = new("ScrollingFrame", {
		Position = position or UDim2.new(),
		Size = size or UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		ScrollBarThickness = 6,
		ScrollBarImageColor3 = C.Line,
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		ElasticBehavior = Enum.ElasticBehavior.WhenScrollable,
	}, parent)
	padding(object, 4, 4, 14, 12)
	if gap then
		list(object, "y", gap)
	end
	-- Roblox does not clip rotated frames, and the icons are made of them, so an
	-- icon is hidden as soon as it would stick out of the scrolling area.
	local icons = {}
	local function guard()
		local top, bottom = object.AbsolutePosition.Y, object.AbsolutePosition.Y + object.AbsoluteSize.Y
		if bottom <= top then
			return
		end
		for item in icons do
			if item:IsDescendantOf(object) then
				local y = item.AbsolutePosition.Y
				item.Visible = y >= top - 1 and y + item.AbsoluteSize.Y <= bottom + 1
			else
				icons[item] = nil
			end
		end
	end
	object.DescendantAdded:Connect(function(item)
		if item.Name == "Icon" and item:IsA("Frame") then
			icons[item] = true
			task.defer(guard)
		end
	end)
	object:GetPropertyChangedSignal("CanvasPosition"):Connect(guard)
	object:GetPropertyChangedSignal("AbsoluteSize"):Connect(guard)
	object:GetPropertyChangedSignal("AbsoluteCanvasSize"):Connect(guard)
	return object
end

local function grid(parent, width, height, gap)
	return new("UIGridLayout", {
		CellSize = UDim2.fromOffset(width, height),
		CellPadding = UDim2.fromOffset(gap, gap),
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, parent)
end

-- Keeps one object per item id; updates instead of rebuilding.
local function keyed(parent, make)
	local alive = {}
	return function(items)
		local seen = {}
		for index, item in items or {} do
			local key = item.id or index
			seen[key] = true
			local entry = alive[key]
			if not entry then
				local object, update = make(parent, item)
				entry = { object = object, update = update }
				alive[key] = entry
			end
			entry.object.LayoutOrder = index
			if entry.update then
				entry.update(item, index)
			end
		end
		for key, entry in alive do
			if not seen[key] then
				entry.object:Destroy()
				alive[key] = nil
			end
		end
	end
end

-- A row of section buttons with one page under each.
local function segments(parent, names, onSelect)
	local row = frame(parent, nil, UDim2.new(1, 0, 0, 46), C.Inset, 14)
	local buttons, bodies, current = {}, {}, nil
	local count = #names
	local function select(name)
		current = name
		for key, parts in buttons do
			local on = key == name
			parts.face.BackgroundTransparency = on and 0 or 1
			parts.text.TextColor3 = on and C.Ink or C.Muted
			bodies[key].Visible = on
		end
		if onSelect then
			onSelect(name)
		end
	end
	for index, name in names do
		local hit = new("TextButton", {
			Name = name,
			Text = "",
			AutoButtonColor = false,
			BackgroundTransparency = 1,
			BackgroundColor3 = C.Amber,
			Position = UDim2.new((index - 1) / count, 4, 0, 4),
			Size = UDim2.new(1 / count, -8, 1, -8),
		}, row)
		corner(hit, 11)
		local text = title(hit, name, 18, C.Muted, { Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center })
		buttons[name] = { face = hit, text = text }
		bodies[name] = frame(parent, UDim2.fromOffset(0, 58), UDim2.new(1, 0, 1, -58))
		bodies[name].Name = name
		hit.Activated:Connect(function()
			select(name)
		end)
	end
	return bodies, select, function()
		return current
	end
end

local function emptyNote(parent, iconName, heading, hint)
	local holder = frame(parent)
	holder.Name = "Empty"
	icon(holder, iconName, 48, C.Line, UDim2.new(0.5, 0, 0.5, -44))
	title(holder, heading, 22, C.Muted, { Position = UDim2.new(0, 0, 0.5, -6), TextXAlignment = Enum.TextXAlignment.Center })
	label(holder, hint, 17, C.Faint, { Position = UDim2.new(0, 0, 0.5, 22), TextXAlignment = Enum.TextXAlignment.Center })
	return holder
end

local function input(parent, placeholder, position, size, onDone)
	local box = new("TextBox", {
		Position = position,
		Size = size,
		BackgroundColor3 = C.Inset,
		FontFace = TEXT,
		TextSize = 17,
		TextColor3 = C.Bone,
		PlaceholderText = placeholder,
		PlaceholderColor3 = C.Faint,
		Text = "",
		ClearTextOnFocus = false,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, parent)
	corner(box, 10)
	padding(box, 14, 0)
	box.FocusLost:Connect(function()
		if onDone then
			onDone(box.Text)
		end
	end)
	return box
end

-- minus / number / plus. limit() returns the largest allowed amount.
local function stepper(parent, position, limit, onChange)
	local holder = frame(parent, position, UDim2.fromOffset(196, 46))
	local amount = 1
	local box
	local function set(value)
		amount = math.clamp(math.floor(tonumber(value) or 1), 1, math.max(1, limit()))
		box.Text = tostring(amount)
		if onChange then
			onChange(amount)
		end
	end
	button(holder, { icon = "minus", iconSize = 20, color = "moss", size = UDim2.fromOffset(46, 46), onClick = function() set(amount - 1) end })
	box = input(holder, "1", UDim2.fromOffset(52, 0), UDim2.fromOffset(92, 42), function(text) set(text) end)
	box.Text = "1"
	box.TextXAlignment = Enum.TextXAlignment.Center
	button(holder, { icon = "plus", iconSize = 20, color = "moss", position = UDim2.fromOffset(150, 0), size = UDim2.fromOffset(46, 46), onClick = function() set(amount + 1) end })
	return function()
		return amount
	end, set
end

local function rarityOf(item)
	return RARITY[item.rarity] or RARITY.Common
end

-- Inventory / shop picture: a dinosaur head, or an icon in the rarity color
local function picture(parent, item, size, position)
	local tint = rarityOf(item)
	local object = frame(parent, position, UDim2.fromOffset(size, size), C.Inset:Lerp(tint, 0.2), 14)
	if item.icon == "egg" then
		local inner = frame(object, UDim2.fromScale(0.04, 0.02), UDim2.fromScale(0.92, 0.92))
		egg(inner, tint)
	elseif item.species then
		local inner = frame(object, UDim2.fromScale(0.06, 0.06), UDim2.fromScale(0.88, 0.88))
		dinosaur(inner, item.species, true)
	else
		icon(object, item.icon or "bone", size * 0.56, tint)
	end
	return object
end

--------------------------------------------------------------------------------
-- PAGES: each builder gets (ui, body) and returns a function that draws a state
--------------------------------------------------------------------------------
local TABS = {
	{ id = "Enclosure", icon = "footprint" },
	{ id = "Inventory", icon = "crate" },
	{ id = "Upgrades", icon = "upgrades" },
	{ id = "Evolution", icon = "evolve" },
	{ id = "Ascension", icon = "comet" },
	{ id = "Generators", icon = "generator" },
	{ id = "DNA", icon = "dna" },
	{ id = "Shop", icon = "bag" },
	{ id = "Economy", icon = "market" },
	{ id = "Trading", icon = "trade" },
	{ id = "Auction House", icon = "gavel" },
	{ id = "Leaderboards", icon = "podium" },
	{ id = "Achievements", icon = "medal" },
	{ id = "Settings", icon = "sliders" },
}

local Pages = {}

-- Card with icon well, title, description, chips and one button on the right.
-- options.info(item) -> { icon, color, title, text, chips = { {text, color}, ... } }
-- options.action(item) -> text, sub, color   (nil hides the button)
local function rowCard(options)
	return function(parent, item)
		local card = frame(parent, nil, UDim2.new(1, 0, 0, 100), C.Card, 16)
		local info = options.info(item)
		if info.species or info.rarity then
			picture(card, info, 76, UDim2.fromOffset(12, 12))
		else
			well(card, info.icon, 76, info.color)
		end
		local textWidth = UDim2.new(1, -(104 + (options.actionWidth or 168) + 16), 0, 24)
		local heading = title(card, "", 21, C.Bone, { Position = UDim2.fromOffset(104, 9), Size = textWidth, TextTruncate = Enum.TextTruncate.AtEnd })
		local text = label(card, "", 16, C.Muted, { Position = UDim2.fromOffset(104, 34), Size = textWidth, TextTruncate = Enum.TextTruncate.AtEnd })
		local chips = chipRow(card, UDim2.fromOffset(104, 62))
		local made = {}
		local action
		if options.action then
			action = button(card, {
				name = "Action",
				text = "",
				sub = "",
				position = UDim2.new(1, -14, 0.5, 0),
				anchor = Vector2.new(1, 0.5),
				size = UDim2.fromOffset(options.actionWidth or 168, 68),
				onClick = function()
					options.onClick(item)
				end,
			})
		end
		return card, function(latest)
			item = latest
			local now = options.info(latest)
			heading.Text = now.title or ""
			text.Text = now.text or ""
			for index, entry in now.chips or {} do
				made[index] = made[index] or chip(chips, "", C.Bone, index)
				made[index].Text = entry[1]
				made[index].TextColor3 = entry[2] or C.Bone
			end
			for index = #(now.chips or {}) + 1, #made do
				made[index]:Destroy()
				made[index] = nil
			end
			if action then
				local main, sub, color = options.action(latest)
				action.Object.Visible = main ~= nil
				if main then
					action.Set(main, sub or "", color)
				end
			end
		end
	end
end

------------------------------------------------------------------ Enclosure ----
function Pages.Enclosure(ui, body)
	local stage = frame(body, nil, UDim2.fromScale(1, 1), hex("FFFFFF"), 22)
	stage.ClipsDescendants = true
	new("UIGradient", {
		Rotation = 90,
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, hex("1D4A57")),
			ColorSequenceKeypoint.new(0.42, hex("3F7F78")),
			ColorSequenceKeypoint.new(0.75, hex("E8A65B")),
			ColorSequenceKeypoint.new(1, hex("E8A65B")),
		}),
	}, stage)

	local scene = frame(stage)
	local function disc(x, y, size, color, transparency) -- x, y in screen fractions, size in pixels
		local object = new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(x, y),
			Size = UDim2.fromOffset(size, size),
			BackgroundColor3 = color,
			BackgroundTransparency = transparency or 0,
		}, scene)
		round(object)
		return object
	end
	-- low sun behind the dinosaur, then hills, then the cut through the ground
	disc(0.5, 0.42, 540, hex("FFD98F"), 0.88)
	disc(0.5, 0.42, 410, hex("FFD98F"), 0.8)
	disc(0.5, 0.42, 290, hex("FFE7B0"), 0.45)
	for _, hill in { { 0.02, 0.98, 460 }, { 0.24, 1.02, 380 }, { 0.8, 1.02, 420 }, { 1, 0.95, 440 } } do
		disc(hill[1], hill[2], hill[3], hex("2F6A60"))
	end
	for _, hill in { { 0.1, 1.08, 400 }, { 0.36, 1.13, 360 }, { 0.64, 1.12, 380 }, { 0.92, 1.08, 400 } } do
		disc(hill[1], hill[2], hill[3], hex("234F49"))
	end
	local strata = {
		{ 0.72, hex("5A9A54") },
		{ 0.745, hex("7A5638") },
		{ 0.83, hex("64452E") },
		{ 0.92, hex("4C3526") },
	}
	for _, layer in strata do
		frame(scene, UDim2.fromScale(0, layer[1]), UDim2.fromScale(1, 1 - layer[1]), layer[2])
	end
	for index = 0, 26 do -- grass tufts along the edge
		disc((index + 0.5) / 27, 0.722, 20 + (index * 7) % 13, hex("5A9A54"))
	end
	for _, find in { { "fossil", 0.12, 0.87, 46 }, { "bone", 0.29, 0.94, 38 }, { "fossil", 0.72, 0.945, 32 }, { "bone", 0.87, 0.85, 44 }, { "fossil", 0.955, 0.94, 30 } } do
		icon(scene, find[1], find[4], hex("B48D62"), UDim2.fromScale(find[2], find[3]))
	end

	-- the dinosaur
	local home = new("TextButton", {
		Name = "Dinosaur",
		Text = "",
		AutoButtonColor = false,
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.fromScale(0.5, 0.79),
		Size = UDim2.fromScale(0.6, 0.62),
	}, stage)
	new("UIAspectRatioConstraint", { AspectRatio = 1 }, home)
	local squash = new("UIScale", {}, home)
	local drawn, species

	-- floating numbers, reused
	local pops, popIndex = {}, 0
	for index = 1, 16 do
		local text = title(stage, "", 30, C.Bone, {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Size = UDim2.fromOffset(260, 40),
			TextXAlignment = Enum.TextXAlignment.Center,
			TextTransparency = 1,
			ZIndex = 5,
		})
		local edge = new("UIStroke", { Color = C.Night, Thickness = 3, Transparency = 1 }, text)
		pops[index] = { text = text, edge = edge }
	end
	local lastTap = Vector2.new(0.5, 0.5)
	local POP = {
		normal = { C.Bone, 28, "+%s" },
		silver = { C.Silver, 26, "+%s Silver" },
		crit = { C.Amber, 38, "Crit! +%s" },
		super = { C.Ember, 46, "SUPER CRIT! +%s" },
		auto = { C.Muted, 20, "+%s" },
	}
	function ui._pop(amount, kind)
		local look = POP[kind] or POP.normal
		popIndex = popIndex % #pops + 1
		local pop = pops[popIndex]
		local x = lastTap.X + (math.random() - 0.5) * 0.12
		local y = lastTap.Y - (kind == "silver" and -0.07 or 0.04)
		pop.text.Text = look[3]:format(short(amount))
		pop.text.TextColor3, pop.text.TextSize = look[1], look[2]
		pop.text.Position = UDim2.fromScale(x, y)
		pop.text.TextTransparency, pop.edge.Transparency = 0, 0
		tween(pop.text, 0.9, { Position = UDim2.fromScale(x, y - 0.2), TextTransparency = 1 })
		tween(pop.edge, 0.9, { Transparency = 1 })
	end
	home.Activated:Connect(function(press)
		local area = stage.AbsoluteSize
		if press and area.X > 0 then
			local at = press.Position
			lastTap = Vector2.new((at.X - stage.AbsolutePosition.X) / area.X, (at.Y - stage.AbsolutePosition.Y) / area.Y)
		end
		if not ui.State.settings or not ui.State.settings.reducedMotion then
			squash.Scale = 0.93
			tween(squash, 0.28, { Scale = 1 }, Enum.EasingStyle.Back)
		end
		ui:_act("Click")
	end)

	-- top left: what the dinosaur is doing for you
	local rates = frame(stage, UDim2.fromOffset(16, 16), UDim2.fromOffset(208, 136), C.Panel, 16)
	local function rate(y, iconName, caption)
		icon(rates, iconName, 24, C.Amber, UDim2.fromOffset(26, y + 18))
		label(rates, caption, 15, C.Muted, { Position = UDim2.fromOffset(48, y), Size = UDim2.new(1, -54, 0, 17) })
		return title(rates, "", 19, C.Bone, { Position = UDim2.fromOffset(48, y + 15), Size = UDim2.new(1, -54, 0, 22) })
	end
	local perClick = rate(8, "claw", "Per click")
	local perSecond = rate(49, "bolt", "Per second")
	local critical = rate(90, "target", "Crit")

	-- bottom left: quick potion slots
	local slots = frame(stage, UDim2.new(0, 16, 1, -90), UDim2.fromOffset(300, 74))
	list(slots, "x", 10)
	local drawSlots = keyed(slots, function(parent, slot)
		local object = new("TextButton", { Name = "PotionSlot", Text = "", AutoButtonColor = false, Size = UDim2.fromOffset(74, 74), BackgroundColor3 = C.Panel }, parent)
		corner(object, 16)
		local edge = stroke(object, C.Line, 2)
		local shade
		local art = icon(object, slot.name and "potion" or "plus", 34, C.Faint, UDim2.new(0.5, 0, 0.5, -7))
		local time = label(object, "", 15, C.Bone, { Position = UDim2.new(0, 0, 1, -23), Size = UDim2.new(1, 0, 0, 18), TextXAlignment = Enum.TextXAlignment.Center, FontFace = STRONG })
		object.Activated:Connect(function()
			ui:_act("UsePotionSlot", { slot = slot.id })
		end)
		return object, function(latest)
			slot = latest
			local active = slot.endsAt and left(slot.endsAt) > 0
			edge.Color = active and C.Leaf or C.Line
			local tint = slot.name and (active and C.Leaf or C.Iris) or C.Faint
			if tint ~= shade then
				shade = tint
				recolor(art, tint)
			end
			time.Text = active and clock(left(slot.endsAt)) or (slot.name and "x" .. (slot.count or 0) or "Empty")
		end
	end)

	-- bottom middle: name, rarity, bonus
	local plate = frame(stage, UDim2.new(0.5, 0, 1, -16), UDim2.fromOffset(330, 74), C.Panel, 18)
	plate.AnchorPoint = Vector2.new(0.5, 1)
	local plateEdge = stroke(plate, C.Line, 2)
	local plateName = title(plate, "", 21, C.Bone, { Position = UDim2.fromOffset(0, 10), TextXAlignment = Enum.TextXAlignment.Center })
	local plateBonus = label(plate, "", 17, C.Muted, { Position = UDim2.fromOffset(0, 40), FontFace = STRONG, TextXAlignment = Enum.TextXAlignment.Center })

	-- top middle: combo, only while one is running
	local combo = frame(stage, UDim2.new(0.5, 0, 0, 16), UDim2.fromOffset(250, 56), C.Panel, 16)
	combo.AnchorPoint = Vector2.new(0.5, 0)
	local comboText = title(combo, "", 20, C.Amber, { Position = UDim2.fromOffset(0, 8), TextXAlignment = Enum.TextXAlignment.Center })
	local comboBar = bar(combo, UDim2.new(0, 16, 1, -16), UDim2.new(1, -32, 0, 7), C.Amber)

	-- right: next evolution
	local evolve = new("TextButton", {
		Name = "EvolutionProgress", Text = "", AutoButtonColor = false, AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -16, 0, 16), Size = UDim2.fromOffset(216, 92), BackgroundColor3 = C.Panel,
	}, stage)
	corner(evolve, 16)
	icon(evolve, "evolve", 24, C.Iris, UDim2.fromOffset(26, 25))
	title(evolve, "Next evolution", 17, C.Bone, { Position = UDim2.fromOffset(48, 13), Size = UDim2.new(1, -54, 0, 24) })
	local evolveBar = bar(evolve, UDim2.fromOffset(16, 46), UDim2.new(1, -32, 0, 10), C.Iris)
	local evolveText = label(evolve, "", 15, C.Muted, { Position = UDim2.fromOffset(16, 62), Size = UDim2.new(1, -32, 0, 20) })
	evolve.Activated:Connect(function()
		ui:Open("Evolution")
	end)

	return function(state)
		local dino = state.equipped or {}
		if dino.species ~= species then
			species = dino.species
			if drawn then
				drawn:Destroy()
			end
			drawn = dinosaur(home, species)
		end
		perClick.Text = short(state.perClick) .. " fossils"
		perSecond.Text = short(state.perSecond) .. " fossils"
		critical.Text = string.format("%s%%  x%s", short(state.critChance), short(state.critMultiplier))
		plateName.Text = dino.name or "No dinosaur"
		plateEdge.Color = rarityOf(dino)
		plateBonus.Text = dino.rarity and (dino.rarity .. "  ·  " .. (dino.bonus or "")) or ""
		plateBonus.TextColor3 = rarityOf(dino)
		drawSlots(state.quickSlots)
		local run = state.combo or {}
		combo.Visible = (run.count or 0) > 1
		-- tall screens have no room side by side
		combo.Position = UDim2.new(0.5, 0, 0, ui._compact and 166 or 16)
		slots.Position = UDim2.new(0, 16, 1, ui._compact and -176 or -90)
		comboText.Text = string.format("%d combo  ·  x%s", run.count or 0, short(run.multiplier or 1))
		comboBar(run.timeLeft)
		local next = state.evolution or {}
		evolveBar((state.cash or 0) / math.max(1, next.cost or 1))
		evolveText.Text = money(state.cash) .. " / " .. money(next.cost)
	end
end

------------------------------------------------------------------ Inventory ----
function Pages.Inventory(ui, body)
	local bodies, select, current = segments(body, { "Dinosaurs", "Enclosures", "Potions", "Eggs", "Materials" }, function()
		ui:_draw()
	end)
	local filter = "All"
	local chosen = {}
	local draw = {}

	for name, holder in bodies do
		local key = name:lower()
		local area = frame(holder, nil, UDim2.new(0.68, -12, 1, 0))
		local filters = new("ScrollingFrame", {
			Size = UDim2.new(1, 0, 0, 38), BackgroundTransparency = 1, ScrollBarThickness = 0, CanvasSize = UDim2.new(),
			AutomaticCanvasSize = Enum.AutomaticSize.X, ScrollingDirection = Enum.ScrollingDirection.X,
		}, area)
		list(filters, "x", 6)
		local pills = {}
		local top = 0
		if name ~= "Materials" then
			top = 46
			for index, rarity in { "All", table.unpack(RARITY_ORDER) } do
				local pill = new("TextButton", {
					Name = rarity, Text = rarity, AutoButtonColor = false, AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, 36),
					BackgroundColor3 = C.Card, FontFace = STRONG, TextSize = 16, TextColor3 = RARITY[rarity] or C.Bone, LayoutOrder = index,
				}, filters)
				corner(pill, 10)
				padding(pill, 13, 0)
				pills[rarity] = pill
				pill.Activated:Connect(function()
					filter = rarity
					ui:_draw()
				end)
			end
		end
		local scroll = scroller(area, UDim2.fromOffset(0, top), UDim2.new(1, 0, 1, -top))
		grid(scroll, 124, 152, 10)
		local none = emptyNote(area, key == "eggs" and "egg" or "crate", "Nothing here yet", "The Shop restocks every 5 minutes.")

		local detail = frame(holder, UDim2.fromScale(0.68, 0), UDim2.fromScale(0.32, 1), C.Card, 18)
		local art = frame(detail, UDim2.new(0.5, -58, 0, 16), UDim2.fromOffset(116, 116))
		local shown
		local heading = title(detail, "", 22, C.Bone, { Position = UDim2.fromOffset(12, 140), Size = UDim2.new(1, -24, 0, 26), TextXAlignment = Enum.TextXAlignment.Center, TextTruncate = Enum.TextTruncate.AtEnd })
		local grade = label(detail, "", 17, C.Muted, { Position = UDim2.fromOffset(12, 166), Size = UDim2.new(1, -24, 0, 22), FontFace = STRONG, TextXAlignment = Enum.TextXAlignment.Center })
		local info = label(detail, "", 17, C.Muted, { Position = UDim2.fromOffset(18, 196), Size = UDim2.new(1, -36, 1, -322), TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, TextXAlignment = Enum.TextXAlignment.Center })
		local verb = ({ dinosaurs = "Equip", enclosures = "Equip", potions = "Drink", eggs = "Hatch" })[key]
		local main = verb and button(detail, { name = "Main", text = verb, color = "leaf", position = UDim2.new(0, 16, 1, -118), size = UDim2.new(1, -32, 0, 50), onClick = function()
			local item = chosen[key]
			if item then
				ui:_act(({ Equip = item.equipped and "Unequip" or "Equip", Drink = "UsePotion", Hatch = "HatchEgg" })[verb], { kind = key, id = item.id })
			end
		end })
		local merge = key == "dinosaurs" and button(detail, { name = "Merge", text = "Merge", color = "moss", position = UDim2.new(0, 16, 1, -62), size = UDim2.new(1, -32, 0, 48), onClick = function()
			local item = chosen[key]
			if item and (item.count or 1) >= (item.mergeNeeds or 3) then
				ui:Confirm({
					title = "Merge " .. item.name .. "?",
					text = string.format("This uses %d copies and makes one stronger %s. It cannot be undone.", item.mergeNeeds or 3, item.name),
					yes = "Merge",
					onYes = function()
						ui:_act("Merge", { id = item.id })
					end,
				})
			end
		end })

		local edges = {}
		local sync = keyed(scroll, function(parent, item)
			local tile = new("TextButton", { Name = item.name, Text = "", AutoButtonColor = false, BackgroundColor3 = C.Card }, parent)
			corner(tile, 16)
			edges[item.id] = stroke(tile, C.Card, 3)
			picture(tile, item, 92, UDim2.new(0.5, -46, 0, 10))
			title(tile, item.name, 16, C.Bone, { Position = UDim2.new(0, 6, 0, 106), Size = UDim2.new(1, -12, 0, 20), TextXAlignment = Enum.TextXAlignment.Center, TextTruncate = Enum.TextTruncate.AtEnd })
			local note = label(tile, "", 15, C.Muted, { Position = UDim2.new(0, 6, 0, 126), Size = UDim2.new(1, -12, 0, 18), FontFace = STRONG, TextXAlignment = Enum.TextXAlignment.Center })
			tile.Activated:Connect(function()
				chosen[key] = item
				ui:_draw()
			end)
			return tile, function(latest)
				item = latest
				note.Text = item.equipped and "Equipped" or "x" .. short(item.count or 1)
				note.TextColor3 = item.equipped and C.Leaf or C.Muted
				edges[item.id].Color = chosen[key] and chosen[key].id == item.id and rarityOf(item) or C.Card
			end
		end)

		draw[name] = function(state)
			local all = state.inventory and state.inventory[key] or {}
			local items = {}
			for _, item in all do
				if filter == "All" or item.rarity == filter or name == "Materials" then
					table.insert(items, item)
				end
			end
			for rarity, pill in pills do
				pill.BackgroundColor3 = rarity == filter and C.CardHigh or C.Inset
			end
			local still
			for _, item in items do
				if chosen[key] and chosen[key].id == item.id then
					still = item
				end
			end
			chosen[key] = still or items[1]
			sync(items)
			none.Visible = #items == 0
			local item = chosen[key]
			detail.Visible = item ~= nil
			if not item then
				return
			end
			if shown ~= item.id then
				shown = item.id
				art:ClearAllChildren()
				picture(art, item, 116)
			end
			heading.Text = item.name
			grade.Text = item.rarity or ""
			grade.TextColor3 = rarityOf(item)
			info.Text = item.text or ""
			if main then
				main.Set(item.equipped and "Unequip" or verb, nil, item.equipped and "moss" or "leaf")
			end
			if merge then
				local need = item.mergeNeeds or 3
				local ready = (item.count or 1) >= need
				merge.Set(string.format("Merge %d / %d", math.min(item.count or 1, need), need), nil, ready and "amber" or "stone")
			end
		end
	end
	select("Dinosaurs")
	return function(state)
		draw[current()](state)
	end, select
end

------------------------------------------------------------------- Upgrades ----
-- Five run upgrades. costs = { ["1"] = n, ["10"] = n, ["100"] = n, Max = n }
function Pages.Upgrades(ui, body)
	local amount = "1"
	label(body, "Reset when you evolve.", 17, C.Muted, { Position = UDim2.fromOffset(4, 6), Size = UDim2.new(0.5, 0, 0, 28) })
	local bulk = frame(body, UDim2.new(1, -316, 0, 0), UDim2.fromOffset(316, 42))
	list(bulk, "x", 6)
	local picks = {}
	for index, choice in { "1", "10", "100", "Max" } do
		picks[choice] = button(bulk, { name = "Bulk" .. choice, text = choice == "Max" and "Max" or "x" .. choice, textSize = 17, color = "moss", size = UDim2.fromOffset(74, 42), order = index, onClick = function()
			amount = choice
			ui:_draw()
		end })
	end
	local scroll = scroller(body, UDim2.fromOffset(0, 52), UDim2.new(1, 0, 1, -52), 10)
	local sync = keyed(scroll, rowCard({
		info = function(item)
			return {
				icon = item.icon, color = C.Amber, title = item.name, text = item.text,
				chips = { { "Level " .. short(item.level), C.Amber }, { item.now .. "  >  " .. item.next, C.Leaf } },
			}
		end,
		action = function(item)
			local cost = item.costs and item.costs[amount] or item.cost
			local enough = cost and cost > 0 and (ui.State.cash or 0) >= cost
			return amount == "1" and "Buy" or (amount == "Max" and "Buy max" or "Buy x" .. amount), money(cost), enough and "leaf" or "stone"
		end,
		onClick = function(item)
			ui:_act("BuyUpgrade", { id = item.id, amount = amount })
		end,
	}))
	return function(state)
		for choice, pick in picks do
			pick.Set(nil, nil, choice == amount and "amber" or "moss")
		end
		sync(state.upgrades)
	end
end

---------------------------------------------------------- Evolution ----
-- Evolution and Ascension share a banner + list layout
local function prestige(holder, name, iconName, onPress, rows)
	local banner = frame(holder, nil, UDim2.new(1, -14, 0, 118), hex("2A2650"), 18)
	well(banner, iconName, 94, C.Iris)
	local heading = title(banner, "", 24, C.Bone, { Position = UDim2.fromOffset(122, 12), Size = UDim2.new(1, -330, 0, 28) })
	local text = label(banner, "", 16, hex("C9C1F2"), { Position = UDim2.fromOffset(122, 42), Size = UDim2.new(1, -330, 0, 22), TextTruncate = Enum.TextTruncate.AtEnd })
	local progress = bar(banner, UDim2.fromOffset(122, 72), UDim2.new(1, -330, 0, 12), C.Iris)
	local status = label(banner, "", 16, C.Bone, { Position = UDim2.fromOffset(122, 88), Size = UDim2.new(1, -330, 0, 22), FontFace = STRONG })
	local go = button(banner, { name = name, text = name == "Evolution" and "Evolve" or "Ascend", sub = "", color = "iris", position = UDim2.new(1, -16, 0.5, 0), anchor = Vector2.new(1, 0.5), size = UDim2.fromOffset(176, 76), onClick = onPress })
	local scroll = scroller(holder, UDim2.fromOffset(0, 130), UDim2.new(1, 0, 1, -130), 10)
	local sync = keyed(scroll, rowCard(rows))
	return { heading = heading, text = text, progress = progress, status = status, go = go, sync = sync }
end

function Pages.Evolution(ui, body)
	local evolution = prestige(body, "Evolution", "evolve", function()
		local data = ui.State.evolution or {}
		if (ui.State.cash or 0) < (data.cost or math.huge) then
			ui:Notify("Not enough cash", "Evolving costs " .. money(data.cost) .. ".", "bad")
			return
		end
		ui:Confirm({
			title = "Evolve now?",
			text = string.format("You get %s EP. Your cash and Basic upgrades reset. Dinosaurs, enclosures, items and DNA stay.", short(data.reward)),
			yes = "Evolve",
			color = "iris",
			onYes = function()
				ui:_act("Evolve")
			end,
		})
	end, {
		info = function(item)
			return { icon = item.icon, color = C.Iris, title = item.name, text = item.text, chips = { { "Level " .. item.level .. (item.max and " / " .. item.max or ""), C.Iris } } }
		end,
		action = function(item)
			if item.max and item.level >= item.max then
				return "Maxed", "", "stone"
			end
			local enough = ((ui.State.evolution or {}).points or 0) >= item.cost
			return "Buy", short(item.cost) .. " EP", enough and "iris" or "stone"
		end,
		onClick = function(item)
			ui:_act("BuyEvolutionUpgrade", { id = item.id })
		end,
	})
	return function(state)
		local data = state.evolution or {}
		evolution.heading.Text = short(data.points) .. " Evolution Points"
		evolution.text.Text = string.format("Evolved %s times. Your next one gives %s EP.", short(data.count), short(data.reward))
		evolution.progress((state.cash or 0) / math.max(1, data.cost or 1))
		evolution.status.Text = money(state.cash) .. " of " .. money(data.cost)
		evolution.go.Set(nil, "+" .. short(data.reward) .. " EP", (state.cash or 0) >= (data.cost or math.huge) and "iris" or "stone")
		evolution.sync(data.upgrades)
	end
end

---------------------------------------------------------- Ascension ----
function Pages.Ascension(ui, body)
	local ascension = prestige(body, "Ascension", "comet", function()
		ui:Notify("Choose a perk", "Ascending gives you one permanent perk from the list below.", "info")
	end, {
		info = function(item)
			return { icon = item.icon, color = C.Amber, title = item.name, text = item.text, chips = { item.owned and { "Owned forever", C.Leaf } or { "Permanent perk", C.Amber } } }
		end,
		action = function(item)
			if item.owned then
				return "Owned", "", "stone"
			end
			local data = ui.State.ascension or {}
			return "Choose", "Ascend", (data.have or 0) >= (data.need or math.huge) and "iris" or "stone"
		end,
		onClick = function(item)
			local data = ui.State.ascension or {}
			if item.owned then
				return
			elseif (data.have or 0) < (data.need or math.huge) then
				ui:Notify("Not ready yet", "You need " .. short(data.need) .. " Evolution Points to ascend.", "bad")
				return
			end
			ui:Confirm({
				title = "Ascend with " .. item.name .. "?",
				text = "You keep this perk forever. Your Evolution upgrades reset. Dinosaurs, enclosures, items and DNA stay.",
				yes = "Ascend",
				color = "iris",
				onYes = function()
					ui:_act("Ascend", { perk = item.id })
				end,
			})
		end,
	})
	return function(state)
		local data = state.ascension or {}
		local ready = (data.have or 0) >= (data.need or math.huge)
		ascension.heading.Text = ready and "Ready to ascend" or "Ascension"
		ascension.text.Text = "Each ascension gives one permanent perk. You choose it."
		ascension.progress((data.have or 0) / math.max(1, data.need or 1))
		ascension.status.Text = short(data.have) .. " of " .. short(data.need) .. " Evolution Points"
		ascension.go.Set(nil, ready and "Pick a perk" or "Not ready", ready and "iris" or "stone")
		ascension.sync(data.perks)
	end
end

--------------------------------------------------------- Generators ----
function Pages.Generators(ui, body)
	local cells = chip(body, "", C.Leaf, 0, C.Card)
	cells.Size = UDim2.fromOffset(0, 42)
	cells.TextSize = 18
	button(body, { name = "CollectAll", text = "Collect all", textSize = 18, color = "leaf", position = UDim2.new(1, -14, 0, 0), anchor = Vector2.new(1, 0), size = UDim2.fromOffset(168, 46), onClick = function()
		ui:_act("CollectGenerators")
	end })
	local scroll = scroller(body, UDim2.fromOffset(0, 56), UDim2.new(1, 0, 1, -56), 10)
	local sync = keyed(scroll, rowCard({
		info = function(item)
			return {
				icon = "generator", color = C.Leaf, title = item.name, text = "Makes 1 Dino Cell every " .. clock(item.seconds) .. ". 20% speed while offline.",
				chips = { { "Owned " .. short(item.owned), C.Bone }, { "Ready " .. short(item.ready), (item.ready or 0) > 0 and C.Leaf or C.Muted }, item.owned > 0 and { "Next in " .. clock(left(item.nextAt)), C.Amber } or nil },
			}
		end,
		action = function(item)
			return "Buy", money(item.cost), (ui.State.cash or 0) >= item.cost and "leaf" or "stone"
		end,
		onClick = function(item)
			ui:_act("BuyGenerator", { id = item.id })
		end,
	}))
	return function(state)
		local data = state.generators or {}
		cells.Text = short(data.cells) .. " Dino Cells"
		sync(data.list)
	end
end

---------------------------------------------------------------- DNA ----
function Pages.DNA(ui, body)
	local slots = frame(body, nil, UDim2.new(1, 0, 0, 216))
	list(slots, "x", 10, Enum.HorizontalAlignment.Center)
	local sync = keyed(slots, function(parent, slot)
		local card = new("TextButton", { Name = "Slot", Text = "", AutoButtonColor = false, Size = UDim2.new(0.2, -8, 1, -6), BackgroundColor3 = C.Card }, parent)
		corner(card, 18)
		local edge = stroke(card, C.Card, 3)
		local art = frame(card, UDim2.new(0.5, -38, 0, 18), UDim2.fromOffset(76, 76), C.Inset, 38)
		local mark = icon(art, slot.locked and "lock" or "dna", 42, C.Faint)
		local heading = title(card, "", 18, C.Bone, { Position = UDim2.fromOffset(8, 104), Size = UDim2.new(1, -16, 0, 24), TextXAlignment = Enum.TextXAlignment.Center, TextTruncate = Enum.TextTruncate.AtEnd })
		local grade = label(card, "", 16, C.Muted, { Position = UDim2.fromOffset(8, 128), Size = UDim2.new(1, -16, 0, 20), FontFace = STRONG, TextXAlignment = Enum.TextXAlignment.Center })
		local text = label(card, "", 16, C.Muted, { Position = UDim2.fromOffset(10, 150), Size = UDim2.new(1, -20, 0, 44), TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, TextXAlignment = Enum.TextXAlignment.Center })
		local wasLocked = slot.locked
		card.Activated:Connect(function()
			ui:_act(slot.locked and "UnlockDnaSlot" or "SelectDnaSlot", { slot = slot.id })
		end)
		return card, function(latest)
			slot = latest
			if slot.locked ~= wasLocked then
				wasLocked = slot.locked
				mark:Destroy()
				mark = icon(art, slot.locked and "lock" or "dna", 42, C.Faint)
			end
			local tint = slot.rarity and rarityOf(slot) or C.Faint
			recolor(mark, tint)
			edge.Color = slot.selected and C.Amber or C.Card
			heading.Text = slot.locked and "Locked" or slot.name or "Empty slot"
			grade.Text = slot.locked and (slot.unlock or "") or slot.rarity or ""
			grade.TextColor3 = tint
			text.Text = slot.locked and "Tap to unlock" or slot.text or "Roll a mutation to fill it."
		end
	end)
	local panel = frame(body, UDim2.fromOffset(0, 228), UDim2.new(1, 0, 1, -228), C.Card, 18)
	title(panel, "Mutation machine", 22, C.Bone, { Position = UDim2.fromOffset(22, 18), Size = UDim2.new(1, -280, 0, 26) })
	label(panel, "Rolls one permanent buff into the selected slot. It replaces what is there.", 17, C.Muted, { Position = UDim2.fromOffset(22, 46), Size = UDim2.new(1, -280, 0, 44), TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top })
	local odds = chipRow(panel, UDim2.fromOffset(22, 94), UDim2.new(1, -44, 0, 28))
	local drawOdds = keyed(odds, function(parent, item)
		local object = chip(parent, "", rarityOf(item))
		return object, function(latest)
			object.Text = latest.rarity .. " " .. latest.chance .. "%"
		end
	end)
	local roll = button(panel, { name = "Roll", text = "Roll", sub = "", color = "leaf", position = UDim2.new(1, -20, 0, 16), anchor = Vector2.new(1, 0), size = UDim2.fromOffset(210, 70), onClick = function()
		ui:_act("RollDna")
	end })
	return function(state)
		local data = state.dna or {}
		sync(data.slots)
		drawOdds(data.odds)
		local have = (state.generators or {}).cells or 0
		roll.Set(nil, short(data.cost) .. " cells, have " .. short(have), have >= (data.cost or math.huge) and "leaf" or "stone")
	end
end

----------------------------------------------------------------------- Shop ----
function Pages.Shop(ui, body)
	local bodies, select, current = segments(body, { "Items", "Special" }, function()
		ui:_draw()
	end)
	local syncs, notes = {}, {}
	local timers = {}
	for name, holder in bodies do
		timers[name] = label(holder, "", 17, C.Muted, { Position = UDim2.fromOffset(4, 0), Size = UDim2.new(1, 0, 0, 26), FontFace = STRONG })
		local scroll = scroller(holder, UDim2.fromOffset(0, 32), UDim2.new(1, 0, 1, -32))
		grid(scroll, 220, 252, 12)
		notes[name] = emptyNote(holder, "bag", name == "Special" and "Special stock is coming" or "Sold out", "Check back after the next restock.")
		syncs[name] = keyed(scroll, function(parent, item)
			local card = frame(parent, nil, nil, C.Card, 18)
			picture(card, item, 104, UDim2.new(0.5, -52, 0, 16))
			local stock = chip(card, "", C.Bone)
			stock.AnchorPoint = Vector2.new(1, 0)
			stock.Position = UDim2.new(1, -10, 0, 10)
			title(card, item.name, 19, C.Bone, { Position = UDim2.fromOffset(10, 126), Size = UDim2.new(1, -20, 0, 24), TextXAlignment = Enum.TextXAlignment.Center, TextTruncate = Enum.TextTruncate.AtEnd })
			label(card, item.text or "", 16, C.Muted, { Position = UDim2.fromOffset(10, 150), Size = UDim2.new(1, -20, 0, 22), TextXAlignment = Enum.TextXAlignment.Center, TextTruncate = Enum.TextTruncate.AtEnd })
			local buy = button(card, { name = "Buy", text = "", color = "leaf", position = UDim2.new(0, 14, 1, -66), size = UDim2.new(1, -28, 0, 52), onClick = function()
				ui:_act("BuyShopItem", { id = item.id })
			end })
			return card, function(latest)
				item = latest
				local out = (item.stock or 0) <= 0
				stock.Text = out and "Sold out" or item.stock .. " left"
				stock.TextColor3 = out and C.Ember or C.Bone
				local enough = not item.currency and (ui.State.cash or 0) >= item.price or item.currency ~= nil
				buy.Set(out and "Sold out" or item.currency and short(item.price) .. " " .. item.currency or money(item.price), nil, (out or not enough) and "stone" or item.currency and "iris" or "leaf")
			end
		end)
	end
	local function tick()
		local shop = ui.State.shop or {}
		for _, text in timers do
			text.Text = "New stock in " .. clock(left(shop.refreshAt))
		end
	end
	select("Items")
	return function(state)
		local shop = state.shop or {}
		local items = current() == "Items" and shop.items or shop.special
		syncs[current()](items)
		notes[current()].Visible = #(items or {}) == 0
		tick()
	end, select
end

-------------------------------------------------------------------- Economy ----
function Pages.Economy(ui, body)
	local draws = {}
	local function market(id, name, tint, x)
		local card = frame(body, nil, nil, C.Card, 18)
		well(card, "fossil", 60, tint, UDim2.fromOffset(16, 14))
		title(card, name, 22, C.Bone, { Position = UDim2.fromOffset(90, 16), Size = UDim2.new(1, -230, 0, 28) })
		local owned = label(card, "", 17, C.Muted, { Position = UDim2.fromOffset(90, 45), Size = UDim2.new(1, -230, 0, 24), FontFace = STRONG })
		local price = title(card, "", 28, C.Bone, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -18, 0, 13), Size = UDim2.fromOffset(150, 32), TextXAlignment = Enum.TextXAlignment.Right })
		local change = label(card, "", 17, C.Leaf, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -18, 0, 46), Size = UDim2.fromOffset(150, 24), FontFace = STRONG, TextXAlignment = Enum.TextXAlignment.Right })

		local chart = frame(card, UDim2.fromOffset(16, 86), UDim2.new(1, -32, 1, -258), C.Inset, 12)
		local columns = {}
		local high = label(chart, "", 15, C.Faint, { Position = UDim2.fromOffset(10, 4), Size = UDim2.new(1, -20, 0, 18), ZIndex = 2 })
		local low = label(chart, "", 15, C.Faint, { Position = UDim2.new(0, 10, 1, -22), Size = UDim2.new(1, -20, 0, 18), ZIndex = 2 })
		local plot = frame(chart, UDim2.fromOffset(64, 12), UDim2.new(1, -76, 1, -24))

		local function have()
			return math.floor(ui.State[id] or 0)
		end
		local sell
		local function estimate(count)
			if sell then
				local each = ((ui.State.market or {})[id] or {}).price or 0
				sell.Set("Sell", "about " .. money(count * each), have() >= 1 and "leaf" or "stone")
			end
		end
		local amount, set = stepper(card, UDim2.new(0, 16, 1, -158), have, estimate)
		local quick = frame(card, UDim2.new(0, 220, 1, -158), UDim2.new(1, -236, 0, 46))
		list(quick, "x", 6, Enum.HorizontalAlignment.Right)
		for index, choice in { { "10%", 0.1 }, { "50%", 0.5 }, { "All", 1 } } do
			button(quick, { name = "Sell" .. choice[1], text = choice[1], textSize = 17, color = "moss", size = UDim2.new(1 / 3, -4, 0, 46), order = index, onClick = function()
				set(have() * choice[2])
			end })
		end
		sell = button(card, { name = "Sell", text = "Sell", sub = "", color = "leaf", position = UDim2.new(0, 16, 1, -98), size = UDim2.new(1, -32, 0, 82), textSize = 24, subSize = 17, onClick = function()
			if have() >= 1 then
				ui:_act("Sell", { kind = id, amount = amount() })
			end
		end })

		draws[id] = function(state)
			if ui._compact then -- one above the other on tall screens
				card.Position, card.Size = UDim2.new(0, 0, x, x > 0 and -33 or 0), UDim2.new(1, 0, 0.5, -45)
			else
				card.Position, card.Size = UDim2.new(x, x > 0 and 7 or 0, 0, 0), UDim2.new(0.5, -7, 1, -78)
			end
			local data = (state.market or {})[id] or {}
			owned.Text = short(state[id]) .. " owned"
			price.Text = money(data.price)
			local delta = data.change or 0
			change.Text = string.format("%s%.1f%%", delta >= 0 and "+" or "", delta)
			change.TextColor3 = delta >= 0 and C.Leaf or C.Ember
			local history = data.history or {}
			local least, most = math.huge, -math.huge
			for _, value in history do
				least, most = math.min(least, value), math.max(most, value)
			end
			if #history > 0 then
				high.Text, low.Text = money(most), money(least)
			end
			for index = 1, math.max(#history, #columns) do
				local value = history[index]
				columns[index] = columns[index] or frame(plot, nil, nil, tint, 4)
				local column = columns[index]
				column.Visible = value ~= nil
				if value then
					local share = most > least and (value - least) / (most - least) or 0.5
					local height = 0.12 + share * 0.88
					column.Position = UDim2.new((index - 1) / #history, 1, 1 - height, 0)
					column.Size = UDim2.new(1 / #history, -4, height, 0)
					local last = index == #history
					column.BackgroundColor3 = last and tint or C.Line
				end
			end
			estimate(amount())
		end
	end
	market("fossils", "Normal Fossil", C.Amber, 0)
	market("silver", "Silver Fossil", C.Silver, 0.5)

	local foot = frame(body, UDim2.new(0, 0, 1, -66), UDim2.new(1, 0, 0, 66), C.Card, 18)
	icon(foot, "clock", 28, C.Amber, UDim2.new(0, 34, 0.5, 0))
	local timer = title(foot, "", 19, C.Bone, { Position = UDim2.fromOffset(62, 9), Size = UDim2.new(1, -270, 0, 24) })
	label(foot, "Every server has its own prices.", 16, C.Muted, { Position = UDim2.fromOffset(62, 34), Size = UDim2.new(1, -270, 0, 22) })
	button(foot, { name = "SellEverything", text = "Sell everything", textSize = 18, color = "amber", position = UDim2.new(1, -12, 0.5, 0), anchor = Vector2.new(1, 0.5), size = UDim2.fromOffset(186, 48), onClick = function()
		ui:Confirm({ title = "Sell all fossils?", text = "This sells every Normal and Silver Fossil at the current price.", yes = "Sell all", onYes = function()
			ui:_act("SellAll")
		end })
	end })
	local function tick()
		timer.Text = "Prices change in " .. clock(left((ui.State.market or {}).refreshAt))
	end
	return function(state)
		draws.fossils(state)
		draws.silver(state)
		tick()
	end
end

-------------------------------------------------------------------- Trading ----
function Pages.Trading(ui, body)
	local bodies, select, current = segments(body, { "Players", "Requests", "History" }, function()
		ui:_draw()
	end)
	local draw = {}
	local function section(name, key, rows, emptyHeading, emptyHint, top)
		local holder = bodies[name]
		local scroll = scroller(holder, UDim2.fromOffset(0, top or 0), UDim2.new(1, 0, 1, -(top or 0)), 10)
		local none = emptyNote(holder, "trade", emptyHeading, emptyHint)
		local sync = keyed(scroll, rowCard(rows))
		draw[name] = function(state)
			local items = (state.trading or {})[key] or {}
			local query = name == "Players" and ui._playerQuery or ""
			local shown = {}
			for _, item in items do
				if query == "" or item.name:lower():find(query:lower(), 1, true) then
					table.insert(shown, item)
				end
			end
			sync(shown)
			none.Visible = #shown == 0
		end
	end
	ui._playerQuery = ""
	local find = input(bodies.Players, "Search players in this server", UDim2.new(), UDim2.new(1, -14, 0, 44))
	find:GetPropertyChangedSignal("Text"):Connect(function()
		ui._playerQuery = find.Text
		ui:_draw()
	end)
	section("Players", "players", {
		info = function(item)
			return { icon = "person", color = C.Sky, title = item.name, text = "Level " .. short(item.level), chips = { { short(item.dinosaurs) .. " dinosaurs", C.Bone } } }
		end,
		action = function(item)
			return item.sent and "Sent" or "Trade", item.sent and "waiting" or "send request", item.sent and "stone" or "leaf"
		end,
		onClick = function(item)
			ui:_act(item.sent and "CancelTradeRequest" or "SendTradeRequest", { player = item.id })
		end,
	}, "Nobody to trade with", "Trading works with players in the same server.", 54)
	section("Requests", "requests", {
		info = function(item)
			return { icon = "trade", color = C.Amber, title = item.name, text = "wants to trade with you", chips = { { "Expires in " .. clock(left(item.expiresAt)), C.Amber } } }
		end,
		action = function()
			return "Open", "accept or decline", "leaf"
		end,
		onClick = function(item)
			ui:Confirm({ title = "Trade with " .. item.name .. "?", text = "You can check every item before anything changes hands.", yes = "Accept", no = "Decline", onYes = function()
				ui:_act("AcceptTrade", { id = item.id })
			end, onNo = function()
				ui:_act("DeclineTrade", { id = item.id })
			end })
		end,
	}, "No requests", "Requests last 30 seconds.")
	section("History", "history", {
		actionWidth = 0,
		info = function(item)
			return { icon = "check", color = C.Leaf, title = "Traded with " .. item.name, text = item.text, chips = { { item.when, C.Muted } } }
		end,
	}, "No trades yet", "Finished trades show up here.")
	select("Players")
	return function(state)
		draw[current()](state)
	end, select
end

-------------------------------------------------------------- Auction House ----
Pages["Auction House"] = function(ui, body)
	local bodies, select, current = segments(body, { "Auctions", "Listings", "My sales" }, function()
		ui:_draw()
	end)
	local draw = {}

	local function saleInfo(item)
		local chips = { { item.rarity or item.category or "", rarityOf(item) } }
		if item.endsAt then
			table.insert(chips, { "Ends in " .. clock(left(item.endsAt)), left(item.endsAt) < 30 and C.Ember or C.Amber })
			table.insert(chips, { short(item.bids) .. " bids", C.Muted })
		else
			table.insert(chips, { short(item.quantity) .. " left", C.Bone })
		end
		return { species = item.species, rarity = item.rarity or "Common", icon = item.icon, title = item.name, text = "Sold by " .. (item.seller or "you"), chips = chips }
	end

	do
		local holder = bodies.Auctions
		label(holder, "Mythic and above only. Bids are final.", 17, C.Muted, { Position = UDim2.fromOffset(4, 8), Size = UDim2.new(1, -230, 0, 26) })
		button(holder, { name = "NewAuction", text = "Start an auction", textSize = 17, color = "amber", position = UDim2.new(1, -14, 0, 0), anchor = Vector2.new(1, 0), size = UDim2.fromOffset(190, 46), onClick = function()
			ui:SellForm("auction")
		end })
		local scroll = scroller(holder, UDim2.fromOffset(0, 56), UDim2.new(1, 0, 1, -56), 10)
		local none = emptyNote(holder, "gavel", "No auctions running", "You get a bell alert when a rare one starts.")
		local sync = keyed(scroll, rowCard({
			info = saleInfo,
			action = function(item)
				return item.leading and "Winning" or "Bid", money(item.bid + (item.leading and 0 or item.increment)), item.leading and "stone" or (ui.State.cash or 0) >= item.bid + item.increment and "leaf" or "stone"
			end,
			onClick = function(item)
				if item.leading then
					return
				end
				local offer = item.bid + item.increment
				ui:Confirm({ title = "Bid " .. money(offer) .. "?", text = "You cannot take back a bid on " .. item.name .. ". You get the money back if someone outbids you.", yes = "Place bid", onYes = function()
					ui:_act("PlaceBid", { id = item.id, amount = offer })
				end })
			end,
		}))
		draw.Auctions = function(state)
			local items = (state.auction or {}).auctions or {}
			sync(items)
			none.Visible = #items == 0
		end
	end

	do
		local holder = bodies.Listings
		local query = { text = "", category = "All", rarity = "All", sort = "low", page = 1 }
		local function send()
			ui:_act("SearchListings", table.clone(query))
		end
		local find = input(holder, "Search items", UDim2.new(), UDim2.new(1, -560, 0, 44), function(text)
			query.text, query.page = text, 1
			send()
		end)
		local tools = frame(holder, UDim2.new(1, -550, 0, 0), UDim2.fromOffset(536, 46))
		button(tools, { name = "Filters", text = "Filters", textSize = 17, color = "moss", size = UDim2.fromOffset(150, 46), onClick = function(me)
			ui:ListingFilters(query, function()
				query.page = 1
				local on = query.category ~= "All" or query.rarity ~= "All" or query.minPrice or query.maxPrice
				me.Set(on and "Filters on" or "Filters", nil, on and "leaf" or "moss")
				send()
			end)
		end })
		button(tools, { name = "Sort", text = "Cheapest first", textSize = 17, color = "moss", position = UDim2.fromOffset(156, 0), size = UDim2.fromOffset(180, 46), onClick = function(me)
			query.sort = query.sort == "low" and "high" or "low"
			me.Set(query.sort == "low" and "Cheapest first" or "Priciest first")
			send()
		end })
		button(tools, { name = "NewListing", text = "Sell an item", textSize = 17, color = "amber", position = UDim2.fromScale(1, 0), anchor = Vector2.new(1, 0), size = UDim2.fromOffset(190, 46), onClick = function()
			ui:SellForm("listing")
		end })
		local scroll = scroller(holder, UDim2.fromOffset(0, 56), UDim2.new(1, 0, 1, -110), 10)
		local none = emptyNote(holder, "search", "Nothing matches", "Try another search or category.")
		local sync = keyed(scroll, rowCard({
			info = saleInfo,
			action = function(item)
				return "Buy", money(item.price) .. " each", (ui.State.cash or 0) >= item.price and "leaf" or "stone"
			end,
			onClick = function(item)
				ui:BuyListing(item)
			end,
		}))
		local pager = frame(holder, UDim2.new(0.5, -150, 1, -46), UDim2.fromOffset(300, 46))
		button(pager, { name = "Previous", text = "Back", textSize = 17, color = "moss", size = UDim2.fromOffset(84, 46), onClick = function()
			if query.page > 1 then
				query.page -= 1
				send()
			end
		end })
		local pageText = label(pager, "", 17, C.Bone, { Position = UDim2.fromOffset(84, 0), Size = UDim2.fromOffset(132, 42), FontFace = STRONG, TextXAlignment = Enum.TextXAlignment.Center })
		button(pager, { name = "Next", text = "Next", textSize = 17, color = "moss", position = UDim2.fromOffset(216, 0), size = UDim2.fromOffset(84, 46), onClick = function()
			if query.page < ((ui.State.auction or {}).pages or 1) then
				query.page += 1
				send()
			end
		end })
		draw.Listings = function(state)
			local data = state.auction or {}
			local extra = ui._compact and 54 or 0 -- search gets its own line on tall screens
			find.Size = UDim2.new(1, ui._compact and -14 or -560, 0, 44)
			tools.Position = UDim2.new(1, -550, 0, extra)
			scroll.Position, scroll.Size = UDim2.fromOffset(0, 56 + extra), UDim2.new(1, 0, 1, -110 - extra)
			sync(data.listings)
			none.Visible = #(data.listings or {}) == 0
			query.page = data.page or query.page
			pageText.Text = "Page " .. (data.page or 1) .. " of " .. (data.pages or 1)
		end
	end

	do
		local holder = bodies["My sales"]
		local slots = label(holder, "", 17, C.Muted, { Position = UDim2.fromOffset(4, 0), Size = UDim2.new(1, 0, 0, 26), FontFace = STRONG })
		local scroll = scroller(holder, UDim2.fromOffset(0, 34), UDim2.new(1, 0, 1, -34), 10)
		local none = emptyNote(holder, "gavel", "You are not selling anything", "Start an auction or list an item.")
		local sync = keyed(scroll, rowCard({
			info = saleInfo,
			action = function(item)
				if item.endsAt then
					return "Live", money(item.bid), "stone" -- auctions cannot be cancelled
				end
				return "Cancel", "get items back", "ember"
			end,
			onClick = function(item)
				if not item.endsAt then
					ui:_act("CancelListing", { id = item.id })
				end
			end,
		}))
		draw["My sales"] = function(state)
			local data = state.auction or {}
			slots.Text = data.slotText or ""
			sync(data.mine)
			none.Visible = #(data.mine or {}) == 0
		end
	end
	select("Auctions")
	return function(state)
		draw[current()](state)
	end, select
end

--------------------------------------------------------------- Leaderboards ----
function Pages.Leaderboards(ui, body)
	local names = { "Fossils", "Money", "Collection", "Evolutions", "Ascensions", "Per second" }
	local bodies, select, current = segments(body, names, function()
		ui:_draw()
	end)
	local syncs, notes = {}, {}
	local PLACE = { C.Amber, C.Silver, hex("D08A55") }
	local function row(parent, item)
		local card = frame(parent, nil, UDim2.new(1, 0, 0, 58), C.Card, 14)
		local place = frame(card, UDim2.fromOffset(10, 9), UDim2.fromOffset(40, 40), C.Inset, 20)
		local number = title(place, "", 18, C.Bone, { Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center })
		local name = title(card, "", 19, C.Bone, { Position = UDim2.fromOffset(64, 0), Size = UDim2.new(0.6, -64, 1, 0), TextTruncate = Enum.TextTruncate.AtEnd })
		local value = title(card, "", 19, C.Amber, { Position = UDim2.fromScale(0.6, 0), Size = UDim2.new(0.4, -20, 1, 0), TextXAlignment = Enum.TextXAlignment.Right })
		return card, function(latest)
			number.Text = tostring(latest.place)
			name.Text = latest.you and latest.name .. " (you)" or latest.name
			value.Text = short(latest.value)
			local tint = PLACE[latest.place]
			place.BackgroundColor3 = tint or C.Inset
			number.TextColor3 = tint and C.Ink or C.Muted
			card.BackgroundColor3 = latest.you and C.CardHigh or C.Card
		end
	end
	for name, holder in bodies do
		local scroll = scroller(holder, nil, UDim2.new(1, 0, 1, -70), 8)
		notes[name] = emptyNote(holder, "podium", "Rankings are loading", "They update once a minute.")
		local mine = frame(holder, UDim2.new(0, 2, 1, -60), UDim2.new(1, -16, 0, 58))
		syncs[name] = { top = keyed(scroll, row), you = keyed(mine, row) }
	end
	select("Fossils")
	return function(state)
		local data = (state.leaderboards or {})[current()] or {}
		syncs[current()].top(data.top)
		syncs[current()].you(data.you and { data.you } or {})
		notes[current()].Visible = #(data.top or {}) == 0
	end, select
end

--------------------------------------------------------------- Achievements ----
function Pages.Achievements(ui, body)
	local head = frame(body, nil, UDim2.new(1, -14, 0, 58), C.Card, 16)
	local count = title(head, "", 20, C.Bone, { Position = UDim2.fromOffset(20, 0), Size = UDim2.new(0.34, 0, 1, 0) })
	local total = bar(head, UDim2.new(0.36, 0, 0.5, -7), UDim2.new(0.64, -20, 0, 14), C.Amber)
	local scroll = scroller(body, UDim2.fromOffset(0, 70), UDim2.new(1, 0, 1, -70), 10)
	local sync = keyed(scroll, function(parent, item)
		local card = frame(parent, nil, UDim2.new(1, 0, 0, 100), C.Card, 16)
		well(card, item.hidden and "lock" or item.icon or "medal", 76, item.hidden and C.Faint or C.Amber)
		local heading = title(card, "", 20, C.Bone, { Position = UDim2.fromOffset(104, 10), Size = UDim2.new(1, -300, 0, 24) })
		local text = label(card, "", 16, C.Muted, { Position = UDim2.fromOffset(104, 35), Size = UDim2.new(1, -300, 0, 22), TextTruncate = Enum.TextTruncate.AtEnd })
		local progress, track = bar(card, UDim2.fromOffset(104, 70), UDim2.new(1, -420, 0, 12), C.Amber)
		local amount = label(card, "", 16, C.Bone, { Position = UDim2.new(1, -304, 0, 64), Size = UDim2.fromOffset(120, 24), FontFace = STRONG })
		local claim = button(card, { name = "Claim", text = "Claim", sub = "", position = UDim2.new(1, -14, 0.5, 0), anchor = Vector2.new(1, 0.5), size = UDim2.fromOffset(156, 68), onClick = function()
			ui:_act("ClaimAchievement", { id = item.id })
		end })
		return card, function(latest)
			item = latest
			heading.Text = item.hidden and "Hidden achievement" or item.name .. (item.tier and "  " .. item.tier or "")
			text.Text = item.hidden and "Keep playing to find out." or item.text
			track.Visible, amount.Visible = not item.hidden, not item.hidden
			progress((item.have or 0) / math.max(1, item.need or 1))
			amount.Text = short(item.have) .. " / " .. short(item.need)
			claim.Object.Visible = not item.hidden
			local ready = (item.have or 0) >= (item.need or math.huge) and not item.claimed
			claim.Set(item.claimed and "Done" or ready and "Claim" or "Reward", item.reward or "", ready and "amber" or "stone")
		end
	end)
	return function(state)
		local items = state.achievements or {}
		local done = 0
		for _, item in items do
			done += item.claimed and 1 or 0
		end
		count.Text = done .. " of " .. #items .. " done"
		total(done / math.max(1, #items))
		sync(items)
	end
end

------------------------------------------------------------------- Settings ----
function Pages.Settings(ui, body)
	local scroll = scroller(body, nil, nil, 10)
	local draws = {}
	local order = 0
	local function row(name, text)
		order += 1
		local card = frame(scroll, nil, UDim2.new(1, 0, 0, 72), C.Card, 16)
		card.LayoutOrder = order
		title(card, name, 19, C.Bone, { Position = UDim2.fromOffset(20, 12), Size = UDim2.new(0.5, -20, 0, 24) })
		label(card, text, 16, C.Muted, { Position = UDim2.fromOffset(20, 37), Size = UDim2.new(0.55, -20, 0, 22), TextTruncate = Enum.TextTruncate.AtEnd })
		return card
	end
	local function change(key, value)
		ui:_act("ChangeSetting", { key = key, value = value })
	end
	local function slider(key, name, text)
		local card = row(name, text)
		local hit = new("TextButton", { Name = key, Text = "", AutoButtonColor = false, BackgroundTransparency = 1, Position = UDim2.fromScale(0.58, 0), Size = UDim2.new(0.42, -90, 1, 0) }, card)
		local track = frame(hit, UDim2.new(0, 0, 0.5, -6), UDim2.new(1, 0, 0, 12), C.Inset, 6)
		local fill = frame(track, nil, UDim2.fromScale(0, 1), C.Amber, 6)
		local knob = new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(30, 30), BackgroundColor3 = C.Bone }, track)
		round(knob)
		local number = title(card, "", 19, C.Bone, { Position = UDim2.new(1, -78, 0, 0), Size = UDim2.new(0, 60, 1, 0), TextXAlignment = Enum.TextXAlignment.Right })
		local value, dragging = 0, false
		local function show()
			fill.Size = UDim2.fromScale(value, 1)
			knob.Position = UDim2.fromScale(value, 0.5)
			number.Text = math.floor(value * 100 + 0.5) .. "%"
		end
		local function follow(press)
			value = math.clamp((press.Position.X - track.AbsolutePosition.X) / math.max(1, track.AbsoluteSize.X), 0, 1)
			show()
		end
		hit.InputBegan:Connect(function(press)
			if press.UserInputType == Enum.UserInputType.MouseButton1 or press.UserInputType == Enum.UserInputType.Touch then
				dragging = press
				scroll.ScrollingEnabled = false
				follow(press)
			end
		end)
		local userInput = game:GetService("UserInputService")
		ui:_keep(userInput.InputChanged:Connect(function(press)
			if dragging and (press == dragging or press.UserInputType == Enum.UserInputType.MouseMovement) then
				follow(press)
			end
		end))
		ui:_keep(userInput.InputEnded:Connect(function(press)
			if dragging and (press == dragging or press.UserInputType == Enum.UserInputType.MouseButton1) then
				dragging = false
				scroll.ScrollingEnabled = true
				change(key, math.floor(value * 100 + 0.5) / 100)
			end
		end))
		draws[key] = function(latest)
			if not dragging then
				value = tonumber(latest) or 0
				show()
			end
		end
	end
	local function toggle(key, name, text)
		local card = row(name, text)
		local hit = new("TextButton", { Name = key, Text = "", AutoButtonColor = false, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -18, 0.5, 0), Size = UDim2.fromOffset(78, 42), BackgroundColor3 = C.Stone }, card)
		round(hit)
		local knob = frame(hit, UDim2.fromOffset(5, 5), UDim2.fromOffset(32, 32), C.Bone)
		round(knob)
		local on = false
		hit.Activated:Connect(function()
			change(key, not on)
		end)
		draws[key] = function(latest)
			on = latest == true
			tween(knob, 0.12, { Position = UDim2.fromOffset(on and 41 or 5, 5) })
			hit.BackgroundColor3 = on and C.Leaf or C.Stone
		end
	end
	slider("music", "Music", "Background music volume")
	slider("sound", "Sound effects", "Clicks, crits and hatching")
	toggle("notifications", "Notifications", "Sales, trades and restocks")
	toggle("auctionAlerts", "Rare auction alerts", "Tell me when a Mythic or better goes live")
	toggle("privateProfile", "Private profile", "Hide my stats and collection")
	toggle("reducedMotion", "Reduced motion", "Less bouncing and floating")
	toggle("lowGraphics", "Performance mode", "Fewer effects on slower devices")
	local help = row("How to play", "See the short tour again")
	button(help, { name = "Help", text = "Show me", textSize = 17, color = "moss", position = UDim2.new(1, -18, 0.5, 0), anchor = Vector2.new(1, 0.5), size = UDim2.fromOffset(132, 48), onClick = function()
		ui:Tutorial()
	end })
	return function(state)
		for key, draw in draws do
			draw((state.settings or {})[key])
		end
	end
end

--------------------------------------------------------------------------------
-- THE WINDOW: sidebar, header, popups
--------------------------------------------------------------------------------
local TAB_HEIGHT = 52

function UI.new(options)
	options = options or {}
	local self = setmetatable({
		State = {},
		Page = nil,
		_handler = options.OnAction,
		_pages = {},
		_connections = {},
		_toasts = {},
	}, UI)

	local screen = new("ScreenGui", {
		Name = "IdleDinosaurUI",
		ResetOnSpawn = false,
		ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		DisplayOrder = 10,
	}, nil)
	self.Screen = screen
	frame(screen, nil, nil, C.Night)

	local canvas = frame(screen)
	canvas.Name = "Canvas"
	local scale = new("UIScale", {}, canvas)
	self._canvas = canvas

	local side = frame(canvas, nil, nil, C.Panel, 22)
	side.Name = "Sidebar"
	stroke(side, C.Line, 2)
	local nav = scroller(side, nil, nil, 5)
	nav.Name = "Tabs"
	nav.ScrollBarThickness = 4
	nav.UIPadding.PaddingRight = UDim.new(0, 10)
	self._nav = nav

	local main = frame(canvas, nil, nil, C.Panel, 22)
	main.Name = "Main"
	stroke(main, C.Line, 2)
	local header = frame(main, UDim2.fromOffset(14, 10), UDim2.new(1, -28, 0, 58))
	header.Name = "Header"
	local pages = frame(main, UDim2.fromOffset(14, 78), UDim2.new(1, -28, 1, -92))
	pages.Name = "Pages"
	self._pageHolder = pages

	-- header, left: where you are and your level
	local where = frame(header, nil, UDim2.fromOffset(330, 58))
	local badge = frame(where, UDim2.fromOffset(0, 5), UDim2.fromOffset(48, 48), C.Amber, 14)
	local badgeIcon
	local heading = title(where, "", 25, C.Bone, { Position = UDim2.fromOffset(62, 3), Size = UDim2.new(1, -62, 0, 30) })
	local level = label(where, "", 16, C.Muted, { Position = UDim2.fromOffset(62, 32), Size = UDim2.fromOffset(84, 22), FontFace = STRONG })
	local xp = bar(where, UDim2.fromOffset(138, 39), UDim2.fromOffset(120, 8), C.Leaf)

	-- header, right: alerts, profile, wallet
	local right = frame(header)
	list(right, "x", 8, Enum.HorizontalAlignment.Right, Enum.VerticalAlignment.Center)
	local wallet = {}
	for index, coin in { { "fossils", "fossil", C.Amber }, { "silver", "fossil", C.Silver }, { "cash", "cash", C.Leaf } } do
		local pill = frame(right, nil, UDim2.fromOffset(136, 46), C.Inset, 14)
		pill.Name = coin[1]
		pill.LayoutOrder = index
		icon(pill, coin[2], 26, coin[3], UDim2.new(0, 22, 0.5, 0))
		wallet[coin[1]] = title(pill, "", 18, coin[3], { Position = UDim2.fromOffset(42, 0), Size = UDim2.new(1, -48, 1, 0) })
	end
	local bell = button(right, { name = "Alerts", icon = "bell", iconSize = 26, color = "moss", size = UDim2.fromOffset(50, 50), order = 4, onClick = function()
		self:ShowAlerts()
	end })
	local unread = frame(bell.Object, UDim2.new(1, -16, 0, -6), UDim2.fromOffset(24, 24), C.Ember, 12)
	unread.ZIndex = 3
	local unreadText = label(unread, "", 14, C.Bone, { Size = UDim2.fromScale(1, 1), FontFace = STRONG, TextXAlignment = Enum.TextXAlignment.Center })
	button(right, { name = "Profile", icon = "person", iconSize = 26, color = "moss", size = UDim2.fromOffset(50, 50), order = 5, onClick = function()
		self:_act("OpenProfile", { player = Players.LocalPlayer and Players.LocalPlayer.UserId })
	end })

	-- sidebar tabs
	local tabs = {}
	for index, tab in TABS do
		local entry
		local made = button(nav, {
			name = tab.id, text = tab.id, textSize = 17, icon = tab.icon, iconSize = 24, color = "moss", order = index,
			size = UDim2.new(1, 0, 0, TAB_HEIGHT), onClick = function()
				self:Open(tab.id)
			end,
		})
		local need = label(made.Face, "", 14, C.Faint, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -9, 0, 0), Size = UDim2.new(0, 44, 1, 0), FontFace = STRONG, TextXAlignment = Enum.TextXAlignment.Right })
		entry = { button = made, need = need, icon = tab.icon, locked = false }
		tabs[tab.id] = entry
	end
	self._tabs = tabs

	function self._drawShell(state)
		for _, tab in TABS do
			local entry = tabs[tab.id]
			local needLevel = (state.locks or {})[tab.id]
			local locked = needLevel ~= nil and (state.level or 1) < needLevel
			if locked ~= entry.locked then
				entry.locked = locked
				entry.button.Icon:Destroy()
				entry.button.Icon = icon(entry.button.Face, locked and "lock" or tab.icon, 24, C.Bone, UDim2.new(0, 13, 0.5, 0), Vector2.new(0, 0.5))
				entry.compactLaid, entry.tint = nil, nil
			end
			local on = self.Page == tab.id
			entry.button.Set(nil, nil, on and "amber" or "moss")
			entry.button.Text.TextColor3 = on and C.Ink or locked and C.Faint or C.Bone
			local tint = on and C.Ink or locked and C.Faint or C.Bone
			if entry.tint ~= tint then
				entry.tint = tint
				recolor(entry.button.Icon, tint)
			end
			entry.need.Text = locked and not self._compact and "Lv " .. needLevel or ""
			if entry.compactLaid ~= self._compact then
				entry.compactLaid = self._compact
				entry.button.Text.Visible = not self._compact
				entry.button.Icon.AnchorPoint = Vector2.new(self._compact and 0.5 or 0, 0.5)
				entry.button.Icon.Position = self._compact and UDim2.fromScale(0.5, 0.5) or UDim2.new(0, 13, 0.5, 0)
			end
		end
		for key, text in wallet do
			text.Text = key == "cash" and money(state.cash) or short(state[key])
		end
		level.Text = "Level " .. short(state.level or 1)
		xp((state.xp or 0) / math.max(1, state.xpNeeded or 1))
		local count = 0
		for _, alert in state.alerts or {} do
			count += alert.read and 0 or 1
		end
		unread.Visible = count > 0
		unreadText.Text = count > 9 and "9+" or tostring(count)
	end

	function self._showHeading(id)
		heading.Text = id
		if badgeIcon then
			badgeIcon:Destroy()
		end
		for _, tab in TABS do
			if tab.id == id then
				badgeIcon = icon(badge, tab.icon, 30, C.Ink)
			end
		end
	end

	-- fit any screen
	local function fit()
		local size = screen.AbsoluteSize
		if size.X < 1 or size.Y < 1 then
			return
		end
		local compact = size.X / size.Y < 1.25
		self._compact = compact
		local factor = compact and math.min(size.X / 720, size.Y / DESIGN_HEIGHT) or math.min(size.X / DESIGN_WIDTH, size.Y / DESIGN_HEIGHT)
		factor = math.clamp(factor, 0.35, 2)
		scale.Scale = factor
		local w, h = size.X / factor, size.Y / factor
		canvas.Size = UDim2.fromOffset(w, h)
		local sideWidth = compact and 76 or 222
		-- Roblox puts its own menu buttons in the top left corner; leave room for them.
		local inset = GuiService.TopbarInset
		local reserve = math.max(48, inset.Height / factor)
		side.Position, side.Size = UDim2.fromOffset(10, 10), UDim2.fromOffset(sideWidth, h - 20)
		nav.Position, nav.Size = UDim2.fromOffset(7, reserve), UDim2.new(1, -11, 1, -(reserve + 8))
		main.Position, main.Size = UDim2.fromOffset(sideWidth + 20, 10), UDim2.fromOffset(w - sideWidth - 30, h - 20)
		local shift = math.max(0, inset.Min.X / factor - (sideWidth + 34))
		where.Position = UDim2.fromOffset(math.min(shift, 60), 0)
		where.Visible = not compact
		if self.Page then
			self._drawShell(self.State)
			self:_draw()
		end
	end
	self:_keep(screen:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit))
	self:_keep(GuiService:GetPropertyChangedSignal("TopbarInset"):Connect(fit))

	screen.Parent = options.Parent or Players.LocalPlayer:WaitForChild("PlayerGui")
	fit()
	self:Open(options.Page or "Enclosure")

	-- countdowns: redraw the open page once a second
	local passed = 0
	self:_keep(RunService.Heartbeat:Connect(function(step)
		passed += step
		if passed >= 1 then
			passed = 0
			self:_draw()
		end
	end))
	return self
end

function UI:_keep(connection)
	table.insert(self._connections, connection)
	return connection
end

function UI:_act(name, data)
	if self._handler then
		task.spawn(self._handler, name, data or {})
	end
end

function UI:_draw()
	local page = self._pages[self.Page]
	if page and page.refresh then
		page.refresh(self.State)
	end
end

-- Merge new values in and redraw what is on screen. Send only what changed.
function UI:SetState(changes)
	for key, value in changes do
		self.State[key] = value
	end
	self._drawShell(self.State)
	self:_draw()
	self:_syncTrade()
end

-- ui:Open("Auction House", "Listings")
function UI:Open(id, section)
	local need = (self.State.locks or {})[id]
	if need and (self.State.level or 1) < need then
		self:Notify(id .. " is locked", "Reach level " .. need .. " to open it.", "info")
		return false
	end
	if not Pages[id] then
		return false
	end
	for name, page in self._pages do
		page.holder.Visible = name == id
	end
	self.Page = id
	local page = self._pages[id]
	if not page then
		page = { holder = frame(self._pageHolder) }
		page.holder.Name = id
		self._pages[id] = page
		page.refresh, page.select = Pages[id](self, page.holder)
	end
	if section and page.select then
		page.select(section)
	end
	-- bring its tab into view when something else opened the page
	for index, tab in TABS do
		if tab.id == id then
			local scale = self._canvas.UIScale.Scale
			local top, bottom = (index - 1) * (TAB_HEIGHT + 5) * scale, (index * (TAB_HEIGHT + 5) + 8) * scale
			local y, high = self._nav.CanvasPosition.Y, self._nav.AbsoluteSize.Y
			if top < y then
				self._nav.CanvasPosition = Vector2.new(0, top)
			elseif high > 0 and bottom > y + high then
				self._nav.CanvasPosition = Vector2.new(0, bottom - high)
			end
		end
	end
	self._showHeading(id)
	self._drawShell(self.State)
	self:_draw()
	return true
end

-- Floating number over the dinosaur, once the server has confirmed the reward.
-- kind: "normal", "silver", "crit", "super", "auto"
function UI:Reward(amount, kind)
	if self._pop and self.Page == "Enclosure" then
		self._pop(amount, kind)
	end
end

-- kind: "good", "bad", "info"
function UI:Notify(heading, text, kind)
	local look = ({ good = { C.Leaf, "check" }, bad = { C.Ember, "cross" } })[kind] or { C.Sky, "bell" }
	local toast = frame(self._canvas, UDim2.new(1, 20, 0, 88), UDim2.fromOffset(350, 70), C.CardHigh, 16)
	toast.AnchorPoint = Vector2.new(1, 0)
	toast.ZIndex = 50
	toast.Name = "Toast"
	stroke(toast, look[1], 2)
	local disc = frame(toast, UDim2.fromOffset(12, 13), UDim2.fromOffset(44, 44), look[1], 22)
	icon(disc, look[2], 24, C.Night)
	title(toast, heading, 18, C.Bone, { Position = UDim2.fromOffset(68, 9), Size = UDim2.new(1, -80, 0, 24), TextTruncate = Enum.TextTruncate.AtEnd })
	label(toast, text or "", 16, C.Muted, { Position = UDim2.fromOffset(68, 34), Size = UDim2.new(1, -80, 0, 22), TextTruncate = Enum.TextTruncate.AtEnd })
	table.insert(self._toasts, 1, toast)
	while #self._toasts > 3 do
		table.remove(self._toasts):Destroy()
	end
	local function place()
		for index, item in self._toasts do
			tween(item, 0.25, { Position = UDim2.new(1, -24, 0, 88 + (index - 1) * 80) })
		end
	end
	place()
	task.delay(3.5, function()
		local index = table.find(self._toasts, toast)
		if index then
			table.remove(self._toasts, index)
			place()
		end
		toast:Destroy()
	end)
end

-- Base for every popup. Returns body, close.
function UI:Modal(options)
	if self._closeModal then
		self._closeModal()
	end
	local shade = new("TextButton", { Name = "Modal", Text = "", AutoButtonColor = false, Size = UDim2.fromScale(1, 1), BackgroundColor3 = C.Night, BackgroundTransparency = 0.3, ZIndex = 30 }, self._canvas)
	local width, height = options.width or 520, options.height or 320
	local box = new("TextButton", { Name = "Box", Text = "", AutoButtonColor = false, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(1, -32, 0, height), BackgroundColor3 = C.Panel }, shade)
	new("UISizeConstraint", { MaxSize = Vector2.new(width, math.huge) }, box)
	corner(box, 24)
	stroke(box, options.tint or C.Amber, 3)
	local disc = frame(box, UDim2.fromOffset(18, 16), UDim2.fromOffset(46, 46), options.tint or C.Amber, 14)
	icon(disc, options.icon or "footprint", 28, C.Ink)
	title(box, options.title or "", 24, C.Bone, { Position = UDim2.fromOffset(78, 16), Size = UDim2.new(1, -146, 0, 46), TextTruncate = Enum.TextTruncate.AtEnd })
	local function close()
		if self._closeModal == close then
			self._closeModal = nil
		end
		shade:Destroy()
	end
	self._closeModal = close
	if not options.mustAnswer then
		button(box, { name = "Close", icon = "cross", iconSize = 22, color = "ember", position = UDim2.new(1, -16, 0, 16), anchor = Vector2.new(1, 0), size = UDim2.fromOffset(46, 48), onClick = function()
			close()
			if options.onClose then
				options.onClose()
			end
		end })
	end
	local body = frame(box, UDim2.fromOffset(22, 76), UDim2.new(1, -44, 1, -94))
	local pop = new("UIScale", { Scale = 0.94 }, box)
	tween(pop, 0.18, { Scale = 1 }, Enum.EasingStyle.Back)
	return body, close
end

-- { title, text, yes, no, color, onYes, onNo }
function UI:Confirm(options)
	local body, close = self:Modal({ title = options.title, icon = options.icon or "footprint", width = 500, height = 260, tint = options.color == "iris" and C.Iris or nil })
	label(body, options.text or "", 18, C.Muted, { Size = UDim2.new(1, 0, 1, -70), TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top })
	button(body, { name = "No", text = options.no or "Not now", color = "moss", position = UDim2.new(0, 0, 1, -58), size = UDim2.new(0.5, -6, 0, 58), onClick = function()
		close()
		if options.onNo then
			options.onNo()
		end
	end })
	button(body, { name = "Yes", text = options.yes or "Yes", color = options.color or "leaf", position = UDim2.new(0.5, 6, 1, -58), size = UDim2.new(0.5, -6, 0, 58), onClick = function()
		close()
		if options.onYes then
			options.onYes()
		end
	end })
end

-- { seconds, capped, rows = { { icon, name, amount, detail } } }
function UI:OfflineRewards(data)
	local open = true
	local rows = data.rows or {}
	local body, close = self:Modal({ title = "Welcome back!", icon = "moon", width = 540, height = 452, mustAnswer = true })
	label(body, "You were away for " .. clock(data.seconds) .. (data.capped and " (the most that counts)" or "") .. ". Your dinosaurs worked at 20% speed.", 18, C.Muted, { Size = UDim2.new(1, 0, 0, 48), TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top })
	local holder = scroller(body, UDim2.fromOffset(0, 102), UDim2.new(1, 0, 1, -176), 8)
	local fold
	fold = button(body, { name = "Breakdown", text = "Hide breakdown", textSize = 17, color = "moss", position = UDim2.fromOffset(0, 52), size = UDim2.new(1, 0, 0, 44), onClick = function()
		open = not open
		holder.Visible = open
		fold.Set(open and "Hide breakdown" or "Show breakdown")
	end })
	for index, entry in rows do
		local card = frame(holder, nil, UDim2.new(1, 0, 0, 58), C.Card, 14)
		card.LayoutOrder = index
		local tint = entry.color and C[entry.color] or C.Amber
		icon(card, entry.icon or "fossil", 30, tint, UDim2.new(0, 32, 0.5, 0))
		title(card, entry.name, 18, C.Bone, { Position = UDim2.fromOffset(62, 7), Size = UDim2.new(0.6, -62, 0, 24) })
		label(card, entry.detail or "", 15, C.Muted, { Position = UDim2.fromOffset(62, 30), Size = UDim2.new(0.6, -62, 0, 20) })
		title(card, "+" .. short(entry.amount), 21, tint, { Position = UDim2.fromScale(0.6, 0), Size = UDim2.new(0.4, -16, 1, 0), TextXAlignment = Enum.TextXAlignment.Right })
	end
	button(body, { name = "ClaimOffline", text = "Collect", textSize = 24, color = "leaf", position = UDim2.new(0, 0, 1, -62), size = UDim2.new(1, 0, 0, 62), onClick = function()
		close()
		self:_act("ClaimOffline")
	end })
end

-- { name, species, rarity, text, isNew }
function UI:HatchResult(item)
	local tint = rarityOf(item)
	local body, close = self:Modal({ title = item.isNew and "New dinosaur!" or "It hatched!", icon = "egg", width = 480, height = 470, tint = tint })
	local glow = frame(body, UDim2.new(0.5, -112, 0, 0), UDim2.fromOffset(224, 224), tint, 112)
	glow.BackgroundTransparency = 0.82
	local art = frame(body, UDim2.new(0.5, -105, 0, 6), UDim2.fromOffset(210, 210))
	dinosaur(art, item.species)
	title(body, item.name, 28, C.Bone, { Position = UDim2.fromOffset(0, 228), Size = UDim2.new(1, 0, 0, 34), TextXAlignment = Enum.TextXAlignment.Center })
	label(body, item.rarity .. "  ·  " .. (item.text or ""), 18, tint, { Position = UDim2.fromOffset(0, 262), FontFace = STRONG, TextXAlignment = Enum.TextXAlignment.Center })
	button(body, { name = "Keep", text = "Keep", color = "moss", position = UDim2.new(0, 0, 1, -60), size = UDim2.new(0.5, -6, 0, 60), onClick = close })
	button(body, { name = "EquipNow", text = "Equip now", color = "leaf", position = UDim2.new(0.5, 6, 1, -60), size = UDim2.new(0.5, -6, 0, 60), onClick = function()
		close()
		self:_act("Equip", { kind = "dinosaurs", id = item.id })
	end })
end

function UI:ShowAlerts()
	local alerts = self.State.alerts or {}
	local body, close = self:Modal({ title = "Alerts", icon = "bell", width = 560, height = 480 })
	if #alerts == 0 then
		emptyNote(body, "bell", "All caught up", "Sales, bids and unlocks show up here.")
		return
	end
	local holder = scroller(body, nil, nil, 8)
	for index, alert in alerts do
		local row = new("TextButton", { Name = "Alert", Text = "", AutoButtonColor = false, Size = UDim2.new(1, 0, 0, 72), BackgroundColor3 = alert.read and C.Card or C.CardHigh, LayoutOrder = index }, holder)
		corner(row, 14)
		icon(row, alert.icon or "bell", 30, alert.read and C.Faint or C.Amber, UDim2.new(0, 34, 0.5, 0))
		title(row, alert.title, 18, C.Bone, { Position = UDim2.fromOffset(66, 11), Size = UDim2.new(1, -80, 0, 24), TextTruncate = Enum.TextTruncate.AtEnd })
		label(row, alert.text or "", 16, C.Muted, { Position = UDim2.fromOffset(66, 36), Size = UDim2.new(1, -80, 0, 22), TextTruncate = Enum.TextTruncate.AtEnd })
		row.Activated:Connect(function()
			close()
			if alert.page then
				self:Open(alert.page, alert.section)
			end
		end)
	end
	self:_act("ReadAlerts")
end

function UI:BuyListing(item)
	local body, close = self:Modal({ title = item.name, icon = "bag", width = 520, height = 350 })
	picture(body, { species = item.species, icon = item.icon, rarity = item.rarity }, 104)
	label(body, "Sold by " .. (item.seller or "?"), 17, C.Muted, { Position = UDim2.fromOffset(122, 4), Size = UDim2.new(1, -122, 0, 24) })
	title(body, money(item.price) .. " each", 22, C.Bone, { Position = UDim2.fromOffset(122, 30), Size = UDim2.new(1, -122, 0, 28) })
	label(body, short(item.quantity) .. " in stock", 17, C.Muted, { Position = UDim2.fromOffset(122, 62), Size = UDim2.new(1, -122, 0, 24) })
	local buy
	local function total(count)
		if buy then
			local cost = count * item.price
			buy.Set("Buy " .. count, money(cost), (self.State.cash or 0) >= cost and "leaf" or "stone")
		end
	end
	local amount = stepper(body, UDim2.new(0, 0, 1, -70), function()
		return item.quantity
	end, total)
	buy = button(body, { name = "BuyListing", text = "Buy 1", sub = money(item.price), color = "leaf", position = UDim2.new(0, 212, 1, -82), size = UDim2.new(1, -212, 0, 74), onClick = function()
		close()
		self:_act("BuyListing", { id = item.id, amount = amount(), price = item.price })
	end })
	total(1)
end

-- Changes query.category, rarity, minPrice and maxPrice, then calls onApply.
function UI:ListingFilters(query, onApply)
	local body, close = self:Modal({ title = "Filter listings", icon = "search", width = 660, height = 470 })
	local picked = { category = query.category, rarity = query.rarity }
	local function choices(key, y, caption, names, columns)
		label(body, caption, 16, C.Muted, { Position = UDim2.fromOffset(0, y), Size = UDim2.new(1, 0, 0, 22) })
		local made = {}
		for index, name in names do
			local column, line = (index - 1) % columns, (index - 1) // columns
			made[name] = button(body, {
				name = key .. name, text = name, textSize = 16, color = picked[key] == name and "amber" or "moss",
				position = UDim2.new(column / columns, 0, 0, y + 26 + line * 50), size = UDim2.new(1 / columns, -6, 0, 44),
				onClick = function()
					picked[key] = name
					for other, item in made do
						item.Set(nil, nil, other == name and "amber" or "moss")
					end
				end,
			})
		end
	end
	choices("category", 0, "Kind of item", { "All", "Dinosaurs", "Enclosures", "Potions", "Eggs", "Materials" }, 6)
	choices("rarity", 78, "Rarity", { "All", table.unpack(RARITY_ORDER) }, 5)
	label(body, "Price for one", 16, C.Muted, { Position = UDim2.fromOffset(0, 208), Size = UDim2.new(1, 0, 0, 22) })
	local least = input(body, "Lowest", UDim2.fromOffset(0, 234), UDim2.new(0.5, -6, 0, 44))
	local most = input(body, "Highest", UDim2.new(0.5, 0, 0, 234), UDim2.new(0.5, -6, 0, 44))
	least.Text, most.Text = tostring(query.minPrice or ""), tostring(query.maxPrice or "")
	local function apply(category, rarity, low, high)
		query.category, query.rarity, query.minPrice, query.maxPrice = category, rarity, low, high
		close()
		onApply()
	end
	button(body, { name = "ClearFilters", text = "Clear", color = "moss", position = UDim2.new(0, 0, 1, -58), size = UDim2.new(0.35, -6, 0, 58), onClick = function()
		apply("All", "All", nil, nil)
	end })
	button(body, { name = "ApplyFilters", text = "Show results", color = "leaf", position = UDim2.new(0.35, 6, 1, -58), size = UDim2.new(0.65, -12, 0, 58), onClick = function()
		apply(picked.category, picked.rarity, tonumber(least.Text), tonumber(most.Text))
	end })
end

-- kind: "auction" or "listing"
function UI:SellForm(kind)
	local auction = kind == "auction"
	local body, close = self:Modal({ title = auction and "Start an auction" or "Sell an item", icon = "gavel", width = 720, height = 530 })
	local pool = {}
	for category, items in self.State.inventory or {} do
		for _, item in items do
			local rare = (table.find(RARITY_ORDER, item.rarity) or 0) >= 6
			local allowed = not item.equipped and not item.untradable
			if allowed and (not auction or rare and (category == "dinosaurs" or category == "enclosures")) then
				table.insert(pool, { item = item, category = category })
			end
		end
	end
	table.sort(pool, function(a, b)
		return a.item.name < b.item.name
	end)
	if #pool == 0 then
		emptyNote(body, "gavel", "Nothing to sell", auction and "Auctions take Mythic and rarer dinosaurs and enclosures." or "Equipped items cannot be listed.")
		return
	end
	local holder = scroller(body, nil, UDim2.new(0.5, -10, 1, 0))
	grid(holder, 98, 98, 10)
	local side = frame(body, UDim2.new(0.5, 6, 0, 0), UDim2.new(0.5, -6, 1, 0))
	local chosen = pool[1]
	local name = title(side, "", 22, C.Bone, { Size = UDim2.new(1, 0, 0, 28), TextTruncate = Enum.TextTruncate.AtEnd })
	local function field(y, caption, hint)
		label(side, caption, 16, C.Muted, { Position = UDim2.fromOffset(0, y), Size = UDim2.new(1, 0, 0, 22) })
		return input(side, hint, UDim2.fromOffset(0, y + 24), UDim2.new(1, 0, 0, 44))
	end
	local price = field(38, auction and "Starting bid" or "Price for one", "500000")
	local step, seconds, amount = nil, 60, nil
	if auction then
		step = field(114, "Smallest raise", "10000")
		label(side, "How long", 16, C.Muted, { Position = UDim2.fromOffset(0, 190), Size = UDim2.new(1, 0, 0, 22) })
		local times = frame(side, UDim2.fromOffset(0, 214), UDim2.new(1, 0, 0, 46))
		list(times, "x", 6)
		local picks = {}
		for index, choice in { 60, 180, 300 } do
			picks[choice] = button(times, { name = "Time" .. choice, text = choice // 60 .. " min", textSize = 17, color = choice == 60 and "amber" or "moss", size = UDim2.new(1 / 3, -4, 0, 46), order = index, onClick = function()
				seconds = choice
				for value, pick in picks do
					pick.Set(nil, nil, value == choice and "amber" or "moss")
				end
			end })
		end
	else
		label(side, "How many", 16, C.Muted, { Position = UDim2.fromOffset(0, 114), Size = UDim2.new(1, 0, 0, 22) })
		amount = stepper(side, UDim2.fromOffset(0, 138), function()
			return chosen.item.count or 1
		end)
	end
	label(side, auction and "Auctions cannot be cancelled. Tax is 20% when it sells." or "Cancel any time. Tax is 10% when it sells.", 16, C.Muted, { Position = UDim2.new(0, 0, 1, -112), Size = UDim2.new(1, 0, 0, 44), TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top })
	local tiles = {}
	local function pick(entry)
		chosen = entry
		name.Text = entry.item.name
		for other, edge in tiles do
			edge.Color = other == entry and C.Amber or C.Card
		end
	end
	for index, entry in pool do
		local tile = new("TextButton", { Name = entry.item.name, Text = "", AutoButtonColor = false, BackgroundColor3 = C.Card, LayoutOrder = index }, holder)
		corner(tile, 14)
		tiles[entry] = stroke(tile, C.Card, 3)
		picture(tile, entry.item, 82, UDim2.fromOffset(8, 8))
		tile.Activated:Connect(function()
			pick(entry)
		end)
	end
	pick(chosen)
	button(side, { name = "Publish", text = auction and "Start auction" or "List it", color = "leaf", position = UDim2.new(0, 0, 1, -60), size = UDim2.new(1, 0, 0, 60), onClick = function()
		local value = tonumber(price.Text)
		local raise = step and tonumber(step.Text)
		if not value or value <= 0 or (auction and (not raise or raise <= 0)) then
			self:Notify("Check the price", "Type a number above zero.", "bad")
			return
		end
		close()
		if auction then
			self:Confirm({
				title = "Start this auction?",
				text = string.format("%s, starting at %s, for %d min. You cannot cancel it once it starts.", chosen.item.name, money(value), seconds // 60),
				yes = "Start auction",
				onYes = function()
					self:_act("CreateAuction", { kind = chosen.category, id = chosen.item.id, startBid = value, increment = raise, seconds = seconds })
				end,
			})
		else
			self:_act("CreateListing", { kind = chosen.category, id = chosen.item.id, price = value, amount = amount() })
		end
	end })
end

-- Opens while state.trading.active exists and closes when it is gone.
-- active = { id, name, mine = { items }, theirs = { items }, ready, theirReady }
function UI:_syncTrade()
	local active = (self.State.trading or {}).active
	if not active then
		if self._trade then
			self._trade.close()
			self._trade = nil
		end
		return
	end
	if not self._trade or self._trade.id ~= active.id or not self._trade.body:IsDescendantOf(self.Screen) then
		local body, close = self:Modal({ title = "Trading with " .. active.name, icon = "trade", width = 820, height = 520, mustAnswer = true })
		local window = { id = active.id, close = close, body = body }
		local function half(x, caption, mine)
			local card = frame(body, UDim2.new(x, x > 0 and 6 or 0, 0, 0), UDim2.new(0.5, -6, 1, mine and -186 or -72), C.Card, 16)
			title(card, caption, 18, C.Bone, { Position = UDim2.fromOffset(14, 8), Size = UDim2.new(0.6, -14, 0, 26) })
			local state = label(card, "", 16, C.Leaf, { Position = UDim2.fromScale(0.6, 0), Size = UDim2.new(0.4, -14, 0, 42), FontFace = STRONG, TextXAlignment = Enum.TextXAlignment.Right })
			local holder = scroller(card, UDim2.fromOffset(12, 42), UDim2.new(1, -20, 1, -50))
			grid(holder, 82, 82, 8)
			return state, holder
		end
		local function tile(action)
			return function(parent, item)
				local object = new("TextButton", { Name = item.name, Text = "", AutoButtonColor = false, BackgroundTransparency = 1 }, parent)
				picture(object, item, 82)
				local count = chip(object, "", C.Bone)
				count.Size = UDim2.fromOffset(0, 22)
				count.TextSize = 14
				count.Position = UDim2.new(0, 4, 1, -26)
				if action then
					object.Activated:Connect(function()
						self:_act(action, { trade = active.id, id = item.id })
					end)
				end
				return object, function(latest)
					count.Text = "x" .. short(latest.count or 1)
				end
			end
		end
		local mineState, mineHolder = half(0, "You give", true)
		local theirState, theirHolder = half(0.5, active.name .. " gives", false)
		window.mineState, window.theirState = mineState, theirState
		window.mine = keyed(mineHolder, tile("TradeRemoveItem"))
		window.theirs = keyed(theirHolder, tile())
		local bag = scroller(body, UDim2.new(0, 0, 1, -178), UDim2.new(0.5, -6, 0, 106))
		grid(bag, 82, 82, 8)
		window.bag = keyed(bag, tile("TradeAddItem"))
		button(body, { name = "CancelTrade", text = "Cancel trade", color = "ember", position = UDim2.new(0, 0, 1, -58), size = UDim2.new(0.5, -6, 0, 58), onClick = function()
			self:_act("CancelTrade", { trade = active.id })
		end })
		window.confirm = button(body, { name = "ConfirmTrade", text = "Confirm", color = "leaf", position = UDim2.new(0.5, 6, 1, -58), size = UDim2.new(0.5, -6, 0, 58), onClick = function()
			self:_act("ConfirmTrade", { trade = active.id })
		end })
		self._trade = window
	end
	local window = self._trade
	window.mine(active.mine)
	window.theirs(active.theirs)
	window.bag(active.bag)
	window.mineState.Text = active.ready and "Confirmed" or ""
	window.theirState.Text = active.theirReady and "Confirmed" or "Choosing"
	window.theirState.TextColor3 = active.theirReady and C.Leaf or C.Muted
	window.confirm.Set(active.ready and "Waiting for " .. active.name or "Confirm", nil, active.ready and "stone" or "leaf")
end

-- { name, level, species, private, stats = { { name, value } }, badges = { { icon, name } } }
function UI:ShowProfile(profile)
	local body = self:Modal({ title = profile.name, icon = "person", width = 680, height = 450 })
	if profile.private then
		emptyNote(body, "lock", "This profile is private", "The player turned sharing off.")
		return
	end
	local art = frame(body, nil, UDim2.new(0, 230, 1, 0), C.Inset, 18)
	local inner = frame(art, UDim2.new(0.5, -100, 0, 22), UDim2.fromOffset(200, 200))
	dinosaur(inner, profile.species)
	title(art, "Level " .. short(profile.level), 22, C.Bone, { Position = UDim2.new(0, 0, 1, -58), TextXAlignment = Enum.TextXAlignment.Center })
	local holder = scroller(body, UDim2.fromOffset(246, 0), UDim2.new(1, -246, 1, -64), 8)
	for index, stat in profile.stats or {} do
		local row = frame(holder, nil, UDim2.new(1, 0, 0, 46), C.Card, 12)
		row.LayoutOrder = index
		label(row, stat[1], 17, C.Muted, { Position = UDim2.fromOffset(16, 0), Size = UDim2.new(0.6, -16, 1, 0) })
		title(row, type(stat[2]) == "number" and short(stat[2]) or stat[2], 19, C.Bone, { Position = UDim2.fromScale(0.6, 0), Size = UDim2.new(0.4, -16, 1, 0), TextXAlignment = Enum.TextXAlignment.Right })
	end
	local badges = frame(body, UDim2.new(0, 248, 1, -54), UDim2.new(1, -248, 0, 54))
	list(badges, "x", 8)
	for index, item in profile.badges or {} do
		local spot = frame(badges, nil, UDim2.fromOffset(54, 54), C.Card, 14)
		spot.LayoutOrder = index
		icon(spot, item[1], 30, C.Amber)
	end
end

-- Four short cards, skippable. onDone runs at the end or on skip.
function UI:Tutorial(onDone)
	local steps = {
		{ "claw", "Tap your dinosaur", "Every tap digs up fossils. Tap quickly to build a combo for bigger rewards." },
		{ "market", "Sell when it's high", "Fossil prices change every minute. Sell in Economy when the number is green." },
		{ "upgrades", "Get stronger", "Spend cash in Upgrades to dig more with every tap." },
		{ "egg", "Grow your collection", "Buy eggs in the Shop and hatch new dinosaurs. Each kind you own helps." },
	}
	local function show(index)
		local step = steps[index]
		if not step then
			if onDone then
				onDone()
			end
			return
		end
		local body, close = self:Modal({ title = step[2], icon = step[1], width = 480, height = 260, mustAnswer = true })
		label(body, step[3], 19, C.Muted, { Size = UDim2.new(1, 0, 0, 80), TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top })
		button(body, { name = "Skip", text = "Skip", color = "moss", position = UDim2.new(0, 0, 1, -58), size = UDim2.new(0.35, -6, 0, 58), onClick = function()
			close()
			if onDone then
				onDone()
			end
		end })
		button(body, { name = "Next", text = index == #steps and "Start digging" or "Next", color = "leaf", position = UDim2.new(0.35, 6, 1, -58), size = UDim2.new(0.65, -6, 0, 58), onClick = function()
			close()
			show(index + 1)
		end })
	end
	show(1)
end

-- Ascension: a comet falls on the dinosaur. Play it after the server says yes.
function UI:Comet(onImpact)
	self:Open("Enclosure")
	local layer = frame(self._canvas)
	layer.ZIndex = 40
	local comet = frame(layer, UDim2.new(1, 80, 0, -260), UDim2.fromOffset(120, 120))
	for step = 12, 0, -1 do
		local size = 110 - step * 7
		local piece = frame(comet, UDim2.fromOffset(step * 16 + (110 - size) / 2, -step * 13 + (110 - size) / 2), UDim2.fromOffset(size, size), step == 0 and hex("FFF3D6") or C.Amber:Lerp(C.Ember, step / 12))
		piece.BackgroundTransparency = step / 14
		round(piece)
	end
	tween(comet, 0.9, { Position = UDim2.new(0.58, -60, 0.5, -60) }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	task.delay(0.9, function()
		comet:Destroy()
		local flash = frame(layer, nil, nil, hex("FFF3D6"))
		tween(flash, 0.9, { BackgroundTransparency = 1 })
		if onImpact then
			onImpact()
		end
		task.delay(1, function()
			layer:Destroy()
		end)
	end)
end

function UI:Destroy()
	for _, connection in self._connections do
		connection:Disconnect()
	end
	self.Screen:Destroy()
end

--------------------------------------------------------------------------------
-- DEMO: made-up data so the whole UI can be tried before the server exists.
-- Nothing below belongs in the finished game.
--------------------------------------------------------------------------------
function UI.DemoState()
	local now = workspace:GetServerTimeNow()
	local function dino(id, name, species, rarity, count, text, equipped)
		return { id = id, name = name, species = species, rarity = rarity, count = count, text = text, equipped = equipped }
	end
	local function upgrade(id, name, iconName, text, level, before, after, cost)
		return { id = id, name = name, icon = iconName, text = text, level = level, now = before, next = after, costs = { ["1"] = cost, ["10"] = cost * 25, ["100"] = cost * 9e6, Max = cost * 3 } }
	end
	local function ranks(top, step)
		local names = { "FernHunter", "RexRider22", "BoneKing", "Amberly", "DigDugDan", "TriTop", "SaurusSam" }
		local rows = {}
		for place, name in names do
			rows[place] = { id = name, place = place, name = name, value = top / step ^ (place - 1) }
		end
		return { top = rows, you = { id = "you", place = 148, name = "You", value = top / step ^ 11, you = true } }
	end
	return {
		level = 14, xp = 620, xpNeeded = 1000,
		cash = 2486300, fossils = 84210, silver = 1324,
		perClick = 742.3, perSecond = 1180, critChance = 12.5, critMultiplier = 2.4,
		locks = { ["Auction House"] = 12, Leaderboards = 16 },
		equipped = { name = "Basic Dinosaur", species = "basic", rarity = "Common", bonus = "+6% click power" },
		combo = { count = 37, multiplier = 1.85, timeLeft = 0.7 },
		quickSlots = { { id = 1, name = "Luck Potion", count = 2, endsAt = now + 252 }, { id = 2 } },
		upgrades = {
			upgrade("click", "Click Power", "claw", "More fossils from every tap.", 24, "742", "781", 186000),
			upgrade("auto", "Autoclicker Speed", "bolt", "Digs for you, even on other tabs.", 11, "1.6 / s", "1.7 / s", 240000),
			upgrade("luck", "Silver Fossil Luck", "sparkle", "Better chance of a bonus Silver Fossil.", 8, "3.4%", "3.6%", 420000),
			upgrade("crit", "Crit Chance", "target", "Hit for extra more often.", 9, "12.5%", "13%", 910000),
			upgrade("multi", "Crit Multiplier", "burst", "Crits hit harder.", 6, "x2.4", "x2.5", 3650000),
		},
		evolution = {
			points = 18, count = 3, cost = 4000000, reward = 5,
			upgrades = {
				{ id = "e1", name = "Deep Digging", icon = "claw", text = "Double all fossils from taps.", level = 1, max = 5, cost = 12 },
				{ id = "e2", name = "Sharp Trader", icon = "market", text = "+15% when you sell fossils.", level = 2, max = 10, cost = 16 },
				{ id = "e3", name = "Second Wind", icon = "clock", text = "Combos last half a second longer.", level = 0, max = 4, cost = 25 },
			},
		},
		ascension = {
			have = 18, need = 100,
			perks = {
				{ id = "p1", name = "Comet Heart", icon = "comet", text = "All fossil production is tripled." },
				{ id = "p2", name = "Ancient Luck", icon = "sparkle", text = "Egg odds for Epic and better go up." },
				{ id = "p3", name = "Tireless", icon = "moon", text = "Dinosaurs dig longer while you are offline." },
			},
		},
		generators = {
			cells = 7,
			list = {
				{ id = "g1", name = "Cell Nursery", owned = 3, ready = 2, seconds = 7200, nextAt = now + 2410, cost = 500000 },
				{ id = "g2", name = "Amber Extractor", owned = 1, ready = 0, seconds = 4500, nextAt = now + 3300, cost = 2200000 },
				{ id = "g3", name = "Gene Reactor", owned = 0, ready = 0, seconds = 1800, cost = 18000000 },
			},
		},
		dna = {
			cost = 5,
			slots = {
				{ id = 1, name = "Iron Claws", rarity = "Epic", text = "+18% click power", selected = true },
				{ id = 2, name = "Keen Eye", rarity = "Rare", text = "+4% crit chance" },
				{ id = 3 },
				{ id = 4, locked = true, unlock = "Slot 4" },
				{ id = 5, locked = true, unlock = "Slot 5" },
			},
			odds = { { rarity = "Common", chance = 55 }, { rarity = "Rare", chance = 28 }, { rarity = "Epic", chance = 12 }, { rarity = "Legendary", chance = 4 }, { rarity = "Mythic", chance = 1 } },
		},
		shop = {
			refreshAt = now + 194,
			items = {
				{ id = "s1", name = "Basic Egg", icon = "egg", rarity = "Common", text = "Common to Rare", price = 25000, stock = 8 },
				{ id = "s2", name = "Rare Egg", icon = "egg", rarity = "Rare", text = "Rare to Legendary", price = 480000, stock = 3 },
				{ id = "s3", name = "Enclosure Crate", icon = "crate", rarity = "Uncommon", text = "A new home with bonuses", price = 120000, stock = 6 },
				{ id = "s4", name = "Premium Crate", icon = "crate", rarity = "Legendary", text = "Epic or better", price = 40, currency = "EP", stock = 2 },
				{ id = "s5", name = "Luck Potion", icon = "potion", rarity = "Epic", text = "Silver luck for 5 min", price = 90000, stock = 4 },
				{ id = "s6", name = "Power Potion", icon = "potion", rarity = "Rare", text = "Click power for 5 min", price = 90000, stock = 0 },
			},
			special = {},
		},
		market = {
			refreshAt = now + 41,
			fossils = { price = 1.24, change = 8.3, history = { 0.92, 0.97, 1.05, 1.01, 0.94, 0.88, 0.9, 1.02, 1.1, 1.18, 1.09, 1.03, 1.07, 1.15, 1.145, 1.24 } },
			silver = { price = 10.6, change = -4.1, history = { 11.8, 11.2, 10.9, 11.4, 12.1, 12.6, 12.2, 11.7, 11.9, 11.3, 10.8, 10.2, 10.7, 11.2, 11.05, 10.6 } },
		},
		inventory = {
			dinosaurs = {
				dino("d1", "Basic Dinosaur", "basic", "Common", 4, "Equipped: +6% click power\nOwned: +1% click power", true),
				dino("d2", "Ember Raptor", "raptor", "Rare", 2, "Equipped: +14% autoclicker speed\nOwned: +3% autoclicker speed"),
				dino("d3", "Frost Trike", "trike", "Epic", 1, "Equipped: +22% crit multiplier\nOwned: +4% crit multiplier"),
				dino("d4", "Plum Stego", "stego", "Epic", 3, "Equipped: +20% silver luck\nOwned: +4% silver luck"),
				dino("d5", "Tide Spino", "spino", "Legendary", 1, "Equipped: +35% fossils\nOwned: +6% fossils"),
				dino("d6", "Scarlet Rex", "rex", "Mythic", 1, "Equipped: +60% click power\nOwned: +9% click power"),
				dino("d7", "Fossil Rex", "fossilrex", "Extinct", 1, "Equipped: +120% fossils\nOwned: +15% fossils"),
			},
			enclosures = {
				{ id = "h1", name = "Fern Garden", icon = "footprint", rarity = "Uncommon", count = 1, text = "+5% fossils\n+3% click power", equipped = true },
				{ id = "h2", name = "Amber Cave", icon = "fossil", rarity = "Legendary", count = 1, text = "+18% fossils\n+10% sell price" },
			},
			potions = { { id = "q1", name = "Luck Potion", icon = "potion", rarity = "Epic", count = 2, text = "Silver Fossil Luck +50% for 5 minutes.\nThe timer stops while you are offline." } },
			eggs = { { id = "x1", name = "Basic Egg", icon = "egg", rarity = "Common", count = 3, text = "Hatches a Common to Rare dinosaur." }, { id = "x2", name = "Rare Egg", icon = "egg", rarity = "Rare", count = 1, text = "Hatches a Rare to Legendary dinosaur." } },
			materials = { { id = "m1", name = "Dino Cell", icon = "dna", rarity = "Uncommon", count = 7, text = "Used in the mutation machine." } },
		},
		trading = {
			players = { { id = 1, name = "FernHunter", level = 22, dinosaurs = 31 }, { id = 2, name = "Amberly", level = 17, dinosaurs = 19, sent = true }, { id = 3, name = "TriTop", level = 15, dinosaurs = 12 } },
			requests = { { id = "r1", name = "BoneKing", expiresAt = now + 24 } },
			history = { { id = "t1", name = "Amberly", text = "You gave Ember Raptor, you got Frost Trike", when = "Yesterday" } },
		},
		auction = {
			page = 1, pages = 4, slotText = "1 of 1 auction slots used  ·  1 of 3 listing slots used",
			auctions = {
				{ id = "a1", name = "Scarlet Rex", species = "rex", rarity = "Mythic", seller = "RexRider22", bid = 1200000, increment = 50000, bids = 6, endsAt = now + 138 },
				{ id = "a2", name = "Fossil Rex", species = "fossilrex", rarity = "Extinct", seller = "BoneKing", bid = 9800000, increment = 250000, bids = 11, endsAt = now + 22 },
				{ id = "a3", name = "Comet Crater", icon = "comet", rarity = "Ancient", seller = "DigDugDan", bid = 2100000, increment = 100000, bids = 2, endsAt = now + 251, leading = true },
			},
			listings = {
				{ id = "l1", name = "Luck Potion", icon = "potion", rarity = "Epic", seller = "Amberly", price = 72000, quantity = 12 },
				{ id = "l2", name = "Rare Egg", icon = "egg", rarity = "Rare", seller = "TriTop", price = 395000, quantity = 3 },
				{ id = "l3", name = "Ember Raptor", species = "raptor", rarity = "Rare", seller = "SaurusSam", price = 640000, quantity = 1 },
			},
			mine = { { id = "y1", name = "Dino Cell", icon = "dna", rarity = "Uncommon", price = 150000, quantity = 4 } },
		},
		leaderboards = {
			Fossils = ranks(8.4e12, 1.7), Money = ranks(3.1e15, 2.2), Collection = ranks(940, 1.2),
			Evolutions = ranks(412, 1.3), Ascensions = ranks(38, 1.3), ["Per second"] = ranks(6.6e9, 1.9),
		},
		achievements = {
			{ id = "c1", name = "Digger", tier = "III", icon = "claw", text = "Tap your dinosaur 10,000 times.", have = 10000, need = 10000, reward = "Rare Egg" },
			{ id = "c2", name = "Silver Lining", tier = "II", icon = "fossil", text = "Find 5,000 Silver Fossils.", have = 3180, need = 5000, reward = "Luck Potion" },
			{ id = "c3", name = "First Steps", tier = "I", icon = "egg", text = "Hatch your first egg.", have = 1, need = 1, reward = "$10K", claimed = true },
			{ id = "c4", hidden = true },
		},
		settings = { music = 0.6, sound = 0.8, notifications = true, auctionAlerts = true, privateProfile = false, reducedMotion = false, lowGraphics = false },
		alerts = {
			{ id = 1, icon = "gavel", title = "Your Dino Cells sold", text = "TriTop bought 2 for $300K", page = "Auction House", section = "My sales" },
			{ id = 2, icon = "evolve", title = "Auction House unlocked", text = "Buy and sell with every server.", page = "Auction House" },
			{ id = 3, icon = "medal", title = "Achievement ready", text = "Digger III is finished. Claim your egg.", page = "Achievements", read = true },
		},
	}
end

function UI.Demo(options)
	local ui
	local function act(name, data)
		local state = ui.State
		if name == "Click" then
			local roll = math.random()
			local kind, gain = "normal", state.perClick
			if roll < 0.02 then
				kind, gain = "super", gain * 10
			elseif roll < 0.14 then
				kind, gain = "crit", gain * state.critMultiplier
			end
			ui:Reward(gain, kind)
			local silver = math.random() < 0.06 and 1 or 0
			if silver > 0 then
				ui:Reward(silver, "silver")
			end
			local count = state.combo.count + 1
			ui:SetState({ fossils = state.fossils + gain, silver = state.silver + silver, combo = { count = count, multiplier = 1 + count / 40, timeLeft = 1 } })
		elseif name == "Sell" or name == "SellAll" then
			local earned = 0
			for _, kind in data.kind and { data.kind } or { "fossils", "silver" } do
				local amount = math.min(data.amount or math.huge, math.floor(state[kind]))
				earned += amount * state.market[kind].price
				ui:SetState({ [kind] = state[kind] - amount })
			end
			ui:SetState({ cash = state.cash + earned })
			ui:Notify("Sold", "You got " .. money(earned) .. ".", "good")
		elseif name == "BuyUpgrade" then
			for _, item in state.upgrades do
				local cost = item.costs[data.amount]
				if item.id == data.id then
					if state.cash >= cost then
						item.level += tonumber(data.amount) or 3
						ui:SetState({ cash = state.cash - cost })
						ui:Notify(item.name .. " upgraded", "Now level " .. item.level .. ".", "good")
					else
						ui:Notify("Not enough cash", "You need " .. money(cost - state.cash) .. " more.", "bad")
					end
				end
			end
		elseif name == "Equip" and data.kind == "dinosaurs" then
			for _, item in state.inventory.dinosaurs do
				item.equipped = item.id == data.id
				if item.equipped then
					ui:SetState({ equipped = { name = item.name, species = item.species, rarity = item.rarity, bonus = (item.text:match("Equipped: ([^\n]+)")) } })
				end
			end
		elseif name == "HatchEgg" then
			ui:HatchResult({ id = "d5", name = "Tide Spino", species = "spino", rarity = "Legendary", text = "+35% fossils", isNew = true })
		elseif name == "ChangeSetting" then
			local settings = table.clone(state.settings)
			settings[data.key] = data.value
			ui:SetState({ settings = settings })
		elseif name == "ReadAlerts" then
			for _, alert in state.alerts do
				alert.read = true
			end
			ui:SetState({})
		elseif name == "OpenProfile" then
			ui:ShowProfile({ name = "Your profile", level = state.level, species = state.equipped.species, stats = { { "Fossils found", 48200000 }, { "Money earned", 96400000 }, { "Dinosaurs", 13 }, { "Evolutions", 3 }, { "Best combo", 212 } }, badges = { { "claw", "Digger" }, { "egg", "Hatcher" }, { "fossil", "Silver Lining" } } })
		elseif name == "AcceptTrade" then
			local trading = table.clone(state.trading)
			trading.active = { id = "demo", name = "BoneKing", mine = { state.inventory.dinosaurs[2] }, theirs = { state.inventory.dinosaurs[5], state.inventory.potions[1] }, bag = { state.inventory.dinosaurs[3], state.inventory.dinosaurs[4], state.inventory.eggs[1] }, theirReady = true }
			trading.requests = {}
			ui:SetState({ trading = trading })
		elseif name == "ConfirmTrade" or name == "CancelTrade" then
			local trading = table.clone(state.trading)
			trading.active = nil
			ui:SetState({ trading = trading })
			ui:Notify(name == "ConfirmTrade" and "Trade complete" or "Trade cancelled", nil, name == "ConfirmTrade" and "good" or "info")
		elseif name ~= "ClaimOffline" then
			ui:Notify("Demo", name .. " goes to your server.", "info")
		end
	end
	ui = UI.new({ OnAction = act, Parent = options and options.Parent })
	ui:SetState(UI.DemoState())
	if not (options and options.Quiet) then
		ui:OfflineRewards({ seconds = 22380, rows = {
			{ icon = "fossil", name = "Normal Fossils", amount = 374426, detail = "Autoclicker" },
			{ icon = "fossil", name = "Silver Fossils", amount = 935, detail = "Autoclicker", color = "Silver" },
			{ icon = "dna", name = "Dino Cells", amount = 2, detail = "Cell Nursery x3", color = "Leaf" },
		} })
	end
	return ui
end

return UI
