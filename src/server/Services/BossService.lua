--!nonstrict
-- Un jefe por zona, generado por código (Parts grandes + BillboardGui con nombre y barra de vida).
-- Ataque autoritativo (AttackBoss: distancia + cooldown), el jefe golpea a jugadores cercanos,
-- al morir reparte botín (una tirada por jugador con >= 10% del daño, o el que más) y reaparece.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local NumberFormat = require(ReplicatedStorage.Shared.NumberFormat)
local BossRange = require(ReplicatedStorage.Shared.BossRange)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local DataService = require(script.Parent.DataService)
local LootService = require(script.Parent.LootService)
local Events = require(script.Parent.Events)
local ZoneService = require(script.Parent.ZoneService)
local RebirthService = require(script.Parent.RebirthService)
local Sfx = require(script.Parent.Parent.Sfx)
local BossModels = require(script.Parent.BossModels)

local BossService = {}

local attackRemote = Remotes.getEvent("AttackBoss")
local announceRemote = Remotes.getEvent("ServerAnnouncement")
local notifyRemote = Remotes.getEvent("Notify")
local damageRemote = Remotes.getEvent("BossDamage")

local combat = Config.BossCombat
local bosses = {} -- [zoneId] = estado del jefe
local lastAttack = {} -- [Player] = os.clock()
local lastFarNotice = {} -- [Player] = os.clock() del último aviso "demasiado lejos"
local bossesFolder

local function notify(player, text: string, kind: string)
	notifyRemote:FireClient(player, { Text = text, Kind = kind })
end

local function getRoot(player): BasePart?
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return nil
	end
	return character:FindFirstChild("HumanoidRootPart")
end

-- ---------------------------------------------------------------------------
-- Modelo
-- ---------------------------------------------------------------------------

-- Construye el modelo en `boss.Position` (suelo). El frente mira hacia -X (hacia el inicio de la zona).
local function buildModel(boss)
	local def, zone = boss.Def, boss.Zone
	local built = BossModels.build(zone, boss.Position)
	local model, body, head, base, s = built.Model, built.Body, built.Head, built.BaseColor, built.Scale
	boss.Hitbox = built.Hitbox

	-- Cartel: nombre y barra de vida
	local gui = Instance.new("BillboardGui")
	gui.Name = "BossGui"
	gui.Size = UDim2.fromOffset(280, 64)
	gui.StudsOffset = Vector3.new(0, 6 * s, 0)
	gui.AlwaysOnTop = true
	gui.MaxDistance = 300
	gui.Parent = head

	local name = Instance.new("TextLabel")
	name.Size = UDim2.new(1, 0, 0, 30)
	name.BackgroundTransparency = 1
	name.TextColor3 = Color3.new(1, 1, 1)
	name.Font = Enum.Font.FredokaOne
	name.TextSize = 28
	local nameStroke = Instance.new("UIStroke")
	nameStroke.Thickness = 3
	nameStroke.Color = Color3.fromRGB(20, 20, 30)
	nameStroke.Parent = name
	name.Text = ("%s  Nv.%d"):format(def.Name, boss.Index)
	name.Parent = gui

	local bar = Instance.new("Frame")
	bar.Position = UDim2.fromOffset(0, 34)
	bar.Size = UDim2.new(1, 0, 0, 24)
	bar.BackgroundColor3 = Color3.fromRGB(30, 30, 35)
	bar.Parent = gui
	Instance.new("UICorner").Parent = bar

	local fill = Instance.new("Frame")
	fill.Size = UDim2.fromScale(1, 1)
	fill.BackgroundColor3 = Color3.fromRGB(220, 50, 50)
	fill.Parent = bar
	Instance.new("UICorner").Parent = fill

	local text = Instance.new("TextLabel")
	text.Size = UDim2.fromScale(1, 1)
	text.BackgroundTransparency = 1
	text.TextColor3 = Color3.new(1, 1, 1)
	text.Font = Enum.Font.FredokaOne
	text.TextSize = 16
	local textStroke = Instance.new("UIStroke")
	textStroke.Thickness = 2
	textStroke.Color = Color3.fromRGB(20, 20, 30)
	textStroke.Parent = text
	text.ZIndex = 2
	text.Parent = bar

	boss.Model, boss.Body, boss.Fill, boss.HpText, boss.BaseColor = model, body, fill, text, base
	boss.NameLabel = name
	model:SetAttribute("BossId", zone.Id)
	model:SetAttribute("Alive", true)
	model.Parent = bossesFolder
end

local function updateBar(boss)
	local ratio = math.clamp(boss.Health / boss.MaxHealth, 0, 1)
	boss.Fill.Size = UDim2.fromScale(ratio, 1)
	boss.Fill.BackgroundColor3 = if ratio > 0.5 then Color3.fromRGB(90, 220, 90):Lerp(Color3.fromRGB(255, 210, 50), (1 - ratio) * 2)
		else Color3.fromRGB(255, 210, 50):Lerp(Color3.fromRGB(230, 50, 50), (0.5 - ratio) * 2)
	boss.HpText.Text = ("%s / %s"):format(NumberFormat.format(boss.Health), NumberFormat.format(boss.MaxHealth))
end

local function flash(boss, color: Color3)
	local body = boss.Body
	if not body or not body.Parent then
		return
	end
	body.Color = color
	task.delay(0.12, function()
		if body.Parent and boss.Alive then
			body.Color = boss.BaseColor
		end
	end)
end

local ENRAGE_AT = 0.5 -- por debajo de esta fracción de vida el jefe se enfurece
local ENRAGE_SPEED = 0.65 -- intervalo entre golpes x esto cuando está furioso
local SLAM_WARNING = 1.1 -- segundos que se ve el círculo rojo antes del golpe (da tiempo a esquivarlo)
local RESPAWN_TICK = 1

-- Efecto visual sin daño (Explosion con BlastPressure 0) y chispas
local function burst(position: Vector3, color: Color3, amount: number)
	local explosion = Instance.new("Explosion")
	explosion.Position = position
	explosion.BlastPressure = 0
	explosion.BlastRadius = 0
	explosion.DestroyJointRadiusPercent = 0
	explosion.Parent = Workspace
	local holder = Instance.new("Part")
	holder.Anchored = true
	holder.CanCollide = false
	holder.CanQuery = false
	holder.CanTouch = false
	holder.Transparency = 1
	holder.Size = Vector3.one
	holder.Position = position
	holder.Parent = Workspace
	local emitter = Instance.new("ParticleEmitter")
	emitter.Color = ColorSequence.new(color, Color3.new(1, 1, 1))
	emitter.LightEmission = 0.8
	emitter.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.6), NumberSequenceKeypoint.new(1, 0) })
	emitter.Lifetime = NumberRange.new(0.8, 1.6)
	emitter.Speed = NumberRange.new(25, 50)
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.Drag = 3
	emitter.Rate = 0
	emitter.Parent = holder
	emitter:Emit(amount)
	task.delay(2, function()
		holder:Destroy()
	end)
end

-- El jefe se enfurece: golpea más rápido, ojos y nombre en rojo
local function enrage(boss)
	boss.Enraged = true
	local model = boss.Model
	if not model or not model.Parent then
		return
	end
	model:SetAttribute("Furioso", true)
	if boss.NameLabel then
		boss.NameLabel.Text = ("😡 %s  Nv.%d"):format(boss.Def.Name, boss.Index)
		boss.NameLabel.TextColor3 = Color3.fromRGB(255, 90, 80)
	end
	for _, part in model:GetChildren() do
		if part:IsA("BasePart") and (part.Name == "EyeL" or part.Name == "EyeR") then
			part.Color = Color3.fromRGB(255, 40, 40)
		end
	end
	local fire = Instance.new("Fire")
	fire.Name = "Furia"
	fire.Color = Color3.fromRGB(255, 60, 40)
	fire.SecondaryColor = Color3.fromRGB(255, 160, 40)
	fire.Size = 6 * (boss.Body.Size.Y / 9)
	fire.Heat = 12
	fire.Parent = boss.Body
	for player in boss.Damage do
		if player.Parent then
			notify(player, ("¡%s está FURIOSO! Esquiva sus golpes (círculo rojo)"):format(boss.Def.Name), "Error")
		end
	end
end

-- Cartel "reaparece en Xs" donde estaba el jefe
local function showRespawnTimer(boss, seconds: number)
	local part = Instance.new("Part")
	part.Name = "Reaparicion_" .. boss.Zone.Id
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Transparency = 1
	part.Size = Vector3.one
	part.Position = boss.Position + Vector3.new(0, 14, 0)
	part.Parent = bossesFolder
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(320, 90)
	gui.AlwaysOnTop = true
	gui.MaxDistance = 300
	gui.LightInfluence = 0
	gui.Parent = part
	local title = Instance.new("TextLabel")
	title.BackgroundTransparency = 1
	title.Size = UDim2.new(1, 0, 0.5, 0)
	title.Font = Enum.Font.FredokaOne
	title.TextScaled = true
	title.TextColor3 = Color3.fromRGB(255, 220, 90)
	title.Text = "💀 " .. boss.Def.Name .. " derrotado"
	title.Parent = gui
	local timer = Instance.new("TextLabel")
	timer.BackgroundTransparency = 1
	timer.Position = UDim2.fromScale(0, 0.5)
	timer.Size = UDim2.new(1, 0, 0.5, 0)
	timer.Font = Enum.Font.FredokaOne
	timer.TextScaled = true
	timer.TextColor3 = Color3.new(1, 1, 1)
	timer.Parent = gui
	for _, label in { title, timer } do
		local stroke = Instance.new("UIStroke")
		stroke.Thickness = 3
		stroke.Color = Color3.fromRGB(20, 20, 30)
		stroke.Parent = label
	end
	local endsAt = os.clock() + seconds
	task.spawn(function()
		while part.Parent do
			local left = math.max(0, math.ceil(endsAt - os.clock()))
			timer.Text = ("⏳ Reaparece en %ds"):format(left)
			if left <= 0 then
				break
			end
			task.wait(RESPAWN_TICK)
		end
		part:Destroy()
	end)
	return part
end

-- Golpe en área con aviso: un círculo rojo crece en el suelo y al llenarse daña a quien siga dentro
local function slam(boss)
	local model = boss.Model
	if not model or not model.Parent then
		return
	end
	local radius = math.max(boss.Hitbox.Size.X, boss.Hitbox.Size.Z) / 2 + combat.AggroRange
	local ground = boss.Position + Vector3.new(0, 0.25, 0)
	local ring = Instance.new("Part")
	ring.Name = "AvisoGolpe"
	ring.Shape = Enum.PartType.Cylinder
	ring.Anchored = true
	ring.CanCollide = false
	ring.CanQuery = false
	ring.CanTouch = false
	ring.CastShadow = false
	ring.Material = Enum.Material.Neon
	ring.Color = Color3.fromRGB(255, 50, 40)
	ring.Transparency = 0.55
	ring.Size = Vector3.new(0.3, 2, 2)
	ring.CFrame = CFrame.new(ground) * CFrame.Angles(0, 0, math.rad(90))
	ring.Parent = bossesFolder
	local edge = ring:Clone()
	edge.Name = "BordeGolpe"
	edge.Transparency = 0.75
	edge.Size = Vector3.new(0.2, radius * 2, radius * 2)
	edge.CFrame = ring.CFrame - Vector3.new(0, 0.05, 0)
	edge.Parent = bossesFolder
	TweenService:Create(ring, TweenInfo.new(SLAM_WARNING, Enum.EasingStyle.Linear), { Size = Vector3.new(0.3, radius * 2, radius * 2) }):Play()
	model:SetAttribute("GolpeEn", Workspace:GetServerTimeNow() + SLAM_WARNING) -- el cliente anima los brazos
	task.delay(SLAM_WARNING, function()
		ring:Destroy()
		edge:Destroy()
		if not boss.Alive or boss.Model ~= model then
			return
		end
		local hit = false
		for _, player in Players:GetPlayers() do
			local root = getRoot(player)
			if root and BossRange.distance(root.Position, boss.Hitbox) <= combat.AggroRange then
				local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
				if humanoid and humanoid.Health > 0 then
					humanoid:TakeDamage(boss.Def.Damage)
					-- Empujón hacia fuera
					local away = (root.Position - boss.Position) * Vector3.new(1, 0, 1)
					if away.Magnitude > 0.1 then
						root.AssemblyLinearVelocity = away.Unit * 45 + Vector3.new(0, 30, 0)
					end
					hit = true
				end
			end
		end
		flash(boss, Color3.fromRGB(255, 80, 60))
		burst(ground + Vector3.new(0, 1, 0), boss.BaseColor, if hit then 30 else 15)
	end)
end

local function spawnBoss(boss)
	boss.Health = boss.MaxHealth
	boss.Damage = {}
	boss.LastAttack = os.clock()
	boss.Alive = true
	boss.Enraged = false
	if boss.RespawnTimer then
		boss.RespawnTimer:Destroy()
		boss.RespawnTimer = nil
	end
	buildModel(boss)
	updateBar(boss)
	if boss.Spawned then
		burst(boss.Position + Vector3.new(0, 6, 0), boss.BaseColor, 25)
	end
	boss.Spawned = true
end

-- ---------------------------------------------------------------------------
-- Muerte y botín
-- ---------------------------------------------------------------------------

local function onDefeated(boss)
	boss.Alive = false
	local def, zone = boss.Def, boss.Zone
	local model = boss.Model
	model:SetAttribute("Alive", false)
	-- La reaparición se programa lo primero: aunque falle algo al repartir el botín, el jefe siempre vuelve
	task.delay(def.RespawnSeconds, function()
		spawnBoss(boss)
	end)
	pcall(function()
		burst(boss.Body.Position, boss.BaseColor, 60)
		boss.RespawnTimer = showRespawnTimer(boss, def.RespawnSeconds)
	end)

	-- Elegibles: >= LootDamageShare del daño total; si nadie llega, el que más daño hizo
	local threshold = boss.MaxHealth * combat.LootDamageShare
	local eligible, top, topDamage = {}, nil, 0
	for player, dmg in boss.Damage do
		if player.Parent then
			if dmg >= threshold then
				table.insert(eligible, player)
			end
			if dmg > topDamage then
				top, topDamage = player, dmg
			end
		end
	end
	if #eligible == 0 and top then
		table.insert(eligible, top)
	end
	local eligibleSet = {}
	for _, player in eligible do
		eligibleSet[player] = true
	end
	for player in boss.Damage do
		if player.Parent then
			Sfx.fire(player, "BossDefeated")
		end
		if player.Parent and not eligibleSet[player] then
			notify(player, ("%s derrotado, pero hiciste menos del %d%% del daño: sin botín"):format(def.Name, combat.LootDamageShare * 100), "Info")
		end
	end

	local nextZone = Config.Zones[boss.Index + 1]
	for _, player in eligible do
		local data = DataService.get(player)
		if data then
			local okLoot, lootErr = pcall(function()
				notify(player, "Derrotaste a " .. def.Name, "Success")
				Events.progress(player, "Boss", 1)
				local item = LootService.grant(player, zone.Id)
				RebirthService.markBossDefeated(player, zone.Id)
				if item and item.Rarity == "Secreto" then -- solo el Secreto se anuncia a todo el servidor
					local itemDef = Config.ItemById[item.ItemId]
					local rarityInfo = Config.Rarities[item.Rarity]
					announceRemote:FireAllClients({
						Text = ("%s obtuvo %s [%s] de %s"):format(player.DisplayName, itemDef.Name, rarityInfo.DisplayName, def.Name),
						Rarity = item.Rarity,
					})
				end
				if nextZone then
					ZoneService.discoverZone(player, nextZone.Id)
				end
			end)
			if not okLoot then
				warn(("[BossService] Error dando el botín de %s a %s: %s"):format(def.Name, player.Name, tostring(lootErr)))
			end
		end
	end
	boss.Damage = {}

	-- Desvanecer el modelo y reaparecer
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			TweenService:Create(d, TweenInfo.new(0.6), { Transparency = 1 }):Play()
		end
	end
	task.delay(0.7, function()
		model:Destroy()
	end)
end

-- ---------------------------------------------------------------------------
-- Ataque del jugador
-- ---------------------------------------------------------------------------

local function onAttack(player, zoneId)
	if type(zoneId) ~= "string" then
		return
	end
	local boss = bosses[zoneId]
	if not boss or not boss.Alive then
		return
	end
	local data = DataService.get(player)
	local root = getRoot(player)
	if not data or not root then
		return
	end

	local now = os.clock()
	if lastAttack[player] and now - lastAttack[player] < combat.AttackCooldown * combat.CooldownTolerance then
		return
	end
	-- Distancia al borde de la Hitbox (no al centro del modelo)
	local distance = BossRange.distance(root.Position, boss.Hitbox)
	if distance > combat.AttackRange + combat.RangeTolerance then
		if not lastFarNotice[player] or now - lastFarNotice[player] > 1.5 then
			lastFarNotice[player] = now
			notify(player, ("Estás demasiado lejos de %s: acércate"):format(boss.Def.Name), "Error")
		end
		return
	end
	lastAttack[player] = now

	local damage = math.max(combat.MinDamage, math.floor(data.Strength * combat.DamageFactor))
	local crit = math.random() < (combat.CritChance or 0)
	if crit then
		damage = math.floor(damage * (combat.CritMultiplier or 2))
	end
	damage = math.min(damage, boss.Health) -- el reparto de daño suma exactamente la vida
	boss.Health -= damage
	boss.Damage[player] = (boss.Damage[player] or 0) + damage
	updateBar(boss)
	flash(boss, Color3.new(1, 1, 1))
	if not boss.Enraged and boss.Health > 0 and boss.Health <= boss.MaxHealth * ENRAGE_AT then
		enrage(boss)
	end
	-- Feedback al atacante: número flotante en el punto del jefe más cercano a él
	damageRemote:FireClient(player, {
		ZoneId = zoneId,
		Damage = damage,
		Position = BossRange.closestPoint(root.Position, boss.Hitbox) + Vector3.new(0, 3, 0),
		Killed = boss.Health <= 0,
		Crit = crit,
	})

	if boss.Health <= 0 then
		onDefeated(boss)
	end
end

-- ---------------------------------------------------------------------------
-- Ataque del jefe
-- ---------------------------------------------------------------------------

local function bossStep()
	local now = os.clock()
	for _, boss in bosses do
		local interval = boss.Def.AttackInterval * (if boss.Enraged then ENRAGE_SPEED else 1) + SLAM_WARNING
		if boss.Alive and now - boss.LastAttack >= interval then
			-- Solo ataca si hay alguien cerca (dentro del radio de aviso)
			for _, player in Players:GetPlayers() do
				local root = getRoot(player)
				if root and BossRange.distance(root.Position, boss.Hitbox) <= combat.AggroRange then
					boss.LastAttack = now
					slam(boss)
					break
				end
			end
		end
	end
end

function BossService.init()
	bossesFolder = Instance.new("Folder")
	bossesFolder.Name = "Bosses"
	bossesFolder.Parent = Workspace

	local zonesRoot = Workspace:FindFirstChild("Zones")
	for index, zone in Config.Zones do
		local def = Config.BossByZoneId[zone.Id]
		local folder = zonesRoot and zonesRoot:FindFirstChild(zone.Id)
		local platform = folder and folder:FindFirstChild("Platform")
		local spawnPart = folder and folder:FindFirstChild("BossSpawn")
		local position
		if spawnPart and spawnPart:IsA("BasePart") then
			position = spawnPart.Position
		elseif platform and platform:IsA("BasePart") then
			position = platform.Position + Vector3.new(platform.Size.X / 2 - 40, platform.Size.Y / 2, 0)
		end
		if def and position then
			local boss = {
				Def = def, Zone = zone, Index = index, Position = position,
				MaxHealth = def.Health, Health = def.Health, Damage = {}, Alive = false, LastAttack = 0,
			}
			bosses[zone.Id] = boss
			spawnBoss(boss)
		else
			warn("[BossService] No se pudo crear el jefe de " .. zone.Id)
		end
	end

	attackRemote.OnServerEvent:Connect(onAttack)
	Players.PlayerRemoving:Connect(function(player)
		lastAttack[player] = nil
		lastFarNotice[player] = nil
		for _, boss in bosses do
			boss.Damage[player] = nil
		end
	end)
	task.spawn(function()
		while true do
			task.wait(0.25)
			bossStep()
		end
	end)
end

return BossService
