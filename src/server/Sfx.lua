--!nonstrict
-- Pide al cliente que reproduzca un sonido de Config.Sounds. No envía nada si el id es 0.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)

local Sfx = {}

local remote = Remotes.getEvent("Sfx")

function Sfx.fire(player, key: string)
	local id = Config.Sounds[key]
	if type(id) == "number" and id ~= 0 then
		remote:FireClient(player, key)
	end
end

return Sfx
