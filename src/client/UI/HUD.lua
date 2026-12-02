--!nonstrict
-- HUD creado por código: Fuerza, Monedas, dinero/s, botón ENTRENAR y números flotantes.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage.Shared.Config)
local NumberFormat = require(ReplicatedStorage.Shared.NumberFormat)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Toast = require(script.Parent.Toast)
local ZonePanel = require(script.Parent.ZonePanel)
local InventoryPanel = require(script.Parent.InventoryPanel)
local RebirthPanel = require(script.Parent.RebirthPanel)
local TradePanel = require(script.Parent.TradePanel)
local Confirm = require(script.Parent.Confirm)
local Sfx = require(script.Parent.Parent.Sfx)
local BossController = require(script.Parent.BossController)
local ShopPanel = require(script.Parent.ShopPanel)
local RewardsPanel = require(script.Parent.RewardsPanel)
local PassState = require(script.Parent.Parent.PassState)

local HUD = {}

local lastSent = 0
local lastPointer = nil -- última posición de clic/tap (para el número flotante)
local strengthLabel, coinsLabel, incomeLabel, trainButton, buttonScale, gui, autoButton

-- Boosts: segundos restantes recibidos del servidor y momento de recepción (cuenta atrás local)
local BOOST_LABELS = {
	StrengthX2 = { Text = "x2 Fuerza", Color = Color3.fromRGB(255, 120, 90), Order = 1 },
	LuckX2 = { Text = "x2 Suerte", Color = Color3.fromRGB(90, 220, 120), Order = 2 },
}
local boostRemaining = {} -- [nombre] = { seconds, receivedAt }
local boostFrames = {} -- [nombre] = TextLabel

local function makeLabel(name, text, position, color)
	local label = Instance.new("TextLabel")
	label.Name = name
	label.Size = UDim2.fromOffset(260, 44)
	label.Position = position
	label.BackgroundColor3 = Color3.fromRGB(25, 25, 30)
	label.BackgroundTransparency = 0.25
	label.TextColor3 = color
	label.Font = Enum.Font.GothamBold
	label.TextSize = 24
	label.Text = text
	label.Parent = gui
	Instance.new("UICorner").Parent = label
	return label
end

-- Pide entrenar (el cooldown local solo evita spam; el servidor valida de verdad)
local function requestTrain()
	local now = os.clock()
	if now - lastSent < Config.Training.MinCooldown then
		return
	end
	lastSent = now
	Remotes.getEvent("Train"):FireServer()

	-- Animación de pulsación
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
	label.TextStrokeTransparency = 0.3
	label.Font = Enum.Font.GothamBlack
	label.TextSize = 28
	label.Parent = gui

	local info = TweenInfo.new(0.8, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	TweenService:Create(label, info, {
		Position = pos - UDim2.fromOffset(0, 80),
		TextTransparency = 1,
		TextStrokeTransparency = 1,
	}):Play()
	task.delay(0.85, function()
		label:Destroy()
	end)
end

local function onStatsChanged(stats)
	strengthLabel.Text = "Fuerza: " .. NumberFormat.format(stats.Strength)
	coinsLabel.Text = "Monedas: " .. NumberFormat.format(stats.Coins)
	if stats.Gained then
		spawnFloatingText("+" .. NumberFormat.format(stats.Gained), Color3.fromRGB(255, 220, 80))
		Sfx.play("Train")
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
	for name, label in pairs(boostFrames) do
		local info = boostRemaining[name]
		local left = info and (info.seconds - (os.clock() - info.receivedAt)) or 0
		label.Visible = left > 0
		if left > 0 then
			label.Text = BOOST_LABELS[name].Text .. "  " .. formatTime(left)
		end
	end
end

-- Toggle Auto-entrenar: solo visible con el pase (el servidor valida y aplica el mismo rate limit)
local function updateAutoButton()
	autoButton.Visible = PassState.owns("AutoTrain")
	local on = PassState.isAutoTrainOn()
	autoButton.Text = if on then "Auto-entrenar: ON" else "Auto-entrenar: OFF"
	autoButton.BackgroundColor3 = if on then Color3.fromRGB(50, 160, 80) else Color3.fromRGB(80, 80, 90)
end

function HUD.init()
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")

	gui = Instance.new("ScreenGui")
	gui.Name = "HUD"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.Parent = playerGui

	strengthLabel = makeLabel("Strength", "Fuerza: 0", UDim2.fromOffset(16, 16), Color3.fromRGB(255, 120, 90))
	coinsLabel = makeLabel("Coins", "Monedas: 0", UDim2.fromOffset(16, 68), Color3.fromRGB(255, 215, 0))
	incomeLabel = makeLabel("Income", "0 monedas/s", UDim2.fromOffset(16, 120), Color3.fromRGB(120, 230, 140))
	incomeLabel.Size = UDim2.fromOffset(260, 34)
	incomeLabel.TextSize = 20

	for name, info in pairs(BOOST_LABELS) do
		local label = makeLabel("Boost_" .. name, "", UDim2.fromOffset(16, 162 + (info.Order - 1) * 40), info.Color)
		label.Size = UDim2.fromOffset(260, 34)
		label.TextSize = 20
		label.Visible = false
		boostFrames[name] = label
	end

	trainButton = Instance.new("TextButton")
	trainButton.Name = "TrainButton"
	trainButton.AnchorPoint = Vector2.new(0.5, 1)
	trainButton.Size = UDim2.fromOffset(240, 90)
	trainButton.Position = UDim2.new(0.5, 0, 1, -40)
	trainButton.BackgroundColor3 = Color3.fromRGB(220, 50, 50)
	trainButton.Text = "ENTRENAR"
	trainButton.TextColor3 = Color3.new(1, 1, 1)
	trainButton.Font = Enum.Font.GothamBlack
	trainButton.TextSize = 36
	trainButton.AutoButtonColor = false
	trainButton.Parent = gui
	Instance.new("UICorner").Parent = trainButton
	buttonScale = Instance.new("UIScale")
	buttonScale.Parent = trainButton

	trainButton.Activated:Connect(requestTrain)

	-- Clic/tap en pantalla (ignora lo que ya procesó la UI, como el botón)
	UserInputService.InputBegan:Connect(function(input, processed)
		if processed then
			return
		end
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			lastPointer = { position = input.Position, time = os.clock() }
			requestTrain()
		end
	end)

	Remotes.getEvent("StatsChanged").OnClientEvent:Connect(onStatsChanged)
	Remotes.getEvent("BoostsChanged").OnClientEvent:Connect(onBoostsChanged)
	task.spawn(function()
		while true do
			updateBoostLabels()
			task.wait(0.25)
		end
	end)

	autoButton = Instance.new("TextButton")
	autoButton.Name = "AutoTrainButton"
	autoButton.AnchorPoint = Vector2.new(1, 0)
	autoButton.Position = UDim2.new(1, -16, 0, 120)
	autoButton.Size = UDim2.fromOffset(150, 44)
	autoButton.TextColor3 = Color3.new(1, 1, 1)
	autoButton.Font = Enum.Font.GothamBold
	autoButton.TextSize = 15
	autoButton.Parent = gui
	Instance.new("UICorner").Parent = autoButton
	autoButton.Activated:Connect(function()
		Remotes.getEvent("SetAutoTrain"):FireServer(not PassState.isAutoTrainOn())
	end)
	PassState.Changed:Connect(updateAutoButton)
	updateAutoButton()

	Toast.init(gui)
	Confirm.init(gui)
	ZonePanel.init(gui)
	InventoryPanel.init(gui, function(incomePerSecond)
		incomeLabel.Text = NumberFormat.format(incomePerSecond) .. " monedas/s"
	end)
	RebirthPanel.init(gui)
	TradePanel.init(gui)
	BossController.init(gui)
	ShopPanel.init(gui)
	RewardsPanel.init(gui)
end

return HUD
