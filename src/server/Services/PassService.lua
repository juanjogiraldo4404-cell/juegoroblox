--!nonstrict
-- Game Passes: propiedad cacheada por jugador (UserOwnsGamePassAsync se consulta una vez al entrar y
-- se actualiza con PromptGamePassPurchaseFinished). Con id 0 el pase no existe (nadie lo tiene).
-- Otros servicios consultan PassService.owns(player, clave) y escuchan PassService.Changed.

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local DataService = require(script.Parent.DataService)

local PassService = {}

local passesChanged = Remotes.getEvent("PassesChanged")
local notifyRemote = Remotes.getEvent("Notify")

local changedEvent = Instance.new("BindableEvent")
PassService.Changed = changedEvent.Event -- (player, claveDelPase)

local owned = {} -- [Player] = { [clave] = true }

function PassService.owns(player, key: string): boolean
	local set = owned[player]
	return set ~= nil and set[key] == true
end

-- Envía al cliente los pases poseídos y si el auto-entrenar está activado
function PassService.push(player)
	local set = owned[player]
	local data = DataService.get(player)
	if not set or not data then
		return
	end
	local ownedCopy = {}
	for _, key in Config.Passes.Order do
		ownedCopy[key] = set[key] == true
	end
	passesChanged:FireClient(player, {
		Owned = ownedCopy,
		AutoTrain = ownedCopy.AutoTrain and data.Settings.AutoTrain == true,
	})
end

local function queryOwnership(player, passId: number): boolean?
	for attempt = 1, 3 do
		local ok, result = pcall(function()
			return MarketplaceService:UserOwnsGamePassAsync(player.UserId, passId)
		end)
		if ok then
			return result == true
		end
		warn(("[PassService] UserOwnsGamePassAsync falló (%s, intento %d): %s"):format(player.Name, attempt, tostring(result)))
		task.wait(2 * attempt)
		if not player.Parent then
			return nil
		end
	end
	return nil
end

local function loadPlayer(player)
	local set = {}
	owned[player] = set
	for _, key in Config.Passes.Order do
		local pass = Config.Passes[key]
		if pass.Id ~= 0 then
			local result = queryOwnership(player, pass.Id)
			if not player.Parent then
				return
			end
			if result then
				set[key] = true
				changedEvent:Fire(player, key)
			end
		end
	end
	PassService.push(player)
end

local function onPurchaseFinished(player, passId: number, wasPurchased: boolean)
	local key = Config.PassById[passId]
	if not key or not wasPurchased or not owned[player] then
		return
	end
	if not owned[player][key] then
		owned[player][key] = true
		notifyRemote:FireClient(player, { Text = "¡Pase activado: " .. Config.Passes[key].Name .. "!", Kind = "Success" })
		changedEvent:Fire(player, key)
	end
	PassService.push(player)
end

function PassService.init()
	-- Se consulta cuando el perfil está cargado (así push() ya puede leer Settings)
	DataService.PlayerLoaded:Connect(function(player)
		task.spawn(loadPlayer, player)
	end)
	MarketplaceService.PromptGamePassPurchaseFinished:Connect(onPurchaseFinished)
	Players.PlayerRemoving:Connect(function(player)
		owned[player] = nil
	end)
end

return PassService
