#Requires -Version 5.1
<#
.SYNOPSIS
    Install-ZapretKawaii.ps1 — установщик каваи-оболочки для Zapret2 v22.0.1.15.

.DESCRIPTION
    Устанавливает тёмную тему «скрытная тёмная летучая мышка» в
    R:\Dev\settings\kawaii\ и ярлыки запуска. Светлая тема (привидение)
    ставится ТОЛЬКО если её файлов ещё нет (или с -ForceLight) — ваша
    существующая светлая тема не перезаписывается.

    Гарантии безопасности:
      * fail-closed: при запущенных Zapret.exe или winws2.exe установка
        НЕ выполняется (закройте приложение, включая трей);
      * settings.json НИКОГДА не изменяется установщиком — перед установкой
        создаётся только резервная копия settings.json.bak-<timestamp>
        (старые копии никогда не перезаписываются);
      * все перезаписываемые файлы также получают уникальный .bak;
      * запись возможна только в settings\kawaii\ и в settings.json.bak-*;
        bin\, exe\winws2.exe, presets\, lua\, premium.sqlite3 и премиум-темы
        rnkn_tyan* только читаются (SHA256 + LastWriteTime сверяются до и после);
      * подтверждения (только при интерактивном запуске):
        - если текущая тема светлая (display_mode=light);
        - если в settings.json задан accent_color (установщик его не трогает,
          но лаунчер предложит замену при применении темы).

    Ассеты встроены в этот файл here-строками ($BatSvg, $DarkQss, $LightQss,
    $GhostSvg, $DarkJson, $LightJson, $LauncherPs1) — установщику достаточно
    одного файла. Каваи-QSS честно ограничен: QFluentWidgets может игнорировать
    QSS, а Mica перекрывать фон; полная перекраска не гарантируется, откат
    безопасен (см. README-Zapret-Kawaii-Installer.md).

.PARAMETER RootDir
    Корень сборки. По умолчанию R:\Dev.

.PARAMETER ForceLight
    Перезаписать и светлые файлы тоже (по умолчанию светлые пишутся
    только при отсутствии).

.PARAMETER NoShortcuts
    Не создавать ярлыки.

.PARAMETER Quiet
    Без вопросов (все подтверждения автоматически «да»).

.EXAMPLE
    .\Install-ZapretKawaii.ps1
.EXAMPLE
    .\Install-ZapretKawaii.ps1 -RootDir D:\Zapret2
#>
[CmdletBinding()]
param(
    [string]$RootDir = 'R:\Dev',
    [switch]$ForceLight,
    [switch]$NoShortcuts,
    [switch]$Quiet
)

$ErrorActionPreference = 'Stop'

# ============================ Пути ============================
$SettingsFile = Join-Path $RootDir 'settings\settings.json'
$SettingsDir  = Join-Path $RootDir 'settings'
$KawaiiDir    = Join-Path $RootDir 'settings\kawaii'
$ZapretExe    = Join-Path $RootDir '_internal\Zapret.exe'
$WinwsExe     = Join-Path $RootDir 'exe\winws2.exe'
$BinDir       = Join-Path $RootDir 'bin'
$PresetsDir   = Join-Path $RootDir 'presets'
$LuaDir       = Join-Path $RootDir 'lua'
$PremiumDb    = Join-Path $RootDir 'premium.sqlite3'

# ======================= Встроенные ассеты ====================
$LauncherPs1 = @'
#Requires -Version 5.1
<#
.SYNOPSIS
    ZapretKawaii.ps1 — лаунчер каваи-темы Zapret2 v22.0.1.15.

.DESCRIPTION
    Применяет тему (display_mode / accent_color / follow_windows_accent) к
    settings.json и запускает Zapret.exe с каваи-QSS (маскот в углу окна).

    Гарантии:
      * пишет ТОЛЬКО три поля темы: display_mode, accent_color,
        follow_windows_accent (в блок appearance, если он есть, иначе
        наверх settings.json); никакие другие ключи не трогает;
      * перед каждой правкой settings.json создаётся уникальная копия
        settings.json.bak-<timestamp> (старые копии никогда не перезаписываются);
      * формат accent_color проверяется: допустимы #RGB и #RRGGBB;
      * подтверждения (только при интерактивном запуске из консоли):
        - переключение на светлую тему (display_mode=light);
        - запись accent_color из файла темы (при явном -Accent не спрашивается);
      * в неинтерактивном контексте (конвейер/автотест) значения применяются
        мгновенно и без вопросов, Zapret.exe не запускается;
      * -QssTest только запускает GUI с QSS и НЕ меняет settings.json.

    QSS — это безопасный слой поверх стандартных виджетов. QFluentWidgets
    может игнорировать QSS, а Mica — перекрывать фон. Откат: -RollbackTheme
    (последний settings.json.bak-*) либо запуск без параметра -stylesheet.

.PARAMETER Mode
    Dark (по умолчанию) или Light: какие файлы темы применять
    (kawaii-dark.json / kawaii-light.json).

.PARAMETER Accent
    Значение accent_color вида #RRGGBB (или #RGB). Если не указано —
    берётся из файла темы и подтверждается вопросом.

.PARAMETER QssTest
    Проверка именно бат-QSS: файлы темы + запуск GUI с -stylesheet.
    settings.json не изменяется.

.PARAMETER RollbackTheme
    Восстановить settings.json из последнего settings.json.bak-* (текущее
    состояние предварительно сохраняется в новый уникальный .bak).

.PARAMETER NoLaunch
    Не запускать Zapret.exe после применения темы.

.PARAMETER Quiet
    Без вопросов: все подтверждения автоматически «да».

.PARAMETER RootDir
    Корень сборки. По умолчанию R:\Dev.

.EXAMPLE
    .\ZapretKawaii.ps1 -Mode Dark
.EXAMPLE
    .\ZapretKawaii.ps1 -Mode Dark -Accent '#B28AD6'
.EXAMPLE
    .\ZapretKawaii.ps1 -QssTest -Mode Dark
.EXAMPLE
    .\ZapretKawaii.ps1 -RollbackTheme
#>
[CmdletBinding()]
param(
    [ValidateSet('Dark', 'Light')]
    [string]$Mode = 'Dark',

    [string]$Accent = '',

    [switch]$QssTest,

    [switch]$RollbackTheme,

    [switch]$NoLaunch,

    [switch]$Quiet,

    [string]$RootDir = 'R:\Dev'
)

$ErrorActionPreference = 'Stop'

# ============================ Пути ============================
$SettingsFile = Join-Path $RootDir 'settings\settings.json'
$KawaiiDir    = Join-Path $RootDir 'settings\kawaii'
$ZapretExe    = Join-Path $RootDir '_internal\Zapret.exe'

$modeLower  = $Mode.ToLowerInvariant()
$themeJson  = Join-Path $KawaiiDir ("kawaii-{0}.json" -f $modeLower)
$themeQss   = Join-Path $KawaiiDir ("kawaii-{0}.qss" -f $modeLower)
$batSvg     = Join-Path $KawaiiDir 'kawaii-bat.svg'
$ghostSvg   = Join-Path $KawaiiDir 'kawaii-ghost.svg'

# ================= Интерактивность/подтверждения ==============
# Считаем запуск интерактивным, только если скрипт вызван напрямую
# (не через конвейер) и у консоли есть ввод. Тест гоняет лаунчер через
# конвейер — там всё применяется мгновенно без вопросов.
$script:IsInteractive = -not $Quiet
if ($MyInvocation.PipelineLength -gt 1) { $script:IsInteractive = $false }
if ($script:IsInteractive) {
    try {
        $null = [Console]::KeyAvailable
    } catch {
        $script:IsInteractive = $false
    }
}

function Read-Confirm {
    param([string]$Message, [bool]$DefaultYes = $true, [int]$TimeoutSec = 15)
    # Ответ: Y/N; при таймауте возвращается $DefaultYes. Никогда не зависает.
    $defaultTag = if ($DefaultYes) { 'Y' } else { 'N' }
    Write-Host ("{0} [{1} через {2} с]: " -f $Message, $defaultTag, $TimeoutSec) -NoNewline
    $deadline = (Get-Date).AddSeconds($TimeoutSec)
    try {
        while ((Get-Date) -lt $deadline) {
            if ([Console]::KeyAvailable) {
                $key = [Console]::ReadKey($true)
                Write-Host $key.KeyChar
                if ($key.KeyChar -eq 'y' -or $key.KeyChar -eq 'Y' -or $key.KeyChar -eq 'н' -or $key.KeyChar -eq 'Н') {
                    return $true
                }
                if ($key.KeyChar -eq 'n' -or $key.KeyChar -eq 'N' -or $key.KeyChar -eq 'т' -or $key.KeyChar -eq 'Т') {
                    return $false
                }
            }
            Start-Sleep -Milliseconds 150
        }
    } catch {
        return $DefaultYes
    }
    Write-Host $defaultTag
    return $DefaultYes
}

function Write-Info { param([string]$Message) Write-Host ("[kawaii] {0}" -f $Message) -ForegroundColor DarkCyan }
function Write-Warn { param([string]$Message) Write-Host ("[kawaii] ВНИМАНИЕ: {0}" -f $Message) -ForegroundColor Yellow }
function Write-Err  { param([string]$Message) Write-Host ("[kawaii] ОШИБКА: {0}" -f $Message) -ForegroundColor Red }

# ==================== settings.json ==========================
function Read-SettingsText {
    $bytes = [System.IO.File]::ReadAllBytes($SettingsFile)
    $script:SettingsHadBom = ($bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF)
    if ($script:SettingsHadBom) {
        return [System.Text.Encoding]::UTF8.GetString($bytes, 3, $bytes.Length - 3)
    }
    return [System.Text.Encoding]::UTF8.GetString($bytes)
}

function Write-SettingsText {
    param([string]$Text)
    $utf8NoBom = New-Object System.Text.UTF8Encoding($false)
    $utf8Bom   = New-Object System.Text.UTF8Encoding($true)
    if ($script:SettingsHadBom) {
        [System.IO.File]::WriteAllText($SettingsFile, $Text, $utf8Bom)
    } else {
        [System.IO.File]::WriteAllText($SettingsFile, $Text, $utf8NoBom)
    }
}

function New-UniqueBackup {
    param([string]$File)
    # Уникальная копия рядом с файлом; существующие никогда не перезаписываются.
    $base = "{0}.bak-{1}" -f $File, (Get-Date -Format 'yyyyMMdd-HHmmss-fff')
    $target = $base
    $n = 1
    while (Test-Path -LiteralPath $target) {
        $target = "{0}-{1}" -f $base, $n
        $n++
    }
    Copy-Item -LiteralPath $File -Destination $target -Force
    return $target
}

function Find-JsonKeyPath {
    param($Object, [string]$KeyName, [string]$Prefix = '', [System.Collections.ArrayList]$Found)
    if ($null -eq $Found) { $Found = New-Object System.Collections.ArrayList }
    if ($Object -is [System.Management.Automation.PSCustomObject]) {
        foreach ($p in $Object.PSObject.Properties) {
            $child = if ($Prefix -eq '') { $p.Name } else { "{0}.{1}" -f $Prefix, $p.Name }
            if ($p.Name -ieq $KeyName) { [void]$Found.Add($child) }
            Find-JsonKeyPath -Object $p.Value -KeyName $KeyName -Prefix $child -Found $Found | Out-Null
        }
    }
    return $Found
}

function Set-JsonKeyValue {
    param($Object, [string]$Path, $Value)
    $segments = $Path -split '\.'
    $cur = $Object
    for ($i = 0; $i -lt $segments.Count - 1; $i++) {
        $prop = $cur.PSObject.Properties[$segments[$i]]
        if ($null -eq $prop -or $prop.Value -isnot [System.Management.Automation.PSCustomObject]) {
            return $false
        }
        $cur = $prop.Value
    }
    $leaf = $segments[$segments.Count - 1]
    $prop = $cur.PSObject.Properties[$leaf]
    if ($null -ne $prop) {
        $prop.Value = $Value
    } else {
        Add-Member -InputObject $cur -MemberType NoteProperty -Name $leaf -Value $Value
    }
    return $true
}

function Get-JsonFirstPath {
    param($Object, [string]$KeyName)
    $paths = Find-JsonKeyPath -Object $Object -KeyName $KeyName
    if ($paths.Count -gt 0) { return $paths[0] }
    # Ключа нет: пишем в блок appearance, если он есть, иначе наверх.
    $appearance = $Object.PSObject.Properties['appearance']
    if ($appearance -and $appearance.Value -is [System.Management.Automation.PSCustomObject]) {
        return ("appearance.{0}" -f $KeyName)
    }
    return $KeyName
}

function Test-AccentFormat {
    param([string]$Value)
    return ($Value -match '^#([0-9A-Fa-f]{6}|[0-9A-Fa-f]{3})$')
}

function Test-ZapretRunning {
    return (@(Get-Process -Name 'Zapret' -ErrorAction SilentlyContinue).Count -gt 0)
}

# ================== Запуск GUI с QSS =========================
function Start-ZapretGui {
    param([string]$QssPath)
    # Qt умеет -stylesheet встроенно. Если GUI строго парсит аргументы и
    # падает — перезапуск без QSS с предупреждением (безопасный откат).
    $argList = @()
    if ($QssPath) {
        $argList += '-stylesheet'
        $argList += ('"{0}"' -f $QssPath)
    }
    try {
        $proc = Start-Process -FilePath $ZapretExe -WorkingDirectory $RootDir `
            -ArgumentList $argList -PassThru
    } catch {
        Write-Err ("не удалось запустить {0}: {1}" -f $ZapretExe, $_.Exception.Message)
        return
    }
    Start-Sleep -Seconds 4
    if ($proc.HasExited) {
        if ($QssPath) {
            Write-Warn ("GUI завершился при параметре -stylesheet (код {0}) — запускаю без QSS" -f $proc.ExitCode)
            Write-Warn "QSS не применён: возможно, сборка не поддерживает -stylesheet. Цвета темы из settings.json сохранятся."
            try {
                Start-Process -FilePath $ZapretExe -WorkingDirectory $RootDir | Out-Null
            } catch {
                Write-Err ("не удалось перезапустить {0}: {1}" -f $ZapretExe, $_.Exception.Message)
            }
        } else {
            Write-Warn ("GUI завершился сразу после старта (код {0}) — проверьте запуск вручную" -f $proc.ExitCode)
        }
    } else {
        if ($QssPath) {
            Write-Info ("Zapret.exe запущен с QSS: {0}" -f $QssPath)
        } else {
            Write-Info "Zapret.exe запущен"
        }
    }
}

# ============================================================
#                       ГЛАВНЫЙ ХОД
# ============================================================
try {
    # ---------- RollbackTheme ----------
    if ($RollbackTheme) {
        if (-not (Test-Path -LiteralPath $SettingsFile)) {
            Write-Err ("не найден {0} — восстанавливать нечего" -f $SettingsFile)
            exit 1
        }
        $backups = @(Get-ChildItem -Path ("{0}.bak*" -f $SettingsFile) -File -ErrorAction SilentlyContinue |
            Sort-Object LastWriteTimeUtc -Descending)
        if ($backups.Count -eq 0) {
            Write-Err ("не найдено ни одного бэкапа {0}.bak*" -f $SettingsFile)
            exit 1
        }
        $restoreFrom = $backups[0]
        $keep = New-UniqueBackup -File $SettingsFile
        Copy-Item -LiteralPath $restoreFrom.FullName -Destination $SettingsFile -Force
        Write-Info ("settings.json восстановлен из {0}" -f $restoreFrom.Name)
        Write-Info ("текущее состояние сохранено в {0}" -f (Split-Path $keep -Leaf))
        exit 0
    }

    # ---------- файлы темы ----------
    $missing = @()
    foreach ($f in @($themeJson, $themeQss)) {
        if (-not (Test-Path -LiteralPath $f)) { $missing += $f }
    }
    if ($modeLower -eq 'dark' -and -not (Test-Path -LiteralPath $batSvg)) { $missing += $batSvg }
    if ($modeLower -eq 'light' -and -not (Test-Path -LiteralPath $ghostSvg)) { $missing += $ghostSvg }
    if ($missing.Count -gt 0) {
        Write-Err ("не найдены файлы темы: {0}" -f ($missing -join ', '))
        exit 1
    }

    $themeObj = ConvertFrom-Json -InputObject ([System.IO.File]::ReadAllText($themeJson))
    $themeMode   = "$($themeObj.PSObject.Properties['display_mode'].Value)"
    $themeAccent = "$($themeObj.PSObject.Properties['accent_color'].Value)"
    $themeFollow = $false
    $followProp = $themeObj.PSObject.Properties['follow_windows_accent']
    if ($followProp) { $themeFollow = [bool]$followProp.Value }
    if ([string]::IsNullOrWhiteSpace($themeMode)) { $themeMode = $modeLower }

    # ---------- QssTest: только просмотр, без правок settings ----------
    if ($QssTest) {
        Write-Info ("QSS-тест режима {0}: settings.json не изменяется" -f $Mode)
        Write-Info ("QSS: {0}" -f $themeQss)
        if ($modeLower -eq 'dark') {
            Write-Info ("маскот (background-image): {0}" -f $batSvg)
        } else {
            Write-Info ("маскот (background-image): {0}" -f $ghostSvg)
        }
        if (-not (Test-Path -LiteralPath $ZapretExe)) {
            Write-Err ("не найден {0}" -f $ZapretExe)
            exit 1
        }
        Start-ZapretGui -QssPath $themeQss
        exit 0
    }

    if (-not (Test-Path -LiteralPath $SettingsFile)) {
        Write-Err ("не найден {0}" -f $SettingsFile)
        exit 1
    }

    # ---------- подтверждение светлой темы ----------
    if ($themeMode -ieq 'light') {
        if ($script:IsInteractive) {
            $ok = Read-Confirm -Message 'Применить светлую тему (display_mode=light)? [Y/N]' -DefaultYes $false
            if (-not $ok) {
                Write-Info 'Светлая тема не применена (отменено пользователем).'
                exit 0
            }
        }
    }

    # ---------- accent_color: значение и формат ----------
    $accentExplicit = -not [string]::IsNullOrWhiteSpace($Accent)
    $accentValue = if ($accentExplicit) { $Accent.Trim() } else { $themeAccent }
    $accentOk = Test-AccentFormat -Value $accentValue
    $writeAccent = $false
    if ([string]::IsNullOrWhiteSpace($accentValue)) {
        Write-Warn 'в теме нет accent_color — поле не будет записано'
    } elseif (-not $accentOk) {
        Write-Warn ("accent_color '{0}' не похож на цвет (#RGB/#RRGGBB) — поле не будет записано" -f $accentValue)
    } else {
        $writeAccent = $true
        if (-not $accentExplicit -and $script:IsInteractive) {
            $ok = Read-Confirm -Message ("Записать accent_color={0} в settings.json? [Y/N]" -f $accentValue) -DefaultYes $true
            if (-not $ok) {
                $writeAccent = $false
                Write-Info 'accent_color не изменялся.'
            }
        }
    }

    # ---------- подтверждение, если Zapret запущен ----------
    if ($script:IsInteractive -and (Test-ZapretRunning)) {
        $ok = Read-Confirm -Message 'Zapret запущен: настройки могут быть перезаписаны при его выходе. Продолжить? [Y/N]' -DefaultYes $false
        if (-not $ok) {
            Write-Info 'Закройте Zapret (включая трей) и повторите.'
            exit 0
        }
    }

    # ---------- запись темы в settings.json ----------
    $settingsText = Read-SettingsText
    $settingsObj = ConvertFrom-Json -InputObject $settingsText

    $backup = New-UniqueBackup -File $SettingsFile
    Write-Info ("бэкап: {0}" -f (Split-Path $backup -Leaf))

    $modePath   = Get-JsonFirstPath -Object $settingsObj -KeyName 'display_mode'
    $followPath = Get-JsonFirstPath -Object $settingsObj -KeyName 'follow_windows_accent'

    [void](Set-JsonKeyValue -Object $settingsObj -Path $modePath -Value $themeMode)
    [void](Set-JsonKeyValue -Object $settingsObj -Path $followPath -Value $themeFollow)
    $written = @($modePath, $followPath)
    if ($writeAccent) {
        $accentPath = Get-JsonFirstPath -Object $settingsObj -KeyName 'accent_color'
        [void](Set-JsonKeyValue -Object $settingsObj -Path $accentPath -Value $accentValue)
        $written += $accentPath
    }

    Write-SettingsText -Text (ConvertTo-Json -InputObject $settingsObj -Depth 30)
    Write-Info ("записаны поля: {0}" -f ($written -join ', '))
    Write-Info ("display_mode={0}{1}" -f $themeMode, $(if ($writeAccent) { ("; accent_color={0}" -f $accentValue) } else { '' }))

    # ---------- запуск ----------
    if ($NoLaunch) {
        Write-Info 'Zapret.exe не запускался (-NoLaunch).'
    } elseif (-not (Test-Path -LiteralPath $ZapretExe)) {
        Write-Warn ("не найден {0} — тема применена, запуск пропущен" -f $ZapretExe)
    } else {
        Start-ZapretGui -QssPath $themeQss
    }
    exit 0
} catch {
    Write-Err $_.Exception.Message
    exit 1
}
'@

$BatSvg = @'
<svg xmlns="http://www.w3.org/2000/svg" width="220" height="170" viewBox="0 0 240 190" fill="none">
  <!-- kawaii-bat.svg — скрытная тёмная летучая мышка (каваи-маскот тёмной темы Zapret2)
       Прозрачный фон, стикер-контур. Использование: background-image, правый нижний угол. -->
  <defs>
    <linearGradient id="bodyGrad" x1="0" y1="0" x2="0" y2="1">
      <stop offset="0" stop-color="#57455F"/>
      <stop offset="1" stop-color="#4A3A50"/>
    </linearGradient>
    <linearGradient id="wingGrad" x1="0" y1="0" x2="0.2" y2="1">
      <stop offset="0" stop-color="#9C82A8"/>
      <stop offset="1" stop-color="#8B7098"/>
    </linearGradient>
  </defs>

  <!-- ===== стикер-контур (единая лавандовая обёртка силуэта) ===== -->
  <g stroke="#E8BFE7" stroke-width="12" stroke-linejoin="round" stroke-linecap="round" fill="#E8BFE7">
    <path d="M 86 70 C 76 46 66 26 63 15 C 61 8 68 6 73 13 C 86 32 104 43 120 47 Z"/>
    <path d="M 154 70 C 164 46 174 26 177 15 C 179 8 172 6 167 13 C 154 32 136 43 120 47 Z"/>
    <path d="M 66 86 C 48 76 30 62 13 52 C 11 72 12 88 18 102 Q 24 130 46 118 Q 56 144 74 132 Z"/>
    <path d="M 174 86 C 192 76 210 62 227 52 C 229 72 228 88 222 102 Q 216 130 194 118 Q 184 144 166 132 Z"/>
    <path d="M 94 156 C 86 164 85 178 95 181 C 105 184 114 176 113 163 Z"/>
    <path d="M 146 156 C 154 164 155 178 145 181 C 135 184 126 176 127 163 Z"/>
    <path d="M 60 112 C 60 82 78 60 100 53 Q 104 46 108 51 Q 113 45 117 50 Q 122 45 126 51 Q 130 47 134 53 C 156 58 182 80 182 112 C 182 148 155 170 121 170 C 87 170 60 148 60 112 Z"/>
  </g>

  <!-- ===== крылья ===== -->
  <g>
    <path d="M 66 86 C 48 76 30 62 13 52 C 11 72 12 88 18 102 Q 24 130 46 118 Q 56 144 74 132 Z"
          fill="url(#wingGrad)" stroke="#351E32" stroke-width="3.5" stroke-linejoin="round"/>
    <path d="M 174 86 C 192 76 210 62 227 52 C 229 72 228 88 222 102 Q 216 130 194 118 Q 184 144 166 132 Z"
          fill="url(#wingGrad)" stroke="#351E32" stroke-width="3.5" stroke-linejoin="round"/>
    <!-- лучи перепонок -->
    <g stroke="#351E32" stroke-width="2.4" stroke-linecap="round" fill="none" opacity="0.7">
      <path d="M 64 92 C 48 88 32 84 18 92"/>
      <path d="M 66 98 C 58 102 50 108 44 116"/>
      <path d="M 68 104 C 67 112 67 122 68 130"/>
      <path d="M 176 92 C 192 88 208 84 222 92"/>
      <path d="M 174 98 C 182 102 190 108 196 116"/>
      <path d="M 172 104 C 173 112 173 122 172 130"/>
    </g>
  </g>

  <!-- ===== уши ===== -->
  <g>
    <path d="M 86 70 C 76 46 66 26 63 15 C 61 8 68 6 73 13 C 86 32 104 43 120 47 Z"
          fill="#513F55" stroke="#351E32" stroke-width="3.5" stroke-linejoin="round"/>
    <path d="M 154 70 C 164 46 174 26 177 15 C 179 8 172 6 167 13 C 154 32 136 43 120 47 Z"
          fill="#513F55" stroke="#351E32" stroke-width="3.5" stroke-linejoin="round"/>
    <path d="M 87 61 C 79 45 72 30 70 21 C 69 16 73 16 76 22 C 87 39 102 48 114 51 Z" fill="#DBA4D3"/>
    <path d="M 153 61 C 161 45 168 30 170 21 C 171 16 167 16 164 22 C 153 39 138 48 126 51 Z" fill="#DBA4D3"/>
  </g>

  <!-- ===== лапки ===== -->
  <g fill="#513F55" stroke="#351E32" stroke-width="3.5" stroke-linejoin="round">
    <path d="M 94 156 C 86 164 85 178 95 181 C 105 184 114 176 113 163 Z"/>
    <path d="M 146 156 C 154 164 155 178 145 181 C 135 184 126 176 127 163 Z"/>
  </g>

  <!-- ===== тело ===== -->
  <path d="M 60 112 C 60 82 78 60 100 53 Q 104 46 108 51 Q 113 45 117 50 Q 122 45 126 51 Q 130 47 134 53 C 156 58 182 80 182 112 C 182 148 155 170 121 170 C 87 170 60 148 60 112 Z"
        fill="url(#bodyGrad)" stroke="#351E32" stroke-width="3.5" stroke-linejoin="round"/>

  <!-- ===== мордочка ===== -->
  <g>
    <!-- щёчки -->
    <ellipse cx="80" cy="124" rx="11.5" ry="7.5" fill="#E8A7C8" opacity="0.85"/>
    <ellipse cx="162" cy="124" rx="11.5" ry="7.5" fill="#E8A7C8" opacity="0.85"/>
    <!-- глаза -->
    <ellipse cx="100" cy="105" rx="10.5" ry="12.5" fill="#351E32"/>
    <ellipse cx="142" cy="105" rx="10.5" ry="12.5" fill="#351E32"/>
    <circle cx="104" cy="99.5" r="3.6" fill="#FFFFFF"/>
    <circle cx="138" cy="99.5" r="3.6" fill="#FFFFFF"/>
    <circle cx="96" cy="110.5" r="2" fill="#FFFFFF" opacity="0.85"/>
    <circle cx="146" cy="110.5" r="2" fill="#FFFFFF" opacity="0.85"/>
    <!-- открытая улыбка с клыками -->
    <path d="M 105 118 C 111 114.5 131 114.5 137 118 C 136 135 129 143 121 143 C 113 143 106 135 105 118 Z"
          fill="#CA7DAC" stroke="#351E32" stroke-width="3" stroke-linejoin="round"/>
    <path d="M 113 134 C 116 140.5 126 140.5 129 134 C 126 137.5 116 137.5 113 134 Z" fill="#E493BE"/>
    <path d="M 107.5 117 L 111.5 126.5 L 115 116.5 Z" fill="#FFF8FC"/>
    <path d="M 127 116.5 L 130.5 126.5 L 134.5 117 Z" fill="#FFF8FC"/>
  </g>
</svg>
'@

$DarkJson = @'
{
    "display_mode": "dark",
    "accent_color": "#B28AD6",
    "follow_windows_accent": false
}
'@

$DarkQss = @'
/* =====================================================================
   kawaii-dark.qss — «скрытная тёмная летучая мышка» (Zapret2 v22.0.1.15)
   Тёмная каваи-тема: сливово-графитовый фон, светлые поверхности,
   лавандовые границы, бат-акценты лаванда + розовый ДОЗИРОВАННО.

   Палитра:
     фон            #2A222E   сливово-графитовый (глубокий тёмный)
     карточки       #372D3F
     поля ввода     #413549
     границы        #6E5B7A   приглушённая лаванда
     акцент         #B28AD6   лаванда (кнопки/вкладки/фокус)
     розовый        #E8A7C8   ТОЛЬКО мелкие детали (чекбоксы, прогресс, ховер скроллбара)
     текст          #F2EAF2
     текст muted    #B9A9C4   вторичный/выключенный

   ВАЖНО (честные ограничения):
     1. QFluentWidgets рисует многие контролы собственным движком и может
        ИГНОРИРОВАТЬ эти правила. QSS покрывает стандартные QWidget-классы;
        фирменные Fluent-контролы остаются в своей теме.
     2. Если в приложении включён Mica/Acrylic, системный эффект перекрывает
        фон окна — фон и маскот могут быть не видны.
     3. Поэтому это НЕ гарантированная полная перекраска, а безопасный слой
        поверх стандартных виджетов. Откат: удалить/переименовать этот файл
        и снять параметр -stylesheet (ярлык «Kawaii Light», -RollbackTheme
        в ZapretKawaii.ps1, либо последний settings.json.bak-*).

   Маскот: background-image в правом нижнем углу QMainWindow/QDialog.
   Qt 6 поддерживает background-repeat/background-position (проверено на
   Qt 6.9/PySide6): одиночная картинка в углу, без тайлинга. На маленьких
   диалогах маскот может оказаться под кнопками — это фон, он ничего не
   перекрывает.
   ===================================================================== */

/* ---------- окна: фон + маскот в правом нижнем углу ---------- */
QMainWindow, QDialog {
    background-color: #2A222E;
    background-image: url("R:/Dev/settings/kawaii/kawaii-bat.svg");
    background-repeat: no-repeat;
    background-position: right bottom;
    color: #F2EAF2;
    font-family: "Segoe UI";
}

/* ---------- текст ---------- */
QLabel {
    color: #F2EAF2;
    background: transparent;
}
QLabel#muted, QLabel#hint, QLabel#subtitle {
    color: #B9A9C4;
}
QStatusBar {
    color: #B9A9C4;
    background: transparent;
}

/* ---------- подсказки ---------- */
QToolTip {
    background-color: #413549;
    color: #F2EAF2;
    border: 1px solid #B28AD6;
    border-radius: 4px;
    padding: 4px 8px;
}

/* ---------- кнопки ---------- */
QPushButton {
    background-color: #413549;
    color: #F2EAF2;
    border: 1px solid #6E5B7A;
    border-radius: 6px;
    padding: 6px 14px;
}
QPushButton:hover {
    background-color: #4A3B55;
    border-color: #B28AD6;
}
QPushButton:pressed {
    background-color: #55425F;
}
QPushButton:disabled {
    background-color: #372D3F;
    color: #7A6B85;
    border-color: #4A3B55;
}
QPushButton:default {
    background-color: #B28AD6;
    color: #2A222E;
    border-color: #B28AD6;
    font-weight: 600;
}
QPushButton:default:hover {
    background-color: #C29CE2;
}
QPushButton:default:pressed {
    background-color: #9C77C2;
}

/* ---------- поля ввода ---------- */
QLineEdit, QTextEdit, QPlainTextEdit, QSpinBox, QDoubleSpinBox {
    background-color: #413549;
    color: #F2EAF2;
    border: 1px solid #6E5B7A;
    border-radius: 6px;
    padding: 5px 8px;
    selection-background-color: #5C4670;
    selection-color: #F2EAF2;
}
QLineEdit:focus, QTextEdit:focus, QPlainTextEdit:focus,
QSpinBox:focus, QDoubleSpinBox:focus {
    border-color: #B28AD6;
}
QLineEdit:disabled, QTextEdit:disabled, QPlainTextEdit:disabled {
    background-color: #372D3F;
    color: #7A6B85;
}

/* ---------- комбобоксы ---------- */
QComboBox {
    background-color: #413549;
    color: #F2EAF2;
    border: 1px solid #6E5B7A;
    border-radius: 6px;
    padding: 5px 28px 5px 8px;
}
QComboBox:hover { border-color: #B28AD6; }
QComboBox:focus { border-color: #B28AD6; }
QComboBox::drop-down {
    subcontrol-origin: padding;
    subcontrol-position: center right;
    width: 24px;
    border: none;
    border-left: 1px solid #6E5B7A;
    border-top-right-radius: 6px;
    border-bottom-right-radius: 6px;
    background: transparent;
}
QComboBox::down-arrow {
    width: 0;
    height: 0;
    border-left: 5px solid transparent;
    border-right: 5px solid transparent;
    border-top: 6px solid #B28AD6;
}
QComboBox QAbstractItemView {
    background-color: #413549;
    color: #F2EAF2;
    border: 1px solid #6E5B7A;
    selection-background-color: #5C4670;
    selection-color: #F2EAF2;
    outline: none;
}

/* ---------- флажки и радиокнопки (розовый — дозированно) ---------- */
QCheckBox, QRadioButton {
    color: #F2EAF2;
    spacing: 8px;
    background: transparent;
}
QCheckBox:disabled, QRadioButton:disabled {
    color: #7A6B85;
}
QCheckBox::indicator, QRadioButton::indicator {
    width: 16px;
    height: 16px;
    border: 1px solid #6E5B7A;
    background-color: #413549;
}
QCheckBox::indicator {
    border-radius: 4px;
}
QRadioButton::indicator {
    border-radius: 9px;
}
QCheckBox::indicator:hover, QRadioButton::indicator:hover {
    border-color: #B28AD6;
}
QCheckBox::indicator:checked {
    background-color: #B28AD6;
    border-color: #B28AD6;
}
QRadioButton::indicator:checked {
    background-color: #E8A7C8;
    border-color: #E8A7C8;
}
QCheckBox::indicator:disabled, QRadioButton::indicator:disabled {
    background-color: #372D3F;
    border-color: #4A3B55;
}

/* ---------- группбоксы ---------- */
QGroupBox {
    color: #F2EAF2;
    border: 1px solid #6E5B7A;
    border-radius: 8px;
    margin-top: 14px;
    padding-top: 8px;
    background: transparent;
}
QGroupBox::title {
    subcontrol-origin: margin;
    subcontrol-position: top left;
    left: 12px;
    padding: 0 4px;
    color: #B28AD6;
}

/* ---------- вкладки ---------- */
QTabWidget::pane {
    border: 1px solid #6E5B7A;
    border-radius: 6px;
    background-color: #2A222E;
    top: -1px;
}
QTabBar::tab {
    background-color: #372D3F;
    color: #B9A9C4;
    border: 1px solid #6E5B7A;
    border-bottom: none;
    border-top-left-radius: 6px;
    border-top-right-radius: 6px;
    padding: 7px 16px;
    margin-right: 2px;
}
QTabBar::tab:selected {
    background-color: #413549;
    color: #F2EAF2;
    border-color: #B28AD6;
}
QTabBar::tab:hover:!selected {
    color: #F2EAF2;
}
QTabBar::tab:disabled {
    color: #7A6B85;
}

/* ---------- списки и таблицы ---------- */
QListWidget, QTreeWidget, QTableWidget, QListView, QTreeView, QTableView {
    background-color: #372D3F;
    color: #F2EAF2;
    border: 1px solid #6E5B7A;
    border-radius: 6px;
    alternate-background-color: #3D3247;
    outline: none;
}
QListWidget::item, QTreeWidget::item, QTableWidget::item {
    padding: 4px 6px;
}
QListWidget::item:selected, QTreeWidget::item:selected, QTableWidget::item:selected {
    background-color: #5C4670;
    color: #F2EAF2;
}
QListWidget::item:hover, QTreeWidget::item:hover, QTableWidget::item:hover {
    background-color: #4A3B55;
}
QHeaderView::section {
    background-color: #372D3F;
    color: #B9A9C4;
    border: none;
    border-right: 1px solid #4A3B55;
    border-bottom: 1px solid #6E5B7A;
    padding: 5px 8px;
}

/* ---------- меню ---------- */
QMenuBar {
    background-color: #2A222E;
    color: #F2EAF2;
    border-bottom: 1px solid #4A3B55;
}
QMenuBar::item:selected {
    background-color: #4A3B55;
    border-radius: 4px;
}
QMenu {
    background-color: #372D3F;
    color: #F2EAF2;
    border: 1px solid #6E5B7A;
    border-radius: 6px;
    padding: 4px;
}
QMenu::item {
    padding: 6px 28px 6px 12px;
    border-radius: 4px;
}
QMenu::item:selected {
    background-color: #5C4670;
}
QMenu::item:disabled {
    color: #7A6B85;
}
QMenu::separator {
    height: 1px;
    background: #6E5B7A;
    margin: 4px 8px;
}

/* ---------- скроллбары ---------- */
QScrollBar:vertical {
    background: #2A222E;
    width: 10px;
    margin: 0;
    border-radius: 5px;
}
QScrollBar::handle:vertical {
    background: #6E5B7A;
    min-height: 30px;
    border-radius: 5px;
}
QScrollBar::handle:vertical:hover {
    background: #E8A7C8;
}
QScrollBar::add-line:vertical, QScrollBar::sub-line:vertical {
    height: 0;
    background: none;
    border: none;
}
QScrollBar::add-page:vertical, QScrollBar::sub-page:vertical {
    background: #2A222E;
}
QScrollBar:horizontal {
    background: #2A222E;
    height: 10px;
    margin: 0;
    border-radius: 5px;
}
QScrollBar::handle:horizontal {
    background: #6E5B7A;
    min-width: 30px;
    border-radius: 5px;
}
QScrollBar::handle:horizontal:hover {
    background: #E8A7C8;
}
QScrollBar::add-line:horizontal, QScrollBar::sub-line:horizontal {
    width: 0;
    background: none;
    border: none;
}
QScrollBar::add-page:horizontal, QScrollBar::sub-page:horizontal {
    background: #2A222E;
}

/* ---------- слайдеры и прогресс ---------- */
QSlider::groove:horizontal {
    height: 6px;
    background: #413549;
    border-radius: 3px;
}
QSlider::sub-page:horizontal {
    background: #B28AD6;
    border-radius: 3px;
}
QSlider::handle:horizontal {
    width: 16px;
    height: 16px;
    margin: -5px 0;
    border-radius: 8px;
    background: #E8A7C8;
    border: 1px solid #6E5B7A;
}
QSlider::handle:horizontal:hover {
    background: #E493BE;
}
QProgressBar {
    background-color: #413549;
    border: 1px solid #6E5B7A;
    border-radius: 6px;
    text-align: center;
    color: #F2EAF2;
}
QProgressBar::chunk {
    border-radius: 5px;
    background: qlineargradient(x1:0, y1:0, x2:1, y2:0,
        stop:0 #B28AD6, stop:1 #E8A7C8);
}

/* ---------- разное ---------- */
QSplitter::handle {
    background: #4A3B55;
}
QDockWidget {
    color: #F2EAF2;
    titlebar-close-icon: none;
    titlebar-normal-icon: none;
}
QDockWidget::title {
    background: #372D3F;
    padding: 6px;
    border: 1px solid #6E5B7A;
}
'@

$GhostSvg = @'
<svg xmlns="http://www.w3.org/2000/svg" width="220" height="170" viewBox="0 0 240 190" fill="none">
  <!-- kawaii-ghost.svg — милое привидение (маскот светлой темы Zapret2)
       РЕФЕРЕНС: устанавливается только при отсутствии файла. Прозрачный фон. -->
  <defs>
    <linearGradient id="ghostGrad" x1="0" y1="0" x2="0" y2="1">
      <stop offset="0" stop-color="#FFFDFE"/>
      <stop offset="1" stop-color="#F6E8F1"/>
    </linearGradient>
  </defs>

  <!-- ===== стикер-контур ===== -->
  <g stroke="#E85484" stroke-width="12" stroke-linejoin="round" stroke-linecap="round" fill="#E85484">
    <path d="M 62 92
             C 62 48 88 24 121 24
             C 154 24 180 48 180 92
             L 180 146
             Q 180 160 168 156
             Q 158 170 146 160
             Q 136 172 126 162
             Q 116 172 106 160
             Q 94 170 84 156
             Q 72 160 62 150
             Z"/>
    <path d="M 64 96 C 50 92 42 100 46 112 C 49 121 58 122 64 116 Z"/>
    <path d="M 178 96 C 192 92 200 100 196 112 C 193 121 184 122 178 116 Z"/>
  </g>

  <!-- ===== тело ===== -->
  <g>
    <path d="M 62 92
             C 62 48 88 24 121 24
             C 154 24 180 48 180 92
             L 180 146
             Q 180 160 168 156
             Q 158 170 146 160
             Q 136 172 126 162
             Q 116 172 106 160
             Q 94 170 84 156
             Q 72 160 62 150
             Z"
          fill="url(#ghostGrad)" stroke="#E85484" stroke-width="3.5" stroke-linejoin="round"/>
    <!-- ручки -->
    <path d="M 64 96 C 50 92 42 100 46 112 C 49 121 58 122 64 116 Z"
          fill="url(#ghostGrad)" stroke="#E85484" stroke-width="3.5" stroke-linejoin="round"/>
    <path d="M 178 96 C 192 92 200 100 196 112 C 193 121 184 122 178 116 Z"
          fill="url(#ghostGrad)" stroke="#E85484" stroke-width="3.5" stroke-linejoin="round"/>
  </g>

  <!-- ===== мордочка ===== -->
  <g>
    <ellipse cx="98" cy="92" rx="9.5" ry="11.5" fill="#3D2233"/>
    <ellipse cx="144" cy="92" rx="9.5" ry="11.5" fill="#3D2233"/>
    <circle cx="101.5" cy="87" r="3.2" fill="#FFFFFF"/>
    <circle cx="140.5" cy="87" r="3.2" fill="#FFFFFF"/>
    <circle cx="95" cy="97" r="1.8" fill="#FFFFFF" opacity="0.85"/>
    <circle cx="147" cy="97" r="1.8" fill="#FFFFFF" opacity="0.85"/>
    <!-- щёчки -->
    <ellipse cx="82" cy="108" rx="10" ry="6.5" fill="#F4B8CC" opacity="0.9"/>
    <ellipse cx="160" cy="108" rx="10" ry="6.5" fill="#F4B8CC" opacity="0.9"/>
    <!-- улыбка с маленьким клыком -->
    <path d="M 110 108 C 116 116 126 116 132 108" stroke="#3D2233" stroke-width="3.5"
          stroke-linecap="round" fill="none"/>
    <path d="M 117 113.5 L 119.5 119 L 122 113.5 Z" fill="#FFF8FC" stroke="#3D2233" stroke-width="1.2" stroke-linejoin="round"/>
  </g>
</svg>
'@

$LightJson = @'
{
    "display_mode": "light",
    "accent_color": "#E85484",
    "follow_windows_accent": false
}
'@

$LightQss = @'
/* =====================================================================
   kawaii-light.qss — РЕФЕРЕНСНАЯ светлая каваи-тема (привидение).
   Установщик пишет этот файл ТОЛЬКО если его ещё нет (или с -ForceLight):
   ваша существующая светлая тема не перезаписывается.

   Палитра:
     фон            #F7F1F8   нежно-лиловый белый
     карточки       #FFFFFF
     поля ввода     #FDF8FC
     границы        #E8C9DE
     акцент         #E85484   розовый (кнопки/фокус)
     лаванда        #C9A7DE   вторичный акцент
     текст          #4A2B3D
     текст muted    #9A7E8E

   Маскот: kawaii-ghost.svg в правом нижнем углу (см. примечания
   в kawaii-dark.qss: QFluentWidgets/Mica могут игнорировать QSS).
   ===================================================================== */

QMainWindow, QDialog {
    background-color: #F7F1F8;
    background-image: url("R:/Dev/settings/kawaii/kawaii-ghost.svg");
    background-repeat: no-repeat;
    background-position: right bottom;
    color: #4A2B3D;
    font-family: "Segoe UI";
}

QLabel { color: #4A2B3D; background: transparent; }
QLabel#muted, QLabel#hint, QLabel#subtitle { color: #9A7E8E; }
QStatusBar { color: #9A7E8E; background: transparent; }

QToolTip {
    background-color: #FDF8FC;
    color: #4A2B3D;
    border: 1px solid #E85484;
    border-radius: 4px;
    padding: 4px 8px;
}

QPushButton {
    background-color: #FFFFFF;
    color: #4A2B3D;
    border: 1px solid #E8C9DE;
    border-radius: 6px;
    padding: 6px 14px;
}
QPushButton:hover {
    background-color: #FDF0F6;
    border-color: #E85484;
}
QPushButton:pressed { background-color: #F8E2EC; }
QPushButton:disabled {
    background-color: #F2E7EE;
    color: #B9A0AE;
    border-color: #E8D5E1;
}
QPushButton:default {
    background-color: #E85484;
    color: #FFFFFF;
    border-color: #E85484;
    font-weight: 600;
}
QPushButton:default:hover { background-color: #EF6E97; }
QPushButton:default:pressed { background-color: #CE3F72; }

QLineEdit, QTextEdit, QPlainTextEdit, QSpinBox, QDoubleSpinBox {
    background-color: #FDF8FC;
    color: #4A2B3D;
    border: 1px solid #E8C9DE;
    border-radius: 6px;
    padding: 5px 8px;
    selection-background-color: #F2B8CF;
    selection-color: #4A2B3D;
}
QLineEdit:focus, QTextEdit:focus, QPlainTextEdit:focus,
QSpinBox:focus, QDoubleSpinBox:focus {
    border-color: #E85484;
}

QComboBox {
    background-color: #FDF8FC;
    color: #4A2B3D;
    border: 1px solid #E8C9DE;
    border-radius: 6px;
    padding: 5px 28px 5px 8px;
}
QComboBox:hover, QComboBox:focus { border-color: #E85484; }
QComboBox::drop-down {
    subcontrol-origin: padding;
    subcontrol-position: center right;
    width: 24px;
    border: none;
    border-left: 1px solid #E8C9DE;
    border-top-right-radius: 6px;
    border-bottom-right-radius: 6px;
    background: transparent;
}
QComboBox::down-arrow {
    width: 0;
    height: 0;
    border-left: 5px solid transparent;
    border-right: 5px solid transparent;
    border-top: 6px solid #E85484;
}
QComboBox QAbstractItemView {
    background-color: #FDF8FC;
    color: #4A2B3D;
    border: 1px solid #E8C9DE;
    selection-background-color: #F2B8CF;
    selection-color: #4A2B3D;
    outline: none;
}

QCheckBox, QRadioButton { color: #4A2B3D; spacing: 8px; background: transparent; }
QCheckBox::indicator, QRadioButton::indicator {
    width: 16px;
    height: 16px;
    border: 1px solid #E8C9DE;
    background-color: #FDF8FC;
}
QCheckBox::indicator { border-radius: 4px; }
QRadioButton::indicator { border-radius: 9px; }
QCheckBox::indicator:hover, QRadioButton::indicator:hover { border-color: #E85484; }
QCheckBox::indicator:checked, QRadioButton::indicator:checked {
    background-color: #E85484;
    border-color: #E85484;
}

QGroupBox {
    color: #4A2B3D;
    border: 1px solid #E8C9DE;
    border-radius: 8px;
    margin-top: 14px;
    padding-top: 8px;
    background: transparent;
}
QGroupBox::title {
    subcontrol-origin: margin;
    subcontrol-position: top left;
    left: 12px;
    padding: 0 4px;
    color: #E85484;
}

QTabWidget::pane {
    border: 1px solid #E8C9DE;
    border-radius: 6px;
    background-color: #F7F1F8;
    top: -1px;
}
QTabBar::tab {
    background-color: #FDF8FC;
    color: #9A7E8E;
    border: 1px solid #E8C9DE;
    border-bottom: none;
    border-top-left-radius: 6px;
    border-top-right-radius: 6px;
    padding: 7px 16px;
    margin-right: 2px;
}
QTabBar::tab:selected {
    background-color: #FFFFFF;
    color: #4A2B3D;
    border-color: #E85484;
}
QTabBar::tab:hover:!selected { color: #4A2B3D; }

QListWidget, QTreeWidget, QTableWidget, QListView, QTreeView, QTableView {
    background-color: #FFFFFF;
    color: #4A2B3D;
    border: 1px solid #E8C9DE;
    border-radius: 6px;
    alternate-background-color: #FCF4F9;
    outline: none;
}
QListWidget::item:selected, QTreeWidget::item:selected, QTableWidget::item:selected {
    background-color: #F2B8CF;
    color: #4A2B3D;
}
QHeaderView::section {
    background-color: #FDF8FC;
    color: #9A7E8E;
    border: none;
    border-right: 1px solid #EFDCE8;
    border-bottom: 1px solid #E8C9DE;
    padding: 5px 8px;
}

QMenuBar {
    background-color: #F7F1F8;
    color: #4A2B3D;
    border-bottom: 1px solid #EFDCE8;
}
QMenuBar::item:selected {
    background-color: #F2B8CF;
    border-radius: 4px;
}
QMenu {
    background-color: #FFFFFF;
    color: #4A2B3D;
    border: 1px solid #E8C9DE;
    border-radius: 6px;
    padding: 4px;
}
QMenu::item { padding: 6px 28px 6px 12px; border-radius: 4px; }
QMenu::item:selected { background-color: #F2B8CF; }
QMenu::separator { height: 1px; background: #E8C9DE; margin: 4px 8px; }

QScrollBar:vertical {
    background: #F7F1F8;
    width: 10px;
    margin: 0;
    border-radius: 5px;
}
QScrollBar::handle:vertical {
    background: #E8C9DE;
    min-height: 30px;
    border-radius: 5px;
}
QScrollBar::handle:vertical:hover { background: #E85484; }
QScrollBar::add-line:vertical, QScrollBar::sub-line:vertical {
    height: 0;
    background: none;
    border: none;
}
QScrollBar::add-page:vertical, QScrollBar::sub-page:vertical { background: #F7F1F8; }
QScrollBar:horizontal {
    background: #F7F1F8;
    height: 10px;
    margin: 0;
    border-radius: 5px;
}
QScrollBar::handle:horizontal {
    background: #E8C9DE;
    min-width: 30px;
    border-radius: 5px;
}
QScrollBar::handle:horizontal:hover { background: #E85484; }
QScrollBar::add-line:horizontal, QScrollBar::sub-line:horizontal {
    width: 0;
    background: none;
    border: none;
}
QScrollBar::add-page:horizontal, QScrollBar::sub-page:horizontal { background: #F7F1F8; }

QSlider::groove:horizontal {
    height: 6px;
    background: #EFDCE8;
    border-radius: 3px;
}
QSlider::sub-page:horizontal {
    background: #E85484;
    border-radius: 3px;
}
QSlider::handle:horizontal {
    width: 16px;
    height: 16px;
    margin: -5px 0;
    border-radius: 8px;
    background: #FFFFFF;
    border: 1px solid #E85484;
}
QProgressBar {
    background-color: #FDF8FC;
    border: 1px solid #E8C9DE;
    border-radius: 6px;
    text-align: center;
    color: #4A2B3D;
}
QProgressBar::chunk {
    border-radius: 5px;
    background: qlineargradient(x1:0, y1:0, x2:1, y2:0,
        stop:0 #E85484, stop:1 #C9A7DE);
}

QSplitter::handle { background: #EFDCE8; }
QDockWidget { color: #4A2B3D; titlebar-close-icon: none; titlebar-normal-icon: none; }
QDockWidget::title {
    background: #FDF8FC;
    padding: 6px;
    border: 1px solid #E8C9DE;
}
'@

$BatIcoB64 = @'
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
'@

$GhostIcoB64 = @'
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
'@

# ======================== Утилиты =============================
function Write-Info { param([string]$Message) Write-Host ("[install] {0}" -f $Message) -ForegroundColor DarkCyan }
function Write-Warn { param([string]$Message) Write-Host ("[install] ВНИМАНИЕ: {0}" -f $Message) -ForegroundColor Yellow }
function Write-Err  { param([string]$Message) Write-Host ("[install] ОШИБКА: {0}" -f $Message) -ForegroundColor Red }

function Read-Confirm {
    param([string]$Message, [bool]$DefaultYes = $true, [int]$TimeoutSec = 15)
    $defaultTag = if ($DefaultYes) { 'Y' } else { 'N' }
    Write-Host ("{0} [{1} через {2} с]: " -f $Message, $defaultTag, $TimeoutSec) -NoNewline
    $deadline = (Get-Date).AddSeconds($TimeoutSec)
    try {
        while ((Get-Date) -lt $deadline) {
            if ([Console]::KeyAvailable) {
                $key = [Console]::ReadKey($true)
                Write-Host $key.KeyChar
                if ($key.KeyChar -eq 'y' -or $key.KeyChar -eq 'Y' -or $key.KeyChar -eq 'н' -or $key.KeyChar -eq 'Н') { return $true }
                if ($key.KeyChar -eq 'n' -or $key.KeyChar -eq 'N' -or $key.KeyChar -eq 'т' -or $key.KeyChar -eq 'Т') { return $false }
            }
            Start-Sleep -Milliseconds 150
        }
    } catch {
        return $DefaultYes
    }
    Write-Host $defaultTag
    return $DefaultYes
}

$script:IsInteractive = -not $Quiet
if ($MyInvocation.PipelineLength -gt 1) { $script:IsInteractive = $false }
if ($script:IsInteractive) {
    try { $null = [Console]::KeyAvailable } catch { $script:IsInteractive = $false }
}

function New-UniqueBackup {
    param([string]$File)
    $base = "{0}.bak-{1}" -f $File, (Get-Date -Format 'yyyyMMdd-HHmmss-fff')
    $target = $base
    $n = 1
    while (Test-Path -LiteralPath $target) {
        $target = "{0}-{1}" -f $base, $n
        $n++
    }
    Copy-Item -LiteralPath $File -Destination $target -Force
    return $target
}

function Assert-WriteAllowed {
    param([string]$Path)
    if ($Path -match '\.\.') { throw ("путь с .. запрещён: {0}" -f $Path) }
    $full = [System.IO.Path]::GetFullPath($Path)
    $kawaiiPrefix = [System.IO.Path]::GetFullPath($KawaiiDir) + [System.IO.Path]::DirectorySeparatorChar
    $bakPrefix = [System.IO.Path]::GetFullPath($SettingsFile) + '.bak'
    if ($full.StartsWith($kawaiiPrefix, [System.StringComparison]::OrdinalIgnoreCase)) { return }
    if ($full.StartsWith($bakPrefix, [System.StringComparison]::OrdinalIgnoreCase)) { return }
    throw ("запись вне разрешённых путей запрещена: {0}" -f $full)
}

function Get-ProtectedSnapshot {
    $map = @{}
    $targets = @()
    if (Test-Path -LiteralPath $BinDir)     { $targets += @(Get-ChildItem -LiteralPath $BinDir -Recurse -File -ErrorAction SilentlyContinue) }
    if (Test-Path -LiteralPath $WinwsExe)   { $targets += @(Get-Item -LiteralPath $WinwsExe) }
    if (Test-Path -LiteralPath $PresetsDir) { $targets += @(Get-ChildItem -LiteralPath $PresetsDir -Recurse -File -ErrorAction SilentlyContinue) }
    if (Test-Path -LiteralPath $LuaDir)     { $targets += @(Get-ChildItem -LiteralPath $LuaDir -Recurse -File -ErrorAction SilentlyContinue) }
    if (Test-Path -LiteralPath $PremiumDb)  { $targets += @(Get-Item -LiteralPath $PremiumDb) }
    foreach ($d in @(Get-ChildItem -Path (Join-Path $RootDir 'rnkn_tyan*') -Directory -ErrorAction SilentlyContinue)) {
        $targets += @(Get-ChildItem -LiteralPath $d.FullName -Recurse -File -ErrorAction SilentlyContinue)
    }
    foreach ($f in $targets) {
        $hash = (Get-FileHash -LiteralPath $f.FullName -Algorithm SHA256).Hash
        $map[$f.FullName] = "{0}|{1}" -f $hash, $f.LastWriteTimeUtc.Ticks
    }
    return $map
}

function Compare-ProtectedSnapshots {
    param([hashtable]$Before, [hashtable]$After)
    $problems = @()
    foreach ($path in $Before.Keys) {
        if (-not $After.ContainsKey($path)) { $problems += ("удалён: {0}" -f $path) }
        elseif ($After[$path] -ne $Before[$path]) { $problems += ("изменён: {0}" -f $path) }
    }
    foreach ($path in $After.Keys) {
        if (-not $Before.ContainsKey($path)) { $problems += ("появился новый файл: {0}" -f $path) }
    }
    return $problems
}

function Write-ThemeFile {
    param([string]$Name, [string]$Content, [bool]$WithBom)
    $target = Join-Path $KawaiiDir $Name
    Assert-WriteAllowed -Path $target
    if (Test-Path -LiteralPath $target) {
        $bak = New-UniqueBackup -File $target
        Write-Info ("бэкап существующего {0} -> {1}" -f $Name, (Split-Path $bak -Leaf))
    }
    $enc = if ($WithBom) { New-Object System.Text.UTF8Encoding($true) } else { New-Object System.Text.UTF8Encoding($false) }
    [System.IO.File]::WriteAllText($target, $Content, $enc)
    Write-Info ("записан {0}" -f $Name)
}

function Write-IcoFile {
    param([string]$Name, [string]$B64)
    $target = Join-Path $KawaiiDir $Name
    Assert-WriteAllowed -Path $target
    if (Test-Path -LiteralPath $target) {
        $bak = New-UniqueBackup -File $target
        Write-Info ("бэкап существующего {0} -> {1}" -f $Name, (Split-Path $bak -Leaf))
    }
    $bytes = [System.Convert]::FromBase64String($B64)
    [System.IO.File]::WriteAllBytes($target, $bytes)
    Write-Info ("записан {0}" -f $Name)
}

# ============================================================
#                       ГЛАВНЫЙ ХОД
# ============================================================
$script:Failed = $false
try {
    Write-Info ("корень сборки: {0}" -f $RootDir)

    # ---------- fail-closed: приложение не должно работать ----------
    $running = @()
    if (@(Get-Process -Name 'Zapret' -ErrorAction SilentlyContinue).Count -gt 0)   { $running += 'Zapret.exe' }
    if (@(Get-Process -Name 'winws2' -ErrorAction SilentlyContinue).Count -gt 0)   { $running += 'winws2.exe' }
    if ($running.Count -gt 0) {
        Write-Err ("запущены {0}. Установка не выполняется — закройте приложение (включая трей) и повторите." -f ($running -join ', '))
        exit 1
    }

    # ---------- структура сборки ----------
    if (-not (Test-Path -LiteralPath $SettingsDir)) {
        Write-Err ("не найдена папка {0} — это не похоже на сборку Zapret2" -f $SettingsDir)
        exit 1
    }
    if (-not (Test-Path -LiteralPath $KawaiiDir)) {
        New-Item -ItemType Directory -Path $KawaiiDir -Force | Out-Null
        Write-Info ("создана папка {0}" -f $KawaiiDir)
    }

    # ---------- settings.json: только бэкап, никаких изменений ----------
    if (Test-Path -LiteralPath $SettingsFile) {
        $bak = New-UniqueBackup -File $SettingsFile
        Write-Info ("settings.json сохранён в {0} (установщик его не изменяет)" -f (Split-Path $bak -Leaf))

        # подтверждение, если текущая тема светлая
        try {
            $settingsObj = ConvertFrom-Json -InputObject ([System.IO.File]::ReadAllText($SettingsFile))
            $modeProp = $null
            foreach ($p in $settingsObj.PSObject.Properties) {
                if ($p.Name -ieq 'appearance' -and $p.Value -is [System.Management.Automation.PSCustomObject]) {
                    foreach ($q in $p.Value.PSObject.Properties) {
                        if ($q.Name -ieq 'display_mode') { $modeProp = $q }
                        if ($q.Name -ieq 'accent_color') { $accentProp = $q }
                    }
                }
                if ($p.Name -ieq 'display_mode') { $modeProp = $p }
                if ($p.Name -ieq 'accent_color') { $accentProp = $p }
            }
            if ($modeProp -and ("$($modeProp.Value)" -ieq 'light')) {
                if ($script:IsInteractive) {
                    $ok = Read-Confirm -Message 'Текущая тема светлая (display_mode=light). Установить файлы тёмной темы? [Y/N]' -DefaultYes $true
                    if (-not $ok) {
                        Write-Info 'Установка отменена пользователем.'
                        exit 0
                    }
                }
                Write-Warn 'текущая тема светлая: тёмные файлы будут установлены рядом; светлые файлы не перезаписываются'
            }
            if ($accentProp -and -not [string]::IsNullOrWhiteSpace("$($accentProp.Value)")) {
                if ($script:IsInteractive) {
                    $ok = Read-Confirm -Message ("В settings.json задан accent_color={0} (установщик его не меняет). Продолжить? [Y/N]" -f $accentProp.Value) -DefaultYes $true
                    if (-not $ok) {
                        Write-Info 'Установка отменена пользователем.'
                        exit 0
                    }
                }
            }
        } catch {
            Write-Warn ("settings.json не разобрался ({0}) — подтверждения пропущены, файл не изменялся" -f $_.Exception.Message)
        }
    } else {
        Write-Warn ("не найден {0} — резервная копия не создавалась" -f $SettingsFile)
    }

    # ---------- снимок защищённых файлов ----------
    $protectedBefore = Get-ProtectedSnapshot

    # ---------- запись файлов темы ----------
    Write-ThemeFile -Name 'ZapretKawaii.ps1' -Content $LauncherPs1 -WithBom $true
    Write-ThemeFile -Name 'kawaii-dark.json' -Content $DarkJson -WithBom $false
    Write-ThemeFile -Name 'kawaii-dark.qss' -Content $DarkQss -WithBom $false
    Write-ThemeFile -Name 'kawaii-bat.svg' -Content $BatSvg -WithBom $false
    Write-IcoFile -Name 'kawaii-bat.ico' -B64 $BatIcoB64
    Write-IcoFile -Name 'kawaii-ghost.ico' -B64 $GhostIcoB64

    # светлые файлы — только при отсутствии (или -ForceLight)
    $lightFiles = @(
        @{ Name = 'kawaii-light.json'; Content = $LightJson },
        @{ Name = 'kawaii-light.qss';  Content = $LightQss },
        @{ Name = 'kawaii-ghost.svg';  Content = $GhostSvg }
    )
    foreach ($lf in $lightFiles) {
        $target = Join-Path $KawaiiDir $lf.Name
        if ((Test-Path -LiteralPath $target) -and -not $ForceLight) {
            Write-Info ("{0} уже существует — не перезаписывается (светлая тема сохранена)" -f $lf.Name)
        } else {
            if ((Test-Path -LiteralPath $target) -and $ForceLight) {
                Write-Warn ("-ForceLight: перезапись {0} (создаётся .bak)" -f $lf.Name)
            }
            Write-ThemeFile -Name $lf.Name -Content $lf.Content -WithBom $false
        }
    }

    # ---------- копии исходников установщика ----------
    $copySources = @()
    if ($PSCommandPath) { $copySources += $PSCommandPath }
    if ($PSScriptRoot) {
        $copySources += (Join-Path $PSScriptRoot 'Install-ZapretKawaii.cmd')
        $copySources += (Join-Path $PSScriptRoot 'README-Zapret-Kawaii-Installer.md')
    }
    foreach ($src in $copySources) {
        if ($src -and (Test-Path -LiteralPath $src)) {
            $target = Join-Path $KawaiiDir (Split-Path $src -Leaf)
            Assert-WriteAllowed -Path $target
            if ((Split-Path $src -Leaf) -ieq (Split-Path $target -Leaf)) {
                if ([System.IO.Path]::GetFullPath($src) -ieq [System.IO.Path]::GetFullPath($target)) { continue }
            }
            Copy-Item -LiteralPath $src -Destination $target -Force
            Write-Info ("скопирован {0}" -f (Split-Path $src -Leaf))
        }
    }

    # ---------- инварианты: защищённые файлы не изменились ----------
    $protectedAfter = Get-ProtectedSnapshot
    $invProblems = Compare-ProtectedSnapshots -Before $protectedBefore -After $protectedAfter
    if ($invProblems.Count -gt 0) {
        Write-Err ("защищённые файлы изменились: {0}" -f (($invProblems | Select-Object -First 5) -join '; '))
        $script:Failed = $true
    } else {
        Write-Info ("bin\, exe\winws2.exe, presets\, lua\, premium.sqlite3, rnkn_tyan* не изменялись (файлов: {0})" -f $protectedBefore.Count)
    }

    # ---------- ярлыки ----------
    if ($NoShortcuts) {
        Write-Info 'ярлыки не создавались (-NoShortcuts)'
    } elseif (-not (Test-Path -LiteralPath $ZapretExe)) {
        Write-Warn ("не найден {0} — ярлыки не создавались" -f $ZapretExe)
    } else {
        $launcherPath = Join-Path $KawaiiDir 'ZapretKawaii.ps1'
        $batIco  = Join-Path $KawaiiDir 'kawaii-bat.ico'
        $ghostIco = Join-Path $KawaiiDir 'kawaii-ghost.ico'
        $w = New-Object -ComObject WScript.Shell

        $sc = $w.CreateShortcut((Join-Path $KawaiiDir 'Kawaii Dark.lnk'))
        $sc.TargetPath = 'powershell.exe'
        $sc.Arguments = '-NoProfile -ExecutionPolicy Bypass -File "{0}" -Mode Dark' -f $launcherPath
        $sc.WorkingDirectory = $RootDir
        $sc.IconLocation = $batIco
        $sc.Description = 'Каваи-тёмная тема (летучая мышка)'
        $sc.Save()
        Write-Info 'создан ярлык Kawaii Dark.lnk'

        $sc = $w.CreateShortcut((Join-Path $KawaiiDir 'Kawaii Light.lnk'))
        $sc.TargetPath = 'powershell.exe'
        $sc.Arguments = '-NoProfile -ExecutionPolicy Bypass -File "{0}" -Mode Light' -f $launcherPath
        $sc.WorkingDirectory = $RootDir
        $sc.IconLocation = $ghostIco
        $sc.Description = 'Каваи-светлая тема (привидение)'
        $sc.Save()
        Write-Info 'создан ярлык Kawaii Light.lnk'

        $sc = $w.CreateShortcut((Join-Path $KawaiiDir 'Kawaii QSS Test.lnk'))
        $sc.TargetPath = 'powershell.exe'
        $sc.Arguments = '-NoProfile -ExecutionPolicy Bypass -File "{0}" -QssTest -Mode Dark' -f $launcherPath
        $sc.WorkingDirectory = $RootDir
        $sc.IconLocation = $batIco
        $sc.Description = 'Проверка бат-QSS (kawaii-dark.qss + kawaii-bat.svg) без правок settings.json'
        $sc.Save()
        Write-Info 'создан ярлык Kawaii QSS Test.lnk'
    }

    Write-Info 'установка завершена'
    Write-Info 'следующий шаг: ярлык «Kawaii Dark» (см. план проверки в README)'
    if ($script:Failed) { exit 1 }
    exit 0
} catch {
    Write-Err $_.Exception.Message
    exit 1
}
