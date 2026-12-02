--!nonstrict
-- Punto de entrada del servidor: inicializa los servicios en orden.

local Services = script.Parent.Services

local DataService = require(Services.DataService)
local BoostService = require(Services.BoostService)
local TrainingService = require(Services.TrainingService)
local ZoneService = require(Services.ZoneService)
local IncomeService = require(Services.IncomeService)
local BossService = require(Services.BossService)
local PlotService = require(Services.PlotService)
local RebirthService = require(Services.RebirthService)
local TradeService = require(Services.TradeService)

-- Los servicios se suscriben a PlayerLoaded antes de que DataService cargue jugadores
BoostService.init()
TrainingService.init()
ZoneService.init() -- crea Workspace.Zones: debe ir antes de BossService
IncomeService.init()
PlotService.init() -- tras IncomeService (escucha sus cambios)
RebirthService.init()
TradeService.init()
BossService.init()
DataService.init()
