local Library = loadstring(game:HttpGet("https://raw.githubusercontent.com/Tranhoanam/Test-2/refs/heads/main/NemoZ_UI_Library.lua"))()

local Window = Library:CreateWindow({
    Name = "NEMo-z Hub | Music"
})

local MusicTab = Window:CreateTab("Music", "124620632231839")

local MarketplaceService = game:GetService("MarketplaceService")
local HttpService = game:GetService("HttpService")

local HISTORY_FILE = "NemoZ_MusicHistory.json"
local MAX_HISTORY = 50

local currentAudioId = ""
local currentNumericId = ""
local latestCandidateId = ""
local currentVolume = 1 -- 100% = Volume 1
local isPlaying = false
local isSavingNew = false
local savedIds = {}

local sound = Instance.new("Sound")
sound.Name = "NEMoz_Boombox_Sound"
sound.Looped = true
sound.Volume = currentVolume
sound.Parent = workspace

local function formatHistoryDisplay()
    if #savedIds == 0 then
        return "Chưa có ID nào được lưu."
    end
    return table.concat(savedIds, "\n")
end

local saveParagraph
local saveContentLabel

local function refreshSaveParagraph()
    if saveContentLabel then
        saveContentLabel.Text = formatHistoryDisplay()
        local newHeight = math.max(76, 36 + saveContentLabel.TextBounds.Y + 14)
        if saveParagraph then
            saveParagraph.Size = UDim2.new(0.9, 0, 0, newHeight)
        end
    end
end

local function loadHistoryFromDisk()
    pcall(function()
        if isfile and readfile and isfile(HISTORY_FILE) then
            local decoded = HttpService:JSONDecode(readfile(HISTORY_FILE))
            if type(decoded) == "table" then
                for _, item in ipairs(decoded) do
                    local num = tostring(item):match("^%d+$")
                    if num then
                        table.insert(savedIds, num)
                    end
                end
            end
        end
    end)
end

local function saveHistoryToDisk()
    pcall(function()
        if writefile then
            writefile(HISTORY_FILE, HttpService:JSONEncode(savedIds))
        end
    end)
end

local function appendIdToHistory(numericId)
    if not numericId or numericId == "" then return end

    -- Lưu từng cái theo đúng thứ tự nhập/ghi mới (nối tiếp xuống dưới)
    table.insert(savedIds, numericId)

    while #savedIds > MAX_HISTORY do
        table.remove(savedIds, 1)
    end

    saveHistoryToDisk()
    refreshSaveParagraph()
end

-- Kiểm tra ID âm thanh có tồn tại trên Roblox và hoạt động được không
local function checkAudioIdValid(numericId)
    local isRealAsset = false
    local okInfo, info = pcall(function()
        return MarketplaceService:GetProductInfo(tonumber(numericId), Enum.InfoType.Asset)
    end)

    if okInfo and type(info) == "table" then
        if info.AssetTypeId == 3 or (info.Name and info.Name ~= "") then
            isRealAsset = true
        end
    end

    if not isRealAsset then
        return false
    end

    local probeSound = Instance.new("Sound")
    probeSound.SoundId = "rbxassetid://" .. numericId
    probeSound.Volume = 0
    probeSound.Parent = workspace

    local isPlayable = false
    local deadline = tick() + 3
    while tick() < deadline do
        if probeSound.TimeLength > 0 or probeSound.IsLoaded then
            isPlayable = true
            break
        end
        task.wait(0.1)
    end

    if not isPlayable and isRealAsset then
        isPlayable = true
    end

    probeSound:Destroy()
    return isPlayable
end

local function extractNumericId(input)
    return tostring(input):match("%d+")
end

loadHistoryFromDisk()

-- 1. CreateTextBox (Boombox)
MusicTab:CreateTextBox("Boombox", "Nhập ID nhạc Roblox...", function(text, enterPressed)
    local numericId = extractNumericId(text)
    if numericId then
        currentNumericId = numericId
        latestCandidateId = numericId
        currentAudioId = "rbxassetid://" .. numericId
        sound.SoundId = currentAudioId

        if isPlaying then
            sound:Stop()
            sound:Play()
        end
    end
end)

-- 2. CreateToggle (Start song)
MusicTab:CreateToggle("Start song", function(state)
    isPlaying = state
    if isPlaying then
        if currentAudioId ~= "" then
            sound.SoundId = currentAudioId
            sound.Volume = currentVolume
            sound:Play()
            if currentNumericId ~= "" then
                latestCandidateId = currentNumericId
            end
        end
    else
        sound:Stop()
    end
end)

-- 3. CreateSlider (Volume) - 0 đến 500%
MusicTab:CreateSlider("Volume", 0, 500, function(value)
    -- Quy đổi 0-500% -> 0-5 (100% = 1, 500% = 5)
    currentVolume = value / 100
    sound.Volume = currentVolume
end)

-- 4. CreateParagraph (Save) - Lưu danh sách ID âm nhạc đã kiểm tra
saveParagraph = MusicTab:CreateParagraph("Save", formatHistoryDisplay())
for _, child in ipairs(saveParagraph:GetDescendants()) do
    if child:IsA("TextLabel") and child.Text == formatHistoryDisplay() then
        saveContentLabel = child
        break
    end
end

-- 5. CreateButton (Save new) - Kiểm tra và lưu ID hiện tại vào cuối danh sách
MusicTab:CreateButton("Save new", function()
    if isSavingNew then return end
    local targetId = (latestCandidateId ~= "" and latestCandidateId) or currentNumericId
    if not targetId or targetId == "" then return end

    isSavingNew = true
    task.spawn(function()
        if checkAudioIdValid(targetId) then
            appendIdToHistory(targetId)
        end
        isSavingNew = false
    end)
end)

-- 6. CreateButton (Delete) - Xóa ID cuối cùng (mới lưu nhất) trong danh sách
MusicTab:CreateButton("Delete", function()
    if #savedIds > 0 then
        table.remove(savedIds, #savedIds)
        saveHistoryToDisk()
        refreshSaveParagraph()
    end
end)

refreshSaveParagraph()
