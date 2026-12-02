--!nonstrict
-- Códigos canjeables (Config.Retention.Codes): una vez por jugador (data.RedeemedCodes), con caducidad opcional.
-- El resultado se comunica con el Remote Notify.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local DataService = require(script.Parent.DataService)
local RewardService = require(script.Parent.RewardService)

local CodeService = {}

local redeemRemote = Remotes.getEvent("RedeemCode")
local notifyRemote = Remotes.getEvent("Notify")

local MAX_LENGTH = 32
local lastAttempt = {} -- [Player] = os.clock()

local function notify(player, text: string, kind: string)
	notifyRemote:FireClient(player, { Text = text, Kind = kind })
end

local function onRedeem(player, text)
	local data = DataService.get(player)
	if not data or type(text) ~= "string" then
		return
	end
	local now = os.clock()
	if lastAttempt[player] and now - lastAttempt[player] < Config.Retention.CodeCooldown then
		notify(player, "Espera un momento antes de probar otro código", "Error")
		return
	end
	lastAttempt[player] = now

	local code = string.upper((text:gsub("^%s+", ""):gsub("%s+$", "")))
	if code == "" or #code > MAX_LENGTH then
		notify(player, "Código no válido", "Error")
		return
	end
	local entry = Config.Retention.Codes[code]
	if not entry then
		notify(player, "Código no válido", "Error")
		return
	end
	if entry.Expires and os.time() >= entry.Expires then
		notify(player, "Este código ha caducado", "Error")
		return
	end
	if data.RedeemedCodes[code] then
		notify(player, "Ya canjeaste este código", "Error")
		return
	end

	data.RedeemedCodes[code] = true -- antes de entregar: sin doble canje
	RewardService.give(player, entry.Reward)
	notify(player, ("Código %s canjeado: %s"):format(code, RewardService.describe(data, entry.Reward)), "Success")
end

function CodeService.init()
	redeemRemote.OnServerEvent:Connect(onRedeem)
	Players.PlayerRemoving:Connect(function(player)
		lastAttempt[player] = nil
	end)
end

return CodeService
