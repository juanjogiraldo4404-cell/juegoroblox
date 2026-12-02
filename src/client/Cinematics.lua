--!nonstrict
-- Cinemáticas de botín (Remote LootCinematic). Común y Raro NO tienen cinemática: aparecen en una tarjeta en el
-- centro de la pantalla con su skin. Épico, Legendario, Mítico y Secreto son cada vez más épicas.
-- Una a la vez (cola). Durante la cinemática se desactivan los controles; los efectos de Lighting,
-- partes, GUIs y la cámara se limpian siempre al terminar (incluso si hay un error).

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local NumberFormat = require(ReplicatedStorage.Shared.NumberFormat)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Toast = require(script.Parent.UI.Toast)
local Sfx = require(script.Parent.Sfx)
local CameraGuard = require(script.Parent.CameraGuard)
local ItemIcon = require(script.Parent.UI.ItemIcon)

local Cinematics = {}

local player = Players.LocalPlayer
local DURATIONS = { [2] = 3, [3] = 4.5, [4] = 6, [5] = 8 } -- por CinematicLevel
local FADE_OUT = 0.35
local TITLES = { Epico = "¡ÉPICO!", Legendario = "¡LEGENDARIO!", Mitico = "¡MÍTICO!", Secreto = "¡SECRETO!" }

local screen, announceGui
local queue = {}
local running = false

-- ---------------------------------------------------------------------------
-- Utilidades
-- ---------------------------------------------------------------------------

local function tween(instance: Instance, duration: number, props, style: Enum.EasingStyle?, direction: Enum.EasingDirection?)
	local t = TweenService:Create(instance, TweenInfo.new(duration, style or Enum.EasingStyle.Quad, direction or Enum.EasingDirection.Out), props)
	t:Play()
	return t
end

local function rainbow(t: number, offset: number?): Color3
	return Color3.fromHSV((t * 0.6 + (offset or 0)) % 1, 0.85, 1)
end

-- Reloj de línea de tiempo: at(t) espera hasta t segundos desde el inicio
local function timeline()
	local start = os.clock()
	return function(t: number)
		local remaining = t - (os.clock() - start)
		if remaining > 0 then
			task.wait(remaining)
		end
	end
end

local function getRoot(): BasePart?
	local character = player.Character
	return character and character:FindFirstChild("HumanoidRootPart")
end

-- Contexto de una cinemática: todo lo que se registra con track() se limpia al final
local function newContext()
	local ctx = { Items = {}, Shake = 0 }
	function ctx.track(obj)
		table.insert(ctx.Items, obj)
		return obj
	end
	function ctx.cleanup()
		for i = #ctx.Items, 1, -1 do
			local obj = ctx.Items[i]
			if typeof(obj) == "Instance" then
				pcall(obj.Destroy, obj)
			elseif typeof(obj) == "RBXScriptConnection" then
				obj:Disconnect()
			elseif type(obj) == "function" then
				pcall(obj)
			end
		end
		ctx.Items = {}
	end
	return ctx
end

-- Efecto de Lighting temporal
local function addEffect(ctx, className: string, props)
	local effect = Instance.new(className)
	effect.Name = "AT_Cinematic"
	for k, v in props do
		effect[k] = v
	end
	effect.Parent = Lighting
	ctx.track(effect)
	return effect
end

-- Desactiva los controles del jugador (CameraGuard.release() los reactiva al terminar)
local function disableControls(ctx)
	CameraGuard.disableControls()
end

-- Cámara scriptable: camFn(elapsed) -> CFrame, fov. Aplica ctx.Shake. Restaura al limpiar.
local function startCamera(ctx, camFn)
	local camera = Workspace.CurrentCamera
	camera.CameraType = Enum.CameraType.Scriptable
	local elapsed = 0
	local conn = RunService.RenderStepped:Connect(function(dt)
		elapsed += dt
		local root = getRoot()
		if not root then
			return
		end
		local cf, fov = camFn(elapsed, root)
		if cf then
			if ctx.Shake > 0 then
				local s = ctx.Shake
				cf *= CFrame.new((math.random() - 0.5) * s, (math.random() - 0.5) * s, 0)
					* CFrame.Angles(0, 0, math.rad((math.random() - 0.5) * s * 4))
			end
			camera.CFrame = cf
		end
		if fov then
			camera.FieldOfView = fov
		end
	end)
	ctx.track(function()
		conn:Disconnect()
		-- CameraType, CameraSubject, FieldOfView y controles los restaura CameraGuard.release() (play)
	end)
end

-- Temblor que decae
local function shake(ctx, amount: number, duration: number)
	ctx.Shake = amount
	task.spawn(function()
		local start = os.clock()
		while os.clock() - start < duration do
			ctx.Shake = amount * (1 - (os.clock() - start) / duration)
			task.wait()
		end
		ctx.Shake = 0
	end)
end

local function playSound(ctx, key: string)
	local id = Config.Sounds[key]
	if not id or id == 0 then
		return -- sin sonido hasta pegar el id en Config.Sounds
	end
	local sound = Instance.new("Sound")
	sound.SoundId = "rbxassetid://" .. id
	sound.Volume = 0.8
	sound.Parent = screen
	ctx.track(sound)
	sound:Play()
end

-- Cámaras: posición relativa al personaje
local function lookAtHead(position: Vector3, root: BasePart)
	return CFrame.lookAt(position, root.Position + Vector3.new(0, 1.5, 0))
end

-- ---------------------------------------------------------------------------
-- Elementos de GUI (viven dentro de un CanvasGroup para poder desvanecerse a la vez)
-- ---------------------------------------------------------------------------

local function newFrame(parent: Instance, color: Color3, transparency: number): Frame
	local frame = Instance.new("Frame")
	frame.Size = UDim2.fromScale(1, 1)
	frame.BackgroundColor3 = color
	frame.BackgroundTransparency = transparency
	frame.BorderSizePixel = 0
	frame.Parent = parent
	return frame
end

local function flash(group: Instance, color: Color3, duration: number)
	local frame = newFrame(group, color, 0.05)
	frame.ZIndex = 20
	tween(frame, duration, { BackgroundTransparency = 1 })
	task.delay(duration + 0.1, function()
		frame:Destroy()
	end)
end

local function letterbox(group: Instance, height: number)
	for _, top in { true, false } do
		local bar = newFrame(group, Color3.new(0, 0, 0), 0)
		bar.AnchorPoint = Vector2.new(0, if top then 0 else 1)
		bar.Position = UDim2.fromScale(0, if top then 0 else 1)
		bar.Size = UDim2.fromScale(1, 0)
		bar.ZIndex = 5
		tween(bar, 0.8, { Size = UDim2.fromScale(1, height) }, Enum.EasingStyle.Quint)
	end
end

-- Rayos giratorios (líneas que cruzan el centro con degradado)
local function rays(group: Instance, count: number, colorFn, spinSeconds: number, ctx)
	local container = Instance.new("Frame")
	container.AnchorPoint = Vector2.new(0.5, 0.5)
	container.Position = UDim2.fromScale(0.5, 0.45)
	container.Size = UDim2.fromOffset(2600, 2600)
	container.BackgroundTransparency = 1
	container.ZIndex = 2
	container.Parent = group
	local lines = {}
	for i = 1, count do
		local line = Instance.new("Frame")
		line.AnchorPoint = Vector2.new(0.5, 0.5)
		line.Position = UDim2.fromScale(0.5, 0.5)
		line.Size = UDim2.fromOffset(26, 2600)
		line.Rotation = (i - 1) * (180 / count)
		line.BorderSizePixel = 0
		line.BackgroundColor3 = colorFn(0, i)
		line.BackgroundTransparency = 0.35
		local gradient = Instance.new("UIGradient")
		gradient.Rotation = 90
		gradient.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.5, 0),
			NumberSequenceKeypoint.new(1, 1),
		})
		gradient.Parent = line
		line.Parent = container
		lines[i] = line
	end
	tween(container, spinSeconds, { Rotation = 120 }, Enum.EasingStyle.Linear)
	local start = os.clock()
	ctx.track(RunService.RenderStepped:Connect(function()
		local t = os.clock() - start
		for i, line in lines do
			line.BackgroundColor3 = colorFn(t, i)
		end
	end))
	return container
end

-- Texto grande de una pieza con escala animada (UIScale)
local function bigText(group: Instance, text: string, color: Color3, size: number, y: number): TextLabel
	local label = Instance.new("TextLabel")
	label.AnchorPoint = Vector2.new(0.5, 0.5)
	label.Position = UDim2.fromScale(0.5, y)
	label.Size = UDim2.fromOffset(900, size * 1.3)
	label.BackgroundTransparency = 1
	label.Text = text
	label.TextColor3 = color
	label.Font = Enum.Font.GothamBlack
	label.TextSize = size
	label.ZIndex = 10
	label.Parent = group
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 3
	stroke.Color = Color3.new(0, 0, 0)
	stroke.Parent = label
	local scale = Instance.new("UIScale")
	scale.Scale = 0
	scale.Parent = label
	tween(scale, 0.6, { Scale = 1 }, Enum.EasingStyle.Back)
	return label
end

-- Letras animadas una a una (aparecen con rebote escalonado). colorFn(t, i) -> Color3 las repinta cada frame.
local function letters(group: Instance, text: string, colorFn, size: number, y: number, stagger: number, ctx)
	local holder = Instance.new("Frame")
	holder.AnchorPoint = Vector2.new(0.5, 0.5)
	holder.Position = UDim2.fromScale(0.5, y)
	holder.Size = UDim2.new(1, 0, 0, size * 1.3)
	holder.BackgroundTransparency = 1
	holder.ZIndex = 10
	holder.Parent = group
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.Parent = holder

	local labels = {}
	for i = 1, utf8.len(text) do
		local ch = text:sub(utf8.offset(text, i), utf8.offset(text, i + 1) - 1)
		local label = Instance.new("TextLabel")
		label.AutomaticSize = Enum.AutomaticSize.X
		label.Size = UDim2.fromOffset(0, size * 1.3)
		label.BackgroundTransparency = 1
		label.Text = ch
		label.TextColor3 = colorFn(0, i)
		label.Font = Enum.Font.GothamBlack
		label.TextSize = size
		label.LayoutOrder = i
		label.ZIndex = 10
		label.Parent = holder
		local stroke = Instance.new("UIStroke")
		stroke.Thickness = 3
		stroke.Color = Color3.new(0, 0, 0)
		stroke.Parent = label
		local scale = Instance.new("UIScale")
		scale.Scale = 0
		scale.Parent = label
		labels[i] = label
		task.delay((i - 1) * stagger, function()
			tween(scale, 0.45, { Scale = 1 }, Enum.EasingStyle.Back)
		end)
	end
	local start = os.clock()
	ctx.track(RunService.RenderStepped:Connect(function()
		local t = os.clock() - start
		for i, label in labels do
			label.TextColor3 = colorFn(t, i)
		end
	end))
	return holder
end

-- Nombre del objeto bajo el título
local function itemName(group: Instance, def, rarity, y: number, size: number?)
	local label = bigText(group, def.Name, rarity.UiColor, size or 34, y)
	return label
end

-- Fragmentos: la pantalla "se rompe" y los trozos salen despedidos
local function shatter(group: Instance, tint: Color3)
	local cols, rows = 8, 5
	for cx = 0, cols - 1 do
		for cy = 0, rows - 1 do
			local shard = Instance.new("Frame")
			shard.AnchorPoint = Vector2.new(0.5, 0.5)
			shard.Size = UDim2.fromScale(1 / cols + 0.01, 1 / rows + 0.01)
			local pos = UDim2.fromScale((cx + 0.5) / cols, (cy + 0.5) / rows)
			shard.Position = pos
			shard.Rotation = math.random(-6, 6)
			shard.BackgroundColor3 = tint:Lerp(Color3.new(0, 0, 0), math.random() * 0.6)
			shard.BackgroundTransparency = 0.15
			shard.BorderSizePixel = 0
			shard.ZIndex = 15
			shard.Parent = group
			local dx, dy = (cx + 0.5) / cols - 0.5, (cy + 0.5) / rows - 0.5
			local fly = UDim2.fromScale(0.5 + dx * (2 + math.random()), 0.5 + dy * (2 + math.random()) + 0.4)
			task.delay(0.15 + math.random() * 0.15, function()
				tween(shard, 1.1, {
					Position = fly,
					Rotation = shard.Rotation + math.random(-120, 120),
					BackgroundTransparency = 1,
				}, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
			end)
			task.delay(1.6, function()
				shard:Destroy()
			end)
		end
	end
end

-- ---------------------------------------------------------------------------
-- Efectos de mundo (locales: partes en la cámara y emisores en el personaje)
-- ---------------------------------------------------------------------------

local function particles(ctx, colorA: Color3, colorB: Color3, rate: number, speed: number)
	local root = getRoot()
	if not root then
		return
	end
	local emitter = Instance.new("ParticleEmitter")
	emitter.Color = ColorSequence.new(colorA, colorB)
	emitter.LightEmission = 1
	emitter.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.7), NumberSequenceKeypoint.new(1, 0) })
	emitter.Lifetime = NumberRange.new(1, 2)
	emitter.Rate = rate
	emitter.Speed = NumberRange.new(speed * 0.5, speed)
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.Parent = root
	ctx.track(emitter)
end

-- Esferas de neón girando alrededor del personaje. colorFn(t, i) -> Color3
local function aura(ctx, count: number, colorFn)
	local root = getRoot()
	if not root then
		return
	end
	local container = Instance.new("Folder")
	container.Name = "AT_Aura"
	container.Parent = Workspace.CurrentCamera -- local al cliente
	ctx.track(container)
	local orbs = {}
	for i = 1, count do
		local orb = Instance.new("Part")
		orb.Shape = Enum.PartType.Ball
		orb.Size = Vector3.one * 0.7
		orb.Material = Enum.Material.Neon
		orb.Anchored = true
		orb.CanCollide = false
		orb.CanQuery = false
		orb.CanTouch = false
		orb.Parent = container
		orbs[i] = orb
	end
	local start = os.clock()
	ctx.track(RunService.Heartbeat:Connect(function()
		local r = getRoot()
		if not r then
			return
		end
		local t = os.clock() - start
		for i, orb in orbs do
			local angle = t * 2.2 + (i / count) * math.pi * 2
			local radius = 3.6 + math.sin(t * 3 + i) * 0.6
			orb.Position = r.Position + Vector3.new(math.cos(angle) * radius, math.sin(t * 2 + i) * 2.2, math.sin(angle) * radius)
			orb.Color = colorFn(t, i)
		end
	end))
end

-- Cámara lenta simulada: ralentiza las animaciones del personaje (se restauran al limpiar)
local function slowMotion(ctx, speed: number)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local animator = humanoid and humanoid:FindFirstChildOfClass("Animator")
	if not animator then
		return
	end
	local conn = RunService.Heartbeat:Connect(function()
		for _, track in animator:GetPlayingAnimationTracks() do
			track:AdjustSpeed(speed)
		end
	end)
	ctx.track(function()
		conn:Disconnect()
		for _, track in animator:GetPlayingAnimationTracks() do
			track:AdjustSpeed(1)
		end
	end)
end

-- ---------------------------------------------------------------------------
-- Cinemáticas por nivel
-- ---------------------------------------------------------------------------

local function goldColor(t: number, i: number): Color3
	return Color3.fromHSV(0.1 + 0.02 * math.sin(t * 4 + i), 0.85, 1)
end

local function redPink(t: number, i: number): Color3
	return Color3.fromRGB(255, 60, 90):Lerp(Color3.fromRGB(255, 130, 200), (math.sin(t * 4 + i) + 1) / 2)
end

local function rainbowFn(t: number, i: number): Color3
	return rainbow(t, i * 0.08)
end

local levels = {}

-- Épico (3 s): pantalla oscura, cámara que se acerca, partículas moradas, texto con escala
levels[2] = function(ctx, group, item, def, rarity)
	local at = timeline()
	local dark = newFrame(group, Color3.new(0, 0, 0), 1)
	tween(dark, 0.5, { BackgroundTransparency = 0.45 })
	addEffect(ctx, "ColorCorrectionEffect", { Saturation = 0.2, TintColor = Color3.fromRGB(220, 190, 255) })
	particles(ctx, Color3.fromRGB(190, 110, 255), Color3.fromRGB(120, 40, 220), 60, 9)
	startCamera(ctx, function(t, root)
		local dist = 16 - 9 * math.min(t / 2.6, 1) ^ 0.5 -- se acerca
		local pos = root.Position + root.CFrame.LookVector * dist + Vector3.new(0, 2, 0)
		return lookAtHead(pos, root), 70 - 8 * math.min(t / 3, 1)
	end)
	playSound(ctx, "LootEpic")
	at(0.3)
	bigText(group, TITLES.Epico, rarity.UiColor, 80, 0.36)
	at(0.7)
	itemName(group, def, rarity, 0.5)
	return at
end

-- Legendario (4.5 s): cámara orbitando, rayos dorados, temblor, sonido, letras doradas animadas
levels[3] = function(ctx, group, item, def, rarity)
	local at = timeline()
	local dark = newFrame(group, Color3.new(0, 0, 0), 1)
	tween(dark, 0.4, { BackgroundTransparency = 0.5 })
	addEffect(ctx, "ColorCorrectionEffect", { Saturation = 0.3, TintColor = Color3.fromRGB(255, 235, 190) })
	addEffect(ctx, "BloomEffect", { Intensity = 1.2, Size = 30, Threshold = 0.8 })
	rays(group, 10, goldColor, 12, ctx)
	particles(ctx, Color3.fromRGB(255, 220, 90), Color3.fromRGB(255, 140, 0), 90, 12)
	startCamera(ctx, function(t, root)
		local angle = math.rad(-90) + t / 4.5 * math.pi * 1.5
		local pos = root.Position + Vector3.new(math.cos(angle) * 10, 3 + t * 0.3, math.sin(angle) * 10)
		return lookAtHead(pos, root), 70
	end)
	playSound(ctx, "LootLegendary")
	shake(ctx, 0.6, 1.2)
	at(0.4)
	letters(group, TITLES.Legendario, goldColor, 76, 0.34, 0.06, ctx)
	at(1.2)
	itemName(group, def, rarity, 0.5)
	at(2.0)
	shake(ctx, 0.3, 0.8)
	return at
end

-- Mítico (6 s): cámara lenta simulada, aura roja/rosa, la pantalla se rompe en fragmentos
levels[4] = function(ctx, group, item, def, rarity)
	local at = timeline()
	letterbox(group, 0.1)
	local cc = addEffect(ctx, "ColorCorrectionEffect", { Saturation = 0, TintColor = Color3.new(1, 1, 1) })
	tween(cc, 1.5, { Saturation = -0.5, TintColor = Color3.fromRGB(255, 190, 200), Contrast = 0.2 })
	addEffect(ctx, "BloomEffect", { Intensity = 1.5, Size = 40, Threshold = 0.7 })
	slowMotion(ctx, 0.25)
	particles(ctx, Color3.fromRGB(255, 60, 90), Color3.fromRGB(255, 150, 210), 70, 6)
	aura(ctx, 14, redPink)
	startCamera(ctx, function(t, root)
		-- arco lento de detrás hacia el frente con zoom (movimiento suave = sensación de cámara lenta)
		local k = math.min(t / 5.5, 1)
		local eased = k * k * (3 - 2 * k)
		local angle = math.rad(200) + eased * math.rad(160)
		local dist = 14 - 6 * eased
		local pos = root.Position + Vector3.new(math.cos(angle) * dist, 2 + eased, math.sin(angle) * dist)
		return lookAtHead(pos, root), 70 - 25 * eased
	end)
	playSound(ctx, "LootMythic")
	at(1)
	letters(group, TITLES.Mitico, redPink, 84, 0.34, 0.1, ctx)
	at(2)
	itemName(group, def, rarity, 0.5)
	at(3.8)
	-- La pantalla se rompe
	flash(group, Color3.new(1, 1, 1), 0.5)
	shatter(group, Color3.fromRGB(255, 60, 90))
	shake(ctx, 1.4, 1.4)
	tween(cc, 0.3, { Saturation = 0.4, TintColor = Color3.new(1, 1, 1) })
	return at
end

-- Secreto (8 s): todo lo anterior + arcoíris, varios planos de cámara y desenfoque
levels[5] = function(ctx, group, item, def, rarity)
	local at = timeline()
	letterbox(group, 0.1)
	local cc = addEffect(ctx, "ColorCorrectionEffect", { Saturation = 0.4, Contrast = 0.15 })
	local blur = addEffect(ctx, "BlurEffect", { Size = 0 })
	local bloom = addEffect(ctx, "BloomEffect", { Intensity = 2, Size = 50, Threshold = 0.6 })
	ctx.track(RunService.RenderStepped:Connect(function()
		cc.TintColor = rainbow(os.clock(), 0):Lerp(Color3.new(1, 1, 1), 0.65)
	end))
	rays(group, 12, rainbowFn, 16, ctx)
	particles(ctx, Color3.fromRGB(255, 255, 255), Color3.fromRGB(120, 200, 255), 120, 12)
	aura(ctx, 18, rainbowFn)
	slowMotion(ctx, 0.4)

	-- Cuatro planos de 2 s: contrapicado, órbita, grúa desde arriba y primer plano
	startCamera(ctx, function(t, root)
		local rp = root.Position
		local look = root.CFrame.LookVector
		if t < 2 then
			local pos = rp + look * (11 - t) + Vector3.new(0, -1.8, 0)
			return CFrame.lookAt(pos, rp + Vector3.new(0, 3.5, 0)), 75
		elseif t < 4 then
			local angle = (t - 2) / 2 * math.pi
			local pos = rp + Vector3.new(math.cos(angle) * 9, 2, math.sin(angle) * 9)
			return lookAtHead(pos, root), 65
		elseif t < 6 then
			local k = (t - 4) / 2
			local angle = k * math.pi * 2
			local pos = rp + Vector3.new(math.cos(angle) * 5, 26 - 14 * k, math.sin(angle) * 5)
			return CFrame.lookAt(pos, rp), 70
		else
			local k = math.min((t - 6) / 2, 1)
			local pos = rp + look * (6 - 2 * k) + Vector3.new(0, 1.8, 0)
			return lookAtHead(pos, root), 50 - 20 * k
		end
	end)
	playSound(ctx, "LootSecret")

	tween(blur, 1.5, { Size = 10 })
	at(0.8)
	letters(group, TITLES.Secreto, rainbowFn, 92, 0.34, 0.08, ctx)
	shake(ctx, 0.5, 1)
	at(1.8)
	itemName(group, def, rarity, 0.5, 38)
	at(3.8)
	flash(group, Color3.new(1, 1, 1), 0.5)
	shatter(group, Color3.fromRGB(180, 120, 255))
	tween(blur, 0.2, { Size = 28 })
	tween(bloom, 0.2, { Intensity = 4 })
	shake(ctx, 1.6, 1.6)
	at(4.4)
	tween(blur, 1, { Size = 6 })
	tween(bloom, 1, { Intensity = 2 })
	at(6)
	flash(group, Color3.fromRGB(255, 240, 255), 0.7)
	shake(ctx, 1, 1.2)
	return at
end

-- Rebirth (3.5 s): destello blanco, rayos y partículas doradas, la cámara asciende y se aleja
local REBIRTH_DURATION = 3.5

local function rebirthCinematic(ctx, group, item)
	local at = timeline()
	local dark = newFrame(group, Color3.new(0, 0, 0), 1)
	tween(dark, 0.4, { BackgroundTransparency = 0.5 })
	addEffect(ctx, "ColorCorrectionEffect", { Saturation = 0.2, TintColor = Color3.fromRGB(255, 245, 210) })
	addEffect(ctx, "BloomEffect", { Intensity = 1.5, Size = 30, Threshold = 0.8 })
	flash(group, Color3.new(1, 1, 1), 0.6)
	rays(group, 12, goldColor, 8, ctx)
	particles(ctx, Color3.fromRGB(255, 240, 160), Color3.fromRGB(255, 170, 40), 120, 14)
	startCamera(ctx, function(t, root)
		local k = math.min(t / 3, 1)
		local pos = root.Position + root.CFrame.LookVector * (8 + 6 * k) + Vector3.new(0, 2 + 8 * k, 0)
		return lookAtHead(pos, root), 70 + 10 * k
	end)
	playSound(ctx, "Rebirth")
	shake(ctx, 0.5, 0.8)
	at(0.4)
	bigText(group, ("¡REBIRTH %d!"):format(item.Rebirths), Color3.fromRGB(255, 215, 0), 80, 0.36)
	at(1)
	bigText(group, "Vuelves más fuerte", Color3.new(1, 1, 1), 34, 0.5)
	return at
end

-- ---------------------------------------------------------------------------
-- Cola y reproducción
-- ---------------------------------------------------------------------------

local function play(item)
	local def, rarity, run, duration
	if item.Rebirth then
		run, duration = rebirthCinematic, REBIRTH_DURATION
	else
		def = Config.ItemById[item.ItemId]
		rarity = Config.Rarities[item.Rarity]
		run = levels[rarity.CinematicLevel]
		duration = DURATIONS[rarity.CinematicLevel]
	end
	if not run then
		return
	end

	local ctx = newContext()
	CameraGuard.acquire() -- se libera SIEMPRE más abajo (restaura cámara, sujeto y controles)
	local ok, err = pcall(function()
		local group = Instance.new("CanvasGroup")
		group.Size = UDim2.fromScale(1, 1)
		group.BackgroundTransparency = 1
		group.Parent = screen
		ctx.track(group)
		disableControls(ctx)

		local at = run(ctx, group, item, def, rarity)
		at(duration - FADE_OUT)
		-- Desvanecer antes de limpiar
		tween(group, FADE_OUT, { GroupTransparency = 1 })
		task.wait(FADE_OUT)
	end)
	if not ok then
		warn("[Cinematics] " .. tostring(err))
	end
	-- Limpieza garantizada (también si hubo error): efectos, GUI, conexiones y después la cámara/controles
	pcall(ctx.cleanup)
	CameraGuard.release()
end

local function processQueue()
	if running then
		return
	end
	running = true
	while #queue > 0 do
		local item = table.remove(queue, 1)
		local ok, err = pcall(play, item)
		if not ok then
			warn("[Cinematics] " .. tostring(err))
		end
		task.wait(0.3)
	end
	running = false
end

-- Aviso con el color de rareza (Común y Raro, y resumen en las demás)
local function showToast(item)
	local def = Config.ItemById[item.ItemId]
	local rarity = Config.Rarities[item.Rarity]
	local where = if type(item.SoldFor) == "number" then ("auto-vendido por $%s"):format(NumberFormat.format(item.SoldFor))
		elseif item.Placed then "colocado en tu parcela"
		else "guardado en tu inventario"
	Toast.show(("%s: %s (%s)"):format(rarity.DisplayName, def.Name, where), "Info", rarity.Color)
end

-- Botín sin cinemática (Común y Raro): tarjeta en el centro de la pantalla con la skin girando, nombre y destino.
-- Si llegan varios seguidos, la nueva sustituye a la anterior.
local popupCard
local function showCenterPopup(item)
	local def = Config.ItemById[item.ItemId]
	local rarity = Config.Rarities[item.Rarity]
	if popupCard then
		popupCard:Destroy()
	end
	local card = Instance.new("Frame")
	card.Name = "BotinCentro"
	card.AnchorPoint = Vector2.new(0.5, 0.5)
	card.Position = UDim2.fromScale(0.5, 0.42)
	card.Size = UDim2.fromOffset(300, 250)
	card.BackgroundColor3 = Color3.fromRGB(28, 30, 40)
	card.BackgroundTransparency = 0.1
	card.Parent = screen
	popupCard = card
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 18)
	corner.Parent = card
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 4
	stroke.Color = rarity.UiColor
	stroke.Parent = card
	local scale = Instance.new("UIScale")
	scale.Scale = 0.3
	scale.Parent = card

	local title = Instance.new("TextLabel")
	title.BackgroundTransparency = 1
	title.Position = UDim2.fromOffset(0, 8)
	title.Size = UDim2.new(1, 0, 0, 30)
	title.Font = Enum.Font.FredokaOne
	title.TextSize = 26
	title.TextColor3 = rarity.UiColor
	title.Text = "¡" .. string.upper(rarity.DisplayName) .. "!"
	title.Parent = card
	local titleStroke = Instance.new("UIStroke")
	titleStroke.Thickness = 2.5
	titleStroke.Color = Color3.fromRGB(15, 15, 20)
	titleStroke.Parent = title

	local icon = ItemIcon.new(item.ItemId, UDim2.fromOffset(140, 130))
	icon.AnchorPoint = Vector2.new(0.5, 0)
	icon.Position = UDim2.new(0.5, 0, 0, 40)
	icon.Parent = card

	local name = Instance.new("TextLabel")
	name.BackgroundTransparency = 1
	name.Position = UDim2.fromOffset(10, 172)
	name.Size = UDim2.new(1, -20, 0, 30)
	name.Font = Enum.Font.FredokaOne
	name.TextScaled = true
	name.TextColor3 = Color3.new(1, 1, 1)
	name.Text = def.Name
	name.Parent = card
	local nameStroke = Instance.new("UIStroke")
	nameStroke.Thickness = 2
	nameStroke.Color = Color3.fromRGB(15, 15, 20)
	nameStroke.Parent = name

	local where = Instance.new("TextLabel")
	where.BackgroundTransparency = 1
	where.Position = UDim2.fromOffset(10, 206)
	where.Size = UDim2.new(1, -20, 0, 34)
	where.Font = Enum.Font.GothamBold
	where.TextSize = 15
	where.TextWrapped = true
	where.TextColor3 = Color3.fromRGB(150, 235, 160)
	where.Text = if type(item.SoldFor) == "number" then ("♻️ Auto-vendido por $%s"):format(NumberFormat.format(item.SoldFor))
		elseif item.Placed then ("+$%s/s · colocado en tu parcela"):format(NumberFormat.format(def.Income))
		else ("+$%s/s · 🎒 guardado en tu inventario"):format(NumberFormat.format(def.Income))
	where.Parent = card

	tween(scale, 0.35, { Scale = 1 }, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
	-- La skin gira despacio mientras se ve la tarjeta
	local camera = icon.CurrentCamera
	local spin
	if camera then
		local target = Vector3.new(0, 1.1, 0)
		local start = os.clock()
		spin = RunService.RenderStepped:Connect(function()
			local a = (os.clock() - start) * 1.6
			camera.CFrame = CFrame.lookAt(target + Vector3.new(-math.cos(a) * 4.8, 1.6, math.sin(a) * 4.8), target)
		end)
	end
	Sfx.play("Purchase", 0.5)
	task.delay(2.6, function()
		if popupCard ~= card then
			if spin then
				spin:Disconnect()
			end
			return
		end
		local out = tween(scale, 0.25, { Scale = 0 }, Enum.EasingStyle.Back, Enum.EasingDirection.In)
		out.Completed:Wait()
		if spin then
			spin:Disconnect()
		end
		card:Destroy()
		if popupCard == card then
			popupCard = nil
		end
	end)
	card.Destroying:Connect(function()
		if spin then
			spin:Disconnect()
		end
	end)
end

local function onLoot(item)
	if type(item) ~= "table" or type(item.ItemId) ~= "string" then
		return
	end
	local def = Config.ItemById[item.ItemId]
	local rarity = def and Config.Rarities[def.Rarity]
	if not rarity then
		return
	end
	item.Rarity = def.Rarity -- no confiar en el campo recibido
	if rarity.CinematicLevel >= 2 then
		showToast(item)
		table.insert(queue, item)
		task.spawn(processQueue)
	else
		local ok, err = pcall(showCenterPopup, item)
		if not ok then
			warn("[Cinematics] " .. tostring(err))
			showToast(item)
		end
	end
end

-- Anuncio a todo el servidor (solo Secreto): banner superior
local function onAnnouncement(payload)
	if type(payload) ~= "table" or type(payload.Text) ~= "string" then
		return
	end
	local rarity = Config.Rarities[payload.Rarity]
	if not rarity then
		return
	end
	local label = Instance.new("TextLabel")
	label.AnchorPoint = Vector2.new(0.5, 0)
	label.Position = UDim2.new(0.5, 0, 0, -60)
	label.Size = UDim2.fromOffset(620, 48)
	label.BackgroundColor3 = Color3.fromRGB(15, 15, 20)
	label.BackgroundTransparency = 0.1
	label.TextColor3 = rarity.UiColor
	label.Font = Enum.Font.GothamBlack
	label.TextSize = 20
	label.TextWrapped = true
	label.Text = payload.Text
	label.Parent = announceGui
	Instance.new("UICorner").Parent = label
	local stroke = Instance.new("UIStroke")
	stroke.Color = rarity.UiColor
	stroke.Thickness = 2
	stroke.Parent = label
	if payload.Rarity == "Secreto" then
		local conn = RunService.RenderStepped:Connect(function()
			local c = rainbow(os.clock())
			label.TextColor3 = c
			stroke.Color = c
		end)
		task.delay(6, function()
			conn:Disconnect()
		end)
	end
	tween(label, 0.5, { Position = UDim2.new(0.5, 0, 0, 80) }, Enum.EasingStyle.Back)
	task.delay(5.5, function()
		tween(label, 0.5, { Position = UDim2.new(0.5, 0, 0, -60) })
		task.wait(0.55)
		label:Destroy()
	end)
	Sfx.play("SecretAnnouncement")
end

-- Cinemática corta de rebirth (Remote RebirthCompleted); usa la misma cola que las de botín
local function onRebirth(payload)
	if type(payload) ~= "table" or type(payload.Rebirths) ~= "number" then
		return
	end
	table.insert(queue, { Rebirth = true, Rebirths = payload.Rebirths })
	task.spawn(processQueue)
end

function Cinematics.init()
	local playerGui = player:WaitForChild("PlayerGui")

	screen = Instance.new("ScreenGui")
	screen.Name = "Cinematics"
	screen.ResetOnSpawn = false
	screen.IgnoreGuiInset = true
	screen.DisplayOrder = 100
	screen.Parent = playerGui

	announceGui = Instance.new("ScreenGui")
	announceGui.Name = "Announcements"
	announceGui.ResetOnSpawn = false
	announceGui.DisplayOrder = 101
	announceGui.Parent = playerGui

	-- Restos de una ejecución anterior (por si el script se reinicia)
	for _, child in Lighting:GetChildren() do
		if child.Name == "AT_Cinematic" then
			child:Destroy()
		end
	end

	Remotes.getEvent("LootCinematic").OnClientEvent:Connect(onLoot)
	Remotes.getEvent("ServerAnnouncement").OnClientEvent:Connect(onAnnouncement)
	Remotes.getEvent("RebirthCompleted").OnClientEvent:Connect(onRebirth)
end

return Cinematics
