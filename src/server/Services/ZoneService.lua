--!nonstrict
-- Zonas y máquinas: genera el mapa con Terrain (WorldBuilder) si no existe Workspace.Zones, compra/uso de máquinas
-- y teletransporte a zonas descubiertas. Las zonas son de libre recorrido (sin barreras).
-- Todo autoritativo en el servidor.
--
-- Contrato de un mapa propio: Workspace.Zones/<ZonaId> con hijos
--   Platform (BasePart, obligatorio), Start (BasePart, punto de aparición),
--   BossSpawn (BasePart, opcional: posición del jefe),
--   y una BasePart por máquina llamada como su Id (p.ej. "Selva_1"); el ProximityPrompt se crea si falta.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local NumberFormat = require(ReplicatedStorage.Shared.NumberFormat)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local DataService = require(script.Parent.DataService)
local TrainingService = require(script.Parent.TrainingService)
local Sfx = require(script.Parent.Parent.Sfx)
local WorldBuilder = require(script.Parent.WorldBuilder)

local ZoneService = {}

local stateRemote = Remotes.getEvent("ZoneStateChanged")
local teleportRemote = Remotes.getEvent("TeleportToZone")
local notifyRemote = Remotes.getEvent("Notify")

local startParts = {} -- [zoneId] = BasePart
local machineParts = {} -- [machineId] = BasePart
local lastTeleport = {} -- [Player] = os.clock()

local function notify(player, text: string, kind: string)
	notifyRemote:FireClient(player, { Text = text, Kind = kind })
end

local function pushState(player)
	local data = DataService.get(player)
	if data then
		stateRemote:FireClient(player, {
			DiscoveredZones = data.DiscoveredZones,
			UnlockedMachines = data.UnlockedMachines,
			CurrentMachine = data.CurrentMachine,
		})
	end
end

local function getRoot(player): BasePart?
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return nil
	end
	return character:FindFirstChild("HumanoidRootPart")
end

local function teleportToStart(player, zoneId: string)
	local root = getRoot(player)
	local start = startParts[zoneId]
	if root and start then
		root.AssemblyLinearVelocity = Vector3.zero
		root.CFrame = CFrame.new(start.Position + Vector3.new(0, 4, 0))
	end
end

local function useMachine(player, machine, part)
	local data = DataService.get(player)
	local root = getRoot(player)
	if not data or not root then
		return
	end
	if (root.Position - part.Position).Magnitude > Config.World.MaxInteractDistance then
		notify(player, "Estás demasiado lejos de la máquina", "Error")
		return
	end

	if data.UnlockedMachines[machine.Id] then
		data.CurrentMachine = machine.Id
		notify(player, ("Usando %s (x%s)"):format(machine.Name, NumberFormat.format(machine.Multiplier)), "Success")
		pushState(player)
		return
	end

	-- Compra: solo monedas y distancia
	if data.Coins < machine.Cost then
		notify(player, "Monedas insuficientes: necesitas " .. NumberFormat.format(machine.Cost), "Error")
	else
		data.Coins -= machine.Cost
		data.UnlockedMachines[machine.Id] = true
		notify(player, ("Máquina comprada: %s. Pulsa Usar para equiparla"):format(machine.Name), "Success")
		Sfx.fire(player, "Purchase")
		TrainingService.syncStats(player)
		pushState(player)
	end
end

local function onTeleportRequest(player, zoneId)
	if type(zoneId) ~= "string" then
		return
	end
	local data = DataService.get(player)
	local zone = Config.ZoneById[zoneId]
	if not data or not zone then
		return
	end
	if not data.DiscoveredZones[zoneId] then
		notify(player, "Zona sin descubrir: derrota al jefe de la zona anterior", "Error")
		return
	end
	local now = os.clock()
	if lastTeleport[player] and now - lastTeleport[player] < Config.World.TeleportCooldown then
		return
	end
	lastTeleport[player] = now
	teleportToStart(player, zoneId)
end

-- Para otros servicios (RebirthService)
ZoneService.pushState = pushState
ZoneService.teleportToStart = teleportToStart

-- Marca una zona como descubierta (la llama BossService) y avisa al jugador
function ZoneService.discoverZone(player, zoneId: string)
	local data = DataService.get(player)
	local zone = Config.ZoneById[zoneId]
	if not data or not zone or data.DiscoveredZones[zoneId] then
		return
	end
	data.DiscoveredZones[zoneId] = true
	notify(player, "Zona descubierta: " .. zone.Name .. ". Ya puedes viajar desde el panel Zonas", "Success")
	pushState(player)
end

-- ---------------------------------------------------------------------------
-- Generación del mapa
-- ---------------------------------------------------------------------------

local function buildZone(index: number, root: Instance)
	local zone = Config.Zones[index]
	local folder = Instance.new("Folder")
	folder.Name = zone.Id
	-- Terreno, camino, arco, máquinas y decoración (ver WorldBuilder)
	WorldBuilder.populateZone(index, folder)
	folder.Parent = root
	return folder
end

-- Conecta prompts de una carpeta de zona (generada o propia)
local function bindZone(index: number, folder: Instance)
	local zone = Config.Zones[index]

	local platform = folder:FindFirstChild("Platform")
	local start = folder:FindFirstChild("Start") or platform
	if start and start:IsA("BasePart") then
		startParts[zone.Id] = start
	end

	for _, machine in zone.Machines do
		local part = folder:FindFirstChild(machine.Id, true)
		if part and part:IsA("BasePart") then
			machineParts[machine.Id] = part
			local prompt = part:FindFirstChildOfClass("ProximityPrompt")
			if not prompt then
				prompt = Instance.new("ProximityPrompt")
				prompt.Parent = part
			end
			prompt.ActionText = "Comprar" -- el cliente lo cambia localmente a "Usar" si ya es suya
			prompt.ObjectText = machine.Name
			prompt.HoldDuration = 0
			prompt.MaxActivationDistance = 10
			prompt.RequiresLineOfSight = false
			prompt:SetAttribute("MachineId", machine.Id)
			prompt.Triggered:Connect(function(player)
				useMachine(player, machine, part)
			end)
		else
			warn("[ZoneService] No se encontró la máquina " .. machine.Id)
		end
	end
end

function ZoneService.init()
	local zonesRoot = Workspace:FindFirstChild("Zones")
	if not zonesRoot then
		zonesRoot = Instance.new("Folder")
		zonesRoot.Name = "Zones"
		for index in Config.Zones do
			buildZone(index, zonesRoot)
		end
		WorldBuilder.buildTransitions()
		if not Workspace:FindFirstChildWhichIsA("SpawnLocation", true) then
			WorldBuilder.buildSpawn(zonesRoot)
		end
		zonesRoot.Parent = Workspace
	end

	for index, zone in Config.Zones do
		local folder = zonesRoot:FindFirstChild(zone.Id)
		if folder then
			bindZone(index, folder)
		else
			warn("[ZoneService] Falta la zona " .. zone.Id .. " en Workspace.Zones")
		end
	end

	DataService.PlayerLoaded:Connect(pushState)
	teleportRemote.OnServerEvent:Connect(onTeleportRequest)
	Players.PlayerRemoving:Connect(function(player)
		lastTeleport[player] = nil
	end)
end

return ZoneService
