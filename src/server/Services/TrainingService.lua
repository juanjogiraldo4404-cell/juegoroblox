--!nonstrict
-- Entrenamiento autoritativo: el cliente solo "pide" entrenar; el servidor decide.
-- Entrenar da SOLO fuerza; las monedas vienen de los objetos colocados (IncomeService).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local DataService = require(script.Parent.DataService)
local BoostService = require(script.Parent.BoostService)
local PassService = require(script.Parent.PassService)
local Events = require(script.Parent.Events)

local TrainingService = {}

local trainRemote = Remotes.getEvent("Train")
local autoTrainRemote = Remotes.getEvent("SetAutoTrain")
local statsChanged = Remotes.getEvent("StatsChanged")

local lastTrain = {} -- [Player] = os.clock() del último entrenamiento válido

-- Multiplicador por rebirth: 1 + bonus * rebirths
function TrainingService.getRebirthMultiplier(data): number
	return 1 + Config.Rebirth.StrengthBonusPerRebirth * data.Rebirths
end

-- Multiplicador de la máquina personal de la parcela (la única máquina del juego): se aplica SIEMPRE, en cualquier
-- parte del mapa (nivel 0 = x1).
function TrainingService.getPlotMachineMultiplier(data): number
	return Config.getPlotMachineMultiplier(data.PlotMachineLevel or 0)
end

-- Multiplicador total de fuerza = rebirth x máquina personal x boosts (punto único de extensión)
function TrainingService.getStrengthMultiplier(player, data): number
	local mult = TrainingService.getRebirthMultiplier(data) * TrainingService.getPlotMachineMultiplier(data)
	if BoostService.isActive(player, "StrengthX2") then
		mult *= Config.Boosts.StrengthX2.Multiplier
	end
	return mult
end

local function setupLeaderstats(player, data)
	local folder = Instance.new("Folder")
	folder.Name = "leaderstats"
	for statName, info in pairs(Config.Stats) do
		local value = Instance.new("NumberValue")
		value.Name = info.DisplayName
		value.Value = data[statName]
		value.Parent = folder
	end
	folder.Parent = player
end

local function updateLeaderstats(player, data)
	local folder = player:FindFirstChild("leaderstats")
	if not folder then
		return
	end
	for statName, info in pairs(Config.Stats) do
		local value = folder:FindFirstChild(info.DisplayName)
		if value then
			value.Value = data[statName]
		end
	end
end

-- Notifica al cliente; gained es nil en la sincronización inicial
local function pushStats(player, data, gained)
	statsChanged:FireClient(player, {
		Strength = data.Strength,
		Coins = data.Coins,
		Gained = gained,
	})
end

-- Un entrenamiento (clic manual o auto-entrenar): comparten el mismo rate limit del servidor
local function doTrain(player)
	local data = DataService.get(player)
	if not data then
		return
	end

	-- Rate limit en servidor
	local now = os.clock()
	local minGap = Config.Training.MinCooldown * Config.Training.CooldownTolerance
	if lastTrain[player] and now - lastTrain[player] < minGap then
		return
	end
	lastTrain[player] = now

	local gained = Config.Training.StrengthPerClick * TrainingService.getStrengthMultiplier(player, data)
	data.Strength += gained
	if data.Strength > data.MaxStrength then
		data.MaxStrength = data.Strength -- récord que sobrevive al rebirth (clasificación)
	end

	updateLeaderstats(player, data)
	pushStats(player, data, gained)
	Events.progress(player, "Train", 1)
end

-- Una repetición en la máquina de la parcela (la valida PlotService: distancia a SU máquina y ritmo). Da
-- Config.Training.RepStrength veces la fuerza de un clic. Devuelve la fuerza ganada.
function TrainingService.trainRep(player): number
	local data = DataService.get(player)
	if not data then
		return 0
	end
	local gained = Config.Training.StrengthPerClick * Config.Training.RepStrength * TrainingService.getStrengthMultiplier(player, data)
	data.Strength += gained
	if data.Strength > data.MaxStrength then
		data.MaxStrength = data.Strength
	end
	updateLeaderstats(player, data)
	pushStats(player, data, gained)
	Events.progress(player, "Train", 1)
	return gained
end

local function onSetAutoTrain(player, enabled)
	local data = DataService.get(player)
	if not data or type(enabled) ~= "boolean" then
		return
	end
	if enabled and not PassService.owns(player, "AutoTrain") then
		return
	end
	data.Settings.AutoTrain = enabled
	PassService.push(player)
end

-- Reenvía Fuerza/Monedas al cliente y leaderstats (para otros servicios que cambian datos)
function TrainingService.syncStats(player)
	local data = DataService.get(player)
	if data then
		updateLeaderstats(player, data)
		pushStats(player, data)
	end
end

function TrainingService.init()
	DataService.PlayerLoaded:Connect(function(player, data)
		setupLeaderstats(player, data)
		pushStats(player, data)
	end)
	trainRemote.OnServerEvent:Connect(doTrain)
	autoTrainRemote.OnServerEvent:Connect(onSetAutoTrain)
	-- Auto-entrenar: mismo ritmo (y mismo rate limit en doTrain) que el clic manual más rápido
	local acc = 0
	RunService.Heartbeat:Connect(function(dt)
		acc += dt
		if acc < Config.Training.MinCooldown then
			return
		end
		acc = 0
		for _, player in Players:GetPlayers() do
			local data = DataService.get(player)
			if data and data.Settings.AutoTrain and PassService.owns(player, "AutoTrain") then
				doTrain(player)
			end
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		lastTrain[player] = nil
	end)
end

return TrainingService
