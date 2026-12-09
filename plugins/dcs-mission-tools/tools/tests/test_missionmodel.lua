local t = require("helpers")
local model = require("lib.missionModel")

local FIXTURES = "plugins/dcs-mission-tools/tools/tests/fixtures"
local project, err = model.loadProject(FIXTURES .. "/clean")
t.eq("model: project loads", err, nil)
t.eq("model: theatre", project.theatre, "Caucasus")
t.eq("model: vmct markers detected", project.hasVmctMarkers, true)
t.eq("model: l10n files indexed", project.l10nFiles["briefing.png"], true)
t.eq("model: community scripts indexed", project.communityScripts["mist.lua"], true)
t.contains("model: script text concatenated", project.scriptText, "combatZone_Bravo")

local zones = model.zoneNames(project.mission)
t.eq("model: zone names", zones, { ["combatZone_Alpha"] = true, ["combatZone_Bravo"] = true })

local groups = model.groupNames(project.mission)
t.eq("model: group names", groups, { ["Ground-Alpha"] = true })

local bad, badErr = model.loadProject(FIXTURES .. "/does-not-exist")
t.eq("model: missing project is nil", bad, nil)
t.contains("model: missing project error", badErr, "src/mission")

t.eq("model: a v5 project is not v6", project.veafV6, false)
t.eq("model: a v5 project has no tool sounds", project.veafToolSounds, {})
t.eq("model: v6 key on a v5 project is not build-owned", model.isBuildInjectedKey(project, "VEAF_MapKey_SpawnData"), false)

-- A v6 project is told by the mission.yaml at its root; the CTLD/CSAR sounds the
-- tool ships are read from its published/src/scripts/community/sounds/.
local v6Root = t.tempPath("-v6")
local l10nSource = FIXTURES .. "/clean/src/mission/l10n/DEFAULT"
t.makeDirs(v6Root .. "/src/mission/l10n/DEFAULT")
t.makeDirs(v6Root .. "/published/src/scripts/community/sounds")
local function copyFile(from, to)
  local input = assert(io.open(from, "rb"))
  local content = input:read("a")
  input:close()
  local output = assert(io.open(to, "wb"))
  output:write(content)
  output:close()
end
local function writeFile(path, content)
  local output = assert(io.open(path, "wb"))
  output:write(content)
  output:close()
end
copyFile(FIXTURES .. "/clean/src/mission/mission", v6Root .. "/src/mission/mission")
copyFile(l10nSource .. "/dictionary", v6Root .. "/src/mission/l10n/DEFAULT/dictionary")
copyFile(l10nSource .. "/mapResource", v6Root .. "/src/mission/l10n/DEFAULT/mapResource")
writeFile(v6Root .. "/mission.yaml", "mission:\n  name: fixture\n")
writeFile(v6Root .. "/published/src/scripts/community/sounds/CSAR.ogg", "")
-- The builder takes only sounds/<name>, never a subfolder: a file under sounds/sub/ is not shipped.
t.makeDirs(v6Root .. "/published/src/scripts/community/sounds/sub")
writeFile(v6Root .. "/published/src/scripts/community/sounds/sub/mission-briefing.ogg", "")
local v6Project, v6Err = model.loadProject(v6Root)
t.eq("model: v6 project loads", v6Err, nil)
t.eq("model: mission.yaml marks a v6 project", v6Project and v6Project.veafV6, true)
t.eq("model: tool sounds read from published", v6Project and v6Project.veafToolSounds, { ["CSAR.ogg"] = true })
t.eq("model: VEAF_MapKey key is build-owned on v6", model.isBuildInjectedKey(v6Project or {}, "VEAF_MapKey_SpawnData", "veaf-spawn-data.lua"), true)
t.eq("model: other key is not build-owned on v6", model.isBuildInjectedKey(v6Project or {}, "ResKey_Action_1", "missing.ogg"), false)
t.eq("model: a sound the tool ships is build-owned on v6", model.isBuildInjectedKey(v6Project or {}, "VEAF_MapKey_Sound_0", "CSAR.ogg"), true)
t.eq("model: a sound in a subfolder of sounds/ is not a tool sound", v6Project and v6Project.veafToolSounds["mission-briefing.ogg"], nil)
t.eq("model: a mission sound is not build-owned on v6", model.isBuildInjectedKey(v6Project or {}, "VEAF_MapKey_Sound_1", "mission-briefing.ogg"), false)
t.removeTree(v6Root)
