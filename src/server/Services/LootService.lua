--!nonstrict
-- Tiradas de botín: rareza con probabilidades (+suerte), objeto temático de la zona,
-- instancia única {Uid, ItemId, Rarity, ZoneId} añadida al inventario (colocada si hay hueco).

local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local BoostService = require(script.Parent.BoostService)
local IncomeService = require(script.Parent.IncomeService)
local PassService = require(script.Parent.PassService)
local Events = require(script.Parent.Events)

local LootService = {}

local lootCinematic = Remotes.getEvent("LootCinematic")
local rng = Random.new()

-- Elige una rareza según Config.getRarityChances(luck, luckPlus)
function LootService.rollRarity(luck: boolean, luckPlus: boolean?): string
	local chances = Config.getRarityChances(luck, luckPlus)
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
	local rarity = LootService.rollRarity(luck, PassService.owns(player, "LuckPlus"))
	local pool = pools[rarity]
	local def = pool[rng:NextInteger(1, #pool)]

	local item = {
		Uid = HttpService:GenerateGUID(false),
		ItemId = def.Id,
		Rarity = rarity,
		ZoneId = zoneId,
	}
	local placed, soldFor = IncomeService.addItem(player, item)
	lootCinematic:FireClient(player, {
		Uid = item.Uid,
		ItemId = item.ItemId,
		Rarity = rarity,
		ZoneId = zoneId,
		Placed = placed,
		SoldFor = soldFor, -- número si se auto-vendió
	})
	if Config.Rarities[rarity].CinematicLevel >= 2 then -- Épico o superior (misiones)
		Events.progress(player, "Epic", 1)
	end
	return item, placed
end

return LootService
