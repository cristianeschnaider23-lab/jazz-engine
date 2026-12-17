--[[
    LKZ JAZZ ENGINE
    VERSION 0.3.0

    PERFORMANCE UPDATE

    SMART OBJECT CACHE
    ADAPTIVE DISCOVERY
    LOW ALLOCATION ENGINE
    MULTI KEY CONTROLLER
    HOLD NOTE CONTROLLER
    EXPERIMENTAL BEND RECOGNITION
    FRAME TIMING COMPENSATION
]]

local Players = game:GetService("Players")
local UIS = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local GuiService = game:GetService("GuiService")

local Player = Players.LocalPlayer
local PlayerGui = Player:WaitForChild("PlayerGui")

local Previous = PlayerGui:FindFirstChild("LKZ_JAZZ_ENGINE")

if Previous then
    Previous:Destroy()
end

--==================================================
-- CONFIG
--==================================================

local CONFIG = {
    Version = "0.3.0",

    TimingOffset = 0,

    TapDuration = 0.035,
    HoldMissingGrace = 0.15,

    MinimumVelocity = 12,

    MinimumWidth = 100,
    MinimumHeight = 150,

    DefaultHitLine = 0.895,

    DiscoveryBudget = 0.0008,
    DiscoveryBatch = 48,

    Theme = {
        Background = Color3.fromRGB(12,12,16),
        Secondary = Color3.fromRGB(23,23,29),
        Red = Color3.fromRGB(235,35,55),
        Green = Color3.fromRGB(40,235,130),
        White = Color3.fromRGB(245,245,245),
        Gray = Color3.fromRGB(140,140,155),
        Yellow = Color3.fromRGB(255,210,105)
    },

    Lanes = {
        {
            Name = "S",
            Key = Enum.KeyCode.S,
            Color = Color3.fromRGB(255,184,102),
            Hue = 0.09
        },
        {
            Name = "F",
            Key = Enum.KeyCode.F,
            Color = Color3.fromRGB(230,100,135),
            Hue = 0.96
        },
        {
            Name = "J",
            Key = Enum.KeyCode.J,
            Color = Color3.fromRGB(75,190,215),
            Hue = 0.53
        },
        {
            Name = "K",
            Key = Enum.KeyCode.K,
            Color = Color3.fromRGB(175,145,240),
            Hue = 0.73
        }
    }
}

--==================================================
-- STATE
--==================================================

local STATE = {
    Enabled = false,
    Visible = true,
    Destroyed = false,

    Selecting = false,
    SelectingLine = false,
    Dragging = false,
    Calibrated = false,

    StartPosition = nil,
    EndPosition = nil,

    Region = nil,
    HitLine = CONFIG.DefaultHitLine,

    FPS = 0,
    FrameTime = 1 / 60,

    PlayedNotes = 0,
    DetectedNotes = 0,
    DetectedHolds = 0,
    DetectedBends = 0,

    DiscoveryTime = 0,
    ProcessingTime = 0
}

local Connections = {}

local LaneStates = {}
local MonitorKeys = {}
local MonitorLabels = {}
local MonitorStrokes = {}

local Objects = {}
local ObjectIndex = {}

local Candidates = {}
local CandidateIndex = {}

local Pending = {}
local PendingSet = {}

local PendingFirst = 1
local PendingLast = 0

local DiscoveryCursor = 1

local BestHead = {}
local BestHeadY = {}

local Tails = {
    {}, {}, {}, {}
}

local TailCount = {0,0,0,0}

for i = 1,4 do
    LaneStates[i] = {
        Down = false,
        Hold = false,
        Tail = nil,
        ReleaseTime = 0,
        LastSeen = 0,
        LastHitTime = -math.huge
    }
end

--==================================================
-- VIRTUAL INPUT
--==================================================

local VirtualInput

local inputOK, inputResult = pcall(function()
    return UIS:CreateVirtualInput()
end)

if inputOK then
    VirtualInput = inputResult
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
    Create("UICorner", {
        CornerRadius = UDim.new(0, radius)
    }, object)
end

local function Tween(object, properties, duration)
    if STATE.Destroyed then
        return
    end

    TweenService:Create(
        object,
        TweenInfo.new(
            duration or 0.18,
            Enum.EasingStyle.Quint,
            Enum.EasingDirection.Out
        ),
        properties
    ):Play()
end

local function ScreenSize()
    local camera = workspace.CurrentCamera

    if camera then
        return camera.ViewportSize
    end

    return Vector2.new(1920,1080)
end

local function HueDistance(a,b)
    local difference = math.abs(a-b)

    return math.min(difference,1-difference)
end

--==================================================
-- INTERFACE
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
    Size = UDim2.fromOffset(320,390),
    Position = UDim2.fromOffset(25,70),

    BackgroundColor3 = CONFIG.Theme.Background,
    BackgroundTransparency = 0.07,

    BorderSizePixel = 0,
    ZIndex = 20
}, GUI)

Corner(Panel,12)

Create("UIStroke", {
    Color = CONFIG.Theme.Red,
    Transparency = 0.35,
    Thickness = 1.2
}, Panel)

Create("Frame", {
    Size = UDim2.new(1,-24,0,2),
    Position = UDim2.fromOffset(12,0),
    BackgroundColor3 = CONFIG.Theme.Red,
    BorderSizePixel = 0,
    ZIndex = 21
}, Panel)

Create("TextLabel", {
    Size = UDim2.new(1,-30,0,32),
    Position = UDim2.fromOffset(15,12),
    BackgroundTransparency = 1,

    Text = "LKZ JAZZ ENGINE",
    TextColor3 = CONFIG.Theme.White,
    TextSize = 20,
    Font = Enum.Font.GothamBold,
    TextXAlignment = Enum.TextXAlignment.Left,

    ZIndex = 21
}, Panel)

Create("TextLabel", {
    Size = UDim2.new(1,-30,0,18),
    Position = UDim2.fromOffset(15,43),
    BackgroundTransparency = 1,

    Text = "V0.3.0 / PERFORMANCE UPDATE",
    TextColor3 = CONFIG.Theme.Gray,
    TextSize = 10,
    Font = Enum.Font.GothamMedium,
    TextXAlignment = Enum.TextXAlignment.Left,

    ZIndex = 21
}, Panel)

local StatusDot = Create("Frame", {
    Size = UDim2.fromOffset(9,9),
    Position = UDim2.fromOffset(16,78),
    BackgroundColor3 = CONFIG.Theme.Red,
    BorderSizePixel = 0,
    ZIndex = 21
}, Panel)

Corner(StatusDot,100)

local StatusText = Create("TextLabel", {
    Size = UDim2.new(1,-48,0,22),
    Position = UDim2.fromOffset(32,71),
    BackgroundTransparency = 1,

    Text = "Aguardando calibração",
    TextColor3 = CONFIG.Theme.Gray,
    TextSize = 12,
    Font = Enum.Font.GothamMedium,
    TextXAlignment = Enum.TextXAlignment.Left,

    ZIndex = 21
}, Panel)

local function SetStatus(text,color)
    StatusText.Text = text
    StatusText.TextColor3 = color
    StatusDot.BackgroundColor3 = color
end

--==================================================
-- LANE MONITOR
--==================================================

local Monitor = Create("Frame", {
    Size = UDim2.new(1,-28,0,65),
    Position = UDim2.fromOffset(14,103),
    BackgroundTransparency = 1,
    ZIndex = 21
}, Panel)

for index,lane in ipairs(CONFIG.Lanes) do

    local Box = Create("Frame", {
        Size = UDim2.new(0.25,-8,1,0),
        Position = UDim2.new((index-1)/4,4,0,0),

        BackgroundColor3 = CONFIG.Theme.Secondary,
        BorderSizePixel = 0,
        ZIndex = 22
    }, Monitor)

    Corner(Box,8)

    local Stroke = Create("UIStroke", {
        Color = lane.Color,
        Transparency = 0.6,
        Thickness = 1.5
    }, Box)

    local Label = Create("TextLabel", {
        Size = UDim2.fromScale(1,1),
        BackgroundTransparency = 1,

        Text = lane.Name,
        TextColor3 = lane.Color,
        TextSize = 28,
        Font = Enum.Font.GothamBold,

        ZIndex = 23
    }, Box)

    MonitorKeys[index] = Box
    MonitorLabels[index] = Label
    MonitorStrokes[index] = Stroke
end

local function SetLaneVisual(index,active)
    local lane = CONFIG.Lanes[index]

    MonitorKeys[index].BackgroundColor3 =
        active and lane.Color
        or CONFIG.Theme.Secondary

    MonitorLabels[index].TextColor3 =
        active and CONFIG.Theme.Background
        or lane.Color

    MonitorStrokes[index].Transparency =
        active and 0 or 0.6
end

--==================================================
-- BUTTONS
--==================================================

local function Button(text,y)

    local button = Create("TextButton", {
        Size = UDim2.new(1,-28,0,32),
        Position = UDim2.fromOffset(14,y),

        BackgroundColor3 = CONFIG.Theme.Secondary,
        BorderSizePixel = 0,

        AutoButtonColor = false,

        Text = text,
        TextColor3 = CONFIG.Theme.White,
        TextSize = 12,
        Font = Enum.Font.GothamBold,

        ZIndex = 21
    }, Panel)

    Corner(button,7)

    button.MouseEnter:Connect(function()
        Tween(button,{
            BackgroundColor3 = CONFIG.Theme.Red
        })
    end)

    button.MouseLeave:Connect(function()
        Tween(button,{
            BackgroundColor3 = CONFIG.Theme.Secondary
        })
    end)

    return button
end

local SelectButton = Button(
    "SELECIONAR ÁREA [F6]",180
)

local LineButton = Button(
    "CALIBRAR LINHA [F7]",218
)

local StartButton = Button(
    "ATIVAR MOTOR [F8]",256
)

local TimingLabel = Create("TextLabel", {
    Size = UDim2.new(1,-110,0,30),
    Position = UDim2.fromOffset(55,297),
    BackgroundTransparency = 1,

    Text = "TIMING: 0 ms",
    TextColor3 = CONFIG.Theme.White,
    TextSize = 12,
    Font = Enum.Font.GothamBold,

    ZIndex = 21
}, Panel)

local function TimingButton(text,position)
    local button = Create("TextButton", {
        Size = UDim2.fromOffset(35,30),
        Position = position,

        BackgroundColor3 = CONFIG.Theme.Secondary,
        BorderSizePixel = 0,

        Text = text,
        TextColor3 = CONFIG.Theme.White,
        TextSize = 18,
        Font = Enum.Font.GothamBold,

        ZIndex = 21
    }, Panel)

    Corner(button,6)

    return button
end

local Minus = TimingButton(
    "-",UDim2.fromOffset(14,297)
)

local Plus = TimingButton(
    "+",UDim2.new(1,-49,0,297)
)

local function ChangeTiming(amount)
    CONFIG.TimingOffset = math.clamp(
        CONFIG.TimingOffset + amount,
        -200,200
    )

    TimingLabel.Text = string.format(
        "TIMING: %d ms",
        CONFIG.TimingOffset
    )
end

Minus.Activated:Connect(function()
    ChangeTiming(-5)
end)

Plus.Activated:Connect(function()
    ChangeTiming(5)
end)

local Stats = Create("TextLabel", {
    Size = UDim2.new(1,-28,0,30),
    Position = UDim2.fromOffset(14,333),
    BackgroundTransparency = 1,

    Text = "FPS: -- | NOTES: 0 | HOLD: 0",
    TextColor3 = CONFIG.Theme.Gray,
    TextSize = 10,
    Font = Enum.Font.GothamMedium,

    ZIndex = 21
}, Panel)

Create("TextLabel", {
    Size = UDim2.new(1,0,0,20),
    Position = UDim2.fromOffset(0,365),
    BackgroundTransparency = 1,

    Text = "INSERT: MENU    F9: DIAGNÓSTICO",
    TextColor3 = CONFIG.Theme.Gray,
    TextSize = 9,
    Font = Enum.Font.GothamMedium,

    ZIndex = 21
}, Panel)

--==================================================
-- CALIBRATION OVERLAY
--==================================================

local SelectionLayer = Create("TextButton", {
    Size = UDim2.fromScale(1,1),

    BackgroundColor3 = Color3.new(0,0,0),
    BackgroundTransparency = 0.65,

    BorderSizePixel = 0,

    Text = "",
    AutoButtonColor = false,

    Visible = false,
    ZIndex = 5
}, GUI)

local Instruction = Create("TextLabel", {
    Size = UDim2.new(1,0,0,45),
    Position = UDim2.fromOffset(0,20),
    BackgroundTransparency = 1,

    Text = "SELECIONE AS QUATRO PISTAS",
    TextColor3 = CONFIG.Theme.White,
    TextSize = 18,
    Font = Enum.Font.GothamBold,

    Visible = false,
    ZIndex = 15
}, GUI)

local RegionFrame = Create("Frame", {
    BackgroundColor3 = CONFIG.Theme.Red,
    BackgroundTransparency = 0.97,

    BorderSizePixel = 0,

    Active = false,
    Visible = false,

    ZIndex = 8
}, GUI)

local RegionStroke = Create("UIStroke", {
    Color = CONFIG.Theme.Red,
    Thickness = 1.5
}, RegionFrame)

local HitLine = Create("Frame", {
    Size = UDim2.new(1,0,0,2),
    Position = UDim2.fromScale(
        0,CONFIG.DefaultHitLine
    ),

    BackgroundColor3 = CONFIG.Theme.Yellow,
    BackgroundTransparency = 0.2,

    BorderSizePixel = 0,
    Visible = false,
    Active = false,

    ZIndex = 12
}, RegionFrame)

for index,lane in ipairs(CONFIG.Lanes) do

    local frame = Create("Frame", {
        Size = UDim2.fromScale(0.25,1),
        Position = UDim2.fromScale(
            (index-1)/4,0
        ),

        BackgroundTransparency = 1,
        Active = false,
        ZIndex = 9
    }, RegionFrame)

    if index > 1 then
        Create("Frame", {
            Size = UDim2.new(0,1,1,0),

            BackgroundColor3 = lane.Color,
            BackgroundTransparency = 0.65,

            BorderSizePixel = 0,
            ZIndex = 10
        }, frame)
    end

    Create("TextLabel", {
        Size = UDim2.new(1,0,0,20),
        BackgroundTransparency = 1,

        Text = lane.Name,
        TextColor3 = lane.Color,
        TextSize = 13,
        Font = Enum.Font.GothamBold,

        ZIndex = 11
    }, frame)
end

--==================================================
-- INPUT ENGINE
--==================================================

local function SendKey(index,down)
    local lane = LaneStates[index]

    if lane.Down == down then
        return true
    end

    if InputAvailable then
        local ok,err = pcall(function()
            VirtualInput:SendKey(
                down,
                CONFIG.Lanes[index].Key,
                false
            )
        end)

        if not ok then
            warn("[LKZ JAZZ] Input error:",err)

            SetStatus(
                "Entrada virtual indisponível",
                CONFIG.Theme.Yellow
            )

            return false
        end
    end

    lane.Down = down

    SetLaneVisual(index,down)

    return true
end

local function ReleaseLane(index)
    local lane = LaneStates[index]

    local released = SendKey(index,false)

    if released then
        lane.Down = false
    end

    lane.Hold = false
    lane.Tail = nil
    lane.LastSeen = 0
    lane.ReleaseTime = 0
end

local function ReleaseAll()
    for index = 1,4 do
        ReleaseLane(index)
    end
end

--==================================================
-- REGION DATA CACHE
--==================================================

local Geometry = {
    X = 0,
    Y = 0,
    Width = 0,
    Height = 0,
    Right = 0,
    Bottom = 0,
    LaneWidth = 0,
    HitY = 0
}

local CachedScreen = Vector2.zero

local function RefreshGeometry()
    if not STATE.Region then
        return false
    end

    local screen = ScreenSize()
    local region = STATE.Region

    Geometry.X = region.X * screen.X
    Geometry.Y = region.Y * screen.Y

    Geometry.Width = region.Width * screen.X
    Geometry.Height = region.Height * screen.Y

    Geometry.Right =
        Geometry.X + Geometry.Width

    Geometry.Bottom =
        Geometry.Y + Geometry.Height

    Geometry.LaneWidth =
        Geometry.Width / 4

    Geometry.HitY =
        Geometry.Y + Geometry.Height * STATE.HitLine

    CachedScreen = screen

    return true
end

--==================================================
-- OBJECT CACHE
--==================================================

local function QueueObject(object)
    if PendingSet[object] then
        return
    end

    PendingLast += 1

    Pending[PendingLast] = object
    PendingSet[object] = true
end

local function AddObject(object)
    if not object:IsA("GuiObject") then
        return
    end

    if object:IsDescendantOf(GUI) then
        return
    end

    if ObjectIndex[object] then
        return
    end

    Objects[#Objects+1] = object
    ObjectIndex[object] = #Objects

    QueueObject(object)
end

local function RemoveCandidate(object)
    local index = CandidateIndex[object]

    if not index then
        return
    end

    local last = Candidates[#Candidates]

    Candidates[index] = last

    if last and last.Object ~= object then
        CandidateIndex[last.Object] = index
    end

    Candidates[#Candidates] = nil
    CandidateIndex[object] = nil
end

local function RemoveObject(object)
    local index = ObjectIndex[object]

    if index then
        local last = Objects[#Objects]

        Objects[index] = last

        if last and last ~= object then
            ObjectIndex[last] = index
        end

        Objects[#Objects] = nil
        ObjectIndex[object] = nil
    end

    RemoveCandidate(object)
    PendingSet[object] = nil
end

for _,object in ipairs(PlayerGui:GetDescendants()) do
    AddObject(object)
end

Connections.Added =
    PlayerGui.DescendantAdded:Connect(AddObject)

Connections.Removed =
    PlayerGui.DescendantRemoving:Connect(RemoveObject)

--==================================================
-- COLOR CLASSIFICATION
--==================================================

local function AddColorMask(mask,color)
    local hue,saturation,value = color:ToHSV()

    if saturation < 0.18 or value < 0.20 then
        return mask
    end

    for i = 1,4 do
        if HueDistance(
            hue,CONFIG.Lanes[i].Hue
        ) < 0.085 then

            mask = bit32.bor(
                mask,
                bit32.lshift(1,i-1)
            )
        end
    end

    return mask
end

local function GetColorMask(object)
    local mask = 0

    if object.BackgroundTransparency < 0.98 then
        mask = AddColorMask(
            mask,
            object.BackgroundColor3
        )
    end

    if object:IsA("ImageLabel")
        or object:IsA("ImageButton") then

        if object.ImageTransparency < 0.98 then
            mask = AddColorMask(
                mask,
                object.ImageColor3
            )
        end
    end

    local gradient =
        object:FindFirstChildOfClass("UIGradient")

    if gradient and gradient.Enabled then
        for _,keypoint in ipairs(
            gradient.Color.Keypoints
        ) do

            mask = AddColorMask(
                mask,
                keypoint.Value
            )
        end
    end

    return mask
end

local function IsBend(object)
    if object:IsA("TextLabel")
        or object:IsA("TextButton") then

        local text = object.Text

        return text == ">"
            or text == "›"
            or text == "❯"
    end

    return false
end

--==================================================
-- DISCOVERY ENGINE
--==================================================

local function ClassifyObject(object)
    if not object.Parent then
        RemoveCandidate(object)
        return
    end

    local mask = GetColorMask(object)
    local bend = IsBend(object)

    if mask == 0 and not bend then
        RemoveCandidate(object)
        return
    end

    local index = CandidateIndex[object]

    if index then
        local candidate = Candidates[index]

        candidate.Mask = mask
        candidate.Bend = bend

        return
    end

    local candidate = {
        Object = object,

        Mask = mask,
        Bend = bend,

        Root = object:FindFirstAncestorWhichIsA(
            "ScreenGui"
        ),

        X = 0,
        Y = 0,

        Top = 0,
        Bottom = 0,

        Width = 0,
        Height = 0,

        PreviousY = 0,
        Velocity = 0,

        LastTime = 0,
        LastSeen = 0,

        Samples = 0,
        Hit = false,

        Lane = 0,
        IsTail = false
    }

    Candidates[#Candidates+1] = candidate

    CandidateIndex[object] = #Candidates
end

local function ProcessDiscovery()
    if not STATE.Enabled then
        return
    end

    local started = os.clock()

    local budget = CONFIG.DiscoveryBudget

    if STATE.FrameTime > 0.025 then
        budget *= 0.6
    end

    local processed = 0

    while processed < CONFIG.DiscoveryBatch do

        if os.clock()-started >= budget then
            break
        end

        local object

        if PendingFirst <= PendingLast then

            object = Pending[PendingFirst]

            Pending[PendingFirst] = nil
            PendingFirst += 1

            if object then
                PendingSet[object] = nil
            end

        else

            PendingFirst = 1
            PendingLast = 0

            if #Objects == 0 then
                break
            end

            if DiscoveryCursor > #Objects then
                DiscoveryCursor = 1
            end

            object = Objects[DiscoveryCursor]
            DiscoveryCursor += 1
        end

        if object and ObjectIndex[object] then
            ClassifyObject(object)
        end

        processed += 1
    end

    STATE.DiscoveryTime =
        (os.clock()-started)*1000
end

--==================================================
-- VISIBILITY
--==================================================

local function IsVisible(candidate)
    local object = candidate.Object

    if not object.Parent or not object.Visible then
        return false
    end

    local root = candidate.Root

    if root and not root.Enabled then
        return false
    end

    local parent = object.Parent

    while parent and parent ~= PlayerGui do

        if parent:IsA("GuiObject") then
            if not parent.Visible then
                return false
            end
        end

        parent = parent.Parent
    end

    return true
end

--==================================================
-- MOVEMENT TRACKING
--==================================================

local function UpdateTrack(candidate,y,now)
    if candidate.LastTime == 0
        or now-candidate.LastTime > 0.25 then

        candidate.Y = y
        candidate.PreviousY = y

        candidate.LastTime = now

        candidate.Velocity = 0
        candidate.Samples = 0
        candidate.Hit = false

        return
    end

    local dt = now-candidate.LastTime

    if dt <= 0 then
        return
    end

    local displacement = y-candidate.Y

    candidate.PreviousY = candidate.Y

    if displacement < -60 then

        candidate.Hit = false
        candidate.Velocity = 0
        candidate.Samples = 0

    else

        local velocity = displacement/dt

        candidate.Velocity =
            candidate.Velocity*0.35
            + velocity*0.65

        candidate.Samples += 1
    end

    candidate.Y = y
    candidate.LastTime = now
end

--==================================================
-- FAST SCANNER
--==================================================

local function ScanCandidates(now)
    for i = 1,4 do

        BestHead[i] = nil
        BestHeadY[i] = -math.huge

        TailCount[i] = 0
    end

    local count = 0
    local g = Geometry

    local laneWidth = g.LaneWidth

    local minimumHead = laneWidth*0.10
    local maximumHead = laneWidth*0.65

    local minimumTailWidth = laneWidth*0.025
    local maximumTailWidth = laneWidth*0.28
    local minimumTailHeight = laneWidth*0.32

    local inset = GuiService:GetGuiInset()

    local timing = CONFIG.TimingOffset/1000

    for i = 1,#Candidates do

        local candidate = Candidates[i]
        local object = candidate.Object

        if not object.Parent or not object.Visible then
            continue
        end

        local size = object.AbsoluteSize

        local width = size.X
        local height = size.Y

        if width < minimumTailWidth
            or width > maximumHead then

            continue
        end

        local isHead =
            width >= minimumHead
            and height >= minimumHead
            and height <= maximumHead

        local isTail =
            width >= minimumTailWidth
            and width <= maximumTailWidth
            and height >= minimumTailHeight
            and height > width*1.7

        if not isHead and not isTail then
            continue
        end

        local position = object.AbsolutePosition

        local x = position.X
        local y = position.Y

        local root = candidate.Root

        if root
            and not root.IgnoreGuiInset
            and root.AbsolutePosition.Y < inset.Y-1 then

            x += inset.X
            y += inset.Y
        end

        local centerX = x+width*0.5
        local centerY = y+height*0.5
        local bottom = y+height

        if centerX < g.X
            or centerX >= g.Right
            or bottom < g.Y
            or y > g.Bottom then

            continue
        end

        local lane = math.floor(
            (centerX-g.X)/laneWidth
        )+1

        if lane < 1 or lane > 4 then
            continue
        end

        local laneBit = bit32.lshift(1,lane-1)

        if not candidate.Bend
            and bit32.band(
                candidate.Mask,laneBit
            ) == 0 then

            continue
        end

        if not IsVisible(candidate) then
            continue
        end

        UpdateTrack(candidate,centerY,now)

        candidate.X = centerX

        candidate.Top = y
        candidate.Bottom = bottom

        candidate.Width = width
        candidate.Height = height

        candidate.LastSeen = now
        candidate.Lane = lane
        candidate.IsTail = isTail

        if isTail then

            TailCount[lane] += 1

            Tails[lane][TailCount[lane]] =
                candidate

            continue
        end

        count += 1

        if candidate.Hit then
            continue
        end

        if candidate.Samples < 2 then
            continue
        end

        if candidate.Velocity <
            CONFIG.MinimumVelocity then

            continue
        end

        local velocity = candidate.Velocity

        local prediction =
            centerY+velocity*timing

        local previous =
            candidate.PreviousY+velocity*timing

        local tolerance = math.clamp(
            velocity*STATE.FrameTime*0.5,
            2,
            18
        )

        local crossed =
            previous < g.HitY
            and prediction >= g.HitY

        local inside =
            math.abs(prediction-g.HitY)
            <= tolerance

        if crossed or inside then

            if prediction > BestHeadY[lane] then

                BestHeadY[lane] = prediction
                BestHead[lane] = candidate
            end
        end
    end

    for lane = 1,4 do
        local list = Tails[lane]

        for i = #list,TailCount[lane]+1,-1 do
            list[i] = nil
        end
    end

    STATE.DetectedNotes = count
end

--==================================================
-- HOLD MATCHING
--==================================================

local function FindTail(head,lane)
    local best
    local bestDistance = math.huge

    for i = 1,TailCount[lane] do

        local tail = Tails[lane][i]

        local distance = math.abs(
            tail.Bottom-head.Y
        )

        local sameColumn =
            math.abs(tail.X-head.X)
            < Geometry.LaneWidth*0.15

        local extendsUp =
            tail.Top < head.Y-head.Height*0.5

        if sameColumn
            and extendsUp
            and distance < head.Height
            and distance < bestDistance then

            best = tail
            bestDistance = distance
        end
    end

    return best
end

--==================================================
-- RELEASE CONTROLLER
--==================================================

local function UpdateRelease(index,now)
    local lane = LaneStates[index]

    if not lane.Down then
        return
    end

    if not lane.Hold then

        if now >= lane.ReleaseTime then
            ReleaseLane(index)
        end

        return
    end

    local tail = lane.Tail

    if tail
        and tail.Object.Parent
        and tail.LastSeen == now then

        lane.LastSeen = now

        local predictedTop =
            tail.Top
            + math.max(0,tail.Velocity)
            * CONFIG.TimingOffset/1000

        if predictedTop >= Geometry.HitY then
            ReleaseLane(index)
        end

    elseif now-lane.LastSeen >
        CONFIG.HoldMissingGrace then

        ReleaseLane(index)
    end
end

--==================================================
-- NOTE CONTROLLER
--==================================================

local function PlayHead(index,head,now)
    if not head or head.Hit then
        return
    end

    local lane = LaneStates[index]

    -- Preserva notas longas enquanto outras
    -- pistas executam notas independentes.

    if lane.Hold then
        return
    end

    -- Evita acionamento duplicado causado por
    -- objetos gráficos sobrepostos.

    if now-lane.LastHitTime < 0.012 then

        head.Hit = true

        return
    end

    if lane.Down then

        ReleaseLane(index)

        if lane.Down then
            return
        end
    end

    local tail

    if not head.Bend then
        tail = FindTail(head,index)
    end

    if not SendKey(index,true) then

        STATE.Enabled = false

        ReleaseAll()

        StartButton.Text = "ATIVAR MOTOR [F8]"

        return
    end

    head.Hit = true

    lane.LastHitTime = now

    STATE.PlayedNotes += 1

    if head.Bend then
        STATE.DetectedBends += 1
    end

    if tail then

        lane.Hold = true
        lane.Tail = tail

        lane.LastSeen = now

        STATE.DetectedHolds += 1

    else

        lane.Hold = false
        lane.Tail = nil

        lane.ReleaseTime =
            now+CONFIG.TapDuration
    end
end

--==================================================
-- ENGINE CONTROL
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

        RefreshGeometry()

        StartButton.Text =
            "DESATIVAR MOTOR [F8]"

        if InputAvailable then

            SetStatus(
                "Motor ativo • Performance",
                CONFIG.Theme.Green
            )

        else

            SetStatus(
                "Monitor visual • Sem input",
                CONFIG.Theme.Yellow
            )
        end

        for _,candidate in ipairs(Candidates) do

            candidate.LastTime = 0
            candidate.Samples = 0
            candidate.Hit = false
        end

    else

        ReleaseAll()

        StartButton.Text =
            "ATIVAR MOTOR [F8]"

        SetStatus(
            STATE.Calibrated
                and "Calibrado • Motor desativado"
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

    local x = math.min(a.X,b.X)
    local y = math.min(a.Y,b.Y)

    local width = math.abs(a.X-b.X)
    local height = math.abs(a.Y-b.Y)

    RegionFrame.Position =
        UDim2.fromOffset(x,y)

    RegionFrame.Size =
        UDim2.fromOffset(width,height)

    RegionFrame.Visible = true

    return x,y,width,height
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

    RegionFrame.Visible = false
    HitLine.Visible = false

    RegionStroke.Color = CONFIG.Theme.Red

    SelectionLayer.Visible = true
    Instruction.Visible = true

    Instruction.Text =
        "CLIQUE E ARRASTE SOBRE AS QUATRO PISTAS"
end

local function FinishCalibration()

    local x,y,width,height = UpdateRegion()

    STATE.Dragging = false

    if not width
        or width < CONFIG.MinimumWidth
        or height < CONFIG.MinimumHeight then

        RegionFrame.Visible = false

        Instruction.Text =
            "ÁREA MUITO PEQUENA — TENTE NOVAMENTE"

        return
    end

    local screen = ScreenSize()

    STATE.Region = {
        X = x/screen.X,
        Y = y/screen.Y,

        Width = width/screen.X,
        Height = height/screen.Y
    }

    STATE.Calibrated = true
    STATE.Selecting = false

    STATE.HitLine = CONFIG.DefaultHitLine

    RegionFrame.Position = UDim2.fromScale(
        STATE.Region.X,
        STATE.Region.Y
    )

    RegionFrame.Size = UDim2.fromScale(
        STATE.Region.Width,
        STATE.Region.Height
    )

    HitLine.Position = UDim2.fromScale(
        0,STATE.HitLine
    )

    HitLine.Visible = true

    RegionStroke.Color = CONFIG.Theme.Green

    SelectionLayer.Visible = false
    Instruction.Visible = false

    Panel.Visible = STATE.Visible

    RefreshGeometry()

    SetStatus(
        "Área calibrada • 4 pistas",
        CONFIG.Theme.Green
    )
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
    RegionFrame.Visible = true

    SelectionLayer.Visible = true
    Instruction.Visible = true

    Instruction.Text =
        "CLIQUE NA LINHA DOURADA DE ACERTO"
end

local function FinishLineCalibration(position)

    RefreshGeometry()

    STATE.HitLine = math.clamp(
        (position.Y-Geometry.Y)/Geometry.Height,
        0.05,0.99
    )

    HitLine.Position = UDim2.fromScale(
        0,STATE.HitLine
    )

    HitLine.Visible = true

    STATE.SelectingLine = false

    SelectionLayer.Visible = false
    Instruction.Visible = false

    Panel.Visible = STATE.Visible

    RefreshGeometry()

    SetStatus(
        "Linha de acerto calibrada",
        CONFIG.Theme.Green
    )
end

--==================================================
-- DIAGNOSTICS
--==================================================

local function PrintDiagnostics()

    print("===================================")
    print(" LKZ JAZZ ENGINE V"..CONFIG.Version)
    print(" PERFORMANCE DIAGNOSTICS")
    print("===================================")

    print("FPS:",STATE.FPS)
    print("Enabled:",STATE.Enabled)
    print("Virtual input:",InputAvailable)

    print("GUI objects:",#Objects)
    print("Cached candidates:",#Candidates)

    print("Detected notes:",STATE.DetectedNotes)
    print("Played notes:",STATE.PlayedNotes)
    print("Hold notes:",STATE.DetectedHolds)
    print("Bend notes:",STATE.DetectedBends)

    print("Timing:",CONFIG.TimingOffset,"ms")

    print(string.format(
        "Discovery: %.3f ms",
        STATE.DiscoveryTime
    ))

    print(string.format(
        "Processing: %.3f ms",
        STATE.ProcessingTime
    ))

    for i = 1,4 do

        local lane = LaneStates[i]

        print(
            CONFIG.Lanes[i].Name,
            "DOWN:",lane.Down,
            "HOLD:",lane.Hold
        )
    end

    local now = os.clock()
    local printed = 0

    for _,candidate in ipairs(Candidates) do

        if now-candidate.LastSeen < 0.15 then

            print(
                candidate.Object:GetFullName(),
                candidate.IsTail and "TAIL"
                    or candidate.Bend and "BEND"
                    or "HEAD",
                candidate.Lane
            )

            printed += 1

            if printed >= 12 then
                break
            end
        end
    end

    print("===================================")
end

--==================================================
-- BUTTON EVENTS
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
-- KEYBOARD CONTROLS
--==================================================

Connections.InputBegan =
    UIS.InputBegan:Connect(function(input)

    local key = input.KeyCode

    if key == Enum.KeyCode.Insert then

        STATE.Visible = not STATE.Visible

        if not STATE.Selecting
            and not STATE.SelectingLine then

            Panel.Visible = STATE.Visible

            RegionFrame.Visible =
                STATE.Visible and STATE.Calibrated
        end

        return
    end

    if key == Enum.KeyCode.F6 then
        StartCalibration()
        return
    end

    if key == Enum.KeyCode.F7 then
        StartLineCalibration()
        return
    end

    if key == Enum.KeyCode.F8 then

        if not STATE.Selecting
            and not STATE.SelectingLine then

            SetEnabled(not STATE.Enabled)
        end

        return
    end

    if key == Enum.KeyCode.F9 then
        PrintDiagnostics()
        return
    end

    if key == Enum.KeyCode.Escape then

        SetEnabled(false)

        STATE.Selecting = false
        STATE.SelectingLine = false
        STATE.Dragging = false

        SelectionLayer.Visible = false
        Instruction.Visible = false

        Panel.Visible = STATE.Visible

        RegionFrame.Visible =
            STATE.Visible and STATE.Calibrated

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
end)

Connections.InputChanged =
    UIS.InputChanged:Connect(function(input)

    if STATE.Selecting
        and STATE.Dragging
        and input.UserInputType ==
            Enum.UserInputType.MouseMovement then

        STATE.EndPosition =
            UIS:GetMouseLocation()

        UpdateRegion()
    end
end)

Connections.InputEnded =
    UIS.InputEnded:Connect(function(input)

    if STATE.Selecting
        and STATE.Dragging
        and input.UserInputType ==
            Enum.UserInputType.MouseButton1 then

        STATE.EndPosition =
            UIS:GetMouseLocation()

        FinishCalibration()
    end
end)

Connections.FocusLost =
    UIS.WindowFocusReleased:Connect(function()

    if STATE.Enabled then
        SetEnabled(false)
    end
end)

--==================================================
-- BACKGROUND DISCOVERY
--==================================================

Connections.Discovery =
    RunService.Heartbeat:Connect(function()

    if STATE.Destroyed then
        return
    end

    ProcessDiscovery()
end)

--==================================================
-- MAIN PERFORMANCE LOOP
--==================================================

local StatsTimer = 0
local Frames = 0

Connections.Render =
    RunService.RenderStepped:Connect(function(dt)

    if STATE.Destroyed then
        return
    end

    STATE.FrameTime =
        STATE.FrameTime*0.9
        + dt*0.1

    StatsTimer += dt
    Frames += 1

    -- Atualiza interface apenas duas vezes por segundo.

    if StatsTimer >= 0.5 then

        STATE.FPS = math.floor(
            Frames/StatsTimer
        )

        if Panel.Visible then

            Stats.Text = string.format(
                "FPS: %d | NOTES: %d | HOLD: %d",
                STATE.FPS,
                STATE.PlayedNotes,
                STATE.DetectedHolds
            )
        end

        StatsTimer = 0
        Frames = 0
    end

    if not STATE.Enabled
        or not STATE.Calibrated then

        -- Tenta liberar entradas pendentes.

        for i = 1,4 do
            if LaneStates[i].Down then
                ReleaseLane(i)
            end
        end

        return
    end

    if UIS:GetFocusedTextBox() then

        SetEnabled(false)

        return
    end

    local started = os.clock()

    local screen = ScreenSize()

    if screen ~= CachedScreen then
        RefreshGeometry()
    end

    local now = os.clock()

    ScanCandidates(now)

    -- Primeiro atualiza as quatro liberações.

    for i = 1,4 do
        UpdateRelease(i,now)
    end

    -- Depois processa novos acionamentos.
    -- Cada pista funciona de forma independente.

    for i = 1,4 do

        if not STATE.Enabled then
            break
        end

        local head = BestHead[i]

        if head then
            PlayHead(i,head,now)
        end
    end

    STATE.ProcessingTime =
        (os.clock()-started)*1000
end)

--==================================================
-- CLEANUP
--==================================================

GUI.Destroying:Connect(function()

    ReleaseAll()

    STATE.Destroyed = true
    STATE.Enabled = false

    for _,connection in pairs(Connections) do
        connection:Disconnect()
    end

    table.clear(Connections)

    table.clear(Objects)
    table.clear(ObjectIndex)

    table.clear(Candidates)
    table.clear(CandidateIndex)

    table.clear(Pending)
    table.clear(PendingSet)
end)

--==================================================
-- INITIALIZATION
--==================================================

Panel.Position = UDim2.fromOffset(-350,70)

Tween(Panel,{
    Position = UDim2.fromOffset(25,70)
},0.65)

print("===================================")
print(" LKZ JAZZ ENGINE V0.3.0")
print(" PERFORMANCE UPDATE")
print("===================================")
print(" SMART CACHE: READY")
print(" ADAPTIVE DISCOVERY: READY")
print(" MULTI KEY ENGINE: READY")
print(" HOLD ENGINE: READY")
print(" BEND RECOGNITION: EXPERIMENTAL")
print(" VIRTUAL INPUT:",InputAvailable)
print("===================================")
