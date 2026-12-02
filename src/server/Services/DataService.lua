--!nonstrict
-- Persistencia con DataStoreService (ProfileStore no disponible).
-- Formato guardado: { Version, Data, Lock = { JobId, Time } }
-- Session locking simple: un servidor solo escribe si no hay lock ajeno vigente.

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

local DataService = {}

local CURRENT_VERSION = 11

local function defaultBoosts()
	local boosts = {}
	for name in pairs(Config.Boosts) do
		boosts[name] = 0
	end
	return boosts
end

local function defaultProfile()
	return {
		Version = CURRENT_VERSION,
		Strength = 0,
		Coins = Config.World.StartingCoins, -- alcanzan para la primera mejora de cada máquina (fuerza 100, velocidad 50)
		Rebirths = 0,
		Inventory = {}, -- { [Uid] = { Uid, ItemId, Rarity, ZoneId } }
		PlotItems = {}, -- lista de Uid colocados (generan dinero/s)
		TradeHistory = {}, -- últimos trades (más reciente primero): { Time, PartnerUserId, PartnerName, Gave, Received }
		BossesDefeated = {}, -- { [zoneId] = true } jefes derrotados (requisito de rebirth)
		Boosts = defaultBoosts(), -- { [nombre] = segundos restantes } (solo descuenta con el jugador conectado)
		DiscoveredZones = { [Config.DefaultZoneId] = true }, -- se descubren al derrotar al jefe de la anterior
		-- Fase 6-7
		ProcessedReceipts = {}, -- últimos PurchaseId (texto) de Developer Products ya concedidos (idempotencia)
		Settings = { AutoTrain = false }, -- AutoTrain solo se respeta con el pase
		MaxStrength = 0, -- mayor Fuerza alcanzada (no se pierde al hacer rebirth); clasificación
		Daily = { Streak = 0, LastClaim = 0 }, -- Streak = último día (1-7) cobrado; LastClaim = os.time() del cobro
		RedeemedCodes = {}, -- { [CODIGO] = true }
		PlotMachineLevel = 0, -- nivel de la máquina personal de la parcela, la única máquina (se reinicia con el rebirth)
		SpeedMachineLevel = 0, -- nivel de la máquina de velocidad (cinta) de la parcela (se reinicia con el rebirth)
		PlotCash = {}, -- { [Uid] = dinero acumulado en el pedestal } (se recoge pisando su botón)
		Discovered = {}, -- { [ItemId] = true } objetos encontrados alguna vez (Índice)
		Missions = { Day = 0, List = {} }, -- Day = día UTC (os.time() // 86400); List = { { Id, Progress, Claimed } }
	}
end

-- Migraciones: [versionOrigen] = función que sube los datos a versionOrigen + 1
local migrations = {
	-- v1 -> v2: Boosts pasa de timestamp de expiración a segundos restantes
	[1] = function(data)
		local boosts = defaultBoosts()
		for name, expires in pairs(data.Boosts or {}) do
			if type(expires) == "number" then
				boosts[name] = math.max(0, expires - os.time())
			end
		end
		data.Boosts = boosts
	end,
	-- v2 -> v3: zonas (las máquinas de zona ya no existen; las limpia la migración 8 -> 9)
	[2] = function(data)
		data.UnlockedZones = { [Config.DefaultZoneId] = true }
	end,
	-- v3 -> v4: UnlockedZones pasa a DiscoveredZones; inventario y parcela garantizados
	[3] = function(data)
		local discovered = data.UnlockedZones or {}
		discovered[Config.DefaultZoneId] = true
		data.DiscoveredZones = discovered
		data.UnlockedZones = nil
		data.Inventory = data.Inventory or {}
		data.PlotItems = data.PlotItems or {}
	end,
	-- v4 -> v5: BossesDefeated (se deduce de las zonas descubiertas: zona i+1 descubierta => jefe i derrotado)
	[4] = function(data)
		local defeated = {}
		local discovered = data.DiscoveredZones or {}
		for index, zone in Config.Zones do
			local nextZone = Config.Zones[index + 1]
			if nextZone and discovered[nextZone.Id] then
				defeated[zone.Id] = true
			end
		end
		data.BossesDefeated = defeated
		data.Rebirths = data.Rebirths or 0
	end,
	-- v5 -> v6: historial de intercambios
	[5] = function(data)
		data.TradeHistory = data.TradeHistory or {}
	end,
	-- v6 -> v7: monetización y retención (recibos, ajustes, récord de fuerza, racha, códigos, misiones)
	[6] = function(data)
		data.ProcessedReceipts = data.ProcessedReceipts or {}
		data.Settings = data.Settings or { AutoTrain = false }
		data.MaxStrength = math.max(data.MaxStrength or 0, data.Strength or 0)
		data.Daily = data.Daily or { Streak = 0, LastClaim = 0 }
		data.RedeemedCodes = data.RedeemedCodes or {}
		data.Missions = data.Missions or { Day = 0, List = {} }
	end,
	-- v7 -> v8: máquina personal de la parcela
	[7] = function(data)
		data.PlotMachineLevel = data.PlotMachineLevel or 0
	end,
	-- v8 -> v9: se eliminan las máquinas de las zonas (solo queda la máquina personal de la parcela)
	[8] = function(data)
		data.UnlockedMachines = nil
		data.CurrentMachine = nil
		data.PlotMachineLevel = math.clamp(math.floor(data.PlotMachineLevel or 0), 0, Config.PlotMachine.MaxLevel)
	end,
	-- v9 -> v10: máquina de velocidad de la parcela
	[9] = function(data)
		data.SpeedMachineLevel = 0
	end,
	-- v10 -> v11: Índice de objetos (se rellena con lo que ya tiene el jugador)
	[10] = function(data)
		local discovered = data.Discovered or {}
		for _, item in pairs(data.Inventory or {}) do
			if type(item) == "table" and type(item.ItemId) == "string" then
				discovered[item.ItemId] = true
			end
		end
		data.Discovered = discovered
	end,
}

local store = nil
local profiles = {} -- [Player] = data
local canSave = {} -- [Player] = bool (false si es perfil temporal)
local loadedEvent = Instance.new("BindableEvent")
DataService.PlayerLoaded = loadedEvent.Event -- (player, data)

local function deepCopy(t)
	local copy = {}
	for k, v in pairs(t) do
		copy[k] = type(v) == "table" and deepCopy(v) or v
	end
	return copy
end

-- Rellena campos que falten sin pisar los existentes
local function reconcile(data, template)
	for k, v in pairs(template) do
		if data[k] == nil then
			data[k] = type(v) == "table" and deepCopy(v) or v
		end
	end
end

local function migrate(data)
	data.Version = data.Version or 1
	while data.Version < CURRENT_VERSION do
		local step = migrations[data.Version]
		if step then
			step(data)
		end
		data.Version += 1
	end
	reconcile(data, defaultProfile())
	data.UnlockedMachines = nil -- campos obsoletos (perfiles ya en v9 con restos): se ignoran y se limpian
	data.CurrentMachine = nil
	return data
end

local function keyFor(player)
	return "Player_" .. player.UserId
end

local function lockIsForeign(lock)
	return lock ~= nil
		and lock.JobId ~= game.JobId
		and os.time() - lock.Time < Config.Data.LockTimeout
end

-- Carga con reintentos y toma del lock. Devuelve data o nil.
local function loadData(player)
	if not store then
		return nil -- DataStore no disponible (Studio sin API / lugar sin publicar)
	end
	for attempt = 1, Config.Data.LoadRetries do
		local ok, result = pcall(function()
			return store:UpdateAsync(keyFor(player), function(old)
				if old and lockIsForeign(old.Lock) then
					return nil -- otro servidor tiene la sesión: no escribimos
				end
				old = old or { Data = defaultProfile() }
				old.Lock = { JobId = game.JobId, Time = os.time() }
				return old
			end)
		end)
		if ok and result then
			return migrate(result.Data)
		end
		if not ok then
			warn(("[DataService] Error cargando %s (intento %d): %s"):format(player.Name, attempt, tostring(result)))
			local msg = tostring(result)
			if RunService:IsStudio() and (msg:find("StudioAccessToApisNotAllowed") or msg:find("publish") or msg:find("API")) then
				return nil -- en Studio sin acceso a la API no tiene sentido reintentar: perfil temporal al instante
			end
		else
			warn(("[DataService] %s tiene sesión activa en otro servidor (intento %d)"):format(player.Name, attempt))
		end
		task.wait(2 ^ attempt * 0.5)
	end
	return nil
end

-- Guarda y, opcionalmente, libera el lock. Devuelve true si se guardó.
local function saveData(player, release: boolean): boolean
	local data = profiles[player]
	if not store or not data or not canSave[player] then
		return false
	end
	local snapshot = deepCopy(data)
	local ok, err = pcall(function()
		store:UpdateAsync(keyFor(player), function(old)
			if old and lockIsForeign(old.Lock) then
				return nil -- perdimos el lock: no sobrescribir
			end
			return {
				Version = CURRENT_VERSION,
				Data = snapshot,
				Lock = if release then nil else { JobId = game.JobId, Time = os.time() },
			}
		end)
	end)
	if not ok then
		warn(("[DataService] Error guardando %s: %s"):format(player.Name, tostring(err)))
	end
	return ok
end

local function onPlayerAdded(player)
	local data = loadData(player)
	if not player.Parent then
		return -- salió mientras cargaba
	end
	if data then
		canSave[player] = true
	elseif RunService:IsStudio() then
		-- En Studio sin API habilitada: perfil temporal que NO se guarda
		warn("[DataService] Usando perfil temporal (no se guardará). Activa el acceso a la API de Studio.")
		data = defaultProfile()
		canSave[player] = false
	else
		player:Kick("No se pudieron cargar tus datos. Vuelve a intentarlo.")
		return
	end
	profiles[player] = data
	loadedEvent:Fire(player, data)
end

local function onPlayerRemoving(player)
	saveData(player, true)
	profiles[player] = nil
	canSave[player] = nil
end

-- Devuelve la tabla de datos viva del jugador (nil si aún no cargó)
function DataService.get(player)
	return profiles[player]
end

-- false si el perfil es temporal (Studio sin API): nunca se guardará
function DataService.isPersistent(player): boolean
	return canSave[player] == true
end

-- Guardado forzado inmediato (cede hasta terminar). Devuelve true si se guardó (false en perfil temporal o error).
function DataService.saveNow(player): boolean
	return saveData(player, false)
end

function DataService.init()
	local okStore, result = pcall(function()
		return DataStoreService:GetDataStore(Config.Data.StoreName)
	end)
	if okStore then
		store = result
	else
		warn("[DataService] DataStore no disponible: " .. tostring(result))
	end

	Players.PlayerAdded:Connect(onPlayerAdded)
	Players.PlayerRemoving:Connect(onPlayerRemoving)
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
	end

	-- Autosave
	task.spawn(function()
		while true do
			task.wait(Config.Data.AutosaveInterval)
			for player in pairs(profiles) do
				task.spawn(saveData, player, false)
			end
		end
	end)

	-- Guardado al cerrar el servidor
	game:BindToClose(function()
		local pending = 0
		for player in pairs(profiles) do
			pending += 1
			task.spawn(function()
				saveData(player, true)
				pending -= 1
			end)
		end
		local deadline = os.clock() + 25
		while pending > 0 and os.clock() < deadline do
			task.wait()
		end
	end)
end

return DataService
