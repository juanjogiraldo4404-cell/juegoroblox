--!nonstrict
-- Definiciones de las máquinas personales de la parcela (la lógica común está en PlotUpgradePad):
--   Strength = banco de pesas (derecha de la entrada, placa naranja): multiplica la fuerza ganada (Config.PlotMachine).
--   Speed    = cinta de correr (izquierda de la entrada, placa cian): sube Humanoid.WalkSpeed (Config.SpeedMachine).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local NumberFormat = require(ReplicatedStorage.Shared.NumberFormat)
local PlotUpgradePad = require(script.Parent.PlotUpgradePad)
local TrainingService = require(script.Parent.TrainingService)
local SpeedService = require(script.Parent.SpeedService)

local PlotMachines = {}

local BLOCK, CYL = Enum.PartType.Block, Enum.PartType.Cylinder
local STEEL, DARK = Color3.fromRGB(205, 208, 214), Color3.fromRGB(48, 50, 60)

-- Banco de pesas con barra y discos. Marco local: X = eje de la barra, Z = largo del banco. Devuelve la barra.
local function buildBench(ctx)
	local P, stage = ctx.P, ctx.stage
	local accent = stage.Color

	P("Base", BLOCK, Vector3.new(7.8, 0.3, 5), Vector3.new(0, 0.15, 0), DARK, Enum.Material.Concrete)
	-- Tiras de aspecto sobre la base (apoyadas encima, no coplanares con ella)
	for _, side in { -1, 1 } do
		local strip = P("Tira", BLOCK, Vector3.new(7.4, 0.08, 0.18), Vector3.new(0, 0.34, side * 2.3), accent, if stage.Glow then Enum.Material.Neon else Enum.Material.Metal)
		strip.CanCollide = false
	end
	-- Banco: patas, asiento y respaldo acolchado
	for _, z in { -1.5, 1.5 } do
		P("Pata", BLOCK, Vector3.new(0.5, 1.3, 0.5), Vector3.new(0, 0.95, z), STEEL, Enum.Material.Metal)
	end
	P("Asiento", BLOCK, Vector3.new(1.5, 0.6, 4.2), Vector3.new(0, 1.9, 0.2), Color3.fromRGB(170, 45, 50), Enum.Material.Fabric)
	P("Respaldo", BLOCK, Vector3.new(1.5, 0.5, 1.6), Vector3.new(0, 2.45, 2.0), Color3.fromRGB(150, 38, 44), Enum.Material.Fabric, CFrame.Angles(math.rad(-35), 0, 0))
	-- Soportes y barra
	for _, side in { -1, 1 } do
		P("Soporte", BLOCK, Vector3.new(0.5, 3.4, 0.5), Vector3.new(side * 1.5, 2.0, -1.7), STEEL, Enum.Material.Metal)
		P("Gancho", BLOCK, Vector3.new(0.5, 0.3, 0.9), Vector3.new(side * 1.5, 3.2, -1.3), DARK, Enum.Material.Metal)
	end
	local bar = P("Barra", CYL, Vector3.new(7.6, 0.3, 0.3), Vector3.new(0, 3.4, -1.1), STEEL, Enum.Material.Metal)
	-- Discos: más grandes, más numerosos y de mejor material a más nivel
	for _, side in { -1, 1 } do
		for k = 1, stage.Count do
			local d = stage.Disc * (1 - (k - 1) * 0.12)
			local disc = P("Disco", CYL, Vector3.new(0.5, d, d), Vector3.new(side * (2.4 + (k - 1) * 0.58), 3.4, -1.1), stage.Color, stage.Material)
			if stage.Material == Enum.Material.Neon then
				disc.CastShadow = false
			end
		end
		P("Tope", CYL, Vector3.new(0.3, 0.6, 0.6), Vector3.new(side * (2.5 + stage.Count * 0.58), 3.4, -1.1), STEEL, Enum.Material.Metal)
	end
	return bar
end

-- Cinta de correr. Marco local: X = ancho, Z = largo (se corre hacia +Z, hacia el camino). Devuelve la consola.
local function buildTreadmill(ctx)
	local P, stage = ctx.P, ctx.stage
	local accent = stage.Color
	local glowMaterial = if stage.Glow then Enum.Material.Neon else Enum.Material.Metal

	P("Base", BLOCK, Vector3.new(3.8, 0.4, 7.4), Vector3.new(0, 0.2, 0), DARK, Enum.Material.Concrete)
	local belt = P("Cinta", BLOCK, Vector3.new(2.8, 0.25, 6.4), Vector3.new(0, 0.52, 0), Color3.fromRGB(34, 36, 44), Enum.Material.SmoothPlastic)
	belt.CanCollide = false -- se puede subir y pisarla sin atascarse
	-- Rodillos en los extremos y barandillas laterales con el color de la etapa
	for _, z in { -3.2, 3.2 } do
		P("Rodillo", CYL, Vector3.new(2.8, 0.7, 0.7), Vector3.new(0, 0.55, z), STEEL, Enum.Material.Metal)
	end
	for _, side in { -1, 1 } do
		local rail = P("Barandilla", BLOCK, Vector3.new(0.45, 0.35, 6.8), Vector3.new(side * 1.6, 0.6, 0), accent, glowMaterial)
		rail.CanCollide = false
	end
	-- Marcas transversales de la cinta (solo decorativas)
	for k = 1, 5 do
		local mark = P("Marca", BLOCK, Vector3.new(2.4, 0.04, 0.16), Vector3.new(0, 0.66, -2.4 + (k - 1) * 1.2), accent, Enum.Material.Neon)
		mark.CanCollide = false
	end
	-- Montantes y consola con pantalla inclinada
	for _, side in { -1, 1 } do
		P("Montante", BLOCK, Vector3.new(0.35, 3.4, 0.35), Vector3.new(side * 1.55, 2.1, 3.0), STEEL, Enum.Material.Metal)
	end
	local console = P("Consola", BLOCK, Vector3.new(3.2, 1.0, 0.4), Vector3.new(0, 3.9, 3.0), DARK, Enum.Material.Metal, CFrame.Angles(math.rad(-25), 0, 0))
	local screen = P("Pantalla", BLOCK, Vector3.new(2.6, 0.7, 0.1), Vector3.new(0, 3.9, 2.78), accent, Enum.Material.Neon, CFrame.Angles(math.rad(-25), 0, 0))
	screen.CanCollide = false
	return console
end

-- Fuerza: banco de pesas a la derecha de la entrada
PlotMachines.Strength = PlotUpgradePad.new({
	Key = "Strength",
	FolderSuffix = "",
	MachineName = "máquina de fuerza",
	Settings = Config.PlotMachine,
	Side = 1,
	MachineRotation = math.rad(90),
	Accent = Color3.fromRGB(255, 140, 50),
	PlateTitle = "Mejorar máquina de fuerza",
	MachineTitle = "Mi máquina de fuerza",
	effectLabel = "Fuerza",
	getLevel = function(data)
		return data.PlotMachineLevel or 0
	end,
	setLevel = function(data, level)
		data.PlotMachineLevel = level
	end,
	cost = Config.getPlotMachineCost,
	stageOf = Config.getPlotMachineStage,
	effectNow = function(level)
		return "x" .. NumberFormat.format(Config.getPlotMachineMultiplier(level))
	end,
	effectNext = function(level)
		return "x" .. NumberFormat.format(Config.getPlotMachineMultiplier(level + 1))
	end,
	machineCaption = function(level, stage)
		return ("Nv. %d %s  -  fuerza x%s"):format(level, stage.Name, NumberFormat.format(Config.getPlotMachineMultiplier(level)))
	end,
	buildModel = buildBench,
	onUpgraded = function(player)
		TrainingService.syncStats(player)
	end,
})

-- Velocidad: cinta de correr a la izquierda de la entrada
PlotMachines.Speed = PlotUpgradePad.new({
	Key = "Speed",
	FolderSuffix = "Velocidad",
	MachineName = "máquina de velocidad",
	Settings = Config.SpeedMachine,
	Side = -1,
	MachineRotation = 0,
	Accent = Color3.fromRGB(70, 220, 255),
	PlateTitle = "Mejorar máquina de velocidad",
	MachineTitle = "Mi máquina de velocidad",
	effectLabel = "Velocidad",
	getLevel = function(data)
		return data.SpeedMachineLevel or 0
	end,
	setLevel = function(data, level)
		data.SpeedMachineLevel = level
	end,
	cost = Config.getSpeedMachineCost,
	stageOf = Config.getSpeedMachineStage,
	effectNow = function(level)
		return tostring(Config.getWalkSpeed(level))
	end,
	effectNext = function(level)
		return tostring(Config.getWalkSpeed(level + 1))
	end,
	machineCaption = function(level, stage)
		return ("Nv. %d %s  -  velocidad %d"):format(level, stage.Name, Config.getWalkSpeed(level))
	end,
	buildModel = buildTreadmill,
	onUpgraded = function(player)
		SpeedService.apply(player)
	end,
})

PlotMachines.List = { PlotMachines.Strength, PlotMachines.Speed }

return PlotMachines
