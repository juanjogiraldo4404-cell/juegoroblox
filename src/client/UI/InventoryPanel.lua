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
local ItemIcon = require(script.Parent.ItemIcon)

local InventoryPanel = {}

local state = { Inventory = {}, PlotItems = {}, Slots = Config.Plot.BaseSlots, IncomePerSecond = 0 }
local panel, list, incomeText
local autoPopup
local autoToggles = {} -- [rarityId] = { Button, Name }

-- Pinta los interruptores de auto-vender según state.AutoSell
local function refreshAutoSell()
	local selected = state.AutoSell or {}
	for rarityId, toggle in autoToggles do
		local on = selected[rarityId] == true
		toggle.Button.Text = (if on then "✅  " else "⬜  ") .. toggle.Name
		toggle.Button.BackgroundColor3 = if on then Color3.fromRGB(60, 110, 70) else Color3.fromRGB(55, 55, 66)
	end
end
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

local function addRow(item, placed: boolean, order: number, count: number?)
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

	local icon = ItemIcon.new(item.ItemId, UDim2.fromOffset(46, 46))
	icon.Position = UDim2.fromOffset(12, 3)
	icon.Parent = row

	local name = Instance.new("TextLabel")
	name.Position = UDim2.fromOffset(62, 4)
	name.Size = UDim2.new(1, if placed then -164 else -254, 0, 24)
	name.BackgroundTransparency = 1
	name.TextXAlignment = Enum.TextXAlignment.Left
	name.Font = Enum.Font.GothamBold
	name.TextSize = 18
	name.Text = if count and count > 1 then ("%s  x%d"):format(def.Name, count) else def.Name
	name.Parent = row
	Theme.rarityText(name, rarity.UiColor)

	local info = Instance.new("TextLabel")
	info.Position = UDim2.fromOffset(62, 28)
	info.Size = UDim2.new(1, if placed then -164 else -254, 0, 20)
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
		local n = count or 1
		local price = def.Income * Config.SellSeconds * n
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
			local what = if n > 1 then ("%d x %s"):format(n, def.Name) else def.Name
			Confirm.ask(("¿Vender %s por $%s?"):format(what, NumberFormat.format(price)), function()
				Remotes.getEvent("InventoryAction"):FireServer(if n > 1 then "SellGroup" else "Sell", item.Uid)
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

	-- Almacén agrupado: objetos iguales (mismo objeto y rareza) en una sola fila "xN" -> pocas filas aunque haya 300
	local groups, order = {}, {}
	for _, item in storedItems do
		local key = item.ItemId .. "|" .. item.Rarity
		local group = groups[key]
		if not group then
			group = { Item = item, Count = 0 }
			groups[key] = group
			table.insert(order, group)
		end
		group.Count += 1
	end

	incomeText.Text = ("Dinero/s total: %s"):format(NumberFormat.format(state.IncomePerSecond))
	addHeader(("Colocados (%d/%d)"):format(#placedItems, state.Slots), 0)
	for i, item in placedItems do
		addRow(item, true, i)
	end
	addHeader(("Almacén (%d/%d)"):format(#storedItems + #placedItems, Config.Plot.MaxInventory or 300), 1000)
	for i, group in order do
		addRow(group.Item, false, 1000 + i, group.Count)
	end
end

-- Varias actualizaciones seguidas (p. ej. vender o colocar rápido) se juntan en una sola reconstrucción por frame
local rebuildQueued = false
local function queueRebuild()
	if rebuildQueued then
		return
	end
	rebuildQueued = true
	task.defer(function()
		rebuildQueued = false
		if panel.Visible then
			rebuild()
		end
	end)
end

local function onChanged(payload)
	if type(payload) ~= "table" then
		return
	end
	state = payload
	if onIncome then
		onIncome(state.IncomePerSecond)
	end
	refreshAutoSell()
	queueRebuild()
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

	-- Botón "Colocar mejores": llena la parcela con los objetos que más dinero dan (el servidor decide)
	local best = Instance.new("TextButton")
	best.AnchorPoint = Vector2.new(1, 0)
	best.Position = UDim2.new(1, -12, 0, 76)
	best.Size = UDim2.fromOffset(150, 30)
	best.BackgroundColor3 = Color3.fromRGB(50, 170, 90)
	best.TextColor3 = Color3.new(1, 1, 1)
	best.Font = Enum.Font.FredokaOne
	best.TextSize = 16
	best.Text = "⭐ Colocar mejores"
	best.Parent = panel
	Instance.new("UICorner").Parent = best
	local bestStroke = Instance.new("UIStroke")
	bestStroke.Thickness = 2
	bestStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	bestStroke.Parent = best
	best.Activated:Connect(function()
		Remotes.getEvent("InventoryAction"):FireServer("PlaceBest", "")
	end)
	incomeText.Size = UDim2.new(1, -24, 0, 22)

	-- Botón "Auto-vender": ventana con un interruptor por rareza (lo marcado se vende solo al ganarlo)
	local auto = Instance.new("TextButton")
	auto.AnchorPoint = Vector2.new(1, 0)
	auto.Position = UDim2.new(1, -170, 0, 76)
	auto.Size = UDim2.fromOffset(150, 30)
	auto.BackgroundColor3 = Color3.fromRGB(200, 120, 30)
	auto.TextColor3 = Color3.new(1, 1, 1)
	auto.Font = Enum.Font.FredokaOne
	auto.TextSize = 16
	auto.Text = "♻️ Auto-vender"
	auto.Parent = panel
	Instance.new("UICorner").Parent = auto
	local autoStroke = Instance.new("UIStroke")
	autoStroke.Thickness = 2
	autoStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	autoStroke.Parent = auto

	autoPopup = Instance.new("Frame")
	autoPopup.Name = "AutoSell"
	autoPopup.AnchorPoint = Vector2.new(0.5, 0.5)
	autoPopup.Position = UDim2.fromScale(0.5, 0.5)
	autoPopup.Size = UDim2.fromOffset(320, 330)
	autoPopup.BackgroundColor3 = Color3.fromRGB(35, 35, 44)
	autoPopup.Visible = false
	autoPopup.ZIndex = 20
	autoPopup.Parent = panel
	Instance.new("UICorner").Parent = autoPopup
	local popStroke = Instance.new("UIStroke")
	popStroke.Thickness = 3
	popStroke.Parent = autoPopup
	local title = Instance.new("TextLabel")
	title.Size = UDim2.new(1, -50, 0, 34)
	title.Position = UDim2.fromOffset(12, 8)
	title.BackgroundTransparency = 1
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.Font = Enum.Font.FredokaOne
	title.TextSize = 22
	title.TextColor3 = Color3.fromRGB(255, 220, 80)
	title.Text = "♻️ Auto-vender"
	title.ZIndex = 21
	title.Parent = autoPopup
	local hint = Instance.new("TextLabel")
	hint.Size = UDim2.new(1, -24, 0, 30)
	hint.Position = UDim2.fromOffset(12, 40)
	hint.BackgroundTransparency = 1
	hint.TextXAlignment = Enum.TextXAlignment.Left
	hint.TextWrapped = true
	hint.Font = Enum.Font.Gotham
	hint.TextSize = 13
	hint.TextColor3 = Color3.fromRGB(200, 200, 210)
	hint.Text = "Lo que marques se vende solo al ganarlo (el Secreto nunca)."
	hint.ZIndex = 21
	hint.Parent = autoPopup
	local close = Instance.new("TextButton")
	close.AnchorPoint = Vector2.new(1, 0)
	close.Position = UDim2.new(1, -8, 0, 8)
	close.Size = UDim2.fromOffset(32, 32)
	close.BackgroundColor3 = Color3.fromRGB(210, 60, 60)
	close.TextColor3 = Color3.new(1, 1, 1)
	close.Font = Enum.Font.FredokaOne
	close.TextSize = 18
	close.Text = "X"
	close.ZIndex = 21
	close.Parent = autoPopup
	Instance.new("UICorner").Parent = close
	close.Activated:Connect(function()
		autoPopup.Visible = false
	end)
	for i, rarityId in Config.Rarities.Order do
		if rarityId ~= "Secreto" then
			local rarity = Config.Rarities[rarityId]
			local toggle = Instance.new("TextButton")
			toggle.Position = UDim2.fromOffset(12, 76 + (i - 1) * 48)
			toggle.Size = UDim2.new(1, -24, 0, 40)
			toggle.BackgroundColor3 = Color3.fromRGB(55, 55, 66)
			toggle.TextXAlignment = Enum.TextXAlignment.Left
			toggle.Font = Enum.Font.FredokaOne
			toggle.TextSize = 18
			toggle.TextColor3 = rarity.UiColor
			toggle.ZIndex = 21
			toggle.AutoButtonColor = true
			toggle.Parent = autoPopup
			Instance.new("UICorner").Parent = toggle
			local pad = Instance.new("UIPadding")
			pad.PaddingLeft = UDim.new(0, 12)
			pad.Parent = toggle
			autoToggles[rarityId] = { Button = toggle, Name = rarity.DisplayName }
			toggle.Activated:Connect(function()
				Remotes.getEvent("InventoryAction"):FireServer("ToggleAutoSell", rarityId)
			end)
		end
	end
	auto.Activated:Connect(function()
		autoPopup.Visible = not autoPopup.Visible
		refreshAutoSell()
	end)

	list = Instance.new("ScrollingFrame")
	list.Position = UDim2.fromOffset(12, 114)
	list.Size = UDim2.new(1, -24, 1, -126)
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
