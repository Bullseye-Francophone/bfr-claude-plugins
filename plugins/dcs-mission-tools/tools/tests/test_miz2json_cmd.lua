local t = require("helpers")

if not t.isWindows then
  t.skip("miz2json.cmd: parallel calls and work-folder failures",
    "the .cmd launcher only runs under cmd.exe — run the suite on Windows to cover it")
  return
end

local TOOLS_DIR = "plugins\\dcs-mission-tools\\tools"
local LAUNCHER = TOOLS_DIR .. "\\miz2json.cmd"
local FIXTURE = TOOLS_DIR .. "\\tests\\fixtures\\clean"
local VENDORED_VEAF_TOOLS = TOOLS_DIR .. "\\bin\\windows-x64\\veaf-tools.exe"

local vendoredBinary = io.open(VENDORED_VEAF_TOOLS, "rb")
if not vendoredBinary then
  t.skip("miz2json.cmd: parallel calls and work-folder failures",
    "no vendored veaf-tools.exe — clone with core.longpaths=true (see CONTRIBUTING.md)")
  return
end
vendoredBinary:close()

local sandbox = t.tempPath("_miz2json_cmd"):gsub("/", "\\")
local privateTemp = sandbox .. "\\temp"
t.makeDirs(privateTemp)

local function readFile(path)
  local file = io.open(path, "rb")
  if not file then return nil end
  local content = file:read("a")
  file:close()
  return content
end

local function startLauncher(temp, veafTools, arguments)
  local command = 'set "TEMP=' .. temp .. '"&& set "TMP=' .. temp .. '"&& set "VEAF_TOOLS=' .. veafTools ..
    '"&& "' .. LAUNCHER .. '" ' .. arguments
  return io.popen('"' .. command .. '"')
end

local function finish(handle)
  local output = handle:read("a")
  local _, _, code = handle:close()
  return output, code
end

local function workFoldersLeftIn(temp)
  local listing = io.popen('dir /b /a "' .. temp .. '" 2>nul')
  local leftovers = {}
  for name in listing:read("a"):gmatch("[^\r\n]+") do
    if name:match("^miz2json%-") then leftovers[#leftovers + 1] = name end
  end
  listing:close()
  return leftovers
end

-- Issue #14: cmd.exe seeds %RANDOM% from the clock, so launchers started in the
-- same second drew the same temp names and all but one failed on the shared log.
local PARALLEL_CALLS = 4
local fileModeCalls, stdoutModeCalls = {}, {}
for index = 1, PARALLEL_CALLS do
  local output = sandbox .. "\\parallel-" .. index .. ".json"
  fileModeCalls[index] = {
    output = output,
    handle = startLauncher(privateTemp, "", '"' .. FIXTURE .. '" "' .. output .. '" 2>&1'),
  }
  stdoutModeCalls[index] = startLauncher(privateTemp, "", '"' .. FIXTURE .. '" 2>nul')
end

local referenceExport
for index, call in ipairs(fileModeCalls) do
  local diagnostics, code = finish(call.handle)
  t.check("miz2json.cmd: parallel file-mode call " .. index .. " succeeds", code == 0,
    "exit " .. tostring(code) .. ": " .. diagnostics)
  local export = readFile(call.output)
  t.check("miz2json.cmd: parallel file-mode call " .. index .. " writes the JSON",
    export ~= nil and export:sub(1, 1) == "{", "got " .. tostring(export))
  referenceExport = referenceExport or export
end
for index, handle in ipairs(stdoutModeCalls) do
  local export, code = finish(handle)
  t.eq("miz2json.cmd: parallel stdout-mode call " .. index .. " succeeds", code, 0)
  t.eq("miz2json.cmd: parallel stdout-mode call " .. index .. " emits the same JSON as file mode",
    export, referenceExport)
end
t.eq("miz2json.cmd: parallel calls leave no work folder behind", workFoldersLeftIn(privateTemp), {})

local failedExport, failedCode = finish(startLauncher(privateTemp, sandbox .. "\\missing-veaf-tools.exe",
  '"' .. FIXTURE .. '" "' .. sandbox .. '\\failed.json" 2>&1'))
t.eq("miz2json.cmd: a failing veaf-tools exits 1", failedCode, 1)
t.contains("miz2json.cmd: a failing veaf-tools is reported as such", failedExport, "veaf-tools export failed")
t.eq("miz2json.cmd: a failing export leaves no work folder behind", workFoldersLeftIn(privateTemp), {})

local notAFolder = sandbox .. "\\not-a-folder"
local blocker = io.open(notAFolder, "wb")
blocker:write("a file where TEMP expects a folder")
blocker:close()
local noWorkDirOutput, noWorkDirCode = finish(startLauncher(notAFolder .. "\\temp", "",
  '"' .. FIXTURE .. '" "' .. sandbox .. '\\unreachable.json" 2>&1'))
t.eq("miz2json.cmd: an unusable TEMP exits 1", noWorkDirCode, 1)
t.contains("miz2json.cmd: an unusable TEMP is reported, not blamed on veaf-tools", noWorkDirOutput,
  "cannot create a private work folder")

t.removeTree(sandbox)
