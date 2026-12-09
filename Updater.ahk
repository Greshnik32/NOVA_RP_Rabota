#Requires AutoHotkey v2.0

#Warn VarUnset, Off

global LAUNCHER_VERSION, CAPTCHA_VERSION, LAUNCHER_UPDATE_URL
global g_WorkCtrls, g_UpdateCenterOpen, g_SpinnerActive, UpdBtn, MyGui
global WorksDir, BackupDir, LauncherBackupDir, StateFile, LogFile
global CLR_BG, CLR_CARD, CLR_GOLD, CLR_TEXT, CLR_TEXT_DIM, CLR_GREEN, CLR_RED, FONT_MAIN

global UPDATER_URL := "https://raw.githubusercontent.com/Greshnik32/N_RP_Rabota/refs/heads/Full/Updater.ahk"

; ============================================================
;  CACHE-BUSTING
; ============================================================
BustCache(url) {
    if (url = "")
        return url
    if (InStr(url, "nocache="))
        return url
    sep := InStr(url, "?") ? "&" : "?"
    return url . sep . "nocache=" . A_TickCount . "_" . Random(1, 999999)
}

; ============================================================
;  ЛОГИКА ОБНОВЛЕНИЙ
; ============================================================
CheckAllUpdates(silent := false) {
    global LAUNCHER_VERSION, CAPTCHA_VERSION, LAUNCHER_UPDATE_URL, g_WorkCtrls, g_UpdateCenterOpen, MyGui, g_SpinnerActive, UpdBtn, WorksDir, BackupDir

    if (g_UpdateCenterOpen) {
        return
    }
    LogMsg("CheckAllUpdates: старт (silent=" (silent ? "1" : "0") ")")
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
        if (mainJob.pid = 0)
            LogMsg("CheckAllUpdates: curl не запустился для " LAUNCHER_UPDATE_URL)

        workJobs := []
        for entry in g_WorkCtrls {
            work := entry.work
            if (!(work.HasProp("update_url") && work.update_url != "" && work.HasProp("version") && work.version != "")) {
                continue
            }
            tmp := A_Temp "\_nova_upd_w_" A_TickCount "_" A_Index ".txt"
            pid := DownloadToFileAsync(work.update_url, tmp)
            if (pid = 0)
                LogMsg("CheckAllUpdates: curl не запустился для " work.update_url)
            workJobs.Push({work: work, path: tmp, pid: pid, url: work.update_url})
        }

        mainText := WaitAndReadJob(mainJob)
        if (mainText = "")
            LogMsg("CheckAllUpdates: пустой ответ от " LAUNCHER_UPDATE_URL)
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
            LogMsg("CheckAllUpdates: Launcher в updates.txt = '" lSect.version "', текущая = '" LAUNCHER_VERSION "'")
            ; != вместо < 0 — разрешаем и обновление, и откат
            if (lSect.version != "" && lSect.url != "" && LAUNCHER_VERSION != lSect.version) {
                LogMsg("CheckAllUpdates: доступно изменение лаунчера: v" LAUNCHER_VERSION " → v" lSect.version)
                launcherUpd := {type: "launcher", name: "NOVA RP Лаунчер", old: LAUNCHER_VERSION, new: lSect.version, url: lSect.url, bgurl: lSect.bgurl, log: lSect.log}
            }
        } else {
            LogMsg("CheckAllUpdates: секция [Launcher] не найдена в updates.txt")
        }

        cSect := FindSection(lSections, false, "CaptchaSolver", "Капча")
        if (IsObject(cSect)) {
            exePath := FindCaptchaExe()
            realCapVer := (exePath != "") ? GetCaptchaVersionFromExe(exePath) : ""
            if (realCapVer = "") {
                realCapVer := CAPTCHA_VERSION
            }
            LogMsg("CheckAllUpdates: Captcha в updates.txt = '" cSect.version "', текущая = '" realCapVer "'")
            if (cSect.version != "" && cSect.url != "" && realCapVer != cSect.version) {
                LogMsg("CheckAllUpdates: доступно изменение капчи: v" realCapVer " → v" cSect.version)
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
            LogMsg("CheckAllUpdates: работа '" work.name "' в updates.txt = '" wSect.version "', текущая = '" work.version "'")
            if (wSect.version != "" && wSect.url != "" && work.version != wSect.version) {
                LogMsg("CheckAllUpdates: доступно изменение работы '" work.name "': v" work.version " → v" wSect.version)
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
                LogMsg("CheckAllUpdates: удалена работа '" item.basename "'")
                needRebuild := true
            } catch as e {
                LogMsg("CheckAllUpdates: не удалось удалить '" item.basename "': " e.Message)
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
                LogMsg("CheckAllUpdates: доступна новая работа '" secName "' v" sect.version)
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
    } catch as e {
        LogMsg("CheckAllUpdates: ИСКЛЮЧЕНИЕ: " e.Message " | " e.What)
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

    ; Вспомогательная функция для подписи кнопки
    BtnLabelFor(oldVer, newVer) {
        cmp := CompareVersions(oldVer, newVer)
        return (cmp < 0) ? "Обновить" : "Откатить"
    }

    if (IsObject(launcherUpd)) {
        uGui.Add("Text", Format("x15 y{} w520 h{} Background{}", y, cardH, CLR_CARD), "")
        uGui.Add("Text", Format("x30 y{} w480 h22 Background{} c{}", y+10, CLR_CARD, CLR_TEXT), launcherUpd.name).SetFont("s10 Bold")
        cmpL := CompareVersions(launcherUpd.old, launcherUpd.new)
        arrow := (cmpL < 0) ? "  →  " : "  ⤺  "
        uGui.Add("Text", Format("x30 y{} w480 h18 Background{} c{}", y+35, CLR_CARD, CLR_GREEN), "v" launcherUpd.old arrow "v" launcherUpd.new)
        if (launcherUpd.log != "") {
            uGui.Add("Text", Format("x30 y{} w480 h60 Background{} c{} +Wrap", y+57, CLR_CARD, CLR_TEXT_DIM), "📝 " launcherUpd.log).SetFont("s9")
        }
        lbl := BtnLabelFor(launcherUpd.old, launcherUpd.new)
        btn := uGui.Add("Text", Format("x455 y{} w70 h24 +0x200 +0x100 Center Background{} c{}", y+10, CLR_BG, CLR_GOLD), lbl)
        btn.OnEvent("Click", (*) => UpdateLauncher(launcherUpd.url, A_ScriptFullPath, uGui, launcherUpd.bgurl))
        y += cardH + cardGap
    }

    if (IsObject(captchaUpd)) {
        uGui.Add("Text", Format("x15 y{} w520 h{} Background{}", y, cardH, CLR_CARD), "")
        uGui.Add("Text", Format("x30 y{} w480 h22 Background{} c{}", y+10, CLR_CARD, CLR_TEXT), captchaUpd.name).SetFont("s10 Bold")
        cmpC := CompareVersions(captchaUpd.old, captchaUpd.new)
        arrowC := (cmpC < 0) ? "  →  " : "  ⤺  "
        uGui.Add("Text", Format("x30 y{} w480 h18 Background{} c{}", y+35, CLR_CARD, CLR_GREEN), "v" captchaUpd.old arrowC "v" captchaUpd.new)
        if (captchaUpd.log != "") {
            uGui.Add("Text", Format("x30 y{} w480 h60 Background{} c{} +Wrap", y+57, CLR_CARD, CLR_TEXT_DIM), "📝 " captchaUpd.log).SetFont("s9")
        }
        lblC := BtnLabelFor(captchaUpd.old, captchaUpd.new)
        btn := uGui.Add("Text", Format("x455 y{} w70 h24 +0x200 +0x100 Center Background{} c{}", y+10, CLR_BG, CLR_GOLD), lblC)
        btn.OnEvent("Click", (*) => UpdateCaptchaSolver(captchaUpd.url, captchaUpd.new, uGui))
        y += cardH + cardGap
    }

    for u in updates {
        uGui.Add("Text", Format("x15 y{} w520 h{} Background{}", y, cardH, CLR_CARD), "")
        uGui.Add("Text", Format("x30 y{} w480 h22 Background{} c{}", y+10, CLR_CARD, CLR_TEXT), u.icon " " u.name).SetFont("s10 Bold")
        isInstall := (u.HasProp("type") && u.type = "install")
        if (isInstall) {
            uGui.Add("Text", Format("x30 y{} w480 h18 Background{} c{}", y+35, CLR_CARD, CLR_GREEN), "🆕 Новая работа  ·  v" u.new)
        } else {
            cmpU := CompareVersions(u.old, u.new)
            arrowU := (cmpU < 0) ? "  →  " : "  ⤺  "
            uGui.Add("Text", Format("x30 y{} w480 h18 Background{} c{}", y+35, CLR_CARD, CLR_GREEN), "v" u.old arrowU "v" u.new)
        }
        if (u.log != "") {
            uGui.Add("Text", Format("x30 y{} w480 h60 Background{} c{} +Wrap", y+57, CLR_CARD, CLR_TEXT_DIM), "📝 " u.log).SetFont("s9")
        }
        btnLabel := isInstall ? "Установить" : BtnLabelFor(u.old, u.new)
        btn := uGui.Add("Text", Format("x455 y{} w70 h24 +0x200 +0x100 Center Background{} c{}", y+10, CLR_BG, CLR_GOLD), btnLabel)
        btn.OnEvent("Click", UpdateWork.Bind(u, uGui))
        y += cardH + cardGap
    }

    y += 10
    if (updates.Length > 0 || IsObject(launcherUpd) || IsObject(captchaUpd)) {
        btnAll := uGui.Add("Text", Format("x15 y{} w250 h40 +0x200 +0x100 Center Background{} c{}", y, CLR_GOLD, CLR_BG), "Применить всё")
        btnAll.SetFont("s10 Bold")
        btnAll.OnEvent("Click", UpdateAllWorks.Bind(launcherUpd, captchaUpd, updates, uGui))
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
    LogMsg("UpdateCaptchaSolver: старт → v" newVersion " | URL: " dlUrl)
    g_UpdateCenterOpen := false
    uGui.Destroy()

    targetPath := FindCaptchaExe()
    if (targetPath = "") {
        targetPath := A_ScriptDir "\CaptchaSolver.exe"
    }
    LogMsg("UpdateCaptchaSolver: целевой путь: " targetPath)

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
    catch as e {
        LogMsg("UpdateCaptchaSolver: ошибка скачивания: " e.Message)
        ShowToast("Ошибка", "Не удалось скачать обновление капчи`n" e.Message, "error")
        try FileDelete(tempFile)
        pGui.Destroy()
        return
    }
    pBar.Value := 50
    LogMsg("UpdateCaptchaSolver: файл скачан, размер: " (FileExist(tempFile) ? FileGetSize(tempFile) : "нет файла"))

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
        } catch as e {
            LogMsg("UpdateCaptchaSolver: попытка замены не удалась: " e.Message)
            Sleep(500)
        }
    }

    if (!replaced || !FileExist(targetPath)) {
        LogMsg("UpdateCaptchaSolver: не удалось заменить файл")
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

    LogMsg("UpdateCaptchaSolver: успешно обновлён до v" newVersion)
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
    LogMsg("DownloadWork: старт для '" u.name "' | URL: " u.url)
    ext := ""
    name_no_ext := ""
    SplitPath(u.path, , , &ext, &name_no_ext)
    tempFile := A_Temp "\" name_no_ext "_update." ext
    LogMsg("DownloadWork: временный файл: " tempFile)
    if (FileExist(u.path) && DirExist(BackupDir)) {
        bakName := name_no_ext "_" FormatTime(A_Now, "yyyyMMdd_HHmmss") "." ext
        try {
            FileCopy(u.path, BackupDir "\" bakName)
            LogMsg("DownloadWork: бэкап создан: " BackupDir "\" bakName)
        } catch as e {
            LogMsg("DownloadWork: не удалось создать бэкап: " e.Message)
        }
        backups := []
        Loop Files, BackupDir "\" name_no_ext "_*." ext, "F" {
            backups.Push(A_LoopFilePath)
        }
        if (backups.Length > 5) {
            str := ""
            for b in backups
                str .= b "`n"
            sortedStr := Sort(str, "C")
            sortedArr := StrSplit(sortedStr, "`n", "`r")
            toDeleteCount := sortedArr.Length - 5
            Loop toDeleteCount {
                if (sortedArr[A_Index] != "")
                    try FileDelete(sortedArr[A_Index])
            }
        }
    }
    try {
        DownloadFile(u.url, tempFile)
    } catch as e {
        LogMsg("DownloadWork: ошибка скачивания: " e.Message)
        try FileDelete(tempFile)
        throw
    }
    try {
        if FileExist(u.path) {
            FileDelete(u.path)
        }
        FileMove(tempFile, u.path)
        LogMsg("DownloadWork: файл перемещён в " u.path)
    } catch as e {
        LogMsg("DownloadWork: ошибка перемещения: " e.Message)
        try FileDelete(tempFile)
        throw
    }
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
    } catch as e {
        LogMsg("UpdateWork: ИСКЛЮЧЕНИЕ для '" u.name "': " e.Message)
        ShowToast("Ошибка", "Не удалось: " u.name "`n`n" e.Message, "error")
    }
}

UpdateAllWorks(launcherUpd, captchaUpd, updates, uGui, *) {
    global g_UpdateCenterOpen, CLR_BG, CLR_GOLD, CLR_CARD, FONT_MAIN, MyGui, CAPTCHA_VERSION, StateFile
    
    g_UpdateCenterOpen := false
    uGui.Destroy()
    
    totalSteps := updates.Length + (IsObject(captchaUpd) ? 1 : 0) + (IsObject(launcherUpd) ? 1 : 0)
    if (totalSteps = 0)
        return

    pGui := Gui("+AlwaysOnTop -Resize -MaximizeBox", "Обновление...")
    try {
        if (IsObject(MyGui) && MyGui.Hwnd)
            pGui.Opt("+Owner" MyGui.Hwnd)
    }
    pGui.BackColor := CLR_BG
    pGui.SetFont("s10", FONT_MAIN)
    pText := pGui.Add("Text", Format("x15 y15 w300 c{} Background{}", CLR_GOLD, CLR_BG), "Подготовка...")
    pBar := pGui.Add("Progress", Format("x15 y45 w300 h20 -Theme Background{} c{}", CLR_CARD, CLR_GOLD), 0)
    pGui.OnEvent("Escape", (*) => "")
    pGui.Show("w330 h80 Center")
    try WinActivate("ahk_id " pGui.Hwnd)
    SetAcrylic(pGui.Hwnd)

    step := 0
    ok := 0
    fail := 0

    UpdateProgress(txt) {
        pText.Value := txt
        step++
        pBar.Value := Floor(step / totalSteps * 100)
    }

    for u in updates {
        UpdateProgress("Обновление: " u.name)
        try {
            DownloadWork(u)
            ok++
            LogMsg("UpdateAllWorks: OK '" u.name "'")
        } catch as e {
            fail++
            LogMsg("UpdateAllWorks: ОШИБКА '" u.name "': " e.Message)
        }
    }

    if (IsObject(captchaUpd)) {
        UpdateProgress("Обновление решателя капчи...")
        try {
            targetPath := FindCaptchaExe()
            if (targetPath = "")
                targetPath := A_ScriptDir "\CaptchaSolver.exe"
                
            tempFile := targetPath ".new"
            DownloadFile(captchaUpd.url, tempFile)
            
            try ProcessClose("CaptchaSolver.exe")
            Loop 20 {
                if (!ProcessExist("CaptchaSolver.exe"))
                    break
                Sleep(500)
            }
            
            replaced := false
            Loop 10 {
                try {
                    if FileExist(targetPath)
                        FileDelete(targetPath)
                    FileMove(tempFile, targetPath)
                    replaced := true
                    break
                } catch as e {
                    Sleep(500)
                }
            }
            
            if (!replaced || !FileExist(targetPath)) {
                throw Error("Не удалось заменить файл капчи (заблокирован?)")
            }
            
            altPath := (targetPath = A_ScriptDir "\CaptchaSolver.exe") ? A_ScriptDir "\Tesseract-OCR\CaptchaSolver.exe" : A_ScriptDir "\CaptchaSolver.exe"
            if (FileExist(altPath))
                try FileDelete(altPath)
                
            CAPTCHA_VERSION := captchaUpd.new
            try IniWrite(captchaUpd.new, StateFile, "captcha", "version")
            ok++
            LogMsg("UpdateAllWorks: OK капча v" captchaUpd.new)
        } catch as e {
            fail++
            LogMsg("UpdateAllWorks: ОШИБКА капчи: " e.Message)
        }
    }

    if (IsObject(launcherUpd)) {
        UpdateProgress("Обновление лаунчера...")
        pGui.Destroy()
        dummyGui := {Destroy: (*) => ""}
        UpdateLauncher(launcherUpd.url, A_ScriptFullPath, dummyGui, launcherUpd.bgurl)
        return
    }

    pGui.Destroy()
    ShowToast("Готово", "Успешно: " ok ", Ошибок: " fail, (fail=0 ? "success" : "error"))
    RebuildLauncher()
    RefreshHeaderStatus(true)
}

UpdateLauncher(dlUrl, targetPath, uGui, bgUrl := "", *) {
    global CLR_BG, CLR_GOLD, CLR_CARD, LauncherBackupDir, g_UpdateCenterOpen, FONT_MAIN, MyGui, UPDATER_URL
    LogMsg("UpdateLauncher: старт | URL: " dlUrl " | target: " targetPath)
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
        LogMsg("UpdateLauncher: основной файл скачан, размер: " FileGetSize(tempFile))
        pBar.Value := 30
        
        try DownloadFile(UPDATER_URL, tempUpdater)
        catch as e {
            LogMsg("UpdateLauncher: Updater.ahk не скачан: " e.Message)
        }
        pBar.Value := 50
        
        if (bgUrl != "") {
            try FileDelete(bgNewPath)
            try {
                DownloadFile(bgUrl, bgNewPath)
                hasBgUpdate := true
                LogMsg("UpdateLauncher: bg.png скачан")
            } catch as e {
                LogMsg("UpdateLauncher: bg.png не скачан: " e.Message)
            }
        }
        pBar.Value := 100
    } catch as e {
        LogMsg("UpdateLauncher: ИСКЛЮЧЕНИЕ при скачивании: " e.Message " | " e.What)
        ShowToast("Ошибка", "Не удалось скачать: " e.Message, "error")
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
            LogMsg("UpdateLauncher: бэкап: " bakPath)
        } catch as e {
            LogMsg("UpdateLauncher: бэкап не создан: " e.Message)
        }
    }

    updaterRunner := A_Temp "\nova_updater.ahk"
    q := Chr(34)
    
    currentPid := DllCall("GetCurrentProcessId")
    ahkCode := "#Requires AutoHotkey v2.0`n"
    ahkCode .= "PID := " currentPid "`n"
    ahkCode .= "while ProcessExist(PID)`n"
    ahkCode .= "    Sleep(500)`n"
    ahkCode .= "Sleep(1000)`n"
    ahkCode .= "success := false`n"
    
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
    LogMsg("UpdateLauncher: скрипт-обновлятор записан: " updaterRunner)
    
    try Run('"' A_AhkPath '" "' updaterRunner '"')
    catch as e {
        LogMsg("UpdateLauncher: не удалось запустить обновлятор: " e.Message)
        try Run(updaterRunner)
    }
    
    LogMsg("UpdateLauncher: завершение, выход из приложения")
    ExitApp()
}

; ============================================================
;  ВСПОМОГАТЕЛЬНЫЕ ФУНКЦИИ
; ============================================================
FetchUpdate(url) {
    urlBusted := BustCache(url)
    LogMsg("FetchUpdate: старт → " urlBusted)
    try {
        whr := ComObject("WinHttp.WinHttpRequest.5.1")
        whr.SetTimeouts(3000, 3000, 5000, 5000)
        whr.Open("GET", urlBusted, false)
        whr.Send()
        if (whr.Status = 200) {
            LogMsg("FetchUpdate: OK, длина: " StrLen(whr.ResponseText))
            return whr.ResponseText
        }
        LogMsg("FetchUpdate: HTTP " whr.Status " для " urlBusted)
    } catch as e {
        LogMsg("Ошибка FetchUpdate: " e.Message " | URL: " urlBusted)
    }
    return ""
}

DownloadFile(url, destPath) {
    urlBusted := BustCache(url)
    LogMsg("DownloadFile: старт → " urlBusted)
    LogMsg("DownloadFile: целевой путь: " destPath)
    try {
        whr := ComObject("WinHttp.WinHttpRequest.5.1")
        whr.SetTimeouts(5000, 5000, 15000, 15000)
        whr.Open("GET", urlBusted, false)
        whr.Send()
        LogMsg("DownloadFile: HTTP статус: " whr.Status)
        if (whr.Status != 200) {
            throw Error("HTTP " whr.Status)
        }
        body := whr.ResponseBody
        if (!IsObject(body)) {
            throw Error("Пустой ответ")
        }
        size := body.MaxIndex() + 1
        LogMsg("DownloadFile: размер ответа: " size " байт")
        if (size < 10) {
            throw Error("Ответ слишком мал (" size " байт)")
        }
        buf := Buffer(size)
        pData := 0
        try {
            DllCall("oleaut32\SafeArrayAccessData", "Ptr", ComObjValue(body), "Ptr*", &pData)
            if (pData) {
                DllCall("RtlMoveMemory", "Ptr", buf, "Ptr", pData, "UInt", size)
            }
        } finally {
            if (pData)
                DllCall("oleaut32\SafeArrayUnaccessData", "Ptr", ComObjValue(body))
        }
        f := FileOpen(destPath, "w", "CP0")
        if (!IsObject(f)) {
            throw Error("Не удалось открыть файл для записи: " destPath)
        }
        f.RawWrite(buf)
        f.Close()
        LogMsg("DownloadFile: успешно записан " destPath " (" FileGetSize(destPath) " байт)")
    } catch as e {
        LogMsg("DownloadFile: ИСКЛЮЧЕНИЕ: " e.Message " | URL: " urlBusted " | " e.What)
        throw
    }
}

DownloadToFileAsync(url, path) {
    curlPath := A_WinDir "\System32\curl.exe"
    if !FileExist(curlPath)
        curlPath := "curl.exe"
    urlBusted := BustCache(url)
    try {
        pid := Run('"' curlPath '" -fsSL --max-time 8 -o "' path '" "' urlBusted '"', , "Hide")
        if !IsNumber(pid)
            return 0
        pidNum := Integer(pid)
        if (pidNum <= 0)
            return 0
        return pidNum
    } catch as e {
        LogMsg("DownloadToFileAsync: ошибка запуска curl: " e.Message)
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
        LogMsg("WaitAndReadJob: файл пуст, пробую FetchUpdate для " job.url)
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

#Warn VarUnset
