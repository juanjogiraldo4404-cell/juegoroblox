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
local ZoneBanner = require(script.Parent.ZoneBanner)

local Ambience = {}

local function rgb(r, g, b)
	return Color3.fromRGB(r, g, b)
end

-- Perfil de iluminación por zona (estilo cartoon: luminoso, colores claros y saturados, niebla lejana y suave).
-- "Base" (la zona de parcelas, antes de la Playa) es un día alegre de cielo azul.
local PROFILES = {
	Base = {
		ClockTime = 14, Brightness = 3, Ambient = rgb(160, 170, 200), OutdoorAmbient = rgb(185, 200, 235),
		FogColor = rgb(200, 228, 255), FogStart = 1500, FogEnd = 9000, ExposureCompensation = 0.1,
		Atmosphere = { Density = 0.07, Offset = 0.25, Color = rgb(200, 225, 255), Decay = rgb(255, 235, 200), Glare = 0, Haze = 0.12 },
		ColorCorrection = { Brightness = 0.02, Contrast = 0.08, Saturation = 0.15, TintColor = rgb(255, 255, 250) },
		Bloom = { Intensity = 0.12, Size = 12, Threshold = 1.8 },
		SunRays = { Intensity = 0.1, Spread = 0.7 },
		Stars = 0,
	},
	Playa = {
		ClockTime = 14, Brightness = 3.2, Ambient = rgb(170, 175, 200), OutdoorAmbient = rgb(195, 215, 240),
		FogColor = rgb(195, 235, 255), FogStart = 1350, FogEnd = 8400, ExposureCompensation = 0.1,
		Atmosphere = { Density = 0.063, Offset = 0.25, Color = rgb(195, 232, 255), Decay = rgb(255, 235, 190), Glare = 0, Haze = 0.1 },
		ColorCorrection = { Brightness = 0.02, Contrast = 0.08, Saturation = 0.25, TintColor = rgb(255, 252, 240) },
		Bloom = { Intensity = 0.12, Size = 12, Threshold = 1.8 },
		SunRays = { Intensity = 0.12, Spread = 0.7 },
		Stars = 0,
	},
	Selva = {
		ClockTime = 13, Brightness = 2.8, Ambient = rgb(140, 185, 150), OutdoorAmbient = rgb(165, 220, 175),
		FogColor = rgb(170, 235, 180), FogStart = 750, FogEnd = 5400, ExposureCompensation = 0.1,
		Atmosphere = { Density = 0.087, Offset = 0.15, Color = rgb(190, 240, 195), Decay = rgb(200, 245, 150), Glare = 0, Haze = 0.18 },
		ColorCorrection = { Brightness = 0.02, Contrast = 0.1, Saturation = 0.3, TintColor = rgb(240, 255, 235) },
		Bloom = { Intensity = 0.12, Size = 12, Threshold = 1.8 },
		SunRays = { Intensity = 0.15, Spread = 0.9 },
		Stars = 0,
	},
	Volcan = {
		ClockTime = 16.5, Brightness = 2.6, Ambient = rgb(190, 130, 120), OutdoorAmbient = rgb(235, 165, 135),
		FogColor = rgb(255, 170, 130), FogStart = 660, FogEnd = 4500, ExposureCompensation = 0.1,
		Atmosphere = { Density = 0.087, Offset = 0, Color = rgb(255, 190, 150), Decay = rgb(255, 130, 70), Glare = 0, Haze = 0.24 },
		ColorCorrection = { Brightness = 0.02, Contrast = 0.12, Saturation = 0.3, TintColor = rgb(255, 235, 220) },
		Bloom = { Intensity = 0.2, Size = 12, Threshold = 1.8 },
		SunRays = { Intensity = 0.1, Spread = 0.5 },
		Stars = 0,
	},
	Glaciar = {
		ClockTime = 11, Brightness = 3.2, Ambient = rgb(170, 195, 230), OutdoorAmbient = rgb(195, 225, 255),
		FogColor = rgb(225, 245, 255), FogStart = 900, FogEnd = 6600, ExposureCompensation = 0.1,
		Atmosphere = { Density = 0.077, Offset = 0.2, Color = rgb(225, 242, 255), Decay = rgb(190, 215, 255), Glare = 0, Haze = 0.15 },
		ColorCorrection = { Brightness = 0.03, Contrast = 0.06, Saturation = 0.2, TintColor = rgb(235, 245, 255) },
		Bloom = { Intensity = 0.14, Size = 12, Threshold = 1.8 },
		SunRays = { Intensity = 0.1, Spread = 0.6 },
		Stars = 0,
	},
	Cielo = {
		ClockTime = 12, Brightness = 3.2, Ambient = rgb(190, 185, 225), OutdoorAmbient = rgb(215, 210, 250),
		FogColor = rgb(235, 225, 255), FogStart = 1200, FogEnd = 9000, ExposureCompensation = 0.1,
		Atmosphere = { Density = 0.052, Offset = 0.5, Color = rgb(225, 215, 255), Decay = rgb(255, 215, 235), Glare = 0, Haze = 0.07 },
		ColorCorrection = { Brightness = 0.04, Contrast = 0.06, Saturation = 0.3, TintColor = rgb(255, 245, 255) },
		Bloom = { Intensity = 0.18, Size = 12, Threshold = 1.8 },
		SunRays = { Intensity = 0.15, Spread = 1 },
		Stars = 0,
	},
	Espacio = {
		ClockTime = 0, Brightness = 2, Ambient = rgb(120, 100, 200), OutdoorAmbient = rgb(130, 115, 225),
		FogColor = rgb(40, 20, 100), FogStart = 1500, FogEnd = 12000, ExposureCompensation = 0.1,
		Atmosphere = { Density = 0.035, Offset = 0, Color = rgb(110, 80, 220), Decay = rgb(170, 90, 255), Glare = 0, Haze = 0.04 },
		ColorCorrection = { Brightness = 0.03, Contrast = 0.12, Saturation = 0.3, TintColor = rgb(240, 230, 255) },
		Bloom = { Intensity = 0.28, Size = 12, Threshold = 1.8 },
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
	if not instant then
		pcall(ZoneBanner.show, zoneId)
	end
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
