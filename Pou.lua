-- Pou Hub | ARQUIVO ÚNICO (cliente + servidor)
--
-- Este arquivo tem as duas partes. Cada lado roda só a sua:
--   * Cole este mesmo código num Script (normal) em ServerScriptService  -> roda a parte do servidor
--   * Cole este mesmo código num LocalScript em StarterPlayer > StarterPlayerScripts -> roda o Hub
--   * Em executor (jogo que não é seu) basta rodar o arquivo: só a parte do Hub funciona

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

------------------------------------------------------------------
-- PARTE DO SERVIDOR (roda só quando este arquivo está num Script em ServerScriptService)
------------------------------------------------------------------
if RunService:IsServer() then
	-- Pele preta em chamas, Fantasmas e Mostrar Imagem:
	-- true  = ao ligar, o efeito vale para TODOS os jogadores (inclusive quem entrar depois)
	-- false = vale só para quem ligou
	local EFFECTS_FOR_EVERYONE = true

	local remote = Instance.new("RemoteEvent")
	remote.Name = "PouInvisible"
	remote.Parent = ReplicatedStorage

	local originals = {} -- [player] = { [instância] = transparência original }
	local invisible = {} -- [player] = true/false

	local function isInvisPart(d)
		return (d:IsA("BasePart") and d.Name ~= "HumanoidRootPart") or d:IsA("Decal")
	end

	local function setInvisible(plr, on)
		local char = plr.Character
		if not char then return end

		if on then
			originals[plr] = {}
			for _, d in ipairs(char:GetDescendants()) do
				if isInvisPart(d) then
					originals[plr][d] = d.Transparency
					d.Transparency = 1
				end
			end
			local hum = char:FindFirstChildOfClass("Humanoid")
			if hum then
				hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
			end
		else
			for d, original in pairs(originals[plr] or {}) do
				if d and d.Parent then
					d.Transparency = original
				end
			end
			originals[plr] = nil
			local hum = char:FindFirstChildOfClass("Humanoid")
			if hum then
				hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.Viewer
			end
		end
		invisible[plr] = on
	end

	remote.OnServerEvent:Connect(function(plr, on)
		if typeof(on) ~= "boolean" then return end
		setInvisible(plr, on)
	end)

	Players.PlayerRemoving:Connect(function(plr)
		originals[plr] = nil
		invisible[plr] = nil
	end)

	------------------------------------------------------------------
	-- Invencível
	------------------------------------------------------------------
	local godRemote = Instance.new("RemoteEvent")
	godRemote.Name = "PouGod"
	godRemote.Parent = ReplicatedStorage

	local godConnections = {}

	local function setGod(plr, on)
		local char = plr.Character
		if not char then return end
		local hum = char:FindFirstChildOfClass("Humanoid")
		if not hum then return end

		if godConnections[plr] then
			godConnections[plr]:Disconnect()
			godConnections[plr] = nil
		end
		local ff = char:FindFirstChild("PouForceField")
		if ff then ff:Destroy() end

		if on then
			local field = Instance.new("ForceField")
			field.Name = "PouForceField"
			field.Visible = false
			field.Parent = char

			hum.Health = hum.MaxHealth
			godConnections[plr] = hum.HealthChanged:Connect(function()
				if hum.Health < hum.MaxHealth and hum.Health > 0 then
					hum.Health = hum.MaxHealth
				end
			end)
		end
	end

	godRemote.OnServerEvent:Connect(function(plr, on)
		if typeof(on) ~= "boolean" then return end
		setGod(plr, on)
	end)

	Players.PlayerRemoving:Connect(function(plr)
		if godConnections[plr] then
			godConnections[plr]:Disconnect()
			godConnections[plr] = nil
		end
	end)

	------------------------------------------------------------------
	-- Salvar configurações (DataStore)
	-- Precisa de: Game Settings > Security > "Enable Studio Access to API Services"
	-- (para testar no Studio) e o jogo publicado.
	------------------------------------------------------------------
	local DataStoreService = game:GetService("DataStoreService")

	local saveRemote = Instance.new("RemoteFunction")
	saveRemote.Name = "PouSave"
	saveRemote.Parent = ReplicatedStorage

	local store = nil
	pcall(function()
		store = DataStoreService:GetDataStore("PouHubSettings_v1")
	end)

	local MAX_SIZE = 40000 -- tamanho máximo do texto salvo
	local MIN_INTERVAL = 8 -- segundos entre gravações do mesmo jogador

	local pendingSave = {} -- [player] = texto JSON
	local lastWrite = {}
	local scheduled = {}

	local function flush(plr, key)
		local data = pendingSave[plr]
		pendingSave[plr] = nil
		if data and store then
			pcall(function()
				store:SetAsync(key, data)
			end)
			lastWrite[plr] = os.clock()
		end
	end

	saveRemote.OnServerInvoke = function(plr, action, data)
		if not store then return nil end

		if action == "load" then
			local ok, res = pcall(function()
				return store:GetAsync(tostring(plr.UserId))
			end)
			if ok and type(res) == "string" then
				return res
			end
			return nil
		elseif action == "save" then
			if type(data) ~= "string" or #data > MAX_SIZE then return false end
			pendingSave[plr] = data
			if not scheduled[plr] then
				scheduled[plr] = true
				local key = tostring(plr.UserId)
				local wait = math.max(0, MIN_INTERVAL - (os.clock() - (lastWrite[plr] or -100)))
				task.delay(wait, function()
					scheduled[plr] = nil
					flush(plr, key)
				end)
			end
			return true
		end
		return nil
	end

	Players.PlayerRemoving:Connect(function(plr)
		flush(plr, tostring(plr.UserId))
		pendingSave[plr] = nil
		lastWrite[plr] = nil
		scheduled[plr] = nil
	end)

	game:BindToClose(function()
		for plr in pairs(pendingSave) do
			flush(plr, tostring(plr.UserId))
		end
	end)

	------------------------------------------------------------------
	-- Camisa no céu
	-- Pega a camisa do jogador e cobre o céu inteiro com ela: em cima, nos lados e embaixo (todos veem)
	------------------------------------------------------------------
	local InsertService = game:GetService("InsertService")

	local shirtRemote = Instance.new("RemoteEvent")
	shirtRemote.Name = "PouShirtSky"
	shirtRemote.Parent = ReplicatedStorage

	-- Música que toca (para todos) enquanto a Camisa no Céu estiver ligada.
	-- Cole aqui o ID do áudio, ex: "rbxassetid://123456789". Deixe "" para ficar sem música.
	local SKY_MUSIC_ID = "rbxassetid://136932193331774"
	local SKY_MUSIC_VOLUME = 0.6

	-- Imagem que cobre o céu (e o chão). Cole o ID do Decal/Imagem. Use 0 para usar a camisa do jogador.
	local SKY_IMAGE_ID = 11818627075
	-- Zoom da imagem em cada lado do céu: 1 = imagem inteira, maior = imagem mais ampliada.
	local SKY_ZOOM = 4
	-- Troca o chão pela imagem também (true/false)
	local SKY_FLOOR = true
	-- Tamanho de cada repetição da imagem no chão, em studs (use um divisor de 2048: 32, 64, 128...)
	local FLOOR_TILE = 64

	local SKY_HEIGHT = 900 -- altura do painel acima do jogador
	local SKY_SIZE = Vector3.new(420, 1, 400)

	-- Fogo pequeno e vermelho espalhado pelo chão
	local FIRE_RADIUS = 36  -- até onde o fogo cobre o chão ao redor do jogador, em studs
	local FIRE_SPACING = 6  -- distância entre um fogo e outro (menor = mais fogo, maior = mais espaço)
	local FIRE_SIZE = 3     -- tamanho de cada fogo (pequeno)

	-- Mapa avermelhado (leve). Mais claro = menos vermelho. Ex: 255,190,190 é mais fraco
	local RED_TINT = Color3.fromRGB(255, 175, 175)

	local skyParts = {} -- [player] = Part
	local floorParts = {} -- [player] = Model do chão
	local fireModels = {} -- [player] = Model dos fogos
	local lastSky = {}
	local redTint = nil

	-- liga o tom vermelho enquanto alguém estiver com a Camisa no Céu ligada
	local function updateRedTint()
		local n = 0
		for _ in pairs(skyParts) do n += 1 end
		if n > 0 then
			if not redTint then
				redTint = Instance.new("ColorCorrectionEffect")
				redTint.Name = "PouRedTint"
				redTint.TintColor = RED_TINT
				redTint.Saturation = 0.1
				redTint.Parent = game:GetService("Lighting")
			end
		elseif redTint then
			redTint:Destroy()
			redTint = nil
		end
	end

	local function removeSky(plr)
		local p = skyParts[plr]
		if p then
			p:Destroy()
			skyParts[plr] = nil
		end
		local f = floorParts[plr]
		if f then
			f:Destroy()
			floorParts[plr] = nil
		end
		local fm = fireModels[plr]
		if fm then
			fm:Destroy()
			fireModels[plr] = nil
		end
		updateRedTint()
	end

	local function thumb(assetId)
		return "rbxthumb://type=Asset&id=" .. assetId .. "&w=420&h=420"
	end

	local function getShirtTexture(plr)
		-- 1) camisa clássica que o personagem está usando agora (imagem plana da camisa)
		local char = plr.Character
		local shirt = char and char:FindFirstChildOfClass("Shirt")
		if shirt and shirt.ShirtTemplate ~= "" then
			return shirt.ShirtTemplate
		end

		-- 2) descrição do avatar (aplicada no personagem, ou a do perfil)
		local desc
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		if hum then
			local ok, d = pcall(function()
				return hum:GetAppliedDescription()
			end)
			if ok then desc = d end
		end
		if not desc then
			local ok, d = pcall(function()
				return Players:GetHumanoidDescriptionFromUserId(plr.UserId)
			end)
			if ok then desc = d end
		end
		if not desc then
			warn("[PouServer] Não consegui ler o avatar de " .. plr.Name)
			return nil
		end

		local shirtId = desc.Shirt
		if shirtId and shirtId ~= 0 then
			-- tenta pegar a imagem plana da camisa
			local ok, tex = pcall(function()
				local model = InsertService:LoadAsset(shirtId)
				local s = model:FindFirstChildWhichIsA("Shirt", true)
				local t = s and s.ShirtTemplate
				model:Destroy()
				return t
			end)
			if ok and type(tex) == "string" and tex ~= "" then
				return tex
			end
			-- se não deu, usa a miniatura da camisa
			return thumb(shirtId)
		end

		-- 3) camiseta gráfica (T-Shirt), se não tiver camisa
		local tShirtId = desc.GraphicTShirt
		if tShirtId and tShirtId ~= 0 then
			return thumb(tShirtId)
		end

		warn("[PouServer] " .. plr.Name .. " não está usando camisa nem camiseta no avatar.")
		return nil
	end

	local function setSky(plr, on)
		removeSky(plr)
		if not on then return end

		local tex = (SKY_IMAGE_ID ~= 0) and thumb(SKY_IMAGE_ID) or getShirtTexture(plr)
		if not tex then return end
		if not plr.Parent then return end

		local root = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart")
		local base = root and root.Position or Vector3.zero

		local model = Instance.new("Model")
		model.Name = "PouShirtSky_" .. plr.UserId
		pcall(function()
			model.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
		end)

		local HALF = 1000
		local OFFSET = Vector3.new(0, 200, 0)
		local center = base + OFFSET

		-- direção, tamanho e as DUAS faces do painel (a camisa aparece dos dois lados,
		-- então não importa de que lado você olha: cima, baixo, frente, trás e laterais)
		local panels = {
			{ Vector3.new(0, 1, 0),  Vector3.new(2000, 1, 2000), { Enum.NormalId.Top, Enum.NormalId.Bottom } }, -- cima
			{ Vector3.new(0, -1, 0), Vector3.new(2000, 1, 2000), { Enum.NormalId.Top, Enum.NormalId.Bottom } }, -- baixo
			{ Vector3.new(1, 0, 0),  Vector3.new(1, 2000, 2000), { Enum.NormalId.Left, Enum.NormalId.Right } }, -- lado +X
			{ Vector3.new(-1, 0, 0), Vector3.new(1, 2000, 2000), { Enum.NormalId.Left, Enum.NormalId.Right } }, -- lado -X
			{ Vector3.new(0, 0, 1),  Vector3.new(2000, 2000, 1), { Enum.NormalId.Front, Enum.NormalId.Back } }, -- frente/trás +Z
			{ Vector3.new(0, 0, -1), Vector3.new(2000, 2000, 1), { Enum.NormalId.Front, Enum.NormalId.Back } }, -- frente/trás -Z
		}

		for _, info in ipairs(panels) do
			local part = Instance.new("Part")
			part.Name = "Panel"
			part.Anchored = true
			part.CanCollide = false
			part.CanQuery = false
			part.CanTouch = false
			part.CastShadow = false
			part.Transparency = 1
			part.Size = info[2]
			part.CFrame = CFrame.new(center + info[1] * HALF)
			part.Parent = model

			for _, face in ipairs(info[3]) do
				local sg = Instance.new("SurfaceGui")
				sg.Adornee = part
				sg.Face = face
				sg.LightInfluence = 0
				sg.Brightness = 1
				sg.AlwaysOnTop = false
				sg.MaxDistance = 100000
				sg.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
				sg.CanvasSize = Vector2.new(1024, 1024)
				sg.Parent = part

				local img = Instance.new("ImageLabel")
				img.Size = UDim2.fromScale(SKY_ZOOM, SKY_ZOOM)
				img.Position = UDim2.fromScale((1 - SKY_ZOOM) / 2, (1 - SKY_ZOOM) / 2)
				img.BackgroundTransparency = 1
				img.Image = tex
				img.ScaleType = Enum.ScaleType.Stretch
				img.Parent = sg
			end
		end

		-- música: fica dentro do model, então some junto quando a camisa é desligada
		if SKY_MUSIC_ID ~= "" then
			local music = Instance.new("Sound")
			music.Name = "PouSkyMusic"
			music.SoundId = SKY_MUSIC_ID
			music.Volume = SKY_MUSIC_VOLUME
			music.Looped = true
			music.Parent = model
			model.Parent = workspace
			music:Play()
		else
			model.Parent = workspace
		end
		skyParts[plr] = model

		-- chão com a imagem (repete a cada FLOOR_TILE studs e acompanha o jogador)
		if SKY_FLOOR then
			local floorModel = Instance.new("Model")
			floorModel.Name = "PouFloor_" .. plr.UserId
			pcall(function()
				floorModel.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
			end)

			local floor = Instance.new("Part")
			floor.Name = "Floor"
			floor.Anchored = true
			floor.CanCollide = false
			floor.CanQuery = false
			floor.CanTouch = false
			floor.CastShadow = false
			floor.Material = Enum.Material.SmoothPlastic
			floor.Color = Color3.fromRGB(30, 30, 30)
			floor.Size = Vector3.new(2048, 0.1, 2048)
			floor.Position = Vector3.new(base.X, base.Y - 3, base.Z)
			floor.Parent = floorModel

			local texture = Instance.new("Texture")
			texture.Face = Enum.NormalId.Top
			texture.Texture = tex
			texture.StudsPerTileU = FLOOR_TILE
			texture.StudsPerTileV = FLOOR_TILE
			texture.Parent = floor

			floorModel.Parent = workspace
			floorParts[plr] = floorModel

			task.spawn(function()
				local rp = RaycastParams.new()
				rp.FilterType = Enum.RaycastFilterType.Exclude
				local groundY = floor.Position.Y
				local lastPos = nil
				while floorParts[plr] == floorModel and floorModel.Parent do
					local char = plr.Character
					local r = char and char:FindFirstChild("HumanoidRootPart")
					if r then
						local ignore = { floorModel, model }
						for _, p in ipairs(Players:GetPlayers()) do
							if p.Character then
								table.insert(ignore, p.Character)
							end
						end
						rp.FilterDescendantsInstances = ignore
						local hit = workspace:Raycast(r.Position, Vector3.new(0, -500, 0), rp)
						if hit then
							groundY = hit.Position.Y + 0.06
						end
						-- anda em passos do tamanho do tile para a imagem não "deslizar"
						local x = math.floor(r.Position.X / FLOOR_TILE + 0.5) * FLOOR_TILE
						local z = math.floor(r.Position.Z / FLOOR_TILE + 0.5) * FLOOR_TILE
						local newPos = Vector3.new(x, groundY, z)
						if newPos ~= lastPos then
							lastPos = newPos
							floor.Position = newPos
						end
					end
					task.wait(0.25)
				end
			end)
		end

		-- mapa avermelhado
		updateRedTint()

		-- fogo pequeno e vermelho espalhado no chão ao redor do jogador
		local fireModel = Instance.new("Model")
		fireModel.Name = "PouFires_" .. plr.UserId
		fireModel.Parent = workspace
		fireModels[plr] = fireModel

		local fires = {}
		local rngOff = Random.new()
		local offsets = {}
		local steps = math.floor(FIRE_RADIUS / FIRE_SPACING)
		for gx = -steps, steps do
			for gz = -steps, steps do
				local ox, oz = gx * FIRE_SPACING, gz * FIRE_SPACING
				if math.sqrt(ox * ox + oz * oz) <= FIRE_RADIUS then
					table.insert(offsets, Vector3.new(
						ox + rngOff:NextNumber(-1.5, 1.5), 0, oz + rngOff:NextNumber(-1.5, 1.5)
					))
				end
			end
		end
		for i = 1, #offsets do
			local p = Instance.new("Part")
			p.Name = "FireSpot"
			p.Anchored = true
			p.CanCollide = false
			p.CanQuery = false
			p.CanTouch = false
			p.CastShadow = false
			p.Transparency = 1
			p.Size = Vector3.new(1, 1, 1)
			p.Parent = fireModel

			local fire = Instance.new("Fire")
			fire.Size = FIRE_SIZE
			fire.Heat = 2
			fire.Color = Color3.fromRGB(255, 30, 30)
			fire.SecondaryColor = Color3.fromRGB(140, 0, 0)
			fire.Parent = p

			fires[i] = { part = p, offset = offsets[i] }
		end

		task.spawn(function()
			local rng = Random.new()
			local rp = RaycastParams.new()
			rp.FilterType = Enum.RaycastFilterType.Exclude
			local center = nil
			while fireModels[plr] == fireModel and fireModel.Parent do
				local r = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart")
				-- só reposiciona quando o jogador se afasta, para não pesar
				if r and (not center or (r.Position - center).Magnitude > FIRE_SPACING * 2) then
					center = Vector3.new(
						math.floor(r.Position.X / FIRE_SPACING + 0.5) * FIRE_SPACING,
						r.Position.Y,
						math.floor(r.Position.Z / FIRE_SPACING + 0.5) * FIRE_SPACING
					)
					local ignore = { fireModel, model }
					if floorParts[plr] then table.insert(ignore, floorParts[plr]) end
					for _, p in ipairs(Players:GetPlayers()) do
						if p.Character then table.insert(ignore, p.Character) end
					end
					rp.FilterDescendantsInstances = ignore

					for _, spot in ipairs(fires) do
						local origin = center + spot.offset + Vector3.new(0, 60, 0)
						local hit = workspace:Raycast(origin, Vector3.new(0, -200, 0), rp)
						if hit then
							spot.part.Position = hit.Position + Vector3.new(0, 0.5, 0)
						else
							spot.part.Position = Vector3.new(origin.X, center.Y - 2.5, origin.Z)
						end
					end
				end
				task.wait(0.5)
			end
		end)

		-- a caixa acompanha o jogador
		task.spawn(function()
			while skyParts[plr] == model and model.Parent do
				local r = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart")
				if r then
					local target = r.Position + OFFSET
					if (model:GetPivot().Position - target).Magnitude > 20 then
						model:PivotTo(CFrame.new(target))
					end
				end
				task.wait(0.25)
			end
		end)

		print("[PouServer] Camisa de " .. plr.Name .. " enviada para o céu: " .. tex)
	end

	shirtRemote.OnServerEvent:Connect(function(plr, on)
		if typeof(on) ~= "boolean" then return end
		-- limite simples para evitar spam
		local now = os.clock()
		if lastSky[plr] and now - lastSky[plr] < 2 then return end
		lastSky[plr] = now
		setSky(plr, on)
	end)

	Players.PlayerRemoving:Connect(function(plr)
		removeSky(plr)
		lastSky[plr] = nil
	end)

	------------------------------------------------------------------
	-- Fantasmas na Cabeça
	-- Marca o jogador com o atributo "PouGhosts" (replica para todos os clientes,
	-- que desenham as imagens atrás da cabeça dele).
	------------------------------------------------------------------
	local ghostRemote = Instance.new("RemoteEvent")
	ghostRemote.Name = "PouGhosts"
	ghostRemote.Parent = ReplicatedStorage

	local ghostGlobal = false

	ghostRemote.OnServerEvent:Connect(function(plr, on)
		if typeof(on) ~= "boolean" then return end
		if EFFECTS_FOR_EVERYONE then
			ghostGlobal = on
			for _, p in ipairs(Players:GetPlayers()) do
				p:SetAttribute("PouGhosts", on)
			end
		else
			plr:SetAttribute("PouGhosts", on)
		end
	end)

	-- quem entra depois também ganha os fantasmas enquanto estiver ligado
	Players.PlayerAdded:Connect(function(plr)
		if EFFECTS_FOR_EVERYONE and ghostGlobal then
			plr:SetAttribute("PouGhosts", true)
		end
	end)

	------------------------------------------------------------------
	-- Tela RGB
	-- Marca o jogador com o atributo "PouRGB" (replica para todos os clientes,
	-- que desenham a cor RGB animada por cima da tela).
	------------------------------------------------------------------
	local rgbRemote = Instance.new("RemoteEvent")
	rgbRemote.Name = "PouRGB"
	rgbRemote.Parent = ReplicatedStorage

	rgbRemote.OnServerEvent:Connect(function(plr, on)
		if typeof(on) ~= "boolean" then return end
		plr:SetAttribute("PouRGB", on)
	end)

	------------------------------------------------------------------
	-- Pele preta em chamas
	-- Deixa o personagem todo preto e pegando fogo (todos veem).
	------------------------------------------------------------------
	local burnRemote = Instance.new("RemoteEvent")
	burnRemote.Name = "PouBurn"
	burnRemote.Parent = ReplicatedStorage

	local burnOn = {}    -- [player] = true
	local burnSaved = {} -- [player] = { {instância, propriedade, valor original}, ... }
	local lastBurn = {}

	local BLACK = Color3.new(0, 0, 0)

	local function clearBurn(plr)
		local saved = burnSaved[plr]
		if saved then
			for _, e in ipairs(saved) do
				local inst, prop, value = e[1], e[2], e[3]
				if inst and inst.Parent then
					pcall(function()
						inst[prop] = value
					end)
				end
			end
		end
		burnSaved[plr] = nil

		local char = plr.Character
		if char then
			for _, d in ipairs(char:GetDescendants()) do
				if d.Name == "PouFire" or d.Name == "PouFireLight" then
					d:Destroy()
				end
			end
		end
	end

	local function applyBurn(plr)
		clearBurn(plr)
		local char = plr.Character
		if not char then return end

		local saved = {}
		burnSaved[plr] = saved

		for _, d in ipairs(char:GetDescendants()) do
			if d:IsA("BasePart") and d.Name ~= "HumanoidRootPart" then
				table.insert(saved, { d, "Color", d.Color })
				d.Color = BLACK

				-- fogo nas partes do corpo
				if d.Parent == char then
					local fire = Instance.new("Fire")
					fire.Name = "PouFire"
					fire.Size = 6
					fire.Heat = 10
					fire.Color = Color3.fromRGB(255, 120, 0)
					fire.SecondaryColor = Color3.fromRGB(255, 40, 0)
					fire.Parent = d
				end
			elseif d:IsA("Shirt") or d:IsA("Pants") or d:IsA("ShirtGraphic") then
				table.insert(saved, { d, "Color3", d.Color3 })
				d.Color3 = BLACK
			elseif d:IsA("SpecialMesh") then
				table.insert(saved, { d, "VertexColor", d.VertexColor })
				d.VertexColor = Vector3.new(0, 0, 0)
			elseif d:IsA("SurfaceAppearance") then
				table.insert(saved, { d, "Color", d.Color })
				d.Color = BLACK
			end
		end

		local head = char:FindFirstChild("Head")
		if head then
			local light = Instance.new("PointLight")
			light.Name = "PouFireLight"
			light.Color = Color3.fromRGB(255, 110, 20)
			light.Range = 14
			light.Brightness = 2
			light.Parent = head
		end
	end

	-- se o jogador renascer (ou entrar no jogo) com a opção ligada, aplica de novo
	local burnGlobal = false
	local function hookBurnPlayer(plr)
		if EFFECTS_FOR_EVERYONE and burnGlobal then
			burnOn[plr] = true
		end
		plr.CharacterAppearanceLoaded:Connect(function()
			if burnOn[plr] then
				task.wait(0.2)
				if burnOn[plr] then
					applyBurn(plr)
				end
			end
		end)
	end
	for _, p in ipairs(Players:GetPlayers()) do
		hookBurnPlayer(p)
	end
	Players.PlayerAdded:Connect(hookBurnPlayer)

	burnRemote.OnServerEvent:Connect(function(plr, on)
		if typeof(on) ~= "boolean" then return end
		local now = os.clock()
		if lastBurn[plr] and now - lastBurn[plr] < 0.3 then return end
		lastBurn[plr] = now

		local targets = { plr }
		if EFFECTS_FOR_EVERYONE then
			burnGlobal = on
			targets = Players:GetPlayers()
		end
		for _, p in ipairs(targets) do
			if on then
				burnOn[p] = true
				applyBurn(p)
			else
				burnOn[p] = nil
				clearBurn(p)
			end
		end
	end)

	Players.PlayerRemoving:Connect(function(plr)
		burnOn[plr] = nil
		burnSaved[plr] = nil
		lastBurn[plr] = nil
	end)

	------------------------------------------------------------------
	-- Mostrar Imagem
	-- Quando alguém aperta o botão, a imagem aparece na tela de todos os jogadores.
	------------------------------------------------------------------
	local imageRemote = Instance.new("RemoteEvent")
	imageRemote.Name = "PouImage"
	imageRemote.Parent = ReplicatedStorage

	local lastImage = {}

	imageRemote.OnServerEvent:Connect(function(plr)
		local now = os.clock()
		if lastImage[plr] and now - lastImage[plr] < 2 then return end
		lastImage[plr] = now
		if EFFECTS_FOR_EVERYONE then
			imageRemote:FireAllClients()
		else
			imageRemote:FireClient(plr)
		end
	end)

	Players.PlayerRemoving:Connect(function(plr)
		lastImage[plr] = nil
	end)

	return
end

local player = Players.LocalPlayer

------------------------------------------------------------------
-- Configurações
------------------------------------------------------------------
local DEFAULT_SPEED = 16
local DEFAULT_JUMP = 50

local MAX_SPEED = 100
local MAX_FLY = 100
local MAX_JUMP = 200

local speedEnabled, noclipEnabled, flyEnabled, jumpEnabled = false, false, false, false
local currentSpeed = 50
local flySpeed = 50
local jumpPower = 100

-- Tema
local THEME = {
	bg = Color3.fromRGB(18, 18, 24),
	bar = Color3.fromRGB(26, 26, 36),
	card = Color3.fromRGB(28, 28, 40),
	stroke = Color3.fromRGB(52, 52, 70),
	accent = Color3.fromRGB(99, 102, 241),
	off = Color3.fromRGB(70, 70, 88),
	text = Color3.fromRGB(240, 240, 248),
	sub = Color3.fromRGB(150, 150, 172),
}

local function corner(obj, r)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, r)
	c.Parent = obj
	return c
end

local function stroke(obj, color, thickness)
	local s = Instance.new("UIStroke")
	s.Color = color
	s.Thickness = thickness or 1
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = obj
	return s
end

------------------------------------------------------------------
-- Sons dos botões
-- Troque os IDs aqui se quiser outros sons (deixe "" para desligar um som).
------------------------------------------------------------------
local SoundService = game:GetService("SoundService")
local SOUND_VOLUME = 0.5
local SOUNDS = {
	click = "rbxasset://sounds/clickfast.wav",           -- botões em geral
	on = "rbxasset://sounds/electronicpingshort.wav",    -- ligar uma função
	off = "rbxasset://sounds/snap.mp3",                  -- desligar uma função
	open = "rbxasset://sounds/electronicpingshort.wav",  -- abrir/fechar o Hub
}

local function playSound(kind)
	local id = SOUNDS[kind] or SOUNDS.click
	if not id or id == "" then return end
	local snd = Instance.new("Sound")
	snd.Name = "PouUiSound"
	snd.SoundId = id
	snd.Volume = SOUND_VOLUME
	snd.Parent = SoundService
	snd.Ended:Connect(function()
		snd:Destroy()
	end)
	snd:Play()
	task.delay(6, function()
		if snd.Parent then snd:Destroy() end
	end)
end

------------------------------------------------------------------
-- Key System
-- KEY_SYSTEM = true  -> mostra a tela de key antes do Hub abrir
-- KEY_SYSTEM = false -> sem tela de key, o Hub abre direto
------------------------------------------------------------------
local KEY_SYSTEM = true
local SCRIPT_KEY = "123pou"

if KEY_SYSTEM then
	local unlocked = false

	local keyGui = Instance.new("ScreenGui")
	keyGui.Name = "PouKey"
	keyGui.ResetOnSpawn = false
	keyGui.IgnoreGuiInset = true
	keyGui.DisplayOrder = 100
	keyGui.Parent = player:WaitForChild("PlayerGui")

	local dim = Instance.new("Frame")
	dim.Size = UDim2.new(1, 0, 1, 0)
	dim.BackgroundColor3 = Color3.new(0, 0, 0)
	dim.BackgroundTransparency = 1
	dim.BorderSizePixel = 0
	dim.Parent = keyGui

	local card = Instance.new("Frame")
	card.AnchorPoint = Vector2.new(0.5, 0.5)
	card.Position = UDim2.fromScale(0.5, 0.5)
	card.Size = UDim2.fromOffset(300, 244)
	card.BackgroundColor3 = THEME.bg
	card.BorderSizePixel = 0
	card.Parent = dim
	corner(card, 16)
	stroke(card, THEME.accent, 1.5)

	local cardScale = Instance.new("UIScale")
	cardScale.Scale = 0.8
	cardScale.Parent = card

	local icon = Instance.new("TextLabel")
	icon.Size = UDim2.fromOffset(48, 48)
	icon.AnchorPoint = Vector2.new(0.5, 0)
	icon.Position = UDim2.new(0.5, 0, 0, 18)
	icon.BackgroundColor3 = THEME.accent
	icon.Text = "🔑"
	icon.TextSize = 24
	icon.TextColor3 = Color3.new(1, 1, 1)
	icon.Font = Enum.Font.GothamBold
	icon.Parent = card
	corner(icon, 24)

	local keyTitle = Instance.new("TextLabel")
	keyTitle.Size = UDim2.new(1, 0, 0, 24)
	keyTitle.Position = UDim2.new(0, 0, 0, 74)
	keyTitle.BackgroundTransparency = 1
	keyTitle.Text = "POU HUB"
	keyTitle.TextColor3 = THEME.text
	keyTitle.Font = Enum.Font.GothamBold
	keyTitle.TextSize = 18
	keyTitle.Parent = card

	local keySub = Instance.new("TextLabel")
	keySub.Size = UDim2.new(1, 0, 0, 18)
	keySub.Position = UDim2.new(0, 0, 0, 98)
	keySub.BackgroundTransparency = 1
	keySub.Text = "Digite a key para continuar"
	keySub.TextColor3 = THEME.sub
	keySub.Font = Enum.Font.Gotham
	keySub.TextSize = 12
	keySub.Parent = card

	local keyBox = Instance.new("TextBox")
	keyBox.Size = UDim2.new(1, -40, 0, 38)
	keyBox.Position = UDim2.new(0, 20, 0, 128)
	keyBox.BackgroundColor3 = THEME.card
	keyBox.Text = ""
	keyBox.PlaceholderText = "Sua key aqui"
	keyBox.PlaceholderColor3 = THEME.sub
	keyBox.TextColor3 = THEME.text
	keyBox.Font = Enum.Font.GothamSemibold
	keyBox.TextSize = 14
	keyBox.ClearTextOnFocus = false
	keyBox.Parent = card
	corner(keyBox, 10)
	local keyBoxStroke = stroke(keyBox, THEME.stroke, 1)

	local keyBtn = Instance.new("TextButton")
	keyBtn.Size = UDim2.new(1, -40, 0, 38)
	keyBtn.Position = UDim2.new(0, 20, 0, 176)
	keyBtn.BackgroundColor3 = THEME.accent
	keyBtn.Text = "Verificar"
	keyBtn.TextColor3 = Color3.new(1, 1, 1)
	keyBtn.Font = Enum.Font.GothamBold
	keyBtn.TextSize = 14
	keyBtn.AutoButtonColor = true
	keyBtn.Parent = card
	corner(keyBtn, 10)

	local keyStatus = Instance.new("TextLabel")
	keyStatus.Size = UDim2.new(1, 0, 0, 16)
	keyStatus.Position = UDim2.new(0, 0, 0, 220)
	keyStatus.BackgroundTransparency = 1
	keyStatus.Text = ""
	keyStatus.TextColor3 = THEME.sub
	keyStatus.Font = Enum.Font.GothamMedium
	keyStatus.TextSize = 12
	keyStatus.Parent = card

	-- animação de entrada
	TweenService:Create(dim, TweenInfo.new(0.35), { BackgroundTransparency = 0.45 }):Play()
	TweenService:Create(cardScale, TweenInfo.new(0.4, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
		Scale = 1,
	}):Play()

	local checking = false
	local function checkKey()
		if checking or unlocked then return end
		local typed = string.lower((keyBox.Text:gsub("^%s+", ""):gsub("%s+$", "")))
		if typed == "" then return end
		checking = true

		if typed == string.lower(SCRIPT_KEY) then
			unlocked = true
			playSound("on")
			keyStatus.Text = "Key correta!"
			keyStatus.TextColor3 = Color3.fromRGB(80, 220, 110)
			keyBoxStroke.Color = Color3.fromRGB(80, 220, 110)
			task.wait(0.5)
			TweenService:Create(dim, TweenInfo.new(0.35), { BackgroundTransparency = 1 }):Play()
			local out = TweenService:Create(cardScale, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.In), {
				Scale = 0,
			})
			out:Play()
			out.Completed:Wait()
			keyGui:Destroy()
		else
			playSound("off")
			keyStatus.Text = "Key inválida"
			keyStatus.TextColor3 = Color3.fromRGB(255, 80, 80)
			keyBoxStroke.Color = Color3.fromRGB(255, 80, 80)
			keyBox.Text = ""
			-- tremidinha
			local base = card.Position
			for i = 1, 6 do
				local dx = (i % 2 == 0) and 8 or -8
				card.Position = UDim2.new(base.X.Scale, base.X.Offset + dx, base.Y.Scale, base.Y.Offset)
				task.wait(0.04)
			end
			card.Position = base
			task.wait(0.8)
			keyBoxStroke.Color = THEME.stroke
			keyStatus.Text = ""
			checking = false
		end
	end

	keyBtn.MouseButton1Click:Connect(function()
		playSound("click")
		task.spawn(checkKey)
	end)
	keyBox.FocusLost:Connect(function(enterPressed)
		if enterPressed then task.spawn(checkKey) end
	end)

	-- o Hub só continua depois da key certa
	while not unlocked do
		task.wait(0.1)
	end
	task.wait(0.4)
end

------------------------------------------------------------------
-- Idioma + salvar configurações
------------------------------------------------------------------
local HttpService = game:GetService("HttpService")
local SETTINGS_FILE = "PouHub_settings.json"

local EN = {
	["Velocidade"] = "Speed",
	["Fly"] = "Fly",
	["Super Pulo"] = "Super Jump",
	["Noclip"] = "Noclip",
	["Invisibilidade"] = "Invisibility",
	["Pulo Infinito"] = "Infinite Jump",
	["Gravidade"] = "Gravity",
	["Campo de Visão"] = "Field of View",
	["Câmera Livre"] = "Free Camera",
	["Sensibilidade da Câmera"] = "Camera Sensitivity",
	["Luz Total"] = "Full Bright",
	["Invencível"] = "Invincible",
	["Anti-AFK"] = "Anti-AFK",
	["Observar Jogador"] = "Spectate Player",
	["Nomes dos Jogadores"] = "Player Names",
	["ESP dos Jogadores"] = "Player ESP",
	["ESP: Cor do Time"] = "ESP: Team Color",
	["Cor do ESP"] = "ESP color",
	["Camisa no Céu"] = "Sky Shirt",
	["Fantasmas na Cabeça"] = "Head Ghosts",
	["Pele Preta em Chamas"] = "Black Burning Skin",
	["Vida dos Jogadores"] = "Player Health",
	["Tela RGB"] = "RGB Screen",
	["Mostrar Imagem"] = "Show Image",
	["Mostrar"] = "Show",
	["Teleporte"] = "Teleport",
	["Teleporte por Clique"] = "Click Teleport",
	["Sem Animação no Teleporte"] = "No Teleport Animation",
	["Cantos da Gui"] = "Gui Corners",
	["Transparência da Gui"] = "Gui Transparency",
	["Tamanho da Gui"] = "Gui Size",
	["Tamanho da Bolinha"] = "Bubble Size",
	["Cor do tema"] = "Theme color",
	["Fonte da Gui"] = "Gui font",
	["Idioma"] = "Language",
	["Padrão"] = "Default",
	["Salvar"] = "Save",
	["Nome do local"] = "Spot name",
	["Ir até jogador"] = "Go to player",
	["Ir"] = "Go",
	["Nenhum local salvo"] = "No saved spots",
	["Cheio"] = "Full",
	["Salvo!"] = "Saved!",
	["Não achei"] = "Not found",
	["Local"] = "Spot",
	["Nenhum jogador"] = "No players",
	["Cor própria: #FF8800 + Enter"] = "Custom color: #FF8800 + Enter",
	["Cor inválida (use #RRGGBB)"] = "Invalid color (use #RRGGBB)",
	["Arraste ou digite • RightShift abre/fecha"] = "Drag or type • RightShift opens/closes",
	["As opções invisibilidade, invencível, camisa no céu, fantasmas e pele em chamas não irão funcionar em outros jogos que não são o seu"] = "The invisibility, invincible, sky shirt, ghosts and burning skin options will not work in games that are not yours",
	["criado por Claude e Pou999kaka02"] = "created by Claude and Pou999kaka02",
}

local Settings = { features = {}, places = {} }
local restoring = true -- fica true até as configurações salvas serem aplicadas
local restoreQueue = {}
local lang = "pt"
local i18nList = {}
local langHooks = {}

local function tr(s)
	if lang == "en" then return EN[s] or s end
	return s
end

local function reg(obj, key, prop)
	prop = prop or "Text"
	i18nList[#i18nList + 1] = { obj = obj, key = key, prop = prop }
	obj[prop] = tr(key)
end

local function applyLanguage()
	for i = #i18nList, 1, -1 do
		local it = i18nList[i]
		if it.obj:IsDescendantOf(game) then
			it.obj[it.prop] = tr(it.key)
		else
			table.remove(i18nList, i)
		end
	end
	for _, h in ipairs(langHooks) do pcall(h) end
end

-- Salvar: usa arquivo (executores com writefile) ou o servidor (parte do servidor + DataStore)
local okEnv, genv = pcall(getfenv)
if not okEnv or type(genv) ~= "table" then genv = {} end
local wf, rf, isf = genv.writefile, genv.readfile, genv.isfile
local canFile = type(wf) == "function" and type(rf) == "function" and type(isf) == "function"
local saveRemote = nil

local function getSaveRemote(timeout)
	if saveRemote and saveRemote.Parent then return saveRemote end
	saveRemote = ReplicatedStorage:FindFirstChild("PouSave") or ReplicatedStorage:WaitForChild("PouSave", timeout or 0.1)
	return saveRemote
end

local function loadSettings()
	local raw
	if canFile then
		local ok, res = pcall(function()
			if isf(SETTINGS_FILE) then return rf(SETTINGS_FILE) end
		end)
		if ok then raw = res end
	else
		local r = getSaveRemote(2)
		if r then
			local ok, res = pcall(function() return r:InvokeServer("load") end)
			if ok and type(res) == "string" then raw = res end
		end
	end
	if type(raw) == "string" and raw ~= "" then
		local ok, data = pcall(function() return HttpService:JSONDecode(raw) end)
		if ok and type(data) == "table" then Settings = data end
	end
	if type(Settings.features) ~= "table" then Settings.features = {} end
	if type(Settings.places) ~= "table" then Settings.places = {} end
	lang = Settings.lang == "en" and "en" or "pt"
end
loadSettings()

local function writeSettings()
	local ok, json = pcall(function() return HttpService:JSONEncode(Settings) end)
	if not ok then return end
	if canFile then
		pcall(wf, SETTINGS_FILE, json)
	else
		local r = getSaveRemote(0.1)
		if r then
			task.spawn(function()
				pcall(function() r:InvokeServer("save", json) end)
			end)
		end
	end
end

local saveQueued = false
local function saveSoon()
	if restoring or saveQueued then return end
	saveQueued = true
	task.delay(2, function()
		saveQueued = false
		writeSettings()
	end)
end

------------------------------------------------------------------
-- GUI base
------------------------------------------------------------------
local gui = Instance.new("ScreenGui")
gui.Name = "PouHub"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.DisplayOrder = 10
gui.Parent = player:WaitForChild("PlayerGui")

local FULL_SIZE = UDim2.fromOffset(270, 350)

local frame = Instance.new("Frame")
frame.Size = FULL_SIZE
frame.Position = UDim2.new(0.5, -135, 0.5, -175)
frame.BackgroundColor3 = THEME.bg
frame.BorderSizePixel = 0
frame.ClipsDescendants = true
frame.Parent = gui
corner(frame, 14)
stroke(frame, THEME.stroke, 1.5)

-- Contêiner interno com UIScale (permite mudar o tamanho da Gui)
local content = Instance.new("Frame")
content.Name = "Content"
content.Size = FULL_SIZE
content.BackgroundTransparency = 1
content.BorderSizePixel = 0
content.Parent = frame
local guiScaleObj = Instance.new("UIScale")
guiScaleObj.Parent = content
local guiScale = 1

-- Barra de título
local titleBar = Instance.new("Frame")
titleBar.Size = UDim2.new(1, 0, 0, 40)
titleBar.BackgroundColor3 = THEME.bar
titleBar.BorderSizePixel = 0
titleBar.Parent = content
corner(titleBar, 14)

-- tampa os cantos de baixo da barra (deixa só os de cima arredondados)
local titlePatch = Instance.new("Frame")
titlePatch.Size = UDim2.new(1, 0, 0, 16)
titlePatch.Position = UDim2.new(0, 0, 1, -16)
titlePatch.BackgroundColor3 = THEME.bar
titlePatch.BorderSizePixel = 0
titlePatch.Parent = titleBar

local dot = Instance.new("Frame")
dot.Size = UDim2.fromOffset(10, 10)
dot.Position = UDim2.new(0, 14, 0.5, -5)
dot.BackgroundColor3 = THEME.accent
dot.BorderSizePixel = 0
dot.Parent = titleBar
corner(dot, 5)

local title = Instance.new("TextLabel")
title.Size = UDim2.new(1, -120, 1, 0)
title.Position = UDim2.new(0, 32, 0, 0)
title.BackgroundTransparency = 1
title.Text = "POU HUB"
title.TextXAlignment = Enum.TextXAlignment.Left
title.TextColor3 = THEME.text
title.Font = Enum.Font.GothamBold
title.TextSize = 14
title.Parent = titleBar

local statsLabel = Instance.new("TextLabel")
statsLabel.Size = UDim2.new(0, 100, 1, 0)
statsLabel.Position = UDim2.new(1, -108, 0, 0)
statsLabel.BackgroundTransparency = 1
statsLabel.Text = "-- FPS"
statsLabel.TextXAlignment = Enum.TextXAlignment.Right
statsLabel.TextColor3 = THEME.sub
statsLabel.Font = Enum.Font.GothamMedium
statsLabel.TextSize = 11
statsLabel.Parent = titleBar

-- Crédito (pequeno, entre o título e o FPS, mesma cor do texto "Arraste ou digite")
local credit = Instance.new("TextLabel")
credit.Name = "Credit"
credit.Size = UDim2.fromOffset(88, 32)
credit.Position = UDim2.fromOffset(98, 4)
credit.BackgroundTransparency = 1
reg(credit, "criado por Claude e Pou999kaka02")
credit.TextColor3 = THEME.sub
credit.Font = Enum.Font.Gotham
credit.TextWrapped = true
credit.TextScaled = true
credit.TextXAlignment = Enum.TextXAlignment.Center
credit.Parent = titleBar
local creditLimit = Instance.new("UITextSizeConstraint")
creditLimit.MaxTextSize = 9
creditLimit.MinTextSize = 5
creditLimit.Parent = credit

do
	local acc, frames = 0, 0
	RunService.RenderStepped:Connect(function(dt)
		acc += dt
		frames += 1
		if acc >= 0.5 then
			local fps = math.floor(frames / acc + 0.5)
			local ok, ping = pcall(function()
				return game:GetService("Stats").Network.ServerStatsItem["Data Ping"]:GetValue()
			end)
			statsLabel.Text = fps .. " FPS" .. (ok and (" · " .. math.floor(ping + 0.5) .. "ms") or "")
			acc, frames = 0, 0
		end
	end)
end

-- Área com rolagem (barra visível)
local scroll = Instance.new("ScrollingFrame")
scroll.Size = UDim2.new(1, 0, 1, -46)
scroll.Position = UDim2.new(0, 0, 0, 44)
scroll.BackgroundTransparency = 1
scroll.BorderSizePixel = 0
scroll.CanvasSize = UDim2.new(0, 0, 0, 0)
scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
scroll.ScrollingDirection = Enum.ScrollingDirection.Y
scroll.ScrollBarThickness = 5
scroll.ScrollBarImageColor3 = THEME.accent
scroll.ScrollBarImageTransparency = 0
scroll.Parent = content

local layout = Instance.new("UIListLayout")
layout.Padding = UDim.new(0, 8)
layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
layout.SortOrder = Enum.SortOrder.LayoutOrder
layout.Parent = scroll

local padding = Instance.new("UIPadding")
padding.PaddingTop = UDim.new(0, 4)
padding.PaddingBottom = UDim.new(0, 10)
padding.PaddingLeft = UDim.new(0, 8)
padding.PaddingRight = UDim.new(0, 8)
padding.Parent = scroll

local order = 0
local function nextOrder()
	order += 1
	return order
end

------------------------------------------------------------------
-- Criador de funções (cartão com switch + slider + caixa de texto)
------------------------------------------------------------------
local activeSlider = nil
local activeSliderInput = nil

-- Ajuda a seguir UM dedo (ou o mouse) específico, ignorando os outros dedos
local function inputMatches(started, input)
	if not started then return false end
	if started.UserInputType == Enum.UserInputType.Touch then
		return input == started
	end
	return input.UserInputType == Enum.UserInputType.MouseMovement
end
local function sameInput(started, ended)
	if not started then return false end
	if started == ended then return true end
	return started.UserInputType == Enum.UserInputType.MouseButton1
		and ended.UserInputType == Enum.UserInputType.MouseButton1
end
local TWEEN = TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

local function createFeature(name, cfg)
	local hasSlider = cfg.max ~= nil

	local card = Instance.new("Frame")
	card.Size = UDim2.new(1, -4, 0, hasSlider and 88 or 48)
	card.BackgroundColor3 = THEME.card
	card.BorderSizePixel = 0
	card.LayoutOrder = nextOrder()
	card.Parent = scroll
	corner(card, 10)
	stroke(card, THEME.stroke, 1)

	local label = Instance.new("TextLabel")
	label.Size = UDim2.new(1, -80, 0, 46)
	label.Position = UDim2.new(0, 14, 0, 0)
	label.BackgroundTransparency = 1
	reg(label, name)
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextColor3 = THEME.text
	label.Font = Enum.Font.GothamSemibold
	label.TextSize = 14
	label.Parent = card

	-- Switch
	local switch = Instance.new("TextButton")
	switch.Size = UDim2.fromOffset(44, 22)
	switch.Position = UDim2.new(1, -58, 0, 12)
	switch.BackgroundColor3 = THEME.off
	switch.Text = ""
	switch.AutoButtonColor = false
	switch.Parent = card
	corner(switch, 11)

	local knob = Instance.new("Frame")
	knob.Size = UDim2.fromOffset(18, 18)
	knob.Position = UDim2.new(0, 2, 0.5, -9)
	knob.BackgroundColor3 = Color3.new(1, 1, 1)
	knob.BorderSizePixel = 0
	knob.Parent = switch
	corner(knob, 9)

	local state = false
	local key = cfg.key or name
	local value = cfg.initial
	local function persist()
		if restoring then return end
		Settings.features[key] = { on = state, value = value }
		saveSoon()
	end
	local function setState(on)
		state = on
		TweenService:Create(switch, TWEEN, { BackgroundColor3 = on and THEME.accent or THEME.off }):Play()
		TweenService:Create(knob, TWEEN, {
			Position = on and UDim2.new(1, -20, 0.5, -9) or UDim2.new(0, 2, 0.5, -9),
		}):Play()
		cfg.onToggle(on)
		persist()
	end
	switch.MouseButton1Click:Connect(function()
		playSound(state and "off" or "on")
		setState(not state)
	end)

	if not hasSlider then
		restoreQueue[#restoreQueue + 1] = function()
			local sv = Settings.features[key]
			if type(sv) == "table" and sv.on == true then setState(true) end
		end
		return
	end

	-- Slider
	local minV = cfg.min or 0
	local span = math.max(cfg.max - minV, 1)
	local hit = Instance.new("TextButton")
	hit.Size = UDim2.new(1, -90, 0, 26)
	hit.Position = UDim2.new(0, 14, 0, 50)
	hit.BackgroundTransparency = 1
	hit.Text = ""
	hit.AutoButtonColor = false
	hit.Parent = card

	local track = Instance.new("Frame")
	track.Size = UDim2.new(1, 0, 0, 6)
	track.Position = UDim2.new(0, 0, 0.5, -3)
	track.BackgroundColor3 = THEME.off
	track.BorderSizePixel = 0
	track.Parent = hit
	corner(track, 3)

	local fill = Instance.new("Frame")
	fill.Size = UDim2.new((value - minV) / span, 0, 1, 0)
	fill.BackgroundColor3 = THEME.accent
	fill.BorderSizePixel = 0
	fill.Parent = track
	corner(fill, 3)

	local thumb = Instance.new("Frame")
	thumb.Size = UDim2.fromOffset(14, 14)
	thumb.AnchorPoint = Vector2.new(0.5, 0.5)
	thumb.Position = UDim2.new((value - minV) / span, 0, 0.5, 0)
	thumb.BackgroundColor3 = Color3.new(1, 1, 1)
	thumb.BorderSizePixel = 0
	thumb.ZIndex = 2
	thumb.Parent = hit
	corner(thumb, 7)

	-- Caixa para digitar o valor com o teclado
	local box = Instance.new("TextBox")
	box.Size = UDim2.fromOffset(52, 26)
	box.Position = UDim2.new(1, -66, 0, 50)
	box.BackgroundColor3 = THEME.bg
	box.Text = tostring(value)
	box.TextColor3 = THEME.text
	box.PlaceholderText = "0"
	box.PlaceholderColor3 = THEME.sub
	box.Font = Enum.Font.GothamBold
	box.TextSize = 13
	box.ClearTextOnFocus = false
	box.Parent = card
	corner(box, 6)
	stroke(box, THEME.stroke, 1)

	local function setValue(v, fire)
		v = math.clamp(math.floor(v + 0.5), minV, cfg.max)
		value = v
		local rel = (v - minV) / span
		fill.Size = UDim2.new(rel, 0, 1, 0)
		thumb.Position = UDim2.new(rel, 0, 0.5, 0)
		box.Text = tostring(v)
		if fire then
			cfg.onChange(v)
			persist()
		end
	end

	local function updateFromX(x)
		local rel = math.clamp((x - track.AbsolutePosition.X) / track.AbsoluteSize.X, 0, 1)
		setValue(minV + rel * span, true)
	end

	hit.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch then
			activeSlider = updateFromX
			activeSliderInput = input
			scroll.ScrollingEnabled = false
			updateFromX(input.Position.X)
		end
	end)

	box.FocusLost:Connect(function()
		local n = tonumber(box.Text)
		if n then
			setValue(n, true)
		else
			setValue(value, false)
		end
	end)

	restoreQueue[#restoreQueue + 1] = function()
		local sv = Settings.features[key]
		if type(sv) ~= "table" then return end
		if type(sv.value) == "number" then setValue(sv.value, true) end
		if sv.on == true then setState(true) end
	end
end

------------------------------------------------------------------
-- Helpers
------------------------------------------------------------------
local function getHumanoid()
	local char = player.Character
	return char and char:FindFirstChildOfClass("Humanoid")
end

local function applySpeed()
	local hum = getHumanoid()
	if hum then
		hum.WalkSpeed = speedEnabled and currentSpeed or DEFAULT_SPEED
	end
end

local function applyJump()
	local hum = getHumanoid()
	if hum then
		hum.UseJumpPower = true
		hum.JumpPower = jumpEnabled and jumpPower or DEFAULT_JUMP
	end
end

------------------------------------------------------------------
-- Fly
------------------------------------------------------------------
local flyVelocity, flyGyro

local function stopFly()
	if flyVelocity then flyVelocity:Destroy() flyVelocity = nil end
	if flyGyro then flyGyro:Destroy() flyGyro = nil end
	local hum = getHumanoid()
	if hum then hum.PlatformStand = false end
end

local function startFly()
	local char = player.Character
	local hum = getHumanoid()
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if not (hum and root) then return end

	stopFly()
	hum.PlatformStand = true

	flyVelocity = Instance.new("BodyVelocity")
	flyVelocity.MaxForce = Vector3.new(1e9, 1e9, 1e9)
	flyVelocity.Velocity = Vector3.zero
	flyVelocity.Parent = root

	flyGyro = Instance.new("BodyGyro")
	flyGyro.MaxTorque = Vector3.new(1e9, 1e9, 1e9)
	flyGyro.P = 9e4
	flyGyro.CFrame = workspace.CurrentCamera.CFrame
	flyGyro.Parent = root
end

RunService.RenderStepped:Connect(function()
	if not flyEnabled or not flyVelocity or not flyGyro then return end
	local hum = getHumanoid()
	if not hum then return end

	local cam = workspace.CurrentCamera
	local look = cam.CFrame.LookVector
	local flatLook = Vector3.new(look.X, 0, look.Z)
	if flatLook.Magnitude < 0.01 then flatLook = Vector3.new(0, 0, -1) end
	flatLook = flatLook.Unit
	local flatRight = Vector3.new(-flatLook.Z, 0, flatLook.X)

	local md = hum.MoveDirection
	local forward = md:Dot(flatLook)
	local right = md:Dot(flatRight)

	flyVelocity.Velocity = (cam.CFrame.LookVector * forward + cam.CFrame.RightVector * right) * flySpeed
	flyGyro.CFrame = cam.CFrame
end)

------------------------------------------------------------------
-- Noclip
------------------------------------------------------------------
local originalCollide = {}

local function restoreCollision()
	for part, original in pairs(originalCollide) do
		if part and part.Parent then
			part.CanCollide = original
		end
	end
	originalCollide = {}
end

RunService.Stepped:Connect(function()
	if noclipEnabled then
		local char = player.Character
		if char then
			for _, part in ipairs(char:GetDescendants()) do
				if part:IsA("BasePart") and part.CanCollide then
					if originalCollide[part] == nil then
						originalCollide[part] = true
					end
					part.CanCollide = false
				end
			end
		end
	end
end)

------------------------------------------------------------------
-- Invisibilidade
-- Os outros jogadores veem você invisível (precisa da parte do servidor deste arquivo).
-- Para você, o personagem fica um pouco transparente.
------------------------------------------------------------------
local INVIS_SELF = 0.5
local invisEnabled = false
local invisRemote = nil
local invisOriginal = {}

task.spawn(function()
	invisRemote = ReplicatedStorage:WaitForChild("PouInvisible", 5)
end)

local function isInvisPart(d)
	return (d:IsA("BasePart") and d.Name ~= "HumanoidRootPart") or d:IsA("Decal")
end

local function captureOriginals()
	invisOriginal = {}
	local char = player.Character
	if not char then return end
	for _, d in ipairs(char:GetDescendants()) do
		if isInvisPart(d) then
			invisOriginal[d] = d.Transparency
		end
	end
end

local function restoreSelf()
	for d, original in pairs(invisOriginal) do
		if d and d.Parent then
			d.Transparency = original
		end
	end
	invisOriginal = {}
	local char = player.Character
	if char then
		for _, d in ipairs(char:GetDescendants()) do
			if isInvisPart(d) and d.Transparency >= 0.99 then
				d.Transparency = 0
			end
		end
	end
end

RunService.RenderStepped:Connect(function()
	if not invisEnabled then return end
	local char = player.Character
	if not char then return end
	for _, d in ipairs(char:GetDescendants()) do
		if isInvisPart(d) and d.Transparency ~= INVIS_SELF then
			d.Transparency = INVIS_SELF
		end
	end
end)

------------------------------------------------------------------
-- Cartões do Hub
------------------------------------------------------------------
createFeature("Velocidade", {
	max = MAX_SPEED,
	initial = currentSpeed,
	onToggle = function(on)
		speedEnabled = on
		applySpeed()
	end,
	onChange = function(v)
		currentSpeed = v
		applySpeed()
	end,
})

createFeature("Fly", {
	max = MAX_FLY,
	initial = flySpeed,
	onToggle = function(on)
		flyEnabled = on
		if on then startFly() else stopFly() end
	end,
	onChange = function(v)
		flySpeed = v
	end,
})

createFeature("Super Pulo", {
	max = MAX_JUMP,
	initial = jumpPower,
	onToggle = function(on)
		jumpEnabled = on
		applyJump()
	end,
	onChange = function(v)
		jumpPower = v
		applyJump()
	end,
})

createFeature("Noclip", {
	onToggle = function(on)
		noclipEnabled = on
		if not on then restoreCollision() end
	end,
})

createFeature("Invisibilidade", {
	onToggle = function(on)
		invisEnabled = on
		if on then
			captureOriginals()
		end
		if invisRemote then
			invisRemote:FireServer(on)
		end
		if not on then
			restoreSelf()
		end
	end,
})

------------------------------------------------------------------
-- Extras: pulo infinito, gravidade, FOV, freecam, luz total, invencível
------------------------------------------------------------------
local Lighting = game:GetService("Lighting")

local function getRootPart()
	local char = player.Character
	return char and char:FindFirstChild("HumanoidRootPart")
end

-- Pulo infinito
local infJumpEnabled = false
UserInputService.JumpRequest:Connect(function()
	if infJumpEnabled then
		local hum = getHumanoid()
		if hum then
			hum:ChangeState(Enum.HumanoidStateType.Jumping)
		end
	end
end)
createFeature("Pulo Infinito", {
	onToggle = function(on)
		infJumpEnabled = on
	end,
})

-- Gravidade (0 a 200)
local DEFAULT_GRAVITY = workspace.Gravity
local gravityEnabled, gravityValue = false, 100
createFeature("Gravidade", {
	max = 200,
	initial = gravityValue,
	onToggle = function(on)
		gravityEnabled = on
		workspace.Gravity = on and gravityValue or DEFAULT_GRAVITY
	end,
	onChange = function(v)
		gravityValue = v
		if gravityEnabled then
			workspace.Gravity = v
		end
	end,
})

-- Campo de visão (FOV)
local fovEnabled, fovValue, fovOriginal = false, 90, 70
createFeature("Campo de Visão", {
	max = 120,
	initial = fovValue,
	onToggle = function(on)
		local cam = workspace.CurrentCamera
		if on then
			fovOriginal = cam.FieldOfView
		end
		fovEnabled = on
		if not on then
			cam.FieldOfView = fovOriginal
		end
	end,
	onChange = function(v)
		fovValue = math.max(v, 1)
	end,
})
RunService.RenderStepped:Connect(function()
	if fovEnabled then
		workspace.CurrentCamera.FieldOfView = fovValue
	end
end)

-- Câmera livre (freecam)
local freecamEnabled, freecamSpeed = false, 40
local fcYaw, fcPitch, fcPos = 0, 0, Vector3.zero
local rightHeld = false
local FC_SENS = 0.004
local fcSensMul = 1
local camTouches = {} -- dedos que começaram fora de qualquer botão/joystick

local function startFreecam()
	local cam = workspace.CurrentCamera
	local look = cam.CFrame.LookVector
	fcYaw = math.atan2(-look.X, -look.Z)
	fcPitch = math.asin(math.clamp(look.Y, -1, 1))
	fcPos = cam.CFrame.Position
	cam.CameraType = Enum.CameraType.Scriptable
	local root = getRootPart()
	if root then root.Anchored = true end
end

local function stopFreecam()
	local cam = workspace.CurrentCamera
	cam.CameraType = Enum.CameraType.Custom
	UserInputService.MouseBehavior = Enum.MouseBehavior.Default
	table.clear(camTouches)
	local hum = getHumanoid()
	if hum then cam.CameraSubject = hum end
	local root = getRootPart()
	if root then root.Anchored = false end
end

createFeature("Câmera Livre", {
	max = 100,
	initial = freecamSpeed,
	onToggle = function(on)
		freecamEnabled = on
		if on then startFreecam() else stopFreecam() end
	end,
	onChange = function(v)
		freecamSpeed = v
	end,
})

local fcSensOn, fcSensVal = false, 100
createFeature("Sensibilidade da Câmera", {
	min = 10,
	max = 300,
	initial = fcSensVal,
	onToggle = function(on)
		fcSensOn = on
		fcSensMul = on and fcSensVal / 100 or 1
	end,
	onChange = function(v)
		fcSensVal = v
		if fcSensOn then fcSensMul = v / 100 end
	end,
})

UserInputService.InputBegan:Connect(function(input, gp)
	if input.UserInputType == Enum.UserInputType.MouseButton2 then rightHeld = true end
	-- Só vira "dedo da câmera" se tocou numa área livre (não no joystick, nem na Gui, nem na bolinha)
	if input.UserInputType == Enum.UserInputType.Touch and not gp then
		camTouches[input] = true
	end
end)
UserInputService.InputEnded:Connect(function(input)
	camTouches[input] = nil
	if input.UserInputType == Enum.UserInputType.MouseButton2 then
		rightHeld = false
		if freecamEnabled then
			UserInputService.MouseBehavior = Enum.MouseBehavior.Default
		end
	end
end)
-- Toque (celular): só os dedos livres giram a câmera (o dedo do joystick não mexe mais nela)
UserInputService.InputChanged:Connect(function(input)
	if not freecamEnabled then return end
	if input.UserInputType == Enum.UserInputType.Touch and camTouches[input] then
		fcYaw -= input.Delta.X * 0.005 * fcSensMul
		fcPitch = math.clamp(fcPitch - input.Delta.Y * 0.005 * fcSensMul, -1.5, 1.5)
	end
end)

RunService.RenderStepped:Connect(function(dt)
	if not freecamEnabled then return end
	local cam = workspace.CurrentCamera
	if cam.CameraType ~= Enum.CameraType.Scriptable then
		cam.CameraType = Enum.CameraType.Scriptable
	end
	-- Mouse (PC): segure o botão DIREITO e mexa o mouse.
	-- O cursor fica travado no lugar, então dá para girar para qualquer lado sem limite.
	if rightHeld then
		UserInputService.MouseBehavior = Enum.MouseBehavior.LockCurrentPosition
		local d = UserInputService:GetMouseDelta()
		fcYaw -= d.X * FC_SENS * fcSensMul
		fcPitch = math.clamp(fcPitch - d.Y * FC_SENS * fcSensMul, -1.5, 1.5)
	end

	local orientation = CFrame.fromOrientation(fcPitch, fcYaw, 0)
	local move = Vector3.zero

	local hum = getHumanoid()
	if hum then
		local md = hum.MoveDirection
		local look = orientation.LookVector
		local flatLook = Vector3.new(look.X, 0, look.Z)
		if flatLook.Magnitude < 0.01 then flatLook = Vector3.new(0, 0, -1) end
		flatLook = flatLook.Unit
		local flatRight = Vector3.new(-flatLook.Z, 0, flatLook.X)
		local forward = md:Dot(flatLook)
		local right = md:Dot(flatRight)
		move = orientation.LookVector * forward + orientation.RightVector * right
	end
	if UserInputService:IsKeyDown(Enum.KeyCode.E) then move += Vector3.new(0, 1, 0) end
	if UserInputService:IsKeyDown(Enum.KeyCode.Q) then move -= Vector3.new(0, 1, 0) end

	fcPos += move * freecamSpeed * dt
	cam.CFrame = CFrame.new(fcPos) * orientation
end)

-- Luz total (fullbright)
local fullbrightOriginal = nil
createFeature("Luz Total", {
	onToggle = function(on)
		if on then
			fullbrightOriginal = {
				Brightness = Lighting.Brightness,
				ClockTime = Lighting.ClockTime,
				FogEnd = Lighting.FogEnd,
				GlobalShadows = Lighting.GlobalShadows,
				Ambient = Lighting.Ambient,
				OutdoorAmbient = Lighting.OutdoorAmbient,
			}
			Lighting.Brightness = 2
			Lighting.ClockTime = 14
			Lighting.FogEnd = 1e6
			Lighting.GlobalShadows = false
			Lighting.Ambient = Color3.fromRGB(180, 180, 180)
			Lighting.OutdoorAmbient = Color3.fromRGB(180, 180, 180)
		elseif fullbrightOriginal then
			for k, v in pairs(fullbrightOriginal) do
				Lighting[k] = v
			end
			fullbrightOriginal = nil
		end
	end,
})

-- Invencível (precisa da parte do servidor deste arquivo)
local godEnabled = false
local godRemote = nil
task.spawn(function()
	godRemote = ReplicatedStorage:WaitForChild("PouGod", 5)
end)
createFeature("Invencível", {
	onToggle = function(on)
		godEnabled = on
		if godRemote then
			godRemote:FireServer(on)
		end
	end,
})

------------------------------------------------------------------
-- Anti-AFK
------------------------------------------------------------------
do
	local afkConn = nil
	local okVU, VirtualUser = pcall(function() return game:GetService("VirtualUser") end)
	createFeature("Anti-AFK", {
		onToggle = function(on)
			if afkConn then
				afkConn:Disconnect()
				afkConn = nil
			end
			if on and okVU then
				afkConn = player.Idled:Connect(function()
					pcall(function()
						VirtualUser:CaptureController()
						VirtualUser:ClickButton2(Vector2.new(0, 0))
					end)
				end)
			end
		end,
	})
end

------------------------------------------------------------------
-- Observar jogador
------------------------------------------------------------------
do
	local specOn = false
	local specTarget = nil
	local specLabel = nil

	local function candidates()
		local list = {}
		for _, p in ipairs(Players:GetPlayers()) do
			if p ~= player then list[#list + 1] = p end
		end
		table.sort(list, function(a, b)
			return string.lower(a.Name) < string.lower(b.Name)
		end)
		return list
	end

	local function refreshSpecLabel()
		if not specLabel then return end
		if specTarget and specTarget.Parent == Players then
			specLabel.Text = specTarget.DisplayName .. " (@" .. specTarget.Name .. ")"
		else
			specLabel.Text = tr("Nenhum jogador")
		end
	end

	local function restoreOwnCamera()
		if freecamEnabled then return end
		local cam = workspace.CurrentCamera
		local hum = getHumanoid()
		if hum then cam.CameraSubject = hum end
		cam.CameraType = Enum.CameraType.Custom
	end

	local function cycle(dir)
		local list = candidates()
		if #list == 0 then
			specTarget = nil
		else
			local idx = specTarget and table.find(list, specTarget)
			if not idx then
				specTarget = list[dir > 0 and 1 or #list]
			else
				specTarget = list[((idx - 1 + dir) % #list) + 1]
			end
		end
		refreshSpecLabel()
	end

	createFeature("Observar Jogador", {
		onToggle = function(on)
			specOn = on
			if on then
				if not (specTarget and specTarget.Parent == Players) then
					specTarget = candidates()[1]
				end
				refreshSpecLabel()
			else
				restoreOwnCamera()
			end
		end,
	})

	local specCard = Instance.new("Frame")
	specCard.Size = UDim2.new(1, -4, 0, 44)
	specCard.BackgroundColor3 = THEME.card
	specCard.BorderSizePixel = 0
	specCard.LayoutOrder = nextOrder()
	specCard.Parent = scroll
	corner(specCard, 10)
	stroke(specCard, THEME.stroke, 1)

	local function arrow(text, x)
		local b = Instance.new("TextButton")
		b.Size = UDim2.fromOffset(34, 28)
		b.Position = UDim2.new(x, x == 0 and 8 or -42, 0, 8)
		b.BackgroundColor3 = THEME.accent
		b.Text = text
		b.TextColor3 = THEME.text
		b.Font = Enum.Font.GothamBold
		b.TextSize = 14
		b.AutoButtonColor = true
		b.Parent = specCard
		corner(b, 8)
		return b
	end
	local prevBtn = arrow("◀", 0)
	local nextBtn = arrow("▶", 1)

	specLabel = Instance.new("TextLabel")
	specLabel.Size = UDim2.new(1, -96, 1, 0)
	specLabel.Position = UDim2.new(0, 48, 0, 0)
	specLabel.BackgroundTransparency = 1
	specLabel.TextColor3 = THEME.text
	specLabel.Font = Enum.Font.GothamSemibold
	specLabel.TextSize = 12
	specLabel.TextTruncate = Enum.TextTruncate.AtEnd
	specLabel.Parent = specCard
	refreshSpecLabel()

	prevBtn.MouseButton1Click:Connect(function() playSound("click") cycle(-1) end)
	nextBtn.MouseButton1Click:Connect(function() playSound("click") cycle(1) end)
	langHooks[#langHooks + 1] = refreshSpecLabel

	Players.PlayerRemoving:Connect(function(p)
		if p == specTarget then
			specTarget = nil
			refreshSpecLabel()
			if specOn then restoreOwnCamera() end
		end
	end)

	RunService.RenderStepped:Connect(function()
		if not specOn or freecamEnabled then return end
		local cam = workspace.CurrentCamera
		local ch = specTarget and specTarget.Character
		local hum = ch and ch:FindFirstChildOfClass("Humanoid")
		if hum then
			if cam.CameraType ~= Enum.CameraType.Custom then
				cam.CameraType = Enum.CameraType.Custom
			end
			if cam.CameraSubject ~= hum then
				cam.CameraSubject = hum
			end
		end
	end)
end

------------------------------------------------------------------
-- Nomes e vida dos jogadores
------------------------------------------------------------------
do
	local showNames, showHealth = false, false
	local showEsp, useTeam = false, false
	local espColor = Color3.fromRGB(255, 70, 70)
	local espData = {} -- [player] = { gui, name, back, fill, hpText }

	local function removeEsp(plr)
		local e = espData[plr]
		if e then
			if e.gui then e.gui:Destroy() end
			espData[plr] = nil
		end
	end

	local function makeEsp(plr)
		removeEsp(plr)
		local char = plr.Character
		local head = char and char:FindFirstChild("Head")
		if not head then return end

		local bb = Instance.new("BillboardGui")
		bb.Name = "PouESP"
		bb.Adornee = head
		bb.AlwaysOnTop = true
		bb.Size = UDim2.fromOffset(140, 46)
		bb.StudsOffset = Vector3.new(0, 2.8, 0)
		bb.MaxDistance = 3000
		bb.Parent = head

		local hl = Instance.new("Highlight")
		hl.Name = "PouHL"
		hl.Adornee = char
		hl.FillTransparency = 0.65
		hl.OutlineTransparency = 0
		hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
		hl.Enabled = false
		hl.Parent = bb

		local nameL = Instance.new("TextLabel")
		nameL.Size = UDim2.new(1, 0, 0, 16)
		nameL.BackgroundTransparency = 1
		nameL.TextColor3 = Color3.new(1, 1, 1)
		nameL.Font = Enum.Font.GothamBold
		nameL.TextSize = 14
		nameL.TextStrokeTransparency = 0.35
		nameL.Text = plr.DisplayName
		nameL.Parent = bb

		local back = Instance.new("Frame")
		back.Size = UDim2.fromOffset(100, 7)
		back.Position = UDim2.new(0.5, -50, 0, 20)
		back.BackgroundColor3 = Color3.fromRGB(20, 20, 20)
		back.BackgroundTransparency = 0.2
		back.BorderSizePixel = 0
		back.Parent = bb
		corner(back, 4)
		stroke(back, Color3.new(0, 0, 0), 1)

		local fill = Instance.new("Frame")
		fill.Size = UDim2.new(1, 0, 1, 0)
		fill.BackgroundColor3 = Color3.fromRGB(80, 220, 110)
		fill.BorderSizePixel = 0
		fill.Parent = back
		corner(fill, 4)

		local hpT = Instance.new("TextLabel")
		hpT.Size = UDim2.new(1, 0, 0, 14)
		hpT.Position = UDim2.new(0, 0, 0, 29)
		hpT.BackgroundTransparency = 1
		hpT.TextColor3 = Color3.new(1, 1, 1)
		hpT.Font = Enum.Font.GothamSemibold
		hpT.TextSize = 12
		hpT.TextStrokeTransparency = 0.35
		hpT.Text = ""
		hpT.Parent = bb

		espData[plr] = { gui = bb, hl = hl, name = nameL, back = back, fill = fill, hpText = hpT }
	end

	local function updateEsp(plr, e)
		local col = espColor
		if useTeam and plr.Team then col = plr.TeamColor.Color end
		e.hl.Enabled = showEsp
		if showEsp then
			e.hl.FillColor = col
			e.hl.OutlineColor = col
		end

		local any = showNames or showHealth
		e.gui.Enabled = any
		if not any then return end

		local hum = plr.Character and plr.Character:FindFirstChildOfClass("Humanoid")

		e.name.TextColor3 = showEsp and col or Color3.new(1, 1, 1)
		e.name.Visible = showNames
		if showNames then
			local dist = ""
			local head = e.gui.Adornee
			if head then
				local d = (workspace.CurrentCamera.CFrame.Position - head.Position).Magnitude
				dist = " [" .. math.floor(d + 0.5) .. "m]"
			end
			e.name.Text = plr.DisplayName .. dist
		end

		local showBar = showHealth and hum ~= nil
		e.back.Visible = showBar
		e.hpText.Visible = showBar
		if showBar then
			local mh = math.max(hum.MaxHealth, 1)
			local ratio = math.clamp(hum.Health / mh, 0, 1)
			e.fill.Size = UDim2.new(ratio, 0, 1, 0)
			e.fill.BackgroundColor3 = Color3.fromRGB(255, 70, 70):Lerp(Color3.fromRGB(80, 220, 110), ratio)
			e.hpText.Text = math.floor(hum.Health + 0.5) .. "/" .. math.floor(mh + 0.5)
		end

		-- sem o nome, a barra sobe
		local y = showNames and 20 or 0
		e.back.Position = UDim2.new(0.5, -50, 0, y)
		e.hpText.Position = UDim2.new(0, 0, 0, y + 9)
	end

	local acc = 0
	RunService.Heartbeat:Connect(function(dt)
		acc += dt
		if acc < 0.12 then return end
		acc = 0
		local any = showNames or showHealth or showEsp
		for _, plr in ipairs(Players:GetPlayers()) do
			if plr ~= player then
				local e = espData[plr]
				if any then
					local head = plr.Character and plr.Character:FindFirstChild("Head")
					if not e or not e.gui.Parent or e.gui.Adornee ~= head then
						makeEsp(plr)
						e = espData[plr]
					end
					if e then updateEsp(plr, e) end
				elseif e then
					removeEsp(plr)
				end
			end
		end
	end)

	Players.PlayerRemoving:Connect(removeEsp)

	createFeature("ESP dos Jogadores", {
		onToggle = function(on)
			showEsp = on
		end,
	})
	createFeature("Nomes dos Jogadores", {
		onToggle = function(on)
			showNames = on
		end,
	})
	createFeature("Vida dos Jogadores", {
		onToggle = function(on)
			showHealth = on
		end,
	})
	createFeature("ESP: Cor do Time", {
		onToggle = function(on)
			useTeam = on
		end,
	})

	-- Cor do ESP (cores prontas + cor própria em hex)
	local colorCard = Instance.new("Frame")
	colorCard.Size = UDim2.new(1, -4, 0, 120)
	colorCard.BackgroundColor3 = THEME.card
	colorCard.BorderSizePixel = 0
	colorCard.LayoutOrder = nextOrder()
	colorCard.Parent = scroll
	corner(colorCard, 10)
	stroke(colorCard, THEME.stroke, 1)

	local colorLabel = Instance.new("TextLabel")
	colorLabel.Size = UDim2.new(1, -28, 0, 22)
	colorLabel.Position = UDim2.new(0, 14, 0, 8)
	colorLabel.BackgroundTransparency = 1
	colorLabel.TextXAlignment = Enum.TextXAlignment.Left
	colorLabel.TextColor3 = THEME.text
	colorLabel.Font = Enum.Font.GothamSemibold
	colorLabel.TextSize = 14
	colorLabel.Parent = colorCard
	reg(colorLabel, "Cor do ESP")

	local espPalette = {
		Color3.fromRGB(255, 70, 70),
		Color3.fromRGB(255, 150, 50),
		Color3.fromRGB(250, 220, 60),
		Color3.fromRGB(80, 220, 110),
		Color3.fromRGB(60, 200, 255),
		Color3.fromRGB(180, 100, 255),
	}
	local espSwatches = {}
	local function refreshEspSel()
		for _, s in ipairs(espSwatches) do
			s.stroke.Transparency = (s.color == espColor) and 0 or 1
		end
	end
	local function setEspColor(c)
		espColor = c
		Settings.espColor = {
			math.floor(c.R * 255 + 0.5),
			math.floor(c.G * 255 + 0.5),
			math.floor(c.B * 255 + 0.5),
		}
		saveSoon()
		refreshEspSel()
	end

	for i, c in ipairs(espPalette) do
		local b = Instance.new("TextButton")
		b.Size = UDim2.fromOffset(30, 30)
		b.Position = UDim2.new(0, 14 + (i - 1) * 39, 0, 36)
		b.BackgroundColor3 = c
		b.Text = ""
		b.AutoButtonColor = true
		b.Parent = colorCard
		b:SetAttribute("NoRecolor", true)
		corner(b, 15)
		local st = stroke(b, Color3.new(1, 1, 1), 2)
		st.Transparency = 1
		espSwatches[#espSwatches + 1] = { color = c, stroke = st }
		b.MouseButton1Click:Connect(function()
			playSound("click")
			setEspColor(c)
		end)
	end

	local espHex = Instance.new("TextBox")
	espHex.Size = UDim2.new(1, -24, 0, 30)
	espHex.Position = UDim2.new(0, 12, 0, 76)
	espHex.BackgroundColor3 = THEME.bg
	espHex.Text = ""
	espHex.PlaceholderColor3 = THEME.sub
	espHex.TextColor3 = THEME.text
	espHex.Font = Enum.Font.Gotham
	espHex.TextSize = 12
	espHex.ClearTextOnFocus = false
	espHex.Parent = colorCard
	espHex:SetAttribute("NoRecolor", true)
	corner(espHex, 8)
	stroke(espHex, THEME.stroke, 1)
	reg(espHex, "Cor própria: #FF8800 + Enter", "PlaceholderText")

	espHex.FocusLost:Connect(function()
		local txt = espHex.Text:gsub("%s", "")
		if txt == "" then return end
		local ok, c = pcall(Color3.fromHex, txt)
		if ok and typeof(c) == "Color3" then
			setEspColor(c)
		else
			espHex.PlaceholderText = tr("Cor inválida (use #RRGGBB)")
		end
		espHex.Text = ""
	end)

	refreshEspSel()
	restoreQueue[#restoreQueue + 1] = function()
		local a = Settings.espColor
		if type(a) == "table" and type(a[1]) == "number" and type(a[2]) == "number" and type(a[3]) == "number" then
			espColor = Color3.fromRGB(a[1], a[2], a[3])
			refreshEspSel()
		end
	end
end

------------------------------------------------------------------
-- Camisa no céu (precisa da parte do servidor deste arquivo)
------------------------------------------------------------------
local shirtEnabled = false
local shirtRemote = nil
task.spawn(function()
	shirtRemote = ReplicatedStorage:WaitForChild("PouShirtSky", 5)
end)
createFeature("Camisa no Céu", {
	onToggle = function(on)
		shirtEnabled = on
		if shirtRemote then
			shirtRemote:FireServer(on)
		end
	end,
})

------------------------------------------------------------------
-- Fantasmas na Cabeça (precisa da parte do servidor deste arquivo para todos verem)
-- Imagens pequenas aparecem atrás da cabeça, ficam no mundo (então
-- ficam para trás quando o jogador anda), flutuam para cima e somem.
-- Quem liga a opção ganha o atributo "PouGhosts" (replicado pelo servidor)
-- e todos os clientes desenham o efeito nesse jogador.
------------------------------------------------------------------
do
	local GHOST_DECAL_ID = 1847902752

	local INCLUDE_SELF = true      -- também aparece atrás da sua cabeça
	local SPAWN_INTERVAL = 0.1     -- segundos entre cada rodada de imagens
	local EXTRA_WHEN_MOVING = 2    -- imagens extras por rodada quando anda
	local MAX_PER_PLAYER = 40      -- limite de imagens ao mesmo tempo por jogador
	local SIZE_MIN, SIZE_MAX = 0.8, 1.4
	local RISE_MIN, RISE_MAX = 3.5, 6
	local LIFETIME_MIN, LIFETIME_MAX = 1.8, 3
	local MAX_DISTANCE = 150

	local ghostImage = "rbxthumb://type=Asset&id=" .. GHOST_DECAL_ID .. "&w=420&h=420"
	local ghostRng = Random.new()
	local ghostList = {} -- [player] = { [part] = true }
	local ghostCount = {} -- [player] = quantidade
	local ghostAcc = 0

	local ghostFolder = workspace:FindFirstChild("PouGhostFolder")
	if not ghostFolder then
		ghostFolder = Instance.new("Folder")
		ghostFolder.Name = "PouGhostFolder"
		ghostFolder.Parent = workspace
	end

	local ghostRemote = nil
	task.spawn(function()
		ghostRemote = ReplicatedStorage:WaitForChild("PouGhosts", 5)
	end)

	local function clearGhosts(plr)
		local list = ghostList[plr]
		if list then
			for part in pairs(list) do
				part:Destroy()
			end
		end
		ghostList[plr] = nil
		ghostCount[plr] = 0
	end

	local function spawnGhost(plr, head, root)
		local look = head.CFrame.LookVector
		local right = head.CFrame.RightVector

		-- nasce atrás da cabeça e fica PARADO no mundo: se o jogador anda, a imagem fica para trás
		local startPos = head.Position
			- look * ghostRng:NextNumber(0.6, 1.5)
			+ right * ghostRng:NextNumber(-1.6, 1.6)
			+ Vector3.new(0, ghostRng:NextNumber(0.4, 1.6), 0)
		local endPos = startPos + Vector3.new(
			ghostRng:NextNumber(-1, 1),
			ghostRng:NextNumber(RISE_MIN, RISE_MAX),
			ghostRng:NextNumber(-1, 1)
		)
		local size = ghostRng:NextNumber(SIZE_MIN, SIZE_MAX)
		local life = ghostRng:NextNumber(LIFETIME_MIN, LIFETIME_MAX)

		local part = Instance.new("Part")
		part.Name = "PouGhost"
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.CastShadow = false
		part.Transparency = 1
		part.Size = Vector3.new(0.2, 0.2, 0.2)
		part.Position = startPos
		part.Parent = ghostFolder

		local gui = Instance.new("BillboardGui")
		gui.Adornee = part
		gui.Size = UDim2.new(0, 0, 0, 0)
		gui.AlwaysOnTop = false
		gui.LightInfluence = 0
		gui.MaxDistance = MAX_DISTANCE
		gui.ResetOnSpawn = false
		gui.Parent = part

		local img = Instance.new("ImageLabel")
		img.Size = UDim2.fromScale(1, 1)
		img.BackgroundTransparency = 1
		img.Image = ghostImage
		img.ImageTransparency = 1
		img.Rotation = ghostRng:NextNumber(-20, 20)
		img.Parent = gui

		ghostList[plr] = ghostList[plr] or {}
		ghostList[plr][part] = true
		ghostCount[plr] = (ghostCount[plr] or 0) + 1

		local popTime = life * 0.25
		TweenService:Create(gui, TweenInfo.new(popTime, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
			Size = UDim2.new(size, 0, size, 0),
		}):Play()
		TweenService:Create(img, TweenInfo.new(popTime), { ImageTransparency = 0 }):Play()
		TweenService:Create(part, TweenInfo.new(life, Enum.EasingStyle.Sine, Enum.EasingDirection.Out), {
			Position = endPos,
		}):Play()
		TweenService:Create(img, TweenInfo.new(life, Enum.EasingStyle.Sine), {
			Rotation = img.Rotation + ghostRng:NextNumber(-25, 25),
		}):Play()

		task.delay(life * 0.6, function()
			if not part.Parent then return end
			local outTime = life * 0.4
			TweenService:Create(img, TweenInfo.new(outTime), { ImageTransparency = 1 }):Play()
			TweenService:Create(gui, TweenInfo.new(outTime), {
				Size = UDim2.new(size * 0.4, 0, size * 0.4, 0),
			}):Play()
		end)

		task.delay(life, function()
			if ghostList[plr] then ghostList[plr][part] = nil end
			ghostCount[plr] = math.max(0, (ghostCount[plr] or 1) - 1)
			part:Destroy()
		end)
	end

	-- roda sempre: desenha o efeito em todo jogador que tem o atributo PouGhosts ligado
	RunService.Heartbeat:Connect(function(dt)
		ghostAcc += dt
		if ghostAcc < SPAWN_INTERVAL then return end
		ghostAcc = 0

		local myChar = player.Character
		local myRoot = myChar and myChar:FindFirstChild("HumanoidRootPart")

		for _, plr in ipairs(Players:GetPlayers()) do
			local enabled = plr:GetAttribute("PouGhosts") == true
				and (plr ~= player or INCLUDE_SELF)
			if not enabled then
				if ghostList[plr] then clearGhosts(plr) end
				continue
			end

			local char = plr.Character
			local head = char and char:FindFirstChild("Head")
			local root = char and char:FindFirstChild("HumanoidRootPart")
			if not head or not root then continue end
			if myRoot and (head.Position - myRoot.Position).Magnitude > MAX_DISTANCE then continue end

			local v = root.AssemblyLinearVelocity
			local moving = Vector3.new(v.X, 0, v.Z).Magnitude > 3
			local amount = 1 + (moving and EXTRA_WHEN_MOVING or 0)

			for _ = 1, amount do
				if (ghostCount[plr] or 0) >= MAX_PER_PLAYER then break end
				spawnGhost(plr, head, root)
			end
		end
	end)

	Players.PlayerRemoving:Connect(function(plr)
		clearGhosts(plr)
		ghostList[plr] = nil
		ghostCount[plr] = nil
	end)

	createFeature("Fantasmas na Cabeça", {
		onToggle = function(on)
			-- liga localmente na hora e avisa o servidor para todos verem
			player:SetAttribute("PouGhosts", on)
			task.spawn(function()
				local r = ghostRemote or ReplicatedStorage:WaitForChild("PouGhosts", 5)
				if r then r:FireServer(on) end
			end)
			if not on then clearGhosts(player) end
		end,
	})
end

------------------------------------------------------------------
-- Pele Preta em Chamas (precisa da parte do servidor deste arquivo)
-- Deixa todos os personagens pretos e pegando fogo (para todos verem).
------------------------------------------------------------------
do
	local burnRemote = nil
	task.spawn(function()
		burnRemote = ReplicatedStorage:WaitForChild("PouBurn", 5)
	end)
	createFeature("Pele Preta em Chamas", {
		onToggle = function(on)
			task.spawn(function()
				local r = burnRemote or ReplicatedStorage:WaitForChild("PouBurn", 5)
				if r then r:FireServer(on) end
			end)
		end,
	})
end

------------------------------------------------------------------
-- Tela RGB (todos veem) e Mostrar Imagem (aparece e some sozinha)
------------------------------------------------------------------
do
	-- Tela RGB: cor animada e semi-transparente por cima da tela de todos
	local RGB_BASE = 0.6   -- transparência base (menor = mais forte)
	local RGB_PULSE = 0.08 -- quanto a transparência "respira"
	local RGB_SPEED = 0.35 -- velocidade da troca de cores

	local rgbGui = Instance.new("ScreenGui")
	rgbGui.Name = "PouRGB"
	rgbGui.ResetOnSpawn = false
	rgbGui.IgnoreGuiInset = true
	rgbGui.DisplayOrder = 5
	rgbGui.Parent = player:WaitForChild("PlayerGui")

	local overlay = Instance.new("Frame")
	overlay.Size = UDim2.new(1, 0, 1, 0)
	overlay.BorderSizePixel = 0
	overlay.Active = false
	overlay.Visible = false
	overlay.Parent = rgbGui

	local rgbRemote = nil
	task.spawn(function()
		rgbRemote = ReplicatedStorage:WaitForChild("PouRGB", 5)
	end)

	RunService.RenderStepped:Connect(function()
		local any = false
		for _, plr in ipairs(Players:GetPlayers()) do
			if plr:GetAttribute("PouRGB") == true then
				any = true
				break
			end
		end
		overlay.Visible = any
		if any then
			local t = os.clock()
			overlay.BackgroundColor3 = Color3.fromHSV((t * RGB_SPEED) % 1, 1, 1)
			overlay.BackgroundTransparency = RGB_BASE + math.sin(t * 3) * RGB_PULSE
		end
	end)

	createFeature("Tela RGB", {
		onToggle = function(on)
			player:SetAttribute("PouRGB", on)
			task.spawn(function()
				local r = rgbRemote or ReplicatedStorage:WaitForChild("PouRGB", 5)
				if r then r:FireServer(on) end
			end)
		end,
	})

	-- Mostrar Imagem: aperta o botão, a imagem aparece e some depois de alguns segundos
	local IMAGE_ID = 8425069728
	local SHOW_TIME = 1.5 -- segundos na tela

	local imgGui = Instance.new("ScreenGui")
	imgGui.Name = "PouImage"
	imgGui.ResetOnSpawn = false
	imgGui.IgnoreGuiInset = true
	imgGui.DisplayOrder = 40
	imgGui.Parent = player:WaitForChild("PlayerGui")

	local imgCard = Instance.new("Frame")
	imgCard.Size = UDim2.new(1, -4, 0, 48)
	imgCard.BackgroundColor3 = THEME.card
	imgCard.BorderSizePixel = 0
	imgCard.LayoutOrder = nextOrder()
	imgCard.Parent = scroll
	corner(imgCard, 10)
	stroke(imgCard, THEME.stroke, 1)

	local imgLabel = Instance.new("TextLabel")
	imgLabel.Size = UDim2.new(1, -130, 0, 46)
	imgLabel.Position = UDim2.new(0, 14, 0, 0)
	imgLabel.BackgroundTransparency = 1
	reg(imgLabel, "Mostrar Imagem")
	imgLabel.TextXAlignment = Enum.TextXAlignment.Left
	imgLabel.TextColor3 = THEME.text
	imgLabel.Font = Enum.Font.GothamSemibold
	imgLabel.TextSize = 14
	imgLabel.Parent = imgCard

	local imgBtn = Instance.new("TextButton")
	imgBtn.Size = UDim2.fromOffset(96, 28)
	imgBtn.Position = UDim2.new(1, -108, 0, 10)
	imgBtn.BackgroundColor3 = THEME.accent
	reg(imgBtn, "Mostrar")
	imgBtn.TextColor3 = THEME.text
	imgBtn.Font = Enum.Font.GothamBold
	imgBtn.TextSize = 12
	imgBtn.AutoButtonColor = true
	imgBtn.Parent = imgCard
	corner(imgBtn, 8)

	local showing = false

	local function showImageNow()
		if showing then return end
		showing = true

		local img = Instance.new("ImageLabel")
		img.AnchorPoint = Vector2.new(0.5, 0.5)
		img.Position = UDim2.fromScale(0.5, 0.5)
		img.Size = UDim2.fromScale(1, 1)
		img.BackgroundTransparency = 1
		img.Active = false
		img.Image = "rbxthumb://type=Asset&id=" .. IMAGE_ID .. "&w=420&h=420"
		img.ScaleType = Enum.ScaleType.Crop
		img.ImageTransparency = 1
		img.Parent = imgGui

		TweenService:Create(img, TweenInfo.new(0.12), { ImageTransparency = 0 }):Play()
		task.delay(SHOW_TIME, function()
			local out = TweenService:Create(img, TweenInfo.new(0.15), { ImageTransparency = 1 })
			out:Play()
			out.Completed:Wait()
			img:Destroy()
			showing = false
		end)
	end

	-- O servidor manda a imagem para a tela de todos os jogadores (PouServer)
	local imageRemote = nil
	task.spawn(function()
		imageRemote = ReplicatedStorage:WaitForChild("PouImage", 5)
		if imageRemote then
			imageRemote.OnClientEvent:Connect(showImageNow)
		end
	end)

	imgBtn.MouseButton1Click:Connect(function()
		playSound("click")
		if showing then return end
		if imageRemote then
			imageRemote:FireServer()
		else
			showImageNow() -- sem servidor: aparece só para você
		end
	end)
end

------------------------------------------------------------------
-- Teleporte (vários locais salvos, jogadores e clique)
------------------------------------------------------------------
do
	local locations = {}
	local locCounter = 0
	local MAX_LOCATIONS = 8
	local tpNoAnim = false -- true = teleporta direto, sem animação

	local function persistLocations()
		if restoring then return end
		local arr = {}
		for _, l in ipairs(locations) do
			arr[#arr + 1] = { name = l.name, cf = { l.cf:GetComponents() } }
		end
		Settings.places[tostring(game.PlaceId)] = arr
		saveSoon()
	end

	local card = Instance.new("Frame")
	card.Size = UDim2.new(1, -4, 0, 0)
	card.AutomaticSize = Enum.AutomaticSize.Y
	card.BackgroundColor3 = THEME.card
	card.BorderSizePixel = 0
	card.LayoutOrder = nextOrder()
	card.Parent = scroll
	corner(card, 10)
	stroke(card, THEME.stroke, 1)

	local cardLayout = Instance.new("UIListLayout")
	cardLayout.Padding = UDim.new(0, 6)
	cardLayout.SortOrder = Enum.SortOrder.LayoutOrder
	cardLayout.Parent = card

	local cardPad = Instance.new("UIPadding")
	cardPad.PaddingTop = UDim.new(0, 8)
	cardPad.PaddingBottom = UDim.new(0, 10)
	cardPad.PaddingLeft = UDim.new(0, 12)
	cardPad.PaddingRight = UDim.new(0, 12)
	cardPad.Parent = card

	local label = Instance.new("TextLabel")
	label.Size = UDim2.new(1, 0, 0, 22)
	label.LayoutOrder = 1
	label.BackgroundTransparency = 1
	reg(label, "Teleporte")
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextColor3 = THEME.text
	label.Font = Enum.Font.GothamSemibold
	label.TextSize = 14
	label.Parent = card

	local function makeButton(parent, text, pos, size, color)
		local b = Instance.new("TextButton")
		b.Size = size
		b.Position = pos
		b.BackgroundColor3 = color
		reg(b, text)
		b.TextColor3 = THEME.text
		b.Font = Enum.Font.GothamBold
		b.TextSize = 12
		b.AutoButtonColor = true
		b.Parent = parent
		corner(b, 8)
		b.MouseButton1Click:Connect(function() playSound("click") end)
		return b
	end

	local function makeBox(parent, placeholder, size)
		local box = Instance.new("TextBox")
		box.Size = size
		box.BackgroundColor3 = THEME.bg
		box.Text = ""
		reg(box, placeholder, "PlaceholderText")
		box.PlaceholderColor3 = THEME.sub
		box.TextColor3 = THEME.text
		box.Font = Enum.Font.Gotham
		box.TextSize = 13
		box.ClearTextOnFocus = false
		box.Parent = parent
		corner(box, 8)
		stroke(box, THEME.stroke, 1)
		return box
	end

	local function flash(btn, msg)
		local old = btn.Text
		btn.Text = tr(msg)
		task.delay(1.2, function()
			if btn.Parent then btn.Text = old end
		end)
	end

	local getRoot = getRootPart

	-- Marcadores (quadrado oco que gira) -- só você vê
	local markerFolder = workspace:FindFirstChild("PouMarker") or Instance.new("Folder")
	markerFolder.Name = "PouMarker"
	markerFolder.Parent = workspace

	local MARK_SIDE, MARK_BAR, MARK_H = 6, 0.7, 0.25
	local markerAngle = 0

	local function createMarker(loc)
		local mf = Instance.new("Folder")
		mf.Parent = markerFolder

		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.FilterDescendantsInstances = { player.Character, markerFolder }
		local hit = workspace:Raycast(loc.cf.Position, Vector3.new(0, -12, 0), params)
		local center = hit and (hit.Position + Vector3.new(0, 0.15, 0)) or (loc.cf.Position - Vector3.new(0, 3, 0))

		local half = MARK_SIDE / 2 - MARK_BAR / 2
		local defs = {
			{ Vector3.new(0, 0, half), Vector3.new(MARK_SIDE, MARK_H, MARK_BAR) },
			{ Vector3.new(0, 0, -half), Vector3.new(MARK_SIDE, MARK_H, MARK_BAR) },
			{ Vector3.new(half, 0, 0), Vector3.new(MARK_BAR, MARK_H, MARK_SIDE - 2 * MARK_BAR) },
			{ Vector3.new(-half, 0, 0), Vector3.new(MARK_BAR, MARK_H, MARK_SIDE - 2 * MARK_BAR) },
		}
		local bars = {}
		for _, info in ipairs(defs) do
			local part = Instance.new("Part")
			part.Anchored = true
			part.CanCollide = false
			part.CanQuery = false
			part.CanTouch = false
			part.CastShadow = false
			part.Material = Enum.Material.Neon
			part.Color = THEME.accent
			part.Transparency = 0.35
			part.Size = info[2]
			part.Parent = mf
			table.insert(bars, { part = part, offset = info[1] })
		end

		local anchor = Instance.new("Part")
		anchor.Anchored = true
		anchor.CanCollide = false
		anchor.CanQuery = false
		anchor.CanTouch = false
		anchor.Transparency = 1
		anchor.Size = Vector3.new(0.2, 0.2, 0.2)
		anchor.Position = center
		anchor.Parent = mf

		local board = Instance.new("BillboardGui")
		board.Adornee = anchor
		board.Size = UDim2.fromOffset(170, 30)
		board.StudsOffset = Vector3.new(0, 4, 0)
		board.AlwaysOnTop = true
		board.MaxDistance = math.huge
		board.Parent = anchor

		local text = Instance.new("TextLabel")
		text.Size = UDim2.new(1, 0, 1, 0)
		text.BackgroundColor3 = THEME.bg
		text.BackgroundTransparency = 0.25
		text.TextColor3 = THEME.text
		text.Font = Enum.Font.GothamBold
		text.TextSize = 13
		text.TextTruncate = Enum.TextTruncate.AtEnd
		text.Text = loc.name
		text.Parent = board
		corner(text, 8)
		stroke(text, THEME.accent, 1.5)

		loc.marker = { folder = mf, center = center, bars = bars, label = text }
	end

	RunService.RenderStepped:Connect(function(dt)
		if #locations == 0 then return end
		markerAngle += dt * 1.2
		local rot = CFrame.Angles(0, markerAngle, 0)
		local root = getRoot()
		for _, loc in ipairs(locations) do
			local m = loc.marker
			if m then
				local base = CFrame.new(m.center) * rot
				for _, b in ipairs(m.bars) do
					b.part.CFrame = base * CFrame.new(b.offset)
				end
				if root then
					local dist = (root.Position - loc.cf.Position).Magnitude
					m.label.Text = loc.name .. " • " .. math.floor(dist + 0.5) .. " studs"
				end
			end
		end
	end)

	-- Animação de teleporte (só você vê)
	local fxGui = Instance.new("ScreenGui")
	fxGui.Name = "PouFx"
	fxGui.ResetOnSpawn = false
	fxGui.IgnoreGuiInset = true
	fxGui.DisplayOrder = 30
	fxGui.Parent = player:WaitForChild("PlayerGui")

	local fxFlash = Instance.new("Frame")
	fxFlash.Size = UDim2.new(1, 0, 1, 0)
	fxFlash.BackgroundColor3 = THEME.accent
	fxFlash.BackgroundTransparency = 1
	fxFlash.BorderSizePixel = 0
	fxFlash.Active = false
	fxFlash.Parent = fxGui

	local function burst(pos)
		local ball = Instance.new("Part")
		ball.Shape = Enum.PartType.Ball
		ball.Anchored = true
		ball.CanCollide = false
		ball.CanQuery = false
		ball.CanTouch = false
		ball.Material = Enum.Material.Neon
		ball.Color = THEME.accent
		ball.Transparency = 0.2
		ball.Size = Vector3.new(1, 1, 1)
		ball.Position = pos
		ball.Parent = workspace
		TweenService:Create(ball, TweenInfo.new(0.55, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Size = Vector3.new(9, 9, 9),
			Transparency = 1,
		}):Play()
		task.delay(0.6, function() ball:Destroy() end)

		local ring = Instance.new("Part")
		ring.Shape = Enum.PartType.Cylinder
		ring.Anchored = true
		ring.CanCollide = false
		ring.CanQuery = false
		ring.CanTouch = false
		ring.Material = Enum.Material.Neon
		ring.Color = THEME.accent
		ring.Transparency = 0.3
		ring.Size = Vector3.new(0.3, 1, 1)
		ring.CFrame = CFrame.new(pos - Vector3.new(0, 2.5, 0)) * CFrame.Angles(0, 0, math.pi / 2)
		ring.Parent = workspace
		TweenService:Create(ring, TweenInfo.new(0.7, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Size = Vector3.new(0.3, 14, 14),
			Transparency = 1,
		}):Play()
		task.delay(0.75, function() ring:Destroy() end)
	end

	local tpBusy = false
	local function doTeleport(cf)
		if tpBusy then return end
		local root = getRoot()
		if not root then return end
		if tpNoAnim then
			root.AssemblyLinearVelocity = Vector3.zero
			root.CFrame = cf
			return
		end
		tpBusy = true
		fxFlash.BackgroundColor3 = THEME.accent

		burst(root.Position)
		TweenService:Create(fxFlash, TweenInfo.new(0.15), { BackgroundTransparency = 0.25 }):Play()
		task.wait(0.17)

		root = getRoot()
		if root then
			root.AssemblyLinearVelocity = Vector3.zero
			root.CFrame = cf
			burst(cf.Position)
		end
		TweenService:Create(fxFlash, TweenInfo.new(0.45), { BackgroundTransparency = 1 }):Play()
		task.wait(0.3)
		tpBusy = false
	end

	-- Linha: nome + salvar
	local saveRow = Instance.new("Frame")
	saveRow.Size = UDim2.new(1, 0, 0, 34)
	saveRow.LayoutOrder = 2
	saveRow.BackgroundTransparency = 1
	saveRow.Parent = card

	local nameBox = makeBox(saveRow, "Nome do local", UDim2.new(1, -84, 1, 0))
	local saveBtn = makeButton(saveRow, "Salvar", UDim2.new(1, -76, 0, 0), UDim2.new(0, 76, 1, 0), THEME.accent)

	-- Lista de locais salvos
	local listFrame = Instance.new("Frame")
	listFrame.Size = UDim2.new(1, 0, 0, 0)
	listFrame.AutomaticSize = Enum.AutomaticSize.Y
	listFrame.LayoutOrder = 3
	listFrame.BackgroundTransparency = 1
	listFrame.Parent = card

	local listLayout = Instance.new("UIListLayout")
	listLayout.Padding = UDim.new(0, 4)
	listLayout.SortOrder = Enum.SortOrder.LayoutOrder
	listLayout.Parent = listFrame

	local emptyLabel = Instance.new("TextLabel")
	emptyLabel.Size = UDim2.new(1, 0, 0, 20)
	emptyLabel.BackgroundTransparency = 1
	reg(emptyLabel, "Nenhum local salvo")
	emptyLabel.TextColor3 = THEME.sub
	emptyLabel.Font = Enum.Font.Gotham
	emptyLabel.TextSize = 12
	emptyLabel.Parent = listFrame

	local function addEntryUI(loc)
		local row = Instance.new("Frame")
		row.Size = UDim2.new(1, 0, 0, 32)
		row.BackgroundColor3 = THEME.bg
		row.BorderSizePixel = 0
		row.LayoutOrder = locCounter
		row.Parent = listFrame
		corner(row, 8)

		local go = Instance.new("TextButton")
		go.Size = UDim2.new(1, -38, 1, 0)
		go.BackgroundTransparency = 1
		go.Text = "📍 " .. loc.name
		go.TextXAlignment = Enum.TextXAlignment.Left
		go.TextTruncate = Enum.TextTruncate.AtEnd
		go.TextColor3 = THEME.text
		go.Font = Enum.Font.GothamSemibold
		go.TextSize = 13
		go.Parent = row
		local pad = Instance.new("UIPadding")
		pad.PaddingLeft = UDim.new(0, 10)
		pad.Parent = go

		local del = makeButton(row, "✕", UDim2.new(1, -32, 0.5, -13), UDim2.fromOffset(26, 26), THEME.off)

		go.MouseButton1Click:Connect(function()
			playSound("click")
			task.spawn(doTeleport, loc.cf)
		end)
		del.MouseButton1Click:Connect(function()
			local idx = table.find(locations, loc)
			if idx then table.remove(locations, idx) end
			if loc.marker then loc.marker.folder:Destroy() end
			row:Destroy()
			emptyLabel.Visible = #locations == 0
			persistLocations()
		end)
	end

	saveBtn.MouseButton1Click:Connect(function()
		local root = getRoot()
		if not root then return end
		if #locations >= MAX_LOCATIONS then
			flash(saveBtn, "Cheio")
			return
		end
		locCounter += 1
		local n = nameBox.Text:match("^%s*(.-)%s*$")
		if n == "" then n = tr("Local") .. " " .. locCounter end
		local loc = { name = n, cf = root.CFrame }
		table.insert(locations, loc)
		createMarker(loc)
		addEntryUI(loc)
		emptyLabel.Visible = false
		nameBox.Text = ""
		persistLocations()
		flash(saveBtn, "Salvo!")
	end)

	-- Restaurar locais salvos deste jogo
	restoreQueue[#restoreQueue + 1] = function()
		local arr = Settings.places[tostring(game.PlaceId)]
		if type(arr) ~= "table" then return end
		for _, e in ipairs(arr) do
			if #locations >= MAX_LOCATIONS then break end
			if type(e) == "table" and type(e.cf) == "table" and #e.cf == 12 and type(e.name) == "string" then
				local ok, cf = pcall(function() return CFrame.new(table.unpack(e.cf)) end)
				if ok then
					locCounter += 1
					local loc = { name = e.name, cf = cf }
					table.insert(locations, loc)
					createMarker(loc)
					addEntryUI(loc)
					emptyLabel.Visible = false
				end
			end
		end
	end

	-- Ir até um jogador
	local playerRow = Instance.new("Frame")
	playerRow.Size = UDim2.new(1, 0, 0, 34)
	playerRow.LayoutOrder = 4
	playerRow.BackgroundTransparency = 1
	playerRow.Parent = card

	local playerBox = makeBox(playerRow, "Ir até jogador", UDim2.new(1, -64, 1, 0))
	local goBtn = makeButton(playerRow, "Ir", UDim2.new(1, -56, 0, 0), UDim2.new(0, 56, 1, 0), THEME.accent)

	local function findPlayer(query)
		query = string.lower(query)
		if query == "" then return nil end
		local partial
		for _, plr in ipairs(Players:GetPlayers()) do
			if plr ~= player then
				local n = string.lower(plr.Name)
				local d = string.lower(plr.DisplayName)
				if n == query or d == query then
					return plr
				end
				if not partial and (string.find(n, query, 1, true) or string.find(d, query, 1, true)) then
					partial = plr
				end
			end
		end
		return partial
	end

	local function goToPlayer()
		local target = findPlayer(playerBox.Text)
		local targetRoot = target and target.Character and target.Character:FindFirstChild("HumanoidRootPart")
		if target and targetRoot and getRoot() then
			task.spawn(doTeleport, targetRoot.CFrame * CFrame.new(0, 3, 4))
			flash(goBtn, "OK!")
		else
			flash(goBtn, "Não achei")
		end
	end

	goBtn.MouseButton1Click:Connect(goToPlayer)
	playerBox.FocusLost:Connect(function(enterPressed)
		if enterPressed then goToPlayer() end
	end)

	-- Teleporte por clique: toque/clique rápido no mapa
	local clickTpEnabled = false
	createFeature("Teleporte por Clique", {
		onToggle = function(on)
			clickTpEnabled = on
		end,
	})

	createFeature("Sem Animação no Teleporte", {
		onToggle = function(on)
			tpNoAnim = on
		end,
	})

	local tapStart = nil
	local downTouches = {}
	local lastTapTp = 0
	local function touchCount()
		local n = 0
		for inp in pairs(downTouches) do
			if inp.UserInputState == Enum.UserInputState.End then
				downTouches[inp] = nil
			else
				n += 1
			end
		end
		return n
	end
	UserInputService.InputBegan:Connect(function(input, gp)
		if input.UserInputType == Enum.UserInputType.Touch then
			downTouches[input] = true
			if touchCount() > 1 then tapStart = nil end -- 2+ dedos não é um toque simples
		end
		if not clickTpEnabled or gp then return end
		if input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch then
			if touchCount() > 1 then return end
			tapStart = { input = input, pos = input.Position, time = os.clock() }
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		downTouches[input] = nil
		if not tapStart or tapStart.input ~= input then return end
		local moved = (input.Position - tapStart.pos).Magnitude
		local dur = os.clock() - tapStart.time
		local pos = tapStart.pos
		tapStart = nil
		if not clickTpEnabled or moved > 12 or dur > 0.35 then return end
		if os.clock() - lastTapTp < 0.6 then return end
		lastTapTp = os.clock()

		local cam = workspace.CurrentCamera
		local ray = cam:ScreenPointToRay(pos.X, pos.Y)
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.FilterDescendantsInstances = { player.Character, markerFolder }
		local result = workspace:Raycast(ray.Origin, ray.Direction * 2000, params)
		if result then
			task.spawn(doTeleport, CFrame.new(result.Position + Vector3.new(0, 3, 0)))
		end
	end)
end

local hint = Instance.new("TextLabel")
hint.Size = UDim2.new(1, -4, 0, 22)
hint.BackgroundTransparency = 1
reg(hint, "Arraste ou digite • RightShift abre/fecha")
hint.TextColor3 = THEME.sub
hint.Font = Enum.Font.Gotham
hint.TextSize = 12
hint.LayoutOrder = nextOrder()
hint.Parent = scroll

------------------------------------------------------------------
-- Bolinha (estilo Lua) + efeito Genie
------------------------------------------------------------------
local bubbleGui = Instance.new("ScreenGui")
bubbleGui.Name = "PouBubble"
bubbleGui.ResetOnSpawn = false
bubbleGui.IgnoreGuiInset = true
bubbleGui.DisplayOrder = 20
bubbleGui.Parent = player:WaitForChild("PlayerGui")

local genieGui = Instance.new("ScreenGui")
genieGui.Name = "PouGenie"
genieGui.ResetOnSpawn = false
genieGui.IgnoreGuiInset = true
genieGui.DisplayOrder = 15
genieGui.Parent = player:WaitForChild("PlayerGui")

local BUBBLE = 90
local CENTER = BUBBLE / 2
local ORBIT_R = 38

local bubble = Instance.new("Frame")
bubble.Name = "PouBubbleFrame"
bubble.Size = UDim2.fromOffset(BUBBLE, BUBBLE)
bubble.Position = UDim2.new(1, -BUBBLE - 12, 0.25, 0)
bubble.ZIndex = 5
bubble.BackgroundTransparency = 1
bubble.Parent = bubbleGui

local bubbleScale = 1
-- contêiner interno com UIScale (permite mudar o tamanho da bolinha)
local bubbleInner = Instance.new("Frame")
bubbleInner.Name = "Inner"
bubbleInner.Size = UDim2.fromOffset(BUBBLE, BUBBLE)
bubbleInner.BackgroundTransparency = 1
bubbleInner.Parent = bubble
local bubbleScaleObj = Instance.new("UIScale")
bubbleScaleObj.Parent = bubbleInner

-- Posição da bolinha controlada à mão (sem depender de AbsolutePosition)
local bubblePos = Vector2.new(0, 0)

local function guiSize()
	local sz = bubbleGui.AbsoluteSize
	if sz.X < 200 or sz.Y < 200 then
		sz = workspace.CurrentCamera.ViewportSize
	end
	return sz
end

local function setBubblePos(x, y)
	local sz = guiSize()
	local bs = BUBBLE * bubbleScale
	x = math.clamp(x, 0, math.max(sz.X - bs, 0))
	y = math.clamp(y, 0, math.max(sz.Y - bs, 0))
	bubblePos = Vector2.new(x, y)
	bubble.Position = UDim2.fromOffset(x, y)
end

task.spawn(function()
	local waited = 0
	while bubbleGui.AbsoluteSize.X < 200 and waited < 2 do
		waited += task.wait()
	end
	local sz = guiSize()
	local sb = Settings.bubble
	if type(sb) == "table" and type(sb[1]) == "number" and type(sb[2]) == "number" then
		setBubblePos(sb[1], sb[2])
	else
		setBubblePos(sz.X - BUBBLE - 12, sz.Y * 0.25)
	end
end)

-- Órbita tracejada (traços alinhados com a curva)
local DASHES = 30
local DASH_LEN = 5
local DASH_THICK = 2
for i = 0, DASHES - 1 do
	local ang = (i / DASHES) * math.pi * 2
	local d = Instance.new("Frame")
	d.Size = UDim2.fromOffset(DASH_LEN, DASH_THICK)
	d.AnchorPoint = Vector2.new(0.5, 0.5)
	d.Position = UDim2.new(0, CENTER + math.cos(ang) * ORBIT_R, 0, CENTER + math.sin(ang) * ORBIT_R)
	-- o lado comprido do traço fica na direção da tangente do círculo
	d.Rotation = math.deg(ang) + 90
	d.BackgroundColor3 = THEME.sub
	d.BackgroundTransparency = 0.1
	d.BorderSizePixel = 0
	d.Parent = bubbleInner
end

-- Bolinha principal
local circle = Instance.new("TextButton")
circle.Size = UDim2.fromOffset(50, 50)
circle.AnchorPoint = Vector2.new(0.5, 0.5)
circle.Position = UDim2.fromOffset(CENTER, CENTER)
circle.BackgroundColor3 = THEME.accent
circle.Text = ""
circle.AutoButtonColor = false
circle.Parent = bubbleInner
corner(circle, 25)
stroke(circle, Color3.new(1, 1, 1), 1.5).Transparency = 0.6

local glow = Instance.new("Frame")
glow.Size = UDim2.fromOffset(14, 14)
glow.Position = UDim2.fromOffset(28, 6)
glow.BackgroundColor3 = Color3.new(1, 1, 1)
glow.BorderSizePixel = 0
glow.Parent = circle
corner(glow, 7)

local bubbleText = Instance.new("TextLabel")
bubbleText.Size = UDim2.new(1, 0, 0, 20)
bubbleText.Position = UDim2.new(0, 0, 1, -26)
bubbleText.BackgroundTransparency = 1
bubbleText.Text = "Pou"
bubbleText.TextColor3 = Color3.new(1, 1, 1)
bubbleText.Font = Enum.Font.GothamBold
bubbleText.TextSize = 15
bubbleText.Parent = circle

-- Bolinha pequena orbitando
local moon = Instance.new("Frame")
moon.Size = UDim2.fromOffset(14, 14)
moon.BackgroundColor3 = THEME.accent
moon.BorderSizePixel = 0
moon.Parent = bubbleInner
corner(moon, 7)
stroke(moon, Color3.new(1, 1, 1), 1).Transparency = 0.5

local orbitAngle = -math.pi / 4
RunService.RenderStepped:Connect(function(dt)
	orbitAngle += dt * 1.8
	moon.Position = UDim2.fromOffset(
		CENTER + math.cos(orbitAngle) * ORBIT_R - 7,
		CENTER + math.sin(orbitAngle) * ORBIT_R - 7
	)
end)

-- Genie effect (a Gui é "sugada" pela bolinha, como no macOS)
local hubOpen = true
local busy = false
local hubX, hubY, hubW, hubH = 0, 0, 270, 350
local STRIPS = 26
local KMIN = 0.03

local function lerp(a, b, t)
	return a + (b - a) * t
end

local function smooth(x)
	return x * x * x * (x * (6 * x - 15) + 10) -- smootherstep (bem suave)
end

local genieProto = nil

-- Cópia "leve" da Gui: os cartões que estão fora da área visível viram caixas vazias,
-- assim o efeito não precisa clonar a Gui inteira dezenas de vezes (isso travava a tela).
local function buildGenieProto()
	local fTop = frame.AbsolutePosition.Y
	local fBot = fTop + frame.AbsoluteSize.Y
	local marked = {}
	for _, d in ipairs(scroll:GetChildren()) do
		if d:IsA("GuiObject") then
			local top = d.AbsolutePosition.Y
			if top + d.AbsoluteSize.Y < fTop or top > fBot then
				d:SetAttribute("GenieDrop", true)
				marked[#marked + 1] = d
			end
		end
	end
	local p = frame:Clone()
	for _, d in ipairs(marked) do
		d:SetAttribute("GenieDrop", nil)
	end
	for _, d in ipairs(p:GetDescendants()) do
		if d:GetAttribute("GenieDrop") then
			d:ClearAllChildren()
			d.BackgroundTransparency = 1
			if d:IsA("TextLabel") or d:IsA("TextButton") or d:IsA("TextBox") then
				d.Text = ""
			end
			d:SetAttribute("GenieDrop", nil)
		end
	end
	p.Visible = true
	p.AnchorPoint = Vector2.zero
	return p
end

local function runGenie(closing)
	if busy then return end
	busy = true

	if closing then
		local gs = gui.AbsoluteSize
		if gs.X < 200 or gs.Y < 200 then gs = workspace.CurrentCamera.ViewportSize end
		hubX = frame.Position.X.Scale * gs.X + frame.Position.X.Offset
		hubY = frame.Position.Y.Scale * gs.Y + frame.Position.Y.Offset
		hubW, hubH = frame.AbsoluteSize.X, frame.AbsoluteSize.Y
		genieProto = buildGenieProto()
	end
	if not genieProto then
		frame.Visible = true
		hubOpen = true
		busy = false
		return
	end

	local sH = hubH / STRIPS
	local strips = {}
	for i = 1, STRIPS do
		local strip = Instance.new("Frame")
		strip.BackgroundTransparency = 1
		strip.BorderSizePixel = 0
		strip.ClipsDescendants = true
		strip.Parent = genieGui

		local holder = Instance.new("Frame")
		holder.BackgroundTransparency = 1
		holder.Size = UDim2.fromOffset(hubW, hubH)
		holder.Parent = strip

		local sc = Instance.new("UIScale")
		sc.Parent = holder

		local c = genieProto:Clone()
		c.Position = UDim2.fromOffset(0, -(i - 1) * sH)
		c.Size = UDim2.fromOffset(hubW, hubH)
		c.Parent = holder

		strips[i] = { strip = strip, scale = sc }
	end

	local function update(p)
		local bCx = bubblePos.X + CENTER * bubbleScale
		local bCy = bubblePos.Y + CENTER * bubbleScale
		local hubCx = hubX + hubW / 2
		local hubBottom = hubY + hubH

		local es = {}
		for i = 1, STRIPS do
			local t = (i - 0.5) / STRIPS
			local q = math.clamp(p * 1.9 - (1 - t) * 0.9, 0, 1)
			es[i] = smooth(q)
		end

		local bottomEdge = lerp(hubBottom, bCy, es[STRIPS])
		for i = STRIPS, 1, -1 do
			local e = es[i]
			-- topo continua largo e a base afunila primeiro (forma de funil)
			local k = lerp(1, KMIN, math.pow(e, 1.35))
			local w = hubW * k
			local h = sH * k
			local cx = lerp(hubCx, bCx, e)
			local top = bottomEdge - h
			strips[i].scale.Scale = k
			strips[i].strip.Size = UDim2.fromOffset(w, h + 2)
			strips[i].strip.Position = UDim2.fromOffset(cx - w / 2, top)
			bottomEdge = top
		end
	end

	update(closing and 0 or 1)
	frame.Visible = false

	local duration = 0.85
	local startTime = os.clock()
	while true do
		local t = math.clamp((os.clock() - startTime) / duration, 0, 1)
		local p = smooth(t)
		if not closing then p = 1 - p end
		update(p)
		if t >= 1 then break end
		RunService.RenderStepped:Wait()
	end

	for _, s2 in ipairs(strips) do
		s2.strip:Destroy()
	end
	if not closing then
		frame.Visible = true
	end
	hubOpen = not closing
	if not closing then genieProto = nil end
	busy = false
end

-- Cor do tema (troca a cor da Gui inteira)
local function recolor(old, new)
	local function fix(d)
		if d:GetAttribute("NoRecolor") then return end
		if d:IsA("GuiObject") and d.BackgroundColor3 == old then
			d.BackgroundColor3 = new
		end
		if d:IsA("UIStroke") and d.Color == old then
			d.Color = new
		end
		if d:IsA("ScrollingFrame") and d.ScrollBarImageColor3 == old then
			d.ScrollBarImageColor3 = new
		end
		if d:IsA("BasePart") and d.Color == old then
			d.Color = new
		end
	end
	for _, root in ipairs({ gui, bubbleGui, workspace:FindFirstChild("PouMarker") }) do
		if root then
			for _, d in ipairs(root:GetDescendants()) do
				fix(d)
			end
		end
	end
end

do
	local themeCard = Instance.new("Frame")
	themeCard.Size = UDim2.new(1, -4, 0, 120)
	themeCard.BackgroundColor3 = THEME.card
	themeCard.BorderSizePixel = 0
	themeCard.LayoutOrder = nextOrder()
	themeCard.Parent = scroll
	corner(themeCard, 10)
	stroke(themeCard, THEME.stroke, 1)

	local themeLabel = Instance.new("TextLabel")
	themeLabel.Size = UDim2.new(1, -28, 0, 30)
	themeLabel.Position = UDim2.new(0, 14, 0, 2)
	themeLabel.BackgroundTransparency = 1
	reg(themeLabel, "Cor do tema")
	themeLabel.TextXAlignment = Enum.TextXAlignment.Left
	themeLabel.TextColor3 = THEME.text
	themeLabel.Font = Enum.Font.GothamSemibold
	themeLabel.TextSize = 14
	themeLabel.Parent = themeCard

	local palette = {
		Color3.fromRGB(99, 102, 241),
		Color3.fromRGB(59, 130, 246),
		Color3.fromRGB(34, 197, 94),
		Color3.fromRGB(236, 72, 153),
		Color3.fromRGB(249, 115, 22),
		Color3.fromRGB(239, 68, 68),
	}

	local swatchRow = Instance.new("Frame")
	swatchRow.Size = UDim2.new(1, -24, 0, 30)
	swatchRow.Position = UDim2.new(0, 12, 0, 36)
	swatchRow.BackgroundTransparency = 1
	swatchRow.Parent = themeCard
	local swLayout = Instance.new("UIListLayout")
	swLayout.FillDirection = Enum.FillDirection.Horizontal
	swLayout.Padding = UDim.new(0, 9)
	swLayout.Parent = swatchRow

	local function applyAccent(color)
		local old = THEME.accent
		if old ~= color then
			THEME.accent = color
			recolor(old, color)
		end
		Settings.accent = {
			math.floor(color.R * 255 + 0.5),
			math.floor(color.G * 255 + 0.5),
			math.floor(color.B * 255 + 0.5),
		}
		saveSoon()
	end

	local swatches = {}
	local function refreshSelection()
		for _, sw in ipairs(swatches) do
			sw.stroke.Transparency = (sw.color == THEME.accent) and 0 or 1
		end
	end

	for _, color in ipairs(palette) do
		local b = Instance.new("TextButton")
		b.Size = UDim2.fromOffset(30, 30)
		b.BackgroundColor3 = color
		b.Text = ""
		b.AutoButtonColor = false
		b:SetAttribute("NoRecolor", true)
		b.Parent = swatchRow
		corner(b, 15)
		local st = stroke(b, Color3.new(1, 1, 1), 2)
		st:SetAttribute("NoRecolor", true)
		table.insert(swatches, { color = color, stroke = st })

		b.MouseButton1Click:Connect(function()
			playSound("click")
			applyAccent(color)
			refreshSelection()
		end)
	end
	refreshSelection()

	-- Cor própria (hex)
	local hexBox = Instance.new("TextBox")
	hexBox.Size = UDim2.new(1, -24, 0, 30)
	hexBox.Position = UDim2.new(0, 12, 0, 76)
	hexBox.BackgroundColor3 = THEME.bg
	hexBox.Text = ""
	reg(hexBox, "Cor própria: #FF8800 + Enter", "PlaceholderText")
	hexBox.PlaceholderColor3 = THEME.sub
	hexBox.TextColor3 = THEME.text
	hexBox.Font = Enum.Font.Gotham
	hexBox.TextSize = 12
	hexBox.ClearTextOnFocus = false
	hexBox.Parent = themeCard
	corner(hexBox, 8)
	stroke(hexBox, THEME.stroke, 1)

	hexBox.FocusLost:Connect(function()
		local txt = hexBox.Text:gsub("%s", "")
		if txt == "" then return end
		local ok, c = pcall(Color3.fromHex, txt)
		if ok and typeof(c) == "Color3" then
			-- evita usar exatamente a cor de fundo/cartão (atrapalharia a troca de cor)
			for _, k in ipairs({ "bg", "bar", "card", "stroke", "off" }) do
				if THEME[k] == c then
					c = Color3.fromRGB(math.min(255, math.floor(c.R * 255 + 0.5) + 1), math.floor(c.G * 255 + 0.5), math.floor(c.B * 255 + 0.5))
					break
				end
			end
			applyAccent(c)
			refreshSelection()
			hexBox.Text = ""
		else
			hexBox.Text = ""
			hexBox.PlaceholderText = tr("Cor inválida (use #RRGGBB)")
		end
	end)

	-- A cor salva é aplicada ANTES de ligar as funções (para os switches pegarem a cor certa)
	table.insert(restoreQueue, 1, function()
		local a = Settings.accent
		if type(a) == "table" and type(a[1]) == "number" and type(a[2]) == "number" and type(a[3]) == "number" then
			applyAccent(Color3.fromRGB(a[1], a[2], a[3]))
			refreshSelection()
		end
	end)

	----------------------------------------------------------------
	-- Personalização extra da Gui
	----------------------------------------------------------------

	-- Cantos arredondados
	local cornerOn, cornerVal = false, 14
	local function setCorners(r)
		for _, d in ipairs({ frame, titleBar }) do
			local c = d:FindFirstChildOfClass("UICorner")
			if c then c.CornerRadius = UDim.new(0, r) end
		end
		local patchH = math.max(16, r + 2)
		titlePatch.Size = UDim2.new(1, 0, 0, patchH)
		titlePatch.Position = UDim2.new(0, 0, 1, -patchH)
	end
	createFeature("Cantos da Gui", {
		max = 20,
		initial = cornerVal,
		onToggle = function(on)
			cornerOn = on
			setCorners(on and cornerVal or 14)
		end,
		onChange = function(v)
			cornerVal = v
			if cornerOn then setCorners(v) end
		end,
	})

	-- Transparência do fundo
	local alphaOn, alphaVal = false, 30
	local function setAlpha(a)
		frame.BackgroundTransparency = a
		titleBar.BackgroundTransparency = a
		titlePatch.BackgroundTransparency = a
	end
	createFeature("Transparência da Gui", {
		max = 70,
		initial = alphaVal,
		onToggle = function(on)
			alphaOn = on
			setAlpha(on and alphaVal / 100 or 0)
		end,
		onChange = function(v)
			alphaVal = v
			if alphaOn then setAlpha(v / 100) end
		end,
	})

	-- Fonte (botão que troca a cada clique)
	local FONTS = {
		{ "Padrão", nil },
		{ "Ubuntu", Enum.Font.Ubuntu },
		{ "Code", Enum.Font.Code },
		{ "Fredoka", Enum.Font.FredokaOne },
		{ "Arcade", Enum.Font.Arcade },
	}
	local fontIdx = 1
	local originalFonts = setmetatable({}, { __mode = "k" })

	local function applyFont(d)
		if d:IsA("TextLabel") or d:IsA("TextButton") or d:IsA("TextBox") then
			if originalFonts[d] == nil then originalFonts[d] = d.Font end
			local f = FONTS[fontIdx][2]
			d.Font = f or originalFonts[d]
		end
	end
	gui.DescendantAdded:Connect(function(d)
		if fontIdx > 1 then applyFont(d) end
	end)

	local fontCard = Instance.new("Frame")
	fontCard.Size = UDim2.new(1, -4, 0, 48)
	fontCard.BackgroundColor3 = THEME.card
	fontCard.BorderSizePixel = 0
	fontCard.LayoutOrder = nextOrder()
	fontCard.Parent = scroll
	corner(fontCard, 10)
	stroke(fontCard, THEME.stroke, 1)

	local fontLabel = Instance.new("TextLabel")
	fontLabel.Size = UDim2.new(1, -130, 0, 46)
	fontLabel.Position = UDim2.new(0, 14, 0, 0)
	fontLabel.BackgroundTransparency = 1
	reg(fontLabel, "Fonte da Gui")
	fontLabel.TextXAlignment = Enum.TextXAlignment.Left
	fontLabel.TextColor3 = THEME.text
	fontLabel.Font = Enum.Font.GothamSemibold
	fontLabel.TextSize = 14
	fontLabel.Parent = fontCard

	local fontBtn = Instance.new("TextButton")
	fontBtn.Size = UDim2.fromOffset(96, 28)
	fontBtn.Position = UDim2.new(1, -108, 0, 10)
	fontBtn.BackgroundColor3 = THEME.accent
	fontBtn.Text = tr(FONTS[1][1])
	fontBtn.TextColor3 = THEME.text
	fontBtn.Font = Enum.Font.GothamBold
	fontBtn.TextSize = 12
	fontBtn.AutoButtonColor = true
	fontBtn.Parent = fontCard
	corner(fontBtn, 8)

	local function setFontIdx(i)
		fontIdx = i
		fontBtn.Text = tr(FONTS[fontIdx][1])
		for _, d in ipairs(gui:GetDescendants()) do
			applyFont(d)
		end
	end
	fontBtn.MouseButton1Click:Connect(function()
		playSound("click")
		setFontIdx(fontIdx % #FONTS + 1)
		Settings.font = fontIdx
		saveSoon()
	end)
	langHooks[#langHooks + 1] = function()
		fontBtn.Text = tr(FONTS[fontIdx][1])
	end
	restoreQueue[#restoreQueue + 1] = function()
		local f = Settings.font
		if type(f) == "number" and f >= 1 and f <= #FONTS and f ~= fontIdx then
			setFontIdx(math.floor(f))
		end
	end

	-- Idioma (Português BR / English)
	local langCard = Instance.new("Frame")
	langCard.Size = UDim2.new(1, -4, 0, 48)
	langCard.BackgroundColor3 = THEME.card
	langCard.BorderSizePixel = 0
	langCard.LayoutOrder = nextOrder()
	langCard.Parent = scroll
	corner(langCard, 10)
	stroke(langCard, THEME.stroke, 1)

	local langLabel = Instance.new("TextLabel")
	langLabel.Size = UDim2.new(1, -150, 0, 46)
	langLabel.Position = UDim2.new(0, 14, 0, 0)
	langLabel.BackgroundTransparency = 1
	langLabel.TextXAlignment = Enum.TextXAlignment.Left
	langLabel.TextColor3 = THEME.text
	langLabel.Font = Enum.Font.GothamSemibold
	langLabel.TextSize = 14
	langLabel.Parent = langCard
	reg(langLabel, "Idioma")

	local function langButton(text, x)
		local b = Instance.new("TextButton")
		b.Size = UDim2.fromOffset(58, 28)
		b.Position = UDim2.new(1, x, 0, 10)
		b.BackgroundColor3 = THEME.off
		b.Text = text
		b.TextColor3 = THEME.text
		b.Font = Enum.Font.GothamBold
		b.TextSize = 12
		b.AutoButtonColor = true
		b.Parent = langCard
		corner(b, 8)
		return b
	end
	local btnPT = langButton("PT-BR", -134)
	local btnEN = langButton("EN", -70)

	local function refreshLang()
		btnPT.BackgroundColor3 = (lang == "pt") and THEME.accent or THEME.off
		btnEN.BackgroundColor3 = (lang == "en") and THEME.accent or THEME.off
	end
	local function setLanguage(l)
		if lang == l then return end
		lang = l
		Settings.lang = l
		applyLanguage()
		refreshLang()
		saveSoon()
	end
	btnPT.MouseButton1Click:Connect(function() playSound("click") setLanguage("pt") end)
	btnEN.MouseButton1Click:Connect(function() playSound("click") setLanguage("en") end)
	refreshLang()

	-- Tamanho da Gui (mantém o centro no lugar)
	local guiSizeOn, guiSizeVal = false, 100
	local function setGuiScale(s)
		local cx = frame.AbsolutePosition.X + 135 * guiScale
		local cy = frame.AbsolutePosition.Y + 175 * guiScale
		guiScale = s
		guiScaleObj.Scale = s
		frame.Size = UDim2.fromOffset(270 * s, 350 * s)
		frame.Position = UDim2.fromOffset(math.max(cx - 135 * s, 0), math.max(cy - 175 * s, 0))
	end
	createFeature("Tamanho da Gui", {
		min = 60,
		max = 140,
		initial = guiSizeVal,
		onToggle = function(on)
			guiSizeOn = on
			setGuiScale(on and guiSizeVal / 100 or 1)
		end,
		onChange = function(v)
			guiSizeVal = v
			if guiSizeOn then setGuiScale(v / 100) end
		end,
	})

	-- Tamanho da bolinha (mantém o centro no lugar)
	local bubSizeOn, bubSizeVal = false, 100
	local function setBubbleScale(s)
		local cx = bubblePos.X + BUBBLE * bubbleScale / 2
		local cy = bubblePos.Y + BUBBLE * bubbleScale / 2
		bubbleScale = s
		bubbleScaleObj.Scale = s
		bubble.Size = UDim2.fromOffset(BUBBLE * s, BUBBLE * s)
		setBubblePos(cx - BUBBLE * s / 2, cy - BUBBLE * s / 2)
	end
	createFeature("Tamanho da Bolinha", {
		min = 50,
		max = 200,
		initial = bubSizeVal,
		onToggle = function(on)
			bubSizeOn = on
			setBubbleScale(on and bubSizeVal / 100 or 1)
		end,
		onChange = function(v)
			bubSizeVal = v
			if bubSizeOn then setBubbleScale(v / 100) end
		end,
	})

	-- o hint fica sempre por último na lista
	hint.LayoutOrder = nextOrder()

	-- aviso sobre invisibilidade e invencível (logo abaixo do hint)
	local note = Instance.new("TextLabel")
	note.Size = UDim2.new(1, -4, 0, 46)
	note.BackgroundTransparency = 1
	reg(note, "As opções invisibilidade, invencível, camisa no céu, fantasmas e pele em chamas não irão funcionar em outros jogos que não são o seu")
	note.TextColor3 = THEME.sub
	note.Font = Enum.Font.Gotham
	note.TextSize = 11
	note.TextWrapped = true
	note.LayoutOrder = nextOrder()
	note.Parent = scroll
end

-- Atalho de teclado: RightShift abre/fecha o Hub
UserInputService.InputBegan:Connect(function(input, gp)
	if gp then return end
	if input.KeyCode == Enum.KeyCode.RightShift then
		playSound("open")
		task.spawn(runGenie, hubOpen)
	end
end)

-- Arrastar a bolinha (toque curto = abre/fecha o Hub)
local bubbleDrag = false
local bubbleInput = nil
local bubbleStartInput, bubbleStartPos
local bubbleMoved = 0

circle.InputBegan:Connect(function(input)
	if bubbleDrag then return end -- um dedo por vez
	if input.UserInputType == Enum.UserInputType.MouseButton1
		or input.UserInputType == Enum.UserInputType.Touch then
		bubbleDrag = true
		bubbleInput = input
		bubbleStartInput = input.Position
		bubbleStartPos = bubblePos
		bubbleMoved = 0
	end
end)

------------------------------------------------------------------
-- Hub arrastável + controle dos sliders
------------------------------------------------------------------
local dragging = false
local dragInput = nil
local dragStart, startPos

titleBar.InputBegan:Connect(function(input)
	if dragging then return end
	if input.UserInputType == Enum.UserInputType.MouseButton1
		or input.UserInputType == Enum.UserInputType.Touch then
		dragging = true
		dragInput = input
		dragStart = input.Position
		startPos = frame.Position
	end
end)

-- Cada controle só reage ao PRÓPRIO dedo (os outros dedos não movem mais a bolinha/Gui/slider)
UserInputService.InputChanged:Connect(function(input)
	local t = input.UserInputType
	if t ~= Enum.UserInputType.MouseMovement and t ~= Enum.UserInputType.Touch then
		return
	end
	if activeSlider and inputMatches(activeSliderInput, input) then
		activeSlider(input.Position.X)
	end
	if bubbleDrag and inputMatches(bubbleInput, input) then
		local delta = input.Position - bubbleStartInput
		bubbleMoved = math.max(bubbleMoved, delta.Magnitude)
		setBubblePos(bubbleStartPos.X + delta.X, bubbleStartPos.Y + delta.Y)
	end
	if dragging and inputMatches(dragInput, input) then
		local delta = input.Position - dragStart
		frame.Position = UDim2.new(
			startPos.X.Scale, startPos.X.Offset + delta.X,
			startPos.Y.Scale, startPos.Y.Offset + delta.Y
		)
	end
end)

UserInputService.InputEnded:Connect(function(input)
	local t = input.UserInputType
	if t ~= Enum.UserInputType.MouseButton1 and t ~= Enum.UserInputType.Touch then
		return
	end
	if activeSlider and sameInput(activeSliderInput, input) then
		activeSlider = nil
		activeSliderInput = nil
		scroll.ScrollingEnabled = true
	end
	if dragging and sameInput(dragInput, input) then
		dragging = false
		dragInput = nil
		Settings.hub = { math.floor(frame.AbsolutePosition.X), math.floor(frame.AbsolutePosition.Y) }
		saveSoon()
	end
	if bubbleDrag and sameInput(bubbleInput, input) then
		bubbleDrag = false
		bubbleInput = nil
		if bubbleMoved < 8 then
			playSound("open")
			task.spawn(runGenie, hubOpen)
		else
			Settings.bubble = { math.floor(bubblePos.X), math.floor(bubblePos.Y) }
			saveSoon()
		end
	end
end)

------------------------------------------------------------------
-- Renascer e manter valores
------------------------------------------------------------------
player.CharacterAdded:Connect(function()
	task.wait(0.5)
	applySpeed()
	applyJump()
	if flyEnabled then startFly() end
	if invisEnabled then
		captureOriginals()
		if invisRemote then invisRemote:FireServer(true) end
	end
	if godEnabled and godRemote then godRemote:FireServer(true) end
	if freecamEnabled then startFreecam() end
end)

RunService.Heartbeat:Connect(function()
	local hum = getHumanoid()
	if not hum then return end
	if speedEnabled and hum.WalkSpeed ~= currentSpeed then
		hum.WalkSpeed = currentSpeed
	end
	if jumpEnabled and hum.JumpPower ~= jumpPower then
		hum.UseJumpPower = true
		hum.JumpPower = jumpPower
	end
end)

------------------------------------------------------------------
-- Restaurar configurações salvas
------------------------------------------------------------------
task.spawn(function()
	local waited = 0
	while not (player.Character and getRootPart()) and waited < 10 do
		waited += task.wait(0.2)
	end
	task.wait(0.3)

	-- posição do Hub
	local hp = Settings.hub
	if type(hp) == "table" and type(hp[1]) == "number" and type(hp[2]) == "number" then
		local vs = workspace.CurrentCamera.ViewportSize
		frame.Position = UDim2.fromOffset(
			math.clamp(hp[1], 0, math.max(vs.X - 80, 0)),
			math.clamp(hp[2], 0, math.max(vs.Y - 80, 0))
		)
		task.wait(0.1)
	end

	for _, fn in ipairs(restoreQueue) do
		local ok, err = pcall(fn)
		if not ok then warn("[Pou Hub] erro ao restaurar:", err) end
	end
	restoring = false

	-- Invencível / Invisibilidade precisam da parte do servidor: reenvia quando ele estiver pronto
	local w = 0
	while (godRemote == nil or invisRemote == nil or shirtRemote == nil) and w < 6 do
		w += task.wait(0.25)
	end
	if godEnabled and godRemote then godRemote:FireServer(true) end
	if shirtEnabled and shirtRemote then shirtRemote:FireServer(true) end
	if invisEnabled and invisRemote then
		captureOriginals()
		invisRemote:FireServer(true)
	end
end)
