--!nonstrict
-- Rebirth autoritativo. El rebirth n (n = data.Rebirths) exige monedas, fuerza mínima y haber
-- derrotado al jefe de la zona min(n+1, 6) (ver Config.getRebirthRequirements).
-- Reinicia Fuerza, Monedas y máquinas (vuelve a Playa_1); mantiene objetos, inventario, zonas y mascotas.
-- Da +1 Rebirths (multiplicador permanente de fuerza y +espacios en la parcela).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local DataService = require(script.Parent.DataService)
local TrainingService = require(script.Parent.TrainingService)
local IncomeService = require(script.Parent.IncomeService)
local SpeedService = require(script.Parent.SpeedService)
local ZoneService = require(script.Parent.ZoneService)
local TradeLock = require(script.Parent.TradeLock)

local RebirthService = {}

local rebirthRemote = Remotes.getEvent("Rebirth")
local stateRemote = Remotes.getEvent("RebirthStateChanged")
local completedRemote = Remotes.getEvent("RebirthCompleted")
local notifyRemote = Remotes.getEvent("Notify")

local COOLDOWN = 2
local lastRebirth = {} -- [Player] = os.clock()

local function notify(player, text: string, kind: string)
	notifyRemote:FireClient(player, { Text = text, Kind = kind })
end

function RebirthService.pushState(player)
	local data = DataService.get(player)
	if data then
		stateRemote:FireClient(player, { Rebirths = data.Rebirths, BossesDefeated = data.BossesDefeated })
	end
end

-- Registra un jefe derrotado (lo llama BossService)
function RebirthService.markBossDefeated(player, zoneId: string)
	local data = DataService.get(player)
	if not data or data.BossesDefeated[zoneId] then
		return
	end
	data.BossesDefeated[zoneId] = true
	RebirthService.pushState(player)
end

-- Devuelve true si cumple todos los requisitos; si no, false y el motivo
function RebirthService.check(data): (boolean, string?)
	local req = Config.getRebirthRequirements(data.Rebirths)
	if not data.BossesDefeated[req.BossZoneId] then
		return false, "Debes derrotar a " .. Config.BossByZoneId[req.BossZoneId].Name
	end
	if data.Strength < req.Strength then
		return false, "Fuerza insuficiente"
	end
	if data.Coins < req.Coins then
		return false, "Monedas insuficientes"
	end
	return true, nil
end

local function onRebirth(player)
	local data = DataService.get(player)
	if not data then
		return
	end
	local now = os.clock()
	if lastRebirth[player] and now - lastRebirth[player] < COOLDOWN then
		return
	end
	lastRebirth[player] = now

	if TradeLock.isLocked(player) then
		notify(player, "No puedes hacer rebirth durante un intercambio", "Error")
		return
	end

	local ok, reason = RebirthService.check(data)
	if not ok then
		notify(player, "No puedes hacer rebirth: " .. reason, "Error")
		return
	end

	data.Rebirths += 1
	data.Strength = 0
	data.Coins = Config.World.StartingCoins -- para poder volver a mejorar las máquinas (que se reinician)
	data.PlotCash = {} -- el dinero sin recoger también se reinicia
	data.PlotMachineLevel = 0 -- las máquinas personales también se reinician (IncomeService.push repinta la parcela)
	data.SpeedMachineLevel = 0

	TrainingService.syncStats(player)
	SpeedService.apply(player) -- vuelve a la velocidad base
	ZoneService.pushState(player)
	IncomeService.push(player) -- nuevos espacios (también repinta la parcela)
	RebirthService.pushState(player)
	ZoneService.teleportToStart(player, Config.DefaultZoneId)
	completedRemote:FireClient(player, { Rebirths = data.Rebirths })
	notify(player, ("¡Rebirth %d! +%d espacios en tu parcela"):format(data.Rebirths, Config.Plot.SlotsPerRebirth), "Success")
end

function RebirthService.init()
	DataService.PlayerLoaded:Connect(RebirthService.pushState)
	rebirthRemote.OnServerEvent:Connect(onRebirth)
	Players.PlayerRemoving:Connect(function(player)
		lastRebirth[player] = nil
	end)
end

return RebirthService
