--!nonstrict
-- Estado de los Game Passes en el cliente (lo envía el servidor con PassesChanged).
-- Solo informativo: el servidor valida todo (auto-entrenar, multiplicadores, espacios).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = require(ReplicatedStorage.Shared.Remotes)

local PassState = {}

local state = { Owned = {}, AutoTrain = false }
local changedEvent = Instance.new("BindableEvent")
PassState.Changed = changedEvent.Event

function PassState.owns(key: string): boolean
	return state.Owned[key] == true
end

-- true si el pase de auto-entrenar está comprado y el jugador lo tiene activado
function PassState.isAutoTrainOn(): boolean
	return state.Owned.AutoTrain == true and state.AutoTrain == true
end

function PassState.init()
	Remotes.getEvent("PassesChanged").OnClientEvent:Connect(function(payload)
		if type(payload) == "table" and type(payload.Owned) == "table" then
			state = payload
			changedEvent:Fire()
		end
	end)
end

return PassState
