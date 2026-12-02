--!nonstrict
-- Concede recompensas { CoinsScale, Boost, BoostMinutes } (diaria, tiempo jugado, misiones, códigos).
-- Monedas = MoneyBase de la zona más alta descubierta x CoinsScale.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local NumberFormat = require(ReplicatedStorage.Shared.NumberFormat)
local DataService = require(script.Parent.DataService)
local BoostService = require(script.Parent.BoostService)
local TrainingService = require(script.Parent.TrainingService)
local Sfx = require(script.Parent.Parent.Sfx)

local RewardService = {}

-- MoneyBase de la zona más alta descubierta
function RewardService.getZoneMoneyBase(data): number
	for index = #Config.Zones, 1, -1 do
		local zone = Config.Zones[index]
		if data.DiscoveredZones[zone.Id] then
			return zone.MoneyBase
		end
	end
	return Config.Zones[1].MoneyBase
end

function RewardService.getCoins(data, reward): number
	if not reward.CoinsScale then
		return 0
	end
	return math.floor(RewardService.getZoneMoneyBase(data) * reward.CoinsScale)
end

-- Texto legible: "5K monedas + Poción x2 Fuerza 5 min"
function RewardService.describe(data, reward): string
	local parts = {}
	local coins = RewardService.getCoins(data, reward)
	if coins > 0 then
		table.insert(parts, NumberFormat.format(coins) .. " monedas")
	end
	if reward.Boost then
		table.insert(parts, ("%s %d min"):format(Config.Boosts[reward.Boost].DisplayName, reward.BoostMinutes))
	end
	return table.concat(parts, " + ")
end

-- Entrega la recompensa. Devuelve true si se entregó.
function RewardService.give(player, reward): boolean
	local data = DataService.get(player)
	if not data then
		return false
	end
	local coins = RewardService.getCoins(data, reward)
	if coins > 0 then
		data.Coins += coins
		TrainingService.syncStats(player)
	end
	if reward.Boost then
		BoostService.addBoost(player, reward.Boost, reward.BoostMinutes * 60)
	end
	Sfx.fire(player, "Purchase")
	return true
end

return RewardService
