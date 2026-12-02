--!nonstrict
-- Entrenar en la máquina de tu parcela: si estás quieto a menos de Config.Training.RepRange de TU máquina, el
-- personaje se pone a levantar mancuernas (animación procedural sobre los hombros/codos R15, sin assets) y cada
-- repetición pide al servidor "TrainRep" (que valida distancia y ritmo) y muestra un "¡HUSS!" flotante.
-- Al moverte o alejarte se detiene y se quitan las mancuernas.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Sfx = require(script.Parent.Sfx)

local MachineTraining = {}

local player = Players.LocalPlayer
local T = Config.Training
local HUSS_COLORS = { Color3.fromRGB(255, 170, 40), Color3.fromRGB(255, 90, 90), Color3.fromRGB(255, 230, 70) }

local active = false
local repStart = 0
local repSent = false
local joints = nil -- { { Motor, C0, Kind, Side } }
local dumbbells = {}

local function myMachinePosition(): Vector3?
	local plots = Workspace:FindFirstChild("Plots")
	if not plots then
		return nil
	end
	for _, plot in plots:GetChildren() do
		if plot:GetAttribute("OwnerUserId") == player.UserId then
			return plot:GetAttribute("MaquinaStrength")
		end
	end
	return nil
end

-- Mancuerna (solo en este cliente) soldada a la mano
local function makeDumbbell(hand: BasePart)
	local model = Instance.new("Model")
	model.Name = "Mancuerna"
	local function piece(size: Vector3, offset: CFrame, color: Color3)
		local p = Instance.new("Part")
		p.Shape = Enum.PartType.Cylinder
		p.Size = size
		p.Color = color
		p.Material = Enum.Material.SmoothPlastic
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.Massless = true
		p.CastShadow = false
		p.CFrame = hand.CFrame * offset
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = hand
		weld.Part1 = p
		weld.Parent = p
		p.Parent = model
	end
	local down = CFrame.new(0, -hand.Size.Y / 2 - 0.1, 0)
	piece(Vector3.new(1.6, 0.25, 0.25), down, Color3.fromRGB(230, 235, 245)) -- barra
	piece(Vector3.new(0.3, 0.9, 0.9), down * CFrame.new(-0.75, 0, 0), Color3.fromRGB(255, 120, 50))
	piece(Vector3.new(0.3, 0.9, 0.9), down * CFrame.new(0.75, 0, 0), Color3.fromRGB(255, 120, 50))
	model.Parent = hand.Parent
	table.insert(dumbbells, model)
end

local function collectJoints(character: Model)
	local list = {}
	local function add(partName: string, motorName: string, kind: string, side: number)
		local part = character:FindFirstChild(partName)
		local motor = part and part:FindFirstChild(motorName)
		if motor and motor:IsA("Motor6D") then
			table.insert(list, { Motor = motor, C0 = motor.C0, Kind = kind, Side = side })
		end
	end
	add("RightUpperArm", "RightShoulder", "Shoulder", 1)
	add("LeftUpperArm", "LeftShoulder", "Shoulder", -1)
	add("RightLowerArm", "RightElbow", "Elbow", 1)
	add("LeftLowerArm", "LeftElbow", "Elbow", -1)
	return list
end

local function stop()
	if not active then
		return
	end
	active = false
	if joints then
		for _, j in joints do
			if j.Motor.Parent then
				j.Motor.C0 = j.C0
			end
		end
	end
	joints = nil
	for _, m in dumbbells do
		m:Destroy()
	end
	table.clear(dumbbells)
end

local function start(character: Model)
	active = true
	repStart = os.clock()
	repSent = false
	joints = collectJoints(character)
	for _, name in { "RightHand", "LeftHand", "Right Arm", "Left Arm" } do
		local hand = character:FindFirstChild(name)
		if hand and hand:IsA("BasePart") then
			makeDumbbell(hand)
		end
	end
end

-- "¡HUSS!" que sube y se desvanece sobre la cabeza
local function huss(character: Model)
	local head = character:FindFirstChild("Head")
	if not head then
		return
	end
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(160, 60)
	gui.StudsOffset = Vector3.new(math.random(-15, 15) / 10, 3, 0)
	gui.AlwaysOnTop = true
	gui.LightInfluence = 0
	gui.Adornee = head
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.FredokaOne
	label.TextScaled = true
	label.Text = "¡HUSS!"
	label.TextColor3 = HUSS_COLORS[math.random(1, #HUSS_COLORS)]
	label.Rotation = math.random(-12, 12)
	label.Parent = gui
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 3
	stroke.Color = Color3.fromRGB(40, 20, 10)
	stroke.Parent = label
	local scale = Instance.new("UIScale")
	scale.Scale = 0.4
	scale.Parent = label
	gui.Parent = player:WaitForChild("PlayerGui")
	TweenService:Create(scale, TweenInfo.new(0.18, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1.15 }):Play()
	TweenService:Create(gui, TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { StudsOffset = gui.StudsOffset + Vector3.new(0, 3, 0) }):Play()
	local fade = TweenService:Create(label, TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.In, 0, false, 0.4), { TextTransparency = 1 })
	TweenService:Create(stroke, TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.In, 0, false, 0.4), { Transparency = 1 }):Play()
	fade:Play()
	fade.Completed:Once(function()
		gui:Destroy()
	end)
end

local function step()
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local machine = myMachinePosition()
	local canTrain = humanoid
		and root
		and humanoid.Health > 0
		and machine
		and (root.Position - machine).Magnitude <= T.RepRange
		and humanoid.MoveDirection.Magnitude < 0.1
		and humanoid.FloorMaterial ~= Enum.Material.Air

	if not canTrain then
		stop()
		return
	end
	if not active then
		start(character)
	end

	-- Fase de la repetición: 0 -> 1 (arriba en 0.5) -> 0
	local t = (os.clock() - repStart) / T.RepSeconds
	if t >= 1 then
		repStart = os.clock()
		repSent = false
		t = 0
	end
	local lift = math.sin(t * math.pi) -- 0 abajo, 1 arriba
	if not repSent and t >= 0.5 then
		repSent = true
		Remotes.getEvent("TrainRep"):FireServer()
		huss(character)
		Sfx.play("Train", 0.5)
	end
	for _, j in joints do
		if j.Motor.Parent then
			if j.Kind == "Shoulder" then
				-- Brazos de "abajo-delante" a "arriba" (press de hombros con mancuernas)
				j.Motor.C0 = j.C0 * CFrame.Angles(0.6 + lift * 2.2, 0, j.Side * -0.15)
			else
				j.Motor.C0 = j.C0 * CFrame.Angles(1.4 - lift * 1.2, 0, 0)
			end
		end
	end
end

function MachineTraining.init()
	RunService.RenderStepped:Connect(step)
	player.CharacterRemoving:Connect(function()
		active = false
		joints = nil
		table.clear(dumbbells)
	end)
end

return MachineTraining
