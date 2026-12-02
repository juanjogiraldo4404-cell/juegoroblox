--!nonstrict
-- Parcela e ingresos: los objetos de data.PlotItems (lista de Uid) generan monedas/s mientras
-- el jugador está conectado. Un objeto nuevo se coloca solo si hay hueco; si no, queda en el almacén.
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

-- Dinero/s real: base x multiplicadores permanentes (pase x2 Dinero). Es lo que se paga y se muestra.
function IncomeService.getIncomePerSecond(player, data): number
	local mult = if PassService.owns(player, "MoneyX2") then Config.Passes.MoneyX2.Multiplier else 1
	return IncomeService.getBaseIncome(data) * mult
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

-- Añade un objeto al inventario y lo coloca automáticamente si hay hueco. Devuelve true si quedó colocado.
function IncomeService.addItem(player, item): boolean
	local data = DataService.get(player)
	if not data then
		return false
	end
	data.Inventory[item.Uid] = item
	local placed = IncomeService.place(player, item.Uid)
	if not placed then
		IncomeService.push(player)
	end
	return placed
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

local function onAction(player, action, uid)
	if type(action) ~= "string" or type(uid) ~= "string" then
		return
	end
	local now = os.clock()
	if lastAction[player] and now - lastAction[player] < ACTION_COOLDOWN then
		return
	end
	lastAction[player] = now

	if action == "Place" then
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
	end)

	-- Pago cada segundo (solo jugadores conectados con datos cargados)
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
				local income = IncomeService.getIncomePerSecond(player, data)
				if income > 0 then
					data.Coins += income
					TrainingService.syncStats(player)
				end
			end
		end
	end)
end

return IncomeService
