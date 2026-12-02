--!nonstrict
-- Intercambios: botón "Intercambiar" en el HUD, panel con tres pestañas (Jugadores / Intercambio / Historial)
-- y avisos de solicitudes entrantes con Aceptar/Rechazar. El servidor valida todo; aquí solo se muestra el estado.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local NumberFormat = require(ReplicatedStorage.Shared.NumberFormat)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Toast = require(script.Parent.Toast)
local ItemIcon = require(script.Parent.ItemIcon)
local PanelKit = require(script.Parent.PanelKit)
local SideBar = require(script.Parent.SideBar)
local Theme = require(script.Parent.Theme)

local TradePanel = {}

local GREEN = Color3.fromRGB(50, 160, 80)
local RED = Color3.fromRGB(190, 55, 55)
local GREY = Color3.fromRGB(80, 80, 90)
local INCOME_COLOR = Color3.fromRGB(120, 230, 140)

local localPlayer = Players.LocalPlayer
local inventory = {} -- { [Uid] = item } (de InventoryChanged)
local history = {}
local trade = nil -- estado de la ventana (nil si no hay intercambio)
local tradeReceivedAt = 0
local lastRequestAt = 0

local panel, tabs, views, tradeButton, requestsFrame, sideEntry
local tradeRefs = {} -- referencias de la vista de intercambio
local currentTab = "Players"
local incomingFrames = {} -- [userId] = { Frame, Label, ExpiresAt, Name }

-- ---------------------------------------------------------------------------
-- Utilidades
-- ---------------------------------------------------------------------------

local function rebirthsOf(player): number
	local stats = player:FindFirstChild("leaderstats")
	local value = stats and stats:FindFirstChild("Rebirths")
	return value and value.Value or 0
end

-- Motivo por el que el jugador local no puede intercambiar (nil si puede)
local function localBlockReason(): string?
	if rebirthsOf(localPlayer) < Config.Trade.MinRebirths then
		return ("Necesitas al menos %d rebirth(s) para intercambiar"):format(Config.Trade.MinRebirths)
	end
	return nil
end

local function clear(container: Instance)
	for _, child in container:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
end

local function makeButton(parent: Instance, text: string, color: Color3, size: UDim2, position: UDim2?)
	local button = Instance.new("TextButton")
	button.Size = size
	if position then
		button.Position = position
	end
	button.BackgroundColor3 = color
	button.TextColor3 = Color3.new(1, 1, 1)
	button.Font = Enum.Font.GothamBold
	button.TextSize = 16
	button.Text = text
	button.Parent = parent
	Instance.new("UICorner").Parent = button
	return button
end

local function makeLabel(parent: Instance, text: string, size: UDim2, position: UDim2?, color: Color3?, textSize: number?, font: Enum.Font?)
	local label = Instance.new("TextLabel")
	label.Size = size
	if position then
		label.Position = position
	end
	label.BackgroundTransparency = 1
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextColor3 = color or Color3.new(1, 1, 1)
	label.Font = font or Enum.Font.GothamBold
	label.TextSize = textSize or 16
	label.TextWrapped = true
	label.Text = text
	label.Parent = parent
	return label
end

local function makeScroll(parent: Instance, position: UDim2, size: UDim2)
	local scroll = Instance.new("ScrollingFrame")
	scroll.Position = position
	scroll.Size = size
	scroll.BackgroundColor3 = Color3.fromRGB(32, 32, 40)
	scroll.BorderSizePixel = 0
	scroll.ScrollBarThickness = 6
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.CanvasSize = UDim2.new()
	scroll.Parent = parent
	Instance.new("UICorner").Parent = scroll
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 4)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = scroll
	return scroll
end

-- Fila de objeto con color de rareza y dinero/s. actionText/onAction opcionales.
local function addItemRow(parent: Instance, item, order: number, actionText: string?, actionColor: Color3?, onAction, count: number?)
	local def = Config.ItemById[item.ItemId]
	local rarity = Config.Rarities[item.Rarity]
	if not def or not rarity then
		return
	end
	local row = Instance.new("Frame")
	row.LayoutOrder = order
	row.Size = UDim2.new(1, -8, 0, 40)
	row.BackgroundColor3 = Color3.fromRGB(45, 45, 54)
	row.Parent = parent
	Instance.new("UICorner").Parent = row
	Theme.rarityGlow(row, rarity.UiColor)

	local stripe = Instance.new("Frame")
	stripe.Size = UDim2.new(0, 6, 1, 0)
	stripe.BackgroundColor3 = rarity.UiColor
	stripe.BorderSizePixel = 0
	stripe.Parent = row
	Instance.new("UICorner").Parent = stripe

	local icon = ItemIcon.new(item.ItemId, UDim2.fromOffset(36, 36))
	icon.Position = UDim2.fromOffset(9, 2)
	icon.Parent = row

	local width = if actionText then -126 else -54
	local title = if count and count > 1 then ("%s  x%d"):format(def.Name, count) else def.Name
	Theme.rarityText(makeLabel(row, title, UDim2.new(1, width, 0, 20), UDim2.fromOffset(50, 2), rarity.UiColor, 15), rarity.UiColor)
	makeLabel(
		row,
		("%s · $%s/s"):format(rarity.DisplayName, NumberFormat.format(def.Income)),
		UDim2.new(1, width, 0, 16),
		UDim2.fromOffset(50, 21),
		INCOME_COLOR,
		12,
		Enum.Font.Gotham
	)
	if actionText then
		local button = makeButton(row, actionText, actionColor, UDim2.fromOffset(70, 28), UDim2.new(1, -76, 0.5, -14))
		button.Activated:Connect(onAction)
	end
end

local function totalIncome(items): number
	local total = 0
	for _, item in items do
		local def = Config.ItemById[item.ItemId]
		total += def and def.Income or 0
	end
	return total
end

local function richItems(items): string
	if #items == 0 then
		return "nada"
	end
	local parts = {}
	for _, item in items do
		local def, rarity = Config.ItemById[item.ItemId], Config.Rarities[item.Rarity]
		if def and rarity then
			table.insert(parts, ('<font color="#%s">%s</font>'):format(rarity.UiColor:ToHex(), def.Name))
		end
	end
	return table.concat(parts, ", ")
end

-- ---------------------------------------------------------------------------
-- Pestañas
-- ---------------------------------------------------------------------------

local function showTab(name: string)
	currentTab = name
	for tabName, frame in views do
		frame.Visible = tabName == name
	end
	for tabName, button in tabs do
		button.BackgroundColor3 = if tabName == name then Color3.fromRGB(70, 110, 190) else Color3.fromRGB(50, 50, 60)
	end
end

-- Vista Jugadores
local function rebuildPlayers()
	local list = views.Players
	clear(list)
	local reason = localBlockReason()
	if reason then
		makeLabel(list, "🔒 " .. reason, UDim2.new(1, -8, 0, 36), nil, RED, 16)
	end
	local count = 0
	for _, player in Players:GetPlayers() do
		if player ~= localPlayer then
			count += 1
			local rebirths = rebirthsOf(player)
			local theirReason = if rebirths < Config.Trade.MinRebirths then ("Tiene %d rebirth(s)"):format(rebirths) else nil
			local blocked = reason or theirReason
			local row = Instance.new("Frame")
			row.Size = UDim2.new(1, -8, 0, 44)
			row.BackgroundColor3 = Color3.fromRGB(45, 45, 54)
			row.Parent = list
			Instance.new("UICorner").Parent = row
			makeLabel(row, player.DisplayName, UDim2.new(1, -200, 0, 22), UDim2.fromOffset(12, 3), Color3.new(1, 1, 1), 17)
			makeLabel(row, ("Rebirths: %d"):format(rebirths), UDim2.new(1, -200, 0, 16), UDim2.fromOffset(12, 25), Color3.fromRGB(190, 190, 200), 12, Enum.Font.Gotham)
			local button = makeButton(row, if blocked then "Bloqueado" else "Solicitar", if blocked then GREY else GREEN, UDim2.fromOffset(110, 32), UDim2.new(1, -120, 0.5, -16))
			button.Activated:Connect(function()
				if blocked then
					Toast.show(blocked, "Error")
					return
				end
				if os.clock() - lastRequestAt < Config.Trade.RequestCooldown then
					Toast.show("Espera unos segundos antes de enviar otra solicitud", "Error")
					return
				end
				lastRequestAt = os.clock()
				Remotes.getEvent("TradeRequest"):FireServer(player.UserId)
			end)
		end
	end
	if count == 0 then
		makeLabel(list, "No hay otros jugadores en el servidor.", UDim2.new(1, -8, 0, 30), nil, Color3.fromRGB(190, 190, 200), 15)
	end
end

-- Vista Historial
local function rebuildHistory()
	local list = views.History
	clear(list)
	if #history == 0 then
		makeLabel(list, "Aún no has hecho intercambios.", UDim2.new(1, -8, 0, 30), nil, Color3.fromRGB(190, 190, 200), 15)
		return
	end
	for i, entry in history do
		local row = Instance.new("Frame")
		row.LayoutOrder = i
		row.Size = UDim2.new(1, -8, 0, 78)
		row.BackgroundColor3 = Color3.fromRGB(45, 45, 54)
		row.Parent = list
		Instance.new("UICorner").Parent = row
		makeLabel(
			row,
			("%s · con %s"):format(os.date("%d/%m/%Y %H:%M", entry.Time), tostring(entry.PartnerName)),
			UDim2.new(1, -16, 0, 20),
			UDim2.fromOffset(10, 4),
			Color3.fromRGB(255, 220, 80),
			15
		)
		local gave = makeLabel(row, "Diste: " .. richItems(entry.Gave), UDim2.new(1, -16, 0, 26), UDim2.fromOffset(10, 25), Color3.fromRGB(220, 220, 230), 13, Enum.Font.Gotham)
		gave.RichText = true
		local got = makeLabel(row, "Recibiste: " .. richItems(entry.Received), UDim2.new(1, -16, 0, 26), UDim2.fromOffset(10, 50), Color3.fromRGB(220, 220, 230), 13, Enum.Font.Gotham)
		got.RichText = true
	end
end

-- Vista Intercambio
local function countdownLeft(): number
	if trade and trade.Phase == "Countdown" and trade.Countdown then
		return math.max(0, trade.Countdown - (os.clock() - tradeReceivedAt))
	end
	return 0
end

local function updateStatus()
	local refs = tradeRefs
	if not trade then
		refs.Status.Text = "No hay ningún intercambio activo. Elige un jugador en la pestaña Jugadores."
		refs.Main.Visible = false
		refs.Cancel.Visible = false
		return
	end
	refs.Main.Visible = true
	refs.Cancel.Visible = true
	local name = trade.Partner.Name
	local text, buttonText, buttonColor, enabled
	if trade.Phase == "Offer" then
		if trade.MyAccepted then
			text = ("Aceptado. Esperando a que %s acepte..."):format(name)
			buttonText, buttonColor, enabled = "Quitar aceptación", Color3.fromRGB(170, 120, 20), true
		else
			text = if trade.TheirAccepted then name .. " ya aceptó. Revisa la oferta y pulsa Aceptar." else "Esperando: añade objetos y pulsa Aceptar."
			buttonText, buttonColor, enabled = "Aceptar", GREEN, true
		end
	elseif trade.Phase == "Countdown" then
		text = ("Ambos aceptaron. Cuenta atrás: %d s (cualquier cambio la cancela)"):format(math.ceil(countdownLeft()))
		buttonText, buttonColor, enabled = "Quitar aceptación", Color3.fromRGB(170, 120, 20), true
	elseif trade.Phase == "Confirm" then
		if trade.MyConfirmed then
			text = ("Confirmado. Esperando confirmación de %s..."):format(name)
			buttonText, buttonColor, enabled = "Esperando...", GREY, false
		else
			text = if trade.TheirConfirmed then name .. " ya confirmó. Pulsa Confirmar para terminar." else "Pulsa Confirmar para completar el intercambio."
			buttonText, buttonColor, enabled = "Confirmar", GREEN, true
		end
	else
		text = "Completando intercambio y guardando..."
		buttonText, buttonColor, enabled = "Guardando...", GREY, false
	end
	refs.Status.Text = text
	refs.Main.Text = buttonText
	refs.Main.BackgroundColor3 = buttonColor
	refs.Main.Active = enabled
	refs.Cancel.Active = trade.Phase ~= "Executing"
	refs.Cancel.BackgroundColor3 = if trade.Phase ~= "Executing" then RED else GREY
	refs.TheirState.Text = if trade.Phase == "Confirm"
		then (if trade.TheirConfirmed then "Confirmado" else "Sin confirmar")
		else (if trade.TheirAccepted then "Aceptado" else "Esperando")
	refs.TheirState.TextColor3 = if (trade.Phase == "Confirm" and trade.TheirConfirmed) or (trade.Phase ~= "Confirm" and trade.TheirAccepted) then GREEN else Color3.fromRGB(200, 200, 90)
	refs.MyState.Text = if trade.Phase == "Confirm"
		then (if trade.MyConfirmed then "Confirmado" else "Sin confirmar")
		else (if trade.MyAccepted then "Aceptado" else "Esperando")
	refs.MyState.TextColor3 = if (trade.Phase == "Confirm" and trade.MyConfirmed) or (trade.Phase ~= "Confirm" and trade.MyAccepted) then GREEN else Color3.fromRGB(200, 200, 90)
end

local function rebuildTrade()
	local refs = tradeRefs
	clear(refs.MineList)
	clear(refs.TheirList)
	clear(refs.InvList)
	if not trade then
		refs.MineTitle.Text = "Tu oferta"
		refs.TheirTitle.Text = "Su oferta"
		refs.MineTotal.Text = ""
		refs.TheirTotal.Text = ""
		updateStatus()
		return
	end

	local locked = trade.Phase == "Executing"
	local offered = {}
	for i, item in trade.Mine do
		offered[item.Uid] = true
		addItemRow(refs.MineList, item, i, if locked then nil else "Quitar", RED, function()
			Remotes.getEvent("TradeAction"):FireServer("Remove", item.Uid)
		end)
	end
	for i, item in trade.Theirs do
		addItemRow(refs.TheirList, item, i)
	end
	refs.MineTitle.Text = ("Tu oferta (%d/%d)"):format(#trade.Mine, trade.MaxItems)
	refs.TheirTitle.Text = ("Oferta de %s (%d/%d)"):format(trade.Partner.Name, #trade.Theirs, trade.MaxItems)
	refs.MineTotal.Text = "Total: $" .. NumberFormat.format(totalIncome(trade.Mine)) .. "/s"
	refs.TheirTotal.Text = "Total: $" .. NumberFormat.format(totalIncome(trade.Theirs)) .. "/s"

	-- Tu inventario (los que no están ya en la oferta), de mayor a menor dinero/s
	local items = {}
	for uid, item in inventory do
		if not offered[uid] and Config.ItemById[item.ItemId] then
			table.insert(items, item)
		end
	end
	table.sort(items, function(a, b)
		local da, db = Config.ItemById[a.ItemId].Income, Config.ItemById[b.ItemId].Income
		if da ~= db then
			return da > db
		end
		return a.Uid < b.Uid
	end)
	-- Agrupados (mismo objeto y rareza) para no crear cientos de filas: "Añadir" ofrece uno del grupo cada vez
	local groups, order = {}, {}
	for _, item in items do
		local key = item.ItemId .. "|" .. item.Rarity
		local group = groups[key]
		if not group then
			group = { Uids = {}, Item = item }
			groups[key] = group
			table.insert(order, group)
		end
		table.insert(group.Uids, item.Uid)
	end
	for i, group in order do
		addItemRow(refs.InvList, group.Item, i, if locked then nil else "Añadir", GREEN, function()
			Remotes.getEvent("TradeAction"):FireServer("Add", group.Uids[1])
		end, #group.Uids)
	end
	updateStatus()
end

local function buildTradeView(view: Frame)
	local refs = tradeRefs
	-- Columnas: Tu oferta (izquierda) / Su oferta (derecha)
	for i, side in { "Mine", "Their" } do
		local x = if i == 1 then 0 else 0.5
		local title = makeLabel(view, "", UDim2.new(0.5, -10, 0, 22), UDim2.new(x, if i == 1 then 0 else 6, 0, 0), Color3.fromRGB(255, 220, 80), 15, Enum.Font.GothamBlack)
		local state = makeLabel(view, "", UDim2.new(0.5, -10, 0, 18), UDim2.new(x, if i == 1 then 0 else 6, 0, 22), Color3.new(1, 1, 1), 13)
		local list = makeScroll(view, UDim2.new(x, if i == 1 then 0 else 6, 0, 42), UDim2.new(0.5, -6, 0, 150))
		local total = makeLabel(view, "", UDim2.new(0.5, -10, 0, 18), UDim2.new(x, if i == 1 then 0 else 6, 0, 194), INCOME_COLOR, 13)
		refs[side .. "Title"], refs[side .. "List"], refs[side .. "Total"] = title, list, total
		refs[if i == 1 then "MyState" else "TheirState"] = state
	end

	makeLabel(view, "Tu inventario (pulsa Añadir)", UDim2.new(1, 0, 0, 20), UDim2.fromOffset(0, 216), Color3.fromRGB(255, 220, 80), 15, Enum.Font.GothamBlack)
	refs.InvList = makeScroll(view, UDim2.fromOffset(0, 238), UDim2.new(1, 0, 0, 120))

	refs.Status = makeLabel(view, "", UDim2.new(1, 0, 0, 40), UDim2.fromOffset(0, 362), Color3.new(1, 1, 1), 15)
	refs.Main = makeButton(view, "Aceptar", GREEN, UDim2.new(0.5, -6, 0, 40), UDim2.fromOffset(0, 406))
	refs.Cancel = makeButton(view, "Cancelar intercambio", RED, UDim2.new(0.5, -6, 0, 40), UDim2.new(0.5, 6, 0, 406))

	refs.Main.Activated:Connect(function()
		if not trade or not refs.Main.Active then
			return
		end
		local action
		if trade.Phase == "Offer" then
			action = if trade.MyAccepted then "Unaccept" else "Accept"
		elseif trade.Phase == "Countdown" then
			action = "Unaccept"
		elseif trade.Phase == "Confirm" then
			action = "Confirm"
		end
		if action then
			Remotes.getEvent("TradeAction"):FireServer(action)
		end
	end)
	refs.Cancel.Activated:Connect(function()
		if trade and trade.Phase ~= "Executing" then
			Remotes.getEvent("TradeAction"):FireServer("Cancel")
		end
	end)
end

-- ---------------------------------------------------------------------------
-- Solicitudes entrantes
-- ---------------------------------------------------------------------------

local function removeIncoming(userId: number)
	local info = incomingFrames[userId]
	if info then
		info.Frame:Destroy()
		incomingFrames[userId] = nil
	end
end

local function addIncoming(payload)
	removeIncoming(payload.FromUserId)
	local frame = Instance.new("Frame")
	frame.Size = UDim2.new(1, 0, 0, 84)
	frame.BackgroundColor3 = Color3.fromRGB(30, 30, 38)
	frame.Parent = requestsFrame
	Instance.new("UICorner").Parent = frame
	local label = makeLabel(frame, "", UDim2.new(1, -16, 0, 40), UDim2.fromOffset(8, 4), Color3.new(1, 1, 1), 15)
	local accept = makeButton(frame, "Aceptar", GREEN, UDim2.new(0.5, -12, 0, 32), UDim2.fromOffset(8, 46))
	local reject = makeButton(frame, "Rechazar", RED, UDim2.new(0.5, -12, 0, 32), UDim2.new(0.5, 4, 0, 46))
	local userId = payload.FromUserId
	accept.Activated:Connect(function()
		Remotes.getEvent("TradeRespond"):FireServer(userId, true)
		removeIncoming(userId)
	end)
	reject.Activated:Connect(function()
		Remotes.getEvent("TradeRespond"):FireServer(userId, false)
		removeIncoming(userId)
	end)
	incomingFrames[userId] = { Frame = frame, Label = label, Name = payload.FromName, ExpiresAt = os.clock() + payload.Seconds }
end

local function updateIncoming()
	for userId, info in incomingFrames do
		local left = info.ExpiresAt - os.clock()
		if left <= 0 then
			removeIncoming(userId)
		else
			info.Label.Text = ("%s quiere intercambiar objetos contigo (%d s)"):format(info.Name, math.ceil(left))
		end
	end
end

-- ---------------------------------------------------------------------------
-- Inicio
-- ---------------------------------------------------------------------------

local function refreshAll()
	if currentTab == "Players" then
		rebuildPlayers()
	elseif currentTab == "History" then
		rebuildHistory()
	end
	rebuildTrade()
end

local function updateButton()
	local reason = localBlockReason()
	sideEntry.setLocked(reason ~= nil)
end

function TradePanel.init(gui: ScreenGui)
	sideEntry = SideBar.add({ Name = "Trade", Icon = "🤝", Label = "Intercambio", Palette = Theme.Palette.Teal, Order = 6 })
	tradeButton = sideEntry.Button

	panel = Instance.new("Frame")
	panel.Name = "TradePanel"
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Position = UDim2.fromScale(0.5, 0.5)
	panel.Size = UDim2.fromOffset(640, 560)
	panel.Visible = false
	panel.Parent = gui
	PanelKit.decorate(panel, "Intercambios", Theme.Palette.Teal) -- cerrar la ventana no cancela el intercambio (usa Cancelar)

	tabs, views = {}, {}
	for i, info in { { "Players", "Jugadores" }, { "Trade", "Intercambio" }, { "History", "Historial" } } do
		local button = makeButton(panel, info[2], Color3.fromRGB(50, 50, 60), UDim2.fromOffset(140, 30), UDim2.fromOffset(12 + (i - 1) * 146, 52))
		tabs[info[1]] = button
		button.Activated:Connect(function()
			showTab(info[1])
			refreshAll()
		end)
	end
	local contentPos, contentSize = UDim2.fromOffset(12, 94), UDim2.new(1, -24, 1, -106)
	views.Players = makeScroll(panel, contentPos, contentSize)
	views.History = makeScroll(panel, contentPos, contentSize)
	views.Trade = Instance.new("Frame")
	views.Trade.Position = contentPos
	views.Trade.Size = contentSize
	views.Trade.BackgroundTransparency = 1
	views.Trade.Parent = panel
	buildTradeView(views.Trade)

	requestsFrame = Instance.new("Frame")
	requestsFrame.Name = "TradeRequests"
	requestsFrame.AnchorPoint = Vector2.new(1, 1)
	requestsFrame.Position = UDim2.new(1, -16, 1, -150)
	requestsFrame.Size = UDim2.fromOffset(300, 300)
	requestsFrame.BackgroundTransparency = 1
	requestsFrame.Parent = gui
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 6)
	layout.VerticalAlignment = Enum.VerticalAlignment.Bottom
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = requestsFrame

	showTab("Players")
	updateButton()

	tradeButton.Activated:Connect(function()
		local reason = localBlockReason()
		if reason and not trade then
			Toast.show(reason, "Error")
			return
		end
		panel.Visible = not panel.Visible
		if panel.Visible then
			showTab(if trade then "Trade" else "Players")
			refreshAll()
		end
	end)

	-- Eventos del servidor
	Remotes.getEvent("InventoryChanged").OnClientEvent:Connect(function(payload)
		if type(payload) == "table" then
			inventory = payload.Inventory
			if trade and panel.Visible then
				rebuildTrade()
			end
		end
	end)
	Remotes.getEvent("TradeHistoryChanged").OnClientEvent:Connect(function(list)
		if type(list) == "table" then
			history = list
			if panel.Visible and currentTab == "History" then
				rebuildHistory()
			end
		end
	end)
	Remotes.getEvent("TradeIncoming").OnClientEvent:Connect(function(payload)
		if type(payload) == "table" then
			addIncoming(payload)
		end
	end)
	Remotes.getEvent("TradeIncomingClear").OnClientEvent:Connect(removeIncoming)
	Remotes.getEvent("TradeState").OnClientEvent:Connect(function(payload)
		local wasTrading = trade ~= nil
		if type(payload) == "table" and payload.Active then
			trade = payload
			tradeReceivedAt = os.clock()
			if not wasTrading then
				for userId in incomingFrames do
					removeIncoming(userId)
				end
				panel.Visible = true
				showTab("Trade")
			end
			rebuildTrade()
		else
			trade = nil
			rebuildTrade()
			if currentTab == "Trade" then
				showTab("Players")
				refreshAll()
			end
		end
	end)

	-- Refrescos periódicos: cuenta atrás, caducidad de solicitudes, rebirths en leaderstats
	local function onPlayersChanged()
		updateButton()
		if panel.Visible and currentTab == "Players" then
			rebuildPlayers()
		end
	end
	Players.PlayerAdded:Connect(onPlayersChanged)
	Players.PlayerRemoving:Connect(function()
		task.defer(onPlayersChanged)
	end)
	task.spawn(function()
		local lastRebirths = -1
		local lastRoster = -1
		while true do
			updateIncoming()
			if trade and trade.Phase == "Countdown" then
				updateStatus()
			end
			local sum = 0
			for _, player in Players:GetPlayers() do
				sum += rebirthsOf(player) * (player.UserId % 97 + 1)
			end
			if sum ~= lastRoster or rebirthsOf(localPlayer) ~= lastRebirths then
				lastRoster, lastRebirths = sum, rebirthsOf(localPlayer)
				onPlayersChanged()
			end
			task.wait(0.25)
		end
	end)

	refreshAll()
end

return TradePanel
