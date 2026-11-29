Unicode true
!include "MUI2.nsh"
!include "LogicLib.nsh"
!include "FileFunc.nsh"
!include "x64.nsh"

!define APP "Business War 2.0"
!define UNINSTALL_KEY "Software\Microsoft\Windows\CurrentVersion\Uninstall\BusinessWar2"

Name "${APP}"
OutFile "${OUTPUT_EXE}"
InstallDir "$LOCALAPPDATA\Programs\Business War\2.0"
RequestExecutionLevel user
SetCompressor /SOLID lzma

!define MUI_ICON "${APP_ICON}"
!define MUI_UNICON "${APP_ICON}"
!define MUI_ABORTWARNING
!insertmacro MUI_PAGE_WELCOME
!insertmacro MUI_PAGE_INSTFILES
!define MUI_FINISHPAGE_RUN "$INSTDIR\app\business_war.exe"
!define MUI_FINISHPAGE_RUN_TEXT "Lancer Business War 2.0"
!insertmacro MUI_PAGE_FINISH
!insertmacro MUI_UNPAGE_CONFIRM
!insertmacro MUI_UNPAGE_INSTFILES
!insertmacro MUI_LANGUAGE "French"

VIProductVersion "${PRODUCT_VERSION}"
VIAddVersionKey /LANG=${LANG_FRENCH} "ProductName" "${APP}"
VIAddVersionKey /LANG=${LANG_FRENCH} "FileDescription" "Installation de Business War 2.0 pour Windows x64"
VIAddVersionKey /LANG=${LANG_FRENCH} "FileVersion" "${PRODUCT_VERSION}"
VIAddVersionKey /LANG=${LANG_FRENCH} "ProductVersion" "${DISPLAY_VERSION}"

Var PortableMode

Function .onInit
    SetShellVarContext current
    ${IfNot} ${RunningX64}
        MessageBox MB_OK|MB_ICONSTOP "Cette version nécessite Windows 64 bits." /SD IDOK
        Abort
    ${EndIf}

    ${GetParameters} $0
    ClearErrors
    ${GetOptions} "$0" "/PORTABLE" $1
    StrCpy $PortableMode 0
    ${IfNot} ${Errors}
        StrCpy $PortableMode 1
    ${EndIf}

    IfFileExists "$INSTDIR\*.*" 0 ready
    IfFileExists "$INSTDIR\.business-war-nsis" ready
    MessageBox MB_OK|MB_ICONSTOP "Le dossier est déjà utilisé. L’installation a été arrêtée." /SD IDOK
    Abort
    ready:
FunctionEnd

Section "${APP}"
    SetOutPath "$INSTDIR\app"
    File /r "${APP_BUNDLE}\*"

    FileOpen $0 "$INSTDIR\.business-war-nsis" w
    ${If} $PortableMode == 1
        FileWrite $0 "portable"
    ${Else}
        FileWrite $0 "integrated"
    ${EndIf}
    FileClose $0

    WriteUninstaller "$INSTDIR\Uninstall.exe"
    ${If} $PortableMode == 0
        CreateShortcut "$SMPROGRAMS\${APP}.lnk" "$INSTDIR\app\business_war.exe"
        WriteRegStr HKCU "${UNINSTALL_KEY}" "DisplayName" "${APP}"
        WriteRegStr HKCU "${UNINSTALL_KEY}" "DisplayVersion" "${DISPLAY_VERSION}"
        WriteRegStr HKCU "${UNINSTALL_KEY}" "DisplayIcon" "$INSTDIR\app\business_war.exe"
        WriteRegStr HKCU "${UNINSTALL_KEY}" "InstallLocation" "$INSTDIR"
        WriteRegStr HKCU "${UNINSTALL_KEY}" "UninstallString" '$\"$INSTDIR\Uninstall.exe$\"'
        WriteRegDWORD HKCU "${UNINSTALL_KEY}" "NoModify" 1
        WriteRegDWORD HKCU "${UNINSTALL_KEY}" "NoRepair" 1
    ${EndIf}
SectionEnd

Section "Uninstall"
    SetShellVarContext current
    IfFileExists "$INSTDIR\.business-war-nsis" valid
    MessageBox MB_OK|MB_ICONSTOP "Ce dossier ne correspond pas à une installation de Business War." /SD IDOK
    Abort
    valid:
    FileOpen $0 "$INSTDIR\.business-war-nsis" r
    FileRead $0 $1
    FileClose $0
    ${If} $1 == "integrated"
        Delete "$SMPROGRAMS\${APP}.lnk"
        DeleteRegKey HKCU "${UNINSTALL_KEY}"
    ${EndIf}
    RMDir /r "$INSTDIR\app"
    Delete "$INSTDIR\.business-war-nsis"
    Delete "$INSTDIR\Uninstall.exe"
    RMDir "$INSTDIR"
SectionEnd
