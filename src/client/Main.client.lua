--!nonstrict
-- Punto de entrada del cliente.

local HUD = require(script.Parent.UI.HUD)
local CameraGuard = require(script.Parent.CameraGuard)
local Cinematics = require(script.Parent.Cinematics)
local Sfx = require(script.Parent.Sfx)
local PassState = require(script.Parent.PassState)
local Ambience = require(script.Parent.Ambience)
local BossAnimator = require(script.Parent.BossAnimator)
local Guide = require(script.Parent.Guide)
local MachineTraining = require(script.Parent.MachineTraining)
local CashFx = require(script.Parent.CashFx)

Sfx.init()
CameraGuard.init()
PassState.init() -- antes del HUD: recibe PassesChanged cuanto antes
HUD.init()
Cinematics.init()
Ambience.init()
BossAnimator.init()
Guide.init()
MachineTraining.init()
CashFx.init()
