--!nonstrict
-- Panel "Rebirth": requisitos con check/cruz, recompensa y botón con confirmación.
-- El servidor valida de verdad (Remote Rebirth); aquí solo se muestra el estado.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local NumberFormat = require(ReplicatedStorage.Shared.NumberFormat)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Confirm = require(script.Parent.Confirm)
local PassState = require(script.Parent.Parent.PassState)
local PanelKit = require(script.Parent.PanelKit)
local SideBar = require(script.Parent.SideBar)
local Theme = require(script.Parent.Theme)

local RebirthPanel = {}

local GREEN = Color3.fromRGB(100, 220, 120)
local RED = Color3.fromRGB(235, 90, 90)

local state = { Rebirths = 0, BossesDefeated = {} }
local stats = { Strength = 0, Coins = 0 }
local panel, content, doButton

local function addLabel(text: string, color: Color3, size: number, order: number, height: number)
	local label = Instance.new("TextLabel")
	label.LayoutOrder = order
	label.Size = UDim2.new(1, 0, 0, height)
	label.BackgroundTransparency = 1
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextWrapped = true
	label.TextColor3 = color
	label.Font = Enum.Font.GothamBold
	label.TextSize = size
	label.Text = text
	label.Parent = content
end

local function rebuild()
	for _, child in content:GetChildren() do
		if child:IsA("TextLabel") then
			child:Destroy()
		end
	end

	local n = state.Rebirths
	local req = Config.getRebirthRequirements(n)
	local boss = Config.BossByZoneId[req.BossZoneId]
	local zone = Config.ZoneById[req.BossZoneId]
	local bonus = Config.Rebirth.StrengthBonusPerRebirth
	local slotsNow = Config.Plot.BaseSlots + Config.Plot.SlotsPerRebirth * n
		+ (if PassState.owns("ExtraSlots") then Config.Passes.ExtraSlots.Extra else 0)

	local checks = {
		{ stats.Coins >= req.Coins, ("Monedas: %s / %s"):format(NumberFormat.format(stats.Coins), NumberFormat.format(req.Coins)) },
		{ stats.Strength >= req.Strength, ("Fuerza: %s / %s"):format(NumberFormat.format(stats.Strength), NumberFormat.format(req.Strength)) },
		{ state.BossesDefeated[req.BossZoneId] == true, ("Derrotar a %s (%s)"):format(boss.Name, zone.Name) },
	}
	local allMet = true
	addLabel(("Rebirths: %d"):format(n), Color3.fromRGB(255, 220, 80), 22, 1, 28)
	addLabel("Requisitos", Color3.new(1, 1, 1), 18, 2, 24)
	for i, check in checks do
		allMet = allMet and check[1]
		addLabel((check[1] and "✔ " or "✘ ") .. check[2], check[1] and GREEN or RED, 16, 2 + i, 22)
	end
	addLabel("Recompensa", Color3.new(1, 1, 1), 18, 10, 24)
	addLabel(("Multiplicador permanente de fuerza: x%s → x%s"):format(1 + bonus * n, 1 + bonus * (n + 1)), GREEN, 15, 11, 22)
	addLabel(("Espacios de parcela: %d → %d"):format(slotsNow, slotsNow + Config.Plot.SlotsPerRebirth), GREEN, 15, 12, 22)
	local untilGrowth = Config.Plot.GrowthEvery - ((n + 1) % Config.Plot.GrowthEvery)
	if (n + 1) % Config.Plot.GrowthEvery == 0 then
		addLabel("¡Tu parcela crecerá!", GREEN, 15, 13, 22)
	else
		addLabel(("La parcela crece en %d rebirth(s) más"):format(untilGrowth), Color3.fromRGB(190, 190, 200), 14, 13, 22)
	end
	addLabel("Se reinician: Fuerza, Monedas y el nivel de tus máquinas (fuerza y velocidad). Se mantienen: objetos, inventario, zonas y mascotas.", Color3.fromRGB(190, 190, 200), 14, 20, 52)

	doButton.Active = allMet
	doButton.AutoButtonColor = allMet
	doButton.BackgroundColor3 = if allMet then Color3.fromRGB(230, 170, 30) else Color3.fromRGB(80, 80, 90)
	doButton.Text = if allMet then "HACER REBIRTH" else "Requisitos sin cumplir"
end

function RebirthPanel.init(gui: ScreenGui)
	local sideButton = SideBar.add({ Name = "Rebirth", Icon = "♻️", Label = "Rebirth", Palette = Theme.Palette.Purple, Order = 5 })

	panel = Instance.new("Frame")
	panel.Name = "RebirthPanel"
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Position = UDim2.fromScale(0.5, 0.5)
	panel.Size = UDim2.fromOffset(420, 470)
	panel.Visible = false
	panel.Parent = gui
	PanelKit.decorate(panel, "Rebirth", Theme.Palette.Purple)

	content = Instance.new("Frame")
	content.Position = UDim2.fromOffset(16, 58)
	content.Size = UDim2.new(1, -32, 1, -136)
	content.BackgroundTransparency = 1
	content.Parent = panel
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 4)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = content

	doButton = Instance.new("TextButton")
	doButton.AnchorPoint = Vector2.new(0.5, 1)
	doButton.Position = UDim2.new(0.5, 0, 1, -16)
	doButton.Size = UDim2.new(1, -32, 0, 50)
	doButton.TextColor3 = Color3.new(1, 1, 1)
	doButton.Font = Enum.Font.GothamBlack
	doButton.TextSize = 22
	doButton.Parent = panel
	Instance.new("UICorner").Parent = doButton
	doButton.Activated:Connect(function()
		if not doButton.Active then
			return
		end
		Confirm.ask("¿Hacer rebirth? Perderás tu Fuerza, Monedas y el nivel de tus máquinas (fuerza y velocidad). Mantienes objetos, inventario y zonas.", function()
			Remotes.getEvent("Rebirth"):FireServer()
			panel.Visible = false
		end)
	end)

	sideButton.Button.Activated:Connect(function()
		panel.Visible = not panel.Visible
		if panel.Visible then
			rebuild()
		end
	end)

	Remotes.getEvent("RebirthStateChanged").OnClientEvent:Connect(function(payload)
		if type(payload) == "table" then
			state = payload
			rebuild()
		end
	end)
	PassState.Changed:Connect(rebuild)
	Remotes.getEvent("StatsChanged").OnClientEvent:Connect(function(payload)
		if type(payload) == "table" then
			stats = payload
			if panel.Visible then
				rebuild()
			end
		end
	end)
	rebuild()
end

return RebirthPanel
