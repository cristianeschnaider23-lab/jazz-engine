--[[
    LKZ JAZZ ENGINE
    VERSION: 0.2.0

    CLIENT SIDE
    SMART NOTE DETECTION
    INDEPENDENT LANE CONTROLLERS
    HOLD NOTE ENGINE
    MULTI KEY ENGINE
    REGION CALIBRATION
    TIMING CALIBRATION
    LIVE MONITOR
]]

local Players = game:GetService("Players")
local UIS = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local GuiService = game:GetService("GuiService")

local Player = Players.LocalPlayer
local PlayerGui = Player:WaitForChild("PlayerGui")

local OLD = PlayerGui:FindFirstChild("LKZ_JAZZ_ENGINE")

if OLD then
    OLD:Destroy()
end

--==================================================
-- CONFIGURATION
--==================================================

local CONFIG = {
    Version = "0.2.0",

    TimingOffset = 0,
    TapDuration = 0.045,

    MinimumWidth = 100,
    MinimumHeight = 150,

    DefaultHitLine = 0.895,

    MinimumVelocity = 12,
    HoldMissingGrace = 0.10,

    Theme = {
        Background = Color3.fromRGB(12, 12, 16),
        Secondary = Color3.fromRGB(23, 23, 29),
        Red = Color3.fromRGB(235, 35, 55),
        Green = Color3.fromRGB(40, 235, 130),
        White = Color3.fromRGB(245, 245, 245),
        Gray = Color3.fromRGB(140, 140, 155),
        Yellow = Color3.fromRGB(255, 210, 105)
    },

    Lanes = {
        {
            Name = "S",
            Key = Enum.KeyCode.S,
            Color = Color3.fromRGB(255, 184, 102),
            Hue = 0.09
        },

        {
            Name = "F",
            Key = Enum.KeyCode.F,
            Color = Color3.fromRGB(230, 100, 135),
            Hue = 0.96
        },

        {
            Name = "J",
            Key = Enum.KeyCode.J,
            Color = Color3.fromRGB(75, 190, 215),
            Hue = 0.53
        },

        {
            Name = "K",
            Key = Enum.KeyCode.K,
            Color = Color3.fromRGB(175, 145, 240),
            Hue = 0.73
        }
    }
}

--==================================================
-- INTERNAL STATE
--==================================================

local STATE = {
    Enabled = false,
    Visible = true,
    Selecting = false,
    SelectingLine = false,
    Dragging = false,
    Calibrated = false,
    Destroyed = false,

    StartPosition = nil,
    EndPosition = nil,
    Region = nil,

    HitLine = CONFIG.DefaultHitLine,

    DetectedNotes = 0,
    PlayedNotes = 0,
    DetectedHolds = 0,
    FPS = 0
}

local Connections = {}
local LaneStates = {}
local Objects = {}
local Tracked = {}
local Diagnostics = {}

for index = 1, 4 do
    LaneStates[index] = {
        Down = false,
        Hold = false,
        Tail = nil,
        ReleaseTime = 0,
        LastSeen = 0
    }
end

--==================================================
-- VIRTUAL INPUT
--==================================================

local VirtualInput = nil

local success, result = pcall(function()
    return UIS:CreateVirtualInput()
end)

if success then
    VirtualInput = result
end

local InputAvailable = VirtualInput ~= nil

--==================================================
-- UTILITIES
--==================================================

local function Create(class, properties, parent)
    local object = Instance.new(class)

    for key, value in pairs(properties) do
        object[key] = value
    end

    object.Parent = parent

    return object
end

local function Corner(object, radius)
    return Create("UICorner", {
        CornerRadius = UDim.new(0, radius)
    }, object)
end

local function Tween(object, properties, duration)
    if STATE.Destroyed then
        return
    end

    local animation = TweenService:Create(
        object,
        TweenInfo.new(
            duration or 0.18,
            Enum.EasingStyle.Quint,
            Enum.EasingDirection.Out
        ),
        properties
    )

    animation:Play()

    return animation
end

local function GetScreenSize()
    local camera = workspace.CurrentCamera

    if camera then
        return camera.ViewportSize
    end

    return Vector2.new(1920, 1080)
end

local function HueDistance(a, b)
    local difference = math.abs(a - b)

    return math.min(
        difference,
        1 - difference
    )
end

--==================================================
-- MAIN INTERFACE
--==================================================

local GUI = Create("ScreenGui", {
    Name = "LKZ_JAZZ_ENGINE",
    ResetOnSpawn = false,
    IgnoreGuiInset = true,
    DisplayOrder = 1000,
    ZIndexBehavior = Enum.ZIndexBehavior.Sibling
}, PlayerGui)

local Panel = Create("Frame", {
    Name = "MainPanel",

    Size = UDim2.fromOffset(320, 390),
    Position = UDim2.fromOffset(25, 70),

    BackgroundColor3 = CONFIG.Theme.Background,
    BackgroundTransparency = 0.07,

    BorderSizePixel = 0,
    ZIndex = 20
}, GUI)

Corner(Panel, 12)

Create("UIStroke", {
    Color = CONFIG.Theme.Red,
    Transparency = 0.35,
    Thickness = 1.2
}, Panel)

local Accent = Create("Frame", {
    Size = UDim2.new(1, -24, 0, 2),
    Position = UDim2.fromOffset(12, 0),

    BackgroundColor3 = CONFIG.Theme.Red,

    BorderSizePixel = 0,
    ZIndex = 21
}, Panel)

local Title = Create("TextLabel", {
    Size = UDim2.new(1, -30, 0, 32),
    Position = UDim2.fromOffset(15, 12),

    BackgroundTransparency = 1,

    Text = "LKZ JAZZ ENGINE",
    TextColor3 = CONFIG.Theme.White,
    TextSize = 20,

    Font = Enum.Font.GothamBold,
    TextXAlignment = Enum.TextXAlignment.Left,

    ZIndex = 21
}, Panel)

local Subtitle = Create("TextLabel", {
    Size = UDim2.new(1, -30, 0, 18),
    Position = UDim2.fromOffset(15, 43),

    BackgroundTransparency = 1,

    Text = "V0.2.0  /  SMART RHYTHM ENGINE",
    TextColor3 = CONFIG.Theme.Gray,
    TextSize = 10,

    Font = Enum.Font.GothamMedium,
    TextXAlignment = Enum.TextXAlignment.Left,

    ZIndex = 21
}, Panel)

local StatusDot = Create("Frame", {
    Size = UDim2.fromOffset(9, 9),
    Position = UDim2.fromOffset(16, 78),

    BackgroundColor3 = CONFIG.Theme.Red,

    BorderSizePixel = 0,
    ZIndex = 21
}, Panel)

Corner(StatusDot, 100)

local StatusText = Create("TextLabel", {
    Size = UDim2.new(1, -48, 0, 22),
    Position = UDim2.fromOffset(32, 71),

    BackgroundTransparency = 1,

    Text = "Aguardando calibração",
    TextColor3 = CONFIG.Theme.Gray,
    TextSize = 12,

    Font = Enum.Font.GothamMedium,
    TextXAlignment = Enum.TextXAlignment.Left,

    ZIndex = 21
}, Panel)

local function SetStatus(text, color)
    StatusText.Text = text
    StatusText.TextColor3 = color

    Tween(StatusDot, {
        BackgroundColor3 = color
    })
end

--==================================================
-- LIVE LANE MONITOR
--==================================================

local Monitor = Create("Frame", {
    Size = UDim2.new(1, -28, 0, 65),
    Position = UDim2.fromOffset(14, 103),

    BackgroundTransparency = 1,

    ZIndex = 21
}, Panel)

local MonitorKeys = {}
local MonitorStrokes = {}

for index, lane in ipairs(CONFIG.Lanes) do
    local Box = Create("Frame", {
        Size = UDim2.new(0.25, -8, 1, 0),
        Position = UDim2.new(
            (index - 1) / 4,
            4,
            0,
            0
        ),

        BackgroundColor3 = CONFIG.Theme.Secondary,

        BorderSizePixel = 0,
        ZIndex = 22
    }, Monitor)

    Corner(Box, 8)

    local Stroke = Create("UIStroke", {
        Color = lane.Color,
        Transparency = 0.6,
        Thickness = 1.5
    }, Box)

    local KeyLabel = Create("TextLabel", {
        Size = UDim2.fromScale(1, 1),

        BackgroundTransparency = 1,

        Text = lane.Name,
        TextColor3 = lane.Color,
        TextSize = 28,

        Font = Enum.Font.GothamBold,

        ZIndex = 23
    }, Box)

    MonitorKeys[index] = Box
    MonitorStrokes[index] = Stroke
end

local function SetLaneVisual(index, active)
    local color = CONFIG.Lanes[index].Color

    Tween(MonitorKeys[index], {
        BackgroundColor3 = active
            and color
            or CONFIG.Theme.Secondary
    }, 0.07)

    Tween(MonitorStrokes[index], {
        Transparency = active and 0 or 0.6
    }, 0.07)
end

--==================================================
-- BUTTONS
--==================================================

local function CreateButton(text, y)
    local Button = Create("TextButton", {
        Size = UDim2.new(1, -28, 0, 32),
        Position = UDim2.fromOffset(14, y),

        BackgroundColor3 = CONFIG.Theme.Secondary,

        BorderSizePixel = 0,
        AutoButtonColor = false,

        Text = text,
        TextColor3 = CONFIG.Theme.White,
        TextSize = 12,

        Font = Enum.Font.GothamBold,

        ZIndex = 21
    }, Panel)

    Corner(Button, 7)

    Button.MouseEnter:Connect(function()
        Tween(Button, {
            BackgroundColor3 = CONFIG.Theme.Red
        })
    end)

    Button.MouseLeave:Connect(function()
        Tween(Button, {
            BackgroundColor3 = CONFIG.Theme.Secondary
        })
    end)

    return Button
end

local SelectButton = CreateButton(
    "SELECIONAR ÁREA  [F6]",
    180
)

local LineButton = CreateButton(
    "CALIBRAR LINHA  [F7]",
    218
)

local StartButton = CreateButton(
    "ATIVAR MOTOR  [F8]",
    256
)

--==================================================
-- TIMING CONTROL
--==================================================

local TimingLabel = Create("TextLabel", {
    Size = UDim2.new(1, -110, 0, 30),
    Position = UDim2.fromOffset(55, 297),

    BackgroundTransparency = 1,

    Text = "TIMING: 0 ms",
    TextColor3 = CONFIG.Theme.White,
    TextSize = 12,

    Font = Enum.Font.GothamBold,

    ZIndex = 21
}, Panel)

local function TimingButton(text, position)
    local Button = Create("TextButton", {
        Size = UDim2.fromOffset(35, 30),
        Position = position,

        BackgroundColor3 = CONFIG.Theme.Secondary,

        BorderSizePixel = 0,

        Text = text,
        TextColor3 = CONFIG.Theme.White,
        TextSize = 18,

        Font = Enum.Font.GothamBold,

        ZIndex = 21
    }, Panel)

    Corner(Button, 6)

    return Button
end

local MinusButton = TimingButton(
    "-",
    UDim2.fromOffset(14, 297)
)

local PlusButton = TimingButton(
    "+",
    UDim2.new(1, -49, 0, 297)
)

local function UpdateTiming()
    TimingLabel.Text = string.format(
        "TIMING: %d ms",
        CONFIG.TimingOffset
    )
end

MinusButton.Activated:Connect(function()
    CONFIG.TimingOffset = math.clamp(
        CONFIG.TimingOffset - 5,
        -200,
        200
    )

    UpdateTiming()
end)

PlusButton.Activated:Connect(function()
    CONFIG.TimingOffset = math.clamp(
        CONFIG.TimingOffset + 5,
        -200,
        200
    )

    UpdateTiming()
end)

--==================================================
-- PERFORMANCE STATISTICS
--==================================================

local Stats = Create("TextLabel", {
    Size = UDim2.new(1, -28, 0, 30),
    Position = UDim2.fromOffset(14, 333),

    BackgroundTransparency = 1,

    Text = "FPS: --  |  NOTES: 0  |  HOLD: 0",
    TextColor3 = CONFIG.Theme.Gray,
    TextSize = 10,

    Font = Enum.Font.GothamMedium,

    ZIndex = 21
}, Panel)

Create("TextLabel", {
    Size = UDim2.new(1, 0, 0, 20),
    Position = UDim2.fromOffset(0, 365),

    BackgroundTransparency = 1,

    Text = "INSERT: MENU    F9: DIAGNÓSTICO",
    TextColor3 = CONFIG.Theme.Gray,
    TextSize = 9,

    Font = Enum.Font.GothamMedium,

    ZIndex = 21
}, Panel)

--==================================================
-- REGION OVERLAY
--==================================================

local SelectionLayer = Create("TextButton", {
    Size = UDim2.fromScale(1, 1),

    BackgroundColor3 = Color3.new(0, 0, 0),
    BackgroundTransparency = 0.65,

    BorderSizePixel = 0,

    AutoButtonColor = false,
    Text = "",

    Visible = false,

    ZIndex = 5
}, GUI)

local Instruction = Create("TextLabel", {
    Size = UDim2.new(1, 0, 0, 45),
    Position = UDim2.fromOffset(0, 20),

    BackgroundTransparency = 1,

    Text = "SELECIONE AS QUATRO PISTAS",
    TextColor3 = CONFIG.Theme.White,
    TextSize = 18,

    Font = Enum.Font.GothamBold,

    Visible = false,

    ZIndex = 15
}, GUI)

local Region = Create("Frame", {
    BackgroundColor3 = CONFIG.Theme.Red,
    BackgroundTransparency = 0.97,

    BorderSizePixel = 0,

    Visible = false,
    Active = false,

    ZIndex = 8
}, GUI)

local RegionStroke = Create("UIStroke", {
    Color = CONFIG.Theme.Red,
    Thickness = 1.5
}, Region)

local HitLine = Create("Frame", {
    Size = UDim2.new(1, 0, 0, 2),
    Position = UDim2.fromScale(
        0,
        CONFIG.DefaultHitLine
    ),

    BackgroundColor3 = CONFIG.Theme.Yellow,
    BackgroundTransparency = 0.2,

    BorderSizePixel = 0,

    Active = false,
    Visible = false,

    ZIndex = 12
}, Region)

for index, lane in ipairs(CONFIG.Lanes) do
    local LaneFrame = Create("Frame", {
        Size = UDim2.fromScale(0.25, 1),
        Position = UDim2.fromScale(
            (index - 1) / 4,
            0
        ),

        BackgroundTransparency = 1,

        Active = false,

        ZIndex = 9
    }, Region)

    if index > 1 then
        Create("Frame", {
            Size = UDim2.new(0, 1, 1, 0),

            BackgroundColor3 = lane.Color,
            BackgroundTransparency = 0.65,

            BorderSizePixel = 0,

            ZIndex = 10
        }, LaneFrame)
    end

    Create("TextLabel", {
        Size = UDim2.new(1, 0, 0, 20),

        BackgroundTransparency = 1,

        Text = lane.Name,
        TextColor3 = lane.Color,
        TextSize = 13,

        Font = Enum.Font.GothamBold,

        ZIndex = 11
    }, LaneFrame)
end

--==================================================
-- KEY CONTROLLER
--==================================================

local function SendKey(index, down)
    local LaneState = LaneStates[index]

    if LaneState.Down == down then
        return
    end

    if InputAvailable and VirtualInput then
        local ok, err = pcall(function()
            VirtualInput:SendKey(
                down,
                CONFIG.Lanes[index].Key,
                false
            )
        end)

        if not ok then
            warn("[LKZ JAZZ] Input unavailable:", err)

            InputAvailable = false

            SetStatus(
                "Monitor visual — input indisponível",
                CONFIG.Theme.Yellow
            )
        end
    end

    LaneState.Down = down

    SetLaneVisual(index, down)
end

local function ReleaseLane(index)
    local LaneState = LaneStates[index]

    SendKey(index, false)

    LaneState.Hold = false
    LaneState.Tail = nil
    LaneState.ReleaseTime = 0
    LaneState.LastSeen = 0
end

local function ReleaseAll()
    for index = 1, 4 do
        ReleaseLane(index)
    end
end

--==================================================
-- ENGINE TOGGLE
--==================================================

local function SetEnabled(enabled)
    if enabled and not STATE.Calibrated then
        SetStatus(
            "Calibre a área primeiro",
            CONFIG.Theme.Yellow
        )

        return
    end

    STATE.Enabled = enabled

    if enabled then
        Tracked = {}

        StartButton.Text = "DESATIVAR MOTOR  [F8]"

        if InputAvailable then
            SetStatus(
                "Motor ativo",
                CONFIG.Theme.Green
            )
        else
            SetStatus(
                "Monitor visual ativo",
                CONFIG.Theme.Yellow
            )
        end
    else
        ReleaseAll()

        StartButton.Text = "ATIVAR MOTOR  [F8]"

        SetStatus(
            STATE.Calibrated
                and "Calibrado • motor desativado"
                or "Aguardando calibração",

            CONFIG.Theme.Gray
        )
    end
end

--==================================================
-- REGION CALIBRATION
--==================================================

local function UpdateRegion()
    if not STATE.StartPosition
        or not STATE.EndPosition then

        return
    end

    local a = STATE.StartPosition
    local b = STATE.EndPosition

    local x = math.min(a.X, b.X)
    local y = math.min(a.Y, b.Y)

    local w = math.abs(a.X - b.X)
    local h = math.abs(a.Y - b.Y)

    Region.Position = UDim2.fromOffset(x, y)
    Region.Size = UDim2.fromOffset(w, h)

    Region.Visible = true

    return x, y, w, h
end

local function StartCalibration()
    SetEnabled(false)

    STATE.Selecting = true
    STATE.SelectingLine = false
    STATE.Dragging = false
    STATE.Calibrated = false

    STATE.StartPosition = nil
    STATE.EndPosition = nil

    Panel.Visible = false

    Region.Visible = false
    HitLine.Visible = false

    RegionStroke.Color = CONFIG.Theme.Red

    SelectionLayer.Visible = true
    Instruction.Visible = true

    Instruction.Text =
        "CLIQUE E ARRASTE SOBRE AS QUATRO PISTAS"
end

local function FinishCalibration()
    local x, y, w, h = UpdateRegion()

    STATE.Dragging = false

    if not w
        or w < CONFIG.MinimumWidth
        or h < CONFIG.MinimumHeight then

        Region.Visible = false

        Instruction.Text =
            "ÁREA MUITO PEQUENA — TENTE NOVAMENTE"

        return
    end

    local screen = GetScreenSize()

    STATE.Region = {
        X = x / screen.X,
        Y = y / screen.Y,
        Width = w / screen.X,
        Height = h / screen.Y
    }

    Region.Position = UDim2.fromScale(
        STATE.Region.X,
        STATE.Region.Y
    )

    Region.Size = UDim2.fromScale(
        STATE.Region.Width,
        STATE.Region.Height
    )

    STATE.Selecting = false
    STATE.Calibrated = true

    STATE.HitLine = CONFIG.DefaultHitLine

    HitLine.Position = UDim2.fromScale(
        0,
        STATE.HitLine
    )

    RegionStroke.Color = CONFIG.Theme.Green

    HitLine.Visible = true

    SelectionLayer.Visible = false
    Instruction.Visible = false

    Panel.Visible = STATE.Visible

    SetStatus(
        "Área calibrada • 4 pistas",
        CONFIG.Theme.Green
    )

    print("[LKZ JAZZ] Região calibrada")
    print("[LKZ JAZZ] X:", x, "Y:", y)
    print("[LKZ JAZZ] W:", w, "H:", h)
end

local function GetRegion()
    if not STATE.Region then
        return nil
    end

    local screen = GetScreenSize()

    local x = STATE.Region.X * screen.X
    local y = STATE.Region.Y * screen.Y

    local w = STATE.Region.Width * screen.X
    local h = STATE.Region.Height * screen.Y

    return {
        X = x,
        Y = y,

        Width = w,
        Height = h,

        Bottom = y + h,
        Right = x + w,

        LaneWidth = w / 4,

        HitY = y + h * STATE.HitLine
    }
end

--==================================================
-- HIT LINE CALIBRATION
--==================================================

local function StartLineCalibration()
    if not STATE.Calibrated then
        return
    end

    SetEnabled(false)

    STATE.SelectingLine = true

    Panel.Visible = false
    Region.Visible = true

    SelectionLayer.Visible = true
    Instruction.Visible = true

    Instruction.Text =
        "CLIQUE EXATAMENTE NA LINHA DOURADA DE ACERTO"
end

local function FinishLineCalibration(position)
    local region = GetRegion()

    if not region then
        return
    end

    STATE.HitLine = math.clamp(
        (position.Y - region.Y) / region.Height,
        0.05,
        0.99
    )

    HitLine.Position = UDim2.fromScale(
        0,
        STATE.HitLine
    )

    HitLine.Visible = true

    STATE.SelectingLine = false

    SelectionLayer.Visible = false
    Instruction.Visible = false

    Panel.Visible = STATE.Visible

    SetStatus(
        "Linha de acerto calibrada",
        CONFIG.Theme.Green
    )

    print(
        "[LKZ JAZZ] Hit line:",
        STATE.HitLine
    )
end

--==================================================
-- GUI OBJECT CACHE
--==================================================

local function AddObject(object)
    if object:IsA("GuiObject")
        and not object:IsDescendantOf(GUI) then

        Objects[object] = true
    end
end

local function RemoveObject(object)
    Objects[object] = nil
    Tracked[object] = nil
end

for _, object in ipairs(PlayerGui:GetDescendants()) do
    AddObject(object)
end

Connections.Added = PlayerGui.DescendantAdded:Connect(
    AddObject
)

Connections.Removed = PlayerGui.DescendantRemoving:Connect(
    RemoveObject
)

--==================================================
-- VISIBILITY CHECK
--==================================================

local function IsVisible(object)
    if not object.Parent
        or not object.Visible then

        return false
    end

    local current = object.Parent

    while current and current ~= PlayerGui do
        if current:IsA("GuiObject")
            and not current.Visible then

            return false
        end

        if current:IsA("ScreenGui")
            and not current.Enabled then

            return false
        end

        current = current.Parent
    end

    return true
end

--==================================================
-- COLOR RECOGNITION
--==================================================

local function ColorMatches(color, laneIndex)
    local hue, saturation, value = color:ToHSV()

    if saturation < 0.18
        or value < 0.20 then

        return false
    end

    local target = CONFIG.Lanes[laneIndex].Hue

    return HueDistance(hue, target) < 0.085
end

local function GetMatchingColor(object, laneIndex)
    if object.BackgroundTransparency < 0.98 then
        if ColorMatches(
            object.BackgroundColor3,
            laneIndex
        ) then
            return true
        end
    end

    if object:IsA("ImageLabel")
        or object:IsA("ImageButton") then

        if object.ImageTransparency < 0.98 then
            if ColorMatches(
                object.ImageColor3,
                laneIndex
            ) then
                return true
            end
        end
    end

    local gradient = object:FindFirstChildOfClass(
        "UIGradient"
    )

    if gradient and gradient.Enabled then
        for _, keypoint in ipairs(
            gradient.Color.Keypoints
        ) do
            if ColorMatches(
                keypoint.Value,
                laneIndex
            ) then
                return true
            end
        end
    end

    return false
end

--==================================================
-- SCREEN GEOMETRY
--==================================================

local function GetObjectGeometry(object)
    local position = object.AbsolutePosition
    local size = object.AbsoluteSize

    local root = object:FindFirstAncestorWhichIsA(
        "ScreenGui"
    )

    if root and not root.IgnoreGuiInset then
        local inset = GuiService:GetGuiInset()

        if root.AbsolutePosition.Y < inset.Y - 1 then
            position = position + inset
        end
    end

    return {
        X = position.X,
        Y = position.Y,

        Width = size.X,
        Height = size.Y,

        CenterX = position.X + size.X / 2,
        CenterY = position.Y + size.Y / 2,

        Bottom = position.Y + size.Y
    }
end

local function GetLaneIndex(x, region)
    local index = math.floor(
        (x - region.X) / region.LaneWidth
    ) + 1

    if index < 1 or index > 4 then
        return nil
    end

    return index
end

--==================================================
-- MOVEMENT TRACKING
--==================================================

local function TrackObject(object, geometry, now)
    local track = Tracked[object]

    if not track then
        track = {
            Y = geometry.CenterY,
            PreviousY = geometry.CenterY,

            Velocity = 0,

            Time = now,

            Samples = 0,
            Hit = false
        }

        Tracked[object] = track

        return track
    end

    local elapsed = now - track.Time

    if elapsed <= 0 then
        return track
    end

    local displacement =
        geometry.CenterY - track.Y

    track.PreviousY = track.Y

    if displacement < -60 then
        track.Hit = false
        track.Velocity = 0
        track.Samples = 0
    else
        local velocity = displacement / elapsed

        track.Velocity =
            track.Velocity * 0.45
            + velocity * 0.55

        track.Samples += 1
    end

    track.Y = geometry.CenterY
    track.Time = now

    return track
end

--==================================================
-- NOTE DETECTOR
--==================================================

local function ScanNotes(region, now)
    local heads = {{}, {}, {}, {}}
    local tails = {{}, {}, {}, {}}

    local count = 0

    Diagnostics = {}

    for object in pairs(Objects) do
        if object.Parent and object.Visible then
            local geo = GetObjectGeometry(object)

            if geo.CenterX >= region.X
                and geo.CenterX <= region.Right
                and geo.Bottom >= region.Y
                and geo.Y <= region.Bottom then

                local laneIndex = GetLaneIndex(
                    geo.CenterX,
                    region
                )

                if laneIndex then
                    local laneWidth = region.LaneWidth

                    local isHead =
                        geo.Width >= laneWidth * 0.10
                        and geo.Width <= laneWidth * 0.60
                        and geo.Height >= laneWidth * 0.10
                        and geo.Height <= laneWidth * 0.65

                    local isTail =
                        geo.Width >= laneWidth * 0.025
                        and geo.Width <= laneWidth * 0.28
                        and geo.Height >= laneWidth * 0.32
                        and geo.Height > geo.Width * 1.7

                    if (isHead or isTail)
                        and IsVisible(object)
                        and GetMatchingColor(
                            object,
                            laneIndex
                        ) then

                        local track = TrackObject(
                            object,
                            geo,
                            now
                        )

                        local data = {
                            Object = object,
                            Geometry = geo,
                            Track = track,
                            Lane = laneIndex
                        }

                        if isTail then
                            table.insert(
                                tails[laneIndex],
                                data
                            )
                        elseif isHead then
                            table.insert(
                                heads[laneIndex],
                                data
                            )

                            count += 1
                        end

                        if #Diagnostics < 30 then
                            table.insert(
                                Diagnostics,
                                {
                                    Name = object:GetFullName(),
                                    Lane = CONFIG.Lanes[
                                        laneIndex
                                    ].Name,

                                    Type = isTail
                                        and "TAIL"
                                        or "HEAD",

                                    Y = geo.CenterY,
                                    Velocity = track.Velocity
                                }
                            )
                        end
                    end
                end
            end
        end
    end

    STATE.DetectedNotes = count

    return heads, tails
end

--==================================================
-- HOLD NOTE RECOGNITION
--==================================================

local function FindAttachedTail(head, tails, region)
    local best = nil
    local bestDistance = math.huge

    local geo = head.Geometry

    for _, tail in ipairs(tails) do
        local t = tail.Geometry

        local distance = math.abs(
            t.Bottom - geo.CenterY
        )

        local sameColumn = math.abs(
            t.CenterX - geo.CenterX
        ) < region.LaneWidth * 0.15

        local extendsUp =
            t.Y < geo.CenterY - geo.Height * 0.5

        if sameColumn
            and extendsUp
            and distance < geo.Height * 1.0
            and distance < bestDistance then

            best = tail
            bestDistance = distance
        end
    end

    return best
end

--==================================================
-- PLAY NOTE
--==================================================

local function PlayNote(
    laneIndex,
    head,
    tails,
    region,
    now
)
    local LaneState = LaneStates[laneIndex]

    if LaneState.Hold then
        return
    end

    if LaneState.Down then
        ReleaseLane(laneIndex)
    end

    local tail = FindAttachedTail(
        head,
        tails,
        region
    )

    SendKey(laneIndex, true)

    head.Track.Hit = true

    STATE.PlayedNotes += 1

    if tail then
        LaneState.Hold = true
        LaneState.Tail = tail.Object
        LaneState.LastSeen = now

        STATE.DetectedHolds += 1
    else
        LaneState.Hold = false

        LaneState.ReleaseTime =
            now + CONFIG.TapDuration
    end
end

--==================================================
-- HOLD RELEASE ENGINE
--==================================================

local function UpdateHold(
    index,
    tails,
    region,
    now
)
    local LaneState = LaneStates[index]

    if not LaneState.Down then
        return
    end

    if not LaneState.Hold then
        if now >= LaneState.ReleaseTime then
            ReleaseLane(index)
        end

        return
    end

    local found = nil

    for _, tail in ipairs(tails) do
        if tail.Object == LaneState.Tail then
            found = tail

            break
        end
    end

    if found then
        LaneState.LastSeen = now

        local speed = math.max(
            0,
            found.Track.Velocity
        )

        local offset =
            CONFIG.TimingOffset / 1000

        local predictedTop =
            found.Geometry.Y + speed * offset

        if predictedTop >= region.HitY then
            ReleaseLane(index)
        end
    else
        if now - LaneState.LastSeen
            > CONFIG.HoldMissingGrace then

            ReleaseLane(index)
        end
    end
end

--==================================================
-- TIMING ENGINE
--==================================================

local function UpdateLane(
    index,
    heads,
    tails,
    region,
    now
)
    local LaneState = LaneStates[index]

    UpdateHold(
        index,
        tails,
        region,
        now
    )

    if LaneState.Hold then
        return
    end

    table.sort(heads, function(a, b)
        return a.Geometry.CenterY
            > b.Geometry.CenterY
    end)

    for _, head in ipairs(heads) do
        local track = head.Track

        if not track.Hit
            and track.Samples >= 2
            and track.Velocity
                >= CONFIG.MinimumVelocity then

            local offset =
                CONFIG.TimingOffset / 1000

            local predicted =
                head.Geometry.CenterY
                + track.Velocity * offset

            local previous =
                track.PreviousY
                + track.Velocity * offset

            local tolerance = math.clamp(
                track.Velocity / 120,
                3,
                18
            )

            local crossed =
                previous < region.HitY
                and predicted >= region.HitY

            local inside =
                math.abs(
                    predicted - region.HitY
                ) <= tolerance

            if crossed or inside then
                PlayNote(
                    index,
                    head,
                    tails,
                    region,
                    now
                )

                break
            end
        end
    end
end

--==================================================
-- DIAGNOSTICS
--==================================================

local function PrintDiagnostics()
    print("===================================")
    print(" LKZ JAZZ ENGINE V" .. CONFIG.Version)
    print("===================================")

    print("Enabled:", STATE.Enabled)
    print("Calibrated:", STATE.Calibrated)
    print("Virtual input:", InputAvailable)
    print("Timing:", CONFIG.TimingOffset)
    print("Detected:", STATE.DetectedNotes)
    print("Triggered:", STATE.PlayedNotes)
    print("Holds:", STATE.DetectedHolds)

    local objectCount = 0

    for _ in pairs(Objects) do
        objectCount += 1
    end

    print("GUI objects:", objectCount)

    for _, data in ipairs(Diagnostics) do
        print(
            string.format(
                "[%s][%s] Y=%.1f V=%.1f %s",
                data.Lane,
                data.Type,
                data.Y,
                data.Velocity,
                data.Name
            )
        )
    end

    if #Diagnostics == 0 then
        warn(
            "[LKZ JAZZ] Nenhuma nota compatível detectada."
        )
    end

    print("===================================")
end

--==================================================
-- BUTTON CONNECTIONS
--==================================================

SelectButton.Activated:Connect(
    StartCalibration
)

LineButton.Activated:Connect(
    StartLineCalibration
)

StartButton.Activated:Connect(function()
    SetEnabled(not STATE.Enabled)
end)

--==================================================
-- KEYBOARD AND MOUSE
--==================================================

Connections.InputBegan = UIS.InputBegan:Connect(
    function(input, processed)
        if input.KeyCode == Enum.KeyCode.Insert then
            STATE.Visible = not STATE.Visible

            if not STATE.Selecting
                and not STATE.SelectingLine then

                Panel.Visible = STATE.Visible

                Region.Visible =
                    STATE.Visible
                    and STATE.Calibrated
            end

            return
        end

        if input.KeyCode == Enum.KeyCode.F6 then
            StartCalibration()

            return
        end

        if input.KeyCode == Enum.KeyCode.F7 then
            StartLineCalibration()

            return
        end

        if input.KeyCode == Enum.KeyCode.F8 then
            if not STATE.Selecting
                and not STATE.SelectingLine then

                SetEnabled(not STATE.Enabled)
            end

            return
        end

        if input.KeyCode == Enum.KeyCode.F9 then
            PrintDiagnostics()

            return
        end

        if input.KeyCode == Enum.KeyCode.Escape then
            SetEnabled(false)

            STATE.Selecting = false
            STATE.SelectingLine = false
            STATE.Dragging = false

            SelectionLayer.Visible = false
            Instruction.Visible = false

            Panel.Visible = STATE.Visible

            Region.Visible =
                STATE.Calibrated
                and STATE.Visible

            return
        end

        if input.UserInputType ==
            Enum.UserInputType.MouseButton1 then

            if STATE.Selecting then
                STATE.Dragging = true

                STATE.StartPosition =
                    UIS:GetMouseLocation()

                STATE.EndPosition =
                    STATE.StartPosition

                UpdateRegion()

            elseif STATE.SelectingLine then
                FinishLineCalibration(
                    UIS:GetMouseLocation()
                )
            end
        end
    end
)

Connections.InputChanged = UIS.InputChanged:Connect(
    function(input)
        if STATE.Selecting
            and STATE.Dragging
            and input.UserInputType ==
                Enum.UserInputType.MouseMovement then

            STATE.EndPosition =
                UIS:GetMouseLocation()

            UpdateRegion()
        end
    end
)

Connections.InputEnded = UIS.InputEnded:Connect(
    function(input)
        if STATE.Selecting
            and STATE.Dragging
            and input.UserInputType ==
                Enum.UserInputType.MouseButton1 then

            STATE.EndPosition =
                UIS:GetMouseLocation()

            FinishCalibration()
        end
    end
)

Connections.FocusLost = UIS.WindowFocusReleased:Connect(
    function()
        if STATE.Enabled then
            SetEnabled(false)
        end
    end
)

--==================================================
-- MAIN ENGINE LOOP
--==================================================

local StatsTimer = 0
local FrameCounter = 0

Connections.Render = RunService.RenderStepped:Connect(
    function(deltaTime)
        if STATE.Destroyed then
            return
        end

        StatsTimer += deltaTime
        FrameCounter += 1

        if StatsTimer >= 0.5 then
            STATE.FPS = math.floor(
                FrameCounter / StatsTimer
            )

            Stats.Text = string.format(
                "FPS: %d | NOTES: %d | HOLD: %d",
                STATE.FPS,
                STATE.PlayedNotes,
                STATE.DetectedHolds
            )

            StatsTimer = 0
            FrameCounter = 0
        end

        if not STATE.Enabled
            or not STATE.Calibrated then

            return
        end

        if UIS:GetFocusedTextBox() then
            SetEnabled(false)

            return
        end

        local region = GetRegion()

        if not region then
            return
        end

        local now = os.clock()

        local heads, tails = ScanNotes(
            region,
            now
        )

        for index = 1, 4 do
            UpdateLane(
                index,
                heads[index],
                tails[index],
                region,
                now
            )
        end
    end
)

--==================================================
-- CLEANUP
--==================================================

GUI.Destroying:Connect(function()
    ReleaseAll()

    STATE.Destroyed = true
    STATE.Enabled = false

    for _, connection in pairs(Connections) do
        connection:Disconnect()
    end

    table.clear(Connections)
    table.clear(Tracked)
    table.clear(Objects)
end)

--==================================================
-- INITIALIZATION
--==================================================

Panel.Position = UDim2.fromOffset(-350, 70)

Tween(Panel, {
    Position = UDim2.fromOffset(25, 70)
}, 0.65)

print("===================================")
print(" LKZ JAZZ ENGINE V0.2.0")
print(" CLIENT SIDE ENGINE INITIALIZED")
print(" SMART COLOR DETECTION READY")
print(" HOLD NOTE ENGINE READY")
print(" MULTI KEY ENGINE READY")
print(" LANES: S | F | J | K")
print(" VIRTUAL INPUT:", InputAvailable)
print("===================================")
