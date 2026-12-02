--!nonstrict
-- Distancia a un jefe medida hasta el borde de su Part "Hitbox" (caja orientada), no hasta su centro.
-- La usan el servidor (validación) y el cliente (botón ATACAR) para que coincidan.

local BossRange = {}

-- Punto de la caja de `hitbox` más cercano a `point` (si el punto está dentro, devuelve el propio punto)
function BossRange.closestPoint(point: Vector3, hitbox: BasePart): Vector3
	local local_ = hitbox.CFrame:PointToObjectSpace(point)
	local half = hitbox.Size / 2
	local clamped = Vector3.new(
		math.clamp(local_.X, -half.X, half.X),
		math.clamp(local_.Y, -half.Y, half.Y),
		math.clamp(local_.Z, -half.Z, half.Z)
	)
	return hitbox.CFrame:PointToWorldSpace(clamped)
end

function BossRange.distance(point: Vector3, hitbox: BasePart): number
	return (point - BossRange.closestPoint(point, hitbox)).Magnitude
end

return BossRange
