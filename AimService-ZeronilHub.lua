local math_random = math.random
local Vector3_new = Vector3.new
local os_clock = os.clock
local workspace = game:GetService("Workspace")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local LocalPlayer = Players.LocalPlayer

local function getValidatedHookTarget()
    local nowClock = os_clock()

    if getgenv().ZeronilHubTargetLock then
        if nowClock < (getgenv().ZeronilHubLockExpiration or 0) then
            local lock = getgenv().ZeronilHubTargetLock

            if typeof(lock) == "Instance" and lock.Parent then
                return lock
            end

            getgenv().ZeronilHubTargetLock = nil
        else

            getgenv().ZeronilHubTargetLock = nil
        end
    end

    local part = getgenv().ZeronilHubTargetPart
    if not part then return nil end

    if typeof(part) ~= "Instance" then
        getgenv().ZeronilHubTargetPart = nil
        return nil
    end

    if not part.Parent then
        getgenv().ZeronilHubTargetPart = nil
        return nil
    end

    local model = part:FindFirstAncestorWhichIsA("Model")
    if not model or not model.Parent then
        getgenv().ZeronilHubTargetPart = nil
        return nil
    end

    return part
end

if not getgenv().ZeronilHubAimServiceHooked then
    getgenv().ZeronilHubAimServiceHooked = true

    task.spawn(function()  
        local success, AimService = pcall(function()  
            local module = ReplicatedStorage:WaitForChild("Modules", 10)
            if module then
                local aimModule = module:WaitForChild("AimService", 10)
                if aimModule then
                    return require(aimModule)
                end
            end
            error("No se pudo encontrar AimService")
        end)  
          
        if success and type(AimService) == "table" then  
              
            if AimService.GetAimContext then
                local old_GetAimContext

                old_GetAimContext = hookfunction(AimService.GetAimContext, newcclosure(function(playerObj, gameType)
                    local native = old_GetAimContext(playerObj, gameType)

                    if not getgenv().ZeronilHubRunning then return native end
                    if type(native) ~= "table" then return native end

                    local target = getValidatedHookTarget()
                    if not target then return native end

                    local origin       = native.originPos
                    local cameraOrigin = native.cameraRayOrigin
                    if typeof(origin) ~= "Vector3" or typeof(cameraOrigin) ~= "Vector3" then
                        return native
                    end

                    local worldHit      = target.Position
                    local directionDelta = worldHit - origin
                    local cameraDelta    = worldHit - cameraOrigin
                    if directionDelta.Magnitude < 0.001 or cameraDelta.Magnitude < 0.001 then
                        return native
                    end

                    local currentCam = workspace.CurrentCamera
                    if not currentCam then return native end

                    local screen3, targetOnScreen = currentCam:WorldToViewportPoint(worldHit)
                    local targetVisibleToCamera   = targetOnScreen and screen3.Z > 0

                    local redirected = {}
                    for key, value in pairs(native) do
                        redirected[key] = value
                    end

                    redirected.worldHit    = worldHit
                    redirected.direction   = directionDelta.Unit
                    redirected.cameraRayDir = cameraDelta.Unit

                    if targetVisibleToCamera then
                        if native.inputKind == 3 then

                            if typeof(native.camCFrame) == "CFrame" then
                                local camPos = native.camCFrame.Position
                                local delta  = worldHit - camPos
                                if delta.Magnitude > 0.001 then
                                    local ok, spoofCam = pcall(CFrame.lookAt, camPos, worldHit, native.camCFrame.UpVector)
                                    if ok and spoofCam then
                                        redirected.camCFrame = spoofCam
                                    end
                                end
                            end

                            redirected.screenAim  = native.screenAim
                            redirected.rawScreenPos = native.rawScreenPos
                            redirected.inputPos   = native.inputPos
                        else

                            local sx, sy = screen3.X, screen3.Y
                            redirected.screenAim   = Vector2_new(sx, sy)
                            redirected.rawScreenPos = Vector3_new(sx, sy, 0)
                            redirected.inputPos    = Vector3_new(sx, sy, 0)
                        end
                    else

                        redirected.screenAim   = native.screenAim
                        redirected.rawScreenPos = native.rawScreenPos
                        redirected.inputPos    = native.inputPos

                        if typeof(native.camCFrame) == "CFrame" then
                            local camPos     = native.camCFrame.Position
                            local desired    = worldHit - camPos
                            if desired.Magnitude > 0.001 then
                                local width, height, fovDeg
                                if typeof(native.viewFOV) == "Vector3" then
                                    width  = native.viewFOV.X
                                    height = native.viewFOV.Y
                                    fovDeg = native.viewFOV.Z
                                end
                                if not width  or width  <= 1 then width  = currentCam.ViewportSize.X end
                                if not height or height <= 1 then height = currentCam.ViewportSize.Y end
                                if not fovDeg or fovDeg <= 1 then fovDeg = currentCam.FieldOfView end

                                local aimX, aimY
                                if typeof(native.screenAim) == "Vector2" then
                                    aimX, aimY = native.screenAim.X, native.screenAim.Y
                                elseif typeof(native.rawScreenPos) == "Vector3" then
                                    aimX, aimY = native.rawScreenPos.X, native.rawScreenPos.Y
                                else
                                    aimX, aimY = width * 0.5, height * 0.5
                                end

                                local halfTan = math.tan(math.rad(fovDeg) * 0.5)
                                local aspect  = width / math.max(height, 1)
                                local nx      = (aimX / width)  * 2 - 1
                                local ny      = 1 - (aimY / height) * 2
                                local localRay = Vector3_new(nx * aspect * halfTan, ny * halfTan, -1).Unit

                                local okBase, base = pcall(CFrame.lookAt, camPos, worldHit, native.camCFrame.UpVector)
                                if okBase and base then
                                    local okLocal, localLook = pcall(CFrame.lookAt, Vector3.zero, localRay, Vector3.yAxis)
                                    if okLocal and localLook then
                                        redirected.camCFrame = base * localLook.Rotation:Inverse()
                                    else
                                        redirected.camCFrame = base
                                    end
                                end
                            end
                        end
                    end

                    return redirected
                end))
            end  

            if AimService.GetWorldAimPoint then
                local old_GetWorldAimPoint
                old_GetWorldAimPoint = hookfunction(AimService.GetWorldAimPoint, newcclosure(function()

                    if getgenv().ZeronilHubRunning then
                        local target = getValidatedHookTarget()
                        if target then
                            return target.Position
                        end
                    end
                    return old_GetWorldAimPoint()
                end))
            end
            
        end 
    end) 
end 

if not getgenv().ZeronilHubHookIndexIniciado then
    getgenv().ZeronilHubHookIndexIniciado = true
    local oldI
    oldI = hookmetamethod(game, "__index", function(t, k)
        if getgenv().ZeronilHubRunning and not checkcaller() and t == mouse and getgenv().ZeronilHubWeaponEquipped then

            local aT = getValidatedHookTarget()
            if aT then
                if k == "Hit" or k == "hit" then
                    return aT.CFrame
                elseif k == "Target" or k == "target" then
                    return aT
                end
            end
        end
        return oldI(t, k)
    end)
end

if not getgenv().ZeronilHubHookIniciado then
    getgenv().ZeronilHubHookIniciado = true
    local oldNC
    oldNC = hookmetamethod(game, "__namecall", function(self, ...)
        if getgenv().ZeronilHubRunning and not checkcaller() and self == workspace and getgenv().ZeronilHubWeaponEquipped then
            local m = getnamecallmethod()
            if m == "Raycast" or m == "FindPartOnRay" or m == "FindPartOnRayWithIgnoreList" or m == "FindPartOnRayWithWhitelist" then

                local aT = getValidatedHookTarget()
                if aT then
                    local cO   = workspace.CurrentCamera.CFrame.Position
                    local args = {...}
                    if m == "Raycast" then
                        local o, d = args[1], args[2]
                        if (o - cO).Magnitude >= 0.5 and d.Magnitude > 1.0 then
                            return oldNC(self, o, (aT.Position - o).Unit * 1000, args[3])
                        end
                    else
                        local r = args[1]
                        if (r.Origin - cO).Magnitude >= 0.5 and r.Direction.Magnitude > 1.0 then
                            return oldNC(self, Ray.new(r.Origin, (aT.Position - r.Origin).Unit * 1000), args[2], args[3], args[4])
                        end
                    end
                end
            end
        end
        return oldNC(self, ...)
    end)
end