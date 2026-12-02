--!nonstrict
-- Panel de zonas (botón "Zonas"): teletransporte a zonas descubiertas (se descubren al derrotar al jefe anterior). También actualiza
-- localmente el texto de los ProximityPrompt de las máquinas ("Usar" / "Comprar").

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local NumberFormat = require(ReplicatedStorage.Shared.NumberFormat)
local Remotes = require(ReplicatedStorage.Shared.Remotes)

local ZonePanel = {}

local state = {
	DiscoveredZones = { [Config.DefaultZoneId] = true },
	UnlockedMachines = { [Config.DefaultMachineId] = true },
	CurrentMachine = Config.DefaultMachineId,
}
local panel, list, machineLabel

local function updatePrompts()
	local zones = Workspace:FindFirstChild("Zones")
	if not zones then
		return
	end
	for _, prompt in zones:GetDescendants() do
		if prompt:IsA("ProximityPrompt") then
			local machine = Config.MachineById[prompt:GetAttribute("MachineId")]
			if machine then
				prompt.ObjectText = ("%s (x%s)"):format(machine.Name, NumberFormat.format(machine.Multiplier))
				if state.CurrentMachine == machine.Id then
					prompt.ActionText = "En uso"
				elseif state.UnlockedMachines[machine.Id] then
					prompt.ActionText = "Usar"
				else
					prompt.ActionText = "Comprar (" .. NumberFormat.format(machine.Cost) .. " monedas)"
				end
			end
		end
	end
end

local function rebuildList()
	for _, child in list:GetChildren() do
		if child:IsA("Frame") then
			child:Destroy()
		end
	end

	local current = Config.MachineById[state.CurrentMachine]
	machineLabel.Text = current and ("Máquina: %s (x%s)"):format(current.Name, NumberFormat.format(current.Multiplier)) or ""

	for index, zone in Config.Zones do
		local unlocked = state.DiscoveredZones[zone.Id] == true

		local row = Instance.new("Frame")
		row.LayoutOrder = index
		row.Size = UDim2.new(1, -8, 0, 56)
		row.BackgroundColor3 = Color3.fromRGB(40, 40, 48)
		row.Parent = list
		Instance.new("UICorner").Parent = row

		local stripe = Instance.new("Frame")
		stripe.Size = UDim2.new(0, 8, 1, 0)
		stripe.BackgroundColor3 = zone.Color
		stripe.BorderSizePixel = 0
		stripe.Parent = row
		Instance.new("UICorner").Parent = stripe

		local name = Instance.new("TextLabel")
		name.Position = UDim2.fromOffset(18, 4)
		name.Size = UDim2.new(1, -120, 0, 26)
		name.BackgroundTransparency = 1
		name.TextXAlignment = Enum.TextXAlignment.Left
		name.TextColor3 = Color3.new(1, 1, 1)
		name.Font = Enum.Font.GothamBold
		name.TextSize = 20
		name.Text = zone.Name
		name.Parent = row

		local req = Instance.new("TextLabel")
		req.Position = UDim2.fromOffset(18, 30)
		req.Size = UDim2.new(1, -120, 0, 20)
		req.BackgroundTransparency = 1
		req.TextXAlignment = Enum.TextXAlignment.Left
		req.TextColor3 = Color3.fromRGB(190, 190, 200)
		req.Font = Enum.Font.Gotham
		req.TextSize = 13
		local boss = Config.BossByZoneId[zone.Id]
		local previous = Config.Zones[index - 1]
		if unlocked then
			req.Text = ("%s · Jefe: %s"):format(Config.describeRecommended(zone), boss.Name)
		else
			req.Text = ("Derrota a %s para descubrir"):format(Config.BossByZoneId[previous.Id].Name)
		end
		req.Parent = row

		local action = Instance.new(unlocked and "TextButton" or "TextLabel")
		action.AnchorPoint = Vector2.new(1, 0.5)
		action.Position = UDim2.new(1, -8, 0.5, 0)
		action.Size = UDim2.fromOffset(90, 34)
		action.Font = Enum.Font.GothamBold
		action.TextSize = 16
		action.TextColor3 = Color3.new(1, 1, 1)
		action.Parent = row
		Instance.new("UICorner").Parent = action
		if unlocked then
			action.Text = "Ir"
			action.BackgroundColor3 = Color3.fromRGB(50, 160, 80)
			action.Activated:Connect(function()
				Remotes.getEvent("TeleportToZone"):FireServer(zone.Id)
				panel.Visible = false
			end)
		else
			action.Text = "Sin descubrir"
			action.TextSize = 13
			action.BackgroundColor3 = Color3.fromRGB(90, 90, 100)
		end
	end
end

local function onState(newState)
	if type(newState) ~= "table" then
		return
	end
	state = newState
	rebuildList()
	updatePrompts()
end

function ZonePanel.init(gui: ScreenGui)
	local button = Instance.new("TextButton")
	button.Name = "ZonesButton"
	button.AnchorPoint = Vector2.new(0, 1)
	button.Position = UDim2.new(0, 16, 1, -40)
	button.Size = UDim2.fromOffset(120, 50)
	button.BackgroundColor3 = Color3.fromRGB(50, 90, 200)
	button.TextColor3 = Color3.new(1, 1, 1)
	button.Font = Enum.Font.GothamBold
	button.TextSize = 22
	button.Text = "Zonas"
	button.Parent = gui
	Instance.new("UICorner").Parent = button

	panel = Instance.new("Frame")
	panel.Name = "ZonePanel"
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Position = UDim2.fromScale(0.5, 0.5)
	panel.Size = UDim2.fromOffset(380, 440)
	panel.BackgroundColor3 = Color3.fromRGB(25, 25, 30)
	panel.Visible = false
	panel.Parent = gui
	Instance.new("UICorner").Parent = panel

	local title = Instance.new("TextLabel")
	title.Size = UDim2.new(1, -50, 0, 40)
	title.Position = UDim2.fromOffset(12, 4)
	title.BackgroundTransparency = 1
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.TextColor3 = Color3.new(1, 1, 1)
	title.Font = Enum.Font.GothamBlack
	title.TextSize = 26
	title.Text = "Zonas"
	title.Parent = panel

	local close = Instance.new("TextButton")
	close.Size = UDim2.fromOffset(32, 32)
	close.Position = UDim2.new(1, -40, 0, 8)
	close.BackgroundColor3 = Color3.fromRGB(190, 55, 55)
	close.TextColor3 = Color3.new(1, 1, 1)
	close.Font = Enum.Font.GothamBold
	close.TextSize = 18
	close.Text = "X"
	close.Parent = panel
	Instance.new("UICorner").Parent = close
	close.Activated:Connect(function()
		panel.Visible = false
	end)

	machineLabel = Instance.new("TextLabel")
	machineLabel.Position = UDim2.fromOffset(12, 44)
	machineLabel.Size = UDim2.new(1, -150, 0, 22)
	machineLabel.BackgroundTransparency = 1
	machineLabel.TextXAlignment = Enum.TextXAlignment.Left
	machineLabel.TextColor3 = Color3.fromRGB(255, 220, 80)
	machineLabel.Font = Enum.Font.Gotham
	machineLabel.TextSize = 16
	machineLabel.Parent = panel

	local plotButton = Instance.new("TextButton")
	plotButton.Name = "PlotButton"
	plotButton.AnchorPoint = Vector2.new(1, 0)
	plotButton.Position = UDim2.new(1, -12, 0, 42)
	plotButton.Size = UDim2.fromOffset(124, 26)
	plotButton.BackgroundColor3 = Color3.fromRGB(50, 90, 200)
	plotButton.TextColor3 = Color3.new(1, 1, 1)
	plotButton.Font = Enum.Font.GothamBold
	plotButton.TextSize = 16
	plotButton.Text = "Mi parcela"
	plotButton.Parent = panel
	Instance.new("UICorner").Parent = plotButton
	plotButton.Activated:Connect(function()
		Remotes.getEvent("TeleportToPlot"):FireServer()
		panel.Visible = false
	end)

	list = Instance.new("ScrollingFrame")
	list.Position = UDim2.fromOffset(12, 74)
	list.Size = UDim2.new(1, -24, 1, -86)
	list.BackgroundTransparency = 1
	list.BorderSizePixel = 0
	list.ScrollBarThickness = 6
	list.AutomaticCanvasSize = Enum.AutomaticSize.Y
	list.CanvasSize = UDim2.new()
	list.Parent = panel
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 6)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = list

	button.Activated:Connect(function()
		panel.Visible = not panel.Visible
	end)

	Remotes.getEvent("ZoneStateChanged").OnClientEvent:Connect(onState)
	rebuildList()

	-- Workspace.Zones lo crea el servidor; actualizar prompts cuando esté disponible
	task.spawn(function()
		Workspace:WaitForChild("Zones")
		updatePrompts()
	end)
end

return ZonePanel
