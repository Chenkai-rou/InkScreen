Unicode true
!include MUI2.nsh
!include LogicLib.nsh
!include x64.nsh
!include WinVer.nsh
!define UNKEY "Software\Microsoft\Windows\CurrentVersion\Uninstall\InkScreen"
!define MUI_ICON "InkScreen.ico"
!define MUI_UNICON "InkScreen.ico"
!define MUI_ABORTWARNING
Name "InkScreen 屏幕画笔"
OutFile "../../outputs/InkScreen-1.1-Windows-x64-Setup.exe"
InstallDir "$LOCALAPPDATA\Programs\InkScreen"
RequestExecutionLevel user
SetCompressor /SOLID lzma
VIProductVersion "1.1.0.0"
VIAddVersionKey /LANG=2052 "ProductName" "InkScreen"
VIAddVersionKey /LANG=2052 "FileDescription" "InkScreen 屏幕画笔安装程序"
VIAddVersionKey /LANG=2052 "FileVersion" "1.1.0.0"
VIAddVersionKey /LANG=2052 "LegalCopyright" "InkScreen 2026"
!define MUI_WELCOMEPAGE_TITLE "安装 InkScreen 屏幕画笔"
!define MUI_WELCOMEPAGE_TEXT "在当前显示器上直接标记，告诉 Codex 你要改哪里。$\r$\n$\r$\n安装程序将为当前用户添加画笔应用、桌面快捷方式和 Codex 读图工具。若正在升级，请先从系统托盘退出旧版。$\r$\n$\r$\n只有你开启共享时，本机读图工具才能获取可见屏幕和笔迹。InkScreen 不录音。"
!insertmacro MUI_PAGE_WELCOME
!insertmacro MUI_PAGE_INSTFILES
!define MUI_FINISHPAGE_TITLE "InkScreen 已安装"
!define MUI_FINISHPAGE_TEXT "请重启 Codex 以加载新工具。$\r$\n$\r$\n按 Ctrl + Alt + D 开始画圈，也可以单击系统托盘图标。共享期间对 Codex 说「看我刚圈的地方」。按 Esc 停止共享。"
!define MUI_FINISHPAGE_RUN "$INSTDIR\InkScreen.exe"
!define MUI_FINISHPAGE_RUN_PARAMETERS "--welcome"
!define MUI_FINISHPAGE_RUN_TEXT "打开 InkScreen"
!insertmacro MUI_PAGE_FINISH
!insertmacro MUI_UNPAGE_CONFIRM
!insertmacro MUI_UNPAGE_INSTFILES
!insertmacro MUI_LANGUAGE "SimpChinese"

Function .onInit
  ${IfNot} ${RunningX64}
    MessageBox MB_ICONSTOP "需要 64 位 Windows。"
    Abort
  ${EndIf}
  SetRegView 64
  ReadRegStr $0 HKLM "SOFTWARE\Microsoft\Windows NT\CurrentVersion" "CurrentBuildNumber"
  ${If} $0 < 19041
    MessageBox MB_ICONSTOP "需要 Windows 10 版本 2004 或更新版本。"
    Abort
  ${EndIf}
  ReadRegDWORD $1 HKLM "SOFTWARE\Microsoft\NET Framework Setup\NDP\v4\Full" "Release"
  ${If} $1 < 528040
    MessageBox MB_ICONSTOP ".NET Framework 4.8 未就绪，请通过 Windows Update 安装后再试。"
    Abort
  ${EndIf}
FunctionEnd

Section
  SetShellVarContext current
  SetRegView 64
  SetOutPath "$INSTDIR"
  SetOverwrite on
  File "build\InkScreen.exe"
  File "build\ink-reader.exe"
  File "SKILL.md"
  WriteUninstaller "$INSTDIR\Uninstall.exe"
  CreateDirectory "$SMPROGRAMS\InkScreen"
  CreateShortcut "$SMPROGRAMS\InkScreen\InkScreen.lnk" "$INSTDIR\InkScreen.exe"
  CreateShortcut "$SMPROGRAMS\InkScreen\卸载 InkScreen.lnk" "$INSTDIR\Uninstall.exe"
  CreateShortcut "$DESKTOP\InkScreen.lnk" "$INSTDIR\InkScreen.exe"
  WriteRegStr HKCU "${UNKEY}" "DisplayName" "InkScreen 屏幕画笔"
  WriteRegStr HKCU "${UNKEY}" "DisplayVersion" "1.1.0"
  WriteRegStr HKCU "${UNKEY}" "Publisher" "InkScreen"
  WriteRegStr HKCU "${UNKEY}" "DisplayIcon" "$INSTDIR\InkScreen.exe"
  WriteRegStr HKCU "${UNKEY}" "UninstallString" '"$INSTDIR\Uninstall.exe"'
  WriteRegDWORD HKCU "${UNKEY}" "NoModify" 1
  WriteRegDWORD HKCU "${UNKEY}" "NoRepair" 1
  DetailPrint "注册 Codex 读图工具…"
  ExecWait '"$INSTDIR\InkScreen.exe" --install' $0
SectionEnd

Section "Uninstall"
  SetShellVarContext current
  SetRegView 64
  IfFileExists "$INSTDIR\InkScreen.exe" 0 +2
  ExecWait '"$INSTDIR\InkScreen.exe" --remove' $0
  Delete "$DESKTOP\InkScreen.lnk"
  Delete "$SMPROGRAMS\InkScreen\InkScreen.lnk"
  Delete "$SMPROGRAMS\InkScreen\卸载 InkScreen.lnk"
  RMDir "$SMPROGRAMS\InkScreen"
  Delete "$INSTDIR\InkScreen.exe"
  Delete "$INSTDIR\ink-reader.exe"
  Delete "$INSTDIR\SKILL.md"
  Delete "$LOCALAPPDATA\InkScreen\pen.txt"
  RMDir "$LOCALAPPDATA\InkScreen"
  Delete "$INSTDIR\Uninstall.exe"
  RMDir "$INSTDIR"
  DeleteRegKey HKCU "${UNKEY}"
SectionEnd
