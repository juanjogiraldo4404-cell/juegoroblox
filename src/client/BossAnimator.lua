--!nonstrict
-- Animación simple de los jefes por código, solo en el cliente (el servidor los deja quietos):
-- respiración/flotación del conjunto, balanceo de brazos, giro suave de la cabeza, aleteo de alas,
-- halo giratorio y esferas orbitando. Solo se animan los jefes cercanos a la cámara.

local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local BossAnimator = {}

local ANIMATE_DISTANCE = 300
local SLAM_WARNING = 1.1 -- igual que en BossService: segundos entre el aviso y el impacto
local tracked = {} -- [Model] = { Parts = { {Part, Base, Kind, Side, Index} }, Phase, BodyBase, Scale }

local function classify(part: BasePart)
	local name = part.Name
	if name:sub(1, 4) == "ArmL" then
		return "Arm", -1
	elseif name:sub(1, 4) == "ArmR" then
		return "Arm", 1
	elseif name == "Head" or name == "EyeL" or name == "EyeR" or name == "Brow" or name == "Horn" or name == "Jaw" or name == "Tooth" or name == "Corona" then
		return "Head", 0
	elseif name:sub(1, 5) == "WingL" then
		return "Wing", -1
	elseif name:sub(1, 5) == "WingR" then
		return "Wing", 1
	elseif name == "Halo" then
		return "Halo", 0
	elseif name:sub(1, 5) == "Orbit" then
		return "Orbit", 0
	end
	return "Static", 0
end

local function track(model: Instance)
	if not model:IsA("Model") then
		return
	end
	task.defer(function()
		local body = model:FindFirstChild("Body")
		if not body or not body:IsA("BasePart") or tracked[model] then
			return
		end
		local entry = { Parts = {}, Phase = math.random() * 10, BodyBase = body.CFrame, Scale = body.Size.Y / 9, Zone = model:GetAttribute("BossId") }
		for _, part in model:GetDescendants() do
			if part:IsA("BasePart") then
				local kind, side = classify(part)
				table.insert(entry.Parts, {
					Part = part, Base = part.CFrame, Kind = kind, Side = side,
					Index = part:GetAttribute("OrbitIndex") or 1,
				})
			end
		end
		tracked[model] = entry
		model.AncestryChanged:Connect(function()
			if not model:IsDescendantOf(Workspace) then
				tracked[model] = nil
			end
		end)
	end)
end

local function pivotRotate(base: CFrame, pivot: Vector3, rotation: CFrame): CFrame
	return CFrame.new(pivot) * rotation * CFrame.new(-pivot) * base
end

local function step()
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end
	local camPos = camera.CFrame.Position
	local now = os.clock()
	local serverNow = Workspace:GetServerTimeNow()
	-- Se acumulan todas las piezas y se mueven de una vez con BulkMoveTo (mucho más barato que CFrame pieza a pieza)
	local moveParts, moveCFrames, n = {}, {}, 0
	for model, entry in tracked do
		if model.Parent and model:GetAttribute("Alive") ~= false and (entry.BodyBase.Position - camPos).Magnitude < ANIMATE_DISTANCE then
			local furious = model:GetAttribute("Furioso") == true
			local t = now * (if furious then 1.8 else 1) + entry.Phase
			local s = entry.Scale
			-- Golpe en área (atributo GolpeEn = hora del servidor del impacto): levanta los brazos y machaca el suelo
			local slamAngle, slamLift = 0, 0
			local golpe = model:GetAttribute("GolpeEn")
			if type(golpe) == "number" then
				local p = serverNow - (golpe - SLAM_WARNING)
				if p >= 0 and p < SLAM_WARNING then
					local k = p / SLAM_WARNING
					slamAngle = -2.5 * k
					slamLift = 1.2 * k * s
				elseif p >= SLAM_WARNING and p < SLAM_WARNING + 0.15 then
					local k = (p - SLAM_WARNING) / 0.15
					slamAngle = -2.5 + 2.9 * k
					slamLift = 1.2 * (1 - k) * s - 0.6 * k * s
				elseif p >= SLAM_WARNING + 0.15 and p < SLAM_WARNING + 0.6 then
					local k = (p - SLAM_WARNING - 0.15) / 0.45
					slamAngle = 0.4 * (1 - k)
					slamLift = -0.6 * (1 - k) * s
				end
			end
			local floatier = entry.Zone == "Cielo" or entry.Zone == "Espacio"
			local bob = math.sin(t * 1.6) * (if floatier then 1.1 else 0.35) * s + (if floatier then 1.5 * s else 0)
			local bodyPos = entry.BodyBase.Position
			local lift = Vector3.new(0, bob + slamLift, 0)
			for _, info in entry.Parts do
				local part = info.Part
				if part.Parent then
					local cf
					local kind = info.Kind
					if kind == "Arm" then
						local pivot = bodyPos + Vector3.new(0, 4 * s, info.Side * 6.3 * s)
						local angle = info.Side * (math.sin(t * 1.6 + 0.6) * 0.16 + 0.05)
						cf = pivotRotate(info.Base, pivot, CFrame.Angles(angle, 0, 0) * CFrame.Angles(0, 0, slamAngle)) + lift
					elseif kind == "Head" then
						local pivot = bodyPos + Vector3.new(0, 8.3 * s, 0)
						cf = pivotRotate(info.Base, pivot, CFrame.Angles(0, math.sin(t * 0.7) * 0.18, math.sin(t * 1.6) * 0.03)) + lift
					elseif kind == "Wing" then
						local pivot = bodyPos + Vector3.new(0, 3.5 * s, 0)
						cf = pivotRotate(info.Base, pivot, CFrame.Angles(info.Side * math.sin(t * 3) * 0.3, 0, 0)) + lift
					elseif kind == "Halo" then
						local pos = info.Base.Position + lift
						cf = CFrame.new(pos) * CFrame.Angles(0, t * 1.5, 0) * (CFrame.new(-info.Base.Position) * info.Base)
					elseif kind == "Orbit" then
						local a = t * 1.2 + info.Index * (math.pi * 2 / 3)
						cf = CFrame.new(bodyPos + Vector3.new(math.cos(a) * 10 * s, math.sin(a * 1.3) * 3 * s, math.sin(a) * 10 * s))
					else
						cf = info.Base + lift
					end
					n += 1
					moveParts[n] = part
					moveCFrames[n] = cf
				end
			end
		end
	end
	if n > 0 then
		Workspace:BulkMoveTo(moveParts, moveCFrames, Enum.BulkMoveMode.FireCFrameChanged)
	end
end

function BossAnimator.init()
	task.spawn(function()
		local folder = Workspace:WaitForChild("Bosses")
		for _, model in folder:GetChildren() do
			track(model)
		end
		folder.ChildAdded:Connect(track)
	end)
	RunService.RenderStepped:Connect(step)
end

return BossAnimator
