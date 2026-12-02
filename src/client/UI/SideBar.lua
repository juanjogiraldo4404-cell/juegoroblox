--!nonstrict
-- Columna de botones cuadrados a la izquierda (estilo simulador): icono emoji grande, etiqueta pequeña debajo,
-- degradado de dos tonos, sombra, hover/click animados y globo rojo "(!)" con número en la esquina.
-- En pantallas bajas (móvil) usa dos columnas y se reduce con UIScale (botones >= ~58 px).

local Workspace = game:GetService("Workspace")

local Theme = require(script.Parent.Theme)

local SideBar = {}

local BUTTON = 66 -- lado del botón en px
local LABEL = 16 -- alto de la etiqueta
local GAP = 8
local CELL_H = BUTTON + GAP + 4

local container, scale, grid
local entries = {}

-- Reordena columnas/escala según la pantalla
local function relayout()
	if not container then
		return
	end
	local view = Theme.viewport()
	local cols = if view.Y < 640 then 2 else 1
	local rows = math.ceil(math.max(#entries, 1) / cols)
	local availableH = view.Y - 70 - 16
	local contentH = rows * CELL_H
	scale.Scale = math.clamp(availableH / contentH, 0.85, 1)
	grid.FillDirectionMaxCells = rows
	container.Size = UDim2.fromOffset(cols * (BUTTON + GAP + 4), contentH)
end

function SideBar.init(gui: ScreenGui)
	container = Instance.new("Frame")
	container.Name = "SideBar"
	container.AnchorPoint = Vector2.new(0, 0)
	container.Position = UDim2.fromOffset(10, 70) -- bajo los iconos del menú de Roblox
	container.BackgroundTransparency = 1
	container:SetAttribute("Styled", true)
	container.Parent = gui

	grid = Instance.new("UIGridLayout")
	grid.CellSize = UDim2.fromOffset(BUTTON + 4, CELL_H - 4)
	grid.CellPadding = UDim2.fromOffset(GAP, 4)
	grid.FillDirection = Enum.FillDirection.Vertical
	grid.SortOrder = Enum.SortOrder.LayoutOrder
	grid.Parent = container

	scale = Instance.new("UIScale")
	scale.Parent = container

	local camera = Workspace.CurrentCamera
	if camera then
		camera:GetPropertyChangedSignal("ViewportSize"):Connect(relayout)
	end
	relayout()
end

-- def = { Name, Icon (emoji), Label, Palette, Order }
-- Devuelve { Button, setBadge(n | boolean | nil), setLocked(boolean), setPalette(palette) }
function SideBar.add(def)
	local cell = Instance.new("Frame")
	cell.Name = def.Name .. "Cell"
	cell.LayoutOrder = def.Order or (#entries + 1)
	cell.BackgroundTransparency = 1
	cell:SetAttribute("Styled", true)
	cell.Parent = container

	local shadow = Instance.new("Frame")
	shadow.Position = UDim2.fromOffset(2, 6)
	shadow.Size = UDim2.fromOffset(BUTTON, BUTTON)
	shadow.BackgroundColor3 = Color3.fromRGB(10, 10, 20)
	shadow.BackgroundTransparency = 0.35
	Theme.corner(shadow)
	shadow.Parent = cell

	local button = Instance.new("TextButton")
	button.Name = def.Name .. "Button"
	button.Position = UDim2.fromOffset(2, 2)
	button.Size = UDim2.fromOffset(BUTTON, BUTTON)
	button.BackgroundColor3 = Color3.new(1, 1, 1)
	button.AutoButtonColor = false
	button.Text = ""
	button:SetAttribute("Styled", true)
	Theme.corner(button)
	local gradient = Theme.gradient(button, def.Palette[1], def.Palette[2])
	Theme.stroke(button, 3, Theme.STROKE_DARK, true)
	button.Parent = cell
	Theme.interactive(button)

	-- Icono grande (emoji)
	local icon = Theme.label(button, def.Icon, UDim2.new(1, 0, 0, 40), UDim2.fromOffset(0, 4), 34)
	icon.TextXAlignment = Enum.TextXAlignment.Center

	-- Etiqueta pequeña dentro del botón, abajo
	local label = Theme.label(button, def.Label, UDim2.new(1, -4, 0, LABEL), UDim2.new(0, 2, 1, -LABEL - 3), 14)
	label.TextScaled = true
	local limit = Instance.new("UITextSizeConstraint")
	limit.MaxTextSize = 15
	limit.MinTextSize = 8
	limit.Parent = label

	-- Globo rojo con número (esquina superior derecha)
	local badge = Instance.new("TextLabel")
	badge.Name = "Badge"
	badge.AnchorPoint = Vector2.new(0.5, 0.5)
	badge.Position = UDim2.new(1, -4, 0, 4)
	badge.Size = UDim2.fromOffset(26, 26)
	badge.BackgroundColor3 = Color3.fromRGB(235, 40, 50)
	badge.Font = Theme.FONT
	badge.TextSize = 16
	badge.TextColor3 = Color3.new(1, 1, 1)
	badge.Text = "!"
	badge.Visible = false
	badge.ZIndex = 5
	badge:SetAttribute("Styled", true)
	Theme.corner(badge, UDim.new(0.5, 0))
	Theme.stroke(badge, 2.5, Color3.new(1, 1, 1), true)
	Theme.stroke(badge, 2)
	badge.Parent = button
	local badgeScale = Instance.new("UIScale")
	badgeScale.Parent = badge

	local api = { Button = button, Cell = cell }
	local palette = def.Palette

	function api.setBadge(value)
		local show = value ~= nil and value ~= false and value ~= 0
		if show and not badge.Visible then
			Theme.pop(badgeScale, 1.4)
		end
		badge.Visible = show
		if show then
			badge.Text = if type(value) == "number" then tostring(math.min(value, 99)) else "!"
		end
	end

	function api.setLocked(locked: boolean)
		local colors = if locked then Theme.Palette.Gray else palette
		gradient.Color = ColorSequence.new(colors[1], colors[2])
		icon.Text = if locked then "🔒" else def.Icon
	end

	table.insert(entries, api)
	relayout()
	return api
end

return SideBar
