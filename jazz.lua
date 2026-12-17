--[[
    LKZ JAZZ ENGINE
    VERSION: 0.1.0
    CLIENT SIDE
    VISUAL & REGION CALIBRATION
]]

local Players = game:GetService("Players")
local UIS = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")

local Player = Players.LocalPlayer
local PlayerGui = Player:WaitForChild("PlayerGui")

local OLD = PlayerGui:FindFirstChild("LKZ_JAZZ_ENGINE")

if OLD then
    OLD:Destroy()
end

local CONFIG = {
    Theme = {
        Background = Color3.fromRGB(13, 13, 16),
        Secondary = Color3.fromRGB(23, 23, 28),
        Red = Color3.fromRGB(235, 35, 55),
        Green = Color3.fromRGB(40, 235, 130),
        White = Color3.fromRGB(245, 245, 245),
        Gray = Color3.fromRGB(140, 140, 150)
    },

    Lanes = {"S", "F", "J", "K"},

    MinimumWidth = 80,
    MinimumHeight = 100
}

local STATE = {
    Selecting = false,
    Dragging = false,
    Calibrated = false,
    Visible = true,

    StartPosition = nil,
    EndPosition = nil,
    Region = nil
}

local function Create(class, properties, parent)
    local object = Instance.new(class)

    for key, value in pairs(properties) do
        object[key] = value
    end

    object.Parent = parent

    return object
end

local function Tween(object, properties, duration)
    TweenService:Create(
        object,
        TweenInfo.new(
            duration or 0.2,
            Enum.EasingStyle.Quint,
            Enum.EasingDirection.Out
        ),
        properties
    ):Play()
end

local function Corner(object, radius)
    return Create("UICorner", {
        CornerRadius = UDim.new(0, radius)
    }, object)
end

local GUI = Create("ScreenGui", {
    Name = "LKZ_JAZZ_ENGINE",
    ResetOnSpawn = false,
    IgnoreGuiInset = true,
    DisplayOrder = 1000,
    ZIndexBehavior = Enum.ZIndexBehavior.Sibling
}, PlayerGui)

-- Interface principal

local Panel = Create("Frame", {
    Name = "MainPanel",
    Size = UDim2.fromOffset(310, 208),
    Position = UDim2.fromOffset(25, 70),
    BackgroundColor3 = CONFIG.Theme.Background,
    BackgroundTransparency = 0.08,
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
    TextSize = 19,
    Font = Enum.Font.GothamBold,
    TextXAlignment = Enum.TextXAlignment.Left,
    ZIndex = 21
}, Panel)

local Subtitle = Create("TextLabel", {
    Size = UDim2.new(1, -30, 0, 18),
    Position = UDim2.fromOffset(15, 43),
    BackgroundTransparency = 1,
    Text = "V0.1.0  /  REGION CALIBRATION",
    TextColor3 = CONFIG.Theme.Gray,
    TextSize = 10,
    Font = Enum.Font.GothamMedium,
    TextXAlignment = Enum.TextXAlignment.Left,
    ZIndex = 21
}, Panel)

-- Status

local StatusDot = Create("Frame", {
    Size = UDim2.fromOffset(9, 9),
    Position = UDim2.fromOffset(16, 79),
    BackgroundColor3 = CONFIG.Theme.Red,
    BorderSizePixel = 0,
    ZIndex = 21
}, Panel)

Corner(StatusDot, 100)

local StatusText = Create("TextLabel", {
    Size = UDim2.new(1, -48, 0, 20),
    Position = UDim2.fromOffset(32, 73),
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

-- Botões

local function CreateButton(text, y)
    local button = Create("TextButton", {
        Size = UDim2.new(1, -28, 0, 36),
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

    Corner(button, 7)

    button.MouseEnter:Connect(function()
        Tween(button, {
            BackgroundColor3 = CONFIG.Theme.Red
        })
    end)

    button.MouseLeave:Connect(function()
        Tween(button, {
            BackgroundColor3 = CONFIG.Theme.Secondary
        })
    end)

    return button
end

local SelectButton = CreateButton("SELECIONAR ÁREA", 105)
local ClearButton = CreateButton("LIMPAR CALIBRAÇÃO", 149)

Create("TextLabel", {
    Size = UDim2.new(1, 0, 0, 16),
    Position = UDim2.fromOffset(0, 188),
    BackgroundTransparency = 1,
    Text = "INSERT • MENU     F6 • CALIBRAR",
    TextColor3 = CONFIG.Theme.Gray,
    TextSize = 9,
    Font = Enum.Font.GothamMedium,
    ZIndex = 21
}, Panel)

-- Camada de seleção

local SelectionLayer = Create("TextButton", {
    Name = "SelectionLayer",
    Size = UDim2.fromScale(1, 1),
    BackgroundColor3 = Color3.new(0, 0, 0),
    BackgroundTransparency = 0.65,
    BorderSizePixel = 0,
    Text = "",
    AutoButtonColor = false,
    Visible = false,
    ZIndex = 5
}, GUI)

local Instruction = Create("TextLabel", {
    Size = UDim2.new(1, 0, 0, 40),
    Position = UDim2.fromOffset(0, 18),
    BackgroundTransparency = 1,
    Text = "CLIQUE E ARRASTE SOBRE AS QUATRO PISTAS",
    TextColor3 = CONFIG.Theme.White,
    TextSize = 18,
    Font = Enum.Font.GothamBold,
    Visible = false,
    ZIndex = 10
}, GUI)

local Region = Create("Frame", {
    Name = "DetectionRegion",
    BackgroundColor3 = CONFIG.Theme.Red,
    BackgroundTransparency = 0.94,
    BorderSizePixel = 0,
    Visible = false,
    Active = false,
    ZIndex = 8
}, GUI)

local RegionStroke = Create("UIStroke", {
    Color = CONFIG.Theme.Red,
    Thickness = 2
}, Region)

local LaneLabels = {}

-- Quatro pistas de visualização

for index, key in ipairs(CONFIG.Lanes) do
    local lane = Create("Frame", {
        Size = UDim2.fromScale(0.25, 1),
        Position = UDim2.fromScale((index - 1) / 4, 0),
        BackgroundTransparency = 1,
        Active = false,
        ZIndex = 9
    }, Region)

    if index > 1 then
        Create("Frame", {
            Size = UDim2.new(0, 1, 1, 0),
            BackgroundColor3 = CONFIG.Theme.White,
            BackgroundTransparency = 0.55,
            BorderSizePixel = 0,
            ZIndex = 9
        }, lane)
    end

    local label = Create("TextLabel", {
        Size = UDim2.new(1, 0, 0, 26),
        Position = UDim2.new(0, 0, 1, -26),
        BackgroundColor3 = Color3.new(0, 0, 0),
        BackgroundTransparency = 0.45,
        Text = key,
        TextColor3 = CONFIG.Theme.White,
        TextSize = 18,
        Font = Enum.Font.GothamBold,
        ZIndex = 10
    }, lane)

    LaneLabels[index] = label
end

-- Atualização do retângulo

local function UpdateRegion()
    if not STATE.StartPosition or not STATE.EndPosition then
        return
    end

    local start = STATE.StartPosition
    local finish = STATE.EndPosition

    local x = math.min(start.X, finish.X)
    local y = math.min(start.Y, finish.Y)

    local width = math.abs(finish.X - start.X)
    local height = math.abs(finish.Y - start.Y)

    Region.Position = UDim2.fromOffset(x, y)
    Region.Size = UDim2.fromOffset(width, height)
    Region.Visible = true

    return x, y, width, height
end

-- Iniciar seleção

local function StartCalibration()
    STATE.Selecting = true
    STATE.Dragging = false
    STATE.Calibrated = false

    STATE.StartPosition = nil
    STATE.EndPosition = nil
    STATE.Region = nil

    Panel.Visible = false

    Region.Visible = false
    RegionStroke.Color = CONFIG.Theme.Red
    Region.BackgroundColor3 = CONFIG.Theme.Red

    SelectionLayer.Visible = true
    Instruction.Visible = true

    SetStatus(
        "Selecionando área...",
        CONFIG.Theme.Red
    )
end

-- Confirmar seleção

local function FinishCalibration()
    local x, y, width, height = UpdateRegion()

    STATE.Dragging = false

    if not width
        or width < CONFIG.MinimumWidth
        or height < CONFIG.MinimumHeight then

        Region.Visible = false
        Instruction.Text = "ÁREA MUITO PEQUENA — TENTE NOVAMENTE"

        return
    end

    local screen = GUI.AbsoluteSize

    STATE.Region = {
        X = x / screen.X,
        Y = y / screen.Y,
        Width = width / screen.X,
        Height = height / screen.Y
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

    SelectionLayer.Visible = false
    Instruction.Visible = false
    Panel.Visible = STATE.Visible

    RegionStroke.Color = CONFIG.Theme.Green
    Region.BackgroundColor3 = CONFIG.Theme.Green

    SetStatus(
        "Área calibrada • 4 pistas",
        CONFIG.Theme.Green
    )

    for _, label in ipairs(LaneLabels) do
        label.TextColor3 = CONFIG.Theme.Green
    end

    print("[LKZ JAZZ] Área calibrada.")
    print("[LKZ JAZZ] X:", x, "Y:", y)
    print("[LKZ JAZZ] Width:", width, "Height:", height)
end

-- Limpar seleção

local function ClearCalibration()
    STATE.Selecting = false
    STATE.Dragging = false
    STATE.Calibrated = false
    STATE.Region = nil

    Region.Visible = false
    SelectionLayer.Visible = false
    Instruction.Visible = false

    Panel.Visible = STATE.Visible

    SetStatus(
        "Aguardando calibração",
        CONFIG.Theme.Red
    )
end

SelectButton.Activated:Connect(function()
    Instruction.Text =
        "CLIQUE E ARRASTE SOBRE AS QUATRO PISTAS"

    StartCalibration()
end)

ClearButton.Activated:Connect(ClearCalibration)

-- Controles

local Connections = {}

Connections.Began = UIS.InputBegan:Connect(function(input, processed)
    if input.KeyCode == Enum.KeyCode.Insert then
        STATE.Visible = not STATE.Visible

        if not STATE.Selecting then
            Panel.Visible = STATE.Visible
            Region.Visible =
                STATE.Visible and STATE.Calibrated
        end
    end

    if input.KeyCode == Enum.KeyCode.F6 then
        Instruction.Text =
            "CLIQUE E ARRASTE SOBRE AS QUATRO PISTAS"

        StartCalibration()
        return
    end

    if input.KeyCode == Enum.KeyCode.Escape
        and STATE.Selecting then

        ClearCalibration()
        return
    end

    if STATE.Selecting
        and input.UserInputType ==
        Enum.UserInputType.MouseButton1 then

        STATE.Dragging = true

        STATE.StartPosition = UIS:GetMouseLocation()
        STATE.EndPosition = STATE.StartPosition

        UpdateRegion()
    end
end)

Connections.Changed = UIS.InputChanged:Connect(function(input)
    if STATE.Selecting
        and STATE.Dragging
        and input.UserInputType ==
        Enum.UserInputType.MouseMovement then

        STATE.EndPosition = UIS:GetMouseLocation()

        UpdateRegion()
    end
end)

Connections.Ended = UIS.InputEnded:Connect(function(input)
    if STATE.Selecting
        and STATE.Dragging
        and input.UserInputType ==
        Enum.UserInputType.MouseButton1 then

        STATE.EndPosition = UIS:GetMouseLocation()

        FinishCalibration()
    end
end)

GUI.Destroying:Connect(function()
    for _, connection in pairs(Connections) do
        connection:Disconnect()
    end
end)

-- Animação de inicialização

Panel.Position = UDim2.fromOffset(-330, 70)

Tween(Panel, {
    Position = UDim2.fromOffset(25, 70)
}, 0.65)

print("================================")
print(" LKZ JAZZ ENGINE V0.1.0")
print(" CLIENT SIDE INITIALIZED")
print(" REGION CALIBRATION READY")
print(" LANES: S | F | J | K")
print("================================")
