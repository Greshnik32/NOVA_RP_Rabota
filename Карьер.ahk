#Requires AutoHotkey v2.0
#SingleInstance Force

; ============================================================
;  Защита от снятия хуков Windows (LowLevelHooksTimeout)
; ============================================================
#MaxThreads 255
#MaxThreadsPerHotkey 1
SetKeyDelay(-1, -1)
ProcessSetPriority("AboveNormal")

#Warn All
#UseHook
#Include lib\Common.ahk

; @icon: ⛏️
; @name: Карьер
; @window: ⛏️ Карьер
; @desc: E старт/стоп · бот жмёт E/У · F10 скрыть · F2 выход
; @version: 3.1
; @update_url: https://raw.githubusercontent.com/Greshnik32/N_RP_Rabota/refs/heads/Full/updates.txt

if !A_IsAdmin {
    try {
        Run('*RunAs "' A_ScriptFullPath '"')
        ExitApp()
    } catch {
        MsgBox(
            "Скрипт запущен без прав администратора.`n`n"
            "Если игра тоже запущена от админа, нажатия E/F10/F2 НЕ будут "
            "доходить до бота.`n`nРекомендуется перезапустить от имени "
            "администратора.", "Карьер — предупреждение", "Icon!")
    }
}

SendMode("Event")
SetKeyDelay(30, 30)

global running         := false
global g_SessionCycles := 0
global g_StartTime     := 0
global g_HoldTime      := 5.0
global g_PreDelay      := 0.0
global g_HitTime       := 7.0 ; Изменено на 7 секунд по умолчанию
global E_SCAN          := "sc012"
global g_Holding       := false
global g_BotGeneration := 0
global g_BotTimer      := 0

global MyGui := ""
global StatusText := ""
global StatsCyclesText := ""
global StatsTimeText := ""
global StartBtn := ""
global EditHold := ""
global EditPre := ""
global EditHit := ""
global AdminBadge := ""
global StateFile := A_ScriptDir "\career.ini"

LoadSettingsSilent()
BuildGui()
OnExit((*) => OnAppExit())
SetTimer(WatchdogTimer, 1000)
SetTimer(AutoSave, 30000)

#HotIf IsGameActive()
$E:: {
    Critical("On")
    try ToggleBot()
    finally Critical("Off")
}
#HotIf

F10:: ToggleShowHide()
F2::  ExitBot()

OnAppExit(*) {
    global running, g_BotGeneration, g_BotTimer
    running := false
    g_BotGeneration++
    if (IsObject(g_BotTimer) && g_BotTimer != 0) {
        SetTimer(g_BotTimer, 0)
    }
    ReleaseE()
    A_IconHidden := true
    try {
        ReadGuiValues()
        SaveSettingsSilent()
    }
}

AutoSave(*) {
    try {
        ReadGuiValues()
        SaveSettingsSilent()
    }
}

WatchdogTimer(*) {
    global g_Holding, running
    if (g_Holding && !running) {
        ReleaseE()
    }
}

ReleaseE() {
    global g_Holding, E_SCAN
    try Send("{" E_SCAN " up}")
    g_Holding := false
}

HoldE() {
    global g_Holding, E_SCAN
    g_Holding := true
    try {
        Send("{" E_SCAN " down}")
    } catch {
        g_Holding := false
        throw
    }
}

ReadGuiValues() {
    global g_HoldTime, g_PreDelay, g_HitTime, EditHold, EditPre, EditHit
    if IsObject(EditHold)
        g_HoldTime := Max(SafeFloat(EditHold.Value, 5), 0.1)
    if IsObject(EditPre)
        g_PreDelay := Max(SafeFloat(EditPre.Value, 0), 0)
    if IsObject(EditHit)
        g_HitTime := Max(SafeFloat(EditHit.Value, 7), 0) ; Фоллбэк на 7
}

UpdateStatsUI() {
    global StatsCyclesText, StatsTimeText, g_SessionCycles, g_StartTime, running
    if !IsObject(StatsCyclesText) || !IsObject(StatsTimeText)
        return
    StatsCyclesText.Value := g_SessionCycles
    if (running && g_StartTime > 0) {
        secs := Floor((A_TickCount - g_StartTime) / 1000)
        
        h := Floor(secs / 3600)
        m := Floor(Mod(secs, 3600) / 60)
        s := Mod(secs, 60)
        if (h > 0)
            StatsTimeText.Value := Format("{}:{:02d}:{:02d}", h, m, s)
        else
            StatsTimeText.Value := Format("{:02d}:{:02d}", m, s)
            
    } else {
        StatsTimeText.Value := "00:00"
    }
}

BuildGui() {
    global MyGui, StatusText, StatsCyclesText, StatsTimeText, StartBtn, AdminBadge
    global EditHold, EditPre, EditHit
    global CLR_BG, CLR_CARD, CLR_GOLD, CLR_TEXT, CLR_TEXT_DIM, CLR_GREEN, CLR_RED
    global g_HoldTime, g_PreDelay, g_HitTime

    MyGui := Gui("+AlwaysOnTop -Resize -MaximizeBox", "⛏️ Карьер")
    MyGui.BackColor := CLR_BG
    MyGui.MarginX := 15
    MyGui.MarginY := 15
    MyGui.SetFont("s10", "Segoe UI")

    bannerBmp := DrawBannerBitmap(580, 72, "0d0b08", "1a1410", "E8B339")
    bannerOk := false
    if (bannerBmp) {
        try {
            MyGui.Add("Picture", "x0 y0 w580 h72", "HBITMAP:*" . bannerBmp)
            bannerOk := true
        }
    }
    if (!bannerOk)
        MyGui.Add("Text", Format("x0 y0 w580 h72 Background{}", CLR_BG), "")

    MyGui.Add("Text", Format("x-15 y-15 w620 h3 Background{}", CLR_GOLD), "")

    title := MyGui.Add("Text", "x15 y10 w250 h30 BackgroundTrans", "⛏️ Карьер")
    title.SetFont(Format("s16 Bold c{}", CLR_GOLD), "Segoe UI")

    sub := MyGui.Add("Text", "x20 y42 w300 h20 BackgroundTrans", "АВТОМАТИЗАЦИЯ ДОБЫЧИ")
    sub.SetFont(Format("s8 Bold c{}", CLR_TEXT_DIM), "Segoe UI")

    AdminBadge := MyGui.Add("Text", Format("x400 y15 w165 h22 +0x200 Center Background{}", CLR_CARD), "")
    AdminBadge.SetFont("s8 Bold", "Segoe UI")
    if A_IsAdmin {
        AdminBadge.Opt("c" CLR_GREEN)
        AdminBadge.Value := "🛡 АДМИН"
    } else {
        AdminBadge.Opt("c" CLR_RED)
        AdminBadge.Value := "⚠ БЕЗ АДМИНА"
    }

    MyGui.Add("Text", Format("x15 y85 w550 h140 Background{}", CLR_CARD), "")

    MyGui.Add("Text", Format("x30 y100 w220 Background{} c{}", CLR_CARD, CLR_TEXT), "Время зажатия клавиши (сек):")
    EditHold := MyGui.Add("Edit", Format("x260 y97 w80 h26 Center Background{} c{} -E0x200", CLR_BG, CLR_TEXT), Format("{:.2f}", g_HoldTime))

    MyGui.Add("Text", Format("x30 y135 w220 Background{} c{}", CLR_CARD, CLR_TEXT), "Пауза ПЕРЕД нажатием (сек):")
    EditPre := MyGui.Add("Edit", Format("x260 y132 w80 h26 Center Background{} c{} -E0x200", CLR_BG, CLR_TEXT), Format("{:.2f}", g_PreDelay))

    MyGui.Add("Text", Format("x30 y170 w220 Background{} c{}", CLR_CARD, CLR_TEXT), "Пауза ПОСЛЕ — удары (сек):")
    EditHit := MyGui.Add("Edit", Format("x260 y167 w80 h26 Center Background{} c{} -E0x200", CLR_BG, CLR_TEXT), Format("{:.2f}", g_HitTime))

    DarkMode(EditHold)
    DarkMode(EditPre)
    DarkMode(EditHit)

    MyGui.Add("Text", Format("x15 y235 w550 h85 Background{}", CLR_CARD), "")

    MyGui.Add("Text", Format("x30 y250 w160 Background{} c{}", CLR_CARD, CLR_TEXT_DIM), "Циклов за сессию:")
    StatsCyclesText := MyGui.Add("Text", Format("x200 y250 w150 Background{} c{}", CLR_CARD, CLR_GOLD), "0")
    StatsCyclesText.SetFont("s11 Bold")

    MyGui.Add("Text", Format("x30 y282 w160 Background{} c{}", CLR_CARD, CLR_TEXT_DIM), "Время в работе:")
    StatsTimeText := MyGui.Add("Text", Format("x200 y282 w150 Background{} c{}", CLR_CARD, CLR_GREEN), "00:00")
    StatsTimeText.SetFont("s11 Bold")

    yBtn := 335

    StartBtn := MyGui.Add("Text", Format("x15 y{} w170 h38 +0x200 +0x100 Center Background{} c{}", yBtn, CLR_CARD, CLR_GOLD), "▶ Запустить (E)")
    StartBtn.SetFont("s11 Bold", "Segoe UI")
    StartBtn.OnEvent("Click", ToggleBot)

    saveBtn := MyGui.Add("Text", Format("x195 y{} w115 h38 +0x200 +0x100 Center Background{} c{}", yBtn, CLR_CARD, CLR_TEXT), "💾 Сохранить")
    saveBtn.OnEvent("Click", SaveSettings)

    loadBtn := MyGui.Add("Text", Format("x320 y{} w115 h38 +0x200 +0x100 Center Background{} c{}", yBtn, CLR_CARD, CLR_TEXT), "📂 Загрузить")
    loadBtn.OnEvent("Click", LoadSettings)

    hideBtn := MyGui.Add("Text", Format("x445 y{} w120 h38 +0x200 +0x100 Center Background{} c{}", yBtn, CLR_CARD, CLR_GOLD), "👁 Скрыть (F10)")
    hideBtn.OnEvent("Click", ToggleShowHide)

    yStatus := yBtn + 55
    StatusText := MyGui.Add("Text", Format("x20 y{} w540", yStatus), "Готов. Нажмите E (или У) для старта.")
    StatusText.SetFont(Format("s9 c{}", CLR_TEXT_DIM), "Segoe UI")

    yHelp1 := yStatus + 25
    MyGui.Add("Text", Format("x20 y{} w540 c{}", yHelp1, CLR_TEXT_DIM),
        "E / У — старт/стоп (только в окне игры)  ·  F10 — скрыть  ·  F2 — выход")
    MyGui.Add("Text", Format("x20 y{} w540 c{}", yHelp1 + 18, CLR_TEXT_DIM),
        "Бот зажимает ту же клавишу E/У в игре — скан-код, работает в любой раскладке.")

    MyGui.Add("Text", Format("x-15 y{} w620 h3 Background{}", yHelp1 + 65, CLR_GOLD), "")

    authorTxt := MyGui.Add("Text", Format("x15 y{} w550 h16 Center Background{} c{}", yHelp1 + 73, CLR_BG, CLR_GOLD), "Автор: GRESHNIK32")
    authorTxt.SetFont("s9 Bold", "Segoe UI")

    MyGui.OnEvent("Close", (*) => ExitApp())
    MyGui.Show(Format("w580 h{}", yHelp1 + 100))

    try DllCall("dwmapi\DwmSetWindowAttribute", "Ptr", MyGui.Hwnd, "UInt", 33, "Int*", 2, "UInt", 4)
    try DllCall("dwmapi\DwmSetWindowAttribute", "Ptr", MyGui.Hwnd, "UInt", 20, "Int*", 1, "UInt", 4)

    UpdateStatsUI()
}

ToggleBot(*) {
    global running, StartBtn, CLR_CARD, CLR_GREEN, CLR_GOLD, CLR_RED
    global g_SessionCycles, g_StartTime, E_SCAN, g_BotGeneration, g_BotTimer

    if (running) {
        running := false
        g_BotGeneration++
        if (IsObject(g_BotTimer) && g_BotTimer != 0) {
            SetTimer(g_BotTimer, 0)
            g_BotTimer := 0
        }
        SetTimer(UpdateStatsUI, 0)
        ReleaseE()
        StartBtn.Text := "▶ Запустить (E)"
        StartBtn.Opt(Format("Background{} c{}", CLR_CARD, CLR_GOLD))
        SetStatus("Остановлено. Циклов: " g_SessionCycles, CLR_GOLD)
        try SoundBeep(400, 80)
        return
    }

    ReadGuiValues()

    if !TryActivateGame() {
        SetStatus("⚠ Игра не найдена — откройте игру и повторите E", CLR_RED)
        try SoundBeep(300, 200)
        return
    }

    while GetKeyState(E_SCAN, "P")
        Sleep(20)
    Sleep(200)

    running         := true
    g_SessionCycles := 0
    g_StartTime     := A_TickCount

    StartBtn.Text := "■ Остановить (E)"
    StartBtn.Opt(Format("Background1A3A1A c{}", CLR_GREEN))
    SetStatus("Работает... (F10 — скрыть окно)", CLR_GREEN)
    UpdateStatsUI()
    try SoundBeep(800, 100)

    SetTimer(UpdateStatsUI, 500)

    gen := ++g_BotGeneration
    g_BotTimer := BotLoop.Bind(gen)
    SetTimer(g_BotTimer, -1)
}

BotLoop(gen) {
    global running, g_HoldTime, g_PreDelay, g_HitTime
    global g_SessionCycles, CLR_GOLD, g_BotGeneration

    while (running && gen = g_BotGeneration) {
        if !IsGameActive() {
            SetStatus("⏸ Пауза — игра не в фокусе", CLR_GOLD)
            SleepChunks(500, () => running && gen = g_BotGeneration)
            continue
        }

        if (g_PreDelay > 0) {
            SleepChunks(Round(g_PreDelay * 1000), () => running && gen = g_BotGeneration)
            if (!running || gen != g_BotGeneration)
                break
        }
        if (!running || gen != g_BotGeneration)
            break

        ; --- Нажатие с гарантированным release ---
        try {
            HoldE()
            SleepChunks(Round(g_HoldTime * 1000), () => running && gen = g_BotGeneration)
        } finally {
            ReleaseE()
        }

        if (!running || gen != g_BotGeneration)
            break

        if (g_HitTime > 0) {
            SleepChunks(Round(g_HitTime * 1000), () => running && gen = g_BotGeneration)
            if (!running || gen != g_BotGeneration)
                break
        }

        g_SessionCycles += 1
        SetStatus(Format("Работает... Циклов: {}", g_SessionCycles), CLR_GOLD)
        UpdateStatsUI()
    }

    ; Страховка при выходе из цикла
    if (gen = g_BotGeneration)
        ReleaseE()
}

ToggleShowHide(*) {
    global MyGui
    if !IsObject(MyGui)
        return
    if DllCall("IsWindowVisible", "Ptr", MyGui.Hwnd)
        MyGui.Hide()
    else
        MyGui.Show()
}

ExitBot(*) {
    global running, g_BotGeneration
    running := false
    g_BotGeneration++
    ReleaseE()
    ExitApp()
}

SaveSettings(*) {
    global StateFile, CLR_GREEN, CLR_RED
    ReadGuiValues()
    if SaveSettingsSilent()
        SetStatus("Сохранено в " StateFile, CLR_GREEN)
    else
        SetStatus("Ошибка сохранения", CLR_RED)
}

SaveSettingsSilent() {
    global g_HoldTime, g_PreDelay, g_HitTime, StateFile
    content := Format("HoldTime={:.3f}`nPreDelay={:.3f}`nHitTime={:.3f}`n", g_HoldTime, g_PreDelay, g_HitTime)
    try {
        f := FileOpen(StateFile, "w", "UTF-8")
        f.Write(content)
        f.Close()
        return true
    } catch {
        return false
    }
}

LoadSettings(*) {
    global EditHold, EditPre, EditHit, g_HoldTime, g_PreDelay, g_HitTime
    global StateFile, CLR_GREEN, CLR_RED
    if !LoadSettingsSilent() {
        SetStatus("Файл не найден: " StateFile, CLR_RED)
        return
    }
    EditHold.Value := Format("{:.2f}", g_HoldTime)
    EditPre.Value  := Format("{:.2f}", g_PreDelay)
    EditHit.Value  := Format("{:.2f}", g_HitTime)
    SetStatus("Загружено из " StateFile, CLR_GREEN)
}

LoadSettingsSilent() {
    global g_HoldTime, g_PreDelay, g_HitTime, StateFile
    try {
        if !FileExist(StateFile)
            return false
        for line in StrSplit(FileRead(StateFile, "UTF-8"), "`n", "`r") {
            if RegExMatch(line, "^HoldTime=([\d.]+)", &m)
                g_HoldTime := Float(m[1])
            if RegExMatch(line, "^PreDelay=([\d.]+)", &m)
                g_PreDelay := Float(m[1])
            if RegExMatch(line, "^HitTime=([\d.]+)", &m)
                g_HitTime := Float(m[1])
        }
        return true
    } catch {
        return false
    }
}
