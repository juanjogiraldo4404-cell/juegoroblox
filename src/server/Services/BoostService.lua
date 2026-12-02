--!nonstrict
-- Pociones que se pausan al salir: data.Boosts[nombre] = segundos restantes.
-- Solo se descuenta tiempo mientras el jugador está conectado; al salir se guarda lo restante.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local DataService = require(script.Parent.DataService)

local BoostService = {}

local boostsChanged = Remotes.getEvent("BoostsChanged")
local notifyRemote = Remotes.getEvent("Notify")

local TICK = 1 -- segundos entre descuentos

local function snapshot(data)
	local result = {}
	for name in pairs(Config.Boosts) do
		result[name] = math.max(0, data.Boosts[name] or 0)
	end
	return result
end

local function push(player)
	local data = DataService.get(player)
	if data then
		boostsChanged:FireClient(player, snapshot(data))
	end
end

function BoostService.getRemaining(player, boostName: string): number
	local data = DataService.get(player)
	if not data then
		return 0
	end
	local value = data.Boosts[boostName]
	return type(value) == "number" and math.max(0, value) or 0
end

function BoostService.isActive(player, boostName: string): boolean
	return BoostService.getRemaining(player, boostName) > 0
end

-- Añade segundos al boost (se suma si ya estaba activo). Devuelve true si se aplicó.
function BoostService.addBoost(player, boostName: string, seconds: number): boolean
	local data = DataService.get(player)
	if not data or not Config.Boosts[boostName] then
		return false
	end
	if type(seconds) ~= "number" or seconds ~= seconds or seconds <= 0 or seconds == math.huge then
		return false
	end
	data.Boosts[boostName] = BoostService.getRemaining(player, boostName) + seconds
	push(player)
	return true
end

-- Descuenta `elapsed` segundos de los boosts activos de cada jugador conectado
local function step(elapsed: number)
	for _, player in Players:GetPlayers() do
		local data = DataService.get(player)
		if data then
			local changed = false
			for name in pairs(Config.Boosts) do
				local value = data.Boosts[name]
				if type(value) == "number" and value > 0 then
					value -= elapsed
					if value <= 0 then
						value = 0
						changed = true
						notifyRemote:FireClient(player, {
							Text = Config.Boosts[name].DisplayName .. " terminada",
							Kind = "Info",
						})
					end
					data.Boosts[name] = value
				end
			end
			if changed then
				push(player)
			end
		end
	end
end

function BoostService.init()
	DataService.PlayerLoaded:Connect(push)

	local acc = 0
	RunService.Heartbeat:Connect(function(dt)
		acc += dt
		if acc >= TICK then
			local elapsed = acc
			acc = 0
			step(elapsed)
		end
	end)
end

return BoostService
