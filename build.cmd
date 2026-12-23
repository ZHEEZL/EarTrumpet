@echo off
setlocal
cd /d "%~dp0"
if not defined BAZEL_VC set "BAZEL_VC=D:\VSBuildTools\VC"
set "MOJO_CMD=D:\projects\mojo\windows\out\opt\mojo.cmd"
set "MOJO_NATIVE=D:\projects\mojo\windows\out\opt\out\native"

if not exist dist mkdir dist
if not exist obj mkdir obj
if not exist dist\assets mkdir dist\assets

echo [1/4] Building AudioBridge.dll (MSVC x64)...
call "%BAZEL_VC%\Auxiliary\Build\vcvars64.bat" >nul || exit /b 1
cl /nologo /utf-8 /std:c++17 /O2 /EHsc /LD /MD /W3 /Foobj\ ^
    native\AudioBridge.cpp native\audio_core.cpp native\ui_renderer.cpp ^
    user32.lib gdi32.lib shell32.lib shlwapi.lib ole32.lib oleaut32.lib ^
    advapi32.lib dwmapi.lib d2d1.lib dwrite.lib comdlg32.lib psapi.lib uuid.lib ^
    /Fe:dist\AudioBridge.dll /link /IMPLIB:obj\AudioBridge.lib || exit /b 1

echo [2/4] Copying Mojo runtime DLLs and icons...
copy /y "%MOJO_NATIVE%\CompilerRT.dll" dist\ >nul || exit /b 1
copy /y "%MOJO_NATIVE%\Globals.dll" dist\ >nul || exit /b 1
copy /y "%MOJO_NATIVE%\RuntimeGlobals.dll" dist\ >nul || exit /b 1
copy /y "%MOJO_NATIVE%\LLVMSupport.dll" dist\ >nul || exit /b 1
if exist assets\Icon-Dark.ico copy /y assets\Icon-Dark.ico dist\assets\ >nul
if exist assets\Icon-Light.ico copy /y assets\Icon-Light.ico dist\assets\ >nul

echo [3/4] Compiling EarTrumpetMojo.exe with Mojo 1.4.0 opt (x86-64 baseline)...
call "%MOJO_CMD%" build --target-cpu x86-64 -I src src\main.mojo -o dist\EarTrumpetMojo.exe || exit /b 1
editbin /nologo /subsystem:windows dist\EarTrumpetMojo.exe >nul || exit /b 1

echo [4/4] Building and running core unit tests...
call "%MOJO_CMD%" build --target-cpu x86-64 -I src tests\test_core.mojo -o obj\test_core.exe || exit /b 1
copy /y dist\*.dll obj\ >nul
obj\test_core.exe || exit /b 1

echo Build succeeded: dist\EarTrumpetMojo.exe
