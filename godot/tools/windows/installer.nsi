; Instalador de Escuadrón Gaviota. No pide administrador: instala solo para el usuario.
; makensis -INPUTCHARSET UTF8 -DVERSION=0.6.0 -DSRC=<carpeta con el .exe> -DOUT=<Setup.exe> installer.nsi
Unicode true
!include "MUI2.nsh"
!define APP "Escuadrón Gaviota"
!define EXE "EscuadronGaviota.exe"
!define UNKEY "Software\Microsoft\Windows\CurrentVersion\Uninstall\EscuadronGaviota"
!define GPUKEY "Software\Microsoft\DirectX\UserGpuPreferences"

Name "${APP}"
OutFile "${OUT}"
RequestExecutionLevel user
InstallDir "$LOCALAPPDATA\Programs\EscuadronGaviota"
InstallDirRegKey HKCU "${UNKEY}" "InstallLocation"
SetCompressor /SOLID lzma
VIProductVersion "${VERSION}.0"
VIAddVersionKey /LANG=0 "ProductName" "${APP}"
VIAddVersionKey /LANG=0 "CompanyName" "GanaDev Games"
VIAddVersionKey /LANG=0 "FileDescription" "Instalador de ${APP}"
VIAddVersionKey /LANG=0 "FileVersion" "${VERSION}"
VIAddVersionKey /LANG=0 "LegalCopyright" "GanaDev Games"

!define MUI_ICON "gaviota.ico"
!define MUI_UNICON "gaviota.ico"
!define MUI_FINISHPAGE_RUN "$INSTDIR\${EXE}"
!define MUI_FINISHPAGE_RUN_TEXT "Jugar ahora"
!insertmacro MUI_PAGE_DIRECTORY
!insertmacro MUI_PAGE_INSTFILES
!insertmacro MUI_PAGE_FINISH
!insertmacro MUI_UNPAGE_CONFIRM
!insertmacro MUI_UNPAGE_INSTFILES
!insertmacro MUI_LANGUAGE "Spanish"

; Con el juego abierto Windows bloquea el .exe: se avisa en vez de dejarlo a medias.
!macro CheckClosed UN
Function ${UN}CheckClosed
  retry:
  IfFileExists "$INSTDIR\${EXE}" 0 done
  ClearErrors
  FileOpen $0 "$INSTDIR\${EXE}" a
  IfErrors 0 free
  MessageBox MB_RETRYCANCEL|MB_ICONEXCLAMATION "Cierra ${APP} para continuar." /SD IDCANCEL IDRETRY retry
  SetErrorLevel 2
  Quit
  free:
  FileClose $0
  done:
FunctionEnd
!macroend
!insertmacro CheckClosed ""
!insertmacro CheckClosed "un."

Section
  Call CheckClosed
  SetOutPath "$INSTDIR"
  File /r "${SRC}/*.*"
  WriteUninstaller "$INSTDIR\Desinstalar.exe"
  CreateShortcut "$SMPROGRAMS\${APP}.lnk" "$INSTDIR\${EXE}"
  CreateShortcut "$DESKTOP\${APP}.lnk" "$INSTDIR\${EXE}"
  ; Equipos con dos GPU: Windows usa la de alto rendimiento. Se respeta lo que el usuario ya eligió.
  ReadRegStr $0 HKCU "${GPUKEY}" "$INSTDIR\${EXE}"
  StrCmp $0 "" 0 +2
  WriteRegStr HKCU "${GPUKEY}" "$INSTDIR\${EXE}" "GpuPreference=2;"
  WriteRegStr HKCU "${UNKEY}" "DisplayName" "${APP}"
  WriteRegStr HKCU "${UNKEY}" "DisplayVersion" "${VERSION}"
  WriteRegStr HKCU "${UNKEY}" "Publisher" "GanaDev Games"
  WriteRegStr HKCU "${UNKEY}" "DisplayIcon" "$INSTDIR\${EXE}"
  WriteRegStr HKCU "${UNKEY}" "InstallLocation" "$INSTDIR"
  WriteRegStr HKCU "${UNKEY}" "UninstallString" '"$INSTDIR\Desinstalar.exe"'
  WriteRegStr HKCU "${UNKEY}" "QuietUninstallString" '"$INSTDIR\Desinstalar.exe" /S'
  WriteRegDWORD HKCU "${UNKEY}" "NoModify" 1
  WriteRegDWORD HKCU "${UNKEY}" "NoRepair" 1
  SectionGetSize 0 $0
  WriteRegDWORD HKCU "${UNKEY}" "EstimatedSize" $0
SectionEnd

; Borra solo lo instalado. Récords y ajustes (%APPDATA%\Godot\app_userdata) se conservan.
Section "Uninstall"
  Call un.CheckClosed
  Delete "$INSTDIR\${EXE}"
  Delete "$INSTDIR\libwebrtc_native*.dll"
  Delete "$INSTDIR\LEEME_MULTIJUGADOR.md"
  Delete "$INSTDIR\Desinstalar.exe"
  RMDir "$INSTDIR"
  Delete "$SMPROGRAMS\${APP}.lnk"
  Delete "$DESKTOP\${APP}.lnk"
  DeleteRegValue HKCU "${GPUKEY}" "$INSTDIR\${EXE}"
  DeleteRegKey HKCU "${UNKEY}"
SectionEnd
