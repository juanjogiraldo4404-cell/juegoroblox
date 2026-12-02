--!nonstrict
-- Garantiza que el jugador SIEMPRE pueda mover la cámara y el personaje.
--
-- * Las cinemáticas (Cinematics.lua) piden la cámara con acquire() / release(): al soltarla se restaura
--   CameraType = Custom, CameraSubject = Humanoid, FieldOfView y los controles del PlayerModule.
-- * Un vigilante (cada 0.5 s y en cada CharacterAdded) corrige cualquier estado colgado cuando NO hay ninguna
--   cinemática activa: CameraType Scriptable/Fixed/Track..., CameraSubject distinto del Humanoid, controles
--   desactivados. Si una cinemática lleva más de MAX_HOLD segundos (nunca dura tanto) se fuerza la restauración.
-- * Nada del juego usa ContextActionService, Sink, Modal ni cambia MouseBehavior: la entrada llega siempre a los
--   scripts de cámara de Roblox. (El shift-lock del jugador, si lo activa él, no se toca.)

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local CameraGuard = {}

local MAX_HOLD = 20 -- las cinemáticas duran 3-8 s
local player = Players.LocalPlayer

local holds = 0
local holdSince = 0
local controlsDisabledByUs = false
local savedFov

local function getControls()
	local scripts = player:FindFirstChild("PlayerScripts")
	local module = scripts and scripts:FindFirstChild("PlayerModule")
	if not module then
		return nil
	end
	local ok, controls = pcall(function()
		return require(module):GetControls()
	end)
	return if ok then controls else nil
end

local function humanoid(): Humanoid?
	local character = player.Character
	return character and character:FindFirstChildOfClass("Humanoid")
end

-- Restaura cámara y controles ahora mismo (idempotente)
function CameraGuard.restore()
	local camera = Workspace.CurrentCamera
	if camera then
		camera.CameraType = Enum.CameraType.Custom
		local hum = humanoid()
		if hum then
			camera.CameraSubject = hum
		end
		if savedFov then
			camera.FieldOfView = savedFov
		end
	end
	if controlsDisabledByUs then
		controlsDisabledByUs = false
		local controls = getControls()
		if controls then
			pcall(function()
				controls:Enable()
			end)
		end
	end
end

-- Una cinemática empieza a controlar la cámara
function CameraGuard.acquire()
	local camera = Workspace.CurrentCamera
	if holds == 0 then
		holdSince = os.clock()
		savedFov = camera and camera.FieldOfView or 70
	end
	holds += 1
end

function CameraGuard.release()
	holds = math.max(0, holds - 1)
	if holds == 0 then
		CameraGuard.restore()
		savedFov = nil
	end
end

-- Desactiva los controles de movimiento (restore() / release() los reactivan)
function CameraGuard.disableControls()
	local controls = getControls()
	if controls then
		controlsDisabledByUs = true
		pcall(function()
			controls:Disable()
		end)
	end
end

local function watchdog()
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end
	if holds > 0 then
		if os.clock() - holdSince > MAX_HOLD then
			holds = 0
			warn("[CameraGuard] Cinemática colgada: se restaura la cámara")
			CameraGuard.restore()
		end
		return
	end
	local hum = humanoid()
	local broken = camera.CameraType ~= Enum.CameraType.Custom
		or (hum ~= nil and hum.Health > 0 and camera.CameraSubject ~= hum)
		or controlsDisabledByUs
	if broken then
		CameraGuard.restore()
	end
end

function CameraGuard.init()
	player.CharacterAdded:Connect(function()
		task.wait() -- deja que Roblox asigne el CameraSubject del nuevo personaje
		if holds == 0 then
			CameraGuard.restore()
		end
	end)
	task.spawn(function()
		while true do
			watchdog()
			task.wait(0.5)
		end
	end)
	RunService.Heartbeat:Once(function()
		if holds == 0 then
			CameraGuard.restore()
		end
	end)
end

return CameraGuard
