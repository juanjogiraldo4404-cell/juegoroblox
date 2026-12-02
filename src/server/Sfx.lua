--!nonstrict
-- Pide al cliente que reproduzca un sonido de Config.Sounds (ver src/client/Sfx.lua).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = require(ReplicatedStorage.Shared.Remotes)

local Sfx = {}

local remote = Remotes.getEvent("Sfx")

function Sfx.fire(player, key: string)
	-- Se envía siempre: el cliente usa el id de Config.Sounds o, si es 0, un sonido integrado de Roblox (si existe)
	remote:FireClient(player, key)
end

return Sfx
