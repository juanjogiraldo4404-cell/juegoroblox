--!nonstrict
-- Panel de zonas (botón "Zonas"): teletransporte a zonas descubiertas (se descubren al derrotar al jefe anterior)
-- y botón "Mi parcela". Las zonas ya no tienen máquinas: la única es la de tu parcela.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local PanelKit = require(script.Parent.PanelKit)
local SideBar = require(script.Parent.SideBar)
local Theme = require(script.Parent.Theme)

local ZonePanel = {}

local state = {
	DiscoveredZones = { [Config.DefaultZoneId] = true },
}
local panel, list, hintLabel

local function rebuildList()
	for _, child in list:GetChildren() do
		if child:IsA("Frame") then
			child:Destroy()
		end
	end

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
end

function ZonePanel.init(gui: ScreenGui)
	local sideButton = SideBar.add({ Name = "Zones", Icon = "🌍", Label = "Zonas", Palette = Theme.Palette.Blue, Order = 4 })

	panel = Instance.new("Frame")
	panel.Name = "ZonePanel"
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Position = UDim2.fromScale(0.5, 0.5)
	panel.Size = UDim2.fromOffset(400, 460)
	panel.Visible = false
	panel.Parent = gui
	PanelKit.decorate(panel, "Zonas", Theme.Palette.Blue)

	hintLabel = Instance.new("TextLabel")
	hintLabel.Position = UDim2.fromOffset(12, 50)
	hintLabel.Size = UDim2.new(1, -150, 0, 22)
	hintLabel.BackgroundTransparency = 1
	hintLabel.TextXAlignment = Enum.TextXAlignment.Left
	hintLabel.TextColor3 = Color3.fromRGB(255, 220, 80)
	hintLabel.Font = Enum.Font.Gotham
	hintLabel.TextSize = 14
	hintLabel.Text = "El camino recto lleva a todas las zonas"
	hintLabel.Parent = panel

	local plotButton = Instance.new("TextButton")
	plotButton.Name = "PlotButton"
	plotButton.AnchorPoint = Vector2.new(1, 0)
	plotButton.Position = UDim2.new(1, -12, 0, 50)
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
	list.Position = UDim2.fromOffset(12, 82)
	list.Size = UDim2.new(1, -24, 1, -94)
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

	sideButton.Button.Activated:Connect(function()
		panel.Visible = not panel.Visible
	end)

	Remotes.getEvent("ZoneStateChanged").OnClientEvent:Connect(onState)
	rebuildList()
end

return ZonePanel
