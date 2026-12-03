local t = require("helpers")
local model = require("lib.missionModel")
local resources = require("checks.resources")

local FIX = "plugins/dcs-mission-tools/tools/tests/fixtures"

local clean = model.loadProject(FIX .. "/clean")
t.eq("resources: clean fixture has no findings", resources.run(clean), {})

local broken = model.loadProject(FIX .. "/broken-resources")
local findings = resources.run(broken)
t.hasFinding("resources: undeclared key", findings, "RES-UNDECLARED-KEY")
t.hasFinding("resources: missing file", findings, "RES-MISSING-FILE")
t.hasFinding("resources: encoding mismatch", findings, "RES-ENCODING")
t.hasFinding("resources: orphan key", findings, "RES-ORPHAN-KEY")
t.hasFinding("resources: orphan file", findings, "RES-ORPHAN-FILE")

local missingFindings = 0
for _, f in ipairs(findings) do
  if f.code == "RES-MISSING-FILE" then
    missingFindings = missingFindings + 1
    t.contains("resources: missing file names the file", f.message, "beacon.ogg")
  end
end
t.eq("resources: exactly one missing file", missingFindings, 1)

t.eq("resources: exactly six findings on broken fixture", #findings, 6)

local orphanKeys = 0
for _, f in ipairs(findings) do
  if f.code == "RES-ORPHAN-KEY" then orphanKeys = orphanKeys + 1 end
end
t.eq("resources: both orphan keys reported", orphanKeys, 2)

local notInstalledProject = {
  root = "/tmp/fake", missionDir = "/tmp/fake/src/mission", l10nDir = "/tmp/fake/src/mission/l10n/DEFAULT",
  mission = { trig = { actions = { [1] = "a_do_script_file(getValueResourceByKey(\"DictKey_ActionText_10202\"));a_out_sound_c(89, getValueResourceByKey(\"DictKey_ActionText_10401\"), 0);" }, conditions = {} } },
  dictionary = {},
  mapResource = { ["DictKey_ActionText_10202"] = "mist.lua", ["DictKey_ActionText_10401"] = "beacon.ogg" },
  theatre = "Caucasus", l10nFiles = {}, scriptFiles = {}, scriptText = "",
  communityScripts = {}, hasVmctMarkers = true,
}
local notInstalled = resources.run(notInstalledProject)
t.hasFinding("resources: not-installed yields aggregate warning", notInstalled, "RES-VMCT-NOT-INSTALLED")
t.hasNoFinding("resources: lua scripts not flagged missing when vmct absent", notInstalled, "RES-MISSING-FILE-mist")
local missingOgg = 0
for _, f in ipairs(notInstalled) do
  if f.code == "RES-MISSING-FILE" then
    missingOgg = missingOgg + 1
    t.contains("resources: ogg still flagged missing", f.message, "beacon.ogg")
  end
end
t.eq("resources: exactly one missing-file for the ogg", missingOgg, 1)

-- VEAF v6: the build owns every VEAF_MapKey* entry and re-injects its file, so an
-- extracted v6 source does not hold it; any other missing file is still reported.
-- Sounds (VEAF_MapKey_Sound_n) are the exception: a key whose file is named like a
-- sound the tool ships for CTLD/CSAR (veafToolSounds) is not checked -- mizlint does
-- not read mission.yaml, so this holds even when that module is disabled and the
-- build does not supply it ; a mission sound under another name stays checked.
local function v6Project(isV6, toolSounds)
  return {
    root = "/tmp/fake", missionDir = "/tmp/fake/src/mission", l10nDir = "/tmp/fake/src/mission/l10n/DEFAULT",
    mission = { trig = { actions = {}, conditions = {} } },
    dictionary = {},
    mapResource = {
      ["VEAF_MapKey_SpawnData"] = "veaf-spawn-data.lua",
      ["VEAF_MapKey_ActionText_10004"] = "veaf-scripts.lua",
      ["VEAF_MapKey_Sound_0"] = "CSAR.ogg",
      ["VEAF_MapKey_Sound_1"] = "mission-briefing.ogg",
      ["ResKey_Action_1"] = "missing.ogg",
    },
    theatre = "Caucasus", l10nFiles = {}, scriptFiles = {}, scriptText = "",
    communityScripts = {}, hasVmctMarkers = false, veafV6 = isV6,
    veafToolSounds = toolSounds or { ["CSAR.ogg"] = true },
  }
end
local function missingFiles(findings)
  local messages = {}
  for _, f in ipairs(findings) do
    if f.code == "RES-MISSING-FILE" then messages[#messages + 1] = f.message end
  end
  table.sort(messages)
  return messages
end
local v6Missing = missingFiles(resources.run(v6Project(true)))
t.eq("resources: v6 build-owned keys are not missing files", #v6Missing, 2)
t.contains("resources: v6 still reports a missing non-build file", v6Missing[1] or "", "missing.ogg")
t.contains("resources: v6 still reports a missing mission sound", v6Missing[2] or "", "VEAF_MapKey_Sound_1 declares 'mission-briefing.ogg'")
local noToolSounds = missingFiles(resources.run(v6Project(true, {})))
t.eq("resources: v6 sound not shipped by the tool is a missing file", #noToolSounds, 3)
t.contains("resources: v6 reports the sound the tool does not ship", noToolSounds[2] or "", "VEAF_MapKey_Sound_0 declares 'CSAR.ogg'")
t.eq("resources: without v6 the same keys are missing files", #missingFiles(resources.run(v6Project(false))), 5)
