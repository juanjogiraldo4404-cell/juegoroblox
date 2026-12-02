--!nonstrict
-- Reproduce sonidos de Config.Sounds. Si el id es 0 (o la clave no existe) no hace nada.
-- Los servicios del servidor piden sonidos con el Remote "Sfx" (clave de Config.Sounds).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)

local Sfx = {}

function Sfx.play(key: string, volume: number?)
	local id = Config.Sounds[key]
	if type(id) ~= "number" or id == 0 then
		return
	end
	local sound = Instance.new("Sound")
	sound.SoundId = "rbxassetid://" .. id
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
