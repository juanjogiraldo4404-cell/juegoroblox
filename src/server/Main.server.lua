--!nonstrict
-- Punto de entrada del servidor: inicializa los servicios en orden.

local Services = script.Parent.Services

local DataService = require(Services.DataService)
local BoostService = require(Services.BoostService)
local TrainingService = require(Services.TrainingService)
local ZoneService = require(Services.ZoneService)
local IncomeService = require(Services.IncomeService)
local BossService = require(Services.BossService)
local SpeedService = require(Services.SpeedService)
local PlotService = require(Services.PlotService)
local RebirthService = require(Services.RebirthService)
local TradeService = require(Services.TradeService)
local PassService = require(Services.PassService)
local MonetizationService = require(Services.MonetizationService)
local DailyService = require(Services.DailyService)
local PlaytimeService = require(Services.PlaytimeService)
local CodeService = require(Services.CodeService)
local MissionService = require(Services.MissionService)
local LeaderboardService = require(Services.LeaderboardService)

-- Los servicios se suscriben a PlayerLoaded antes de que DataService cargue jugadores
BoostService.init()
PassService.init() -- antes de Training/Income: consultan los pases
TrainingService.init()
ZoneService.init() -- crea Workspace.Zones: debe ir antes de BossService
IncomeService.init()
SpeedService.init()
PlotService.init() -- tras IncomeService (escucha sus cambios)
RebirthService.init()
TradeService.init()
BossService.init()
MonetizationService.init()
DailyService.init()
PlaytimeService.init()
CodeService.init()
MissionService.init()
LeaderboardService.init()
DataService.init()
