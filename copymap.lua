local CONFIG = {
    -- General Settings
    SaveName = "FullGameDump",
    ShowProgress = true,
    SaveToWorkspaceFolder = true, -- Auto save ke folder workspace
    WorkspaceFolderName = "GameDump", -- Nama folder di workspace executor
    
    -- Decompile Settings
    AutoDecompile = true,
    DecompileTimeout = 10, -- Timeout per script (detik)
    SaveDecompiledScripts = true,
    
    -- Service Settings - Pilih service mana yang mau disave
    Services = {
        Workspace = true,
        ReplicatedStorage = true,
        ReplicatedFirst = true,
        ServerScriptService = true,
        ServerStorage = true,
        StarterGui = true,
        StarterPack = true,
        StarterPlayer = true,
        Teams = true,
        Lighting = true,
        SoundService = true,
        Chat = true,
        LocalizationService = false,
        TestService = false,
    },
    
    -- Terrain Settings
    SaveTerrain = true,
    TerrainRegionSize = 2048,
    SaveHiddenProperties = true, -- Save SmoothGrid.txt dan PhysicsGrid.txt
    
    -- Advanced Settings
    SaveNonCreatable = true, -- Save instance yang tidak bisa dibuat manual
    IgnoreDefaultProperties = true, -- Skip default values
    IgnoreList = {
        "Camera",
        "CoreGui",
        "CorePackages"
    },
    
    -- Decompiler Settings
    DecompilerType = "auto", -- "auto", "synapse", "scriptware", "custom"
    CustomDecompiler = nil, -- Function custom decompiler jika ada
}

-- ═══════════════════════════════════════════════════════════
--                    DECOMPILER HANDLER
-- ═══════════════════════════════════════════════════════════

local DecompilerHandler = {}

-- Deteksi decompiler yang tersedia
function DecompilerHandler:DetectDecompiler()
    if syn and syn.decompile then
        return "synapse"
    elseif decompile then
        return "universal"
    elseif getscriptbytecode and decompile_script then
        return "scriptware"
    elseif CONFIG.CustomDecompiler then
        return "custom"
    end
    return nil
end

-- Decompile script
function DecompilerHandler:Decompile(script)
    if not script:IsA("LuaSourceContainer") then
        return nil, "Not a script"
    end
    
    local decompilerType = CONFIG.DecompilerType == "auto" and self:DetectDecompiler() or CONFIG.DecompilerType
    
    if not decompilerType then
        return nil, "No decompiler available"
    end
    
    local success, result = pcall(function()
        if decompilerType == "synapse" then
            return syn.decompile(script)
        elseif decompilerType == "universal" then
            return decompile(script)
        elseif decompilerType == "scriptware" then
            local bytecode = getscriptbytecode(script)
            return decompile_script(bytecode)
        elseif decompilerType == "custom" and CONFIG.CustomDecompiler then
            return CONFIG.CustomDecompiler(script)
        end
    end)
    
    if success and result then
        return result, nil
    else
        return nil, tostring(result)
    end
end

-- ═══════════════════════════════════════════════════════════
--                    SCRIPT SAVER
-- ═══════════════════════════════════════════════════════════

local ScriptSaver = {}
ScriptSaver.DecompiledScripts = {}
ScriptSaver.FailedScripts = {}
ScriptSaver.Stats = {
    Total = 0,
    Success = 0,
    Failed = 0
}

function ScriptSaver:SaveScript(script)
    self.Stats.Total = self.Stats.Total + 1
    
    if not CONFIG.AutoDecompile then
        return false
    end
    
    print("[Decompile] Processing:", script:GetFullName())
    
    local source, err = DecompilerHandler:Decompile(script)
    
    if source then
        -- Buat StringValue untuk menyimpan source
        local sourceValue = Instance.new("StringValue")
        sourceValue.Name = "DecompiledSource"
        sourceValue.Value = source
        sourceValue.Parent = script
        
        -- Simpan ke table
        table.insert(self.DecompiledScripts, {
            Script = script,
            Source = source,
            Path = script:GetFullName()
        })
        
        -- Save to file jika enabled
        if CONFIG.SaveToWorkspaceFolder and writefile then
            local scriptType = script.ClassName
            local fileName = script:GetFullName():gsub("%.", "_"):gsub(" ", "_")
            local filePath = FileSystem:GetPath("scripts") .. fileName .. ".lua"
            
            local header = string.format([[
-- Script: %s
-- Type: %s
-- Path: %s
-- Decompiled by Ultimate SaveInstance

]], script.Name, scriptType, script:GetFullName())
            
            FileSystem:WriteFile(filePath, header .. source)
        end
        
        self.Stats.Success = self.Stats.Success + 1
        print("[Decompile] ✓ Success:", script.Name)
        return true
    else
        table.insert(self.FailedScripts, {
            Script = script,
            Error = err,
            Path = script:GetFullName()
        })
        
        self.Stats.Failed = self.Stats.Failed + 1
        warn("[Decompile] ✗ Failed:", script.Name, "- Error:", err)
        return false
    end
end

function ScriptSaver:ProcessAllScripts(parent)
    for _, descendant in ipairs(parent:GetDescendants()) do
        if descendant:IsA("LocalScript") or descendant:IsA("Script") or descendant:IsA("ModuleScript") then
            self:SaveScript(descendant)
            task.wait(0.01) -- Prevent timeout
        end
    end
end

function ScriptSaver:SaveManifest()
    if not CONFIG.SaveToWorkspaceFolder or not writefile then
        return false
    end
    
    local manifest = {
        SaveName = CONFIG.SaveName,
        Timestamp = os.date("%Y-%m-%d %H:%M:%S"),
        TotalScripts = self.Stats.Total,
        SuccessfullyDecompiled = self.Stats.Success,
        Failed = self.Stats.Failed,
        Scripts = {}
    }
    
    for _, data in ipairs(self.DecompiledScripts) do
        table.insert(manifest.Scripts, {
            Name = data.Script.Name,
            ClassName = data.Script.ClassName,
            Path = data.Path
        })
    end
    
    FileSystem:SaveJSON("ScriptManifest", manifest)
    print("[ScriptSaver] ✓ Manifest saved!")
    return true
end

-- ═══════════════════════════════════════════════════════════
--                    TERRAIN SAVER
-- ═══════════════════════════════════════════════════════════

local TerrainSaver = {}

function TerrainSaver:SaveHiddenProperties()
    if not CONFIG.SaveHiddenProperties then
        return false
    end
    
    print("[HiddenProps] Saving hidden properties (SmoothGrid, PhysicsGrid)...")
    
    local terrain = workspace:FindFirstChildOfClass("Terrain")
    if not terrain then
        warn("[HiddenProps] Terrain not found!")
        return false
    end
    
    -- Check if gethiddenproperty is available
    if not gethiddenproperty then
        warn("[HiddenProps] gethiddenproperty() not available on your executor!")
        warn("[HiddenProps] Skipping hidden properties...")
        return false
    end
    
    local hiddenPropsFolder = Instance.new("Folder")
    hiddenPropsFolder.Name = "HiddenProperties_" .. CONFIG.SaveName
    
    -- Save SmoothGrid
    local smoothGridSuccess, smoothGrid = pcall(function()
        return gethiddenproperty(terrain, "SmoothGrid")
    end)
    
    if smoothGridSuccess and smoothGrid then
        local smoothGridValue = Instance.new("StringValue")
        smoothGridValue.Name = "SmoothGrid"
        smoothGridValue.Value = tostring(smoothGrid)
        smoothGridValue.Parent = hiddenPropsFolder
        print("[HiddenProps] ✓ SmoothGrid saved!")
    else
        warn("[HiddenProps] ✗ Failed to get SmoothGrid:", smoothGrid)
    end
    
    -- Save PhysicsGrid
    local physicsGridSuccess, physicsGrid = pcall(function()
        return gethiddenproperty(terrain, "PhysicsGrid")
    end)
    
    if physicsGridSuccess and physicsGrid then
        local physicsGridValue = Instance.new("StringValue")
        physicsGridValue.Name = "PhysicsGrid"
        physicsGridValue.Value = tostring(physicsGrid)
        physicsGridValue.Parent = hiddenPropsFolder
        print("[HiddenProps] ✓ PhysicsGrid saved!")
    else
        warn("[HiddenProps] ✗ Failed to get PhysicsGrid:", physicsGrid)
    end
    
    -- Try to save as files if writefile is available
    if writefile then
        print("[HiddenProps] Exporting to text files...")
        
        if smoothGridSuccess and smoothGrid then
            local smoothGridData = tostring(smoothGrid)
            local filePath = FileSystem:GetPath("terrain") .. "SmoothGrid.txt"
            local success = FileSystem:WriteFile(filePath, smoothGridData)
            if success then
                print("[HiddenProps] ✓ SmoothGrid.txt created!")
            else
                warn("[HiddenProps] ✗ Failed to write SmoothGrid.txt")
            end
        end
        
        if physicsGridSuccess and physicsGrid then
            local physicsGridData = tostring(physicsGrid)
            local filePath = FileSystem:GetPath("terrain") .. "PhysicsGrid.txt"
            local success = FileSystem:WriteFile(filePath, physicsGridData)
            if success then
                print("[HiddenProps] ✓ PhysicsGrid.txt created!")
            else
                warn("[HiddenProps] ✗ Failed to write PhysicsGrid.txt")
            end
        end
    else
        warn("[HiddenProps] writefile() not available - files not created")
        print("[HiddenProps] Hidden properties saved to ReplicatedStorage only")
    end
    
    hiddenPropsFolder.Parent = game:GetService("ReplicatedStorage")
    
    print("[HiddenProps] ✓ Hidden properties saved!")
    return true
end

function TerrainSaver:Save()
    if not CONFIG.SaveTerrain then
        return false
    end
    
    print("[Terrain] Saving terrain...")
    
    local terrain = workspace:FindFirstChildOfClass("Terrain")
    if not terrain then
        warn("[Terrain] Terrain not found!")
        return false
    end
    
    -- Save hidden properties first
    if CONFIG.SaveHiddenProperties then
        self:SaveHiddenProperties()
    end
    
    local regionSize = CONFIG.TerrainRegionSize
    local region = Region3.new(
        Vector3.new(-regionSize/2, -regionSize/2, -regionSize/2),
        Vector3.new(regionSize/2, regionSize/2, regionSize/2)
    ):ExpandToGrid(4)
    
    local success, terrainRegion = pcall(function()
        return terrain:CopyRegion(region)
    end)
    
    if success then
        local terrainData = Instance.new("Folder")
        terrainData.Name = "TerrainData_" .. CONFIG.SaveName
        
        terrainRegion.Name = "SavedTerrainRegion"
        terrainRegion.Parent = terrainData
        
        local regionInfo = Instance.new("Folder")
        regionInfo.Name = "RegionInfo"
        regionInfo.Parent = terrainData
        
        local minVector = Instance.new("Vector3Value")
        minVector.Name = "Min"
        minVector.Value = region.CFrame.Position - (region.Size / 2)
        minVector.Parent = regionInfo
        
        terrainData.Parent = game:GetService("ReplicatedStorage")
        
        print("[Terrain] ✓ Terrain saved successfully!")
        return true
    else
        warn("[Terrain] ✗ Failed to save terrain:", terrainRegion)
        return false
    end
end

-- ═══════════════════════════════════════════════════════════
--                    SERVICE SAVER
-- ═══════════════════════════════════════════════════════════

local ServiceSaver = {}
ServiceSaver.SavedServices = {}

function ServiceSaver:SaveService(serviceName)
    if not CONFIG.Services[serviceName] then
        return false
    end
    
    print("[Service] Saving", serviceName, "...")
    
    local success, service = pcall(function()
        return game:GetService(serviceName)
    end)
    
    if not success or not service then
        warn("[Service] ✗ Failed to get service:", serviceName)
        return false
    end
    
    -- Decompile semua scripts di service ini
    if CONFIG.AutoDecompile then
        ScriptSaver:ProcessAllScripts(service)
    end
    
    -- Save service structure to JSON
    if CONFIG.SaveToWorkspaceFolder and writefile then
        local serviceData = self:SerializeService(service)
        local filePath = FileSystem:GetPath("services") .. serviceName .. ".json"
        local json = HttpService:JSONEncode(serviceData)
        FileSystem:WriteFile(filePath, json)
    end
    
    table.insert(self.SavedServices, serviceName)
    print("[Service] ✓", serviceName, "processed!")
    
    return true
end

function ServiceSaver:SerializeService(service)
    local data = {
        Name = service.Name,
        ClassName = service.ClassName,
        Children = {}
    }
    
    for _, child in ipairs(service:GetChildren()) do
        table.insert(data.Children, {
            Name = child.Name,
            ClassName = child.ClassName,
            ChildCount = #child:GetChildren()
        })
    end
    
    return data
end

function ServiceSaver:SaveAllServices()
    print("\n[Services] Processing all enabled services...\n")
    
    for serviceName, enabled in pairs(CONFIG.Services) do
        if enabled then
            self:SaveService(serviceName)
            task.wait(0.1)
        end
    end
    
    print("\n[Services] All services processed!")
end

-- ═══════════════════════════════════════════════════════════
--                    FULL GAME SAVER
-- ═══════════════════════════════════════════════════════════

local FullGameSaver = {}

function FullGameSaver:SaveGame()
    print("╔════════════════════════════════════════════════════════╗")
    print("║          ULTIMATE SAVEINSTANCE - FULL DUMP             ║")
    print("╚════════════════════════════════════════════════════════╝")
    print("")
    print("Configuration:")
    print("  • Save Name:", CONFIG.SaveName)
    print("  • Auto Decompile:", CONFIG.AutoDecompile and "✓ Enabled" or "✗ Disabled")
    print("  • Save Terrain:", CONFIG.SaveTerrain and "✓ Yes" or "✗ No")
    print("  • Decompiler:", DecompilerHandler:DetectDecompiler() or "None")
    print("")
    
    local startTime = tick()
    
    -- Step 1: Save terrain
    if CONFIG.SaveTerrain then
        TerrainSaver:Save()
        print("")
    end
    
    -- Step 2: Process all services
    ServiceSaver:SaveAllServices()
    print("")
    
    -- Step 3: Check if saveinstance is available
    if not saveinstance then
        warn("╔════════════════════════════════════════════════════════╗")
        warn("║                    WARNING                             ║")
        warn("╚════════════════════════════════════════════════════════╝")
        warn("")
        warn("saveinstance() is not available on your executor!")
        warn("")
        warn("What has been completed:")
        warn("  ✓ All scripts decompiled and saved to instances")
        warn("  ✓ Terrain saved to ReplicatedStorage")
        warn("")
        warn("To save the game file:")
        warn("  1. Open Roblox Studio")
        warn("  2. The decompiled sources are in each script")
        warn("  3. Save manually using File > Save to File")
        warn("")
        
        self:PrintStatistics(tick() - startTime)
        return false
    end
    
    -- Step 4: Use saveinstance to save everything
    print("[SaveInstance] Starting saveinstance()...")
    print("")
    
    local servicesToSave = {}
    for serviceName, enabled in pairs(CONFIG.Services) do
        if enabled then
            local success, service = pcall(function()
                return game:GetService(serviceName)
            end)
            if success and service then
                table.insert(servicesToSave, service)
            end
        end
    end
    
    -- Save game dengan saveinstance
    local saveSuccess, saveErr = pcall(function()
        saveinstance({
            game = game,
            mode = "optimized",
            noscripts = not CONFIG.SaveDecompiledScripts, -- Save scripts jika decompile enabled
            decompile = CONFIG.AutoDecompile,
            timeout = CONFIG.DecompileTimeout,
            SaveNonCreatable = CONFIG.SaveNonCreatable,
            IgnoreDefaultProperties = CONFIG.IgnoreDefaultProperties,
            IgnoreList = CONFIG.IgnoreList,
            ShowProgress = CONFIG.ShowProgress,
            FileName = CONFIG.SaveName .. "_Full.rbxl"
        })
    end)
    
    if saveSuccess then
        print("")
        print("╔════════════════════════════════════════════════════════╗")
        print("║              SAVE COMPLETED SUCCESSFULLY!              ║")
        print("╚════════════════════════════════════════════════════════╝")
        print("")
        print("File saved as:", CONFIG.SaveName .. "_Full.rbxl")
        print("Location: Your executor's workspace folder")
        print("")
    else
        warn("")
        warn("╔════════════════════════════════════════════════════════╗")
        warn("║              SAVE COMPLETED WITH ERRORS                ║")
        warn("╚════════════════════════════════════════════════════════╝")
        warn("")
        warn("Error:", saveErr)
        warn("")
        warn("However, decompiled scripts are still saved!")
        warn("")
    end
    
    self:PrintStatistics(tick() - startTime)
    
    return saveSuccess
end

function FullGameSaver:PrintStatistics(duration)
    print("═══════════════════════════════════════════════════════")
    print("                    STATISTICS                          ")
    print("═══════════════════════════════════════════════════════")
    print("")
    print("Decompilation:")
    print("  • Total Scripts:", ScriptSaver.Stats.Total)
    print("  • Successfully Decompiled:", ScriptSaver.Stats.Success)
    print("  • Failed:", ScriptSaver.Stats.Failed)
    print("  • Success Rate:", string.format("%.1f%%", 
          ScriptSaver.Stats.Total > 0 and (ScriptSaver.Stats.Success / ScriptSaver.Stats.Total * 100) or 0))
    print("")
    print("Services:")
    print("  • Saved Services:", #ServiceSaver.SavedServices)
    for _, serviceName in ipairs(ServiceSaver.SavedServices) do
        print("    - " .. serviceName)
    end
    print("")
    
    if CONFIG.SaveHiddenProperties then
        print("Hidden Properties:")
        print("  • gethiddenproperty:", gethiddenproperty and "✓ Available" or "✗ Not Available")
        print("  • writefile:", writefile and "✓ Available" or "✗ Not Available")
        if CONFIG.SaveToWorkspaceFolder and writefile then
            print("  • Files Created:")
            print("    - " .. FileSystem:GetPath("terrain") .. "SmoothGrid.txt")
            print("    - " .. FileSystem:GetPath("terrain") .. "PhysicsGrid.txt")
        else
            print("  • Saved to: ReplicatedStorage only")
        end
        print("")
    end
    
    if CONFIG.SaveToWorkspaceFolder then
        print("Workspace Folder:")
        print("  • Location:", CONFIG.WorkspaceFolderName .. "/" .. CONFIG.SaveName)
        print("  • Scripts Saved:", ScriptSaver.Stats.Success, "files")
        print("  • Services Saved:", #ServiceSaver.SavedServices, "JSON files")
        print("")
    end
    
    print("Time:")
    print("  • Total Duration:", string.format("%.2f seconds", duration))
    print("")
    
    if #ScriptSaver.FailedScripts > 0 then
        print("Failed Scripts:")
        for i, data in ipairs(ScriptSaver.FailedScripts) do
            if i <= 10 then -- Show max 10 failed scripts
                print("  • " .. data.Path .. " - " .. data.Error)
            end
        end
        if #ScriptSaver.FailedScripts > 10 then
            print("  ... and", #ScriptSaver.FailedScripts - 10, "more")
        end
        print("")
    end
    
    print("═══════════════════════════════════════════════════════")
end

-- ═══════════════════════════════════════════════════════════
--                    EXPORT FUNCTIONS
-- ═══════════════════════════════════════════════════════════

local Exporter = {}

function Exporter:ExportDecompiledScripts()
    if #ScriptSaver.DecompiledScripts == 0 then
        warn("[Export] No decompiled scripts to export!")
        return false
    end
    
    print("[Export] Exporting decompiled scripts...")
    
    -- Buat folder untuk scripts
    local scriptsFolder = Instance.new("Folder")
    scriptsFolder.Name = "DecompiledScripts_" .. CONFIG.SaveName
    scriptsFolder.Parent = game:GetService("ReplicatedStorage")
    
    for _, data in ipairs(ScriptSaver.DecompiledScripts) do
        local scriptClone = data.Script:Clone()
        
        -- Tambahkan source sebagai StringValue
        local sourceValue = Instance.new("StringValue")
        sourceValue.Name = "Source"
        sourceValue.Value = data.Source
        sourceValue.Parent = scriptClone
        
        scriptClone.Parent = scriptsFolder
    end
    
    print("[Export] ✓", #ScriptSaver.DecompiledScripts, "scripts exported to ReplicatedStorage!")
    
    return true
end

function Exporter:ExportToClipboard()
    local exportData = {
        SaveName = CONFIG.SaveName,
        Timestamp = os.date("%Y-%m-%d %H:%M:%S"),
        Statistics = {
            TotalScripts = ScriptSaver.Stats.Total,
            DecompiledScripts = ScriptSaver.Stats.Success,
            FailedScripts = ScriptSaver.Stats.Failed,
            SavedServices = ServiceSaver.SavedServices
        },
        Configuration = CONFIG,
        HiddenProperties = {
            SmoothGridSaved = CONFIG.SaveHiddenProperties,
            PhysicsGridSaved = CONFIG.SaveHiddenProperties,
            FilesCreated = writefile ~= nil
        }
    }
    
    local json = game:GetService("HttpService"):JSONEncode(exportData)
    
    if setclipboard then
        setclipboard(json)
        print("[Export] ✓ Export data copied to clipboard!")
        return true
    else
        warn("[Export] setclipboard() not available")
        print(json)
        return false
    end
end

-- ═══════════════════════════════════════════════════════════
--                    GUI
-- ═══════════════════════════════════════════════════════════

local function createGUI()
    local ScreenGui = Instance.new("ScreenGui")
    ScreenGui.Name = "UltimateSaveInstanceGUI"
    ScreenGui.ResetOnSpawn = false
    ScreenGui.Parent = game:GetService("CoreGui")
    
    local Frame = Instance.new("Frame")
    Frame.Size = UDim2.new(0, 400, 0, 420)
    Frame.Position = UDim2.new(0.5, -200, 0.5, -210)
    Frame.BackgroundColor3 = Color3.fromRGB(15, 15, 20)
    Frame.BorderSizePixel = 0
    Frame.Parent = ScreenGui
    
    local UICorner = Instance.new("UICorner")
    UICorner.CornerRadius = UDim.new(0, 15)
    UICorner.Parent = Frame
    
    local UIGradient = Instance.new("UIGradient")
    UIGradient.Color = ColorSequence.new{
        ColorSequenceKeypoint.new(0, Color3.fromRGB(25, 25, 35)),
        ColorSequenceKeypoint.new(1, Color3.fromRGB(10, 10, 15))
    }
    UIGradient.Rotation = 135
    UIGradient.Parent = Frame
    
    local Title = Instance.new("TextLabel")
    Title.Size = UDim2.new(1, 0, 0, 60)
    Title.BackgroundTransparency = 1
    Title.Text = "⚡ ULTIMATE SAVEINSTANCE"
    Title.TextColor3 = Color3.fromRGB(255, 255, 255)
    Title.TextSize = 24
    Title.Font = Enum.Font.GothamBold
    Title.Parent = Frame
    
    local Subtitle = Instance.new("TextLabel")
    Subtitle.Size = UDim2.new(1, 0, 0, 25)
    Subtitle.Position = UDim2.new(0, 0, 0, 55)
    Subtitle.BackgroundTransparency = 1
    Title.Text = "Full Game Dumper + Auto Decompile"
    Subtitle.TextColor3 = Color3.fromRGB(100, 200, 255)
    Subtitle.TextSize = 13
    Subtitle.Font = Enum.Font.GothamMedium
    Subtitle.Parent = Frame
    
    local DecompilerLabel = Instance.new("TextLabel")
    DecompilerLabel.Size = UDim2.new(0.9, 0, 0, 30)
    DecompilerLabel.Position = UDim2.new(0.05, 0, 0, 85)
    DecompilerLabel.BackgroundColor3 = Color3.fromRGB(30, 30, 40)
    DecompilerLabel.Text = "🔧 Decompiler: " .. (DecompilerHandler:DetectDecompiler() or "Not Available")
    DecompilerLabel.TextColor3 = Color3.fromRGB(200, 200, 200)
    DecompilerLabel.TextSize = 12
    DecompilerLabel.Font = Enum.Font.Gotham
    DecompilerLabel.Parent = Frame
    
    local DecompilerCorner = Instance.new("UICorner")
    DecompilerCorner.CornerRadius = UDim.new(0, 8)
    DecompilerCorner.Parent = DecompilerLabel
    
    local HiddenPropsLabel = Instance.new("TextLabel")
    HiddenPropsLabel.Size = UDim2.new(0.9, 0, 0, 30)
    HiddenPropsLabel.Position = UDim2.new(0.05, 0, 0, 122)
    HiddenPropsLabel.BackgroundColor3 = Color3.fromRGB(30, 30, 40)
    local hiddenPropsStatus = (gethiddenproperty and "✓" or "✗") .. " HiddenProps | " .. (writefile and "✓" or "✗") .. " WriteTxt"
    HiddenPropsLabel.Text = hiddenPropsStatus
    HiddenPropsLabel.TextColor3 = Color3.fromRGB(200, 200, 200)
    HiddenPropsLabel.TextSize = 11
    HiddenPropsLabel.Font = Enum.Font.Gotham
    HiddenPropsLabel.Parent = Frame
    
    local HiddenPropsCorner = Instance.new("UICorner")
    HiddenPropsCorner.CornerRadius = UDim.new(0, 8)
    HiddenPropsCorner.Parent = HiddenPropsLabel
    
    local SaveButton = Instance.new("TextButton")
    SaveButton.Size = UDim2.new(0.9, 0, 0, 55)
    SaveButton.Position = UDim2.new(0.05, 0, 0, 165)
    SaveButton.BackgroundColor3 = Color3.fromRGB(220, 50, 50)
    SaveButton.Text = "💾 DUMP FULL GAME\n(Decompile + Save All)"
    SaveButton.TextColor3 = Color3.fromRGB(255, 255, 255)
    SaveButton.TextSize = 15
    SaveButton.Font = Enum.Font.GothamBold
    SaveButton.Parent = Frame
    
    local SaveCorner = Instance.new("UICorner")
    SaveCorner.CornerRadius = UDim.new(0, 10)
    SaveCorner.Parent = SaveButton
    
    local ExportScriptsButton = Instance.new("TextButton")
    ExportScriptsButton.Size = UDim2.new(0.9, 0, 0, 45)
    ExportScriptsButton.Position = UDim2.new(0.05, 0, 0, 235)
    ExportScriptsButton.BackgroundColor3 = Color3.fromRGB(0, 150, 220)
    ExportScriptsButton.Text = "📜 Export Decompiled Scripts"
    ExportScriptsButton.TextColor3 = Color3.fromRGB(255, 255, 255)
    ExportScriptsButton.TextSize = 14
    ExportScriptsButton.Font = Enum.Font.GothamBold
    ExportScriptsButton.Parent = Frame
    
    local ExportScriptsCorner = Instance.new("UICorner")
    ExportScriptsCorner.CornerRadius = UDim.new(0, 10)
    ExportScriptsCorner.Parent = ExportScriptsButton
    
    local ExportInfoButton = Instance.new("TextButton")
    ExportInfoButton.Size = UDim2.new(0.9, 0, 0, 45)
    ExportInfoButton.Position = UDim2.new(0.05, 0, 0, 295)
    ExportInfoButton.BackgroundColor3 = Color3.fromRGB(150, 80, 220)
    ExportInfoButton.Text = "📋 Export Info to Clipboard"
    ExportInfoButton.TextColor3 = Color3.fromRGB(255, 255, 255)
    ExportInfoButton.TextSize = 14
    ExportInfoButton.Font = Enum.Font.GothamBold
    ExportInfoButton.Parent = Frame
    
    local ExportInfoCorner = Instance.new("UICorner")
    ExportInfoCorner.CornerRadius = UDim.new(0, 10)
    ExportInfoCorner.Parent = ExportInfoButton
    
    local StatusLabel = Instance.new("TextLabel")
    StatusLabel.Size = UDim2.new(0.9, 0, 0, 45)
    StatusLabel.Position = UDim2.new(0.05, 0, 0, 355)
    StatusLabel.BackgroundColor3 = Color3.fromRGB(25, 25, 30)
    StatusLabel.Text = "Ready to dump"
    StatusLabel.TextColor3 = Color3.fromRGB(100, 255, 100)
    StatusLabel.TextSize = 12
    StatusLabel.Font = Enum.Font.GothamMedium
    StatusLabel.Parent = Frame
    
    local StatusCorner = Instance.new("UICorner")
    StatusCorner.CornerRadius = UDim.new(0, 8)
    StatusCorner.Parent = StatusLabel
    
    local CloseButton = Instance.new("TextButton")
    CloseButton.Size = UDim2.new(0, 40, 0, 40)
    CloseButton.Position = UDim2.new(1, -45, 0, 5)
    CloseButton.BackgroundColor3 = Color3.fromRGB(220, 60, 60)
    CloseButton.Text = "✕"
    CloseButton.TextColor3 = Color3.fromRGB(255, 255, 255)
    CloseButton.TextSize = 20
    CloseButton.Font = Enum.Font.GothamBold
    CloseButton.Parent = Frame
    
    local CloseCorner = Instance.new("UICorner")
    CloseCorner.CornerRadius = UDim.new(0, 10)
    CloseCorner.Parent = CloseButton
    
    -- Event Handlers
    SaveButton.MouseButton1Click:Connect(function()
        SaveButton.Text = "⏳ DUMPING..."
        StatusLabel.Text = "Dumping game... Please wait..."
        StatusLabel.TextColor3 = Color3.fromRGB(255, 200, 0)
        
        task.spawn(function()
            local success = FullGameSaver:SaveGame()
            
            wait(0.5)
            SaveButton.Text = "💾 DUMP FULL GAME\n(Decompile + Save All)"
            
            if success then
                StatusLabel.Text = "✓ Game dumped successfully!"
                StatusLabel.TextColor3 = Color3.fromRGB(100, 255, 100)
            else
                StatusLabel.Text = "⚠ Dump completed with warnings"
                StatusLabel.TextColor3 = Color3.fromRGB(255, 150, 0)
            end
        end)
    end)
    
    ExportScriptsButton.MouseButton1Click:Connect(function()
        ExportScriptsButton.Text = "⏳ Exporting..."
        local success = Exporter:ExportDecompiledScripts()
        wait(0.5)
        if success then
            ExportScriptsButton.Text = "✓ Exported!"
            StatusLabel.Text = "Scripts exported to ReplicatedStorage"
            StatusLabel.TextColor3 = Color3.fromRGB(100, 200, 255)
        else
            ExportScriptsButton.Text = "✗ Failed"
            StatusLabel.Text = "No scripts to export"
            StatusLabel.TextColor3 = Color3.fromRGB(255, 100, 100)
        end
        wait(1.5)
        ExportScriptsButton.Text = "📜 Export Decompiled Scripts"
    end)
    
    ExportInfoButton.MouseButton1Click:Connect(function()
        ExportInfoButton.Text = "⏳ Copying..."
        local success = Exporter:ExportToClipboard()
        wait(0.5)
        if success then
            ExportInfoButton.Text = "✓ Copied!"
            StatusLabel.Text = "Info copied to clipboard"
            StatusLabel.TextColor3 = Color3.fromRGB(150, 150, 255)
        else
            ExportInfoButton.Text = "✗ Failed"
        end
        wait(1.5)
        ExportInfoButton.Text = "📋 Export Info to Clipboard"
    end)
    
    CloseButton.MouseButton1Click:Connect(function()
        ScreenGui:Destroy()
    end)
    
    -- Make draggable
    local dragging, dragInput, dragStart, startPos
    
    Frame.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 then
            dragging = true
            dragStart = input.Position
            startPos = Frame.Position
        end
    end)
    
    Frame.InputChanged:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseMovement then
            dragInput = input
        end
    end)
    
    Frame.InputEnded:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 then
            dragging = false
        end
    end)
    
    game:GetService("UserInputService").InputChanged:Connect(function(input)
        if input == dragInput and dragging then
            local delta = input.Position - dragStart
            Frame.Position = UDim2.new(
                startPos.X.Scale,
                startPos.X.Offset + delta.X,
                startPos.Y.Scale,
                startPos.Y.Offset + delta.Y
            )
        end
    end)
    
    print("[GUI] Ultimate SaveInstance GUI loaded!")
end

-- ═══════════════════════════════════════════════════════════
--                    INITIALIZE
-- ═══════════════════════════════════════════════════════════

createGUI()

print("")
print("╔════════════════════════════════════════════════════════╗")
print("║       ULTIMATE SAVEINSTANCE - INITIALIZED              ║")
print("╚════════════════════════════════════════════════════════╝")
print("")
print("Features:")
print("  ✓ Auto-decompile all scripts")
print("  ✓ Save all game services")
print("  ✓ Terrain support")
print("  ✓ Hidden properties (SmoothGrid, PhysicsGrid)")
print("  ✓ 100% game dump")
print("")
print("Detected Functions:")
print("  • Decompiler:", DecompilerHandler:DetectDecompiler() or "None")
print("  • gethiddenproperty:", gethiddenproperty and "✓ Available" or "✗ Not Available")
print("  • writefile:", writefile and "✓ Available" or "✗ Not Available")
print("")
print("Use the GUI to dump the game!")
print("")