--!nonstrict
-- Definiciones de las máquinas personales de la parcela (la lógica común está en PlotUpgradePad):
--   Strength = banco de pesas (derecha de la entrada, placa naranja): multiplica la fuerza ganada (Config.PlotMachine).
-- (La máquina de velocidad se eliminó.)

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local NumberFormat = require(ReplicatedStorage.Shared.NumberFormat)
local PlotUpgradePad = require(script.Parent.PlotUpgradePad)
local TrainingService = require(script.Parent.TrainingService)

local PlotMachines = {}

local BLOCK, CYL = Enum.PartType.Block, Enum.PartType.Cylinder
local SP, NEON = Enum.Material.SmoothPlastic, Enum.Material.Neon
-- Estilo cartoon: todo SmoothPlastic con colores vivos y bordes de neón suaves
local STEEL, DARK = Color3.fromRGB(236, 241, 252), Color3.fromRGB(110, 120, 235)
local SEAT, SEAT_BACK = Color3.fromRGB(255, 95, 125), Color3.fromRGB(240, 70, 105)

-- Banco de pesas con barra y discos. Marco local: X = eje de la barra, Z = largo del banco. Devuelve la barra.
local function buildBench(ctx)
	local P, stage = ctx.P, ctx.stage
	local accent = stage.Color

	P("Base", BLOCK, Vector3.new(7.8, 0.3, 5), Vector3.new(0, 0.15, 0), DARK, SP)
	-- Tiras de aspecto sobre la base (apoyadas encima, no coplanares con ella)
	for _, side in { -1, 1 } do
		local strip = P("Tira", BLOCK, Vector3.new(7.4, 0.08, 0.18), Vector3.new(0, 0.34, side * 2.3), accent, NEON)
		strip.CanCollide = false
	end
	-- Banco: patas, asiento y respaldo acolchado
	for _, z in { -1.5, 1.5 } do
		P("Pata", BLOCK, Vector3.new(0.5, 1.3, 0.5), Vector3.new(0, 0.95, z), STEEL, SP)
	end
	P("Asiento", BLOCK, Vector3.new(1.5, 0.6, 4.2), Vector3.new(0, 1.9, 0.2), SEAT, SP)
	P("Respaldo", BLOCK, Vector3.new(1.5, 0.5, 1.6), Vector3.new(0, 2.45, 2.0), SEAT_BACK, SP, CFrame.Angles(math.rad(-35), 0, 0))
	-- Soportes y barra
	for _, side in { -1, 1 } do
		P("Soporte", BLOCK, Vector3.new(0.5, 3.4, 0.5), Vector3.new(side * 1.5, 2.0, -1.7), STEEL, SP)
		P("Gancho", BLOCK, Vector3.new(0.5, 0.3, 0.9), Vector3.new(side * 1.5, 3.2, -1.3), DARK, SP)
	end
	local bar = P("Barra", CYL, Vector3.new(7.6, 0.3, 0.3), Vector3.new(0, 3.4, -1.1), STEEL, SP)
	-- Discos: más grandes, más numerosos y de mejor material a más nivel
	for _, side in { -1, 1 } do
		for k = 1, stage.Count do
			local d = stage.Disc * (1 - (k - 1) * 0.12)
			local disc = P("Disco", CYL, Vector3.new(0.5, d, d), Vector3.new(side * (2.4 + (k - 1) * 0.58), 3.4, -1.1), stage.Color, stage.Material)
			if stage.Material == Enum.Material.Neon then
				disc.CastShadow = false
			end
		end
		P("Tope", CYL, Vector3.new(0.3, 0.6, 0.6), Vector3.new(side * (2.5 + stage.Count * 0.58), 3.4, -1.1), STEEL, SP)
	end
	return bar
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

PlotMachines.List = { PlotMachines.Strength }

return PlotMachines
