Unicode true
RequestExecutionLevel user
!include "MUI2.nsh"
!include "x64.nsh"
!include "LogicLib.nsh"
!include "FileFunc.nsh"
!define APP "58做题家"
!define REG "Software\Microsoft\Windows\CurrentVersion\Uninstall\Study58"
Name "${APP}"
OutFile "${OUT}"
InstallDir "$LOCALAPPDATA\Programs\Study58"
BrandingText "58做题家   /   ${VERSION}"
SetCompressor /SOLID lzma
SetCompressorDictSize 32
ManifestDPIAware true
Icon "../Data/Study58.ico"
UninstallIcon "../Data/Study58.ico"
VIProductVersion "${VERSION}.0"
VIAddVersionKey /LANG=2052 "ProductName" "${APP}"
VIAddVersionKey /LANG=2052 "FileDescription" "${APP} 安装程序"
VIAddVersionKey /LANG=2052 "FileVersion" "${VERSION}"
VIAddVersionKey /LANG=2052 "LegalCopyright" "Study58"
!define MUI_ICON "../Data/Study58.ico"
!define MUI_UNICON "../Data/Study58.ico"
!define MUI_ABORTWARNING
!define MUI_WELCOMEPAGE_TITLE "安装 58做题家"
!define MUI_WELCOMEPAGE_TEXT "自习计时、课程日历和线上自习室。$\r$\n$\r$\n适用 Windows 11 x64，已包含运行库。仅为当前用户安装，并创建桌面及开始菜单快捷方式。$\r$\n$\r$\n安装前请在通知区域退出旧版。升级会保留本地课表和学习记录。"
!insertmacro MUI_PAGE_WELCOME
!insertmacro MUI_PAGE_INSTFILES
!define MUI_FINISHPAGE_RUN "$INSTDIR\Study58.exe"
!define MUI_FINISHPAGE_RUN_TEXT "打开 58做题家"
!insertmacro MUI_PAGE_FINISH
!insertmacro MUI_UNPAGE_CONFIRM
!insertmacro MUI_UNPAGE_INSTFILES
!insertmacro MUI_UNPAGE_FINISH
!insertmacro MUI_LANGUAGE "SimpChinese"

!macro CheckRunning
 System::Call 'kernel32::OpenMutexW(i 0x100000, i 0, w "Local\Study58Desktop") p.r0'
 ${If} $0 P<> 0
  System::Call 'kernel32::CloseHandle(p r0)'
  MessageBox MB_OK|MB_ICONEXCLAMATION "请先在任务栏通知区域右键点击 58做题家，选择“退出”后再运行此程序。" /SD IDOK
  Abort
 ${EndIf}
!macroend
Function .onInit
 ${IfNot} ${RunningX64}
   MessageBox MB_OK "需要 64 位 Windows。" /SD IDOK
   Abort
 ${EndIf}
 StrCpy $INSTDIR "$LOCALAPPDATA\Programs\Study58"
 ${GetParameters} $R0
 ${If} $R0 == "/STUDY58UPDATE"
   StrCpy $R1 100
   waitForExit:
     System::Call 'kernel32::OpenMutexW(i 0x100000, i 0, w "Local\Study58Desktop") p.r0'
     ${If} $0 P<> 0
       System::Call 'kernel32::CloseHandle(p r0)'
       Sleep 150
       IntOp $R1 $R1 - 1
       IntCmp $R1 0 doneWaiting doneWaiting waitForExit
     ${EndIf}
   doneWaiting:
 ${EndIf}
 !insertmacro CheckRunning
FunctionEnd
Function un.onInit
 !insertmacro CheckRunning
FunctionEnd
Section "安装"
 SetShellVarContext current
 SetRegView 64
 SetOutPath "$INSTDIR"
 File /r "${SRC}/*"
 WriteUninstaller "$INSTDIR\Uninstall.exe"
 CreateShortcut "$DESKTOP\58做题家.lnk" "$INSTDIR\Study58.exe"
 CreateShortcut "$SMPROGRAMS\58做题家.lnk" "$INSTDIR\Study58.exe"
 WriteRegStr HKCU "${REG}" "DisplayName" "${APP}"
 WriteRegStr HKCU "${REG}" "DisplayVersion" "${VERSION}"
 WriteRegStr HKCU "${REG}" "DisplayIcon" "$INSTDIR\Study58.exe"
 WriteRegStr HKCU "${REG}" "InstallLocation" "$INSTDIR"
 WriteRegStr HKCU "${REG}" "UninstallString" '"$INSTDIR\Uninstall.exe"'
 WriteRegDWORD HKCU "${REG}" "NoModify" 1
 WriteRegDWORD HKCU "${REG}" "NoRepair" 1
 ${GetSize} "$INSTDIR" "/S=0K" $0 $1 $2
 WriteRegDWORD HKCU "${REG}" "EstimatedSize" "$0"
SectionEnd
Section "Uninstall"
 SetShellVarContext current
 SetRegView 64
 Delete "$DESKTOP\58做题家.lnk"
 Delete "$SMPROGRAMS\58做题家.lnk"
 Delete "$SMSTARTUP\58做题家.lnk"
 !include "${REMOVE_LIST}"
 Delete "$INSTDIR\Uninstall.exe"
 RMDir "$INSTDIR"
 DeleteRegKey HKCU "${REG}"
SectionEnd
