--!nonstrict
-- Utilidades compartidas por los paneles nuevos (Tienda, Recompensas): ventana con título y cierre,
-- pestañas, botones y filas con el mismo estilo que el resto de la UI.

local PanelKit = {}

PanelKit.GREEN = Color3.fromRGB(50, 160, 80)
PanelKit.GRAY = Color3.fromRGB(80, 80, 90)
PanelKit.GOLD = Color3.fromRGB(230, 170, 30)
PanelKit.TEXT_DIM = Color3.fromRGB(190, 190, 200)

function PanelKit.makeButton(parent: Instance, text: string, color: Color3, size: UDim2, position: UDim2?): TextButton
	local button = Instance.new("TextButton")
	button.Size = size
	if position then
		button.Position = position
	end
	button.BackgroundColor3 = color
	button.TextColor3 = Color3.new(1, 1, 1)
	button.Font = Enum.Font.GothamBold
	button.TextSize = 18
	button.Text = text
	button.Parent = parent
	Instance.new("UICorner").Parent = button
	return button
end

function PanelKit.makeLabel(parent: Instance, text: string, size: UDim2, position: UDim2?, color: Color3?, textSize: number?): TextLabel
	local label = Instance.new("TextLabel")
	label.Size = size
	if position then
		label.Position = position
	end
	label.BackgroundTransparency = 1
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextWrapped = true
	label.TextColor3 = color or Color3.new(1, 1, 1)
	label.Font = Enum.Font.GothamBold
	label.TextSize = textSize or 16
	label.Text = text
	label.Parent = parent
	return label
end

-- Activa/desactiva un botón (se ve gris y no responde)
function PanelKit.setEnabled(button: TextButton, enabled: boolean, color: Color3?)
	button.Active = enabled
	button.AutoButtonColor = enabled
	button.BackgroundColor3 = if enabled then (color or PanelKit.GREEN) else PanelKit.GRAY
end

-- Ventana centrada (oculta) con título y botón X. Devuelve { Frame, Body } (Body = área bajo las pestañas).
function PanelKit.createPanel(gui: ScreenGui, name: string, title: string, width: number, height: number)
	local frame = Instance.new("Frame")
	frame.Name = name
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.Position = UDim2.fromScale(0.5, 0.5)
	frame.Size = UDim2.fromOffset(width, height)
	frame.BackgroundColor3 = Color3.fromRGB(25, 25, 30)
	frame.Visible = false
	frame.Parent = gui
	Instance.new("UICorner").Parent = frame

	PanelKit.makeLabel(frame, title, UDim2.new(1, -50, 0, 40), UDim2.fromOffset(12, 4), nil, 26).Font = Enum.Font.GothamBlack

	local close = PanelKit.makeButton(frame, "X", Color3.fromRGB(190, 55, 55), UDim2.fromOffset(32, 32), UDim2.new(1, -40, 0, 8))
	close.Activated:Connect(function()
		frame.Visible = false
	end)

	local body = Instance.new("Frame")
	body.Name = "Body"
	body.Position = UDim2.fromOffset(12, 90)
	body.Size = UDim2.new(1, -24, 1, -102)
	body.BackgroundTransparency = 1
	body.Parent = frame

	return { Frame = frame, Body = body }
end

-- Fila de pestañas. onSelect(nombre) se llama al pulsar. Devuelve { select = function(nombre) }.
function PanelKit.createTabs(panelFrame: Frame, names: { string }, onSelect: (string) -> ())
	local row = Instance.new("Frame")
	row.Position = UDim2.fromOffset(12, 48)
	row.Size = UDim2.new(1, -24, 0, 34)
	row.BackgroundTransparency = 1
	row.Parent = panelFrame

	local buttons = {}
	local function select(name: string)
		for tabName, button in buttons do
			button.BackgroundColor3 = if tabName == name then PanelKit.GOLD else Color3.fromRGB(55, 55, 65)
		end
		onSelect(name)
	end
	for index, name in names do
		local button = PanelKit.makeButton(
			row, name, Color3.fromRGB(55, 55, 65),
			UDim2.new(1 / #names, -4, 1, 0), UDim2.new((index - 1) / #names, 0, 0, 0)
		)
		buttons[name] = button
		button.Activated:Connect(function()
			select(name)
		end)
	end
	return { select = select }
end

-- Lista vertical con scroll dentro de parent
function PanelKit.createList(parent: Instance): ScrollingFrame
	local list = Instance.new("ScrollingFrame")
	list.Size = UDim2.fromScale(1, 1)
	list.BackgroundTransparency = 1
	list.BorderSizePixel = 0
	list.ScrollBarThickness = 6
	list.AutomaticCanvasSize = Enum.AutomaticSize.Y
	list.CanvasSize = UDim2.new()
	list.Parent = parent
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 6)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = list
	return list
end

function PanelKit.clear(container: Instance)
	for _, child in container:GetChildren() do
		if not child:IsA("UIListLayout") then
			child:Destroy()
		end
	end
end

-- Segundos -> "mm:ss" o "h:mm:ss"
function PanelKit.formatTime(seconds: number): string
	seconds = math.max(0, math.ceil(seconds))
	if seconds >= 3600 then
		return string.format("%d:%02d:%02d", seconds // 3600, (seconds % 3600) // 60, seconds % 60)
	end
	return string.format("%02d:%02d", seconds // 60, seconds % 60)
end

return PanelKit
