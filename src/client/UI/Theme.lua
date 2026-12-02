--!nonstrict
-- Kit visual común (estilo simulador popular): fuente FredokaOne, trazos negros gruesos, botones redondeados
-- con degradado, sombra, animación hover/click y utilidades para restilizar la UI antigua automáticamente.

local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Sfx = require(script.Parent.Parent.Sfx)

local Theme = {}

Theme.FONT = Enum.Font.FredokaOne
Theme.CORNER = UDim.new(0.25, 0)
Theme.STROKE_DARK = Color3.fromRGB(20, 20, 30)

-- Pares de colores brillantes (arriba, abajo) para degradados
Theme.Palette = {
	Green = { Color3.fromRGB(110, 235, 90), Color3.fromRGB(30, 170, 60) },
	Red = { Color3.fromRGB(255, 110, 100), Color3.fromRGB(210, 40, 50) },
	Blue = { Color3.fromRGB(90, 200, 255), Color3.fromRGB(40, 110, 230) },
	Gold = { Color3.fromRGB(255, 225, 80), Color3.fromRGB(245, 150, 20) },
	Purple = { Color3.fromRGB(205, 120, 255), Color3.fromRGB(130, 50, 210) },
	Orange = { Color3.fromRGB(255, 180, 70), Color3.fromRGB(235, 100, 30) },
	Teal = { Color3.fromRGB(90, 240, 220), Color3.fromRGB(30, 160, 170) },
	Pink = { Color3.fromRGB(255, 130, 200), Color3.fromRGB(215, 60, 140) },
	Gray = { Color3.fromRGB(150, 155, 170), Color3.fromRGB(85, 90, 105) },
}

Theme.PanelTop = Color3.fromRGB(52, 56, 84)
Theme.PanelBottom = Color3.fromRGB(26, 28, 46)

-- ---------------------------------------------------------------------------
-- Utilidades básicas
-- ---------------------------------------------------------------------------

function Theme.corner(inst: Instance, radius: UDim?): UICorner
	local corner = inst:FindFirstChildOfClass("UICorner") or Instance.new("UICorner")
	corner.CornerRadius = radius or Theme.CORNER
	corner.Parent = inst
	return corner
end

-- Trazo (Contextual = texto en Label/Button; Border = contorno del marco)
function Theme.stroke(inst: Instance, thickness: number?, color: Color3?, border: boolean?): UIStroke
	local stroke = Instance.new("UIStroke")
	stroke.Color = color or Theme.STROKE_DARK
	stroke.Thickness = thickness or 2
	stroke.ApplyStrokeMode = if border then Enum.ApplyStrokeMode.Border else Enum.ApplyStrokeMode.Contextual
	stroke.Parent = inst
	return stroke
end

function Theme.gradient(inst: Instance, top: Color3, bottom: Color3, rotation: number?): UIGradient
	local gradient = Instance.new("UIGradient")
	gradient.Color = ColorSequence.new(top, bottom)
	gradient.Rotation = rotation or 90
	gradient.Parent = inst
	return gradient
end

-- Texto con fuente del tema y trazo negro grueso
function Theme.label(parent: Instance, text: string, size: UDim2, position: UDim2?, textSize: number?, color: Color3?): TextLabel
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = size
	if position then
		label.Position = position
	end
	label.Font = Theme.FONT
	label.TextSize = textSize or 20
	label.TextColor3 = color or Color3.new(1, 1, 1)
	label.Text = text
	label:SetAttribute("Styled", true)
	Theme.stroke(label, 2)
	label.Parent = parent
	return label
end

-- Escala de UI para que algo con tamaño fijo en píxeles quepa en la pantalla (móvil).
function Theme.fitScale(width: number, height: number, marginX: number?, marginY: number?): number
	local camera = Workspace.CurrentCamera
	local view = camera and camera.ViewportSize or Vector2.new(1280, 720)
	local sx = (view.X - (marginX or 40)) / width
	local sy = (view.Y - (marginY or 60)) / height
	return math.clamp(math.min(1, sx, sy), 0.5, 1)
end

function Theme.viewport(): Vector2
	local camera = Workspace.CurrentCamera
	return camera and camera.ViewportSize or Vector2.new(1280, 720)
end

-- ---------------------------------------------------------------------------
-- Interacción: hover 1.08, click 0.92, sonido
-- ---------------------------------------------------------------------------

local TWEEN_FAST = TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local TWEEN_POP = TweenInfo.new(0.18, Enum.EasingStyle.Back, Enum.EasingDirection.Out)

-- Añade/obtiene un UIScale dedicado a la interacción (el botón debe no tener otro UIScale propio)
function Theme.interactive(button: GuiButton, silent: boolean?)
	if button:GetAttribute("Interactive") then
		return
	end
	button:SetAttribute("Interactive", true)
	local scale = button:FindFirstChildOfClass("UIScale") or Instance.new("UIScale")
	scale.Parent = button
	local hovering = false
	button.MouseEnter:Connect(function()
		hovering = true
		TweenService:Create(scale, TWEEN_FAST, { Scale = 1.08 }):Play()
	end)
	button.MouseLeave:Connect(function()
		hovering = false
		TweenService:Create(scale, TWEEN_FAST, { Scale = 1 }):Play()
	end)
	button.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			TweenService:Create(scale, TWEEN_FAST, { Scale = 0.92 }):Play()
		end
	end)
	button.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			TweenService:Create(scale, TWEEN_POP, { Scale = if hovering then 1.08 else 1 }):Play()
		end
	end)
	if not silent then
		button.Activated:Connect(function()
			Sfx.play("Click", 0.5)
		end)
	end
end

-- Botón de texto estilo simulador: esquinas 0.25, degradado de dos tonos, trazo oscuro y sombra.
-- palette = Theme.Palette.X. Devuelve el botón (la sombra es un Frame hermano detrás).
function Theme.button(parent: Instance, text: string, palette, size: UDim2, position: UDim2?, textSize: number?): TextButton
	local button = Instance.new("TextButton")
	button.AutoButtonColor = false
	button.Size = size
	if position then
		button.Position = position
	end
	button.BackgroundColor3 = Color3.new(1, 1, 1)
	button.Font = Theme.FONT
	button.TextSize = textSize or 20
	button.TextColor3 = Color3.new(1, 1, 1)
	button.Text = text
	button:SetAttribute("Styled", true)
	Theme.corner(button)
	Theme.gradient(button, palette[1], palette[2])
	Theme.stroke(button, 3, Theme.STROKE_DARK, true)
	Theme.stroke(button, 2.5)
	button.Parent = parent
	Theme.interactive(button)
	return button
end

-- Sombra dura detrás de un elemento (mismo padre, ZIndex menor). Devuelve el Frame.
function Theme.shadow(target: GuiObject, offset: number?): Frame
	local shadow = Instance.new("Frame")
	shadow.Name = target.Name .. "_Shadow"
	shadow.AnchorPoint = target.AnchorPoint
	shadow.Size = target.Size
	local o = offset or 4
	shadow.Position = target.Position + UDim2.fromOffset(0, o)
	shadow.BackgroundColor3 = Color3.fromRGB(10, 10, 20)
	shadow.BackgroundTransparency = 0.35
	shadow.ZIndex = target.ZIndex - 1
	shadow.Visible = target.Visible
	Theme.corner(shadow)
	shadow.Parent = target.Parent
	return shadow
end

-- Fuerza un efecto "pop" (escala rápida) sobre un UIScale
function Theme.pop(scale: UIScale, amount: number?)
	scale.Scale = amount or 1.18
	TweenService:Create(scale, TWEEN_POP, { Scale = 1 }):Play()
end

-- ---------------------------------------------------------------------------
-- Restilizado automático de la UI antigua (paneles): fuente, trazo, esquinas y degradado en botones.
-- Se omite cualquier objeto con el atributo "Styled".
-- ---------------------------------------------------------------------------

local function styleObject(obj: Instance)
	if obj:GetAttribute("Styled") then
		return
	end
	if obj:IsA("TextButton") then
		obj:SetAttribute("Styled", true)
		obj.Font = Theme.FONT
		obj.AutoButtonColor = false
		local corner = obj:FindFirstChildOfClass("UICorner")
		if corner then
			corner.CornerRadius = UDim.new(0.25, 0)
		end
		if obj.BackgroundTransparency < 1 and obj.Size.Y.Offset >= 24 then
			Theme.gradient(obj, Color3.new(1, 1, 1), Color3.fromRGB(185, 185, 195))
			Theme.stroke(obj, 2, Theme.STROKE_DARK, true)
		end
		Theme.stroke(obj, 2)
		Theme.interactive(obj)
	elseif obj:IsA("TextLabel") then
		obj:SetAttribute("Styled", true)
		obj.Font = Theme.FONT
		obj.TextStrokeTransparency = 1
		Theme.stroke(obj, if obj.TextSize >= 20 then 2.5 else 2)
	elseif obj:IsA("TextBox") then
		obj:SetAttribute("Styled", true)
		obj.Font = Theme.FONT
	end
end

-- Estiliza lo existente y todo lo que se añada después (diferido: el código de cada panel termina de
-- configurar el objeto antes de que se restilice).
function Theme.autoStyle(root: Instance)
	for _, obj in root:GetDescendants() do
		styleObject(obj)
	end
	root.DescendantAdded:Connect(function(obj)
		task.defer(function()
			if obj.Parent then
				styleObject(obj)
			end
		end)
	end)
end

-- Degradado de rareza para un texto: claro -> color de rareza
function Theme.rarityText(label: TextLabel, color: Color3)
	label.TextColor3 = Color3.new(1, 1, 1)
	Theme.gradient(label, color:Lerp(Color3.new(1, 1, 1), 0.55), color, 90)
end

-- Borde brillante del color de rareza en una tarjeta
function Theme.rarityGlow(card: GuiObject, color: Color3)
	Theme.stroke(card, 2.5, color, true)
	local overlay = Instance.new("UIGradient")
	overlay.Color = ColorSequence.new(color:Lerp(Color3.new(1, 1, 1), 0.55), Color3.new(1, 1, 1)) -- multiplica el fondo oscuro de la tarjeta
	overlay.Rotation = 0
	overlay.Parent = card
end

return Theme
