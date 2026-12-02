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
	model:SetAttribute("BossId", zone.Id)
	model:SetAttribute("Alive", true)
	model.Parent = bossesFolder
end

local function updateBar(boss)
	local ratio = math.clamp(boss.Health / boss.MaxHealth, 0, 1)
	boss.Fill.Size = UDim2.fromScale(ratio, 1)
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

local function spawnBoss(boss)
	boss.Health = boss.MaxHealth
	boss.Damage = {}
	boss.LastAttack = os.clock()
	boss.Alive = true
	buildModel(boss)
	updateBar(boss)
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
	damage = math.min(damage, boss.Health) -- el reparto de daño suma exactamente la vida
	boss.Health -= damage
	boss.Damage[player] = (boss.Damage[player] or 0) + damage
	updateBar(boss)
	flash(boss, Color3.new(1, 1, 1))
	Sfx.fire(player, "BossHit")
	-- Feedback al atacante: número flotante en el punto del jefe más cercano a él
	damageRemote:FireClient(player, {
		ZoneId = zoneId,
		Damage = damage,
		Position = BossRange.closestPoint(root.Position, boss.Hitbox) + Vector3.new(0, 3, 0),
		Killed = boss.Health <= 0,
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
		if boss.Alive and now - boss.LastAttack >= boss.Def.AttackInterval then
			local hitAny = false
			for _, player in Players:GetPlayers() do
				local root = getRoot(player)
				if root and BossRange.distance(root.Position, boss.Hitbox) <= combat.AggroRange then
					local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
					if humanoid and humanoid.Health > 0 then
						humanoid:TakeDamage(boss.Def.Damage)
						hitAny = true
					end
				end
			end
			if hitAny then
				boss.LastAttack = now
				flash(boss, Color3.fromRGB(255, 80, 60))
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
