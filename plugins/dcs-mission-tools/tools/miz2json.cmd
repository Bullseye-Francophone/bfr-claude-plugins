@echo off
setlocal
rem miz2json — export a DCS mission (extracted folder or packed .miz) to JSON via
rem veaf-tools (pure-Python parse, never runs Lua). Emits JSON on stdout for jq /
rem python. See knowledge\vanilla\mission-json.md for the contract and recipes.
rem
rem   miz2json.cmd [--pretty] <mission-folder-or-.miz> [output.json]
rem
rem --pretty  emit indented JSON (one value per line) for the no-jq grep fallback;
rem           the default is compact (best for jq).
rem veaf-tools resolution mirrors mizlint.cmd: %VEAF_TOOLS% override, then the
rem vendored bin\windows-x64\veaf-tools.exe, then `veaf-tools` on PATH.
rem veaf-tools' own output is captured to a temp log, never shown on success. On
rem failure, stderr gets "miz2json: veaf-tools export failed for <input> (exit N)"
rem followed by the whole log (miz2json.sh shows only its last lines; tailing a
rem UTF-8 log is not reliable in batch, and a failure log is short).
rem The log and the stdout-mode export live in a work folder private to this
rem process, removed on every exit after its creation. %RANDOM% is seeded from the
rem clock, so two cmd.exe started in the same second draw the same names: the
rem folder is claimed with mkdir, which fails when it already exists, and a
rem collision draws again (issue #14).
rem Exit codes: 0 success, 1 export failed, 2 usage.
set "DIR=%~dp0"

set "COMPACT=--compact"
if /I "%~1"=="--pretty" ( set "COMPACT=" & shift )
if /I "%~1"=="-p" ( set "COMPACT=" & shift )

rem Resolve at top level (not inside an if-block): %VT% must expand after the
rem preceding `set`, which a parenthesized block would defeat without delayed expansion.
set "VT=%VEAF_TOOLS%"
if not defined VT set "VT=%DIR%bin\windows-x64\veaf-tools.exe"
if not exist "%VT%" if not defined VEAF_TOOLS set "VT=veaf-tools"

set "INPUT=%~1"
if "%INPUT%"=="" goto :usage
set "OUT=%~2"

set "WORK_DIR_ATTEMPTS=0"
:claimWorkDir
set /a WORK_DIR_ATTEMPTS+=1
if %WORK_DIR_ATTEMPTS% GTR 100 goto :noWorkDir
set "WORK_DIR=%TEMP%\miz2json-%RANDOM%%RANDOM%%RANDOM%"
mkdir "%WORK_DIR%" 2>nul || goto :claimWorkDir
set "VT_LOG=%WORK_DIR%\veaf-tools.log"
if not "%OUT%"=="" goto :exportToFile

rem Every exit is a top-level `exit /b` reached by goto: an `exit /b` nested in a
rem parenthesized block did not carry its code out, so a failed export answered 0.
rem VT_CODE is read right after the call, at top level, for the same reason.
rem A missing log means cmd could not open it for the redirection: veaf-tools never
rem ran, and ERRORLEVEL still holds whatever came before.
set "TEMP_EXPORT=%WORK_DIR%\export.json"
"%VT%" export "%INPUT%" "%TEMP_EXPORT%" --format json %COMPACT% --no-pause >"%VT_LOG%" 2>&1
set "VT_CODE=%ERRORLEVEL%"
if not exist "%VT_LOG%" goto :logNotWritten
if not "%VT_CODE%"=="0" goto :exportFailed
if not exist "%TEMP_EXPORT%" goto :exportFailed
set "EXPORTED_BYTES=0"
for %%E in ("%TEMP_EXPORT%") do set "EXPORTED_BYTES=%%~zE"
if not defined EXPORTED_BYTES goto :exportFailed
if "%EXPORTED_BYTES%"=="0" goto :exportFailed
type "%TEMP_EXPORT%"
rd /s /q "%WORK_DIR%" 2>nul
exit /b 0

:exportToFile
"%VT%" export "%INPUT%" "%OUT%" --format json %COMPACT% --no-pause >"%VT_LOG%" 2>&1
set "VT_CODE=%ERRORLEVEL%"
if not exist "%VT_LOG%" goto :logNotWritten
if not "%VT_CODE%"=="0" goto :exportFailed
if not exist "%OUT%" goto :exportFailed
set "EXPORTED_BYTES=0"
for %%E in ("%OUT%") do set "EXPORTED_BYTES=%%~zE"
if not defined EXPORTED_BYTES goto :exportFailed
if "%EXPORTED_BYTES%"=="0" goto :exportFailed
rd /s /q "%WORK_DIR%" 2>nul
exit /b 0

:exportFailed
rem No parenthesized block here: an input path such as "Program Files (x86)" would close it.
if "%VT_CODE%"=="0" goto :noJsonWritten
echo miz2json: veaf-tools export failed for %INPUT% (exit %VT_CODE%) 1>&2
goto :showLog
:noJsonWritten
echo miz2json: veaf-tools export failed for %INPUT% (exit 0 but no JSON written) 1>&2
:showLog
if exist "%VT_LOG%" echo miz2json: veaf-tools output: 1>&2
if exist "%VT_LOG%" type "%VT_LOG%" 1>&2
rd /s /q "%WORK_DIR%" 2>nul
exit /b 1

:logNotWritten
echo miz2json: cannot write the veaf-tools log %VT_LOG%, so veaf-tools was not run for %INPUT% 1>&2
rd /s /q "%WORK_DIR%" 2>nul
exit /b 1

:noWorkDir
echo miz2json: cannot create a private work folder under %TEMP% 1>&2
exit /b 1

:usage
echo usage: miz2json.cmd [--pretty] ^<mission-folder-or-.miz^> [output.json] 1>&2
exit /b 2
