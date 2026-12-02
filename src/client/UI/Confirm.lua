--!nonstrict
-- Diálogo de confirmación modal reutilizable: Confirm.ask(texto, onYes).

local Confirm = {}

local overlay, message, pendingYes

local function close()
	overlay.Visible = false
	pendingYes = nil
end

function Confirm.ask(text: string, onYes: () -> ())
	pendingYes = onYes
	message.Text = text
	overlay.Visible = true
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
	box.BackgroundColor3 = Color3.fromRGB(30, 30, 38)
	box.ZIndex = 51
	box.Parent = overlay
	Instance.new("UICorner").Parent = box

	message = Instance.new("TextLabel")
	message.Position = UDim2.fromOffset(16, 12)
	message.Size = UDim2.new(1, -32, 0, 110)
	message.BackgroundTransparency = 1
	message.TextColor3 = Color3.new(1, 1, 1)
	message.Font = Enum.Font.GothamBold
	message.TextSize = 18
	message.TextWrapped = true
	message.ZIndex = 52
	message.Parent = box

	for i, info in { { "Confirmar", Color3.fromRGB(50, 160, 80) }, { "Cancelar", Color3.fromRGB(150, 60, 60) } } do
		local button = Instance.new("TextButton")
		button.AnchorPoint = Vector2.new(0.5, 1)
		button.Position = UDim2.new(if i == 1 then 0.27 else 0.73, 0, 1, -14)
		button.Size = UDim2.fromOffset(150, 40)
		button.BackgroundColor3 = info[2]
		button.TextColor3 = Color3.new(1, 1, 1)
		button.Font = Enum.Font.GothamBold
		button.TextSize = 18
		button.Text = info[1]
		button.ZIndex = 52
		button.Parent = box
		Instance.new("UICorner").Parent = button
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
