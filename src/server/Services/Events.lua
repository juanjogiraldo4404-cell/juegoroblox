--!nonstrict
-- Bus mínimo de eventos de progreso (entrenar, jefe derrotado, objeto Épico+, objeto colocado).
-- Evita dependencias circulares: los servicios de juego avisan aquí y MissionService escucha.

local Events = {}

local progressEvent = Instance.new("BindableEvent")
Events.Progress = progressEvent.Event -- (player, kind: "Train" | "Boss" | "Epic" | "Place", amount)

function Events.progress(player, kind: string, amount: number?)
	progressEvent:Fire(player, kind, amount or 1)
end

return Events
