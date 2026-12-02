--!nonstrict
-- Notificaciones simples (toast) apiladas en la parte superior central.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Theme = require(script.Parent.Theme)

local Toast = {}

local DURATION = 3
local PALETTES = {
	Success = Theme.Palette.Green,
	Error = Theme.Palette.Red,
	Info = Theme.Palette.Blue,
}

local container

-- color (opcional) sustituye el color del tipo, p.ej. el color de rareza
function Toast.show(text: string, kind: string?, color: Color3?)
	local palette = PALETTES[kind or "Info"] or PALETTES.Info
	if color then
		palette = { color:Lerp(Color3.new(1, 1, 1), 0.3), color:Lerp(Color3.new(0, 0, 0), 0.25) }
	end
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromOffset(400, 44)
	label.BackgroundColor3 = Color3.new(1, 1, 1)
	label.TextColor3 = Color3.new(1, 1, 1)
	label.Font = Theme.FONT
	label.TextSize = 20
	label.TextWrapped = true
	label.Text = text
	label:SetAttribute("Styled", true)
	Theme.corner(label)
	Theme.gradient(label, palette[1], palette[2])
	Theme.stroke(label, 3, Theme.STROKE_DARK, true)
	local textStroke = Theme.stroke(label, 2.5)
	label.Parent = container

	-- Entrada con rebote
	local scale = Instance.new("UIScale")
	scale.Scale = 0.6
	scale.Parent = label
	TweenService:Create(scale, TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()

	task.delay(DURATION, function()
		local info = TweenInfo.new(0.4)
		TweenService:Create(label, info, { BackgroundTransparency = 1, TextTransparency = 1 }):Play()
		TweenService:Create(textStroke, info, { Transparency = 1 }):Play()
		for _, d in label:GetChildren() do
			if d:IsA("UIStroke") then
				TweenService:Create(d, info, { Transparency = 1 }):Play()
			end
		end
		task.wait(0.45)
		label:Destroy()
	end)
end

function Toast.init(gui: ScreenGui)
	container = Instance.new("Frame")
	container.Name = "Toasts"
	container.AnchorPoint = Vector2.new(0.5, 0)
	container.Position = UDim2.new(0.5, 0, 0, 100) -- bajo las píldoras de Monedas/Fuerza
	container.Size = UDim2.fromOffset(400, 300)
	container:SetAttribute("Styled", true)
	container.BackgroundTransparency = 1
	container.Parent = gui
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 8)
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = container

	Remotes.getEvent("Notify").OnClientEvent:Connect(function(payload)
		if type(payload) == "table" and type(payload.Text) == "string" then
			Toast.show(payload.Text, payload.Kind)
		end
	end)
end

return Toast
