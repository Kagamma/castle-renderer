@echo off
rem Build the castle renderer with the Castle Game Engine build tool.
rem Puts the executable in bin\ and compiled units (.ppu/.o) in libs\.
setlocal
set "CE=castle-engine.exe"
if defined CASTLE_ENGINE_PATH set "CE=%CASTLE_ENGINE_PATH%\tools\build-tool\castle-engine.exe"
if not exist "%CE%" set "CE=castle-engine.exe"
"%CE%" compile %*
if errorlevel 1 (
  echo Build FAILED.
  exit /b 1
)
if not exist bin mkdir bin
move /Y castle-renderer.exe bin\castle-renderer.exe >nul 2>&1
if not exist libs mkdir libs
xcopy /Y /Q "castle-engine-output\compilation\x86_64-win64\*" libs\ >nul
echo.
echo Build complete: bin\castle-renderer.exe
endlocal