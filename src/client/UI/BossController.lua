--!nonstrict
-- Botón ATACAR: aparece al estar cerca de un jefe vivo. Mantén pulsado (o la tecla F) para atacar
-- repetidamente; el servidor valida distancia y cooldown de verdad.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)

local BossController = {}

local button
local targetZoneId = nil -- jefe al alcance
local holding = false

local function findTarget(): (string?, string?)
	local character = Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local folder = Workspace:FindFirstChild("Bosses")
	if not root or not folder then
		return nil, nil
	end
	local bestId, bestName, bestDist = nil, nil, Config.BossCombat.AttackRange
	for _, model in folder:GetChildren() do
		local body = model.PrimaryPart
		if body and model:GetAttribute("Alive") then
			local dist = (root.Position - body.Position).Magnitude
			if dist <= bestDist then
				local id = model:GetAttribute("BossId")
				bestId, bestName, bestDist = id, Config.BossByZoneId[id].Name, dist
			end
		end
	end
	return bestId, bestName
end

function BossController.init(gui: ScreenGui)
	button = Instance.new("TextButton")
	button.Name = "AttackButton"
	button.AnchorPoint = Vector2.new(1, 1)
	button.Position = UDim2.new(1, -20, 1, -40)
	button.Size = UDim2.fromOffset(200, 80)
	button.BackgroundColor3 = Color3.fromRGB(200, 60, 20)
	button.TextColor3 = Color3.new(1, 1, 1)
	button.Font = Enum.Font.GothamBlack
	button.TextSize = 24
	button.TextWrapped = true
	button.AutoButtonColor = true
	button.Visible = false
	button.Parent = gui
	Instance.new("UICorner").Parent = button

	button.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			holding = true
		end
	end)
	button.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			holding = false
		end
	end)
	UserInputService.InputBegan:Connect(function(input, processed)
		if not processed and input.KeyCode == Enum.KeyCode.F then
			holding = true
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if input.KeyCode == Enum.KeyCode.F then
			holding = false
		end
	end)

	-- Detección de jefe cercano
	task.spawn(function()
		while true do
			local id, name = findTarget()
			targetZoneId = id
			button.Visible = id ~= nil
			if name then
				button.Text = "ATACAR\n" .. name .. " [F]"
			else
				holding = false
			end
			task.wait(0.2)
		end
	end)

	-- Ataque repetido mientras se mantiene
	task.spawn(function()
		local attack = Remotes.getEvent("AttackBoss")
		while true do
			if holding and targetZoneId then
				attack:FireServer(targetZoneId)
			end
			task.wait(Config.BossCombat.AttackCooldown)
		end
	end)
end

return BossController
