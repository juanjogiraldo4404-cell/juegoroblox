--!nonstrict
-- HUD creado por código (estilo simulador): píldoras de Monedas/Fuerza con conteo animado, botón ENTRENAR,
-- columna lateral de botones (SideBar), chips de boosts y números flotantes.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage.Shared.Config)
local NumberFormat = require(ReplicatedStorage.Shared.NumberFormat)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Toast = require(script.Parent.Toast)
local ZonePanel = require(script.Parent.ZonePanel)
local InventoryPanel = require(script.Parent.InventoryPanel)
local RebirthPanel = require(script.Parent.RebirthPanel)
local IndexPanel = require(script.Parent.IndexPanel)
local TradePanel = require(script.Parent.TradePanel)
local Confirm = require(script.Parent.Confirm)
local Sfx = require(script.Parent.Parent.Sfx)
local BossController = require(script.Parent.BossController)
local ShopPanel = require(script.Parent.ShopPanel)
local RewardsPanel = require(script.Parent.RewardsPanel)
local PassState = require(script.Parent.Parent.PassState)
local Theme = require(script.Parent.Theme)
local SideBar = require(script.Parent.SideBar)

local HUD = {}

local lastSent = 0
local lastPointer = nil -- última posición de clic/tap (para el número flotante)
local trainButton, buttonScale, gui, autoButton, incomeLabel, speedLabel
local pills = {} -- [clave] = { Label, Scale, Target, Shown }

-- Boosts: segundos restantes recibidos del servidor y momento de recepción (cuenta atrás local)
local BOOST_LABELS = {
	StrengthX2 = { Text = "x2", Icon = "💪", Palette = Theme.Palette.Orange, Order = 1 },
	LuckX2 = { Text = "x2", Icon = "🍀", Palette = Theme.Palette.Green, Order = 2 },
}
local boostRemaining = {} -- [nombre] = { seconds, receivedAt }
local boostFrames = {} -- [nombre] = { Frame, Label }

-- Píldora con icono grande y número grande (se anima al cambiar). Devuelve la entrada de `pills`.
local function makePill(parent: Instance, key: string, icon: string, palette, order: number)
	local frame = Instance.new("Frame")
	frame.Name = key .. "Pill"
	frame.LayoutOrder = order
	frame.Size = UDim2.fromOffset(190, 50)
	frame.BackgroundColor3 = Color3.new(1, 1, 1)
	frame:SetAttribute("Styled", true)
	Theme.corner(frame, UDim.new(0.5, 0))
	Theme.gradient(frame, Color3.fromRGB(60, 62, 92), Color3.fromRGB(26, 28, 48))
	Theme.stroke(frame, 3, Theme.STROKE_DARK, true)
	frame.Parent = parent

	local badge = Instance.new("Frame")
	badge.Size = UDim2.fromOffset(46, 46)
	badge.Position = UDim2.fromOffset(2, 2)
	badge.BackgroundColor3 = Color3.new(1, 1, 1)
	badge:SetAttribute("Styled", true)
	Theme.corner(badge, UDim.new(0.5, 0))
	Theme.gradient(badge, palette[1], palette[2])
	Theme.stroke(badge, 2.5, Theme.STROKE_DARK, true)
	badge.Parent = frame
	local iconLabel = Theme.label(badge, icon, UDim2.fromScale(1, 1), nil, 28)
	iconLabel.TextXAlignment = Enum.TextXAlignment.Center

	local label = Theme.label(frame, "0", UDim2.new(1, -62, 1, 0), UDim2.fromOffset(54, 0), 30, Color3.new(1, 1, 1))
	label.TextXAlignment = Enum.TextXAlignment.Center
	label.TextScaled = true
	local limit = Instance.new("UITextSizeConstraint")
	limit.MaxTextSize = 30
	limit.MinTextSize = 12
	limit.Parent = label
	local scale = Instance.new("UIScale")
	scale.Parent = frame

	local entry = { Label = label, Scale = scale, Target = 0, Shown = 0 }
	pills[key] = entry
	return entry
end

-- Fija el valor objetivo de una píldora (conteo animado + "pop" si cambia)
local function setPill(key: string, value: number, instant: boolean?)
	local entry = pills[key]
	if not entry then
		return
	end
	if value ~= entry.Target and not instant then
		Theme.pop(entry.Scale, 1.12)
	end
	entry.Target = value
	if instant then
		entry.Shown = value
		entry.Label.Text = NumberFormat.format(value)
	end
end

local function stepPills(dt: number)
	for _, entry in pills do
		if entry.Shown ~= entry.Target then
			local diff = entry.Target - entry.Shown
			if math.abs(diff) < 1 or math.abs(diff) < entry.Target * 1e-4 then
				entry.Shown = entry.Target
			else
				entry.Shown += diff * math.min(1, dt * 9)
			end
			entry.Label.Text = NumberFormat.format(math.floor(entry.Shown + 0.5))
		end
	end
end

-- Pide entrenar (el cooldown local solo evita spam; el servidor valida de verdad)
local function requestTrain()
	local now = os.clock()
	if now - lastSent < Config.Training.MinCooldown then
		return
	end
	lastSent = now
	Remotes.getEvent("Train"):FireServer()

	-- Animación de pulsación (el escalado hover/click lo gestiona Theme.interactive sobre el mismo UIScale)
	buttonScale.Scale = 0.88
	TweenService:Create(buttonScale, TweenInfo.new(0.15, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
end

-- Número flotante "+X" que sube y se desvanece
local function spawnFloatingText(text, color)
	local pos
	if lastPointer and os.clock() - lastPointer.time < 0.5 then
		pos = UDim2.fromOffset(lastPointer.position.X, lastPointer.position.Y)
	else
		pos = UDim2.new(0.5, 0, 0.75, -80)
	end
	pos += UDim2.fromOffset(math.random(-30, 30), 0)

	local label = Instance.new("TextLabel")
	label.AnchorPoint = Vector2.new(0.5, 0.5)
	label.Size = UDim2.fromOffset(120, 36)
	label.Position = pos
	label.BackgroundTransparency = 1
	label.Text = text
	label.TextColor3 = color
	label.Font = Theme.FONT
	label.TextSize = 32
	label.ZIndex = 5
	label:SetAttribute("Styled", true)
	local stroke = Theme.stroke(label, 3)
	label.Parent = gui

	local info = TweenInfo.new(0.8, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	TweenService:Create(label, info, {
		Position = pos - UDim2.fromOffset(0, 80),
		TextTransparency = 1,
	}):Play()
	TweenService:Create(stroke, info, { Transparency = 1 }):Play()
	task.delay(0.85, function()
		label:Destroy()
	end)
end

local function onStatsChanged(stats)
	setPill("Strength", stats.Strength)
	setPill("Coins", stats.Coins)
	if stats.Gained then
		spawnFloatingText("+" .. NumberFormat.format(stats.Gained), Color3.fromRGB(255, 225, 90))
		Sfx.play("Train")
	end
end

-- Chip de velocidad (👟): WalkSpeed que fija el servidor según la máquina de velocidad de la parcela
local function onSpeedChanged(payload)
	if speedLabel and type(payload) == "table" and type(payload.WalkSpeed) == "number" then
		speedLabel.Text = tostring(math.floor(payload.WalkSpeed + 0.5))
	end
end

local function formatTime(seconds: number): string
	seconds = math.max(0, math.ceil(seconds))
	return string.format("%02d:%02d", seconds // 60, seconds % 60)
end

local function onBoostsChanged(boosts)
	for name, seconds in pairs(boosts) do
		boostRemaining[name] = { seconds = seconds, receivedAt = os.clock() }
	end
end

local function updateBoostLabels()
	for name, chip in pairs(boostFrames) do
		local info = boostRemaining[name]
		local left = info and (info.seconds - (os.clock() - info.receivedAt)) or 0
		chip.Frame.Visible = left > 0
		if left > 0 then
			chip.Label.Text = formatTime(left)
		end
	end
end

-- Toggle Auto-entrenar: solo visible con el pase (el servidor valida y aplica el mismo rate limit)
local function updateAutoButton()
	autoButton.Visible = PassState.owns("AutoTrain")
	local on = PassState.isAutoTrainOn()
	autoButton.Text = if on then "🔁 AUTO: ON" else "🔁 AUTO: OFF"
	local palette = if on then Theme.Palette.Green else Theme.Palette.Gray
	local gradient = autoButton:FindFirstChildOfClass("UIGradient")
	if gradient then
		gradient.Color = ColorSequence.new(palette[1], palette[2])
	end
end

function HUD.init()
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")

	gui = Instance.new("ScreenGui")
	gui.Name = "HUD"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.Parent = playerGui

	SideBar.init(gui)

	-- Píldoras arriba al centro: Fuerza y Monedas (+ dinero/s debajo). Escala para móvil.
	local top = Instance.new("Frame")
	top.Name = "TopStats"
	top.AnchorPoint = Vector2.new(0.5, 0)
	top.Position = UDim2.new(0.5, 0, 0, 8)
	top.Size = UDim2.fromOffset(400, 86)
	top.BackgroundTransparency = 1
	top:SetAttribute("Styled", true)
	top.Parent = gui
	local topScale = Instance.new("UIScale")
	topScale.Parent = top
	local function fitTop()
		topScale.Scale = if Theme.viewport().X < 700 then 0.8 else 1
	end
	fitTop()
	local camera = workspace.CurrentCamera
	if camera then
		camera:GetPropertyChangedSignal("ViewportSize"):Connect(fitTop)
	end

	local row = Instance.new("Frame")
	row.Size = UDim2.new(1, 0, 0, 50)
	row.BackgroundTransparency = 1
	row:SetAttribute("Styled", true)
	row.Parent = top
	local rowLayout = Instance.new("UIListLayout")
	rowLayout.FillDirection = Enum.FillDirection.Horizontal
	rowLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	rowLayout.Padding = UDim.new(0, 14)
	rowLayout.SortOrder = Enum.SortOrder.LayoutOrder
	rowLayout.Parent = row
	makePill(row, "Strength", "💪", Theme.Palette.Orange, 1)
	makePill(row, "Coins", "💰", Theme.Palette.Gold, 2)
	setPill("Strength", 0, true)
	setPill("Coins", 0, true)

	incomeLabel = Theme.label(top, "💰 0/s", UDim2.new(1, 0, 0, 28), UDim2.fromOffset(0, 56), 22, Color3.fromRGB(130, 255, 150))
	incomeLabel.TextXAlignment = Enum.TextXAlignment.Center

	-- Chips de boosts arriba a la derecha (icono + mm:ss)
	local chips = Instance.new("Frame")
	chips.Name = "BoostChips"
	chips.AnchorPoint = Vector2.new(1, 0)
	chips.Position = UDim2.new(1, -12, 0, 8)
	chips.Size = UDim2.fromOffset(150, 130)
	chips.BackgroundTransparency = 1
	chips:SetAttribute("Styled", true)
	chips.Parent = gui
	local chipLayout = Instance.new("UIListLayout")
	chipLayout.Padding = UDim.new(0, 6)
	chipLayout.HorizontalAlignment = Enum.HorizontalAlignment.Right
	chipLayout.SortOrder = Enum.SortOrder.LayoutOrder
	chipLayout.Parent = chips

	for name, info in pairs(BOOST_LABELS) do
		local chip = Instance.new("Frame")
		chip.Name = "Boost_" .. name
		chip.LayoutOrder = info.Order
		chip.Size = UDim2.fromOffset(140, 38)
		chip.BackgroundColor3 = Color3.new(1, 1, 1)
		chip.Visible = false
		chip:SetAttribute("Styled", true)
		Theme.corner(chip, UDim.new(0.5, 0))
		Theme.gradient(chip, info.Palette[1], info.Palette[2])
		Theme.stroke(chip, 3, Theme.STROKE_DARK, true)
		chip.Parent = chips
		local icon = Theme.label(chip, info.Icon .. info.Text, UDim2.fromOffset(60, 38), UDim2.fromOffset(8, 0), 20)
		icon.TextXAlignment = Enum.TextXAlignment.Left
		local timeLabel = Theme.label(chip, "00:00", UDim2.new(1, -70, 1, 0), UDim2.fromOffset(66, 0), 22)
		timeLabel.TextXAlignment = Enum.TextXAlignment.Right
		boostFrames[name] = { Frame = chip, Label = timeLabel }
	end

	-- Chip pequeño de velocidad 👟 (siempre visible, encima de los chips de boosts)
	local speedChip = Instance.new("Frame")
	speedChip.Name = "SpeedChip"
	speedChip.LayoutOrder = 0
	speedChip.Size = UDim2.fromOffset(100, 30)
	speedChip.BackgroundColor3 = Color3.new(1, 1, 1)
	speedChip:SetAttribute("Styled", true)
	Theme.corner(speedChip, UDim.new(0.5, 0))
	Theme.gradient(speedChip, Theme.Palette.Teal[1], Theme.Palette.Teal[2])
	Theme.stroke(speedChip, 3, Theme.STROKE_DARK, true)
	speedChip.Visible = false -- la máquina de velocidad se eliminó: la velocidad ya no cambia
	speedChip.Parent = chips
	Theme.label(speedChip, "👟", UDim2.fromOffset(34, 30), UDim2.fromOffset(6, 0), 18)
	speedLabel = Theme.label(speedChip, tostring(Config.getWalkSpeed(0)), UDim2.new(1, -44, 1, 0), UDim2.fromOffset(40, 0), 20)

	-- Botón ENTRENAR grande, verde brillante, abajo al centro
	trainButton = Theme.button(gui, "💪 ENTRENAR", Theme.Palette.Green, UDim2.fromOffset(260, 84), nil, 34)
	trainButton.Name = "TrainButton"
	trainButton.AnchorPoint = Vector2.new(0.5, 1)
	trainButton.Position = UDim2.new(0.5, 0, 1, -24)
	trainButton.TextScaled = true
	local trainLimit = Instance.new("UITextSizeConstraint")
	trainLimit.MaxTextSize = 34
	trainLimit.Parent = trainButton
	Theme.shadow(trainButton, 6)
	buttonScale = trainButton:FindFirstChildOfClass("UIScale")
	trainButton.Activated:Connect(requestTrain)

	-- Clic izquierdo / tap CORTO en pantalla = entrenar. Se decide al SOLTAR y solo si fue un toque (poco tiempo y
	-- casi sin movimiento): un arrastre con el dedo (girar la cámara) o el clic derecho nunca entrenan. No se usa
	-- ContextActionService ni Sink, así que la entrada sigue llegando al control de cámara de Roblox.
	local TAP_MAX_TIME, TAP_MAX_MOVE = 0.3, 12
	local presses = {} -- [clave] = { Position, Time } de pulsaciones que empezaron sobre el mundo (no procesadas por la UI)
	local function pressKey(input)
		return if input.UserInputType == Enum.UserInputType.Touch then input else "Mouse1"
	end
	UserInputService.InputBegan:Connect(function(input, processed)
		if processed then
			return
		end
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			presses[pressKey(input)] = { Position = Vector2.new(input.Position.X, input.Position.Y), Time = os.clock() }
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType ~= Enum.UserInputType.MouseButton1 and input.UserInputType ~= Enum.UserInputType.Touch then
			return
		end
		local key = pressKey(input)
		local press = presses[key]
		presses[key] = nil
		if not press or os.clock() - press.Time > TAP_MAX_TIME then
			return
		end
		local released = Vector2.new(input.Position.X, input.Position.Y)
		if (released - press.Position).Magnitude > TAP_MAX_MOVE then
			return
		end
		if BossController.tryClickAttack(released) then
			return -- el toque fue sobre un jefe: ataca, no entrena
		end
		lastPointer = { position = input.Position, time = os.clock() }
		requestTrain()
	end)

	Remotes.getEvent("StatsChanged").OnClientEvent:Connect(onStatsChanged)
	Remotes.getEvent("BoostsChanged").OnClientEvent:Connect(onBoostsChanged)
	Remotes.getEvent("SpeedChanged").OnClientEvent:Connect(onSpeedChanged)
	task.spawn(function()
		while true do
			updateBoostLabels()
			task.wait(0.25)
		end
	end)
	RunService.Heartbeat:Connect(stepPills)

	autoButton = Theme.button(gui, "", Theme.Palette.Gray, UDim2.fromOffset(150, 44), UDim2.new(1, -12, 0, 146), 18)
	autoButton.Name = "AutoTrainButton"
	autoButton.AnchorPoint = Vector2.new(1, 0)
	autoButton.Activated:Connect(function()
		Remotes.getEvent("SetAutoTrain"):FireServer(not PassState.isAutoTrainOn())
	end)
	PassState.Changed:Connect(updateAutoButton)
	updateAutoButton()

	Toast.init(gui)
	Confirm.init(gui)
	ZonePanel.init(gui)
	InventoryPanel.init(gui, function(incomePerSecond)
		incomeLabel.Text = "💰 " .. NumberFormat.format(incomePerSecond) .. "/s"
	end)
	RebirthPanel.init(gui)
	IndexPanel.init(gui)
	TradePanel.init(gui)
	BossController.init(gui)
	ShopPanel.init(gui)
	RewardsPanel.init(gui)

	-- Plot: teletransporte a la parcela (también está dentro del panel Zonas)
	local plotEntry = SideBar.add({ Name = "Plot", Icon = "🏠", Label = "Parcela", Palette = Theme.Palette.Gold, Order = 7 })
	plotEntry.Button.Activated:Connect(function()
		Remotes.getEvent("TeleportToPlot"):FireServer()
	end)

	-- Restilizado de todo lo que no usa el kit directamente (fuente, trazos, esquinas, hover)
	Theme.autoStyle(gui)
end

return HUD
