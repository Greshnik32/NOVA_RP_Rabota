#Requires AutoHotkey v2.0

; Отключаем VarUnset для этого файла — ложные срабатывания на вызовах
; функций, определённых ниже (DownloadFile, FetchUpdate и т.п.).
; В конце файла предупреждение восстанавливается.
#Warn VarUnset, Off

; --- ГЛОБАЛЬНЫЕ ПЕРЕМЕННЫЕ ДЛЯ СВЯЗИ С LAUNCHER.AHK ---
global LAUNCHER_VERSION, CAPTCHA_VERSION, LAUNCHER_UPDATE_URL
global g_WorkCtrls, g_UpdateCenterOpen, g_SpinnerActive, UpdBtn, MyGui
global WorksDir, BackupDir, LauncherBackupDir, StateFile, LogFile
global CLR_BG, CLR_CARD, CLR_GOLD, CLR_TEXT, CLR_TEXT_DIM, CLR_GREEN, CLR_RED, FONT_MAIN

global UPDATER_URL := "https://raw.githubusercontent.com/Greshnik32/NOVA_RP_Rabota/refs/heads/Full/Updater.ahk"

; ============================================================
;  ЛОГИКА ОБНОВЛЕНИЙ
; ============================================================
CheckAllUpdates(silent := false) {
    global LAUNCHER_VERSION, CAPTCHA_VERSION, LAUNCHER_UPDATE_URL, g_WorkCtrls, g_UpdateCenterOpen, MyGui, g_SpinnerActive, UpdBtn, WorksDir, BackupDir

    if (g_UpdateCenterOpen) {
        return
    }
    g_SpinnerActive := true
    SetTimer(AnimateSpinner, 150)

    needRebuild := false

    try {
        mainPath := A_Temp "\_nova_upd_main_" A_TickCount ".txt"
        mainJob := {
            pid: DownloadToFileAsync(LAUNCHER_UPDATE_URL, mainPath),
            path: mainPath,
            url: LAUNCHER_UPDATE_URL
        }

        workJobs := []
        for entry in g_WorkCtrls {
            work := entry.work
            if (!(work.HasProp("update_url") && work.update_url != "" && work.HasProp("version") && work.version != "")) {
                continue
            }
            tmp := A_Temp "\_nova_upd_w_" A_TickCount "_" A_Index ".txt"
            pid := DownloadToFileAsync(work.update_url, tmp)
            workJobs.Push({work: work, path: tmp, pid: pid, url: work.update_url})
        }

        mainText := WaitAndReadJob(mainJob)
        lSections := ParseUpdateFile(mainText)

        for job in workJobs {
            job.text := WaitAndReadJob(job)
        }

        updates := []
        launcherUpd := false
        captchaUpd := false
        toDelete := []

        lSect := FindSection(lSections, true, "Launcher", "Лаунчер", "NOVA RP Лаунчер")
        if (IsObject(lSect)) {
            if (lSect.version != "" && lSect.url != "" && CompareVersions(LAUNCHER_VERSION, lSect.version) < 0) {
                launcherUpd := {type: "launcher", name: "NOVA RP Лаунчер", old: LAUNCHER_VERSION, new: lSect.version, url: lSect.url, bgurl: lSect.bgurl, log: lSect.log}
            }
        }

        cSect := FindSection(lSections, false, "CaptchaSolver", "Капча")
        if (IsObject(cSect)) {
            exePath := FindCaptchaExe()
            realCapVer := (exePath != "") ? GetCaptchaVersionFromExe(exePath) : ""
            if (realCapVer = "") {
                realCapVer := CAPTCHA_VERSION
            }
            if (cSect.version != "" && cSect.url != "" && CompareVersions(realCapVer, cSect.version) < 0) {
                captchaUpd := {type: "captcha", name: "🛡️ Решатель капчи", old: realCapVer, new: cSect.version, url: cSect.url, log: cSect.log}
            }
        }

        for job in workJobs {
            work := job.work
            wSections := ParseUpdateFile(job.text)
            basename := ""
            SplitPath(work.path, , , , &basename)
            wSect := FindSection(wSections, false, basename, work.name)
            if (!IsObject(wSect)) {
                continue
            }
            if (wSect.del) {
                toDelete.Push({work: work, basename: basename})
                continue
            }
            if (wSect.version != "" && wSect.url != "" && CompareVersions(work.version, wSect.version) < 0) {
                updates.Push({type: "work", name: work.name, old: work.version, new: wSect.version, url: wSect.url, log: wSect.log, path: work.path, icon: work.icon})
                if (!(work.HasProp("hasUpdate") && work.hasUpdate)) {
                    work.hasUpdate := true
                    needRebuild := true
                }
            } else {
                if (work.HasProp("hasUpdate") && work.hasUpdate) {
                    work.hasUpdate := false
                    needRebuild := true
                }
            }
        }

        deletedCount := 0
        for item in toDelete {
            try {
                bakName := item.basename "_deleted_" FormatTime(A_Now, "yyyyMMdd_HHmmss") ".ahk"
                if FileExist(item.work.path) {
                    try FileCopy(item.work.path, BackupDir "\" bakName)
                }
                try FileDelete(item.work.path)
                deletedCount++
                needRebuild := true
            } catch {
            }
        }

        for secName, sect in lSections {
            low := StrLower(secName)
            if (low = "launcher" || low = "лаунчер" || low = "default" || low = "nova rp лаунчер" || low = "captchasolver" || low = "капча") {
                continue
            }
            if (!IsObject(sect) || sect.version = "" || sect.url = "" || sect.del) {
                continue
            }
            isInstalled := false
            for entry in g_WorkCtrls {
                basename := ""
                SplitPath(entry.work.path, , , , &basename)
                if (StrLower(basename) = low || StrLower(entry.work.name) = low) {
                    isInstalled := true
                    break
                }
            }
            if (!isInstalled) {
                updates.Push({type: "install", name: secName, old: "", new: sect.version, url: sect.url, log: sect.log, path: WorksDir "\" secName ".ahk", icon: "📥"})
            }
        }

        if (deletedCount > 0) {
            ShowToast("Удалено", Format("Работ удалено: {}", deletedCount), "info")
            RefreshHeaderStatus(true)
        }

        if (needRebuild) {
            RebuildLauncher()
        }

        if (launcherUpd || captchaUpd || updates.Length > 0) {
            g_UpdateCenterOpen := true
            ShowUpdatesCenter(launcherUpd, captchaUpd, updates)
        } else if (!silent && deletedCount = 0) {
            ShowToast("Обновления", "У вас установлена последняя версия!", "info")
        }
    } finally {
        g_SpinnerActive := false
        SetTimer(AnimateSpinner, 0)
        try {
            if (IsObject(UpdBtn))
                UpdBtn.Text := "🔄 Обн."
        }
    }
}

AnimateSpinner(*) {
    global UpdBtn, g_SpinnerActive
    static frames := ["⏳", "⌛"]
    static idx := 1
    if (!g_SpinnerActive || !IsObject(UpdBtn)) {
        return
    }
    try UpdBtn.Text := frames[idx]
    idx := (idx = 1) ? 2 : 1
}

ShowUpdatesCenter(launcherUpd, captchaUpd, updates) {
    global CLR_BG, CLR_CARD, CLR_GOLD, CLR_TEXT, CLR_TEXT_DIM, CLR_GREEN, g_UpdateCenterOpen, FONT_MAIN, MyGui

    uGui := Gui("+AlwaysOnTop -Resize -MaximizeBox", "Центр обновлений")
    try {
        if (IsObject(MyGui) && MyGui.Hwnd)
            uGui.Opt("+Owner" MyGui.Hwnd)
    }
    uGui.BackColor := CLR_BG
    uGui.MarginX := 15
    uGui.MarginY := 15
    uGui.SetFont("s10", FONT_MAIN)
    uGui.Add("Text", Format("x-15 y-15 w550 h3 Background{}", CLR_GOLD), "")

    t1 := uGui.Add("Text", Format("x15 y15 w500 h30 Background{} c{}", CLR_BG, CLR_GOLD), "🚀 Доступны обновления!")
    t1.SetFont("s14 Bold")

    y := 60
    cardH := 120
    cardGap := 10

    if (IsObject(launcherUpd)) {
        uGui.Add("Text", Format("x15 y{} w520 h{} Background{}", y, cardH, CLR_CARD), "")
        uGui.Add("Text", Format("x30 y{} w480 h22 Background{} c{}", y+10, CLR_CARD, CLR_TEXT), launcherUpd.name).SetFont("s10 Bold")
        uGui.Add("Text", Format("x30 y{} w480 h18 Background{} c{}", y+35, CLR_CARD, CLR_GREEN), "v" launcherUpd.old "  →  v" launcherUpd.new)
        if (launcherUpd.log != "") {
            uGui.Add("Text", Format("x30 y{} w480 h60 Background{} c{} +Wrap", y+57, CLR_CARD, CLR_TEXT_DIM), "📝 " launcherUpd.log).SetFont("s9")
        }
        btn := uGui.Add("Text", Format("x455 y{} w70 h24 +0x200 +0x100 Center Background{} c{}", y+10, CLR_BG, CLR_GOLD), "Обновить")
        btn.OnEvent("Click", (*) => UpdateLauncher(launcherUpd.url, A_ScriptFullPath, uGui, launcherUpd.bgurl))
        y += cardH + cardGap
    }

    if (IsObject(captchaUpd)) {
        uGui.Add("Text", Format("x15 y{} w520 h{} Background{}", y, cardH, CLR_CARD), "")
        uGui.Add("Text", Format("x30 y{} w480 h22 Background{} c{}", y+10, CLR_CARD, CLR_TEXT), captchaUpd.name).SetFont("s10 Bold")
        uGui.Add("Text", Format("x30 y{} w480 h18 Background{} c{}", y+35, CLR_CARD, CLR_GREEN), "v" captchaUpd.old "  →  v" captchaUpd.new)
        if (captchaUpd.log != "") {
            uGui.Add("Text", Format("x30 y{} w480 h60 Background{} c{} +Wrap", y+57, CLR_CARD, CLR_TEXT_DIM), "📝 " captchaUpd.log).SetFont("s9")
        }
        btn := uGui.Add("Text", Format("x455 y{} w70 h24 +0x200 +0x100 Center Background{} c{}", y+10, CLR_BG, CLR_GOLD), "Обновить")
        btn.OnEvent("Click", (*) => UpdateCaptchaSolver(captchaUpd.url, captchaUpd.new, uGui))
        y += cardH + cardGap
    }

    for u in updates {
        uGui.Add("Text", Format("x15 y{} w520 h{} Background{}", y, cardH, CLR_CARD), "")
        uGui.Add("Text", Format("x30 y{} w480 h22 Background{} c{}", y+10, CLR_CARD, CLR_TEXT), u.icon " " u.name).SetFont("s10 Bold")
        isInstall := (u.HasProp("type") && u.type = "install")
        uGui.Add("Text", Format("x30 y{} w480 h18 Background{} c{}", y+35, CLR_CARD, CLR_GREEN), isInstall ? "🆕 Новая работа  ·  v" u.new : "v" u.old "  →  v" u.new)
        if (u.log != "") {
            uGui.Add("Text", Format("x30 y{} w480 h60 Background{} c{} +Wrap", y+57, CLR_CARD, CLR_TEXT_DIM), "📝 " u.log).SetFont("s9")
        }
        btnLabel := isInstall ? "Установить" : "Обновить"
        btn := uGui.Add("Text", Format("x455 y{} w70 h24 +0x200 +0x100 Center Background{} c{}", y+10, CLR_BG, CLR_GOLD), btnLabel)
        btn.OnEvent("Click", UpdateWork.Bind(u, uGui))
        y += cardH + cardGap
    }

    y += 10
    if (updates.Length > 0) {
        btnAll := uGui.Add("Text", Format("x15 y{} w250 h40 +0x200 +0x100 Center Background{} c{}", y, CLR_GOLD, CLR_BG), "Установить / обновить всё")
        btnAll.SetFont("s10 Bold")
        btnAll.OnEvent("Click", UpdateAllWorks.Bind(updates, uGui))
    }

    closeHandler(*) {
        global g_UpdateCenterOpen
        g_UpdateCenterOpen := false
        try uGui.Destroy()
    }

    btnClose := uGui.Add("Text", Format("x285 y{} w250 h40 +0x200 +0x100 Center Background{} c{}", y, CLR_CARD, CLR_TEXT), "Закрыть")
    btnClose.OnEvent("Click", closeHandler)
    uGui.OnEvent("Close", closeHandler)
    uGui.OnEvent("Escape", closeHandler)
    
    uGui.Show(Format("w550 h{} Center", y + 60))
    try WinActivate("ahk_id " uGui.Hwnd)
    SetAcrylic(uGui.Hwnd)
}

UpdateCaptchaSolver(dlUrl, newVersion, uGui) {
    global CLR_BG, CLR_GOLD, CLR_CARD, g_UpdateCenterOpen, FONT_MAIN, CAPTCHA_VERSION, StateFile, MyGui
    g_UpdateCenterOpen := false
    uGui.Destroy()

    targetPath := FindCaptchaExe()
    if (targetPath = "") {
        targetPath := A_ScriptDir "\CaptchaSolver.exe"
    }

    pGui := Gui("+AlwaysOnTop -Resize -MaximizeBox", "Обновление капчи...")
    try {
        if (IsObject(MyGui) && MyGui.Hwnd)
            pGui.Opt("+Owner" MyGui.Hwnd)
    }
    pGui.BackColor := CLR_BG
    pGui.SetFont("s10", FONT_MAIN)
    pGui.Add("Text", Format("x15 y15 w300 c{} Background{}", CLR_GOLD, CLR_BG), "Скачивание новой версии...")
    pBar := pGui.Add("Progress", Format("x15 y45 w300 h20 -Theme Background{} c{}", CLR_CARD, CLR_GOLD), 0)
    pGui.OnEvent("Escape", (*) => "")
    pGui.Show("w330 h80 Center")
    try WinActivate("ahk_id " pGui.Hwnd)
    SetAcrylic(pGui.Hwnd)

    tempFile := targetPath ".new"
    try DownloadFile(dlUrl, tempFile)
    catch {
        ShowToast("Ошибка", "Не удалось скачать обновление", "error")
        try FileDelete(tempFile)
        pGui.Destroy()
        return
    }
    pBar.Value := 50

    try ProcessClose("CaptchaSolver.exe")
    Loop 20 {
        if (!ProcessExist("CaptchaSolver.exe")) {
            break
        }
        Sleep(500)
    }

    replaced := false
    Loop 10 {
        try {
            if FileExist(targetPath) {
                FileDelete(targetPath)
            }
            FileMove(tempFile, targetPath)
            replaced := true
            break
        } catch {
            Sleep(500)
        }
    }

    if (!replaced || !FileExist(targetPath)) {
        ShowToast("Ошибка", "Не удалось заменить файл. Закройте CaptchaSolver вручную.", "error")
        try FileDelete(tempFile)
        pGui.Destroy()
        return
    }

    altPath := (targetPath = A_ScriptDir "\CaptchaSolver.exe") ? A_ScriptDir "\Tesseract-OCR\CaptchaSolver.exe" : A_ScriptDir "\CaptchaSolver.exe"
    if (FileExist(altPath)) {
        try FileDelete(altPath)
    }

    pBar.Value := 100
    Sleep(300)
    pGui.Destroy()

    ShowToast("Успех", "Решатель капчи обновлён до v" newVersion, "success")
    CAPTCHA_VERSION := newVersion
    try IniWrite(newVersion, StateFile, "captcha", "version")
    RefreshHeaderStatus(true)

    if (MsgBox("Обновление успешно! Запустить решатель сейчас?", "Успех", "YesNo Icon?") = "Yes") {
        OpenCaptchaSolver()
    }
}

DownloadWork(u) {
    global BackupDir
    ext := ""
    name_no_ext := ""
    SplitPath(u.path, , , &ext, &name_no_ext)
    tempFile := A_Temp "\" name_no_ext "_update." ext
    if (FileExist(u.path) && DirExist(BackupDir)) {
        bakName := name_no_ext "_" FormatTime(A_Now, "yyyyMMdd_HHmmss") "." ext
        try FileCopy(u.path, BackupDir "\" bakName)
        backups := []
        Loop Files, BackupDir "\" name_no_ext "_*." ext, "F" {
            backups.Push(A_LoopFilePath)
        }
        if (backups.Length > 5) {
            Sort(backups)
            Loop backups.Length - 5 {
                try FileDelete(backups[A_Index])
            }
        }
    }
    try DownloadFile(u.url, tempFile)
    catch {
        try FileDelete(tempFile)
        throw
    }
    try FileDelete(u.path)
    FileMove(tempFile, u.path)
}

UpdateWork(u, uGui, *) {
    global g_UpdateCenterOpen
    try {
        DownloadWork(u)
        g_UpdateCenterOpen := false
        ShowToast("Успех", u.name " обновлена до v" u.new, "success")
        uGui.Destroy()
        RebuildLauncher()
        RefreshHeaderStatus(true)
    } catch {
        ShowToast("Ошибка", "Не удалось: " u.name, "error")
    }
}

UpdateAllWorks(updates, uGui, *) {
    global g_UpdateCenterOpen
    ok := 0
    fail := 0
    for u in updates {
        try {
            DownloadWork(u)
            ok++
        } catch {
            fail++
        }
    }
    ShowToast("Готово", "Успешно: " ok ", Ошибок: " fail, (fail=0 ? "success" : "error"))
    g_UpdateCenterOpen := false
    uGui.Destroy()
    RebuildLauncher()
    RefreshHeaderStatus(true)
}

UpdateLauncher(dlUrl, targetPath, uGui, bgUrl := "", *) {
    global CLR_BG, CLR_GOLD, CLR_CARD, LauncherBackupDir, g_UpdateCenterOpen, FONT_MAIN, MyGui, UPDATER_URL
    g_UpdateCenterOpen := false
    uGui.Destroy()
    ext := ""
    name_no_ext := ""
    SplitPath(targetPath, , , &ext, &name_no_ext)
    tempFile := A_Temp "\" name_no_ext "_update." ext
    tempUpdater := A_Temp "\Updater_update.ahk"
    bgPath := A_ScriptDir "\bg.png"
    bgNewPath := A_ScriptDir "\bg.png.new"
    hasBgUpdate := false

    pGui := Gui("+AlwaysOnTop -Resize -MaximizeBox", "Загрузка...")
    try {
        if (IsObject(MyGui) && MyGui.Hwnd)
            pGui.Opt("+Owner" MyGui.Hwnd)
    }
    pGui.BackColor := CLR_BG
    pGui.Add("Text", Format("x15 y15 w300 c{} Background{}", CLR_GOLD, CLR_BG), "Скачивание обновления...")
    pBar := pGui.Add("Progress", Format("x15 y45 w300 h20 -Theme Background{} c{}", CLR_CARD, CLR_GOLD), 0)
    pGui.OnEvent("Escape", (*) => "")
    pGui.Show("w330 h80 Center")
    try WinActivate("ahk_id " pGui.Hwnd)

    try {
        DownloadFile(dlUrl, tempFile)
        pBar.Value := 30
        
        try DownloadFile(UPDATER_URL, tempUpdater)
        catch {
            ; Если Updater.ahk не скачался, пробуем хотя бы основной файл
        }
        pBar.Value := 50
        
        if (bgUrl != "") {
            try FileDelete(bgNewPath)
            try {
                DownloadFile(bgUrl, bgNewPath)
                hasBgUpdate := true
            }
        }
        pBar.Value := 100
    } catch {
        ShowToast("Ошибка", "Не удалось скачать", "error")
        pGui.Destroy()
        return
    }
    pGui.Destroy()

    bakPath := ""
    if (FileExist(targetPath) && DirExist(LauncherBackupDir)) {
        bakName := "Launcher_" FormatTime(A_Now, "yyyyMMdd_HHmmss") "." ext ".bak"
        try {
            FileCopy(targetPath, LauncherBackupDir "\" bakName)
            bakPath := LauncherBackupDir "\" bakName
        }
    }

    ; updaterRunner — переименовано из updaterPath, чтобы не конфликтовать
    ; с глобальной UpdaterPath из Launcher.ahk (LocalSameAsGlobal)
    updaterRunner := A_Temp "\nova_updater.ahk"
    q := Chr(34)
    
    currentPid := DllCall("GetCurrentProcessId")
    ahkCode := "#Requires AutoHotkey v2.0`n"
    ahkCode .= "PID := " currentPid "`n"
    ahkCode .= "while ProcessExist(PID)`n"
    ahkCode .= "    Sleep(500)`n"
    ahkCode .= "Sleep(1000)`n"
    ahkCode .= "success := false`n"
    
    ; Обновление главного файла
    ahkCode .= "Loop 20 {`n"
    ahkCode .= "    try {`n"
    ahkCode .= "        if FileExist(" q targetPath q ")`n"
    ahkCode .= "            FileDelete(" q targetPath q ")`n"
    ahkCode .= "        FileMove(" q tempFile q ", " q targetPath q ")`n"
    ahkCode .= "        success := true`n"
    ahkCode .= "        break`n"
    ahkCode .= "    } catch {`n"
    ahkCode .= "        Sleep(500)`n"
    ahkCode .= "    }`n"
    ahkCode .= "}`n"

    ; Обновление файла Updater.ahk
    ahkCode .= "targetUpdater := " q A_ScriptDir "\Updater.ahk" q "`n"
    ahkCode .= "if FileExist(" q tempUpdater q ") {`n"
    ahkCode .= "    Loop 10 {`n"
    ahkCode .= "        try {`n"
    ahkCode .= "            if FileExist(targetUpdater)`n"
    ahkCode .= "                FileDelete(targetUpdater)`n"
    ahkCode .= "            FileMove(" q tempUpdater q ", targetUpdater)`n"
    ahkCode .= "            break`n"
    ahkCode .= "        } catch {`n"
    ahkCode .= "            Sleep(500)`n"
    ahkCode .= "        }`n"
    ahkCode .= "    }`n"
    ahkCode .= "}`n"
    
    if (hasBgUpdate) {
        ahkCode .= "Loop 10 {`n"
        ahkCode .= "    try {`n"
        ahkCode .= "        if FileExist(" q bgPath q ")`n"
        ahkCode .= "            FileDelete(" q bgPath q ")`n"
        ahkCode .= "        FileMove(" q bgNewPath q ", " q bgPath q ")`n"
        ahkCode .= "        break`n"
        ahkCode .= "    } catch {`n"
        ahkCode .= "        Sleep(500)`n"
        ahkCode .= "    }`n"
        ahkCode .= "}`n"
    }
    
    ahkCode .= "if !success {`n"
    if (bakPath != "") {
        ahkCode .= "    try FileCopy(" q bakPath q ", " q targetPath q ")`n"
    }
    ahkCode .= "    MsgBox('Не удалось обновить лаунчер. Файл заблокирован.', 'Ошибка обновления', 'Icon!')`n"
    ahkCode .= "}`n"
    
    ahkCode .= "try Run(" q targetPath q ")`n"
    ahkCode .= "try FileDelete(A_ScriptFullPath)`n"
    
    try FileDelete(updaterRunner)
    FileAppend(ahkCode, updaterRunner, "UTF-8")
    
    try Run('"' A_AhkPath '" "' updaterRunner '"')
    catch {
        try Run(updaterRunner)
    }
    
    ExitApp()
}

; ============================================================
;  ВСПОМОГАТЕЛЬНЫЕ ФУНКЦИИ
; ============================================================
FetchUpdate(url) {
    try {
        whr := ComObject("WinHttp.WinHttpRequest.5.1")
        whr.SetTimeouts(3000, 3000, 5000, 5000)
        whr.Open("GET", url, false)
        whr.Send()
        if (whr.Status = 200) {
            return whr.ResponseText
        }
    } catch as e {
        LogMsg("Ошибка FetchUpdate: " e.Message)
    }
    return ""
}

DownloadFile(url, destPath) {
    whr := ComObject("WinHttp.WinHttpRequest.5.1")
    whr.SetTimeouts(5000, 5000, 15000, 15000)
    whr.Open("GET", url, false)
    whr.Send()
    if (whr.Status != 200) {
        throw Error("HTTP " whr.Status)
    }
    f := FileOpen(destPath, "w", "CP0")
    if (!IsObject(whr.ResponseBody)) {
        f.Close()
        throw Error("Пустой ответ")
    }
    f.RawWrite(whr.ResponseBody)
    f.Close()
}

DownloadToFileAsync(url, path) {
    try {
        pid := Run('curl.exe -fsSL --max-time 8 -o "' path '" "' url '"', , "Hide")
        if !IsNumber(pid)
            return 0
        pidNum := Integer(pid)
        if (pidNum <= 0)
            return 0
        return pidNum
    } catch {
        return 0
    }
}

WaitAndReadJob(job) {
    pid := 0
    try {
        if (job.HasProp("pid") && IsNumber(job.pid))
            pid := Integer(job.pid)
    } catch {
        pid := 0
    }

    if (pid > 0) {
        try {
            if (!ProcessWaitClose(pid, 4)) {
                try ProcessClose(pid)
                Sleep(150)
            }
        } catch {
        }
    }
    text := ""
    if FileExist(job.path) {
        try text := FileRead(job.path, "UTF-8")
        try FileDelete(job.path)
    }
    if (text = "" && job.HasProp("url") && job.url != "") {
        text := FetchUpdate(job.url)
    }
    return text
}

CompareVersions(v1, v2) {
    if (v1 = v2) {
        return 0
    }
    p1 := StrSplit(v1, ".")
    p2 := StrSplit(v2, ".")
    maxLen := Max(p1.Length, p2.Length)
    Loop maxLen {
        str1 := (A_Index <= p1.Length) ? RegExReplace(p1[A_Index], "\D", "") : "0"
        str2 := (A_Index <= p2.Length) ? RegExReplace(p2[A_Index], "\D", "") : "0"
        n1 := (str1 = "") ? 0 : Integer(str1)
        n2 := (str2 = "") ? 0 : Integer(str2)
        if (n1 < n2) {
            return -1
        }
        if (n1 > n2) {
            return 1
        }
    }
    return 0
}

ParseUpdateFile(text) {
    sections := Map()
    if (text = "") {
        return sections
    }
    current := ""
    hasSections := false
    m := ""
    for line in StrSplit(text, "`n", "`r") {
        line := Trim(line)
        if (line = "" || SubStr(line, 1, 1) = ";") {
            continue
        }
        if RegExMatch(line, "^\[(.+)\]$", &m) {
            current := Trim(m[1])
            sections[current] := {version: "", url: "", bgurl: "", log: "", del: false}
            hasSections := true
            continue
        }
        if (!hasSections) {
            if (!sections.Has("Default")) {
                sections["Default"] := {version: "", url: "", bgurl: "", log: "", del: false}
            }
            current := "Default"
        }
        if (current = "") {
            continue
        }

        if RegExMatch(line, "i)^Version=(.+)$", &m) {
            sections[current].version := Trim(m[1])
        } else if RegExMatch(line, "i)^Url=(.+)$", &m) {
            sections[current].url := Trim(m[1])
        } else if RegExMatch(line, "i)^BgUrl=(.+)$", &m) {
            sections[current].bgurl := Trim(m[1])
        } else if RegExMatch(line, "i)^Changelog=(.+)$", &m) {
            sections[current].log := Trim(m[1])
        } else if RegExMatch(line, "i)^Delete=(\d+)$", &m) {
            sections[current].del := (Integer(m[1]) = 1)
        }
    }
    return sections
}

FindSection(sections, allowDefault, keys*) {
    for k in keys {
        if (k = "") {
            continue
        }
        if (sections.Has(k)) {
            return sections[k]
        }
        for secName, data in sections {
            if (StrLower(secName) = StrLower(k)) {
                return data
            }
        }
    }
    if (allowDefault && sections.Has("Default")) {
        return sections["Default"]
    }
    return ""
}

GetCaptchaVersionFromExe(exePath) {
    if (exePath = "" || !FileExist(exePath)) {
        return ""
    }
    try {
        exeDir := ""
        SplitPath(exePath, , &exeDir)
        verFile := exeDir "\solver_data\version.txt"
        if FileExist(verFile) {
            try FileDelete(verFile)
        }
        pid := Run('"' exePath '" --version', exeDir, "Hide")
        if IsNumber(pid)
            ProcessWaitClose(Integer(pid), 5)
        if FileExist(verFile) {
            v := Trim(FileRead(verFile, "UTF-8"))
            try FileDelete(verFile)
            if RegExMatch(v, "\d+\.\d+\.\d+") {
                return v
            }
        }
    } catch {
    }
    return ""
}

; Восстанавливаем VarUnset для кода, который идёт после #Include в Launcher.ahk
#Warn VarUnset