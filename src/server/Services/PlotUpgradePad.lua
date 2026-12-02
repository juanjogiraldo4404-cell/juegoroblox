--!nonstrict
-- Placa de mejora + máquina de una parcela, reutilizable: la máquina de fuerza y la de velocidad comparten TODO este
-- código y solo se diferencian por su definición (PlotMachines.lua).
--
-- Una placa de presión neón con cartel (título, nivel, efecto actual > siguiente, coste; el color del coste/placa es verde si
-- el dueño puede pagarlo, rojo si no y dorado en el nivel máximo) y, a su lado, el modelo de la máquina con su cartel.
-- Pisar la placa (solo el dueño, debounce def.Settings.PlateCooldown en servidor) sube un nivel pagando monedas.
--
-- Definición (def):
--   Key, FolderSuffix        id y sufijo de las carpetas de la parcela ("" -> "Placa"/"Maquina")
--   MachineName              nombre para los avisos ("máquina de fuerza")
--   Settings                 tabla de Config (MaxLevel, PlateCooldown)
--   Side                     1 = derecha de la entrada, -1 = izquierda (visto desde el camino hacia la parcela)
--   MachineRotation          giro (rad) de la máquina sobre su sitio
--   Accent                   color de identidad (anillo de la placa y título)
--   PlateTitle, MachineTitle textos de los carteles
--   getLevel(data) / setLevel(data, level)
--   cost(level)              coste de pasar de `level` a `level + 1`
--   stageOf(level)           (stage, índice de etapa)
--   effectNow(level) / effectNext(level)   texto del efecto (p.ej. "x3.05")
--   effectLabel              prefijo del texto en nivel máximo ("Fuerza", "Velocidad")
--   machineCaption(level, stage)           segunda línea del cartel de la máquina
--   buildModel(ctx)          construye el modelo; ctx = { P, level, stage, folder, origin }; devuelve la pieza foco
--   onUpgraded(player, data) efectos secundarios (sincronizar HUD, aplicar WalkSpeed...)

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local NumberFormat = require(ReplicatedStorage.Shared.NumberFormat)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local DataService = require(script.Parent.DataService)
local Sfx = require(script.Parent.Parent.Sfx)

local PlotUpgradePad = {}
PlotUpgradePad.__index = PlotUpgradePad

local notifyRemote = Remotes.getEvent("Notify")

local PLATE_GOOD = Color3.fromRGB(70, 225, 105)
local PLATE_BAD = Color3.fromRGB(235, 75, 70)
local PLATE_MAX = Color3.fromRGB(255, 205, 70)

local function notify(player, text: string, kind: string)
	notifyRemote:FireClient(player, { Text = text, Kind = kind })
end

-- ---------------------------------------------------------------------------
-- Utilidades de construcción (también las usa PlotService)
-- ---------------------------------------------------------------------------

function PlotUpgradePad.makePart(name: string, size: Vector3, cframe: CFrame, color: Color3, material: Enum.Material, parent: Instance): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.CFrame = cframe
	part.Color = color
	part.Material = material
	part.Anchored = true
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = parent
	return part
end

-- Cartel BillboardGui con `rows` líneas de texto (2 por defecto). Devuelve las etiquetas { línea1, línea2... }
function PlotUpgradePad.makeBillboard(parent: BasePart, offset: Vector3, width: number, height: number, maxDistance: number, rows: number?)
	rows = rows or 2
	local gui = Instance.new("BillboardGui")
	gui.Name = "Info"
	gui.Size = UDim2.fromOffset(width, height)
	gui.StudsOffset = offset
	gui.MaxDistance = maxDistance
	gui.Parent = parent
	local labels = {}
	for i = 1, rows do
		local label = Instance.new("TextLabel")
		label.Size = UDim2.new(1, 0, 1 / rows, 0)
		label.Position = UDim2.fromScale(0, (i - 1) / rows)
		label.BackgroundTransparency = 1
		label.Font = Enum.Font.FredokaOne
		label.TextScaled = true
		label.TextColor3 = Color3.new(1, 1, 1)
		local stroke = Instance.new("UIStroke")
		stroke.Thickness = 2.5
		stroke.Color = Color3.fromRGB(20, 20, 30)
		stroke.Parent = label
		label.Parent = gui
		labels[i] = label
	end
	return labels
end

local makePart, makeBillboard = PlotUpgradePad.makePart, PlotUpgradePad.makeBillboard

-- ---------------------------------------------------------------------------
-- Placa + máquina
-- ---------------------------------------------------------------------------

function PlotUpgradePad.new(def)
	local self = setmetatable({}, PlotUpgradePad)
	self.Def = def
	self.lastUse = {} -- [Player] = os.clock() del último uso de la placa
	return self
end

-- Crea las carpetas de la placa y la máquina en el modelo de la parcela y el estado propio en plot.Pads[Key]
function PlotUpgradePad:attach(plot, model: Instance)
	local suffix = self.Def.FolderSuffix
	local plateFolder = Instance.new("Folder")
	plateFolder.Name = "Placa" .. suffix
	plateFolder.Parent = model
	local machineFolder = Instance.new("Folder")
	machineFolder.Name = "Maquina" .. suffix
	machineFolder.Parent = model
	plot.Pads = plot.Pads or {}
	plot.Pads[self.Def.Key] = { PlateFolder = plateFolder, MachineFolder = machineFolder }
end

function PlotUpgradePad:forget(player)
	self.lastUse[player] = nil
end

local function stateOf(self, plot)
	return plot.Pads[self.Def.Key]
end

-- Texto/colores de la placa según el estado del dueño (monedas, nivel)
function PlotUpgradePad:updateGui(plot, data)
	local st = stateOf(self, plot)
	local labels = st.PlateLabels
	if not labels or not plot.Owner or not data then
		return
	end
	local def = self.Def
	local level = def.getLevel(data)
	local state
	if level >= def.Settings.MaxLevel then
		state = "max"
		labels[2].Text = ("Nivel %d (máximo)"):format(level)
		labels[3].Text = ("%s %s"):format(def.effectLabel, def.effectNow(level))
		labels[4].Text = "NIVEL MÁXIMO"
	else
		local cost = def.cost(level)
		state = if data.Coins >= cost then "good" else "bad"
		labels[2].Text = ("Nivel %d  >  %d"):format(level, level + 1)
		labels[3].Text = ("%s %s  >  %s"):format(def.effectLabel, def.effectNow(level), def.effectNext(level))
		labels[4].Text = ("Coste: %s"):format(NumberFormat.format(cost))
	end
	if st.PlateState ~= state then
		st.PlateState = state
		local color = if state == "good" then PLATE_GOOD elseif state == "bad" then PLATE_BAD else PLATE_MAX
		labels[4].TextColor3 = color
		if st.PlatePad then
			st.PlatePad.Color = color
		end
	end
end

-- Sube un nivel si el dueño puede pagarlo (lo llama la placa; todo se valida aquí)
function PlotUpgradePad:upgrade(plot, player)
	local def = self.Def
	local data = DataService.get(player)
	if not data then
		return
	end
	local level = def.getLevel(data)
	if level >= def.Settings.MaxLevel then
		notify(player, ("Tu %s ya está al nivel máximo"):format(def.MachineName), "Info")
		return
	end
	local cost = def.cost(level)
	if data.Coins < cost then
		notify(player, ("Te faltan %s monedas para mejorar la %s"):format(NumberFormat.format(cost - data.Coins), def.MachineName), "Error")
		return
	end
	data.Coins -= cost
	def.setLevel(data, level + 1)
	def.onUpgraded(player, data)
	Sfx.fire(player, "Purchase")
	local _, stageNow = def.stageOf(level + 1)
	local _, stageBefore = def.stageOf(level)
	notify(player, ("%s mejorada: nivel %d (%s %s)%s"):format(
		def.MachineTitle, level + 1, def.effectLabel:lower(), def.effectNow(level + 1),
		if stageNow > stageBefore then " - ¡nuevo aspecto!" else ""
	), "Success")

	-- La placa se hunde y vuelve; partículas en la placa y en la máquina
	local st = stateOf(self, plot)
	local pad = st.PlatePad
	if pad and pad.Parent then
		local up = pad.CFrame
		TweenService:Create(pad, TweenInfo.new(0.12), { CFrame = up - Vector3.new(0, 0.25, 0) }):Play()
		task.delay(0.7, function()
			if pad.Parent then
				TweenService:Create(pad, TweenInfo.new(0.2), { CFrame = up }):Play()
			end
		end)
		local burst = pad:FindFirstChild("Burst")
		if burst then
			burst:Emit(25)
		end
	end
	st.MachineKey = nil -- fuerza reconstruir con el nuevo nivel
	self:update(plot, data)
	if st.MachineBurst then
		st.MachineBurst:Emit(45)
	end
end

function PlotUpgradePad:onTouched(plot, hit: BasePart)
	local character = hit:FindFirstAncestorOfClass("Model")
	local player = character and Players:GetPlayerFromCharacter(character)
	if not player then
		return
	end
	local now = os.clock()
	if self.lastUse[player] and now - self.lastUse[player] < self.Def.Settings.PlateCooldown then
		return
	end
	self.lastUse[player] = now
	if plot.Owner ~= player then
		if plot.Owner then
			notify(player, ("Esta máquina es de %s"):format(plot.Owner.DisplayName), "Error")
		end
		return
	end
	self:upgrade(plot, player)
end

function PlotUpgradePad:buildPlate(plot)
	local def = self.Def
	local st = stateOf(self, plot)
	local floor = plot.Floor
	local folder = st.PlateFolder
	folder:ClearAllChildren()
	st.PlatePad, st.PlateLabels, st.PlateState = nil, nil, nil
	local top = floor.Size.Y / 2
	local cx, cz = def.Side * (floor.Size.X / 2 - 11.5), floor.Size.Z / 2 - 5.5
	local function at(y: number)
		return floor.CFrame * CFrame.new(cx, top + y, cz) * CFrame.Angles(0, 0, math.rad(90)) -- cilindro vertical
	end
	local function disc(name: string, diameter: number, height: number, y: number, color: Color3, material: Enum.Material)
		local p = makePart(name, Vector3.new(height, diameter, diameter), at(y), color, material, folder)
		p.Shape = Enum.PartType.Cylinder
		p.CanCollide = false
		p.CastShadow = false
		return p
	end
	disc("PlacaAnillo", 5.8, 0.12, 0.06, def.Accent, Enum.Material.Neon) -- anillo de identidad (naranja fuerza, cian velocidad)
	disc("PlacaBase", 5.2, 0.35, 0.175, Color3.fromRGB(52, 56, 68), Enum.Material.Concrete)
	local pad = disc("Placa", 4.2, 0.2, 0.45, PLATE_BAD, Enum.Material.Neon)
	local burst = Instance.new("ParticleEmitter")
	burst.Name = "Burst"
	burst.Rate = 0
	burst.Enabled = false
	burst.Color = ColorSequence.new(def.Accent, Color3.fromRGB(255, 240, 120))
	burst.LightEmission = 0.8
	burst.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.6), NumberSequenceKeypoint.new(1, 0) })
	burst.Lifetime = NumberRange.new(0.6, 1.2)
	burst.Speed = NumberRange.new(8, 14)
	burst.SpreadAngle = Vector2.new(40, 40)
	burst.EmissionDirection = Enum.NormalId.Right -- tras girar el cilindro, la cara "arriba" es X local
	burst.Acceleration = Vector3.new(0, -12, 0)
	burst.Parent = pad

	-- Zona de toque invisible (más alta que la placa para que Touched sea fiable al caminar)
	local trigger = makePart("PlacaZona", Vector3.new(4.6, 2.5, 4.6), floor.CFrame * CFrame.new(cx, top + 1.25, cz), Color3.new(1, 1, 1), Enum.Material.SmoothPlastic, folder)
	trigger.Transparency = 1
	trigger.CanCollide = false
	trigger.CanQuery = false
	trigger.CastShadow = false
	trigger.Touched:Connect(function(hit)
		self:onTouched(plot, hit)
	end)

	st.PlatePad = pad
	st.PlateLabels = makeBillboard(trigger, Vector3.new(0, 3.2, 0), 260, 120, 60, 4)
	st.PlateLabels[1].Text = def.PlateTitle
	st.PlateLabels[1].TextColor3 = def.Accent
end

function PlotUpgradePad:buildMachine(plot, level: number)
	local def = self.Def
	local st = stateOf(self, plot)
	local floor = plot.Floor
	local folder = st.MachineFolder
	folder:ClearAllChildren()
	st.MachineBurst = nil
	local stage = def.stageOf(level)
	local top = floor.Size.Y / 2
	local origin = floor.CFrame
		* CFrame.new(def.Side * (floor.Size.X / 2 - 4.5), top, floor.Size.Z / 2 - 5.5)
		* CFrame.Angles(0, def.MachineRotation, 0)
	-- Marco local del modelo: origen en el suelo; P(...) coloca una pieza respecto a él
	local function P(name: string, shape: Enum.PartType, size: Vector3, offset: Vector3, color: Color3, material: Enum.Material, extra: CFrame?)
		local p = makePart(name, size, origin * CFrame.new(offset) * (extra or CFrame.new()), color, material, folder)
		p.Shape = shape
		p.CastShadow = false
		return p
	end
	local focus = def.buildModel({ P = P, level = level, stage = stage, folder = folder, origin = origin })

	-- Brillo y partículas
	local accent = stage.Color
	local emitter = Instance.new("ParticleEmitter")
	emitter.Color = ColorSequence.new(accent, Color3.new(1, 1, 1))
	emitter.LightEmission = 0.9
	emitter.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.7), NumberSequenceKeypoint.new(1, 0) })
	emitter.Lifetime = NumberRange.new(0.8, 1.6)
	emitter.Speed = NumberRange.new(5, 10)
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.Rate = 0
	emitter.Parent = focus
	st.MachineBurst = emitter
	if stage.Glow then
		local light = Instance.new("PointLight")
		light.Color = accent
		light.Brightness = 1.2
		light.Range = 14
		light.Shadows = false
		light.Parent = focus
		local sparkle = Instance.new("ParticleEmitter")
		sparkle.Color = ColorSequence.new(accent)
		sparkle.LightEmission = 1
		sparkle.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 0) })
		sparkle.Lifetime = NumberRange.new(1, 2)
		sparkle.Speed = NumberRange.new(1, 3)
		sparkle.Rate = 5
		sparkle.SpreadAngle = Vector2.new(180, 180)
		sparkle.Parent = focus
	end

	-- Cartel sobre la máquina
	local labels = makeBillboard(focus, Vector3.new(0, 4.2, 0), 230, 80, 70, 2)
	labels[1].Text = def.MachineTitle
	labels[1].TextColor3 = def.Accent
	labels[2].Text = def.machineCaption(level, stage)
end

-- Reconstruye placa y máquina solo cuando cambia algo (tamaño de la parcela / nivel) y refresca el cartel de la placa
function PlotUpgradePad:update(plot, data)
	local st = stateOf(self, plot)
	local level = self.Def.getLevel(data)
	local sizeKey = plot.Floor.Size.X .. "x" .. plot.Floor.Size.Z
	if st.PlateKey ~= sizeKey then
		st.PlateKey = sizeKey
		self:buildPlate(plot)
	end
	local machineKey = sizeKey .. ":" .. level
	if st.MachineKey ~= machineKey then
		st.MachineKey = machineKey
		self:buildMachine(plot, level)
	end
	self:updateGui(plot, data)
end

function PlotUpgradePad:clear(plot)
	local st = stateOf(self, plot)
	st.PlateFolder:ClearAllChildren()
	st.MachineFolder:ClearAllChildren()
	st.PlateKey, st.MachineKey, st.PlateLabels, st.PlatePad, st.PlateState, st.MachineBurst = nil, nil, nil, nil, nil, nil
end

return PlotUpgradePad
