local NemoZLibrary = {}

local Players = game:GetService("Players")
local CoreGui = game:GetService("CoreGui")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local TextService = game:GetService("TextService")
local HttpService = game:GetService("HttpService")
local GuiService = game:GetService("GuiService")
local Player = Players.LocalPlayer

local TargetParent = nil
pcall(function() TargetParent = gethui() end)
if not TargetParent then
    pcall(function() TargetParent = CoreGui end)
end
if not TargetParent then TargetParent = Player:WaitForChild("PlayerGui") end

local DEFAULT_PRIMARY = Color3.fromRGB(46, 80, 144)
local DEFAULT_BACKGROUND = Color3.fromRGB(54, 69, 79)
local CONFIG_FILE = "NemoZ_Config.json"
local WHITE = Color3.new(1, 1, 1)
local BLACK = Color3.new(0, 0, 0)
local MUTED = Color3.fromRGB(170, 180, 190)
local COMPONENT_EXTRAS = {4, 8}
local COMPONENT_TRANSPARENCY = {0.62, 0.85}
local MAIN_EXTRAS = {8, 16, 24, 32}
local MAIN_TRANSPARENCY = {0.55, 0.72, 0.85, 0.94}

local HUE_SEQUENCE = ColorSequence.new({
    ColorSequenceKeypoint.new(0, Color3.fromHSV(0, 1, 1)),
    ColorSequenceKeypoint.new(1 / 6, Color3.fromHSV(1 / 6, 1, 1)),
    ColorSequenceKeypoint.new(2 / 6, Color3.fromHSV(2 / 6, 1, 1)),
    ColorSequenceKeypoint.new(3 / 6, Color3.fromHSV(3 / 6, 1, 1)),
    ColorSequenceKeypoint.new(4 / 6, Color3.fromHSV(4 / 6, 1, 1)),
    ColorSequenceKeypoint.new(5 / 6, Color3.fromHSV(5 / 6, 1, 1)),
    ColorSequenceKeypoint.new(1, Color3.fromHSV(0, 1, 1))
})

local WHITE_FADE = NumberSequence.new({
    NumberSequenceKeypoint.new(0, 0.1),
    NumberSequenceKeypoint.new(0.5, 1),
    NumberSequenceKeypoint.new(1, 1)
})

local BLACK_FADE = NumberSequence.new({
    NumberSequenceKeypoint.new(0, 1),
    NumberSequenceKeypoint.new(0.5, 1),
    NumberSequenceKeypoint.new(1, 0)
})

local function mix(color, amount)
    if amount >= 0 then
        return color:Lerp(WHITE, amount)
    end
    return color:Lerp(BLACK, -amount)
end

local function new(className, parent, props)
    local obj = Instance.new(className)
    if props then
        for key, value in pairs(props) do
            obj[key] = value
        end
    end
    obj.Parent = parent
    return obj
end

local function tween(obj, duration, props, style, direction)
    local tw = TweenService:Create(
        obj,
        TweenInfo.new(duration, style or Enum.EasingStyle.Quad, direction or Enum.EasingDirection.Out),
        props
    )
    tw:Play()
    return tw
end

local function round(parent, radius)
    return new("UICorner", parent, {CornerRadius = UDim.new(0, radius)})
end

local function roundFull(parent)
    return new("UICorner", parent, {CornerRadius = UDim.new(1, 0)})
end

local function toRGB(color)
    return {
        math.floor(color.R * 255 + 0.5),
        math.floor(color.G * 255 + 0.5),
        math.floor(color.B * 255 + 0.5)
    }
end

-- Never throws: every channel is coerced to a number and clamped to 0..255, otherwise the fallback is used
local function fromRGBTable(data, fallback)
    fallback = fallback or DEFAULT_PRIMARY
    if type(data) ~= "table" then
        return fallback
    end
    local channels = {}
    for i = 1, 3 do
        local value = tonumber(data[i])
        if type(value) ~= "number" or value ~= value then
            return fallback
        end
        channels[i] = math.clamp(math.floor(value), 0, 255)
    end
    return Color3.fromRGB(channels[1], channels[2], channels[3])
end

local function toHex(color)
    local rgb = toRGB(color)
    return string.format("#%02X%02X%02X", rgb[1], rgb[2], rgb[3])
end

local function isPointer(input)
    return input.UserInputType == Enum.UserInputType.MouseButton1
        or input.UserInputType == Enum.UserInputType.Touch
end

local function isMove(input)
    return input.UserInputType == Enum.UserInputType.MouseMovement
        or input.UserInputType == Enum.UserInputType.Touch
end

-- FeatureGuard: lifecycle manager shared through getgenv().
-- Every loop (task.spawn / while) and connection started by a feature is tied to a token and a
-- cleanup list, so re-running the script or switching a control never leaves orphaned threads.
local GlobalEnv = (getgenv and getgenv()) or _G
GlobalEnv.NemoZ_Guards = GlobalEnv.NemoZ_Guards or {}
GlobalEnv.NemoZ_GlobalCleanups = GlobalEnv.NemoZ_GlobalCleanups or {}

-- Stop everything left over from the previous execution before creating a new session
if type(GlobalEnv.NemoZ_RunAllCleanups) == "function" then
    pcall(GlobalEnv.NemoZ_RunAllCleanups)
end

local FeatureGuard = {}

function FeatureGuard.new(key)
    assert(type(key) == "string" and key ~= "", "FeatureGuard needs a non-empty string key")

    -- A guard with the same key from an earlier run is stopped and removed first
    if GlobalEnv.NemoZ_Guards[key] then
        pcall(GlobalEnv.NemoZ_Guards[key].Destroy)
    end

    local active = false
    local token = 0
    local thread = nil
    local connections = {}
    local objects = {}
    local customCleanups = {}

    local function trackConn(conn)
        if conn then
            table.insert(connections, conn)
        end
        return conn
    end

    local function trackObj(obj)
        if obj then
            table.insert(objects, obj)
        end
        return obj
    end

    local function addCleanup(fn)
        if type(fn) == "function" then
            table.insert(customCleanups, fn)
        end
        return fn
    end

    local function cleanupResources()
        for i = #customCleanups, 1, -1 do
            pcall(customCleanups[i])
            customCleanups[i] = nil
        end
        for i = #connections, 1, -1 do
            local conn = connections[i]
            pcall(function() conn:Disconnect() end)
            connections[i] = nil
        end
        for i = #objects, 1, -1 do
            local obj = objects[i]
            pcall(function()
                if typeof(obj) == "Instance" then
                    obj:Destroy()
                end
            end)
            objects[i] = nil
        end
    end

    local function stop()
        active = false
        token += 1
        local oldThread = thread
        thread = nil
        -- Clean up first: Stop() may be called from inside the guarded thread itself
        cleanupResources()
        if oldThread and oldThread ~= coroutine.running() then
            pcall(task.cancel, oldThread)
        end
    end

    local function isRunning(expectedToken)
        if not active then
            return false
        end
        if expectedToken ~= nil then
            return token == expectedToken
        end
        return true
    end

    local guard = {}

    function guard.Start(runFn)
        -- Always kill the previous run so loops never stack
        stop()

        active = true
        token += 1
        local myToken = token

        local function checkActive()
            return isRunning(myToken)
        end

        thread = task.spawn(function()
            if type(runFn) == "function" then
                local ok, err = pcall(runFn, checkActive, trackConn, trackObj, addCleanup, stop)
                if not ok then
                    warn("[NemoZ FeatureGuard] " .. key .. ": " .. tostring(err))
                    if token == myToken then
                        stop()
                    end
                end
            end
        end)
    end

    guard.Stop = stop
    guard.IsRunning = function()
        return isRunning()
    end

    function guard.Destroy()
        stop()
        if GlobalEnv.NemoZ_Guards[key] == guard then
            GlobalEnv.NemoZ_Guards[key] = nil
        end
        for i = #GlobalEnv.NemoZ_GlobalCleanups, 1, -1 do
            if GlobalEnv.NemoZ_GlobalCleanups[i] == guard.Destroy then
                table.remove(GlobalEnv.NemoZ_GlobalCleanups, i)
                break
            end
        end
    end

    GlobalEnv.NemoZ_Guards[key] = guard
    table.insert(GlobalEnv.NemoZ_GlobalCleanups, guard.Destroy)
    return guard
end

GlobalEnv.NemoZ_RunAllCleanups = function()
    for i = #GlobalEnv.NemoZ_GlobalCleanups, 1, -1 do
        local fn = GlobalEnv.NemoZ_GlobalCleanups[i]
        GlobalEnv.NemoZ_GlobalCleanups[i] = nil
        pcall(fn)
    end
    table.clear(GlobalEnv.NemoZ_Guards)
end

NemoZLibrary.FeatureGuard = FeatureGuard

-- ===== GIF support (lightweight) =====
-- Roblox ImageLabel cannot play .gif files, so a downloaded GIF is decoded in Lua, downscaled and
-- re-encoded as a few small PNG frames that are then flipped at a low frame rate.
local GIF_MAX_PIXELS = 250000        -- canvas limit (about 500x500); bigger GIFs are rejected
local GIF_MAX_DIM = 160              -- output frames are downscaled to at most this size
local GIF_MAX_DECODE_FRAMES = 120    -- frames walked while compositing
local GIF_MAX_OUT_FRAMES = 24        -- frames kept for playback
local GIF_HEAVY_BYTES = 3000000      -- heavier files fall back to a single static frame

local CRC_TABLE = nil
local function crc32(str)
    if not CRC_TABLE then
        CRC_TABLE = {}
        for n = 0, 255 do
            local c = n
            for _ = 1, 8 do
                if bit32.band(c, 1) == 1 then
                    c = bit32.bxor(0xEDB88320, bit32.rshift(c, 1))
                else
                    c = bit32.rshift(c, 1)
                end
            end
            CRC_TABLE[n] = c
        end
    end
    local crc = 0xFFFFFFFF
    local byte = string.byte
    for i = 1, #str do
        crc = bit32.bxor(CRC_TABLE[bit32.band(bit32.bxor(crc, byte(str, i)), 0xFF)], bit32.rshift(crc, 8))
    end
    return bit32.bxor(crc, 0xFFFFFFFF)
end

local function be32(n)
    return string.char(
        bit32.band(bit32.rshift(n, 24), 255),
        bit32.band(bit32.rshift(n, 16), 255),
        bit32.band(bit32.rshift(n, 8), 255),
        bit32.band(n, 255)
    )
end

local function pngChunk(kind, data)
    return be32(#data) .. kind .. data .. be32(crc32(kind .. data))
end

-- rgbaRows: array of row strings (each w*4 bytes). Uses uncompressed (stored) deflate blocks.
local function encodePng(w, h, rgbaRows)
    local rawParts = table.create(h)
    for y = 1, h do
        rawParts[y] = "\0" .. rgbaRows[y]
    end
    local raw = table.concat(rawParts)

    local a, b = 1, 0
    local byte = string.byte
    for i = 1, #raw do
        a = (a + byte(raw, i)) % 65521
        b = (b + a) % 65521
    end

    local z = {"\120\1"}
    local p, len = 1, #raw
    while p <= len do
        local n = math.min(65535, len - p + 1)
        local final = (p + n - 1 >= len) and 1 or 0
        local nlen = 65535 - n
        z[#z + 1] = string.char(final, n % 256, bit32.rshift(n, 8), nlen % 256, bit32.rshift(nlen, 8))
        z[#z + 1] = raw:sub(p, p + n - 1)
        p = p + n
    end
    z[#z + 1] = be32(b * 65536 + a)

    return "\137PNG\r\n\26\n"
        .. pngChunk("IHDR", be32(w) .. be32(h) .. string.char(8, 6, 0, 0, 0))
        .. pngChunk("IDAT", table.concat(z))
        .. pngChunk("IEND", "")
end

local function lzwDecode(data, minCode, total, tick)
    local byte = string.byte
    local clear = 2 ^ minCode
    local eoi = clear + 1
    local nextCode = eoi + 1
    local size = minCode + 1
    local mask = 2 ^ size - 1
    local prefix, suffix = {}, {}
    local out = table.create(total, 0)
    local outN = 0
    local bitBuf, bitCnt, dpos, dlen = 0, 0, 1, #data
    local prev, prevFirst = nil, 0
    local stack = {}
    local sinceYield = 0

    while outN < total do
        while bitCnt < size do
            if dpos > dlen then
                return out, outN
            end
            bitBuf = bit32.bor(bitBuf, bit32.lshift(byte(data, dpos), bitCnt))
            bitCnt += 8
            dpos += 1
        end
        local code = bit32.band(bitBuf, mask)
        bitBuf = bit32.rshift(bitBuf, size)
        bitCnt -= size

        if code == clear then
            size = minCode + 1
            mask = 2 ^ size - 1
            nextCode = eoi + 1
            prev = nil
        elseif code == eoi then
            break
        elseif prev == nil then
            outN += 1
            out[outN] = code
            prev, prevFirst = code, code
        else
            local c = code
            local sp = 0
            if c >= nextCode then
                sp += 1
                stack[sp] = prevFirst
                c = prev
            end
            while c >= clear do
                sp += 1
                stack[sp] = suffix[c]
                c = prefix[c]
            end
            sp += 1
            stack[sp] = c
            local first = c
            for i = sp, 1, -1 do
                if outN >= total then break end
                outN += 1
                out[outN] = stack[i]
            end
            if nextCode < 4096 then
                prefix[nextCode] = prev
                suffix[nextCode] = first
                nextCode += 1
                if nextCode > mask and size < 12 then
                    size += 1
                    mask = 2 ^ size - 1
                end
            end
            prev, prevFirst = code, first
            sinceYield += sp
            if sinceYield > 20000 then
                sinceYield = 0
                if tick() then return nil end
            end
        end
    end
    return out, outN
end

-- Returns {pngs = {...}, frameTime = seconds} or nil. shouldAbort() is polled between slices of work.
local function decodeGifToPng(bytes, shouldAbort)
    local byte, sub = string.byte, string.sub
    if #bytes < 14 then return nil end
    local sig = sub(bytes, 1, 6)
    if sig ~= "GIF87a" and sig ~= "GIF89a" then return nil end

    local W = byte(bytes, 7) + byte(bytes, 8) * 256
    local H = byte(bytes, 9) + byte(bytes, 10) * 256
    if W <= 0 or H <= 0 or W * H > GIF_MAX_PIXELS then return nil end

    local function tick()
        task.wait()
        return shouldAbort and shouldAbort() or false
    end

    local flags = byte(bytes, 11)
    local pos = 14
    local globalPal = nil
    if flags >= 128 then
        local n = 2 ^ (bit32.band(flags, 7) + 1)
        globalPal = {}
        for i = 0, n - 1 do
            globalPal[i] = byte(bytes, pos) * 65536 + byte(bytes, pos + 1) * 256 + byte(bytes, pos + 2)
            pos += 3
        end
    end
    local bodyStart = pos

    -- Pre-scan: count frames so we can choose a sampling stride
    local frameCount = 0
    do
        local p = bodyStart
        local len = #bytes
        while p <= len do
            local block = byte(bytes, p)
            p += 1
            if block == 0x21 then
                p += 1
                while true do
                    local sz = byte(bytes, p)
                    p += 1
                    if not sz or sz == 0 then break end
                    p += sz
                end
            elseif block == 0x2C then
                frameCount += 1
                local ip = byte(bytes, p + 8) or 0
                p += 9
                if ip >= 128 then
                    p += 3 * 2 ^ (bit32.band(ip, 7) + 1)
                end
                p += 1
                while true do
                    local sz = byte(bytes, p)
                    p += 1
                    if not sz or sz == 0 then break end
                    p += sz
                end
            else
                break
            end
        end
    end
    if frameCount == 0 then return nil end

    local maxDecode = GIF_MAX_DECODE_FRAMES
    if #bytes > GIF_HEAVY_BYTES then
        maxDecode = 1 -- too heavy: keep one stable static frame
    end
    local effective = math.min(frameCount, maxDecode)
    local stride = math.max(1, math.ceil(effective / GIF_MAX_OUT_FRAMES))
    local step = math.max(1, math.ceil(math.max(W, H) / GIF_MAX_DIM))
    local outW = math.ceil(W / step)
    local outH = math.ceil(H / step)

    local canvas = table.create(W * H, 0) -- 0 = transparent, else rgb + 2^24
    local pngs, totalDelay = {}, 0
    local gcDisposal, gcTransp, gcDelay = 0, nil, 10
    local decoded = 0
    local interlaceStarts = {0, 4, 2, 1}
    local interlaceSteps = {8, 8, 4, 2}
    pos = bodyStart
    local len = #bytes

    while pos <= len and decoded < effective do
        local block = byte(bytes, pos)
        pos += 1
        if block == 0x21 then
            local label = byte(bytes, pos)
            pos += 1
            if label == 0xF9 then
                local packed = byte(bytes, pos + 1) or 0
                gcDisposal = bit32.band(bit32.rshift(packed, 2), 7)
                gcDelay = (byte(bytes, pos + 2) or 0) + (byte(bytes, pos + 3) or 0) * 256
                gcTransp = (packed % 2 == 1) and byte(bytes, pos + 4) or nil
            end
            while true do
                local sz = byte(bytes, pos)
                pos += 1
                if not sz or sz == 0 then break end
                pos += sz
            end
        elseif block == 0x2C then
            local ix = byte(bytes, pos) + byte(bytes, pos + 1) * 256
            local iy = byte(bytes, pos + 2) + byte(bytes, pos + 3) * 256
            local iw = byte(bytes, pos + 4) + byte(bytes, pos + 5) * 256
            local ih = byte(bytes, pos + 6) + byte(bytes, pos + 7) * 256
            local ip = byte(bytes, pos + 8)
            pos += 9

            local pal = globalPal
            if ip >= 128 then
                pal = {}
                local n = 2 ^ (bit32.band(ip, 7) + 1)
                for i = 0, n - 1 do
                    pal[i] = byte(bytes, pos) * 65536 + byte(bytes, pos + 1) * 256 + byte(bytes, pos + 2)
                    pos += 3
                end
            end
            local interlaced = bit32.band(ip, 64) ~= 0
            local minCode = byte(bytes, pos)
            pos += 1

            local chunks = {}
            while true do
                local sz = byte(bytes, pos)
                pos += 1
                if not sz or sz == 0 then break end
                chunks[#chunks + 1] = sub(bytes, pos, pos + sz - 1)
                pos += sz
            end

            if not pal or not minCode or iw <= 0 or ih <= 0 then
                return (#pngs > 0) and {pngs = pngs, frameTime = 0.125} or nil
            end

            local indices, got = lzwDecode(table.concat(chunks), minCode, iw * ih, tick)
            if not indices then return nil end

            local prevCanvas = nil
            if gcDisposal == 3 then
                prevCanvas = table.clone(canvas)
            end

            -- Map decoded rows to real rows (handles interlacing)
            local rowMap = {}
            if interlaced then
                local r = 0
                for pass = 1, 4 do
                    local y = interlaceStarts[pass]
                    while y < ih do
                        rowMap[r] = y
                        r += 1
                        y += interlaceSteps[pass]
                    end
                end
            end

            for k = 0, got - 1 do
                local idx = indices[k + 1]
                if idx ~= gcTransp then
                    local row = k // iw
                    local col = k - row * iw
                    local realRow = interlaced and (rowMap[row] or row) or row
                    local cx, cy = ix + col, iy + realRow
                    if cx < W and cy < H then
                        local color = pal[idx]
                        if color then
                            canvas[cy * W + cx + 1] = color + 16777216
                        end
                    end
                end
                if k % 30000 == 29999 and tick() then return nil end
            end

            decoded += 1
            local delay = (gcDelay > 0 and gcDelay or 10) / 100
            totalDelay += delay

            if (decoded - 1) % stride == 0 and #pngs < GIF_MAX_OUT_FRAMES then
                local rows = table.create(outH)
                for oy = 0, outH - 1 do
                    local srcRow = math.min(oy * step, H - 1) * W
                    local px = table.create(outW)
                    for ox = 0, outW - 1 do
                        local v = canvas[srcRow + math.min(ox * step, W - 1) + 1]
                        if v == 0 then
                            px[ox + 1] = "\0\0\0\0"
                        else
                            px[ox + 1] = string.char(
                                bit32.band(bit32.rshift(v, 16), 255),
                                bit32.band(bit32.rshift(v, 8), 255),
                                bit32.band(v, 255),
                                255
                            )
                        end
                    end
                    rows[oy + 1] = table.concat(px)
                end
                pngs[#pngs + 1] = encodePng(outW, outH, rows)
                if tick() then return nil end
            end

            -- Apply this frame's disposal before the next one
            if gcDisposal == 2 then
                for yy = iy, math.min(iy + ih, H) - 1 do
                    for xx = ix, math.min(ix + iw, W) - 1 do
                        canvas[yy * W + xx + 1] = 0
                    end
                end
            elseif gcDisposal == 3 and prevCanvas then
                canvas = prevCanvas
            end
            gcDisposal, gcTransp, gcDelay = 0, nil, 10
        else
            break
        end
    end

    if #pngs == 0 then return nil end
    local frameTime = math.clamp(totalDelay / math.max(effective, 1) * stride, 0.083, 0.25)
    return {pngs = pngs, frameTime = frameTime}
end

local function getViewportSize()
    local camera = workspace.CurrentCamera
    if camera and camera.ViewportSize.X > 0 and camera.ViewportSize.Y > 0 then
        return camera.ViewportSize
    end
    return Vector2.new(1280, 720)
end

local function clampGuiPositionToScreen(pos, size)
    local vp = getViewportSize()
    local maxX = math.max(0, vp.X - size.X.Offset)
    local maxY = math.max(0, vp.Y - size.Y.Offset)
    local rawX = pos.X.Scale * vp.X + pos.X.Offset
    local rawY = pos.Y.Scale * vp.Y + pos.Y.Offset
    return UDim2.fromOffset(math.clamp(rawX, 0, maxX), math.clamp(rawY, 0, maxY))
end

function NemoZLibrary:CreateWindow(config)
    config = config or {}

    -- Session handling: a re-run of the script tears down the previous session first
    local env = (getgenv and getgenv()) or _G
    if type(env.NemoZ_Cleanup) == "function" then
        pcall(env.NemoZ_Cleanup)
    end
    env.NemoZ_SessionCounter = (env.NemoZ_SessionCounter or 0) + 1
    local SessionId = env.NemoZ_SessionCounter
    env.NemoZ_ActiveSessionId = SessionId

    local TrackedConnections = {}
    local function trackConnection(connection)
        table.insert(TrackedConnections, connection)
        return connection
    end
    local function isSessionStale()
        return env.NemoZ_ActiveSessionId ~= SessionId
    end
    -- Temp media written by writefile (images / GIF frames) is removed from earlier sessions
    local function cleanupTempMediaFiles()
        if type(listfiles) ~= "function" or type(delfile) ~= "function" then return end
        pcall(function()
            local okList, files = pcall(listfiles, "")
            if not okList or type(files) ~= "table" then
                okList, files = pcall(listfiles, ".")
            end
            if not okList or type(files) ~= "table" then return end
            for _, path in ipairs(files) do
                local fileName = tostring(path):match("([^/\\]+)$")
                if fileName and (fileName:match("^NemoZ_Img_") or fileName:match("^NemoZ_Gif_")) then
                    pcall(delfile, path)
                end
            end
        end)
    end
    cleanupTempMediaFiles()

    env.NemoZ_Cleanup = function()
        for _, connection in ipairs(TrackedConnections) do
            pcall(function() connection:Disconnect() end)
        end
        TrackedConnections = {}
        for _, guiName in ipairs({"NemoZ_MainOnlyMenu", "NemoZ_DeltaCustomMiniMenu", "NemoZ_FloatingGui", "NemoZ_IntroScreen", "NemoZ_TextEditorGui"}) do
            local old = TargetParent:FindFirstChild(guiName)
            if old then pcall(function() old:Destroy() end) end
        end
    end

    local Window = {
        TabButtons = {},
        TabNames = {},
        TabPages = {},
        TabSetters = {}
    }

    local Name = config.Name or "NemoZ Menu"

    local Theme = {
        Primary = DEFAULT_PRIMARY,
        Background = DEFAULT_BACKGROUND
    }
    Window.Theme = Theme

    local ThemeListeners = {}
    local IntroDone = false
    local MainWindow
    local HomePage
    local HomePickers = {}
    local Keybinds = {}
    local listeningBind = nil

    -- owner (optional): when that Instance is destroyed its listener is dropped on the next fire
    local function onTheme(callback, owner)
        table.insert(ThemeListeners, {fn = callback, owner = owner})
        callback()
    end

    local function fireTheme()
        local dead
        for index, entry in ipairs(ThemeListeners) do
            if entry.owner and not entry.owner.Parent then
                dead = dead or {}
                table.insert(dead, index)
            else
                pcall(entry.fn)
            end
        end
        if dead then
            for i = #dead, 1, -1 do
                table.remove(ThemeListeners, dead[i])
            end
        end
    end

    local function bindBg(obj, prop, amount)
        onTheme(function()
            obj[prop] = mix(Theme.Background, amount)
        end)
    end

    local function bindPrimary(obj, prop, amount)
        onTheme(function()
            obj[prop] = mix(Theme.Primary, amount)
        end)
    end

    local SaveHistoryEnabled = false
    local SavedElementStates = {}
    local SavedFloatingButtons = {}
    local FloatingButtonRegistry = {}
    local ElementSnapshots = {}
    local ElementIdCounts = {}
    local AllFloatingAuras = {}
    local historyLoaded = false
    local HomeMediaSource = ""
    local HOME_MEDIA_FLOAT_ID = "Home/MediaImage"

    local function saveConfig()
        pcall(function()
            local data = {
                Primary = toRGB(Theme.Primary),
                Background = toRGB(Theme.Background),
                SaveHistory = SaveHistoryEnabled,
                HomeMediaSource = HomeMediaSource
            }
            if SaveHistoryEnabled then
                data.ElementStates = SavedElementStates
                data.FloatingButtons = SavedFloatingButtons
            end
            writefile(CONFIG_FILE, HttpService:JSONEncode(data))
        end)
    end

    local function loadConfig(forceHistory)
        local ok, data = pcall(function()
            if isfile and isfile(CONFIG_FILE) then
                return HttpService:JSONDecode(readfile(CONFIG_FILE))
            end
            return nil
        end)
        if ok and type(data) == "table" then
            if type(data.Primary) == "table" and #data.Primary == 3 then
                Theme.Primary = fromRGBTable(data.Primary, Theme.Primary)
            end
            if type(data.Background) == "table" and #data.Background == 3 then
                Theme.Background = fromRGBTable(data.Background, Theme.Background)
            end
            -- Home media source is stored on its own key, independent of Save history
            if type(data.HomeMediaSource) == "string" then
                HomeMediaSource = data.HomeMediaSource
            end
            if not historyLoaded or forceHistory then
                historyLoaded = true
                SaveHistoryEnabled = data.SaveHistory == true
                if SaveHistoryEnabled then
                    SavedElementStates = type(data.ElementStates) == "table" and data.ElementStates or {}
                    SavedFloatingButtons = type(data.FloatingButtons) == "table" and data.FloatingButtons or {}
                else
                    SavedElementStates = {}
                    SavedFloatingButtons = {}
                end
            end
            return true
        end
        return false
    end
    
    local saveToken = 0
    local function scheduleSave()
        saveToken = saveToken + 1
        local token = saveToken
        task.delay(0.6, function()
            if token == saveToken and not isSessionStale() then
                saveConfig()
            end
        end)
    end

    loadConfig()

    local ElementLookup = {}

    local function canSaveOrRestoreElement(elementId, isHome)
        if isHome or not SaveHistoryEnabled or not elementId then
            return false
        end
        return true
    end

    local function recordElementState(elementId, value, isHome)
        if not canSaveOrRestoreElement(elementId, isHome) then
            return
        end
        SavedElementStates[elementId] = value
        scheduleSave()
    end

    local function applySavedElementState(elementId, isHome, applyFn)
        if not canSaveOrRestoreElement(elementId, isHome) then
            return
        end
        local savedVal = SavedElementStates[elementId]
        if savedVal ~= nil and applyFn then
            pcall(applyFn, savedVal)
        end
    end

    local function refreshFloatingButtonsForElement(elementId)
        local list = elementId and FloatingButtonRegistry[elementId]
        if not list then return end
        for i = #list, 1, -1 do
            local item = list[i]
            if item and item.Button and item.Button.Parent then
                if item.Refresh then
                    pcall(item.Refresh)
                end
            else
                table.remove(list, i)
            end
        end
    end

    local function hasLiveFloatingButton(elementId)
        local list = elementId and FloatingButtonRegistry[elementId]
        if not list then return false end
        for _, item in ipairs(list) do
            if item and item.Button and item.Button.Parent then
                return true
            end
        end
        return false
    end

    local function destroyAllFloatingButtons()
        local floatingGui = TargetParent:FindFirstChild("NemoZ_FloatingGui")
        if floatingGui then
            for _, child in ipairs(floatingGui:GetChildren()) do
                -- The Home media float is independent of Save history and is never removed here
                if child:IsA("GuiObject") and not child:GetAttribute("NemoZ_NoHistory") then
                    child:Destroy()
                end
            end
        end
        local keep = FloatingButtonRegistry[HOME_MEDIA_FLOAT_ID]
        FloatingButtonRegistry = {}
        if keep then
            FloatingButtonRegistry[HOME_MEDIA_FLOAT_ID] = keep
        end
    end

    -- Aura helpers must be declared before createCompactFloatingButton uses them
    local function addAura(parent, radius, extras, transparencies, owner)
        local gradients = {}
        for index = #extras, 1, -1 do
            local extra = extras[index]
            local layer = new("Frame", parent, {
                Name = "Aura" .. index,
                Size = UDim2.new(1, extra * 2, 1, extra * 2),
                Position = UDim2.new(0, -extra, 0, -extra),
                BackgroundColor3 = WHITE,
                BackgroundTransparency = transparencies[index],
                BorderSizePixel = 0,
                Active = false
            })
            round(layer, radius + extra)
            local gradient = new("UIGradient", layer, {Rotation = 45 + index * 20})
            onTheme(function()
                gradient.Color = ColorSequence.new({
                    ColorSequenceKeypoint.new(0, mix(Theme.Primary, 0.35)),
                    ColorSequenceKeypoint.new(0.5, Theme.Primary),
                    ColorSequenceKeypoint.new(1, mix(Theme.Primary, -0.35))
                })
            end, owner)
            table.insert(gradients, gradient)
        end
        return gradients
    end

    local function addImageAura(parent, radius, owner)
        local auraExtras = {4, 8}
        local auraTrans = {0.65, 0.86}
        local gradients = {}
        for index = #auraExtras, 1, -1 do
            local extra = auraExtras[index]
            local layer = new("Frame", parent, {
                Name = "ImageAura" .. index,
                Size = UDim2.new(1, extra * 2, 1, extra * 2),
                Position = UDim2.new(0, -extra, 0, -extra),
                BackgroundColor3 = WHITE,
                BackgroundTransparency = auraTrans[index],
                BorderSizePixel = 0,
                Active = false,
                ZIndex = 1
            })
            round(layer, radius + extra)
            local gradient = new("UIGradient", layer, {Rotation = 45 + index * 20})
            onTheme(function()
                gradient.Color = ColorSequence.new({
                    ColorSequenceKeypoint.new(0, mix(Theme.Primary, 0.35)),
                    ColorSequenceKeypoint.new(0.5, Theme.Primary),
                    ColorSequenceKeypoint.new(1, mix(Theme.Primary, -0.35))
                })
            end, owner)
            table.insert(gradients, gradient)
        end
        return gradients
    end
    
    -- ===== GIF playback helpers =====
    -- Small LRU: at most GIF_CACHE_LIMIT decoded GIFs are remembered, the least recently used goes first
    local GIF_CACHE_LIMIT = 8
    local GifCache = {}
    local GifCacheOrder = {}
    local function gifCacheTouch(url)
        for index, existing in ipairs(GifCacheOrder) do
            if existing == url then
                table.remove(GifCacheOrder, index)
                break
            end
        end
        table.insert(GifCacheOrder, url)
    end
    local function gifCacheGet(url)
        local meta = GifCache[url]
        if meta then
            gifCacheTouch(url)
        end
        return meta
    end
    local function gifCachePut(url, meta)
        GifCache[url] = meta
        gifCacheTouch(url)
        while #GifCacheOrder > GIF_CACHE_LIMIT do
            local oldest = table.remove(GifCacheOrder, 1)
            GifCache[oldest] = nil
        end
    end
    local GifTokens = setmetatable({}, {__mode = "k"})

    local function isGuiShown(obj)
        local cur = obj
        while cur and cur ~= game do
            if cur:IsA("GuiObject") and not cur.Visible then
                return false
            end
            if cur:IsA("ScreenGui") and not cur.Enabled then
                return false
            end
            cur = cur.Parent
        end
        return cur == game
    end

    local function stopGif(label)
        if label then
            GifTokens[label] = (GifTokens[label] or 0) + 1
        end
    end

    -- Flips the label through meta.frames at a low rate. Pauses while hidden; ends on token change,
    -- label destroyed, or session teardown.
    local function playGif(label, meta)
        stopGif(label)
        if not label or not meta or not meta.frames or #meta.frames < 2 then return end
        local token = GifTokens[label]
        local frames = meta.frames
        local frameTime = meta.frameTime or 0.125
        task.spawn(function()
            local index = 1
            while true do
                if isSessionStale() or GifTokens[label] ~= token or not label:IsDescendantOf(game) then
                    return
                end
                if isGuiShown(label) then
                    index = index % #frames + 1
                    label.Image = frames[index]
                    task.wait(frameTime)
                else
                    task.wait(0.3)
                end
            end
        end)
    end

    local function buildGifMeta(bytes, url)
        local result = decodeGifToPng(bytes, isSessionStale)
        if not result or #result.pngs == 0 then return nil end
        local hash = 0
        for idx = 1, #url do
            hash = (hash * 31 + string.byte(url, idx)) % 2147483647
        end
        local frames = {}
        for i, png in ipairs(result.pngs) do
            if isSessionStale() then return nil end
            local name = string.format("NemoZ_Gif_%08x_%d.png", hash, i)
            if not pcall(writefile, name, png) then return nil end
            local okAsset, uri = pcall(getcustomasset, name)
            if not okAsset or type(uri) ~= "string" or uri == "" then return nil end
            frames[i] = uri
        end
        return {frames = frames, frameTime = result.frameTime}
    end

    -- Static "Loading..." text shown only while an http(s) source is being fetched/decoded
    local LOADING_TIMEOUT = 30
    -- A usable link needs a scheme plus a host and no whitespace; anything else counts as invalid
    local function isHttpSource(src)
        local str = tostring(src or ""):match("^%s*(.-)%s*$")
        return str:lower():match("^https?://[^%s/?#]+%S*$") ~= nil
    end
    local function createLoadingLabel(parent)
        return new("TextLabel", parent, {
            Size = UDim2.new(1, 0, 1, 0),
            BackgroundTransparency = 1,
            Text = "Loading...",
            TextColor3 = Color3.fromRGB(215, 220, 230),
            TextStrokeTransparency = 0.6,
            Font = Enum.Font.GothamMedium,
            TextSize = 11,
            TextWrapped = true,
            Visible = false,
            ZIndex = 6
        })
    end

    -- Largest download accepted for a still image (protects weak devices)
    local IMAGE_MAX_BYTES = 12000000

    -- Identifies image data by its signature. Returns kind, payload (payload only differs for .ico,
    -- where an embedded PNG is extracted). webp / avif are written with their own extension; whether
    -- the engine can draw them is not guaranteed.
    local function sniffImageData(body)
        local head = body:sub(1, 12)
        if head:sub(1, 6) == "GIF87a" or head:sub(1, 6) == "GIF89a" then
            return "gif"
        end
        if head:sub(1, 8) == "\137PNG\r\n\26\n" then
            return "png"
        end
        if head:sub(1, 3) == "\255\216\255" then
            return "jpg" -- also covers .jfif / .pjpeg / .pjp
        end
        if head:sub(1, 4) == "RIFF" and head:sub(9, 12) == "WEBP" then
            return "webp"
        end
        if head:sub(5, 8) == "ftyp" then
            local brand = head:sub(9, 12)
            if brand == "avif" or brand == "avis" or brand == "mif1" then
                return "avif"
            end
        end
        if head:sub(1, 2) == "BM" then
            return "bmp"
        end
        if head:sub(1, 4) == "\0\0\1\0" then
            -- ICO: use the largest entry that stores a PNG
            local count = (body:byte(5) or 0) + (body:byte(6) or 0) * 256
            local bestData, bestSize = nil, -1
            for i = 0, math.min(count, 32) - 1 do
                local base = 7 + i * 16
                local size = (body:byte(base + 8) or 0) + (body:byte(base + 9) or 0) * 256
                    + (body:byte(base + 10) or 0) * 65536
                local offset = (body:byte(base + 12) or 0) + (body:byte(base + 13) or 0) * 256
                    + (body:byte(base + 14) or 0) * 65536
                local data = body:sub(offset + 1, offset + size)
                if size > bestSize and data:sub(1, 8) == "\137PNG\r\n\26\n" then
                    bestData, bestSize = data, size
                end
            end
            if bestData then
                return "png", bestData
            end
        end
        return nil
    end

    -- onFail (optional) runs once when a valid http(s) source could not be fetched/decoded.
    local function resolveImageConnection(rawInput, onResolved, onFail)
        if rawInput == nil then
            onResolved("")
            return
        end

        local str = tostring(rawInput):match("^%s*(.-)%s*$")
        if str == "" then
            onResolved("")
            return
        end

        if type(rawInput) == "number" or str:match("^%d+$") then
            onResolved("rbxassetid://" .. str)
            return
        end

        local lowered = str:lower()
        if lowered:match("^rbxassetid://%d+$")
            or lowered:match("^rbxasset://")
            or lowered:match("^rbxthumb://")
            or lowered:match("^rbxgameasset://") then
            onResolved(str)
            return
        end

        if isHttpSource(str) then
            local cachedGif = gifCacheGet(str)
            if cachedGif then
                onResolved(cachedGif.frames[1], cachedGif)
                return
            end
            onResolved("")

            local function fail()
                if not isSessionStale() and onFail then
                    onFail()
                end
            end

            local function process()
                if isSessionStale() then return end

                -- Candidates: the link as typed, then the same link without #fragment and without ?query
                -- (CDN / resize / quality / version parameters sometimes make the first request fail)
                local candidates = {str}
                local function addCandidate(url)
                    if url and url ~= "" then
                        for _, existing in ipairs(candidates) do
                            if existing == url then return end
                        end
                        table.insert(candidates, url)
                    end
                end
                local noFragment = str:match("^([^#]*)")
                addCandidate(noFragment)
                addCandidate(str:match("^([^%?#]*)"))

                local function fetch(candidateUrl)
                    local ok, body = pcall(function()
                        if game.HttpGet then
                            return game:HttpGet(candidateUrl)
                        end
                        local reqFn = (syn and syn.request) or (http and http.request) or request or http_request
                        if reqFn then
                            local res = reqFn({Url = candidateUrl, Method = "GET"})
                            if type(res) == "table" and res.StatusCode and (res.StatusCode < 200 or res.StatusCode >= 300) then
                                return nil
                            end
                            return type(res) == "table" and res.Body or nil
                        end
                        return nil
                    end)
                    if ok and type(body) == "string" and #body > 0 and #body <= IMAGE_MAX_BYTES then
                        return body
                    end
                    return nil
                end

                -- The real data signature decides the type, never the URL tail (.bin, .jfif, no extension...)
                local bytes, kind, chosenUrl, payload = nil, nil, str, nil
                for _, candidateUrl in ipairs(candidates) do
                    if isSessionStale() then return end
                    local body = fetch(candidateUrl)
                    if body then
                        local sniffedKind, sniffedPayload = sniffImageData(body)
                        if sniffedKind then
                            bytes, kind, chosenUrl, payload = body, sniffedKind, candidateUrl, sniffedPayload
                            break
                        end
                    end
                end

                if isSessionStale() then return end
                if not bytes or not (writefile and getcustomasset) then
                    fail()
                    return
                end

                if kind == "gif" then
                    local meta = buildGifMeta(bytes, chosenUrl)
                    if isSessionStale() then return end
                    if meta then
                        gifCachePut(str, meta)
                        onResolved(meta.frames[1], meta)
                    else
                        fail()
                    end
                    return
                end

                local hash = 0
                for idx = 1, #chosenUrl do
                    hash = (hash * 31 + string.byte(chosenUrl, idx)) % 2147483647
                end
                local fileName = string.format("NemoZ_Img_%08x.%s", hash, kind)
                local okWrite = pcall(writefile, fileName, payload or bytes)
                local okAsset, assetUri = false, nil
                if okWrite then
                    okAsset, assetUri = pcall(getcustomasset, fileName)
                end
                if isSessionStale() then return end
                if okWrite and okAsset and type(assetUri) == "string" and assetUri ~= "" then
                    onResolved(assetUri)
                else
                    fail()
                end
            end

            task.spawn(function()
                local okRun = pcall(process)
                if not okRun then
                    fail()
                end
            end)
            return
        end

        -- Wrong ID, missing/broken http(s):// or any other unusable text: leave the image empty
        onResolved("")
    end

    -- Large centered editor for the main CreateTextBox (independent from the small TextBox floating button)
    local function closeLargeTextEditor()
        local existing = TargetParent:FindFirstChild("NemoZ_TextEditorGui")
        if existing then
            existing:Destroy()
        end
    end

    local function openLargeTextEditor(titleText, initialText, onCommit, placeholderText)
        closeLargeTextEditor()

        local gui = new("ScreenGui", TargetParent, {
            Name = "NemoZ_TextEditorGui",
            IgnoreGuiInset = true,
            ResetOnSpawn = false,
            DisplayOrder = 97,
            ZIndexBehavior = Enum.ZIndexBehavior.Sibling
        })

        local box
        local committed = false
        local function commit()
            if committed then return end
            committed = true
            if onCommit and box then
                pcall(onCommit, box.Text)
            end
        end
        local function close()
            commit()
            if gui.Parent then
                gui:Destroy()
            end
        end

        -- Dark backdrop: highlights the writing area and closes the editor when tapped
        local backdrop = new("TextButton", gui, {
            Size = UDim2.new(1, 0, 1, 0),
            BackgroundColor3 = BLACK,
            BackgroundTransparency = 0.45,
            BorderSizePixel = 0,
            Text = "",
            AutoButtonColor = false,
            ZIndex = 1
        })
        backdrop.MouseButton1Click:Connect(close)

        local panel = new("Frame", gui, {
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.new(0.5, 0, 0.5, 0),
            Size = UDim2.new(0.9, 0, 0.6, 0),
            BackgroundColor3 = mix(Theme.Background, -0.2),
            BorderSizePixel = 0,
            Active = true,
            ZIndex = 2
        })
        -- Stays inside the viewport on any screen while growing very wide on large ones
        new("UISizeConstraint", panel, {
            MinSize = Vector2.new(240, 170),
            MaxSize = Vector2.new(760, 420)
        })
        round(panel, 14)
        new("UIStroke", panel, {
            Color = Theme.Primary,
            Thickness = 1.5,
            ApplyStrokeMode = Enum.ApplyStrokeMode.Border
        })

        new("TextLabel", panel, {
            Position = UDim2.new(0, 16, 0, 10),
            Size = UDim2.new(1, -120, 0, 24),
            BackgroundTransparency = 1,
            Text = tostring(titleText or "Text"),
            TextColor3 = WHITE,
            Font = Enum.Font.GothamBold,
            TextSize = 14,
            TextXAlignment = Enum.TextXAlignment.Left,
            TextTruncate = Enum.TextTruncate.AtEnd,
            ZIndex = 3
        })

        local doneButton = new("TextButton", panel, {
            AnchorPoint = Vector2.new(1, 0),
            Position = UDim2.new(1, -12, 0, 9),
            Size = UDim2.fromOffset(64, 26),
            BackgroundColor3 = Theme.Primary,
            BorderSizePixel = 0,
            Text = "Done",
            TextColor3 = WHITE,
            Font = Enum.Font.GothamBold,
            TextSize = 12,
            AutoButtonColor = false,
            ZIndex = 3
        })
        round(doneButton, 8)
        doneButton.MouseButton1Click:Connect(close)

        -- Long text wraps naturally; the ScrollingFrame scrolls vertically once it outgrows the panel
        local scroll = new("ScrollingFrame", panel, {
            Position = UDim2.new(0, 12, 0, 44),
            Size = UDim2.new(1, -24, 1, -56),
            BackgroundColor3 = mix(Theme.Background, -0.4),
            BorderSizePixel = 0,
            ScrollBarThickness = 4,
            ScrollingDirection = Enum.ScrollingDirection.Y,
            CanvasSize = UDim2.new(0, 0, 0, 0),
            AutomaticCanvasSize = Enum.AutomaticSize.Y,
            ClipsDescendants = true,
            ZIndex = 3
        })
        round(scroll, 10)

        box = new("TextBox", scroll, {
            Position = UDim2.new(0, 8, 0, 0),
            Size = UDim2.new(1, -16, 1, 0),
            AutomaticSize = Enum.AutomaticSize.Y,
            BackgroundTransparency = 1,
            Text = tostring(initialText or ""),
            -- Same hint text as the original CreateTextBox input
            PlaceholderText = tostring(placeholderText or ""),
            PlaceholderColor3 = MUTED,
            TextColor3 = WHITE,
            Font = Enum.Font.Gotham,
            TextSize = 14,
            -- MultiLine off: the mobile keyboard shows a confirm key (Done/Go) instead of a newline key.
            -- Long text still wraps at the frame width and scrolls vertically.
            MultiLine = false,
            TextWrapped = true,
            ClearTextOnFocus = false,
            TextXAlignment = Enum.TextXAlignment.Left,
            TextYAlignment = Enum.TextYAlignment.Top,
            ZIndex = 4
        })
        -- Confirm key / Enter: save and close
        box.FocusLost:Connect(function(enterPressed)
            if enterPressed then
                close()
            end
        end)
        new("UIPadding", box, {PaddingTop = UDim.new(0, 6), PaddingBottom = UDim.new(0, 6)})

        task.defer(function()
            if box.Parent then
                pcall(function() box:CaptureFocus() end)
            end
        end)
    end

    -- ===== Photo sources for dropdown rows =====
    -- Accepts: asset IDs / rbx* paths / http(s) links (handled later by resolveImageConnection),
    -- "avatar:<UserId|Name>", "userid:<id>", "player:<Name>", or a Player instance.
    local function avatarThumbnailUrl(userId)
        return string.format("rbxthumb://type=AvatarHeadShot&id=%d&w=150&h=150", userId)
    end

    local function findUserIdInServer(name)
        local lowered = string.lower(name)
        for _, plr in ipairs(Players:GetPlayers()) do
            if string.lower(plr.Name) == lowered or string.lower(plr.DisplayName) == lowered then
                return plr.UserId
            end
        end
        return nil
    end

    -- done(source | nil); may be called later when a name lookup needs the network. Never throws.
    local function resolvePhotoSource(photo, done)
        local ok = pcall(function()
            if photo == nil then
                done(nil)
                return
            end
            if typeof(photo) == "Instance" then
                if photo:IsA("Player") then
                    done(avatarThumbnailUrl(photo.UserId))
                else
                    done(nil)
                end
                return
            end
            if type(photo) == "number" then
                done(tostring(photo))
                return
            end
            if type(photo) ~= "string" then
                done(nil)
                return
            end

            local str = photo:match("^%s*(.-)%s*$")
            if str == "" then
                done(nil)
                return
            end

            local prefix, rest = str:match("^(%a+):(.+)$")
            prefix = prefix and string.lower(prefix)
            if prefix == "avatar" or prefix == "userid" or prefix == "player" then
                rest = rest:match("^%s*(.-)%s*$")
                local numericId = tonumber(rest)
                if numericId then
                    done(avatarThumbnailUrl(math.floor(numericId)))
                    return
                end
                local inServer = findUserIdInServer(rest)
                if inServer then
                    done(avatarThumbnailUrl(inServer))
                    return
                end
                -- Not in this server: ask Roblox safely, off the calling thread
                task.spawn(function()
                    local okLookup, userId = pcall(function()
                        return Players:GetUserIdFromNameAsync(rest)
                    end)
                    if isSessionStale() then return end
                    if okLookup and type(userId) == "number" then
                        pcall(done, avatarThumbnailUrl(userId))
                    else
                        pcall(done, nil)
                    end
                end)
                return
            end

            done(str)
        end)
        if not ok then
            pcall(done, nil)
        end
    end

    local function createCompactFloatingButton(spec)
        local labelText = spec.Label or "Action"
        local onTrigger = spec.OnTrigger
        local getActiveState = spec.GetActiveState
        local elementId = spec.ElementId
        local elementType = spec.ElementType or "Button"
        local isImageFloat = (elementType == "Image")
        local isButtonFloat = (elementType == "Button")
        local floatHover = false
        local imageAsset = ""
        if spec.Image ~= nil and tostring(spec.Image) ~= "" then
            imageAsset = (type(spec.Image) == "number" or tostring(spec.Image):match("^%d+$"))
                and ("rbxassetid://" .. tostring(spec.Image))
                or tostring(spec.Image)
        end
        
        local floatGui = TargetParent:FindFirstChild("NemoZ_FloatingGui") or new("ScreenGui", TargetParent, {
            Name = "NemoZ_FloatingGui",
            IgnoreGuiInset = true,
            ResetOnSpawn = false,
            DisplayOrder = 95
        })

        local initialPos = spec.Position
        if not initialPos then
            local count = #floatGui:GetChildren()
            initialPos = UDim2.fromOffset(110 + (count % 8) * 14, 160 + (count % 8) * 14)
        end
        
        local measuredWidth = 0
        pcall(function()
            measuredWidth = TextService:GetTextSize(labelText, 12, Enum.Font.GothamMedium, Vector2.new(150, 34)).X
        end)
        local BASE_FLOAT_HEIGHT = 34
        local IMAGE_FLOAT_MAX = 222
        local width = math.clamp(math.floor(measuredWidth + 22), 70, 114)
        local height = BASE_FLOAT_HEIGHT
        if isImageFloat then
            width, height = IMAGE_FLOAT_MAX, IMAGE_FLOAT_MAX
        end
        local buttonSize = UDim2.fromOffset(width, height)
        
        -- Root holder: carries position/size and the aura; the button/image sits on top of the aura
        local floatRoot = new("Frame", floatGui, {
            Size = buttonSize,
            Position = clampGuiPositionToScreen(initialPos, buttonSize),
            BackgroundTransparency = 1,
            BorderSizePixel = 0,
            ClipsDescendants = false
        })

        local floatAura = {}
        if isImageFloat then
            local ok, res = pcall(addImageAura, floatRoot, 10, floatRoot)
            if ok and type(res) == "table" then
                floatAura = res
            end
            if #floatAura == 0 then
                local okFallback, resFallback = pcall(addAura, floatRoot, 8, {4, 8}, {0.65, 0.86}, floatRoot)
                if okFallback and type(resFallback) == "table" then
                    floatAura = resFallback
                end
            end
        else
            local ok, res = pcall(addAura, floatRoot, 7, COMPONENT_EXTRAS, COMPONENT_TRANSPARENCY, floatRoot)
            if ok and type(res) == "table" then
                floatAura = res
            end
        end

        local auraRecord = {Root = floatRoot, Gradients = floatAura}
        table.insert(AllFloatingAuras, auraRecord)

        -- Declare everything first, then define the functions that use it, then create the objects
        local floatDragging = false
        local floatImage = nil
        local floatBtn = nil
        local hitTarget = nil
        local floatConns = {}
        local applyFloatSource = nil
        local applyFloatResolved = nil
        local floatLoading = false
        local floatLoadingLabel = nil
        local lastAppliedW, lastAppliedH = nil, nil

        local function inspectImageDimensions(imgObj)
            if not imgObj then
                return 0, 0, 1
            end
            local w, h = 0, 0
            -- ContentImageSize is the loaded image size; ImageRectSize is only a crop rectangle
            local okContent, content = pcall(function() return imgObj.ContentImageSize end)
            if okContent and typeof(content) == "Vector2" and content.X > 0 and content.Y > 0 then
                w, h = content.X, content.Y
            else
                local rect = imgObj.ImageRectSize
                if rect and rect.X > 0 and rect.Y > 0 then
                    w, h = rect.X, rect.Y
                end
            end
            local aspect = (w > 0 and h > 0) and (w / h) or 1
            return w, h, aspect
        end

        local function fitFloatingImageAspect()
            if not (isImageFloat and floatImage and floatImage.Parent and floatRoot and floatRoot.Parent) then return end

            local vp = getViewportSize()
            local maxW = math.max(1, math.min(IMAGE_FLOAT_MAX, vp.X - 16))
            local maxH = math.max(1, math.min(IMAGE_FLOAT_MAX, vp.Y - 16))
            local srcW, srcH, aspect = inspectImageDimensions(floatImage)

            local nextW, nextH = maxW, maxH
            if srcW > 0 and srcH > 0 then
                if aspect >= 1 then
                    nextW = maxW
                    nextH = math.clamp(math.floor(nextW / aspect + 0.5), 1, maxH)
                else
                    nextH = maxH
                    nextW = math.clamp(math.floor(nextH * aspect + 0.5), 1, maxW)
                end
            end

            -- Hidden only while there is no image source at all (size info may arrive later)
            floatRoot.Visible = (floatImage.Image ~= "") or floatLoading

            if lastAppliedW ~= nextW or lastAppliedH ~= nextH then
                lastAppliedW, lastAppliedH = nextW, nextH
                local nextSize = UDim2.fromOffset(nextW, nextH)
                floatRoot.Size = nextSize
                if not floatDragging then
                    floatRoot.Position = clampGuiPositionToScreen(floatRoot.Position, nextSize)
                end
            end

            floatImage.Size = UDim2.new(1, 0, 1, 0)
            floatImage.Position = UDim2.new(0, 0, 0, 0)
        end

        if isImageFloat then
            floatImage = new("ImageLabel", floatRoot, {
                Size = UDim2.new(1, 0, 1, 0),
                Position = UDim2.new(0, 0, 0, 0),
                BackgroundTransparency = 1,
                Image = "",
                ScaleType = Enum.ScaleType.Fit,
                ClipsDescendants = true,
                Active = true,
                ZIndex = 3
            })
            round(floatImage, 10)
            floatLoadingLabel = createLoadingLabel(floatImage)
            hitTarget = floatImage

            floatConns[#floatConns + 1] = floatImage:GetPropertyChangedSignal("ImageRectSize"):Connect(fitFloatingImageAspect)
            floatConns[#floatConns + 1] = floatImage:GetPropertyChangedSignal("Image"):Connect(function()
                task.defer(fitFloatingImageAspect)
            end)
            pcall(function()
                floatConns[#floatConns + 1] = floatImage:GetPropertyChangedSignal("ContentImageSize"):Connect(fitFloatingImageAspect)
            end)

            -- Also used by Home media to swap the picture of a live floating image
            local floatRequestId = 0
            applyFloatSource = function(src, gifMeta)
                if not (floatImage and floatImage.Parent and floatRoot and floatRoot.Parent) then return end
                floatRequestId += 1
                local myRequest = floatRequestId
                stopGif(floatImage)
                floatLoading = false
                floatLoadingLabel.Visible = false
                if isHttpSource(src) then
                    floatLoading = true
                    floatRoot.Visible = true
                    floatLoadingLabel.Visible = true
                    task.delay(LOADING_TIMEOUT, function()
                        if myRequest == floatRequestId and floatImage and floatImage.Parent then
                            floatLoading = false
                            floatLoadingLabel.Visible = false
                            fitFloatingImageAspect()
                        end
                    end)
                end
                if src == nil or tostring(src) == "" then
                    floatImage.Image = ""
                    floatRoot.Visible = false
                    return
                end
                resolveImageConnection(src, function(resolvedAsset, meta)
                    if myRequest ~= floatRequestId then return end
                    if floatImage and floatImage.Parent and floatRoot and floatRoot.Parent then
                        if resolvedAsset and resolvedAsset ~= "" then
                            floatLoading = false
                            floatLoadingLabel.Visible = false
                        end
                        floatImage.Image = resolvedAsset or ""
                        playGif(floatImage, meta or gifMeta)
                        fitFloatingImageAspect()
                        -- Fallback poll in case ContentImageSize has no change signal here
                        task.spawn(function()
                            -- Ends as soon as the image changes, the float is destroyed or the session ends
                            for _ = 1, 10 do
                                if isSessionStale() or myRequest ~= floatRequestId
                                    or not (floatImage and floatImage:IsDescendantOf(game)) then
                                    return
                                end
                                local w = inspectImageDimensions(floatImage)
                                if w > 0 then
                                    fitFloatingImageAspect()
                                    return
                                end
                                task.wait(0.5)
                            end
                        end)
                    end
                end, function()
                    if myRequest ~= floatRequestId then return end
                    floatRequestId += 1
                    floatLoading = false
                    floatLoadingLabel.Visible = false
                    if floatImage and floatImage.Parent then
                        floatImage.Image = ""
                        fitFloatingImageAspect()
                    end
                end)
            end
            -- Receives an already resolved asset + GIF meta (used to keep Home floats in sync)
            applyFloatResolved = function(asset, gifMeta)
                if not (floatImage and floatImage.Parent and floatRoot and floatRoot.Parent) then return end
                floatRequestId += 1 -- supersedes any pending raw-source resolution
                stopGif(floatImage)
                floatLoading = false
                floatLoadingLabel.Visible = false
                floatImage.Image = asset or ""
                playGif(floatImage, gifMeta)
                fitFloatingImageAspect()
            end
            applyFloatSource(spec.Image, spec.GifMeta)
        else
            floatBtn = new("TextButton", floatRoot, {
                Size = UDim2.new(1, 0, 1, 0),
                Text = labelText,
                TextColor3 = WHITE,
                Font = Enum.Font.GothamMedium,
                TextSize = 12,
                TextTruncate = Enum.TextTruncate.AtEnd,
                BorderSizePixel = 0,
                AutoButtonColor = false,
                Active = true,
                ClipsDescendants = false,
                ZIndex = 2
            })
            round(floatBtn, 7)
            hitTarget = floatBtn
        end

        local inlineBox = nil
        if elementType == "TextBox" and not isImageFloat then
            inlineBox = new("TextBox", floatRoot, {
                Size = UDim2.new(1, -12, 1, 0),
                Position = UDim2.new(0, 6, 0, 0),
                BackgroundTransparency = 1,
                BorderSizePixel = 0,
                Text = "",
                PlaceholderText = "",
                TextColor3 = WHITE,
                Font = Enum.Font.GothamMedium,
                TextSize = 12,
                TextXAlignment = Enum.TextXAlignment.Center,
                ClearTextOnFocus = false,
                Visible = false,
                ZIndex = 5
            })
        end
        
        local stroke = nil
        if not isImageFloat and hitTarget then
            stroke = new("UIStroke", hitTarget, {
                Thickness = 1.3,
                ApplyStrokeMode = Enum.ApplyStrokeMode.Border
            })
        end

        local deleteBar = new("Frame", hitTarget or floatRoot, {
            Size = UDim2.new(0, 0, 0, 4),
            Position = UDim2.new(0, 4, 1, -6),
            BackgroundColor3 = Color3.fromRGB(255, 75, 75),
            BorderSizePixel = 0,
            Visible = false,
            ZIndex = 6
        })
        roundFull(deleteBar)

        local isEditingText = false
        local currentTypedText = ""

        local function resizeFloatToContent(textToMeasure)
            if isImageFloat then
                fitFloatingImageAspect()
                return
            end
            if not floatRoot or not floatRoot.Parent then return end
            local displayStr = (textToMeasure and textToMeasure ~= "") and textToMeasure or labelText
            local measuredX = 0
            pcall(function()
                measuredX = TextService:GetTextSize(
                    displayStr,
                    12,
                    Enum.Font.GothamMedium,
                    Vector2.new(400, height)
                ).X
            end)
            local nextWidth = math.max(70, math.floor(measuredX + 24))
            local nextSize = UDim2.fromOffset(nextWidth, height)
            floatRoot.Size = nextSize
            floatRoot.Position = clampGuiPositionToScreen(floatRoot.Position, nextSize)
        end
        
        local function syncTextBoxDisplay(newText, editing)
            if elementType ~= "TextBox" then return end
            if newText ~= nil then
                currentTypedText = tostring(newText)
            end
            if editing ~= nil then
                isEditingText = editing
            end

            if isEditingText then
                if floatBtn then floatBtn.Text = "" end
                if inlineBox then
                    inlineBox.Visible = true
                    inlineBox.Text = currentTypedText
                end
                resizeFloatToContent(currentTypedText)
            else
                if inlineBox then
                    inlineBox.Visible = false
                end
                if currentTypedText ~= "" then
                    if floatBtn then floatBtn.Text = currentTypedText end
                    resizeFloatToContent(currentTypedText)
                else
                    if floatBtn then floatBtn.Text = labelText end
                    resizeFloatToContent(labelText)
                end
            end
        end

        local function beginInlineTextEdit()
            if elementType ~= "TextBox" or not inlineBox then return end
            if elementId and ElementSnapshots[elementId] then
                local ok, snapVal = pcall(ElementSnapshots[elementId])
                if ok and type(snapVal) == "string" then
                    currentTypedText = snapVal
                end
            end
            syncTextBoxDisplay(currentTypedText, true)
            task.defer(function()
                if inlineBox and inlineBox.Parent then
                    pcall(function() inlineBox:CaptureFocus() end)
                end
            end)
        end

        if inlineBox then
            inlineBox:GetPropertyChangedSignal("Text"):Connect(function()
                if not isEditingText then return end
                currentTypedText = inlineBox.Text
                resizeFloatToContent(currentTypedText)
            end)

            inlineBox.FocusLost:Connect(function(enterPressed)
                local finalText = inlineBox.Text
                syncTextBoxDisplay(finalText, false)
                if onTrigger then
                    pcall(onTrigger, finalText, enterPressed)
                end
                refreshFloatingButtonsForElement(elementId)
            end)
        end

        local function refreshAppearance()
            if not floatRoot.Parent then return end
            local isOn = getActiveState and getActiveState() or false
            if isImageFloat then
                if floatBtn then
                    floatBtn.BackgroundTransparency = 1
                end
                if stroke then
                    stroke.Color = mix(Theme.Primary, 0.35)
                    stroke.Thickness = 1.6
                end
            elseif floatBtn then
                if isButtonFloat and floatHover then
                    -- Color Fill hover: base turns to the accent color and the border brightens
                    floatBtn.BackgroundColor3 = Theme.Primary
                    if stroke then
                        stroke.Color = mix(Theme.Primary, 0.45)
                        stroke.Thickness = 1.8
                    end
                else
                    floatBtn.BackgroundColor3 = isOn and Theme.Primary or mix(Theme.Background, -0.2)
                    if stroke then
                        stroke.Color = isOn and mix(Theme.Primary, 0.25) or mix(Theme.Background, 0.18)
                        stroke.Thickness = 1.3
                    end
                end
            end
            if elementType == "TextBox" and not isEditingText then
                if elementId and ElementSnapshots[elementId] then
                    local ok, snapVal = pcall(ElementSnapshots[elementId])
                    if ok and type(snapVal) == "string" then
                        currentTypedText = snapVal
                    end
                end
                syncTextBoxDisplay(currentTypedText, false)
            end
        end
        onTheme(refreshAppearance, floatRoot)
        
        -- Click confirmation (Button floats only): a rounded aura starts just outside the border,
        -- shrinks into the button and fades, with a short border flash. The temporary layer is destroyed.
        local function playFloatClickAura()
            if not floatRoot.Parent then return end
            local ring = new("Frame", floatRoot, {
                Size = UDim2.new(1, 14, 1, 14),
                Position = UDim2.new(0, -7, 0, -7),
                BackgroundTransparency = 1,
                BorderSizePixel = 0,
                Active = false,
                ZIndex = 8
            })
            round(ring, 12)
            local ringStroke = new("UIStroke", ring, {
                Color = mix(Theme.Primary, 0.35),
                Thickness = 3,
                Transparency = 0.1,
                ApplyStrokeMode = Enum.ApplyStrokeMode.Border
            })
            local info = TweenInfo.new(0.28, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
            TweenService:Create(ring, info, {
                Size = UDim2.new(1, -6, 1, -6),
                Position = UDim2.new(0, 3, 0, 3)
            }):Play()
            TweenService:Create(ringStroke, info, {Transparency = 1}):Play()
            if stroke then
                stroke.Thickness = 2.6
                tween(stroke, 0.3, {Thickness = floatHover and 1.8 or 1.3})
            end
            task.delay(0.32, function()
                if ring.Parent then
                    ring:Destroy()
                end
            end)
        end

        local function snapshot()
            return {
                ElementId = elementId,
                ElementType = elementType,
                Label = labelText,
                -- Save the raw source, not the temp file path (those files are deleted on the next start)
                Image = spec.Source or spec.Image,
                X = floatRoot.Position.X.Offset,
                Y = floatRoot.Position.Y.Offset
            }
        end

        if spec.NoSave then
            floatRoot:SetAttribute("NemoZ_NoHistory", true)
        end

        if SaveHistoryEnabled and elementId and not spec.NoSave then
            SavedFloatingButtons[elementId] = snapshot()
            scheduleSave()
        end

        local movedPastThreshold = false
        local dragStartPos, startBtnPos
        local deleteToken = 0
        local deleting = false
        local destroyedByHold = false

        local function cancelDeleteCountdown()
            deleting = false
            deleteToken += 1
            deleteBar.Visible = false
            deleteBar.Size = UDim2.new(0, 0, 0, 4)
        end

        local function saveFloatingPosition()
            if SaveHistoryEnabled and elementId and SavedFloatingButtons[elementId] then
                SavedFloatingButtons[elementId].X = floatRoot.Position.X.Offset
                SavedFloatingButtons[elementId].Y = floatRoot.Position.Y.Offset
                scheduleSave()
            end
        end

        if hitTarget then
            hitTarget.InputBegan:Connect(function(input)
                if not isPointer(input) then return end
                floatDragging = true
                movedPastThreshold = false
                dragStartPos = input.Position
                startBtnPos = floatRoot.Position

                deleting = true
                deleteToken += 1
                local currentToken = deleteToken
                local startTime = os.clock()
                deleteBar.Visible = true
                deleteBar.Size = UDim2.new(0, 0, 0, 4)

                task.spawn(function()
                    while deleting and currentToken == deleteToken and not movedPastThreshold and floatRoot.Parent and not isSessionStale() do
                        local ratio = math.clamp((os.clock() - startTime) / 5, 0, 1)
                        local barMaxW = math.max((hitTarget and hitTarget.AbsoluteSize.X or floatRoot.AbsoluteSize.X) - 8, 0)
                        deleteBar.Size = UDim2.new(0, math.floor(ratio * barMaxW), 0, 4)
                        if ratio >= 1 then
                            deleting = false
                            floatDragging = false
                            if elementId then
                                if SavedFloatingButtons[elementId] then
                                    SavedFloatingButtons[elementId] = nil
                                    scheduleSave()
                                end
                                local regList = FloatingButtonRegistry[elementId]
                                if regList then
                                    for i = #regList, 1, -1 do
                                        if regList[i] and regList[i].Button == floatRoot then
                                            table.remove(regList, i)
                                        end
                                    end
                                    if #regList == 0 then
                                        FloatingButtonRegistry[elementId] = nil
                                    end
                                end
                            end
                            destroyedByHold = true
                            floatRoot:Destroy()
                            break
                        end
                        RunService.RenderStepped:Wait()
                    end
                end)
            end)
        end

        floatConns[#floatConns + 1] = trackConnection(UserInputService.InputChanged:Connect(function(input)
            if isSessionStale() then return end
            if destroyedByHold or not floatRoot.Parent then return end
            if not (floatDragging and dragStartPos and isMove(input)) then return end
            local delta = input.Position - dragStartPos
            if delta.Magnitude > 8 then
                movedPastThreshold = true
                cancelDeleteCountdown()
            end
            if movedPastThreshold then
                local nextPos = UDim2.fromOffset(startBtnPos.X.Offset + delta.X, startBtnPos.Y.Offset + delta.Y)
                floatRoot.Position = clampGuiPositionToScreen(nextPos, floatRoot.Size)
            end
        end))

        floatConns[#floatConns + 1] = trackConnection(UserInputService.InputEnded:Connect(function(input)
            if isSessionStale() then return end
            if destroyedByHold or not floatRoot.Parent then return end
            if not isPointer(input) then return end
            if floatDragging then
                local shouldTriggerClick = not movedPastThreshold and deleting
                floatDragging = false
                cancelDeleteCountdown()
                if floatRoot.Parent then
                    saveFloatingPosition()
                end
                if shouldTriggerClick then
                    if elementType == "TextBox" then
                        beginInlineTextEdit()
                    elseif onTrigger then
                        if isButtonFloat then
                            playFloatClickAura()
                        end
                        pcall(onTrigger)
                        refreshFloatingButtonsForElement(elementId)
                    end
                end
            end
        end))
        
        
        -- Release everything this floating button owns when it is destroyed (hold-delete, Save history off, re-run)
        floatRoot.Destroying:Connect(function()
            for _, conn in ipairs(floatConns) do
                pcall(function() conn:Disconnect() end)
            end
            for i = #AllFloatingAuras, 1, -1 do
                if AllFloatingAuras[i] == auraRecord then
                    table.remove(AllFloatingAuras, i)
                    break
                end
            end
        end)

        if isButtonFloat and floatBtn then
            floatBtn.MouseEnter:Connect(function()
                if floatDragging then return end
                floatHover = true
                tween(floatBtn, 0.18, {BackgroundColor3 = Theme.Primary})
                tween(stroke, 0.18, {Color = mix(Theme.Primary, 0.45), Thickness = 1.8})
            end)
            floatBtn.MouseLeave:Connect(function()
                floatHover = false
                local isOn = getActiveState and getActiveState() or false
                tween(floatBtn, 0.2, {BackgroundColor3 = isOn and Theme.Primary or mix(Theme.Background, -0.2)})
                tween(stroke, 0.2, {
                    Color = isOn and mix(Theme.Primary, 0.25) or mix(Theme.Background, 0.18),
                    Thickness = 1.3
                })
            end)
        end

        local record = {
            Button = floatRoot,
            Refresh = refreshAppearance,
            Snapshot = snapshot,
            SetImage = applyFloatSource,
            SetResolved = applyFloatResolved
        }

        if elementId then
            FloatingButtonRegistry[elementId] = FloatingButtonRegistry[elementId] or {}
            table.insert(FloatingButtonRegistry[elementId], record)
        end

        refreshAppearance()
        return record
    end

    -- Hold 5 seconds on a non-Home Button/Toggle to create a floating button.
    -- Returns a function that reports whether the last press created one (to ignore the click).
    local function attachFiveSecondHoldToCreateFloat(sourceButton, labelText, isHome, onCreateFloat)
        if isHome or not sourceButton then
            return function()
                return false
            end
        end

        local holdBar = new("Frame", sourceButton, {
            Size = UDim2.new(0, 0, 0, 4),
            Position = UDim2.new(0, 6, 1, -6),
            BackgroundColor3 = Theme.Primary,
            BorderSizePixel = 0,
            ZIndex = 12,
            Visible = false
        })
        roundFull(holdBar)
        bindPrimary(holdBar, "BackgroundColor3", 0.25)

        local holding = false
        local createdFromHold = false
        local holdToken = 0
        local pressStartPos = nil
        local moveConn = nil

        local function stopHold()
            holding = false
            holdToken += 1
            pressStartPos = nil
            if moveConn then
                moveConn:Disconnect()
                moveConn = nil
            end
            holdBar.Visible = false
            holdBar.Size = UDim2.new(0, 0, 0, 4)
        end

        sourceButton.InputBegan:Connect(function(input)
            if not isPointer(input) then return end
            holding = true
            createdFromHold = false
            -- Scrolling or a sliding finger cancels the hold (same 8px threshold as floating buttons)
            pressStartPos = input.Position
            if moveConn then
                moveConn:Disconnect()
            end
            moveConn = trackConnection(UserInputService.InputChanged:Connect(function(moveInput)
                if isSessionStale() then
                    stopHold()
                    return
                end
                if holding and pressStartPos and isMove(moveInput)
                    and (moveInput.Position - pressStartPos).Magnitude > 8 then
                    stopHold()
                end
            end))
            holdToken += 1
            local currentToken = holdToken
            local startClock = os.clock()
            holdBar.Visible = true
            holdBar.Size = UDim2.new(0, 0, 0, 4)

            task.spawn(function()
                while holding and currentToken == holdToken and sourceButton and sourceButton.Parent and not isSessionStale() do
                    local ratio = math.clamp((os.clock() - startClock) / 5, 0, 1)
                    holdBar.Size = UDim2.new(0, math.floor(ratio * math.max(sourceButton.AbsoluteSize.X - 12, 0)), 0, 4)
                    if ratio >= 1 then
                        createdFromHold = true
                        stopHold()
                        if onCreateFloat then
                            pcall(onCreateFloat, labelText)
                        end
                        break
                    end
                    RunService.RenderStepped:Wait()
                end
                if holding and not (sourceButton and sourceButton.Parent) then
                    stopHold()
                end
            end)
            end)

        sourceButton.InputEnded:Connect(function(input)
            if isPointer(input) then
                stopHold()
            end
        end)
        sourceButton.MouseLeave:Connect(stopHold)

        -- Reading the flag consumes it, so a stale value can never swallow a later click
        return function()
            local wasCreated = createdFromHold
            createdFromHold = false
            return wasCreated
        end
    end

    local function restoreSavedFloatingButtons(elementLookup)
        if not SaveHistoryEnabled or type(SavedFloatingButtons) ~= "table" then return end
        for elementId, info in pairs(SavedFloatingButtons) do
            local entry = elementLookup[elementId]
            if type(info) == "table" and entry and not hasLiveFloatingButton(elementId) then
                createCompactFloatingButton({
                    ElementId = elementId,
                    ElementType = info.ElementType or entry.Type,
                    Label = info.Label or entry.Label,
                    Image = info.Image or entry.Image,
                    Position = UDim2.fromOffset(tonumber(info.X) or 110, tonumber(info.Y) or 160),
                    OnTrigger = entry.OnTrigger,
                    GetActiveState = entry.GetActiveState
                })
            end
        end
    end

    local function createFloatingFromEntry(elementId, entry)
        if hasLiveFloatingButton(elementId) then return end
        createCompactFloatingButton({
            ElementId = elementId,
            ElementType = entry.Type,
            Label = entry.Label,
            Image = entry.Image,
            Source = entry.Source,
            NoSave = entry.NoSave,
            GifMeta = entry.GifMeta,
            OnTrigger = entry.OnTrigger,
            GetActiveState = entry.GetActiveState
        })
    end
    
    -- Registers a Button/Toggle outside Home so saved floating buttons can be rebuilt for it.
    local function registerFloatingSource(elementId, entry)
        ElementLookup[elementId] = entry
        restoreSavedFloatingButtons({[elementId] = entry})
    end

    -- Called when Save history is switched on: capture the current state of everything outside Home.
    local function snapshotAllHistory()
        for elementId, getter in pairs(ElementSnapshots) do
            local ok, value = pcall(getter)
            if ok and value ~= nil then
                SavedElementStates[elementId] = value
            end
        end
        for elementId, list in pairs(FloatingButtonRegistry) do
            for _, item in ipairs(list) do
                if elementId ~= HOME_MEDIA_FLOAT_ID and item.Button and item.Button.Parent and item.Snapshot then
                    SavedFloatingButtons[elementId] = item.Snapshot()
                    break
                end
            end
        end
    end

    local function addStroke(parent, thickness, amount)
        local stroke = new("UIStroke", parent, {
            Thickness = thickness or 1.5,
            ApplyStrokeMode = Enum.ApplyStrokeMode.Border
        })
        bindBg(stroke, "Color", amount or 0.18)
        return stroke
    end

    local function makeSection(parent, text)
        local section = new("Frame", parent, {
            Size = UDim2.new(0.9, 0, 0, 28),
            BackgroundTransparency = 1,
            BorderSizePixel = 0
        })
        local label = new("TextLabel", section, {
            Size = UDim2.new(1, 0, 0, 22),
            BackgroundTransparency = 1,
            Text = text,
            Font = Enum.Font.GothamBold,
            TextSize = 13,
            TextXAlignment = Enum.TextXAlignment.Left
        })
        bindPrimary(label, "TextColor3", 0.5)
        local line = new("Frame", section, {
            Size = UDim2.new(1, 0, 0, 2),
            Position = UDim2.new(0, 0, 1, -3),
            BorderSizePixel = 0
        })
        round(line, 1)
        bindPrimary(line, "BackgroundColor3", 0)
        return section
    end

    local function parseColor(text)
        if type(text) ~= "string" then return nil end
        local s = text:gsub("%s+", "")
        if s == "" then return nil end

        local r, g, b = s:match("^(%d+)[,;](%d+)[,;](%d+)$")
        if r then
            r, g, b = tonumber(r), tonumber(g), tonumber(b)
            if r <= 255 and g <= 255 and b <= 255 then
                return Color3.fromRGB(r, g, b)
            end
            return nil
        end

        local hasHash = s:sub(1, 1) == "#"
        s = s:gsub("^#", "")
        s = s:gsub("^0[xX]", "")

        if #s == 3 and s:match("^%x%x%x$") then
            s = s:sub(1, 1):rep(2) .. s:sub(2, 2):rep(2) .. s:sub(3, 3):rep(2)
        end
        if #s == 6 and s:match("^%x+$") then
            local n = tonumber(s, 16)
            return Color3.fromRGB(math.floor(n / 65536) % 256, math.floor(n / 256) % 256, n % 256)
        end
        if not hasHash and s:match("^%d+$") then
            local n = tonumber(s)
            if n and n <= 0xFFFFFF then
                return Color3.fromRGB(math.floor(n / 65536) % 256, math.floor(n / 256) % 256, n % 256)
            end
        end
        return nil
    end

    local function addPressFx(button, pressedScale)
        pressedScale = pressedScale or 0.97
        local scale = new("UIScale", button, {Scale = 1})
        local pressed = false
        button.InputBegan:Connect(function(input)
            if isPointer(input) then
                pressed = true
                TweenService:Create(scale, TweenInfo.new(0.08, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {Scale = pressedScale}):Play()
            end
        end)
        local function release()
            if pressed then
                pressed = false
                TweenService:Create(scale, TweenInfo.new(0.16, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {Scale = 1}):Play()
            end
        end
        button.InputEnded:Connect(function(input)
            if isPointer(input) then release() end
        end)
        button.MouseLeave:Connect(release)
    end

    -- Color code input (HEX #RGB / #RRGGBB with or without #, "r,g,b", or a decimal number)
    local function createHexBox(parent, position, size, initialColor, getColor, onSubmit)
        local box = new("TextBox", parent, {
            Position = position,
            Size = size,
            BackgroundColor3 = BLACK,
            BackgroundTransparency = 0.65,
            BorderSizePixel = 0,
            Text = toHex(initialColor),
            PlaceholderText = "#RRGGBB",
            PlaceholderColor3 = MUTED,
            TextColor3 = MUTED,
            Font = Enum.Font.GothamMedium,
            TextSize = 12,
            ClearTextOnFocus = false,
            TextXAlignment = Enum.TextXAlignment.Center,
            ZIndex = 3
        })
        round(box, 6)
        local stroke = new("UIStroke", box, {
            Color = WHITE,
            Thickness = 1,
            Transparency = 1,
            ApplyStrokeMode = Enum.ApplyStrokeMode.Border
        })
        box.Focused:Connect(function()
            box.TextColor3 = WHITE
            tween(stroke, 0.12, {Transparency = 0.55})
            pcall(function()
                box.SelectionStart = 1
                box.CursorPosition = #box.Text + 1
            end)
        end)
        box.FocusLost:Connect(function()
            box.TextColor3 = MUTED
            tween(stroke, 0.12, {Transparency = 1})
            local color = parseColor(box.Text)
            if color then
                onSubmit(color)
                box.Text = toHex(color)
            else
                box.Text = toHex(getColor())
            end
        end)
        return box
    end

    -- HSV color picker: 2D SV area + horizontal Hue slider
    local function createHSVPicker(parent, position, size, initialColor, onChange, scroller)
        local HUE_H, GAP = 24, 10
        local KNOB = 22

        local root = new("Frame", parent, {
            Position = position,
            Size = size,
            BackgroundTransparency = 1,
            BorderSizePixel = 0
        })

        local h, s, v = initialColor:ToHSV()

        -- SV area: X = Saturation, Y = Value
        local area = new("Frame", root, {
            Size = UDim2.new(1, 0, 1, -(HUE_H + GAP)),
            BackgroundColor3 = Color3.fromHSV(h, 1, 1),
            BorderSizePixel = 0,
            Active = true,
            ClipsDescendants = true
        })
        round(area, 10)

        local whiteOverlay = new("Frame", area, {
            Size = UDim2.new(1, 0, 1, 0),
            BackgroundColor3 = WHITE,
            BorderSizePixel = 0,
            Active = false
        })
        new("UIGradient", whiteOverlay, {Transparency = NumberSequence.new(0, 1)})

        local blackOverlay = new("Frame", area, {
            Size = UDim2.new(1, 0, 1, 0),
            BackgroundColor3 = BLACK,
            BorderSizePixel = 0,
            Active = false
        })
        new("UIGradient", blackOverlay, {Rotation = 90, Transparency = NumberSequence.new(1, 0)})

        local cursor = new("Frame", area, {
            AnchorPoint = Vector2.new(0.5, 0.5),
            Size = UDim2.new(0, 20, 0, 20),
            BackgroundTransparency = 1,
            BorderSizePixel = 0,
            ZIndex = 5,
            Active = false
        })
        roundFull(cursor)
        new("UIStroke", cursor, {
            Color = WHITE,
            Thickness = 2.5,
            ApplyStrokeMode = Enum.ApplyStrokeMode.Border
        })

        -- Horizontal Hue slider
        local hueHolder = new("Frame", root, {
            Position = UDim2.new(0, 0, 1, -HUE_H),
            Size = UDim2.new(1, 0, 0, HUE_H),
            BackgroundTransparency = 1,
            BorderSizePixel = 0,
            Active = true
        })
        local rail = new("Frame", hueHolder, {
            Position = UDim2.new(0, KNOB / 2, 0, 0),
            Size = UDim2.new(1, -KNOB, 1, 0),
            BackgroundTransparency = 1,
            BorderSizePixel = 0,
            Active = false
        })
        local track = new("Frame", rail, {
            Position = UDim2.new(0, 0, 0.5, -6),
            Size = UDim2.new(1, 0, 0, 12),
            BackgroundColor3 = WHITE,
            BorderSizePixel = 0,
            Active = false
        })
        roundFull(track)
        new("UIGradient", track, {Color = HUE_SEQUENCE})

        local knob = new("Frame", rail, {
            AnchorPoint = Vector2.new(0.5, 0.5),
            Size = UDim2.new(0, KNOB, 0, KNOB),
            BackgroundColor3 = Color3.fromHSV(h, 1, 1),
            BorderSizePixel = 0,
            ZIndex = 5,
            Active = false
        })
        roundFull(knob)
        new("UIStroke", knob, {
            Color = WHITE,
            Thickness = 2.5,
            ApplyStrokeMode = Enum.ApplyStrokeMode.Border
        })

        local function visual()
            local hueColor = Color3.fromHSV(h, 1, 1)
            area.BackgroundColor3 = hueColor
            knob.BackgroundColor3 = hueColor
            cursor.Position = UDim2.new(s, 0, 1 - v, 0)
            knob.Position = UDim2.new(h, 0, 0.5, 0)
        end

        local function emit()
            onChange(Color3.fromHSV(h, s, v))
        end

        local mode, lastPos, dirty, renderConn = nil, nil, false, nil

        local function process()
            if not mode or not dirty or not lastPos then return end
            dirty = false
            local inset = GuiService:GetGuiInset()
            if mode == "sv" then
                local p, sz = area.AbsolutePosition, area.AbsoluteSize
                s = math.clamp((lastPos.X - p.X) / math.max(sz.X, 1), 0, 1)
                v = 1 - math.clamp((lastPos.Y + inset.Y - p.Y) / math.max(sz.Y, 1), 0, 1)
            else
                local p, sz = rail.AbsolutePosition, rail.AbsoluteSize
                h = math.clamp((lastPos.X - p.X) / math.max(sz.X, 1), 0, 1)
            end
            visual()
            emit()
        end

        local function stop()
            mode = nil
            if renderConn then
                renderConn:Disconnect()
                renderConn = nil
            end
            if scroller then scroller.ScrollingEnabled = true end
        end

        local function start(newMode, pos)
            if isSessionStale() then return end
            mode = newMode
            lastPos = pos
            dirty = true
            if scroller then scroller.ScrollingEnabled = false end
            process()
            if not renderConn then
                renderConn = trackConnection(RunService.RenderStepped:Connect(function()
                    if isSessionStale() then
                        stop()
                        return
                    end
                    process()
                end))
            end
        end
        
        area.InputBegan:Connect(function(input)
            if isPointer(input) then start("sv", input.Position) end
        end)
        hueHolder.InputBegan:Connect(function(input)
            if isPointer(input) then start("hue", input.Position) end
        end)
        trackConnection(UserInputService.InputChanged:Connect(function(input)
            if isSessionStale() then return end
            if mode and isMove(input) then
                lastPos = input.Position
                dirty = true
            end
        end))
        trackConnection(UserInputService.InputEnded:Connect(function(input)
            if isSessionStale() then return end
            if mode and isPointer(input) then stop() end
        end))

        visual()

        local picker = {Root = root}
        function picker.Set(color)
            local nh, ns, nv = color:ToHSV()
            if ns > 0.001 and nv > 0.001 then h = nh end
            s, v = ns, nv
            visual()
        end
        return picker
    end


    do
        local IntroGui = new("ScreenGui", TargetParent, {
            Name = "NemoZ_IntroScreen",
            IgnoreGuiInset = true,
            ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
            DisplayOrder = 100
        })

        local IntroBackground = new("Frame", IntroGui, {
            Size = UDim2.new(1, 0, 1, 0),
            BackgroundColor3 = BLACK,
            BorderSizePixel = 0,
            ZIndex = 1
        })

        local IntroSound = new("Sound", IntroGui, {
            SoundId = "rbxassetid://125090389445721",
            Volume = 1
        })
        pcall(function() IntroSound:Play() end)

        local BLOCKS = 26
        local TOTAL, FADE = 4.1, 0.5
        local rng = Random.new()

        local function clamp01(x) return math.clamp(x, 0, 1) end
        local function easeOutCubic(x) x = 1 - clamp01(x) return 1 - x * x * x end
        local function smooth(x) x = clamp01(x) return x * x * (3 - 2 * x) end

        -- Blue blocks
        local blocks = {}
        for i = 0, BLOCKS - 1 do
            local frame = new("Frame", IntroBackground, {
                AnchorPoint = Vector2.new(0.5, 0.5),
                Size = UDim2.fromOffset(10, 10),
                Position = UDim2.fromOffset(-200, -200),
                BackgroundColor3 = Theme.Primary,
                BorderSizePixel = 0,
                Visible = false,
                ZIndex = 3
            })
            new("UICorner", frame, {CornerRadius = UDim.new(0.28, 0)})
            blocks[#blocks + 1] = {
                i = i,
                frame = frame,
                tint = rng:NextNumber(),
                delay = (i / BLOCKS) * 0.35 + rng:NextNumber() * 0.12,
                startX = rng:NextNumber(-0.45, 0.45),
                phase = rng:NextNumber() * math.pi * 2,
                ring = (i % 2 == 0) and 1 or 0.78,
                x = 0, y = 0
            }
        end

        -- Keep block colors in sync with Theme.Primary (or config.IntroColor if given)
        local function recolorBlocks()
            local baseColor = config.IntroColor or Theme.Primary
            local lightColor = baseColor:Lerp(WHITE, 0.25)
            for _, b in ipairs(blocks) do
                if b.frame and b.frame.Parent then
                    b.frame.BackgroundColor3 = baseColor:Lerp(lightColor, b.tint)
                end
            end
        end
        onTheme(recolorBlocks)

        -- Sparkles
        local sparks = {}
        for _ = 1, 16 do
            local frame = new("Frame", IntroBackground, {
                AnchorPoint = Vector2.new(0.5, 0.5),
                Size = UDim2.fromOffset(3, 3),
                BackgroundColor3 = Color3.fromRGB(190, 220, 255),
                BackgroundTransparency = 1,
                BorderSizePixel = 0,
                ZIndex = 4
            })
            roundFull(frame)
            sparks[#sparks + 1] = {frame = frame, birth = -10, life = 0.35, x = 0, y = 0, size = 3}
        end

        -- Title text: 3 layers (cyan / magenta / white) for a blur + chromatic split reveal
        local textClip = new("Frame", IntroBackground, {
            BackgroundTransparency = 1,
            BorderSizePixel = 0,
            ClipsDescendants = true,
            Visible = false,
            ZIndex = 4
        })
        local function makeTextLayer(color)
            return new("TextLabel", textClip, {
                BackgroundTransparency = 1,
                Text = Name,
                TextColor3 = color,
                Font = Enum.Font.GothamBold,
                TextXAlignment = Enum.TextXAlignment.Left,
                TextYAlignment = Enum.TextYAlignment.Center,
                TextWrapped = false,
                ZIndex = 4
            })
        end
        local cyanLayer = makeTextLayer(Color3.fromRGB(60, 255, 255))
        local magentaLayer = makeTextLayer(Color3.fromRGB(255, 70, 170))
        local mainLayer = makeTextLayer(Color3.fromRGB(245, 248, 255))
        mainLayer.ZIndex = 5

        local textW, textH, textSize, lastU = 0, 0, 0, -1
        local function layoutText(U)
            textSize = math.clamp(math.floor(U * 0.07), 16, 44)
            local ok, bounds = pcall(function()
                return TextService:GetTextSize(Name, textSize, Enum.Font.GothamBold, Vector2.new(10000, 1000))
            end)
            textW = (ok and bounds.X or textSize * #Name * 0.6) + 4
            textH = textSize + 8
            for _, layer in ipairs({cyanLayer, magentaLayer, mainLayer}) do
                layer.TextSize = textSize
                layer.Size = UDim2.fromOffset(textW, textH)
            end
        end

        local startClock = os.clock()
        local sparkTimer = 0
        local finished = false
        local conn

        local function finish()
            if finished then return end
            finished = true
            if conn then conn:Disconnect() end
            for index, listener in ipairs(ThemeListeners) do
                if listener.fn == recolorBlocks then
                    table.remove(ThemeListeners, index)
                    break
                end
            end
            pcall(function() IntroSound:Stop() end)
            IntroGui:Destroy()
            IntroDone = true
            if MainWindow then
                MainWindow.Visible = true
            end
        end

        conn = trackConnection(RunService.RenderStepped:Connect(function()
            local t = os.clock() - startClock
            if t >= TOTAL + 0.05 then
                finish()
                return
            end

            -- Adapt to any screen aspect ratio
            local abs = IntroBackground.AbsoluteSize
            local W, H = abs.X, abs.Y
            if W <= 0 or H <= 0 then
                local cam = workspace.CurrentCamera
                local vp = cam and cam.ViewportSize or Vector2.new(1280, 720)
                W, H = vp.X, vp.Y
            end
            local U = math.min(W, H)
            if U ~= lastU then
                lastU = U
                layoutText(U)
            end
            local R = U * 0.2
            local base = R * 0.2
            local cx, cy = W / 2, H * 0.42

            local fade = smooth((t - (TOTAL - FADE)) / FADE)
            local function withFade(a) return a + (1 - a) * fade end

            local q = smooth((t - 1.5) / 1.0)                       -- arc -> ring
            local arcR = R * (1.35 - 0.35 * smooth((t - 0.9) / 0.9)) -- arc shrinks
            local spinA = math.max(0, t - 1.5) * 0.55

            for _, b in ipairs(blocks) do
                local frame = b.frame
                if t < b.delay then
                    frame.Visible = false
                else
                    frame.Visible = true
                    local p = easeOutCubic((t - b.delay) / 0.8)

                    local arcT = b.i / (BLOCKS - 1)
                    local thArc = math.rad(-15 + 210 * arcT)
                    local thRing = math.rad(-15 + 360 * b.i / BLOCKS) + spinA * q
                    local th = thArc + (thRing - thArc) * q

                    local ringR = R * b.ring
                    if b.ring == 1 then
                        ringR = ringR + R * 0.12 * math.max(0, math.sin(t * 4 + b.phase))
                    end
                    local rad = arcR + (ringR - arcR) * q

                    local tx = cx + math.cos(th) * rad
                    local ty = cy + math.sin(th) * rad
                    local sx = cx + b.startX * W * 0.8
                    local sy = H + base * 3
                    local x = sx + (tx - sx) * p
                    local y = sy + (ty - sy) * p
                    b.x, b.y = x, y

                    local pulse = 0.55 + 0.9 * (0.5 + 0.5 * math.sin(t * 5 + b.phase))
                    local arcBoost = (1 - q) * (0.8 + 0.7 * math.abs(math.cos(thArc)))
                    local sz = base * pulse * (1 + arcBoost * 0.5) * (1 + 0.9 * math.sin(math.pi * p))
                    local stretch = 1 + (1 - p) * 1.8

                    frame.Position = UDim2.fromOffset(x, y)
                    frame.Size = UDim2.fromOffset(sz, sz * stretch)
                    frame.Rotation = (math.deg(th) + 45) * p
                    frame.BackgroundTransparency = fade
                end
            end

            -- Small sparkles around the icon
            if t > 0.8 and t < 3.3 then
                sparkTimer = sparkTimer - 1 / 60
                if sparkTimer <= 0 then
                    sparkTimer = 0.05
                    local spark = sparks[rng:NextInteger(1, #sparks)]
                    local b = blocks[rng:NextInteger(1, #blocks)]
                    if b.frame.Visible then
                        spark.birth = t
                        spark.x = b.x + rng:NextNumber(-1, 1) * base * 1.5
                        spark.y = b.y + rng:NextNumber(-1, 1) * base * 1.5
                        spark.size = rng:NextNumber(2, 5)
                        spark.life = rng:NextNumber(0.25, 0.5)
                    end
                end
            end
            for _, spark in ipairs(sparks) do
                local age = (t - spark.birth) / spark.life
                if age >= 0 and age <= 1 then
                    local sz = spark.size * (1 + age)
                    spark.frame.Position = UDim2.fromOffset(spark.x, spark.y)
                    spark.frame.Size = UDim2.fromOffset(sz, sz)
                    spark.frame.BackgroundTransparency = withFade(1 - math.sin(math.pi * age) * 0.9)
                else
                    spark.frame.BackgroundTransparency = 1
                end
            end

            -- Text reveal: blurred + color-split, then sharp
            local reveal = easeOutCubic((t - 1.7) / 1.0)
            if reveal <= 0 then
                textClip.Visible = false
            else
                textClip.Visible = true
                textClip.Position = UDim2.fromOffset(cx - textW / 2, cy + R * 1.3)
                textClip.Size = UDim2.fromOffset(math.max(1, textW * reveal), textH)
                local jitter = 1 - reveal
                local dx = jitter * 10
                if reveal < 1 then dx = dx + rng:NextNumber(-1, 1) * jitter * 3 end
                cyanLayer.Position = UDim2.fromOffset(-dx, 0)
                magentaLayer.Position = UDim2.fromOffset(dx, 0)
                local fringe = reveal >= 0.98 and 1 or (0.35 + 0.5 * reveal)
                cyanLayer.TextTransparency = withFade(fringe)
                magentaLayer.TextTransparency = withFade(fringe)
                mainLayer.TextTransparency = withFade(0.7 * (1 - reveal))
            end
        end))

        -- Fallback: open the menu even if the render loop errors
        task.delay(TOTAL + 1.5, finish)
    end

    for _, guiName in ipairs({"NemoZ_MainOnlyMenu", "NemoZ_DeltaCustomMiniMenu", "NemoZ_FloatingGui", "NemoZ_TextEditorGui"}) do
        local old = TargetParent:FindFirstChild(guiName)
        if old then old:Destroy() end
    end

    local ScreenGui = new("ScreenGui", TargetParent, {
        Name = "NemoZ_MainOnlyMenu",
        IgnoreGuiInset = true
    })

    MainWindow = new("Frame", ScreenGui, {
        Name = "MainWindow",
        Size = UDim2.new(0, 500, 0, 300),
        Position = UDim2.new(0.5, -250, 0.5, -150),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        Visible = false
    })

    local MainAura = addAura(MainWindow, 15, MAIN_EXTRAS, MAIN_TRANSPARENCY)

    local Body = new("Frame", MainWindow, {
        Name = "Body",
        Size = UDim2.new(1, 0, 1, 0),
        BorderSizePixel = 0,
        Active = true,
        ClipsDescendants = true
    })
    bindBg(Body, "BackgroundColor3", 0)
    round(Body, 15)

    local MainStroke = new("UIStroke", Body, {
        Thickness = 1.5,
        ApplyStrokeMode = Enum.ApplyStrokeMode.Border
    })
    bindPrimary(MainStroke, "Color", 0)

    local auraAngle = 0
    trackConnection(RunService.Heartbeat:Connect(function(dt)
        auraAngle = (auraAngle + dt * 25) % 360
        if MainWindow.Visible then
            for index, gradient in ipairs(MainAura) do
                gradient.Rotation = auraAngle + index * 30
            end
        end
        -- Floating buttons rotate their aura in sync with the main window
        for i = #AllFloatingAuras, 1, -1 do
            local record = AllFloatingAuras[i]
            if record.Root and record.Root.Parent then
                for index, gradient in ipairs(record.Gradients) do
                    if gradient.Parent and gradient.Parent.Parent then
                        gradient.Rotation = auraAngle + index * 30
                    end
                end
            else
                table.remove(AllFloatingAuras, i)
            end
        end
    end))

    local mainDragging, mainDragStart, mainStartPos

    do
        local Pattern = new("Frame", Body, {
            Name = "DragonPattern",
            Position = UDim2.new(0, 6, 0, 6),
            Size = UDim2.new(1, -12, 1, -12),
            BackgroundTransparency = 1,
            BorderSizePixel = 0,
            ClipsDescendants = true,
            Active = false
        })
        round(Pattern, 12)

        local scales = {}
        local strokes = {}
        local step = 64
        for row = 0, 10 do
            for col = 0, 8 do
                local scale = new("Frame", Pattern, {
                    Size = UDim2.new(0, step, 0, step),
                    Position = UDim2.new(
                        0, col * step + (row % 2) * (step / 2) - step / 2,
                        0, row * (step / 2) - step / 2
                    ),
                    BackgroundTransparency = 0.965,
                    BorderSizePixel = 0,
                    Active = false
                })
                round(scale, step / 2)
                local stroke = new("UIStroke", scale, {
                    Thickness = 1,
                    Transparency = 0.85,
                    ApplyStrokeMode = Enum.ApplyStrokeMode.Border
                })
                table.insert(scales, scale)
                table.insert(strokes, stroke)
            end
        end

        onTheme(function()
            local fill = mix(Theme.Primary, 0.2)
            local line = mix(Theme.Primary, 0.3)
            for index, scale in ipairs(scales) do
                scale.BackgroundColor3 = fill
                strokes[index].Color = line
            end
        end)
    end

    local Header = new("Frame", Body, {
        Size = UDim2.new(1, 0, 0, 80),
        BackgroundTransparency = 0.15,
        BorderSizePixel = 0
    })
    bindBg(Header, "BackgroundColor3", -0.35)
    round(Header, 15)

    trackConnection(Header.InputBegan:Connect(function(input)
        if isPointer(input) then
            mainDragging = true
            mainDragStart = input.Position
            mainStartPos = MainWindow.Position
        end
    end))
    trackConnection(Header.InputEnded:Connect(function(input)
        if isPointer(input) then
            mainDragging = false
        end
    end))

    local Title = new("TextLabel", Header, {
        Text = Name,
        Size = UDim2.new(0.4, 0, 0.5, 0),
        Position = UDim2.new(0.04, 0, 0, 0),
        TextColor3 = WHITE,
        Font = Enum.Font.GothamBold,
        BackgroundTransparency = 1,
        TextXAlignment = Enum.TextXAlignment.Left
    })

    local function styleHeaderButton(button)
        bindBg(button, "BackgroundColor3", -0.1)
        addPressFx(button, 0.92)
        button.MouseEnter:Connect(function()
            tween(button, 0.15, {BackgroundColor3 = Theme.Primary})
        end)
        button.MouseLeave:Connect(function()
            tween(button, 0.15, {BackgroundColor3 = mix(Theme.Background, -0.1)})
        end)
    end

    local HomeButton = new("TextButton", Header, {
        Size = UDim2.new(0, 60, 0, 30),
        Position = UDim2.new(0.57, 0, 0.1, 0),
        Text = "Home",
        TextColor3 = WHITE,
        Font = Enum.Font.GothamMedium,
        TextSize = 12,
        BorderSizePixel = 0,
        AutoButtonColor = false
    })
    round(HomeButton, 8)
    styleHeaderButton(HomeButton)

    local StatsButton = new("TextButton", Header, {
        Size = UDim2.new(0, 60, 0, 30),
        Position = UDim2.new(0.7, 0, 0.1, 0),
        Text = "Stats",
        TextColor3 = WHITE,
        Font = Enum.Font.GothamMedium,
        TextSize = 12,
        BorderSizePixel = 0,
        AutoButtonColor = false
    })
    round(StatsButton, 8)
    styleHeaderButton(StatsButton)

    local Close = new("TextButton", Header, {
        Size = UDim2.new(0, 30, 0, 30),
        Position = UDim2.new(0.92, 0, 0.1, 0),
        Text = "×",
        TextColor3 = WHITE,
        Font = Enum.Font.GothamBold,
        TextSize = 13,
        BorderSizePixel = 0,
        AutoButtonColor = false
    })
    roundFull(Close)
    styleHeaderButton(Close)

    local StatsFrame = new("Frame", Header, {
        Size = UDim2.new(1, 0, 0.5, 0),
        Position = UDim2.new(0, 0, 0.5, 0),
        BackgroundTransparency = 1,
        BorderSizePixel = 0
    })

    local function createStatLabel(posX)
        return new("TextLabel", StatsFrame, {
            Size = UDim2.new(0.33, 0, 1, 0),
            Position = UDim2.new(posX, 0, 0, 0),
            BackgroundTransparency = 1,
            Font = Enum.Font.GothamBold,
            TextSize = 12,
            TextXAlignment = Enum.TextXAlignment.Center
        })
    end

    local PingLabel = createStatLabel(0)
    local FpsLabel = createStatLabel(0.33)
    local LossLabel = createStatLabel(0.66)

    local Sidebar = new("ScrollingFrame", Body, {
        Size = UDim2.new(0, 130, 1, -80),
        Position = UDim2.new(0, 0, 0, 80),
        BackgroundTransparency = 0.25,
        BorderSizePixel = 0,
        ScrollBarThickness = 2,
        Active = true,
        ScrollingDirection = Enum.ScrollingDirection.Y,
        AutomaticCanvasSize = Enum.AutomaticSize.Y,
        CanvasSize = UDim2.new(0, 0, 0, 0)
    })
    bindBg(Sidebar, "BackgroundColor3", -0.3)
    round(Sidebar, 10)

    local SidebarLayout = new("UIListLayout", Sidebar, {
        Padding = UDim.new(0, 5),
        HorizontalAlignment = Enum.HorizontalAlignment.Center
    })
    new("UIPadding", Sidebar, {PaddingTop = UDim.new(0, 10)})

    SidebarLayout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
        Sidebar.CanvasSize = UDim2.new(0, 0, 0, SidebarLayout.AbsoluteContentSize.Y + 20)
    end)

    local PageContainer = new("Frame", Body, {
        Size = UDim2.new(1, -130, 1, -80),
        Position = UDim2.new(0, 130, 0, 80),
        BackgroundTransparency = 1,
        BorderSizePixel = 0
    })

    local function buildTabApi(page, isHome, tabName)
        local TabData = {}
        tabName = tabName or "Tab"

        local function resolveHome(forceHome)
            if forceHome ~= nil then return forceHome end
            return isHome
        end

        local pendingSearchName = nil

        local function makeElementId(elementType, elementName)
            pendingSearchName = tostring(elementName)
            local baseId = tabName .. "/" .. elementType .. "/" .. tostring(elementName)
            ElementIdCounts[baseId] = (ElementIdCounts[baseId] or 0) + 1
            if ElementIdCounts[baseId] > 1 then
                return baseId .. "#" .. tostring(ElementIdCounts[baseId])
            end
            return baseId
        end
        
        local function createHolder(height, radius)
            local holder = new("Frame", page, {
                Size = UDim2.new(0.9, 0, 0, height),
                BackgroundTransparency = 1,
                BorderSizePixel = 0
            })
            -- Name for the search filter (set by makeElementId right before the holder is built)
            if pendingSearchName then
                holder:SetAttribute("NemoZ_Search", string.lower(pendingSearchName))
                pendingSearchName = nil
            end
            addAura(holder, radius, COMPONENT_EXTRAS, COMPONENT_TRANSPARENCY)
            return holder
        end

        local function createSurface(holder, className, props)
            local base = {
                Size = UDim2.new(1, 0, 1, 0),
                BorderSizePixel = 0
            }
            if props then
                for key, value in pairs(props) do
                    base[key] = value
                end
            end
            local surface = new(className, holder, base)
            bindBg(surface, "BackgroundColor3", -0.2)
            round(surface, 8)
            addStroke(surface, 1.5)
            return surface
        end

        local function createTitle(parent, text, widthScale)
            return new("TextLabel", parent, {
                Size = UDim2.new(widthScale or 0.4, 0, 1, 0),
                Position = UDim2.new(0, 15, 0, 0),
                Text = text,
                TextColor3 = WHITE,
                Font = Enum.Font.GothamMedium,
                TextXAlignment = Enum.TextXAlignment.Left,
                BackgroundTransparency = 1
            })
        end

        function TabData:CreateSection(sectionName)
            return makeSection(page, sectionName)
        end

        -- Outer aura "flash": both aura layers glow brighter on press, then settle back
        local function flashHolderAura(holder)
            for index = 1, #COMPONENT_TRANSPARENCY do
                local layer = holder:FindFirstChild("Aura" .. index)
                if layer then
                    local base = COMPONENT_TRANSPARENCY[index]
                    layer.BackgroundTransparency = math.max(0, base - 0.4)
                    TweenService:Create(layer, TweenInfo.new(0.55, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
                        BackgroundTransparency = base
                    }):Play()
                end
            end
        end

        -- Inner "sweep wave": a thin tilted light band crossing the clipped button; destroyed afterwards
        local function playSweepWave(btn)
            local wave = new("Frame", btn, {
                AnchorPoint = Vector2.new(0.5, 0.5),
                Position = UDim2.new(-0.2, 0, 0.5, 0),
                Size = UDim2.new(0.3, 0, 1.8, 0),
                Rotation = 16,
                BackgroundColor3 = WHITE,
                BorderSizePixel = 0,
                Active = false,
                ZIndex = 5
            })
            new("UIGradient", wave, {
                Transparency = NumberSequence.new({
                    NumberSequenceKeypoint.new(0, 1),
                    NumberSequenceKeypoint.new(0.5, 0.35),
                    NumberSequenceKeypoint.new(1, 1)
                })
            })
            TweenService:Create(wave, TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
                Position = UDim2.new(1.2, 0, 0.5, 0)
            }):Play()
            task.delay(0.4, function()
                if wave.Parent then
                    wave:Destroy()
                end
            end)
        end

        function TabData:CreateButton(btnName, callback, forceHome)
            local homeFlag = resolveHome(forceHome)
            local elementId = makeElementId("Button", btnName)
            local holder = createHolder(45, 8)
            local btn = createSurface(holder, "TextButton", {
                ClipsDescendants = true,
                Text = "  " .. btnName,
                TextColor3 = WHITE,
                Font = Enum.Font.GothamMedium,
                TextXAlignment = Enum.TextXAlignment.Left,
                AutoButtonColor = false
            })

            new("ImageLabel", btn, {
                Size = UDim2.new(0, 30, 0, 30),
                Position = UDim2.new(1, -40, 0.5, -15),
                BackgroundTransparency = 1,
                Image = "rbxassetid://12333784627"
            })

            addPressFx(btn, 0.975)
            btn.MouseEnter:Connect(function()
                tween(btn, 0.12, {BackgroundColor3 = mix(Theme.Background, -0.1)})
            end)
            btn.MouseLeave:Connect(function()
                tween(btn, 0.15, {BackgroundColor3 = mix(Theme.Background, -0.2)})
            end)

            local function trigger()
                if callback then
                    pcall(callback)
                end
            end

            local entry = {Type = "Button", Label = btnName, OnTrigger = trigger}
            local wasHold = attachFiveSecondHoldToCreateFloat(btn, btnName, homeFlag, function()
                createFloatingFromEntry(elementId, entry)
            end)

            local btnStroke = btn:FindFirstChildOfClass("UIStroke")
            btn.MouseButton1Click:Connect(function()
                if wasHold() then return end
                playSweepWave(btn)
                flashHolderAura(holder)
                if btnStroke then
                    btnStroke.Thickness = 2.8
                    tween(btnStroke, 0.4, {Thickness = 1.5})
                end
                trigger()
            end)

            if not homeFlag then
                registerFloatingSource(elementId, entry)
            end
            return btn
        end

        function TabData:CreateToggle(toggleName, callback, forceHome, initialValue)
            local homeFlag = resolveHome(forceHome)
            local elementId = makeElementId("Toggle", toggleName)
            local state = false
            local holder = createHolder(45, 8)
            local btn = createSurface(holder, "TextButton", {
                Text = "  " .. toggleName,
                TextColor3 = WHITE,
                Font = Enum.Font.GothamMedium,
                TextXAlignment = Enum.TextXAlignment.Left,
                AutoButtonColor = false
            })

            -- Neon glow behind the track (fully transparent while OFF)
            local toggleGlow = new("Frame", btn, {
                Size = UDim2.new(0, 62, 0, 37),
                Position = UDim2.new(1, -66, 0.5, -18),
                BackgroundColor3 = Theme.Primary,
                BackgroundTransparency = 1,
                BorderSizePixel = 0,
                Active = false
            })
            roundFull(toggleGlow)

            local sliderBg = new("Frame", btn, {
                Size = UDim2.new(0, 50, 0, 25),
                Position = UDim2.new(1, -60, 0.5, -12),
                BorderSizePixel = 0
            })
            roundFull(sliderBg)
            local toggleStroke = new("UIStroke", sliderBg, {
                Color = mix(Theme.Primary, 0.35),
                Thickness = 1.6,
                Transparency = 1,
                ApplyStrokeMode = Enum.ApplyStrokeMode.Border
            })

            local sliderKnob = new("Frame", sliderBg, {
                Size = UDim2.new(0.5, 0, 1, 0),
                Position = UDim2.new(0, 0, 0, 0),
                BackgroundColor3 = WHITE,
                BorderSizePixel = 0
            })
            roundFull(sliderKnob)

            local function applyVisual(animate)
                local goalColor = state and Theme.Primary or mix(Theme.Background, -0.4)
                local goalPos = state and UDim2.new(0.5, 0, 0, 0) or UDim2.new(0, 0, 0, 0)
                local glowGoal = state and 0.62 or 1
                local strokeGoal = state and 0.1 or 1
                if animate then
                    tween(sliderBg, 0.2, {BackgroundColor3 = goalColor})
                    tween(sliderKnob, 0.2, {Position = goalPos}, Enum.EasingStyle.Sine)
                    tween(toggleGlow, 0.25, {BackgroundTransparency = glowGoal})
                    tween(toggleStroke, 0.25, {Transparency = strokeGoal})
                else
                    sliderBg.BackgroundColor3 = goalColor
                    sliderKnob.Position = goalPos
                    toggleGlow.BackgroundTransparency = glowGoal
                    toggleStroke.Transparency = strokeGoal
                end
            end

            onTheme(function()
                sliderBg.BackgroundColor3 = state and Theme.Primary or mix(Theme.Background, -0.4)
                toggleGlow.BackgroundColor3 = Theme.Primary
                toggleStroke.Color = mix(Theme.Primary, 0.35)
            end)

            if initialValue ~= nil then
                state = not not initialValue
                applyVisual(false)
            end

            local function setState(nextValue)
                state = not not nextValue
                applyVisual(true)
                if callback then
                    pcall(function() callback(state) end)
                end
                recordElementState(elementId, state, homeFlag)
                refreshFloatingButtonsForElement(elementId)
            end

            local entry = {
                Type = "Toggle",
                Label = toggleName,
                OnTrigger = function() setState(not state) end,
                GetActiveState = function() return state end
            }
            local wasHold = attachFiveSecondHoldToCreateFloat(btn, toggleName, homeFlag, function()
                createFloatingFromEntry(elementId, entry)
            end)

            btn.MouseButton1Click:Connect(function()
                if wasHold() then return end
                setState(not state)
            end)

            if not homeFlag then
                ElementSnapshots[elementId] = function() return state end
                applySavedElementState(elementId, homeFlag, function(saved)
                    if type(saved) == "boolean" and saved ~= state then
                        setState(saved)
                    end
                end)
                registerFloatingSource(elementId, entry)
            end
            return btn
        end

        -- ===== Dropdown helpers (photos + safe option handling) =====
        local function photoKeyOf(photo)
            if typeof(photo) == "Instance" then
                if photo:IsA("Player") then
                    return "player:" .. tostring(photo.UserId)
                end
                return "inst:" .. photo.Name
            end
            return tostring(photo)
        end

        -- Always returns a clean array of {Text = string, Photo = any}: bad entries are skipped,
        -- numbers become strings, duplicates are dropped. Photo may come from the entry or photoConfig.
        local function normalizeOptions(raw, photoCfg)
            local list, seen = {}, {}
            if type(raw) ~= "table" then
                return list
            end
            local keys = {}
            for key in pairs(raw) do
                if type(key) == "number" then
                    keys[#keys + 1] = key
                end
            end
            table.sort(keys)
            for _, key in ipairs(keys) do
                local item = raw[key]
                local text, photo = nil, nil
                if type(item) == "string" then
                    text = item
                elseif type(item) == "number" then
                    text = tostring(item)
                elseif type(item) == "table" then
                    local rawText = item.Text
                    if rawText == nil then rawText = item.Name end
                    if rawText == nil then rawText = item.Label end
                    if rawText == nil then rawText = item[1] end
                    if type(rawText) == "string" or type(rawText) == "number" then
                        text = tostring(rawText)
                    end
                    photo = item.Photo
                    if photo == nil then photo = item.Image end
                    if photo == nil then photo = item.Icon end
                end
                if text and text ~= "" and not seen[text] then
                    seen[text] = true
                    if photo == nil and photoCfg ~= nil then
                        if type(photoCfg) == "table" then
                            photo = photoCfg[text]
                        elseif type(photoCfg) == "function" then
                            local okCfg, res = pcall(photoCfg, text)
                            if okCfg then
                                photo = res
                            end
                        end
                    end
                    list[#list + 1] = {Text = text, Photo = photo}
                end
            end
            return list
        end

        local function buildDropdown(dropName, rawOptions, callback, single, forceHome, photoConfig)
            local homeFlag = resolveHome(forceHome)
            local elementId = makeElementId(single and "DropdownTarget" or "Dropdown", dropName)
            local selectedItems = {}
            local selectedItem = nil
            local options = {}
            local rows = {}
            local rowByText = {}
            local pendingSaved = nil
            local listHeight = 32

            local holder = createHolder(45, 8)
            local container = createSurface(holder, "Frame", {ClipsDescendants = true})

            local topBar = new("TextButton", container, {
                Size = UDim2.new(1, 0, 0, 45),
                BackgroundTransparency = 1,
                Text = ""
            })

            createTitle(topBar, dropName, 0.4)

            local valueBox = new("Frame", topBar, {
                Size = UDim2.new(0, 100, 0, 25),
                Position = UDim2.new(1, -135, 0.5, -12),
                BorderSizePixel = 0
            })
            bindBg(valueBox, "BackgroundColor3", -0.4)
            round(valueBox, 8)

            local selectedText = new("TextLabel", valueBox, {
                Size = UDim2.new(1, -15, 1, 0),
                Position = UDim2.new(0, 0, 0, 0),
                Text = "Select...",
                TextColor3 = Color3.fromRGB(150, 150, 150),
                Font = Enum.Font.Gotham,
                TextSize = 12,
                BackgroundTransparency = 1,
                TextTruncate = Enum.TextTruncate.AtEnd,
                TextXAlignment = Enum.TextXAlignment.Right
            })

            local dropIcon = new("ImageLabel", topBar, {
                Size = UDim2.new(0, 18, 0, 18),
                Position = UDim2.new(1, -25, 0.5, -9),
                Image = "rbxassetid://5279719038",
                BackgroundTransparency = 1
            })

            local listFrame = new("ScrollingFrame", container, {
                Size = UDim2.new(1, -12, 0, listHeight),
                Position = UDim2.new(0, 6, 0, 45),
                BackgroundTransparency = 1,
                BorderSizePixel = 0,
                ScrollBarThickness = 4,
                Active = true,
                ScrollingDirection = Enum.ScrollingDirection.Y,
                CanvasSize = UDim2.new(0, 0, 0, 0)
            })

            local emptyLabel = new("TextLabel", listFrame, {
                Size = UDim2.new(1, 0, 0, 32),
                BackgroundTransparency = 1,
                Text = "No items",
                TextColor3 = Color3.fromRGB(150, 150, 150),
                Font = Enum.Font.Gotham,
                TextSize = 12,
                Visible = false
            })

            local isExpanded = false
            local function expandedHeight()
                return 45 + listHeight + 6
            end
            local function setExpanded(value)
                isExpanded = value
                tween(holder, 0.25, {Size = UDim2.new(0.9, 0, 0, value and expandedHeight() or 45)})
                tween(dropIcon, 0.25, {Rotation = value and 180 or 0})
            end

            topBar.MouseButton1Click:Connect(function()
                setExpanded(not isExpanded)
            end)

            local GREY = Color3.fromRGB(200, 200, 200)
            local MUTED_GREY = Color3.fromRGB(150, 150, 150)

            local function refreshVisuals()
                for _, row in ipairs(rows) do
                    local selected
                    if single then
                        selected = (row.Option == selectedItem)
                    else
                        selected = table.find(selectedItems, row.Option) ~= nil
                    end
                    row.Fill.Visible = selected
                    row.TextLabel.TextColor3 = selected and WHITE or GREY
                end
                if single then
                    if selectedItem then
                        selectedText.Text = selectedItem
                        selectedText.TextColor3 = WHITE
                    else
                        selectedText.Text = "Select..."
                        selectedText.TextColor3 = MUTED_GREY
                    end
                elseif #selectedItems > 0 then
                    selectedText.Text = table.concat(selectedItems, ", ")
                    selectedText.TextColor3 = WHITE
                else
                    selectedText.Text = "Select..."
                    selectedText.TextColor3 = MUTED_GREY
                end
            end

            local function recordSelection()
                if single then
                    recordElementState(elementId, selectedItem, homeFlag)
                else
                    recordElementState(elementId, table.clone(selectedItems), homeFlag)
                end
            end

            local function emitChange()
                if isSessionStale() then return end
                if callback then
                    -- The callback still receives plain item names (Text), never the photo data
                    pcall(function()
                        callback(single and selectedItem or table.clone(selectedItems))
                    end)
                end
                recordSelection()
            end

            -- ----- rows -----
            local function loadRowPhoto(row, photo)
                row.Token += 1
                local token = row.Token
                stopGif(row.Photo)
                row.Photo.Image = ""
                local function stillValid()
                    return row.Alive and token == row.Token and not isSessionStale()
                        and row.Photo ~= nil and row.Photo.Parent ~= nil
                end
                resolvePhotoSource(photo, function(src)
                    if not stillValid() then return end
                    if not src then return end
                    resolveImageConnection(src, function(asset, meta)
                        if not stillValid() then return end
                        row.Photo.Image = asset or ""
                        playGif(row.Photo, meta)
                    end, function()
                        if stillValid() then
                            row.Photo.Image = ""
                        end
                    end)
                end)
            end

            local function destroyRow(row)
                row.Alive = false
                row.Token += 1
                if row.Photo then
                    stopGif(row.Photo)
                end
                if row.Button then
                    row.Button:Destroy()
                end
            end

            local function createRow(entry)
                local opt = entry.Text
                local hasPhoto = entry.Photo ~= nil
                local itemBtn = new("TextButton", listFrame, {
                    Size = UDim2.new(1, 0, 0, 32),
                    Text = "",
                    BorderSizePixel = 0,
                    AutoButtonColor = false
                })
                bindBg(itemBtn, "BackgroundColor3", -0.28)
                round(itemBtn, 8)

                local checkBg = new("Frame", itemBtn, {
                    Size = UDim2.new(0, 16, 0, 16),
                    Position = UDim2.new(0, 15, 0.5, -8),
                    BorderSizePixel = 0
                })
                bindBg(checkBg, "BackgroundColor3", -0.45)
                if single then
                    roundFull(checkBg)
                else
                    round(checkBg, 6)
                end

                local fillInset = single and 6 or 4
                local checkFill = new("Frame", checkBg, {
                    Size = UDim2.new(1, -fillInset, 1, -fillInset),
                    Position = UDim2.new(0, fillInset / 2, 0, fillInset / 2),
                    BorderSizePixel = 0,
                    Visible = false
                })
                bindPrimary(checkFill, "BackgroundColor3", 0.2)
                if single then
                    roundFull(checkFill)
                else
                    round(checkFill, 4)
                end

                -- Small photo on the left; the text shifts right only for items that have one
                local photoLabel = nil
                if hasPhoto then
                    photoLabel = new("ImageLabel", itemBtn, {
                        Size = UDim2.new(0, 22, 0, 22),
                        Position = UDim2.new(0, 40, 0.5, -11),
                        BackgroundTransparency = 0.6,
                        BorderSizePixel = 0,
                        Image = "",
                        ScaleType = Enum.ScaleType.Crop
                    })
                    bindBg(photoLabel, "BackgroundColor3", -0.45)
                    roundFull(photoLabel)
                end

                local itemText = new("TextLabel", itemBtn, {
                    Size = UDim2.new(1, hasPhoto and -78 or -50, 1, 0),
                    Position = UDim2.new(0, hasPhoto and 68 or 40, 0, 0),
                    Text = opt,
                    TextColor3 = GREY,
                    Font = Enum.Font.Gotham,
                    TextSize = 13,
                    TextXAlignment = Enum.TextXAlignment.Left,
                    TextTruncate = Enum.TextTruncate.AtEnd,
                    BackgroundTransparency = 1
                })

                local row = {
                    Option = opt,
                    Fill = checkFill,
                    TextLabel = itemText,
                    Button = itemBtn,
                    Photo = photoLabel,
                    PhotoKey = photoKeyOf(entry.Photo),
                    Alive = true,
                    Token = 0
                }

                itemBtn.MouseButton1Click:Connect(function()
                    pendingSaved = nil
                    if single then
                        selectedItem = opt
                        refreshVisuals()
                        setExpanded(false)
                    else
                        local idx = table.find(selectedItems, opt)
                        if idx then
                            table.remove(selectedItems, idx)
                        else
                            table.insert(selectedItems, opt)
                        end
                        refreshVisuals()
                    end
                    emitChange()
                end)

                if photoLabel then
                    loadRowPhoto(row, entry.Photo)
                end
                return row
            end

            -- Rebuilds the list from new options. Rows whose text and photo are unchanged are reused
            -- (no re-download); removed rows cancel their photo requests and GIF players.
            local function rebuildList(newRaw, newPhotoCfg)
                local normalized = normalizeOptions(newRaw, newPhotoCfg)

                local leftovers = rowByText
                local newRows, newByText = {}, {}
                for index, entry in ipairs(normalized) do
                    local old = leftovers[entry.Text]
                    local row
                    if old and old.PhotoKey == photoKeyOf(entry.Photo) then
                        row = old
                        leftovers[entry.Text] = nil
                    else
                        row = createRow(entry)
                    end
                    row.Button.Position = UDim2.new(0, 0, 0, (index - 1) * 35 + 1)
                    newRows[index] = row
                    newByText[entry.Text] = row
                end
                for _, old in pairs(leftovers) do
                    destroyRow(old)
                end

                options = normalized
                rows = newRows
                rowByText = newByText

                local count = #options
                listHeight = (count == 0) and 32 or math.min(count * 35, 140)
                listFrame.Size = UDim2.new(1, -12, 0, listHeight)
                listFrame.CanvasSize = UDim2.new(0, 0, 0, count * 35)
                emptyLabel.Visible = (count == 0)
                if isExpanded then
                    tween(holder, 0.2, {Size = UDim2.new(0.9, 0, 0, expandedHeight())})
                end
            end

            -- Drops selections whose item no longer exists (returns true if anything was removed)
            local function pruneSelection()
                local changed = false
                if single then
                    if selectedItem and not rowByText[selectedItem] then
                        selectedItem = nil
                        changed = true
                    end
                else
                    for i = #selectedItems, 1, -1 do
                        if not rowByText[selectedItems[i]] then
                            table.remove(selectedItems, i)
                            changed = true
                        end
                    end
                end
                return changed
            end

            -- Applies a remembered selection once its item shows up in the list
            local function applyPendingSelection()
                if pendingSaved == nil then return false end
                local applied = false
                if single then
                    if type(pendingSaved) == "string" and rowByText[pendingSaved] then
                        selectedItem = pendingSaved
                        pendingSaved = nil
                        applied = true
                    end
                elseif type(pendingSaved) == "table" then
                    local stillMissing = {}
                    for _, value in ipairs(pendingSaved) do
                        if rowByText[value] then
                            if not table.find(selectedItems, value) then
                                table.insert(selectedItems, value)
                            end
                            applied = true
                        else
                            table.insert(stillMissing, value)
                        end
                    end
                    pendingSaved = (#stillMissing > 0) and stillMissing or nil
                end
                return applied
            end

            rebuildList(rawOptions, photoConfig)
            refreshVisuals()

            ElementSnapshots[elementId] = function()
                if single then return selectedItem end
                return table.clone(selectedItems)
            end
            applySavedElementState(elementId, homeFlag, function(saved)
                if single then
                    if type(saved) == "string" then
                        if rowByText[saved] then
                            selectedItem = saved
                            refreshVisuals()
                            emitChange()
                        else
                            pendingSaved = saved
                        end
                    end
                elseif type(saved) == "table" then
                    local valid, missing = {}, {}
                    for _, value in ipairs(saved) do
                        if type(value) == "string" then
                            if rowByText[value] then
                                if not table.find(valid, value) then
                                    table.insert(valid, value)
                                end
                            else
                                table.insert(missing, value)
                            end
                        end
                    end
                    if #valid > 0 then
                        selectedItems = valid
                        refreshVisuals()
                        emitChange()
                    end
                    if #missing > 0 then
                        pendingSaved = missing
                    end
                end
            end)
            if homeFlag then
                ElementSnapshots[elementId] = nil
            end

            -- ----- public control API (all guarded, never throws) -----
            local api = {Instance = container}

            local function alive()
                return not isSessionStale() and container:IsDescendantOf(game)
            end

            function api.Refresh(_, newOptions, newPhotoConfig)
                if not alive() then return end
                pcall(function()
                    rebuildList(newOptions, newPhotoConfig ~= nil and newPhotoConfig or photoConfig)
                    local removed = pruneSelection()
                    local restored = applyPendingSelection()
                    refreshVisuals()
                    if restored then
                        emitChange()
                    elseif removed then
                        recordSelection()
                    end
                end)
            end
            api.SetOptions = api.Refresh

            function api.Set(_, value)
                if not alive() then return end
                pcall(function()
                    pendingSaved = nil
                    if single then
                        if value == nil or value == "" then
                            selectedItem = nil
                        else
                            local text = tostring(value)
                            -- Unknown item: ignored on purpose (no error, selection unchanged)
                            if not rowByText[text] then return end
                            selectedItem = text
                        end
                    else
                        local wanted = {}
                        if type(value) == "table" then
                            for _, v in ipairs(value) do
                                wanted[#wanted + 1] = tostring(v)
                            end
                        elseif value ~= nil then
                            wanted[1] = tostring(value)
                        end
                        local valid = {}
                        for _, text in ipairs(wanted) do
                            if rowByText[text] and not table.find(valid, text) then
                                table.insert(valid, text)
                            end
                        end
                        selectedItems = valid
                    end
                    refreshVisuals()
                    emitChange()
                end)
            end
            api.Select = api.Set

            function api.Get()
                if single then return selectedItem end
                return table.clone(selectedItems)
            end

            function api.Clear()
                if not alive() then return end
                pcall(function()
                    pendingSaved = nil
                    selectedItem = nil
                    selectedItems = {}
                    refreshVisuals()
                    emitChange()
                end)
            end

            return setmetatable(api, {
                -- Still usable like the Instance (container.Parent, container:Destroy(), ...)
                __index = function(_, key)
                    local value = container[key]
                    if type(value) == "function" then
                        return function(_, ...)
                            return value(container, ...)
                        end
                    end
                    return value
                end,
                __newindex = function(_, key, value)
                    container[key] = value
                end
            })
        end

        -- forceHome slot may directly hold the photoConfig (table or function) for convenience
        local function splitDropdownArgs(forceHome, photoConfig)
            if type(forceHome) == "table" or type(forceHome) == "function" then
                return nil, forceHome
            end
            return forceHome, photoConfig
        end

        function TabData:CreateDropdown(dropName, options, callback, forceHome, photoConfig)
            local homeArg, photoArg = splitDropdownArgs(forceHome, photoConfig)
            return buildDropdown(dropName, options, callback, false, homeArg, photoArg)
        end

        function TabData:CreateDropdownTarget(dropName, options, callback, forceHome, photoConfig)
            local homeArg, photoArg = splitDropdownArgs(forceHome, photoConfig)
            return buildDropdown(dropName, options, callback, true, homeArg, photoArg)
        end
        
        function TabData:CreateSlider(sliderName, min, max, callback, forceHome)
            local homeFlag = resolveHome(forceHome)
            local elementId = makeElementId("Slider", sliderName)
            local currentValue = min
            local holder = createHolder(60, 8)
            local container = createSurface(holder, "Frame")

            createTitle(container, sliderName, 0.3)

            local valueBox = new("TextBox", container, {
                Size = UDim2.new(0, 40, 0, 30),
                Position = UDim2.new(0, 100, 0.5, -15),
                Text = tostring(min),
                TextColor3 = WHITE,
                Font = Enum.Font.GothamBold,
                BorderSizePixel = 0
            })
            bindBg(valueBox, "BackgroundColor3", -0.4)
            round(valueBox, 8)

            local sliderBg = new("Frame", container, {
                Size = UDim2.new(0.4, 0, 0, 6),
                Position = UDim2.new(0, 150, 0.5, -3),
                BorderSizePixel = 0
            })
            bindBg(sliderBg, "BackgroundColor3", -0.45)
            roundFull(sliderBg)

            local progress = new("Frame", sliderBg, {
                Size = UDim2.new(0, 0, 1, 0),
                BorderSizePixel = 0
            })
            bindPrimary(progress, "BackgroundColor3", 0.2)
            roundFull(progress)

            local knob = new("ImageLabel", sliderBg, {
                AnchorPoint = Vector2.new(0.5, 0.5),
                Size = UDim2.new(0, 22, 0, 22),
                Position = UDim2.new(0, 0, 0.5, 0),
                BackgroundTransparency = 1,
                Image = "rbxassetid://138880939782808",
                ZIndex = 5
            })

            local hitbox = new("TextButton", sliderBg, {
                AnchorPoint = Vector2.new(0.5, 0.5),
                Size = UDim2.new(1, 30, 0, 40),
                Position = UDim2.new(0.5, 0, 0.5, 0),
                BackgroundTransparency = 1,
                Text = "",
                ZIndex = 10
            })

            local function applySliderValue(val, fireCallback)
                currentValue = val
                local percent = 0
                if max > min then
                    percent = math.clamp((val - min) / (max - min), 0, 1)
                end
                knob.Position = UDim2.new(percent, 0, 0.5, 0)
                progress.Size = UDim2.new(percent, 0, 1, 0)
                valueBox.Text = tostring(val)
                if fireCallback and callback then
                    pcall(function() callback(val) end)
                end
                recordElementState(elementId, val, homeFlag)
            end

            local sDragging = false
            local function updateSlider(inputX)
                local sliderX = sliderBg.AbsolutePosition.X
                local sliderWidth = math.max(sliderBg.AbsoluteSize.X, 1)
                local percent = math.clamp((inputX - sliderX) / sliderWidth, 0, 1)
                applySliderValue(math.floor(min + ((max - min) * percent)), true)
            end

            hitbox.InputBegan:Connect(function(input)
                if isPointer(input) then
                    sDragging = true
                    page.ScrollingEnabled = false
                    updateSlider(input.Position.X)
                end
            end)
            trackConnection(UserInputService.InputChanged:Connect(function(input)
                if isSessionStale() then return end
                if sDragging and isMove(input) then
                    updateSlider(input.Position.X)
                end
            end))
            trackConnection(UserInputService.InputEnded:Connect(function(input)
                if isSessionStale() then return end
                if sDragging and isPointer(input) then
                    sDragging = false
                    page.ScrollingEnabled = true
                end
            end))

            valueBox.FocusLost:Connect(function()
                local num = tonumber(valueBox.Text)
                if num then
                    applySliderValue(math.clamp(num, min, max), true)
                else
                    valueBox.Text = tostring(currentValue)
                end
            end)

            if not homeFlag then
                ElementSnapshots[elementId] = function() return currentValue end
            end
            applySavedElementState(elementId, homeFlag, function(saved)
                if type(saved) == "number" then
                    -- Restores knob position, progress bar length and the value box together
                    applySliderValue(math.clamp(saved, min, max), true)
                end
            end)
            return container
        end

        -- Shares addAura, addImageAura and resolveImageConnection at CreateWindow scope
        
        function TabData:CreateImage(imageName, imageConnection, captionText, forceHome)
            local homeFlag = resolveHome(forceHome)
            local elementId = makeElementId("Image", imageName)
            local hasCaption = (captionText ~= nil and tostring(captionText) ~= "")
            local holderHeight = hasCaption and 155 or 132

            local holder = createHolder(holderHeight, 8)
            local container = createSurface(holder, "Frame", {ClipsDescendants = true})

            local imgAreaHeight = hasCaption and (holderHeight - 34) or (holderHeight - 12)
            local imageLabel = new("ImageLabel", container, {
                Size = UDim2.new(1, -12, 0, imgAreaHeight),
                Position = UDim2.new(0, 6, 0, 6),
                BackgroundTransparency = 1,
                Image = "",
                ScaleType = Enum.ScaleType.Stretch,
                ZIndex = 2
            })
            round(imageLabel, 6)
            local loadingLabel = createLoadingLabel(imageLabel)

            local captionLabel = nil
            if hasCaption then
                captionLabel = new("TextLabel", container, {
                    Size = UDim2.new(1, -20, 0, 20),
                    Position = UDim2.new(0, 10, 1, -24),
                    BackgroundTransparency = 1,
                    Text = tostring(captionText),
                    TextColor3 = MUTED,
                    Font = Enum.Font.Gotham,
                    TextSize = 11,
                    TextTruncate = Enum.TextTruncate.AtEnd,
                    TextXAlignment = Enum.TextXAlignment.Center,
                    ZIndex = 3
                })
            end

            local currentSource = imageConnection
            local resolvedSource = nil
            local currentMeta = nil
            local requestId = 0
            local entry = nil
            local resolvedHook = nil

            local function applyImageSource(nextSource)
                currentSource = nextSource
                resolvedSource = nil
                currentMeta = nil
                requestId += 1
                local myRequest = requestId
                stopGif(imageLabel)
                loadingLabel.Visible = false
                if isHttpSource(nextSource) then
                    loadingLabel.Visible = true
                    task.delay(LOADING_TIMEOUT, function()
                        if myRequest == requestId then
                            loadingLabel.Visible = false
                        end
                    end)
                end
                if entry then
                    entry.Image = currentSource
                    entry.Source = currentSource
                    entry.GifMeta = nil
                end
                if nextSource == nil or tostring(nextSource) == "" then
                    imageLabel.Image = ""
                    refreshFloatingButtonsForElement(elementId)
                    return
                end
                resolveImageConnection(nextSource, function(resolvedAsset, meta)
                    -- Ignore answers that belong to an older source
                    if myRequest ~= requestId then return end
                    if resolvedAsset and resolvedAsset ~= "" then
                        loadingLabel.Visible = false
                        resolvedSource = resolvedAsset
                        currentMeta = meta
                        if entry then
                            entry.Image = resolvedAsset
                            entry.GifMeta = meta
                        end
                    end
                    if imageLabel and imageLabel.Parent then
                        imageLabel.Image = resolvedAsset or ""
                        playGif(imageLabel, meta)
                    end
                    if resolvedHook and resolvedAsset and resolvedAsset ~= "" then
                        pcall(resolvedHook, resolvedAsset, meta)
                    end
                    refreshFloatingButtonsForElement(elementId)
                end, function()
                    -- Failed or unusable download: stop the indicator, leave the frame empty and
                    -- invalidate this request so the next source starts from a clean state
                    if myRequest ~= requestId then return end
                    requestId += 1
                    resolvedSource = nil
                    currentMeta = nil
                    loadingLabel.Visible = false
                    if entry then
                        entry.GifMeta = nil
                    end
                    if imageLabel and imageLabel.Parent then
                        imageLabel.Image = ""
                    end
                    refreshFloatingButtonsForElement(elementId)
                end)
            end

            if not homeFlag then
                entry = {
                    Type = "Image",
                    Label = imageName or "Image",
                    Image = currentSource,
                    Source = currentSource,
                    OnTrigger = function() end
                }
                attachFiveSecondHoldToCreateFloat(container, imageName or "Image", homeFlag, function()
                    entry.Image = resolvedSource or currentSource
                    entry.Source = currentSource
                    entry.GifMeta = currentMeta
                    createFloatingFromEntry(elementId, entry)
                end)
                registerFloatingSource(elementId, entry)
            end
            
            applyImageSource(imageConnection)

            local apiProxy = setmetatable({
                Instance = container,
                GetSource = function()
                    return resolvedSource or currentSource
                end,
                GetMeta = function()
                    return currentMeta
                end,
                SetOnResolved = function(_, fn)
                    resolvedHook = fn
                end,
                SetImage = function(_, nextSource, nextCaption)
                    if nextCaption ~= nil and captionLabel then
                        captionLabel.Text = tostring(nextCaption)
                    end
                    applyImageSource(nextSource)
                end,
                SetCaption = function(_, nextCaption)
                    if captionLabel and nextCaption ~= nil then
                        captionLabel.Text = tostring(nextCaption)
                    end
                end
            }, {
                __index = function(_, k)
                    return container[k]
                end,
                __newindex = function(_, k, v)
                    container[k] = v
                end
            })

            return apiProxy
        end
        
        function TabData:CreateLabel(labelText)
        local label = new("TextLabel", page, {
                Size = UDim2.new(0.9, 0, 0, 30),
                BackgroundTransparency = 1,
                Text = "  " .. labelText,
                TextColor3 = Color3.fromRGB(180, 185, 195),
                Font = Enum.Font.GothamMedium,
                TextSize = 13,
                TextXAlignment = Enum.TextXAlignment.Left
            })
            return label
        end
        
        function TabData:CreateTextBox(boxName, placeholder, callback, forceHome)
            local homeFlag = resolveHome(forceHome)
            local elementId = makeElementId("TextBox", boxName)
            local holder = createHolder(45, 8)
            local container = createSurface(holder, "Frame")
            local stroke = container:FindFirstChildOfClass("UIStroke")

            createTitle(container, boxName, 0.4)

            local inputBox = new("TextBox", container, {
                Size = UDim2.new(0, 150, 0, 30),
                Position = UDim2.new(1, -165, 0.5, -15),
                Text = "",
                PlaceholderText = placeholder or "Type...",
                PlaceholderColor3 = Color3.fromRGB(120, 125, 135),
                TextColor3 = WHITE,
                Font = Enum.Font.Gotham,
                TextSize = 12,
                TextXAlignment = Enum.TextXAlignment.Left,
                ClipsDescendants = true,
                BorderSizePixel = 0,
                ClearTextOnFocus = false
            })
            bindBg(inputBox, "BackgroundColor3", -0.4)
            round(inputBox, 8)

            -- Opens the large centered editor (wrapping + vertical scroll) for this text box
            local expandButton = new("TextButton", container, {
                Position = UDim2.new(1, -196, 0.5, -12),
                Size = UDim2.fromOffset(24, 24),
                BackgroundTransparency = 1,
                Text = "",
                AutoButtonColor = false
            })
            new("ImageLabel", expandButton, {
                Position = UDim2.fromOffset(2, 2),
                Size = UDim2.fromOffset(20, 20),
                BackgroundTransparency = 1,
                Image = "rbxassetid://132714802388063",
                ScaleType = Enum.ScaleType.Fit
            })
            expandButton.MouseButton1Click:Connect(function()
                openLargeTextEditor(boxName, inputBox.Text, function(text)
                    inputBox.Text = text
                    if callback then
                        pcall(function() callback(text, false) end)
                    end
                    recordElementState(elementId, text, homeFlag)
                    refreshFloatingButtonsForElement(elementId)
                end, inputBox.PlaceholderText)
            end)

            inputBox.Focused:Connect(function()
                tween(stroke, 0.2, {Color = mix(Theme.Primary, 0.3)})
            end)

            inputBox.FocusLost:Connect(function(enterPressed)
                tween(stroke, 0.2, {Color = mix(Theme.Background, 0.18)})
                if callback then
                    pcall(function() callback(inputBox.Text, enterPressed) end)
                end
                recordElementState(elementId, inputBox.Text, homeFlag)
            end)

            if not homeFlag then
                local function triggerTextBoxFloat(typedText, enterPressed)
                    if typedText ~= nil then
                        inputBox.Text = tostring(typedText)
                        recordElementState(elementId, inputBox.Text, homeFlag)
                    end
                    if callback then
                        pcall(function() callback(inputBox.Text, enterPressed == true) end)
                    end
                end

                local entry = {
                    Type = "TextBox",
                    Label = boxName,
                    OnTrigger = triggerTextBoxFloat,
                    GetActiveState = function() return inputBox.Text ~= "" end
                }

                local wasHold = attachFiveSecondHoldToCreateFloat(container, boxName, homeFlag, function()
                    createFloatingFromEntry(elementId, entry)
                end)

                inputBox.Focused:Connect(function()
                    if wasHold() then
                        pcall(function() inputBox:ReleaseFocus() end)
                    end
                end)

                inputBox:GetPropertyChangedSignal("Text"):Connect(function()
                    refreshFloatingButtonsForElement(elementId)
                end)

                ElementSnapshots[elementId] = function() return inputBox.Text end
                registerFloatingSource(elementId, entry)
            end
            applySavedElementState(elementId, homeFlag, function(saved)
                if type(saved) == "string" then
                    inputBox.Text = saved
                    if callback then
                        pcall(function() callback(saved, false) end)
                    end
                end
            end)

            return container
        end
        
        function TabData:CreateParagraph(paragraphTitle, content, forceHome)
            content = tostring(content or "")
            -- Registered like every other control so the Search bar can match its title and text
            makeElementId("Paragraph", paragraphTitle)
            pendingSearchName = tostring(paragraphTitle) .. " " .. content

            local okBounds, textBounds = pcall(function()
                return TextService:GetTextSize(content, 13, Enum.Font.Gotham, Vector2.new(300, 10000))
            end)
            if not okBounds or typeof(textBounds) ~= "Vector2" then
                -- Fallback estimate when TextService fails on some devices
                local explicitBreaks = select(2, content:gsub("\n", ""))
                textBounds = Vector2.new(300, (math.max(1, math.ceil(#content / 40)) + explicitBreaks) * 16)
            end
            local height = 36 + textBounds.Y + 14

            local holder = createHolder(height, 8)
            local container = createSurface(holder, "Frame")

            new("TextLabel", container, {
                Size = UDim2.new(1, -30, 0, 22),
                Position = UDim2.new(0, 15, 0, 8),
                BackgroundTransparency = 1,
                Text = paragraphTitle,
                TextColor3 = WHITE,
                Font = Enum.Font.GothamBold,
                TextSize = 14,
                TextXAlignment = Enum.TextXAlignment.Left
            })

            new("TextLabel", container, {
                Size = UDim2.new(1, -30, 0, textBounds.Y + 4),
                Position = UDim2.new(0, 15, 0, 34),
                BackgroundTransparency = 1,
                Text = content,
                TextColor3 = MUTED,
                Font = Enum.Font.Gotham,
                TextSize = 13,
                TextWrapped = true,
                TextXAlignment = Enum.TextXAlignment.Left,
                TextYAlignment = Enum.TextYAlignment.Top
            })

            return container
        end

        function TabData:CreateColorPicker(pickerName, defaultColor, callback, forceHome)
            local homeFlag = resolveHome(forceHome)
            local elementId = makeElementId("ColorPicker", pickerName)
            local currentColor = defaultColor or DEFAULT_PRIMARY
            local holder = createHolder(45, 8)
            local container = createSurface(holder, "Frame", {ClipsDescendants = true})

            local topBar = new("TextButton", container, {
                Size = UDim2.new(1, 0, 0, 45),
                BackgroundTransparency = 1,
                Text = "",
                AutoButtonColor = false
            })

            createTitle(topBar, pickerName, 0.4)

            local swatch = new("Frame", topBar, {
                Size = UDim2.new(0, 40, 0, 22),
                Position = UDim2.new(1, -55, 0.5, -11),
                BackgroundColor3 = currentColor,
                BorderSizePixel = 0
            })
            round(swatch, 8)

            local picker, hexBox

            local function apply(color)
                currentColor = color
                swatch.BackgroundColor3 = color
                if hexBox and not hexBox:IsFocused() then
                    hexBox.Text = toHex(color)
                end
                if callback then
                    pcall(function() callback(color) end)
                end
                recordElementState(elementId, toRGB(color), homeFlag)
            end

            hexBox = createHexBox(
                topBar,
                UDim2.new(1, -145, 0.5, -12),
                UDim2.new(0, 80, 0, 24),
                currentColor,
                function() return currentColor end,
                function(color)
                    picker.Set(color)
                    apply(color)
                end
            )

            picker = createHSVPicker(
                container,
                UDim2.new(0, 15, 0, 55),
                UDim2.new(1, -30, 0, 160),
                currentColor,
                apply,
                page
            )

            if not homeFlag then
                ElementSnapshots[elementId] = function() return toRGB(currentColor) end
            end
            applySavedElementState(elementId, homeFlag, function(saved)
                if type(saved) == "table" and #saved == 3 then
                    local color = fromRGBTable(saved)
                    picker.Set(color)
                    apply(color)
                    hexBox.Text = toHex(color)
                end
            end)

            local isExpanded = false
            topBar.MouseButton1Click:Connect(function()
                isExpanded = not isExpanded
                tween(holder, 0.25, {
                    Size = UDim2.new(0.9, 0, 0, isExpanded and 227 or 45)
                })
            end)

            return container
        end

        function TabData:CreateKeybind(bindName, defaultKey, callback, isMenuKey, forceHome)
            local homeFlag = resolveHome(forceHome)
            local elementId = makeElementId("Keybind", bindName)
            if type(defaultKey) == "string" then
                local ok, key = pcall(function() return Enum.KeyCode[defaultKey] end)
                defaultKey = ok and key or Enum.KeyCode.Unknown
            end

            local bind = {Key = defaultKey or Enum.KeyCode.Unknown}
            bind.Callback = function()
                if isMenuKey then
                    Window:Toggle()
                end
                if callback then
                    pcall(callback, bind.Key)
                end
            end

            local holder = createHolder(45, 8)
            local container = createSurface(holder, "Frame")

            createTitle(container, bindName, 0.4)

            local keyButton = new("TextButton", container, {
                Size = UDim2.new(0, 90, 0, 28),
                Position = UDim2.new(1, -105, 0.5, -14),
                Text = "",
                TextColor3 = WHITE,
                Font = Enum.Font.GothamBold,
                TextSize = 12,
                BorderSizePixel = 0,
                AutoButtonColor = false
            })
            bindBg(keyButton, "BackgroundColor3", -0.4)
            round(keyButton, 8)
            local keyStroke = addStroke(keyButton, 1.2)

            bind.Refresh = function()
                if bind.Key == Enum.KeyCode.Unknown then
                    keyButton.Text = "None"
                else
                    keyButton.Text = bind.Key.Name
                end
                tween(keyStroke, 0.15, {Color = mix(Theme.Background, 0.18)})
            end

            keyButton.MouseButton1Click:Connect(function()
                -- Pressing the same button again cancels the key wait
                if listeningBind == bind then
                    listeningBind = nil
                    bind.Refresh()
                    return
                end
                if listeningBind and listeningBind ~= bind then
                    listeningBind.Refresh()
                end
                listeningBind = bind
                keyButton.Text = "..."
                tween(keyStroke, 0.15, {Color = Theme.Primary})
            end)

            bind.OnChanged = function()
                recordElementState(elementId, bind.Key.Name, homeFlag)
            end
            if not homeFlag then
                ElementSnapshots[elementId] = function() return bind.Key.Name end
            end
            applySavedElementState(elementId, homeFlag, function(saved)
                if type(saved) == "string" then
                    local ok, key = pcall(function() return Enum.KeyCode[saved] end)
                    if ok and key then
                        bind.Key = key
                    end
                end
            end)

            table.insert(Keybinds, bind)
            bind.Refresh()
            return container
        end

        return TabData
    end

    HomePage = new("ScrollingFrame", PageContainer, {
        Name = "HomePage",
        Size = UDim2.new(1, 0, 1, 0),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        ScrollBarThickness = 5,
        Visible = false,
        Active = true,
        ScrollingDirection = Enum.ScrollingDirection.Y
    })
    bindPrimary(HomePage, "ScrollBarImageColor3", 0.4)
    new("UIPadding", HomePage, {PaddingTop = UDim.new(0, 20)})
    local HomeLayout = new("UIListLayout", HomePage, {
        Padding = UDim.new(0, 18),
        HorizontalAlignment = Enum.HorizontalAlignment.Center,
        SortOrder = Enum.SortOrder.LayoutOrder
    })
    HomeLayout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
        HomePage.CanvasSize = UDim2.new(0, 0, 0, HomeLayout.AbsoluteContentSize.Y + 40)
    end)

    do
        local function createHomePicker(pickerTitle, key)
            local holder = new("Frame", HomePage, {
                Size = UDim2.new(0.9, 0, 0, 215),
                BackgroundTransparency = 1,
                BorderSizePixel = 0
            })
            holder:SetAttribute("NemoZ_Search", string.lower(pickerTitle))
            addAura(holder, 12, COMPONENT_EXTRAS, COMPONENT_TRANSPARENCY)

            local card = new("Frame", holder, {
                Size = UDim2.new(1, 0, 1, 0),
                BorderSizePixel = 0
            })
            bindBg(card, "BackgroundColor3", -0.2)
            round(card, 12)
            addStroke(card, 1.5)

            new("TextLabel", card, {
                Size = UDim2.new(0.4, 0, 0, 26),
                Position = UDim2.new(0, 15, 0, 6),
                BackgroundTransparency = 1,
                Text = pickerTitle,
                TextColor3 = WHITE,
                Font = Enum.Font.GothamBold,
                TextSize = 13,
                TextXAlignment = Enum.TextXAlignment.Left
            })

            local swatch = new("Frame", card, {
                Size = UDim2.new(0, 34, 0, 20),
                Position = UDim2.new(1, -49, 0, 9),
                BackgroundColor3 = Theme[key],
                BorderSizePixel = 0
            })
            round(swatch, 8)

            local picker, hexBox

            local function apply(color)
                Theme[key] = color
                swatch.BackgroundColor3 = color
                if hexBox and not hexBox:IsFocused() then
                    hexBox.Text = toHex(color)
                end
                fireTheme()
                scheduleSave()
            end

            hexBox = createHexBox(
                card,
                UDim2.new(1, -135, 0, 7),
                UDim2.new(0, 80, 0, 24),
                Theme[key],
                function() return Theme[key] end,
                function(color)
                    picker.Set(color)
                    apply(color)
                end
            )

            picker = createHSVPicker(
                card,
                UDim2.new(0, 12, 0, 38),
                UDim2.new(1, -24, 1, -50),
                Theme[key],
                apply,
                HomePage
            )

            table.insert(HomePickers, function()
                picker.Set(Theme[key])
                swatch.BackgroundColor3 = Theme[key]
                hexBox.Text = toHex(Theme[key])
            end)
        end

        makeSection(HomePage, "Theme Colors")
        createHomePicker("Primary", "Primary")
        createHomePicker("Background", "Background")

        -- Everything in Home is created with isHome = true: never saved, never restored,
        -- and never turned into a floating button.
        local HomeApi = buildTabApi(HomePage, true, "Home")

        -- Media: the source string is saved on its own key (like the theme colors);
        -- the image itself and its floating copy are never saved.
        makeSection(HomePage, "Media")

        local function normalizeMediaSource(raw)
            local str = tostring(raw or ""):match("^%s*(.-)%s*$")
            if str == "" then return nil end
            if str:match("^%d+$") then return str end
            if str:lower():match("^rbxassetid://%d+$") then return str end
            if isHttpSource(str) then return str end
            return nil
        end

        local homeMedia
        local homeMediaBox

        local function applyHomeMediaSource(raw)
            local source = normalizeMediaSource(raw) or ""
            if homeMedia then
                homeMedia:SetImage(source)
            end
            local list = FloatingButtonRegistry[HOME_MEDIA_FLOAT_ID]
            if list then
                for _, item in ipairs(list) do
                    if item.SetImage and item.Button and item.Button.Parent then
                        pcall(item.SetImage, source)
                    end
                end
            end
        end

        local mediaContainer = HomeApi:CreateTextBox('Image ID/HTTP & web(Equivalent "."links)', "ID or http", function(text)
            HomeMediaSource = tostring(text or ""):match("^%s*(.-)%s*$")
            scheduleSave()
            applyHomeMediaSource(HomeMediaSource)
        end, true)
        -- The label is long: let it wrap on two small lines instead of running under the input
        local mediaTitle = mediaContainer:FindFirstChildOfClass("TextLabel")
        if mediaTitle then
            mediaTitle.TextWrapped = true
            mediaTitle.TextSize = 11
        end
        homeMediaBox = mediaContainer:FindFirstChildOfClass("TextBox")
        if homeMediaBox then
            homeMediaBox.Text = HomeMediaSource
        end

        homeMedia = HomeApi:CreateImage("Home Media", "", nil, true)
        -- When the Home image finishes loading, push the resolved image + GIF frames to the live floating copy
        homeMedia:SetOnResolved(function(asset, meta)
            local list = FloatingButtonRegistry[HOME_MEDIA_FLOAT_ID]
            if list then
                for _, item in ipairs(list) do
                    if item.SetResolved and item.Button and item.Button.Parent then
                        pcall(item.SetResolved, asset, meta)
                    end
                end
            end
        end)
        applyHomeMediaSource(HomeMediaSource)

        -- Hold 5s on the image to create a floating copy (hold 5s on the copy removes it)
        attachFiveSecondHoldToCreateFloat(homeMedia.Instance, "Home Media", false, function()
            local source = normalizeMediaSource(HomeMediaSource)
            if not source then
                -- No valid link yet: give a short red flash instead of silently doing nothing
                local flashStroke = homeMedia.Instance:FindFirstChildOfClass("UIStroke")
                if flashStroke then
                    flashStroke.Color = Color3.fromRGB(255, 90, 90)
                    tween(flashStroke, 0.6, {Color = mix(Theme.Primary, 0.15)})
                end
                return
            end
            createFloatingFromEntry(HOME_MEDIA_FLOAT_ID, {
                Type = "Image",
                Label = "Home Media",
                Image = homeMedia:GetSource() or source,
                GifMeta = homeMedia:GetMeta(),
                NoSave = true,
                OnTrigger = function() end
            })
        end)

        table.insert(HomePickers, function()
            if homeMediaBox then
                homeMediaBox.Text = HomeMediaSource
            end
            applyHomeMediaSource(HomeMediaSource)
        end)

        -- 3D overlay button: the on/off state is kept only in code (never drawn on the button).
        -- Every press flips the state and runs the overlay script (the script handles its own toggling).
        makeSection(HomePage, "3D Overlay")

        local OVERLAY_URL = "https://raw.githubusercontent.com/Tranhoanam/Test-2/refs/heads/main/3D_Character_Viewport_Overlay.lua"
        local overlayState = false

        local function runOverlayScript()
            local okGet, source = pcall(function()
                return game:HttpGet(OVERLAY_URL)
            end)
            if not okGet or type(source) ~= "string" or source == "" then
                return false
            end
            -- 404 / rate-limit pages are HTML, not Lua: refuse them before loadstring
            local head = source:sub(1, 200):lower()
            if head:match("^%s*<!doctype") or head:match("^%s*<html") then
                return false
            end
            if type(loadstring) ~= "function" then
                return false
            end
            local chunk = loadstring(source)
            if type(chunk) ~= "function" then
                return false
            end
            return (pcall(chunk))
        end

        -- Reload while the previous state was true: press once automatically and fall back to false.
        -- The shared flag is reset first, so this happens exactly once per load.
        if env.NemoZ_Overlay3DState == true then
            env.NemoZ_Overlay3DState = false
            overlayState = false
            task.spawn(runOverlayScript)
        end

        HomeApi:CreateButton("3D Character Viewport Overlay", function()
            overlayState = not overlayState
            env.NemoZ_Overlay3DState = overlayState
            -- Network + loadstring run off the UI thread and inside pcall, so a failure never breaks the UI
            task.spawn(runOverlayScript)
        end, true)

        makeSection(HomePage, "History")
        HomeApi:CreateToggle("Save history", function(enabled)
            SaveHistoryEnabled = not not enabled
            if SaveHistoryEnabled then
                snapshotAllHistory()
            else
                SavedElementStates = {}
                SavedFloatingButtons = {}
                destroyAllFloatingButtons()
            end
            scheduleSave()
        end, true, SaveHistoryEnabled)

        HomeApi:CreateParagraph(
            "Help & Slash Commands",
            "[1. Interface & Position]\n" ..
            "• /e between or /e center: Moves the main menu, the mini bar and every floating button back to a safe center position.\n\n" ..
            "[2. 3D Character Viewport Overlay Commands]\n" ..
            "• /e player <username>: Switches the 3D Overlay to that player's avatar.\n" ..
            "• /e player <username> r6 | r15: Switches to that player's avatar with an R6 or R15 rig.\n" ..
            "• /e player me | self | reset: Resets the 3D Overlay back to your own avatar.\n" ..
            "• /e r6 | r15: Switches the 3D Overlay rig between R6 and R15.\n\n" ..
            "[3. Quick Actions (Mobile & PC)]\n" ..
            "• Hold 5s on a button/toggle/image (outside Home): Creates a compact floating button. Sliding your finger more than 8px cancels the countdown.\n" ..
            "• Hold 5s on a floating button: Removes that floating button.\n\n" ..
            "[4. Saved Settings (Save history)]\n" ..
            "• On: Automatically saves and restores the state of controls outside Home, plus floating buttons, when the script is run again.\n" ..
            "• Off: Clears the saved state history and floating buttons.\n" ..
            "• Note: Home (Theme Colors, Media, 3D Overlay) works independently and is never overwritten by Save history.\n\n" ..
            "[5. Media & HTTP Image Links]\n" ..
            "• Formats are detected automatically from the file signature: .png, .jpg, .jpeg, .jfif, .pjpeg, .pjp, .webp, .avif, .gif, .bmp, .ico (and .bin links).\n" ..
            "• Not every extension or link is guaranteed to display, because of size limits, the network or the engine.\n\n" ..
            "[6. FPS / PING / LOSS]\n" ..
            "• FPS & PING: Measured directly on the client.\n" ..
            "• LOSS: Below 1% keeps the normal color; 1% and above turns red. A ~ means an automatic client-side estimate, for reference only; it does not replace packet loss measured with an external network tool.\n" ..
            "• When LOSS turns red: open Performance Stats / Developer Console in game and run a continuous ping or mtr/traceroute with an outside network tool to compare.\n" ..
            "• Outside network drops many packets: check the modem/router, change the Wi-Fi channel or switch to 4G/5G.\n" ..
            "• Outside network is stable (0%) but the game still stutters: suspect the route to the server, server load or a script/executor conflict.\n" ..
            "• To enter a value measured elsewhere: Window:SetLoss(percent) shows it (no ~); Window:SetLoss(nil) returns to the automatic estimate.",
            true
        )
    end

    local function refreshHome()
        for _, refresh in ipairs(HomePickers) do
            refresh()
        end
    end

    local MiniScreenGui = Instance.new("ScreenGui", TargetParent)
    MiniScreenGui.Name = "NemoZ_DeltaCustomMiniMenu"
    MiniScreenGui.IgnoreGuiInset = true

    local MINI_W, MINI_H = 135, 40
    local MINI_WING = 14          -- size of the inverted (concave) corner wings
    local MINI_TOP_EXT = 14       -- body extends above the screen edge so its top corners stay square at the top
    local MINI_COLOR_TOP = Color3.fromRGB(18, 19, 23)
    local MINI_COLOR_FREE = Color3.fromRGB(24, 26, 32)

    -- Logical frame: only carries position/size and input; every visual lives in its children
    local MiniMainFrame = Instance.new("Frame", MiniScreenGui)
    MiniMainFrame.Name = "MainFrame"
    MiniMainFrame.Size = UDim2.new(0, MINI_W, 0, MINI_H)
    MiniMainFrame.Position = UDim2.new(0.5, -67, 0, 0)
    MiniMainFrame.BackgroundTransparency = 1
    MiniMainFrame.BorderSizePixel = 0
    MiniMainFrame.Active = true
    MiniMainFrame.ZIndex = 2
    MiniMainFrame.Visible = false

    local MiniBody = Instance.new("Frame", MiniMainFrame)
    MiniBody.Name = "Body"
    MiniBody.Size = UDim2.fromOffset(MINI_W, MINI_H + MINI_TOP_EXT)
    MiniBody.Position = UDim2.fromOffset(0, -MINI_TOP_EXT)
    MiniBody.BackgroundColor3 = MINI_COLOR_TOP
    MiniBody.BorderSizePixel = 0
    MiniBody.Active = false
    MiniBody.ZIndex = 1

    local MiniUICorner = Instance.new("UICorner", MiniBody)
    MiniUICorner.CornerRadius = UDim.new(0, 12)

    local MiniUIStroke = Instance.new("UIStroke", MiniBody)
    MiniUIStroke.Thickness = 1
    MiniUIStroke.Color = Color3.fromRGB(45, 47, 56)
    MiniUIStroke.Transparency = 1

    -- Concave fillet wing: a clipped square whose filled part is the area outside a circle
    -- centred on the square's lower outer corner (drawn as a thick UIStroke ring).
    local MiniWings = {}
    local function makeMiniWing(isLeft)
        local holder = Instance.new("Frame", MiniMainFrame)
        holder.Name = isLeft and "WingLeft" or "WingRight"
        holder.AnchorPoint = Vector2.new(isLeft and 1 or 0, 0)
        holder.Position = UDim2.new(isLeft and 0 or 1, 0, 0, 0)
        holder.Size = UDim2.fromOffset(MINI_WING, MINI_WING)
        holder.BackgroundTransparency = 1
        holder.BorderSizePixel = 0
        holder.ClipsDescendants = true
        holder.Active = false
        holder.Visible = false
        holder.ZIndex = 1

        local scale = Instance.new("UIScale", holder)
        scale.Scale = 0.001

        local circle = Instance.new("Frame", holder)
        circle.Size = UDim2.fromOffset(MINI_WING * 2, MINI_WING * 2)
        circle.Position = UDim2.fromOffset(isLeft and -MINI_WING or 0, 0)
        circle.BackgroundTransparency = 1
        circle.BorderSizePixel = 0
        circle.Active = false
        local circleCorner = Instance.new("UICorner", circle)
        circleCorner.CornerRadius = UDim.new(0.5, 0)
        local ring = Instance.new("UIStroke", circle)
        ring.Thickness = MINI_WING
        ring.Color = MINI_COLOR_TOP
        ring.ApplyStrokeMode = Enum.ApplyStrokeMode.Border

        table.insert(MiniWings, {holder = holder, scale = scale})
    end
    makeMiniWing(true)
    makeMiniWing(false)

    -- Content is clipped to the body width so "open" slides into the drag icon when collapsed
    local MiniContent = Instance.new("Frame", MiniMainFrame)
    MiniContent.Name = "Content"
    MiniContent.Size = UDim2.fromOffset(MINI_W, MINI_H)
    MiniContent.BackgroundTransparency = 1
    MiniContent.BorderSizePixel = 0
    MiniContent.ClipsDescendants = true
    MiniContent.Active = false
    MiniContent.ZIndex = 3

    local MiniDragButton = Instance.new("ImageButton", MiniContent)
    MiniDragButton.Name = "DragButton"
    MiniDragButton.Size = UDim2.new(0, 40, 0, 40)
    MiniDragButton.Position = UDim2.new(0, 0, 0, 0)
    MiniDragButton.BackgroundTransparency = 1
    MiniDragButton.Image = "rbxassetid://94225529221725"
    MiniDragButton.ZIndex = 4

    local MiniDivider = Instance.new("Frame", MiniContent)
    MiniDivider.Name = "Divider"
    MiniDivider.Size = UDim2.new(0, 1, 0, 20)
    MiniDivider.Position = UDim2.new(0, 42, 0, 10)
    MiniDivider.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
    MiniDivider.BackgroundTransparency = 0.8
    MiniDivider.BorderSizePixel = 0
    MiniDivider.ZIndex = 4

    local MiniOpenButton = Instance.new("TextButton", MiniContent)
    MiniOpenButton.Name = "OpenButton"
    MiniOpenButton.Size = UDim2.new(0, 85, 0, 40)
    MiniOpenButton.Position = UDim2.new(0, 46, 0, 0)
    MiniOpenButton.BackgroundTransparency = 1
    MiniOpenButton.Text = "open"
    MiniOpenButton.TextColor3 = Color3.fromRGB(230, 235, 245)
    MiniOpenButton.TextSize = 15
    MiniOpenButton.Font = Enum.Font.GothamBold
    MiniOpenButton.ZIndex = 4

    -- Visual state machine: Dragging (circle) <-> Idle (pill), plus wings when docked at the top
    local miniDragActive = false
    local miniAtTop = true
    local miniLastKey = nil
    local miniWingToken = 0
    local miniOpenToken = 0
    local MINI_TWEEN = TweenInfo.new(0.24, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)

    local function miniGo(inst, props, animate)
        if animate then
            TweenService:Create(inst, MINI_TWEEN, props):Play()
        else
            for key, value in pairs(props) do
                inst[key] = value
            end
        end
    end

    local function applyMiniVisual(animate)
        local key = tostring(miniDragActive) .. "|" .. tostring(miniAtTop)
        if animate and key == miniLastKey then return end
        miniLastKey = key

        -- Expanded while idle, or while dragging along the top edge; a circle otherwise
        local expanded = (not miniDragActive) or miniAtTop
        local wingsOn = miniAtTop and not miniDragActive
        local bodyW = expanded and MINI_W or MINI_H
        local ext = miniAtTop and MINI_TOP_EXT or 0

        miniGo(MiniBody, {
            Size = UDim2.fromOffset(bodyW, MINI_H + ext),
            Position = UDim2.fromOffset(0, -ext),
            BackgroundColor3 = miniAtTop and MINI_COLOR_TOP or MINI_COLOR_FREE
        }, animate)
        miniGo(MiniUICorner, {CornerRadius = UDim.new(0, expanded and 12 or 20)}, animate)
        miniGo(MiniContent, {Size = UDim2.fromOffset(bodyW, MINI_H)}, animate)
        miniGo(MiniOpenButton, {
            Position = UDim2.new(0, expanded and 46 or 4, 0, 0),
            TextTransparency = expanded and 0 or 1
        }, animate)
        miniGo(MiniDivider, {BackgroundTransparency = expanded and 0.8 or 1}, animate)

        -- A collapsed (circle) mini bar must not react to taps on the hidden "open" text
        MiniOpenButton.Active = expanded
        miniOpenToken += 1
        local openToken = miniOpenToken
        if expanded then
            MiniOpenButton.Visible = true
        elseif animate then
            task.delay(0.26, function()
                if openToken == miniOpenToken and not isSessionStale() then
                    MiniOpenButton.Visible = false
                end
            end)
        else
            MiniOpenButton.Visible = false
        end

        miniWingToken += 1
        local token = miniWingToken
        if wingsOn then
            local function showWings()
                for _, wing in ipairs(MiniWings) do
                    wing.holder.Visible = true
                    if animate then
                        TweenService:Create(wing.scale, TweenInfo.new(0.28, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {Scale = 1}):Play()
                    else
                        wing.scale.Scale = 1
                    end
                end
            end
            if animate then
                -- Wings pop in after "open" has slid out
                task.delay(0.14, function()
                    if token == miniWingToken and not isSessionStale() then
                        showWings()
                    end
                end)
            else
                showWings()
            end
        else
            for _, wing in ipairs(MiniWings) do
                if animate then
                    TweenService:Create(wing.scale, TweenInfo.new(0.15, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {Scale = 0.001}):Play()
                else
                    wing.scale.Scale = 0.001
                end
            end
            local function hideWings()
                if token == miniWingToken then
                    for _, wing in ipairs(MiniWings) do
                        wing.holder.Visible = false
                    end
                end
            end
            if animate then
                task.delay(0.17, hideWings)
            else
                hideWings()
            end
        end
    end
    applyMiniVisual(false)

    local dragging, dragInput, dragStart, startPos

    local function updateMini(input)
        local delta = input.Position - dragStart
        -- A press without real movement is a click on "open", not a drag
        if not miniDragActive then
            if delta.Magnitude < 6 then return end
            miniDragActive = true
        end

        local vp = getViewportSize()
        local miniW = MiniMainFrame.Size.X.Offset
        local miniH = MiniMainFrame.Size.Y.Offset
        local baseX = startPos.X.Scale * vp.X + startPos.X.Offset
        local baseY = startPos.Y.Scale * vp.Y + startPos.Y.Offset
        local nextX = math.clamp(baseX + delta.X, 0, math.max(0, vp.X - miniW))
        local nextY = math.clamp(baseY + delta.Y, 0, math.max(0, vp.Y - miniH))

        miniAtTop = nextY <= 3
        if miniAtTop then
            MiniMainFrame.Position = UDim2.fromOffset(nextX, 0)
        else
            TweenService:Create(MiniMainFrame, TweenInfo.new(0.08), {Position = UDim2.fromOffset(nextX, nextY)}):Play()
        end
        applyMiniVisual(true)
    end

    local function beginMiniDrag(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            dragging = true
            miniDragActive = false
            dragStart = input.Position
            startPos = MiniMainFrame.Position
        end
    end
    trackConnection(MiniMainFrame.InputBegan:Connect(beginMiniDrag))
    trackConnection(MiniDragButton.InputBegan:Connect(beginMiniDrag))
    trackConnection(UserInputService.InputChanged:Connect(function(input)
        if isSessionStale() then return end
        -- Single place that moves the main window (also needs a recorded start position)
        if mainDragging and mainStartPos and mainDragStart and isMove(input) then
            local delta = input.Position - mainDragStart
            MainWindow.Position = UDim2.new(
                mainStartPos.X.Scale, mainStartPos.X.Offset + delta.X,
                mainStartPos.Y.Scale, mainStartPos.Y.Offset + delta.Y
            )
        end
        if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
            dragInput = input
            updateMini(input)
        end
    end))
    
    trackConnection(UserInputService.InputEnded:Connect(function(input)
        if isSessionStale() then return end
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            mainDragging = false
            if dragging then
                dragging = false
                if miniDragActive then
                    miniDragActive = false
                    applyMiniVisual(true)
                end
            end
        end
    end))
    
    trackConnection(Close.MouseButton1Click:Connect(function()
        MainWindow.Visible = false
        MiniMainFrame.Visible = true
    end))
    
    trackConnection(MiniOpenButton.MouseButton1Click:Connect(function()
        MainWindow.Visible = true
        MiniMainFrame.Visible = false
    end))

    local isMini = false
    local SearchApi = {}
    local MainFullSizeRef = {Value = Vector2.new(500, 300)}
    trackConnection(StatsButton.MouseButton1Click:Connect(function()
        isMini = not isMini
        if isMini and SearchApi.Close then
            SearchApi.Close()
        end
        Sidebar.Visible = not isMini
        PageContainer.Visible = not isMini
        local full = MainFullSizeRef.Value
        tween(MainWindow, 0.25, {
            Size = UDim2.fromOffset(full.X, isMini and 80 or full.Y)
        })
    end))

    trackConnection(HomeButton.MouseButton1Click:Connect(function()
        for _, setter in ipairs(Window.TabSetters) do
            setter(false)
        end
        for _, tabPage in ipairs(Window.TabPages) do
            tabPage.Visible = false
        end
        HomePage.Visible = true
    end))

    -- ===== Search: flat rounded button (same style as Home/Stats) left of Home; the input slides open to the left =====
    do
        local SEARCH_W, SEARCH_H = 36, 30
        local searchOpen = false
        local searchToken = 0

        local searchPill = new("Frame", Header, {
            AnchorPoint = Vector2.new(1, 0),
            Position = UDim2.new(0.57, -6, 0.1, 0),
            Size = UDim2.fromOffset(SEARCH_W, SEARCH_H),
            BorderSizePixel = 0,
            ClipsDescendants = true,
            ZIndex = 4
        })
        bindBg(searchPill, "BackgroundColor3", -0.1)
        round(searchPill, 8)

        local searchBox = new("TextBox", searchPill, {
            Position = UDim2.fromOffset(12, 0),
            Size = UDim2.fromOffset(120, SEARCH_H),
            BackgroundTransparency = 1,
            Text = "",
            PlaceholderText = "Search...",
            PlaceholderColor3 = MUTED,
            TextColor3 = WHITE,
            Font = Enum.Font.GothamMedium,
            TextSize = 12,
            TextXAlignment = Enum.TextXAlignment.Left,
            ClearTextOnFocus = false,
            ClipsDescendants = true,
            ZIndex = 5
        })

        local searchButton = new("TextButton", searchPill, {
            AnchorPoint = Vector2.new(1, 0),
            Position = UDim2.new(1, 0, 0, 0),
            Size = UDim2.fromOffset(SEARCH_W, SEARCH_H),
            BackgroundTransparency = 1,
            Text = "",
            AutoButtonColor = false,
            ZIndex = 6
        })

        -- Same hover / press feedback as styleHeaderButton, applied to the whole pill
        local searchScale = new("UIScale", searchPill, {Scale = 1})
        local searchPressed = false
        searchButton.MouseEnter:Connect(function()
            tween(searchPill, 0.15, {BackgroundColor3 = Theme.Primary})
        end)
        searchButton.MouseLeave:Connect(function()
            tween(searchPill, 0.15, {BackgroundColor3 = mix(Theme.Background, -0.1)})
            if searchPressed then
                searchPressed = false
                tween(searchScale, 0.16, {Scale = 1}, Enum.EasingStyle.Back)
            end
        end)
        searchButton.InputBegan:Connect(function(input)
            if isPointer(input) then
                searchPressed = true
                tween(searchScale, 0.08, {Scale = 0.92})
            end
        end)
        searchButton.InputEnded:Connect(function(input)
            if isPointer(input) and searchPressed then
                searchPressed = false
                tween(searchScale, 0.16, {Scale = 1}, Enum.EasingStyle.Back)
            end
        end)

        -- Magnifier drawn with frames (no asset needed): ring + handle
        local lens = new("Frame", searchButton, {
            Position = UDim2.fromOffset(10, 7),
            Size = UDim2.fromOffset(11, 11),
            BackgroundTransparency = 1,
            BorderSizePixel = 0,
            ZIndex = 7
        })
        roundFull(lens)
        new("UIStroke", lens, {
            Color = WHITE,
            Thickness = 1.8,
            ApplyStrokeMode = Enum.ApplyStrokeMode.Border
        })
        new("Frame", searchButton, {
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.fromOffset(22, 19),
            Size = UDim2.fromOffset(2, 7),
            Rotation = -45,
            BackgroundColor3 = WHITE,
            BorderSizePixel = 0,
            ZIndex = 7
        })

        -- Filtering only toggles Visible; nothing is created or destroyed while typing
        local function entryName(child)
            local named = child:GetAttribute("NemoZ_Search")
            if type(named) == "string" then
                return named
            end
            if child:IsA("TextLabel") then
                return string.lower(child.Text)
            end
            return nil
        end

        local function filterPage(page, query, tabMatches)
            local anyMatch = false
            for _, child in ipairs(page:GetChildren()) do
                if child:IsA("GuiObject") then
                    if query == "" then
                        if child:GetAttribute("NemoZ_SearchHidden") then
                            child:SetAttribute("NemoZ_SearchHidden", nil)
                            child.Visible = true
                        end
                    else
                        local name = entryName(child)
                        local matches = tabMatches or (name ~= nil and string.find(name, query, 1, true) ~= nil)
                        if name ~= nil and string.find(name, query, 1, true) ~= nil then
                            anyMatch = true
                        end
                        if matches then
                            if child:GetAttribute("NemoZ_SearchHidden") then
                                child:SetAttribute("NemoZ_SearchHidden", nil)
                                child.Visible = true
                            end
                        elseif child.Visible then
                            child:SetAttribute("NemoZ_SearchHidden", true)
                            child.Visible = false
                        end
                    end
                end
            end
            return anyMatch
        end

        local function applySearch(rawQuery)
            local query = string.lower((tostring(rawQuery or ""):gsub("^%s+", ""):gsub("%s+$", "")))
            filterPage(HomePage, query, false)
            for index, tabBtn in ipairs(Window.TabButtons) do
                local tabName = string.lower(tostring(Window.TabNames[index] or ""))
                local tabMatches = query ~= "" and string.find(tabName, query, 1, true) ~= nil
                local pageMatches = filterPage(Window.TabPages[index], query, tabMatches)
                tabBtn.Visible = (query == "") or tabMatches or pageMatches
            end
        end

        -- Debounced so fast typing on weak devices does not re-filter on every keystroke
        searchBox:GetPropertyChangedSignal("Text"):Connect(function()
            searchToken += 1
            local myToken = searchToken
            task.delay(0.12, function()
                if myToken == searchToken and not isSessionStale() then
                    applySearch(searchBox.Text)
                end
            end)
        end)

        local function setSearchOpen(open)
            searchOpen = open
            -- Room between the Header's left edge and the pill's right edge (Home sits at 57% of the Header)
            local roomWidth = math.floor(Header.AbsoluteSize.X * 0.57) - 6 - 16
            local openWidth = math.clamp(math.max(100, roomWidth), 100, 190)
            searchBox.Size = UDim2.fromOffset(openWidth - SEARCH_W - 12, SEARCH_H)
            tween(searchPill, 0.22, {
                Size = UDim2.fromOffset(open and openWidth or SEARCH_W, SEARCH_H)
            }, Enum.EasingStyle.Quint)
            -- The title would sit under the opened pill, so it fades out while open
            tween(Title, 0.15, {TextTransparency = open and 1 or 0})
            if open then
                task.delay(0.2, function()
                    if searchOpen and not isSessionStale() then
                        pcall(function() searchBox:CaptureFocus() end)
                    end
                end)
            else
                pcall(function() searchBox:ReleaseFocus() end)
                -- Closing clears the keyword and restores every tab and control
                searchBox.Text = ""
                searchToken += 1
                applySearch("")
            end
        end

        trackConnection(searchButton.MouseButton1Click:Connect(function()
            -- No searching while the window is collapsed to the Stats strip
            if isMini and not searchOpen then return end
            setSearchOpen(not searchOpen)
        end))
        SearchApi.Close = function()
            if searchOpen then
                setSearchOpen(false)
            end
        end
    end

    local function clampMiniFramePosition(targetPos)
        return clampGuiPositionToScreen(targetPos, MiniMainFrame.Size)
    end

    local function fitMainWindowToViewport()
        local vp = getViewportSize()
        local width = math.min(500, math.max(320, vp.X - 32))
        local height = math.min(300, math.max(220, vp.Y - 32))
        MainFullSizeRef.Value = Vector2.new(width, height)
        MainWindow.Size = UDim2.fromOffset(width, isMini and 80 or height)
        MainWindow.Position = clampGuiPositionToScreen(MainWindow.Position, MainWindow.Size)
        MiniMainFrame.Position = clampMiniFramePosition(MiniMainFrame.Position)
    end

    local function clampFloatingButtons()
        local floatingGui = TargetParent:FindFirstChild("NemoZ_FloatingGui")
        if floatingGui then
            for _, child in ipairs(floatingGui:GetChildren()) do
                if child:IsA("GuiObject") then
                    child.Position = clampGuiPositionToScreen(child.Position, child.Size)
                end
            end
        end
    end

    function Window:Center()
        mainDragging = false
        dragging = false
        miniDragActive = false
        dragStart = nil
        startPos = nil

        fitMainWindowToViewport()

        local vp = getViewportSize()
        local winW = MainWindow.Size.X.Offset
        local winH = MainWindow.Size.Y.Offset
        local centerX = math.clamp((vp.X - winW) * 0.5, 0, math.max(0, vp.X - winW))
        local centerY = math.clamp((vp.Y - winH) * 0.5, 0, math.max(0, vp.Y - winH))

        tween(MainWindow, 0.25, {
            Position = UDim2.fromOffset(centerX, centerY)
        }, Enum.EasingStyle.Back, Enum.EasingDirection.Out)

        local miniW = MiniMainFrame.Size.X.Offset
        local miniX = math.clamp((vp.X - miniW) * 0.5, 0, math.max(0, vp.X - miniW))
        MiniMainFrame.Position = clampMiniFramePosition(UDim2.fromOffset(miniX, 0))
        miniAtTop = true
        applyMiniVisual(true)

        clampFloatingButtons()

        if IntroDone and not MainWindow.Visible then
            MainWindow.Visible = true
            MiniMainFrame.Visible = false
        end
    end

    -- Initial fit + centering (no animation)
    do
        fitMainWindowToViewport()
        local vp = getViewportSize()
        local winW, winH = MainWindow.Size.X.Offset, MainWindow.Size.Y.Offset
        MainWindow.Position = UDim2.fromOffset(
            math.clamp((vp.X - winW) * 0.5, 0, math.max(0, vp.X - winW)),
            math.clamp((vp.Y - winH) * 0.5, 0, math.max(0, vp.Y - winH))
        )
    end

    -- Keep every window and floating button on screen when the viewport changes
    do
        local viewportConn
        local function onViewportChanged()
            fitMainWindowToViewport()
            clampFloatingButtons()
        end
        local function bindCamera()
            if viewportConn then
                viewportConn:Disconnect()
                viewportConn = nil
            end
            local camera = workspace.CurrentCamera
            if camera then
                viewportConn = trackConnection(camera:GetPropertyChangedSignal("ViewportSize"):Connect(onViewportChanged))
            end
        end
        bindCamera()
        trackConnection(workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(function()
            bindCamera()
            onViewportChanged()
        end))
    end

    -- Chat command: /e between or /e center
    if Player then
        trackConnection(Player.Chatted:Connect(function(message)
            if isSessionStale() then return end
            if UserInputService:GetFocusedTextBox() then return end
            local cleaned = tostring(message or ""):lower():match("^%s*(.-)%s*$")
            if cleaned == "/e between" or cleaned == "/e center" then
                Window:Center()
            end
        end))
    end

    -- Full teardown: connections, GUIs, floating buttons and every FeatureGuard
    function Window:Destroy()
        if env.NemoZ_Cleanup then pcall(env.NemoZ_Cleanup) end
        if env.NemoZ_RunAllCleanups then pcall(env.NemoZ_RunAllCleanups) end
        cleanupTempMediaFiles()
    end

    function Window:Toggle()
        if not IntroDone then return end
        local show = not MainWindow.Visible
        MainWindow.Visible = show
        MiniMainFrame.Visible = not show
    end

    function Window:SaveSettings()
        saveConfig()
    end

    function Window:LoadSettings()
        if loadConfig(true) then
            fireTheme()
            refreshHome()
            if SaveHistoryEnabled then
                restoreSavedFloatingButtons(ElementLookup)
            else
                destroyAllFloatingButtons()
            end
        end
    end
    
    function Window:SetTheme(primary, background)
        if primary then Theme.Primary = primary end
        if background then Theme.Background = background end
        fireTheme()
        refreshHome()
        scheduleSave()
    end

    function Window:ResetTheme()
        Theme.Primary = DEFAULT_PRIMARY
        Theme.Background = DEFAULT_BACKGROUND
        fireTheme()
        refreshHome()
        scheduleSave()
    end

    trackConnection(UserInputService.InputBegan:Connect(function(input, processed)
        if isSessionStale() then return end
        if input.UserInputType ~= Enum.UserInputType.Keyboard then return end
        if listeningBind then
            local bind = listeningBind
            listeningBind = nil
            if input.KeyCode ~= Enum.KeyCode.Escape then
                bind.Key = input.KeyCode
                if bind.OnChanged then pcall(bind.OnChanged) end
            end
            bind.Refresh()
            return
        end
        if processed then return end
        for _, bind in ipairs(Keybinds) do
            if bind.Key ~= Enum.KeyCode.Unknown and bind.Key == input.KeyCode then
                bind.Callback()
            end
        end
    end))

    -- LOSS indicator. The automatic value is only a client-side estimate: a short window of PING and
    -- receive-rate samples is checked for ping spikes that coincide with a stalled receive rate.
    -- A figure measured with an external tool can be shown with Window:SetLoss(percent).
    local lossManual = nil
    local lossWindow = {}
    local StatsService = nil
    pcall(function()
        StatsService = game:GetService("Stats")
    end)

    function Window:SetLoss(percent)
        local value = tonumber(percent)
        if value == nil or value ~= value then
            lossManual = nil
        else
            lossManual = math.clamp(value, 0, 100)
        end
    end

    local function estimateLossPercent(pingMs, recvKbps)
        table.insert(lossWindow, {ping = pingMs, recv = recvKbps})
        if #lossWindow > 20 then
            table.remove(lossWindow, 1)
        end
        if #lossWindow < 6 then
            return 0
        end

        local pings = {}
        local recvSum, recvCount = 0, 0
        for _, sample in ipairs(lossWindow) do
            pings[#pings + 1] = sample.ping
            if sample.recv then
                recvSum += sample.recv
                recvCount += 1
            end
        end
        table.sort(pings)
        local median = pings[math.ceil(#pings / 2)]
        local recvAverage = (recvCount > 0) and (recvSum / recvCount) or nil

        local suspicious = 0
        for _, sample in ipairs(lossWindow) do
            local spike = sample.ping > math.max(150, median * 2)
            local stalled = recvAverage ~= nil and sample.recv ~= nil
                and recvAverage > 5 and sample.recv < recvAverage * 0.1
            if spike and (stalled or sample.ping > median * 3) then
                suspicious += 1
            end
        end
        return suspicious / #lossWindow * 100
    end

    do
        local lastTick = tick()
        local frames = 0
        trackConnection(RunService.RenderStepped:Connect(function()
            frames = frames + 1
            if tick() - lastTick >= 0.5 then
                local fps = math.floor(frames / (tick() - lastTick))
                local success, pingVal = pcall(function() return Player:GetNetworkPing() end)
                local ping = success and math.floor(pingVal * 1000) or 0
                local normal = mix(Theme.Primary, 0.5)

                FpsLabel.Text = "FPS: " .. fps
                FpsLabel.TextColor3 = (fps < 30) and Color3.fromRGB(255, 50, 50) or normal

                PingLabel.Text = "PING: " .. ping
                PingLabel.TextColor3 = (ping > 100) and Color3.fromRGB(255, 50, 50) or normal

                local recvKbps = nil
                if StatsService then
                    local okRecv, recvValue = pcall(function()
                        return StatsService.DataReceiveKbps
                    end)
                    if okRecv and type(recvValue) == "number" then
                        recvKbps = recvValue
                    end
                end
                local autoLoss = estimateLossPercent(ping, recvKbps)

                local lossValue = lossManual or autoLoss
                local lossRounded = math.floor(lossValue + 0.5)
                -- Compact header text: only the current number and %. "LOSS:" = value set with
                -- Window:SetLoss, "LOSS~" = automatic client-side estimate.
                LossLabel.Text = (lossManual and "LOSS: " or "LOSS~") .. lossRounded .. "%"
                -- Under 1% keeps the normal color; 1% and above turns red
                LossLabel.TextColor3 = (lossRounded >= 1) and Color3.fromRGB(255, 50, 50) or normal

                lastTick = tick()
                frames = 0
            end
        end))
    end

    function Window:CreateTab(name, imageId)
        local TabData
        local isActive = false

        local tabBtn = new("TextButton", Sidebar, {
            Size = UDim2.new(0.9, 0, 0, 35),
            Text = name,
            Font = Enum.Font.GothamMedium,
            TextSize = 12,
            TextXAlignment = Enum.TextXAlignment.Center,
            BorderSizePixel = 0,
            AutoButtonColor = false
        })
        round(tabBtn, 8)

        local icon = new("ImageLabel", tabBtn, {
            Size = UDim2.new(0, 16, 0, 16),
            Position = UDim2.new(0, 8, 0.5, -8),
            BackgroundTransparency = 1,
            Image = imageId and ("rbxassetid://" .. tostring(imageId)) or ""
        })

        local function styleTab()
            local textColor = isActive and WHITE or Color3.fromRGB(150, 150, 150)
            tween(tabBtn, 0.2, {
                BackgroundColor3 = isActive and Theme.Primary or mix(Theme.Background, -0.15),
                TextColor3 = textColor
            })
            tween(icon, 0.2, {ImageColor3 = textColor})
        end
        onTheme(styleTab)

        local page = new("ScrollingFrame", PageContainer, {
            Size = UDim2.new(1, 0, 1, 0),
            BackgroundTransparency = 1,
            BorderSizePixel = 0,
            ScrollBarThickness = 5,
            Visible = false,
            Active = true,
            ScrollingDirection = Enum.ScrollingDirection.Y
        })
        bindPrimary(page, "ScrollBarImageColor3", 0.4)

        new("UIPadding", page, {PaddingTop = UDim.new(0, 20)})

        local pageLayout = new("UIListLayout", page, {
            Padding = UDim.new(0, 18),
            HorizontalAlignment = Enum.HorizontalAlignment.Center,
            SortOrder = Enum.SortOrder.LayoutOrder
        })

        pageLayout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
            page.CanvasSize = UDim2.new(0, 0, 0, pageLayout.AbsoluteContentSize.Y + 40)
        end)

        table.insert(Window.TabSetters, function(active)
            isActive = active
            styleTab()
        end)

        tabBtn.MouseButton1Click:Connect(function()
            for _, setter in ipairs(Window.TabSetters) do
                setter(false)
            end
            for _, tabPage in ipairs(Window.TabPages) do
                tabPage.Visible = false
            end
            HomePage.Visible = false
            isActive = true
            styleTab()
            page.Visible = true
        end)

        table.insert(Window.TabButtons, tabBtn)
        table.insert(Window.TabNames, name)
        table.insert(Window.TabPages, page)

        if #Window.TabButtons == 1 then
            isActive = true
            styleTab()
            page.Visible = true
        end

        TabData = buildTabApi(page, false, name)

        return TabData
    end

    return Window
end

return NemoZLibrary
