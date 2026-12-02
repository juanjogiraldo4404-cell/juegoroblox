--!nonstrict
-- Tiradas de botín: rareza con probabilidades (+suerte), objeto temático de la zona,
-- instancia única {Uid, ItemId, Rarity, ZoneId} añadida al inventario (colocada si hay hueco).

local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local BoostService = require(script.Parent.BoostService)
local IncomeService = require(script.Parent.IncomeService)

local LootService = {}

local lootCinematic = Remotes.getEvent("LootCinematic")
local rng = Random.new()

-- Elige una rareza según Config.getRarityChances(luck)
function LootService.rollRarity(luck: boolean): string
	local chances = Config.getRarityChances(luck)
	local roll = rng:NextNumber()
	local acc = 0
	for _, rarityId in Config.Rarities.Order do
		acc += chances[rarityId]
		if roll < acc then
			return rarityId
		end
	end
	return "Comun" -- por redondeo
end

-- Una tirada para el jugador: crea el objeto, lo guarda y lanza la cinemática.
-- Devuelve la instancia de objeto y si quedó colocada (nil si no hay datos).
function LootService.grant(player, zoneId: string)
	local pools = Config.ItemsByZoneRarity[zoneId]
	if not pools then
		return nil
	end
	local luck = BoostService.isActive(player, "LuckX2")
	local rarity = LootService.rollRarity(luck)
	local pool = pools[rarity]
	local def = pool[rng:NextInteger(1, #pool)]

	local item = {
		Uid = HttpService:GenerateGUID(false),
		ItemId = def.Id,
		Rarity = rarity,
		ZoneId = zoneId,
	}
	local placed = IncomeService.addItem(player, item)
	lootCinematic:FireClient(player, {
		Uid = item.Uid,
		ItemId = item.ItemId,
		Rarity = rarity,
		ZoneId = zoneId,
		Placed = placed,
	})
	return item, placed
end

return LootService
