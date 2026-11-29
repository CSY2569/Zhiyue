; 智阅 ZhiYue —— Windows 安装包（Inno Setup 6）
;
; 用法（在仓库根目录，Windows 上）：
;   1. flutter build windows --release
;   2. 把 OCR 模型放到 rust\models\ 后再构建一次（CMake 会把它装进 bundle）
;   3. "C:\Program Files (x86)\Inno Setup 6\ISCC.exe" packaging\ZhiYue.iss
;
; 产物：dist\ZhiYue-Setup-<version>.exe

#define AppName "智阅 ZhiYue"
#define AppVersion "1.0.0"
#define AppExe "rbwa.exe"

[Setup]
AppName={#AppName}
AppVersion={#AppVersion}
AppPublisher=ZhiYue
DefaultDirName={autopf}\ZhiYue
DefaultGroupName={#AppName}
DisableProgramGroupPage=yes
; The whole Release bundle (exe + rbwa_core.dll + pdfium.dll + data\ + models\)
; is self-contained, so install it verbatim.
OutputDir=..\dist
OutputBaseFilename=ZhiYue-Setup-{#AppVersion}
Compression=lzma2/max
SolidCompression=yes
WizardStyle=modern
ArchitecturesAllowed=x64
ArchitecturesInstallIn64BitMode=x64
PrivilegesRequired=admin
UninstallDisplayIcon={app}\{#AppExe}

; Inno Setup 6 只随附少数语言文件，简体中文（ChineseSimplified.isl）需要单独下载。
; 没有它时向导用默认英文界面——安装包本身的功能不受影响。
; 需要中文向导：把 ChineseSimplified.isl 放进 Inno 的 Languages 目录，再取消下一行注释。
; #include "compiler:Languages\ChineseSimplified.isl"

[Tasks]
Name: "desktopicon"; Description: "创建桌面快捷方式"; Flags: unchecked

[Files]
; recursesubdirs: data\flutter_assets 与 models\fast|high_precision 都是多级目录
Source: "..\build\windows\x64\runner\Release\*"; DestDir: "{app}"; Flags: recursesubdirs createallsubdirs ignoreversion

[Icons]
Name: "{group}\{#AppName}"; Filename: "{app}\{#AppExe}"
Name: "{autodesktop}\{#AppName}"; Filename: "{app}\{#AppExe}"; Tasks: desktopicon

[Run]
Filename: "{app}\{#AppExe}"; Description: "启动 {#AppName}"; Flags: nowait postinstall skipifsilent

[UninstallDelete]
; Everything under {app} is ours; the user's data lives in %APPDATA%\RBWA and is
; deliberately left alone so uninstalling never destroys a library.
Type: filesandordirs; Name: "{app}"
