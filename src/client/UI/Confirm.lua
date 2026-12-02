--!nonstrict
-- Diálogo de confirmación modal reutilizable: Confirm.ask(texto, onYes).

local Theme = require(script.Parent.Theme)

local Confirm = {}

local TweenService = game:GetService("TweenService")

local overlay, message, pendingYes, boxScale

local function close()
	overlay.Visible = false
	pendingYes = nil
end

function Confirm.ask(text: string, onYes: () -> ())
	pendingYes = onYes
	message.Text = text
	overlay.Visible = true
	if boxScale then
		local fit = Theme.fitScale(360, 190)
		boxScale.Scale = fit * 0.8
		TweenService:Create(boxScale, TweenInfo.new(0.2, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = fit }):Play()
	end
end

function Confirm.init(gui: ScreenGui)
	overlay = Instance.new("Frame")
	overlay.Name = "Confirm"
	overlay.Size = UDim2.fromScale(1, 1)
	overlay.BackgroundColor3 = Color3.new(0, 0, 0)
	overlay.BackgroundTransparency = 0.5
	overlay.Active = true -- bloquea clics al fondo
	overlay.Visible = false
	overlay.ZIndex = 50
	overlay.Parent = gui

	local box = Instance.new("Frame")
	box.AnchorPoint = Vector2.new(0.5, 0.5)
	box.Position = UDim2.fromScale(0.5, 0.5)
	box.Size = UDim2.fromOffset(360, 190)
	box.BackgroundColor3 = Color3.new(1, 1, 1)
	box.ZIndex = 51
	box.Parent = overlay
	Theme.corner(box, UDim.new(0, 18))
	Theme.gradient(box, Theme.PanelTop, Theme.PanelBottom)
	Theme.stroke(box, 4, Theme.STROKE_DARK, true)
	boxScale = Instance.new("UIScale")
	boxScale.Scale = Theme.fitScale(360, 190)
	boxScale.Parent = box

	message = Instance.new("TextLabel")
	message.Position = UDim2.fromOffset(16, 12)
	message.Size = UDim2.new(1, -32, 0, 110)
	message.BackgroundTransparency = 1
	message.TextColor3 = Color3.new(1, 1, 1)
	message.Font = Theme.FONT
	message.TextSize = 20
	message.TextWrapped = true
	message.ZIndex = 52
	message.Parent = box

	for i, info in { { "Confirmar" }, { "Cancelar" } } do
		local button = Theme.button(box, info[1], if i == 1 then Theme.Palette.Green else Theme.Palette.Red, UDim2.fromOffset(150, 46), nil, 22)
		button.AnchorPoint = Vector2.new(0.5, 1)
		button.Position = UDim2.new(if i == 1 then 0.27 else 0.73, 0, 1, -14)
		button.ZIndex = 52
		button.Activated:Connect(function()
			local callback = if i == 1 then pendingYes else nil
			close()
			if callback then
				callback()
			end
		end)
	end
end

return Confirm
