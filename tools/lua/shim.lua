-- A tiny pretend Roblox for testing Luau-style scripts under Lua 5.3 (texlua).
-- It checks property names, property TYPES, Enum names, method names and event names, so typos and wrong
-- argument types fail here the way they would in Studio. It also has pretend players, characters, click
-- detectors, remote events, tweens, avatars and screen GUIs (LocalScripts really run, as that player).
local Shim = { errors = {}, printed = {}, remoteLog = {}, httpLog = {} }

local realTime = os.time
local realPrint = print

----------------------------------------------------------------------
-- printing
----------------------------------------------------------------------
local function joinArgs(...)
  local t = table.pack(...)
  local out = {}
  for i = 1, t.n do out[#out + 1] = tostring(t[i]) end
  return table.concat(out, " ")
end
function Shim.setQuiet(q) Shim.quiet = q end
_G.print = function(...)
  local line = joinArgs(...)
  Shim.printed[#Shim.printed + 1] = "P " .. line
  if not Shim.quiet then realPrint(line) end
end
_G.warn = function(...)
  local line = joinArgs(...)
  Shim.printed[#Shim.printed + 1] = "W " .. line
  if not Shim.quiet then realPrint("WARN " .. line) end
end
function Shim.hasOutput(pattern, kind)
  for _, l in ipairs(Shim.printed) do
    if (not kind or l:sub(1, 1) == kind) and l:find(pattern, 1, true) then return true end
  end
  return false
end
function Shim.countOutput(pattern)
  local n = 0
  for _, l in ipairs(Shim.printed) do if l:find(pattern, 1, true) then n = n + 1 end end
  return n
end

----------------------------------------------------------------------
-- math extras that Luau has
----------------------------------------------------------------------
math.clamp = function(x, a, b) return math.max(a, math.min(b, x)) end
math.round = function(x) return math.floor(x + 0.5) end

----------------------------------------------------------------------
-- typeof
----------------------------------------------------------------------
local TYPEOF = {} -- metatable -> type name
_G.typeof = function(v)
  local t = type(v)
  if t ~= "table" then return t end
  local mt = getmetatable(v)
  return (mt and TYPEOF[mt]) or "table"
end

----------------------------------------------------------------------
-- time and tasks (virtual time; every coroutine remembers which "client" it belongs to)
----------------------------------------------------------------------
local now = 0
local sleepers = {}
local coClient = setmetatable({}, { __mode = "k" })
Shim.currentClient = nil
function Shim.now() return now end
os.time = function(t) if t then return realTime(t) end return 1700000000 + math.floor(now) end

local function resume(co, ...)
  local previous = Shim.currentClient
  Shim.currentClient = coClient[co]
  local ok, request = coroutine.resume(co, ...)
  Shim.currentClient = previous
  if not ok then
    Shim.errors[#Shim.errors + 1] = tostring(request)
    realPrint("[THREAD ERROR] " .. tostring(request))
    return
  end
  if coroutine.status(co) == "suspended" then
    sleepers[#sleepers + 1] = { co = co, wake = now + (tonumber(request) or 0) }
  end
end

_G.task = {
  spawn = function(fn, ...)
    if type(fn) ~= "function" then error("invalid argument #1 to 'spawn' (function or thread expected)", 2) end
    local co = coroutine.create(fn)
    coClient[co] = Shim.currentClient
    resume(co, ...)
    return co
  end,
  wait = function(t)
    if t ~= nil and type(t) ~= "number" then error("invalid argument #1 to 'wait' (number expected, got " .. type(t) .. ")", 2) end
    t = t or (1 / 60)
    if coroutine.isyieldable() then coroutine.yield(t) else now = now + t end
    return t
  end,
  delay = function(t, fn, ...)
    if type(t) ~= "number" then error("invalid argument #1 to 'delay' (number expected, got " .. type(t) .. ")", 2) end
    if type(fn) ~= "function" then error("invalid argument #2 to 'delay' (function expected)", 2) end
    local args = table.pack(...)
    local co = coroutine.create(function() coroutine.yield(t); fn(table.unpack(args, 1, args.n)) end)
    coClient[co] = Shim.currentClient
    resume(co)
  end,
}
_G.task.defer = function(fn, ...) return _G.task.delay(0, fn, ...) end

function Shim.advance(seconds)
  local target = now + seconds
  while true do
    local bestIndex, bestWake
    for i, s in ipairs(sleepers) do
      if s.wake <= target and (not bestWake or s.wake < bestWake) then bestIndex, bestWake = i, s.wake end
    end
    if not bestIndex then break end
    local s = table.remove(sleepers, bestIndex)
    if s.wake > now then now = s.wake end
    resume(s.co)
  end
  now = target
end

----------------------------------------------------------------------
-- Vector3 / CFrame / Color3 / UDim / UDim2 / Vector2 / TweenInfo
----------------------------------------------------------------------
local V3 = {}
TYPEOF[V3] = "Vector3"
V3.__index = function(t, k)
  if k == "Magnitude" then return math.sqrt(t.X * t.X + t.Y * t.Y + t.Z * t.Z) end
  if k == "Unit" then
    local m = math.sqrt(t.X * t.X + t.Y * t.Y + t.Z * t.Z)
    return V3.new(t.X / m, t.Y / m, t.Z / m)
  end
  return V3[k]
end
function V3.new(x, y, z)
  if (x ~= nil and type(x) ~= "number") or (y ~= nil and type(y) ~= "number") or (z ~= nil and type(z) ~= "number") then
    error("invalid argument to Vector3.new (number expected)", 2)
  end
  return setmetatable({ X = x or 0, Y = y or 0, Z = z or 0 }, V3)
end
V3.__add = function(a, b) return V3.new(a.X + b.X, a.Y + b.Y, a.Z + b.Z) end
V3.__sub = function(a, b) return V3.new(a.X - b.X, a.Y - b.Y, a.Z - b.Z) end
V3.__unm = function(a) return V3.new(-a.X, -a.Y, -a.Z) end
V3.__mul = function(a, b)
  if type(a) == "number" then return V3.new(a * b.X, a * b.Y, a * b.Z) end
  if type(b) == "number" then return V3.new(a.X * b, a.Y * b, a.Z * b) end
  return V3.new(a.X * b.X, a.Y * b.Y, a.Z * b.Z)
end
V3.__div = function(a, b)
  if type(b) == "number" then return V3.new(a.X / b, a.Y / b, a.Z / b) end
  return V3.new(a.X / b.X, a.Y / b.Y, a.Z / b.Z)
end
V3.__eq = function(a, b) return a.X == b.X and a.Y == b.Y and a.Z == b.Z end
V3.__tostring = function(a) return string.format("(%.3f, %.3f, %.3f)", a.X, a.Y, a.Z) end
function V3.Cross(a, b) return V3.new(a.Y * b.Z - a.Z * b.Y, a.Z * b.X - a.X * b.Z, a.X * b.Y - a.Y * b.X) end
function V3.Dot(a, b) return a.X * b.X + a.Y * b.Y + a.Z * b.Z end
V3.zero = V3.new(0, 0, 0)
_G.Vector3 = V3

local CFr = {}
TYPEOF[CFr] = "CFrame"
local function ident() return { { 1, 0, 0 }, { 0, 1, 0 }, { 0, 0, 1 } } end
local function mk(x, y, z, m) return setmetatable({ x = x, y = y, z = z, m = m }, CFr) end
CFr.__index = function(t, k)
  if k == "Position" then return V3.new(t.x, t.y, t.z) end
  if k == "RightVector" then return V3.new(t.m[1][1], t.m[2][1], t.m[3][1]) end
  if k == "UpVector" then return V3.new(t.m[1][2], t.m[2][2], t.m[3][2]) end
  if k == "LookVector" then return V3.new(-t.m[1][3], -t.m[2][3], -t.m[3][3]) end
  if k == "X" then return t.x end
  if k == "Y" then return t.y end
  if k == "Z" then return t.z end
  return CFr[k]
end
local function matmul(a, b)
  local r = {}
  for i = 1, 3 do
    r[i] = {}
    for j = 1, 3 do r[i][j] = a[i][1] * b[1][j] + a[i][2] * b[2][j] + a[i][3] * b[3][j] end
  end
  return r
end
function CFr.lookAt(at, target, up)
  up = up or V3.new(0, 1, 0)
  local z = (at - target).Unit
  local x = up:Cross(z)
  if x.Magnitude < 1e-9 then error("lookAt: direction is parallel to up") end
  x = x.Unit
  local y = z:Cross(x)
  return mk(at.X, at.Y, at.Z, { { x.X, y.X, z.X }, { x.Y, y.Y, z.Y }, { x.Z, y.Z, z.Z } })
end
function CFr.new(a, b, c)
  if typeof(a) == "Vector3" and typeof(b) == "Vector3" then return CFr.lookAt(a, b) end
  if typeof(a) == "Vector3" then return mk(a.X, a.Y, a.Z, ident()) end
  if (a ~= nil and type(a) ~= "number") or (b ~= nil and type(b) ~= "number") or (c ~= nil and type(c) ~= "number") then
    error("invalid argument to CFrame.new (number expected)", 2)
  end
  return mk(a or 0, b or 0, c or 0, ident())
end
-- Roblox: CFrame.Angles(rx, ry, rz) = Rx * Ry * Rz
function CFr.Angles(rx, ry, rz)
  local cx, sx, cy, sy, cz, sz = math.cos(rx), math.sin(rx), math.cos(ry), math.sin(ry), math.cos(rz), math.sin(rz)
  local Rx = { { 1, 0, 0 }, { 0, cx, -sx }, { 0, sx, cx } }
  local Ry = { { cy, 0, sy }, { 0, 1, 0 }, { -sy, 0, cy } }
  local Rz = { { cz, -sz, 0 }, { sz, cz, 0 }, { 0, 0, 1 } }
  return mk(0, 0, 0, matmul(Rx, matmul(Ry, Rz)))
end
CFr.__mul = function(a, b)
  if getmetatable(b) == V3 then
    return V3.new(
      a.x + a.m[1][1] * b.X + a.m[1][2] * b.Y + a.m[1][3] * b.Z,
      a.y + a.m[2][1] * b.X + a.m[2][2] * b.Y + a.m[2][3] * b.Z,
      a.z + a.m[3][1] * b.X + a.m[3][2] * b.Y + a.m[3][3] * b.Z)
  end
  if getmetatable(b) ~= CFr then error("attempt to multiply a CFrame with " .. typeof(b), 2) end
  local p = a * V3.new(b.x, b.y, b.z)
  return mk(p.X, p.Y, p.Z, matmul(a.m, b.m))
end
function CFr.Inverse(a)
  local m = a.m
  local t = { { m[1][1], m[2][1], m[3][1] }, { m[1][2], m[2][2], m[3][2] }, { m[1][3], m[2][3], m[3][3] } }
  return mk(
    -(t[1][1] * a.x + t[1][2] * a.y + t[1][3] * a.z),
    -(t[2][1] * a.x + t[2][2] * a.y + t[2][3] * a.z),
    -(t[3][1] * a.x + t[3][2] * a.y + t[3][3] * a.z), t)
end
function CFr.ToObjectSpace(a, b) return a:Inverse() * b end
function CFr.PointToObjectSpace(a, v) return a:Inverse() * v end
function CFr.ToWorldSpace(a, b) return a * b end
function CFr.PointToWorldSpace(a, v) return a * v end
function CFr.VectorToWorldSpace(a, v)
  return V3.new(a.m[1][1] * v.X + a.m[1][2] * v.Y + a.m[1][3] * v.Z,
    a.m[2][1] * v.X + a.m[2][2] * v.Y + a.m[2][3] * v.Z,
    a.m[3][1] * v.X + a.m[3][2] * v.Y + a.m[3][3] * v.Z)
end
CFr.__eq = function(a, b)
  if a.x ~= b.x or a.y ~= b.y or a.z ~= b.z then return false end
  for i = 1, 3 do for j = 1, 3 do if a.m[i][j] ~= b.m[i][j] then return false end end end
  return true
end
CFr.__tostring = function(a) return string.format("%.3f, %.3f, %.3f", a.x, a.y, a.z) end
_G.CFrame = CFr

local C3MT = {}
TYPEOF[C3MT] = "Color3"
C3MT.__eq = function(a, b) return a.R == b.R and a.G == b.G and a.B == b.B end
-- Like Roblox: the channels R, G and B run from 0 to 1.
_G.Color3 = {
  fromRGB = function(r, g, b) return setmetatable({ R = r / 255, G = g / 255, B = b / 255, isColor = true }, C3MT) end,
  new = function(r, g, b) return setmetatable({ R = r or 0, G = g or 0, B = b or 0, isColor = true }, C3MT) end,
}
C3MT.__index = {
  Lerp = function(a, b, t)
    if getmetatable(b) ~= C3MT then error("invalid argument #1 to 'Lerp' (Color3 expected)", 2) end
    return setmetatable({ R = a.R + (b.R - a.R) * t, G = a.G + (b.G - a.G) * t, B = a.B + (b.B - a.B) * t, isColor = true }, C3MT)
  end,
}

local U1MT, U2MT, V2MT, TIMT = {}, {}, {}, {}
TYPEOF[U1MT] = "UDim"; TYPEOF[U2MT] = "UDim2"; TYPEOF[V2MT] = "Vector2"; TYPEOF[TIMT] = "TweenInfo"
local function U1(s, o) return setmetatable({ Scale = s or 0, Offset = o or 0 }, U1MT) end
local function U2(xs, xo, ys, yo) return setmetatable({ X = U1(xs, xo), Y = U1(ys, yo) }, U2MT) end
U1MT.__eq = function(a, b) return a.Scale == b.Scale and a.Offset == b.Offset end
U2MT.__eq = function(a, b) return a.X == b.X and a.Y == b.Y end
_G.UDim = { new = U1 }
_G.UDim2 = {
  new = U2,
  fromScale = function(x, y) return U2(x, 0, y, 0) end,
  fromOffset = function(x, y) return U2(0, x, 0, y) end,
}
V2MT.__eq = function(a, b) return a.X == b.X and a.Y == b.Y end
_G.Vector2 = { new = function(x, y) return setmetatable({ X = x or 0, Y = y or 0 }, V2MT) end }

----------------------------------------------------------------------
-- Enums (unknown names raise errors like Studio does)
----------------------------------------------------------------------
local ENUMS = {
  Material = "Plastic Wood Slate Concrete Granite Brick Pebble Cobblestone Rock Sandstone Basalt CrackedLava Ice Glacier Snow Sand Salt Mud Ground Grass LeafyGrass Asphalt Limestone Pavement WoodPlanks Marble Metal CorrodedMetal DiamondPlate Foil SmoothPlastic Neon Glass ForceField Fabric Water Air",
  PartType = "Ball Block Cylinder Wedge CornerWedge",
  NormalId = "Right Top Back Left Bottom Front",
  SurfaceType = "Smooth Glue Weld Studs Inlet Universal Hinge Motor SteppingMotor SmoothNoOutlines",
  SurfaceGuiSizingMode = "FixedSize PixelsPerStud",
  Font = "Legacy Arial ArialBold SourceSans SourceSansBold SourceSansSemibold SourceSansLight SourceSansItalic Bodoni Garamond Cartoon Code Highway SciFi Arcade Fantasy Antique Gotham GothamMedium GothamBold GothamBlack Roboto Ubuntu Michroma",
  ModelStreamingMode = "Default Atomic Persistent PersistentPerPlayer Nonatomic",
  HumanoidRigType = "R6 R15",
  HumanoidDisplayDistanceType = "Viewer Subject None",
  HumanoidHealthDisplayType = "DisplayWhenDamaged AlwaysOn AlwaysOff",
  AnimationPriority = "Core Idle Movement Action Action2 Action3 Action4",
  HighlightDepthMode = "AlwaysOnTop Occluded",
  TextXAlignment = "Left Center Right",
  TextYAlignment = "Top Center Bottom",
  TextTruncate = "None AtEnd SplitWord",
  EasingStyle = "Linear Sine Back Quad Quart Quint Bounce Elastic Exponential Circular Cubic",
  EasingDirection = "In Out InOut",
  ZIndexBehavior = "Global Sibling",
  ApplyStrokeMode = "Contextual Border",
  RunContext = "Legacy Server Client Plugin",
  CameraType = "Fixed Watch Attach Track Follow Custom Scriptable Orbital",
  AssetFetchStatus = "Success Failure None Loading TimedOut",
}
local EnumItemMT = {}
TYPEOF[EnumItemMT] = "EnumItem"
EnumItemMT.__tostring = function(i) return "Enum." .. i.EnumType .. "." .. i.Name end
local Enum = {}
for enumName, names in pairs(ENUMS) do
  local valid, items = {}, {}
  for n in names:gmatch("%S+") do valid[n] = true end
  Enum[enumName] = setmetatable({}, { __index = function(t, k)
    if not valid[k] then error(tostring(k) .. " is not a valid member of Enum." .. enumName, 2) end
    local item = items[k]
    if not item then item = setmetatable({ Name = k, EnumType = enumName }, EnumItemMT); items[k] = item end
    return item
  end })
end
_G.Enum = setmetatable(Enum, { __index = function(_, k) error(tostring(k) .. " is not a valid Enum", 2) end })

_G.TweenInfo = {
  new = function(time, style, direction, repeatCount, reverses, delayTime)
    if time ~= nil and type(time) ~= "number" then error("invalid argument #1 to 'TweenInfo.new' (number expected)", 2) end
    if style ~= nil and (typeof(style) ~= "EnumItem" or style.EnumType ~= "EasingStyle") then error("invalid argument #2 to 'TweenInfo.new' (EasingStyle expected)", 2) end
    if direction ~= nil and (typeof(direction) ~= "EnumItem" or direction.EnumType ~= "EasingDirection") then error("invalid argument #3 to 'TweenInfo.new' (EasingDirection expected)", 2) end
    if repeatCount ~= nil and type(repeatCount) ~= "number" then error("invalid argument #4 to 'TweenInfo.new' (number expected)", 2) end
    if reverses ~= nil and type(reverses) ~= "boolean" then error("invalid argument #5 to 'TweenInfo.new' (boolean expected)", 2) end
    if delayTime ~= nil and type(delayTime) ~= "number" then error("invalid argument #6 to 'TweenInfo.new' (number expected)", 2) end
    return setmetatable({ Time = time or 1, EasingStyle = style or Enum.EasingStyle.Quad, EasingDirection = direction or Enum.EasingDirection.Out,
      RepeatCount = repeatCount or 0, Reverses = reverses or false, DelayTime = delayTime or 0 }, TIMT)
  end,
}

----------------------------------------------------------------------
-- Signals
----------------------------------------------------------------------
local SignalMT, ConnMT = {}, {}
SignalMT.__index = SignalMT
ConnMT.__index = ConnMT
TYPEOF[SignalMT] = "RBXScriptSignal"
TYPEOF[ConnMT] = "RBXScriptConnection"

local function newSignal(name)
  return setmetatable({ _name = name, _conns = {} }, SignalMT)
end
function SignalMT.Connect(self, fn)
  if type(fn) ~= "function" then error("Attempt to connect failed: Passed value is not a function", 2) end
  local conn = setmetatable({ Connected = true, _fn = fn, _client = Shim.currentClient, _signal = self }, ConnMT)
  self._conns[#self._conns + 1] = conn
  return conn
end
function SignalMT.Once(self, fn)
  local conn
  conn = self:Connect(function(...) conn:Disconnect(); return fn(...) end)
  return conn
end
function SignalMT.Wait() error("Signal:Wait is not supported by the pretend Roblox", 2) end
function SignalMT._disconnectAll(self)
  for _, c in ipairs(self._conns) do c.Connected = false end
  self._conns = {}
end
function ConnMT.Disconnect(self)
  self.Connected = false
  local list = self._signal._conns
  for i = 1, #list do if list[i] == self then table.remove(list, i); break end end
end

-- Runs every connected function, each in its own thread (like Roblox), in the order they were connected.
local function fire(signal, ...)
  local list = {}
  for i, c in ipairs(signal._conns) do list[i] = c end
  local args = table.pack(...)
  for _, conn in ipairs(list) do
    if conn.Connected then
      local co = coroutine.create(conn._fn)
      coClient[co] = conn._client
      resume(co, table.unpack(args, 1, args.n))
    end
  end
end
Shim.fire = fire

----------------------------------------------------------------------
-- Classes: property names + property types, signals, defaults
----------------------------------------------------------------------
-- property spec:  name:type   with type  b boolean, n number, s string, V3, V2, CF, C3, U2, U1,
--                 I instance-or-nil, A anything, E:EnumName
local CLASS = {}
local ClassMethods = {}
local BaseMethods = {}

local function class(name, super, props, signals, opts)
  opts = opts or {}
  local c = { name = name, super = super, props = {}, signals = {}, virtual = {}, defaults = {}, isa = { [name] = true }, mcache = {},
    creatable = opts.creatable }
  local s = super and CLASS[super]
  if s then
    for k, v in pairs(s.props) do c.props[k] = v end
    for k in pairs(s.signals) do c.signals[k] = true end
    for k, v in pairs(s.virtual) do c.virtual[k] = v end
    for k, v in pairs(s.defaults) do c.defaults[k] = v end
    for k in pairs(s.isa) do c.isa[k] = true end
  end
  for entry in (props or ""):gmatch("%S+") do
    local pname, ptype = entry:match("^([%w_]+):(.+)$")
    c.props[pname or entry] = ptype or "A"
  end
  for sig in (signals or ""):gmatch("%S+") do c.signals[sig] = true end
  for k, v in pairs(opts.defaults or {}) do c.defaults[k] = v end
  for k, v in pairs(opts.virtual or {}) do c.virtual[k] = v end
  CLASS[name] = c
  return c
end

local function getMethod(c, name)
  local m = c.mcache[name]
  if m ~= nil then return m or nil end
  local cur = c
  while cur do
    local t = ClassMethods[cur.name]
    if t and t[name] then c.mcache[name] = t[name]; return t[name] end
    cur = cur.super and CLASS[cur.super] or nil
  end
  m = BaseMethods[name]
  c.mcache[name] = m or false
  return m
end

local function expected(spec)
  local names = { b = "boolean", n = "number", s = "string", V3 = "Vector3", V2 = "Vector2", CF = "CFrame", C3 = "Color3", U2 = "UDim2", U1 = "UDim", I = "Object" }
  if spec:sub(1, 2) == "E:" then return "Enum." .. spec:sub(3) end
  return names[spec] or spec
end
local function checkType(spec, v)
  if spec == "A" then return true end
  if spec == "I" then return v == nil or typeof(v) == "Instance" end
  if v == nil then return false end
  if spec == "b" then return type(v) == "boolean" end
  if spec == "n" then return type(v) == "number" and v == v end
  if spec == "s" then return type(v) == "string" end
  if spec == "V3" then return typeof(v) == "Vector3" end
  if spec == "V2" then return typeof(v) == "Vector2" end
  if spec == "CF" then return typeof(v) == "CFrame" end
  if spec == "C3" then return typeof(v) == "Color3" end
  if spec == "U2" then return typeof(v) == "UDim2" end
  if spec == "U1" then return typeof(v) == "UDim" end
  if spec:sub(1, 2) == "E:" then return typeof(v) == "EnumItem" and v.EnumType == spec:sub(3) end
  error("shim: unknown property type " .. spec)
end

local WHITE, GREY = Color3.fromRGB(255, 255, 255), Color3.fromRGB(163, 162, 165)
local TEXT_PROPS = "Text:s TextColor3:C3 TextSize:n Font:E:Font TextScaled:b TextWrapped:b TextXAlignment:E:TextXAlignment TextYAlignment:E:TextYAlignment TextTruncate:E:TextTruncate TextTransparency:n TextStrokeTransparency:n RichText:b LineHeight:n"
local TEXT_DEFAULTS = { Text = "Label", TextColor3 = Color3.fromRGB(27, 42, 53), TextSize = 14, Font = Enum.Font.SourceSans, TextScaled = false,
  TextWrapped = false, TextXAlignment = Enum.TextXAlignment.Center, TextYAlignment = Enum.TextYAlignment.Center, TextTruncate = Enum.TextTruncate.None,
  TextTransparency = 0, TextStrokeTransparency = 1, RichText = false, LineHeight = 1 }
local function with(base, extra)
  local out = {}
  for k, v in pairs(base) do out[k] = v end
  for k, v in pairs(extra) do out[k] = v end
  return out
end

local game -- the current DataModel
local rawNew, setParent, getSignal, tagSignal

class("Instance", nil, "Name:s Archivable:b")
class("PVInstance", "Instance")
class("BasePart", "PVInstance",
  "Anchored:b Size:V3 CFrame:CF Color:C3 Material:E:Material Transparency:n CanCollide:b CanTouch:b CanQuery:b CastShadow:b Massless:b Reflectance:n Orientation:V3 TopSurface:E:SurfaceType BottomSurface:E:SurfaceType Locked:b",
  nil, { defaults = { Anchored = false, Size = V3.new(4, 1, 2), CFrame = CFr.new(), Color = GREY, Material = Enum.Material.Plastic, Transparency = 0,
    CanCollide = true, CanTouch = true, CanQuery = true, CastShadow = true, Massless = false, Reflectance = 0, Orientation = V3.new(0, 0, 0),
    TopSurface = Enum.SurfaceType.Smooth, BottomSurface = Enum.SurfaceType.Smooth, Locked = false },
    virtual = { Position = {
      get = function(self) return rawget(self, "_props").CFrame.Position end,
      set = function(self, v)
        if typeof(v) ~= "Vector3" then error("Unable to assign property Position. Vector3 expected, got " .. typeof(v), 3) end
        local props = rawget(self, "_props")
        props.CFrame = mk(v.X, v.Y, v.Z, props.CFrame.m)
      end } } })
class("Part", "BasePart", "Shape:E:PartType", nil, { creatable = true, defaults = { Shape = Enum.PartType.Block } })
class("SpawnLocation", "Part", "Neutral:b Duration:n Enabled:b AllowTeamChangeOnTouch:b TeamColor:A", nil,
  { creatable = true, defaults = { Neutral = true, Duration = 0, Enabled = true, AllowTeamChangeOnTouch = false, Size = V3.new(6, 1, 6) } })
class("Model", "PVInstance", "PrimaryPart:I ModelStreamingMode:E:ModelStreamingMode WorldPivot:CF", nil,
  { creatable = true, defaults = { ModelStreamingMode = Enum.ModelStreamingMode.Default } })
class("Folder", "Instance", nil, nil, { creatable = true })
class("LuaSourceContainer", "Instance", "Source:s")
class("BaseScript", "LuaSourceContainer", "Disabled:b RunContext:E:RunContext", nil, { defaults = { Disabled = false, RunContext = Enum.RunContext.Legacy } })
class("Script", "BaseScript", nil, nil, { creatable = true })
class("LocalScript", "BaseScript", nil, nil, { creatable = true })
class("ModuleScript", "LuaSourceContainer", nil, nil, { creatable = true })

class("DataModel", "Instance")
class("Workspace", "Model", "Gravity:n FallenPartsDestroyHeight:n StreamingEnabled:b", nil, { defaults = { StreamingEnabled = true }, virtual = {
  CurrentCamera = { get = function()
    local player = Shim.currentClient
    if not player then return nil end
    local cam = rawget(player, "_camera")
    if not cam then
      cam = rawNew("Camera")
      rawget(cam, "_props").CFrame = CFr.new(0, 10, 0)
      rawset(player, "_camera", cam)
    end
    return cam
  end },
} })
class("Lighting", "Instance", "ClockTime:n Brightness:n TimeOfDay:s Ambient:C3 OutdoorAmbient:C3 GlobalShadows:b FogEnd:n FogStart:n FogColor:C3 ExposureCompensation:n",
  nil, { defaults = { ClockTime = 14, Brightness = 2, Ambient = Color3.fromRGB(70, 70, 70), OutdoorAmbient = Color3.fromRGB(70, 70, 70) } })
class("CollectionService", "Instance")
class("HttpService", "Instance", "HttpEnabled:b")
class("ServerScriptService", "Instance")
class("ReplicatedStorage", "Instance")
class("TweenService", "Instance")
class("Players", "Instance", "CharacterAutoLoads:b RespawnTime:n MaxPlayers:n", "PlayerAdded PlayerRemoving",
  { virtual = { LocalPlayer = { get = function() return Shim.currentClient end } } })
class("Player", "Instance", "UserId:n DisplayName:s Character:I", "CharacterAdded CharacterRemoving")
class("PlayerGui", "Instance")
class("Camera", "Instance", "CFrame:CF FieldOfView:n Focus:CF CameraType:E:CameraType CameraSubject:I", nil,
  { creatable = true, defaults = { CFrame = CFr.new(0, 10, 0), FieldOfView = 70, CameraType = Enum.CameraType.Custom } })

class("LayerCollector", "Instance", "ResetOnSpawn:b ZIndexBehavior:E:ZIndexBehavior Enabled:b",
  nil, { defaults = { ResetOnSpawn = true, ZIndexBehavior = Enum.ZIndexBehavior.Sibling, Enabled = true } })
class("ScreenGui", "LayerCollector", "DisplayOrder:n IgnoreGuiInset:b", nil, { creatable = true, defaults = { DisplayOrder = 0, IgnoreGuiInset = false } })
class("SurfaceGui", "LayerCollector",
  "Face:E:NormalId SizingMode:E:SurfaceGuiSizingMode CanvasSize:V2 LightInfluence:n AlwaysOnTop:b Adornee:I PixelsPerStud:n Brightness:n ZOffset:n MaxDistance:n",
  nil, { creatable = true, defaults = { Face = Enum.NormalId.Front, SizingMode = Enum.SurfaceGuiSizingMode.FixedSize, CanvasSize = Vector2.new(800, 600),
    LightInfluence = 1, AlwaysOnTop = false, PixelsPerStud = 50, Brightness = 1, ZOffset = 0, MaxDistance = 1000 } })
class("GuiObject", "Instance",
  "Size:U2 Position:U2 AnchorPoint:V2 BackgroundColor3:C3 BackgroundTransparency:n BorderSizePixel:n Visible:b ZIndex:n LayoutOrder:n ClipsDescendants:b Rotation:n Active:b",
  nil, { defaults = { Size = UDim2.new(0, 100, 0, 100), Position = UDim2.new(0, 0, 0, 0), AnchorPoint = Vector2.new(0, 0), BackgroundColor3 = WHITE,
    BackgroundTransparency = 0, BorderSizePixel = 1, Visible = true, ZIndex = 1, LayoutOrder = 0, ClipsDescendants = false, Rotation = 0, Active = false } })
class("Frame", "GuiObject", nil, nil, { creatable = true })
class("TextLabel", "GuiObject", TEXT_PROPS, nil, { creatable = true, defaults = TEXT_DEFAULTS })
class("TextButton", "GuiObject", TEXT_PROPS .. " AutoButtonColor:b", "Activated MouseButton1Click",
  { creatable = true, defaults = with(TEXT_DEFAULTS, { Text = "Button", AutoButtonColor = true }) })
class("UICorner", "Instance", "CornerRadius:U1", nil, { creatable = true, defaults = { CornerRadius = UDim.new(0, 8) } })
class("UISizeConstraint", "Instance", "MinSize:V2 MaxSize:V2", nil,
  { creatable = true, defaults = { MinSize = Vector2.new(0, 0), MaxSize = Vector2.new(math.huge, math.huge) } })
class("UIStroke", "Instance", "Color:C3 Thickness:n Transparency:n ApplyStrokeMode:E:ApplyStrokeMode Enabled:b", nil,
  { creatable = true, defaults = { Color = Color3.fromRGB(0, 0, 0), Thickness = 1, Transparency = 0, ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual, Enabled = true } })

class("Decal", "Instance", "Face:E:NormalId Texture:s Transparency:n Color3:C3 ZIndex:n", nil,
  { creatable = true, defaults = { Face = Enum.NormalId.Front, Texture = "", Transparency = 0, Color3 = WHITE, ZIndex = 1 } })
class("ClickDetector", "Instance", "MaxActivationDistance:n CursorIcon:s", "MouseClick RightMouseClick MouseHoverEnter MouseHoverLeave",
  { creatable = true, defaults = { MaxActivationDistance = 32, CursorIcon = "" } })
class("Highlight", "Instance", "Adornee:I DepthMode:E:HighlightDepthMode Enabled:b FillColor:C3 FillTransparency:n OutlineColor:C3 OutlineTransparency:n", nil,
  { creatable = true, defaults = { DepthMode = Enum.HighlightDepthMode.AlwaysOnTop, Enabled = true, FillColor = Color3.fromRGB(255, 0, 0),
    FillTransparency = 0.5, OutlineColor = WHITE, OutlineTransparency = 0 } })
class("Humanoid", "Instance",
  "DisplayDistanceType:E:HumanoidDisplayDistanceType HealthDisplayType:E:HumanoidHealthDisplayType HipHeight:n DisplayName:s Health:n MaxHealth:n RigType:E:HumanoidRigType WalkSpeed:n JumpPower:n JumpHeight:n AutoRotate:b PlatformStand:b Sit:b NameDisplayDistance:n HealthDisplayDistance:n BreakJointsOnDeath:b RequiresNeck:b EvaluateStateMachine:b",
  nil, { creatable = true, defaults = { EvaluateStateMachine = true, DisplayDistanceType = Enum.HumanoidDisplayDistanceType.Viewer, HealthDisplayType = Enum.HumanoidHealthDisplayType.DisplayWhenDamaged,
    HipHeight = 0, DisplayName = "", Health = 100, MaxHealth = 100, RigType = Enum.HumanoidRigType.R15, WalkSpeed = 16, JumpPower = 50, JumpHeight = 7.2,
    AutoRotate = true, PlatformStand = false, Sit = false, NameDisplayDistance = 100, HealthDisplayDistance = 100, BreakJointsOnDeath = true, RequiresNeck = true } })
class("HumanoidDescription", "Instance",
  "HeadColor:C3 LeftArmColor:C3 RightArmColor:C3 LeftLegColor:C3 RightLegColor:C3 TorsoColor:C3 Face:n Head:n Torso:n LeftArm:n RightArm:n LeftLeg:n RightLeg:n Shirt:n Pants:n GraphicTShirt:n HatAccessory:s HairAccessory:s FaceAccessory:s NeckAccessory:s ShouldersAccessory:s FrontAccessory:s BackAccessory:s WaistAccessory:s BodyTypeScale:n HeightScale:n WidthScale:n DepthScale:n HeadScale:n ProportionScale:n IdleAnimation:n WalkAnimation:n",
  nil, { creatable = true, defaults = { HeadColor = GREY, LeftArmColor = GREY, RightArmColor = GREY, LeftLegColor = GREY, RightLegColor = GREY, TorsoColor = GREY,
    Face = 0, Head = 0, Torso = 0, LeftArm = 0, RightArm = 0, LeftLeg = 0, RightLeg = 0, Shirt = 0, Pants = 0, GraphicTShirt = 0,
    HatAccessory = "", HairAccessory = "", FaceAccessory = "", NeckAccessory = "", ShouldersAccessory = "", FrontAccessory = "", BackAccessory = "", WaistAccessory = "",
    BodyTypeScale = 0, HeightScale = 1, WidthScale = 1, DepthScale = 1, HeadScale = 1, ProportionScale = 1, IdleAnimation = 0, WalkAnimation = 0 } })
class("Animator", "Instance", nil, nil, { creatable = true })
class("Animation", "Instance", "AnimationId:s", nil, { creatable = true, defaults = { AnimationId = "" } })
class("BaseRemoteEvent", "Instance")
class("RemoteEvent", "BaseRemoteEvent", nil, "OnServerEvent OnClientEvent", { creatable = true })
class("Sound", "Instance", "SoundId:s Volume:n Looped:b Playing:b IsLoaded:b TimeLength:n TimePosition:n PlaybackSpeed:n", "Loaded Ended",
  { creatable = true, defaults = { SoundId = "", Volume = 0.5, Looped = false, Playing = false, IsLoaded = false, TimeLength = 0, TimePosition = 0, PlaybackSpeed = 1 } })
class("SoundService", "Instance")
class("ContentProvider", "Instance")
class("UserInputService", "Instance", "TouchEnabled:b KeyboardEnabled:b MouseEnabled:b GamepadEnabled:b", nil,
  { defaults = { TouchEnabled = false, KeyboardEnabled = true, MouseEnabled = true, GamepadEnabled = false } })

local SERVICES = { Workspace = true, Lighting = true, CollectionService = true, HttpService = true, ServerScriptService = true,
  Players = true, ReplicatedStorage = true, TweenService = true, SoundService = true, ContentProvider = true, UserInputService = true }

----------------------------------------------------------------------
-- Instances
----------------------------------------------------------------------
local InstMT = {}
TYPEOF[InstMT] = "Instance"
local tags = {}           -- tags[tag][instance] = true (weak)
local tagSignals = {}
Shim.tagTotal = 0

rawNew = function(className)
  local c = CLASS[className]
  if not c then error("Unable to create an Instance of type \"" .. tostring(className) .. "\"", 3) end
  local props = { Name = className, Archivable = true }
  for k, v in pairs(c.defaults) do props[k] = v end
  return setmetatable({ _class = className, _props = props, _children = {}, _attrs = {} }, InstMT)
end
_G.Instance = { new = function(className)
  local c = CLASS[className]
  if not c or not c.creatable then error("Unable to create an Instance of type \"" .. tostring(className) .. "\"", 2) end
  return rawNew(className)
end }

local function inGame(inst)
  local n = inst
  while rawget(n, "_parent") do n = rawget(n, "_parent") end
  return n == game
end

local function copyList(list)
  local out = {}
  for i = 1, #list do out[i] = list[i] end
  return out
end

tagSignal = function(tag, which)
  local key = tag .. "\0" .. which
  local s = tagSignals[key]
  if not s then s = newSignal(key); tagSignals[key] = s end
  return s
end

local function tagFlip(root, nowIn)
  local function visit(n)
    local ts = rawget(n, "_tags")
    if ts then
      for tag in pairs(ts) do fire(tagSignal(tag, nowIn and "added" or "removed"), n) end
    end
    for _, ch in ipairs(copyList(n._children)) do visit(ch) end
  end
  visit(root)
end

local function clientOf(inst)
  local n = inst
  while n do
    if n._class == "PlayerGui" then
      local p = rawget(n, "_parent")
      if p and p._class == "Player" then return p end
      return nil
    end
    n = rawget(n, "_parent")
  end
  return nil
end

local envFor
local function startLocalScripts(root, player)
  local function visit(n)
    if n._class == "LocalScript" and not rawget(n, "_started") and not n._props.Disabled then
      rawset(n, "_started", true)
      Shim.runClientScript(n, player)
    end
    for _, ch in ipairs(copyList(n._children)) do visit(ch) end
  end
  visit(root)
end

setParent = function(self, parent)
  if parent ~= nil then
    if rawget(self, "_destroyed") then
      error("The Parent property of " .. tostring(self) .. " is locked, current parent: NULL, new parent " .. tostring(parent), 3)
    end
    if parent == self then error("Attempt to set " .. tostring(self) .. " as its own parent", 3) end
    local n = parent
    while n do
      if n == self then error("Attempt to set parent of " .. tostring(self) .. " would result in a circular reference", 3) end
      n = rawget(n, "_parent")
    end
  end
  local old = rawget(self, "_parent")
  if old == parent then return end
  local wasIn = old ~= nil and inGame(old)
  if old then
    local list = old._children
    for i = 1, #list do if list[i] == self then table.remove(list, i); break end end
  end
  rawset(self, "_parent", parent)
  if parent then parent._children[#parent._children + 1] = self end
  local nowIn = parent ~= nil and inGame(parent)
  if wasIn ~= nowIn and Shim.tagTotal > 0 then tagFlip(self, nowIn) end
  if parent then
    local player = clientOf(parent)
    if player then startLocalScripts(self, player) end
  end
end

getSignal = function(self, name)
  local sigs = rawget(self, "_signals")
  if not sigs then sigs = {}; rawset(self, "_signals", sigs) end
  local s = sigs[name]
  if not s then s = newSignal(name); sigs[name] = s end
  return s
end
function Shim.fireSignal(inst, name, ...) fire(getSignal(inst, name), ...) end
function Shim.signalOf(inst, name) return getSignal(inst, name) end

InstMT.__index = function(self, k)
  local c = CLASS[rawget(self, "_class")]
  local m = getMethod(c, k)
  if m then return m end
  if k == "Parent" then return rawget(self, "_parent") end
  if k == "ClassName" then return c.name end
  local v = c.virtual[k]
  if v then return v.get(self) end
  if c.props[k] then return rawget(self, "_props")[k] end
  if c.signals[k] then return getSignal(self, k) end
  local kids = rawget(self, "_children")
  for i = 1, #kids do
    local ch = kids[i]
    if ch._props.Name == k then return ch end
  end
  error(tostring(k) .. " is not a valid member of " .. c.name .. " \"" .. tostring(rawget(self, "_props").Name) .. "\"", 2)
end
InstMT.__newindex = function(self, k, v)
  local c = CLASS[rawget(self, "_class")]
  if k == "Parent" then
    if v ~= nil and typeof(v) ~= "Instance" then error("Unable to assign property Parent. Object expected, got " .. typeof(v), 2) end
    setParent(self, v)
    return
  end
  if k == "ClassName" then error("Unable to assign property ClassName. Property is read only", 2) end
  local virt = c.virtual[k]
  if virt then
    if not virt.set then error("Unable to assign property " .. tostring(k) .. ". Property is read only", 2) end
    virt.set(self, v)
    return
  end
  local spec = c.props[k]
  if not spec then error(tostring(k) .. " is not a valid member of " .. c.name, 2) end
  if not checkType(spec, v) then
    error("Unable to assign property " .. k .. ". " .. expected(spec) .. " expected, got " .. typeof(v), 2)
  end
  rawget(self, "_props")[k] = v
end
InstMT.__tostring = function(self) return rawget(self, "_props").Name end

-- ---- Instance methods ----
function BaseMethods.Destroy(self)
  if rawget(self, "_destroyed") then return end
  rawset(self, "_destroyed", true)
  setParent(self, nil)
  local sigs = rawget(self, "_signals")
  if sigs then for _, s in pairs(sigs) do s:_disconnectAll() end end
  for _, ch in ipairs(copyList(self._children)) do BaseMethods.Destroy(ch) end
end
function BaseMethods.ClearAllChildren(self)
  for _, ch in ipairs(copyList(self._children)) do BaseMethods.Destroy(ch) end
end
function BaseMethods.FindFirstChild(self, name, recursive)
  if type(name) ~= "string" then error("invalid argument #1 to 'FindFirstChild' (string expected, got " .. typeof(name) .. ")", 2) end
  for _, ch in ipairs(self._children) do if ch._props.Name == name then return ch end end
  if recursive then
    for _, ch in ipairs(self._children) do
      local found = BaseMethods.FindFirstChild(ch, name, true)
      if found then return found end
    end
  end
  return nil
end
function BaseMethods.FindFirstChildOfClass(self, className)
  for _, ch in ipairs(self._children) do if ch._class == className then return ch end end
  return nil
end
function BaseMethods.FindFirstChildWhichIsA(self, className)
  for _, ch in ipairs(self._children) do if CLASS[ch._class].isa[className] then return ch end end
  return nil
end
function BaseMethods.GetChildren(self) return copyList(self._children) end
function BaseMethods.GetDescendants(self)
  local out = {}
  local function walk(n) for _, ch in ipairs(n._children) do out[#out + 1] = ch; walk(ch) end end
  walk(self)
  return out
end
function BaseMethods.IsA(self, className)
  if type(className) ~= "string" then error("invalid argument #1 to 'IsA' (string expected, got " .. typeof(className) .. ")", 2) end
  return CLASS[self._class].isa[className] == true
end
function BaseMethods.IsDescendantOf(self, ancestor)
  local n = rawget(self, "_parent")
  while n do
    if n == ancestor then return true end
    n = rawget(n, "_parent")
  end
  return false
end
function BaseMethods.IsAncestorOf(self, descendant) return BaseMethods.IsDescendantOf(descendant, self) end
function BaseMethods.FindFirstAncestor(self, name)
  local n = rawget(self, "_parent")
  while n do
    if n._props.Name == name then return n end
    n = rawget(n, "_parent")
  end
  return nil
end
function BaseMethods.GetFullName(self)
  local parts, n = {}, self
  while n and n ~= game do parts[#parts + 1] = n._props.Name; n = rawget(n, "_parent") end
  local out = {}
  for i = #parts, 1, -1 do out[#out + 1] = parts[i] end
  return table.concat(out, ".")
end

local ATTR_OK = { string = true, boolean = true, number = true }
local ATTR_TYPES = { Vector3 = true, Vector2 = true, CFrame = true, Color3 = true, UDim = true, UDim2 = true }
function BaseMethods.SetAttribute(self, name, value)
  if type(name) ~= "string" then error("invalid argument #1 to 'SetAttribute' (string expected, got " .. typeof(name) .. ")", 2) end
  if #name > 100 or not name:match("^[%w_]+$") or name:sub(1, 3) == "RBX" then
    error("Attribute name '" .. name .. "' is invalid (letters, digits and _ only, at most 100 characters, not starting with RBX)", 2)
  end
  if value ~= nil and not ATTR_OK[type(value)] and not ATTR_TYPES[typeof(value)] then
    error("Unable to set attribute '" .. name .. "': a " .. typeof(value) .. " is not a supported attribute value", 2)
  end
  local old = self._attrs[name]
  self._attrs[name] = value
  if old ~= value then
    local sigs = rawget(self, "_signals")
    if sigs and sigs["Attr:" .. name] then fire(sigs["Attr:" .. name]) end
  end
end
function BaseMethods.GetAttribute(self, name)
  if type(name) ~= "string" then error("invalid argument #1 to 'GetAttribute' (string expected, got " .. typeof(name) .. ")", 2) end
  return self._attrs[name]
end
function BaseMethods.GetAttributes(self)
  local out = {}
  for k, v in pairs(self._attrs) do out[k] = v end
  return out
end
function BaseMethods.GetAttributeChangedSignal(self, name)
  if type(name) ~= "string" then error("invalid argument #1 to 'GetAttributeChangedSignal' (string expected)", 2) end
  return getSignal(self, "Attr:" .. name)
end

-- tags
local function addTag(inst, tag)
  if typeof(inst) ~= "Instance" then error("invalid argument #1 (Instance expected, got " .. typeof(inst) .. ")", 3) end
  if type(tag) ~= "string" then error("invalid argument #2 (string expected, got " .. typeof(tag) .. ")", 3) end
  local ts = rawget(inst, "_tags")
  if not ts then ts = {}; rawset(inst, "_tags", ts) end
  if ts[tag] then return end
  ts[tag] = true
  tags[tag] = tags[tag] or setmetatable({}, { __mode = "k" })
  tags[tag][inst] = true
  Shim.tagTotal = Shim.tagTotal + 1
  if inGame(inst) then fire(tagSignal(tag, "added"), inst) end
end
local function removeTag(inst, tag)
  local ts = rawget(inst, "_tags")
  if not ts or not ts[tag] then return end
  ts[tag] = nil
  if tags[tag] then tags[tag][inst] = nil end
  Shim.tagTotal = Shim.tagTotal - 1
  if inGame(inst) then fire(tagSignal(tag, "removed"), inst) end
end
local function hasTag(inst, tag)
  local ts = rawget(inst, "_tags")
  return ts ~= nil and ts[tag] == true
end
function BaseMethods.AddTag(self, tag) addTag(self, tag) end
function BaseMethods.RemoveTag(self, tag) removeTag(self, tag) end
function BaseMethods.HasTag(self, tag) return hasTag(self, tag) end
function BaseMethods.GetTags(self)
  local out = {}
  for tag in pairs(rawget(self, "_tags") or {}) do out[#out + 1] = tag end
  table.sort(out)
  return out
end

-- Clone (properties, attributes, tags, children; references inside the copy are re-pointed)
local function cloneInstance(src, map)
  if src._props.Archivable == false then return nil end
  local c = rawNew(src._class)
  for k, v in pairs(src._props) do c._props[k] = v end
  for k, v in pairs(src._attrs) do c._attrs[k] = v end
  for tag in pairs(rawget(src, "_tags") or {}) do addTag(c, tag) end
  rawset(c, "_path", rawget(src, "_path"))
  rawset(c, "_avatarOf", rawget(src, "_avatarOf"))
  map[src] = c
  for _, ch in ipairs(src._children) do
    local cc = cloneInstance(ch, map)
    if cc then setParent(cc, c) end
  end
  return c
end
function BaseMethods.Clone(self)
  local map = {}
  local c = cloneInstance(self, map)
  if not c then return nil end
  for old, new in pairs(map) do
    for k, v in pairs(old._props) do
      if typeof(v) == "Instance" and map[v] then new._props[k] = map[v] end
    end
  end
  return c
end

function BaseMethods.WaitForChild(self, name, timeout)
  if type(name) ~= "string" then error("invalid argument #1 to 'WaitForChild' (string expected)", 2) end
  local waited = 0
  while true do
    local found = BaseMethods.FindFirstChild(self, name)
    if found then return found end
    if timeout and waited >= timeout then return nil end
    if not coroutine.isyieldable() then error("WaitForChild('" .. name .. "') would have to wait, but the test called it from the main thread", 2) end
    task.wait(0.1)
    waited = waited + 0.1
  end
end

-- ---- PVInstance: PivotTo / GetPivot ----
local function partsOf(inst)
  local out = {}
  if CLASS[inst._class].isa.BasePart then out[#out + 1] = inst end
  local function walk(n)
    for _, ch in ipairs(n._children) do
      if CLASS[ch._class].isa.BasePart then out[#out + 1] = ch end
      walk(ch)
    end
  end
  walk(inst)
  return out
end
ClassMethods.PVInstance = {
  GetPivot = function(self)
    if CLASS[self._class].isa.BasePart then return self._props.CFrame end
    local pp = self._props.PrimaryPart
    if pp then return pp._props.CFrame end
    if self._props.WorldPivot then return self._props.WorldPivot end
    local parts = partsOf(self)
    if #parts == 0 then return CFr.new() end
    local lo, hi = { 1e18, 1e18, 1e18 }, { -1e18, -1e18, -1e18 }
    for _, p in ipairs(parts) do
      local c = p._props.CFrame
      local v = { c.x, c.y, c.z }
      for i = 1, 3 do lo[i] = math.min(lo[i], v[i]); hi[i] = math.max(hi[i], v[i]) end
    end
    return CFr.new((lo[1] + hi[1]) / 2, (lo[2] + hi[2]) / 2, (lo[3] + hi[3]) / 2)
  end,
  PivotTo = function(self, target)
    if typeof(target) ~= "CFrame" then error("invalid argument #1 to 'PivotTo' (CFrame expected, got " .. typeof(target) .. ")", 2) end
    local pivot = ClassMethods.PVInstance.GetPivot(self)
    local delta = target * pivot:Inverse()
    for _, p in ipairs(partsOf(self)) do p._props.CFrame = delta * p._props.CFrame end
    if self._class == "Model" and self._props.WorldPivot then self._props.WorldPivot = delta * self._props.WorldPivot end
  end,
}

-- ---- DataModel ----
ClassMethods.DataModel = {
  GetService = function(self, name)
    if type(name) ~= "string" then error("invalid argument #1 to 'GetService' (string expected)", 2) end
    local svc = BaseMethods.FindFirstChild(self, name)
    if svc and SERVICES[name] then return svc end
    if not SERVICES[name] then error("'" .. name .. "' is not a valid Service name", 2) end
    svc = rawNew(name)
    setParent(svc, self)
    return svc
  end,
}

-- ---- Workspace ----
ClassMethods.Workspace = {
  GetServerTimeNow = function() return 1700000000 + now end,
}

-- ---- Sound / ContentProvider ----
ClassMethods.Sound = {
  Play = function(self) self._props.Playing = true end,
  Resume = function(self) self._props.Playing = true end,
  Pause = function(self) self._props.Playing = false end,
  Stop = function(self) self._props.Playing = false; self._props.TimePosition = 0 end,
}
Shim.assetStatus = {} -- [sound id text] = Enum.AssetFetchStatus.Failure (anything not listed loads fine)
Shim.soundLag = {} -- [sound id text] = seconds after PreloadAsync returns until Sound.IsLoaded turns true (a slow but good sound)
ClassMethods.ContentProvider = {
  PreloadAsync = function(self, list, callback)
    if type(list) ~= "table" then error("invalid argument #1 to 'PreloadAsync' (table expected, got " .. typeof(list) .. ")", 2) end
    if callback ~= nil and type(callback) ~= "function" then error("invalid argument #2 to 'PreloadAsync' (function expected)", 2) end
    if coroutine.isyieldable() then coroutine.yield(0.2) end -- it takes a moment, like the real thing
    for _, item in ipairs(list) do
      local id = (typeof(item) == "Instance" and item._props.SoundId) or tostring(item)
      local status = Shim.assetStatus[id] or Enum.AssetFetchStatus.Success
      if typeof(item) == "Instance" and item._class == "Sound" then
        local lag = Shim.soundLag[id]
        local good = (status == Enum.AssetFetchStatus.Success)
        item._props.IsLoaded = good and not lag
        item._props.TimeLength = item._props.IsLoaded and 120 or 0
        if good and lag then
          task.delay(lag, function()
            item._props.IsLoaded = true
            item._props.TimeLength = 120
          end)
        end
      end
      if callback then callback(id, status) end
    end
  end,
}

-- ---- CollectionService ----
ClassMethods.CollectionService = {
  AddTag = function(self, inst, tag) addTag(inst, tag) end,
  RemoveTag = function(self, inst, tag) removeTag(inst, tag) end,
  HasTag = function(self, inst, tag) return hasTag(inst, tag) end,
  GetTagged = function(self, tag)
    if type(tag) ~= "string" then error("invalid argument #1 to 'GetTagged' (string expected)", 2) end
    local out = {}
    for inst in pairs(tags[tag] or {}) do if inGame(inst) then out[#out + 1] = inst end end
    return out
  end,
  GetTags = function(self, inst) return BaseMethods.GetTags(inst) end,
  GetInstanceAddedSignal = function(self, tag)
    if type(tag) ~= "string" then error("invalid argument #1 to 'GetInstanceAddedSignal' (string expected)", 2) end
    return tagSignal(tag, "added")
  end,
  GetInstanceRemovedSignal = function(self, tag)
    if type(tag) ~= "string" then error("invalid argument #1 to 'GetInstanceRemovedSignal' (string expected)", 2) end
    return tagSignal(tag, "removed")
  end,
}

-- ---- HttpService ----
local jsonDecode
ClassMethods.HttpService = {
  RequestAsync = function(self, req)
    if type(req) ~= "table" or type(req.Url) ~= "string" then error("Url required", 2) end
    if not req.Url:match("^https://") then error("Only HTTPS is supported", 2) end
    Shim.httpLog[#Shim.httpLog + 1] = req
    return Shim.httpBackend(req)
  end,
  UrlEncode = function(self, text)
    return (tostring(text):gsub("[^%w%-_%.~]", function(c) return string.format("%%%02X", c:byte()) end))
  end,
  JSONDecode = function(self, s) return jsonDecode(s) end,
}

-- JSON
jsonDecode = function(s)
  local pos = 1
  local function ws() pos = s:find("%S", pos) or (#s + 1) end
  local value
  local function str()
    local out, i = {}, pos + 1
    while true do
      local c = s:sub(i, i)
      if c == "" then error("Can't parse JSON: unterminated string") end
      if c == '"' then pos = i + 1; return table.concat(out) end
      if c == "\\" then
        local n = s:sub(i + 1, i + 1)
        local map = { n = "\n", t = "\t", r = "\r", b = "\b", f = "\f", ["/"] = "/", ["\\"] = "\\", ['"'] = '"' }
        if n == "u" then out[#out + 1] = utf8.char(tonumber(s:sub(i + 2, i + 5), 16)); i = i + 6
        else out[#out + 1] = map[n] or n; i = i + 2 end
      else out[#out + 1] = c; i = i + 1 end
    end
  end
  function value()
    ws()
    local c = s:sub(pos, pos)
    if c == "{" then
      local obj = {}; pos = pos + 1; ws()
      if s:sub(pos, pos) == "}" then pos = pos + 1; return obj end
      while true do
        ws(); local k = str(); ws()
        if s:sub(pos, pos) ~= ":" then error("Can't parse JSON: expected :") end
        pos = pos + 1
        obj[k] = value(); ws()
        local d = s:sub(pos, pos); pos = pos + 1
        if d == "}" then return obj elseif d ~= "," then error("Can't parse JSON: expected , or }") end
      end
    elseif c == "[" then
      local arr, n = {}, 0; pos = pos + 1; ws()
      if s:sub(pos, pos) == "]" then pos = pos + 1; return arr end
      while true do
        local v = value(); n = n + 1; arr[n] = v; ws()
        local d = s:sub(pos, pos); pos = pos + 1
        if d == "]" then return arr elseif d ~= "," then error("Can't parse JSON: expected , or ]") end
      end
    elseif c == '"' then return str()
    elseif s:sub(pos, pos + 3) == "true" then pos = pos + 4; return true
    elseif s:sub(pos, pos + 4) == "false" then pos = pos + 5; return false
    elseif s:sub(pos, pos + 3) == "null" then pos = pos + 4; return nil
    else
      local num = s:match("^-?%d+%.?%d*[eE]?[+-]?%d*", pos)
      if not num or num == "" then error("Can't parse JSON at " .. pos) end
      pos = pos + #num
      return tonumber(num)
    end
  end
  local v = value(); ws()
  if pos <= #s then error("Can't parse JSON: trailing characters") end
  return v
end
Shim.jsonDecode = jsonDecode

function Shim.jsonEncodeValue(v)
  local t = type(v)
  if v == nil then return "null" end
  if t == "number" then return (math.type(v) == "integer") and tostring(v) or string.format("%.14g", v) end
  if t == "boolean" then return tostring(v) end
  if t == "string" then return '"' .. v:gsub('[%c"\\]', function(c) return string.format("\\u%04x", c:byte()) end) .. '"' end
  error("cannot encode " .. t)
end

----------------------------------------------------------------------
-- Pretend Roblox web services: avatars (configurable by the tests)
----------------------------------------------------------------------
local function newRoblox()
  return {
    users = { roblox = 1, builderman = 156 }, -- lowercase name -> user id
    outfits = {},                              -- [userId] = { HeadColor = ..., Face = ... } (optional overrides)
    latency = { userId = 0.2, description = 0.3, model = 0.1, stream = 0.1 },
    fail = {},                                 -- fail.userId / description / model / stream = function(arg) -> nil | "error text" | { ret = value }
    log = { userId = {}, description = {}, model = {}, stream = {} },
    active = 0, maxActive = 0,
  }
end
Shim.roblox = newRoblox()

local function apiCall(kind, argument, fn)
  local r = Shim.roblox
  r.active = r.active + 1
  if r.active > r.maxActive then r.maxActive = r.active end
  r.log[kind][#r.log[kind] + 1] = argument
  local ok, a = pcall(function()
    local lat = r.latency[kind] or 0
    if lat > 0 then task.wait(lat) end
    local hook = r.fail[kind]
    if hook then
      local outcome = hook(argument)
      if type(outcome) == "string" then error(outcome, 0) end
      if type(outcome) == "table" then return outcome.ret end
    end
    return fn()
  end)
  r.active = r.active - 1
  if not ok then error(a, 0) end
  return a
end

-- Colors of a real avatar: easy to recognise in tests.
function Shim.avatarColor(userId) return Color3.fromRGB((userId * 37) % 256, (userId * 91) % 256, (userId * 53) % 256) end

function Shim.makeR15(c)
  c = c or {}
  local model = rawNew("Model")
  model._props.Name = "Rig"
  local function part(name, sx, sy, sz, x, y, z, color)
    local p = rawNew("Part")
    p._props.Name = name
    p._props.Size = V3.new(sx, sy, sz)
    p._props.CFrame = CFr.new(x, y, z)
    p._props.Color = color or GREY
    setParent(p, model)
    return p
  end
  local hrp = part("HumanoidRootPart", 2, 2, 1, 0, 3, 0)
  part("LowerTorso", 2, 0.4, 1, 0, 2.5, 0, c.torso)
  part("UpperTorso", 2, 1.6, 1, 0, 3.5, 0, c.torso)
  local head = part("Head", 2, 1, 1, 0, 4.8, 0, c.head)
  part("LeftUpperArm", 1, 1.2, 1, -1.5, 3.9, 0, c.larm)
  part("LeftLowerArm", 1, 1.1, 1, -1.5, 3.0, 0, c.larm)
  part("LeftHand", 1, 0.3, 1, -1.5, 2.3, 0, c.larm)
  part("RightUpperArm", 1, 1.2, 1, 1.5, 3.9, 0, c.rarm)
  part("RightLowerArm", 1, 1.1, 1, 1.5, 3.0, 0, c.rarm)
  part("RightHand", 1, 0.3, 1, 1.5, 2.3, 0, c.rarm)
  part("LeftUpperLeg", 1, 1.2, 1, -0.5, 1.9, 0, c.lleg)
  part("LeftLowerLeg", 1, 1.2, 1, -0.5, 0.8, 0, c.lleg)
  part("LeftFoot", 1, 0.3, 1, -0.5, 0.15, 0, c.lleg)
  part("RightUpperLeg", 1, 1.2, 1, 0.5, 1.9, 0, c.rleg)
  part("RightLowerLeg", 1, 1.2, 1, 0.5, 0.8, 0, c.rleg)
  part("RightFoot", 1, 0.3, 1, 0.5, 0.15, 0, c.rleg)
  local humanoid = rawNew("Humanoid")
  humanoid._props.HipHeight = 2
  setParent(humanoid, model)
  local animator = rawNew("Animator")
  setParent(animator, humanoid)
  if c.face and c.face ~= 0 then
    local decal = rawNew("Decal")
    decal._props.Name = "face"
    decal._props.Texture = "rbxassetid://" .. tostring(c.face)
    setParent(decal, head)
  end
  model._props.PrimaryPart = hrp
  return model
end

ClassMethods.Players = {
  GetPlayers = function(self)
    local out = {}
    for _, ch in ipairs(self._children) do if ch._class == "Player" then out[#out + 1] = ch end end
    return out
  end,
  GetPlayerByUserId = function(self, id)
    for _, ch in ipairs(self._children) do if ch._class == "Player" and ch._props.UserId == id then return ch end end
    return nil
  end,
  GetUserIdFromNameAsync = function(self, name)
    if type(name) ~= "string" then error("invalid argument #1 to 'GetUserIdFromNameAsync' (string expected, got " .. typeof(name) .. ")", 2) end
    return apiCall("userId", name, function()
      local id = Shim.roblox.users[name:lower()]
      if not id then error("Unable to get user ID of '" .. name .. "'", 0) end
      return id
    end)
  end,
  GetHumanoidDescriptionFromUserIdAsync = function(self, userId)
    if type(userId) ~= "number" then error("invalid argument #1 to 'GetHumanoidDescriptionFromUserIdAsync' (number expected, got " .. typeof(userId) .. ")", 2) end
    return apiCall("description", userId, function()
      local known = false
      for _, id in pairs(Shim.roblox.users) do if id == userId then known = true end end
      if not known and not Shim.roblox.outfits[userId] then error("HTTP 400 (BadRequest)", 0) end
      local d = rawNew("HumanoidDescription")
      local color = Shim.avatarColor(userId)
      local o = Shim.roblox.outfits[userId] or {}
      for _, prop in ipairs({ "HeadColor", "LeftArmColor", "RightArmColor", "LeftLegColor", "RightLegColor", "TorsoColor" }) do
        d._props[prop] = o[prop] or color
      end
      d._props.Face = o.Face or (1000 + userId)
      rawset(d, "_avatarUserId", userId)
      return d
    end)
  end,
  CreateHumanoidModelFromDescriptionAsync = function(self, description, rigType)
    if typeof(description) ~= "Instance" or description._class ~= "HumanoidDescription" then
      error("invalid argument #1 to 'CreateHumanoidModelFromDescriptionAsync' (HumanoidDescription expected, got " .. typeof(description) .. ")", 2)
    end
    if typeof(rigType) ~= "EnumItem" or rigType.EnumType ~= "HumanoidRigType" then
      error("invalid argument #2 to 'CreateHumanoidModelFromDescriptionAsync' (HumanoidRigType expected, got " .. typeof(rigType) .. ")", 2)
    end
    return apiCall("model", description, function()
      local p = description._props
      local model = Shim.makeR15({ head = p.HeadColor, torso = p.TorsoColor, larm = p.LeftArmColor, rarm = p.RightArmColor,
        lleg = p.LeftLegColor, rleg = p.RightLegColor, face = p.Face })
      rawset(model, "_avatarOf", rawget(description, "_avatarUserId"))
      return model
    end)
  end,
  GetPlayerFromCharacter = function(self, character)
    for _, ch in ipairs(self._children) do if ch._class == "Player" and ch._props.Character == character then return ch end end
    return nil
  end,
}

ClassMethods.Player = {
  RequestStreamAroundAsync = function(self, position, timeout)
    if typeof(position) ~= "Vector3" then error("invalid argument #1 to 'RequestStreamAroundAsync' (Vector3 expected, got " .. typeof(position) .. ")", 2) end
    if timeout ~= nil and type(timeout) ~= "number" then error("invalid argument #2 to 'RequestStreamAroundAsync' (number expected)", 2) end
    apiCall("stream", { player = self, position = position, timeout = timeout }, function() return nil end)
  end,
}

----------------------------------------------------------------------
-- Animations
----------------------------------------------------------------------
Shim.animation = { length = 2.5, failLoad = nil }
local TrackMT = {}
TYPEOF[TrackMT] = "Instance"
local TRACK_READ = { Looped = true, Priority = true, TimePosition = true, Length = true, IsPlaying = true, Speed = true, Animation = true }
local TRACK_WRITE = { Looped = "b", Priority = "E:AnimationPriority", TimePosition = "n", Speed = "n" }
local TRACK_METHODS = {
  Play = function(self, fade, weight, speed)
    if self._s.destroyed then error("This AnimationTrack has been destroyed", 2) end
    self._s.IsPlaying = true
    self._s.plays = self._s.plays + 1
    if speed then self._s.Speed = speed end
  end,
  Stop = function(self, fade)
    self._s.IsPlaying = false
    self._s.stops = self._s.stops + 1
  end,
  AdjustSpeed = function(self, speed) self._s.Speed = speed end,
  Destroy = function(self) self._s.destroyed = true; self._s.IsPlaying = false end,
}
TrackMT.__index = function(t, k)
  local m = TRACK_METHODS[k]
  if m then return m end
  if k == "_s" then return nil end
  if TRACK_READ[k] then return rawget(t, "_s")[k] end
  error(tostring(k) .. " is not a valid member of AnimationTrack", 2)
end
TrackMT.__newindex = function(t, k, v)
  local spec = TRACK_WRITE[k]
  if not spec then error(tostring(k) .. " is not a valid member of AnimationTrack", 2) end
  if not checkType(spec, v) then error("Unable to assign property " .. k .. ". " .. expected(spec) .. " expected, got " .. typeof(v), 2) end
  rawget(t, "_s")[k] = v
end
ClassMethods.Animator = {
  LoadAnimation = function(self, animation)
    if typeof(animation) ~= "Instance" or animation._class ~= "Animation" then
      error("invalid argument #1 to 'LoadAnimation' (Animation expected, got " .. typeof(animation) .. ")", 2)
    end
    if Shim.animation.failLoad then error(Shim.animation.failLoad, 0) end
    local s = { Looped = false, Priority = Enum.AnimationPriority.Core, TimePosition = 0, Length = Shim.animation.length, IsPlaying = false, Speed = 1,
      Animation = animation, plays = 0, stops = 0, animator = self }
    local track = setmetatable({ _s = s }, TrackMT)
    local list = rawget(self, "_tracks")
    if not list then list = {}; rawset(self, "_tracks", list) end
    list[#list + 1] = track
    return track
  end,
}
-- every animation track of a character that is playing right now
function Shim.playingTracks(model)
  local out = {}
  for _, d in ipairs(BaseMethods.GetDescendants(model)) do
    if d._class == "Animator" then
      for _, track in ipairs(rawget(d, "_tracks") or {}) do
        local s = rawget(track, "_s")
        if s.IsPlaying and not s.destroyed then out[#out + 1] = track end
      end
    end
  end
  return out
end
function Shim.allTracks(model)
  local out = {}
  for _, d in ipairs(BaseMethods.GetDescendants(model)) do
    if d._class == "Animator" then
      for _, track in ipairs(rawget(d, "_tracks") or {}) do out[#out + 1] = track end
    end
  end
  return out
end

----------------------------------------------------------------------
-- Tweens (the end value is applied when the tween's time is over; a newer tween on the same property wins)
----------------------------------------------------------------------
local TweenMT = {}
TYPEOF[TweenMT] = "Instance"
local activeTweens = setmetatable({}, { __mode = "k" })
local TWEENABLE = { number = true, Color3 = true, UDim2 = true, Vector2 = true, Vector3 = true, CFrame = true, UDim = true, boolean = true }
local TWEEN_METHODS = {}
function TWEEN_METHODS.Play(self)
  local s = rawget(self, "_s")
  if s.playing then return end
  s.playing = true
  s.token = s.token + 1
  local token = s.token
  activeTweens[s.inst] = activeTweens[s.inst] or {}
  for prop in pairs(s.goals) do activeTweens[s.inst][prop] = self end
  local info = s.info
  local cycles = (info.RepeatCount < 0) and math.huge or (info.RepeatCount + 1)
  local duration = info.DelayTime + info.Time * cycles * (info.Reverses and 2 or 1)
  task.spawn(function()
    if duration == math.huge then return end
    task.wait(duration)
    if s.token ~= token or not s.playing then return end
    s.playing = false
    if not info.Reverses then
      for prop, value in pairs(s.goals) do
        local owners = activeTweens[s.inst]
        if owners and owners[prop] == self then
          local ok, err = pcall(function() s.inst[prop] = value end)
          if not ok then Shim.errors[#Shim.errors + 1] = "tween could not set " .. prop .. ": " .. tostring(err) end
          owners[prop] = nil
        end
      end
    end
    fire(s.completed, "Completed")
  end)
end
function TWEEN_METHODS.Cancel(self)
  local s = rawget(self, "_s")
  s.playing = false
  s.token = s.token + 1
  local owners = activeTweens[s.inst]
  if owners then for prop in pairs(s.goals) do if owners[prop] == self then owners[prop] = nil end end end
end
TWEEN_METHODS.Pause = TWEEN_METHODS.Cancel
TWEEN_METHODS.Destroy = TWEEN_METHODS.Cancel
TweenMT.__index = function(t, k)
  local m = TWEEN_METHODS[k]
  if m then return m end
  if k == "Completed" then return rawget(t, "_s").completed end
  if k == "PlaybackState" then return rawget(t, "_s").playing and "Playing" or "Completed" end
  if k == "_s" then return nil end
  error(tostring(k) .. " is not a valid member of Tween", 2)
end
ClassMethods.TweenService = {
  Create = function(self, inst, info, goals)
    if typeof(inst) ~= "Instance" then error("invalid argument #1 to 'Create' (Instance expected, got " .. typeof(inst) .. ")", 2) end
    if typeof(info) ~= "TweenInfo" then error("invalid argument #2 to 'Create' (TweenInfo expected, got " .. typeof(info) .. ")", 2) end
    if type(goals) ~= "table" then error("invalid argument #3 to 'Create' (table expected, got " .. typeof(goals) .. ")", 2) end
    local copy = {}
    for k, v in pairs(goals) do
      local ok, current = pcall(function() return inst[k] end)
      if not ok then error(tostring(k) .. " is not a valid member of " .. inst.ClassName, 2) end
      local tv = typeof(v)
      if not TWEENABLE[tv] then error("Unable to tween property " .. tostring(k) .. ": " .. tv .. " values cannot be tweened", 2) end
      if typeof(current) ~= tv then error("Unable to tween property " .. tostring(k) .. ": expected " .. typeof(current) .. ", got " .. tv, 2) end
      copy[k] = v
    end
    return setmetatable({ _s = { inst = inst, info = info, goals = copy, playing = false, token = 0, completed = newSignal("Completed") } }, TweenMT)
  end,
}

----------------------------------------------------------------------
-- Remote events (server <-> the player's screen script)
----------------------------------------------------------------------
local function remoteCopy(v, depth)
  depth = depth or 0
  local t = type(v)
  if t == "function" or t == "thread" or t == "userdata" then error("Cannot send a " .. t .. " through a RemoteEvent", 4) end
  if t ~= "table" then return v end
  if getmetatable(v) ~= nil then return v end -- Vector3, Instance, EnumItem ...: passed as they are
  if depth > 8 then error("RemoteEvent table is nested too deeply", 4) end
  local keys, strings, numbers = 0, 0, 0
  for k in pairs(v) do
    keys = keys + 1
    if type(k) == "string" then strings = strings + 1 elseif type(k) == "number" then numbers = numbers + 1 else error("RemoteEvent tables may only use string or number keys", 4) end
  end
  if strings > 0 and numbers > 0 then error("RemoteEvent tables cannot mix string and number keys", 4) end
  local out = {}
  for k, x in pairs(v) do out[k] = remoteCopy(x, depth + 1) end
  return out
end
local function deliverToClient(remote, player, args)
  local sig = getSignal(remote, "OnClientEvent")
  for _, conn in ipairs(copyList(sig._conns)) do
    if conn.Connected and conn._client == player then
      local co = coroutine.create(conn._fn)
      coClient[co] = player
      resume(co, table.unpack(args, 1, args.n))
    end
  end
end
Shim.remoteLog = {}
ClassMethods.RemoteEvent = {
  FireClient = function(self, player, ...)
    if typeof(player) ~= "Instance" or player._class ~= "Player" then
      error("FireClient: Player expected, got " .. typeof(player), 2)
    end
    local args = table.pack(...)
    for i = 1, args.n do args[i] = remoteCopy(args[i]) end
    Shim.remoteLog[#Shim.remoteLog + 1] = { event = self._props.Name, player = player, args = args, all = false }
    deliverToClient(self, player, args)
  end,
  FireAllClients = function(self, ...)
    local args = table.pack(...)
    for i = 1, args.n do args[i] = remoteCopy(args[i]) end
    Shim.remoteLog[#Shim.remoteLog + 1] = { event = self._props.Name, args = args, all = true }
    local players = game:GetService("Players")
    for _, p in ipairs(ClassMethods.Players.GetPlayers(players)) do deliverToClient(self, p, args) end
  end,
  FireServer = function(self, ...)
    local player = Shim.currentClient
    if not player then error("FireServer can only be called from a LocalScript", 2) end
    local args = table.pack(...)
    for i = 1, args.n do args[i] = remoteCopy(args[i]) end
    fire(getSignal(self, "OnServerEvent"), player, table.unpack(args, 1, args.n))
  end,
}
function Shim.remotesSentTo(player, eventName)
  local out = {}
  for _, entry in ipairs(Shim.remoteLog) do
    if (eventName == nil or entry.event == eventName) and (entry.all or entry.player == player) then out[#out + 1] = entry end
  end
  return out
end

----------------------------------------------------------------------
-- Players, characters, clicks, cameras (test helpers)
----------------------------------------------------------------------
local nextUserId = 5000
function Shim.addPlayer(name, userId)
  local players = game:GetService("Players")
  local p = rawNew("Player")
  p._props.Name = name
  p._props.DisplayName = name
  nextUserId = nextUserId + 1
  p._props.UserId = userId or nextUserId
  local gui = rawNew("PlayerGui")
  setParent(gui, p)
  setParent(p, players)
  fire(getSignal(players, "PlayerAdded"), p)
  return p
end

local function spawnPosition()
  local ws = game:GetService("Workspace")
  local best
  local function walk(n)
    for _, ch in ipairs(n._children) do
      if ch._class == "SpawnLocation" and ch._props.Enabled and not best then best = ch end
      walk(ch)
    end
  end
  walk(ws)
  if best then
    local c = best._props.CFrame
    return V3.new(c.x, c.y + best._props.Size.Y / 2 + 3, c.z)
  end
  return V3.new(0, 3, 0)
end

-- A character appears at the spawn point (or at "at"), exactly like a Roblox spawn: it is put into Workspace and CharacterAdded fires.
function Shim.spawnCharacter(player, at)
  local ws = game:GetService("Workspace")
  local model = Shim.makeR15({})
  model._props.Name = player._props.Name
  local where = at or spawnPosition()
  if typeof(where) == "Vector3" then where = CFr.new(where.X, where.Y, where.Z) end
  ClassMethods.PVInstance.PivotTo(model, where)
  setParent(model, ws)
  player._props.Character = model
  fire(getSignal(player, "CharacterAdded"), model)
  return model
end
function Shim.respawn(player, at)
  local old = player._props.Character
  if old then
    fire(getSignal(player, "CharacterRemoving"), old)
    player._props.Character = nil
    BaseMethods.Destroy(old)
  end
  return Shim.spawnCharacter(player, at)
end
function Shim.removePlayer(player)
  local players = game:GetService("Players")
  fire(getSignal(players, "PlayerRemoving"), player)
  local old = player._props.Character
  if old then
    player._props.Character = nil
    BaseMethods.Destroy(old)
  end
  setParent(player, nil)
end
function Shim.setCamera(player, position)
  local previous = Shim.currentClient
  Shim.currentClient = player
  local cam = game:GetService("Workspace").CurrentCamera
  Shim.currentClient = previous
  cam._props.CFrame = CFr.new(position.X, position.Y, position.Z)
end

-- A player clicks something. The click goes to the nearest ClickDetector on the clicked item or on something it sits inside.
function Shim.click(player, target, opts)
  opts = opts or {}
  local node = target
  while node and node ~= game do
    for _, ch in ipairs(node._children) do
      if ch._class == "ClickDetector" then
        if not opts.ignoreDistance then
          local character = player._props.Character
          local root = character and BaseMethods.FindFirstChild(character, "HumanoidRootPart")
          local where
          if CLASS[target._class].isa.BasePart then where = target._props.CFrame.Position else where = ClassMethods.PVInstance.GetPivot(target).Position end
          if not root then return nil, "no character" end
          if (root._props.CFrame.Position - where).Magnitude > ch._props.MaxActivationDistance then return nil, "too far away" end
        end
        fire(getSignal(ch, "MouseClick"), player)
        return ch
      end
    end
    node = rawget(node, "_parent")
  end
  return nil, "no click detector"
end

----------------------------------------------------------------------
-- Games, scripts and require
----------------------------------------------------------------------
function Shim.newGame()
  for k in pairs(tags) do tags[k] = nil end
  for k in pairs(tagSignals) do tagSignals[k] = nil end
  Shim.tagTotal = 0
  sleepers = {}
  now = 0
  activeTweens = setmetatable({}, { __mode = "k" })
  Shim.errors = {}
  Shim.printed = {}
  Shim.httpLog = {}
  Shim.remoteLog = {}
  Shim.currentClient = nil
  Shim.roblox = newRoblox()
  Shim.animation = { length = 2.5, failLoad = nil }
  Shim.httpBackend = function() error("no backend set") end
  nextUserId = 5000
  game = rawNew("DataModel")
  game._props.Name = "Game"
  _G.game = game
  for name in pairs(SERVICES) do game:GetService(name) end
  _G.workspace = game:GetService("Workspace")
  return game
end

function Shim.newScript(class, name, path, parent)
  local inst = rawNew(class)
  inst._props.Name = name
  rawset(inst, "_path", path)
  if parent then setParent(inst, parent) end
  return inst
end

envFor = function(inst)
  return setmetatable({ script = inst, require = Shim.require }, { __index = _G })
end
function Shim.require(inst)
  if rawget(inst, "_loaded") then return rawget(inst, "_result") end
  if rawget(inst, "_loading") then error("Requested module was recursively required", 2) end
  rawset(inst, "_loading", true)
  local fn, err = loadfile(rawget(inst, "_path"), "t", envFor(inst))
  if not fn then error(err, 0) end
  local result = fn()
  rawset(inst, "_loading", false)
  rawset(inst, "_loaded", true)
  rawset(inst, "_result", result)
  return result
end
function Shim.runScript(inst)
  local fn, err = loadfile(rawget(inst, "_path"), "t", envFor(inst))
  if not fn then error(err, 0) end
  return _G.task.spawn(fn)
end
function Shim.runClientScript(inst, player)
  local fn, err = loadfile(rawget(inst, "_path"), "t", envFor(inst))
  if not fn then error(err, 0) end
  local co = coroutine.create(fn)
  coClient[co] = player
  resume(co)
end

-- Build the same tree you build in Studio: Main (Script) with fourteen ModuleScripts and the screen script inside.
Shim.MODULES = { "Config", "Util", "SupabaseClient", "CityLayout", "HouseBuilder", "FollowerSync", "HouseInteraction", "Characters", "PlayerHomes", "Districts", "DayNight", "FollowerBoard", "ClientSettings", "StressTest" }
Shim.FILES = { "2-Config", "3-Util", "4-SupabaseClient", "5-CityLayout", "6-HouseBuilder", "7-FollowerSync", "8-HouseInteraction", "9-Characters", "10-PlayerHomes", "11-Districts", "13-DayNight", "14-FollowerBoard", "15-ClientSettings", "16-StressTest" }
function Shim.buildMain(dir, options)
  options = options or {}
  local sss = game:GetService("ServerScriptService")
  local main = Shim.newScript("Script", "Main", dir .. "/1-Main.lua", sss)
  for i, n in ipairs(Shim.MODULES) do Shim.newScript("ModuleScript", n, dir .. "/" .. Shim.FILES[i] .. ".lua", main) end
  if not options.noGui then
    local gui = rawNew("ScreenGui")
    gui._props.Name = "FollowerCityGui"
    setParent(gui, main)
    Shim.newScript("LocalScript", "CityClient", dir .. "/12-CityClient.lua", gui)
  end
  return main
end

----------------------------------------------------------------------
-- helpers for tests
----------------------------------------------------------------------
function Shim.walk(inst, fn)
  for _, ch in ipairs(inst._children) do fn(ch); Shim.walk(ch, fn) end
end
function Shim.count(inst, class)
  local n = 0
  Shim.walk(inst, function(c) if not class or c._class == class then n = n + 1 end end)
  return n
end
function Shim.avatarOf(model) return rawget(model, "_avatarOf") end
function Shim.tree(inst, depth, indent)
  indent = indent or ""
  depth = depth or 2
  local lines = { indent .. inst._props.Name .. " [" .. inst._class .. "]" }
  if depth > 0 then
    for _, ch in ipairs(inst._children) do lines[#lines + 1] = Shim.tree(ch, depth - 1, indent .. "  ") end
  end
  return table.concat(lines, "\n")
end

return Shim
