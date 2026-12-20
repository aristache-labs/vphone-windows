; vphone-windows installer (NSIS 3). Build with installer\build.ps1, which makes the package
; folder first and passes SRC, VERSION and OUT.
;
; Installs for the current user only, so it needs no administrator rights. It does not contain
; iOS or any Apple file: the first start asks for the VM folder the user made themselves.

Unicode true
SetCompressor /SOLID lzma
SetCompressorDictSize 64
RequestExecutionLevel user

!ifndef VERSION
  !define VERSION "0.0.0"
!endif
!ifndef SRC
  !define SRC "..\dist\vphone-windows"
!endif
!ifndef OUT
  !define OUT "..\dist\vphone-windows-${VERSION}-setup.exe"
!endif

!define APP "vphone-windows"
!define UNKEY "Software\Microsoft\Windows\CurrentVersion\Uninstall\${APP}"
!define PS "$SYSDIR\WindowsPowerShell\v1.0\powershell.exe"
!define PSARGS "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File"

Name "${APP} ${VERSION}"
OutFile "${OUT}"
InstallDir "$LOCALAPPDATA\Programs\${APP}"
InstallDirRegKey HKCU "Software\${APP}" "InstallDir"
VIProductVersion "${VERSION}.0"
VIAddVersionKey "ProductName" "${APP}"
VIAddVersionKey "FileDescription" "${APP} installer"
VIAddVersionKey "FileVersion" "${VERSION}"
VIAddVersionKey "LegalCopyright" "MIT (launcher); QEMU and bundled libraries under their own licences"

!include "MUI2.nsh"
!include "FileFunc.nsh"
!define MUI_ICON "..\app\vphone.ico"
!define MUI_UNICON "..\app\vphone.ico"
!define MUI_ABORTWARNING
!define MUI_WELCOMEPAGE_TEXT "This installs the vphone-windows emulator: a QEMU build, the libraries it needs, and the launcher.$\r$\n$\r$\nIt does NOT include iOS. You make the phone image yourself from firmware Apple publishes (see the README), and point vphone-windows at that folder the first time you start it.$\r$\n$\r$\nThis is an early version. It works, and it is slow."
!insertmacro MUI_PAGE_WELCOME
!insertmacro MUI_PAGE_LICENSE "notice.txt"
!insertmacro MUI_PAGE_DIRECTORY
!insertmacro MUI_PAGE_INSTFILES
!define MUI_FINISHPAGE_SHOWREADME "$INSTDIR\README.txt"
!define MUI_FINISHPAGE_SHOWREADME_TEXT "Open the README (how to make the phone image)"
!insertmacro MUI_PAGE_FINISH
!insertmacro MUI_UNPAGE_CONFIRM
!insertmacro MUI_UNPAGE_INSTFILES
!insertmacro MUI_LANGUAGE "English"

Section "Install"
  ; A folder that holds other files and is not ours (for example D:\Tools, or a checkout of the
  ; sources) gets a subfolder: the clean-up below and the uninstaller remove bin, share, licenses
  ; and docs, and must not touch the user's own. Ours: it has uninstall.exe, it is where the last
  ; install went, or it holds files only we put there. The uninstallers of 0.5.8 and earlier left
  ; wsl-tools.txt and the transfer scripts behind without uninstall.exe.
  IfFileExists "$INSTDIR\uninstall.exe" ours 0
  IfFileExists "$INSTDIR\vphone.ps1" ours 0
  IfFileExists "$INSTDIR\wsl-tools.txt" ours 0
  IfFileExists "$INSTDIR\vphone-transfer.ps1" ours 0
  ReadRegStr $1 HKCU "Software\${APP}" "InstallDir"
  StrCmp $1 "$INSTDIR" ours 0
  ${DirState} "$INSTDIR" $0
  StrCmp $0 "1" 0 ours
  StrCpy $INSTDIR "$INSTDIR\${APP}"
  MessageBox MB_OK|MB_ICONINFORMATION "The folder you chose already holds other files. vphone-windows goes into a folder of its own inside it:$\r$\n$\r$\n$INSTDIR" /SD IDOK
  ours:
  SetOutPath "$INSTDIR"
  ; Clear the parts an older version may have left different files in.
  RMDir /r "$INSTDIR\bin"
  RMDir /r "$INSTDIR\share"
  RMDir /r "$INSTDIR\licenses"
  RMDir /r "$INSTDIR\docs"
  File /r "${SRC}\*"
  WriteUninstaller "$INSTDIR\uninstall.exe"

  CreateDirectory "$SMPROGRAMS\${APP}"
  CreateShortcut "$SMPROGRAMS\${APP}\${APP}.lnk" "${PS}" '${PSARGS} "$INSTDIR\vphone.ps1" -Gui' "$INSTDIR\vphone.ico" 0
  CreateShortcut "$SMPROGRAMS\${APP}\Phones.lnk" "${PS}" '${PSARGS} "$INSTDIR\vphone.ps1" -Gui -ChooseVM' "$INSTDIR\vphone.ico" 0
  CreateShortcut "$SMPROGRAMS\${APP}\${APP} (safe mode).lnk" "${PS}" '${PSARGS} "$INSTDIR\vphone.ps1" -Gui -Safe' "$INSTDIR\vphone.ico" 0
  Delete "$SMPROGRAMS\${APP}\Choose VM folder.lnk"
  CreateShortcut "$SMPROGRAMS\${APP}\README.lnk" "$INSTDIR\README.txt"
  CreateShortcut "$SMPROGRAMS\${APP}\Uninstall.lnk" "$INSTDIR\uninstall.exe"

  WriteRegStr HKCU "Software\${APP}" "InstallDir" "$INSTDIR"
  WriteRegStr HKCU "${UNKEY}" "DisplayName" "${APP}"
  WriteRegStr HKCU "${UNKEY}" "DisplayIcon" "$INSTDIR\vphone.ico"
  WriteRegStr HKCU "${UNKEY}" "DisplayVersion" "${VERSION}"
  WriteRegStr HKCU "${UNKEY}" "Publisher" "AtomSprout"
  WriteRegStr HKCU "${UNKEY}" "URLInfoAbout" "https://atomsprout.com/vphone-windows/"
  WriteRegStr HKCU "${UNKEY}" "InstallLocation" "$INSTDIR"
  WriteRegStr HKCU "${UNKEY}" "UninstallString" '"$INSTDIR\uninstall.exe"'
  WriteRegStr HKCU "${UNKEY}" "QuietUninstallString" '"$INSTDIR\uninstall.exe" /S'
  WriteRegDWORD HKCU "${UNKEY}" "NoModify" 1
  WriteRegDWORD HKCU "${UNKEY}" "NoRepair" 1
SectionEnd

Section "Uninstall"
  ; Remove only what the installer put there. The user's VM folder lives elsewhere and is
  ; never touched; neither is anything else they may have put in the install folder.
  RMDir /r "$INSTDIR\bin"
  RMDir /r "$INSTDIR\share"
  RMDir /r "$INSTDIR\licenses"
  RMDir /r "$INSTDIR\docs"
  Delete "$INSTDIR\vphone.cmd"
  Delete "$INSTDIR\vphone.ps1"
  Delete "$INSTDIR\vphone-make.ps1"
  Delete "$INSTDIR\vphone-devices.ps1"
  Delete "$INSTDIR\wsl-tools.txt"
  Delete "$INSTDIR\vphone-transfer.ps1"
  Delete "$INSTDIR\vphone-transfer-ui.ps1"
  Delete "$INSTDIR\vphone-ctl.ps1"
  Delete "$INSTDIR\vphone-window-control.cs"
  Delete "$INSTDIR\controls\Thumb stick and buttons.txt"
  Delete "$INSTDIR\controls\Drive.txt"
  RMDir "$INSTDIR\controls"
  Delete "$INSTDIR\frames\iphone-16\Black.png"
  Delete "$INSTDIR\frames\iphone-16\Red.png"
  Delete "$INSTDIR\frames\iphone-16\Pink.png"
  Delete "$INSTDIR\frames\iphone-16\Teal.png"
  Delete "$INSTDIR\frames\iphone-16\Ultramarine.png"
  Delete "$INSTDIR\frames\iphone-16\White.png"
  Delete "$INSTDIR\frames\iphone-16\CC0.txt"
  Delete "$INSTDIR\frames\iphone-16\SOURCE.txt"
  RMDir "$INSTDIR\frames\iphone-16"
  RMDir "$INSTDIR\frames"
  Delete "$INSTDIR\vphoned.py"
  Delete "$INSTDIR\vphone.ico"
  Delete "$INSTDIR\VERSION"
  Delete "$INSTDIR\LICENSE"
  Delete "$INSTDIR\README.txt"
  Delete "$INSTDIR\uninstall.exe"
  RMDir "$INSTDIR"
  RMDir /r "$SMPROGRAMS\${APP}"
  Delete "$APPDATA\${APP}\vm-folder.txt"
  Delete "$APPDATA\${APP}\phones.txt"
  Delete "$APPDATA\${APP}\making.txt"
  Delete "$APPDATA\${APP}\running.json"
  Delete "$APPDATA\${APP}\window.json"
  RMDir "$APPDATA\${APP}"
  DeleteRegKey HKCU "${UNKEY}"
  DeleteRegKey HKCU "Software\${APP}"
SectionEnd
