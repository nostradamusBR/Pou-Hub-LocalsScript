-- Pou Hub | Script ÚNICO para executor (feito para o Xeno): Pou + PouServer juntos
-- Cole e execute no Xeno. Não precisa de ServerScriptService.
-- O antigo servidor roda aqui dentro como módulo local: tudo que antes era
-- replicado para os outros jogadores agora aparece só na SUA tela.
-- As Guis ficam em gethui()/CoreGui quando o executor permite.
if not game:IsLoaded() then game.Loaded:Wait() end

-- evita abrir duas vezes (a Gui "PouHub" já existe)
do
	local roots = {}
	local okU, ui = pcall(function() return gethui() end)
	if okU and typeof(ui) == "Instance" then roots[#roots + 1] = ui end
	local okC, core = pcall(game.GetService, game, "CoreGui")
	if okC and core then roots[#roots + 1] = core end
	local lp = game:GetService("Players").LocalPlayer
	local pg = lp and lp:FindFirstChild("PlayerGui")
	if pg then roots[#roots + 1] = pg end
	for _, r in ipairs(roots) do
		local found = false
		pcall(function() found = r:FindFirstChild("PouHub") ~= nil end)
		if found then
			warn("[Pou Hub] já está carregado. Use a bolinha ou RightShift para abrir.")
			pcall(function()
				game:GetService("StarterGui"):SetCore("SendNotification", {
					Title = "Pou Hub", Text = "Já está carregado.", Duration = 4,
				})
			end)
			return
		end
	end
end

-- ==================================================================
-- MÓDULO SERVIDOR LOCAL (antigo PouServer.lua, agora dentro deste arquivo)
-- As "remotes" abaixo são objetos locais: FireServer chama o código do antigo
-- servidor aqui mesmo, e FireClient/FireAllClients voltam só para você.
-- ==================================================================
local ReplicatedStorage = (function()
	local Players = game:GetService("Players")
	local localPlayer = Players.LocalPlayer
	local folder = { _items = {} }

	-- Onde as Guis ficam: gethui() do executor > CoreGui > PlayerGui
	local guiRoot = nil
	function folder.guiParent()
		if guiRoot then return guiRoot end
		local ok, ui = pcall(function() return gethui() end)
		if ok and typeof(ui) == "Instance" then
			guiRoot = ui
			return guiRoot
		end
		local okC, core = pcall(game.GetService, game, "CoreGui")
		if okC and core then
			local t = Instance.new("Folder")
			local okP = pcall(function() t.Parent = core end)
			pcall(function() t:Destroy() end)
			if okP then
				guiRoot = core
				return guiRoot
			end
		end
		guiRoot = localPlayer:WaitForChild("PlayerGui")
		return guiRoot
	end

	function folder:FindFirstChild(name)
		return self._items[name]
	end

	function folder:WaitForChild(name, timeout)
		local t0 = os.clock()
		while not self._items[name] do
			if timeout and os.clock() - t0 >= timeout then return nil end
			task.wait(0.05)
		end
		return self._items[name]
	end

	local function PouNew(class)
		local data = { ClassName = class, Name = class }
		local clientEv = Instance.new("BindableEvent")
		local serverEv = Instance.new("BindableEvent")
		data.OnClientEvent = clientEv.Event
		data.OnServerEvent = serverEv.Event

		local remote = {}
		local methods = {}

		function methods.FireServer(_, ...)
			serverEv:Fire(localPlayer, ...)
		end
		function methods.FireClient(_, plr, ...)
			if plr == localPlayer then clientEv:Fire(...) end
		end
		function methods.FireAllClients(_, ...)
			clientEv:Fire(...)
		end
		function methods.InvokeServer(_, ...)
			local fn = data.OnServerInvoke
			if fn then return fn(localPlayer, ...) end
			return nil
		end
		function methods.IsA(_, cls)
			return cls == class or cls == "Instance"
		end
		function methods.Destroy()
			if folder._items[data.Name] == remote then folder._items[data.Name] = nil end
			clientEv:Destroy()
			serverEv:Destroy()
		end

		setmetatable(remote, {
			__index = function(_, k)
				local m = methods[k]
				if m ~= nil then return m end
				return data[k]
			end,
			__newindex = function(_, k, v)
				if k == "Name" then
					data.Name = v
					folder._items[v] = remote
				else
					data[k] = v
				end
			end,
		})
		return remote
	end

	local okSrv, errSrv = pcall(function()


		local Players = game:GetService("Players")
		local ReplicatedStorage = folder

		local remote = PouNew("RemoteEvent")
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
		local godRemote = PouNew("RemoteEvent")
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
		-- Salvar configurações (arquivo local do executor; sem arquivo, fica na memória)
		------------------------------------------------------------------
		local saveRemote = PouNew("RemoteFunction")
		saveRemote.Name = "PouSave"
		saveRemote.Parent = ReplicatedStorage

		local MAX_SIZE = 40000 -- tamanho máximo do texto salvo
		local canFile = type(writefile) == "function" and type(readfile) == "function" and type(isfile) == "function"
		local memoryStore = {}

		local function saveFileName(plr)
			return "PouHubServer_" .. tostring(plr.UserId) .. ".json"
		end

		saveRemote.OnServerInvoke = function(plr, action, data)
			if action == "load" then
				if canFile then
					local ok, res = pcall(function()
						local f = saveFileName(plr)
						if isfile(f) then return readfile(f) end
					end)
					if ok and type(res) == "string" then return res end
				end
				return memoryStore[plr]
			elseif action == "save" then
				if type(data) ~= "string" or #data > MAX_SIZE then return false end
				memoryStore[plr] = data
				if canFile then
					pcall(writefile, saveFileName(plr), data)
				end
				return true
			end
			return nil
		end

		------------------------------------------------------------------
		-- Camisa no céu
		-- Pega a camisa do jogador e cobre o céu inteiro com ela: em cima, nos lados e embaixo (todos veem)
		------------------------------------------------------------------
		local InsertService = game:GetService("InsertService")

		local shirtRemote = PouNew("RemoteEvent")
		shirtRemote.Name = "PouShirtSky"
		shirtRemote.Parent = ReplicatedStorage

		-- Música que toca (para todos) enquanto a Camisa no Céu estiver ligada.
		-- Cole aqui o ID do áudio, ex: "rbxassetid://123456789". Deixe "" para ficar sem música.
		local SKY_MUSIC_ID = "rbxassetid://136932193331774"
		local SKY_MUSIC_VOLUME = 0.6

		-- Imagem que cobre o céu (e o chão). Cole o ID do Decal/Imagem. Use 0 para usar a camisa do jogador.
		local SKY_IMAGE_ID = 109251560
		-- Zoom da imagem em cada lado do céu: 1 = imagem inteira, maior = imagem mais ampliada.
		local SKY_ZOOM = 4
		-- Troca o chão pela imagem também (true/false)
		local SKY_FLOOR = true
		-- Tamanho de cada repetição da imagem no chão, em studs (use um divisor de 2048: 32, 64, 128...)
		local FLOOR_TILE = 64

		local SKY_HEIGHT = 900 -- altura do painel acima do jogador
		local SKY_SIZE = Vector3.new(420, 1, 400)

		-- Fogo pequeno e vermelho espalhado pelo chão
		local FIRE_RADIUS = 55  -- até onde o fogo cobre o chão ao redor do jogador, em studs
		local FIRE_SPACING = 12 -- distância entre um fogo e outro (menor = mais fogo, maior = mais espaço)
		local FIRE_SIZE = 30    -- tamanho de cada fogo (30 é o máximo do Roblox)
		local FIRE_HEAT = 25    -- altura/força das chamas

		-- valores atuais (a opção "Configuração do Fogo" muda estes em tempo real)
		local fireSize = FIRE_SIZE
		local fireHeat = FIRE_HEAT
		local fireColor = Color3.fromRGB(255, 30, 30)
		local fireColor2 = Color3.fromRGB(140, 0, 0)

		-- Mapa avermelhado (leve). Mais claro = menos vermelho. Ex: 255,190,190 é mais fraco
		local RED_TINT = Color3.fromRGB(255, 175, 175)

		local skyParts = {} -- [player] = Part
		local floorParts = {} -- [player] = Model do chão
		local fireModels = {} -- [player] = Model dos fogos
		local lastSky = {}
		local pendingSky = {} -- [player] = último pedido que chegou rápido demais
		local skyTokens = {}  -- [player] = número do pedido mais recente
		local SKY_COOLDOWN = 1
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

		-- Céu de verdade: troca o Sky do Lighting pela imagem (aparece no céu mesmo com
		-- neblina/Atmosphere, que apagavam os painéis longe). Volta ao normal quando desliga.
		local Lighting = game:GetService("Lighting")
		local skyTex = {} -- [player] = imagem usada no céu
		local skyObj = nil
		local skyBackup = nil

		local function updateSkyLighting()
			local tex = nil
			for plr in pairs(skyParts) do
				if skyTex[plr] then
					tex = skyTex[plr]
					break
				end
			end

			if tex then
				if not skyBackup then
					skyBackup = { skies = {}, atmos = {} }
					for _, c in ipairs(Lighting:GetChildren()) do
						if c:IsA("Sky") and c ~= skyObj then
							table.insert(skyBackup.skies, c)
							c.Parent = nil
						elseif c:IsA("Atmosphere") then
							table.insert(skyBackup.atmos, { c, c.Density, c.Haze })
							c.Density = 0
							c.Haze = 0
						end
					end
				end
				if not skyObj then
					skyObj = Instance.new("Sky")
					skyObj.Name = "PouSkyShirt"
					skyObj.StarCount = 0
					skyObj.CelestialBodiesShown = false
				end
				skyObj.SkyboxBk = tex
				skyObj.SkyboxDn = tex
				skyObj.SkyboxFt = tex
				skyObj.SkyboxLf = tex
				skyObj.SkyboxRt = tex
				skyObj.SkyboxUp = tex
				skyObj.Parent = Lighting
			else
				if skyObj then skyObj.Parent = nil end
				if skyBackup then
					for _, s in ipairs(skyBackup.skies) do
						s.Parent = Lighting
					end
					for _, a in ipairs(skyBackup.atmos) do
						if a[1] and a[1].Parent then
							a[1].Density = a[2]
							a[1].Haze = a[3]
						end
					end
					skyBackup = nil
				end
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
			skyTex[plr] = nil
			pcall(function()
				plr:SetAttribute("PouSkyTex", nil)
			end)
			updateSkyLighting()
			updateRedTint()
		end

		local function thumb(assetId)
			return "rbxthumb://type=Asset&id=" .. assetId .. "&w=420&h=420"
		end

		-- Se o ID for de um Decal, pega a imagem de dentro dele; se não der, usa a miniatura.
		local imageCache = {}
		local function resolveImage(id)
			if imageCache[id] then return imageCache[id] end
			local ok, tex = pcall(function()
				local model = InsertService:LoadAsset(id)
				local d = model:FindFirstChildWhichIsA("Decal", true) or model:FindFirstChildWhichIsA("Texture", true)
				local t = d and d.Texture
				model:Destroy()
				return t
			end)
			local result
			if ok and type(tex) == "string" and tex ~= "" then
				result = tex
			else
				result = thumb(id)
			end
			imageCache[id] = result
			return result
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
			-- cada pedido ganha um número; se chegar um mais novo enquanto este carrega, este desiste
			local token = (skyTokens[plr] or 0) + 1
			skyTokens[plr] = token

			removeSky(plr)
			if not on then return end

			local tex = (SKY_IMAGE_ID ~= 0) and resolveImage(SKY_IMAGE_ID) or getShirtTexture(plr)
			if not tex then return end
			if not plr.Parent then return end
			if skyTokens[plr] ~= token then return end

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
			skyTex[plr] = tex
			-- os clientes leem este atributo para colocar a imagem em todos os objetos do mapa
			pcall(function()
				plr:SetAttribute("PouSkyTex", tex)
			end)
			updateSkyLighting()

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
				fire.Size = fireSize
				fire.Heat = fireHeat
				fire.Color = fireColor
				fire.SecondaryColor = fireColor2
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
			-- limite contra spam: se o pedido chegar rápido demais, não é perdido;
			-- o último pedido é aplicado quando o tempo passar (assim ligar de novo sempre funciona)
			local now = os.clock()
			local last = lastSky[plr]
			if last and now - last < SKY_COOLDOWN then
				local first = pendingSky[plr] == nil
				pendingSky[plr] = on
				if first then
					task.delay(SKY_COOLDOWN - (now - last), function()
						local want = pendingSky[plr]
						pendingSky[plr] = nil
						if want ~= nil and plr.Parent then
							lastSky[plr] = os.clock()
							setSky(plr, want)
						end
					end)
				end
				return
			end
			pendingSky[plr] = nil
			lastSky[plr] = now
			setSky(plr, on)
		end)

		local fireCfgRemote = PouNew("RemoteEvent")
		fireCfgRemote.Name = "PouFireCfg"
		fireCfgRemote.Parent = ReplicatedStorage

		fireCfgRemote.OnServerEvent:Connect(function(plr, size, heat, r, g, b)
			local function num(v) return typeof(v) == "number" and v == v end
			if num(size) then fireSize = math.clamp(size, 1, 30) end
			if num(heat) then fireHeat = math.clamp(heat, 1, 30) end
			if num(r) and num(g) and num(b) then
				r, g, b = math.clamp(r, 0, 255), math.clamp(g, 0, 255), math.clamp(b, 0, 255)
				fireColor = Color3.fromRGB(r, g, b)
				fireColor2 = Color3.fromRGB(r * 0.55, g * 0.55, b * 0.55)
			end
			-- aplica nos fogos que já existem
			for _, model in pairs(fireModels) do
				for _, d in ipairs(model:GetDescendants()) do
					if d:IsA("Fire") then
						d.Size = fireSize
						d.Heat = fireHeat
						d.Color = fireColor
						d.SecondaryColor = fireColor2
					end
				end
			end
		end)

		Players.PlayerRemoving:Connect(function(plr)
			removeSky(plr)
			lastSky[plr] = nil
			pendingSky[plr] = nil
			skyTokens[plr] = nil
		end)

		------------------------------------------------------------------
		-- Fantasmas na Cabeça
		-- Marca o jogador com o atributo "PouGhosts" (replica para todos os clientes,
		-- que desenham as imagens atrás da cabeça dele).
		------------------------------------------------------------------
		local ghostRemote = PouNew("RemoteEvent")
		ghostRemote.Name = "PouGhosts"
		ghostRemote.Parent = ReplicatedStorage

		ghostRemote.OnServerEvent:Connect(function(plr, on)
			if typeof(on) ~= "boolean" then return end
			plr:SetAttribute("PouGhosts", on)
		end)

		------------------------------------------------------------------
		-- Tela RGB
		-- Marca o jogador com o atributo "PouRGB" (replica para todos os clientes,
		-- que desenham a cor RGB animada por cima da tela).
		------------------------------------------------------------------
		local rgbRemote = PouNew("RemoteEvent")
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
		local burnRemote = PouNew("RemoteEvent")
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

		-- se o jogador renascer com a opção ligada, aplica de novo
		local function hookBurnPlayer(plr)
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

			if on then
				burnOn[plr] = true
				applyBurn(plr)
			else
				burnOn[plr] = nil
				clearBurn(plr)
			end
		end)

		Players.PlayerRemoving:Connect(function(plr)
			burnOn[plr] = nil
			burnSaved[plr] = nil
			lastBurn[plr] = nil
		end)

		------------------------------------------------------------------
		-- Tamanho do personagem, Rastro colorido e Aura arco-íris (todos veem)
		-- O cliente manda: FireServer(tipo, ligado, valor)
		------------------------------------------------------------------
		local fxRemote = PouNew("RemoteEvent")
		fxRemote.Name = "PouFx"
		fxRemote.Parent = ReplicatedStorage

		local RAINBOW = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 0, 0)),
			ColorSequenceKeypoint.new(0.17, Color3.fromRGB(255, 140, 0)),
			ColorSequenceKeypoint.new(0.33, Color3.fromRGB(255, 240, 0)),
			ColorSequenceKeypoint.new(0.5, Color3.fromRGB(0, 220, 60)),
			ColorSequenceKeypoint.new(0.67, Color3.fromRGB(0, 140, 255)),
			ColorSequenceKeypoint.new(0.83, Color3.fromRGB(110, 40, 255)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 0, 200)),
		})

		local fxState = {} -- [player] = { trail = true, aura = true, size = 1.5 }
		local FX_NAMES = {
			trail = { "PouTrail", "PouTrailA0", "PouTrailA1" },
			aura = { "PouAura" },
		}

		local function removeFx(char, kind)
			local names = FX_NAMES[kind]
			for _, d in ipairs(char:GetDescendants()) do
				if table.find(names, d.Name) then
					d:Destroy()
				end
			end
		end

		local function applyFx(plr, kind)
			local char = plr.Character
			local root = char and char:FindFirstChild("HumanoidRootPart")
			if not root then return end

			removeFx(char, kind)
			if not (fxState[plr] and fxState[plr][kind]) then return end

			if kind == "trail" then
				local a0 = Instance.new("Attachment")
				a0.Name = "PouTrailA0"
				a0.Position = Vector3.new(0, 1.6, 0)
				a0.Parent = root
				local a1 = Instance.new("Attachment")
				a1.Name = "PouTrailA1"
				a1.Position = Vector3.new(0, -1.6, 0)
				a1.Parent = root

				local trail = Instance.new("Trail")
				trail.Name = "PouTrail"
				trail.Attachment0 = a0
				trail.Attachment1 = a1
				trail.Color = RAINBOW
				trail.Lifetime = 1.2
				trail.MinLength = 0.05
				trail.LightEmission = 1
				trail.FaceCamera = true
				trail.Transparency = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 0),
					NumberSequenceKeypoint.new(1, 1),
				})
				trail.Parent = root
			elseif kind == "aura" then
				local pe = Instance.new("ParticleEmitter")
				pe.Name = "PouAura"
				pe.Texture = "rbxasset://textures/particles/sparkles_main.dds"
				pe.Color = RAINBOW
				pe.LightEmission = 1
				pe.Rate = 60
				pe.Lifetime = NumberRange.new(1, 1.8)
				pe.Speed = NumberRange.new(1, 3)
				pe.SpreadAngle = Vector2.new(180, 180)
				pe.Rotation = NumberRange.new(0, 360)
				pe.RotSpeed = NumberRange.new(-60, 60)
				pe.Size = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 0.7),
					NumberSequenceKeypoint.new(1, 0),
				})
				pe.Transparency = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 0.1),
					NumberSequenceKeypoint.new(1, 1),
				})
				pe.Parent = root
			end
		end

		local function applySize(plr)
			local char = plr.Character
			if not char then return end
			local factor = (fxState[plr] and fxState[plr].size) or 1
			pcall(function()
				-- guarda o tamanho original do personagem para poder voltar a ele
				local base = char:GetAttribute("PouBaseScale")
				if not base then
					base = char:GetScale()
					char:SetAttribute("PouBaseScale", base)
				end
				local target = base * factor
				if math.abs(char:GetScale() - target) > 0.001 then
					char:ScaleTo(target)
				end
			end)
		end

		fxRemote.OnServerEvent:Connect(function(plr, kind, on, value)
			if typeof(on) ~= "boolean" then return end
			if kind ~= "trail" and kind ~= "aura" and kind ~= "size" then return end

			fxState[plr] = fxState[plr] or {}
			if kind == "size" then
				if on and typeof(value) == "number" and value == value then
					fxState[plr].size = math.clamp(value, 0.2, 6)
				else
					fxState[plr].size = nil
				end
				applySize(plr)
			else
				fxState[plr][kind] = on or nil
				applyFx(plr, kind)
			end
		end)

		-- se o jogador renascer com algo ligado, aplica de novo
		local function hookFxPlayer(plr)
			plr.CharacterAppearanceLoaded:Connect(function()
				task.wait(0.2)
				if fxState[plr] then
					applyFx(plr, "trail")
					applyFx(plr, "aura")
					applySize(plr)
				end
			end)
		end
		for _, p in ipairs(Players:GetPlayers()) do
			hookFxPlayer(p)
		end
		Players.PlayerAdded:Connect(hookFxPlayer)

		Players.PlayerRemoving:Connect(function(plr)
			fxState[plr] = nil
		end)

		------------------------------------------------------------------
		-- Mostrar Imagem para Todos
		------------------------------------------------------------------
		local showImageRemote = PouNew("RemoteEvent")
		showImageRemote.Name = "PouShowImage"
		showImageRemote.Parent = ReplicatedStorage

		local lastShowImage = {}
		showImageRemote.OnServerEvent:Connect(function(plr)
			local now = os.clock()
			if lastShowImage[plr] and now - lastShowImage[plr] < 3 then return end
			lastShowImage[plr] = now
			showImageRemote:FireAllClients()
		end)

		Players.PlayerRemoving:Connect(function(plr)
			lastShowImage[plr] = nil
		end)

		------------------------------------------------------------------
		-- Mensagem na Tela (o texto passa pelo filtro do Roblox antes de ir para todos)
		------------------------------------------------------------------
		local TextService = game:GetService("TextService")

		local messageRemote = PouNew("RemoteEvent")
		messageRemote.Name = "PouMessage"
		messageRemote.Parent = ReplicatedStorage

		local lastMessage = {}
		messageRemote.OnServerEvent:Connect(function(plr, text)
			if typeof(text) ~= "string" then return end
			text = string.sub(text, 1, 120)
			if string.gsub(text, "%s", "") == "" then return end

			local now = os.clock()
			if lastMessage[plr] and now - lastMessage[plr] < 3 then return end
			lastMessage[plr] = now

			local ok, filtered = true, text
			if ok and type(filtered) == "string" and filtered ~= "" then
				messageRemote:FireAllClients(filtered, plr.DisplayName)
			end
		end)

		Players.PlayerRemoving:Connect(function(plr)
			lastMessage[plr] = nil
		end)

		------------------------------------------------------------------
		-- Tocador de Música (uma música para todos, em loop)
		-- O áudio precisa ser seu (ou do dono do jogo) ou do Roblox, senão fica mudo.
		------------------------------------------------------------------
		local SoundService = game:GetService("SoundService")

		local musicRemote = PouNew("RemoteEvent")
		musicRemote.Name = "PouMusic"
		musicRemote.Parent = ReplicatedStorage

		local musicSound = nil
		local lastMusic = {}

		musicRemote.OnServerEvent:Connect(function(plr, action, id, volume)
			if action == "stop" then
				if musicSound then
					musicSound:Destroy()
					musicSound = nil
				end
				return
			end

			local vol = 0.5
			if typeof(volume) == "number" and volume == volume then
				vol = math.clamp(volume, 0, 1)
			end

			if action == "volume" then
				if musicSound then musicSound.Volume = vol end
				return
			end

			if action == "play" then
				if typeof(id) ~= "number" or id ~= id or id < 1 or id > 1e14 or id % 1 ~= 0 then return end
				local now = os.clock()
				if lastMusic[plr] and now - lastMusic[plr] < 1 then return end
				lastMusic[plr] = now

				if musicSound then musicSound:Destroy() end
				musicSound = Instance.new("Sound")
				musicSound.Name = "PouMusicGlobal"
				musicSound.SoundId = "rbxassetid://" .. string.format("%d", id)
				musicSound.Volume = vol
				musicSound.Looped = true
				musicSound.Parent = SoundService
				musicSound:Play()
			end
		end)

		Players.PlayerRemoving:Connect(function(plr)
			lastMusic[plr] = nil
		end)


		------------------------------------------------------------------
		-- Ajudas para os recursos abaixo
		------------------------------------------------------------------
		local RunService = game:GetService("RunService")

		-- nome do filho de workspace que contém essa instância (para ignorar coisas "Pou...")
		local function topLevelName(inst)
			local cur = inst
			while cur and cur.Parent ~= workspace do
				cur = cur.Parent
			end
			return cur and cur.Name or ""
		end

		-- true se a peça faz parte de um personagem (jogador ou NPC)
		local function belongsToCharacter(inst)
			local cur = inst.Parent
			while cur and cur ~= workspace do
				if cur:IsA("Model") and cur:FindFirstChildOfClass("Humanoid") then
					return true
				end
				cur = cur.Parent
			end
			return false
		end

		------------------------------------------------------------------
		-- Objetos em Órbita
		-- Pega os objetos soltos do mapa e gira rápido em volta de quem ligou.
		-- Os objetos não colidem com quem ligou; quem encostar neles é arremessado.
		------------------------------------------------------------------
		local orbitRemote = PouNew("RemoteEvent")
		orbitRemote.Name = "PouOrbit"
		orbitRemote.Parent = ReplicatedStorage

		local flingRemote = PouNew("RemoteEvent")
		flingRemote.Name = "PouFling"
		flingRemote.Parent = ReplicatedStorage

		local ORBIT_MAX_PARTS = 300     -- limite de objetos girando por jogador
		local ORBIT_SPEED = 5           -- velocidade da órbita (radianos por segundo)
		local ORBIT_MIN_RADIUS = 9      -- raio do anel mais próximo, em studs
		local ORBIT_RING_GAP = 4        -- distância entre um anel e outro
		local ORBIT_RINGS = 4           -- quantos anéis
		local ORBIT_MAX_SIZE = 150      -- ignora só os gigantes (prédios inteiros)
		local ORBIT_RESCAN = 3          -- segundos entre buscas por objetos novos
		local FLING_POWER = 170         -- força horizontal do arremesso
		local FLING_UP = 95             -- força para cima do arremesso
		local FLING_COOLDOWN = 1.2      -- segundos até a mesma pessoa poder ser arremessada de novo

		local orbits = {}           -- [player] = { list = { entradas }, rescan = número }
		local claimed = {}          -- [peça raiz] = player
		local flingCooldown = {}    -- [player] = os.clock()
		local lastOrbitToggle = {}  -- [player] = os.clock()
		local orbitAngle = 0
		local orbitSpeed = ORBIT_SPEED         -- mudam pela configuração (PouOrbitCfg)
		local orbitDistance = ORBIT_MIN_RADIUS

		local function onOrbitTouch(owner, part, hit)
			local model = hit:FindFirstAncestorOfClass("Model")
			if not model then return end
			local victim = Players:GetPlayerFromCharacter(model)
			if not victim or victim == owner then return end -- quem ligou nunca é arremessado

			local now = os.clock()
			if flingCooldown[victim] and now - flingCooldown[victim] < FLING_COOLDOWN then return end
			local vRoot = model:FindFirstChild("HumanoidRootPart")
			if not vRoot then return end
			flingCooldown[victim] = now

			local away = vRoot.Position - part.Position
			away = Vector3.new(away.X, 0, away.Z)
			if away.Magnitude < 0.1 then
				away = Vector3.new(math.random() + 0.1, 0, math.random() - 0.5)
			end
			local vel = away.Unit * FLING_POWER + Vector3.new(0, FLING_UP, 0)

			-- o cliente da vítima é quem manda no próprio personagem, então ele aplica a velocidade
			flingRemote:FireClient(victim, vel)
			pcall(function()
				vRoot.AssemblyLinearVelocity = vel
			end)
		end

		-- placa grande e achatada = chão (fica no lugar para você não cair no vazio)
		local function isSlab(p)
			local sz = p.Size
			local lo = math.min(sz.X, sz.Y, sz.Z)
			local hi = math.max(sz.X, sz.Y, sz.Z)
			local mid = sz.X + sz.Y + sz.Z - lo - hi
			return lo <= 30 and mid >= 60
		end

		-- procura objetos para girar: primeiro os soltos (sem Anchored); se faltar, objetos pequenos
		-- do mapa que estão ancorados (decoração, caixas, etc.) também entram
		local function collectLoose(owner, limit)
			local ownerRoot = owner.Character and owner.Character:FindFirstChild("HumanoidRootPart")
			if not ownerRoot then return {} end

			local seen, loose, fixed = {}, {}, {}
			for _, d in ipairs(workspace:GetDescendants()) do
				if d:IsA("BasePart") and not d:IsA("Terrain") then
					if not d.Anchored then
						local root = d.AssemblyRootPart
						if root and not seen[root] then
							seen[root] = true
							if not root.Anchored
								and not claimed[root]
								and root.Size.Magnitude <= ORBIT_MAX_SIZE
								and string.sub(topLevelName(root), 1, 3) ~= "Pou"
								and not belongsToCharacter(root) then
								table.insert(loose, root)
							end
						end
					elseif not seen[d] then
						seen[d] = true
						if not claimed[d]
							and d.Size.Magnitude <= ORBIT_MAX_SIZE
							and not isSlab(d)
							and d.Transparency < 0.9
							and not d:IsA("SpawnLocation")
							and string.sub(topLevelName(d), 1, 3) ~= "Pou"
							and not belongsToCharacter(d) then
							table.insert(fixed, d)
						end
					end
				end
			end

			-- os mais próximos primeiro
			local origin = ownerRoot.Position
			local function byDistance(a, b)
				return (a.Position - origin).Magnitude < (b.Position - origin).Magnitude
			end
			table.sort(loose, byDistance)
			table.sort(fixed, byDistance)

			local list = {}
			for _, p in ipairs(loose) do
				if #list >= limit then break end
				table.insert(list, p)
			end
			for _, p in ipairs(fixed) do
				if #list >= limit then break end
				table.insert(list, p)
			end
			return list
		end

		local function claimPart(owner, o, root)
			local wasAnchored = root.Anchored
			local origCF = root.CFrame
			local parts, conns = {}, {}
			if wasAnchored then
				table.insert(parts, { part = root, canCollide = root.CanCollide })
			else
				local hasRoot = false
				for _, p in ipairs(root:GetConnectedParts(true)) do
					if p == root then hasRoot = true end
					table.insert(parts, { part = p, canCollide = p.CanCollide })
				end
				if not hasRoot then
					table.insert(parts, { part = root, canCollide = root.CanCollide })
				end
			end

			for _, e in ipairs(parts) do
				-- sem colisão: o objeto nunca empurra nem bate no seu personagem
				e.part.CanCollide = false
				table.insert(conns, e.part.Touched:Connect(function(hit)
					onOrbitTouch(owner, e.part, hit)
				end))
			end
			root.Anchored = true
			claimed[root] = owner

			local index = #o.list + 1
			local layer = (index - 1) % ORBIT_RINGS
			table.insert(o.list, {
				root = root,
				parts = parts,
				conns = conns,
				wasAnchored = wasAnchored,
				origCF = origCF,
				layer = layer,
				height = (layer - (ORBIT_RINGS - 1) / 2) * 2.5 + 1,
				phase = index * 2.399963, -- ângulo dourado: espalha bem pelo anel
				tilt = math.random() * 6,
				tiltSpeed = 2 + math.random() * 4,
			})
		end

		local function releaseEntry(e)
			claimed[e.root] = nil
			for _, c in ipairs(e.conns) do
				c:Disconnect()
			end
			for _, pe in ipairs(e.parts) do
				if pe.part.Parent then
					pe.part.CanCollide = pe.canCollide
				end
			end
			if e.root.Parent then
				if e.wasAnchored then
					e.root.CFrame = e.origCF -- objeto do mapa volta para o lugar de origem
				else
					e.root.Anchored = false
					e.root.AssemblyLinearVelocity = Vector3.zero
					e.root.AssemblyAngularVelocity = Vector3.zero
				end
			end
		end

		local function stopOrbit(plr)
			local o = orbits[plr]
			if not o then return end
			orbits[plr] = nil
			for _, e in ipairs(o.list) do
				releaseEntry(e)
			end
		end

		local function fillOrbit(plr, o)
			local room = ORBIT_MAX_PARTS - #o.list
			if room <= 0 then return end
			for _, root in ipairs(collectLoose(plr, room)) do
				claimPart(plr, o, root)
			end
		end

		local orbitInfoRemote = PouNew("RemoteEvent")
		orbitInfoRemote.Name = "PouOrbitInfo"
		orbitInfoRemote.Parent = ReplicatedStorage

		local function startOrbit(plr)
			stopOrbit(plr)
			local o = { list = {}, rescan = ORBIT_RESCAN }
			orbits[plr] = o
			fillOrbit(plr, o)
			orbitInfoRemote:FireClient(plr, #o.list)
		end

		RunService.Heartbeat:Connect(function(dt)
			if next(orbits) == nil then return end
			orbitAngle += dt * orbitSpeed

			for plr, o in pairs(orbits) do
				-- tira da lista o que foi destruído e procura objetos novos de tempos em tempos
				o.rescan -= dt
				if o.rescan <= 0 then
					o.rescan = ORBIT_RESCAN
					for i = #o.list, 1, -1 do
						local e = o.list[i]
						if not e.root.Parent then
							releaseEntry(e)
							table.remove(o.list, i)
						end
					end
					fillOrbit(plr, o)
				end

				local root = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart")
				if root then
					local center = root.Position
					for _, e in ipairs(o.list) do
						if e.root.Parent then
							local a = orbitAngle + e.phase
							local radius = orbitDistance + e.layer * ORBIT_RING_GAP
							local y = e.height + math.sin(orbitAngle * 1.5 + e.phase) * 1.5
							local pos = center + Vector3.new(math.cos(a) * radius, y, math.sin(a) * radius)
							e.tilt += dt * e.tiltSpeed
							e.root.CFrame = CFrame.new(pos) * CFrame.Angles(e.tilt, e.tilt * 0.7, 0)
						end
					end
				end
			end
		end)

		orbitRemote.OnServerEvent:Connect(function(plr, on)
			if typeof(on) ~= "boolean" then return end
			if on then
				local now = os.clock()
				if lastOrbitToggle[plr] and now - lastOrbitToggle[plr] < 0.5 then return end
				lastOrbitToggle[plr] = now
				startOrbit(plr)
			else
				stopOrbit(plr) -- desligar nunca é bloqueado
			end
		end)

		-- configuração da órbita: velocidade (rad/s) e distância do anel mais próximo (studs)
		local orbitCfgRemote = PouNew("RemoteEvent")
		orbitCfgRemote.Name = "PouOrbitCfg"
		orbitCfgRemote.Parent = ReplicatedStorage

		orbitCfgRemote.OnServerEvent:Connect(function(plr, speed, distance)
			if typeof(speed) == "number" and speed == speed then
				orbitSpeed = math.clamp(speed, 0.5, 30)
			end
			if typeof(distance) == "number" and distance == distance then
				orbitDistance = math.clamp(distance, 3, 80)
			end
		end)

		Players.PlayerRemoving:Connect(function(plr)
			stopOrbit(plr)
			flingCooldown[plr] = nil
			lastOrbitToggle[plr] = nil
		end)

		------------------------------------------------------------------
		-- Aviso de Jogo Crackeado
		-- Fica na tela de todos (em hebraico, no meio, pequeno, com a tela cinza
		-- transparente) e só some quando a opção for desligada.
		------------------------------------------------------------------
		local crackRemote = PouNew("RemoteEvent")
		crackRemote.Name = "PouCrack"
		crackRemote.Parent = ReplicatedStorage

		local crackShowRemote = PouNew("RemoteEvent")
		crackShowRemote.Name = "PouCrackShow"
		crackShowRemote.Parent = ReplicatedStorage

		local crackOwner = nil -- quem ligou; o aviso fica na tela de todos até alguém desligar

		crackRemote.OnServerEvent:Connect(function(plr, on)
			if typeof(on) ~= "boolean" then return end
			crackOwner = on and plr or nil
			crackShowRemote:FireAllClients(on)
		end)

		-- quem entra com o aviso ligado também vê
		Players.PlayerAdded:Connect(function(plr)
			if crackOwner then
				task.delay(3, function()
					if crackOwner and plr.Parent then
						crackShowRemote:FireClient(plr, true)
					end
				end)
			end
		end)

		Players.PlayerRemoving:Connect(function(plr)
			if crackOwner == plr then
				crackOwner = nil
				crackShowRemote:FireAllClients(false)
			end
		end)

		------------------------------------------------------------------
		-- Chão Girando Inclinado
		-- Pega os chãos grandes do mapa (Baseplate etc.), inclina 75° e gira.
		-- Terrain não pode ser girado: se não houver nenhum chão em peça, cria uma plataforma
		-- grande no chão para girar.
		------------------------------------------------------------------
		local floorRemote = PouNew("RemoteEvent")
		floorRemote.Name = "PouFloorSpin"
		floorRemote.Parent = ReplicatedStorage

		local FLOOR_TILT_DEFAULT = 75  -- inclinação padrão, em graus
		local FLOOR_MAX_PARTS = 600
		local FLOOR_FALLBACK_SIZE = 600

		local floorState = nil -- { owner, list = { {part, cf, rot, fallback} }, angle, speed }

		local function halfHeight(p)
			local cf, sz = p.CFrame, p.Size
			return (math.abs(cf.RightVector.Y) * sz.X + math.abs(cf.UpVector.Y) * sz.Y + math.abs(cf.LookVector.Y) * sz.Z) / 2
		end

		-- Acha o chão de verdade: a peça sob os pés de quem ligou + todas as peças ancoradas
		-- cujo topo está na mesma altura. Tudo gira junto, como uma placa só, em volta de quem ligou.
		local function collectFloors(plr)
			local root = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart")
			if not root then return nil end

			local chars = {}
			for _, p in ipairs(Players:GetPlayers()) do
				if p.Character then table.insert(chars, p.Character) end
			end
			local params = RaycastParams.new()
			params.FilterType = Enum.RaycastFilterType.Exclude
			params.FilterDescendantsInstances = chars
			local hit = workspace:Raycast(root.Position, Vector3.new(0, -300, 0), params)
			local groundY = hit and hit.Position.Y or (root.Position.Y - 3)
			local pivot = CFrame.new(root.Position.X, groundY, root.Position.Z)
			local inv = pivot:Inverse()

			local list, seen = {}, {}
			local function add(p, fallback)
				seen[p] = true
				table.insert(list, { part = p, cf = p.CFrame, rel = inv * p.CFrame, fallback = fallback })
			end

			local under = hit and hit.Instance
			if under and under:IsA("BasePart") and not under:IsA("Terrain") and under.Anchored then
				add(under, false)
			end

			for _, d in ipairs(workspace:GetDescendants()) do
				if #list >= FLOOR_MAX_PARTS then break end
				if d:IsA("BasePart") and not d:IsA("Terrain") and d.Anchored and d.CanCollide
					and not seen[d]
					and string.sub(topLevelName(d), 1, 3) ~= "Pou"
					and not belongsToCharacter(d) then
					local hh = halfHeight(d)
					local flat = Vector3.new(d.Position.X - pivot.Position.X, 0, d.Position.Z - pivot.Position.Z).Magnitude
					if hh * 2 <= 40 and math.abs(d.Position.Y + hh - groundY) <= 4 and flat <= 1500 then
						add(d, false)
					end
				end
			end

			if #list == 0 then
				-- o chão é Terrain (o Roblox não deixa girar Terrain): cria uma plataforma no lugar
				local plat = Instance.new("Part")
				plat.Name = "PouSpinFloor"
				plat.Anchored = true
				plat.Material = Enum.Material.SmoothPlastic
				plat.Color = Color3.fromRGB(60, 60, 72)
				plat.Size = Vector3.new(FLOOR_FALLBACK_SIZE, 2, FLOOR_FALLBACK_SIZE)
				plat.CFrame = pivot * CFrame.new(0, -1 + 0.05, 0)
				plat.Parent = workspace
				add(plat, true)
			end
			return list, pivot
		end

		local function stopFloor()
			local st = floorState
			if not st then return end
			floorState = nil
			local parts, cfs = {}, {}
			for _, e in ipairs(st.list) do
				if e.fallback then
					e.part:Destroy()
				elseif e.part.Parent then
					table.insert(parts, e.part)
					table.insert(cfs, e.cf)
				end
			end
			if #parts > 0 then
				workspace:BulkMoveTo(parts, cfs, Enum.BulkMoveMode.FireCFrameChanged)
			end
		end

		RunService.Heartbeat:Connect(function(dt)
			local st = floorState
			if not st then return end
			st.angle += dt * st.speed
			-- placa inclinada que gira em volta do eixo vertical (o lado inclinado vai rodando)
			local spin = st.pivot * CFrame.Angles(0, st.angle, 0) * CFrame.Angles(math.rad(st.tilt), 0, 0)
			local parts, cfs = {}, {}
			for _, e in ipairs(st.list) do
				if e.part.Parent then
					table.insert(parts, e.part)
					table.insert(cfs, spin * e.rel)
				end
			end
			if #parts > 0 then
				workspace:BulkMoveTo(parts, cfs, Enum.BulkMoveMode.FireCFrameChanged)
			end
		end)

		floorRemote.OnServerEvent:Connect(function(plr, on, speed, tilt)
			if typeof(on) ~= "boolean" then return end
			local sp = 1 -- radianos por segundo (slider 10 = 1)
			if typeof(speed) == "number" and speed == speed then
				sp = math.clamp(speed, 0, 30) * 0.1
			end
			local tl = FLOOR_TILT_DEFAULT
			if typeof(tilt) == "number" and tilt == tilt then
				tl = math.clamp(tilt, 0, 180)
			end

			if on then
				if floorState then
					floorState.speed = sp -- já ligado: só muda velocidade e inclinação
					floorState.tilt = tl
					return
				end
				local list, pivot = collectFloors(plr)
				if not list then return end
				floorState = { owner = plr, list = list, pivot = pivot, angle = 0, speed = sp, tilt = tl }
			else
				stopFloor()
			end
		end)

		Players.PlayerRemoving:Connect(function(plr)
			if floorState and floorState.owner == plr then
				stopFloor()
			end
		end)


		------------------------------------------------------------------
		-- Part Giratória
		-- Você pega uma part com o mouse; ela gira muito rápido em torno dela mesma e segue o
		-- mouse. Quem ela tocar (jogador, NPC ou objeto solto) é arremessado para longe.
		-- Pedidos do cliente: "grab" (part, velocidade), "move" (posição), "speed", "release".
		------------------------------------------------------------------
		local grabRemote = PouNew("RemoteEvent")
		grabRemote.Name = "PouGrab"
		grabRemote.Parent = ReplicatedStorage

		local GRAB_MAX_SIZE = 2048  -- limite de tamanho da part
		local GRAB_REACH = 500      -- distância máxima entre você e a part, em studs
		local GRAB_FOLLOW = 18      -- quão rápido a part segue o mouse
		local GRAB_FLING = 260      -- força horizontal do arremesso
		local GRAB_FLING_UP = 120   -- força para cima
		local GRAB_COOLDOWN = 0.6   -- segundos até arremessar a mesma coisa de novo

		local grabs = {}                                  -- [player] = estado da part segurada
		local grabHit = setmetatable({}, { __mode = "k" }) -- [instância] = os.clock() do último arremesso

		local function awayVelocity(from, to)
			local away = Vector3.new(from.X - to.X, 0, from.Z - to.Z)
			if away.Magnitude < 0.1 then
				away = Vector3.new(math.random() + 0.1, 0, math.random() - 0.5)
			end
			return away.Unit * GRAB_FLING + Vector3.new(0, GRAB_FLING_UP, 0)
		end

		local function onGrabTouch(owner, part, hit)
			local now = os.clock()
			local model = hit:FindFirstAncestorOfClass("Model")
			local hum = model and model:FindFirstChildOfClass("Humanoid")

			-- pessoa (jogador ou NPC)
			if model and hum then
				local victim = Players:GetPlayerFromCharacter(model)
				if victim == owner then return end
				local vRoot = model:FindFirstChild("HumanoidRootPart")
				if not vRoot then return end
				if grabHit[vRoot] and now - grabHit[vRoot] < GRAB_COOLDOWN then return end
				grabHit[vRoot] = now
				local vel = awayVelocity(vRoot.Position, part.Position)
				if victim then
					flingRemote:FireClient(victim, vel) -- o cliente da vítima aplica a velocidade
				end
				pcall(function()
					vRoot.AssemblyLinearVelocity = vel
				end)
				return
			end

			-- objeto solto
			if hit:IsA("BasePart") and not hit.Anchored and hit ~= part then
				local root = hit.AssemblyRootPart
				if not root or root.Anchored or claimed[root] then return end
				if string.sub(topLevelName(root), 1, 3) == "Pou" then return end
				if grabHit[root] and now - grabHit[root] < GRAB_COOLDOWN then return end
				grabHit[root] = now
				pcall(function()
					root:SetNetworkOwner(nil) -- o servidor passa a controlar o objeto para ele voar de verdade
				end)
				root.AssemblyLinearVelocity = awayVelocity(root.Position, part.Position)
			end
		end

		local function releaseGrab(plr, notify)
			local g = grabs[plr]
			if not g then return end
			grabs[plr] = nil
			for _, c in ipairs(g.conns) do
				c:Disconnect()
			end
			claimed[g.part] = nil
			for _, pe in ipairs(g.parts) do
				if pe.part.Parent then
					pe.part.CanCollide = pe.canCollide
				end
			end
			-- peça que era solta volta a cair; peça do mapa (ancorada) fica onde você largou
			if g.part.Parent and not g.wasAnchored then
				g.part.Anchored = false
				g.part.AssemblyLinearVelocity = Vector3.zero
				g.part.AssemblyAngularVelocity = Vector3.zero
			end
			if notify and plr.Parent then
				grabRemote:FireClient(plr, "state", false)
			end
		end

		-- devolve true, ou false + o motivo (o cliente mostra o motivo na tela)
		local function validGrabTarget(plr, part)
			if typeof(part) ~= "Instance" or not part:IsA("BasePart") then return false, "Isso não é uma part" end
			if part:IsA("Terrain") then return false, "Terrain não pode ser segurado" end
			if not part:IsDescendantOf(workspace) then return false, "Part fora do mapa" end
			if claimed[part] or claimed[part.AssemblyRootPart] then return false, "Essa part já está em uso (órbita ou outro jogador)" end
			if part.Size.Magnitude > GRAB_MAX_SIZE then return false, "Part grande demais" end
			if string.sub(topLevelName(part), 1, 3) == "Pou" then return false, "Essa part é do Pou e não pode ser segurada" end
			if belongsToCharacter(part) then return false, "Não dá para segurar personagens" end
			local root = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart")
			if not root then return false, "Seu personagem não foi encontrado" end
			if (part.Position - root.Position).Magnitude > GRAB_REACH then return false, "Part longe demais" end
			return true
		end

		grabRemote.OnServerEvent:Connect(function(plr, action, a, b)
			if action == "grab" then
				local ok, reason = validGrabTarget(plr, a)
				if not ok then
					grabRemote:FireClient(plr, "state", false, reason)
					return
				end
				releaseGrab(plr, false)

				local part = a
				local wasAnchored = part.Anchored
				local parts, conns = {}, {}
				if wasAnchored then
					table.insert(parts, { part = part, canCollide = part.CanCollide })
				else
					local hasPart = false
					for _, p in ipairs(part:GetConnectedParts(true)) do
						if p == part then hasPart = true end
						table.insert(parts, { part = p, canCollide = p.CanCollide })
					end
					if not hasPart then
						table.insert(parts, { part = part, canCollide = part.CanCollide })
					end
				end
				for _, e in ipairs(parts) do
					e.part.CanCollide = false -- não empurra nem bate em você
					table.insert(conns, e.part.Touched:Connect(function(hit)
						onGrabTouch(plr, part, hit)
					end))
				end
				part.Anchored = true
				claimed[part] = plr

				local speed = 40
				if typeof(b) == "number" and b == b then speed = math.clamp(b, 1, 100) end
				grabs[plr] = {
					part = part, parts = parts, conns = conns, wasAnchored = wasAnchored,
					pos = part.Position, target = part.Position, angle = 0, speed = speed,
				}

			elseif action == "move" then
				local g = grabs[plr]
				local root = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart")
				if g and root and typeof(a) == "Vector3" and a.Magnitude == a.Magnitude
					and (a - root.Position).Magnitude <= GRAB_REACH then
					g.target = a
				end

			elseif action == "speed" then
				local g = grabs[plr]
				if g and typeof(a) == "number" and a == a then
					g.speed = math.clamp(a, 1, 100)
				end

			elseif action == "release" then
				releaseGrab(plr, false)
			end
		end)

		RunService.Heartbeat:Connect(function(dt)
			for plr, g in pairs(grabs) do
				if not g.part.Parent or not plr.Parent then
					releaseGrab(plr, true)
				else
					g.angle += dt * g.speed -- gira em torno dela mesma, em vários eixos
					g.pos = g.pos:Lerp(g.target, math.min(1, dt * GRAB_FOLLOW))
					g.part.CFrame = CFrame.new(g.pos) * CFrame.Angles(g.angle * 0.6, g.angle, g.angle * 0.3)
				end
			end
		end)

		Players.PlayerRemoving:Connect(function(plr)
			releaseGrab(plr, false)
		end)

	end)
	if not okSrv then warn("[Pou Hub] erro no módulo servidor local: " .. tostring(errSrv)) end
	return folder
end)()

-- Pou Hub (Gui e funções)

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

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
	snd.Volume = SOUND_VOLUME * (SOUNDS._mul or 1)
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
-- Versão, atualizações e nomes das opções
------------------------------------------------------------------
local SCRIPT_VERSION = "2.2.0"
local CHANGELOG = {
	{
		v = "2.2.0", date = "13/12/2026",
		items = {
			"Nova opção: Anti-Fling (impede que outros jogadores te arremessem)",
			"PouServer agora é local e está dentro deste arquivo: um único LocalScript",
			"Efeitos que dependiam do servidor agora funcionam só na sua tela",
		},
	},
	{
		v = "2.1.0", date = "12/12/2026",
		items = {
			"Nova aba Início: seu perfil e as atualizações do script",
			"Marcador de Acerto: um X azul quando o tiro causa dano",
			"Fly: Controles - Space sobe, Ctrl (ou Q) desce, roda do mouse muda a velocidade",
			"ESP: Cor por Distância e Setas nas Bordas da tela",
			"Painel: Relógio e FPS em vidro (arrastável)",
			"Log de Ações: histórico do que você ligou e desligou",
			"Nomes das opções revisados e variantes agrupadas",
			"Tela de carregamento com a versão e dicas",
		},
	},
	{
		v = "2.0.0", date = "12/12/2026",
		items = {
			"Liquid Glass: botão para ligar e desligar, mais a cor Transparente",
			"Fundo preto com espaço e estrelas caindo",
			"Key system e tela de carregamento redesenhados",
			"Fly com animação nova e correção do shift lock",
			"Hitbox Aumentada para todos os jogadores",
			"Linha do Tiro azul, mais grossa, precisa e só quando o tiro sai",
			"Funções em ordem alfabética",
		},
	},
}
local LOAD_TIPS = {
	"Dica: Space sobe e Ctrl desce com o Fly: Controles ligado",
	"Dica: a roda do mouse muda a velocidade do Fly",
	"Dica: Gui: Liquid Glass liga e desliga o vidro",
	"Dica: a cor Transparente deixa a Gui bem clara",
	"Dica: o Log de Ações mostra tudo que você ligou",
	"Dica: veja as novidades na aba Início",
}

-- Nome exibido (em português) de cada opção. A chave antiga continua sendo
-- usada por dentro, então suas configurações salvas não se perdem.
local PT_NAMES = {
	["Velocidade"] = "Velocidade de Corrida",
	["Velocidade na Água"] = "Velocidade de Corrida: Na Água",
	["Velocidade no Ar"] = "Velocidade de Corrida: No Ar",
	["Fly"] = "Voar (Fly)",
	["Super Pulo"] = "Pulo Alto",
	["Planar com o Pulo"] = "Pulo: Planar no Ar",
	["Bunny Hop"] = "Pulo: Bunny Hop",
	["Noclip"] = "Atravessar Paredes (Noclip)",
	["Fling"] = "Arremessar Jogadores (Fling)",
	["Anti-Fling"] = "Proteção: Anti-Fling",
	["Teclado"] = "Teclado Virtual",
	["Campo de Visão"] = "Câmera: Campo de Visão",
	["Câmera Livre"] = "Câmera: Livre",
	["Sensibilidade da Câmera"] = "Câmera: Sensibilidade",
	["Zoom Máximo da Câmera"] = "Câmera: Zoom Máximo",
	["Zoom Mínimo da Câmera"] = "Câmera: Zoom Mínimo",
	["Luz Total"] = "Luz Total (Sem Escuridão)",
	["Invencível"] = "Invencibilidade",
	["ESP dos Jogadores"] = "ESP: Jogadores",
	["Nomes dos Jogadores"] = "ESP: Nomes",
	["Vida dos Jogadores"] = "ESP: Vida (Número)",
	["ESP: Cor do Time"] = "ESP: Usar Cor do Time",
	["Outline do ESP"] = "ESP: Contorno",
	["Barra de Vida"] = "ESP: Barra de Vida",
	["Item na Mão"] = "ESP: Item na Mão",
	["Esconder Meu Time"] = "ESP: Esconder Meu Time",
	["Tracers"] = "ESP: Linhas (Tracers)",
	["Caixa 2D"] = "ESP: Caixa 2D",
	["Distância com Cor"] = "ESP: Distância Colorida",
	["Esqueleto"] = "ESP: Esqueleto",
	["Cor para Pouca Vida"] = "ESP: Cor de Vida Baixa",
	["Cor do ESP"] = "ESP: Cor Personalizada",
	["ESP de Itens"] = "ESP: Itens do Mapa",
	["Seta do Mais Próximo"] = "ESP: Seta do Mais Próximo",
	["Alcance do Radar"] = "Radar 2D: Alcance",
	["Mira"] = "Mira (Crosshair)",
	["Tamanho da Mira"] = "Mira: Tamanho",
	["Aimbot: Seta do Mouse"] = "Aimbot: Mirar no Cursor",
	["Aimbot: Botão Direito"] = "Aimbot: Só com Botão Direito",
	["Aimbot: Previsão"] = "Aimbot: Previsão de Movimento",
	["Hitbox: Mostrar"] = "Hitbox: Mostrar Caixa",
	["Tela RGB"] = "Tela Arco-Íris (RGB)",
	["Girar"] = "Girar Personagem",
	["Modo FPS"] = "Modo FPS (Desempenho)",
	["Teleporte por Clique"] = "Teleporte: Clicar para Ir",
	["Sem Animação no Teleporte"] = "Teleporte: Sem Animação",
	["Seguir Jogador"] = "Observar: Seguir Jogador",
	["Avisar Entrada e Saída"] = "Avisar Quando Jogador Entra ou Sai",
	["Repetir Caminho em Loop"] = "Caminho: Repetir em Loop",
	["Cantos da Gui"] = "Gui: Cantos Arredondados",
	["Transparência da Gui"] = "Gui: Transparência",
	["Tamanho da Gui"] = "Gui: Tamanho",
	["Tamanho da Bolinha"] = "Gui: Tamanho da Bolinha",
	["Fonte da Gui"] = "Gui: Fonte",
	["Cor do tema"] = "Gui: Cor do Tema",
	["Volume dos Sons da Gui"] = "Gui: Volume dos Sons",
	["Liquid Glass"] = "Gui: Liquid Glass",
	["Modo Compacto"] = "Gui: Modo Compacto",
	["Lista de Funções Ativas"] = "Gui: Lista de Funções Ativas",
	["FPS e Ping Flutuante"] = "Painel: FPS e Ping",
}

------------------------------------------------------------------
-- Visual: espaço com estrelas caindo + liquid glass
------------------------------------------------------------------
-- Controle do Liquid Glass (o botão "Liquid Glass" na Gui liga/desliga tudo isso)
local Glass = {
	on = true,
	clear = false,  -- modo "Transparente": vidro bem claro, quase sem cor
	layers = {},    -- { objeto, somenteNoVidroColorido }
	fns = {},       -- funções chamadas ao ligar/desligar
	clearFns = {},  -- funções chamadas ao entrar/sair do modo transparente
	cards = setmetatable({}, { __mode = "k" }),
	buttons = setmetatable({}, { __mode = "k" }),
	CLEAR_COLOR = Color3.fromRGB(140, 160, 200),
}
function Glass.addLayer(o, hideInClear)
	table.insert(Glass.layers, { o, hideInClear })
end
function Glass.addFn(f)
	table.insert(Glass.fns, f)
end
function Glass.addClearFn(f)
	table.insert(Glass.clearFns, f)
end
function Glass.btnAlpha()
	return Glass.clear and 0.72 or 0.45
end
function Glass.cardAlpha()
	return Glass.clear and 0.72 or 0.4
end
function Glass.refresh()
	for _, l in ipairs(Glass.layers) do
		if l[1].Parent then
			l[1].Visible = Glass.on and not (Glass.clear and l[2])
		end
	end
end
function Glass.set(on)
	Glass.on = on
	Glass.refresh()
	for _, f in ipairs(Glass.fns) do
		pcall(f, on)
	end
end
function Glass.setClear(on)
	if Glass.clear == on then return end
	Glass.clear = on
	Glass.refresh()
	for _, f in ipairs(Glass.clearFns) do
		pcall(f, on)
	end
	for _, f in ipairs(Glass.fns) do
		pcall(f, Glass.on)
	end
end

-- manchas de luz coloridas que flutuam devagar (efeito líquido)
local function createOrbs(parent, radius, isActive)
	local layer = Instance.new("Frame")
	layer.Name = "PouOrbs"
	layer.Size = UDim2.fromScale(1, 1)
	layer.BackgroundTransparency = 1
	layer.BorderSizePixel = 0
	layer.ClipsDescendants = true
	layer.ZIndex = 0
	layer.Active = false
	layer.Parent = parent

	local rng = Random.new()
	local colors = { THEME.accent, Color3.fromRGB(34, 211, 238), Color3.fromRGB(217, 70, 239) }
	local blobs = {}
	for i, col in ipairs(colors) do
		local holder = Instance.new("Frame")
		holder.Size = UDim2.fromOffset(0, 0)
		holder.BackgroundTransparency = 1
		holder.BorderSizePixel = 0
		holder.Parent = layer
		local sc = Instance.new("UIScale")
		sc.Parent = holder
		for r = 1, 12 do
			local d = radius * 2 * (1 - (r - 1) / 14)
			local ring = Instance.new("Frame")
			ring.AnchorPoint = Vector2.new(0.5, 0.5)
			ring.Position = UDim2.fromOffset(0, 0)
			ring.Size = UDim2.fromOffset(d, d)
			ring.BackgroundColor3 = col
			ring.BackgroundTransparency = 0.982
			ring.BorderSizePixel = 0
			ring.Active = false
			ring.Parent = holder
			corner(ring, 1000)
		end
		blobs[i] = {
			holder = holder, sc = sc,
			ax = rng:NextNumber(0.28, 0.46), ay = rng:NextNumber(0.25, 0.42),
			fx = rng:NextNumber(0.08, 0.16), fy = rng:NextNumber(0.07, 0.15),
			px = rng:NextNumber(0, 6.28), py = rng:NextNumber(0, 6.28),
			fs = rng:NextNumber(0.2, 0.4), ps = rng:NextNumber(0, 6.28),
		}
	end

	local t = 0
	local conn
	conn = RunService.Heartbeat:Connect(function(dt)
		if not layer.Parent then
			conn:Disconnect()
			return
		end
		if not layer.Visible or (isActive and not isActive()) then return end
		t += math.min(dt, 0.1)
		for _, b in ipairs(blobs) do
			b.holder.Position = UDim2.fromScale(
				0.5 + b.ax * math.sin(t * b.fx + b.px),
				0.5 + b.ay * math.sin(t * b.fy + b.py)
			)
			b.sc.Scale = 1 + 0.16 * math.sin(t * b.fs + b.ps)
		end
	end)
	return layer
end

local function createSpace(parent, count, isActive)
	local space = Instance.new("Frame")
	space.Name = "PouSpace"
	space.Size = UDim2.fromScale(1, 1)
	space.BackgroundTransparency = 1
	space.BorderSizePixel = 0
	space.ClipsDescendants = true
	space.ZIndex = 0
	space.Active = false
	space.Parent = parent

	local rng = Random.new()
	-- camadas: pequenas e lentas (longe) -> estrelas cadentes rápidas (perto)
	local LAYERS = {
		{ size = Vector2.new(1, 1), speed = 0.06, alpha = 0.45, tw = 2.2 },
		{ size = Vector2.new(2, 2), speed = 0.11, alpha = 0.2, tw = 1.6 },
		{ size = Vector2.new(2, 8), speed = 0.28, alpha = 0.05, tw = 0 },
	}
	local stars = {}
	for i = 1, count do
		local r = rng:NextNumber()
		local li = (r < 0.55) and 1 or ((r < 0.87) and 2 or 3)
		local L = LAYERS[li]
		local obj = Instance.new("Frame")
		obj.Name = "Star"
		obj.AnchorPoint = Vector2.new(0.5, 0.5)
		obj.BackgroundColor3 = Color3.new(1, 1, 1)
		obj.BackgroundTransparency = 1
		obj.BorderSizePixel = 0
		obj.Size = UDim2.fromOffset(L.size.X, L.size.Y)
		obj.Active = false
		obj.Parent = space
		if li < 3 then
			corner(obj, 4)
		else
			-- rastro: a ponta de baixo brilha, o de cima some
			local g = Instance.new("UIGradient")
			g.Rotation = 90
			g.Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 1),
				NumberSequenceKeypoint.new(1, 0),
			})
			g.Parent = obj
		end
		stars[i] = {
			obj = obj,
			layer = li,
			x = rng:NextNumber(0.04, 0.96),
			y = rng:NextNumber(0, 1),
			speed = L.speed * rng:NextNumber(0.8, 1.25),
			drift = (li < 3) and rng:NextNumber(-0.004, 0.004) or 0,
			alpha = L.alpha,
			tw = L.tw * rng:NextNumber(0.7, 1.3),
			phase = rng:NextNumber(0, 6.28),
		}
	end

	local t = 0
	local conn
	conn = RunService.Heartbeat:Connect(function(dt)
		if not space.Parent then
			conn:Disconnect()
			return
		end
		if isActive and not isActive() then return end
		dt = math.min(dt, 0.1)
		t += dt
		for _, s in ipairs(stars) do
			s.y += s.speed * dt
			s.x += s.drift * dt
			if s.y > 1.03 or s.x < 0.03 or s.x > 0.97 then
				s.y = -0.03
				s.x = rng:NextNumber(0.04, 0.96)
			end
			-- some suavemente nas bordas (os cantos arredondados não vazam estrela)
			local edge = math.clamp(math.min(s.y, 1 - s.y) / 0.1, 0, 1)
			local a = s.alpha
			if s.layer < 3 then
				a += 0.3 * (0.5 - 0.5 * math.sin(t * s.tw + s.phase)) * (1 - a)
			end
			a = a + (1 - a) * (1 - edge)
			s.obj.BackgroundTransparency = math.clamp(a, 0, 1)
			s.obj.Position = UDim2.fromScale(s.x, s.y)
		end
	end)
	return space
end

-- reflexo de vidro no topo
local function glassSheen(parent, radius)
	local hl = Instance.new("Frame")
	hl.Name = "PouGlassSheen"
	hl.Size = UDim2.new(1, 0, 0.5, 0)
	hl.BackgroundColor3 = Color3.new(1, 1, 1)
	hl.BackgroundTransparency = 0
	hl.BorderSizePixel = 0
	hl.ZIndex = 0
	hl.Active = false
	hl.Parent = parent
	corner(hl, radius or 14)
	local g = Instance.new("UIGradient")
	g.Rotation = 90
	g.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.9),
		NumberSequenceKeypoint.new(1, 1),
	})
	g.Parent = hl
	return hl
end

-- borda de vidro com brilho que gira devagar
local function glassStroke(obj, thickness)
	local s = Instance.new("UIStroke")
	s.Name = "PouGlassStroke"
	s.Color = Color3.new(1, 1, 1)
	s.Thickness = thickness or 1.5
	s.Transparency = 0
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = obj
	local g = Instance.new("UIGradient")
	g.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.new(1, 1, 1)),
		ColorSequenceKeypoint.new(0.5, THEME.accent),
		ColorSequenceKeypoint.new(1, Color3.new(1, 1, 1)),
	})
	g.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.1),
		NumberSequenceKeypoint.new(0.35, 0.8),
		NumberSequenceKeypoint.new(0.65, 0.8),
		NumberSequenceKeypoint.new(1, 0.1),
	})
	g.Parent = s
	local conn
	conn = RunService.Heartbeat:Connect(function()
		if not s.Parent then
			conn:Disconnect()
			return
		end
		g.Rotation = (os.clock() * 25) % 360
	end)
	return s
end

local function playerName()
	local n = player.DisplayName
	if n == nil or n == "" then n = player.Name end
	return n
end

-- fade de um cartão inteiro (texto, imagens, fundos, bordas), sem CanvasGroup
local function makeFader(card)
	local items = {}
	local function add(inst, prop)
		table.insert(items, { inst, prop, inst[prop] })
	end
	for _, d in ipairs(card:GetDescendants()) do
		if not d:FindFirstAncestor("PouSpace") and not d:FindFirstAncestor("PouOrbs")
			and d.Name ~= "PouSpace" and d.Name ~= "PouOrbs" then
			if d:IsA("GuiObject") then add(d, "BackgroundTransparency") end
			if d:IsA("TextLabel") or d:IsA("TextButton") or d:IsA("TextBox") then add(d, "TextTransparency") end
			if d:IsA("ImageLabel") or d:IsA("ImageButton") then add(d, "ImageTransparency") end
			if d:IsA("UIStroke") then add(d, "Transparency") end
		end
	end
	local nv = Instance.new("NumberValue")
	nv.Parent = card
	nv.Changed:Connect(function(v)
		for _, it in ipairs(items) do
			if it[1].Parent then
				it[1][it[2]] = it[3] + (1 - it[3]) * v
			end
		end
	end)
	local fader = {}
	function fader.set(a)
		nv.Value = a
	end
	function fader.tween(to, info)
		local tw = TweenService:Create(nv, info, { Value = to })
		tw:Play()
		return tw
	end
	return fader
end

-- borda de vidro bem fina, com franja de cor (aberração cromática) como no iOS
local function glassRim(card, radius)
	local rings = {}
	local function ring(inset, color, transp, gradient)
		local r = Instance.new("Frame")
		r.Name = "Rim"
		r.Position = UDim2.fromOffset(inset, inset)
		r.Size = UDim2.new(1, -inset * 2, 1, -inset * 2)
		r.BackgroundTransparency = 1
		r.BorderSizePixel = 0
		r.ZIndex = 5
		r.Active = false
		r.Parent = card
		table.insert(rings, r)
		corner(r, math.max(radius - inset, 4))
		local s = Instance.new("UIStroke")
		s.Color = color
		s.Thickness = 1
		s.Transparency = transp
		s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		s.Parent = r
		if gradient then
			local g = Instance.new("UIGradient")
			g.Rotation = 45
			g.Transparency = gradient
			g.Parent = s
		end
		return s
	end
	-- luz branca fininha (forte só nos cantos de cima/baixo, como o reflexo do vidro)
	ring(1, Color3.new(1, 1, 1), 0.2, NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(0.3, 0.85),
		NumberSequenceKeypoint.new(0.7, 0.85),
		NumberSequenceKeypoint.new(1, 0),
	}))
	-- franjas de cor
	ring(2, Color3.fromRGB(255, 90, 110), 0.88, NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.5),
		NumberSequenceKeypoint.new(0.5, 1),
		NumberSequenceKeypoint.new(1, 0.5),
	}))
	ring(3, Color3.fromRGB(90, 220, 255), 0.88, NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.5),
		NumberSequenceKeypoint.new(0.5, 1),
		NumberSequenceKeypoint.new(1, 0.5),
	}))
	return rings
end

-- cartão de vidro transparente (Frame comum: sem quadrado escuro atrás dos cantos)
local function makeGlassCard(parent, w, h, radius)
	radius = radius or 24
	local card = Instance.new("Frame")
	card.Name = "GlassCard"
	card.AnchorPoint = Vector2.new(0.5, 0.5)
	card.Position = UDim2.fromScale(0.5, 0.5)
	card.Size = UDim2.fromOffset(w, h)
	card.BackgroundTransparency = 1
	card.BorderSizePixel = 0
	card.ClipsDescendants = true
	card.Parent = parent
	corner(card, radius)

	-- vidro: dá pra ver o jogo por trás
	local tint = Instance.new("Frame")
	tint.Name = "Tint"
	tint.Size = UDim2.fromScale(1, 1)
	tint.BackgroundColor3 = Color3.new(1, 1, 1)
	tint.BorderSizePixel = 0
	tint.ZIndex = 0
	tint.Parent = card
	corner(tint, radius)
	local tg = Instance.new("UIGradient")
	tg.Rotation = 135
	tg.Color = ColorSequence.new(Color3.fromRGB(34, 34, 48), Color3.fromRGB(0, 0, 0))
	tg.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.55),
		NumberSequenceKeypoint.new(1, 0.45),
	})
	tg.Parent = tint

	createOrbs(card, math.max(w, h) * 0.38)
	createSpace(card, 90)
	glassSheen(card, radius)
	glassRim(card, radius)

	local cam = workspace.CurrentCamera
	local vh = cam and cam.ViewportSize.Y or 720
	local fit = math.clamp((vh - 24) / h, 0.5, 1)
	local sc = Instance.new("UIScale")
	sc.Scale = 0.85 * fit
	sc.Parent = card
	return card, sc, fit
end

-- cria um texto simples dentro de um pai
local function mkText(parent, text, size, font, color, y, h)
	local l = Instance.new("TextLabel")
	l.Size = UDim2.new(1, -32, 0, h)
	l.Position = UDim2.new(0, 16, 0, y)
	l.BackgroundTransparency = 1
	l.Text = text
	l.TextColor3 = color
	l.Font = font
	l.TextSize = size
	l.TextTruncate = Enum.TextTruncate.AtEnd
	l.Parent = parent
	return l
end

------------------------------------------------------------------
-- Key System + Tela de carregamento
-- KEY_SYSTEM = true  -> mostra a tela de key antes do Hub abrir
-- KEY_SYSTEM = false -> sem key (a tela de carregamento continua)
-- LOADING_SCREEN = false -> desliga a tela de carregamento
------------------------------------------------------------------
local KEY_SYSTEM = true
local SCRIPT_KEY = "123pou"
local LOADING_SCREEN = true

if KEY_SYSTEM or LOADING_SCREEN then
	local unlocked = not KEY_SYSTEM
	local WHITE = Color3.new(1, 1, 1)
	local GREEN = Color3.fromRGB(80, 220, 110)
	local RED = Color3.fromRGB(255, 80, 80)

	local introGui = Instance.new("ScreenGui")
	introGui.Name = "PouKey"
	introGui.ResetOnSpawn = false
	introGui.IgnoreGuiInset = true
	introGui.DisplayOrder = 100
	introGui.Parent = ReplicatedStorage.guiParent()

	local dim = Instance.new("Frame")
	dim.Size = UDim2.new(1, 0, 1, 0)
	dim.BackgroundColor3 = Color3.new(0, 0, 0)
	dim.BackgroundTransparency = 1
	dim.BorderSizePixel = 0
	dim.Active = true
	dim.Parent = introGui
	TweenService:Create(dim, TweenInfo.new(0.35), { BackgroundTransparency = 0.4 }):Play()

	local POP = TweenInfo.new(0.45, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
	local FADE = TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

	----------------------------------------------------------------
	-- Tela da key
	----------------------------------------------------------------
	if KEY_SYSTEM then
		local card, cardScale, fit = makeGlassCard(dim, 500, 440, 44)

		local avatar = Instance.new("ImageLabel")
		avatar.AnchorPoint = Vector2.new(0.5, 0)
		avatar.Position = UDim2.new(0.5, 0, 0, 34)
		avatar.Size = UDim2.fromOffset(104, 104)
		avatar.BackgroundColor3 = THEME.accent
		avatar.Image = "rbxthumb://type=AvatarHeadShot&id=" .. player.UserId .. "&w=150&h=150"
		avatar.Parent = card
		corner(avatar, 52)
		stroke(avatar, WHITE, 3).Transparency = 0.35

		local welcome = mkText(card, "Bem-vindo, " .. playerName(), 30, Enum.Font.GothamBold, THEME.text, 154, 40)
		welcome.Name = "Welcome"
		mkText(card, "Digite a key para continuar", 17, Enum.Font.Gotham, THEME.sub, 202, 22)

		local keyBox = Instance.new("TextBox")
		keyBox.Size = UDim2.new(1, -96, 0, 60)
		keyBox.Position = UDim2.new(0, 48, 0, 246)
		keyBox.BackgroundColor3 = WHITE
		keyBox.BackgroundTransparency = 0.92
		keyBox.Text = ""
		keyBox.PlaceholderText = "Sua key aqui"
		keyBox.PlaceholderColor3 = THEME.sub
		keyBox.TextColor3 = THEME.text
		keyBox.Font = Enum.Font.GothamSemibold
		keyBox.TextSize = 21
		keyBox.ClearTextOnFocus = false
		keyBox.Parent = card
		corner(keyBox, 24)
		local keyBoxStroke = stroke(keyBox, WHITE, 1)
		keyBoxStroke.Transparency = 0.75

		local keyBtn = Instance.new("TextButton")
		keyBtn.Size = UDim2.new(1, -96, 0, 60)
		keyBtn.Position = UDim2.new(0, 48, 0, 324)
		keyBtn.BackgroundColor3 = THEME.accent
		keyBtn.Text = "Verificar"
		keyBtn.TextColor3 = WHITE
		keyBtn.Font = Enum.Font.GothamBold
		keyBtn.TextSize = 21
		keyBtn.AutoButtonColor = false
		keyBtn.Parent = card
		corner(keyBtn, 24)
		local btnGrad = Instance.new("UIGradient")
		btnGrad.Rotation = 90
		btnGrad.Color = ColorSequence.new(Color3.fromRGB(255, 255, 255), Color3.fromRGB(190, 190, 205))
		btnGrad.Parent = keyBtn

		local keyStatus = mkText(card, "", 15, Enum.Font.GothamMedium, THEME.sub, 396, 22)
		mkText(card, "v" .. SCRIPT_VERSION, 12, Enum.Font.GothamMedium, THEME.sub, 418, 16)

		keyBtn.MouseEnter:Connect(function()
			TweenService:Create(keyBtn, TweenInfo.new(0.12), { BackgroundColor3 = THEME.accent:Lerp(WHITE, 0.18) }):Play()
		end)
		keyBtn.MouseLeave:Connect(function()
			TweenService:Create(keyBtn, TweenInfo.new(0.12), { BackgroundColor3 = THEME.accent }):Play()
		end)
		keyBox.Focused:Connect(function()
			if not unlocked then
				TweenService:Create(keyBoxStroke, TweenInfo.new(0.15), { Color = THEME.accent, Transparency = 0.2 }):Play()
			end
		end)

		local fin = makeFader(card)
		fin.set(1)
		fin.tween(0, FADE)
		TweenService:Create(cardScale, POP, { Scale = fit }):Play()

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
				keyStatus.TextColor3 = GREEN
				keyBoxStroke.Color = GREEN
				keyBoxStroke.Transparency = 0.1
			else
				playSound("off")
				keyStatus.Text = "Key inválida"
				keyStatus.TextColor3 = RED
				keyBoxStroke.Color = RED
				keyBoxStroke.Transparency = 0.1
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
				keyBoxStroke.Color = WHITE
				keyBoxStroke.Transparency = 0.75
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
		task.wait(0.5)

		makeFader(card).tween(1, FADE)
		local out = TweenService:Create(cardScale, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.In), {
			Scale = 0.6 * fit,
		})
		out:Play()
		out.Completed:Wait()
		card:Destroy()
	end

	----------------------------------------------------------------
	-- Tela de carregamento
	----------------------------------------------------------------
	if LOADING_SCREEN then
		local card, cardScale, fit = makeGlassCard(dim, 380, 236, 40)

		local ring = Instance.new("Frame")
		ring.AnchorPoint = Vector2.new(0.5, 0)
		ring.Position = UDim2.new(0.5, 0, 0, 20)
		ring.Size = UDim2.fromOffset(64, 64)
		ring.BackgroundTransparency = 1
		ring.Parent = card
		corner(ring, 32)
		local ringStroke = stroke(ring, THEME.accent, 3)
		local ringGrad = Instance.new("UIGradient")
		ringGrad.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(0.45, 0.9),
			NumberSequenceKeypoint.new(0.46, 1),
			NumberSequenceKeypoint.new(1, 1),
		})
		ringGrad.Parent = ringStroke

		local logo = Instance.new("TextLabel")
		logo.AnchorPoint = Vector2.new(0.5, 0.5)
		logo.Position = UDim2.new(0.5, 0, 0, 52)
		logo.Size = UDim2.fromOffset(44, 44)
		logo.BackgroundColor3 = THEME.accent
		logo.Text = "✱"
		logo.TextSize = 22
		logo.TextColor3 = WHITE
		logo.Font = Enum.Font.GothamBold
		logo.Parent = card
		corner(logo, 22)

		mkText(card, "POU HUB  •  v" .. SCRIPT_VERSION, 18, Enum.Font.GothamBold, THEME.text, 96, 24)
		local status = mkText(card, "Iniciando...", 12, Enum.Font.GothamMedium, THEME.sub, 124, 16)

		local track = Instance.new("Frame")
		track.Position = UDim2.new(0, 24, 0, 152)
		track.Size = UDim2.new(1, -48, 0, 8)
		track.BackgroundColor3 = WHITE
		track.BackgroundTransparency = 0.88
		track.BorderSizePixel = 0
		track.Parent = card
		corner(track, 4)

		local fill = Instance.new("Frame")
		fill.Size = UDim2.fromScale(0, 1)
		fill.BackgroundColor3 = WHITE
		fill.BorderSizePixel = 0
		fill.Parent = track
		corner(fill, 4)
		local fillGrad = Instance.new("UIGradient")
		fillGrad.Color = ColorSequence.new(THEME.accent, THEME.accent:Lerp(WHITE, 0.55))
		fillGrad.Parent = fill

		local pct = mkText(card, "0%", 12, Enum.Font.GothamBold, THEME.text, 170, 16)
		local tip = mkText(card, LOAD_TIPS[1], 11, Enum.Font.Gotham, THEME.sub, 204, 14)

		local spinning = true
		task.spawn(function()
			while spinning and ringGrad.Parent do
				ringGrad.Rotation = (os.clock() * 360) % 360
				RunService.RenderStepped:Wait()
			end
		end)

		local fin = makeFader(card)
		fin.set(1)
		fin.tween(0, FADE)
		TweenService:Create(cardScale, POP, { Scale = fit }):Play()
		task.wait(0.3)

		local steps = {
			{ 0.18, "Iniciando..." },
			{ 0.42, "Carregando módulos..." },
			{ 0.68, "Aplicando tema..." },
			{ 0.90, "Preparando a Gui..." },
			{ 1.00, "Pronto!" },
		}
		local progress = 0
		for si, st in ipairs(steps) do
			status.Text = st[2]
			tip.Text = LOAD_TIPS[(si % #LOAD_TIPS) + 1]
			local from, target = progress, st[1]
			local dur = 0.3 + math.random() * 0.25
			local t0 = os.clock()
			while true do
				local k = math.clamp((os.clock() - t0) / dur, 0, 1)
				progress = from + (target - from) * (k * k * (3 - 2 * k))
				fill.Size = UDim2.fromScale(progress, 1)
				pct.Text = math.floor(progress * 100 + 0.5) .. "%"
				if k >= 1 then break end
				RunService.RenderStepped:Wait()
			end
			task.wait(0.08)
		end
		playSound("open")
		task.wait(0.25)

		spinning = false
		makeFader(card).tween(1, FADE)
		TweenService:Create(cardScale, TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
			Scale = 1.08 * fit,
		}):Play()
		task.wait(0.2)
	end

	TweenService:Create(dim, FADE, { BackgroundTransparency = 1 }):Play()
	task.wait(0.4)
	introGui:Destroy()
	task.wait(0.1)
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
	["Teclado"] = "Keyboard",
	["Posição no Servidor"] = "Server Position",
	["Aimbot: Linha do Tiro"] = "Aimbot: Shot Line",
	["Aimbot: Seta do Mouse"] = "Aimbot: Mouse Cursor",
	["Aimbot: Atirar Automático"] = "Aimbot: Auto Shoot",
	["Pulo Infinito"] = "Infinite Jump",
	["Anti-Fling"] = "Protection: Anti-Fling",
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
	["Outline do ESP"] = "ESP Outline",
	["Barra de Vida"] = "Health Bar",
	["Item na Mão"] = "Held Item",
	["Esconder Meu Time"] = "Hide My Team",
	["Tracers"] = "Tracers",
	["Radar 2D"] = "2D Radar",
	["Alcance do Radar"] = "Radar Range",
	["Mira"] = "Crosshair",
	["Tamanho da Mira"] = "Crosshair Size",
	["Aimbot"] = "Aimbot",
	["ESP"] = "ESP",
	["Configuração"] = "Settings",
	["Aimbot: FOV"] = "Aimbot: FOV",
	["Aimbot: Suavidade"] = "Aimbot: Smoothness",
	["Aimbot: Mostrar FOV"] = "Aimbot: Show FOV",
	["Aimbot: Mirar na Cabeça"] = "Aimbot: Aim at Head",
	["Aimbot: Checar Parede"] = "Aimbot: Wall Check",
	["Aimbot: Ignorar Time"] = "Aimbot: Ignore Team",
	["Aimbot: Botão Direito"] = "Aimbot: Right Mouse Only",
	["Hitbox Aumentada"] = "Big Hitbox",
	["Hitbox: Mostrar"] = "Hitbox: Show",
	["Hitbox: Ignorar Time"] = "Hitbox: Ignore Team",
	["Marcador de Acerto"] = "Hit Marker",
	["Fly: Controles"] = "Fly: Controls",
	["ESP: Cor por Distância"] = "ESP: Distance Color",
	["ESP: Setas nas Bordas"] = "ESP: Edge Arrows",
	["Painel: Relógio e FPS"] = "Panel: Clock & FPS",
	["Log de Ações"] = "Action Log",
	["Início"] = "Home",
	["Perfil"] = "Profile",
	["Atualizações"] = "Updates",
	["Buscar função..."] = "Search function...",
	["Tudo OFF"] = "All OFF",
	["Personagem"] = "Character",
	["Jogadores"] = "Players",
	["Efeitos"] = "Effects",
	["Ferramentas"] = "Tools",
	["Aparência da Gui"] = "Gui Appearance",
	["Tamanho do Personagem"] = "Character Size",
	["Rastro Colorido"] = "Rainbow Trail",
	["Aura Arco-Íris"] = "Rainbow Aura",
	["Girar"] = "Spin",
	["Mostrar Imagem para Todos"] = "Show Image to Everyone",
	["Objetos em Órbita"] = "Orbiting Objects",
	["Aviso de Jogo Crackeado"] = "Cracked Game Warning",
	["Chão Girando Inclinado"] = "Tilted Spinning Floor",
	["Configuração da Órbita"] = "Orbit Settings",
	["Inclinação do Chão"] = "Floor Tilt",
	["Part Giratória"] = "Spinning Part",
	["Configuração do Fogo"] = "Fire Settings",
	["Tamanho (1-30)"] = "Size (1-30)",
	["Intensidade (1-30)"] = "Intensity (1-30)",
	["Cor (#RRGGBB)"] = "Color (#RRGGBB)",
	["Velocidade (1-30)"] = "Speed (1-30)",
	["Distância (3-80)"] = "Distance (3-80)",
	["Graus (0-180)"] = "Degrees (0-180)",
	["Aplicar"] = "Apply",
	["Mensagem na Tela"] = "Screen Message",
	["Digite a mensagem"] = "Type the message",
	["Enviar"] = "Send",
	["Tocador de Música"] = "Music Player",
	["ID da música"] = "Music ID",
	["Volume (0-100)"] = "Volume (0-100)",
	["Tocar"] = "Play",
	["Parar"] = "Stop",
	["Hora do Dia"] = "Time of Day",
	["Modo FPS"] = "FPS Mode",
	["Atalhos de Teclado"] = "Keyboard Shortcuts",
	["Renascer no Lugar"] = "Respawn Here",
	["Renascer"] = "Respawn",
	["Pulo Inf."] = "Inf. Jump",
	["Invisib."] = "Invis.",
	["Invenc."] = "Invinc.",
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
	["As opções invisibilidade, invencível, camisa no céu, fantasmas, pele em chamas, tamanho, rastro, aura, imagem, mensagem e música para todos não irão funcionar em outros jogos que não são o seu"] = "The invisibility, invincible, sky shirt, ghosts, burning skin, size, trail, aura, image, message and music options will not work in games that are not yours",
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
	return PT_NAMES[s] or s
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

-- Salvar: usa arquivo (executores com writefile) ou o servidor (módulo servidor local embutido)
local okEnv, genv = pcall(getfenv)
if not okEnv or type(genv) ~= "table" then genv = {} end
if type(getgenv) == "function" then
	local okG, g = pcall(getgenv)
	if okG and type(g) == "table" then genv = g end
end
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
gui.Parent = ReplicatedStorage.guiParent()

local FULL_SIZE = UDim2.fromOffset(540, 320)

local frame = Instance.new("Frame")
frame.Size = FULL_SIZE
frame.Position = UDim2.new(0.5, -270, 0.5, -160)
frame.BackgroundColor3 = THEME.bg
frame.BorderSizePixel = 0
frame.ClipsDescendants = true
frame.Parent = gui
corner(frame, 14)
frame.BackgroundColor3 = Color3.new(1, 1, 1)
local frameGrad = Instance.new("UIGradient")
frameGrad.Rotation = 135
frameGrad.Color = ColorSequence.new(Color3.fromRGB(10, 10, 14), Color3.fromRGB(0, 0, 0))
frameGrad.Parent = frame
-- modo Transparente: o fundo preto deixa o jogo aparecer por trás
Glass.addClearFn(function(on)
	frameGrad.Transparency = on and NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.5),
		NumberSequenceKeypoint.new(1, 0.68),
	}) or NumberSequence.new(0)
end)
local function hubActive()
	return frame.Visible
end
Glass.addLayer(createOrbs(frame, 150, hubActive), true)
createSpace(frame, 130, hubActive)
do
	-- brilho de vidro no topo
	Glass.addLayer(glassSheen(frame, 14))

	-- luz suave que sobe do fundo
	local glow = Instance.new("Frame")
	glow.Name = "PouGlow"
	glow.AnchorPoint = Vector2.new(0, 1)
	glow.Position = UDim2.fromScale(0, 1)
	glow.Size = UDim2.fromScale(1, 0.45)
	glow.BackgroundColor3 = THEME.accent
	glow.BorderSizePixel = 0
	glow.ZIndex = 0
	glow.Active = false
	glow.Parent = frame
	corner(glow, 14)
	local gg = Instance.new("UIGradient")
	gg.Rotation = 90
	gg.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(1, 0.84),
	})
	gg.Parent = glow
	Glass.addLayer(glow, true)

	-- faixa de luz que passa devagar pelo vidro
	local shimmer = Instance.new("Frame")
	shimmer.Name = "PouShimmer"
	shimmer.Size = UDim2.fromScale(1, 1)
	shimmer.BackgroundColor3 = Color3.new(1, 1, 1)
	shimmer.BorderSizePixel = 0
	shimmer.ZIndex = 0
	shimmer.Active = false
	shimmer.Parent = frame
	corner(shimmer, 14)
	local sg = Instance.new("UIGradient")
	sg.Rotation = 25
	sg.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.4, 1),
		NumberSequenceKeypoint.new(0.5, 0.9),
		NumberSequenceKeypoint.new(0.6, 1),
		NumberSequenceKeypoint.new(1, 1),
	})
	sg.Parent = shimmer
	Glass.addLayer(shimmer)
	RunService.Heartbeat:Connect(function()
		if frame.Visible and shimmer.Visible then
			sg.Offset = Vector2.new(-1 + 2 * ((os.clock() * 0.1) % 1), 0)
		end
	end)

	-- borda interna (efeito de espessura do vidro)
	local rim = Instance.new("Frame")
	rim.Name = "PouRim"
	rim.Position = UDim2.fromOffset(3, 3)
	rim.Size = UDim2.new(1, -6, 1, -6)
	rim.BackgroundTransparency = 1
	rim.BorderSizePixel = 0
	rim.ZIndex = 0
	rim.Active = false
	rim.Parent = frame
	corner(rim, 11)
	local rs = Instance.new("UIStroke")
	rs.Color = Color3.new(1, 1, 1)
	rs.Transparency = 0.9
	rs.Thickness = 1
	rs.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	rs.Parent = rim
	Glass.addLayer(rim)

	-- borda externa com brilho que gira
	local fs = glassStroke(frame, 1.5)
	Glass.addFn(function(on)
		local g = fs:FindFirstChildOfClass("UIGradient")
		if g then g.Enabled = on end
		fs.Color = on and Color3.new(1, 1, 1) or THEME.stroke
	end)
end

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

-- Liquid glass: cartões ficam translúcidos e deixam o espaço aparecer por trás
local function glassCard(d)
	if d:IsA("GuiObject") and not Glass.cards[d] and d.BackgroundTransparency == 0 and d.BackgroundColor3 == THEME.card then
		Glass.cards[d] = true
		if Glass.on then d.BackgroundTransparency = Glass.cardAlpha() end
		if d:IsA("Frame") and not d:FindFirstChildOfClass("UIGradient") then
			local g = Instance.new("UIGradient")
			g.Name = "PouCardGrad"
			g.Rotation = 120
			g.Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(165, 165, 185))
			g.Enabled = Glass.on
			g.Parent = d
		end
	end
end

-- Liquid glass nos botões: brilho de vidro, borda clara, hover e "apertar"
local GLASS_TWEEN = TweenInfo.new(0.15, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local function glassButton(d)
	if not (d:IsA("TextButton") or d:IsA("ImageButton")) then return end
	if d:GetAttribute("PouGlass") or d:GetAttribute("NoRecolor") or d.BackgroundTransparency >= 1 then return end
	d:SetAttribute("PouGlass", true)

	local info = { grad = nil, st = nil, created = false, origT = d.BackgroundTransparency }
	Glass.buttons[d] = info
	-- vidro transparente: o botão deixa ver o que está atrás
	if Glass.on then d.BackgroundTransparency = Glass.btnAlpha() end
	if not d:FindFirstChildOfClass("UIGradient") then
		local g = Instance.new("UIGradient")
		info.grad = g
		g.Name = "PouGlassGrad"
		g.Rotation = 90
		g.Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(190, 190, 205))
		g.Parent = d
	end

	local st = d:FindFirstChildOfClass("UIStroke")
	if not st then
		st = Instance.new("UIStroke")
		st.Name = "PouGlassEdge"
		st.Color = Color3.new(1, 1, 1)
		st.Transparency = 0.45
		st.Thickness = 1.25
		st.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		st.Parent = d
		-- reflexo forte nas pontas, fraco no meio (borda de vidro)
		local sg = Instance.new("UIGradient")
		sg.Rotation = 45
		sg.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(0.3, 0.8),
			NumberSequenceKeypoint.new(0.7, 0.8),
			NumberSequenceKeypoint.new(1, 0),
		})
		sg.Parent = st
		info.created = true
	end
	info.st = st
	local baseT = st.Transparency
	d.MouseEnter:Connect(function()
		if not Glass.on or not info.created then return end
		TweenService:Create(st, GLASS_TWEEN, { Transparency = math.max(baseT - 0.35, 0.05) }):Play()
	end)

	if not d:FindFirstChildOfClass("UIScale") then
		local sc = Instance.new("UIScale")
		sc.Name = "PouPress"
		sc.Parent = d
		d.MouseButton1Down:Connect(function()
			TweenService:Create(sc, TweenInfo.new(0.08), { Scale = 0.94 }):Play()
		end)
		local function release()
			TweenService:Create(sc, TweenInfo.new(0.22, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
		end
		d.MouseButton1Up:Connect(release)
		d.MouseLeave:Connect(function()
			release()
			if not Glass.on or not info.created then return end
			TweenService:Create(st, GLASS_TWEEN, { Transparency = baseT }):Play()
		end)
	else
		d.MouseLeave:Connect(function()
			if not Glass.on or not info.created then return end
			TweenService:Create(st, GLASS_TWEEN, { Transparency = baseT }):Play()
		end)
	end
end
content.DescendantAdded:Connect(function(d)
	task.defer(glassCard, d)
	task.defer(glassButton, d)
end)

Glass.addFn(function(on)
	for d in pairs(Glass.cards) do
		if d.Parent then
			d.BackgroundTransparency = on and Glass.cardAlpha() or 0
			local g = d:FindFirstChild("PouCardGrad")
			if g then g.Enabled = on end
		end
	end
	for d, info in pairs(Glass.buttons) do
		if d.Parent then
			d.BackgroundTransparency = on and Glass.btnAlpha() or info.origT
			if info.grad then info.grad.Enabled = on end
			if info.created and info.st then info.st.Enabled = on end
		end
	end
end)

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
title.Size = UDim2.new(1, -170, 1, 0)
title.Position = UDim2.new(0, 32, 0, 0)
title.BackgroundTransparency = 1
title.Text = "POU HUB"
title.TextXAlignment = Enum.TextXAlignment.Left
title.TextColor3 = THEME.text
title.Font = Enum.Font.GothamBold
title.TextSize = 14
title.Parent = titleBar

local statsLabel = Instance.new("TextLabel")
statsLabel.Size = UDim2.new(0, 144, 1, 0)
statsLabel.Position = UDim2.new(1, -188, 0, 0)
statsLabel.BackgroundTransparency = 1
statsLabel.Text = "-- FPS"
statsLabel.TextXAlignment = Enum.TextXAlignment.Right
statsLabel.TextColor3 = THEME.sub
statsLabel.Font = Enum.Font.GothamMedium
statsLabel.TextSize = 11
statsLabel.Parent = titleBar

-- Brilho animado que corre pela linha de baixo da barra de título
local shine = Instance.new("Frame")
shine.Name = "Shine"
shine.Size = UDim2.new(1, 0, 0, 2)
shine.Position = UDim2.new(0, 0, 1, -2)
shine.BackgroundColor3 = THEME.accent
shine.BorderSizePixel = 0
shine.ZIndex = 3
shine.Parent = titleBar
local shineGrad = Instance.new("UIGradient")
shineGrad.Transparency = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 0.9),
	NumberSequenceKeypoint.new(0.5, 0),
	NumberSequenceKeypoint.new(1, 0.9),
})
shineGrad.Parent = shine
RunService.RenderStepped:Connect(function()
	shineGrad.Offset = Vector2.new(-1 + 2 * ((os.clock() * 0.45) % 1), 0)
end)

-- Botão fechar (✕): fecha o Hub com o efeito Genie (o clique é ligado mais abaixo)
local closeBtn = Instance.new("TextButton")
closeBtn.Name = "Close"
closeBtn.Size = UDim2.fromOffset(26, 26)
closeBtn.Position = UDim2.new(1, -38, 0.5, -13)
closeBtn.BackgroundColor3 = THEME.off
closeBtn.Text = "✕"
closeBtn.TextColor3 = THEME.text
closeBtn.Font = Enum.Font.GothamBold
closeBtn.TextSize = 12
closeBtn.AutoButtonColor = false
closeBtn.Parent = titleBar
corner(closeBtn, 8)
closeBtn.MouseEnter:Connect(function()
	TweenService:Create(closeBtn, TweenInfo.new(0.12), { BackgroundColor3 = Color3.fromRGB(200, 60, 60) }):Play()
end)
closeBtn.MouseLeave:Connect(function()
	TweenService:Create(closeBtn, TweenInfo.new(0.12), { BackgroundColor3 = THEME.off }):Play()
end)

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
			statsLabel.Text = "▶ " .. fps .. " FPS" .. (ok and ("  ●  " .. math.floor(ping + 0.5) .. "ms") or "")
			acc, frames = 0, 0
		end
	end)
end

-- Design extra: barra de título em vidro, título com brilho e faíscas
do
	local tbg = Instance.new("UIGradient")
	tbg.Name = "PouBarGrad"
	tbg.Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(150, 150, 172))
	tbg.Parent = titleBar
	local pbg = tbg:Clone()
	pbg.Parent = titlePatch

	local txg = Instance.new("UIGradient")
	txg.Name = "PouTitleGrad"
	txg.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.new(1, 1, 1)),
		ColorSequenceKeypoint.new(0.5, THEME.accent:Lerp(Color3.new(1, 1, 1), 0.4)),
		ColorSequenceKeypoint.new(1, Color3.new(1, 1, 1)),
	})
	txg.Parent = title

	Glass.addFn(function(on)
		tbg.Enabled = on
		pbg.Enabled = on
		txg.Enabled = on
	end)

	local sparkles = {}
	local spots = { { 0.9, 0.16, 13 }, { 0.07, 0.82, 10 }, { 0.55, 0.92, 12 }, { 0.8, 0.62, 9 }, { 0.3, 0.22, 8 } }
	for i, sp in ipairs(spots) do
		local s = Instance.new("TextLabel")
		s.Name = "PouSparkle"
		s.AnchorPoint = Vector2.new(0.5, 0.5)
		s.Position = UDim2.fromScale(sp[1], sp[2])
		s.Size = UDim2.fromOffset(20, 20)
		s.BackgroundTransparency = 1
		s.Text = "✦"
		s.TextColor3 = Color3.new(1, 1, 1)
		s.TextSize = sp[3]
		s.Font = Enum.Font.GothamBold
		s.TextTransparency = 1
		s.ZIndex = 0
		s.Active = false
		s.Parent = frame
		Glass.addLayer(s)
		sparkles[i] = s
	end

	RunService.Heartbeat:Connect(function()
		if not frame.Visible or not Glass.on then return end
		local t = os.clock()
		txg.Offset = Vector2.new(-1 + 2 * ((t * 0.3) % 1), 0)
		for i, s in ipairs(sparkles) do
			s.TextTransparency = 0.3 + 0.7 * (0.5 - 0.5 * math.sin(t * 1.2 + i * 1.9))
			s.Rotation = math.sin(t * 0.6 + i) * 12
		end
	end)
end

-- Área com rolagem (barra visível)
local scroll = Instance.new("ScrollingFrame")
scroll.Size = UDim2.new(1, -132, 1, -88)
scroll.Position = UDim2.new(0, 132, 0, 82)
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

-- Tudo do registro de funções fica numa tabela só (o Luau limita as variáveis locais)
local Feat = {
	api = {},
	apply = {},
	actions = {},   -- [nome] = liga/desliga (usada pelos atalhos de teclado)
	off = {},   -- [nome] = desliga (usada pelo "Tudo OFF")
	on = {},    -- [nome] = está ligada?
	hooks = {}, -- chamadas quando muda a quantidade de funções ligadas
	-- configurações da própria Gui não contam como "função ligada"
	keep = {
		["Cantos da Gui"] = true, ["Transparência da Gui"] = true, ["Tamanho da Gui"] = true,
		["Tamanho da Bolinha"] = true, ["Atalhos de Teclado"] = true, ["Sem Animação no Teleporte"] = true,
	},
	pressed = false, -- a bolinha está sendo apertada?
	hideTeam = false,                     -- esconder jogadores do meu time (ESP, tracers, radar)
	useTeam = false,                      -- usar a cor do time
	espColor = Color3.fromRGB(255, 70, 70), -- cor do ESP (usada também por tracers e radar)
}

function Feat.isMate(plr)
	return player.Team ~= nil and plr.Team == player.Team
end

function Feat.colorOf(plr)
	local lowc = Feat.lowHp and Feat.lowHp(plr)
	if lowc then return lowc end
	if Feat.distColor then
		local mine = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		local root = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart")
		if mine and root then
			local span = math.max((Feat.distMax or 400) - 15, 1)
			local t = math.clamp(((mine.Position - root.Position).Magnitude - 15) / span, 0, 1)
			return Color3.fromHSV(0.38 * t, 0.85, 1) -- perto: vermelho, longe: verde
		end
	end
	if Feat.useTeam and plr.Team then return plr.TeamColor.Color end
	return Feat.espColor
end

function Feat.count()
	local n = 0
	for name, on in pairs(Feat.on) do
		if on and not Feat.keep[name] then n += 1 end
	end
	return n
end

function Feat.notify()
	local n = Feat.count()
	for _, h in ipairs(Feat.hooks) do
		pcall(h, n)
	end
end

-- histórico de ações (Log de Ações)
Feat.logs = {}
function Feat.logAction(name, on)
	table.insert(Feat.logs, 1, { t = os.time(), name = name, on = on })
	if #Feat.logs > 80 then table.remove(Feat.logs) end
	if Feat.logHook then pcall(Feat.logHook) end
end

-- Título de seção na lista
function Feat.section(key)
	local l = Instance.new("TextLabel")
	l.Name = "Section"
	l:SetAttribute("PouSection", key)
	l.Size = UDim2.new(1, -4, 0, 26)
	l.BackgroundTransparency = 1
	reg(l, key)
	l.TextColor3 = THEME.sub
	l.Font = Enum.Font.GothamBold
	l.TextSize = 11
	l.TextXAlignment = Enum.TextXAlignment.Left
	l.LayoutOrder = nextOrder()
	l.Parent = scroll
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 6)
	pad.PaddingTop = UDim.new(0, 8)
	pad.Parent = l
	return l
end

-- Barra de busca + botão "Tudo OFF"
do
	local searchRow = Instance.new("Frame")
	searchRow.Name = "SearchRow"
	searchRow.Size = UDim2.new(1, -148, 0, 30)
	searchRow.Position = UDim2.new(0, 140, 0, 46)
	searchRow.BackgroundTransparency = 1
	searchRow.Parent = content

	local searchBox = Instance.new("TextBox")
	searchBox.Size = UDim2.new(1, -92, 1, 0)
	searchBox.BackgroundColor3 = THEME.card
	searchBox.Text = ""
	reg(searchBox, "Buscar função...", "PlaceholderText")
	searchBox.PlaceholderColor3 = THEME.sub
	searchBox.TextColor3 = THEME.text
	searchBox.Font = Enum.Font.Gotham
	searchBox.TextSize = 13
	searchBox.TextXAlignment = Enum.TextXAlignment.Left
	searchBox.ClearTextOnFocus = false
	searchBox.Parent = searchRow
	corner(searchBox, 8)
	stroke(searchBox, THEME.stroke, 1)
	local sPad = Instance.new("UIPadding")
	sPad.PaddingLeft = UDim.new(0, 10)
	sPad.PaddingRight = UDim.new(0, 10)
	sPad.Parent = searchBox

	local offAllBtn = Instance.new("TextButton")
	offAllBtn.Size = UDim2.new(0, 84, 1, 0)
	offAllBtn.Position = UDim2.new(1, -84, 0, 0)
	offAllBtn.BackgroundColor3 = THEME.off
	offAllBtn.Font = Enum.Font.GothamBold
	offAllBtn.TextSize = 11
	offAllBtn.TextColor3 = THEME.sub
	offAllBtn.AutoButtonColor = true
	offAllBtn.Parent = searchRow
	corner(offAllBtn, 8)

	local function updateOffBtn(n)
		offAllBtn.Text = tr("Tudo OFF") .. " (" .. n .. ")"
		offAllBtn.BackgroundColor3 = n > 0 and Color3.fromRGB(170, 55, 55) or THEME.off
		offAllBtn.TextColor3 = n > 0 and THEME.text or THEME.sub
	end
	updateOffBtn(0)
	table.insert(Feat.hooks, updateOffBtn)
	table.insert(langHooks, function() updateOffBtn(Feat.count()) end)

	offAllBtn.MouseButton1Click:Connect(function()
		playSound("off")
		for name, on in pairs(Feat.on) do
			if on and not Feat.keep[name] and Feat.off[name] then
				Feat.off[name]()
			end
		end
	end)

	-- filtro: sem busca mostra só a aba atual; com busca mostra os cartões de qualquer aba
	function Feat.refresh()
		local q = string.lower(searchBox.Text)
		q = string.gsub(q, "^%s+", "")
		q = string.gsub(q, "%s+$", "")
		for _, d in ipairs(scroll:GetChildren()) do
			if d:IsA("GuiObject") then
				local show
				if q == "" then
					show = d:GetAttribute("PouTab") == Feat.tab and not d:GetAttribute("PouSection")
				else
					local nm = d:GetAttribute("PouName")
					show = nm ~= nil and (
						string.find(string.lower(nm), q, 1, true) ~= nil
						or string.find(string.lower(tr(nm)), q, 1, true) ~= nil
					)
				end
				d.Visible = show
			end
		end
	end
	searchBox:GetPropertyChangedSignal("Text"):Connect(function()
		if Feat.tab then Feat.refresh() end
	end)
end

local function createFeature(name, cfg)
	local hasSlider = cfg.max ~= nil

	local card = Instance.new("Frame")
	card.Size = UDim2.new(1, -4, 0, hasSlider and 88 or 48)
	card.BackgroundColor3 = THEME.card
	card.BorderSizePixel = 0
	card.LayoutOrder = nextOrder()
	card:SetAttribute("PouName", name)
	if Feat.forceTab then card:SetAttribute("PouForceTab", Feat.forceTab) end
	card.Parent = scroll
	corner(card, 10)
	local cardStroke = stroke(card, THEME.stroke, 1)
	local accentBar = Instance.new("Frame")
	accentBar.Name = "AccentBar"
	accentBar.AnchorPoint = Vector2.new(0, 0.5)
	accentBar.Position = UDim2.new(0, 0, 0, hasSlider and 44 or 24)
	accentBar.Size = UDim2.new(0, 3, 0, 0)
	accentBar.BackgroundColor3 = THEME.accent
	accentBar.BorderSizePixel = 0
	accentBar.Parent = card
	corner(accentBar, 2)
	card.MouseEnter:Connect(function()
		TweenService:Create(card, TweenInfo.new(0.12), { BackgroundColor3 = THEME.card:Lerp(Color3.new(1, 1, 1), 0.05) }):Play()
		TweenService:Create(cardStroke, TweenInfo.new(0.18), { Color = THEME.accent }):Play()
	end)
	card.MouseLeave:Connect(function()
		TweenService:Create(card, TweenInfo.new(0.12), { BackgroundColor3 = THEME.card }):Play()
		TweenService:Create(cardStroke, TweenInfo.new(0.18), { Color = THEME.stroke }):Play()
	end)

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
		TweenService:Create(accentBar, TWEEN, {
			Size = UDim2.new(0, 3, 0, on and (hasSlider and 64 or 30) or 0),
		}):Play()
		Feat.on[name] = on
		cfg.onToggle(on)
		if not restoring then Feat.logAction(name, on) end
		persist()
		Feat.notify()
	end
	switch.MouseButton1Click:Connect(function()
		playSound(state and "off" or "on")
		setState(not state)
	end)
	Feat.api[name] = function()
		playSound(state and "off" or "on")
		setState(not state)
	end
	Feat.off[name] = function()
		if state then setState(false) end
	end

	if not hasSlider then
		Feat.apply[key] = function(sv)
			local want = type(sv) == "table" and sv.on == true
			if want ~= state then setState(want) end
		end
		if not cfg.noRestore then
			restoreQueue[#restoreQueue + 1] = function()
				local sv = Settings.features[key]
				if type(sv) == "table" and sv.on == true then setState(true) end
			end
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

	Feat.apply[key] = function(sv)
		if type(sv) == "table" and type(sv.value) == "number" then setValue(sv.value, true) end
		local want = type(sv) == "table" and sv.on == true
		if want ~= state then setState(want) end
	end
	restoreQueue[#restoreQueue + 1] = function()
		local sv = Settings.features[key]
		if type(sv) ~= "table" then return end
		if type(sv.value) == "number" then setValue(sv.value, true) end
		if sv.on == true and not cfg.noRestore then setState(true) end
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
local flyVelocity, flyGyro, flyAtt0, flyAtt1, flyTrail
local FLY_ORIENT = "PouFlyOrient"

local function stopFly()
	pcall(function()
		RunService:UnbindFromRenderStep(FLY_ORIENT)
	end)
	if flyVelocity then flyVelocity:Destroy() flyVelocity = nil end
	if flyGyro then flyGyro:Destroy() flyGyro = nil end
	if flyTrail then flyTrail:Destroy() flyTrail = nil end
	if flyAtt0 then flyAtt0:Destroy() flyAtt0 = nil end
	if flyAtt1 then flyAtt1:Destroy() flyAtt1 = nil end
	-- solta os membros da pose de voo
	local fa = Feat.flyAnim
	if fa and fa.motors then
		for _, m in pairs(fa.motors) do
			if m and m.Parent then pcall(function() m.Transform = CFrame.new() end) end
		end
	end
	Feat.flyAnim = nil
	local char = player.Character
	local hum = getHumanoid()
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if hum then hum.PlatformStand = false end
	-- volta em pé, olhando pra onde estava indo
	if root then
		local look = root.CFrame.LookVector
		local flat = Vector3.new(look.X, 0, look.Z)
		if flat.Magnitude > 0.01 then
			root.CFrame = CFrame.new(root.Position, root.Position + flat.Unit)
		end
	end
end

-- Roda DEPOIS da câmera. O shift lock (travar o mouse) gira o personagem pra frente da
-- câmera a cada frame e brigava com o voo, causando o bug. Aqui a gente assume a rotação por último.
local function flyOrient()
	if not flyEnabled then return end
	local fa = Feat.flyAnim
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if not (fa and fa.cf and root and fa.char == char) then return end
	root.CFrame = CFrame.new(root.Position) * fa.cf.Rotation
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
	flyGyro.D = 1200
	flyGyro.CFrame = workspace.CurrentCamera.CFrame
	flyGyro.Parent = root

	-- rastro de vento atrás do personagem
	flyAtt0 = Instance.new("Attachment")
	flyAtt0.Name = "PouFlyA0"
	flyAtt0.Position = Vector3.new(-1, 0, 0.5)
	flyAtt0.Parent = root
	flyAtt1 = Instance.new("Attachment")
	flyAtt1.Name = "PouFlyA1"
	flyAtt1.Position = Vector3.new(1, 0, 0.5)
	flyAtt1.Parent = root
	flyTrail = Instance.new("Trail")
	flyTrail.Name = "PouFlyTrail"
	flyTrail.Attachment0 = flyAtt0
	flyTrail.Attachment1 = flyAtt1
	flyTrail.Lifetime = 0.45
	flyTrail.MinLength = 0.05
	flyTrail.FaceCamera = true
	flyTrail.LightEmission = 0.6
	flyTrail.Color = ColorSequence.new(Color3.new(1, 1, 1), THEME.accent)
	flyTrail.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.55),
		NumberSequenceKeypoint.new(1, 1),
	})
	flyTrail.Enabled = false
	flyTrail.Parent = root

	pcall(function()
		RunService:UnbindFromRenderStep(FLY_ORIENT)
	end)
	RunService:BindToRenderStep(FLY_ORIENT, Enum.RenderPriority.Camera.Value + 1, flyOrient)
end

RunService.RenderStepped:Connect(function(dt)
	if not flyEnabled or not flyVelocity or not flyGyro then return end
	local hum = getHumanoid()
	local char = player.Character
	if not hum or not char then return end

	local cam = workspace.CurrentCamera
	local look = cam.CFrame.LookVector
	local flatLook = Vector3.new(look.X, 0, look.Z)
	if flatLook.Magnitude < 0.01 then flatLook = Vector3.new(0, 0, -1) end
	flatLook = flatLook.Unit
	local flatRight = Vector3.new(-flatLook.Z, 0, flatLook.X)

	local md = hum.MoveDirection
	local forward = md:Dot(flatLook)
	local right = md:Dot(flatRight)
	local targetVel = (cam.CFrame.LookVector * forward + cam.CFrame.RightVector * right) * flySpeed
	if Feat.flyCtl and not UserInputService:GetFocusedTextBox() then
		local v = 0
		if UserInputService:IsKeyDown(Enum.KeyCode.Space) then v += 1 end
		if UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) or UserInputService:IsKeyDown(Enum.KeyCode.Q) then v -= 1 end
		if v ~= 0 then
			targetVel += Vector3.new(0, v * flySpeed, 0)
			if targetVel.Magnitude > flySpeed then targetVel = targetVel.Unit * flySpeed end
		end
	end

	-- animação de voo (pose procedural)
	local fa = Feat.flyAnim
	if not fa or fa.char ~= char then
		local r15 = hum.RigType == Enum.HumanoidRigType.R15
		local m = {}
		for _, d in ipairs(char:GetDescendants()) do
			if d:IsA("Motor6D") then m[d.Name] = d end
		end
		fa = {
			char = char, r15 = r15, w = 0, t = 0, cf = nil, vel = Vector3.zero, roll = 0, pitch = 0,
			motors = {
				rs = m[r15 and "RightShoulder" or "Right Shoulder"],
				ls = m[r15 and "LeftShoulder" or "Left Shoulder"],
				rh = m[r15 and "RightHip" or "Right Hip"],
				lh = m[r15 and "LeftHip" or "Left Hip"],
				neck = m["Neck"],
			},
		}
		Feat.flyAnim = fa
	end
	fa.t += dt

	-- aceleração suave (arranca e freia devagarzinho, sem tranco)
	local accel = (targetVel.Magnitude > 0.5) and 6 or 4
	fa.vel = fa.vel:Lerp(targetVel, 1 - math.exp(-dt * accel))
	local vel = fa.vel
	local speedFrac = math.clamp(vel.Magnitude / math.max(flySpeed, 1), 0, 1)
	local moving = vel.Magnitude > 1
	fa.w += ((moving and 1 or 0) - fa.w) * math.min(1, dt * 7)
	local w = fa.w

	-- movimento (com leve balanço quando parado)
	flyVelocity.Velocity = vel + Vector3.new(0, math.sin(fa.t * 2.2) * (1 - w) * 1.4, 0)

	-- inclinação lateral (bank) quando vira pros lados
	local sideTarget = -right * 0.55 * speedFrac
	fa.roll += (sideTarget - fa.roll) * math.min(1, dt * 5)

	-- orientação: em pé parado; deitado de frente, cabeça na direção do voo, quando se move
	local target = CFrame.new(Vector3.zero, flatLook)
	if moving then
		local dir = vel.Unit
		local down = Vector3.new(0, -1, 0)
		local f = down - dir * down:Dot(dir)
		if f.Magnitude < 0.2 then f = flatLook end
		f = f.Unit
		local z = -f
		local x = dir:Cross(z)
		if x.Magnitude > 0.01 then
			target = CFrame.fromMatrix(Vector3.zero, x.Unit, dir, z) * CFrame.Angles(0, fa.roll * w, 0)
		end
	end
	fa.cf = (fa.cf or target):Lerp(target, 1 - math.exp(-dt * 9))
	flyGyro.CFrame = fa.cf

	-- rastro de vento só quando está rápido
	if flyTrail then flyTrail.Enabled = speedFrac > 0.4 end

	-- membros
	local mt = fa.motors
	local idle = 1 - w
	local breathe = math.sin(fa.t * 2) * 0.05
	local flap = math.sin(fa.t * (6 + 5 * speedFrac)) * (0.05 + 0.08 * speedFrac) * w
	local ang = (math.pi - 0.3) * w + (0.2 + breathe) * idle + flap
	local sway = math.sin(fa.t * (6 + 4 * speedFrac)) * (0.08 + 0.1 * speedFrac) * w
	local trail = (0.12 + 0.18 * speedFrac) * w
	local bend = (0.1 + breathe) * idle
	if fa.r15 then
		if mt.rs then mt.rs.Transform = CFrame.Angles(0, 0, ang) end
		if mt.ls then mt.ls.Transform = CFrame.Angles(0, 0, -ang) end
		if mt.rh then mt.rh.Transform = CFrame.Angles(-trail - bend + sway, 0, 0) end
		if mt.lh then mt.lh.Transform = CFrame.Angles(-trail - bend - sway, 0, 0) end
		if mt.neck then mt.neck.Transform = CFrame.Angles(0.7 * w, 0, 0) end
	else
		if mt.rs then mt.rs.Transform = CFrame.Angles(0, 0, ang) end
		if mt.ls then mt.ls.Transform = CFrame.Angles(0, 0, -ang) end
		if mt.rh then mt.rh.Transform = CFrame.Angles(0, 0, -trail - bend + sway) end
		if mt.lh then mt.lh.Transform = CFrame.Angles(0, 0, trail + bend - sway) end
		if mt.neck then mt.neck.Transform = CFrame.Angles(-0.7 * w, 0, 0) end
	end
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
-- Os outros jogadores veem você invisível (módulo servidor local embutido).
-- Para você, o personagem fica um pouco transparente.
------------------------------------------------------------------
local INVIS_SELF = 0.99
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
	if Feat.invisOutline then
		pcall(function() Feat.invisOutline:Destroy() end)
		Feat.invisOutline = nil
	end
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
	-- só o contorno branco das bordas do personagem (funciona em qualquer jogo)
	local ol = Feat.invisOutline
	if not ol or ol.Parent ~= char then
		if ol then pcall(function() ol:Destroy() end) end
		ol = Instance.new("Highlight")
		ol.Name = "PouInvisOutline"
		ol.FillTransparency = 1
		ol.OutlineColor = Color3.new(1, 1, 1)
		ol.OutlineTransparency = 0
		ol.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
		ol.Adornee = char
		ol.Parent = char
		Feat.invisOutline = ol
	end
	for _, d in ipairs(char:GetDescendants()) do
		if isInvisPart(d) and d.Transparency ~= INVIS_SELF then
			d.Transparency = INVIS_SELF
		end
	end
end)

------------------------------------------------------------------
-- Cartões do Hub
------------------------------------------------------------------
Feat.section("Personagem")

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

-- Fly: controles extras (Space sobe, Ctrl/Q desce, roda do mouse muda a velocidade)
do
	local hud = Instance.new("ScreenGui")
	hud.Name = "PouFlyHud"
	hud.ResetOnSpawn = false
	hud.IgnoreGuiInset = true
	hud.DisplayOrder = 8
	hud.Parent = ReplicatedStorage.guiParent()
	local lbl = Instance.new("TextLabel")
	lbl.AnchorPoint = Vector2.new(0.5, 1)
	lbl.Position = UDim2.new(0.5, 0, 1, -110)
	lbl.Size = UDim2.fromOffset(220, 30)
	lbl.BackgroundTransparency = 1
	lbl.Text = ""
	lbl.TextColor3 = Color3.new(1, 1, 1)
	lbl.TextTransparency = 1
	lbl.TextStrokeTransparency = 1
	lbl.Font = Enum.Font.GothamBold
	lbl.TextSize = 18
	lbl.Parent = hud
	local token = 0
	local function flash(text)
		token += 1
		local my = token
		lbl.Text = text
		lbl.TextTransparency = 0
		lbl.TextStrokeTransparency = 0.5
		task.delay(1.1, function()
			if token == my then
				TweenService:Create(lbl, TweenInfo.new(0.4), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
			end
		end)
	end
	UserInputService.InputChanged:Connect(function(input, processed)
		if processed or not flyEnabled or not Feat.flyCtl then return end
		if input.UserInputType == Enum.UserInputType.MouseWheel then
			flySpeed = math.clamp(flySpeed + input.Position.Z * 8, 5, MAX_FLY)
			flash("Fly: " .. math.floor(flySpeed))
		end
	end)
	createFeature("Fly: Controles", {
		onToggle = function(on)
			Feat.flyCtl = on
		end,
	})
end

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
-- Fling: gira o personagem e lança quem você encostar
------------------------------------------------------------------
do
	local on = false
	local token = 0
	local spin = nil
	local gyro = nil
	local humStates = {}
	local saved = {}
	local BAD_STATES = {
		Enum.HumanoidStateType.FallingDown,
		Enum.HumanoidStateType.Ragdoll,
		Enum.HumanoidStateType.Physics,
	}

	local function getRoot()
		local char = player.Character
		return char and char:FindFirstChild("HumanoidRootPart")
	end

	local function stopFling()
		token += 1
		if spin then
			pcall(function() spin:Destroy() end)
			spin = nil
		end
		if gyro then
			pcall(function() gyro:Destroy() end)
			gyro = nil
		end
		local hum0 = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		if hum0 then
			for st, was in pairs(humStates) do
				pcall(function() hum0:SetStateEnabled(st, was) end)
			end
		end
		humStates = {}
		for part, info in pairs(saved) do
			if part and part.Parent then
				pcall(function()
					part.CustomPhysicalProperties = info.cpp
					part.CanCollide = info.cc
				end)
			end
		end
		saved = {}
		local hrp = getRoot()
		if hrp then
			hrp.AssemblyAngularVelocity = Vector3.zero
		end
	end

	local function startFling()
		stopFling()
		local char = player.Character
		local hrp = getRoot()
		if not char or not hrp then return end
		token += 1
		local my = token

		-- só a raiz fica pesada e colide; o resto não colide (evita te lançar junto)
		for _, d in ipairs(char:GetDescendants()) do
			if d:IsA("BasePart") then
				saved[d] = { cpp = d.CustomPhysicalProperties, cc = d.CanCollide }
				if d == hrp then
					d.CustomPhysicalProperties = PhysicalProperties.new(100, 0.3, 0.5, 1, 100)
					d.CanCollide = true
				else
					d.CanCollide = false
				end
			end
		end

		spin = Instance.new("BodyAngularVelocity")
		spin.Name = "PouFlingSpin"
		spin.MaxTorque = Vector3.new(0, math.huge, 0)
		spin.P = 1e6
		spin.AngularVelocity = Vector3.new(0, 2500, 0)
		spin.Parent = hrp

		-- mantém o personagem em pé (só inclinação; o giro continua livre)
		gyro = Instance.new("BodyGyro")
		gyro.Name = "PouFlingUpright"
		gyro.MaxTorque = Vector3.new(1e9, 0, 1e9)
		gyro.P = 1e5
		gyro.D = 1e3
		gyro.CFrame = CFrame.new()
		gyro.Parent = hrp

		-- sem cair/ragdoll quando bater em alguém
		local hum = char:FindFirstChildOfClass("Humanoid")
		if hum then
			for _, st in ipairs(BAD_STATES) do
				humStates[st] = hum:GetStateEnabled(st)
				pcall(function() hum:SetStateEnabled(st, false) end)
			end
		end

		task.spawn(function()
			local lastGood = nil
			while on and token == my do
				-- Heartbeat = logo DEPOIS da física: o impulso nunca é simulado em você
				RunService.Heartbeat:Wait()
				if token ~= my then break end
				local root = getRoot()
				if not root or not root.Parent then break end
				local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
				if hum then
					hum.PlatformStand = false
					local st = hum:GetState()
					if st == Enum.HumanoidStateType.FallingDown or st == Enum.HumanoidStateType.Ragdoll
						or st == Enum.HumanoidStateType.Physics then
						hum:ChangeState(Enum.HumanoidStateType.GettingUp)
					end
				end
				local vel = root.AssemblyLinearVelocity
				local flat = Vector3.new(vel.X, 0, vel.Z).Magnitude
				if flat > 130 or vel.Y > 110 then
					if lastGood then root.CFrame = lastGood end
					vel = Vector3.zero
				else
					lastGood = root.CFrame
				end
				root.AssemblyLinearVelocity = vel * 1e4 + Vector3.new(0, 1e4, 0)
				-- RenderStepped = ANTES da próxima física: devolve a sua velocidade real
				RunService.RenderStepped:Wait()
				root = getRoot()
				if root then
					root.AssemblyLinearVelocity = vel
					root.AssemblyAngularVelocity = Vector3.new(0, 2500, 0)
				end
				RunService.Stepped:Wait()
				root = getRoot()
				if root and token == my then
					root.AssemblyLinearVelocity = vel
				end
			end
		end)
	end

	player.CharacterAdded:Connect(function()
		if on then
			task.wait(0.6)
			if on then startFling() end
		end
	end)

	createFeature("Fling", {
		onToggle = function(v)
			on = v
			if v then startFling() else stopFling() end
		end,
	})
end

------------------------------------------------------------------
-- Anti-Fling: impede que outros jogadores te arremessem
-- • as peças dos outros jogadores deixam de colidir com você
-- • se sua velocidade ou giro ficar absurdo, o script zera e te devolve
--   para o último lugar seguro
-- (fica desligado enquanto a opção Fling estiver ligada)
------------------------------------------------------------------
do
	local on = false
	local conns = {}
	local savedCollide = setmetatable({}, { __mode = "k" })
	local lastSafe, lastSafeT, lastRoot = nil, 0, nil
	local MAX_SPEED_AF, MAX_SPIN_AF, SNAP_DIST = 220, 70, 20

	local function myRoot()
		local c = player.Character
		return c and c:FindFirstChild("HumanoidRootPart")
	end

	local function noCollide(part)
		if part:IsA("BasePart") and part.CanCollide then
			if savedCollide[part] == nil then savedCollide[part] = true end
			part.CanCollide = false
		end
	end

	local function onStepped()
		for _, plr in ipairs(Players:GetPlayers()) do
			local char = plr ~= player and plr.Character
			if char then
				for _, d in ipairs(char:GetChildren()) do
					if d:IsA("BasePart") then
						noCollide(d)
					elseif d:IsA("Tool") then
						local h = d:FindFirstChild("Handle")
						if h then noCollide(h) end
					end
				end
			end
		end
	end

	local function onHeartbeat()
		local root = myRoot()
		if not root then
			lastSafe, lastRoot = nil, nil
			return
		end
		if root ~= lastRoot then
			lastRoot, lastSafe = root, nil
		end
		-- o Fling do próprio Hub gira de propósito: não mexe
		if root:FindFirstChild("PouFlingSpin") then
			lastSafe = nil
			return
		end
		local v, w = root.AssemblyLinearVelocity, root.AssemblyAngularVelocity
		if v.Magnitude > MAX_SPEED_AF or w.Magnitude > MAX_SPIN_AF then
			root.AssemblyLinearVelocity = Vector3.zero
			root.AssemblyAngularVelocity = Vector3.zero
			if lastSafe and (root.Position - lastSafe.Position).Magnitude > SNAP_DIST then
				root.CFrame = lastSafe
			end
		else
			local now = os.clock()
			if now - lastSafeT > 0.15 then
				lastSafe, lastSafeT = root.CFrame, now
			end
		end
	end

	local function stop()
		for _, c in ipairs(conns) do
			pcall(function() c:Disconnect() end)
		end
		conns = {}
		for part, was in pairs(savedCollide) do
			if part and part.Parent then
				pcall(function() part.CanCollide = was end)
			end
		end
		table.clear(savedCollide)
		lastSafe, lastRoot = nil, nil
	end

	local function start()
		stop()
		conns[#conns + 1] = RunService.Stepped:Connect(onStepped)
		conns[#conns + 1] = RunService.Heartbeat:Connect(onHeartbeat)
	end

	createFeature("Anti-Fling", {
		onToggle = function(v)
			on = v
			if v then start() else stop() end
		end,
	})
end


------------------------------------------------------------------
-- Teclado: mostra W A S D e Espaço na tela (branco quando apertado)
------------------------------------------------------------------
do
	local kbGui = nil
	local kbConn = nil

	local function destroyKeys()
		if kbConn then kbConn:Disconnect() kbConn = nil end
		if kbGui then kbGui:Destroy() kbGui = nil end
	end

	local function buildKeys()
		destroyKeys()
		kbGui = Instance.new("ScreenGui")
		kbGui.Name = "PouKeys"
		kbGui.ResetOnSpawn = false
		kbGui.IgnoreGuiInset = true
		kbGui.DisplayOrder = 30
		kbGui.Parent = ReplicatedStorage.guiParent()

		local holder = Instance.new("Frame")
		holder.Size = UDim2.fromOffset(168, 148)
		holder.Position = UDim2.new(0, 24, 1, -176)
		holder.BackgroundTransparency = 1
		holder.Parent = kbGui

		local DARK = Color3.fromRGB(14, 14, 14)
		local WHITE = Color3.new(1, 1, 1)
		local list = {}

		local function makeKey(label, code, x, y, w, h)
			local k = Instance.new("Frame")
			k.Size = UDim2.fromOffset(w, h)
			k.Position = UDim2.fromOffset(x, y)
			k.BackgroundColor3 = DARK
			k.BackgroundTransparency = 0.15
			k.BorderSizePixel = 0
			k.Parent = holder
			corner(k, 8)
			local st = stroke(k, WHITE, 1.5)
			local t = Instance.new("TextLabel")
			t.Size = UDim2.new(1, 0, 1, 0)
			t.BackgroundTransparency = 1
			t.Text = label
			t.TextColor3 = WHITE
			t.Font = Enum.Font.GothamBold
			t.TextSize = (#label > 1) and 12 or 18
			t.Parent = k
			list[#list + 1] = { code = code, frame = k, text = t, stroke = st, down = false }
		end

		makeKey("W", Enum.KeyCode.W, 58, 0, 52, 52)
		makeKey("A", Enum.KeyCode.A, 0, 58, 52, 52)
		makeKey("S", Enum.KeyCode.S, 58, 58, 52, 52)
		makeKey("D", Enum.KeyCode.D, 116, 58, 52, 52)
		makeKey("SPACE", Enum.KeyCode.Space, 0, 116, 168, 32)

		local fast = TweenInfo.new(0.07)
		kbConn = RunService.RenderStepped:Connect(function()
			local typing = UserInputService:GetFocusedTextBox() ~= nil
			for _, k in ipairs(list) do
				local d = (not typing) and UserInputService:IsKeyDown(k.code)
				if d ~= k.down then
					k.down = d
					TweenService:Create(k.frame, fast, {
						BackgroundColor3 = d and WHITE or DARK,
						BackgroundTransparency = d and 0 or 0.15,
					}):Play()
					TweenService:Create(k.text, fast, { TextColor3 = d and DARK or WHITE }):Play()
				end
			end
		end)

		-- arrastar o teclado
		local dragging, dragStart, startPos = false, nil, nil
		holder.InputBegan:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.MouseButton1
				or input.UserInputType == Enum.UserInputType.Touch then
				dragging = true
				dragStart = input.Position
				startPos = holder.Position
				input.Changed:Connect(function()
					if input.UserInputState == Enum.UserInputState.End then dragging = false end
				end)
			end
		end)
		UserInputService.InputChanged:Connect(function(input)
			if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement
				or input.UserInputType == Enum.UserInputType.Touch) then
				local d = input.Position - dragStart
				holder.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X, startPos.Y.Scale, startPos.Y.Offset + d.Y)
			end
		end)
	end

	createFeature("Teclado", {
		onToggle = function(v)
			if v then buildKeys() else destroyKeys() end
		end,
	})
end

------------------------------------------------------------------
-- Posição no Servidor: fantasma branco mostrando onde o servidor te vê
-- (a sua posição de "ms" atrás, usando o ping)
------------------------------------------------------------------
do
	local Stats = game:GetService("Stats")
	local on = false
	local conn = nil
	local folder = nil
	local hist = {}
	local st = { char = nil, real = {}, ghost = {}, n = 0, check = 0 }

	local function pingSec()
		local ok, ms = pcall(function()
			return Stats.Network.ServerStatsItem["Data Ping"]:GetValue()
		end)
		if ok and type(ms) == "number" then return math.clamp(ms / 1000, 0, 2) end
		return 0.1
	end

	local function clearGhost()
		if folder then folder:Destroy() folder = nil end
		st.real, st.ghost = {}, {}
		hist = {}
	end

	local function build(char)
		clearGhost()
		st.char = char
		folder = Instance.new("Folder")
		folder.Name = "PouServerGhost"
		folder.Parent = workspace.CurrentCamera
		for _, d in ipairs(char:GetDescendants()) do
			if d:IsA("BasePart") and d.Name ~= "HumanoidRootPart" then
				local ok, g = pcall(function() return d:Clone() end)
				if ok and g then
					for _, c in ipairs(g:GetChildren()) do
						if c:IsA("SpecialMesh") then
							c.TextureId = ""
							c.VertexColor = Vector3.new(1, 1, 1)
						else
							c:Destroy()
						end
					end
					g.Anchored = true
					g.CanCollide = false
					g.CanQuery = false
					g.CanTouch = false
					g.CastShadow = false
					g.Massless = true
					g.Color = Color3.new(1, 1, 1)
					g.Material = Enum.Material.Neon
					g.Transparency = 1
					if g:IsA("MeshPart") then g.TextureID = "" end
					g.Parent = folder
					st.real[#st.real + 1] = d
					st.ghost[#st.ghost + 1] = g
				end
			end
		end
	end

	local function stop()
		if conn then conn:Disconnect() conn = nil end
		clearGhost()
		st.char = nil
	end

	local function start()
		stop()
		conn = RunService.RenderStepped:Connect(function()
			local char = player.Character
			local root = char and char:FindFirstChild("HumanoidRootPart")
			if not char or not root then return end
			local now = os.clock()
			if st.char ~= char or now - st.check > 1 then
				st.check = now
				local n = #char:GetDescendants()
				if st.char ~= char or n ~= st.n then
					build(char)
					st.n = n
				end
			end

			local snap = { t = now, root = root.Position, cfs = {} }
			for i, rp in ipairs(st.real) do snap.cfs[i] = rp.CFrame end
			hist[#hist + 1] = snap
			while #hist > 2 and now - hist[2].t > 2.5 do table.remove(hist, 1) end

			-- onde você estava há "ping" segundos
			local target = now - pingSec()
			local j = 1
			for i = #hist, 1, -1 do
				if hist[i].t <= target then j = i break end
			end
			local a, b = hist[j], hist[j + 1]
			local alpha = 0
			if b and b.t > a.t then alpha = math.clamp((target - a.t) / (b.t - a.t), 0, 1) end

			local gRoot = b and a.root:Lerp(b.root, alpha) or a.root
			local dist = (gRoot - root.Position).Magnitude
			-- parado = fantasma some (está no mesmo lugar); andando/pulando = aparece
			local vis = math.clamp((dist - 0.4) / 1.0, 0, 1)
			local tr = 1 - vis * 0.65 -- 0.35 = um pouco transparente

			for i, g in ipairs(st.ghost) do
				local c1 = a.cfs[i]
				if c1 then
					local c2 = b and b.cfs[i]
					g.CFrame = c2 and c1:Lerp(c2, alpha) or c1
					g.Transparency = tr
				end
			end
		end)
	end

	createFeature("Posição no Servidor", {
		onToggle = function(v)
			on = v
			if v then start() else stop() end
		end,
	})
end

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

-- Invencível (módulo servidor local embutido)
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

	Feat.spec = {
		get = function() return specTarget end,
		set = function(p)
			specTarget = p
			refreshSpecLabel()
			if not Feat.on["Observar Jogador"] and Feat.api["Observar Jogador"] then
				Feat.api["Observar Jogador"]()
			end
		end,
	}

	Feat.section("Jogadores")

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
	specCard:SetAttribute("PouName", "Observar Jogador")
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
	local showOutline, showBar, showItem = false, false, false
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
		bb.Size = UDim2.fromOffset(140, 66)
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

		local itemL = Instance.new("TextLabel")
		itemL.Size = UDim2.new(1, 0, 0, 14)
		itemL.BackgroundTransparency = 1
		itemL.TextColor3 = Color3.fromRGB(255, 220, 120)
		itemL.Font = Enum.Font.GothamSemibold
		itemL.TextSize = 12
		itemL.TextStrokeTransparency = 0.35
		itemL.Text = ""
		itemL.Visible = false
		itemL.Parent = bb

		espData[plr] = { gui = bb, hl = hl, name = nameL, back = back, fill = fill, hpText = hpT, item = itemL }
	end

	local function updateEsp(plr, e)
		local col = espColor
		if useTeam and plr.Team then col = plr.TeamColor.Color end
		local lowc = Feat.lowHp and Feat.lowHp(plr)
		if lowc then col = lowc end

		-- contorno e preenchimento (o contorno funciona sozinho, sem preenchimento)
		local hlOn = showEsp or showOutline
		e.hl.Enabled = hlOn
		if hlOn then
			e.hl.FillTransparency = showEsp and 0.65 or 1
			e.hl.FillColor = col
			e.hl.OutlineColor = col
		end

		local any = showNames or showHealth or showBar or showItem
		e.gui.Enabled = any
		if not any then return end

		local char = plr.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		local y = 0

		-- nome + distância
		e.name.TextColor3 = hlOn and col or Color3.new(1, 1, 1)
		e.name.Visible = showNames
		if showNames then
			local dist = ""
			local head = e.gui.Adornee
			if head then
				local d = (workspace.CurrentCamera.CFrame.Position - head.Position).Magnitude
				dist = " [" .. math.floor(d + 0.5) .. "m]"
			end
			e.name.Text = plr.DisplayName .. dist
			y = 20
		end

		-- barra de vida
		local barVisible = showBar and hum ~= nil
		e.back.Visible = barVisible
		if barVisible then
			local mh = math.max(hum.MaxHealth, 1)
			local ratio = math.clamp(hum.Health / mh, 0, 1)
			e.fill.Size = UDim2.new(ratio, 0, 1, 0)
			e.fill.BackgroundColor3 = Color3.fromRGB(255, 70, 70):Lerp(Color3.fromRGB(80, 220, 110), ratio)
			e.back.Position = UDim2.new(0.5, -50, 0, y)
			y += 11
		end

		-- vida em números (ex.: 85/100)
		local hpVisible = showHealth and hum ~= nil
		e.hpText.Visible = hpVisible
		if hpVisible then
			local mh = math.max(hum.MaxHealth, 1)
			e.hpText.Text = math.floor(hum.Health + 0.5) .. "/" .. math.floor(mh + 0.5)
			e.hpText.Position = UDim2.new(0, 0, 0, y)
			y += 15
		end

		-- item que o jogador está segurando
		local tool = nil
		if showItem and char then
			tool = char:FindFirstChildOfClass("Tool")
		end
		e.item.Visible = tool ~= nil
		if tool then
			e.item.Text = "[" .. tool.Name .. "]"
			e.item.Position = UDim2.new(0, 0, 0, y)
		end
	end

	local acc = 0
	RunService.Heartbeat:Connect(function(dt)
		acc += dt
		if acc < 0.12 then return end
		acc = 0
		local any = showNames or showHealth or showEsp or showOutline or showBar or showItem
		for _, plr in ipairs(Players:GetPlayers()) do
			if plr ~= player then
				local e = espData[plr]
				if any and not (Feat.hideTeam and Feat.isMate(plr)) then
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
			Feat.useTeam = on
		end,
	})
	createFeature("Outline do ESP", {
		onToggle = function(on)
			showOutline = on
		end,
	})
	createFeature("Barra de Vida", {
		onToggle = function(on)
			showBar = on
		end,
	})
	createFeature("Item na Mão", {
		onToggle = function(on)
			showItem = on
		end,
	})
	createFeature("Esconder Meu Time", {
		onToggle = function(on)
			Feat.hideTeam = on
		end,
	})

	-- Cor do ESP (cores prontas + cor própria em hex)
	local colorCard = Instance.new("Frame")
	colorCard.Size = UDim2.new(1, -4, 0, 120)
	colorCard.BackgroundColor3 = THEME.card
	colorCard.BorderSizePixel = 0
	colorCard.LayoutOrder = nextOrder()
	colorCard:SetAttribute("PouName", "Cor do ESP")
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
		Feat.espColor = c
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
-- Tracers (linhas da parte de baixo da tela até cada jogador)
------------------------------------------------------------------
do
	local tracersOn = false
	local tg = Instance.new("ScreenGui")
	tg.Name = "PouTracers"
	tg.ResetOnSpawn = false
	tg.IgnoreGuiInset = true
	tg.DisplayOrder = 5
	tg.Parent = ReplicatedStorage.guiParent()

	local lines = {} -- [player] = Frame

	RunService.RenderStepped:Connect(function()
		if not tracersOn then
			for _, f in pairs(lines) do f.Visible = false end
			return
		end
		local cam = workspace.CurrentCamera
		if not cam then return end
		local vs = cam.ViewportSize
		local origin = Vector2.new(vs.X / 2, vs.Y)

		for _, plr in ipairs(Players:GetPlayers()) do
			if plr ~= player then
				local f = lines[plr]
				local root = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart")
				local shown = false
				if root and not (Feat.hideTeam and Feat.isMate(plr)) then
					local pos = cam:WorldToViewportPoint(root.Position)
					if pos.Z > 0 then
						local target = Vector2.new(pos.X, pos.Y)
						local diff = target - origin
						if not f then
							f = Instance.new("Frame")
							f.AnchorPoint = Vector2.new(0.5, 0.5)
							f.BorderSizePixel = 0
							f.Parent = tg
							lines[plr] = f
						end
						f.Size = UDim2.fromOffset(diff.Magnitude, 1.5)
						f.Position = UDim2.fromOffset((origin.X + target.X) / 2, (origin.Y + target.Y) / 2)
						f.Rotation = math.deg(math.atan2(diff.Y, diff.X))
						f.BackgroundColor3 = Feat.colorOf(plr)
						f.Visible = true
						shown = true
					end
				end
				if not shown and f then f.Visible = false end
			end
		end
	end)

	Players.PlayerRemoving:Connect(function(plr)
		if lines[plr] then
			lines[plr]:Destroy()
			lines[plr] = nil
		end
	end)

	createFeature("Tracers", {
		onToggle = function(on)
			tracersOn = on
		end,
	})
end

------------------------------------------------------------------
-- Radar 2D + Alcance do Radar
------------------------------------------------------------------
do
	local radarOn = false
	local rangeOn, rangeVal = false, 150
	local DEFAULT_RANGE = 150
	local SIZE = 150

	local rg = Instance.new("ScreenGui")
	rg.Name = "PouRadar"
	rg.ResetOnSpawn = false
	rg.IgnoreGuiInset = true
	rg.DisplayOrder = 6
	rg.Parent = ReplicatedStorage.guiParent()

	local disc = Instance.new("Frame")
	disc.Size = UDim2.fromOffset(SIZE, SIZE)
	disc.Position = UDim2.fromOffset(14, 96)
	disc.BackgroundColor3 = Color3.fromRGB(14, 14, 20)
	disc.BackgroundTransparency = 0.25
	disc.BorderSizePixel = 0
	disc.ClipsDescendants = true
	disc.Visible = false
	disc.Parent = rg
	corner(disc, SIZE / 2)
	stroke(disc, Color3.fromRGB(90, 90, 120), 2)

	local function ring(diameter)
		local r = Instance.new("Frame")
		r.AnchorPoint = Vector2.new(0.5, 0.5)
		r.Position = UDim2.fromScale(0.5, 0.5)
		r.Size = UDim2.fromOffset(diameter, diameter)
		r.BackgroundTransparency = 1
		r.Parent = disc
		corner(r, diameter / 2)
		local st = stroke(r, Color3.fromRGB(90, 90, 120), 1)
		st.Transparency = 0.6
	end
	ring(SIZE / 2)
	ring(SIZE - 4)

	local function crossLine(w, h)
		local l = Instance.new("Frame")
		l.AnchorPoint = Vector2.new(0.5, 0.5)
		l.Position = UDim2.fromScale(0.5, 0.5)
		l.Size = UDim2.fromOffset(w, h)
		l.BackgroundColor3 = Color3.fromRGB(90, 90, 120)
		l.BackgroundTransparency = 0.6
		l.BorderSizePixel = 0
		l.Parent = disc
	end
	crossLine(SIZE, 1)
	crossLine(1, SIZE)

	local me = Instance.new("Frame") -- você, no centro
	me.AnchorPoint = Vector2.new(0.5, 0.5)
	me.Position = UDim2.fromScale(0.5, 0.5)
	me.Size = UDim2.fromOffset(7, 7)
	me.BackgroundColor3 = Color3.new(1, 1, 1)
	me.BorderSizePixel = 0
	me.ZIndex = 3
	me.Parent = disc
	corner(me, 4)

	local rangeLabel = Instance.new("TextLabel")
	rangeLabel.Size = UDim2.new(1, 0, 0, 12)
	rangeLabel.Position = UDim2.new(0, 0, 1, -16)
	rangeLabel.BackgroundTransparency = 1
	rangeLabel.TextColor3 = Color3.fromRGB(170, 170, 195)
	rangeLabel.Font = Enum.Font.GothamMedium
	rangeLabel.TextSize = 10
	rangeLabel.ZIndex = 3
	rangeLabel.Parent = disc

	local dots = {} -- [player] = Frame

	RunService.RenderStepped:Connect(function()
		disc.Visible = radarOn
		if not radarOn then return end

		local cam = workspace.CurrentCamera
		local mine = getRootPart()
		if not cam or not mine then return end

		local cf = cam.CFrame
		local look = Vector3.new(cf.LookVector.X, 0, cf.LookVector.Z)
		if look.Magnitude < 0.001 then
			look = Vector3.new(cf.UpVector.X, 0, cf.UpVector.Z)
		end
		look = look.Unit
		local right = Vector3.new(-look.Z, 0, look.X)

		local range = rangeOn and rangeVal or DEFAULT_RANGE
		rangeLabel.Text = range .. "m"
		local radius = SIZE / 2 - 5

		for _, plr in ipairs(Players:GetPlayers()) do
			if plr ~= player then
				local d = dots[plr]
				local root = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart")
				if root and not (Feat.hideTeam and Feat.isMate(plr)) then
					local rel = root.Position - mine.Position
					local dx = rel:Dot(right) / range * radius
					local dy = -rel:Dot(look) / range * radius
					local len = math.sqrt(dx * dx + dy * dy)
					local far = len > radius
					if far then
						dx, dy = dx / len * radius, dy / len * radius
					end
					if not d then
						d = Instance.new("Frame")
						d.AnchorPoint = Vector2.new(0.5, 0.5)
						d.Size = UDim2.fromOffset(7, 7)
						d.BorderSizePixel = 0
						d.ZIndex = 2
						d.Parent = disc
						corner(d, 4)
						dots[plr] = d
					end
					d.Position = UDim2.fromOffset(SIZE / 2 + dx, SIZE / 2 + dy)
					d.BackgroundColor3 = Feat.colorOf(plr)
					d.BackgroundTransparency = far and 0.6 or 0
					d.Visible = true
				elseif d then
					d.Visible = false
				end
			end
		end
	end)

	Players.PlayerRemoving:Connect(function(plr)
		if dots[plr] then
			dots[plr]:Destroy()
			dots[plr] = nil
		end
	end)

	createFeature("Radar 2D", {
		onToggle = function(on)
			radarOn = on
		end,
	})
	createFeature("Alcance do Radar", {
		min = 20,
		max = 1000, -- em studs
		initial = rangeVal,
		onToggle = function(on)
			rangeOn = on
		end,
		onChange = function(v)
			rangeVal = v
		end,
	})
end

------------------------------------------------------------------
-- Mira (crosshair) + Tamanho da Mira
------------------------------------------------------------------
do
	local crossOn = false
	local sizeOn, sizeVal = false, 10
	local DEFAULT_SIZE = 10
	local THICK, GAP = 2, 4

	local cg = Instance.new("ScreenGui")
	cg.Name = "PouCrosshair"
	cg.ResetOnSpawn = false
	cg.IgnoreGuiInset = true
	cg.DisplayOrder = 6
	cg.Enabled = false
	cg.Parent = ReplicatedStorage.guiParent()

	local center = Instance.new("Frame") -- ponto zero no meio da tela; as linhas partem dele
	center.AnchorPoint = Vector2.new(0.5, 0.5)
	center.Position = UDim2.fromScale(0.5, 0.5)
	center.Size = UDim2.fromOffset(0, 0)
	center.BackgroundTransparency = 1
	center.Parent = cg

	local function piece(anchor)
		local f = Instance.new("Frame")
		f.AnchorPoint = anchor
		f.BackgroundColor3 = Color3.new(1, 1, 1)
		f.BorderSizePixel = 0
		f.Parent = center
		local st = stroke(f, Color3.new(0, 0, 0), 1)
		st.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		return f
	end
	local top = piece(Vector2.new(0.5, 1))
	local bottom = piece(Vector2.new(0.5, 0))
	local left = piece(Vector2.new(1, 0.5))
	local right = piece(Vector2.new(0, 0.5))
	local dot = piece(Vector2.new(0.5, 0.5))

	local function layout()
		local len = sizeOn and sizeVal or DEFAULT_SIZE
		top.Size = UDim2.fromOffset(THICK, len)
		top.Position = UDim2.fromOffset(0, -GAP)
		bottom.Size = UDim2.fromOffset(THICK, len)
		bottom.Position = UDim2.fromOffset(0, GAP)
		left.Size = UDim2.fromOffset(len, THICK)
		left.Position = UDim2.fromOffset(-GAP, 0)
		right.Size = UDim2.fromOffset(len, THICK)
		right.Position = UDim2.fromOffset(GAP, 0)
		dot.Size = UDim2.fromOffset(THICK + 1, THICK + 1)
		dot.Position = UDim2.fromOffset(0, 0)
	end
	layout()

	createFeature("Mira", {
		onToggle = function(on)
			crossOn = on
			cg.Enabled = on
		end,
	})
	createFeature("Tamanho da Mira", {
		min = 2,
		max = 60,
		initial = sizeVal,
		onToggle = function(on)
			sizeOn = on
			layout()
		end,
		onChange = function(v)
			sizeVal = v
			layout()
		end,
	})
end

------------------------------------------------------------------
-- Aimbot (gira a câmera até o jogador mais perto da mira)
-- Só mexe na SUA câmera. Funciona com a Mira/FOV no centro da tela.
------------------------------------------------------------------
do
	local aimOn = false
	local fovOn, fovVal, DEFAULT_FOV = false, 150, 150
	local smOn, smVal, DEFAULT_SMOOTH = false, 30, 30
	local showFov, wallCheck, headAim, rightOnly, ignoreTeam = false, false, false, false, false
	local cursorMode, autoShoot, lastShot = false, false, 0

	local ag = Instance.new("ScreenGui")
	ag.Name = "PouAimbot"
	ag.ResetOnSpawn = false
	ag.IgnoreGuiInset = true
	ag.DisplayOrder = 6
	ag.Enabled = false
	ag.Parent = ReplicatedStorage.guiParent()

	local ring = Instance.new("Frame") -- círculo do FOV
	ring.AnchorPoint = Vector2.new(0.5, 0.5)
	ring.Position = UDim2.fromScale(0.5, 0.5)
	ring.Size = UDim2.fromOffset(DEFAULT_FOV * 2, DEFAULT_FOV * 2)
	ring.BackgroundTransparency = 1
	ring.BorderSizePixel = 0
	ring.Parent = ag
	corner(ring, 1000)
	local ringStroke = stroke(ring, Color3.new(1, 1, 1), 1.5)
	ringStroke.Transparency = 0.35

	local rayParams = RaycastParams.new()
	rayParams.FilterType = Enum.RaycastFilterType.Exclude

	local function aimPart(char)
		if headAim then
			return char:FindFirstChild("Head") or char:FindFirstChild("HumanoidRootPart")
		end
		return char:FindFirstChild("HumanoidRootPart") or char:FindFirstChild("Head")
	end

	local function canSee(cam, part, char)
		local mine = player.Character
		rayParams.FilterDescendantsInstances = mine and { mine } or {}
		local origin = cam.CFrame.Position
		local hit = workspace:Raycast(origin, part.Position - origin, rayParams)
		return hit == nil or hit.Instance:IsDescendantOf(char)
	end

	local aim = { mode = 1, predictOn = false, predictVal = 30, lock = false, current = nil, forced = false }
	Feat.aim = aim

	-- ponto de referência da mira: centro da tela ou a setinha do mouse
	local function aimCenter(cam)
		if cursorMode then
			return UserInputService:GetMouseLocation()
		end
		local vs = cam.ViewportSize
		return Vector2.new(vs.X / 2, vs.Y / 2)
	end

	-- clique/tiro (executor: mouse1click; senão Tool:Activate; senão input virtual)
	local function rawFire()
		local fn = genv.mouse1click or (getgenv and getgenv().mouse1click)
		if type(fn) == "function" then
			pcall(fn)
			return
		end
		local char = player.Character
		local tool = char and char:FindFirstChildOfClass("Tool")
		if tool then
			pcall(function() tool:Activate() end)
			return
		end
		pcall(function()
			local vim = game:GetService("VirtualInputManager")
			local m = UserInputService:GetMouseLocation()
			vim:SendMouseButtonEvent(m.X, m.Y, 0, true, game, 0)
			vim:SendMouseButtonEvent(m.X, m.Y, 0, false, game, 0)
		end)
	end

	local function fireShot()
		rawFire()
		if Feat.onShot then Feat.onShot() end
	end

	-- gira a câmera para o alvo ficar embaixo da setinha do mouse
	local function rotateToCursor(cam, pos, alpha)
		local m = UserInputService:GetMouseLocation()
		local ray = cam:ViewportPointToRay(m.X, m.Y)
		local from = ray.Direction.Unit
		local to = (pos - cam.CFrame.Position).Unit
		local angle = math.acos(math.clamp(from:Dot(to), -1, 1))
		local axis = from:Cross(to)
		if axis.Magnitude < 1e-4 or angle < 1e-4 then return end
		local c = cam.CFrame
		cam.CFrame = CFrame.new(c.Position) * CFrame.fromAxisAngle(axis.Unit, angle * alpha) * c.Rotation
	end

	local function candidates(cam, radius, useFov)
		local center = aimCenter(cam)
		local mine = getRootPart()
		local list = {}
		for _, plr in ipairs(Players:GetPlayers()) do
			if plr ~= player and not ((ignoreTeam or autoShoot) and Feat.isMate(plr)) then
				local char = plr.Character
				local hum = char and char:FindFirstChildOfClass("Humanoid")
				local part = char and aimPart(char)
				if hum and part and hum.Health > 0 then
					local pos, onScreen = cam:WorldToViewportPoint(part.Position)
					local d = (Vector2.new(pos.X, pos.Y) - center).Magnitude
					if onScreen and (not useFov or d <= radius) then
						if not wallCheck or canSee(cam, part, char) then
							list[#list + 1] = {
								plr = plr,
								part = part,
								screen = d,
								hp = hum.Health,
								dist = mine and (part.Position - mine.Position).Magnitude or d,
							}
						end
					end
				end
			end
		end
		return list
	end

	local function score(c)
		if aim.mode == 2 then return c.dist end
		if aim.mode == 3 then return c.hp end
		return c.screen
	end

	local function stillValid(plr)
		if not (plr and plr.Parent == Players) then return false end
		local char = plr.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		return hum ~= nil and hum.Health > 0
	end

	local function pickTarget(cam, radius)
		if aim.current and (aim.lock or aim.forced) then
			if stillValid(aim.current) then
				local part = aimPart(aim.current.Character)
				if part then
					if aim.lock then return part end
					local p, on = cam:WorldToViewportPoint(part.Position)
					local d = (Vector2.new(p.X, p.Y) - aimCenter(cam)).Magnitude
					if on and d <= radius then return part end
				end
			end
			aim.current, aim.forced = nil, false
		end
		local list = candidates(cam, radius, true)
		if #list == 0 then
			aim.current = nil
			return nil
		end
		table.sort(list, function(a, b) return score(a) < score(b) end)
		aim.current = list[1].plr
		return list[1].part
	end

	aim.swap = function()
		local cam = workspace.CurrentCamera
		if not cam then return end
		local radius = fovOn and fovVal or DEFAULT_FOV
		local list = candidates(cam, radius, true)
		if #list == 0 then return end
		table.sort(list, function(a, b) return score(a) < score(b) end)
		local idx = 0
		for i, c in ipairs(list) do
			if c.plr == aim.current then
				idx = i
				break
			end
		end
		aim.current = list[(idx % #list) + 1].plr
		aim.forced = true
	end

	RunService:BindToRenderStep("PouAimbot", Enum.RenderPriority.Camera.Value + 1, function(dt)
		ag.Enabled = aimOn and showFov
		if not aimOn or freecamEnabled then return end

		local cam = workspace.CurrentCamera
		local hum = getHumanoid()
		if not cam or not hum or cam.CameraSubject ~= hum then return end -- não briga com o Observar/Câmera Livre

		local radius = fovOn and fovVal or DEFAULT_FOV
		ring.Size = UDim2.fromOffset(radius * 2, radius * 2)
		if cursorMode then
			local mp = UserInputService:GetMouseLocation()
			ring.Position = UDim2.fromOffset(mp.X, mp.Y)
		else
			ring.Position = UDim2.fromScale(0.5, 0.5)
		end

		if rightOnly and not UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton2) then
			aim.current, aim.forced = nil, false
			return
		end

		local part = pickTarget(cam, radius)
		if not part then return end

		local pos = part.Position
		if aim.predictOn then
			pos = pos + part.AssemblyLinearVelocity * (aim.predictVal / 100 * 0.25)
		end

		local s = smOn and smVal or DEFAULT_SMOOTH
		local base = math.clamp(s / 101, 0.01, 0.99)
		local alpha = 1 - base ^ (math.min(dt, 0.1) * 60)
		if autoShoot then alpha = 1 end -- tiro automático = trava instantânea
		if cursorMode then
			rotateToCursor(cam, pos, alpha)
		else
			cam.CFrame = cam.CFrame:Lerp(CFrame.lookAt(cam.CFrame.Position, pos), alpha)
		end

		-- atira na hora, nunca em quem é do seu time
		if autoShoot and aim.current and not Feat.isMate(aim.current) then
			local tchar = aim.current.Character
			local now = os.clock()
			if tchar and now - lastShot >= 0.09 and canSee(cam, part, tchar) then
				lastShot = now
				fireShot()
			end
		end
	end)

	Feat.section("Aimbot")

	createFeature("Aimbot", {
		onToggle = function(on)
			aimOn = on
			if not on then ag.Enabled = false end
		end,
	})
	createFeature("Aimbot: FOV", {
		min = 30,
		max = 600,
		initial = fovVal,
		onToggle = function(on)
			fovOn = on
		end,
		onChange = function(v)
			fovVal = v
		end,
	})
	createFeature("Aimbot: Suavidade", {
		min = 1,
		max = 99,
		initial = smVal,
		onToggle = function(on)
			smOn = on
		end,
		onChange = function(v)
			smVal = v
		end,
	})
	createFeature("Aimbot: Mostrar FOV", {
		onToggle = function(on)
			showFov = on
		end,
	})
	createFeature("Aimbot: Mirar na Cabeça", {
		onToggle = function(on)
			headAim = on
		end,
	})
	createFeature("Aimbot: Checar Parede", {
		onToggle = function(on)
			wallCheck = on
		end,
	})
	createFeature("Aimbot: Ignorar Time", {
		onToggle = function(on)
			ignoreTeam = on
		end,
	})
	createFeature("Aimbot: Botão Direito", {
		onToggle = function(on)
			rightOnly = on
		end,
	})

	createFeature("Aimbot: Seta do Mouse", {
		onToggle = function(on)
			cursorMode = on
		end,
	})
	createFeature("Aimbot: Atirar Automático", {
		onToggle = function(on)
			autoShoot = on
			if on then aim.current, aim.forced = nil, false end
		end,
	})

	-- Hitbox: aumenta a caixa (HumanoidRootPart) de todos os outros jogadores
	-- Só muda no SEU cliente. Tamanho em studs. Desligar devolve tudo ao normal.
	do
		local hbOn, hbSize, hbShow, hbTeam = false, 8, false, false
		local DEFAULT_HB = 8
		local orig = setmetatable({}, { __mode = "k" }) -- [parte] = valores originais

		local function restoreAll()
			for part, o in pairs(orig) do
				if part and part.Parent then
					pcall(function()
						part.Size = o.Size
						part.Transparency = o.Transparency
						part.CanCollide = o.CanCollide
					end)
				end
				orig[part] = nil
			end
		end

		local function restorePlayer(plr)
			local root = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart")
			local o = root and orig[root]
			if o then
				pcall(function()
					root.Size = o.Size
					root.Transparency = o.Transparency
					root.CanCollide = o.CanCollide
				end)
				orig[root] = nil
			end
		end

		local function expand(plr)
			local char = plr.Character
			local root = char and char:FindFirstChild("HumanoidRootPart")
			local hum = char and char:FindFirstChildOfClass("Humanoid")
			if not root or not hum or hum.Health <= 0 then return end
			if not orig[root] then
				orig[root] = { Size = root.Size, Transparency = root.Transparency, CanCollide = root.CanCollide }
			end
			local s = Vector3.new(hbSize, hbSize, hbSize)
			if root.Size ~= s then root.Size = s end
			local t = hbShow and 0.75 or orig[root].Transparency
			if root.Transparency ~= t then root.Transparency = t end
			if root.CanCollide then root.CanCollide = false end
		end

		local acc = 0
		RunService.Heartbeat:Connect(function(dt)
			if not hbOn then return end
			acc += dt
			if acc < 0.2 then return end
			acc = 0
			for _, plr in ipairs(Players:GetPlayers()) do
				if plr ~= player then
					if hbTeam and Feat.isMate(plr) then
						restorePlayer(plr)
					else
						pcall(expand, plr)
					end
				end
			end
		end)

		createFeature("Hitbox Aumentada", {
			min = 2,
			max = 40,
			initial = DEFAULT_HB,
			onToggle = function(on)
				hbOn = on
				if not on then restoreAll() end
			end,
			onChange = function(v)
				hbSize = v
			end,
		})
		createFeature("Hitbox: Mostrar", {
			onToggle = function(on)
				hbShow = on
				if not on then
					for part, o in pairs(orig) do
						if part.Parent then part.Transparency = o.Transparency end
					end
				end
			end,
		})
		createFeature("Hitbox: Ignorar Time", {
			onToggle = function(on)
				hbTeam = on
			end,
		})
	end

	-- linha do tiro (azul) + marcador de acerto: só aparecem quando o tiro realmente sai
	do
		local lineOn, hitOn = false, false
		local SHOT_COLOR = Color3.fromRGB(40, 140, 255)
		local THICK = 0.14   -- espessura da linha (studs)
		local LIFE = 3.2     -- segundos que a linha fica na tela
		local lastRemote, lastClick = 0, 0
		local hooked, hookOK = false, false

		-- detecta o envio do tiro ao servidor (FireServer/InvokeServer feitos pelo jogo)
		local function installHook()
			if hooked then return end
			hooked = true
			pcall(function()
				local hm, gnm, cc = genv.hookmetamethod, genv.getnamecallmethod, genv.checkcaller
				if type(hm) ~= "function" or type(gnm) ~= "function" then return end
				local wrap = genv.newcclosure or function(f) return f end
				local old
				old = hm(game, "__namecall", wrap(function(self, ...)
					if lineOn or hitOn then
						local m = gnm()
						if (m == "FireServer" or m == "InvokeServer") and not (cc and cc()) then
							lastRemote = os.clock()
						end
					end
					return old(self, ...)
				end))
				hookOK = true
			end)
		end

		-- raio que ignora peças invisíveis/sem colisão, mas sempre acerta personagens
		local function castVisible(from, vec, ignore)
			local params = RaycastParams.new()
			params.FilterType = Enum.RaycastFilterType.Exclude
			params.IgnoreWater = true
			for _ = 1, 10 do
				params.FilterDescendantsInstances = ignore
				local res = workspace:Raycast(from, vec, params)
				if not res then return nil end
				local inst = res.Instance
				local model = inst:FindFirstAncestorOfClass("Model")
				local isChar = model ~= nil and model:FindFirstChildOfClass("Humanoid") ~= nil
				if isChar or (inst.Transparency < 0.9 and inst.CanCollide) then
					return res
				end
				table.insert(ignore, inst)
			end
			return nil
		end

		-- de onde o tiro sai: ponta da arma (muzzle) > Handle > cabeça
		local function muzzlePos(char, cam)
			local tool = char:FindFirstChildOfClass("Tool")
			if tool then
				for _, d in ipairs(tool:GetDescendants()) do
					local n = string.lower(d.Name)
					if n:find("muzzle") or n:find("firepoint") or n:find("fire_point") or n:find("barrel") then
						if d:IsA("Attachment") then return d.WorldPosition end
						if d:IsA("BasePart") then return d.Position end
					end
				end
				local handle = tool:FindFirstChild("Handle")
				if handle and handle:IsA("BasePart") then return handle.Position end
			end
			local head = char:FindFirstChild("Head")
			return head and head.Position or cam.CFrame.Position
		end

		-- ponto exato onde o tiro vai bater (mira -> mundo -> da arma até o ponto)
		local function aimGoal(cam, char, origin)
			local mp = UserInputService:GetMouseLocation()
			local ray = cam:ViewportPointToRay(mp.X, mp.Y)
			local far = ray.Origin + ray.Direction * 2000
			local r1 = castVisible(ray.Origin, ray.Direction * 2000, { char, cam })
			local goal = r1 and r1.Position or far
			local r2 = castVisible(origin, (goal - origin) * 1.002, { char, cam })
			if r2 then
				return r2.Position, true, r2.Instance
			end
			return goal, r1 ~= nil, r1 and r1.Instance or nil
		end

		local function drawLine(origin, goal, hit)
			local cam = workspace.CurrentCamera
			local total = (goal - origin).Magnitude
			if not cam or total < 1 then return end

			local function mk(size, transp, ball)
				local p = Instance.new("Part")
				p.Name = "PouShotLine"
				p.Anchored = true
				p.CanCollide = false
				p.CanQuery = false
				p.CanTouch = false
				p.CastShadow = false
				p.Material = Enum.Material.Neon
				p.Color = SHOT_COLOR
				if ball then p.Shape = Enum.PartType.Ball end
				p.Size = size
				p.Transparency = transp
				p.Parent = cam
				return p
			end
			local core = mk(Vector3.new(THICK, THICK, 0.05), 0)
			local glow = mk(Vector3.new(THICK * 2.6, THICK * 2.6, 0.05), 0.75)
			local dot = mk(Vector3.new(0.5, 0.5, 0.5), 1, true)
			dot.Position = goal

			local t0 = os.clock()
			local c
			c = RunService.RenderStepped:Connect(function()
				local e = os.clock() - t0
				if e >= LIFE or not core.Parent then
					c:Disconnect()
					core:Destroy()
					glow:Destroy()
					dot:Destroy()
					return
				end
				local fly = math.clamp(e / 0.1, 0, 1)
				local len = math.max(total * (1 - (1 - fly) ^ 2), 0.05)
				local fade = math.clamp((e - 0.4) / (LIFE - 0.4), 0, 1)
				local th = THICK * (1 - 0.5 * fade)
				local cf = CFrame.lookAt(origin, goal) * CFrame.new(0, 0, -len / 2)
				core.Size = Vector3.new(th, th, len)
				core.CFrame = cf
				core.Transparency = 0.05 + 0.95 * fade
				glow.Size = Vector3.new(th * 2.6, th * 2.6, len)
				glow.CFrame = cf
				glow.Transparency = 0.75 + 0.25 * fade
				if hit and fly >= 1 then
					dot.Transparency = 0.1 + 0.9 * fade
				end
			end)
		end

		-- marcador de acerto: um X azul (vermelho se matou) no ponto da mira
		local hg = Instance.new("ScreenGui")
		hg.Name = "PouHitMarker"
		hg.ResetOnSpawn = false
		hg.IgnoreGuiInset = true
		hg.DisplayOrder = 30
		hg.Parent = ReplicatedStorage.guiParent()

		local function showHit(pos, kill)
			local col = kill and Color3.fromRGB(255, 70, 70) or SHOT_COLOR
			local holder = Instance.new("Frame")
			holder.Size = UDim2.fromOffset(0, 0)
			holder.Position = UDim2.fromOffset(pos.X, pos.Y)
			holder.BackgroundTransparency = 1
			holder.Parent = hg
			local sc = Instance.new("UIScale")
			sc.Scale = kill and 2 or 1.6
			sc.Parent = holder
			local bars = {}
			for _, s in ipairs({ { -1, -1 }, { 1, -1 }, { -1, 1 }, { 1, 1 } }) do
				local b = Instance.new("Frame")
				b.AnchorPoint = Vector2.new(0.5, 0.5)
				b.Position = UDim2.fromOffset(s[1] * 9, s[2] * 9)
				b.Size = UDim2.fromOffset(3, 11)
				b.Rotation = (s[1] * s[2] > 0) and -45 or 45
				b.BackgroundColor3 = col
				b.BorderSizePixel = 0
				b.Parent = holder
				corner(b, 2)
				bars[#bars + 1] = b
			end
			TweenService:Create(sc, TweenInfo.new(0.14, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
			task.delay(0.3, function()
				for _, b in ipairs(bars) do
					TweenService:Create(b, TweenInfo.new(0.35), { BackgroundTransparency = 1 }):Play()
				end
				task.wait(0.4)
				holder:Destroy()
			end)
		end

		-- o tiro saiu de verdade?
		--  * com hook (executor): o jogo precisa ter mandado o tiro ao servidor logo depois do clique
		--  * sem hook: precisa ter arma na mão e ela não pode estar bloqueada
		local function shotLeft(clickT)
			local char = player.Character
			local hum = char and char:FindFirstChildOfClass("Humanoid")
			if not hum or hum.Health <= 0 then return false end
			if hookOK then
				task.wait(0.15)
				return lastRemote >= clickT
			end
			local tool = char:FindFirstChildOfClass("Tool")
			return tool ~= nil and tool.Enabled
		end

		local function onShot()
			if not (lineOn or hitOn) then return end
			local now = os.clock()
			if now - lastClick < 0.1 then return end
			lastClick = now
			local cam = workspace.CurrentCamera
			local char = player.Character
			if not cam or not char then return end
			-- a direção é travada na hora do clique (precisão)
			local origin = muzzlePos(char, cam)
			local goal, hit, inst = aimGoal(cam, char, origin)
			local mp = UserInputService:GetMouseLocation()
			local model = inst and inst:FindFirstAncestorOfClass("Model")
			local tHum = model and model:FindFirstChildOfClass("Humanoid")
			local pre = tHum and tHum.Health
			task.spawn(function()
				if not shotLeft(now) then return end
				if lineOn then pcall(drawLine, origin, goal, hit) end
				-- acerto confirmado = a vida do alvo realmente caiu
				if hitOn and tHum and pre then
					task.wait(hookOK and 0.2 or 0.3)
					if tHum.Health < pre then
						pcall(showHit, mp, tHum.Health <= 0)
					end
				end
			end)
		end
		Feat.onShot = onShot

		UserInputService.InputBegan:Connect(function(input, processed)
			if processed or not (lineOn or hitOn) then return end
			if input.UserInputType == Enum.UserInputType.MouseButton1 then
				onShot()
			end
		end)

		createFeature("Aimbot: Linha do Tiro", {
			onToggle = function(on)
				lineOn = on
				if on then installHook() end
			end,
		})
		createFeature("Marcador de Acerto", {
			onToggle = function(on)
				hitOn = on
				if on then installHook() end
			end,
		})
	end
end

------------------------------------------------------------------
-- Camisa no céu (módulo servidor local embutido)
------------------------------------------------------------------
local shirtEnabled = false
local shirtRemote = nil
task.spawn(function()
	shirtRemote = ReplicatedStorage:WaitForChild("PouShirtSky", 5)
end)
Feat.section("Efeitos")

createFeature("Camisa no Céu", {
	onToggle = function(on)
		shirtEnabled = on
		if shirtRemote then
			shirtRemote:FireServer(on)
		end
	end,
})

------------------------------------------------------------------
-- Camisa em todos os objetos do mapa (paredes, blocos, etc.)
-- O servidor coloca o atributo "PouSkyTex" em quem liga a Camisa no Céu;
-- aqui cada cliente cobre os objetos perto da câmera com a mesma imagem.
------------------------------------------------------------------
do
	local OBJ_RADIUS = 300     -- distância máxima da câmera (studs)
	local OBJ_MAX_PARTS = 700  -- limite de objetos ao mesmo tempo (para não travar)
	local OBJ_TILE = 16        -- tamanho de cada repetição da imagem, em studs
	local SCAN_INTERVAL = 1    -- segundos entre cada varredura

	local FACES = {
		Enum.NormalId.Top, Enum.NormalId.Bottom, Enum.NormalId.Front,
		Enum.NormalId.Back, Enum.NormalId.Left, Enum.NormalId.Right,
	}
	local applied = {} -- [peça] = { Texture, ... }
	local appliedCount = 0
	local currentTex = nil

	local function removeFrom(part)
		local list = applied[part]
		if list then
			for _, t in ipairs(list) do
				t:Destroy()
			end
			applied[part] = nil
			appliedCount -= 1
		end
	end

	local function clearAll()
		for part in pairs(applied) do
			removeFrom(part)
		end
	end

	local function applyTo(part, tex)
		local list = {}
		for _, face in ipairs(FACES) do
			local t = Instance.new("Texture")
			t.Name = "PouObjTex"
			t.Texture = tex
			t.Face = face
			t.StudsPerTileU = OBJ_TILE
			t.StudsPerTileV = OBJ_TILE
			t.Parent = part
			list[#list + 1] = t
		end
		applied[part] = list
		appliedCount += 1
	end

	local function getTex()
		local mine = player:GetAttribute("PouSkyTex")
		if type(mine) == "string" and mine ~= "" then return mine end
		for _, plr in ipairs(Players:GetPlayers()) do
			local t = plr:GetAttribute("PouSkyTex")
			if type(t) == "string" and t ~= "" then return t end
		end
		return nil
	end

	local op = OverlapParams.new()
	op.FilterType = Enum.RaycastFilterType.Exclude
	op.MaxParts = OBJ_MAX_PARTS

	task.spawn(function()
		while true do
			task.wait(SCAN_INTERVAL)

			local tex = getTex()
			if tex ~= currentTex then
				clearAll()
				currentTex = tex
			end
			if not tex then continue end

			local cam = workspace.CurrentCamera
			if not cam then continue end

			-- não mexe em personagens nem nas coisas do próprio Pou (céu, chão, fogo, fantasmas)
			local ignore = {}
			for _, plr in ipairs(Players:GetPlayers()) do
				if plr.Character then table.insert(ignore, plr.Character) end
			end
			for _, c in ipairs(workspace:GetChildren()) do
				if string.sub(c.Name, 1, 3) == "Pou" then table.insert(ignore, c) end
			end
			op.FilterDescendantsInstances = ignore

			local keep = {}
			for _, part in ipairs(workspace:GetPartBoundsInRadius(cam.CFrame.Position, OBJ_RADIUS, op)) do
				if part:IsA("Terrain") or part.Transparency > 0.95 or part.Size.Magnitude < 1.5 then
					continue
				end
				keep[part] = true
				if not applied[part] and appliedCount < OBJ_MAX_PARTS then
					applyTo(part, tex)
				end
			end

			-- tira a imagem das peças que ficaram longe ou sumiram
			for part in pairs(applied) do
				if not keep[part] or not part.Parent then
					removeFrom(part)
				end
			end
		end
	end)
end

------------------------------------------------------------------
-- Fantasmas na Cabeça (módulo servidor local embutido)
-- Imagens pequenas aparecem atrás da cabeça, ficam no mundo (então
-- ficam para trás quando o jogador anda), flutuam para cima e somem.
-- Quem liga a opção ganha o atributo "PouGhosts" (replicado pelo servidor)
-- e todos os clientes desenham o efeito nesse jogador.
------------------------------------------------------------------
do
	local GHOST_DECAL_ID = 1847902752

	local INCLUDE_SELF = true      -- também aparece atrás da sua cabeça
	local SPAWN_INTERVAL = 0.1     -- segundos entre cada rodada de imagens
	local EXTRA_WHEN_MOVING = 4    -- imagens extras por rodada quando anda
	local MAX_PER_PLAYER = 150      -- limite de imagens ao mesmo tempo por jogador
	local SIZE_MIN, SIZE_MAX = 0.9, 1.6 -- tamanho da imagem (maior = fantasma maior)
	local RISE_MIN, RISE_MAX = 4, 8
	local LIFETIME_MIN, LIFETIME_MAX = 1.8, 3
	local MAX_DISTANCE = 150

	local ghostImage = "rbxthumb://type=Asset&id=" .. GHOST_DECAL_ID .. "&w=420&h=420"
	local ghostRng = Random.new()
	local ghostList = {} -- [player] = { [part] = true }
	local ghostCount = {} -- [player] = quantidade
	local ghostAcc = 0

	-- Fantasmas saindo do chão do mapa (iguais aos da cabeça): nascem no chão e no topo
	-- dos objetos ao redor da câmera, sobem e somem. Funciona enquanto alguém estiver com a opção ligada.
	local GROUND_RADIUS = 110  -- até onde cobre o chão ao redor de cada jogador com a opção ligada, em studs
	local GROUND_PER_ROUND = 28 -- quantos nascem por rodada (mais = mais fantasmas)
	local GROUND_MAX = 700     -- limite de fantasmas do chão ao mesmo tempo
	local groundList = {}      -- [peça] = true
	local groundCount = 0
	local groundParams = RaycastParams.new()
	groundParams.FilterType = Enum.RaycastFilterType.Exclude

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

	local function clearGround()
		for part in pairs(groundList) do
			part:Destroy()
		end
		groundList = {}
		groundCount = 0
	end

	local function spawnGroundGhost(camPos)
		-- ponto sorteado em volta da câmera; o raio desce até achar chão ou topo de objeto
		local angle = ghostRng:NextNumber(0, math.pi * 2)
		local dist = math.sqrt(ghostRng:NextNumber()) * GROUND_RADIUS
		local origin = camPos + Vector3.new(math.cos(angle) * dist, 40, math.sin(angle) * dist)

		local hit = workspace:Raycast(origin, Vector3.new(0, -300, 0), groundParams)
		if not hit then return end
		if hit.Normal.Y < 0.5 then return end -- só chão e topo (nada de paredes)
		if hit.Instance ~= workspace.Terrain and hit.Instance.Transparency > 0.9 then return end

		local startPos = hit.Position + Vector3.new(0, 0.3, 0)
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
		gui.MaxDistance = GROUND_RADIUS + 60
		gui.ResetOnSpawn = false
		gui.Parent = part

		local img = Instance.new("ImageLabel")
		img.Size = UDim2.fromScale(1, 1)
		img.BackgroundTransparency = 1
		img.Image = ghostImage
		img.ImageTransparency = 1
		img.Rotation = ghostRng:NextNumber(-20, 20)
		img.Parent = gui

		groundList[part] = true
		groundCount += 1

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
			if groundList[part] then
				groundList[part] = nil
				groundCount = math.max(0, groundCount - 1)
			end
			part:Destroy()
		end)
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
			local amount = 3 + (moving and EXTRA_WHEN_MOVING or 0) -- 3 por rodada parado, mais quando anda

			for _ = 1, amount do
				if (ghostCount[plr] or 0) >= MAX_PER_PLAYER then break end
				spawnGhost(plr, head, root)
			end
		end

		-- fantasmas saindo do chão do mapa todo (enquanto alguém estiver com a opção ligada)
		local anyOn = false
		for _, plr in ipairs(Players:GetPlayers()) do
			if plr:GetAttribute("PouGhosts") == true and (plr ~= player or INCLUDE_SELF) then
				anyOn = true
				break
			end
		end
		if not anyOn then
			if groundCount > 0 then clearGround() end
			return
		end
		local cam = workspace.CurrentCamera
		if not cam then return end

		-- o chão enche em volta de cada jogador com a opção ligada (igual aos da cabeça)
		local centers = {}
		for _, plr in ipairs(Players:GetPlayers()) do
			if plr:GetAttribute("PouGhosts") == true and (plr ~= player or INCLUDE_SELF) then
				local r = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart")
				if r and (r.Position - cam.CFrame.Position).Magnitude <= GROUND_RADIUS + 150 then
					centers[#centers + 1] = r.Position
				end
			end
		end
		if #centers == 0 then centers[1] = cam.CFrame.Position end

		local ignore = { ghostFolder }
		for _, p in ipairs(Players:GetPlayers()) do
			if p.Character then table.insert(ignore, p.Character) end
		end
		groundParams.FilterDescendantsInstances = ignore

		for i = 1, GROUND_PER_ROUND do
			if groundCount >= GROUND_MAX then break end
			spawnGroundGhost(centers[(i - 1) % #centers + 1])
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
-- Pele Preta em Chamas (módulo servidor local embutido)
-- Deixa seu personagem todo preto e pegando fogo, para todos verem.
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
	rgbGui.Parent = ReplicatedStorage.guiParent()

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
	-- Crop = enche a tela toda, cortando só o que passar das bordas (sem faixas pretas)
	-- (Fit = mostra a imagem inteira, pode sobrar borda | Stretch = estica para encher)
	local IMAGE_SCALE = Enum.ScaleType.Crop

	local imgGui = Instance.new("ScreenGui")
	imgGui.Name = "PouImage"
	imgGui.ResetOnSpawn = false
	imgGui.IgnoreGuiInset = true
	imgGui.DisplayOrder = 40
	imgGui.Parent = ReplicatedStorage.guiParent()

	local imgCard = Instance.new("Frame")
	imgCard.Size = UDim2.new(1, -4, 0, 48)
	imgCard.BackgroundColor3 = THEME.card
	imgCard.BorderSizePixel = 0
	imgCard.LayoutOrder = nextOrder()
	imgCard:SetAttribute("PouName", "Mostrar Imagem")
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
		img.Image = "rbxthumb://type=Asset&id=" .. IMAGE_ID .. "&w=768&h=432" -- formato de tela de PC (16:9)
		img.ScaleType = IMAGE_SCALE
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
	imgBtn.MouseButton1Click:Connect(function()
		playSound("click")
		showImageNow()
	end)

	----------------------------------------------------------------
	-- Ferramentas para criar os cartões novos (botão, caixa de texto)
	----------------------------------------------------------------
	local function newCard(height, name)
		local c = Instance.new("Frame")
		c.Size = UDim2.new(1, -4, 0, height)
		c.BackgroundColor3 = THEME.card
		c.BorderSizePixel = 0
		c.LayoutOrder = nextOrder()
		if name then c:SetAttribute("PouName", name) end
		c.Parent = scroll
		corner(c, 10)
		stroke(c, THEME.stroke, 1)
		return c
	end

	local function newLabel(parent, key, size)
		local l = Instance.new("TextLabel")
		l.Size = size
		l.Position = UDim2.new(0, 14, 0, 0)
		l.BackgroundTransparency = 1
		reg(l, key)
		l.TextXAlignment = Enum.TextXAlignment.Left
		l.TextColor3 = THEME.text
		l.Font = Enum.Font.GothamSemibold
		l.TextSize = 14
		l.Parent = parent
		return l
	end

	local function newButton(parent, key, pos, size, color)
		local b = Instance.new("TextButton")
		b.Size = size
		b.Position = pos
		b.BackgroundColor3 = color or THEME.accent
		reg(b, key)
		b.TextColor3 = THEME.text
		b.Font = Enum.Font.GothamBold
		b.TextSize = 12
		b.AutoButtonColor = true
		b.Parent = parent
		corner(b, 8)
		b.MouseButton1Click:Connect(function() playSound("click") end)
		return b
	end

	local function newBox(parent, placeholderKey, pos, size, text)
		local box = Instance.new("TextBox")
		box.Size = size
		box.Position = pos
		box.BackgroundColor3 = THEME.bg
		box.Text = text or ""
		reg(box, placeholderKey, "PlaceholderText")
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

	-- cartão simples: nome + um botão
	local function actionCard(nameKey, btnKey, onClick)
		local card = newCard(48, nameKey)
		newLabel(card, nameKey, UDim2.new(1, -130, 0, 46))
		local b = newButton(card, btnKey, UDim2.new(1, -108, 0, 10), UDim2.fromOffset(96, 28))
		b.MouseButton1Click:Connect(onClick)
		return b
	end

	-- envia pedidos ao servidor (módulo servidor local embutido) sem travar se ele ainda não carregou
	local function fireRemote(remoteName, ...)
		local args = table.pack(...)
		task.spawn(function()
			local r = ReplicatedStorage:FindFirstChild(remoteName) or ReplicatedStorage:WaitForChild(remoteName, 5)
			if r then r:FireServer(table.unpack(args, 1, args.n)) end
		end)
	end

	----------------------------------------------------------------
	-- Mostrar Imagem para Todos (todos os jogadores veem a imagem)
	----------------------------------------------------------------
	task.spawn(function()
		local r = ReplicatedStorage:WaitForChild("PouShowImage", 10)
		if r then
			r.OnClientEvent:Connect(function()
				showImageNow()
			end)
		end
	end)
	actionCard("Mostrar Imagem para Todos", "Mostrar", function()
		fireRemote("PouShowImage")
	end)

	----------------------------------------------------------------
	-- Mensagem na Tela (aparece grande na tela de todos)
	----------------------------------------------------------------
	local msgGui = Instance.new("ScreenGui")
	msgGui.Name = "PouMessage"
	msgGui.ResetOnSpawn = false
	msgGui.IgnoreGuiInset = true
	msgGui.DisplayOrder = 41
	msgGui.Parent = ReplicatedStorage.guiParent()

	local MSG_TIME = 5 -- segundos na tela
	local currentMsg = nil
	local function showMessage(text, sender)
		if type(text) ~= "string" or text == "" then return end
		if currentMsg then currentMsg:Destroy() currentMsg = nil end

		-- cartão que desce do topo, com nome de quem enviou, texto e barra de tempo
		local card = Instance.new("CanvasGroup")
		card.AnchorPoint = Vector2.new(0.5, 0)
		card.Position = UDim2.new(0.5, 0, 0, -160)
		card.Size = UDim2.new(0.7, 0, 0, 0)
		card.AutomaticSize = Enum.AutomaticSize.Y
		card.BackgroundColor3 = THEME.bg
		card.BackgroundTransparency = 0.04
		card.BorderSizePixel = 0
		card.GroupTransparency = 1
		card.Active = false
		card.Parent = msgGui
		corner(card, 18)
		stroke(card, THEME.accent, 2)

		local sizeLimit = Instance.new("UISizeConstraint")
		sizeLimit.MinSize = Vector2.new(260, 0)
		sizeLimit.MaxSize = Vector2.new(640, math.huge)
		sizeLimit.Parent = card

		local grad = Instance.new("UIGradient")
		grad.Color = ColorSequence.new(THEME.card, THEME.bg)
		grad.Rotation = 90
		grad.Parent = card

		local pad = Instance.new("UIPadding")
		pad.PaddingTop = UDim.new(0, 14)
		pad.PaddingBottom = UDim.new(0, 14)
		pad.PaddingLeft = UDim.new(0, 18)
		pad.PaddingRight = UDim.new(0, 18)
		pad.Parent = card

		local list = Instance.new("UIListLayout")
		list.Padding = UDim.new(0, 8)
		list.SortOrder = Enum.SortOrder.LayoutOrder
		list.HorizontalAlignment = Enum.HorizontalAlignment.Center
		list.Parent = card

		local header = Instance.new("TextLabel")
		header.LayoutOrder = 1
		header.Size = UDim2.new(1, 0, 0, 14)
		header.BackgroundTransparency = 1
		header.Text = string.upper((type(sender) == "string" and sender ~= "") and sender or tr("Mensagem na Tela"))
		header.TextColor3 = THEME.accent
		header.Font = Enum.Font.GothamBold
		header.TextSize = 12
		header.TextTruncate = Enum.TextTruncate.AtEnd
		header.Parent = card

		local dash = Instance.new("Frame")
		dash.LayoutOrder = 2
		dash.Size = UDim2.fromOffset(36, 3)
		dash.BackgroundColor3 = THEME.accent
		dash.BorderSizePixel = 0
		dash.Parent = card
		corner(dash, 2)

		local body = Instance.new("TextLabel")
		body.LayoutOrder = 3
		body.Size = UDim2.new(1, 0, 0, 0)
		body.AutomaticSize = Enum.AutomaticSize.Y
		body.BackgroundTransparency = 1
		body.Text = text
		body.TextColor3 = THEME.text
		body.Font = Enum.Font.GothamBold
		body.TextSize = 26
		body.TextWrapped = true
		body.TextXAlignment = Enum.TextXAlignment.Center
		body.Parent = card

		local barBg = Instance.new("Frame")
		barBg.LayoutOrder = 4
		barBg.Size = UDim2.new(1, 0, 0, 4)
		barBg.BackgroundColor3 = THEME.off
		barBg.BorderSizePixel = 0
		barBg.Parent = card
		corner(barBg, 2)
		local barFill = Instance.new("Frame")
		barFill.Size = UDim2.fromScale(1, 1)
		barFill.BackgroundColor3 = THEME.accent
		barFill.BorderSizePixel = 0
		barFill.Parent = barBg
		corner(barFill, 2)

		currentMsg = card

		TweenService:Create(card, TweenInfo.new(0.45, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
			Position = UDim2.new(0.5, 0, 0, 90),
			GroupTransparency = 0,
		}):Play()
		TweenService:Create(barFill, TweenInfo.new(MSG_TIME, Enum.EasingStyle.Linear), {
			Size = UDim2.fromScale(0, 1),
		}):Play()

		task.delay(MSG_TIME, function()
			if currentMsg ~= card then return end
			local out = TweenService:Create(card, TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
				Position = UDim2.new(0.5, 0, 0, -160),
				GroupTransparency = 1,
			})
			out:Play()
			out.Completed:Wait()
			if currentMsg == card then currentMsg = nil end
			card:Destroy()
		end)
	end

	task.spawn(function()
		local r = ReplicatedStorage:WaitForChild("PouMessage", 10)
		if r then r.OnClientEvent:Connect(showMessage) end
	end)

	do
		local card = newCard(84, "Mensagem na Tela")
		newLabel(card, "Mensagem na Tela", UDim2.new(1, -28, 0, 36))
		local box = newBox(card, "Digite a mensagem", UDim2.fromOffset(14, 42), UDim2.new(1, -110, 0, 30))
		box.TextXAlignment = Enum.TextXAlignment.Left
		local send = newButton(card, "Enviar", UDim2.new(1, -88, 0, 42), UDim2.fromOffset(74, 30))
		local function doSend()
			local text = box.Text
			if string.gsub(text, "%s", "") == "" then return end
			fireRemote("PouMessage", text)
			box.Text = ""
		end
		send.MouseButton1Click:Connect(doSend)
		box.FocusLost:Connect(function(enter)
			if enter then doSend() end
		end)
	end

	----------------------------------------------------------------
	-- Tocador de Música (toca para todos, em loop)
	----------------------------------------------------------------
	do
		local card = newCard(124, "Tocador de Música")
		newLabel(card, "Tocador de Música", UDim2.new(1, -28, 0, 36))
		local idBox = newBox(card, "ID da música", UDim2.fromOffset(14, 42), UDim2.new(1, -110, 0, 30))
		local volBox = newBox(card, "Volume (0-100)", UDim2.fromOffset(14, 80), UDim2.new(1, -110, 0, 30), "50")
		local playBtn = newButton(card, "Tocar", UDim2.new(1, -88, 0, 42), UDim2.fromOffset(74, 30))
		local stopBtn = newButton(card, "Parar", UDim2.new(1, -88, 0, 80), UDim2.fromOffset(74, 30), Color3.fromRGB(180, 60, 60))

		local function getVolume()
			return math.clamp(tonumber(volBox.Text) or 50, 0, 100) / 100
		end
		playBtn.MouseButton1Click:Connect(function()
			local digits = string.gsub(idBox.Text, "%D", "") -- aceita "rbxassetid://123" também
			local id = tonumber(digits)
			if not id then return end
			fireRemote("PouMusic", "play", id, getVolume())
		end)
		stopBtn.MouseButton1Click:Connect(function()
			fireRemote("PouMusic", "stop")
		end)
		volBox.FocusLost:Connect(function()
			volBox.Text = tostring(math.floor(getVolume() * 100 + 0.5))
			fireRemote("PouMusic", "volume", nil, getVolume())
		end)
	end

	----------------------------------------------------------------
	-- Efeitos no personagem que todos veem: tamanho, rastro e aura
	----------------------------------------------------------------
	do
		local sizeOn, sizeVal, sizeQueued = false, 100, false
		local function sendSize()
			if sizeQueued then return end
			sizeQueued = true
			task.delay(0.25, function() -- junta vários movimentos do slider em um só pedido
				sizeQueued = false
				fireRemote("PouFx", "size", sizeOn, sizeVal / 100)
			end)
		end
		createFeature("Tamanho do Personagem", {
			min = 20,
			max = 500, -- em % (100 = tamanho normal)
			initial = 100,
			onToggle = function(on)
				sizeOn = on
				sendSize()
			end,
			onChange = function(v)
				sizeVal = v
				if sizeOn then sendSize() end
			end,
		})

		createFeature("Rastro Colorido", {
			onToggle = function(on)
				fireRemote("PouFx", "trail", on)
			end,
		})

		createFeature("Aura Arco-Íris", {
			onToggle = function(on)
				fireRemote("PouFx", "aura", on)
			end,
		})
	end

	----------------------------------------------------------------
	-- Girar (o personagem rodopia; os outros jogadores também veem)
	----------------------------------------------------------------
	do
		local spinOn, spinSpeed = false, 10
		createFeature("Girar", {
			max = 30,
			initial = spinSpeed,
			onToggle = function(on)
				spinOn = on
				local hum = getHumanoid()
				if hum then hum.AutoRotate = not on end
			end,
			onChange = function(v)
				spinSpeed = v
			end,
		})
		RunService.RenderStepped:Connect(function(dt)
			if not spinOn then return end
			local root = getRootPart()
			if not root then return end
			local hum = getHumanoid()
			if hum and hum.AutoRotate then hum.AutoRotate = false end -- depois de renascer
			root.CFrame = root.CFrame * CFrame.Angles(0, spinSpeed * 0.5 * dt, 0)
		end)
	end

	----------------------------------------------------------------
	-- Objetos em Órbita, Aviso de Jogo Crackeado e Chão Girando Inclinado
	-- (precisam do PouServer.lua)
	----------------------------------------------------------------
	do
		-- Quem encosta nos objetos em órbita é arremessado: o servidor manda a velocidade
		task.spawn(function()
			local r = ReplicatedStorage:WaitForChild("PouFling", 15)
			if not r then return end
			r.OnClientEvent:Connect(function(vel)
				if typeof(vel) ~= "Vector3" or vel.Magnitude ~= vel.Magnitude then return end
				if vel.Magnitude > 400 then vel = vel.Unit * 400 end
				local root = getRootPart()
				if root then root.AssemblyLinearVelocity = vel end
			end)
		end)

		local orbitSpeed, orbitDist = 5, 9
		task.spawn(function()
			local r = ReplicatedStorage:WaitForChild("PouOrbitInfo", 15)
			if not r then return end
			r.OnClientEvent:Connect(function(n)
				if typeof(n) ~= "number" then return end
				showMessage(n > 0 and ("Objetos em órbita: " .. n) or "Nenhum objeto encontrado para girar", "Órbita")
			end)
		end)
		createFeature("Objetos em Órbita", {
			noRestore = true, -- não liga sozinho ao entrar no jogo
			onToggle = function(on)
				fireRemote("PouOrbitCfg", orbitSpeed, orbitDist) -- garante a configuração antes de ligar
				fireRemote("PouOrbit", on)
			end,
		})

		-- velocidade e distância da órbita (valem na hora, mesmo com a órbita ligada)
		do
			local card = newCard(124, "Configuração da Órbita")
			newLabel(card, "Configuração da Órbita", UDim2.new(1, -28, 0, 36))
			local speedBox = newBox(card, "Velocidade (1-30)", UDim2.fromOffset(14, 42), UDim2.new(1, -110, 0, 30), tostring(orbitSpeed))
			local distBox = newBox(card, "Distância (3-80)", UDim2.fromOffset(14, 80), UDim2.new(1, -110, 0, 30), tostring(orbitDist))
			local apply = newButton(card, "Aplicar", UDim2.new(1, -88, 0, 42), UDim2.fromOffset(74, 68))
			local function applyOrbit()
				orbitSpeed = math.clamp(tonumber(speedBox.Text) or orbitSpeed, 1, 30)
				orbitDist = math.clamp(tonumber(distBox.Text) or orbitDist, 3, 80)
				speedBox.Text = tostring(orbitSpeed)
				distBox.Text = tostring(orbitDist)
				fireRemote("PouOrbitCfg", orbitSpeed, orbitDist)
			end
			apply.MouseButton1Click:Connect(applyOrbit)
			speedBox.FocusLost:Connect(applyOrbit)
			distBox.FocusLost:Connect(applyOrbit)
		end

		-- Chão do mapa girando, inclinado 75° (a velocidade vai no slider)
		local floorOn, floorSpeed, floorTilt, floorQueued = false, 10, 75, false
		local function sendFloor()
			if floorQueued then return end
			floorQueued = true
			task.delay(0.25, function() -- junta vários movimentos do slider em um só pedido
				floorQueued = false
				fireRemote("PouFloorSpin", floorOn, floorSpeed, floorTilt)
			end)
		end
		createFeature("Chão Girando Inclinado", {
			max = 30,
			initial = floorSpeed,
			noRestore = true,
			onToggle = function(on)
				floorOn = on
				sendFloor()
			end,
			onChange = function(v)
				floorSpeed = v
				if floorOn then sendFloor() end
			end,
		})

		-- inclinação do chão em graus (vale na hora, mesmo com o chão girando)
		do
			local card = newCard(84, "Inclinação do Chão")
			newLabel(card, "Inclinação do Chão", UDim2.new(1, -28, 0, 36))
			local tiltBox = newBox(card, "Graus (0-180)", UDim2.fromOffset(14, 42), UDim2.new(1, -110, 0, 30), tostring(floorTilt))
			local apply = newButton(card, "Aplicar", UDim2.new(1, -88, 0, 42), UDim2.fromOffset(74, 30))
			local function applyTilt()
				floorTilt = math.clamp(tonumber(tiltBox.Text) or floorTilt, 0, 180)
				tiltBox.Text = tostring(floorTilt)
				if floorOn then sendFloor() end
			end
			apply.MouseButton1Click:Connect(applyTilt)
			tiltBox.FocusLost:Connect(applyTilt)
		end

		-- Aviso "O seu jogo foi crackeado" em hebraico, no meio da tela, pequeno,
		-- com a tela cinza transparente. Fica na tela até a opção ser desligada.
		local crackGui = Instance.new("ScreenGui")
		crackGui.Name = "PouCrack"
		crackGui.ResetOnSpawn = false
		crackGui.IgnoreGuiInset = true
		crackGui.DisplayOrder = 60
		crackGui.Parent = ReplicatedStorage.guiParent()

		-- "המשחק שלך נפרץ" (escrito em códigos para não depender da codificação do arquivo)
		local CRACK_TEXT = "\u{05D4}\u{05DE}\u{05E9}\u{05D7}\u{05E7} \u{05E9}\u{05DC}\u{05DA} \u{05E0}\u{05E4}\u{05E8}\u{05E5}"
		local CRACK_GRAY = Color3.fromRGB(70, 70, 70)
		local CRACK_DIM = 0.45 -- transparência do cinza (maior = mais transparente)
		local crackDim = nil

		-- on = true: aparece e FICA na tela; on = false: some
		local function setCrack(on)
			if on == true then
				if crackDim and crackDim.Parent then return end
				local dim = Instance.new("Frame")
				dim.Name = "CrackDim"
				dim.Size = UDim2.fromScale(1, 1)
				dim.BackgroundColor3 = CRACK_GRAY
				dim.BackgroundTransparency = 1
				dim.BorderSizePixel = 0
				dim.Active = false
				dim.Parent = crackGui
				crackDim = dim

				local lbl = Instance.new("TextLabel")
				lbl.Name = "CrackText"
				lbl.AnchorPoint = Vector2.new(0.5, 0.5)
				lbl.Position = UDim2.fromScale(0.5, 0.5)
				lbl.Size = UDim2.fromScale(0.5, 0.09)
				lbl.BackgroundTransparency = 1
				lbl.Active = false
				lbl.Text = CRACK_TEXT
				lbl.TextColor3 = Color3.new(1, 1, 1)
				lbl.TextStrokeColor3 = Color3.new(0, 0, 0)
				lbl.TextStrokeTransparency = 0.5
				lbl.TextTransparency = 1
				lbl.Font = Enum.Font.ArimoBold -- fonte com letras hebraicas
				lbl.TextScaled = true
				lbl.TextWrapped = true
				lbl.Parent = dim
				local limit = Instance.new("UITextSizeConstraint")
				limit.MaxTextSize = 34 -- pequeno
				limit.MinTextSize = 14
				limit.Parent = lbl

				TweenService:Create(dim, TweenInfo.new(0.25), { BackgroundTransparency = CRACK_DIM }):Play()
				TweenService:Create(lbl, TweenInfo.new(0.25), { TextTransparency = 0 }):Play()
			else
				local dim = crackDim
				crackDim = nil
				if not dim or not dim.Parent then return end
				local lbl = dim:FindFirstChild("CrackText")
				TweenService:Create(dim, TweenInfo.new(0.3), { BackgroundTransparency = 1 }):Play()
				if lbl then
					TweenService:Create(lbl, TweenInfo.new(0.3), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
				end
				task.delay(0.35, function()
					if dim ~= crackDim then dim:Destroy() end
				end)
			end
		end

		task.spawn(function()
			local r = ReplicatedStorage:WaitForChild("PouCrackShow", 15)
			if r then r.OnClientEvent:Connect(setCrack) end
		end)

		-- configuração do fogo da Camisa no Céu (tamanho, intensidade e cor; vale na hora)
		do
			local card = newCard(160, "Configuração do Fogo")
			newLabel(card, "Configuração do Fogo", UDim2.new(1, -28, 0, 36))
			local sizeBox = newBox(card, "Tamanho (1-30)", UDim2.fromOffset(14, 42), UDim2.new(1, -110, 0, 30), "30")
			local heatBox = newBox(card, "Intensidade (1-30)", UDim2.fromOffset(14, 80), UDim2.new(1, -110, 0, 30), "25")
			local colorBox = newBox(card, "Cor (#RRGGBB)", UDim2.fromOffset(14, 118), UDim2.new(1, -110, 0, 30), "#FF1E1E")
			local apply = newButton(card, "Aplicar", UDim2.new(1, -88, 0, 42), UDim2.fromOffset(74, 106))
			local function applyFire()
				local size = math.clamp(tonumber(sizeBox.Text) or 30, 1, 30)
				local heat = math.clamp(tonumber(heatBox.Text) or 25, 1, 30)
				sizeBox.Text, heatBox.Text = tostring(size), tostring(heat)
				local hex = string.match(colorBox.Text, "^%s*#?(%x%x%x%x%x%x)%s*$")
				if hex then
					fireRemote("PouFireCfg", size, heat,
						tonumber(string.sub(hex, 1, 2), 16),
						tonumber(string.sub(hex, 3, 4), 16),
						tonumber(string.sub(hex, 5, 6), 16))
				else
					fireRemote("PouFireCfg", size, heat) -- cor inválida: mantém a atual
					colorBox.Text = "#FF1E1E"
				end
			end
			apply.MouseButton1Click:Connect(applyFire)
			for _, b in ipairs({ sizeBox, heatBox, colorBox }) do
				b.FocusLost:Connect(applyFire)
			end
		end

		-- Part Giratória: segure o botão do mouse (ou o dedo) numa part, arraste para movê-la.
		-- Ela gira muito rápido e arremessa quem ela tocar. O slider é a velocidade de giro.
		do
			local mouse = player:GetMouse()
			local grabOn, holding, heldPart, grabSpeed = false, false, nil, 40
			local holdInput = nil -- o dedo/botão que está segurando (outros dedos não soltam a part)
			local highlight = nil
			local sendAcc = 0
			local grabR = nil
			local rp = RaycastParams.new()
			rp.FilterType = Enum.RaycastFilterType.Exclude

			task.spawn(function()
				grabR = ReplicatedStorage:WaitForChild("PouGrab", 15)
				if not grabR then return end
				grabR.OnClientEvent:Connect(function(kind, v, reason)
					if kind == "state" and v == false then -- o servidor recusou ou soltou
						holding, heldPart, holdInput = false, nil, nil
						if highlight then highlight:Destroy() highlight = nil end
						if type(reason) == "string" then showMessage(reason, "Part Giratória") end
					end
				end)
			end)

			local function send(...)
				if grabR then grabR:FireServer(...) end
			end

			local function setHolding(on, part)
				holding = on
				heldPart = on and part or nil
				if highlight then highlight:Destroy() highlight = nil end
				if on and part then
					highlight = Instance.new("Highlight")
					highlight.FillTransparency = 0.6
					highlight.FillColor = THEME.accent
					highlight.OutlineColor = Color3.new(1, 1, 1)
					highlight.Adornee = part
					highlight.Parent = part
				end
			end

			UserInputService.InputBegan:Connect(function(input, processed)
				if processed or not grabOn or holding then return end
				if input.UserInputType ~= Enum.UserInputType.MouseButton1
					and input.UserInputType ~= Enum.UserInputType.Touch then return end
				local t = mouse.Target
				if not t or t:IsA("Terrain") then
					showMessage("Nenhuma part embaixo do mouse", "Part Giratória")
					return
				end
				if player.Character and t:IsDescendantOf(player.Character) then return end
				if not grabR then
					showMessage("O módulo servidor local não respondeu", "Part Giratória")
					return
				end
				holdInput = input
				send("grab", t, grabSpeed)
				setHolding(true, t)
			end)

			UserInputService.InputEnded:Connect(function(input)
				if not holding then return end
				local sameTouch = input == holdInput
				local sameMouse = input.UserInputType == Enum.UserInputType.MouseButton1
					and holdInput and holdInput.UserInputType == Enum.UserInputType.MouseButton1
				if sameTouch or sameMouse then
					holdInput = nil
					send("release")
					setHolding(false)
				end
			end)

			RunService.RenderStepped:Connect(function(dt)
				if not holding or not heldPart then return end
				if not heldPart.Parent then
					send("release")
					setHolding(false)
					return
				end
				sendAcc += dt
				if sendAcc < 1 / 30 then return end
				sendAcc = 0

				local cam = workspace.CurrentCamera
				if not cam then return end
				local ray
				if UserInputService.MouseEnabled then
					local loc = UserInputService:GetMouseLocation()
					ray = cam:ViewportPointToRay(loc.X, loc.Y)
				else
					ray = cam:ScreenPointToRay(mouse.X, mouse.Y)
				end
				local ignore = { heldPart }
				if player.Character then table.insert(ignore, player.Character) end
				rp.FilterDescendantsInstances = ignore
				local hit = workspace:Raycast(ray.Origin, ray.Direction * 500, rp)
				local pos
				if hit then
					pos = hit.Position + hit.Normal * (heldPart.Size.Magnitude * 0.25 + 1)
				else
					pos = ray.Origin + ray.Direction * 60
				end
				send("move", pos)
			end)

			createFeature("Part Giratória", {
				min = 1,
				max = 100,
				initial = grabSpeed,
				noRestore = true,
				onToggle = function(on)
					grabOn = on
					if not on and holding then
						send("release")
						setHolding(false)
					end
				end,
				onChange = function(v)
					grabSpeed = v
					if holding then send("speed", v) end
				end,
			})
		end

		createFeature("Aviso de Jogo Crackeado", {
			noRestore = true,
			onToggle = function(on)
				fireRemote("PouCrack", on)
			end,
		})
	end

	----------------------------------------------------------------
	-- Hora do Dia (só para você)
	----------------------------------------------------------------
	do
		local timeOn, timeVal, timeOrig = false, 14, nil
		Feat.section("Ferramentas")

		createFeature("Hora do Dia", {
			max = 24,
			initial = timeVal,
			onToggle = function(on)
				timeOn = on
				if on then
					timeOrig = Lighting.ClockTime
					Lighting.ClockTime = timeVal
				elseif timeOrig then
					Lighting.ClockTime = timeOrig
					timeOrig = nil
				end
			end,
			onChange = function(v)
				timeVal = v
				if timeOn then Lighting.ClockTime = v end
			end,
		})
		RunService.RenderStepped:Connect(function()
			-- alguns jogos mudam a hora sozinhos; isto segura o valor escolhido
			if timeOn and Lighting.ClockTime ~= timeVal then
				Lighting.ClockTime = timeVal
			end
		end)
	end

	----------------------------------------------------------------
	-- Modo FPS (tira sombras, partículas e efeitos para rodar melhor)
	----------------------------------------------------------------
	do
		local fpsOn = false
		local fpsSaved = setmetatable({}, { __mode = "k" }) -- [instância] = { propriedade, valor original }
		local fpsLighting = nil
		local fpsQuality = nil
		local fpsConn = nil
		local EFFECTS = {
			ParticleEmitter = true, Trail = true, Beam = true,
			Fire = true, Smoke = true, Sparkles = true,
		}
		local POST = {
			BloomEffect = true, BlurEffect = true, SunRaysEffect = true,
			DepthOfFieldEffect = true, ColorCorrectionEffect = true,
		}

		local function fpsApply(d)
			if string.sub(d.Name, 1, 3) == "Pou" then return end -- não mexe nos efeitos do próprio Pou
			if EFFECTS[d.ClassName] then
				if fpsSaved[d] == nil then fpsSaved[d] = { "Enabled", d.Enabled } end
				d.Enabled = false
			elseif d:IsA("BasePart") then
				if fpsSaved[d] == nil then fpsSaved[d] = { "CastShadow", d.CastShadow } end
				d.CastShadow = false
			end
		end

		local function fpsRestore()
			for inst, saved in pairs(fpsSaved) do
				if inst.Parent then
					pcall(function() inst[saved[1]] = saved[2] end)
				end
			end
			fpsSaved = setmetatable({}, { __mode = "k" })
		end

		createFeature("Modo FPS", {
			onToggle = function(on)
				fpsOn = on
				if fpsConn then
					fpsConn:Disconnect()
					fpsConn = nil
				end

				if on then
					fpsLighting = { GlobalShadows = Lighting.GlobalShadows }
					Lighting.GlobalShadows = false
					pcall(function()
						fpsQuality = settings().Rendering.QualityLevel
						settings().Rendering.QualityLevel = Enum.QualityLevel.Level01
					end)
					pcall(function() workspace.Terrain.Decoration = false end)

					for _, e in ipairs(Lighting:GetChildren()) do
						if POST[e.ClassName] and string.sub(e.Name, 1, 3) ~= "Pou" then
							if fpsSaved[e] == nil then fpsSaved[e] = { "Enabled", e.Enabled } end
							e.Enabled = false
						end
					end

					fpsConn = workspace.DescendantAdded:Connect(function(d)
						if fpsOn then fpsApply(d) end
					end)
					task.spawn(function()
						local n = 0
						for _, d in ipairs(workspace:GetDescendants()) do
							if not fpsOn then return end
							fpsApply(d)
							n += 1
							if n % 400 == 0 then task.wait() end -- não trava o jogo em mapas grandes
						end
					end)
				else
					if fpsLighting then
						Lighting.GlobalShadows = fpsLighting.GlobalShadows
						fpsLighting = nil
					end
					if fpsQuality then
						pcall(function() settings().Rendering.QualityLevel = fpsQuality end)
						fpsQuality = nil
					end
					pcall(function() workspace.Terrain.Decoration = true end)
					fpsRestore()
				end
			end,
		})
	end

	----------------------------------------------------------------
	-- Renascer no Lugar (reseta o personagem e volta para onde você estava)
	----------------------------------------------------------------
	actionCard("Renascer no Lugar", "Renascer", function()
		local root = getRootPart()
		local hum = getHumanoid()
		if not root or not hum then return end
		local cf = root.CFrame
		local conn
		conn = player.CharacterAdded:Connect(function(char)
			conn:Disconnect()
			local r = char:WaitForChild("HumanoidRootPart", 5)
			if not r then return end
			-- o jogo pode reposicionar ao nascer, então reafirma o lugar por um instante
			for _ = 1, 10 do
				r.CFrame = cf
				task.wait(0.1)
			end
		end)
		hum.Health = 0
	end)

	----------------------------------------------------------------
	-- Atalhos de Teclado (ligam e desligam funções com uma tecla)
	----------------------------------------------------------------
	do
		-- tecla = nome da função (igual ao nome no Hub). Edite à vontade.
		local KEYBINDS = {
			[Enum.KeyCode.F] = "Fly",
			[Enum.KeyCode.N] = "Noclip",
			[Enum.KeyCode.V] = "Velocidade",
			[Enum.KeyCode.J] = "Pulo Infinito",
			[Enum.KeyCode.K] = "Invisibilidade",
			[Enum.KeyCode.G] = "Invencível",
			[Enum.KeyCode.L] = "Luz Total",
		}
		local keysOn = false

		createFeature("Atalhos de Teclado", {
			onToggle = function(on)
				keysOn = on
			end,
		})

		-- lista pequena mostrando quais teclas fazem o quê
		local noteCard = newCard(54)
		local note = Instance.new("TextLabel")
		note.Size = UDim2.new(1, -28, 1, -8)
		note.Position = UDim2.new(0, 14, 0, 4)
		note.BackgroundTransparency = 1
		note.TextColor3 = THEME.sub
		note.Font = Enum.Font.Gotham
		note.TextSize = 11
		note.TextWrapped = true
		note.TextXAlignment = Enum.TextXAlignment.Left
		note.TextYAlignment = Enum.TextYAlignment.Center
		note.Parent = noteCard
		local function buildNote()
			local order = { Enum.KeyCode.F, Enum.KeyCode.N, Enum.KeyCode.V, Enum.KeyCode.J, Enum.KeyCode.K, Enum.KeyCode.G, Enum.KeyCode.L }
			local parts = {}
			for _, k in ipairs(order) do
				if KEYBINDS[k] then
					parts[#parts + 1] = k.Name .. " = " .. tr(KEYBINDS[k])
				end
			end
			note.Text = table.concat(parts, "  •  ")
		end
		buildNote()
		table.insert(langHooks, buildNote)

		UserInputService.InputBegan:Connect(function(input, processed)
			if processed or not keysOn then return end
			local name = KEYBINDS[input.KeyCode]
			local toggle = name and Feat.api[name]
			if toggle then toggle() end
		end)
	end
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
	card:SetAttribute("PouName", "Teleporte")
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
	fxGui.Parent = ReplicatedStorage.guiParent()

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

	Feat.doTeleport = doTeleport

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
		go.Text = "◆ " .. loc.name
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
bubbleGui.Parent = ReplicatedStorage.guiParent()

local genieGui = Instance.new("ScreenGui")
genieGui.Name = "PouGenie"
genieGui.ResetOnSpawn = false
genieGui.IgnoreGuiInset = true
genieGui.DisplayOrder = 15
genieGui.Parent = ReplicatedStorage.guiParent()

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

-- Coloca o Hub dentro da tela (w e h opcionais: usa o tamanho novo quando acabou de mudar)
local function clampHub(x, y, w, h)
	local sz = guiSize()
	local fw = w or frame.Size.X.Offset
	local fh = h or frame.Size.Y.Offset
	x = math.clamp(x, math.min(0, sz.X - fw), math.max(sz.X - fw, 0))
	y = math.clamp(y, math.min(0, sz.Y - fh), math.max(sz.Y - fh, 0))
	return x, y
end
Feat.clampHub = clampHub

-- Feat.hubPos guarda a posição certa do Hub (AbsolutePosition erra por causa da barra de cima)
local function setHubPos(x, y, w, h)
	x, y = clampHub(x, y, w, h)
	Feat.hubPos = Vector2.new(x, y)
	frame.Position = UDim2.fromOffset(x, y)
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

-- posição inicial do Hub: centro da tela, guardada à mão
task.spawn(function()
	local waited = 0
	while gui.AbsoluteSize.X < 200 and waited < 2 do
		waited += task.wait()
	end
	local sz = guiSize()
	setHubPos((sz.X - FULL_SIZE.X.Offset) / 2, (sz.Y - FULL_SIZE.Y.Offset) / 2)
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
local hubX, hubY, hubW, hubH = 0, 0, 540, 320
local STRIPS = 26
local KMIN = 0.03

local function lerp(a, b, t)
	return a + (b - a) * t
end

local function smooth(x)
	return x * x * x * (x * (6 * x - 15) + 10) -- smootherstep (bem suave)
end

-- Abrir/fechar leve: a Gui encolhe (ou cresce) até a bolinha. Sem clonar nada, então não trava.
local openScale = Instance.new("UIScale")
openScale.Name = "OpenScale"
openScale.Parent = frame
Feat.openScale = openScale

local function runGenie(closing)
	if busy then return end
	busy = true
	Feat.hubTarget = nil

	if closing then
		local hp = Feat.hubPos or Vector2.new(frame.Position.X.Offset, frame.Position.Y.Offset)
		hubX, hubY = hp.X, hp.Y
		hubW, hubH = frame.Size.X.Offset, frame.Size.Y.Offset
	end
	frame.Visible = true

	local duration = closing and 0.26 or 0.34
	local t0 = os.clock()
	while true do
		local t = math.clamp((os.clock() - t0) / duration, 0, 1)
		local e -- 0 = Hub aberto, 1 = dentro da bolinha
		if closing then
			e = t * t * (3 - 2 * t)
		else
			e = (1 - t) ^ 3
		end
		local k = lerp(1, 0.04, e)
		local bCx = bubblePos.X + CENTER * bubbleScale
		local bCy = bubblePos.Y + CENTER * bubbleScale
		local cx = lerp(hubX + hubW / 2, bCx, e)
		local cy = lerp(hubY + hubH / 2, bCy, e)
		openScale.Scale = k
		frame.Position = UDim2.fromOffset(cx - hubW * k / 2, cy - hubH * k / 2)
		if t >= 1 then break end
		RunService.RenderStepped:Wait()
	end

	openScale.Scale = 1
	if closing then frame.Visible = false end
	setHubPos(hubX, hubY, hubW, hubH)
	if not closing then
		content.Position = UDim2.fromOffset(0, 16)
		TweenService:Create(content, TweenInfo.new(0.32, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
			Position = UDim2.fromOffset(0, 0),
		}):Play()
	end
	hubOpen = not closing
	busy = false
end

-- Bolinha: contador de funções ligadas, pulso, efeito ao apertar e encostar na borda
do
local circleStroke = circle:FindFirstChildOfClass("UIStroke")
local pressAmt = 0

local circleScaleObj = Instance.new("UIScale")
circleScaleObj.Parent = circle

local badge = Instance.new("TextLabel")
badge.Name = "Badge"
badge.Size = UDim2.fromOffset(20, 20)
badge.AnchorPoint = Vector2.new(0.5, 0.5)
badge.Position = UDim2.fromOffset(CENTER + 20, CENTER - 20)
badge.BackgroundColor3 = Color3.fromRGB(235, 70, 70)
badge.Text = "0"
badge.TextColor3 = Color3.new(1, 1, 1)
badge.Font = Enum.Font.GothamBold
badge.TextSize = 11
badge.Visible = false
badge.ZIndex = 6
badge.Parent = bubbleInner
corner(badge, 10)
stroke(badge, Color3.new(1, 1, 1), 1.5)

table.insert(Feat.hooks, function(n)
	badge.Visible = n > 0
	badge.Text = n > 99 and "99+" or tostring(n)
	if n > 0 then
		badge.Size = UDim2.fromOffset(28, 28)
		TweenService:Create(badge, TweenInfo.new(0.22, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
			Size = UDim2.fromOffset(20, 20),
		}):Play()
	end
end)

RunService.RenderStepped:Connect(function(dt)
	pressAmt += ((Feat.pressed and 1 or 0) - pressAmt) * math.min(dt * 18, 1)
	local pulse = 1 + math.sin(os.clock() * 2.2) * 0.025
	circleScaleObj.Scale = pulse * (1 - 0.12 * pressAmt)
	-- anel mais forte quando o Hub está aberto
	local target = hubOpen and 0.15 or 0.65
	circleStroke.Transparency += (target - circleStroke.Transparency) * math.min(dt * 8, 1)
end)

-- ao soltar a bolinha, ela encosta na borda esquerda ou direita mais próxima
function Feat.snap()
	local sz = guiSize()
	local bs = BUBBLE * bubbleScale
	local margin = 6
	local tx = (bubblePos.X + bs / 2 < sz.X / 2) and margin or (sz.X - bs - margin)
	tx = math.clamp(tx, 0, math.max(sz.X - bs, 0))
	local ty = math.clamp(bubblePos.Y, 0, math.max(sz.Y - bs, 0))
	bubblePos = Vector2.new(tx, ty)
	TweenService:Create(bubble, TweenInfo.new(0.28, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
		Position = UDim2.fromOffset(tx, ty),
	}):Play()
end

-- botão ✕ da barra de título
closeBtn.MouseButton1Click:Connect(function()
	if hubOpen and not busy then
		playSound("open")
		task.spawn(runGenie, true)
	end
end)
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
	Feat.section("Aparência da Gui")

	local themeCard = Instance.new("Frame")
	themeCard.Size = UDim2.new(1, -4, 0, 120)
	themeCard.BackgroundColor3 = THEME.card
	themeCard.BorderSizePixel = 0
	themeCard.LayoutOrder = nextOrder()
	themeCard:SetAttribute("PouName", "Cor do tema")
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
		Glass.setClear(color == Glass.CLEAR_COLOR)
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
	do
		-- Transparente: vidro claro (liquid glass), quase sem cor
		local cb = Instance.new("TextButton")
		cb.Name = "ClearSwatch"
		cb.Size = UDim2.fromOffset(30, 30)
		cb.BackgroundColor3 = Color3.new(1, 1, 1)
		cb.BackgroundTransparency = 0.72
		cb.Text = "✦"
		cb.TextColor3 = Color3.new(1, 1, 1)
		cb.TextSize = 14
		cb.Font = Enum.Font.GothamBold
		cb.AutoButtonColor = false
		cb:SetAttribute("NoRecolor", true)
		cb.Parent = swatchRow
		corner(cb, 15)
		local ring = stroke(cb, Color3.new(1, 1, 1), 2)
		ring:SetAttribute("NoRecolor", true)
		table.insert(swatches, { color = Glass.CLEAR_COLOR, stroke = ring })
		cb.MouseButton1Click:Connect(function()
			playSound("click")
			applyAccent(Glass.CLEAR_COLOR)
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
end

do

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
end

do
	-- Liquid Glass: botão para ligar/desligar todo o visual de vidro
	Feat.keep["Liquid Glass"] = true
	createFeature("Liquid Glass", {
		onToggle = function(on)
			Glass.set(on)
		end,
	})
	-- padrão: LIGADO (só fica desligado se você salvou desligado)
	restoreQueue[#restoreQueue + 1] = function()
		local sv = Settings.features["Liquid Glass"]
		local want = true
		if type(sv) == "table" then want = sv.on == true end
		Feat.apply["Liquid Glass"]({ on = want })
	end
end

do

	-- Transparência do fundo
	local alphaOn, alphaVal = false, 30
	local bgOrig = setmetatable({}, { __mode = "k" })   -- transparência original do fundo de cada elemento
	local imgOrig = setmetatable({}, { __mode = "k" })  -- ... das imagens
	local txtOrig = setmetatable({}, { __mode = "k" })  -- ... dos textos
	local TEXT_FACTOR = 0.5 -- o texto fica menos transparente que o fundo, para continuar legível

	local function applyAlpha(d, a)
		if not d:IsA("GuiObject") then return end
		-- fundo (cartões, botões, switches, barras)
		if bgOrig[d] == nil then bgOrig[d] = d.BackgroundTransparency end
		local o = bgOrig[d]
		if o < 1 then
			d.BackgroundTransparency = o + (1 - o) * a
		end
		-- imagens
		if d:IsA("ImageLabel") or d:IsA("ImageButton") then
			if imgOrig[d] == nil then imgOrig[d] = d.ImageTransparency end
			local io = imgOrig[d]
			d.ImageTransparency = io + (1 - io) * a
		end
		-- textos
		if d:IsA("TextLabel") or d:IsA("TextButton") or d:IsA("TextBox") then
			if txtOrig[d] == nil then txtOrig[d] = d.TextTransparency end
			local to = txtOrig[d]
			d.TextTransparency = to + (1 - to) * a * TEXT_FACTOR
		end
	end

	local function setAlpha(a)
		frame.BackgroundTransparency = a
		for _, d in ipairs(content:GetDescendants()) do
			applyAlpha(d, a)
		end
	end

	-- itens criados depois (locais salvos, lista de jogadores...) também ficam transparentes
	content.DescendantAdded:Connect(function(d)
		if alphaOn then
			task.defer(applyAlpha, d, alphaVal / 100)
		end
	end)

	createFeature("Transparência da Gui", {
		max = 90,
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
end

do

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
	fontCard:SetAttribute("PouName", "Fonte da Gui")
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
end

do

	-- Idioma (Português BR / English)
	local langCard = Instance.new("Frame")
	langCard.Size = UDim2.new(1, -4, 0, 48)
	langCard.BackgroundColor3 = THEME.card
	langCard.BorderSizePixel = 0
	langCard.LayoutOrder = nextOrder()
	langCard:SetAttribute("PouName", "Idioma")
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
end

do

	-- Tamanho da Gui (mantém o centro no lugar)
	local guiSizeOn, guiSizeVal = false, 100
	local function setGuiScale(s)
		local fw, fh = FULL_SIZE.X.Offset, FULL_SIZE.Y.Offset
		local hp = Feat.hubPos or frame.AbsolutePosition
		local cx = hp.X + fw / 2 * guiScale
		local cy = hp.Y + fh / 2 * guiScale
		guiScale = s
		guiScaleObj.Scale = s
		frame.Size = UDim2.fromOffset(fw * s, fh * s)
		setHubPos(cx - fw / 2 * s, cy - fh / 2 * s, fw * s, fh * s)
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
end

do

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
end

do
-- ================================================================
-- FUNÇÕES NOVAS (cada bloco roda isolado: se um falhar, o resto do Hub continua)
-- ================================================================
local okAll, errAll = pcall(function()
	local SoundSvc = game:GetService("SoundService")
	local Stats = game:GetService("Stats")

	local function try(label, fn)
		local ok, e = pcall(fn)
		if not ok then warn("[Pou Hub] " .. label .. ": " .. tostring(e)) end
	end

	local more = {
		["Bunny Hop"] = "Bunny Hop",
		["Sem Dano de Queda"] = "No Fall Damage",
		["Planar com o Pulo"] = "Glide with Jump",
		["Velocidade na Água"] = "Water Speed",
		["Velocidade no Ar"] = "Air Speed",
		["Zoom Máximo da Câmera"] = "Max Camera Zoom",
		["Zoom Mínimo da Câmera"] = "Min Camera Zoom",
		["Caixa 2D"] = "2D Box",
		["Distância com Cor"] = "Distance with Color",
		["Esqueleto"] = "Skeleton",
		["ESP de Itens"] = "Item ESP",
		["Seta do Mais Próximo"] = "Nearest Player Arrow",
		["Cor para Pouca Vida"] = "Low Health Color",
		["Aimbot: Prioridade"] = "Aimbot: Priority",
		["Perto de Você"] = "Closest to You",
		["Menos Vida"] = "Lowest Health",
		["Aimbot: Previsão"] = "Aimbot: Prediction",
		["Aimbot: Travar no Alvo"] = "Aimbot: Lock On Target",
		["Trocar Alvo"] = "Switch Target",
		["Trocar"] = "Switch",
		["Trocar Alvo do Aimbot"] = "Switch Aimbot Target",
		["Lista de Jogadores"] = "Player List",
		["Ver"] = "View",
		["TP"] = "TP",
		["Seguir"] = "Follow",
		["Teleportar até o Observado"] = "Teleport to Spectated",
		["Avisar Entrada e Saída"] = "Join/Leave Alerts",
		["entrou no jogo"] = "joined the game",
		["saiu do jogo"] = "left the game",
		["Seguir Jogador"] = "Follow Player",
		["Rastro e Brilho Dinâmicos"] = "Dynamic Trail and Glow",
		["Névoa Colorida"] = "Colored Fog",
		["Céu Colorido"] = "Colored Sky",
		["Volume dos Sons da Gui"] = "Gui Sound Volume",
		["Sons ao Ligar e Desligar"] = "On and Off Sounds",
		["ID do som de ligar"] = "On sound ID",
		["ID do som de desligar"] = "Off sound ID",
		["Aplicar"] = "Apply",
		["Música Pessoal"] = "Personal Music",
		["Teleportes Rápidos"] = "Quick Teleports",
		["Local Rápido"] = "Quick Spot",
		["Salvar aqui"] = "Save here",
		["Vazio"] = "Empty",
		["Gravador de Caminho"] = "Path Recorder",
		["Gravar"] = "Record",
		["Reproduzir"] = "Play",
		["Limpar"] = "Clear",
		["pontos"] = "points",
		["Repetir Caminho em Loop"] = "Loop Path",
		["FPS e Ping Flutuante"] = "Floating FPS and Ping",
		["Lista de Funções Ativas"] = "Active Functions List",
		["Perfis de Configuração"] = "Config Profiles",
		["Nome do perfil (ex.: PvP)"] = "Profile name (e.g. PvP)",
		["Carregar"] = "Load",
		["Teclas das Funções"] = "Function Keys",
		["Tecla do Hub"] = "Hub Key",
		["Exportar e Importar"] = "Export and Import",
		["Exportar"] = "Export",
		["Importar"] = "Import",
		["Copiado!"] = "Copied!",
		["Importado! Tema, idioma e fonte valem ao reiniciar"] = "Imported! Theme, language and font apply on restart",
		["Configuração inválida"] = "Invalid configuration",
		["Texto da configuração"] = "Configuration text",
		["Pressione uma tecla..."] = "Press a key...",
		["Modo Compacto"] = "Compact Mode",
		["Gravando"] = "Recording",
		["Reproduzindo"] = "Playing",
	}
	for i = 1, 3 do
		more["Teleporte Rápido " .. i] = "Quick Teleport " .. i
		more["Salvar Local Rápido " .. i] = "Save Quick Spot " .. i
	end
	more["Gravar Caminho"] = "Record Path"
	more["Reproduzir Caminho"] = "Play Path"
	for k, v in pairs(more) do EN[k] = v end

	Feat.keep["Modo Compacto"] = true
	Feat.keep["Volume dos Sons da Gui"] = true

	-- ------------------------------------------------------------
	-- Ferramentas para montar cartões
	-- ------------------------------------------------------------
	local function newCard(height, name)
		local c = Instance.new("Frame")
		c.Size = UDim2.new(1, -4, 0, height)
		c.BackgroundColor3 = THEME.card
		c.BorderSizePixel = 0
		c.LayoutOrder = nextOrder()
		if name then c:SetAttribute("PouName", name) end
		if Feat.forceTab then c:SetAttribute("PouForceTab", Feat.forceTab) end
		c.Parent = scroll
		corner(c, 10)
		stroke(c, THEME.stroke, 1)
		return c
	end

	local function newLabel(parent, key, size, pos)
		local l = Instance.new("TextLabel")
		l.Size = size
		l.Position = pos or UDim2.new(0, 14, 0, 0)
		l.BackgroundTransparency = 1
		reg(l, key)
		l.TextXAlignment = Enum.TextXAlignment.Left
		l.TextColor3 = THEME.text
		l.Font = Enum.Font.GothamSemibold
		l.TextSize = 14
		l.Parent = parent
		return l
	end

	local function newButton(parent, key, pos, size, color, dynamic)
		local b = Instance.new("TextButton")
		b.Size = size
		b.Position = pos
		b.BackgroundColor3 = color or THEME.accent
		if dynamic then b.Text = tr(key) else reg(b, key) end
		b.TextColor3 = THEME.text
		b.Font = Enum.Font.GothamBold
		b.TextSize = 12
		b.AutoButtonColor = true
		b.Parent = parent
		corner(b, 8)
		b.MouseButton1Click:Connect(function() playSound("click") end)
		return b
	end

	local function newBox(parent, key, pos, size, text)
		local box = Instance.new("TextBox")
		box.Size = size
		box.Position = pos
		box.BackgroundColor3 = THEME.bg
		box.Text = text or ""
		reg(box, key, "PlaceholderText")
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

	local function actionCard(nameKey, btnKey, onClick)
		local card = newCard(48, nameKey)
		newLabel(card, nameKey, UDim2.new(1, -130, 0, 46))
		local b = newButton(card, btnKey, UDim2.new(1, -108, 0, 10), UDim2.fromOffset(96, 28))
		b.MouseButton1Click:Connect(onClick)
		return b
	end

	local function flash(btn, msg)
		local old = btn.Text
		btn.Text = tr(msg)
		task.delay(1.2, function()
			if btn.Parent then btn.Text = old end
		end)
	end

	local function autoCard(name)
		local card = newCard(0, name)
		card.AutomaticSize = Enum.AutomaticSize.Y
		local lay = Instance.new("UIListLayout")
		lay.Padding = UDim.new(0, 6)
		lay.SortOrder = Enum.SortOrder.LayoutOrder
		lay.Parent = card
		local pad = Instance.new("UIPadding")
		pad.PaddingTop = UDim.new(0, 8)
		pad.PaddingBottom = UDim.new(0, 10)
		pad.PaddingLeft = UDim.new(0, 12)
		pad.PaddingRight = UDim.new(0, 12)
		pad.Parent = card
		return card
	end

	local function setLine(f, a, b, col)
		local diff = b - a
		f.Size = UDim2.fromOffset(diff.Magnitude, 1.5)
		f.Position = UDim2.fromOffset((a.X + b.X) / 2, (a.Y + b.Y) / 2)
		f.Rotation = math.deg(math.atan2(diff.Y, diff.X))
		f.BackgroundColor3 = col
		f.Visible = true
	end

	local function tpTo(plr)
		local troot = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart")
		local mine = getRootPart()
		if not troot or not mine then return false end
		local cf = troot.CFrame * CFrame.new(0, 3, 4)
		if Feat.doTeleport then
			task.spawn(Feat.doTeleport, cf)
		else
			mine.CFrame = cf
		end
		return true
	end

	-- ============================================================
	-- PERSONAGEM
	-- ============================================================
	Feat.forceTab = "Personagem"

	try("bunnyhop", function()
		local on = false
		createFeature("Bunny Hop", {
			onToggle = function(v) on = v end,
		})
		RunService.Heartbeat:Connect(function()
			if not on then return end
			local hum = getHumanoid()
			if not hum or hum.Health <= 0 then return end
			if UserInputService:GetFocusedTextBox() then return end
			local held = UserInputService:IsKeyDown(Enum.KeyCode.Space) or hum.Jump
			if held and hum.FloorMaterial ~= Enum.Material.Air then
				hum:ChangeState(Enum.HumanoidStateType.Jumping)
			end
		end)
	end)

	try("queda", function()
		local safeOn, glideOn, glideVal = false, false, 15
		local rp = RaycastParams.new()
		rp.FilterType = Enum.RaycastFilterType.Exclude
		createFeature("Sem Dano de Queda", {
			onToggle = function(v) safeOn = v end,
		})
		createFeature("Planar com o Pulo", {
			min = 2,
			max = 60,
			initial = glideVal,
			onToggle = function(v) glideOn = v end,
			onChange = function(v) glideVal = v end,
		})
		RunService.Heartbeat:Connect(function()
			if not (safeOn or glideOn) or flyEnabled then return end
			local root, hum = getRootPart(), getHumanoid()
			if not root or not hum or hum.Health <= 0 then return end
			if hum.FloorMaterial ~= Enum.Material.Air then return end
			local v = root.AssemblyLinearVelocity
			if v.Y >= -1 then return end
			if glideOn and not UserInputService:GetFocusedTextBox()
				and (UserInputService:IsKeyDown(Enum.KeyCode.Space) or hum.Jump) then
				if v.Y < -glideVal then
					root.AssemblyLinearVelocity = Vector3.new(v.X, -glideVal, v.Z)
				end
				return
			end
			if safeOn then
				rp.FilterDescendantsInstances = { player.Character }
				local hit = workspace:Raycast(root.Position, Vector3.new(0, -14, 0), rp)
				local cap = hit and 18 or 55
				if v.Y < -cap then
					root.AssemblyLinearVelocity = Vector3.new(v.X, -cap, v.Z)
				end
			end
		end)
	end)

	try("velenv", function()
		local wOn, wVal, aOn, aVal = false, 40, false, 40
		local overriding = false
		Feat.speedHook = function(hum)
			local want = nil
			local st = hum:GetState()
			if wOn and st == Enum.HumanoidStateType.Swimming then
				want = wVal
			elseif aOn and st ~= Enum.HumanoidStateType.Swimming and hum.FloorMaterial == Enum.Material.Air then
				want = aVal
			end
			if want then
				overriding = true
				return want
			end
			if overriding then
				overriding = false
				return speedEnabled and currentSpeed or DEFAULT_SPEED
			end
			return nil
		end
		createFeature("Velocidade na Água", {
			min = 1,
			max = 150,
			initial = wVal,
			onToggle = function(v) wOn = v end,
			onChange = function(v) wVal = v end,
		})
		createFeature("Velocidade no Ar", {
			min = 1,
			max = 150,
			initial = aVal,
			onToggle = function(v) aOn = v end,
			onChange = function(v) aVal = v end,
		})
	end)

	try("zoom", function()
		local origMax, origMin = player.CameraMaxZoomDistance, player.CameraMinZoomDistance
		local maxOn, maxVal, minOn, minVal = false, 300, false, 10
		createFeature("Zoom Máximo da Câmera", {
			min = 5,
			max = 1000,
			initial = maxVal,
			onToggle = function(v)
				maxOn = v
				player.CameraMaxZoomDistance = v and maxVal or origMax
			end,
			onChange = function(v)
				maxVal = v
				if maxOn then player.CameraMaxZoomDistance = v end
			end,
		})
		createFeature("Zoom Mínimo da Câmera", {
			min = 0,
			max = 100,
			initial = minVal,
			onToggle = function(v)
				minOn = v
				player.CameraMinZoomDistance = v and minVal or origMin
			end,
			onChange = function(v)
				minVal = v
				if minOn then player.CameraMinZoomDistance = v end
			end,
		})
	end)

	-- ============================================================
	-- ESP
	-- ============================================================
	try("esp2", function()
		Feat.forceTab = "ESP"
		local boxOn, distOn, skelOn, arrowOn = false, false, false, false
		local lowOn, lowPct = false, 30
		local LOWCOL = Color3.fromRGB(255, 0, 170)

		Feat.lowHp = function(plr)
			if not lowOn then return nil end
			local hum = plr.Character and plr.Character:FindFirstChildOfClass("Humanoid")
			if hum and hum.Health > 0 and hum.MaxHealth > 0 and hum.Health / hum.MaxHealth * 100 <= lowPct then
				return LOWCOL
			end
			return nil
		end

		local eg = Instance.new("ScreenGui")
		eg.Name = "PouESP2"
		eg.ResetOnSpawn = false
		eg.IgnoreGuiInset = true
		eg.DisplayOrder = 4
		eg.Parent = ReplicatedStorage.guiParent()

		local B15 = {
			{ "Head", "UpperTorso" }, { "UpperTorso", "LowerTorso" },
			{ "UpperTorso", "LeftUpperArm" }, { "LeftUpperArm", "LeftLowerArm" }, { "LeftLowerArm", "LeftHand" },
			{ "UpperTorso", "RightUpperArm" }, { "RightUpperArm", "RightLowerArm" }, { "RightLowerArm", "RightHand" },
			{ "LowerTorso", "LeftUpperLeg" }, { "LeftUpperLeg", "LeftLowerLeg" }, { "LeftLowerLeg", "LeftFoot" },
			{ "LowerTorso", "RightUpperLeg" }, { "RightUpperLeg", "RightLowerLeg" }, { "RightLowerLeg", "RightFoot" },
		}
		local B6 = {
			{ "Head", "Torso" }, { "Torso", "Left Arm" }, { "Torso", "Right Arm" },
			{ "Torso", "Left Leg" }, { "Torso", "Right Leg" },
		}

		local ent = {}
		local function makeEnt()
			local box = Instance.new("Frame")
			box.BackgroundTransparency = 1
			box.BorderSizePixel = 0
			box.Visible = false
			box.Parent = eg
			local st = Instance.new("UIStroke")
			st.Thickness = 1.5
			st.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
			st.Parent = box
			local d = Instance.new("TextLabel")
			d.AnchorPoint = Vector2.new(0.5, 0)
			d.Size = UDim2.fromOffset(90, 14)
			d.BackgroundTransparency = 1
			d.Font = Enum.Font.GothamBold
			d.TextSize = 12
			d.TextStrokeTransparency = 0.3
			d.Visible = false
			d.Parent = eg
			return { box = box, stroke = st, dist = d, bones = {} }
		end
		local function boneLine(e, i)
			local f = e.bones[i]
			if not f then
				f = Instance.new("Frame")
				f.AnchorPoint = Vector2.new(0.5, 0.5)
				f.BorderSizePixel = 0
				f.Visible = false
				f.Parent = eg
				e.bones[i] = f
			end
			return f
		end
		local function hideEnt(e)
			e.box.Visible = false
			e.dist.Visible = false
			for _, l in pairs(e.bones) do l.Visible = false end
		end

		local arrow = Instance.new("TextLabel")
		arrow.AnchorPoint = Vector2.new(0.5, 0.5)
		arrow.Size = UDim2.fromOffset(34, 34)
		arrow.BackgroundTransparency = 1
		arrow.Text = "➤"
		arrow.TextSize = 28
		arrow.Font = Enum.Font.GothamBold
		arrow.TextStrokeTransparency = 0.3
		arrow.Visible = false
		arrow.Parent = eg
		local arrowDist = Instance.new("TextLabel")
		arrowDist.AnchorPoint = Vector2.new(0.5, 0.5)
		arrowDist.Size = UDim2.fromOffset(60, 14)
		arrowDist.BackgroundTransparency = 1
		arrowDist.Font = Enum.Font.GothamBold
		arrowDist.TextSize = 12
		arrowDist.TextColor3 = Color3.new(1, 1, 1)
		arrowDist.TextStrokeTransparency = 0.3
		arrowDist.Visible = false
		arrowDist.Parent = eg

		local function distColor(d)
			local RED, YEL, GRN = Color3.fromRGB(255, 60, 60), Color3.fromRGB(250, 220, 60), Color3.fromRGB(80, 230, 120)
			if d <= 40 then return RED end
			if d >= 250 then return GRN end
			if d <= 120 then return RED:Lerp(YEL, (d - 40) / 80) end
			return YEL:Lerp(GRN, (d - 120) / 130)
		end

		local wasActive = false
		RunService.RenderStepped:Connect(function()
			local active = boxOn or distOn or skelOn or arrowOn
			if not active then
				if wasActive then
					for _, e in pairs(ent) do hideEnt(e) end
					arrow.Visible = false
					arrowDist.Visible = false
					wasActive = false
				end
				return
			end
			wasActive = true

			local cam = workspace.CurrentCamera
			if not cam then return end
			local vs = cam.ViewportSize
			local center = Vector2.new(vs.X / 2, vs.Y / 2)
			local camPos = cam.CFrame.Position
			local nearest, nearestD = nil, math.huge

			for _, plr in ipairs(Players:GetPlayers()) do
				if plr ~= player then
					local e = ent[plr]
					if not e then
						e = makeEnt()
						ent[plr] = e
					end
					local char = plr.Character
					local root = char and char:FindFirstChild("HumanoidRootPart")
					local hum = char and char:FindFirstChildOfClass("Humanoid")
					local show = root ~= nil and hum ~= nil and hum.Health > 0
						and not (Feat.hideTeam and Feat.isMate(plr))
					if show then
						local dist = (camPos - root.Position).Magnitude
						if dist < nearestD then
							nearest, nearestD = plr, dist
						end
						local col = Feat.colorOf(plr)
						local size = char:GetExtentsSize()
						local top = cam:WorldToViewportPoint(root.Position + Vector3.new(0, size.Y / 2, 0))
						local bot = cam:WorldToViewportPoint(root.Position - Vector3.new(0, size.Y / 2, 0))
						local onScreen = top.Z > 0 and bot.Z > 0
						local cx = (top.X + bot.X) / 2

						if boxOn and onScreen then
							local h = math.abs(bot.Y - top.Y)
							local w = h * 0.55
							e.box.Position = UDim2.fromOffset(cx - w / 2, math.min(top.Y, bot.Y))
							e.box.Size = UDim2.fromOffset(w, h)
							e.stroke.Color = col
							e.box.Visible = true
						else
							e.box.Visible = false
						end

						if distOn and onScreen then
							e.dist.Position = UDim2.fromOffset(cx, math.max(top.Y, bot.Y) + 2)
							e.dist.Text = math.floor(dist + 0.5) .. "m"
							e.dist.TextColor3 = distColor(dist)
							e.dist.Visible = true
						else
							e.dist.Visible = false
						end

						if skelOn then
							local list = (hum.RigType == Enum.HumanoidRigType.R15) and B15 or B6
							for i, pr in ipairs(list) do
								local line = boneLine(e, i)
								local p0 = char:FindFirstChild(pr[1])
								local p1 = char:FindFirstChild(pr[2])
								local drawn = false
								if p0 and p1 then
									local a = cam:WorldToViewportPoint(p0.Position)
									local b = cam:WorldToViewportPoint(p1.Position)
									if a.Z > 0 and b.Z > 0 then
										setLine(line, Vector2.new(a.X, a.Y), Vector2.new(b.X, b.Y), col)
										drawn = true
									end
								end
								if not drawn then line.Visible = false end
							end
							for i = #list + 1, #e.bones do
								if e.bones[i] then e.bones[i].Visible = false end
							end
						else
							for _, l in pairs(e.bones) do l.Visible = false end
						end
					else
						hideEnt(e)
					end
				end
			end

			-- seta para o jogador mais perto, quando ele está fora da tela
			local shownArrow = false
			if arrowOn and nearest then
				local root = nearest.Character and nearest.Character:FindFirstChild("HumanoidRootPart")
				if root then
					local p = cam:WorldToViewportPoint(root.Position)
					local inside = p.Z > 0 and p.X > 0 and p.X < vs.X and p.Y > 0 and p.Y < vs.Y
					if not inside then
						local dir = Vector2.new(p.X, p.Y) - center
						if p.Z < 0 then dir = -dir end
						if dir.Magnitude < 1 then dir = Vector2.new(0, -1) end
						dir = dir.Unit
						local margin = 44
						local sx = (vs.X / 2 - margin) / math.max(math.abs(dir.X), 0.001)
						local sy = (vs.Y / 2 - margin) / math.max(math.abs(dir.Y), 0.001)
						local pos = center + dir * math.min(sx, sy)
						local col = Feat.colorOf(nearest)
						arrow.Position = UDim2.fromOffset(pos.X, pos.Y)
						arrow.Rotation = math.deg(math.atan2(dir.Y, dir.X))
						arrow.TextColor3 = col
						arrow.Visible = true
						local lp = pos - dir * 26
						arrowDist.Position = UDim2.fromOffset(lp.X, lp.Y)
						arrowDist.Text = math.floor(nearestD + 0.5) .. "m"
						arrowDist.Visible = true
						shownArrow = true
					end
				end
			end
			if not shownArrow then
				arrow.Visible = false
				arrowDist.Visible = false
			end
		end)

		Players.PlayerRemoving:Connect(function(plr)
			local e = ent[plr]
			if e then
				e.box:Destroy()
				e.dist:Destroy()
				for _, l in pairs(e.bones) do l:Destroy() end
				ent[plr] = nil
			end
		end)

		createFeature("Caixa 2D", { onToggle = function(v) boxOn = v end })
		createFeature("Distância com Cor", { onToggle = function(v) distOn = v end })
		createFeature("Esqueleto", { onToggle = function(v) skelOn = v end })
		createFeature("Seta do Mais Próximo", { onToggle = function(v) arrowOn = v end })
		createFeature("Cor para Pouca Vida", {
			min = 5,
			max = 90,
			initial = lowPct,
			onToggle = function(v) lowOn = v end,
			onChange = function(v) lowPct = v end,
		})
	end)

	-- Ferramentas de arrastar (usadas pelos painéis abaixo)
	local function makeDraggable(handle, target, onEnd)
		local dragging, startPos, startMouse = false, nil, nil
		handle.InputBegan:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
				dragging = true
				startMouse = input.Position
				startPos = target.Position
				input.Changed:Connect(function()
					if input.UserInputState == Enum.UserInputState.End then
						dragging = false
						if onEnd then onEnd() end
					end
				end)
			end
		end)
		UserInputService.InputChanged:Connect(function(input)
			if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
				local d = input.Position - startMouse
				target.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X, startPos.Y.Scale, startPos.Y.Offset + d.Y)
			end
		end)
	end

	-- vidro simples para os painéis flutuantes
	local function glassPanel(parent, size, pos, radius)
		local f = Instance.new("Frame")
		f.Size = size
		f.Position = pos
		f.BackgroundColor3 = Color3.fromRGB(8, 8, 14)
		f.BackgroundTransparency = 0.4
		f.BorderSizePixel = 0
		f.Active = true
		f.ClipsDescendants = true
		f.Parent = parent
		corner(f, radius)
		glassSheen(f, radius)
		glassRim(f, radius)
		return f
	end

	-- ESP: cor por distância (perto = vermelho, longe = verde)
	try("cordist", function()
		Feat.forceTab = "ESP"
		local maxD = 400
		createFeature("ESP: Cor por Distância", {
			min = 50,
			max = 1000,
			initial = maxD,
			onToggle = function(on)
				Feat.distColor = on
			end,
			onChange = function(v)
				Feat.distMax = v
			end,
		})
		Feat.distMax = maxD
	end)

	-- ESP: setas na borda da tela apontando para quem está fora da câmera
	try("setas", function()
		Feat.forceTab = "ESP"
		local on = false
		local sg = Instance.new("ScreenGui")
		sg.Name = "PouEdgeArrows"
		sg.ResetOnSpawn = false
		sg.IgnoreGuiInset = true
		sg.DisplayOrder = 7
		sg.Enabled = false
		sg.Parent = ReplicatedStorage.guiParent()

		local pool = {}
		local function get(plr)
			local e = pool[plr]
			if e then return e end
			local a = Instance.new("TextLabel")
			a.Size = UDim2.fromOffset(26, 26)
			a.AnchorPoint = Vector2.new(0.5, 0.5)
			a.BackgroundTransparency = 1
			a.Text = "▶"
			a.Font = Enum.Font.GothamBold
			a.TextSize = 22
			a.TextColor3 = Color3.new(1, 1, 1)
			a.TextStrokeTransparency = 0.4
			a.Visible = false
			a.Parent = sg
			local d = Instance.new("TextLabel")
			d.Size = UDim2.fromOffset(50, 14)
			d.AnchorPoint = Vector2.new(0.5, 0.5)
			d.BackgroundTransparency = 1
			d.Font = Enum.Font.GothamBold
			d.TextSize = 11
			d.TextColor3 = Color3.new(1, 1, 1)
			d.TextStrokeTransparency = 0.4
			d.Visible = false
			d.Parent = sg
			e = { a = a, d = d }
			pool[plr] = e
			return e
		end

		RunService.RenderStepped:Connect(function()
			if not on then return end
			local cam = workspace.CurrentCamera
			if not cam then return end
			local vs = cam.ViewportSize
			local center = vs / 2
			local mine = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
			for _, plr in ipairs(Players:GetPlayers()) do
				if plr ~= player then
					local e = get(plr)
					local root = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart")
					local show = false
					if root and not (Feat.hideTeam and Feat.isMate(plr)) then
						local p = cam:WorldToViewportPoint(root.Position)
						local inside = p.Z > 0 and p.X > 0 and p.X < vs.X and p.Y > 0 and p.Y < vs.Y
						if not inside then
							local dir = Vector2.new(p.X, p.Y) - center
							if p.Z < 0 then dir = -dir end
							if dir.Magnitude < 1 then dir = Vector2.new(0, -1) end
							dir = dir.Unit
							local margin = 40
							local sx = (vs.X / 2 - margin) / math.max(math.abs(dir.X), 0.001)
							local sy = (vs.Y / 2 - margin) / math.max(math.abs(dir.Y), 0.001)
							local pos = center + dir * math.min(sx, sy)
							local col = Feat.colorOf(plr)
							e.a.Position = UDim2.fromOffset(pos.X, pos.Y)
							e.a.Rotation = math.deg(math.atan2(dir.Y, dir.X))
							e.a.TextColor3 = col
							local lp = pos - dir * 24
							e.d.Position = UDim2.fromOffset(lp.X, lp.Y)
							e.d.TextColor3 = col
							e.d.Text = mine and (math.floor((mine.Position - root.Position).Magnitude + 0.5) .. "m") or ""
							show = true
						end
					end
					e.a.Visible = show
					e.d.Visible = show
				end
			end
		end)

		Players.PlayerRemoving:Connect(function(plr)
			local e = pool[plr]
			if e then
				e.a:Destroy()
				e.d:Destroy()
				pool[plr] = nil
			end
		end)

		createFeature("ESP: Setas nas Bordas", {
			onToggle = function(v)
				on = v
				sg.Enabled = v
				if not v then
					for _, e in pairs(pool) do
						e.a.Visible = false
						e.d.Visible = false
					end
				end
			end,
		})
	end)

	-- Painel flutuante: relógio + FPS + ping (vidro, arrastável)
	try("relogio", function()
		Feat.forceTab = "Ferramentas"
		local cg = Instance.new("ScreenGui")
		cg.Name = "PouClock"
		cg.ResetOnSpawn = false
		cg.IgnoreGuiInset = true
		cg.DisplayOrder = 25
		cg.Enabled = false
		cg.Parent = ReplicatedStorage.guiParent()

		local cp = Settings.clockPos
		local startPos = (type(cp) == "table" and cp.x and cp.y) and UDim2.fromOffset(cp.x, cp.y) or UDim2.fromOffset(16, 64)
		local box = glassPanel(cg, UDim2.fromOffset(196, 78), startPos, 18)

		local function lbl(y, h, size, font, color)
			local l = Instance.new("TextLabel")
			l.Position = UDim2.fromOffset(16, y)
			l.Size = UDim2.new(1, -32, 0, h)
			l.BackgroundTransparency = 1
			l.Font = font
			l.TextSize = size
			l.TextColor3 = color
			l.TextXAlignment = Enum.TextXAlignment.Left
			l.Parent = box
			return l
		end
		local timeL = lbl(6, 32, 26, Enum.Font.GothamBold, Color3.new(1, 1, 1))
		local dateL = lbl(38, 14, 11, Enum.Font.GothamMedium, THEME.sub)
		local statL = lbl(54, 16, 12, Enum.Font.GothamSemibold, Color3.fromRGB(140, 190, 255))

		makeDraggable(box, box, function()
			Settings.clockPos = { x = box.AbsolutePosition.X, y = box.AbsolutePosition.Y }
			saveSoon()
		end)

		local on = false
		local acc, frames, fps = 0, 0, 0
		RunService.RenderStepped:Connect(function(dt)
			if not on then return end
			acc += dt
			frames += 1
			if acc >= 0.5 then
				fps = math.floor(frames / acc + 0.5)
				acc, frames = 0, 0
				timeL.Text = os.date("%H:%M:%S")
				dateL.Text = os.date("%d/%m/%Y")
				local ok, ping = pcall(function()
					return game:GetService("Stats").Network.ServerStatsItem["Data Ping"]:GetValue()
				end)
				statL.Text = fps .. " FPS" .. (ok and ("  •  " .. math.floor(ping + 0.5) .. " ms") or "")
			end
		end)

		createFeature("Painel: Relógio e FPS", {
			onToggle = function(v)
				on = v
				cg.Enabled = v
			end,
		})
	end)

	-- Log de Ações: histórico do que foi ligado e desligado
	try("log", function()
		Feat.forceTab = "Ferramentas"
		local lg = Instance.new("ScreenGui")
		lg.Name = "PouActionLog"
		lg.ResetOnSpawn = false
		lg.IgnoreGuiInset = true
		lg.DisplayOrder = 26
		lg.Enabled = false
		lg.Parent = ReplicatedStorage.guiParent()

		local win = glassPanel(lg, UDim2.fromOffset(300, 240), UDim2.new(1, -316, 0, 70), 18)

		local bar = Instance.new("Frame")
		bar.Size = UDim2.new(1, 0, 0, 34)
		bar.BackgroundTransparency = 1
		bar.Active = true
		bar.Parent = win
		local ttl = Instance.new("TextLabel")
		ttl.Position = UDim2.fromOffset(16, 0)
		ttl.Size = UDim2.new(1, -90, 1, 0)
		ttl.BackgroundTransparency = 1
		ttl.Text = "Log de Ações"
		ttl.TextColor3 = Color3.new(1, 1, 1)
		ttl.Font = Enum.Font.GothamBold
		ttl.TextSize = 14
		ttl.TextXAlignment = Enum.TextXAlignment.Left
		ttl.Parent = bar
		local clear = Instance.new("TextButton")
		clear.Size = UDim2.fromOffset(56, 22)
		clear.Position = UDim2.new(1, -68, 0, 6)
		clear.BackgroundColor3 = Color3.new(1, 1, 1)
		clear.BackgroundTransparency = 0.85
		clear.Text = "Limpar"
		clear.TextColor3 = Color3.new(1, 1, 1)
		clear.Font = Enum.Font.GothamBold
		clear.TextSize = 11
		clear.AutoButtonColor = false
		clear.Parent = bar
		corner(clear, 11)

		local list = Instance.new("ScrollingFrame")
		list.Position = UDim2.fromOffset(10, 38)
		list.Size = UDim2.new(1, -20, 1, -48)
		list.BackgroundTransparency = 1
		list.BorderSizePixel = 0
		list.ScrollBarThickness = 3
		list.AutomaticCanvasSize = Enum.AutomaticSize.Y
		list.CanvasSize = UDim2.new()
		list.Parent = win
		local ll = Instance.new("UIListLayout")
		ll.Padding = UDim.new(0, 2)
		ll.SortOrder = Enum.SortOrder.LayoutOrder
		ll.Parent = list

		local function rebuild()
			for _, c in ipairs(list:GetChildren()) do
				if c:IsA("TextLabel") then c:Destroy() end
			end
			if #Feat.logs == 0 then
				local l = Instance.new("TextLabel")
				l.Size = UDim2.new(1, 0, 0, 18)
				l.BackgroundTransparency = 1
				l.Text = "Nada ainda. Ligue ou desligue uma função."
				l.TextColor3 = THEME.sub
				l.Font = Enum.Font.Gotham
				l.TextSize = 12
				l.TextXAlignment = Enum.TextXAlignment.Left
				l.Parent = list
				return
			end
			for i, e in ipairs(Feat.logs) do
				local l = Instance.new("TextLabel")
				l.LayoutOrder = i
				l.Size = UDim2.new(1, 0, 0, 16)
				l.BackgroundTransparency = 1
				l.Text = os.date("%H:%M:%S", e.t) .. "   " .. (e.on and "ligou" or "desligou") .. "  " .. tr(e.name)
				l.TextColor3 = e.on and Color3.fromRGB(110, 230, 140) or Color3.fromRGB(255, 120, 120)
				l.Font = Enum.Font.GothamMedium
				l.TextSize = 12
				l.TextXAlignment = Enum.TextXAlignment.Left
				l.TextTruncate = Enum.TextTruncate.AtEnd
				l.Parent = list
			end
		end
		clear.MouseButton1Click:Connect(function()
			table.clear(Feat.logs)
			rebuild()
		end)
		Feat.logHook = function()
			if lg.Enabled then rebuild() end
		end
		makeDraggable(bar, win)

		createFeature("Log de Ações", {
			onToggle = function(v)
				lg.Enabled = v
				if v then rebuild() end
			end,
		})
	end)

	try("itens", function()
		Feat.forceTab = "ESP"
		local on = false
		local items = {}
		local count = 0
		local MAX = 150
		local token = 0
		local conn = nil

		local ig = Instance.new("ScreenGui")
		ig.Name = "PouItems"
		ig.ResetOnSpawn = false
		ig.Parent = ReplicatedStorage.guiParent()

		local COLORS = {
			tool = Color3.fromRGB(255, 220, 120),
			coin = Color3.fromRGB(255, 200, 40),
			chest = Color3.fromRGB(255, 140, 50),
		}
		local ICONS = { tool = "[Tool] ", coin = "[Coin] ", chest = "[Chest] " }

		local function classify(inst)
			if inst:IsA("Tool") then
				local par = inst.Parent
				if par and (par:IsA("Backpack") or Players:GetPlayerFromCharacter(par)) then return nil end
				local h = inst:FindFirstChild("Handle")
				if h and h:IsA("BasePart") then return h, "tool" end
				return nil
			end
			if not (inst:IsA("BasePart") or inst:IsA("Model")) then return nil end
			local n = string.lower(inst.Name)
			local kind = nil
			if string.find(n, "coin", 1, true) or string.find(n, "moeda", 1, true) or string.find(n, "money", 1, true) then
				kind = "coin"
			elseif string.find(n, "chest", 1, true) or string.find(n, "bau", 1, true)
				or string.find(n, "baú", 1, true) or string.find(n, "treasure", 1, true) then
				kind = "chest"
			end
			if not kind then return nil end
			if inst:IsA("Model") then
				if Players:GetPlayerFromCharacter(inst) then return nil end
				local p = inst.PrimaryPart or inst:FindFirstChildWhichIsA("BasePart", true)
				return p, kind
			end
			local m = inst:FindFirstAncestorOfClass("Model")
			if m and Players:GetPlayerFromCharacter(m) then return nil end
			return inst, kind
		end

		local function removeItem(inst)
			local it = items[inst]
			if it then
				it.gui:Destroy()
				items[inst] = nil
				count -= 1
			end
		end

		local function consider(inst)
			if items[inst] or count >= MAX then return end
			local part, kind = classify(inst)
			if not part then return end
			local a = inst.Parent
			while a and a ~= workspace do
				if items[a] then return end
				a = a.Parent
			end
			local bb = Instance.new("BillboardGui")
			bb.Adornee = part
			bb.AlwaysOnTop = true
			bb.Size = UDim2.fromOffset(140, 16)
			bb.StudsOffset = Vector3.new(0, 2, 0)
			bb.MaxDistance = 500
			bb.Parent = ig
			local l = Instance.new("TextLabel")
			l.Size = UDim2.new(1, 0, 1, 0)
			l.BackgroundTransparency = 1
			l.Font = Enum.Font.GothamBold
			l.TextSize = 12
			l.TextColor3 = COLORS[kind]
			l.TextStrokeTransparency = 0.3
			l.Parent = bb
			items[inst] = { gui = bb, label = l, part = part, kind = kind, name = ICONS[kind] .. inst.Name }
			count += 1
		end

		local function clearAll()
			for inst in pairs(items) do removeItem(inst) end
		end

		createFeature("ESP de Itens", {
			onToggle = function(v)
				on = v
				token += 1
				local my = token
				if conn then
					conn:Disconnect()
					conn = nil
				end
				if not v then
					clearAll()
					return
				end
				conn = workspace.DescendantAdded:Connect(function(d)
					if on then consider(d) end
				end)
				task.spawn(function()
					local n = 0
					for _, d in ipairs(workspace:GetDescendants()) do
						if not on or token ~= my then return end
						consider(d)
						n += 1
						if n % 500 == 0 then task.wait() end
					end
				end)
				task.spawn(function()
					while on and token == my do
						local cam = workspace.CurrentCamera
						for inst, it in pairs(items) do
							local gone = not inst.Parent or not it.part.Parent
							if not gone and it.kind == "tool" then
								local par = inst.Parent
								gone = par:IsA("Backpack") or Players:GetPlayerFromCharacter(par) ~= nil
							end
							if gone then
								removeItem(inst)
							elseif cam then
								local d = (cam.CFrame.Position - it.part.Position).Magnitude
								it.label.Text = it.name .. " [" .. math.floor(d + 0.5) .. "m]"
							end
						end
						task.wait(0.5)
					end
				end)
			end,
		})
	end)

	-- ============================================================
	-- AIMBOT (extras)
	-- ============================================================
	try("aimcfg", function()
		Feat.forceTab = "Aimbot"
		local aim = Feat.aim
		if not aim then
			warn("[Pou Hub] aimbot novo indisponível")
			return
		end
		local MODES = { "Mira", "Perto de Você", "Menos Vida" }
		if type(Settings.aimMode) == "number" and MODES[Settings.aimMode] then
			aim.mode = Settings.aimMode
		end

		do
			local card = newCard(48, "Aimbot: Prioridade")
			newLabel(card, "Aimbot: Prioridade", UDim2.new(1, -170, 0, 46))
			local btn = newButton(card, MODES[aim.mode], UDim2.new(1, -150, 0, 10), UDim2.fromOffset(138, 28), nil, true)
			btn.MouseButton1Click:Connect(function()
				aim.mode = aim.mode % #MODES + 1
				aim.current, aim.forced = nil, false
				btn.Text = tr(MODES[aim.mode])
				Settings.aimMode = aim.mode
				saveSoon()
			end)
			langHooks[#langHooks + 1] = function() btn.Text = tr(MODES[aim.mode]) end
		end

		createFeature("Aimbot: Previsão", {
			min = 0,
			max = 100,
			initial = aim.predictVal,
			onToggle = function(v) aim.predictOn = v end,
			onChange = function(v) aim.predictVal = v end,
		})
		createFeature("Aimbot: Travar no Alvo", {
			onToggle = function(v)
				aim.lock = v
				if not v then
					aim.current, aim.forced = nil, false
				end
			end,
		})
		actionCard("Trocar Alvo", "Trocar", function()
			if aim.swap then aim.swap() end
		end)
		Feat.actions["Trocar Alvo do Aimbot"] = function()
			if aim.swap then aim.swap() end
		end
	end)

	-- ============================================================
	-- JOGADORES
	-- ============================================================
	try("jogadores", function()
		Feat.forceTab = "Jogadores"

		-- aviso na tela
		local tg = Instance.new("ScreenGui")
		tg.Name = "PouToast"
		tg.ResetOnSpawn = false
		tg.IgnoreGuiInset = true
		tg.DisplayOrder = 45
		tg.Parent = ReplicatedStorage.guiParent()
		local holder = Instance.new("Frame")
		holder.AnchorPoint = Vector2.new(0.5, 0)
		holder.Position = UDim2.new(0.5, 0, 0, 56)
		holder.Size = UDim2.fromOffset(300, 0)
		holder.AutomaticSize = Enum.AutomaticSize.Y
		holder.BackgroundTransparency = 1
		holder.Parent = tg
		local hl = Instance.new("UIListLayout")
		hl.Padding = UDim.new(0, 6)
		hl.HorizontalAlignment = Enum.HorizontalAlignment.Center
		hl.SortOrder = Enum.SortOrder.LayoutOrder
		hl.Parent = holder
		local toastN = 0
		local function toast(text, color)
			toastN += 1
			local t = Instance.new("TextLabel")
			t.LayoutOrder = toastN
			t.Size = UDim2.fromOffset(280, 32)
			t.BackgroundColor3 = THEME.card
			t.BackgroundTransparency = 0.1
			t.Text = text
			t.TextColor3 = color or THEME.text
			t.Font = Enum.Font.GothamSemibold
			t.TextSize = 13
			t.TextTruncate = Enum.TextTruncate.AtEnd
			t.Parent = holder
			corner(t, 8)
			local st = stroke(t, color or THEME.accent, 1.2)
			task.delay(3, function()
				if not t.Parent then return end
				local o = TweenService:Create(t, TweenInfo.new(0.3), { BackgroundTransparency = 1, TextTransparency = 1 })
				TweenService:Create(st, TweenInfo.new(0.3), { Transparency = 1 }):Play()
				o:Play()
				o.Completed:Wait()
				t:Destroy()
			end)
		end

		local joinConns = {}
		createFeature("Avisar Entrada e Saída", {
			onToggle = function(on)
				for _, c in ipairs(joinConns) do c:Disconnect() end
				joinConns = {}
				if on then
					joinConns[1] = Players.PlayerAdded:Connect(function(p)
						toast(p.DisplayName .. " " .. tr("entrou no jogo"), Color3.fromRGB(80, 220, 110))
					end)
					joinConns[2] = Players.PlayerRemoving:Connect(function(p)
						toast(p.DisplayName .. " " .. tr("saiu do jogo"), Color3.fromRGB(255, 90, 90))
					end)
				end
			end,
		})

		-- seguir jogador
		local followOn, followTarget = false, nil
		local lastPos = nil
		local acc = 0
		Feat.follow = {
			set = function(p)
				followTarget = p
				if not followOn and Feat.api["Seguir Jogador"] then Feat.api["Seguir Jogador"]() end
			end,
		}
		createFeature("Seguir Jogador", {
			onToggle = function(on)
				followOn = on
				lastPos = nil
				if not on then
					local hum, root = getHumanoid(), getRootPart()
					if hum and root then hum:MoveTo(root.Position) end
				end
			end,
		})
		RunService.Heartbeat:Connect(function(dt)
			if not followOn then return end
			acc += dt
			if acc < 0.25 then return end
			acc = 0
			local hum, root = getHumanoid(), getRootPart()
			if not hum or not root or hum.Health <= 0 then return end
			local t = followTarget
			if not (t and t.Parent == Players) then
				t = Feat.spec and Feat.spec.get() or nil
				if not (t and t.Parent == Players) then
					local best, bd = nil, math.huge
					for _, p in ipairs(Players:GetPlayers()) do
						local r = p ~= player and p.Character and p.Character:FindFirstChild("HumanoidRootPart")
						if r then
							local d = (r.Position - root.Position).Magnitude
							if d < bd then best, bd = p, d end
						end
					end
					t = best
				end
				followTarget = t
			end
			local troot = t and t.Character and t.Character:FindFirstChild("HumanoidRootPart")
			if not troot then return end
			local dist = (troot.Position - root.Position).Magnitude
			if dist > 6 then
				hum:MoveTo(troot.Position)
				local moved = lastPos and (root.Position - lastPos).Magnitude or 99
				if troot.Position.Y - root.Position.Y > 3 or moved < 0.4 then
					hum.Jump = true
				end
			else
				hum:MoveTo(root.Position)
			end
			lastPos = root.Position
		end)

		-- teleportar até o observado
		actionCard("Teleportar até o Observado", "TP", function()
			local p = Feat.spec and Feat.spec.get()
			if p then tpTo(p) end
		end)

		-- lista de jogadores com foto
		local card = autoCard("Lista de Jogadores")
		local title = newLabel(card, "Lista de Jogadores", UDim2.new(1, 0, 0, 22))
		title.LayoutOrder = 1
		local list = Instance.new("Frame")
		list.Size = UDim2.new(1, 0, 0, 0)
		list.AutomaticSize = Enum.AutomaticSize.Y
		list.BackgroundTransparency = 1
		list.LayoutOrder = 2
		list.Parent = card
		local ll = Instance.new("UIListLayout")
		ll.Padding = UDim.new(0, 4)
		ll.SortOrder = Enum.SortOrder.LayoutOrder
		ll.Parent = list

		local function rowButton(row, text, x, w)
			local b = Instance.new("TextButton")
			b.Size = UDim2.fromOffset(w, 26)
			b.Position = UDim2.new(1, x, 0.5, -13)
			b.BackgroundColor3 = THEME.accent
			b.Text = tr(text)
			b.TextColor3 = THEME.text
			b.Font = Enum.Font.GothamBold
			b.TextSize = 11
			b.AutoButtonColor = true
			b.Parent = row
			corner(b, 7)
			b.MouseButton1Click:Connect(function() playSound("click") end)
			return b
		end

		local rebuildQueued = false
		local function rebuild()
			for _, c in ipairs(list:GetChildren()) do
				if c:IsA("GuiObject") then c:Destroy() end
			end
			local plist = {}
			for _, p in ipairs(Players:GetPlayers()) do
				if p ~= player then plist[#plist + 1] = p end
			end
			table.sort(plist, function(a, b) return string.lower(a.Name) < string.lower(b.Name) end)
			if #plist == 0 then
				local e = Instance.new("TextLabel")
				e.Size = UDim2.new(1, 0, 0, 20)
				e.BackgroundTransparency = 1
				e.Text = tr("Nenhum jogador")
				e.TextColor3 = THEME.sub
				e.Font = Enum.Font.Gotham
				e.TextSize = 12
				e.Parent = list
				return
			end
			for i, p in ipairs(plist) do
				local row = Instance.new("Frame")
				row.Size = UDim2.new(1, 0, 0, 40)
				row.BackgroundColor3 = THEME.bg
				row.BorderSizePixel = 0
				row.LayoutOrder = i
				row.Parent = list
				corner(row, 8)

				local av = Instance.new("ImageLabel")
				av.Size = UDim2.fromOffset(32, 32)
				av.Position = UDim2.fromOffset(6, 4)
				av.BackgroundColor3 = THEME.card
				av.Image = "rbxthumb://type=AvatarHeadShot&id=" .. p.UserId .. "&w=60&h=60"
				av.Parent = row
				corner(av, 16)

				local nm = Instance.new("TextLabel")
				nm.Position = UDim2.fromOffset(44, 0)
				nm.Size = UDim2.new(1, -(44 + 140), 1, 0)
				nm.BackgroundTransparency = 1
				nm.Text = p.DisplayName
				nm.TextXAlignment = Enum.TextXAlignment.Left
				nm.TextTruncate = Enum.TextTruncate.AtEnd
				nm.TextColor3 = THEME.text
				nm.Font = Enum.Font.GothamSemibold
				nm.TextSize = 13
				nm.Parent = row

				local follow = rowButton(row, "Seguir", -60, 54)
				local tp = rowButton(row, "TP", -98, 34)
				local view = rowButton(row, "Ver", -138, 36)
				follow.MouseButton1Click:Connect(function()
					if Feat.follow then Feat.follow.set(p) end
				end)
				tp.MouseButton1Click:Connect(function() tpTo(p) end)
				view.MouseButton1Click:Connect(function()
					if Feat.spec then Feat.spec.set(p) end
				end)
			end
		end
		local function queueRebuild()
			if rebuildQueued then return end
			rebuildQueued = true
			task.delay(0.2, function()
				rebuildQueued = false
				rebuild()
			end)
		end
		Players.PlayerAdded:Connect(queueRebuild)
		Players.PlayerRemoving:Connect(queueRebuild)
		langHooks[#langHooks + 1] = rebuild
		rebuild()
	end)

	-- ============================================================
	-- EFEITOS
	-- ============================================================
	try("fxdyn", function()
		Feat.forceTab = "Efeitos"
		local on = false
		local a0, a1, trail, light = nil, nil, nil, nil
		local function clear()
			for _, o in ipairs({ trail, a0, a1, light }) do
				if o then o:Destroy() end
			end
			a0, a1, trail, light = nil, nil, nil, nil
		end
		local function build()
			clear()
			local root = getRootPart()
			if not root then return end
			a0 = Instance.new("Attachment")
			a0.Name = "PouDynA0"
			a0.Position = Vector3.new(0, 1.4, 0)
			a0.Parent = root
			a1 = Instance.new("Attachment")
			a1.Name = "PouDynA1"
			a1.Position = Vector3.new(0, -1.4, 0)
			a1.Parent = root
			trail = Instance.new("Trail")
			trail.Name = "PouDynTrail"
			trail.Attachment0 = a0
			trail.Attachment1 = a1
			trail.Lifetime = 1
			trail.MinLength = 0.05
			trail.LightEmission = 1
			trail.FaceCamera = true
			trail.Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0),
				NumberSequenceKeypoint.new(1, 1),
			})
			trail.Parent = root
			light = Instance.new("PointLight")
			light.Name = "PouDynLight"
			light.Range = 16
			light.Brightness = 2
			light.Parent = root
		end
		createFeature("Rastro e Brilho Dinâmicos", {
			onToggle = function(v)
				on = v
				if v then build() else clear() end
			end,
		})
		RunService.RenderStepped:Connect(function()
			if not on then return end
			if not (trail and trail.Parent) then build() end
			if not trail then return end
			local h = (os.clock() * 0.25) % 1
			local c1 = Color3.fromHSV(h, 1, 1)
			local c2 = Color3.fromHSV((h + 0.2) % 1, 1, 1)
			trail.Color = ColorSequence.new(c1, c2)
			if light then light.Color = c1 end
		end)
		player.CharacterAdded:Connect(function()
			if on then
				task.wait(0.6)
				if on then build() end
			end
		end)
	end)

	try("neblina", function()
		local fogOn, fogVal, fogOrig, fogAtm = false, 40, nil, nil
		local function restoreFog()
			if fogOrig then
				pcall(function()
					Lighting.FogEnd = fogOrig.FogEnd
					Lighting.FogStart = fogOrig.FogStart
					Lighting.FogColor = fogOrig.FogColor
				end)
				if fogAtm and fogAtm.Parent then
					fogAtm.Color = fogOrig.AtmColor
					fogAtm.Density = fogOrig.AtmDensity
				end
				fogOrig, fogAtm = nil, nil
			end
		end
		createFeature("Névoa Colorida", {
			min = 5,
			max = 100,
			initial = fogVal,
			onToggle = function(v)
				fogOn = v
				if v then
					fogAtm = Lighting:FindFirstChildOfClass("Atmosphere")
					fogOrig = {
						FogEnd = Lighting.FogEnd, FogStart = Lighting.FogStart, FogColor = Lighting.FogColor,
						AtmColor = fogAtm and fogAtm.Color or Color3.new(1, 1, 1),
						AtmDensity = fogAtm and fogAtm.Density or 0,
					}
				else
					restoreFog()
				end
			end,
			onChange = function(v) fogVal = v end,
		})
		RunService.RenderStepped:Connect(function()
			if not fogOn then return end
			local c = Color3.fromHSV((os.clock() * 0.1) % 1, 0.8, 1)
			Lighting.FogColor = c
			Lighting.FogStart = 0
			Lighting.FogEnd = math.clamp(1400 - fogVal * 13, 60, 1400)
			if fogAtm and fogAtm.Parent then
				fogAtm.Color = c
				fogAtm.Density = fogVal / 100 * 0.6
			end
		end)
	end)

	try("ceu", function()
		local skyOn, skyOrig, skyAtm = false, nil, nil
		local function restoreSky()
			if skyOrig then
				pcall(function()
					Lighting.ColorShift_Top = skyOrig.Top
					Lighting.ColorShift_Bottom = skyOrig.Bottom
					Lighting.OutdoorAmbient = skyOrig.Outdoor
				end)
				if skyAtm and skyAtm.Parent then skyAtm.Decay = skyOrig.Decay end
				skyOrig, skyAtm = nil, nil
			end
		end
		createFeature("Céu Colorido", {
			onToggle = function(v)
				skyOn = v
				if v then
					skyAtm = Lighting:FindFirstChildOfClass("Atmosphere")
					skyOrig = {
						Top = Lighting.ColorShift_Top, Bottom = Lighting.ColorShift_Bottom,
						Outdoor = Lighting.OutdoorAmbient,
						Decay = skyAtm and skyAtm.Decay or Color3.new(1, 1, 1),
					}
				else
					restoreSky()
				end
			end,
		})
		RunService.RenderStepped:Connect(function()
			if not skyOn then return end
			local h = (os.clock() * 0.08) % 1
			local c = Color3.fromHSV(h, 0.7, 1)
			Lighting.ColorShift_Top = c
			Lighting.ColorShift_Bottom = Color3.fromHSV((h + 0.5) % 1, 0.7, 1)
			Lighting.OutdoorAmbient = Color3.fromHSV(h, 0.35, 0.8)
			if skyAtm and skyAtm.Parent then skyAtm.Decay = c end
		end)
	end)

	try("sons", function()
		-- volume dos sons da Gui (0 = mudo)
		local volOn, volVal = false, 50
		createFeature("Volume dos Sons da Gui", {
			min = 0,
			max = 100,
			initial = volVal,
			onToggle = function(v)
				volOn = v
				SOUNDS._mul = v and (volVal / 50) or 1
			end,
			onChange = function(v)
				volVal = v
				if volOn then SOUNDS._mul = v / 50 end
			end,
		})

		-- sons personalizados ao ligar e desligar
		do
			local defOn, defOff = SOUNDS.on, SOUNDS.off
			local card = newCard(124, "Sons ao Ligar e Desligar")
			newLabel(card, "Sons ao Ligar e Desligar", UDim2.new(1, -28, 0, 36))
			local onBox = newBox(card, "ID do som de ligar", UDim2.fromOffset(14, 42), UDim2.new(1, -110, 0, 30))
			local offBox = newBox(card, "ID do som de desligar", UDim2.fromOffset(14, 80), UDim2.new(1, -110, 0, 30))
			local apply = newButton(card, "Aplicar", UDim2.new(1, -88, 0, 42), UDim2.fromOffset(74, 30))
			local reset = newButton(card, "Padrão", UDim2.new(1, -88, 0, 80), UDim2.fromOffset(74, 30), THEME.off)

			local function setSounds(a, b)
				SOUNDS.on = a and ("rbxassetid://" .. string.format("%d", a)) or defOn
				SOUNDS.off = b and ("rbxassetid://" .. string.format("%d", b)) or defOff
				Settings.sounds = { on = a, off = b }
				saveSoon()
			end
			local function digits(box)
				return tonumber((string.gsub(box.Text, "%D", "")))
			end
			apply.MouseButton1Click:Connect(function()
				setSounds(digits(onBox), digits(offBox))
			end)
			reset.MouseButton1Click:Connect(function()
				onBox.Text, offBox.Text = "", ""
				setSounds(nil, nil)
			end)
			restoreQueue[#restoreQueue + 1] = function()
				local s = Settings.sounds
				if type(s) == "table" then
					local a = type(s.on) == "number" and s.on or nil
					local b = type(s.off) == "number" and s.off or nil
					if a then onBox.Text = tostring(a) end
					if b then offBox.Text = tostring(b) end
					if a or b then setSounds(a, b) end
				end
			end
		end

		-- música pessoal (só você ouve)
		do
			local card = newCard(124, "Música Pessoal")
			newLabel(card, "Música Pessoal", UDim2.new(1, -28, 0, 36))
			local idBox = newBox(card, "ID da música", UDim2.fromOffset(14, 42), UDim2.new(1, -110, 0, 30))
			local volBox = newBox(card, "Volume (0-100)", UDim2.fromOffset(14, 80), UDim2.new(1, -110, 0, 30), "50")
			local playBtn = newButton(card, "Tocar", UDim2.new(1, -88, 0, 42), UDim2.fromOffset(74, 30))
			local stopBtn = newButton(card, "Parar", UDim2.new(1, -88, 0, 80), UDim2.fromOffset(74, 30), Color3.fromRGB(180, 60, 60))
			local snd = nil
			local function vol()
				return math.clamp(tonumber(volBox.Text) or 50, 0, 100) / 100
			end
			playBtn.MouseButton1Click:Connect(function()
				local id = tonumber((string.gsub(idBox.Text, "%D", "")))
				if not id then return end
				if snd then snd:Destroy() end
				snd = Instance.new("Sound")
				snd.Name = "PouPersonalMusic"
				snd.SoundId = "rbxassetid://" .. string.format("%d", id)
				snd.Volume = vol()
				snd.Looped = true
				snd.Parent = SoundSvc
				snd:Play()
			end)
			stopBtn.MouseButton1Click:Connect(function()
				if snd then
					snd:Destroy()
					snd = nil
				end
			end)
			volBox.FocusLost:Connect(function()
				volBox.Text = tostring(math.floor(vol() * 100 + 0.5))
				if snd then snd.Volume = vol() end
			end)
		end
	end)

	-- ============================================================
	-- FERRAMENTAS
	-- ============================================================
	try("quicktp", function()
		Feat.forceTab = "Ferramentas"
		local slots = { false, false, false }
		local pid = tostring(game.PlaceId)
		if type(Settings.quick) ~= "table" then Settings.quick = {} end

		local function persist()
			if restoring then return end
			local arr = {}
			for i = 1, 3 do
				arr[i] = slots[i] and { slots[i]:GetComponents() } or false
			end
			Settings.quick[pid] = arr
			saveSoon()
		end
		local function go(i)
			local cf = slots[i]
			if not cf then return false end
			if Feat.doTeleport then
				task.spawn(Feat.doTeleport, cf)
			else
				local r = getRootPart()
				if r then r.CFrame = cf end
			end
			return true
		end
		local function save(i)
			local r = getRootPart()
			if not r then return false end
			slots[i] = r.CFrame
			persist()
			return true
		end

		local card = newCard(34 + 3 * 38 + 6, "Teleportes Rápidos")
		newLabel(card, "Teleportes Rápidos", UDim2.new(1, -28, 0, 30))
		for i = 1, 3 do
			local y = 34 + (i - 1) * 38
			local lbl = newLabel(card, "Local Rápido", UDim2.new(1, -190, 0, 30), UDim2.new(0, 14, 0, y))
			lbl.Text = tr("Local Rápido") .. " " .. i
			local saveBtn = newButton(card, "Salvar aqui", UDim2.new(1, -168, 0, y + 1), UDim2.fromOffset(92, 28))
			local goBtn = newButton(card, "Ir", UDim2.new(1, -68, 0, y + 1), UDim2.fromOffset(56, 28), THEME.off)
			saveBtn.MouseButton1Click:Connect(function()
				if save(i) then flash(saveBtn, "Salvo!") end
			end)
			goBtn.MouseButton1Click:Connect(function()
				if not go(i) then flash(goBtn, "Vazio") end
			end)
			langHooks[#langHooks + 1] = function()
				lbl.Text = tr("Local Rápido") .. " " .. i
			end
			Feat.actions["Teleporte Rápido " .. i] = function() go(i) end
			Feat.actions["Salvar Local Rápido " .. i] = function() save(i) end
		end

		restoreQueue[#restoreQueue + 1] = function()
			local arr = Settings.quick[pid]
			if type(arr) ~= "table" then return end
			for i = 1, 3 do
				local e = arr[i]
				if type(e) == "table" and #e == 12 then
					local ok, cf = pcall(function() return CFrame.new(table.unpack(e)) end)
					if ok then slots[i] = cf end
				end
			end
		end
	end)

	try("caminho", function()
		Feat.forceTab = "Ferramentas"
		local rec = {}
		local recording, playing, loopOn = false, false, false
		local MAX_POINTS = 4000
		local card = autoCard("Gravador de Caminho")
		local title = newLabel(card, "Gravador de Caminho", UDim2.new(1, 0, 0, 22))
		title.LayoutOrder = 1
		local row = Instance.new("Frame")
		row.Size = UDim2.new(1, 0, 0, 32)
		row.BackgroundTransparency = 1
		row.LayoutOrder = 2
		row.Parent = card
		local recBtn = newButton(row, "Gravar", UDim2.new(0, 0, 0, 0), UDim2.new(0.32, -4, 1, 0), nil, true)
		local playBtn = newButton(row, "Reproduzir", UDim2.new(0.34, 0, 0, 0), UDim2.new(0.32, -4, 1, 0), nil, true)
		local clrBtn = newButton(row, "Limpar", UDim2.new(0.68, 0, 0, 0), UDim2.new(0.32, 0, 1, 0), THEME.off, true)
		local info = Instance.new("TextLabel")
		info.Size = UDim2.new(1, 0, 0, 18)
		info.BackgroundTransparency = 1
		info.TextColor3 = THEME.sub
		info.Font = Enum.Font.Gotham
		info.TextSize = 12
		info.TextXAlignment = Enum.TextXAlignment.Left
		info.LayoutOrder = 3
		info.Parent = card

		local function refresh()
			recBtn.Text = tr(recording and "Parar" or "Gravar")
			playBtn.Text = tr(playing and "Parar" or "Reproduzir")
			local st = ""
			if recording then st = " • " .. tr("Gravando") elseif playing then st = " • " .. tr("Reproduzindo") end
			info.Text = #rec .. " " .. tr("pontos") .. st
		end
		refresh()
		langHooks[#langHooks + 1] = refresh

		local function toggleRec()
			if playing then return end
			recording = not recording
			if recording then rec = {} end
			refresh()
		end
		local function stopPlay()
			playing = false
			refresh()
			local hum, root = getHumanoid(), getRootPart()
			if hum and root then hum:MoveTo(root.Position) end
		end
		local function startPlay()
			if playing then
				stopPlay()
				return
			end
			if recording or #rec == 0 then return end
			playing = true
			refresh()
			task.spawn(function()
				repeat
					for _, pt in ipairs(rec) do
						if not playing then break end
						local hum, root = getHumanoid(), getRootPart()
						if not hum or not root then
							playing = false
							break
						end
						hum:MoveTo(pt.pos)
						if pt.jump then hum.Jump = true end
						local t0 = os.clock()
						while playing and os.clock() - t0 < 2 do
							local r = getRootPart()
							if not r or (r.Position - pt.pos).Magnitude <= 3.5 then break end
							task.wait(0.05)
						end
					end
				until not playing or not loopOn
				if playing then stopPlay() else refresh() end
			end)
		end

		recBtn.MouseButton1Click:Connect(toggleRec)
		playBtn.MouseButton1Click:Connect(startPlay)
		clrBtn.MouseButton1Click:Connect(function()
			if recording or playing then return end
			rec = {}
			refresh()
		end)
		createFeature("Repetir Caminho em Loop", {
			onToggle = function(v) loopOn = v end,
		})
		Feat.actions["Gravar Caminho"] = toggleRec
		Feat.actions["Reproduzir Caminho"] = startPlay

		local acc = 0
		RunService.Heartbeat:Connect(function(dt)
			if not recording then return end
			acc += dt
			if acc < 0.1 then return end
			acc = 0
			local root, hum = getRootPart(), getHumanoid()
			if not root or not hum then return end
			local st = hum:GetState()
			local jumping = st == Enum.HumanoidStateType.Jumping
			local last = rec[#rec]
			if not last or (root.Position - last.pos).Magnitude > 2 or (jumping and not last.jump) then
				if #rec >= MAX_POINTS then
					recording = false
					refresh()
					return
				end
				rec[#rec + 1] = { pos = root.Position, jump = jumping }
				if #rec % 10 == 0 then refresh() end
			end
		end)
	end)

	try("fps", function()
		Feat.forceTab = "Ferramentas"
		local fg = Instance.new("ScreenGui")
		fg.Name = "PouFps"
		fg.ResetOnSpawn = false
		fg.IgnoreGuiInset = true
		fg.DisplayOrder = 25
		fg.Enabled = false
		fg.Parent = ReplicatedStorage.guiParent()

		local W, Hh = 168, 28
		local box = Instance.new("TextButton")
		box.Size = UDim2.fromOffset(W, Hh)
		box.BackgroundColor3 = THEME.bar
		box.BackgroundTransparency = 0.15
		box.AutoButtonColor = false
		box.Text = "-- FPS"
		box.TextColor3 = THEME.text
		box.Font = Enum.Font.GothamBold
		box.TextSize = 12
		box.Parent = fg
		corner(box, 8)
		stroke(box, THEME.accent, 1.2)

		local cur = Vector2.new(0, 0)
		local fp = Settings.fpsPos
		if type(fp) == "table" and type(fp[1]) == "number" and type(fp[2]) == "number" then
			cur = Vector2.new(fp[1], fp[2])
		else
			local vs = workspace.CurrentCamera.ViewportSize
			cur = Vector2.new(vs.X / 2 - W / 2, 8)
		end
		box.Position = UDim2.fromOffset(cur.X, cur.Y)

		local dragInput, dragStart, startPos = nil, nil, nil
		box.InputBegan:Connect(function(input)
			if dragInput then return end
			if input.UserInputType == Enum.UserInputType.MouseButton1
				or input.UserInputType == Enum.UserInputType.Touch then
				dragInput = input
				dragStart = input.Position
				startPos = cur
			end
		end)
		UserInputService.InputChanged:Connect(function(input)
			if dragInput and inputMatches(dragInput, input) then
				local d = input.Position - dragStart
				local vs = workspace.CurrentCamera.ViewportSize
				cur = Vector2.new(
					math.clamp(startPos.X + d.X, 0, math.max(vs.X - W, 0)),
					math.clamp(startPos.Y + d.Y, 0, math.max(vs.Y - Hh, 0))
				)
				box.Position = UDim2.fromOffset(cur.X, cur.Y)
			end
		end)
		UserInputService.InputEnded:Connect(function(input)
			if dragInput and sameInput(dragInput, input) then
				dragInput = nil
				Settings.fpsPos = { math.floor(cur.X), math.floor(cur.Y) }
				saveSoon()
			end
		end)

		local on = false
		local acc, frames = 0, 0
		RunService.RenderStepped:Connect(function(dt)
			if not on then return end
			acc += dt
			frames += 1
			if acc >= 0.5 then
				local fps = math.floor(frames / acc + 0.5)
				local ok, ping = pcall(function()
					return Stats.Network.ServerStatsItem["Data Ping"]:GetValue()
				end)
				box.Text = "▶ " .. fps .. " FPS" .. (ok and ("  ●  " .. math.floor(ping + 0.5) .. "ms") or "")
				acc, frames = 0, 0
			end
		end)
		createFeature("FPS e Ping Flutuante", {
			onToggle = function(v)
				on = v
				fg.Enabled = v
			end,
		})
	end)

	try("ativas", function()
		Feat.forceTab = "Ferramentas"
		local lg = Instance.new("ScreenGui")
		lg.Name = "PouActiveList"
		lg.ResetOnSpawn = false
		lg.IgnoreGuiInset = true
		lg.DisplayOrder = 24
		lg.Enabled = false
		lg.Parent = ReplicatedStorage.guiParent()

		local holder = Instance.new("Frame")
		holder.AnchorPoint = Vector2.new(1, 0)
		holder.Position = UDim2.new(1, -8, 0, 150)
		holder.Size = UDim2.fromOffset(0, 0)
		holder.AutomaticSize = Enum.AutomaticSize.XY
		holder.BackgroundTransparency = 1
		holder.Parent = lg
		local lay = Instance.new("UIListLayout")
		lay.Padding = UDim.new(0, 3)
		lay.HorizontalAlignment = Enum.HorizontalAlignment.Right
		lay.SortOrder = Enum.SortOrder.LayoutOrder
		lay.Parent = holder

		local on = false
		local function rebuild()
			for _, c in ipairs(holder:GetChildren()) do
				if c:IsA("TextLabel") then c:Destroy() end
			end
			if not on then return end
			local names = {}
			for name, v in pairs(Feat.on) do
				if v and not Feat.keep[name] then names[#names + 1] = name end
			end
			table.sort(names)
			for i, name in ipairs(names) do
				local l = Instance.new("TextLabel")
				l.LayoutOrder = i
				l.AutomaticSize = Enum.AutomaticSize.X
				l.Size = UDim2.fromOffset(0, 18)
				l.BackgroundColor3 = THEME.card
				l.BackgroundTransparency = 0.2
				l.Text = tr(name)
				l.TextColor3 = THEME.text
				l.Font = Enum.Font.GothamSemibold
				l.TextSize = 12
				l.Parent = holder
				corner(l, 4)
				local pd = Instance.new("UIPadding")
				pd.PaddingLeft = UDim.new(0, 8)
				pd.PaddingRight = UDim.new(0, 8)
				pd.Parent = l
				local bar = Instance.new("Frame")
				bar.Size = UDim2.new(0, 2, 1, 0)
				bar.Position = UDim2.new(1, 0, 0, 0)
				bar.AnchorPoint = Vector2.new(1, 0)
				bar.BackgroundColor3 = THEME.accent
				bar.BorderSizePixel = 0
				bar.Parent = l
			end
		end
		table.insert(Feat.hooks, function() rebuild() end)
		langHooks[#langHooks + 1] = rebuild
		createFeature("Lista de Funções Ativas", {
			onToggle = function(v)
				on = v
				lg.Enabled = v
				rebuild()
			end,
		})
	end)

	try("perfis", function()
		Feat.forceTab = "Ferramentas"
		if type(Settings.profiles) ~= "table" then Settings.profiles = {} end
		local MAX_PROFILES = 8
		local card = autoCard("Perfis de Configuração")
		local title = newLabel(card, "Perfis de Configuração", UDim2.new(1, 0, 0, 22))
		title.LayoutOrder = 1
		local saveRow = Instance.new("Frame")
		saveRow.Size = UDim2.new(1, 0, 0, 34)
		saveRow.BackgroundTransparency = 1
		saveRow.LayoutOrder = 2
		saveRow.Parent = card
		local nameBox = newBox(saveRow, "Nome do perfil (ex.: PvP)", UDim2.new(0, 0, 0, 0), UDim2.new(1, -84, 1, 0))
		local saveBtn = newButton(saveRow, "Salvar", UDim2.new(1, -76, 0, 0), UDim2.new(0, 76, 1, 0))
		local list = Instance.new("Frame")
		list.Size = UDim2.new(1, 0, 0, 0)
		list.AutomaticSize = Enum.AutomaticSize.Y
		list.BackgroundTransparency = 1
		list.LayoutOrder = 3
		list.Parent = card
		local ll = Instance.new("UIListLayout")
		ll.Padding = UDim.new(0, 4)
		ll.SortOrder = Enum.SortOrder.LayoutOrder
		ll.Parent = list

		local function snapshot()
			local out = {}
			for k, v in pairs(Settings.features) do
				if type(v) == "table" and not Feat.keep[k] then
					out[k] = { on = v.on == true, value = v.value }
				end
			end
			return out
		end
		local function loadProfile(name)
			local p = Settings.profiles[name]
			if type(p) ~= "table" then return end
			for key, fn in pairs(Feat.apply) do
				if not Feat.keep[key] then pcall(fn, p[key]) end
			end
		end

		local rebuild
		rebuild = function()
			for _, c in ipairs(list:GetChildren()) do
				if c:IsA("GuiObject") then c:Destroy() end
			end
			local names = {}
			for name in pairs(Settings.profiles) do names[#names + 1] = name end
			table.sort(names)
			for i, name in ipairs(names) do
				local row = Instance.new("Frame")
				row.Size = UDim2.new(1, 0, 0, 32)
				row.BackgroundColor3 = THEME.bg
				row.BorderSizePixel = 0
				row.LayoutOrder = i
				row.Parent = list
				corner(row, 8)
				local nm = Instance.new("TextLabel")
				nm.Size = UDim2.new(1, -140, 1, 0)
				nm.Position = UDim2.fromOffset(10, 0)
				nm.BackgroundTransparency = 1
				nm.Text = "▪ " .. name
				nm.TextXAlignment = Enum.TextXAlignment.Left
				nm.TextTruncate = Enum.TextTruncate.AtEnd
				nm.TextColor3 = THEME.text
				nm.Font = Enum.Font.GothamSemibold
				nm.TextSize = 13
				nm.Parent = row
				local load = newButton(row, "Carregar", UDim2.new(1, -108, 0.5, -13), UDim2.fromOffset(76, 26), nil, true)
				local del = newButton(row, "✕", UDim2.new(1, -28, 0.5, -13), UDim2.fromOffset(24, 26), THEME.off, true)
				load.MouseButton1Click:Connect(function()
					loadProfile(name)
					flash(load, "OK!")
				end)
				del.MouseButton1Click:Connect(function()
					Settings.profiles[name] = nil
					saveSoon()
					rebuild()
				end)
			end
		end
		langHooks[#langHooks + 1] = rebuild

		saveBtn.MouseButton1Click:Connect(function()
			local n = string.sub(string.match(nameBox.Text, "^%s*(.-)%s*$") or "", 1, 20)
			if n == "" then return end
			local exists = Settings.profiles[n] ~= nil
			local total = 0
			for _ in pairs(Settings.profiles) do total += 1 end
			if not exists and total >= MAX_PROFILES then
				flash(saveBtn, "Cheio")
				return
			end
			Settings.profiles[n] = snapshot()
			nameBox.Text = ""
			saveSoon()
			rebuild()
			flash(saveBtn, "Salvo!")
		end)
		restoreQueue[#restoreQueue + 1] = rebuild
		Feat.reloadProfiles = rebuild
		rebuild()
	end)

	-- ============================================================
	-- CONFIGURAÇÃO
	-- ============================================================
	try("compacto", function()
		Feat.forceTab = "Configuração"
		createFeature("Modo Compacto", {
			onToggle = function(on)
				Feat.compactPending = on
				if Feat.setCompact then Feat.setCompact(on) end
			end,
		})
	end)

	try("export", function()
		Feat.forceTab = "Configuração"
		local card = newCard(138, "Exportar e Importar")
		newLabel(card, "Exportar e Importar", UDim2.new(1, -28, 0, 32))
		local box = Instance.new("TextBox")
		box.Size = UDim2.new(1, -28, 0, 54)
		box.Position = UDim2.fromOffset(14, 34)
		box.BackgroundColor3 = THEME.bg
		box.Text = ""
		reg(box, "Texto da configuração", "PlaceholderText")
		box.PlaceholderColor3 = THEME.sub
		box.TextColor3 = THEME.text
		box.Font = Enum.Font.Code
		box.TextSize = 11
		box.ClearTextOnFocus = false
		box.MultiLine = true
		box.TextWrapped = true
		box.TextXAlignment = Enum.TextXAlignment.Left
		box.TextYAlignment = Enum.TextYAlignment.Top
		box:SetAttribute("PouNoFit", true)
		box.Parent = card
		corner(box, 8)
		stroke(box, THEME.stroke, 1)
		local bpad = Instance.new("UIPadding")
		bpad.PaddingLeft = UDim.new(0, 6)
		bpad.PaddingRight = UDim.new(0, 6)
		bpad.PaddingTop = UDim.new(0, 4)
		bpad.Parent = box

		local expBtn = newButton(card, "Exportar", UDim2.fromOffset(14, 96), UDim2.new(0.5, -20, 0, 30))
		local impBtn = newButton(card, "Importar", UDim2.new(0.5, 6, 0, 96), UDim2.new(0.5, -20, 0, 30))
		local status = Instance.new("TextLabel")
		status.Size = UDim2.new(1, -28, 0, 14)
		status.Position = UDim2.new(0, 14, 0, 124)
		status.BackgroundTransparency = 1
		status.TextColor3 = THEME.sub
		status.Font = Enum.Font.Gotham
		status.TextSize = 10
		status.TextXAlignment = Enum.TextXAlignment.Left
		status.Text = ""
		status.Parent = card

		expBtn.MouseButton1Click:Connect(function()
			local ok, json = pcall(function() return HttpService:JSONEncode(Settings) end)
			if not ok then return end
			box.Text = json
			pcall(function()
				local sc = genv.setclipboard or genv.toclipboard
				if type(sc) == "function" then
					sc(json)
					status.Text = tr("Copiado!")
				end
			end)
		end)
		impBtn.MouseButton1Click:Connect(function()
			local ok, data = pcall(function() return HttpService:JSONDecode(box.Text) end)
			if not ok or type(data) ~= "table" then
				status.Text = tr("Configuração inválida")
				return
			end
			if type(data.features) ~= "table" then data.features = {} end
			if type(data.places) ~= "table" then data.places = {} end
			Settings = data
			for key, fn in pairs(Feat.apply) do
				if not Feat.keep[key] then pcall(fn, Settings.features[key]) end
			end
			if Feat.reloadBinds then pcall(Feat.reloadBinds) end
			if Feat.reloadProfiles then pcall(Feat.reloadProfiles) end
			writeSettings()
			status.Text = tr("Importado! Tema, idioma e fonte valem ao reiniciar")
		end)
	end)

	try("teclas", function()
		Feat.forceTab = "Configuração"
		if type(Settings.binds) ~= "table" then Settings.binds = {} end
		local DEFAULTS = {
			["Trocar Alvo do Aimbot"] = "T",
			["Teleporte Rápido 1"] = "Z",
			["Teleporte Rápido 2"] = "X",
			["Teleporte Rápido 3"] = "C",
		}
		local capturing = nil
		local bindMap = {}

		local function keyName(name)
			local k = Settings.binds[name]
			if k == nil then k = DEFAULTS[name] end
			if k == "" then return nil end
			return k
		end
		local function rebuildMap()
			bindMap = {}
			local function add(name)
				local k = keyName(name)
				if not k then return end
				local ok, kc = pcall(function() return Enum.KeyCode[k] end)
				if ok and kc then
					bindMap[kc] = bindMap[kc] or {}
					table.insert(bindMap[kc], name)
				end
			end
			for name in pairs(Feat.api) do add(name) end
			for name in pairs(Feat.actions) do add(name) end
		end

		-- tecla do Hub
		do
			local ok0, kc0 = pcall(function() return Enum.KeyCode[Settings.hubKey] end)
			if ok0 and kc0 then Feat.hubKey = kc0 end
			local card = newCard(48, "Tecla do Hub")
			newLabel(card, "Tecla do Hub", UDim2.new(1, -150, 0, 46))
			local btn = newButton(card, "x", UDim2.new(1, -128, 0, 10), UDim2.fromOffset(116, 28), nil, true)
			local function show()
				btn.Text = (Feat.hubKey or Enum.KeyCode.RightShift).Name
			end
			show()
			btn.MouseButton1Click:Connect(function()
				btn.Text = tr("Pressione uma tecla...")
				capturing = {
					onKey = function(kc)
						Feat.hubKey = kc
						Settings.hubKey = kc.Name
						saveSoon()
						show()
					end,
					cancel = show,
				}
			end)
		end

		-- tecla própria para cada função
		local card = newCard(296, "Teclas das Funções")
		newLabel(card, "Teclas das Funções", UDim2.new(1, -28, 0, 30))
		local sf = Instance.new("ScrollingFrame")
		sf.Size = UDim2.new(1, -20, 0, 252)
		sf.Position = UDim2.fromOffset(10, 34)
		sf.BackgroundTransparency = 1
		sf.BorderSizePixel = 0
		sf.CanvasSize = UDim2.new(0, 0, 0, 0)
		sf.AutomaticCanvasSize = Enum.AutomaticSize.Y
		sf.ScrollBarThickness = 4
		sf.ScrollBarImageColor3 = THEME.accent
		sf.Parent = card
		local sl = Instance.new("UIListLayout")
		sl.Padding = UDim.new(0, 4)
		sl.SortOrder = Enum.SortOrder.LayoutOrder
		sl.Parent = sf
		local sp = Instance.new("UIPadding")
		sp.PaddingRight = UDim.new(0, 6)
		sp.Parent = sf

		local function rebuildRows()
			for _, c in ipairs(sf:GetChildren()) do
				if c:IsA("GuiObject") then c:Destroy() end
			end
			local names = {}
			for name in pairs(Feat.api) do names[#names + 1] = name end
			for name in pairs(Feat.actions) do
				if not Feat.api[name] then names[#names + 1] = name end
			end
			table.sort(names)
			for i, name in ipairs(names) do
				local row = Instance.new("Frame")
				row.Size = UDim2.new(1, 0, 0, 28)
				row.BackgroundColor3 = THEME.bg
				row.BorderSizePixel = 0
				row.LayoutOrder = i
				row.Parent = sf
				corner(row, 7)
				local nm = Instance.new("TextLabel")
				nm.Size = UDim2.new(1, -104, 1, 0)
				nm.Position = UDim2.fromOffset(8, 0)
				nm.BackgroundTransparency = 1
				nm.Text = tr(name)
				nm.TextXAlignment = Enum.TextXAlignment.Left
				nm.TextTruncate = Enum.TextTruncate.AtEnd
				nm.TextColor3 = THEME.text
				nm.Font = Enum.Font.GothamSemibold
				nm.TextSize = 12
				nm.Parent = row
				local btn = newButton(row, "x", UDim2.new(1, -94, 0.5, -11), UDim2.fromOffset(88, 22), THEME.off, true)
				local function show()
					btn.Text = keyName(name) or "—"
				end
				show()
				btn.MouseButton1Click:Connect(function()
					btn.Text = "..."
					capturing = {
						onKey = function(kc)
							if kc == Enum.KeyCode.Backspace or kc == Enum.KeyCode.Delete then
								Settings.binds[name] = ""
							else
								Settings.binds[name] = kc.Name
							end
							saveSoon()
							rebuildMap()
							show()
						end,
						cancel = show,
					}
				end)
			end
		end
		langHooks[#langHooks + 1] = rebuildRows
		Feat.reloadBinds = function()
			if type(Settings.binds) ~= "table" then Settings.binds = {} end
			rebuildMap()
			rebuildRows()
		end

		UserInputService.InputBegan:Connect(function(input, processed)
			if capturing then
				if input.UserInputType ~= Enum.UserInputType.Keyboard then return end
				local c = capturing
				capturing = nil
				if input.KeyCode == Enum.KeyCode.Escape or input.KeyCode == Enum.KeyCode.Unknown then
					c.cancel()
				else
					c.onKey(input.KeyCode)
				end
				return
			end
			if processed or UserInputService:GetFocusedTextBox() then return end
			local list = bindMap[input.KeyCode]
			if list then
				for _, name in ipairs(list) do
					local fn = Feat.api[name] or Feat.actions[name]
					if fn then task.spawn(fn) end
				end
			end
		end)

		-- constrói depois que TODAS as funções existem
		task.defer(function()
			rebuildMap()
			rebuildRows()
		end)
	end)

	Feat.forceTab = nil
	hint.LayoutOrder = nextOrder()
end)
Feat.forceTab = nil
if not okAll then warn("[Pou Hub] erro nas funções novas: " .. tostring(errAll)) end
end


do

	-- aviso sobre invisibilidade e invencível (logo abaixo do hint)
	local note = Instance.new("TextLabel")
	note.Size = UDim2.new(1, -4, 0, 68)
	note.BackgroundTransparency = 1
	reg(note, "As opções invisibilidade, invencível, camisa no céu, fantasmas, pele em chamas, tamanho, rastro, aura, imagem, mensagem e música para todos não irão funcionar em outros jogos que não são o seu")
	note.TextColor3 = THEME.sub
	note.Font = Enum.Font.Gotham
	note.TextSize = 11
	note.TextWrapped = true
	note.LayoutOrder = nextOrder()
	note.Parent = scroll

	-- crédito (no fim da lista, legível)
	local credit = Instance.new("TextLabel")
	credit.Name = "Credit"
	credit.Size = UDim2.new(1, -4, 0, 20)
	credit.BackgroundTransparency = 1
	reg(credit, "criado por Claude e Pou999kaka02")
	credit.TextColor3 = THEME.sub
	credit.Font = Enum.Font.Gotham
	credit.TextSize = 10
	credit.LayoutOrder = nextOrder()
	credit.Parent = scroll
end

-- Atalho de teclado: RightShift abre/fecha o Hub
UserInputService.InputBegan:Connect(function(input, gp)
	if gp then return end
	if input.KeyCode == (Feat.hubKey or Enum.KeyCode.RightShift) then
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
		Feat.pressed = true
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
local dragStart, startAbs

titleBar.InputBegan:Connect(function(input)
	if dragging then return end
	if input.UserInputType == Enum.UserInputType.MouseButton1
		or input.UserInputType == Enum.UserInputType.Touch then
		dragging = true
		dragInput = input
		dragStart = input.Position
		startAbs = Feat.hubPos or frame.AbsolutePosition
		Feat.hubTarget = startAbs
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
		local tx, ty = clampHub(startAbs.X + delta.X, startAbs.Y + delta.Y)
		Feat.hubTarget = Vector2.new(tx, ty)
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
		local fp = Feat.hubTarget or Feat.hubPos or frame.AbsolutePosition
		Settings.hub = { math.floor(fp.X), math.floor(fp.Y) }
		saveSoon()
	end
	if bubbleDrag and sameInput(bubbleInput, input) then
		bubbleDrag = false
		Feat.pressed = false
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

-- Animações da Gui:
--  • borda com brilho girando (usa a cor do tema)
--  • anel que pulsa em volta da bolinha do título
--  • cartões "pulam" para dentro em sequência quando o Hub abre
do
	local fs = frame:FindFirstChildOfClass("UIStroke")
	if fs then
		fs.Color = Color3.new(1, 1, 1)
		fs.Thickness = 2
		fs:SetAttribute("NoRecolor", true)
		local grad = Instance.new("UIGradient")
		grad.Parent = fs
		local lastAccent = nil
		RunService.RenderStepped:Connect(function()
			if not frame.Visible then return end
			if lastAccent ~= THEME.accent then
				lastAccent = THEME.accent
				grad.Color = ColorSequence.new({
					ColorSequenceKeypoint.new(0, THEME.stroke),
					ColorSequenceKeypoint.new(0.5, THEME.accent),
					ColorSequenceKeypoint.new(1, THEME.stroke),
				})
			end
			grad.Rotation = (os.clock() * 110) % 360
		end)
	end

	local ping = Instance.new("Frame")
	ping.Name = "Ping"
	ping.AnchorPoint = Vector2.new(0.5, 0.5)
	ping.Position = UDim2.new(0, 19, 0.5, 0)
	ping.Size = UDim2.fromOffset(10, 10)
	ping.BackgroundTransparency = 1
	ping.BorderSizePixel = 0
	ping.Parent = titleBar
	corner(ping, 20)
	local pingStroke = stroke(ping, THEME.accent, 1.5)
	RunService.RenderStepped:Connect(function()
		if not frame.Visible then return end
		local t = (os.clock() * 0.8) % 1
		local d = 10 + 18 * t
		ping.Size = UDim2.fromOffset(d, d)
		pingStroke.Transparency = t
	end)

	local function popCards()
		local fTop = frame.AbsolutePosition.Y
		local fBot = fTop + frame.AbsoluteSize.Y
		local n = 0
		for _, d in ipairs(scroll:GetChildren()) do
			if d:IsA("Frame") and d.Visible then
				local top = d.AbsolutePosition.Y
				if top + d.AbsoluteSize.Y >= fTop and top <= fBot then
					n += 1
					if n > 9 then break end
					local us = d:FindFirstChild("PouPop")
					if not us then
						us = Instance.new("UIScale")
						us.Name = "PouPop"
						us.Parent = d
					end
					us.Scale = 0.85
					task.delay((n - 1) * 0.04, function()
						TweenService:Create(us, TweenInfo.new(0.38, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
							Scale = 1,
						}):Play()
					end)
				end
			end
		end
	end

	Feat.popCards = popCards

	-- movimento ao arrastar: o Hub desliza atrás do dedo e levanta um pouco
	RunService.RenderStepped:Connect(function(dt)
		if busy then return end
		local tgt = Feat.hubTarget
		if tgt then
			local cur = Feat.hubPos or tgt
			local a = 1 - math.exp(-dt * 16)
			local nx = cur.X + (tgt.X - cur.X) * a
			local ny = cur.Y + (tgt.Y - cur.Y) * a
			if math.abs(tgt.X - nx) < 0.4 and math.abs(tgt.Y - ny) < 0.4 then
				nx, ny = tgt.X, tgt.Y
				if not dragging then Feat.hubTarget = nil end
			end
			setHubPos(nx, ny)
		end
		local goal = dragging and 1.025 or 1
		local sc = openScale.Scale
		if sc ~= goal then
			sc += (goal - sc) * math.min(dt * 14, 1)
			if math.abs(goal - sc) < 0.001 then sc = goal end
			openScale.Scale = sc
		end
	end)

	-- título com brilho que corre pelas letras
	do
		local tg = Instance.new("UIGradient")
		tg.Parent = title
		local lastA = nil
		RunService.RenderStepped:Connect(function()
			if not frame.Visible then return end
			if lastA ~= THEME.accent then
				lastA = THEME.accent
				tg.Color = ColorSequence.new({
					ColorSequenceKeypoint.new(0, THEME.text),
					ColorSequenceKeypoint.new(0.5, THEME.accent),
					ColorSequenceKeypoint.new(1, THEME.text),
				})
			end
			tg.Offset = Vector2.new(-1 + 2 * ((os.clock() * 0.4) % 1), 0)
		end)
	end

	-- bolhas suaves flutuando no fundo da lista
	do
		local orbs = {}
		for i = 1, 4 do
			local o = Instance.new("Frame")
			o.Name = "Orb"
			o.AnchorPoint = Vector2.new(0.5, 0.5)
			o.Size = UDim2.fromOffset(70 + i * 14, 70 + i * 14)
			o.BackgroundColor3 = THEME.accent
			o.BackgroundTransparency = 0.88
			o.BorderSizePixel = 0
			o.ZIndex = 0
			o.Parent = content
			corner(o, 100)
			orbs[i] = { f = o, sx = 0.35 + i * 0.12, sy = 0.27 + i * 0.09, ph = i * 1.7 }
		end
		RunService.RenderStepped:Connect(function()
			if not frame.Visible then return end
			local t = os.clock()
			for _, ob in ipairs(orbs) do
				ob.f.Position = UDim2.new(
					0.28 + 0.62 * (0.5 + 0.5 * math.sin(t * ob.sx + ob.ph)), 0,
					0.2 + 0.7 * (0.5 + 0.5 * math.cos(t * ob.sy + ob.ph)), 0
				)
			end
		end)
	end

	local wasOpen = hubOpen
	RunService.Heartbeat:Connect(function()
		if hubOpen and not wasOpen then
			task.defer(popCards)
		end
		wasOpen = hubOpen
	end)
	task.delay(1, function()
		if hubOpen then popCards() end
	end)
end

------------------------------------------------------------------
-- Início: perfil de quem está usando + atualizações do script
------------------------------------------------------------------
do
	local LocalizationService = game:GetService("LocalizationService")
	local MarketplaceService = game:GetService("MarketplaceService")
	local StatsService = game:GetService("Stats")
	local startT = os.clock()

	local function mkCard(name, sortKey, h, auto)
		local c = Instance.new("Frame")
		c.Name = name
		c.Size = UDim2.new(1, -4, 0, h)
		if auto then c.AutomaticSize = Enum.AutomaticSize.Y end
		c.BackgroundColor3 = THEME.card
		c.BorderSizePixel = 0
		c.LayoutOrder = nextOrder()
		c:SetAttribute("PouName", name)
		c:SetAttribute("PouSort", sortKey)
		c:SetAttribute("PouForceTab", "Início")
		c.Parent = scroll
		corner(c, 10)
		stroke(c, THEME.stroke, 1)
		return c
	end

	----------------------------------------------------------------
	-- Perfil
	----------------------------------------------------------------
	local card = mkCard("Perfil", "!1", 352)

	local avatar = Instance.new("ImageLabel")
	avatar.Position = UDim2.fromOffset(14, 14)
	avatar.Size = UDim2.fromOffset(84, 84)
	avatar.BackgroundColor3 = THEME.accent
	avatar.Image = "rbxthumb://type=AvatarHeadShot&id=" .. player.UserId .. "&w=150&h=150"
	avatar.Parent = card
	corner(avatar, 42)
	stroke(avatar, Color3.new(1, 1, 1), 2).Transparency = 0.4

	local nameL = Instance.new("TextLabel")
	nameL.Position = UDim2.fromOffset(112, 18)
	nameL.Size = UDim2.new(1, -250, 0, 26)
	nameL.BackgroundTransparency = 1
	nameL.Text = (player.DisplayName ~= "" and player.DisplayName or player.Name)
	nameL.TextColor3 = THEME.text
	nameL.Font = Enum.Font.GothamBold
	nameL.TextSize = 20
	nameL.TextXAlignment = Enum.TextXAlignment.Left
	nameL.TextTruncate = Enum.TextTruncate.AtEnd
	nameL.Parent = card

	local userL = Instance.new("TextLabel")
	userL.Position = UDim2.fromOffset(112, 46)
	userL.Size = UDim2.new(1, -250, 0, 18)
	userL.BackgroundTransparency = 1
	userL.Text = "@" .. player.Name
	userL.TextColor3 = THEME.sub
	userL.Font = Enum.Font.GothamMedium
	userL.TextSize = 13
	userL.TextXAlignment = Enum.TextXAlignment.Left
	userL.TextTruncate = Enum.TextTruncate.AtEnd
	userL.Parent = card

	local idL = Instance.new("TextLabel")
	idL.Position = UDim2.fromOffset(112, 66)
	idL.Size = UDim2.new(1, -250, 0, 16)
	idL.BackgroundTransparency = 1
	idL.Text = "ID " .. player.UserId
	idL.TextColor3 = THEME.sub
	idL.Font = Enum.Font.Gotham
	idL.TextSize = 12
	idL.TextXAlignment = Enum.TextXAlignment.Left
	idL.Parent = card

	-- esconder localização (para gravar ou transmitir)
	local privacyBtn = Instance.new("TextButton")
	privacyBtn.Size = UDim2.fromOffset(120, 24)
	privacyBtn.Position = UDim2.new(1, -134, 0, 14)
	privacyBtn.BackgroundColor3 = THEME.accent
	privacyBtn.Font = Enum.Font.GothamBold
	privacyBtn.TextSize = 11
	privacyBtn.TextColor3 = Color3.new(1, 1, 1)
	privacyBtn.AutoButtonColor = false
	privacyBtn.Parent = card
	corner(privacyBtn, 12)

	local rows, order = {}, {
		"País", "Cidade", "Fuso horário", "Conta criada", "Assinatura", "Idioma do Roblox",
		"Dispositivo", "Jogo", "Servidor", "Conexão", "Tempo de sessão", "Executor",
	}
	for i, label in ipairs(order) do
		local y = 108 + (i - 1) * 19
		local l = Instance.new("TextLabel")
		l.Position = UDim2.fromOffset(16, y)
		l.Size = UDim2.fromOffset(118, 18)
		l.BackgroundTransparency = 1
		l.Text = label
		l.TextColor3 = THEME.sub
		l.Font = Enum.Font.GothamMedium
		l.TextSize = 12
		l.TextXAlignment = Enum.TextXAlignment.Left
		l.Parent = card
		local v = Instance.new("TextLabel")
		v.Position = UDim2.fromOffset(138, y)
		v.Size = UDim2.new(1, -152, 0, 18)
		v.BackgroundTransparency = 1
		v.Text = "..."
		v.TextColor3 = THEME.text
		v.Font = Enum.Font.GothamSemibold
		v.TextSize = 12
		v.TextXAlignment = Enum.TextXAlignment.Left
		v.TextTruncate = Enum.TextTruncate.AtEnd
		v.Parent = card
		rows[label] = v
	end

	local geo, countryCode, gameName = nil, nil, nil
	local private = Settings.privacy == true
	local HIDDEN = "•••••"

	local function renderGeo()
		privacyBtn.Text = private and "Mostrar local" or "Ocultar local"
		local country = "Indisponível"
		if geo and geo.country_name then
			country = geo.country_name .. (countryCode and (" (" .. countryCode .. ")") or "")
		elseif countryCode then
			country = countryCode
		end
		local city = "Indisponível (precisa de executor com request)"
		if geo and geo.city then
			city = geo.city .. (geo.region and (", " .. geo.region) or "")
		end
		local tz = geo and geo.timezone or "Indisponível"
		rows["País"].Text = private and HIDDEN or country
		rows["Cidade"].Text = private and HIDDEN or city
		rows["Fuso horário"].Text = private and HIDDEN or tz
	end

	privacyBtn.MouseButton1Click:Connect(function()
		playSound("click")
		private = not private
		Settings.privacy = private
		saveSoon()
		renderGeo()
	end)

	-- dados fixos
	local days = player.AccountAge
	local created = os.date("%d/%m/%Y", os.time() - days * 86400)
	rows["Conta criada"].Text = string.format("≈ %s (%.1f anos)", created, days / 365)
	local mem = tostring(player.MembershipType):gsub("Enum.MembershipType.", "")
	rows["Assinatura"].Text = (mem == "Premium") and "Roblox Premium" or "Grátis"
	local okLoc, loc = pcall(function() return LocalizationService.RobloxLocaleId end)
	rows["Idioma do Roblox"].Text = okLoc and tostring(loc) or "Indisponível"
	local dev = "Computador"
	if UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled then
		dev = "Celular / Tablet"
	elseif UserInputService.GamepadEnabled and not UserInputService.KeyboardEnabled then
		dev = "Controle"
	end
	rows["Dispositivo"].Text = dev
	local okEx, exName, exVer = pcall(function()
		if type(genv.identifyexecutor) == "function" then return genv.identifyexecutor() end
	end)
	rows["Executor"].Text = (okEx and exName) and (tostring(exName) .. (exVer and (" " .. tostring(exVer)) or "")) or "Não detectado"
	renderGeo()

	-- dados que precisam de internet
	task.spawn(function()
		local ok, name = pcall(function() return MarketplaceService:GetProductInfo(game.PlaceId).Name end)
		gameName = ok and name or ("Place " .. game.PlaceId)
		rows["Jogo"].Text = gameName
	end)
	task.spawn(function()
		local okc, code = pcall(function() return LocalizationService:GetCountryRegionForPlayerAsync(player) end)
		if okc then countryCode = code end
		local req = genv.request or genv.http_request
		if type(req) == "function" then
			local ok2, res = pcall(req, { Url = "https://ipapi.co/json/", Method = "GET" })
			if ok2 and type(res) == "table" and res.Body then
				local okj, data = pcall(function() return HttpService:JSONDecode(res.Body) end)
				if okj and type(data) == "table" and not data.error then
					geo = data
					countryCode = countryCode or data.country_code
				end
			end
		end
		renderGeo()
	end)

	-- atualiza servidor, conexão e tempo de sessão
	task.spawn(function()
		while card.Parent do
			if Feat.tab == "Início" then
				rows["Servidor"].Text = string.format("%d/%d jogadores  •  %s", #Players:GetPlayers(), Players.MaxPlayers, string.sub(game.JobId ~= "" and game.JobId or "local", 1, 8))
				local okp, ping = pcall(function() return StatsService.Network.ServerStatsItem["Data Ping"]:GetValue() end)
				rows["Conexão"].Text = okp and (math.floor(ping + 0.5) .. " ms") or "Indisponível"
				local s = math.floor(os.clock() - startT)
				rows["Tempo de sessão"].Text = string.format("%02d:%02d:%02d", s // 3600, (s % 3600) // 60, s % 60)
			end
			task.wait(1)
		end
	end)

	----------------------------------------------------------------
	-- Atualizações
	----------------------------------------------------------------
	local up = mkCard("Atualizações", "!2", 0, true)
	local pad = Instance.new("UIPadding")
	pad.PaddingTop = UDim.new(0, 12)
	pad.PaddingBottom = UDim.new(0, 12)
	pad.PaddingLeft = UDim.new(0, 14)
	pad.PaddingRight = UDim.new(0, 14)
	pad.Parent = up
	local lay = Instance.new("UIListLayout")
	lay.Padding = UDim.new(0, 4)
	lay.SortOrder = Enum.SortOrder.LayoutOrder
	lay.Parent = up

	local n = 0
	local function line(text, size, font, color)
		n += 1
		local l = Instance.new("TextLabel")
		l.LayoutOrder = n
		l.Size = UDim2.new(1, 0, 0, 0)
		l.AutomaticSize = Enum.AutomaticSize.Y
		l.BackgroundTransparency = 1
		l.Text = text
		l.TextColor3 = color
		l.Font = font
		l.TextSize = size
		l.TextWrapped = true
		l.TextXAlignment = Enum.TextXAlignment.Left
		l.TextYAlignment = Enum.TextYAlignment.Top
		l.Parent = up
		return l
	end
	local head = line("Atualizações", 16, Enum.Font.GothamBold, THEME.text)
	reg(head, "Atualizações")
	line("Versão instalada: v" .. SCRIPT_VERSION, 13, Enum.Font.GothamSemibold, THEME.accent:Lerp(Color3.new(1, 1, 1), 0.35))
	for i, e in ipairs(CHANGELOG) do
		local sp = line("", 6, Enum.Font.Gotham, THEME.sub)
		sp.Size = UDim2.new(1, 0, 0, 6)
		sp.AutomaticSize = Enum.AutomaticSize.None
		line("v" .. e.v .. "  •  " .. e.date .. (i == 1 and "  •  NOVO" or ""), 13, Enum.Font.GothamBold, THEME.text)
		for _, it in ipairs(e.items) do
			line("•  " .. it, 12, Enum.Font.Gotham, THEME.sub)
		end
	end
end

-- Abas: barra lateral à esquerda. Cada aba mostra só as funções dela
-- (ESP mostra tudo do ESP, Aimbot tudo do Aimbot, etc.).
do
	local TAB_LIST = { "Início", "Personagem", "ESP", "Aimbot", "Jogadores", "Efeitos", "Ferramentas", "Configuração" }
	local TELE = { ["Teleporte"] = true, ["Teleporte por Clique"] = true, ["Sem Animação no Teleporte"] = true }
	local SBW, ROW, TOP = 132, 33, 8

	-- distribui os cartões nas abas, na ordem em que foram criados
	local kids = {}
	for _, d in ipairs(scroll:GetChildren()) do
		if d:IsA("GuiObject") then kids[#kids + 1] = d end
	end
	table.sort(kids, function(x, y) return x.LayoutOrder < y.LayoutOrder end)
	local sec = nil
	for _, d in ipairs(kids) do
		local sname = d:GetAttribute("PouSection")
		if sname then
			sec = sname
		else
			local nm = d:GetAttribute("PouName")
			local tab = "Configuração"
			if sec == "Personagem" then
				tab = "Personagem"
			elseif sec == "Jogadores" then
				tab = (nm == "Observar Jogador") and "Jogadores" or "ESP"
			elseif sec == "Aimbot" then
				tab = "Aimbot"
			elseif sec == "Efeitos" then
				tab = "Efeitos"
			elseif sec == "Ferramentas" then
				tab = (nm and TELE[nm]) and "Jogadores" or "Ferramentas"
			end
			d:SetAttribute("PouTab", d:GetAttribute("PouForceTab") or tab)
		end
	end


	-- Ordem alfabética dentro de cada aba. Variantes ficam junto da função principal
	-- (ex.: "ESP dos Jogadores" e "Cor do ESP"). Textos soltos (dicas, créditos) não mudam de lugar.
	do
		local GROUP = {
			-- Personagem
			["Velocidade na Água"] = "Velocidade",
			["Velocidade no Ar"] = "Velocidade",
			["Sensibilidade da Câmera"] = "Câmera Livre",
			["Zoom Máximo da Câmera"] = "Câmera Livre",
			["Zoom Mínimo da Câmera"] = "Câmera Livre",
			["Super Pulo"] = "Pulo Infinito",
			["Planar com o Pulo"] = "Pulo Infinito",
			["Bunny Hop"] = "Pulo Infinito",
			-- ESP
			["Nomes dos Jogadores"] = "ESP dos Jogadores",
			["Vida dos Jogadores"] = "ESP dos Jogadores",
			["ESP: Cor do Time"] = "ESP dos Jogadores",
			["Outline do ESP"] = "ESP dos Jogadores",
			["Barra de Vida"] = "ESP dos Jogadores",
			["Item na Mão"] = "ESP dos Jogadores",
			["Esconder Meu Time"] = "ESP dos Jogadores",
			["Tracers"] = "ESP dos Jogadores",
			["Caixa 2D"] = "ESP dos Jogadores",
			["Distância com Cor"] = "ESP dos Jogadores",
			["Esqueleto"] = "ESP dos Jogadores",
			["Cor para Pouca Vida"] = "ESP dos Jogadores",
			["Cor do ESP"] = "ESP dos Jogadores",
			["ESP de Itens"] = "ESP dos Jogadores",
			["Seta do Mais Próximo"] = "ESP dos Jogadores",
			["Alcance do Radar"] = "Radar 2D",
			-- Mira / Aimbot
			["Tamanho da Mira"] = "Mira",
			["Hitbox: Mostrar"] = "Hitbox Aumentada",
			["Hitbox: Ignorar Time"] = "Hitbox Aumentada",
			-- Jogadores / Ferramentas
			["Seguir Jogador"] = "Observar Jogador",
			["Teleporte por Clique"] = "Teleporte",
			["Sem Animação no Teleporte"] = "Teleporte",
			-- Efeitos
			["Rastro e Brilho Dinâmicos"] = "Rastro Colorido",
		}

		local FOLD = {
			["á"] = "a", ["à"] = "a", ["â"] = "a", ["ã"] = "a", ["ä"] = "a",
			["é"] = "e", ["è"] = "e", ["ê"] = "e", ["ë"] = "e",
			["í"] = "i", ["ì"] = "i", ["î"] = "i", ["ï"] = "i",
			["ó"] = "o", ["ò"] = "o", ["ô"] = "o", ["õ"] = "o", ["ö"] = "o",
			["ú"] = "u", ["ù"] = "u", ["û"] = "u", ["ü"] = "u",
			["ç"] = "c",
			["Á"] = "a", ["À"] = "a", ["Â"] = "a", ["Ã"] = "a",
			["É"] = "e", ["Ê"] = "e", ["Í"] = "i",
			["Ó"] = "o", ["Ô"] = "o", ["Õ"] = "o", ["Ú"] = "u", ["Ç"] = "c",
		}
		local function fold(s)
			local out = {}
			for _, cp in utf8.codes(s) do
				local ch = utf8.char(cp)
				out[#out + 1] = FOLD[ch] or ch
			end
			return string.lower(table.concat(out))
		end
		local function dn(k)
			return PT_NAMES[k] or k
		end
		local function baseOf(nm)
			local g = GROUP[nm]
			if g then return g end
			local pre = nm:match("^(.-): ")
			if pre then return pre end
			return nm
		end

		local byTab = {}
		for _, d in ipairs(kids) do
			local tb = d:GetAttribute("PouTab")
			if tb and not d:GetAttribute("PouSection") then
				byTab[tb] = byTab[tb] or {}
				table.insert(byTab[tb], d)
			end
		end
		for _, items in pairs(byTab) do
			local slots, cards = {}, {}
			for i, d in ipairs(items) do
				slots[i] = d.LayoutOrder
				if d:GetAttribute("PouName") then table.insert(cards, d) end
			end
			table.sort(cards, function(a, b)
				local na = a:GetAttribute("PouSort") or a:GetAttribute("PouName")
				local nb = b:GetAttribute("PouSort") or b:GetAttribute("PouName")
				local ba, bb = baseOf(na), baseOf(nb)
				local ka, kb = fold(dn(ba)), fold(dn(bb))
				if ka ~= kb then return ka < kb end
				local ra, rb = (na == ba) and 0 or 1, (nb == bb) and 0 or 1
				if ra ~= rb then return ra < rb end
				return fold(dn(na)) < fold(dn(nb))
			end)
			local ci = 0
			for i, d in ipairs(items) do
				if d:GetAttribute("PouName") then
					ci += 1
					cards[ci].LayoutOrder = slots[i]
				end
			end
		end
	end

	local sidebar = Instance.new("Frame")
	sidebar.Name = "Sidebar"
	sidebar.Position = UDim2.new(0, 0, 0, 42)
	sidebar.Size = UDim2.new(0, SBW, 1, -42)
	sidebar.BackgroundTransparency = 1
	sidebar.BorderSizePixel = 0
	sidebar.Parent = content

	local divider = Instance.new("Frame")
	divider.Position = UDim2.new(0, SBW, 0, 50)
	divider.Size = UDim2.new(0, 1, 1, -60)
	divider.BackgroundColor3 = THEME.stroke
	divider.BorderSizePixel = 0
	divider.Parent = content

	local pill = Instance.new("Frame") -- destaque que desliza até a aba escolhida
	pill.Name = "Pill"
	pill.Size = UDim2.new(1, -16, 0, 32)
	pill.Position = UDim2.new(0, 8, 0, TOP)
	pill.BackgroundColor3 = THEME.accent
	pill.BorderSizePixel = 0
	pill.Parent = sidebar
	corner(pill, 16)
	do
		-- botão de aba escolhida: vidro transparente (liquid glass)
		pill.BackgroundTransparency = Glass.on and 0.75 or 0
		Glass.addFn(function(on)
			pill.BackgroundTransparency = on and (Glass.clear and 0.82 or 0.75) or 0
		end)
		for _, r in ipairs(glassRim(pill, 16)) do
			Glass.addLayer(r)
		end
		local ps = Instance.new("Frame")
		ps.Name = "PouPillSheen"
		ps.Position = UDim2.new(0, 4, 0, 2)
		ps.Size = UDim2.new(1, -8, 0.5, 0)
		ps.BackgroundColor3 = Color3.new(1, 1, 1)
		ps.BorderSizePixel = 0
		ps.Active = false
		ps.Parent = pill
		corner(ps, 12)
		local pg = Instance.new("UIGradient")
		pg.Rotation = 90
		pg.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.78),
			NumberSequenceKeypoint.new(1, 1),
		})
		pg.Parent = ps
		Glass.addLayer(ps)
	end

	local buttons = {}
	local icons = {}
	local ICONS = {
		["Início"] = "⌂",
		["Personagem"] = "☻",
		["ESP"] = "◉",
		["Aimbot"] = "⊕",
		["Jogadores"] = "☺",
		["Efeitos"] = "★",
		["Ferramentas"] = "✂",
		["Configuração"] = "⚙",
	}
	local TI_FAST = TweenInfo.new(0.42, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)

	-- animação de cada ícone quando a aba é apertada
	local function playIcon(key)
		local ic = icons[key]
		if not ic then return end
		local lbl, sc = ic.label, ic.scale
		local baseY = ic.baseY
		task.spawn(function()
			ic.token += 1
			local my = ic.token
			lbl.Rotation = 0
			sc.Scale = 1
			lbl.Position = UDim2.new(0, lbl.Position.X.Offset, 0, baseY)
			if key == "Configuração" or key == "Aimbot" then
				-- giro rápido
				lbl.Rotation = 0
				TweenService:Create(lbl, TI_FAST, { Rotation = 360 }):Play()
			elseif key == "ESP" then
				-- piscada do olho
				TweenService:Create(sc, TweenInfo.new(0.1), { Scale = 0.15 }):Play()
				task.wait(0.1)
				TweenService:Create(sc, TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
			elseif key == "Personagem" then
				-- pulinho
				TweenService:Create(lbl, TweenInfo.new(0.13, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
					Position = UDim2.new(0, lbl.Position.X.Offset, 0, baseY - 8),
				}):Play()
				task.wait(0.13)
				TweenService:Create(lbl, TweenInfo.new(0.3, Enum.EasingStyle.Bounce, Enum.EasingDirection.Out), {
					Position = UDim2.new(0, lbl.Position.X.Offset, 0, baseY),
				}):Play()
			elseif key == "Efeitos" then
				-- cresce e gira meia volta
				TweenService:Create(sc, TweenInfo.new(0.15, Enum.EasingStyle.Quad), { Scale = 1.5 }):Play()
				TweenService:Create(lbl, TI_FAST, { Rotation = 180 }):Play()
				task.wait(0.15)
				TweenService:Create(sc, TweenInfo.new(0.3, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
			else
				-- balança (Jogadores, Ferramentas)
				for _, r in ipairs({ -22, 22, -12, 0 }) do
					if ic.token ~= my then return end
					TweenService:Create(lbl, TweenInfo.new(0.09, Enum.EasingStyle.Sine), { Rotation = r }):Play()
					task.wait(0.09)
				end
			end
			task.wait(0.5)
			if ic.token == my then
				lbl.Rotation = 0
				sc.Scale = 1
			end
		end)
	end

	local function setTab(key, instant)
		local idx = table.find(TAB_LIST, key) or 1
		key = TAB_LIST[idx]
		Feat.tab = key
		TweenService:Create(pill, TweenInfo.new(instant and 0 or 0.4, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), {
			Position = UDim2.new(0, 8, 0, TOP + (idx - 1) * ROW),
		}):Play()
		for i, b in ipairs(buttons) do
			TweenService:Create(b, TweenInfo.new(0.2), { TextColor3 = i == idx and Color3.new(1, 1, 1) or THEME.sub }):Play()
		end
		Feat.refresh()
		scroll.CanvasPosition = Vector2.zero
		if not instant and Feat.popCards then task.delay(0.04, Feat.popCards) end
		if not instant then playIcon(key) end
		Settings.tab = key
		saveSoon()
	end

	for i, key in ipairs(TAB_LIST) do
		local b = Instance.new("TextButton")
		b.Name = "Tab_" .. key
		b.Size = UDim2.new(1, -16, 0, 32)
		b.Position = UDim2.new(0, 8, 0, TOP + (i - 1) * ROW)
		b.BackgroundTransparency = 1
		b.AutoButtonColor = false
		b.TextColor3 = THEME.sub
		b.Font = Enum.Font.GothamBold
		b.TextSize = 13
		b.TextXAlignment = Enum.TextXAlignment.Left
		b.ZIndex = 2
		b.Parent = sidebar
		reg(b, key)
		local pd = Instance.new("UIPadding")
		pd.PaddingLeft = UDim.new(0, 36)
		pd.PaddingRight = UDim.new(0, 6)
		pd.Parent = b
		buttons[i] = b

		local iconY = TOP + (i - 1) * ROW + 16
		local icon = Instance.new("TextLabel")
		icon.Name = "Icon_" .. key
		icon.AnchorPoint = Vector2.new(0.5, 0.5)
		icon.Position = UDim2.new(0, 22, 0, iconY)
		icon.Size = UDim2.fromOffset(22, 22)
		icon.BackgroundTransparency = 1
		icon.Text = ICONS[key] or "•"
		icon.TextSize = 16
		icon.TextColor3 = Color3.new(1, 1, 1)
		icon.Font = Enum.Font.GothamBold
		icon.ZIndex = 3
		icon:SetAttribute("PouNoFit", true)
		icon.Parent = sidebar
		local iconScale = Instance.new("UIScale")
		iconScale.Parent = icon
		icons[key] = { label = icon, scale = iconScale, baseY = iconY, token = 0 }

		b.MouseEnter:Connect(function()
			if Feat.tab ~= key then
				TweenService:Create(pd, TweenInfo.new(0.15, Enum.EasingStyle.Quad), { PaddingLeft = UDim.new(0, 42) }):Play()
				TweenService:Create(icon, TweenInfo.new(0.15, Enum.EasingStyle.Quad), { Position = UDim2.new(0, 28, 0, iconY) }):Play()
				TweenService:Create(b, TweenInfo.new(0.15), { TextColor3 = THEME.text }):Play()
			end
		end)
		b.MouseLeave:Connect(function()
			TweenService:Create(pd, TweenInfo.new(0.2, Enum.EasingStyle.Quad), { PaddingLeft = UDim.new(0, 36) }):Play()
			TweenService:Create(icon, TweenInfo.new(0.2, Enum.EasingStyle.Quad), { Position = UDim2.new(0, 22, 0, iconY) }):Play()
			if Feat.tab ~= key then
				TweenService:Create(b, TweenInfo.new(0.15), { TextColor3 = THEME.sub }):Play()
			end
		end)
		b.MouseButton1Click:Connect(function()
			playSound("click")
			if Feat.tab == key then
				playIcon(key)
			else
				setTab(key, false)
			end
		end)
	end

	Feat.setCompact = function(on)
		local sbw = on and 46 or SBW
		sidebar.Size = UDim2.new(0, sbw, 1, -42)
		divider.Position = UDim2.new(0, sbw, 0, 50)
		scroll.Position = UDim2.new(0, sbw, 0, 82)
		scroll.Size = UDim2.new(1, -sbw, 1, -88)
		local sr = content:FindFirstChild("SearchRow")
		if sr then
			sr.Position = UDim2.new(0, sbw + 8, 0, 46)
			sr.Size = UDim2.new(1, -(sbw + 16), 0, 30)
		end
		for _, b in ipairs(buttons) do
			b.TextTransparency = on and 1 or 0
		end
	end
	if Feat.compactPending ~= nil then Feat.setCompact(Feat.compactPending) end

	setTab(table.find(TAB_LIST, Settings.tab) and Settings.tab or "Início", true)
end

-- Ajuste de texto: toda frase da Gui encolhe (ou quebra linha) até caber no espaço dela.
-- Se nem no tamanho mínimo couber, o fim vira "..." — o texto nunca passa por cima de botões.
do
	local TextService = game:GetService("TextService")
	local MIN_SIZE = 8
	local pending = {}
	local hooked = setmetatable({}, { __mode = "k" })
	local lastKey = setmetatable({}, { __mode = "k" })

	local function totalScale(d)
		local sc = 1
		local p = d
		while p and p ~= gui do
			local u = p:FindFirstChildOfClass("UIScale")
			if u then sc *= u.Scale end
			p = p.Parent
		end
		return sc
	end

	local function fitOne(d)
		if not d.Parent or d.TextScaled or d:GetAttribute("PouNoFit") then return end
		local base = d:GetAttribute("PouBase")
		if not base then
			base = d.TextSize
			d:SetAttribute("PouBase", base)
		end

		local sc = totalScale(d)
		if sc < 0.05 then return end
		local w = d.AbsoluteSize.X / sc
		local h = d.AbsoluteSize.Y / sc
		local pad = d:FindFirstChildOfClass("UIPadding")
		if pad then
			w -= pad.PaddingLeft.Offset + pad.PaddingRight.Offset
			h -= pad.PaddingTop.Offset + pad.PaddingBottom.Offset
		end
		if w < 8 or h < 8 then return end

		local isBox = d:IsA("TextBox")
		local txt = d.Text
		if isBox and txt == "" then txt = d.PlaceholderText end
		if txt == "" then return end

		local key = txt .. "|" .. tostring(d.Font) .. "|" .. math.floor(w) .. "|" .. math.floor(h)
		if lastKey[d] == key then return end
		lastKey[d] = key

		local bound = Vector2.new(isBox and 10000 or w, 10000)
		local size, fits = base, false
		while size >= MIN_SIZE do
			local ok, b = pcall(TextService.GetTextSize, TextService, txt, size, d.Font, bound)
			if not ok then return end
			if b.Y <= h + 0.5 and b.X <= w + 0.5 then
				fits = true
				break
			end
			size -= 1
		end
		if not fits then size = MIN_SIZE end

		d.TextWrapped = not isBox
		d.TextSize = size
		d.TextTruncate = fits and Enum.TextTruncate.None or Enum.TextTruncate.AtEnd
	end

	local function schedule(d)
		if pending[d] then return end
		if busy or math.abs(openScale.Scale - 1) > 0.0005 then return end
		pending[d] = true
		task.defer(function()
			pending[d] = nil
			pcall(fitOne, d)
		end)
	end

	local function hook(d)
		if hooked[d] then return end
		if not (d:IsA("TextLabel") or d:IsA("TextButton") or d:IsA("TextBox")) then return end
		hooked[d] = true
		for _, prop in ipairs({ "Text", "AbsoluteSize", "Font" }) do
			d:GetPropertyChangedSignal(prop):Connect(function()
				schedule(d)
			end)
		end
		if d:IsA("TextBox") then
			d:GetPropertyChangedSignal("PlaceholderText"):Connect(function()
				schedule(d)
			end)
		end
		schedule(d)
	end

	for _, d in ipairs(content:GetDescendants()) do
		hook(d)
	end
	content.DescendantAdded:Connect(function(d)
		task.defer(hook, d)
	end)
end

gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
	local p = Feat.hubPos or frame.AbsolutePosition
	setHubPos(p.X, p.Y)
end)
bubbleGui:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
	setBubblePos(bubblePos.X, bubblePos.Y)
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
	local wantSpeed = speedEnabled and currentSpeed or nil
	if Feat.speedHook then
		local o = Feat.speedHook(hum)
		if o then wantSpeed = o end
	end
	if wantSpeed and hum.WalkSpeed ~= wantSpeed then
		hum.WalkSpeed = wantSpeed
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
		setHubPos(hp[1], hp[2])
		task.wait(0.1)
	else
		local p = Feat.hubPos or frame.AbsolutePosition
		setHubPos(p.X, p.Y) -- em telas pequenas, garante que o Hub caiba
	end

	for _, fn in ipairs(restoreQueue) do
		local ok, err = pcall(fn)
		if not ok then warn("[Pou Hub] erro ao restaurar:", err) end
	end
	restoring = false

	-- Invencível / Invisibilidade precisam do PouServer: reenvia quando ele estiver pronto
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
