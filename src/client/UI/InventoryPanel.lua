--!nonstrict
-- Panel "Inventario": objetos Colocados (generan dinero/s) y Almacén, con botones Colocar/Quitar.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local NumberFormat = require(ReplicatedStorage.Shared.NumberFormat)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Confirm = require(script.Parent.Confirm)
local PanelKit = require(script.Parent.PanelKit)
local SideBar = require(script.Parent.SideBar)
local Theme = require(script.Parent.Theme)

local InventoryPanel = {}

local state = { Inventory = {}, PlotItems = {}, Slots = Config.Plot.BaseSlots, IncomePerSecond = 0 }
local panel, list, incomeText
local onIncome

local function sortedItems(uids: { string })
	local items = {}
	for _, uid in uids do
		local item = state.Inventory[uid]
		if item and Config.ItemById[item.ItemId] then
			table.insert(items, item)
		end
	end
	table.sort(items, function(a, b)
		local da, db = Config.ItemById[a.ItemId], Config.ItemById[b.ItemId]
		if da.Income ~= db.Income then
			return da.Income > db.Income
		end
		return a.Uid < b.Uid
	end)
	return items
end

local function addHeader(text: string, order: number)
	local label = Instance.new("TextLabel")
	label.LayoutOrder = order
	label.Size = UDim2.new(1, -8, 0, 28)
	label.BackgroundTransparency = 1
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextColor3 = Color3.fromRGB(255, 220, 80)
	label.Font = Enum.Font.GothamBlack
	label.TextSize = 22
	label.Text = text
	label.Parent = list
end

local function addRow(item, placed: boolean, order: number)
	local def = Config.ItemById[item.ItemId]
	local rarity = Config.Rarities[item.Rarity]

	local row = Instance.new("Frame")
	row.LayoutOrder = order
	row.Size = UDim2.new(1, -8, 0, 52)
	row.BackgroundColor3 = Color3.fromRGB(40, 40, 48)
	row.Parent = list
	Instance.new("UICorner").Parent = row
	Theme.rarityGlow(row, rarity.UiColor)

	local stripe = Instance.new("Frame")
	stripe.Size = UDim2.new(0, 8, 1, 0)
	stripe.BackgroundColor3 = rarity.UiColor
	stripe.BorderSizePixel = 0
	stripe.Parent = row
	Instance.new("UICorner").Parent = stripe

	local name = Instance.new("TextLabel")
	name.Position = UDim2.fromOffset(18, 4)
	name.Size = UDim2.new(1, if placed then -120 else -210, 0, 24)
	name.BackgroundTransparency = 1
	name.TextXAlignment = Enum.TextXAlignment.Left
	name.Font = Enum.Font.GothamBold
	name.TextSize = 18
	name.Text = def.Name
	name.Parent = row
	Theme.rarityText(name, rarity.UiColor)

	local info = Instance.new("TextLabel")
	info.Position = UDim2.fromOffset(18, 28)
	info.Size = UDim2.new(1, if placed then -120 else -210, 0, 20)
	info.BackgroundTransparency = 1
	info.TextXAlignment = Enum.TextXAlignment.Left
	info.TextColor3 = Color3.fromRGB(190, 190, 200)
	info.Font = Enum.Font.Gotham
	info.TextSize = 13
	info.Text = ("%s · %s · +%s/s"):format(rarity.DisplayName, Config.ZoneById[item.ZoneId].Name, NumberFormat.format(def.Income))
	info.Parent = row

	local action = Instance.new("TextButton")
	action.AnchorPoint = Vector2.new(1, 0.5)
	action.Position = UDim2.new(1, -8, 0.5, 0)
	action.Size = UDim2.fromOffset(84, 32)
	action.BackgroundColor3 = if placed then Color3.fromRGB(190, 85, 55) else Color3.fromRGB(50, 160, 80)
	action.TextColor3 = Color3.new(1, 1, 1)
	action.Font = Enum.Font.GothamBold
	action.TextSize = 16
	action.Text = if placed then "Quitar" else "Colocar"
	action.Parent = row
	Instance.new("UICorner").Parent = action
	action.Activated:Connect(function()
		Remotes.getEvent("InventoryAction"):FireServer(if placed then "Remove" else "Place", item.Uid)
	end)

	-- Vender (solo objetos del almacén): dinero/s x Config.SellSeconds, con confirmación
	if not placed then
		local price = def.Income * Config.SellSeconds
		local sell = Instance.new("TextButton")
		sell.AnchorPoint = Vector2.new(1, 0.5)
		sell.Position = UDim2.new(1, -100, 0.5, 0)
		sell.Size = UDim2.fromOffset(100, 32)
		sell.BackgroundColor3 = Color3.fromRGB(170, 120, 20)
		sell.TextColor3 = Color3.new(1, 1, 1)
		sell.Font = Enum.Font.GothamBold
		sell.TextSize = 14
		sell.Text = "Vender $" .. NumberFormat.format(price)
		sell.Parent = row
		Instance.new("UICorner").Parent = sell
		sell.Activated:Connect(function()
			Confirm.ask(("¿Vender %s por $%s?"):format(def.Name, NumberFormat.format(price)), function()
				Remotes.getEvent("InventoryAction"):FireServer("Sell", item.Uid)
			end)
		end)
	end
end

local function rebuild()
	for _, child in list:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end

	local placedSet = {}
	for _, uid in state.PlotItems do
		placedSet[uid] = true
	end
	local stored = {}
	for uid in state.Inventory do
		if not placedSet[uid] then
			table.insert(stored, uid)
		end
	end

	local placedItems = sortedItems(state.PlotItems)
	local storedItems = sortedItems(stored)

	incomeText.Text = ("Dinero/s total: %s"):format(NumberFormat.format(state.IncomePerSecond))
	addHeader(("Colocados (%d/%d)"):format(#placedItems, state.Slots), 0)
	for i, item in placedItems do
		addRow(item, true, i)
	end
	addHeader(("Almacén (%d)"):format(#storedItems), 1000)
	for i, item in storedItems do
		addRow(item, false, 1000 + i)
	end
end

local function onChanged(payload)
	if type(payload) ~= "table" then
		return
	end
	state = payload
	if onIncome then
		onIncome(state.IncomePerSecond)
	end
	if panel.Visible then
		rebuild()
	end
end

-- onIncomeChanged(incomePerSecond) permite al HUD mostrar el dinero/s
function InventoryPanel.init(gui: ScreenGui, onIncomeChanged)
	onIncome = onIncomeChanged

	local sideButton = SideBar.add({ Name = "Inventory", Icon = "🎒", Label = "Inventario", Palette = Theme.Palette.Orange, Order = 3 })

	panel = Instance.new("Frame")
	panel.Name = "InventoryPanel"
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Position = UDim2.fromScale(0.5, 0.5)
	panel.Size = UDim2.fromOffset(460, 520)
	panel.Visible = false
	panel.Parent = gui
	PanelKit.decorate(panel, "Inventario", Theme.Palette.Orange)

	incomeText = Instance.new("TextLabel")
	incomeText.Position = UDim2.fromOffset(12, 50)
	incomeText.Size = UDim2.new(1, -24, 0, 22)
	incomeText.BackgroundTransparency = 1
	incomeText.TextXAlignment = Enum.TextXAlignment.Left
	incomeText.TextColor3 = Color3.fromRGB(120, 230, 140)
	incomeText.Font = Enum.Font.GothamBold
	incomeText.TextSize = 16
	incomeText.Parent = panel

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
		if panel.Visible then
			rebuild()
		end
	end)

	Remotes.getEvent("InventoryChanged").OnClientEvent:Connect(onChanged)
	rebuild()
end

return InventoryPanel
