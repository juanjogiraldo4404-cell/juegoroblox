--!nonstrict
-- Zonas: genera el mapa en línea recta con Terrain (WorldBuilder) si no existe Workspace.Zones y gestiona el
-- teletransporte a zonas descubiertas. Las zonas son de libre recorrido (sin barreras) y no tienen máquinas
-- (la única es la personal de la parcela, ver PlotService). Todo autoritativo en el servidor.
--
-- Contrato de un mapa propio: Workspace.Zones/<ZonaId> con hijos
--   Platform (BasePart, obligatorio), Start (BasePart, punto de aparición al viajar),
--   BossSpawn (BasePart, opcional: posición del jefe).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local DataService = require(script.Parent.DataService)
local WorldBuilder = require(script.Parent.WorldBuilder)

local ZoneService = {}

local stateRemote = Remotes.getEvent("ZoneStateChanged")
local teleportRemote = Remotes.getEvent("TeleportToZone")
local notifyRemote = Remotes.getEvent("Notify")

local startParts = {} -- [zoneId] = BasePart
local lastTeleport = {} -- [Player] = os.clock()

local function notify(player, text: string, kind: string)
	notifyRemote:FireClient(player, { Text = text, Kind = kind })
end

local function pushState(player)
	local data = DataService.get(player)
	if data then
		stateRemote:FireClient(player, {
			DiscoveredZones = data.DiscoveredZones,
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
		local pos = start.Position + Vector3.new(0, 4, 0)
		root.Parent:PivotTo(CFrame.lookAt(pos, pos + Vector3.xAxis)) -- mirando por el camino, hacia la siguiente zona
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
	-- Terreno, camino, arco, arena del jefe y decoración (ver WorldBuilder)
	WorldBuilder.populateZone(index, folder)
	folder.Parent = root
	return folder
end

-- Registra el punto de inicio de una carpeta de zona (generada o propia)
local function bindZone(index: number, folder: Instance)
	local zone = Config.Zones[index]

	local platform = folder:FindFirstChild("Platform")
	local start = folder:FindFirstChild("Start") or platform
	if start and start:IsA("BasePart") then
		startParts[zone.Id] = start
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
		WorldBuilder.buildBoundary(zonesRoot) -- cordillera de Terrain y paredes invisibles alrededor de todo el mapa
		if not Workspace:FindFirstChildWhichIsA("SpawnLocation", true) then
			WorldBuilder.buildFallbackSpawn(zonesRoot) -- solo respaldo (PlotService lo activa si no hay parcela libre)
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
