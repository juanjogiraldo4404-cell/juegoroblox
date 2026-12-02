--!nonstrict
-- Press de banca en la máquina de tu parcela. Si te quedas quieto junto al banco (ENTER_RADIUS), el personaje se tumba
-- boca arriba en él (raíz anclada en este cliente, PlatformStand) y hace press: la barra (piezas "Barra"/"Disco"/"Tope"
-- del modelo, movidas solo en este cliente) baja al pecho y sube con los brazos (hombros/codos R15 por código, sin
-- assets). En cada empuje pide "TrainRep" al servidor (valida distancia y ritmo) y muestra un "¡HUSS!".
-- Moverte o saltar te levanta del banco. Medidas del banco en Config.Bench.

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
local T, B = Config.Training, Config.Bench
local ENTER_RADIUS = 4.5 -- distancia al centro del banco para tumbarse
local STILL_TIME = 0.5 -- segundos quieto junto al banco antes de tumbarse
local HUSS_COLORS = { Color3.fromRGB(255, 170, 40), Color3.fromRGB(255, 90, 90), Color3.fromRGB(255, 230, 70) }

local active = false
local stillSince = nil
local repStart = 0
local repSent = false
local session = nil -- { Root, Humanoid, Origin, Joints, Bar = { { Part, CFrame } } }

local function myPlot(): Instance?
	local plots = Workspace:FindFirstChild("Plots")
	if not plots then
		return nil
	end
	for _, plot in plots:GetChildren() do
		if plot:GetAttribute("OwnerUserId") == player.UserId then
			return plot
		end
	end
	return nil
end

local function collectJoints(character: Model)
	local list = {}
	local function add(partName: string, motorName: string, kind: string)
		local part = character:FindFirstChild(partName)
		local motor = part and part:FindFirstChild(motorName)
		if motor and motor:IsA("Motor6D") then
			table.insert(list, { Motor = motor, C0 = motor.C0, Kind = kind })
		end
	end
	add("RightUpperArm", "RightShoulder", "Shoulder")
	add("LeftUpperArm", "LeftShoulder", "Shoulder")
	add("RightLowerArm", "RightElbow", "Elbow")
	add("LeftLowerArm", "LeftElbow", "Elbow")
	return list
end

local function collectBar(plot: Instance)
	local list = {}
	local folder = plot:FindFirstChild("Maquina")
	if folder then
		for _, part in folder:GetChildren() do
			if part:IsA("BasePart") and (part.Name == "Barra" or part.Name == "Disco" or part.Name == "Tope") then
				table.insert(list, { Part = part, CFrame = part.CFrame })
			end
		end
	end
	return list
end

-- "¡HUSS!" que sube y se desvanece sobre la cabeza
local function huss(character: Model)
	local head = character:FindFirstChild("Head")
	if not head then
		return
	end
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(170, 64)
	gui.StudsOffsetWorldSpace = Vector3.new(math.random(-15, 15) / 10, 3, 0)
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
	TweenService:Create(gui, TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { StudsOffsetWorldSpace = gui.StudsOffsetWorldSpace + Vector3.new(0, 3, 0) }):Play()
	TweenService:Create(stroke, TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.In, 0, false, 0.4), { Transparency = 1 }):Play()
	local fade = TweenService:Create(label, TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.In, 0, false, 0.4), { TextTransparency = 1 })
	fade:Play()
	fade.Completed:Once(function()
		gui:Destroy()
	end)
end

-- Restaura barra y brazos; si `standUp`, desancla y deja al personaje de pie junto al banco
local function stop(standUp: boolean)
	if not active then
		return
	end
	active = false
	stillSince = nil
	local s = session
	session = nil
	if not s then
		return
	end
	for _, entry in s.Bar do
		if entry.Part.Parent then
			entry.Part.CFrame = entry.CFrame
		end
	end
	for _, j in s.Joints do
		if j.Motor.Parent then
			j.Motor.C0 = j.C0
		end
	end
	if standUp and s.Root.Parent then
		s.Root.Anchored = false
		s.Humanoid.PlatformStand = false
		-- De pie al lado del banco, mirando hacia él
		local pos = (s.Origin * CFrame.new(ENTER_RADIUS + 1.5, B.PadTop + 3, B.RootZ)).Position
		s.Root.CFrame = CFrame.lookAt(pos, Vector3.new(s.Origin.Position.X, pos.Y, s.Origin.Position.Z))
		s.Humanoid:ChangeState(Enum.HumanoidStateType.GettingUp)
	end
end

local function start(character: Model, humanoid: Humanoid, root: BasePart, plot: Instance, origin: CFrame)
	active = true
	repStart = os.clock()
	repSent = false
	session = { Root = root, Humanoid = humanoid, Origin = origin, Joints = collectJoints(character), Bar = collectBar(plot) }
	-- Tumbado boca arriba: la cabeza hacia -Z local del banco, el pecho mirando al cielo
	local headDir = origin:VectorToWorldSpace(Vector3.new(0, 0, -1))
	local pos = (origin * CFrame.new(0, B.PadTop + root.Size.Z / 2 + 0.05, B.RootZ)).Position
	humanoid.PlatformStand = true
	root.Anchored = true
	root.CFrame = CFrame.lookAt(pos, pos + Vector3.yAxis, headDir)
end

local function step()
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not humanoid or not root or humanoid.Health <= 0 then
		stop(false)
		return
	end
	local wantsToMove = humanoid.MoveDirection.Magnitude > 0.1 or humanoid.Jump

	if active then
		if wantsToMove or not session or not session.Root.Parent then
			stop(true)
			return
		end
	else
		local plot = myPlot()
		local origin = plot and plot:GetAttribute("MaquinaStrengthCF")
		if typeof(origin) ~= "CFrame" then
			stillSince = nil
			return
		end
		local benchCenter = (origin * CFrame.new(0, 0, B.RootZ)).Position
		local flat = root.Position - benchCenter
		local near = Vector3.new(flat.X, 0, flat.Z).Magnitude <= ENTER_RADIUS and math.abs(flat.Y) < 8
		if not near or wantsToMove or humanoid.FloorMaterial == Enum.Material.Air then
			stillSince = nil
			return
		end
		stillSince = stillSince or os.clock()
		if os.clock() - stillSince < STILL_TIME then
			return
		end
		start(character, humanoid, root, plot, origin)
	end

	-- Ciclo de una repetición: arriba (t = 0) -> barra al pecho (t = 0.5) -> empuje arriba (t = 1)
	local t = (os.clock() - repStart) / T.RepSeconds
	if t >= 1 then
		repStart = os.clock()
		repSent = false
		t = 0
	end
	local up = (math.cos(t * 2 * math.pi) + 1) / 2 -- 1 arriba, 0 en el pecho
	if not repSent and t >= 0.75 then -- a mitad del empuje
		repSent = true
		Remotes.getEvent("TrainRep"):FireServer()
		huss(character)
		Sfx.play("Train", 0.7)
	end
	local drop = (1 - up) * (B.BarRackY - B.BarLowY)
	for _, entry in session.Bar do
		if entry.Part.Parent then
			entry.Part.CFrame = entry.CFrame - Vector3.new(0, drop, 0)
		end
	end
	for _, j in session.Joints do
		if j.Motor.Parent then
			if j.Kind == "Shoulder" then
				-- Brazos hacia delante (= hacia arriba estando tumbado); en el pecho, codos abiertos
				j.Motor.C0 = j.C0 * CFrame.Angles(1.0 + up * 0.57, 0, 0)
			else
				j.Motor.C0 = j.C0 * CFrame.Angles((1 - up) * 1.5, 0, 0)
			end
		end
	end
end

function MachineTraining.init()
	RunService.RenderStepped:Connect(step)
	player.CharacterRemoving:Connect(function()
		stop(false)
	end)
end

return MachineTraining
