#Requires AutoHotkey v2.0
#SingleInstance Force
#Warn All
; VarUnset отключён: Updater.ahk подключается через #Include *i, и при самом
; первом запуске (до бутстрапа) файла ещё нет — парсер ложно считает
; CheckAllUpdates и др. необъявленными переменными. Остальные предупреждения
; (LocalSameAsGlobal, Unreachable, Unused и т.д.) продолжают работать.
#Warn VarUnset, Off
SetTitleMatchMode(2)

; --- DPI AWARENESS ---
try DllCall("SetProcessDpiAwarenessContext", "Ptr", -4)

; --- АВТО-ЭЛЕВАЦИЯ ---
if !A_IsAdmin {
    try {
        Run('*RunAs "' A_ScriptFullPath '"')
        ExitApp()
    } catch {
        MsgBox("Для корректной работы лаунчеру нужны права администратора.`n`nЗапуск отменён.", "NOVA RP — Ошибка", "Icon!")
        ExitApp()
    }
}

; ============================================================
;  ЗАЩИТА ОТ СИСТЕМНЫХ ПАПОК
; ============================================================
if (A_ScriptDir = A_WinDir "\System32" || A_ScriptDir = A_WinDir "\SysWOW64" || InStr(A_ScriptDir, A_WinDir "\System32\")) {
    MsgBox("Лаунчер запущен из системной папки!`n`nПереместите папку с лаунчером в обычное место.", "NOVA RP - Ошибка", "Icon!")
    ExitApp()
}

; ============================================================
;  БУТСТРАП: ПРОВЕРКА И СКАЧИВАНИЕ UPDATER.AHK
; ============================================================
global UPDATER_URL := "https://raw.githubusercontent.com/Greshnik32/NOVA_RP_Rabota/refs/heads/Full/Updater.ahk"
global UpdaterPath := A_ScriptDir "\Updater.ahk"

if !FileExist(UpdaterPath) {
    MsgBox("Файл Updater.ahk не найден.`nСейчас будет скачана актуальная версия...", "NOVA RP", "Icon!")
    
    try RunWait('curl.exe -fsSL -o "' UpdaterPath '" "' UPDATER_URL '"', , "Hide")
    
    if FileExist(UpdaterPath) {
        Reload()
        ExitApp()
    }
    
    MsgBox("Не удалось скачать Updater.ahk.`nПроверьте подключение к интернету.", "Ошибка", "Icon!")
    ExitApp()
}

; --- ПОДКЛЮЧЕНИЕ МОДУЛЯ ОБНОВЛЕНИЙ ---
#Include *i Updater.ahk

global LAUNCHER_VERSION := "3.0"
global CAPTCHA_VERSION  := "1.3.3"
global LAUNCHER_UPDATE_URL := "https://raw.githubusercontent.com/Greshnik32/N_RP_Rabota/refs/heads/Full/updates.txt"
global CAPTCHA_WINDOW_TITLE := "Решатель капчи"

global TESSERACT_PACK_URL   := "https://github.com/Greshnik32/N_RP_Rabota/releases/download/Tesseract-CaptchaSolver/Tesseract-OCR.zip"
global CAPTCHA_SOLVER_URL   := "https://github.com/Greshnik32/N_RP_Rabota/releases/download/Tesseract-CaptchaSolver/CaptchaSolver.exe"
global CAPTCHA_SOLVER_PATH  := A_ScriptDir "\CaptchaSolver.exe"

global WorksDir          := A_ScriptDir "\works"
global BackupDir         := WorksDir "\backup"
global LauncherBackupDir := A_ScriptDir "\backup"
global StateFile         := A_ScriptDir "\launcher_state.ini"
global LogFile           := A_ScriptDir "\launcher.log"

; Читаем актуальную версию капчи из launcher_state.ini.
; Updater.ahk может писать её в [captcha] или в [CaptchaSolver] — пробуем обе.
; Имя _capVer с подчёркиванием, чтобы не создавать глобальную v —
; в Updater.ahk есть локальная v, и #Warn All ругался на совпадение имён.
try {
    _capVer := IniRead(StateFile, "captcha", "version", "")
    if (_capVer = "")
        _capVer := IniRead(StateFile, "CaptchaSolver", "version", "")
    if (_capVer != "")
        CAPTCHA_VERSION := _capVer
}

if !DirExist(WorksDir) {
    DirCreate(WorksDir)
}
if !DirExist(WorksDir "\lib") {
    DirCreate(WorksDir "\lib")
}
if !DirExist(BackupDir) {
    DirCreate(BackupDir)
}
if !DirExist(LauncherBackupDir) {
    DirCreate(LauncherBackupDir)
}

RotateLog()
LogMsg("=== Лаунчер запущен (v" LAUNCHER_VERSION ") ===")

; ============================================================
;  ГЛОБАЛЬНЫЙ TRY/CATCH
; ============================================================
OnError(GlobalErrorHandler)
GlobalErrorHandler(err, mode) {
    global LogFile
    try FileAppend(FormatTime(A_Now, "yyyy-MM-dd HH:mm:ss") " | CRITICAL ERROR: " err.Message "`nStack: " err.Stack "`n", LogFile, "UTF-8")
    
    if InStr(err.Message, "destroyed") || InStr(err.Message, "не является объектом")
        return true
        
    MsgBox("Произошла критическая ошибка:`n" err.Message "`n`nСтрока: " err.Line "`n`nПодробности в launcher.log", "NOVA RP - Ошибка", "Icon!")
    ExitApp()
    return true
}

try RegWrite(10000, "REG_DWORD", "HKCU\Control Panel\Desktop", "LowLevelHooksTimeout")

; --- ГЛОБАЛЬНЫЕ ПЕРЕМЕННЫЕ ---
global MyGui := "", StatusText := "", HeaderStatus := "", UpdBtn := ""
global g_WorkCtrls       := []
global g_WatchingWindow  := ""
global g_PulsePhase      := 0
global g_LastWorksCount  := -1
global g_RebuildPending  := false
global g_UpdateCenterOpen := false
global g_SpinnerActive   := false
global g_Bitmaps         := []
global g_TessJob         := 0
global g_TessProgressGui := ""
global g_SystemIssueCount := -1
global g_CurrentHotkey   := IniRead(StateFile, "settings", "hotkey", "^!n")

; --- ПАЛИТРА ---
global CLR_BG        := "101216"
global CLR_CARD      := "1A1D23"
global CLR_CARD_HOV  := "262A32"
global CLR_GOLD      := "E8B339"
global CLR_GOLD_DIM  := "8C6B1E"
global CLR_TEXT      := "E8E8EC"
global CLR_TEXT_DIM  := "7A7A85"
global CLR_GREEN     := "5EE07C"
global CLR_RED       := "E06060"
global CLR_ICON_BG   := "2E2410"

global FONT_MAIN := "Segoe UI"
if InStr(A_OSVersion, "WIN_11") {
    FONT_MAIN := "Segoe UI Variable Display"
}

; ============================================================
;  ИНИЦИАЛИЗАЦИЯ
;  initErr вместо e — чтобы не было superglobal-конфликта с Updater.ahk.
; ============================================================
try {
    EnsureCommonLib()
    EnsureBgImage()

    SetupTray()
    BuildLauncher()
    OnExit(CleanExit)
    ApplyHotkey()

    SetTimer(UpdateRunningDots, 1000)
    SetTimer(PulseTick, 120)
    SetTimer(HoverTick, 250)
    SetTimer(WatchWorksFolder, 2000)
    SetTimer(RefreshHeaderStatus, 5000)
    SetTimer(() => CheckAllUpdates(true), -1500)
    SetTimer(() => EnsureTesseract(), -5000)
    SetTimer(() => EnsureCaptchaSolver(), -7000)

    if (IniRead(StateFile, "captcha", "autostart", "0") = "1") {
        SetTimer(() => OpenCaptchaSolver(), -2000)
    }
} catch as initErr {
    MsgBox("Ошибка при инициализации лаунчера: " initErr.Message, "NOVA RP", "Icon!")
    ExitApp()
}

; ============================================================
;  ХОТКЕИ
; ============================================================
ApplyHotkey() {
    global g_CurrentHotkey
    try Hotkey(g_CurrentHotkey, "Off")
    try Hotkey(g_CurrentHotkey, ToggleLauncher)
}

CleanExit(*) {
    global g_TessProgressGui
    if IsObject(g_TessProgressGui) {
        try g_TessProgressGui.Destroy()
    }
    A_IconHidden := true
    FreeTrackedBitmaps()
}

TrackBitmap(hbm) {
    global g_Bitmaps
    g_Bitmaps.Push(hbm)
    return hbm
}

FreeTrackedBitmaps() {
    global g_Bitmaps
    for hbm in g_Bitmaps {
        try DllCall("DeleteObject", "Ptr", hbm)
    }
    g_Bitmaps := []
}

LogMsg(msg) {
    global LogFile
    try FileAppend(FormatTime(A_Now, "yyyy-MM-dd HH:mm:ss") " | " msg "`n", LogFile, "UTF-8")
}

RotateLog() {
    global LogFile
    try {
        if FileExist(LogFile) {
            if (FileGetSize(LogFile) > 1048576) {
                bak := LogFile ".1"
                if FileExist(bak)
                    try FileDelete(bak)
                try FileMove(LogFile, bak)
            }
        }
    }
}

TryDeleteLog() {
    global LogFile
    try FileDelete(LogFile)
}

SetAcrylic(hwnd) {
    try DllCall("dwmapi\DwmSetWindowAttribute", "Ptr", hwnd, "UInt", 38, "Int*", 2, "UInt", 4)
    try DllCall("dwmapi\DwmSetWindowAttribute", "Ptr", hwnd, "UInt", 20, "Int*", 1, "UInt", 4)
}

ShowToast(title, text, type := "info") {
    global CLR_CARD, CLR_RED, CLR_GREEN, CLR_GOLD, CLR_TEXT, FONT_MAIN

    tGui := Gui("+AlwaysOnTop +ToolWindow -Caption +E0x20", "Toast")
    tGui.BackColor := CLR_CARD

    color := (type = "error") ? CLR_RED : (type = "success" ? CLR_GREEN : CLR_GOLD)

    tGui.Add("Text", "x0 y0 w380 h2 Background" color, "")
    titleCtrl := tGui.Add("Text", "x15 y12 w350 c" color " BackgroundTrans", title)
    titleCtrl.SetFont("s10 Bold", FONT_MAIN)
    textCtrl := tGui.Add("Text", "x15 y38 w350 h70 c" CLR_TEXT " BackgroundTrans +Wrap", text)
    textCtrl.SetFont("s9", FONT_MAIN)

    tGui.Show("w380 h130 NoActivate")
    
    try {
        CoordMode("Mouse", "Screen")
        R := 0
        B := 0
        MonitorGetWorkArea(1, , , &R, &B)
        if (R > 0 && B > 0)
            tGui.Move(R - 400, B - 150)
        else
            tGui.Move(100, 100)
    } catch {
        tGui.Move(100, 100)
    }
    
    SetTimer(() => tGui.Destroy(), -5000)
}

; ============================================================
;  TESSERACT-OCR
; ============================================================
HasTesseract() {
    candidates := [
        A_ScriptDir "\Tesseract-OCR",
        A_ScriptDir,
        "C:\Program Files\Tesseract-OCR",
        "C:\Program Files (x86)\Tesseract-OCR"
    ]
    for d in candidates {
        try {
            if (FileExist(d "\tesseract.exe") && FileExist(d "\tessdata\rus.traineddata"))
                return true
        }
    }
    return false
}

EnsureTesseract() {
    global TESSERACT_PACK_URL, g_TessJob, LogFile

    logTess(msg) {
        global LogFile
        try FileAppend(FormatTime(A_Now, "yyyy-MM-dd HH:mm:ss") " | " msg "`n", LogFile, "UTF-8")
    }

    if (TESSERACT_PACK_URL = "") {
        logTess("Tesseract-OCR: URL не задан (Lite) — пропуск")
        return
    }
    if (HasTesseract()) {
        logTess("Tesseract-OCR: уже установлен")
        return
    }

    for d in [A_ScriptDir "\Tesseract-OCR", A_ScriptDir, "C:\Program Files\Tesseract-OCR", "C:\Program Files (x86)\Tesseract-OCR"] {
        if (FileExist(d "\tesseract.exe") && !FileExist(d "\essdata\rus.traineddata")) {
            logTess("Tesseract-OCR: найден " d "\tesseract.exe, но НЕТ tessdata\rus.traineddata")
            ShowToast("Tesseract-OCR", "Найден tesseract.exe в:`n" d "`n`nНо нет файла tessdata\rus.traineddata.`nЛаунчер скачает полный пакет.", "info")
            break
        }
    }

    if (IsObject(g_TessJob)) {
        return
    }

    logTess("Tesseract-OCR: запуск загрузки → " TESSERACT_PACK_URL)
    ShowTessProgress("Скачивание Tesseract-OCR (~30 МБ)...`nЭто займёт 1–3 минуты.")

    zipPath := A_Temp "\Tesseract-OCR.zip"
    try FileDelete(zipPath)

    try {
        pid := Run('curl.exe -fsSL --max-time 300 -o "' zipPath '" "' TESSERACT_PACK_URL '"', , "Hide")
        if !IsNumber(pid) || Integer(pid) <= 0 {
            logTess("Tesseract-OCR: curl не запустился")
            CloseTessProgress()
            ShowToast("Ошибка", "Не удалось запустить загрузку Tesseract", "error")
            return
        }
        g_TessJob := {pid: Integer(pid), zipPath: zipPath}
    } catch as e {
        logTess("Tesseract-OCR: " e.Message)
        CloseTessProgress()
        ShowToast("Ошибка", "Не удалось запустить загрузку Tesseract", "error")
        return
    }

    SetTimer(PollTessJob, 500)
}

; ============================================================
;  CAPTCHA SOLVER (скачивание и обновление с GitHub Releases)
; ============================================================
EnsureCaptchaSolver() {
    global CAPTCHA_SOLVER_URL, CAPTCHA_SOLVER_PATH, CAPTCHA_VERSION, StateFile

    ; Желаемая версия: пробуем [captcha] version, потом [CaptchaSolver] version,
    ; иначе — встроенная константа CAPTCHA_VERSION.
    desired := CAPTCHA_VERSION
    if (desired = "")
        desired := "0.0.0"
    try {
        iniVer := IniRead(StateFile, "captcha", "version", "")
        if (iniVer = "")
            iniVer := IniRead(StateFile, "CaptchaSolver", "version", "")
        if (iniVer != "")
            desired := iniVer
    }

    localPath := FindCaptchaExe()

    ; --- 1. Файла нет — качаем ---
    if (localPath = "") {
        LogMsg("CaptchaSolver.exe: не найден, запуск загрузки (желаемая v" desired ")")
        DownloadCaptchaSolver()
        return
    }

    ; --- 2. Файл есть, версия неизвестна — пробуем получить ---
    localVer := GetLocalCaptchaVersion(localPath)
    if (localVer = "") {
        LogMsg("CaptchaSolver.exe: найден, но версия неизвестна — обновление отложено")
        return
    }

    ; --- 3. Версии совпадают — ничего не делаем ---
    if (desired = "" || localVer = desired) {
        LogMsg("CaptchaSolver.exe: v" localVer " актуальна (желаемая v" desired ")")
        return
    }

    ; --- 4. Версии разные — перекачиваем ---
    LogMsg("CaptchaSolver.exe: v" localVer " → v" desired " (перекачивание)")
    ShowToast("Обновление капчи", "Скачивание CaptchaSolver.exe v" desired "...", "info")
    DownloadCaptchaSolver()
}

GetLocalCaptchaVersion(exePath) {
    ; version.txt лежит рядом с exe в solver_data\version.txt
    exeDir := ""
    SplitPath(exePath, , &exeDir)
    versionFile := exeDir "\solver_data\version.txt"

    ; 1. Уже есть?
    if FileExist(versionFile) {
        try {
            v := Trim(FileRead(versionFile, "UTF-8"))
            if (v != "")
                return v
        }
    }

    ; 2. Спросим у exe: CaptchaSolver.exe --version
    ;    solver_gui.py на этот флаг пишет version.txt и печатает версию.
    try {
        RunWait('"' exePath '" --version', exeDir, "Hide")
    } catch {
        ; не критично
    }

    if FileExist(versionFile) {
        try {
            v := Trim(FileRead(versionFile, "UTF-8"))
            if (v != "")
                return v
        }
    }

    return ""
}

DownloadCaptchaSolver() {
    global CAPTCHA_SOLVER_URL, CAPTCHA_SOLVER_PATH

    if (CAPTCHA_SOLVER_URL = "") {
        LogMsg("CaptchaSolver.exe: URL не задан — пропуск")
        return
    }

    LogMsg("CaptchaSolver.exe: запуск загрузки → " CAPTCHA_SOLVER_URL)
    ShowToast("CaptchaSolver", "Скачивание CaptchaSolver.exe (~50 МБ)...`nЭто займёт 1–3 минуты.", "info")

    tmpPath := CAPTCHA_SOLVER_PATH ".tmp"
    try FileDelete(tmpPath)

    try {
        RunWait('curl.exe -fsSL --max-time 600 -o "' tmpPath '" "' CAPTCHA_SOLVER_URL '"', , "Hide")
    } catch {
        ShowToast("Ошибка", "Не удалось запустить curl для CaptchaSolver.exe", "error")
        return
    }

    if (FileExist(tmpPath) && FileGetSize(tmpPath) > 1048576) {
        ; Удаляем старый exe, чтобы не остался кэш ОС / антивируса
        try {
            if FileExist(CAPTCHA_SOLVER_PATH)
                FileDelete(CAPTCHA_SOLVER_PATH)
        }
        try {
            FileMove(tmpPath, CAPTCHA_SOLVER_PATH, true)
            LogMsg("CaptchaSolver.exe: установлен/обновлён успешно")

            ; Прогреваем version.txt, чтобы при следующем запуске
            ; версия уже была известна
            try RunWait('"' CAPTCHA_SOLVER_PATH '" --version', A_ScriptDir, "Hide")

            ShowToast("Готово", "CaptchaSolver.exe обновлён.", "success")
        } catch as e {
            LogMsg("CaptchaSolver.exe: ошибка перемещения: " e.Message)
            ShowToast("Ошибка", "Не удалось заменить CaptchaSolver.exe", "error")
        }
    } else {
        try FileDelete(tmpPath)
        LogMsg("CaptchaSolver.exe: файл не скачан или слишком мал")
        ShowToast("Ошибка", "Не удалось скачать CaptchaSolver.exe.`nПроверьте интернет.", "error")
    }

    RefreshHeaderStatus(true)
}

PollTessJob() {
    global g_TessJob, LogFile

    logTess(msg) {
        global LogFile
        try FileAppend(FormatTime(A_Now, "yyyy-MM-dd HH:mm:ss") " | " msg "`n", LogFile, "UTF-8")
    }

    if (!IsObject(g_TessJob)) {
        SetTimer(PollTessJob, 0)
        return
    }
    try {
        if (ProcessExist(g_TessJob.pid))
            return
    } catch {
    }

    SetTimer(PollTessJob, 0)

    if (!FileExist(g_TessJob.zipPath)) {
        logTess("Tesseract-OCR: файл не скачан (404? нет в репо?)")
        CloseTessProgress()
        ShowToast("Ошибка", "Не удалось скачать Tesseract-OCR.`nПроверьте, что файл есть в релизе.", "error")
        g_TessJob := 0
        return
    }

    try {
        if (FileGetSize(g_TessJob.zipPath) < 1024) {
            logTess("Tesseract-OCR: файл слишком мал, вероятно HTML-ошибка")
            try FileDelete(g_TessJob.zipPath)
            CloseTessProgress()
            ShowToast("Ошибка", "Tesseract-OCR.zip битый.", "error")
            g_TessJob := 0
            return
        }
    }

    ShowTessProgress("Распаковка Tesseract-OCR...")

    tessDir := A_ScriptDir "\Tesseract-OCR"
    try {
        if (DirExist(tessDir))
            DirDelete(tessDir, true)
    }

    extracted := false

    try {
        RunWait('tar -xf "' g_TessJob.zipPath '" -C "' A_ScriptDir '"', , "Hide")
        if (FileExist(tessDir "\tesseract.exe") && FileExist(tessDir "\tessdata\rus.traineddata"))
            extracted := true
    }

    if (!extracted) {
        try {
            q := Chr(39)
            psCmd := 'powershell -NoProfile -ExecutionPolicy Bypass -Command "Expand-Archive -LiteralPath ' q g_TessJob.zipPath q ' -DestinationPath ' q A_ScriptDir q ' -Force"'
            RunWait(psCmd, , "Hide")
            if (FileExist(tessDir "\tesseract.exe") && FileExist(tessDir "\tessdata\rus.traineddata"))
                extracted := true
        }
    }

    if (!extracted) {
        try {
            shell := ComObject("Shell.Application")
            zipNs := shell.NameSpace(g_TessJob.zipPath)
            destNs := shell.NameSpace(A_ScriptDir)
            if (IsObject(zipNs) && IsObject(destNs)) {
                destNs.CopyHere(zipNs.Items(), 0x14)
                Sleep(1500)
                if (FileExist(tessDir "\tesseract.exe") && FileExist(tessDir "\tessdata\rus.traineddata"))
                    extracted := true
            }
        }
    }

    try FileDelete(g_TessJob.zipPath)
    CloseTessProgress()

    if (extracted) {
        logTess("Tesseract-OCR: установлен успешно")
        ShowToast("Готово", "Tesseract-OCR установлен. Капча готова к работе.", "success")
    } else {
        logTess("Tesseract-OCR: ошибка распаковки")
        ShowToast("Ошибка", "Не удалось распаковать Tesseract-OCR.", "error")
    }
    g_TessJob := 0
    RefreshHeaderStatus(true)
}

ShowTessProgress(text) {
    global g_TessProgressGui, CLR_BG, CLR_GOLD, CLR_TEXT, FONT_MAIN, MyGui
    if !IsObject(g_TessProgressGui) {
        g_TessProgressGui := Gui("+AlwaysOnTop -Resize -MaximizeBox", "Tesseract-OCR")
        try {
            if (IsObject(MyGui) && MyGui.Hwnd)
                g_TessProgressGui.Opt("+Owner" MyGui.Hwnd)
        }
        g_TessProgressGui.BackColor := CLR_BG
        g_TessProgressGui.SetFont("s10", FONT_MAIN)
        g_TessProgressGui.Add("Text", Format("x15 y15 w340 c{} Background{}", CLR_GOLD, CLR_BG), "Установка Tesseract-OCR").SetFont("s11 Bold")
        g_TessProgressGui.textCtrl := g_TessProgressGui.Add("Text", Format("x15 y45 w340 h30 c{} Background{}", CLR_TEXT, CLR_BG), text)
        g_TessProgressGui.Add("Text", Format("x15 y80 w340 h2 Background{}", CLR_GOLD), "")
        g_TessProgressGui.OnEvent("Escape", (*) => "")
        g_TessProgressGui.Show("w370 h100 Center")
        try WinActivate("ahk_id " g_TessProgressGui.Hwnd)
        SetAcrylic(g_TessProgressGui.Hwnd)
    } else {
        try g_TessProgressGui.textCtrl.Value := text
    }
}

CloseTessProgress() {
    global g_TessProgressGui
    if IsObject(g_TessProgressGui) {
        try g_TessProgressGui.Destroy()
    }
    g_TessProgressGui := ""
}

EnsureCommonLib() {
    global WorksDir
    commonPath := WorksDir "\lib\Common.ahk"
    tempPath   := commonPath ".new"
    url := "https://raw.githubusercontent.com/Greshnik32/N_RP_Rabota/refs/heads/Full/Common.ahk"

    try {
        DownloadFile(url, tempPath)
    } catch as e {
        LogMsg("Common.ahk: скачивание не удалось, используется кеш")
        try FileDelete(tempPath)
        return
    }

    same := false
    if FileExist(commonPath) {
        try {
            oldSize := FileGetSize(commonPath)
            newSize := FileGetSize(tempPath)
            if (oldSize = newSize) {
                oldHash := ComputeFileSha256(commonPath)
                newHash := ComputeFileSha256(tempPath)
                if (oldHash != "" && oldHash = newHash) {
                    same := true
                } else if (oldHash = "" || newHash = "") {
                    same := (FileRead(commonPath, "UTF-8") = FileRead(tempPath, "UTF-8"))
                }
            }
        }
    }

    if (same) {
        LogMsg("Common.ahk: без изменений (hash match)")
        try FileDelete(tempPath)
        return
    }

    try {
        if FileExist(commonPath)
            try FileDelete(commonPath)
        FileMove(tempPath, commonPath)
        newHash := ComputeFileSha256(commonPath)
        LogMsg("Common.ahk: обновлён → " newHash)
    } catch as e {
        LogMsg("Common.ahk: ошибка замены: " e.Message)
        try FileDelete(tempPath)
    }
}

ComputeFileSha256(path) {
    try {
        tmp := A_Temp "\_nova_hash_" A_TickCount ".txt"
        RunWait('cmd /c certutil -hashfile "' path '" SHA256 > "' tmp '"', , "Hide")
        if FileExist(tmp) {
            content := FileRead(tmp, "UTF-8")
            FileDelete(tmp)
            if RegExMatch(content, "i)\b([0-9a-f]{64})\b", &m)
                return StrLower(m[1])
        }
    } catch {
    }
    return ""
}

EnsureBgImage() {
    bgPath    := A_ScriptDir "\bg.png"
    bgNewPath := A_ScriptDir "\bg.png.new"
    bgJpg     := A_ScriptDir "\bg.jpg"
    if FileExist(bgNewPath) {
        try {
            FileDelete(bgPath)
            FileMove(bgNewPath, bgPath)
        }
    }
    if (FileExist(bgPath) && FileGetSize(bgPath) < 1024) {
        try FileDelete(bgPath)
    }
    if (!FileExist(bgPath) && !FileExist(bgJpg)) {
        url := "https://raw.githubusercontent.com/Greshnik32/N_RP_Rabota/refs/heads/Full/bg.png"
        try DownloadFile(url, bgPath)
        if (FileExist(bgPath) && FileGetSize(bgPath) < 1024) {
            try FileDelete(bgPath)
        }
    }
}

; ============================================================
;  ИНТЕРФЕЙС И ЛОГИКА РАБОТ
; ============================================================
BuildLauncher() {
    global WorksDir, MyGui, StatusText, HeaderStatus, g_WorkCtrls, LAUNCHER_VERSION, UpdBtn, g_LastWorksCount
    global CLR_BG, CLR_CARD, CLR_CARD_HOV, CLR_GOLD, CLR_GOLD_DIM
    global CLR_TEXT, CLR_TEXT_DIM, CLR_ICON_BG, CLR_GREEN, StateFile, FONT_MAIN

    if (IsObject(MyGui)) {
        try MyGui.Destroy()
        MyGui := ""
    }
    FreeTrackedBitmaps()
    g_WorkCtrls := []

    MyGui := Gui("+AlwaysOnTop -Resize -MaximizeBox", "NOVA RP — Панель работ")
    MyGui.BackColor := CLR_BG
    MyGui.MarginX := 0
    MyGui.MarginY := 0

    if FileExist(A_ScriptDir "\bg.png") {
        MyGui.Add("Picture", "x0 y0 w950 h700", A_ScriptDir "\bg.png")
    } else if FileExist(A_ScriptDir "\bg.jpg") {
        MyGui.Add("Picture", "x0 y0 w950 h700", A_ScriptDir "\bg.jpg")
    }

    MyGui.Add("Text", "x0 y0 w950 h3 Background" CLR_GOLD, "")

    logoPath := A_ScriptDir "\logo.png"
    if (FileExist(logoPath)) {
        MyGui.Add("Picture", "x25 y15 w48 h48 BackgroundTrans", logoPath)
    } else {
        ph := MyGui.Add("Text", "x25 y15 w48 h48 +0x200 Center Background" CLR_ICON_BG, "N")
        ph.SetFont("s24 Bold Italic c" CLR_GOLD, "Arial Black")
    }

    MyGui.Add("Text", "x80 y15 w110 h32 BackgroundTrans", "NOVA").SetFont("s24 Bold Italic c" CLR_GOLD, "Arial Black")
    MyGui.Add("Text", "x190 y20 w60 h24 BackgroundTrans", "RP").SetFont("s16 Bold c" CLR_TEXT, FONT_MAIN)
    MyGui.Add("Text", "x83 y48 w400 h16 BackgroundTrans", "ПАНЕЛЬ УПРАВЛЕНИЯ РАБОТАМИ").SetFont("s8 Bold c" CLR_GOLD_DIM, FONT_MAIN)

    HeaderStatus := MyGui.Add("Text", "x530 y26 w180 h18 +0x100 BackgroundTrans", "●  ПРОВЕРКА...")
    HeaderStatus.SetFont("s8 Bold c" CLR_GREEN, FONT_MAIN)
    HeaderStatus.OnEvent("Click", (*) => ShowMissingFilesDialog())

    UpdBtn := MyGui.Add("Text", Format("x780 y22 w60 h22 +0x200 Center Background{} c{}", CLR_CARD, CLR_GOLD_DIM), "🔄 Обн.")
    UpdBtn.SetFont("s8 Bold", FONT_MAIN)
    UpdBtn.OnEvent("Click", (*) => CheckAllUpdates(false))

    setBtn := MyGui.Add("Text", Format("x850 y22 w30 h22 +0x200 Center Background{} c{}", CLR_CARD, CLR_GOLD_DIM), "⚙️")
    setBtn.SetFont("s10", FONT_MAIN)
    setBtn.OnEvent("Click", (*) => ShowSettingsGui())

    MyGui.Add("Text", Format("x890 y22 w50 h22 +0x200 Center Background{}", CLR_CARD), "v" LAUNCHER_VERSION).SetFont("s9 Bold c" CLR_GOLD_DIM, FONT_MAIN)

    MyGui.Add("Text", "x0 y75 w950 h1 Background" CLR_GOLD, "")

    works := ScanWorks(WorksDir)
    y := 95

    if (works.Length = 0) {
        MyGui.Add("Text", Format("x30 y{} w560 h22 BackgroundTrans", y), "Нет работ").SetFont("s11 Bold c" CLR_TEXT, FONT_MAIN)
        MyGui.Add("Text", Format("x30 y{} w560 h22 BackgroundTrans", y + 30), WorksDir).SetFont("s9 c" CLR_TEXT_DIM, FONT_MAIN)
        y += 80
    } else {
        for work in works {
            card := MyGui.Add("Text", Format("x25 y{} w570 h68 +0x100 Background{}", y, CLR_CARD), "")
            card.OnEvent("Click", LaunchWork.Bind(work))
            card.OnEvent("ContextMenu", ShowWorkMenu.Bind(work))

            iconBox := MyGui.Add("Text", Format("x35 y{} w48 h48 +0x200 +0x100 Center Background{}", y + 10, CLR_ICON_BG), work.icon)
            iconBox.SetFont("s20 c" CLR_GOLD, "Segoe UI Emoji")
            iconBox.OnEvent("Click", LaunchWork.Bind(work))
            iconBox.OnEvent("ContextMenu", ShowWorkMenu.Bind(work))

            nameTxt := MyGui.Add("Text", Format("x95 y{} w300 h22 +0x100 Background{}", y + 10, CLR_CARD), work.name)
            nameTxt.SetFont("s11 Bold c" CLR_TEXT, FONT_MAIN)
            nameTxt.OnEvent("Click", LaunchWork.Bind(work))
            nameTxt.OnEvent("ContextMenu", ShowWorkMenu.Bind(work))

            if (work.version != "") {
                vTxt := MyGui.Add("Text", Format("x400 y{} w80 h22 +0x100 Background{} c{}", y + 10, CLR_CARD, CLR_GOLD), "v" work.version)
                vTxt.SetFont("s9 Bold", FONT_MAIN)
                vTxt.OnEvent("Click", LaunchWork.Bind(work))
            }

            descText := work.desc != "" ? work.desc : "Нажмите, чтобы запустить"
            lastRun := IniRead(StateFile, "history", work.name, "")
            if (lastRun != "") {
                ago := DateDiff(A_Now, lastRun, "Minutes")
                descText .= " · 🕒 " ((ago < 60) ? ago " мин" : Floor(ago/60) " ч")
            }

            descTxt := MyGui.Add("Text", Format("x95 y{} w440 h18 +0x100 Background{}", y + 38, CLR_CARD), descText)
            descTxt.SetFont("s9 c" CLR_TEXT_DIM, FONT_MAIN)
            descTxt.OnEvent("Click", LaunchWork.Bind(work))

            dotTxt := MyGui.Add("Text", Format("x558 y{} w24 h24 +0x200 +0x100 Center Background{}", y + 22, CLR_CARD), "●")
            dotTxt.SetFont("s14 c" CLR_TEXT_DIM, FONT_MAIN)

            if (work.HasProp("hasUpdate") && work.hasUpdate) {
                uBtn := MyGui.Add("Text", Format("x490 y{} w60 h24 +0x200 +0x100 Center Background{} c{}", y + 22, CLR_GREEN, CLR_BG), "⬇️")
                uBtn.SetFont("s8 Bold", FONT_MAIN)
                uBtn.OnEvent("Click", (*) => CheckAllUpdates(false))
            }

            g_WorkCtrls.Push({ work: work, card: card, iconBox: iconBox, nameTxt: nameTxt, descTxt: descTxt, dotTxt: dotTxt })
            y += 78
        }
    }

    y += 8
    folderBtn := MyGui.Add("Text", Format("x25 y{} w155 h36 +0x200 +0x100 Center Background{}", y, CLR_CARD), "📂   Папка")
    folderBtn.SetFont("s10 Bold c" CLR_GOLD, FONT_MAIN)
    folderBtn.OnEvent("Click", OpenWorksFolder)

    refreshBtn := MyGui.Add("Text", Format("x190 y{} w155 h36 +0x200 +0x100 Center Background{}", y, CLR_CARD), "🔄   Обновить")
    refreshBtn.SetFont("s10 Bold c" CLR_GOLD, FONT_MAIN)
    refreshBtn.OnEvent("Click", RebuildLauncher)

    capBtn := MyGui.Add("Text", Format("x355 y{} w155 h36 +0x200 +0x100 Center Background{}", y, CLR_CARD), "🛡   Капча")
    capBtn.SetFont("s10 Bold c" CLR_GOLD, FONT_MAIN)
    capBtn.OnEvent("Click", (*) => OpenCaptchaSolver())

    socY := 95
    MyGui.Add("Text", "x630 y" socY " w250 h22 BackgroundTrans", "НАШИ СЕТИ").SetFont("s9 Bold c" CLR_GOLD_DIM, FONT_MAIN)
    socY += 30

    socDefs := [
        {key: "Discord",  name: "Discord",  color: "5865F2", def: "https://discord.gg"},
        {key: "Telegram", name: "Telegram", color: "26A5E4", def: "https://t.me"},
        {key: "YouTube",  name: "YouTube",  color: "FF0000", def: "https://youtube.com"}
    ]
    for soc in socDefs {
        url := IniRead(StateFile, "socials", soc.key, "")
        if (url = "")
            url := soc.def
        sBtn := MyGui.Add("Text", Format("x630 y{} w250 h36 +0x200 +0x100 Center Background{} c{}", socY, soc.color, CLR_TEXT), soc.name)
        sBtn.SetFont("s10 Bold", FONT_MAIN)
        sBtn.OnEvent("Click", OpenUrl.Bind(url))
        socY += 45
    }

    StatusText := MyGui.Add("Text", Format("x30 y{} w400 h20 Background{} c{}", y + 48, CLR_BG, CLR_TEXT), "Готов · Найдено работ: " works.Length)
    StatusText.SetFont("s9 c" CLR_TEXT_DIM, FONT_MAIN)

    pathTxt := MyGui.Add("Text", Format("x30 y{} w400 h16 Background{} c{}", y + 74, CLR_BG, CLR_TEXT), "📁  " WorksDir)
    pathTxt.SetFont("s8 c" CLR_TEXT_DIM, FONT_MAIN)

    MyGui.Add("Text", Format("x0 y{} w950 h2 Background{}", y + 100, CLR_GOLD), "")
    footerY := y + 102
    footerH := 36
    MyGui.Add("Text", Format("x0 y{} w950 h{} Background{}", footerY, footerH, CLR_CARD), "")
    MyGui.Add("Text", Format("x0 y{} w950 h{} Center Background{} c{}", footerY, footerH, CLR_CARD, CLR_GOLD), "✦   Автор: GRESHNIK32   ✦").SetFont("s9 Bold", "Segoe UI")
    MyGui.Add("Text", Format("x0 y{} w950 h1 Background{}", footerY + footerH, CLR_GOLD), "")

    MyGui.OnEvent("Close", (*) => OnCloseBtn())
    MyGui.OnEvent("Escape", (*) => OnEscapeKey())

    sx := IniRead(StateFile, "win", "x", "")
    sy := IniRead(StateFile, "win", "y", "")
    posOpt := (sx != "" && sy != "") ? "x" sx " y" sy : "Center"

    MyGui.Show(Format("w950 h{} {}", footerY + footerH + 1, posOpt))
    SetAcrylic(MyGui.Hwnd)
    try DllCall("Shell32\DragAcceptFiles", "Ptr", MyGui.Hwnd, "Int", 1)
    UpdateRunningDots()

    g_LastWorksCount := works.Length
    RefreshHeaderStatus(true)
}

SetHeaderStatus(text, color := "") {
    global HeaderStatus, CLR_GREEN
    if (!IsObject(HeaderStatus)) {
        return
    }
    try {
        HeaderStatus.Value := text
        HeaderStatus.SetFont("s8 Bold c" (color != "" ? color : CLR_GREEN), "Segoe UI")
    }
}

GetSystemIssues() {
    global TESSERACT_PACK_URL, WorksDir
    issues := []
    if (!FileExist(WorksDir "\lib\Common.ahk"))
        issues.Push("works\lib\Common.ahk")
    if (FindCaptchaExe() = "")
        issues.Push("CaptchaSolver.exe")
    if (TESSERACT_PACK_URL != "" && !HasTesseract())
        issues.Push("Tesseract-OCR (tesseract.exe + tessdata\rus.traineddata)")
    return issues
}

RefreshHeaderStatus(force := false) {
    global CLR_GREEN, CLR_GOLD, g_SystemIssueCount
    if (!IsObject(HeaderStatus))
        return
    issues := GetSystemIssues()
    n := issues.Length
    if (!force && n = g_SystemIssueCount)
        return
    g_SystemIssueCount := n
    if (n = 0) {
        SetHeaderStatus("●  СИСТЕМА ГОТОВА", CLR_GREEN)
    } else {
        SetHeaderStatus("⚠  НЕ ГОТОВА · " n, CLR_GOLD)
    }
}

ShowMissingFilesDialog(*) {
    global CLR_BG, CLR_CARD, CLR_GOLD, CLR_TEXT, CLR_TEXT_DIM, CLR_GREEN, CLR_RED, FONT_MAIN, WorksDir, MyGui

    issues := GetSystemIssues()
    if (issues.Length = 0) {
        ShowToast("Система готова", "Все обязательные файлы на месте.`n`n" A_ScriptDir, "success")
        return
    }

    dGui := Gui("+AlwaysOnTop -Resize -MaximizeBox", "Не хватает файлов")
    try {
        if (IsObject(MyGui) && MyGui.Hwnd)
            dGui.Opt("+Owner" MyGui.Hwnd)
    }
    dGui.BackColor := CLR_BG
    dGui.SetFont("s10", FONT_MAIN)
    dGui.MarginX := 15
    dGui.MarginY := 15

    dGui.Add("Text", Format("x-15 y-15 w440 h3 Background{}", CLR_RED), "")
    hdr := dGui.Add("Text", Format("x15 y15 w400 h24 Background{} c{}", CLR_BG, CLR_GOLD), "⚠ Система не готова — не хватает файлов: " issues.Length)
    hdr.SetFont("s11 Bold")

    dGui.Add("Text", Format("x15 y45 w400 h{} Background{}", 10 + issues.Length * 26, CLR_CARD), "")
    yPos := 52
    for idx, item in issues {
        numTxt := dGui.Add("Text", Format("x25 y{} w20 Background{} c{}", yPos, CLR_CARD, CLR_RED), "✕")
        numTxt.SetFont("s10 Bold")
        itemTxt := dGui.Add("Text", Format("x50 y{} w355 Background{} c{} +Wrap", yPos, CLR_CARD, CLR_TEXT), item)
        itemTxt.SetFont("s9")
        yPos += 26
    }

    dGui.Add("Text", Format("x15 y{} w400 h18 Background{} c{}", yPos + 5, CLR_BG, CLR_TEXT_DIM), "Положите эти файлы в:").SetFont("s8")
    dGui.Add("Text", Format("x15 y{} w400 h18 Background{} c{} +Wrap", yPos + 23, CLR_BG, CLR_GOLD), A_ScriptDir).SetFont("s8 Bold")

    btnY := yPos + 55
    closeBtn := dGui.Add("Text", Format("x15 y{} w190 h34 +0x200 +0x100 Center Background{} c{}", btnY, CLR_GOLD, CLR_BG), "Понятно")
    closeBtn.SetFont("s10 Bold")
    closeBtn.OnEvent("Click", (*) => dGui.Destroy())

    openFolderBtn := dGui.Add("Text", Format("x215 y{} w200 h34 +0x200 +0x100 Center Background{} c{}", btnY, CLR_CARD, CLR_TEXT), "📂 Открыть папку")
    openFolderBtn.SetFont("s10 Bold")
    openFolderBtn.OnEvent("Click", (*) => (Run(A_ScriptDir), dGui.Destroy()))

    dGui.OnEvent("Close", (*) => dGui.Destroy())
    dGui.OnEvent("Escape", (*) => dGui.Destroy())
    dGui.Show(Format("w430 h{} Center", btnY + 50))
    try WinActivate("ahk_id " dGui.Hwnd)
    SetAcrylic(dGui.Hwnd)
}

ShowSettingsGui(*) {
    global StateFile, LAUNCHER_VERSION, CAPTCHA_VERSION, FONT_MAIN, CLR_BG, CLR_CARD, CLR_GOLD, CLR_TEXT, CLR_TEXT_DIM, LogFile, MyGui, g_CurrentHotkey

    sGui := Gui("+AlwaysOnTop -Resize -MaximizeBox", "Настройки")
    try {
        if (IsObject(MyGui) && MyGui.Hwnd)
            sGui.Opt("+Owner" MyGui.Hwnd)
    }
    sGui.BackColor := CLR_BG
    sGui.SetFont("s10", FONT_MAIN)
    sGui.Add("Text", Format("x-15 y-15 w350 h3 Background{}", CLR_GOLD), "")

    sGui.Add("Text", Format("x15 y15 w320 h22 Background{} c{}", CLR_BG, CLR_GOLD), "⚙️ Настройки лаунчера").SetFont("s12 Bold")
    sGui.Add("Text", Format("x15 y50 w320 h60 Background{}", CLR_CARD), "")
    sGui.Add("Text", Format("x25 y58 w300 h16 Background{} c{}", CLR_CARD, CLR_TEXT), "Лаунчер: v" LAUNCHER_VERSION)
    sGui.Add("Text", Format("x25 y76 w300 h16 Background{} c{}", CLR_CARD, CLR_TEXT_DIM), "Капча: v" CAPTCHA_VERSION)
    sGui.Add("Text", Format("x25 y92 w300 h16 Background{} c{}", CLR_CARD, CLR_TEXT_DIM), A_ScriptDir)

    sGui.Add("Text", Format("x15 y120 w150 h22 Background{} c{}", CLR_BG, CLR_TEXT), "Хоткей (напр. ^!n):")
    hkEdit := sGui.Add("Edit", Format("x170 y120 w160 h22 Background{} c{}", CLR_BG, CLR_GOLD), g_CurrentHotkey)
    
    saveHkBtn := sGui.Add("Text", Format("x15 y150 w150 h32 +0x200 +0x100 Center Background{} c{}", CLR_CARD, CLR_TEXT), "💾 Сохранить хоткей")
    saveHkBtn.OnEvent("Click", (*) => (SaveHotkey(hkEdit.Value), sGui.Destroy()))

    logBtn := sGui.Add("Text", Format("x175 y150 w150 h32 +0x200 +0x100 Center Background{} c{}", CLR_CARD, CLR_TEXT), "📂 Открыть логи")
    logBtn.OnEvent("Click", (*) => Run('notepad.exe "' . LogFile . '"'))

    resetBtn := sGui.Add("Text", Format("x175 y190 w150 h32 +0x200 +0x100 Center Background{} c{}", CLR_CARD, CLR_TEXT), "🗑 Очистить логи")
    resetBtn.OnEvent("Click", (*) => (TryDeleteLog(), ShowToast("Успех", "Логи очищены", "success")))

    autoCap := sGui.Add("Checkbox", Format("x15 y195 w150 h24 Background{} c{}", CLR_BG, CLR_TEXT), "Запуск капчи")
    autoCap.Value := (IniRead(StateFile, "captcha", "autostart", "0") = "1")
    autoCap.OnEvent("Click", (*) => IniWrite(autoCap.Value ? "1" : "0", StateFile, "captcha", "autostart"))

    closeBtn := sGui.Add("Text", Format("x15 y240 w310 h32 +0x200 +0x100 Center Background{} c{}", CLR_GOLD, CLR_BG), "Закрыть")
    closeBtn.OnEvent("Click", (*) => sGui.Destroy())

    sGui.OnEvent("Escape", (*) => sGui.Destroy())
    sGui.Show("w350 h295 Center")
    try WinActivate("ahk_id " sGui.Hwnd)
    SetAcrylic(sGui.Hwnd)
}

SaveHotkey(newHk) {
    global StateFile, g_CurrentHotkey
    if (newHk = "") {
        ShowToast("Ошибка", "Хоткей не может быть пустым", "error")
        return
    }
    
    try {
        Hotkey(newHk, "On")
        Hotkey(newHk, "Off")
    } catch {
        ShowToast("Ошибка", "Неверный формат хоткея!`nПример: ^!n (Ctrl+Alt+N)", "error")
        return
    }

    try Hotkey(g_CurrentHotkey, "Off")
    g_CurrentHotkey := newHk
    IniWrite(newHk, StateFile, "settings", "hotkey")
    ApplyHotkey()
    ShowToast("Успех", "Хоткей изменен на: " newHk, "success")
}

; ============================================================
;  ЗАЩИТА ОТ ВЫЛЕТА ПРИ РАЗРУШЕНИИ ОКНА
; ============================================================
OnMessage(0x0020, WM_SETCURSOR)
WM_SETCURSOR(wParam, lParam, msg, hwnd) {
    global g_WorkCtrls, HeaderStatus
    try {
        if (IsObject(HeaderStatus) && wParam = HeaderStatus.Hwnd) {
            DllCall("SetCursor", "Ptr", DllCall("LoadCursor", "Ptr", 0, "Ptr", 32649, "Ptr"))
            return 1
        }
    }
    for e in g_WorkCtrls {
        try {
            if (wParam = e.card.Hwnd || wParam = e.iconBox.Hwnd || wParam = e.nameTxt.Hwnd || wParam = e.descTxt.Hwnd || wParam = e.dotTxt.Hwnd) {
                DllCall("SetCursor", "Ptr", DllCall("LoadCursor", "Ptr", 0, "Ptr", 32649, "Ptr"))
                return 1
            }
        }
    }
}

HoverTick(*) {
    global g_WorkCtrls, CLR_CARD, CLR_CARD_HOV, CLR_ICON_BG
    static lastHover := -1
    ctrlHwnd := 0
    MouseGetPos(, , , &ctrlHwnd, 1)
    newHover := -1

    for i, e in g_WorkCtrls {
        try {
            if (e.card.Hwnd = ctrlHwnd || e.iconBox.Hwnd = ctrlHwnd || e.nameTxt.Hwnd = ctrlHwnd || e.descTxt.Hwnd = ctrlHwnd || e.dotTxt.Hwnd = ctrlHwnd) {
                newHover := i
                break
            }
        }
    }

    if (newHover = lastHover) {
        return
    }

    if (lastHover >= 1 && lastHover <= g_WorkCtrls.Length) {
        e := g_WorkCtrls[lastHover]
        try {
            e.card.Opt("Background" CLR_CARD)
            e.iconBox.Opt("Background" CLR_ICON_BG)
            e.nameTxt.Opt("Background" CLR_CARD)
            e.descTxt.Opt("Background" CLR_CARD)
            e.dotTxt.Opt("Background" CLR_CARD)
        }
    }

    if (newHover >= 1) {
        e := g_WorkCtrls[newHover]
        try {
            e.card.Opt("Background" CLR_CARD_HOV)
            e.iconBox.Opt("Background3A2E14")
            e.nameTxt.Opt("Background" CLR_CARD_HOV)
            e.descTxt.Opt("Background" CLR_CARD_HOV)
            e.dotTxt.Opt("Background" CLR_CARD_HOV)
        }
    }

    lastHover := newHover
}

UpdateRunningDots(*) {
    global g_WorkCtrls, CLR_GREEN, CLR_TEXT_DIM
    for entry in g_WorkCtrls {
        try {
            if (!IsObject(entry) || !IsObject(entry.dotTxt) || !IsObject(entry.work)) {
                continue
            }
            wTitle := RTrim(Trim(entry.work.window), ".")
            if (wTitle = "") {
                continue
            }
            isRunning := WinExist(wTitle) ? true : false
            if (!entry.HasProp("_wasRunning") || entry._wasRunning != isRunning) {
                entry._wasRunning := isRunning
                entry.dotTxt.SetFont("s14 c" (isRunning ? CLR_GREEN : CLR_TEXT_DIM), "Segoe UI")
                entry._lastPulseSize := "s14"
            }
        }
    }
}

PulseTick(*) {
    global g_PulsePhase, g_WorkCtrls, CLR_GREEN
    g_PulsePhase := Mod(g_PulsePhase + 1, 8)
    size := (g_PulsePhase < 4) ? "s15" : "s13"
    for e in g_WorkCtrls {
        try {
            if (e.HasProp("_wasRunning") && e._wasRunning) {
                if (!e.HasProp("_lastPulseSize") || e._lastPulseSize != size) {
                    e.dotTxt.SetFont(size " c" CLR_GREEN, "Segoe UI")
                    e._lastPulseSize := size
                }
            }
        }
    }
}

WatchWorksFolder(*) {
    global WorksDir, g_LastWorksCount, g_RebuildPending, g_UpdateCenterOpen
    if (g_UpdateCenterOpen)
        return
    c := 0
    Loop Files, WorksDir "\*.ahk", "F" {
        c++
    }
    if (g_LastWorksCount = -1) {
        g_LastWorksCount := c
        return
    }
    if (c != g_LastWorksCount) {
        g_LastWorksCount := c
        if (!g_RebuildPending) {
            g_RebuildPending := true
            SetTimer(() => (g_RebuildPending := false, RebuildLauncher()), -500)
        }
    }
}

SetupTray() {
    global g_CurrentHotkey
    A_IconTip := "NOVA RP — панель работ"
    A_TrayMenu.Delete()
    A_TrayMenu.Add("Показать панель", (*) => ToggleLauncher())
    A_TrayMenu.Add("Папка works",    (*) => Run(WorksDir))
    A_TrayMenu.Add("Обновить",       (*) => RebuildLauncher())
    A_TrayMenu.Add()
    A_TrayMenu.Add("Выход",          (*) => ExitApp())
    A_TrayMenu.Default := "Показать панель"
}

ToggleLauncher(*) {
    global MyGui
    if (DllCall("IsWindowVisible", "Ptr", MyGui.Hwnd)) {
        try {
            DllCall("AnimateWindow", "Ptr", MyGui.Hwnd, "UInt", 150, "UInt", 0x80000|0x10000)
        }
        MyGui.Hide()
    } else {
        MyGui.Show()
        WinActivate("ahk_id " MyGui.Hwnd)
        try {
            DllCall("AnimateWindow", "Ptr", MyGui.Hwnd, "UInt", 150, "UInt", 0x80000)
        }
    }
}

WM_DROPFILES(wParam, *) {
    global WorksDir, MyGui, CLR_GOLD, CLR_BG
    count := DllCall("Shell32\DragQueryFileW", "Ptr", wParam, "UInt", 0xFFFFFFFF, "Ptr", 0, "UInt", 0)
    added := 0
    Loop count {
        i := A_Index - 1
        len := DllCall("Shell32\DragQueryFileW", "Ptr", wParam, "UInt", i, "Ptr", 0, "UInt", 0)
        buf := Buffer((len+1)*2)
        DllCall("Shell32\DragQueryFileW", "Ptr", wParam, "UInt", i, "Ptr", buf, "UInt", len+1)
        src := StrGet(buf, "UTF-16")
        name := ""
        ext := ""
        SplitPath(src, &name, , &ext)
        if (ext = "ahk") {
            dst := WorksDir "\" name
            try {
                FileCopy(src, dst, false)
                added++
            }
        }
    }
    DllCall("Shell32\DragFinish", "Ptr", wParam)
    
    if (added > 0) {
        try DllCall("FlashWindow", "Ptr", MyGui.Hwnd, "Int", 1)
        ShowToast("Добавлено", "Успешно добавлено работ: " added, "success")
        RebuildLauncher()
    }
}
OnMessage(0x0233, WM_DROPFILES)

SaveWinPos() {
    global MyGui, StateFile
    try {
        wx := 0
        wy := 0
        MyGui.GetPos(&wx, &wy)
        IniWrite(wx, StateFile, "win", "x")
        IniWrite(wy, StateFile, "win", "y")
    }
}

OnCloseBtn(*) {
    SaveWinPos()
    ExitApp()
}

OnEscapeKey(*) {
    global MyGui, g_UpdateCenterOpen, g_CurrentHotkey
    if (g_UpdateCenterOpen)
        return
    SaveWinPos()
    try MyGui.Hide()
    ShowToast("Свёрнуто в трей", "Открыть снова: " g_CurrentHotkey, "info")
}

ScanWorks(dir) {
    results := []
    m := ""
    Loop Files, dir "\*.ahk", "F" {
        fullPath := A_LoopFileFullPath
        name := SubStr(A_LoopFileName, 1, -4)
        window := ""
        icon := ""
        desc := ""
        version := ""
        update_url := ""
        try {
            content := FileRead(fullPath, "UTF-8")
            if RegExMatch(content, "`ami)^\s*;\s*@icon\s*:\s*(.+?)\s*$", &m) {
                icon := Trim(m[1])
            }
            if RegExMatch(content, "`ami)^\s*;\s*@name\s*:\s*(.+?)\s*$", &m) {
                rawName := Trim(m[1])
                if (icon = "" && RegExMatch(rawName, "^([\p{So}\p{Sk}]+)\s*(.+)$", &m)) {
                    icon := m[1]
                    name := Trim(m[2])
                } else {
                    name := rawName
                }
            }
            if RegExMatch(content, "`ami)^\s*;\s*@window\s*:\s*(.+?)\s*$", &m) {
                window := RTrim(Trim(m[1]), ".")
            }
            if RegExMatch(content, "`ami)^\s*;\s*@desc\s*:\s*(.+?)\s*$", &m) {
                desc := Trim(m[1])
            }
            if RegExMatch(content, "`ami)^\s*;\s*@version\s*:\s*(.+?)\s*$", &m) {
                version := Trim(m[1])
            }
            if RegExMatch(content, "`ami)^\s*;\s*@update_url\s*:\s*(.+?)\s*$", &m) {
                update_url := Trim(m[1])
            }
        }
        if (icon = "") {
            icon := "📄"
        }
        results.Push({name: name, path: fullPath, window: window, icon: icon, desc: desc, version: version, update_url: update_url})
    }
    return results
}

ShowWorkMenu(work, *) {
    m := Menu()
    m.Add("▶  Запустить", (*) => LaunchWork(work))
    m.Add("🔄  Перезапустить", RestartWork.Bind(work))
    m.Add("📝  Редактировать", (*) => Run('notepad.exe "' work.path '"'))
    m.Add("📂  Показать в папке", (*) => Run('explorer.exe /select,"' work.path '"'))
    wTitle := RTrim(Trim(work.window), ".")
    if (wTitle != "" && WinExist(wTitle)) {
        m.Add("⏹  Закрыть работу", (*) => WinClose(wTitle))
    }
    m.Add()
    m.Add("❌  Удалить", DeleteWork.Bind(work))
    mx := 0
    my := 0
    MouseGetPos(&mx, &my)
    m.Show(mx, my)
}

DeleteWork(work, *) {
    global MyGui
    if (MsgBox("Удалить файл «" work.name "»?", "Подтверждение", "YesNo Icon? Owner" MyGui.Hwnd) = "Yes") {
        try FileDelete(work.path)
    }
    RebuildLauncher()
    RefreshHeaderStatus(true)
}

LaunchWork(work, *) {
    global StatusText, g_WatchingWindow, StateFile, CLR_GOLD, CLR_RED
    if (!IsObject(StatusText)) {
        return
    }

    try StatusText.Value := "⏳  Запуск: " work.name " ..."
    SetHeaderStatus("⏳  ЗАПУСК...", CLR_GOLD)
    wTitle := RTrim(Trim(work.window), ".")

    if (!FileExist(work.path)) {
        try StatusText.Value := "✕  Файл не найден: " work.path
        return
    }

    if (wTitle != "" && WinExist(wTitle)) {
        try {
            WinActivate(wTitle)
            try StatusText.Value := "→  Активировано: " work.name
            IniWrite(A_Now, StateFile, "history", work.name)
            HideLauncherAndWatch(wTitle)
            return
        }
    }

    launchedPid := 0
    launched := false
    if (FileExist(A_AhkPath)) {
        try {
            p := Run('"' A_AhkPath '" "' work.path '"')
            if IsNumber(p)
                launchedPid := Integer(p)
            launched := true
        }
    }
    if (!launched) {
        try {
            p := Run(work.path)
            if IsNumber(p)
                launchedPid := Integer(p)
            launched := true
        }
    }
    if (!launched) {
        try {
            Run('explorer.exe "' work.path '"')
            launched := true
        } catch {
            return
        }
    }

    try StatusText.Value := "▶  Запущено: " work.name
    IniWrite(A_Now, StateFile, "history", work.name)

    watchTitle := ""
    if (wTitle != "") {
        if (WinExist(wTitle) || WinWait(wTitle, , 3)) {
            watchTitle := wTitle
        }
    }
    if (watchTitle = "" && launchedPid > 0) {
        if (WinWait("ahk_pid " launchedPid, , 3)) {
            watchTitle := WinGetTitle("ahk_pid " launchedPid)
        }
    }

    if (watchTitle = "") {
        return
    }

    HideLauncherAndWatch(watchTitle)
}

RestartWork(work, *) {
    wTitle := RTrim(Trim(work.window), ".")
    if (wTitle != "" && WinExist(wTitle)) {
        try WinClose(wTitle)
        if (!WinWaitClose(wTitle, , 3)) {
            try ProcessClose(WinGetPID(wTitle))
            Sleep(500)
        }
    }
    LaunchWork(work)
}

HideLauncherAndWatch(title) {
    global MyGui, g_WatchingWindow
    if (title = "" || !IsObject(MyGui)) {
        return
    }
    g_WatchingWindow := title
    try {
        DllCall("AnimateWindow", "Ptr", MyGui.Hwnd, "UInt", 180, "UInt", 0x80000 | 0x10000)
    }
    MyGui.Hide()
    SetTimer(WatchWorkClose, 500)
}

WatchWorkClose(*) {
    global MyGui, StatusText, g_WatchingWindow, CLR_GREEN
    if (g_WatchingWindow = "") {
        SetTimer(WatchWorkClose, 0)
        return
    }
    if (!WinExist(g_WatchingWindow)) {
        g_WatchingWindow := ""
        SetTimer(WatchWorkClose, 0)
        if (IsObject(MyGui) && MyGui.Hwnd) {
            try {
                MyGui.Show()
                DllCall("AnimateWindow", "Ptr", MyGui.Hwnd, "UInt", 180, "UInt", 0x80000)
            }
        }
        try {
            if (IsObject(StatusText)) {
                StatusText.Value := "Готов · Работа закрыта"
            }
        }
        RefreshHeaderStatus(true)
        UpdateRunningDots()
    }
}

OpenWorksFolder(*) {
    global WorksDir
    Run(WorksDir)
}

OpenUrl(url, *) {
    Run(url)
}

RebuildLauncher(*) {
    global MyGui, g_UpdateCenterOpen
    g_UpdateCenterOpen := false
    isVis := false
    if (IsObject(MyGui)) {
        try isVis := DllCall("IsWindowVisible", "Ptr", MyGui.Hwnd)
        try MyGui.Destroy()
        MyGui := ""
    }
    FreeTrackedBitmaps()
    BuildLauncher()
    if (IsObject(MyGui) && !isVis) {
        try MyGui.Hide()
    }
}

FindCaptchaExe() {
    for p in [
        A_ScriptDir "\CaptchaSolver.exe",
        A_ScriptDir "\CaptchaSolver\CaptchaSolver.exe",
        A_ScriptDir "\Tesseract-OCR\CaptchaSolver.exe",
        A_ScriptDir "\build\CaptchaSolver.exe"
    ] {
        if (FileExist(p)) {
            return p
        }
    }
    return ""
}

OpenCaptchaSolver(*) {
    global CAPTCHA_WINDOW_TITLE, LogFile

    logCap(msg) {
        global LogFile
        try FileAppend(FormatTime(A_Now, "yyyy-MM-dd HH:mm:ss") " | CAPTCHA: " msg "`n", LogFile, "UTF-8")
    }

    if WinExist("ahk_exe CaptchaSolver.exe") {
        logCap("окно CaptchaSolver уже открыто, активирую")
        try {
            hwnd := WinExist("ahk_exe CaptchaSolver.exe")
            if (WinGetMinMax("ahk_id " hwnd) = -1)
                WinRestore("ahk_id " hwnd)
            WinActivate("ahk_id " hwnd)
            WinWaitActive("ahk_id " hwnd, , 2)
        } catch as e {
            logCap("WinActivate упал: " e.Message)
        }
        return
    }

    foundPath := FindCaptchaExe()
    if (foundPath = "") {
        logCap("CaptchaSolver.exe НЕ НАЙДЕН. Искал в: " A_ScriptDir)
        ShowToast("Ошибка", "CaptchaSolver.exe не найден!`n`nЛаунчер попробует скачать его из Release при следующем запуске.`nИли положите его вручную рядом с Launcher.ahk.", "error")
        return
    }

    logCap("запуск: " foundPath)
    exeDir := ""
    SplitPath(foundPath, , , &exeDir)

    started := false
    try {
        Run('"' foundPath '"', exeDir)
        logCap("Run() OK")
        started := true
    } catch as e {
        logCap("Run() ошибка: " e.Message " | " e.What)
        try {
            shell := ComObject("Shell.Application")
            shell.ShellExecute(foundPath, "", exeDir, "open", 1)
            logCap("ShellExecute fallback OK")
            started := true
        } catch as e2 {
            logCap("ShellExecute тоже упал: " e2.Message)
        }
    }

    if (!started) {
        ShowToast("Ошибка", "Не удалось запустить CaptchaSolver.exe`n`nСм. launcher.log", "error")
        return
    }

    logCap("жду появления окна до 25 сек...")
    deadline := A_TickCount + 25000
    found := false
    notRunningStreak := 0
    while (A_TickCount < deadline) {
        if WinExist("ahk_exe CaptchaSolver.exe") {
            found := true
            break
        }
        if (ProcessExist("CaptchaSolver.exe")) {
            notRunningStreak := 0
        } else {
            notRunningStreak++
            if (notRunningStreak >= 8)
                break
        }
        Sleep(200)
    }

    if (found) {
        logCap("окно появилось")
        try {
            hwnd := WinExist("ahk_exe CaptchaSolver.exe")
            if (WinGetMinMax("ahk_id " hwnd) = -1)
                WinRestore("ahk_id " hwnd)
            WinActivate("ahk_id " hwnd)
            WinWaitActive("ahk_id " hwnd, , 2)
        } catch as e {
            logCap("активация упала: " e.Message)
        }
        return
    }

    if !ProcessExist("CaptchaSolver.exe") {
        logCap("процесс CaptchaSolver.exe не запущен (упал)")
        ShowToast("Ошибка", "CaptchaSolver.exe не запустился.`n`nЗапустите вручную, чтобы увидеть ошибку.`nЛог: solver_data\solver.log", "error")
    } else {
        logCap("процесс жив, но окно не найдено за 25 сек")
        ShowToast("Внимание", "CaptchaSolver.exe запущен, но окно не появилось.`n`nВозможно, оно свёрнуто или скрыто.`nПроверьте Alt+Tab.", "info")
    }
}