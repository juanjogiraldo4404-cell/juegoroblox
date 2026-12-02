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

local PLATE_GOOD = Color3.fromRGB(80, 240, 120)
local PLATE_BAD = Color3.fromRGB(255, 95, 110)
local PLATE_MAX = Color3.fromRGB(255, 215, 70)
local PLATE_FREE = Color3.fromRGB(190, 200, 225) -- parcela sin dueño / datos aún sin cargar
local PLATE_BASE = Color3.fromRGB(250, 250, 255)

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
		stroke.Thickness = 3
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
	self.onPlate = {} -- [Player] = true mientras sigue encima de la placa (una compra por pisada)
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

-- Posición de la máquina de esta parcela (nil si aún no se construyó)
function PlotUpgradePad:machinePosition(plot): Vector3?
	local st = plot.Pads and plot.Pads[self.Def.Key]
	return st and st.MachinePosition
end

function PlotUpgradePad:forget(player)
	self.lastUse[player] = nil
	self.onPlate[player] = nil
end

local function stateOf(self, plot)
	return plot.Pads[self.Def.Key]
end

-- Texto/colores de la placa según el estado del dueño (monedas, nivel). Sin dueño o sin datos cargados deja un estado neutro
-- (la placa y la máquina existen igualmente: solo el texto depende del dueño).
function PlotUpgradePad:updateGui(plot, data)
	local st = stateOf(self, plot)
	local labels = st and st.PlateLabels
	if not labels then
		return
	end
	local def = self.Def
	if not plot.Owner or not data then
		local idle = if plot.Owner then "loading" else "free"
		if st.PlateState ~= idle then
			st.PlateState = idle
			labels[2].Text = if plot.Owner then "Cargando..." else "Parcela libre"
			labels[3].Text = if plot.Owner then "" else "Esperando dueño"
			labels[4].Text = ""
			labels[4].TextColor3 = PLATE_FREE
			if st.PlatePad then
				st.PlatePad.Color = PLATE_FREE
			end
		end
		return
	end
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
	-- Una compra por pisada: mientras el jugador siga encima de la placa no vuelve a comprar (hay que bajarse y volver a
	-- pisarla). Se vigila la posición porque Touched no se dispara de forma fiable estando quieto ni al salir.
	if self.onPlate[player] then
		return
	end
	local trigger = stateOf(self, plot).PlateTrigger
	local root = character:FindFirstChild("HumanoidRootPart")
	if trigger and root then
		self.onPlate[player] = true
		task.spawn(function()
			local radius = trigger.Size.X / 2 + 2.5
			while self.onPlate[player] and player.Parent and root.Parent and trigger.Parent do
				local offset = root.Position - trigger.Position
				if Vector3.new(offset.X, 0, offset.Z).Magnitude > radius or math.abs(offset.Y) > 8 then
					break
				end
				task.wait(0.15)
			end
			self.onPlate[player] = nil
		end)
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
	disc("PlacaAnillo", 6.4, 0.12, 0.06, def.Accent, Enum.Material.Neon) -- anillo de identidad (naranja fuerza, cian velocidad)
	disc("PlacaBase", 5.6, 0.35, 0.175, PLATE_BASE, Enum.Material.SmoothPlastic)
	local pad = disc("Placa", 4.4, 0.2, 0.45, PLATE_FREE, Enum.Material.Neon)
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
	st.PlateTrigger = trigger
	st.PlateLabels = makeBillboard(trigger, Vector3.new(0, 3.6, 0), 340, 160, 70, 4)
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
	-- Posición de la máquina: el servidor valida con ella el entrenamiento por repeticiones y el cliente la usa para
	-- saber cuándo estás junto a ella (atributo en el modelo de la parcela)
	st.MachinePosition = origin.Position
	plot.Model:SetAttribute("Maquina" .. def.Key, origin.Position)
	plot.Model:SetAttribute("Maquina" .. def.Key .. "CF", origin) -- orientación (el cliente se tumba en el banco)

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
	local labels = makeBillboard(focus, Vector3.new(0, 4.6, 0), 320, 105, 80, 2)
	labels[1].Text = def.MachineTitle
	labels[1].TextColor3 = def.Accent
	labels[2].Text = def.machineCaption(level, stage)
end

-- Reconstruye placa y máquina solo cuando cambia algo (tamaño de la parcela / nivel) y refresca el cartel de la placa.
-- `data` puede ser nil (parcela sin dueño o datos sin cargar): se construye con nivel 0. Cada pieza va en pcall: un fallo
-- avisa con warn y NO impide construir el resto (ni la otra máquina ni la parcela).
function PlotUpgradePad:update(plot, data)
	local st = stateOf(self, plot)
	if not st then
		warn(("[PlotUpgradePad] %s: la parcela %s no tiene estado de pad (attach no se ejecutó)"):format(self.Def.Key, plot.Model.Name))
		return
	end
	local level = if data then self.Def.getLevel(data) else 0
	plot.Model:SetAttribute("Nivel" .. self.Def.Key, level) -- lo lee la guía del cliente (Guide)
	local sizeKey = plot.Floor.Size.X .. "x" .. plot.Floor.Size.Z
	if st.PlateKey ~= sizeKey then
		local ok, err = pcall(self.buildPlate, self, plot)
		if ok then
			st.PlateKey = sizeKey
		else
			st.PlateKey = nil
			warn(("[PlotUpgradePad] Falló la placa de la %s en %s: %s"):format(self.Def.MachineName, plot.Model.Name, tostring(err)))
		end
	end
	local machineKey = sizeKey .. ":" .. level
	if st.MachineKey ~= machineKey then
		local ok, err = pcall(self.buildMachine, self, plot, level)
		if ok then
			st.MachineKey = machineKey
		else
			st.MachineKey = nil
			warn(("[PlotUpgradePad] Falló la %s de %s: %s"):format(self.Def.MachineName, plot.Model.Name, tostring(err)))
		end
	end
	local ok, err = pcall(self.updateGui, self, plot, data)
	if not ok then
		warn(("[PlotUpgradePad] Falló el cartel de la %s en %s: %s"):format(self.Def.MachineName, plot.Model.Name, tostring(err)))
	end
end

function PlotUpgradePad:clear(plot)
	local st = stateOf(self, plot)
	st.PlateFolder:ClearAllChildren()
	st.MachineFolder:ClearAllChildren()
	st.PlateKey, st.MachineKey, st.PlateLabels, st.PlatePad, st.PlateState, st.MachineBurst = nil, nil, nil, nil, nil, nil
end

return PlotUpgradePad
