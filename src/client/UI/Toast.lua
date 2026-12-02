--!nonstrict
-- Notificaciones simples (toast) apiladas en la parte superior central.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Remotes = require(ReplicatedStorage.Shared.Remotes)

local Toast = {}

local DURATION = 3
local COLORS = {
	Success = Color3.fromRGB(50, 160, 80),
	Error = Color3.fromRGB(190, 55, 55),
	Info = Color3.fromRGB(60, 100, 180),
}

local container

-- color (opcional) sustituye el color del tipo, p.ej. el color de rareza
function Toast.show(text: string, kind: string?, color: Color3?)
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromOffset(380, 40)
	label.BackgroundColor3 = color or COLORS[kind or "Info"] or COLORS.Info
	label.BackgroundTransparency = 0.1
	label.TextColor3 = Color3.new(1, 1, 1)
	label.Font = Enum.Font.GothamBold
	label.TextSize = 18
	label.TextWrapped = true
	label.Text = text
	label.Parent = container
	Instance.new("UICorner").Parent = label

	task.delay(DURATION, function()
		local info = TweenInfo.new(0.4)
		TweenService:Create(label, info, { BackgroundTransparency = 1, TextTransparency = 1 }):Play()
		task.wait(0.45)
		label:Destroy()
	end)
end

function Toast.init(gui: ScreenGui)
	container = Instance.new("Frame")
	container.Name = "Toasts"
	container.AnchorPoint = Vector2.new(0.5, 0)
	container.Position = UDim2.new(0.5, 0, 0, 20)
	container.Size = UDim2.fromOffset(380, 300)
	container.BackgroundTransparency = 1
	container.Parent = gui
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 6)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = container

	Remotes.getEvent("Notify").OnClientEvent:Connect(function(payload)
		if type(payload) == "table" and type(payload.Text) == "string" then
			Toast.show(payload.Text, payload.Kind)
		end
	end)
end

return Toast
