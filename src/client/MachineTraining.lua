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
local UserInputService = game:GetService("UserInputService")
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

local REENTER_COOLDOWN = 1.5 -- segundos tras levantarte antes de poder tumbarte otra vez
local active = false
local cooldownUntil = 0
local exitButton: TextButton? = nil
local controls = nil -- ControlModule del PlayerModule (lee WASD / joystick aunque el personaje esté anclado)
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

-- Articulaciones de los brazos. Sirve para R15 (RightShoulder/RightElbow), R6 ("Right Shoulder" en el Torso) y para
-- personajes con las articulaciones nuevas de Roblox (AnimationConstraint en vez de Motor6D: se gira su Attachment0).
local function collectJoints(character: Model)
	local list = {}
	local function add(partName: string, jointName: string, kind: string)
		local part = character:FindFirstChild(partName)
		local joint = part and part:FindFirstChild(jointName)
		if not joint then
			return
		end
		if joint:IsA("Motor6D") then
			table.insert(list, { Target = joint, Prop = "C0", Base = joint.C0, Kind = kind })
		elseif joint:IsA("AnimationConstraint") and joint.Attachment0 then
			table.insert(list, { Target = joint.Attachment0, Prop = "CFrame", Base = joint.Attachment0.CFrame, Kind = kind })
		end
	end
	add("RightUpperArm", "RightShoulder", "Shoulder")
	add("LeftUpperArm", "LeftShoulder", "Shoulder")
	add("RightLowerArm", "RightElbow", "Elbow")
	add("LeftLowerArm", "LeftElbow", "Elbow")
	add("Torso", "Right Shoulder", "R6Right")
	add("Torso", "Left Shoulder", "R6Left")
	if #list == 0 then
		warn("[MachineTraining] No se encontraron las articulaciones de los brazos del personaje")
	end
	return list
end

-- Para las animaciones (reposo, caminar...) mientras estás en el banco para que no tapen el press
local function freezeAnimations(character: Model, humanoid: Humanoid)
	local animate = character:FindFirstChild("Animate")
	if animate and animate:IsA("LocalScript") then
		animate.Enabled = false
	end
	local animator = humanoid:FindFirstChildOfClass("Animator")
	if animator then
		for _, track in animator:GetPlayingAnimationTracks() do
			track:Stop(0.1)
		end
	end
	return animate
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
		if j.Target.Parent then
			pcall(function()
				j.Target[j.Prop] = j.Base
			end)
		end
	end
	if s.Animate and s.Animate.Parent then
		s.Animate.Enabled = true
	end
	if exitButton then
		exitButton.Visible = false
	end
	cooldownUntil = os.clock() + REENTER_COOLDOWN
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
	session = {
		Root = root, Humanoid = humanoid, Origin = origin, Joints = collectJoints(character), Bar = collectBar(plot),
		Animate = freezeAnimations(character, humanoid),
	}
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
	-- Con el personaje anclado MoveDirection/Jump pueden quedarse a 0: se lee también la entrada del ControlModule
	local moveVector = Vector3.zero
	if controls then
		local ok, v = pcall(controls.GetMoveVector, controls)
		if ok and typeof(v) == "Vector3" then
			moveVector = v
		end
	end
	local wantsToMove = humanoid.MoveDirection.Magnitude > 0.1 or humanoid.Jump or moveVector.Magnitude > 0.1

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
		if os.clock() - stillSince < STILL_TIME or os.clock() < cooldownUntil then
			return
		end
		start(character, humanoid, root, plot, origin)
		if exitButton then
			exitButton.Visible = true
		end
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
	-- Brazos: hacia delante (= hacia arriba estando tumbado). Arriba = estirados; en el pecho = codos doblados.
	local lift = 0.95 + up * 0.62 -- giro del hombro (rad)
	for _, j in session.Joints do
		if j.Target.Parent then
			local rot
			if j.Kind == "Shoulder" then
				rot = CFrame.Angles(lift, 0, 0)
			elseif j.Kind == "Elbow" then
				rot = CFrame.Angles((1 - up) * 1.6, 0, 0)
			elseif j.Kind == "R6Right" then
				rot = CFrame.Angles(0, 0, lift)
			else -- R6Left
				rot = CFrame.Angles(0, 0, -lift)
			end
			j.Target[j.Prop] = j.Base * rot
		end
	end
	-- Por si el Animator vuelve a arrancar alguna animación
	local animator = session.Humanoid:FindFirstChildOfClass("Animator")
	if animator then
		for _, track in animator:GetPlayingAnimationTracks() do
			track:Stop(0.1)
		end
	end
end

local function createExitButton()
	local gui = Instance.new("ScreenGui")
	gui.Name = "PressBanca"
	gui.ResetOnSpawn = false
	gui.Parent = player:WaitForChild("PlayerGui")
	local button = Instance.new("TextButton")
	button.AnchorPoint = Vector2.new(0.5, 1)
	button.Position = UDim2.new(0.5, 0, 1, -110)
	button.Size = UDim2.fromOffset(200, 54)
	button.BackgroundColor3 = Color3.fromRGB(255, 90, 80)
	button.Font = Enum.Font.FredokaOne
	button.TextSize = 26
	button.TextColor3 = Color3.new(1, 1, 1)
	button.Text = "⬆ Levantarse"
	button.Visible = false
	button.Parent = gui
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 14)
	corner.Parent = button
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 3
	stroke.Color = Color3.fromRGB(90, 20, 20)
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = button
	button.Activated:Connect(function()
		stop(true)
	end)
	exitButton = button
end

function MachineTraining.init()
	task.spawn(function()
		local ok, module = pcall(function()
			return require(player:WaitForChild("PlayerScripts"):WaitForChild("PlayerModule", 10))
		end)
		if ok and module and module.GetControls then
			controls = module:GetControls()
		end
	end)
	pcall(createExitButton)
	-- Saltar (espacio o botón de salto del móvil) o WASD/flechas te levantan
	UserInputService.JumpRequest:Connect(function()
		if active then
			stop(true)
		end
	end)
	UserInputService.InputBegan:Connect(function(input, processed)
		if not active or processed then
			return
		end
		local k = input.KeyCode
		if k == Enum.KeyCode.W or k == Enum.KeyCode.A or k == Enum.KeyCode.S or k == Enum.KeyCode.D or k == Enum.KeyCode.Space
			or k == Enum.KeyCode.Up or k == Enum.KeyCode.Down or k == Enum.KeyCode.Left or k == Enum.KeyCode.Right then
			stop(true)
		end
	end)
	RunService.RenderStepped:Connect(step)
	player.CharacterRemoving:Connect(function()
		stop(false)
	end)
end

return MachineTraining
