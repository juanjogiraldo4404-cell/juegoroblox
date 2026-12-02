--!nonstrict
-- Developer Products (pociones) con MarketplaceService.ProcessReceipt.
--  * Idempotente: los PurchaseId concedidos se guardan en data.ProcessedReceipts (últimos 100).
--  * Perfil no cargado / jugador ausente -> NotProcessedYet (Roblox reintenta).
--  * Se concede, se registra el recibo y se GUARDA antes de devolver PurchaseGranted.
--    Si el guardado falla se devuelve NotProcessedYet; el reintento no vuelve a conceder (el recibo ya
--    está en memoria), solo repite el guardado.
-- Los Game Passes los gestiona PassService.

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local DataService = require(script.Parent.DataService)
local BoostService = require(script.Parent.BoostService)
local Sfx = require(script.Parent.Parent.Sfx)

local MonetizationService = {}

local notifyRemote = Remotes.getEvent("Notify")

local MAX_RECEIPTS = 100
local NOT_YET = Enum.ProductPurchaseDecision.NotProcessedYet
local GRANTED = Enum.ProductPurchaseDecision.PurchaseGranted

local inFlight = {} -- [PurchaseId texto] = true mientras se procesa (evita doble proceso concurrente)

-- Guarda el perfil. En perfiles temporales (Studio sin API) no se puede guardar: se da por bueno.
local function persist(player): boolean
	if not DataService.isPersistent(player) then
		warn("[MonetizationService] Perfil temporal: la compra no se guardará")
		return true
	end
	return DataService.saveNow(player)
end

local function processReceipt(info)
	local purchaseId = tostring(info.PurchaseId)
	local player = Players:GetPlayerByUserId(info.PlayerId)
	if not player then
		return NOT_YET
	end
	local data = DataService.get(player)
	if not data then
		return NOT_YET
	end
	if inFlight[purchaseId] then
		return NOT_YET
	end
	inFlight[purchaseId] = true

	local decision = NOT_YET
	local ok, err = pcall(function()
		if table.find(data.ProcessedReceipts, purchaseId) then
			-- Ya concedido: solo asegurarnos de que quedó guardado
			decision = if persist(player) then GRANTED else NOT_YET
			return
		end

		local product = Config.ProductById[info.ProductId]
		if not product then
			warn("[MonetizationService] ProductId desconocido: " .. tostring(info.ProductId))
			return
		end
		if not BoostService.addBoost(player, product.Boost, product.Minutes * 60) then
			return
		end

		table.insert(data.ProcessedReceipts, purchaseId)
		while #data.ProcessedReceipts > MAX_RECEIPTS do
			table.remove(data.ProcessedReceipts, 1)
		end
		notifyRemote:FireClient(player, { Text = "¡Compra completada: " .. product.Name .. "!", Kind = "Success" })
		Sfx.fire(player, "Purchase")
		decision = if persist(player) then GRANTED else NOT_YET
	end)
	inFlight[purchaseId] = nil
	if not ok then
		warn("[MonetizationService] Error procesando recibo " .. purchaseId .. ": " .. tostring(err))
		return NOT_YET
	end
	return decision
end

function MonetizationService.init()
	MarketplaceService.ProcessReceipt = processReceipt
end

return MonetizationService
