--!nonstrict
-- Tienda (botón "Tienda"): pestañas Pociones / Pases. Muestra el tiempo activo de cada poción y abre las
-- compras de Roblox (PromptProductPurchase / PromptGamePassPurchase). Con id 0 muestra "Próximamente".
-- La concesión la hace el servidor (MonetizationService / PassService).

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local PassState = require(script.Parent.Parent.PassState)
local PanelKit = require(script.Parent.PanelKit)
local SideBar = require(script.Parent.SideBar)
local Theme = require(script.Parent.Theme)

local ShopPanel = {}

local BOOST_ORDER = { "StrengthX2", "LuckX2" }
local ROW_COLOR = Color3.fromRGB(40, 40, 48)

local panel, content
local currentTab = "Pociones"
local boostRemaining = {} -- [nombre] = { seconds, receivedAt }
local timeLabels = {} -- [nombre] = TextLabel (se actualiza cada 0.5 s)
local tabs

local function remaining(name: string): number
	local info = boostRemaining[name]
	return info and math.max(0, info.seconds - (os.clock() - info.receivedAt)) or 0
end

local function updateTimes()
	for name, label in timeLabels do
		local left = remaining(name)
		label.Text = if left > 0 then "Activa: " .. PanelKit.formatTime(left) else "Sin activar"
		label.TextColor3 = if left > 0 then Color3.fromRGB(120, 230, 140) else PanelKit.TEXT_DIM
	end
end

local function makeRow(order: number, height: number): Frame
	local row = Instance.new("Frame")
	row.LayoutOrder = order
	row.Size = UDim2.new(1, -8, 0, height)
	row.BackgroundColor3 = ROW_COLOR
	row.Parent = content
	Instance.new("UICorner").Parent = row
	return row
end

local function buildPotions()
	local order = 0
	for _, boostName in BOOST_ORDER do
		order += 1
		local header = Instance.new("Frame")
		header.LayoutOrder = order
		header.Size = UDim2.new(1, -8, 0, 30)
		header.BackgroundTransparency = 1
		header.Parent = content
		PanelKit.makeLabel(header, Config.Boosts[boostName].DisplayName, UDim2.new(0.5, 0, 1, 0), nil, Color3.fromRGB(255, 220, 80), 20)
		local time = PanelKit.makeLabel(header, "", UDim2.new(0.5, 0, 1, 0), UDim2.fromScale(0.5, 0), nil, 16)
		time.TextXAlignment = Enum.TextXAlignment.Right
		timeLabels[boostName] = time

		for _, key in Config.Products.Order do
			local product = Config.Products[key]
			if product.Boost == boostName then
				order += 1
				local row = makeRow(order, 44)
				PanelKit.makeLabel(row, ("+%d min"):format(product.Minutes), UDim2.new(0.4, 0, 1, 0), UDim2.fromOffset(12, 0), nil, 18)
				PanelKit.makeLabel(row, ("%d R$"):format(product.Price), UDim2.new(0.2, 0, 1, 0), UDim2.fromScale(0.4, 0), Color3.fromRGB(120, 230, 140), 18)
				local available = product.Id ~= 0
				local button = PanelKit.makeButton(row, if available then "Comprar" else "Próximamente", PanelKit.GREEN, UDim2.fromOffset(130, 32), UDim2.new(1, -140, 0.5, -16))
				PanelKit.setEnabled(button, available)
				button.Activated:Connect(function()
					if available then
						MarketplaceService:PromptProductPurchase(Players.LocalPlayer, product.Id)
					end
				end)
			end
		end
	end
	PanelKit.makeLabel(content, "El tiempo de las pociones solo corre mientras estás conectado y se suma al comprar más.", UDim2.new(1, -8, 0, 36), nil, PanelKit.TEXT_DIM, 14).LayoutOrder = order + 1
	updateTimes()
end

local function buildPasses()
	for index, key in Config.Passes.Order do
		local pass = Config.Passes[key]
		local row = makeRow(index, 72)
		PanelKit.makeLabel(row, pass.Name, UDim2.new(1, -170, 0, 26), UDim2.fromOffset(12, 6), Color3.fromRGB(255, 220, 80), 19)
		PanelKit.makeLabel(row, pass.Description, UDim2.new(1, -170, 0, 36), UDim2.fromOffset(12, 32), PanelKit.TEXT_DIM, 14)
		local owned = PassState.owns(key)
		local available = pass.Id ~= 0
		local text = if owned then "Activo" elseif available then "Comprar" else "Próximamente"
		local button = PanelKit.makeButton(row, text, PanelKit.GREEN, UDim2.fromOffset(130, 36), UDim2.new(1, -142, 0.5, -18))
		PanelKit.setEnabled(button, available and not owned)
		button.Activated:Connect(function()
			if available and not PassState.owns(key) then
				MarketplaceService:PromptGamePassPurchase(Players.LocalPlayer, pass.Id)
			end
		end)
	end
end

local function rebuild()
	PanelKit.clear(content)
	timeLabels = {}
	if currentTab == "Pociones" then
		buildPotions()
	else
		buildPasses()
	end
end

function ShopPanel.init(gui: ScreenGui)
	local button = SideBar.add({ Name = "Shop", Icon = "🛒", Label = "Tienda", Palette = Theme.Palette.Green, Order = 1 }).Button

	local created = PanelKit.createPanel(gui, "ShopPanel", "Tienda", 480, 520, Theme.Palette.Green)
	panel = created.Frame
	content = PanelKit.createList(created.Body)
	tabs = PanelKit.createTabs(panel, { "Pociones", "Pases" }, function(name)
		currentTab = name
		rebuild()
	end)

	button.Activated:Connect(function()
		panel.Visible = not panel.Visible
		if panel.Visible then
			tabs.select(currentTab)
		end
	end)

	Remotes.getEvent("BoostsChanged").OnClientEvent:Connect(function(boosts)
		for name, seconds in boosts do
			boostRemaining[name] = { seconds = seconds, receivedAt = os.clock() }
		end
		if panel.Visible then
			updateTimes()
		end
	end)
	PassState.Changed:Connect(function()
		if panel.Visible and currentTab == "Pases" then
			rebuild()
		end
	end)
	task.spawn(function()
		while true do
			task.wait(0.5)
			if panel.Visible then
				updateTimes()
			end
		end
	end)
end

return ShopPanel
