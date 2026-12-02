--!nonstrict
-- Botón ATACAR + tecla F + clic/tap sobre el jefe. Los tres llaman a attack(), que respeta el cooldown local y
-- dispara el Remote AttackBoss; el servidor vuelve a validar todo (distancia al borde de la Hitbox, cooldown, vida).
--
-- Importante: el ataque se dispara EN el evento de pulsación (no se "muestrea" un flag con un bucle): antes un
-- clic corto (~100 ms) se perdía casi siempre porque el bucle solo miraba el flag cada 0.8 s. Mantener pulsado
-- (botón o F) repite el ataque cada AttackCooldown.

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local BossRange = require(ReplicatedStorage.Shared.BossRange)
local NumberFormat = require(ReplicatedStorage.Shared.NumberFormat)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Theme = require(script.Parent.Theme)
local Toast = require(script.Parent.Toast)

local BossController = {}

local combat = Config.BossCombat
local button, shadow
local target = nil -- { ZoneId, Name, Model, Distance, InRange } del jefe más cercano
local holding = false
local lastAttack = 0
local lastFarToast = 0
local attackRemote

-- Jefe vivo más cercano (distancia al borde de su Hitbox) dentro de ShowRange
local function findTarget()
	local character = Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local folder = Workspace:FindFirstChild("Bosses")
	if not root or not folder then
		return nil
	end
	local best
	for _, model in folder:GetChildren() do
		local hitbox = model:FindFirstChild("Hitbox")
		local id = model:GetAttribute("BossId")
		if hitbox and id and model:GetAttribute("Alive") and Config.BossByZoneId[id] then
			local dist = BossRange.distance(root.Position, hitbox)
			if dist <= combat.ShowRange and (not best or dist < best.Distance) then
				best = {
					ZoneId = id, Name = Config.BossByZoneId[id].Name, Model = model, Distance = dist,
					InRange = dist <= combat.AttackRange,
				}
			end
		end
	end
	return best
end

local function setPalette(palette)
	local gradient = button:FindFirstChildOfClass("UIGradient")
	if gradient then
		gradient.Color = ColorSequence.new(palette[1], palette[2])
	end
end

-- Un ataque (botón, F o clic en el jefe). Devuelve true si se envió.
local function attack(): boolean
	local current = findTarget()
	if not current then
		return false
	end
	if not current.InRange then
		local now = os.clock()
		if now - lastFarToast > 1.5 then
			lastFarToast = now
			Toast.show(("Estás demasiado lejos de %s: acércate"):format(current.Name), "Error")
		end
		return false
	end
	local now = os.clock()
	if now - lastAttack < combat.AttackCooldown then
		return false
	end
	lastAttack = now
	attackRemote:FireServer(current.ZoneId)
	-- Pequeño "golpe" en el botón
	local scale = button:FindFirstChildOfClass("UIScale")
	if scale then
		scale.Scale = 0.88
		TweenService:Create(scale, TweenInfo.new(0.15, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	end
	return true
end

-- ATACAR va a la derecha de ENTRENAR (centro-abajo); en pantallas estrechas se apila encima para no
-- tapar los controles táctiles de Roblox (esquina inferior derecha).
local function layout()
	if not button then
		return
	end
	local narrow = Theme.viewport().X < 900
	button.AnchorPoint = Vector2.new(0.5, 1)
	if narrow then
		button.Position = UDim2.new(0.5, 0, 1, -24 - 84 - 14)
	else
		button.AnchorPoint = Vector2.new(0, 1)
		button.Position = UDim2.new(0.5, 150, 1, -24)
	end
	if shadow then
		shadow.AnchorPoint = button.AnchorPoint
		shadow.Position = button.Position + UDim2.fromOffset(0, 5)
	end
end

-- Número flotante de daño en el mundo y destello blanco del jefe (solo para el atacante)
local function showHit(payload)
	if type(payload) ~= "table" or type(payload.Damage) ~= "number" or typeof(payload.Position) ~= "Vector3" then
		return
	end
	local anchor = Instance.new("Part")
	anchor.Name = "AT_DamageNumber"
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.Transparency = 1
	anchor.Size = Vector3.one
	anchor.Position = payload.Position + Vector3.new(math.random(-20, 20) / 10, 0, math.random(-20, 20) / 10)
	anchor.Parent = Workspace

	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(160, 50)
	gui.StudsOffset = Vector3.new(0, 1, 0)
	gui.AlwaysOnTop = true
	gui.Parent = anchor
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Theme.FONT
	label.TextScaled = true
	label.Text = (if payload.Crit then "¡CRÍTICO! -" else "-") .. NumberFormat.format(payload.Damage)
	label.TextColor3 = if payload.Killed or payload.Crit then Color3.fromRGB(255, 225, 90) else Color3.fromRGB(255, 120, 100)
	if payload.Crit then
		gui.Size = UDim2.fromOffset(240, 70)
	end
	label.Parent = gui
	local stroke = Theme.stroke(label, 3)
	local info = TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	TweenService:Create(gui, info, { StudsOffset = Vector3.new(0, 6, 0) }):Play()
	TweenService:Create(label, info, { TextTransparency = 1 }):Play()
	TweenService:Create(stroke, info, { Transparency = 1 }):Play()
	Debris:AddItem(anchor, 1)

	local folder = Workspace:FindFirstChild("Bosses")
	local model = folder and folder:FindFirstChild("Boss_" .. tostring(payload.ZoneId))
	if model then
		local highlight = Instance.new("Highlight")
		highlight.Adornee = model
		highlight.FillColor = Color3.new(1, 1, 1)
		highlight.FillTransparency = 0.35
		highlight.OutlineTransparency = 1
		highlight.Parent = model
		Debris:AddItem(highlight, 0.12)
	end
end

-- Clic/tap sobre el jefe: lo llama el HUD al detectar un toque corto. Devuelve true si el toque fue sobre un jefe
-- (así el HUD no lo cuenta además como entrenamiento).
function BossController.tryClickAttack(position: Vector2): boolean
	local camera = Workspace.CurrentCamera
	local folder = Workspace:FindFirstChild("Bosses")
	if not camera or not folder then
		return false
	end
	local ray = camera:ScreenPointToRay(position.X, position.Y) -- InputObject.Position viene sin el inset de la barra superior
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { folder }
	local result = Workspace:Raycast(ray.Origin, ray.Direction * 600, params)
	if not result then
		return false
	end
	local model = result.Instance:FindFirstAncestorOfClass("Model")
	if not model or not model:GetAttribute("Alive") then
		return false
	end
	attack()
	return true
end

function BossController.init(gui: ScreenGui)
	attackRemote = Remotes.getEvent("AttackBoss")
	button = Theme.button(gui, "", Theme.Palette.Red, UDim2.fromOffset(190, 84), nil, 26)
	button.Name = "AttackButton"
	button.TextWrapped = true
	button.Visible = false
	button.ZIndex = 5 -- por encima de cualquier marco hermano
	shadow = Theme.shadow(button, 5)
	button:GetPropertyChangedSignal("Visible"):Connect(function()
		shadow.Visible = button.Visible
	end)
	layout()
	local camera = Workspace.CurrentCamera
	if camera then
		camera:GetPropertyChangedSignal("ViewportSize"):Connect(layout)
	end

	-- Clic/tap: ataca al instante; Activated cubre teclado/gamepad (el cooldown local evita el doble envío)
	button.Activated:Connect(attack)
	button.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			holding = true
			attack()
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
			attack()
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if input.KeyCode == Enum.KeyCode.F then
			holding = false
		end
	end)

	Remotes.getEvent("BossDamage").OnClientEvent:Connect(showHit)

	-- Botón visible con un jefe vivo cerca; rojo si llegas, gris ("acércate") si no
	task.spawn(function()
		local lastInRange
		while true do
			target = findTarget()
			button.Visible = target ~= nil
			if target then
				button.Text = if target.InRange then "⚔️ ATACAR\n" .. target.Name else "⚔️ ACÉRCATE\n" .. target.Name
				if target.InRange ~= lastInRange then
					lastInRange = target.InRange
					setPalette(if target.InRange then Theme.Palette.Red else Theme.Palette.Gray)
				end
			else
				holding = false
			end
			task.wait(0.15)
		end
	end)

	-- Repetición mientras se mantiene pulsado (cada frame; attack() aplica el cooldown)
	RunService.Heartbeat:Connect(function()
		if holding then
			attack()
		end
	end)
end

return BossController
