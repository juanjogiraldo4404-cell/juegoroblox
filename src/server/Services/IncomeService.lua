--!nonstrict
-- Parcela e ingresos: los objetos de data.PlotItems (lista de Uid) generan monedas/s mientras
-- el jugador está conectado. El loot nuevo va al inventario; el jugador lo coloca desde el panel.
-- data.Inventory = { [Uid] = { Uid, ItemId, Rarity, ZoneId } }

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local NumberFormat = require(ReplicatedStorage.Shared.NumberFormat)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local DataService = require(script.Parent.DataService)
local TrainingService = require(script.Parent.TrainingService)
local TradeLock = require(script.Parent.TradeLock)
local PassService = require(script.Parent.PassService)
local Events = require(script.Parent.Events)

local IncomeService = {}

-- Se dispara (player) cada vez que cambian inventario/parcela/espacios (PlotService repinta los pedestales)
local changedEvent = Instance.new("BindableEvent")
IncomeService.Changed = changedEvent.Event

local inventoryChanged = Remotes.getEvent("InventoryChanged")
local actionRemote = Remotes.getEvent("InventoryAction")
local notifyRemote = Remotes.getEvent("Notify")

local cashBindable = Instance.new("BindableEvent")
local cashEvent = { Fire = function(_, ...) cashBindable:Fire(...) end }
IncomeService.CashChanged = cashBindable.Event -- (player, PlotCash) cada segundo y al recoger

local cashHinted = {} -- [Player] = true si ya se le explicó cómo cobrar

local ACTION_COOLDOWN = 0.1
local lastAction = {} -- [Player] = os.clock()

-- Dinero/s de un objeto del inventario
local function itemIncome(item): number
	local def = item and Config.ItemById[item.ItemId]
	return def and def.Income or 0
end

-- Total de espacios: base + rebirths + pase de espacios
function IncomeService.getSlots(player, data): number
	local extra = if PassService.owns(player, "ExtraSlots") then Config.Passes.ExtraSlots.Extra else 0
	return Config.Plot.BaseSlots + Config.Plot.SlotsPerRebirth * data.Rebirths + extra
end

-- Dinero/s base (suma de los objetos colocados, sin multiplicadores)
function IncomeService.getBaseIncome(data): number
	local total = 0
	for _, uid in data.PlotItems do
		total += itemIncome(data.Inventory[uid])
	end
	return total
end

-- Bonus de amigos: cada amigo en el servidor suma Config.FriendBonus.PerFriend (hasta MaxFriends)
local friendCount = {} -- [Player] = número de amigos conectados

function IncomeService.getFriendMultiplier(player): number
	local fb = Config.FriendBonus
	local n = math.min(friendCount[player] or 0, fb.MaxFriends)
	return 1 + n * fb.PerFriend
end

-- Multiplicador total del dinero (pase x2, amigos, Índice)
function IncomeService.getMultiplier(player, data): number
	local mult = if PassService.owns(player, "MoneyX2") then Config.Passes.MoneyX2.Multiplier else 1
	return mult * IncomeService.getFriendMultiplier(player) * Config.getIndexMultiplier(data.Discovered)
end

-- Recoge el dinero acumulado en el pedestal de `uid`. Devuelve la cantidad (0 si no había).
function IncomeService.collect(player, uid: string): number
	local data = DataService.get(player)
	local cash = data and data.PlotCash
	local amount = cash and cash[uid]
	if not amount or amount < 1 then
		return 0
	end
	amount = math.floor(amount)
	cash[uid] -= amount
	data.Coins += amount
	TrainingService.syncStats(player)
	cashEvent:Fire(player, cash)
	return amount
end

-- Dinero/s real: base x multiplicadores (pase x2 Dinero, amigos, Índice). Es lo que se paga y se muestra.
function IncomeService.getIncomePerSecond(player, data): number
	local mult = if PassService.owns(player, "MoneyX2") then Config.Passes.MoneyX2.Multiplier else 1
	return IncomeService.getBaseIncome(data) * mult * IncomeService.getFriendMultiplier(player) * Config.getIndexMultiplier(data.Discovered)
end

-- Marca un objeto en el Índice. Si con él se completa una zona, avisa (+dinero/s).
function IncomeService.discover(player, data, itemId: string)
	data.Discovered = data.Discovered or {}
	if data.Discovered[itemId] then
		return
	end
	data.Discovered[itemId] = true
	local def = Config.ItemById[itemId]
	if def and def.Rarity ~= "Secreto" and Config.isIndexZoneComplete(data.Discovered, def.ZoneId) then
		notifyRemote:FireClient(player, {
			Text = ("📖 ¡Índice de %s completado! +%d%% de dinero para siempre"):format(Config.ZoneById[def.ZoneId].Name, math.floor(Config.Index.BonusPerZone * 100 + 0.5)),
			Kind = "Success",
		})
	end
end

-- Recalcula los amigos conectados de todos (IsFriendsWith hace una petición web: se cachea y se protege con pcall)
local friendCache = {} -- [Player] = { [userId] = bool }
local function recountFriends()
	local players = Players:GetPlayers()
	for _, a in players do
		friendCache[a] = friendCache[a] or {}
		local n = 0
		for _, b in players do
			if a ~= b then
				local known = friendCache[a][b.UserId]
				if known == nil then
					local ok, result = pcall(a.IsFriendsWith, a, b.UserId)
					known = ok and result == true
					friendCache[a][b.UserId] = known
					if friendCache[b] then
						friendCache[b][a.UserId] = known -- la amistad es mutua
					end
				end
				if known then
					n += 1
				end
			end
		end
		if friendCount[a] ~= n then
			local gained = n > (friendCount[a] or 0)
			friendCount[a] = n
			if gained then
				notifyRemote:FireClient(a, {
					Text = ("¡Bonus de amigos! +%d%% de dinero"):format(math.floor((IncomeService.getFriendMultiplier(a) - 1) * 100 + 0.5)),
					Kind = "Success",
				})
			end
			IncomeService.push(a)
		end
	end
end

function IncomeService.push(player)
	local data = DataService.get(player)
	if data then
		changedEvent:Fire(player)
		inventoryChanged:FireClient(player, {
			Inventory = data.Inventory,
			PlotItems = data.PlotItems,
			Slots = IncomeService.getSlots(player, data),
			IncomePerSecond = IncomeService.getIncomePerSecond(player, data),
			AutoSell = data.Settings and data.Settings.AutoSell or {},
			Discovered = data.Discovered or {},
		})
	end
end

local function indexInPlot(data, uid: string): number?
	return table.find(data.PlotItems, uid)
end

-- Coloca un objeto si existe, no está colocado y hay espacio. Devuelve true si se colocó.
function IncomeService.place(player, uid: string): boolean
	local data = DataService.get(player)
	if not data or not data.Inventory[uid] or indexInPlot(data, uid) then
		return false
	end
	if #data.PlotItems >= IncomeService.getSlots(player, data) then
		return false
	end
	table.insert(data.PlotItems, uid)
	IncomeService.push(player)
	return true
end

function IncomeService.unplace(player, uid: string): boolean
	local data = DataService.get(player)
	local index = data and indexInPlot(data, uid)
	if not data or not index then
		return false
	end
	table.remove(data.PlotItems, index)
	IncomeService.push(player)
	return true
end

-- Límite del inventario (protege el tamaño de los datos guardados): si se pasa de Config.Plot.MaxInventory, vende
-- automáticamente los objetos NO colocados que menos dinero dan (nunca `keepUid` ni durante un intercambio).
function IncomeService.enforceInventoryCap(player, data, keepUid: string?)
	local cap = Config.Plot.MaxInventory or 300
	if TradeLock.isLocked(player) then
		return
	end
	local count = 0
	for _ in data.Inventory do
		count += 1
	end
	if count <= cap then
		return
	end
	local candidates = {}
	for uid, item in data.Inventory do
		if uid ~= keepUid and not indexInPlot(data, uid) then
			table.insert(candidates, item)
		end
	end
	table.sort(candidates, function(a, b)
		return itemIncome(a) < itemIncome(b)
	end)
	local earned = 0
	for i = 1, math.min(count - cap, #candidates) do
		local item = candidates[i]
		earned += itemIncome(item) * Config.SellSeconds
		data.Inventory[item.Uid] = nil
	end
	if earned > 0 then
		data.Coins += earned
		notifyRemote:FireClient(player, {
			Text = ("Inventario lleno (%d): se vendió lo de menos valor por %s monedas"):format(cap, NumberFormat.format(earned)),
			Kind = "Info",
		})
		TrainingService.syncStats(player)
	end
end

-- Añade un objeto al inventario (no se coloca solo). Devuelve false (nunca queda colocado).
-- Rarezas que se pueden auto-vender (el Secreto nunca, para no perderlo por error)
local AUTO_SELLABLE = { Comun = true, Raro = true, Epico = true, Legendario = true, Mitico = true }
IncomeService.AutoSellable = AUTO_SELLABLE

-- Devuelve (colocado: false, vendidoPor: number?) — vendidoPor si se auto-vendió
function IncomeService.addItem(player, item): (boolean, number?)
	local data = DataService.get(player)
	if not data then
		return false
	end
	IncomeService.discover(player, data, item.ItemId)
	-- Auto-vender: si el jugador marcó esta rareza, se vende al instante y no entra al inventario
	local autoSell = data.Settings and data.Settings.AutoSell
	if autoSell and autoSell[item.Rarity] and AUTO_SELLABLE[item.Rarity] then
		local price = itemIncome(item) * Config.SellSeconds
		data.Coins += price
		TrainingService.syncStats(player)
		IncomeService.push(player)
		return false, price
	end
	-- El loot va al inventario: el jugador decide qué colocar en su parcela (panel de inventario)
	data.Inventory[item.Uid] = item
	IncomeService.enforceInventoryCap(player, data, item.Uid)
	IncomeService.push(player)
	return false, nil
end

-- Limpia datos corruptos: Uid colocados inexistentes/duplicados o por encima de los espacios.
-- Se ejecuta antes de conocer los pases del jugador, así que admite también los espacios del pase.
local function sanitize(data)
	local seen, clean = {}, {}
	local slots = Config.Plot.BaseSlots + Config.Plot.SlotsPerRebirth * data.Rebirths + Config.Passes.ExtraSlots.Extra
	for _, uid in data.PlotItems do
		if type(uid) == "string" and data.Inventory[uid] and not seen[uid] and #clean < slots then
			seen[uid] = true
			table.insert(clean, uid)
		end
	end
	data.PlotItems = clean
end

-- Vende un objeto del almacén (no colocado) por dinero/s x Config.SellSeconds
function IncomeService.sell(player, uid: string): boolean
	local data = DataService.get(player)
	local item = data and data.Inventory[uid]
	if not item or indexInPlot(data, uid) or TradeLock.isLocked(player) then
		return false
	end
	local price = itemIncome(item) * Config.SellSeconds
	data.Inventory[uid] = nil
	data.Coins += price
	local def = Config.ItemById[item.ItemId]
	notifyRemote:FireClient(player, {
		Text = ("Vendido %s por %s monedas"):format(def and def.Name or "objeto", NumberFormat.format(price)),
		Kind = "Success",
	})
	TrainingService.syncStats(player)
	IncomeService.push(player)
	return true
end

-- Llena la parcela con los objetos que más dinero dan: si un objeto del almacén da más que el peor colocado, se
-- intercambian. Una sola notificación al cliente al final. Devuelve cuántos objetos nuevos se colocaron.
function IncomeService.placeBest(player): number
	local data = DataService.get(player)
	if not data then
		return 0
	end
	local slots = IncomeService.getSlots(player, data)
	local all = {}
	for uid, item in data.Inventory do
		table.insert(all, { Uid = uid, Income = itemIncome(item) })
	end
	table.sort(all, function(a, b)
		if a.Income ~= b.Income then
			return a.Income > b.Income
		end
		return a.Uid < b.Uid
	end)
	local best = {}
	for i = 1, math.min(slots, #all) do
		best[all[i].Uid] = true
	end
	-- Mantiene en su pedestal los que siguen entre los mejores; los huecos se rellenan con los nuevos
	local kept, newPlot = {}, {}
	for _, uid in data.PlotItems do
		if best[uid] then
			kept[uid] = true
			table.insert(newPlot, uid)
		end
	end
	local added = 0
	for i = 1, math.min(slots, #all) do
		local uid = all[i].Uid
		if not kept[uid] then
			table.insert(newPlot, uid)
			added += 1
		end
	end
	data.PlotItems = newPlot
	IncomeService.push(player)
	return added
end

-- Vende TODOS los objetos del almacén iguales a `uid` (mismo objeto y rareza). Un solo aviso y una sola actualización.
function IncomeService.sellGroup(player, uid: string): number
	local data = DataService.get(player)
	local ref = data and data.Inventory[uid]
	if not ref or TradeLock.isLocked(player) then
		return 0
	end
	local count, price = 0, 0
	for otherUid, item in data.Inventory do
		if item.ItemId == ref.ItemId and item.Rarity == ref.Rarity and not indexInPlot(data, otherUid) then
			price += itemIncome(item) * Config.SellSeconds
			data.Inventory[otherUid] = nil
			count += 1
		end
	end
	if count > 0 then
		data.Coins += price
		local def = Config.ItemById[ref.ItemId]
		notifyRemote:FireClient(player, {
			Text = ("Vendidos %d x %s por %s monedas"):format(count, def and def.Name or "objeto", NumberFormat.format(price)),
			Kind = "Success",
		})
		TrainingService.syncStats(player)
		IncomeService.push(player)
	end
	return count
end

local function onAction(player, action, uid)
	if type(action) ~= "string" or type(uid) ~= "string" then
		return
	end
	local now = os.clock()
	if lastAction[player] and now - lastAction[player] < ACTION_COOLDOWN then
		return
	end
	lastAction[player] = now

	if action == "ToggleAutoSell" then
		local data = DataService.get(player)
		if not data or not AUTO_SELLABLE[uid] then
			return
		end
		data.Settings = data.Settings or {}
		data.Settings.AutoSell = data.Settings.AutoSell or {}
		local on = not data.Settings.AutoSell[uid]
		data.Settings.AutoSell[uid] = if on then true else nil
		IncomeService.push(player)
	elseif action == "PlaceBest" then
		if TradeLock.isLocked(player) then
			notifyRemote:FireClient(player, { Text = "No puedes cambiar la parcela durante un intercambio", Kind = "Error" })
			return
		end
		local added = IncomeService.placeBest(player)
		if added > 0 then
			Events.progress(player, "Place", added)
		end
		notifyRemote:FireClient(player, {
			Text = if added > 0 then ("Colocados %d objetos de los mejores"):format(added) else "Tu parcela ya tiene los mejores objetos",
			Kind = if added > 0 then "Success" else "Info",
		})
	elseif action == "Place" then
		if IncomeService.place(player, uid) then
			Events.progress(player, "Place", 1)
		else
			local data = DataService.get(player)
			if data and data.Inventory[uid] and not indexInPlot(data, uid) then
				notifyRemote:FireClient(player, { Text = "No hay espacio libre en la parcela", Kind = "Error" })
			end
		end
	elseif action == "Remove" then
		IncomeService.unplace(player, uid)
	elseif action == "SellGroup" then
		if TradeLock.isLocked(player) then
			notifyRemote:FireClient(player, { Text = "No puedes vender durante un intercambio", Kind = "Error" })
		elseif IncomeService.sellGroup(player, uid) == 0 then
			notifyRemote:FireClient(player, { Text = "Solo puedes vender objetos del almacén", Kind = "Error" })
		end
	elseif action == "Sell" then
		if TradeLock.isLocked(player) then
			notifyRemote:FireClient(player, { Text = "No puedes vender durante un intercambio", Kind = "Error" })
		elseif not IncomeService.sell(player, uid) then
			notifyRemote:FireClient(player, { Text = "Solo puedes vender objetos del almacén", Kind = "Error" })
		end
	end
end

function IncomeService.init()
	DataService.PlayerLoaded:Connect(function(player, data)
		sanitize(data)
		IncomeService.push(player)
	end)
	actionRemote.OnServerEvent:Connect(onAction)
	PassService.Changed:Connect(IncomeService.push) -- nuevos espacios / multiplicador de dinero
	Players.PlayerRemoving:Connect(function(player)
		lastAction[player] = nil
		cashHinted[player] = nil
		friendCount[player] = nil
		friendCache[player] = nil
		task.delay(1, recountFriends) -- cuando ya salió de la lista de jugadores
	end)
	DataService.PlayerLoaded:Connect(function()
		task.spawn(recountFriends)
	end)

	-- Cada segundo cada objeto colocado ACUMULA su dinero en su pedestal (data.PlotCash); el dueño lo recoge pisando el
	-- botón del pedestal (PlotService -> IncomeService.collect). Si un objeto deja la parcela, su dinero pendiente se
	-- cobra solo (no se pierde nada).
	local acc = 0
	RunService.Heartbeat:Connect(function(dt)
		acc += dt
		if acc < 1 then
			return
		end
		acc = math.min(acc - 1, 1)
		for _, player in Players:GetPlayers() do
			local data = DataService.get(player)
			if data then
				data.PlotCash = data.PlotCash or {}
				local cash = data.PlotCash
				local mult = IncomeService.getMultiplier(player, data)
				local placed = {}
				for _, uid in data.PlotItems do
					placed[uid] = true
					cash[uid] = (cash[uid] or 0) + itemIncome(data.Inventory[uid]) * mult
				end
				local refunded = 0
				for uid, amount in cash do
					if not placed[uid] then
						refunded += amount
						cash[uid] = nil
					end
				end
				if refunded > 0 then
					data.Coins += math.floor(refunded)
					TrainingService.syncStats(player)
				end
				cashEvent:Fire(player, cash)
				-- Aviso (una vez por sesión) de cómo se cobra el dinero acumulado
				if not cashHinted[player] then
					local pending = 0
					for _, amount in cash do
						pending += amount
					end
					if pending >= 20 then
						cashHinted[player] = true
						notifyRemote:FireClient(player, { Text = "💵 ¡Tus objetos generan dinero! Pisa el botón verde delante de cada pedestal para cobrarlo", Kind = "Success" })
					end
				end
			end
		end
	end)
end

return IncomeService
