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
local SEAT = Color3.fromRGB(255, 95, 125)

-- Banco de press PLANO con la barra apoyada en soportes encima del pecho (medidas en Config.Bench). Marco local:
-- X = eje de la barra, Z = largo del banco (la cabeza hacia -Z). La barra, los discos y los topes se llaman
-- "Barra"/"Disco"/"Tope": el cliente los mueve arriba y abajo mientras haces press (MachineTraining). Devuelve la barra.
local function buildBench(ctx)
	local P, stage = ctx.P, ctx.stage
	local accent = stage.Color
	local B = Config.Bench
	local padLen = B.PadZ1 - B.PadZ0
	local padMid = (B.PadZ0 + B.PadZ1) / 2

	P("Base", BLOCK, Vector3.new(7.8, 0.3, 6.2), Vector3.new(0, 0.15, padMid), DARK, SP)
	for _, side in { -1, 1 } do
		local strip = P("Tira", BLOCK, Vector3.new(7.4, 0.08, 0.18), Vector3.new(0, 0.34, padMid + side * 2.9), accent, NEON)
		strip.CanCollide = false
	end
	-- Banco: patas y acolchado plano
	for _, z in { B.PadZ0 + 0.6, B.PadZ1 - 0.6 } do
		P("Pata", BLOCK, Vector3.new(0.5, B.PadTop - 0.9, 0.5), Vector3.new(0, 0.3 + (B.PadTop - 0.9) / 2, z), STEEL, SP)
	end
	P("Asiento", BLOCK, Vector3.new(1.6, 0.6, padLen), Vector3.new(0, B.PadTop - 0.3, padMid), SEAT, SP)
	-- Soportes verticales con ganchos a la altura de la barra apoyada
	for _, side in { -1, 1 } do
		P("Soporte", BLOCK, Vector3.new(0.5, B.BarRackY + 0.2, 0.5), Vector3.new(side * 2.0, (B.BarRackY + 0.2) / 2, B.BarZ - 0.6), STEEL, SP)
		P("Gancho", BLOCK, Vector3.new(0.5, 0.3, 0.9), Vector3.new(side * 2.0, B.BarRackY - 0.3, B.BarZ - 0.25), DARK, SP)
	end
	local bar = P("Barra", CYL, Vector3.new(7.6, 0.3, 0.3), Vector3.new(0, B.BarRackY, B.BarZ), STEEL, SP)
	bar.CanCollide = false
	-- Discos: más grandes, más numerosos y de mejor material a más nivel
	for _, side in { -1, 1 } do
		for k = 1, stage.Count do
			local d = stage.Disc * (1 - (k - 1) * 0.12)
			local disc = P("Disco", CYL, Vector3.new(0.5, d, d), Vector3.new(side * (2.6 + (k - 1) * 0.58), B.BarRackY, B.BarZ), stage.Color, stage.Material)
			disc.CanCollide = false
			if stage.Material == Enum.Material.Neon then
				disc.CastShadow = false
			end
		end
		local stop = P("Tope", CYL, Vector3.new(0.3, 0.6, 0.6), Vector3.new(side * (2.7 + stage.Count * 0.58), B.BarRackY, B.BarZ), STEEL, SP)
		stop.CanCollide = false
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
