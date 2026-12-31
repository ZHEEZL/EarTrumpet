; EarTrumpet Mojo — Modern Windows x64 Installer (Inno Setup 6.6+)
; Adaptive Windows 11 Light/Dark styling with HiDPI custom studio-console artwork.

#ifndef MyAppVersion
  #define MyAppVersion "1.2.0"
#endif
#ifndef SourceDir
  #define SourceDir "..\dist"
#endif
#ifndef OutputDirPath
  #define OutputDirPath "..\release"
#endif

#define MyAppName "EarTrumpet Mojo"
#define MyAppPublisher "ZHEEZL"
#define MyAppURL "https://github.com/ZHEEZL/EarTrumpet"
#define MyAppExeName "EarTrumpetMojo.exe"
#define MyAppMutex "Local\EarTrumpetMojo-8f7a42c1-3d19-4c88-a9f0-e47b1102a5b3"

[Setup]
AppId={{7E8C3B94-4E51-4A8D-9C2F-1A9E5B3D8F10}
AppName={#MyAppName}
AppVersion={#MyAppVersion}
AppVerName={#MyAppName} {#MyAppVersion}
AppPublisher={#MyAppPublisher}
AppPublisherURL={#MyAppURL}
AppSupportURL={#MyAppURL}/issues
AppUpdatesURL={#MyAppURL}/releases
DefaultDirName={autopf}\EarTrumpetMojo
DefaultGroupName={#MyAppName}
DisableProgramGroupPage=yes
LicenseFile=..\LICENSE
PrivilegesRequired=lowest
PrivilegesRequiredOverridesAllowed=dialog
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
MinVersion=10.0
CloseApplications=yes
CloseApplicationsFilter=*.exe,*.dll
RestartApplications=no
AllowNoIcons=yes

; Modern adaptive Windows 11 Light / Dark theme (Inno Setup 6.6+)
WizardStyle=modern dynamic windows11
WizardSizePercent=115,115
WizardImageFile=assets\wizard-light-150.png,assets\wizard-light-250.png
WizardImageFileDynamicDark=assets\wizard-dark-150.png,assets\wizard-dark-250.png
WizardSmallImageFile=assets\small-light-150.png,assets\small-light-250.png
WizardSmallImageFileDynamicDark=assets\small-dark-150.png,assets\small-dark-250.png
SetupIconFile=assets\SetupIcon.ico
UninstallDisplayName={#MyAppName}
UninstallDisplayIcon={app}\assets\SetupIcon.ico

; Compression & output
Compression=lzma2/ultra64
SolidCompression=yes
LZMAUseSeparateProcess=yes
OutputDir={#OutputDirPath}
OutputBaseFilename=EarTrumpetMojo-v{#MyAppVersion}-win-x64-Setup

; Language detection
ShowLanguageDialog=auto
LanguageDetectionMethod=uilanguage

; PE version metadata
VersionInfoVersion={#MyAppVersion}.0
VersionInfoCompany={#MyAppPublisher}
VersionInfoDescription=EarTrumpet Mojo Setup
VersionInfoProductName={#MyAppName}
VersionInfoProductVersion={#MyAppVersion}
VersionInfoCopyright=Copyright (c) ZHEEZL (MIT License)

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"
Name: "russian"; MessagesFile: "compiler:Languages\Russian.isl"

[CustomMessages]
english.TaskAutostart=Start EarTrumpet Mojo automatically with Windows
russian.TaskAutostart=Запускать EarTrumpet Mojo вместе с Windows
english.TaskDesktop=Create a desktop shortcut
russian.TaskDesktop=Создать ярлык на рабочем столе
english.LaunchAfterInstall=Launch EarTrumpet Mojo now
russian.LaunchAfterInstall=Запустить EarTrumpet Mojo сейчас
english.ClosingRunningApp=Closing running EarTrumpet Mojo instance...
russian.ClosingRunningApp=Закрытие запущенного экземпляра EarTrumpet Mojo...
english.RemoveUserDataPrompt=Do you also want to remove saved EarTrumpet Mojo settings and per-app audio rules (%APPDATA%\EarTrumpetMojo)?
russian.RemoveUserDataPrompt=Удалить также сохранённые настройки и правила приложений EarTrumpet Mojo (%APPDATA%\EarTrumpetMojo)?
english.VcRedistMissing=Microsoft Visual C++ 2015-2022 Redistributable (x64) was not detected on this system. EarTrumpet Mojo requires it to start.%n%nOpen the official Microsoft download page now?
russian.VcRedistMissing=На системе не обнаружен пакет Microsoft Visual C++ 2015–2022 Redistributable (x64), необходимый для запуска EarTrumpet Mojo.%n%nОткрыть официальную страницу загрузки Microsoft?

[Tasks]
Name: "autostart"; Description: "{cm:TaskAutostart}"; GroupDescription: "{cm:AdditionalIcons}"; Flags: checkedonce
Name: "desktopicon"; Description: "{cm:TaskDesktop}"; GroupDescription: "{cm:AdditionalIcons}"; Flags: unchecked

[Files]
Source: "{#SourceDir}\EarTrumpetMojo.exe"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#SourceDir}\AudioBridge.dll"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#SourceDir}\CompilerRT.dll"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#SourceDir}\Globals.dll"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#SourceDir}\RuntimeGlobals.dll"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#SourceDir}\LLVMSupport.dll"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#SourceDir}\assets\Icon-Dark.ico"; DestDir: "{app}\assets"; Flags: ignoreversion
Source: "{#SourceDir}\assets\Icon-Light.ico"; DestDir: "{app}\assets"; Flags: ignoreversion
Source: "assets\SetupIcon.ico"; DestDir: "{app}\assets"; Flags: ignoreversion
Source: "..\README.md"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\LICENSE"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\CHANGELOG.md"; DestDir: "{app}"; Flags: ignoreversion

[Icons]
Name: "{autoprograms}\{#MyAppName}"; Filename: "{app}\{#MyAppExeName}"; IconFilename: "{app}\assets\SetupIcon.ico"
Name: "{autodesktop}\{#MyAppName}"; Filename: "{app}\{#MyAppExeName}"; IconFilename: "{app}\assets\SetupIcon.ico"; Tasks: desktopicon

[Registry]
Root: HKCU; Subkey: "Software\Microsoft\Windows\CurrentVersion\Run"; ValueType: string; ValueName: "EarTrumpetMojo"; ValueData: """{app}\{#MyAppExeName}"""; Flags: uninsdeletevalue; Tasks: autostart

[Run]
Filename: "{app}\{#MyAppExeName}"; Description: "{cm:LaunchAfterInstall}"; Flags: nowait postinstall skipifsilent

[Code]
const
  WM_CLOSE = $0010;
  APP_MUTEX = '{#MyAppMutex}';
  APP_MSG_CLASS = 'EarTrumpetMojoMsg';
  APP_RUN_SUBKEY = 'Software\Microsoft\Windows\CurrentVersion\Run';
  APP_RUN_VALUE = 'EarTrumpetMojo';

procedure CloseRunningEarTrumpet();
var
  Wnd: HWND;
  Attempts: Integer;
  ResultCode: Integer;
begin
  Wnd := FindWindowByClassName(APP_MSG_CLASS);
  if Wnd <> 0 then
  begin
    PostMessage(Wnd, WM_CLOSE, 0, 0);
    Attempts := 0;
    while (Attempts < 20) and (CheckForMutexes(APP_MUTEX) or (FindWindowByClassName(APP_MSG_CLASS) <> 0)) do
    begin
      Sleep(150);
      Attempts := Attempts + 1;
    end;
  end;

  if CheckForMutexes(APP_MUTEX) or (FindWindowByClassName(APP_MSG_CLASS) <> 0) then
  begin
    Exec(ExpandConstant('{sys}\taskkill.exe'), '/F /IM {#MyAppExeName}', '', SW_HIDE, ewWaitUntilTerminated, ResultCode);
    Sleep(350);
  end;
end;

function PrepareToInstall(var NeedsRestart: Boolean): String;
begin
  CloseRunningEarTrumpet();
  Result := '';
end;

function HasVcRedistX64(): Boolean;
begin
  Result :=
    FileExists(ExpandConstant('{sys}\vcruntime140.dll')) and
    FileExists(ExpandConstant('{sys}\vcruntime140_1.dll')) and
    FileExists(ExpandConstant('{sys}\msvcp140.dll'));
end;

procedure CurStepChanged(CurStep: TSetupStep);
var
  ErrorCode: Integer;
begin
  if (CurStep = ssPostInstall) and (not WizardSilent) and (not HasVcRedistX64()) then
  begin
    if MsgBox(CustomMessage('VcRedistMissing'), mbInformation, MB_YESNO) = IDYES then
    begin
      ShellExec('open', 'https://aka.ms/vs/17/release/vc_redist.x64.exe', '', '', SW_SHOWNORMAL, ewNoWait, ErrorCode);
    end;
  end;
end;

function InitializeUninstall(): Boolean;
begin
  CloseRunningEarTrumpet();
  Result := True;
end;

procedure CurUninstallStepChanged(CurUninstallStep: TUninstallStep);
var
  AppDataDir: String;
begin
  if CurUninstallStep = usPostUninstall then
  begin
    RegDeleteValue(HKCU, APP_RUN_SUBKEY, APP_RUN_VALUE);
    if not UninstallSilent then
    begin
      AppDataDir := ExpandConstant('{userappdata}\EarTrumpetMojo');
      if DirExists(AppDataDir) then
      begin
        if MsgBox(CustomMessage('RemoveUserDataPrompt'), mbConfirmation, MB_YESNO or MB_DEFBUTTON2) = IDYES then
        begin
          DelTree(AppDataDir, True, True, True);
        end;
      end;
    end;
  end;
end;
