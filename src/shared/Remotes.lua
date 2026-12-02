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
	Remotes.getEvent("TrainRep") -- cliente -> servidor: una repetición en la máquina de su parcela (sin argumentos)
	Remotes.getEvent("StatsChanged")
	Remotes.getEvent("SpeedChanged") -- servidor -> cliente: { WalkSpeed, Level } (velocidad por la máquina, para el HUD)
	Remotes.getEvent("BoostsChanged") -- servidor -> cliente: { [boost] = segundos restantes }
	Remotes.getEvent("ZoneStateChanged") -- servidor -> cliente: { DiscoveredZones }
	Remotes.getEvent("TeleportToZone") -- cliente -> servidor: zoneId
	Remotes.getEvent("AttackBoss") -- cliente -> servidor: zoneId del jefe
	Remotes.getEvent("BossDamage") -- servidor -> atacante: { ZoneId, Damage, Position, Killed } (número flotante)
	Remotes.getEvent("LootCinematic") -- servidor -> cliente: { Uid, ItemId, Rarity, ZoneId, Placed }
	Remotes.getEvent("ServerAnnouncement") -- servidor -> todos: { Text, Rarity }
	Remotes.getEvent("InventoryChanged") -- servidor -> cliente: { Inventory, PlotItems, Slots, IncomePerSecond }
	Remotes.getEvent("InventoryAction") -- cliente -> servidor: "Place" | "Remove" | "Sell", uid
	Remotes.getEvent("Notify") -- servidor -> cliente: { Text, Kind }
	Remotes.getEvent("CashCollected") -- servidor -> cliente: { Amount, Position } (recogiste el dinero de un pedestal)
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
	-- Tienda y pases
	Remotes.getEvent("PassesChanged") -- servidor -> cliente: { Owned = { [clavePase] = bool }, AutoTrain = bool (activado) }
	Remotes.getEvent("SetAutoTrain") -- cliente -> servidor: bool (solo con el pase)
	-- Retención
	Remotes.getEvent("DailyState") -- servidor -> cliente: { Streak, NextDay, CanClaim, SecondsUntil, Days = { { Day, Text } } }
	Remotes.getEvent("ClaimDaily") -- cliente -> servidor: sin argumentos
	Remotes.getEvent("PlaytimeState") -- servidor -> cliente: { Elapsed, Rewards = { { Minutes, Text, Claimed } } }
	Remotes.getEvent("ClaimPlaytime") -- cliente -> servidor: minutos de la recompensa
	Remotes.getEvent("RedeemCode") -- cliente -> servidor: texto del código (el resultado llega con Notify)
	Remotes.getEvent("MissionsChanged") -- servidor -> cliente: { SecondsUntilReset, List = { { Id, Text, Progress, Target, Claimed, RewardText } } }
	Remotes.getEvent("ClaimMission") -- cliente -> servidor: índice de la misión (1-3)
end

return Remotes
