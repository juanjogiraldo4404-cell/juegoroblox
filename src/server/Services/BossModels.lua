--!nonstrict
-- Modelos de jefes: varias Parts soldadas (WeldConstraint a Body), ojos neón, tamaño grande y adornos por zona.
-- El cliente (src/client/BossAnimator.lua) los anima por nombre de parte: Body, Head, ArmL*/ArmR* (balanceo),
-- Wing*, Halo, Orbit* (órbita) y respiración/flotación del conjunto.
-- El frente mira hacia -X (hacia el inicio de la zona).

local BossModels = {}

local M = Enum.Material
local BLOCK, BALL, CYL = Enum.PartType.Block, Enum.PartType.Ball, Enum.PartType.Cylinder

local function rgb(r, g, b)
	return Color3.fromRGB(r, g, b)
end

-- Estilo por zona: colores/materiales del cuerpo, brillo de ojos y adorno.
local STYLES = {
	Playa = { Body = rgb(255, 110, 80), Dark = rgb(220, 75, 70), Mat = M.SmoothPlastic, Eye = rgb(255, 240, 80), Scale = 1.2 },
	Selva = { Body = rgb(90, 190, 120), Dark = rgb(50, 150, 100), Mat = M.SmoothPlastic, Eye = rgb(255, 80, 60), Scale = 1.35 },
	Volcan = { Body = rgb(230, 70, 80), Dark = rgb(180, 45, 70), Mat = M.SmoothPlastic, Eye = rgb(255, 210, 40), Scale = 1.5 },
	Glaciar = { Body = rgb(235, 245, 255), Dark = rgb(150, 210, 250), Mat = M.SmoothPlastic, Eye = rgb(60, 200, 255), Scale = 1.6 },
	Cielo = { Body = rgb(255, 235, 250), Dark = rgb(190, 170, 255), Mat = M.SmoothPlastic, Eye = rgb(255, 235, 90), Scale = 1.75 },
	Espacio = { Body = rgb(140, 100, 235), Dark = rgb(90, 70, 190), Mat = M.SmoothPlastic, Eye = rgb(60, 255, 230), Scale = 1.95 },
}

-- Construye el modelo en `origin` (suelo). Devuelve { Model, Body, Head, Hitbox, BaseColor, Scale }.
function BossModels.build(zone, origin: Vector3)
	local style = STYLES[zone.Id] or STYLES.Playa
	local s = style.Scale
	local o = origin
	local model = Instance.new("Model")
	model.Name = "Boss_" .. zone.Id

	local function P(name: string, shape: Enum.PartType, size: Vector3, offset: Vector3, color: Color3, material: Enum.Material?, rot: Vector3?, opts)
		local p = Instance.new("Part")
		p.Name = name
		p.Shape = shape
		p.Size = size * s
		local cf = CFrame.new(o + offset * s)
		if rot then
			cf *= CFrame.Angles(math.rad(rot.X), math.rad(rot.Y), math.rad(rot.Z))
		end
		p.CFrame = cf
		p.Color = color
		p.Material = material or style.Mat
		p.Anchored = true
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		p.CanTouch = false
		if opts then
			for k, v in opts do
				p[k] = v
			end
		end
		p.Parent = model
		return p
	end
	local function glow(part: BasePart, color: Color3, brightness: number, range: number)
		local light = Instance.new("PointLight")
		light.Color = color
		light.Brightness = brightness
		light.Range = range * s
		light.Shadows = false
		light.Parent = part
	end

	local body, dark = style.Body, style.Dark

	-- Cuerpo
	local bodyPart = P("Body", BLOCK, Vector3.new(6.5, 9, 10), Vector3.new(0, 10.5, 0), body)
	P("Pelvis", BLOCK, Vector3.new(5.6, 2, 9), Vector3.new(0, 5.6, 0), dark)
	P("LegL", BLOCK, Vector3.new(3.6, 5, 3.6), Vector3.new(0, 2.5, -3), dark)
	P("LegR", BLOCK, Vector3.new(3.6, 5, 3.6), Vector3.new(0, 2.5, 3), dark)
	P("FootL", BLOCK, Vector3.new(5.4, 1.2, 4.4), Vector3.new(-1, 0.6, -3), body)
	P("FootR", BLOCK, Vector3.new(5.4, 1.2, 4.4), Vector3.new(-1, 0.6, 3), body)
	P("ChestPlate", BLOCK, Vector3.new(1.2, 6, 8), Vector3.new(-3.5, 11.5, 0), dark)
	P("ShoulderL", BALL, Vector3.new(4.6, 4.6, 4.6), Vector3.new(0, 14.6, -6.3), dark)
	P("ShoulderR", BALL, Vector3.new(4.6, 4.6, 4.6), Vector3.new(0, 14.6, 6.3), dark)
	P("ArmL", BLOCK, Vector3.new(3, 8.5, 3), Vector3.new(-0.6, 10.5, -7.3), body)
	P("ArmR", BLOCK, Vector3.new(3, 8.5, 3), Vector3.new(-0.6, 10.5, 7.3), body)
	local fistSize = if zone.Id == "Playa" then 6 else 4.4
	P("ArmL_Fist", BALL, Vector3.new(fistSize, fistSize, fistSize), Vector3.new(-1, 5.2, -7.3), dark)
	P("ArmR_Fist", BALL, Vector3.new(fistSize, fistSize, fistSize), Vector3.new(-1, 5.2, 7.3), dark)

	-- Cabeza, mandíbula, dientes, ojos neón y cejas
	local head = P("Head", BALL, Vector3.new(6.6, 6.6, 6.6), Vector3.new(-0.5, 18.8, 0), body:Lerp(style.Eye, 0.08))
	P("Jaw", BLOCK, Vector3.new(3.6, 1.4, 5.4), Vector3.new(-2.5, 16.6, 0), dark)
	for i = -2, 2 do
		P("Tooth", BLOCK, Vector3.new(0.5, 0.9, 0.5), Vector3.new(-4.4, 17.4, i * 1), rgb(250, 250, 240), M.SmoothPlastic, nil, { CastShadow = false })
	end
	for _, side in { -1, 1 } do
		local eye = P(if side < 0 then "EyeL" else "EyeR", BLOCK, Vector3.new(0.7, 1.1, 1.5), Vector3.new(-3.2, 19.5, side * 1.7), style.Eye, M.Neon, nil, { CanCollide = false, CastShadow = false })
		glow(eye, style.Eye, 1.5, 14)
		P("Brow", BLOCK, Vector3.new(1, 0.7, 2.8), Vector3.new(-3.1, 20.6, side * 1.7), dark, nil, Vector3.new(side * 22, 0, 0), { CanCollide = false, CastShadow = false })
		P("Horn", BLOCK, Vector3.new(1, 3.6, 1), Vector3.new(0, 22.3, side * 2.7), rgb(235, 225, 200), M.SmoothPlastic, Vector3.new(side * -20, 0, 0), { CanCollide = false, CastShadow = false })
	end

	-- Adornos por zona
	if zone.Id == "Playa" then
		-- Corona dorada y pinzas con "muesca"
		for i = 0, 4 do
			local a = i / 5 * math.pi * 2
			P("Corona", BLOCK, Vector3.new(0.8, 2, 0.8), Vector3.new(-0.5 + math.cos(a) * 2.6, 23, math.sin(a) * 2.6), rgb(255, 205, 50), M.Neon, nil, { CanCollide = false, CastShadow = false })
		end
		for _, side in { -1, 1 } do
			P(if side < 0 then "ArmL_Pinza" else "ArmR_Pinza", BLOCK, Vector3.new(3, 2, 2), Vector3.new(-3.2, 5.2, side * 7.3), dark, nil, Vector3.new(0, side * 25, 0), { CanCollide = false })
		end
	elseif zone.Id == "Selva" then
		for _, side in { -1, 1 } do
			P("Pelaje", BALL, Vector3.new(5, 3, 5), Vector3.new(0, 16.6, side * 6.3), rgb(50, 140, 60), M.LeafyGrass, nil, { CanCollide = false, CastShadow = false })
		end
		P("Pelaje", BALL, Vector3.new(7, 3, 9), Vector3.new(2.2, 15.6, 0), rgb(60, 160, 70), M.Grass, nil, { CanCollide = false, CastShadow = false })
		for i = 1, 3 do
			P("Liana", CYL, Vector3.new(6, 0.35, 0.35), Vector3.new(-3.4, 11 - i, (i - 2) * 2.6), rgb(55, 135, 50), M.Grass, Vector3.new(0, 0, 90), { CanCollide = false, CastShadow = false })
		end
	elseif zone.Id == "Volcan" then
		for i = -2, 2 do
			P("Grieta", BLOCK, Vector3.new(0.3, 5.5, 0.5), Vector3.new(-4.15, 11, i * 1.6), rgb(255, 120, 20), M.Neon, Vector3.new(0, 0, i * 12), { CanCollide = false, CastShadow = false })
		end
		local fire = Instance.new("Fire")
		fire.Size = 9
		fire.Heat = 10
		fire.Color = rgb(255, 150, 30)
		fire.SecondaryColor = rgb(255, 60, 20)
		fire.Parent = head
		glow(head, rgb(255, 120, 30), 1.2, 30)
	elseif zone.Id == "Glaciar" then
		for i = 1, 5 do
			P("Pua", BLOCK, Vector3.new(1.2, 4.5, 1.2), Vector3.new(3.4, 14 + (i % 2) * 1.5, (i - 3) * 2.4), rgb(150, 220, 255), M.Ice, Vector3.new(0, 0, 25), { CanCollide = false, CastShadow = false, Transparency = 0.2 })
		end
		P("Pelaje", BALL, Vector3.new(9, 4, 11), Vector3.new(1.5, 15, 0), Color3.new(1, 1, 1), M.Snow, nil, { CanCollide = false, CastShadow = false })
	elseif zone.Id == "Cielo" then
		for _, side in { -1, 1 } do
			for k = 1, 3 do
				P(if side < 0 then "WingL" .. k else "WingR" .. k, BLOCK, Vector3.new(0.5, 3.2 - k * 0.5, 9 - k * 1.6), Vector3.new(3.8, 14 + k * 1.6, side * (9 + k * 2.2)), if k == 1 then rgb(255, 235, 150) else rgb(200, 225, 255), M.Neon, Vector3.new(side * 25, 0, 0), { CanCollide = false, CastShadow = false, Transparency = 0.2 })
			end
		end
		local halo = P("Halo", CYL, Vector3.new(0.5, 7.5, 7.5), Vector3.new(-0.5, 24.5, 0), rgb(255, 235, 90), M.Neon, Vector3.new(0, 0, 90), { CanCollide = false, CastShadow = false })
		glow(halo, rgb(255, 235, 90), 1.2, 30)
	elseif zone.Id == "Espacio" then
		for i = -2, 2 do
			P("Vena", BLOCK, Vector3.new(0.3, 7, 0.5), Vector3.new(-4.15, 11, i * 1.7), style.Eye, M.Neon, nil, { CanCollide = false, CastShadow = false })
		end
		for k = 1, 3 do
			local orb = P("Orbit" .. k, BALL, Vector3.new(2.6, 2.6, 2.6), Vector3.new(0, 11, 0), if k == 1 then rgb(160, 90, 255) else style.Eye, M.Neon, nil, { CanCollide = false, CastShadow = false })
			orb:SetAttribute("OrbitIndex", k)
			glow(orb, orb.Color, 1, 12)
		end
		local halo = P("Halo", CYL, Vector3.new(0.5, 8.5, 8.5), Vector3.new(-0.5, 25, 0), rgb(160, 90, 255), M.Neon, Vector3.new(0, 0, 90), { CanCollide = false, CastShadow = false })
		glow(halo, rgb(160, 90, 255), 1.2, 30)
	end

	-- Hitbox invisible: caja del jefe (suelo a cuernos, brazos incluidos). Alcance de ataque y clic se miden contra
	-- su borde (shared/BossRange.lua); el servidor la deja quieta aunque el cliente anime el resto.
	local hitbox = P("Hitbox", BLOCK, Vector3.new(12, 25, 19), Vector3.new(-0.5, 12.5, 0), body, M.SmoothPlastic, nil, {
		Transparency = 1, CanCollide = false, CanQuery = true, CastShadow = false,
	})

	-- Todo soldado a Body (mantiene unido el conjunto si algún día se desancla)
	model.PrimaryPart = bodyPart
	for _, child in model:GetChildren() do
		if child:IsA("BasePart") and child ~= bodyPart then
			local weld = Instance.new("WeldConstraint")
			weld.Part0 = bodyPart
			weld.Part1 = child
			weld.Parent = child
		end
	end
	return { Model = model, Body = bodyPart, Head = head, Hitbox = hitbox, BaseColor = body, Scale = s }
end

return BossModels
