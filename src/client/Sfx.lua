--!nonstrict
-- Reproduce sonidos de Config.Sounds. Si el id es 0 usa un sonido integrado (FALLBACKS) o, si no hay, no hace nada.
-- Los servicios del servidor piden sonidos con el Remote "Sfx" (clave de Config.Sounds).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)

local Sfx = {}

-- Sonidos integrados en el cliente de Roblox (rbxasset://) que se usan mientras Config.Sounds[clave] sea 0,
-- para que el combate y las compras ya suenen sin subir assets. Subir el mp3 y pegar el id los sustituye.
local FALLBACKS = {
	BossDefeated = "rbxasset://sounds/victory.wav", -- al derrotar a un jefe (golpear ya no suena)
	Purchase = "rbxasset://sounds/electronicpingshort.wav",
	Train = "rbxasset://sounds/action_get_up.mp3", -- resoplido de esfuerzo en cada repetición del press
}

function Sfx.play(key: string, volume: number?)
	local id = Config.Sounds[key]
	local soundId
	if type(id) == "number" and id ~= 0 then
		soundId = "rbxassetid://" .. id
	else
		soundId = FALLBACKS[key]
	end
	if not soundId then
		return
	end
	local sound = Instance.new("Sound")
	sound.SoundId = soundId
	sound.Volume = volume or 0.8
	sound.Parent = SoundService
	sound.Ended:Once(function()
		sound:Destroy()
	end)
	sound:Play()
	task.delay(15, function() -- por si el audio no carga y Ended no se dispara
		if sound.Parent then
			sound:Destroy()
		end
	end)
end

function Sfx.init()
	Remotes.getEvent("Sfx").OnClientEvent:Connect(function(key)
		if type(key) == "string" then
			Sfx.play(key)
		end
	end)
end

return Sfx
