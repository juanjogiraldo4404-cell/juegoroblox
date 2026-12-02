--!nonstrict
-- Ambientación por zona (cliente): según la zona donde está el jugador (por su posición X) hace tween de
-- Lighting, Atmosphere, ColorCorrection, Bloom, SunRays y Sky, activa partículas ambientales alrededor del
-- jugador (hojas, ceniza, nieve, estrellas...) y reproduce la música/ambiente de Config.Sounds.Ambience<Zona>
-- en bucle con crossfade (solo si el id es distinto de 0).
-- Los efectos usados se llaman "AT_Ambience_*" (los de las cinemáticas son "AT_Cinematic": no interfieren).

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)

local Ambience = {}

local function rgb(r, g, b)
	return Color3.fromRGB(r, g, b)
end

-- Perfil de iluminación por zona. "Base" (la zona de parcelas, antes de la Playa) es de día natural.
local PROFILES = {
	Base = {
		ClockTime = 13, Brightness = 2.4, Ambient = rgb(120, 130, 140), OutdoorAmbient = rgb(150, 165, 180),
		FogColor = rgb(195, 220, 240), FogStart = 300, FogEnd = 2200, ExposureCompensation = 0.05,
		Atmosphere = { Density = 0.3, Offset = 0.25, Color = rgb(199, 222, 245), Decay = rgb(255, 225, 180), Glare = 0.15, Haze = 1.2 },
		ColorCorrection = { Brightness = 0.02, Contrast = 0.08, Saturation = 0.2, TintColor = rgb(255, 252, 244) },
		Bloom = { Intensity = 0.5, Size = 24, Threshold = 1.0 },
		SunRays = { Intensity = 0.2, Spread = 0.7 },
		Stars = 0,
	},
	Playa = {
		ClockTime = 14, Brightness = 2.4, Ambient = rgb(120, 130, 140), OutdoorAmbient = rgb(150, 170, 190),
		FogColor = rgb(190, 225, 245), FogStart = 200, FogEnd = 1800, ExposureCompensation = 0.1,
		Atmosphere = { Density = 0.28, Offset = 0.25, Color = rgb(199, 225, 245), Decay = rgb(255, 220, 170), Glare = 0.2, Haze = 1.2 },
		ColorCorrection = { Brightness = 0.02, Contrast = 0.08, Saturation = 0.25, TintColor = rgb(255, 250, 240) },
		Bloom = { Intensity = 0.5, Size = 24, Threshold = 1.0 },
		SunRays = { Intensity = 0.18, Spread = 0.7 },
		Stars = 0,
	},
	Selva = {
		ClockTime = 12.5, Brightness = 2, Ambient = rgb(70, 110, 80), OutdoorAmbient = rgb(90, 140, 100),
		FogColor = rgb(120, 175, 130), FogStart = 80, FogEnd = 700, ExposureCompensation = 0,
		Atmosphere = { Density = 0.4, Offset = 0.1, Color = rgb(150, 200, 150), Decay = rgb(120, 170, 100), Glare = 0, Haze = 2.2 },
		ColorCorrection = { Brightness = 0, Contrast = 0.1, Saturation = 0.35, TintColor = rgb(235, 255, 230) },
		Bloom = { Intensity = 0.4, Size = 20, Threshold = 1.0 },
		SunRays = { Intensity = 0.3, Spread = 0.9 },
		Stars = 0,
	},
	Volcan = {
		ClockTime = 17.6, Brightness = 1.6, Ambient = rgb(110, 50, 35), OutdoorAmbient = rgb(150, 70, 40),
		FogColor = rgb(120, 45, 25), FogStart = 60, FogEnd = 520, ExposureCompensation = 0,
		Atmosphere = { Density = 0.5, Offset = 0, Color = rgb(190, 90, 60), Decay = rgb(255, 90, 30), Glare = 0.1, Haze = 3 },
		ColorCorrection = { Brightness = 0, Contrast = 0.2, Saturation = 0.3, TintColor = rgb(255, 215, 190) },
		Bloom = { Intensity = 0.9, Size = 36, Threshold = 0.8 },
		SunRays = { Intensity = 0.1, Spread = 0.5 },
		Stars = 0,
	},
	Glaciar = {
		ClockTime = 9.5, Brightness = 2.6, Ambient = rgb(130, 150, 175), OutdoorAmbient = rgb(160, 190, 220),
		FogColor = rgb(215, 235, 250), FogStart = 80, FogEnd = 900, ExposureCompensation = 0.15,
		Atmosphere = { Density = 0.38, Offset = 0.2, Color = rgb(215, 235, 255), Decay = rgb(170, 200, 240), Glare = 0, Haze = 1.8 },
		ColorCorrection = { Brightness = 0.03, Contrast = 0.05, Saturation = -0.05, TintColor = rgb(225, 240, 255) },
		Bloom = { Intensity = 0.6, Size = 24, Threshold = 0.95 },
		SunRays = { Intensity = 0.15, Spread = 0.6 },
		Stars = 0,
	},
	Cielo = {
		ClockTime = 11, Brightness = 3, Ambient = rgb(150, 160, 190), OutdoorAmbient = rgb(180, 200, 235),
		FogColor = rgb(200, 220, 250), FogStart = 300, FogEnd = 2500, ExposureCompensation = 0.2,
		Atmosphere = { Density = 0.2, Offset = 0.5, Color = rgb(190, 215, 255), Decay = rgb(255, 230, 200), Glare = 0.3, Haze = 0.6 },
		ColorCorrection = { Brightness = 0.04, Contrast = 0.06, Saturation = 0.3, TintColor = rgb(250, 248, 255) },
		Bloom = { Intensity = 0.8, Size = 30, Threshold = 0.9 },
		SunRays = { Intensity = 0.25, Spread = 1 },
		Stars = 0,
	},
	Espacio = {
		ClockTime = 0, Brightness = 1, Ambient = rgb(60, 45, 110), OutdoorAmbient = rgb(70, 60, 140),
		FogColor = rgb(10, 5, 30), FogStart = 400, FogEnd = 4000, ExposureCompensation = 0,
		Atmosphere = { Density = 0.12, Offset = 0, Color = rgb(60, 40, 140), Decay = rgb(120, 60, 220), Glare = 0, Haze = 0.3 },
		ColorCorrection = { Brightness = 0, Contrast = 0.15, Saturation = 0.2, TintColor = rgb(230, 220, 255) },
		Bloom = { Intensity = 1.1, Size = 40, Threshold = 0.7 },
		SunRays = { Intensity = 0, Spread = 0.5 },
		Stars = 4000,
	},
}

-- Partículas ambientales: caja que sigue al jugador. Dir = dirección de emisión (Bottom = caen).
local PARTICLES = {
	Playa = {
		Color = ColorSequence.new(rgb(255, 255, 255), rgb(190, 230, 255)), Size = { 0.35, 0.1 }, Rate = 8, Lifetime = { 6, 9 },
		Speed = { 1, 3 }, Dir = Enum.NormalId.Top, Accel = Vector3.new(2, 0.5, 0), Light = 0.3, Offset = 12,
	},
	Selva = {
		Color = ColorSequence.new(rgb(110, 200, 70), rgb(70, 150, 50)), Size = { 0.6, 0.5 }, Rate = 10, Lifetime = { 7, 10 },
		Speed = { 1, 3 }, Dir = Enum.NormalId.Bottom, Accel = Vector3.new(1.5, -0.5, 1), Light = 0, Offset = 30, Spin = true,
	},
	Volcan = {
		Color = ColorSequence.new(rgb(255, 170, 60), rgb(90, 80, 80)), Size = { 0.5, 0.15 }, Rate = 18, Lifetime = { 5, 8 },
		Speed = { 3, 7 }, Dir = Enum.NormalId.Top, Accel = Vector3.new(1, 1.5, 0), Light = 0.6, Offset = -4,
	},
	Glaciar = {
		Color = ColorSequence.new(rgb(255, 255, 255)), Size = { 0.45, 0.4 }, Rate = 30, Lifetime = { 6, 9 },
		Speed = { 3, 6 }, Dir = Enum.NormalId.Bottom, Accel = Vector3.new(2, -1, 1), Light = 0.2, Offset = 35,
	},
	Cielo = {
		Color = ColorSequence.new(rgb(255, 255, 255), rgb(220, 235, 255)), Size = { 0.8, 0.2 }, Rate = 8, Lifetime = { 6, 9 },
		Speed = { 1, 2 }, Dir = Enum.NormalId.Top, Accel = Vector3.new(2, 0.4, 0), Light = 0.5, Offset = 10,
	},
	Espacio = {
		Color = ColorSequence.new(rgb(255, 255, 200), rgb(170, 200, 255)), Size = { 0.4, 0 }, Rate = 14, Lifetime = { 3, 5 },
		Speed = { 0, 1 }, Dir = Enum.NormalId.Top, Accel = Vector3.zero, Light = 1, Offset = 15, Twinkle = true,
	},
}

local TWEEN = TweenInfo.new(3, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)

local sky, atmosphere, colorCorrection, bloom, sunRays
local emitterPart
local emitters = {} -- [zoneId] = ParticleEmitter
local sounds = {} -- [zoneId] = Sound
local currentZone

local function ensure(className: string, name: string, parent: Instance)
	local existing = parent:FindFirstChild(name)
	if existing and existing:IsA(className) then
		return existing
	end
	local inst = Instance.new(className)
	inst.Name = name
	inst.Parent = parent
	return inst
end

local function createEffects()
	sky = Lighting:FindFirstChildOfClass("Sky") or ensure("Sky", "AT_Ambience_Sky", Lighting)
	sky.CelestialBodiesShown = true
	atmosphere = Lighting:FindFirstChildOfClass("Atmosphere") or ensure("Atmosphere", "AT_Ambience_Atmosphere", Lighting)
	colorCorrection = ensure("ColorCorrectionEffect", "AT_Ambience_CC", Lighting)
	bloom = ensure("BloomEffect", "AT_Ambience_Bloom", Lighting)
	sunRays = ensure("SunRaysEffect", "AT_Ambience_SunRays", Lighting)
end

local function tween(inst: Instance, props, info: TweenInfo?)
	TweenService:Create(inst, info or TWEEN, props):Play()
end

local function applyProfile(zoneId: string, instant: boolean)
	local p = PROFILES[zoneId]
	if not p then
		return
	end
	local info = if instant then TweenInfo.new(0.01) else TWEEN
	tween(Lighting, {
		ClockTime = p.ClockTime, Brightness = p.Brightness, Ambient = p.Ambient, OutdoorAmbient = p.OutdoorAmbient,
		FogColor = p.FogColor, FogStart = p.FogStart, FogEnd = p.FogEnd, ExposureCompensation = p.ExposureCompensation,
	}, info)
	tween(atmosphere, p.Atmosphere, info)
	tween(colorCorrection, p.ColorCorrection, info)
	tween(bloom, p.Bloom, info)
	tween(sunRays, p.SunRays, info)
	tween(sky, { StarCount = p.Stars }, info)
end

-- ---------------------------------------------------------------------------
-- Partículas
-- ---------------------------------------------------------------------------

local function createEmitters()
	emitterPart = Instance.new("Part")
	emitterPart.Name = "AT_AmbientParticles"
	emitterPart.Anchored = true
	emitterPart.CanCollide = false
	emitterPart.CanQuery = false
	emitterPart.CanTouch = false
	emitterPart.CastShadow = false
	emitterPart.Transparency = 1
	emitterPart.Size = Vector3.new(70, 2, 70)
	emitterPart.Parent = Workspace.CurrentCamera -- local al cliente

	for zoneId, def in PARTICLES do
		local emitter = Instance.new("ParticleEmitter")
		emitter.Name = zoneId
		emitter.Color = def.Color
		emitter.Size = NumberSequence.new(def.Size[1], def.Size[2])
		emitter.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.15, 0.2),
			NumberSequenceKeypoint.new(0.85, 0.2), NumberSequenceKeypoint.new(1, 1),
		})
		emitter.Rate = def.Rate
		emitter.Lifetime = NumberRange.new(def.Lifetime[1], def.Lifetime[2])
		emitter.Speed = NumberRange.new(def.Speed[1], def.Speed[2])
		emitter.Acceleration = def.Accel
		emitter.EmissionDirection = def.Dir
		emitter.SpreadAngle = Vector2.new(35, 35)
		emitter.LightEmission = def.Light
		emitter.LightInfluence = if def.Light > 0.5 then 0 else 1
		emitter.Shape = Enum.ParticleEmitterShape.Box
		emitter.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
		emitter.FlipbookMode = Enum.ParticleFlipbookMode.Loop
		if def.Spin then
			emitter.RotSpeed = NumberRange.new(-120, 120)
			emitter.Rotation = NumberRange.new(0, 360)
		end
		if def.Twinkle then
			emitter.Size = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.5, def.Size[1]), NumberSequenceKeypoint.new(1, 0),
			})
		end
		emitter.Enabled = false
		emitter.Parent = emitterPart
		emitters[zoneId] = emitter
	end
end

local function followPlayer()
	local character = Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if root and emitterPart and emitterPart.Parent and currentZone then
		local def = PARTICLES[currentZone]
		emitterPart.Position = root.Position + Vector3.new(0, def and def.Offset or 20, 0)
	end
end

-- ---------------------------------------------------------------------------
-- Sonido (solo si hay id)
-- ---------------------------------------------------------------------------

local SOUND_VOLUME = 0.5

local function createSounds()
	for _, zone in Config.Zones do
		local id = (Config.Sounds :: any)["Ambience" .. zone.Id]
		if type(id) == "number" and id ~= 0 then
			local sound = Instance.new("Sound")
			sound.Name = "AT_Ambience_" .. zone.Id
			sound.SoundId = "rbxassetid://" .. id
			sound.Looped = true
			sound.Volume = 0
			sound.Parent = SoundService
			sound:Play()
			sounds[zone.Id] = sound
		end
	end
end

local function crossfadeSounds(zoneId: string)
	for id, sound in sounds do
		tween(sound, { Volume = if id == zoneId then SOUND_VOLUME else 0 }, TweenInfo.new(2.5))
	end
end

-- ---------------------------------------------------------------------------
-- Zona actual
-- ---------------------------------------------------------------------------

-- Índice de tramo: 0 = Base (x < BaseLength), 1..6 = zonas
local function indexAt(x: number): number
	if x < Config.World.BaseLength then
		return 0
	end
	return Config.getZoneIndexAtX(x)
end

local function zoneIdOfIndex(index: number): string
	return if index == 0 then "Base" else Config.Zones[index].Id
end

local function startX(index: number): number
	return if index == 0 then 0 else Config.getZoneX0(index)
end

local function endX(index: number): number
	return if index == 0 then Config.World.BaseLength else Config.getZoneX0(index) + Config.World.ZoneLength
end

local function setZone(zoneId: string, instant: boolean)
	if zoneId == currentZone then
		return
	end
	currentZone = zoneId
	applyProfile(zoneId, instant)
	for id, emitter in emitters do
		emitter.Enabled = id == zoneId
	end
	crossfadeSounds(zoneId)
end

function Ambience.init()
	createEffects()
	createEmitters()
	createSounds()
	setZone("Base", true) -- se aparece en la Base

	RunService.Heartbeat:Connect(followPlayer)
	task.spawn(function()
		while true do
			local character = Players.LocalPlayer.Character
			local root = character and character:FindFirstChild("HumanoidRootPart")
			if root then
				-- Histéresis de 10 studs en el borde para no cambiar de perfil por pequeños pasos
				local x = root.Position.X
				local newIndex = indexAt(x)
				local curIndex = if currentZone == "Base" then 0 else Config.ZoneIndexById[currentZone]
				if newIndex > curIndex and x >= startX(newIndex) + 10 then
					setZone(zoneIdOfIndex(newIndex), false)
				elseif newIndex < curIndex and x <= endX(newIndex) - 10 then
					setZone(zoneIdOfIndex(newIndex), false)
				end
			end
			task.wait(0.5)
		end
	end)
end

return Ambience
