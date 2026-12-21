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
