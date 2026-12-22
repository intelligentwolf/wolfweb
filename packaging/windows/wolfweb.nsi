; WolfWeb Windows Installer (NSIS 3+)
; Copyright (c) 2026 IntelligentWolf Ltd

Unicode true
SetOverwrite on
SetCompress auto
SetCompressor /solid lzma
RequestExecutionLevel admin
ManifestDPIAware true

!ifndef VERSION
  !error "VERSION must be defined"
!endif
!ifndef VI_VERSION
  !error "VI_VERSION must be defined (4-part numeric X.Y.Z.0)"
!endif
!ifndef STAGE_DIR
  !error "STAGE_DIR must be defined"
!endif
!ifndef ICON_PATH
  !error "ICON_PATH must be defined"
!endif
!ifndef OUT_FILE
  !error "OUT_FILE must be defined"
!endif
!ifndef LICENSE_PATH
  !error "LICENSE_PATH must be defined"
!endif

!define APP_NAME "WolfWeb"
!define PUBLISHER "IntelligentWolf Ltd"
!define WEBSITE_URL "https://intelligentwolf.com/wolfweb"
!define APP_DESC "A fast, private web browser that runs Chrome extensions"
!define PROG_ID "WolfWebHTML"
!define UNINSTALL_REG_KEY "Software\Microsoft\Windows\CurrentVersion\Uninstall\WolfWeb"
!define APP_REG_KEY "Software\IntelligentWolf Ltd\WolfWeb"
!define APP_PATHS_KEY "Software\Microsoft\Windows\CurrentVersion\App Paths\wolfweb.exe"
!define CLIENT_REG_KEY "Software\Clients\StartMenuInternet\WolfWeb"
!define CLASSES_REG_KEY "Software\Classes\${PROG_ID}"

Name "${APP_NAME} ${VERSION}"
OutFile "${OUT_FILE}"
; Stable install directory (no version suffix) so upgrades replace the previous release in place.
InstallDir "$PROGRAMFILES64\WolfWeb"
InstallDirRegKey HKLM "${APP_REG_KEY}" "InstallDir"
BrandingText "IntelligentWolf Ltd"
ShowInstDetails show
ShowUnInstDetails show

VIProductVersion "${VI_VERSION}"
VIFileVersion "${VI_VERSION}"
VIAddVersionKey /LANG=1033 "ProductName" "${APP_NAME}"
VIAddVersionKey /LANG=1033 "CompanyName" "${PUBLISHER}"
VIAddVersionKey /LANG=1033 "FileDescription" "WolfWeb Setup"
VIAddVersionKey /LANG=1033 "FileVersion" "${VERSION}"
VIAddVersionKey /LANG=1033 "ProductVersion" "${VERSION}"
VIAddVersionKey /LANG=1033 "LegalCopyright" "Copyright (c) IntelligentWolf Ltd"

!include "MUI2.nsh"
!include "FileFunc.nsh"
!include "LogicLib.nsh"

!define MUI_ABORTWARNING
!define MUI_ICON "${ICON_PATH}"
!define MUI_UNICON "${ICON_PATH}"
!define MUI_FINISHPAGE_RUN "$INSTDIR\wolfweb.exe"
!define MUI_FINISHPAGE_RUN_TEXT "Launch WolfWeb"
!define MUI_FINISHPAGE_LINK "Visit intelligentwolf.com/wolfweb"
!define MUI_FINISHPAGE_LINK_LOCATION "${WEBSITE_URL}"

!insertmacro MUI_PAGE_WELCOME
!insertmacro MUI_PAGE_LICENSE "${LICENSE_PATH}"
!insertmacro MUI_PAGE_COMPONENTS
!insertmacro MUI_PAGE_DIRECTORY
!insertmacro MUI_PAGE_INSTFILES
!insertmacro MUI_PAGE_FINISH

!insertmacro MUI_UNPAGE_CONFIRM
!insertmacro MUI_UNPAGE_INSTFILES

!insertmacro MUI_LANGUAGE "English"

Function .onInit
  SetRegView 64
FunctionEnd

Function un.onInit
  SetRegView 64
FunctionEnd

Section "WolfWeb Browser (required)" SecCore
  SectionIn RO
  SetShellVarContext all
  SetRegView 64
  SetOutPath "$INSTDIR"

  File /r "${STAGE_DIR}\*"
  WriteUninstaller "$INSTDIR\Uninstall.exe"

  CreateDirectory "$SMPROGRAMS\WolfWeb"
  CreateShortcut "$SMPROGRAMS\WolfWeb\WolfWeb.lnk" "$INSTDIR\wolfweb.exe" "" "$INSTDIR\wolfweb.exe" 0
  CreateShortcut "$SMPROGRAMS\WolfWeb\Uninstall WolfWeb.lnk" "$INSTDIR\Uninstall.exe" "" "$INSTDIR\wolfweb.ico" 0

  WriteRegStr HKLM "${APP_REG_KEY}" "InstallDir" "$INSTDIR"
  WriteRegStr HKLM "${APP_REG_KEY}" "Version" "${VERSION}"

  ${GetSize} "$INSTDIR" "/S=0K" $0 $1 $2
  IntFmt $0 "0x%08X" $0

  WriteRegStr HKLM "${UNINSTALL_REG_KEY}" "DisplayName" "${APP_NAME}"
  WriteRegStr HKLM "${UNINSTALL_REG_KEY}" "DisplayVersion" "${VERSION}"
  WriteRegStr HKLM "${UNINSTALL_REG_KEY}" "Publisher" "${PUBLISHER}"
  WriteRegStr HKLM "${UNINSTALL_REG_KEY}" "DisplayIcon" "$INSTDIR\wolfweb.exe,0"
  WriteRegStr HKLM "${UNINSTALL_REG_KEY}" "URLInfoAbout" "${WEBSITE_URL}"
  WriteRegStr HKLM "${UNINSTALL_REG_KEY}" "InstallLocation" "$INSTDIR"
  WriteRegStr HKLM "${UNINSTALL_REG_KEY}" "UninstallString" '"$INSTDIR\Uninstall.exe"'
  WriteRegStr HKLM "${UNINSTALL_REG_KEY}" "QuietUninstallString" '"$INSTDIR\Uninstall.exe" /S'
  WriteRegDWORD HKLM "${UNINSTALL_REG_KEY}" "NoModify" 1
  WriteRegDWORD HKLM "${UNINSTALL_REG_KEY}" "NoRepair" 1
  WriteRegDWORD HKLM "${UNINSTALL_REG_KEY}" "EstimatedSize" "$0"

  WriteRegStr HKLM "${APP_PATHS_KEY}" "" "$INSTDIR\wolfweb.exe"
  WriteRegStr HKLM "${APP_PATHS_KEY}" "Path" "$INSTDIR"

  ; Register WolfWeb as a system-wide web browser matching src/default_browser.rs (ProgId/App/file types).
  WriteRegStr HKLM "${CLASSES_REG_KEY}" "" "WolfWeb HTML Document"
  WriteRegStr HKLM "${CLASSES_REG_KEY}\DefaultIcon" "" "$INSTDIR\wolfweb.exe,0"
  WriteRegStr HKLM "${CLASSES_REG_KEY}\shell\open\command" "" '"$INSTDIR\wolfweb.exe" "%1"'

  WriteRegStr HKLM "${CLIENT_REG_KEY}" "" "${APP_NAME}"
  WriteRegStr HKLM "${CLIENT_REG_KEY}\DefaultIcon" "" "$INSTDIR\wolfweb.exe,0"
  WriteRegStr HKLM "${CLIENT_REG_KEY}\shell\open\command" "" '"$INSTDIR\wolfweb.exe"'
  WriteRegDWORD HKLM "${CLIENT_REG_KEY}\InstallInfo" "IconsVisible" 1
  WriteRegStr HKLM "${CLIENT_REG_KEY}\InstallInfo" "HideIconsCommand" '"$INSTDIR\wolfweb.exe"'
  WriteRegStr HKLM "${CLIENT_REG_KEY}\InstallInfo" "ShowIconsCommand" '"$INSTDIR\wolfweb.exe"'
  WriteRegStr HKLM "${CLIENT_REG_KEY}\InstallInfo" "ReinstallCommand" '"$INSTDIR\wolfweb.exe"'

  WriteRegStr HKLM "${CLIENT_REG_KEY}\Capabilities" "ApplicationName" "${APP_NAME}"
  WriteRegStr HKLM "${CLIENT_REG_KEY}\Capabilities" "ApplicationDescription" "${APP_DESC}"
  WriteRegStr HKLM "${CLIENT_REG_KEY}\Capabilities" "ApplicationIcon" "$INSTDIR\wolfweb.exe,0"
  WriteRegStr HKLM "${CLIENT_REG_KEY}\Capabilities\Startmenu" "StartMenuInternet" "${APP_NAME}"

  WriteRegStr HKLM "${CLIENT_REG_KEY}\Capabilities\FileAssociations" ".htm" "${PROG_ID}"
  WriteRegStr HKLM "${CLIENT_REG_KEY}\Capabilities\FileAssociations" ".html" "${PROG_ID}"
  WriteRegStr HKLM "${CLIENT_REG_KEY}\Capabilities\FileAssociations" ".mhtml" "${PROG_ID}"
  WriteRegStr HKLM "${CLIENT_REG_KEY}\Capabilities\FileAssociations" ".shtml" "${PROG_ID}"
  WriteRegStr HKLM "${CLIENT_REG_KEY}\Capabilities\FileAssociations" ".svg" "${PROG_ID}"
  WriteRegStr HKLM "${CLIENT_REG_KEY}\Capabilities\FileAssociations" ".xht" "${PROG_ID}"
  WriteRegStr HKLM "${CLIENT_REG_KEY}\Capabilities\FileAssociations" ".xhtml" "${PROG_ID}"
  WriteRegStr HKLM "${CLIENT_REG_KEY}\Capabilities\FileAssociations" ".webp" "${PROG_ID}"

  WriteRegStr HKLM "${CLIENT_REG_KEY}\Capabilities\URLAssociations" "http" "${PROG_ID}"
  WriteRegStr HKLM "${CLIENT_REG_KEY}\Capabilities\URLAssociations" "https" "${PROG_ID}"

  WriteRegStr HKLM "Software\RegisteredApplications" "${APP_NAME}" "${CLIENT_REG_KEY}\Capabilities"
  System::Call 'shell32::SHChangeNotify(i 0x08000000, i 0, i 0, i 0)'
SectionEnd

Section "Create Desktop shortcut" SecDesktop
  SetShellVarContext all
  CreateShortcut "$DESKTOP\WolfWeb.lnk" "$INSTDIR\wolfweb.exe" "" "$INSTDIR\wolfweb.exe" 0
SectionEnd

!insertmacro MUI_FUNCTION_DESCRIPTION_BEGIN
  !insertmacro MUI_DESCRIPTION_TEXT ${SecCore} "Install WolfWeb, the Chromium runtime, built-in extension, and Default Apps browser registration."
  !insertmacro MUI_DESCRIPTION_TEXT ${SecDesktop} "Create a WolfWeb shortcut on the Desktop."
!insertmacro MUI_FUNCTION_DESCRIPTION_END

Section "Uninstall"
  SetShellVarContext all
  SetRegView 64

  DeleteRegValue HKLM "Software\RegisteredApplications" "${APP_NAME}"
  DeleteRegKey HKLM "${CLIENT_REG_KEY}"
  DeleteRegKey HKLM "${CLASSES_REG_KEY}"
  DeleteRegKey HKLM "${APP_PATHS_KEY}"
  DeleteRegKey HKLM "${UNINSTALL_REG_KEY}"
  DeleteRegKey HKLM "${APP_REG_KEY}"
  DeleteRegKey /ifempty HKLM "Software\IntelligentWolf Ltd"
  System::Call 'shell32::SHChangeNotify(i 0x08000000, i 0, i 0, i 0)'

  Delete "$DESKTOP\WolfWeb.lnk"
  RMDir /r "$SMPROGRAMS\WolfWeb"

  ; Guard against deleting a root/system directory if $INSTDIR was overridden unsafely.
  StrLen $0 "$INSTDIR"
  ${If} $0 >= 10
  ${AndIf} $INSTDIR != $PROGRAMFILES64
  ${AndIf} $INSTDIR != $PROGRAMFILES
  ${AndIf} $INSTDIR != $WINDIR
  ${AndIf} $INSTDIR != $SYSDIR
    RMDir /r "$INSTDIR"
  ${EndIf}
SectionEnd
