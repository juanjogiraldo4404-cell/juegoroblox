--!nonstrict
-- Utilidades compartidas por los paneles nuevos (Tienda, Recompensas): ventana con título y cierre,
-- pestañas, botones y filas con el mismo estilo que el resto de la UI.

local Workspace = game:GetService("Workspace")
local TweenService = game:GetService("TweenService")

local Theme = require(script.Parent.Theme)

local PanelKit = {}

PanelKit.GREEN = Color3.fromRGB(50, 175, 80)
PanelKit.GRAY = Color3.fromRGB(95, 98, 112)
PanelKit.GOLD = Color3.fromRGB(245, 170, 30)
PanelKit.TEXT_DIM = Color3.fromRGB(200, 203, 220)

-- Botón de color plano (el degradado, trazo y animación los aplica Theme.autoStyle del HUD)
function PanelKit.makeButton(parent: Instance, text: string, color: Color3, size: UDim2, position: UDim2?): TextButton
	local button = Instance.new("TextButton")
	button.Size = size
	if position then
		button.Position = position
	end
	button.BackgroundColor3 = color
	button.TextColor3 = Color3.new(1, 1, 1)
	button.Font = Theme.FONT
	button.TextSize = 18
	button.Text = text
	button.AutoButtonColor = false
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
	label.Font = Theme.FONT
	label.TextSize = textSize or 16
	label.Text = text
	label.Parent = parent
	return label
end

-- Activa/desactiva un botón (se ve gris y no responde)
function PanelKit.setEnabled(button: TextButton, enabled: boolean, color: Color3?)
	button.Active = enabled
	button.AutoButtonColor = false
	button.BackgroundColor3 = if enabled then (color or PanelKit.GREEN) else PanelKit.GRAY
end

-- Convierte un Frame en una ventana estilo simulador: fondo con degradado, borde oscuro, barra de título
-- de color, botón X rojo redondo, UIScale que se adapta a la pantalla (móvil) y animación de apertura
-- (escala desde 0.8 + fade). Al abrirse cierra las demás ventanas del kit del mismo padre.
-- Los paneles siguen abriéndose con `frame.Visible = true`.
function PanelKit.decorate(frame: Frame, title: string, titleColor: { Color3 }?)
	local width, height = frame.Size.X.Offset, frame.Size.Y.Offset
	frame:SetAttribute("KitPanel", true)
	frame.BackgroundColor3 = Color3.new(1, 1, 1)
	Theme.gradient(frame, Theme.PanelTop, Theme.PanelBottom)
	Theme.corner(frame, UDim.new(0, 18))
	Theme.stroke(frame, 4, Theme.STROKE_DARK, true)

	local bar = Instance.new("Frame")
	bar.Name = "TitleBar"
	bar.Size = UDim2.new(1, 0, 0, 44)
	bar.BackgroundColor3 = Color3.new(1, 1, 1)
	bar.BorderSizePixel = 0
	bar.ZIndex = 2
	Theme.corner(bar, UDim.new(0, 18))
	local colors = titleColor or Theme.Palette.Blue
	Theme.gradient(bar, colors[1], colors[2])
	bar.Parent = frame

	local label = Theme.label(bar, title, UDim2.new(1, -64, 1, 0), UDim2.fromOffset(16, 0), 28)
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.ZIndex = 3
	label.Name = "Title"

	local close = Instance.new("TextButton")
	close.Name = "Close"
	close.AnchorPoint = Vector2.new(1, 0.5)
	close.Size = UDim2.fromOffset(36, 36)
	close.Position = UDim2.new(1, -8, 0.5, 0)
	close.BackgroundColor3 = Color3.new(1, 1, 1)
	close.Text = "X"
	close.Font = Theme.FONT
	close.TextSize = 22
	close.TextColor3 = Color3.new(1, 1, 1)
	close.AutoButtonColor = false
	close.ZIndex = 3
	close:SetAttribute("Styled", true)
	Theme.corner(close, UDim.new(0.5, 0))
	Theme.gradient(close, Theme.Palette.Red[1], Theme.Palette.Red[2])
	Theme.stroke(close, 3, Theme.STROKE_DARK, true)
	Theme.stroke(close, 2)
	close.Parent = bar
	Theme.interactive(close)
	close.Activated:Connect(function()
		frame.Visible = false
	end)

	-- Escala adaptable + animación de apertura (un solo UIScale: ajuste x animación)
	local scale = Instance.new("UIScale")
	scale.Name = "PanelScale"
	scale.Parent = frame
	local fit = Theme.fitScale(width, height)
	scale.Scale = fit
	local function refit()
		fit = Theme.fitScale(width, height)
		if frame.Visible then
			scale.Scale = fit
		end
	end
	local camera = Workspace.CurrentCamera
	if camera then
		camera:GetPropertyChangedSignal("ViewportSize"):Connect(refit)
	end

	frame:GetPropertyChangedSignal("Visible"):Connect(function()
		if not frame.Visible then
			return
		end
		if frame.Parent then
			for _, sibling in frame.Parent:GetChildren() do
				if sibling ~= frame and sibling:GetAttribute("KitPanel") and sibling:IsA("GuiObject") then
					sibling.Visible = false
				end
			end
		end
		scale.Scale = fit * 0.8
		frame.BackgroundTransparency = 1
		TweenService:Create(scale, TweenInfo.new(0.22, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = fit }):Play()
		TweenService:Create(frame, TweenInfo.new(0.18), { BackgroundTransparency = 0 }):Play()
	end)
	return frame
end

-- Ventana centrada (oculta) con título y cierre. Devuelve { Frame, Body } (Body = área bajo las pestañas).
function PanelKit.createPanel(gui: ScreenGui, name: string, title: string, width: number, height: number, titleColor: { Color3 }?)
	local frame = Instance.new("Frame")
	frame.Name = name
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.Position = UDim2.fromScale(0.5, 0.5)
	frame.Size = UDim2.fromOffset(width, height)
	frame.Visible = false
	frame.Parent = gui
	PanelKit.decorate(frame, title, titleColor)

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
