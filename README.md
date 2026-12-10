# 🛡️ NOVA RP — Лаунчер и решатель капчи

<p align="center">
  <img src="https://raw.githubusercontent.com/Greshnik32/NOVA_RP_Rabota/Full/logo2.png" width="96" alt="NOVA RP">
</p>

<p align="center">
  <b>Панель управления работами для NOVA RP</b><br>
  Единый лаунчер + автоматический решатель капчи + авто-обновления
</p>

<p align="center">
  <a href="../../releases/latest">
    <img src="https://img.shields.io/github/v/release/Greshnik32/NOVA_RP_Rabota?label=latest&color=E8B339" alt="Latest release">
  </a>
  <img src="https://img.shields.io/badge/AutoHotkey-v2 (портативный)-E8B339" alt="AutoHotkey v2 portable">
  <img src="https://img.shields.io/badge/Python-3.10%2B-E8B339" alt="Python 3.10+">
  <img src="https://img.shields.io/badge/platform-Windows%2010%2F11%20(x86%2Fx64)-101216" alt="Windows">
</p>

---

## 📌 О проекте

**NOVA RP Launcher** — компактная панель для запуска и управления работами на сервере **NOVA RP** (RAGE:MP / GTA V).
В комплекте идёт **автоматический решатель капчи**, который распознаёт текст с экрана и сам выбирает правильный ответ по словарю OCR.

Лаунчер: [последний Release](../../releases/latest)

- показывает список всех работ из папки `works\`;
- запускает их в один клик;
- следит за статусом (работа запущена / закрыта);
- автоматически обновляет себя и вложенные модули;
- сам скачивает `Tesseract-OCR` и `CaptchaSolver.exe` из GitHub Releases;
- работает без установки **AutoHotkey** — в комплекте портативный интерпретатор запуск через Запуск.bat; [последний Release](refs/heads/Full/Запуск.bat)
- поддерживает drag & drop `.ahk`-файлов;
- работает в трее и по хоткею.

---

## ✨ Возможности

| Функция | Описание |
|---|---|
| 🗂️ Панель работ | Все `.ahk` из `works\` с иконкой, версией и описанием |
| ▶️ Запуск в один клик | ЛКМ — запуск, ПКМ — контекстное меню |
| 🔄 Авто-обновления | `Updater.ahk` подтягивает свежие версии с GitHub |
| 🛡️ Решатель капчи | Распознаёт слова через Tesseract OCR, выбирает правильный ответ |
| 📖 Обучаемый словарь | Свои исправления OCR, экспорт/импорт JSON, синхронизация с GitHub |
| 🌐 Соцсети | Быстрые ссылки на Discord / Telegram / YouTube |
| ⌨️ Хоткей | По умолчанию `Ctrl+Alt+N` — показать/скрыть панель |
| 📥 Drag & Drop | Перетащите `.ahk` в окно лаунчера — работа добавится в `works\` |

---

## 🧩 Что входит в zip и что скачивается само

**Входит в zip (пользователь ничего не устанавливает):**

| Файл | Назначение |
|---|---|
| `Запуск.bat` | Умный запускатор — сам выбирает 32- или 64-битный AutoHotkey |
| `AutoHotkey32.exe` | Портативный AHK v2 для 32-битных систем |
| `AutoHotkey64.exe` | Портативный AHK v2 для 64-битных систем |
| `Launcher.ahk`, `Updater.ahk`, `updates.txt` | Основной код |
| `bg.png`, `logo.png` | Оформление |
| `base_ocr_map.json` | База словаря OCR |
| `works\` | Работы и `works\lib\Common.ahk` |

**Скачивается автоматически при первом запуске:**

| Файл | Откуда | Куда |
|---|---|---|
| `Tesseract-OCR.zip` | Release `Tesseract-CaptchaSolver` | `Tesseract-OCR\` рядом с `Launcher.ahk` |
| `CaptchaSolver.exe` | Release `Tesseract-CaptchaSolver` | рядом с `Launcher.ahk` |

---

## ⚙️ Требования

- **Windows 10 / 11** (32- или 64-бит).
- **Права администратора** — для корректной работы хоткеев и кликов в игре.
- **Интернет** — для авто-обновлений и первой загрузки `Tesseract-OCR` / `CaptchaSolver.exe`.

> **AutoHotkey устанавливать не нужно** — в комплекте портативные `AutoHotkey32.exe` и `AutoHotkey64.exe`.
> **Python и Tesseract устанавливать не нужно** — лаунчер скачает готовые бинарники.

---

## 🚀 Установка

1. Перейдите в [последний Release](../../releases/latest).
2. Скачайте `NOVA_RP_vX.Y.zip`.
3. Распакуйте в **любую папку, кроме системных** (`C:\Windows`, `System32`, `Program Files` без прав).
4. Запустите **`Запуск.bat`**.
   - `.bat` сам определит разрядность Windows и запустит `AutoHotkey64.exe` или `AutoHotkey32.exe` с `Launcher.ahk`.
5. Подтвердите UAC — лаунчеру нужны права администратора.
6. При первом запуске лаунчер сам дотянет `Tesseract-OCR` и `CaptchaSolver.exe` из GitHub Release. Подождите 1–3 минуты, пока в шапке не появится **«● СИСТЕМА ГОТОВА»**.

**Запускать `Launcher.ahk` двойным кликом тоже можно**, но только если AutoHotkey v2 установлен в системе. Если не установлен — используйте `Запуск.bat`.

---

## 🎮 Использование

### Лаунчер

1. Запустите `Запуск.bat` — появится панель управления.
2. Работы добавляются в папку `works\`. Можно перетащить `.ahk` прямо в окно.
3. **ЛКМ** по карточке — запуск. **ПКМ** — контекстное меню (редактировать, перезапустить, удалить, показать в папке).
4. Свернуть в трей: `Esc`. Открыть снова: `Ctrl+Alt+N` (или из трея).

### Капча

1. Нажмите **🛡 Капча** в лаунчере — откроется `CaptchaSolver.exe`.
   - Если его ещё нет, лаунчер скачает его сам (при наличии интернета).
2. Выделите три области:
   - 📝 **Текст капчи** — где отображается слово;
   - 📋 **Список ответов** — где варианты;
   - 🖱️ **Кнопка «Ответить»**.
3. Нажмите **💾 Сохранить**.
4. Нажмите **▶ СТАРТ (F8)** — решатель начнёт работать.
5. Если бот ошибся — добавьте исправление в **📖 Словарь**.

Логи: `launcher.log` и `solver_data\solver.log`.

---

## ⌨️ Хоткеи

| Хоткей | Действие |
|---|---|
| `Ctrl+Alt+N` | Показать / скрыть панель лаунчера |
| `Esc` | Свернуть панель в трей |
| `F8` | Старт / стоп решателя капчи |
| `F7` | Пауза решателя вручную |

Хоткей лаунчера меняется в **⚙️ Настройки → Хоткей**.

---

## 🗂️ Структура репозитория

```text
NOVA_RP_Rabota/
├── Launcher.ahk            # главный лаунчер
├── Updater.ahk             # модуль обновлений
├── updates.txt             # актуальные версии (INI)
├── Common.ahk              # источник для works/lib/Common.ahk
├── bg.png                  # фон лаунчера
├── logo.png                # логотип
├── base_ocr_map.json       # база словаря OCR
├── README.md
├── .gitignore
└── works/
    ├── lib/
    │   └── Common.ahk
    ├── Карьер.ahk
    ├── Нефтескважина.ahk
    └── Рыбалка.ahk
```

Бинарники (`CaptchaSolver.exe`, `Tesseract-OCR`), а также `AutoHotkey32.exe`, `AutoHotkey64.exe` и `Запуск.bat` в репозиторий **не входят** — они лежат в релизах.

---

## 🔄 Обновления

Лаунчер проверяет обновления при старте и раз в 5 минут.

- **`Updater.ahk`** — обновляет `Launcher.ahk` и работы по `updates.txt`.
- **`Common.ahk`** — общая библиотека (кешируется в `works\lib\`).
- **`Tesseract-OCR`** — скачивается с GitHub Releases, если отсутствует.
- **`CaptchaSolver.exe`** — скачивается с GitHub Releases; проверяет версию и перекачивает при обновлении.
- **Словарь OCR** — кнопка **☁️ Обновить базу (GitHub)** в окне словаря.

Источники: ветка **`Full`** для `.ahk`/`.png`/`.json` и тег **`Tesseract-CaptchaSolver`** для бинарников.

---

## ❓ FAQ

**Почему при запуске открывается чёрное окно и сразу закрывается?**
Это `Запуск.bat`. Он запускает лаунчер и закрывается — так и задумано. Если окно остаётся и появляется ошибка — значит, не хватает `AutoHotkey32.exe`/`AutoHotkey64.exe` или `Launcher.ahk`. Распакуйте архив заново.

**Лаунчер требует права администратора — это нормально?**
Да. Без админа клики в игру могут не доходить. Лаунчер сам перезапускается с UAC.

**Работает ли на 32-битной Windows?**
Да. `Запуск.bat` сам выберет `AutoHotkey32.exe`. В коде лаунчера нет 64-бит-специфичных вызовов.

**Не запускаются работы из `works\`.**
Проверьте, что в папке с `Launcher.ahk` есть `AutoHotkey32.exe`/`AutoHotkey64.exe` и что запуск идёт через `Запуск.bat`.

**Капча не видит Tesseract.**
Откройте `launcher.log` и `solver_data\solver.log`. Скорее всего, не скачался `rus.traineddata` — проверьте, что `Tesseract-OCR.zip` в релизе `Tesseract-CaptchaSolver` содержит `tessdata\rus.traineddata`.

**`CaptchaSolver.exe` не скачался.**
Проверьте интернет и ссылку `.../releases/download/Tesseract-CaptchaSolver/CaptchaSolver.exe`. Можно скачать вручную и положить рядом с `Launcher.ahk`.

**Антивирус ругается на `CaptchaSolver.exe` или `AutoHotkey*.exe`.**
`CaptchaSolver.exe` — PyInstaller-сборка, ложное срабатывание. `AutoHotkey*.exe` — официальные файлы с autohotkey.com. Добавьте папку в исключения.

**Где хранятся настройки?**
`launcher_state.ini` рядом с `Launcher.ahk`. Словарь OCR — `solver_data\user_ocr_map.json`.

---

## 🧑‍💻 Сборка `CaptchaSolver.exe` из `solver_gui.py`

```bash
pip install opencv-python numpy pytesseract pyautogui mss pillow pyinstaller
pyinstaller --onefile --noconsole --name CaptchaSolver solver_gui.py
```

Готовый `.exe` появится в `dist\CaptchaSolver.exe`. Загрузите его ассетом в релиз `Tesseract-CaptchaSolver`.

---

## 📜 Лицензия и авторство

Автор: **GRESHNIK32**
Проект распространяется как есть, для личного использования.
Использование на свой страх и риск; автор не несёт ответственности за блокировки аккаунтов.

---

<p align="center">
  ✦ <b>GRESHNIK32</b> ✦
</p>
