local Library = loadstring(game:HttpGet("https://raw.githubusercontent.com/Tranhoanam/The-NEMoz-Lib-World/refs/heads/main/NemoZ_UI_Library.lua"))()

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
local selectedSavedId = ""
local currentVolume = 1 -- 100% = Volume 1
local isPlaying = false
local isSavingNew = false

-- Each item in savedEntries: { Id = "9972793029", Name = "Track Name" }
local savedEntries = {}
local audioNameCache = {}

local sound = Instance.new("Sound")
sound.Name = "NEMoz_Boombox_Sound"
sound.Looped = true
sound.Volume = currentVolume
sound.Parent = workspace

local statusLabel -- Assigned after creating CreateLabel

local function setStatus(msg)
    if statusLabel then
        statusLabel.Text = "  Status: " .. tostring(msg)
    end
end

local function copyToClipboard(text)
    if not text or text == "" then return false end
    local copyFn = setclipboard or toclipboard or (Clipboard and Clipboard.set)
    if copyFn then
        local ok = pcall(function()
            copyFn(tostring(text))
        end)
        return ok
    end
    return false
end

local function formatEntryLabel(entry)
    if entry.Name and entry.Name ~= "" and entry.Name ~= "Unknown Audio" then
        return entry.Id .. " | " .. entry.Name
    end
    return entry.Id
end

local function extractIdFromOption(optionStr)
    return tostring(optionStr or ""):match("^%d+")
end

local savedDropdownObj
local savedDropdownOrder = 5

local function rebuildSavedDropdown()
    if savedDropdownObj then
        local holder = savedDropdownObj.Parent
        if holder then
            savedDropdownOrder = holder.LayoutOrder
            holder:Destroy()
        end
        savedDropdownObj = nil
    end

    local options = {}
    for _, entry in ipairs(savedEntries) do
        table.insert(options, formatEntryLabel(entry))
    end
    if #options == 0 then
        options = {"Empty"}
    end

    savedDropdownObj = MusicTab:CreateDropdownTarget("Save", options, function(chosen)
        local id = extractIdFromOption(chosen)
        if id then
            selectedSavedId = id
            currentNumericId = id
            latestCandidateId = id
            currentAudioId = "rbxassetid://" .. id
            sound.SoundId = currentAudioId

            if isPlaying then
                sound:Stop()
                sound:Play()
            end

            local suggestedName = audioNameCache[id]
            if suggestedName then
                setStatus("Selected " .. id .. " (" .. suggestedName .. ")")
            else
                setStatus("Selected ID " .. id)
            end
        end
    end)

    if savedDropdownObj and savedDropdownObj.Parent then
        savedDropdownObj.Parent.LayoutOrder = savedDropdownOrder
    end
end

local function loadHistoryFromDisk()
    pcall(function()
        if isfile and readfile and isfile(HISTORY_FILE) then
            local decoded = HttpService:JSONDecode(readfile(HISTORY_FILE))
            if type(decoded) == "table" then
                for _, item in ipairs(decoded) do
                    if type(item) == "table" then
                        local id = tostring(item.Id or ""):match("^%d+$")
                        local name = tostring(item.Name or "")
                        if id then
                            table.insert(savedEntries, {Id = id, Name = name})
                            if name ~= "" then
                                audioNameCache[id] = name
                            end
                        end
                    else
                        local id = tostring(item):match("^%d+$")
                        if id then
                            table.insert(savedEntries, {Id = id, Name = ""})
                        end
                    end
                end
            end
        end
    end)
    if #savedEntries > 0 and selectedSavedId == "" then
        selectedSavedId = savedEntries[#savedEntries].Id
    end
end

local function saveHistoryToDisk()
    pcall(function()
        if writefile then
            writefile(HISTORY_FILE, HttpService:JSONEncode(savedEntries))
        end
    end)
end

local function appendEntryToHistory(numericId, assetName)
    if not numericId or numericId == "" then return false, "Empty ID" end

    -- Prevent consecutive duplicate entries right after the latest item
    local lastEntry = savedEntries[#savedEntries]
    if lastEntry and lastEntry.Id == numericId then
        return false, "ID " .. numericId .. " was just saved"
    end

    local cleanName = tostring(assetName or "")
    if cleanName ~= "" then
        audioNameCache[numericId] = cleanName
    end

    table.insert(savedEntries, {
        Id = numericId,
        Name = cleanName
    })
    selectedSavedId = numericId

    while #savedEntries > MAX_HISTORY do
        table.remove(savedEntries, 1)
    end

    saveHistoryToDisk()
    rebuildSavedDropdown()
    return true, "Saved " .. numericId .. (cleanName ~= "" and (" (" .. cleanName .. ")") or "")
end

-- Verify whether the audio ID exists and is playable, and fetch suggested track name
local function verifyAudioId(numericId)
    setStatus("Checking ID " .. numericId .. "...")

    local isRealAsset = false
    local assetName = audioNameCache[numericId] or ""

    local okInfo, info = pcall(function()
        return MarketplaceService:GetProductInfo(tonumber(numericId), Enum.InfoType.Asset)
    end)

    if okInfo and type(info) == "table" then
        if info.AssetTypeId == 3 or (info.Name and info.Name ~= "") then
            isRealAsset = true
            if info.Name and info.Name ~= "" then
                assetName = tostring(info.Name)
                audioNameCache[numericId] = assetName
            end
        end
    end

    if not isRealAsset then
        return false, "", "ID " .. numericId .. " does not exist or is invalid"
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

    if not isPlayable then
        return false, assetName, "ID " .. numericId .. " cannot be played"
    end

    return true, assetName, "Valid"
end

local function extractNumericId(input)
    return tostring(input):match("%d+")
end

loadHistoryFromDisk()

-- 1. CreateTextBox (Boombox)
local boxObj = MusicTab:CreateTextBox("Boombox", "Enter Roblox audio ID...", function(text, enterPressed)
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

        local cached = audioNameCache[numericId]
        if cached then
            setStatus("Suggestion: " .. numericId .. " (" .. cached .. ")")
        else
            setStatus("Loaded ID " .. numericId)
        end
    else
        setStatus("Please enter a valid numeric ID")
    end
end)
if boxObj and boxObj.Parent then boxObj.Parent.LayoutOrder = 1 end

-- 2. CreateToggle (Start song)
local toggleObj = MusicTab:CreateToggle("Start song", function(state)
    isPlaying = state
    if isPlaying then
        if currentAudioId ~= "" then
            sound.SoundId = currentAudioId
            sound.Volume = currentVolume
            sound:Play()
            if currentNumericId ~= "" then
                latestCandidateId = currentNumericId
                setStatus("Playing ID " .. currentNumericId)
            end
        else
            setStatus("No audio ID to play")
        end
    else
        sound:Stop()
        setStatus("Stopped playback")
    end
end)
if toggleObj and toggleObj.Parent then toggleObj.Parent.LayoutOrder = 2 end

-- 3. CreateSlider (Volume) - 0 to 500%
local sliderObj = MusicTab:CreateSlider("Volume", 0, 500, function(value)
    currentVolume = value / 100
    sound.Volume = currentVolume
end)
if sliderObj and sliderObj.Parent then sliderObj.Parent.LayoutOrder = 3 end

-- 4. CreateLabel (Status & quick suggestion)
statusLabel = MusicTab:CreateLabel("Status: Ready")
if statusLabel then statusLabel.LayoutOrder = 4 end

-- 5. CreateDropdownTarget (Save) - Select saved audio ID
rebuildSavedDropdown()

-- 6. CreateButton (Copy ID)
local copyBtnObj = MusicTab:CreateButton("Copy ID", function()
    local idToCopy = (selectedSavedId ~= "" and selectedSavedId)
        or (#savedEntries > 0 and savedEntries[#savedEntries].Id)
        or currentNumericId
    if idToCopy and idToCopy ~= "" then
        if copyToClipboard(idToCopy) then
            setStatus("Copied ID " .. idToCopy)
        else
            setStatus("Executor does not support clipboard")
        end
    else
        setStatus("No ID available to copy")
    end
end)
if copyBtnObj and copyBtnObj.Parent then copyBtnObj.Parent.LayoutOrder = 6 end

-- 7. CreateButton (Save new)
local saveBtnObj = MusicTab:CreateButton("Save new", function()
    if isSavingNew then
        setStatus("Processing previous save request...")
        return
    end
    local targetId = (latestCandidateId ~= "" and latestCandidateId) or currentNumericId
    if not targetId or targetId == "" then
        setStatus("No ID to save")
        return
    end

    -- Check consecutive duplicate before network verification for fast feedback
    local lastEntry = savedEntries[#savedEntries]
    if lastEntry and lastEntry.Id == targetId then
        setStatus("Consecutive duplicate of ID " .. targetId)
        return
    end

    isSavingNew = true
    task.spawn(function()
        local ok, assetName, reason = verifyAudioId(targetId)
        if ok then
            local added, saveMsg = appendEntryToHistory(targetId, assetName)
            setStatus(added and saveMsg or saveMsg)
        else
            setStatus(reason)
        end
        isSavingNew = false
    end)
end)
if saveBtnObj and saveBtnObj.Parent then saveBtnObj.Parent.LayoutOrder = 7 end

-- 8. CreateButton (Delete)
local delBtnObj = MusicTab:CreateButton("Delete", function()
    if #savedEntries > 0 then
        local removed = table.remove(savedEntries, #savedEntries)
        if removed and selectedSavedId == removed.Id then
            selectedSavedId = (#savedEntries > 0) and savedEntries[#savedEntries].Id or ""
        end
        saveHistoryToDisk()
        rebuildSavedDropdown()
        setStatus("Deleted ID " .. (removed and removed.Id or ""))
    else
        setStatus("History is empty, nothing to delete")
    end
end)
if delBtnObj and delBtnObj.Parent then delBtnObj.Parent.LayoutOrder = 8 end
