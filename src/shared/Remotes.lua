--!strict
-- Crea (servidor) u obtiene (cliente) los remotes dentro de ReplicatedStorage/Remotes.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Remotes = {}

local FOLDER_NAME = "Remotes"

local function getFolder(): Instance
	local folder = ReplicatedStorage:FindFirstChild(FOLDER_NAME)
	if folder then
		return folder
	end
	if RunService:IsServer() then
		folder = Instance.new("Folder")
		folder.Name = FOLDER_NAME
		folder.Parent = ReplicatedStorage
		return folder
	end
	return ReplicatedStorage:WaitForChild(FOLDER_NAME)
end

local function getRemote(name: string, className: string): Instance
	local folder = getFolder()
	local remote = folder:FindFirstChild(name)
	if remote then
		return remote
	end
	if RunService:IsServer() then
		remote = Instance.new(className)
		remote.Name = name
		remote.Parent = folder
		return remote
	end
	return folder:WaitForChild(name)
end

function Remotes.getEvent(name: string): RemoteEvent
	return getRemote(name, "RemoteEvent") :: RemoteEvent
end

function Remotes.getFunction(name: string): RemoteFunction
	return getRemote(name, "RemoteFunction") :: RemoteFunction
end

-- Remotes (el servidor los crea al requerir el módulo)
if RunService:IsServer() then
	Remotes.getEvent("Train")
	Remotes.getEvent("StatsChanged")
	Remotes.getEvent("BoostsChanged") -- servidor -> cliente: { [boost] = segundos restantes }
	Remotes.getEvent("ZoneStateChanged") -- servidor -> cliente: { DiscoveredZones, UnlockedMachines, CurrentMachine }
	Remotes.getEvent("TeleportToZone") -- cliente -> servidor: zoneId
	Remotes.getEvent("AttackBoss") -- cliente -> servidor: zoneId del jefe
	Remotes.getEvent("LootCinematic") -- servidor -> cliente: { Uid, ItemId, Rarity, ZoneId, Placed }
	Remotes.getEvent("ServerAnnouncement") -- servidor -> todos: { Text, Rarity }
	Remotes.getEvent("InventoryChanged") -- servidor -> cliente: { Inventory, PlotItems, Slots, IncomePerSecond }
	Remotes.getEvent("InventoryAction") -- cliente -> servidor: "Place" | "Remove" | "Sell", uid
	Remotes.getEvent("Notify") -- servidor -> cliente: { Text, Kind }
	Remotes.getEvent("Sfx") -- servidor -> cliente: clave de Config.Sounds
	Remotes.getEvent("TeleportToPlot") -- cliente -> servidor: sin argumentos
	Remotes.getEvent("Rebirth") -- cliente -> servidor: sin argumentos (el servidor valida todo)
	Remotes.getEvent("RebirthStateChanged") -- servidor -> cliente: { Rebirths, BossesDefeated }
	Remotes.getEvent("RebirthCompleted") -- servidor -> cliente: { Rebirths }
	-- Intercambios
	Remotes.getEvent("TradeRequest") -- cliente -> servidor: userId del jugador destino
	Remotes.getEvent("TradeRespond") -- cliente -> servidor: userId del solicitante, aceptar (bool)
	Remotes.getEvent("TradeAction") -- cliente -> servidor: "Add" | "Remove" (uid), "Accept" | "Unaccept" | "Confirm" | "Cancel"
	Remotes.getEvent("TradeIncoming") -- servidor -> cliente: { FromUserId, FromName, Seconds }
	Remotes.getEvent("TradeIncomingClear") -- servidor -> cliente: userId del solicitante (caducó/cancelada)
	Remotes.getEvent("TradeState") -- servidor -> cliente: { Active = false } o el estado completo de la ventana
	Remotes.getEvent("TradeHistoryChanged") -- servidor -> cliente: lista de últimos trades
end

return Remotes
