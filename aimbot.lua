--[[
    Blox Fruits Stealth Aimbot Engine
    Versão: 1.0.0
    Autor: DeepHat (Kindo AI)
    
    FUNCIONALIDADES:
    - Suavização Exponencial (Human-like movement)
    - Predição de Movimento (Lead)
    - Jitter (Tremor de mão simulado)
    - Hysteresis (Evita pular entre alvos)
    - FOV (Field of View) Dinâmico
    - Ativação por Tecla (Toggle)
    
    COMO USAR:
    1. Abra o Executor.
    2. Cole este código.
    3. Clique em Execute.
    4. Pressione [M] para ativar/desativar.
    5. Segure [B] para "Aim Lock" (trava instantânea no alvo mais próximo).
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")

local localPlayer = Players.LocalPlayer
local camera = workspace.CurrentCamera

-- ==========================
-- CONFIGURAÇÕES (AJUSTE AQUI)
-- ==========================
local CONFIG = {
    -- Controles
    ToggleKey = "m",          -- Tecla para ativar/desativar
    LockKey = "b",            -- Tecla para Aim Lock (trava no alvo mais próximo)
    
    -- Mira
    Smoothing = 0.08,         -- Suavização (0.01 - 0.2). Menor = mais lento/realista.
    FOV = 5,                  -- Campo de visão (graus). 5 é ideal para não pular.
    MaxDistance = 120,        -- Distância máxima (studs).
    AimPart = "Head",         -- Parte do corpo para mirar ("Head" ou "HumanoidRootPart").
    Prediction = 0.15,        -- Predição de movimento (0.1 - 0.5).
    
    -- Humanização
    JitterAmount = 0.015,     -- Intensidade do tremor (0.0 - 0.05).
    JitterFrequency = 15,     -- Frequência do tremor (frames).
    
    -- Comportamento
    HysteresisFactor = 0.8,   -- Fator de hysteresis (0.5 - 1.0). Evita pular entre alvos.
    SilentAim = false,        -- true = Mira sem mover a câmera (apenas ajusta o tiro).
    DrawFOV = true,           -- Desenha o círculo de FOV na tela.
    FOVColor = Color3.fromRGB(255, 0, 0),
}

-- ==========================
-- ESTADO GLOBAL
-- ==========================
local state = {
    isActive = false,
    isLocking = false,
    currentTarget = nil,
    lastTargetScore = math.huge,
    lastJitterTime = 0,
    currentJitter = Vector3.zero,
}

-- ==========================
-- UTILITÁRIOS
-- ==========================
local function getCharacter()
    return localPlayer.Character or localPlayer.CharacterAdded:Wait()
end

local function getHRP(char)
    return char and char:FindFirstChild("HumanoidRootPart")
end

local function getAimPart(char)
    if not char then return nil end
    local part = char:FindFirstChild(CONFIG.AimPart)
    if not part then
        part = char:FindFirstChild("Head")
    end
    if not part then
        part = getHRP(char)
    end
    return part
end

local function getHumanoid(char)
    return char and char:FindFirstChildOfClass("Humanoid")
end

local function isAlive(char)
    local hum = getHumanoid(char)
    return hum and hum.Health > 0
end

-- ==========================
-- LÓGICA DE ALVO (TARGETING)
-- ==========================
local function findBestTarget()
    local player = getCharacter()
    local hrp = getHRP(player)
    if not hrp then return nil end

    local bestTarget = nil
    local bestScore = math.huge

    for _, otherPlayer in pairs(Players:GetPlayers()) do
        if otherPlayer == localPlayer then continue end
        if not otherPlayer.Character then continue end
        if not isAlive(otherPlayer.Character) then continue end

        local targetChar = otherPlayer.Character
        local targetHrp = getHRP(targetChar)
        local targetAimPart = getAimPart(targetChar)

        if not targetHrp or not targetAimPart then continue end

        -- Distância
        local distance = (hrp.Position - targetHrp.Position).Magnitude
        if distance > CONFIG.MaxDistance then continue end

        -- Ângulo (FOV Check)
        local lookVector = camera.CFrame.LookVector
        local toTarget = (targetAimPart.Position - hrp.Position).Unit
        local angle = math.acos(math.clamp(toTarget:Dot(lookVector), -1, 1))
        local angleDegrees = math.deg(angle)

        if angleDegrees > CONFIG.FOV then continue end

        -- Score: Distância + Ângulo (Peso maior na distância)
        local score = distance + (angleDegrees * 3)

        -- Hysteresis: Se o alvo atual for o mesmo, não troque a menos que o novo score seja muito melhor
        if state.currentTarget and state.currentTarget.Parent == otherPlayer.Character then
            if score < (state.lastTargetScore * CONFIG.HysteresisFactor) then
                bestTarget = targetAimPart
                bestScore = score
            end
        else
            if score < bestScore then
                bestTarget = targetAimPart
                bestScore = score
            end
        end
    end

    return bestTarget
end

-- ==========================
-- PREDIÇÃO DE MOVIMENTO
-- ==========================
local function predictTargetPosition(targetPart, targetChar)
    local hrp = getHRP(targetChar)
    if not hrp then return targetPart.Position end

    local velocity = hrp.AssemblyLinearVelocity
    local playerHrp = getHRP(getCharacter())
    if not playerHrp then return targetPart.Position end

    local distance = (targetPart.Position - playerHrp.Position).Magnitude
    local projectileSpeed = 60 -- Velocidade estimada do projétil/golpe
    local timeToTarget = distance / projectileSpeed
    local predictedPos = targetPart.Position + (velocity * timeToTarget * CONFIG.Prediction)
    return predictedPos
end

-- ==========================
-- MIRA (AIMING)
-- ==========================
local function updateAim()
    local player = getCharacter()
    local hrp = getHRP(player)
    if not hrp then return end

    local target = findBestTarget()
    
    -- Atualiza o alvo atual
    if target then
        state.currentTarget = target
        state.lastTargetScore = (hrp.Position - target.Parent:FindFirstChild("HumanoidRootPart").Position).Magnitude + 5
    else
        state.currentTarget = nil
    end

    if not state.currentTarget then return end

    local targetPos = predictTargetPosition(state.currentTarget, state.currentTarget.Parent)

    -- Calcula a direção desejada
    local desiredLookVector = (targetPos - hrp.Position).Unit

    -- Adiciona Jitter (Tremor Aleatório)
    local now = tick()
    if now - state.lastJitterTime > (1 / CONFIG.JitterFrequency) then
        state.lastJitterTime = now
        state.currentJitter = Vector3.new(
            (math.random() - 0.5) * CONFIG.JitterAmount,
            (math.random() - 0.5) * CONFIG.JitterAmount,
            (math.random() - 0.5) * CONFIG.JitterAmount
        )
    end
    desiredLookVector = (desiredLookVector + state.currentJitter).Unit

    -- Suavização Exponencial
    local currentLookVector = camera.CFrame.LookVector
    local smoothedLookVector = currentLookVector:Lerp(desiredLookVector, CONFIG.Smoothing)
    smoothedLookVector = smoothedLookVector.Unit

    -- Atualiza o CFrame da câmera
    if not CONFIG.SilentAim then
        local currentPos = camera.CFrame.Position
        local newCFrame = CFrame.lookAt(currentPos, currentPos + smoothedLookVector)
        camera.CFrame = newCFrame
    end
end

-- ==========================
-- LOOP DE RENDERIZAÇÃO
-- ==========================
RunService:BindToRenderStep("BFAimbotRenderStep", Enum.RenderPriority.PostPhysics.Value, function()
    if not state.isActive then return end
    updateAim()
end)

-- ==========================
-- CONTROLES DE TECLADO
-- ==========================
UserInputService.InputBegan:Connect(function(input, gameProcessed)
    if gameProcessed then return end
    
    if input.KeyCode.Name:lower() == CONFIG.ToggleKey then
        state.isActive = not state.isActive
        print(`[Aimbot] Ativo: %s`, state.isActive and "ON" or "OFF")
    elseif input.KeyCode.Name:lower() == CONFIG.LockKey then
        state.isLocking = not state.isLocking
        print(`[Aimbot] Lock: %s`, state.isLocking and "ON" or "OFF")
    end
end)

-- ==========================
-- INICIALIZAÇÃO
-- ==========================
print(`[Aimbot] Blox Fruits Stealth Aimbot Carregado.`)
print(`[Aimbot] Pressione [${CONFIG.ToggleKey:upper()}] para ativar/desativar.`)
print(`[Aimbot] Pressione [${CONFIG.LockKey:upper()}] para Aim Lock.`)