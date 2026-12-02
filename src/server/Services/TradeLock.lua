--!nonstrict
-- Bloqueo por jugador mientras participa en un intercambio (no puede vender ni hacer rebirth).
-- Módulo aparte para evitar dependencias circulares: lo escribe TradeService y lo leen Income/Rebirth.

local TradeLock = {}

local locked = {} -- [Player] = true

function TradeLock.set(player, value: boolean)
	locked[player] = if value then true else nil
end

function TradeLock.isLocked(player): boolean
	return locked[player] == true
end

return TradeLock
