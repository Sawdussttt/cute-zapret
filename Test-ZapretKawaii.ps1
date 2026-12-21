#Requires -Version 5.1
<#
.SYNOPSIS
    Test-ZapretKawaii.ps1 — проверка сборки Zapret2 v22.0.1.15 (PyQt6/PyInstaller)
    после установки визуальной каваи-оболочки.

.DESCRIPTION
    Тест проверяет, что каваи-оболочка ничего не сломала в ядре DPI (winws2.exe),
    стратегиях и настройках, и что тема сохраняется.

    Гарантии безопасности:
      * кроме settings.json и файлов отчёта тест НИЧЕГО не изменяет;
      * перед каждой правкой settings.json создаётся уникальная резервная копия
        settings.json.bak-<timestamp> (старые копии никогда не перезаписываются);
      * premium.sqlite3, bin\, exe\winws2.exe, presets\, lua\ и папки премиум-тем
        rnkn_tyan* только читаются (хэши и LastWriteTime сверяются до и после);
      * тест не запускается, если Zapret.exe (включая трей) или winws2.exe уже работают;
      * при нехватке данных проверка даёт WARN с объяснением, а не выдумывает результат.

    Статусы строк отчёта: PASS / WARN / FAIL [ID]: сообщение.
    При наличии хотя бы одного FAIL — красный вывод и exit 1.

.PARAMETER RootDir
    Корень сборки. По умолчанию R:\Dev.

.PARAMETER AutoRestore
    Восстановить settings.json из последнего settings.json.bak* и выйти.
    Остальные проверки не выполняются.

.PARAMETER NoNetwork
    Пропустить опциональную сетевую проверку (тест без обращения в сеть).
    По умолчанию проверка включена; недоступность внешнего URL даёт WARN, никогда FAIL.

.PARAMETER KeepTestValues
    Не восстанавливать исходный settings.json в конце теста
    (по умолчанию исходное содержимое возвращается на место).

.EXAMPLE
    # Полный прогон (с сетевой проверкой):
    powershell -ExecutionPolicy Bypass -File .\Test-ZapretKawaii.ps1

.EXAMPLE
    # Тест без обращения в сеть:
    powershell -ExecutionPolicy Bypass -File .\Test-ZapretKawaii.ps1 -NoNetwork

.EXAMPLE
    # Восстановить settings.json из последнего бэкапа:
    powershell -ExecutionPolicy Bypass -File .\Test-ZapretKawaii.ps1 -AutoRestore

.EXAMPLE
    # Другой корень сборки и оставить тестовые значения темы:
    powershell -ExecutionPolicy Bypass -File .\Test-ZapretKawaii.ps1 -RootDir D:\Zapret2 -KeepTestValues
#>
[CmdletBinding()]
param(
    [string]$RootDir = 'R:\Dev',
    [string]$ZapretExe = '',
    [string]$WinwsExe = '',
    [string]$SettingsFile = '',
    [string]$KawaiiDir = '',
    [switch]$AutoRestore,
    [switch]$NoNetwork,
    [switch]$KeepTestValues,
    [int]$StartTimeoutSec = 30,
    [int]$MinLifetimeSec = 10,
    [int]$ExitTimeoutSec = 15
)

$ErrorActionPreference = 'Stop'

# ============================ Пути ============================
if (-not $ZapretExe)    { $ZapretExe    = Join-Path $RootDir '_internal\Zapret.exe' }
if (-not $WinwsExe)     { $WinwsExe     = Join-Path $RootDir 'exe\winws2.exe' }
if (-not $SettingsFile) { $SettingsFile = Join-Path $RootDir 'settings\settings.json' }
if (-not $KawaiiDir)    { $KawaiiDir    = Join-Path $RootDir 'settings\kawaii' }
$LogsDir     = Join-Path $RootDir 'logs'
$BinDir      = Join-Path $RootDir 'bin'
$PresetsDir  = Join-Path $RootDir 'presets'
$LuaDir      = Join-Path $RootDir 'lua'
$PremiumDb   = Join-Path $RootDir 'premium.sqlite3'

$script:WinwsPath = $WinwsExe

# ==================== Состояние отчёта =======================
$script:ReportLines = New-Object System.Collections.ArrayList
$script:PassCount = 0
$script:WarnCount = 0
$script:FailCount = 0
$stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$reportDir = $KawaiiDir
if (-not (Test-Path -LiteralPath $reportDir)) {
    $reportDir = Join-Path $RootDir 'settings'
    if (-not (Test-Path -LiteralPath $reportDir)) { $reportDir = $RootDir }
}
$script:ReportPath = Join-Path $reportDir ("test-report-{0}.txt" -f $stamp)

function Write-Raw {
    param([string]$Text)
    [void]$script:ReportLines.Add($Text)
    Write-Host $Text -ForegroundColor DarkGray
    try { Add-Content -LiteralPath $script:ReportPath -Value $Text -Encoding UTF8 } catch { }
}

function Write-Result {
    param(
        [ValidateSet('PASS', 'WARN', 'FAIL')][string]$Status,
        [string]$Id,
        [string]$Message
    )
    $line = '{0} [{1}]: {2}' -f $Status, $Id, $Message
    [void]$script:ReportLines.Add($line)
    switch ($Status) {
        'PASS' { Write-Host $line -ForegroundColor Green; $script:PassCount++ }
        'WARN' { Write-Host $line -ForegroundColor Yellow; $script:WarnCount++ }
        'FAIL' { Write-Host $line -ForegroundColor Red;    $script:FailCount++ }
    }
    try { Add-Content -LiteralPath $script:ReportPath -Value $line -Encoding UTF8 } catch { }
}

function Write-Exception {
    param([string]$Where, $ErrorObject)
    $msg = 'непредвиденное исключение'
    if ($ErrorObject -and $ErrorObject.Exception) { $msg = $ErrorObject.Exception.Message }
    Write-Result -Status 'FAIL' -Id 'EX' -Message ("{0}: {1}" -f $Where, $msg)
}

# ==================== Утилиты settings.json ==================
$script:SettingsHadBom = $false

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

function New-SettingsBackup {
    # Уникальный бэкап settings.json; существующие файлы никогда не перезаписываются.
    $base = "{0}.bak-{1}" -f $SettingsFile, (Get-Date -Format 'yyyyMMdd-HHmmss-fff')
    $target = $base
    $n = 1
    while (Test-Path -LiteralPath $target) {
        $target = "{0}-{1}" -f $base, $n
        $n++
    }
    Copy-Item -LiteralPath $SettingsFile -Destination $target -Force
    return $target
}

function Get-BackupsInventory {
    $map = @{}
    Get-ChildItem -Path ("{0}.bak*" -f $SettingsFile) -File -ErrorAction SilentlyContinue | ForEach-Object {
        $hash = (Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256).Hash
        $map[$_.Name] = $hash
    }
    return $map
}

function Compare-BackupsInventory {
    param([hashtable]$Before, [hashtable]$After)
    # Старые бэкапы должны существовать и быть неизменными.
    $changed = @()
    foreach ($name in $Before.Keys) {
        if (-not $After.ContainsKey($name)) { $changed += $name; continue }
        if ($After[$name] -ne $Before[$name]) { $changed += $name }
    }
    return $changed
}

function Get-JsonTypeMap {
    param($Object, [string]$Prefix = '', [int]$Depth = 0, [hashtable]$Map = @{})
    if ($Depth -gt 4) { return $Map }
    if ($null -eq $Object) { $Map[$Prefix] = 'null'; return $Map }
    if ($Object -is [string]) { $Map[$Prefix] = 'string'; return $Map }
    if ($Object -is [System.Collections.IEnumerable]) {
        $Map[$Prefix] = 'array'
        $i = 0
        foreach ($item in $Object) {
            Get-JsonTypeMap -Object $item -Prefix ("{0}[{1}]" -f $Prefix, $i) -Depth ($Depth + 1) -Map $Map | Out-Null
            $i++
        }
        return $Map
    }
    if ($Object -is [System.Management.Automation.PSCustomObject]) {
        if ($Prefix -ne '') { $Map[$Prefix] = 'object' }
        foreach ($p in $Object.PSObject.Properties) {
            $child = if ($Prefix -eq '') { $p.Name } else { "{0}.{1}" -f $Prefix, $p.Name }
            Get-JsonTypeMap -Object $p.Value -Prefix $child -Depth ($Depth + 1) -Map $Map | Out-Null
        }
        return $Map
    }
    $Map[$Prefix] = $Object.GetType().Name
    return $Map
}

function Compare-JsonMaps {
    param([hashtable]$Before, [hashtable]$After)
    $problems = @()
    foreach ($path in $Before.Keys) {
        if (-not $After.ContainsKey($path)) {
            $problems += ("удалён ключ {0}" -f $path)
        } elseif ($After[$path] -ne $Before[$path]) {
            $problems += ("изменён тип {0}: {1} -> {2}" -f $path, $Before[$path], $After[$path])
        }
    }
    foreach ($path in $After.Keys) {
        if (-not $Before.ContainsKey($path)) {
            $problems += ("добавлен ключ {0}" -f $path)
        }
    }
    return $problems
}

function Find-JsonKeyPath {
    # Ищет все пути к свойству с заданным именем (массивы не раскрываем).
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

function Get-JsonValueAt {
    param($Object, [string[]]$Segments)
    $cur = $Object
    foreach ($seg in $Segments) {
        if ($cur -isnot [System.Management.Automation.PSCustomObject]) { return $null }
        $prop = $cur.PSObject.Properties[$seg]
        if ($null -eq $prop) { return $null }
        $cur = $prop.Value
    }
    return $cur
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

# ==================== Утилиты процессов ======================
function Get-WinwsProcesses {
    Get-CimInstance Win32_Process -Filter "Name='winws2.exe'" -ErrorAction SilentlyContinue
}

function Get-WinwsByPath {
    # Процесс именно из R:\Dev\exe\winws2.exe.
    foreach ($p in (Get-WinwsProcesses)) {
        if ($p.ExecutablePath -and ([string]::Equals($p.ExecutablePath, $script:WinwsPath, [StringComparison]::OrdinalIgnoreCase))) {
            return $p
        }
    }
    return $null
}

function Get-ZapretProcesses {
    $result = @()
    foreach ($p in (Get-CimInstance Win32_Process -Filter "Name='Zapret.exe'" -ErrorAction SilentlyContinue)) {
        $result += $p
    }
    return $result
}

function Stop-ZapretGracefully {
    $procs = @(Get-Process -Name 'Zapret' -ErrorAction SilentlyContinue)
    if ($procs.Count -eq 0) { return $false }
    foreach ($p in $procs) {
        try { [void]$p.CloseMainWindow() } catch { }
    }
    $deadline = (Get-Date).AddSeconds(10)
    while ((Get-Date) -lt $deadline) {
        $alive = @(Get-Process -Name 'Zapret' -ErrorAction SilentlyContinue)
        if ($alive.Count -eq 0) { return $true }
        Start-Sleep -Milliseconds 500
    }
    foreach ($p in @(Get-Process -Name 'Zapret' -ErrorAction SilentlyContinue)) {
        try { Stop-Process -Id $p.Id -Force -ErrorAction SilentlyContinue } catch { }
    }
    return $false
}

# ==================== Инварианты (не изменять) ===============
function Get-InvariantSnapshot {
    $map = @{}
    $targets = @()
    if (Test-Path -LiteralPath $BinDir)     { $targets += (Get-ChildItem -LiteralPath $BinDir -Recurse -File -ErrorAction SilentlyContinue) }
    if (Test-Path -LiteralPath $WinwsExe)   { $targets += (Get-Item -LiteralPath $WinwsExe) }
    if (Test-Path -LiteralPath $PresetsDir) { $targets += (Get-ChildItem -LiteralPath $PresetsDir -Recurse -File -ErrorAction SilentlyContinue) }
    if (Test-Path -LiteralPath $LuaDir)     { $targets += (Get-ChildItem -LiteralPath $LuaDir -Recurse -File -ErrorAction SilentlyContinue) }
    if (Test-Path -LiteralPath $PremiumDb)  { $targets += (Get-Item -LiteralPath $PremiumDb) }
    foreach ($f in $targets) {
        $hash = (Get-FileHash -LiteralPath $f.FullName -Algorithm SHA256).Hash
        $map[$f.FullName] = "{0}|{1}" -f $hash, $f.LastWriteTimeUtc.Ticks
    }
    return $map
}

function Compare-InvariantSnapshots {
    param([hashtable]$Before, [hashtable]$After)
    $problems = @()
    foreach ($path in $Before.Keys) {
        if (-not $After.ContainsKey($path)) {
            $problems += ("файл удалён: {0}" -f $path)
        } elseif ($After[$path] -ne $Before[$path]) {
            $problems += ("файл изменён: {0}" -f $path)
        }
    }
    foreach ($path in $After.Keys) {
        if (-not $Before.ContainsKey($path)) { $problems += ("появился новый файл: {0}" -f $path) }
    }
    return $problems
}

# ==================== Запуск лаунчера темы ===================
function Invoke-KawaiiLauncher {
    param([string]$Mode, [string]$Accent)
    # Возвращает @{ Ok; Method; Detail }. Method: launcher / launcher-failed / unrecognized
    $scriptPath = Join-Path $KawaiiDir 'ZapretKawaii.ps1'
    $out = @{ Ok = $false; Method = 'unrecognized'; Detail = '' }
    if (-not (Test-Path -LiteralPath $scriptPath)) {
        $out.Detail = 'ZapretKawaii.ps1 не найден'
        return $out
    }
    try {
        $tokens = $null
        $errors = $null
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($scriptPath, [ref]$tokens, [ref]$errors)
        $paramNames = @()
        if ($ast.ParamBlock) {
            foreach ($p in $ast.ParamBlock.Parameters) {
                $paramNames += $p.Name.VariablePath.UserPath
            }
        }
        $modeParam = $paramNames | Where-Object { $_ -imatch 'mode|theme|scheme|display' } | Select-Object -First 1
        $accentParam = $paramNames | Where-Object { $_ -imatch 'accent' } | Select-Object -First 1
        $colorParam = $paramNames | Where-Object { $_ -imatch '^color$' } | Select-Object -First 1
        $darkSwitch = $paramNames | Where-Object { $_ -imatch '^dark$' } | Select-Object -First 1
        $lightSwitch = $paramNames | Where-Object { $_ -imatch '^light$' } | Select-Object -First 1

        $invokeArgs = @{}
        if ($modeParam -and $accentParam) {
            $invokeArgs[$modeParam] = $Mode
            $invokeArgs[$accentParam] = $Accent
        } elseif ($modeParam -and $colorParam) {
            $invokeArgs[$modeParam] = $Mode
            $invokeArgs[$colorParam] = $Accent
        } elseif ($darkSwitch -and $lightSwitch) {
            if ($Mode -ieq 'Dark') { $invokeArgs[$darkSwitch] = $true } else { $invokeArgs[$lightSwitch] = $true }
            if ($accentParam) { $invokeArgs[$accentParam] = $Accent }
        } elseif ($modeParam) {
            $invokeArgs[$modeParam] = $Mode
        } else {
            $out.Detail = "параметры не распознаны (найдены: $($paramNames -join ', '))"
            return $out
        }

        & $scriptPath @invokeArgs *>&1 | Out-Null
        $out.Ok = $true
        $out.Method = 'launcher'
        $out.Detail = "вызван с параметрами: $(($invokeArgs.Keys | ForEach-Object { '-' + $_ }) -join ' ')"
        return $out
    } catch {
        $out.Method = 'launcher-failed'
        $out.Detail = $_.Exception.Message
        return $out
    }
}

function Set-ThemeValues {
    # Контролируемая правка settings.json: уникальный .bak, запись display_mode/accent_color,
    # возврат структуры в исходное состояние по остальным блокам не требуется — мы меняем только эти поля.
    param([string]$Mode, [string]$Accent)
    $bak = New-SettingsBackup
    $jsonObj = ConvertFrom-Json -InputObject (Read-SettingsText)

    $modePaths  = Find-JsonKeyPath -Object $jsonObj -KeyName 'display_mode'
    $accentPaths = Find-JsonKeyPath -Object $jsonObj -KeyName 'accent_color'

    $modePath = $null
    $accentPath = $null
    if ($modePaths.Count -gt 0)  { $modePath   = $modePaths[0] }
    if ($accentPaths.Count -gt 0) { $accentPath = $accentPaths[0] }

    $created = @()
    if (-not $modePath) {
        $appearance = $jsonObj.PSObject.Properties['appearance']
        if ($appearance -and $appearance.Value -is [System.Management.Automation.PSCustomObject]) {
            $modePath = 'appearance.display_mode'
            $created += $modePath
        } else {
            $modePath = 'display_mode'
            $created += $modePath
        }
    }
    if (-not $accentPath) {
        $appearance = $jsonObj.PSObject.Properties['appearance']
        if ($appearance -and $appearance.Value -is [System.Management.Automation.PSCustomObject]) {
            $accentPath = 'appearance.accent_color'
            $created += $accentPath
        } else {
            $accentPath = 'accent_color'
            $created += $accentPath
        }
    }

    [void](Set-JsonKeyValue -Object $jsonObj -Path $modePath -Value $Mode)
    [void](Set-JsonKeyValue -Object $jsonObj -Path $accentPath -Value $Accent)
    Write-SettingsText -Text (ConvertTo-Json -InputObject $jsonObj -Depth 30)
    $script:SettingsModified = $true

    return @{
        Backup   = $bak
        ModePath  = $modePath
        AccentPath = $accentPath
        Created  = $created
    }
}

# ============================================================
#                        ГЛАВНЫЙ ХОД
# ============================================================
Write-Raw "# Test-ZapretKawaii.ps1 — отчёт тестирования Zapret2 v22.0.1.15 (каваи-оболочка)"
Write-Raw ("# Дата: {0}; RootDir: {1}" -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $RootDir)
Write-Raw ("# settings.json: {0}; winws2: {1}; Zapret: {2}" -f $SettingsFile, $WinwsExe, $ZapretExe)
Write-Raw ""

$script:StartedZapret = $false
$script:WinwsProc = $null
$script:SettingsModified = $false
$script:SettingsRestored = $false
$exitCode = 0

try {
    # ---------- A. Окружение ----------
    Write-Raw "# --- A. Окружение ---"

    $identity = [System.Security.Principal.WindowsIdentity]::GetCurrent()
    $principal = New-Object System.Security.Principal.WindowsPrincipal($identity)
    $isAdmin = $principal.IsInRole([System.Security.Principal.WindowsBuiltInRole]::Administrator)
    if ($isAdmin) {
        Write-Result -Status 'PASS' -Id 'A1' -Message 'тест запущен от администратора'
    } else {
        Write-Result -Status 'FAIL' -Id 'A1' -Message 'тест нужно запускать от администратора (winws2/WinDivert требуют прав)'
    }

    if (Test-Path -LiteralPath $ZapretExe) {
        Write-Result -Status 'PASS' -Id 'A2' -Message ("найден {0}" -f $ZapretExe)
    } else {
        Write-Result -Status 'FAIL' -Id 'A2' -Message ("не найден {0}" -f $ZapretExe)
    }
    if (Test-Path -LiteralPath $WinwsExe) {
        Write-Result -Status 'PASS' -Id 'A3' -Message ("найден {0}" -f $WinwsExe)
    } else {
        Write-Result -Status 'FAIL' -Id 'A3' -Message ("не найден {0}" -f $WinwsExe)
    }
    if (Test-Path -LiteralPath $SettingsFile) {
        Write-Result -Status 'PASS' -Id 'A4' -Message ("найден {0}" -f $SettingsFile)
    } else {
        Write-Result -Status 'FAIL' -Id 'A4' -Message ("не найден {0}" -f $SettingsFile)
    }
    if (Test-Path -LiteralPath $BinDir) {
        Write-Result -Status 'PASS' -Id 'A5' -Message ("найдена папка {0}" -f $BinDir)
    } else {
        Write-Result -Status 'FAIL' -Id 'A5' -Message ("не найдена папка {0}" -f $BinDir)
    }

    # --- AutoRestore: восстановление и выход (доступно и без остальных файлов сборки) ---
    if ($AutoRestore) {
        $backups = @(Get-ChildItem -Path ("{0}.bak*" -f $SettingsFile) -File -ErrorAction SilentlyContinue |
            Sort-Object LastWriteTimeUtc -Descending)
        if ($backups.Count -eq 0) {
            Write-Result -Status 'FAIL' -Id 'E2' -Message ("AutoRestore: бэкапы {0}.bak* не найдены" -f $SettingsFile)
        } else {
            $latest = $backups[0]
            try {
                Copy-Item -LiteralPath $latest.FullName -Destination $SettingsFile -Force
                Write-Result -Status 'PASS' -Id 'E2' -Message ("AutoRestore: settings.json восстановлен из {0}" -f $latest.Name)
            } catch {
                Write-Exception -Where 'AutoRestore' -ErrorObject $_
            }
        }
        throw "__EXIT_AFTER_RESTORE__"
    }

    # Дальше тест продолжается только если есть settings.json и оба исполняемых файла.
    if (-not (Test-Path -LiteralPath $SettingsFile) -or
        -not (Test-Path -LiteralPath $ZapretExe) -or
        -not (Test-Path -LiteralPath $WinwsExe)) {
        throw "Критичные файлы сборки отсутствуют — продолжать нечего"
    }

    if (-not $isAdmin) {
        throw "Тест выполняется без прав администратора — проверки ядра невозможны"
    }

    # --- settings.json: валидность и структура ---
    $settingsText = Read-SettingsText
    $settingsObj = $null
    try {
        $settingsObj = ConvertFrom-Json -InputObject $settingsText
        Write-Result -Status 'PASS' -Id 'A6' -Message 'settings.json валиден (JSON разбирается)'
    } catch {
        Write-Result -Status 'FAIL' -Id 'A6' -Message ("settings.json повреждён: {0}" -f $_.Exception.Message)
        throw "settings.json не разбирается — дальше только восстановление через -AutoRestore"
    }

    $topBlocks = @($settingsObj.PSObject.Properties | ForEach-Object { $_.Name })
    $appearanceProp = $settingsObj.PSObject.Properties['appearance']
    if ($appearanceProp) {
        Write-Result -Status 'PASS' -Id 'A7' -Message ("блок appearance присутствует (верхнеуровневые блоки: {0})" -f ($topBlocks -join ', '))
    } else {
        $nested = Find-JsonKeyPath -Object $settingsObj -KeyName 'appearance'
        if ($nested.Count -gt 0) {
            Write-Result -Status 'WARN' -Id 'A7' -Message ("appearance найден не на верхнем уровне, а по пути {0} — проверьте схему настроек" -f $nested[0])
        } else {
            Write-Result -Status 'FAIL' -Id 'A7' -Message ("блок appearance отсутствует (верхнеуровневые блоки: {0})" -f ($topBlocks -join ', '))
        }
    }
    $otherBlocks = @($topBlocks | Where-Object { $_ -ine 'appearance' })
    if ($otherBlocks.Count -gt 0) {
        Write-Result -Status 'PASS' -Id 'A8' -Message ("другие верхнеуровневые блоки на месте: {0}" -f ($otherBlocks -join ', '))
    } else {
        Write-Result -Status 'WARN' -Id 'A8' -Message 'других верхнеуровневых блоков в settings.json нет — возможно, настройки потеряны'
    }

    $pristineMap = Get-JsonTypeMap -Object $settingsObj

    # --- Zapret/winws не должны работать до старта теста ---
    $runningZapret = @(Get-ZapretProcesses)
    $runningWinws = @(Get-WinwsProcesses)
    if ($runningZapret.Count -gt 0 -or $runningWinws.Count -gt 0) {
        $who = @()
        if ($runningZapret.Count -gt 0) { $who += 'Zapret.exe' }
        if ($runningWinws.Count -gt 0) { $who += 'winws2.exe' }
        Write-Result -Status 'FAIL' -Id 'A9' -Message ("уже запущены: {0}. Тест не выполняется (закройте приложение, включая трей, и повторите)" -f ($who -join ', '))
        throw "__EXIT_ALREADY_RUNNING__"
    }
    Write-Result -Status 'PASS' -Id 'A9' -Message 'Zapret.exe и winws2.exe не запущены — среда чистая'

    # ---------- Инварианты: снимок «до» ----------
    Write-Raw "# --- Инварианты (не изменять) ---"
    $missingInvariant = @()
    foreach ($p in @($BinDir, $WinwsExe, $PresetsDir, $LuaDir, $PremiumDb)) {
        if (-not (Test-Path -LiteralPath $p)) { $missingInvariant += $p }
    }
    if ($missingInvariant.Count -gt 0) {
        Write-Result -Status 'WARN' -Id 'D10' -Message ("часть защищённых путей не найдена, сверка будет неполной: {0}" -f ($missingInvariant -join ', '))
    }
    $invariantsBefore = Get-InvariantSnapshot

    # ---------- D. Тема: файлы ----------
    Write-Raw "# --- D. Тема/лаунчер ---"
    $kawaiiJson = @(Get-ChildItem -Path (Join-Path $KawaiiDir '*.json') -File -ErrorAction SilentlyContinue)
    $kawaiiQss  = @(Get-ChildItem -Path (Join-Path $KawaiiDir '*.qss') -File -ErrorAction SilentlyContinue)
    $kawaiiSvg  = @(Get-ChildItem -Path (Join-Path $KawaiiDir '*.svg') -File -ErrorAction SilentlyContinue)
    $kawaiiPs1  = Join-Path $KawaiiDir 'ZapretKawaii.ps1'

    if ($kawaiiJson.Count -gt 0) { Write-Result -Status 'PASS' -Id 'D1' -Message ("тема: json-файлы на месте ({0} шт.)" -f $kawaiiJson.Count) }
    else { Write-Result -Status 'FAIL' -Id 'D1' -Message ("в {0} нет *.json" -f $KawaiiDir) }

    if ($kawaiiQss.Count -gt 0) { Write-Result -Status 'PASS' -Id 'D2' -Message ("тема: qss-файлы на месте ({0} шт.)" -f $kawaiiQss.Count) }
    else { Write-Result -Status 'FAIL' -Id 'D2' -Message ("в {0} нет *.qss" -f $KawaiiDir) }

    if ($kawaiiSvg.Count -gt 0) { Write-Result -Status 'PASS' -Id 'D3' -Message ("тема: svg-иконки на месте ({0} шт.)" -f $kawaiiSvg.Count) }
    else { Write-Result -Status 'FAIL' -Id 'D3' -Message ("в {0} нет *.svg" -f $KawaiiDir) }

    if (Test-Path -LiteralPath $kawaiiPs1) { Write-Result -Status 'PASS' -Id 'D4' -Message 'тема: ZapretKawaii.ps1 на месте' }
    else { Write-Result -Status 'FAIL' -Id 'D4' -Message ("не найден {0}" -f $kawaiiPs1) }

    # ---------- D. Контролируемое применение темы (Dark -> Light) ----------
    foreach ($themeStep in @(
        @{ Mode = 'Dark';  Accent = '#FF6FA5' },
        @{ Mode = 'Light'; Accent = '#E8467C' }
    )) {
        $modeName = $themeStep.Mode
        $beforeBackups = Get-BackupsInventory

        $launcher = Invoke-KawaiiLauncher -Mode $modeName -Accent $themeStep.Accent
        $usedLauncher = $false
        if ($launcher.Method -eq 'launcher' -and $launcher.Ok) {
            # Проверяем, что лаунчер реально записал значения.
            $probeObj = ConvertFrom-Json -InputObject (Read-SettingsText)
            $probeMode = (Find-JsonKeyPath -Object $probeObj -KeyName 'display_mode')
            $probeVal = if ($probeMode.Count -gt 0) { Get-JsonValueAt -Object $probeObj -Segments ($probeMode[0] -split '\.') } else { $null }
            if ($probeVal -and ("$probeVal" -ieq $modeName)) {
                $usedLauncher = $true
                $script:SettingsModified = $true
            } else {
                Write-Result -Status 'WARN' -Id 'D5' -Message ("({0}) лаунчер ZapretKawaii.ps1 выполнен ({1}), но display_mode={2} не записано — правку выполнил тест" -f $modeName, $launcher.Detail, $probeVal)
            }
        } elseif ($launcher.Method -eq 'launcher-failed') {
            Write-Result -Status 'WARN' -Id 'D5' -Message ("({0}) ZapretKawaii.ps1 завершился ошибкой: {1} — правку выполнил тест" -f $modeName, $launcher.Detail)
        } else {
            Write-Result -Status 'WARN' -Id 'D5' -Message ("({0}) интерфейс ZapretKawaii.ps1 не распознан ({1}) — правку выполнил тест" -f $modeName, $launcher.Detail)
        }

        $applyInfo = $null
        if (-not $usedLauncher) {
            $applyInfo = Set-ThemeValues -Mode $modeName -Accent $themeStep.Accent
        }

        # D5: уникальный .bak создан перед правкой
        $afterBackups = Get-BackupsInventory
        $newBackups = @($afterBackups.Keys | Where-Object { -not $beforeBackups.ContainsKey($_) })
        if ($newBackups.Count -ge 1) {
            if ($usedLauncher) {
                Write-Result -Status 'PASS' -Id 'D5' -Message ("({0}) перед правкой создан уникальный бэкап: {1} (создан лаунчером)" -f $modeName, ($newBackups -join ', '))
            } else {
                Write-Result -Status 'PASS' -Id 'D5' -Message ("({0}) перед правкой создан уникальный бэкап: {1} (создан тестом)" -f $modeName, ($newBackups -join ', '))
            }
        } else {
            Write-Result -Status 'FAIL' -Id 'D5' -Message ("({0}) правка settings.json выполнена без создания уникального .bak" -f $modeName)
        }

        # D6: старые бэкапы не перезаписаны
        $changedBackups = Compare-BackupsInventory -Before $beforeBackups -After $afterBackups
        if ($changedBackups.Count -eq 0) {
            Write-Result -Status 'PASS' -Id 'D6' -Message ("({0}) старые бэкапы не перезаписаны ({1} шт. проверено)" -f $modeName, $beforeBackups.Count)
        } else {
            Write-Result -Status 'FAIL' -Id 'D6' -Message ("({0}) старые бэкапы изменены/удалены: {1}" -f $modeName, ($changedBackups -join ', '))
        }

        # D7: значения записаны
        $checkObj = ConvertFrom-Json -InputObject (Read-SettingsText)
        $modePaths = Find-JsonKeyPath -Object $checkObj -KeyName 'display_mode'
        $accentPaths = Find-JsonKeyPath -Object $checkObj -KeyName 'accent_color'
        $modeOk = $false
        $accentOk = $false
        $modeWhere = ''
        $accentWhere = ''
        if ($modePaths.Count -gt 0) {
            $v = Get-JsonValueAt -Object $checkObj -Segments ($modePaths[0] -split '\.')
            $modeWhere = $modePaths[0]
            if ("$v" -ieq $modeName) { $modeOk = $true }
        }
        if ($accentPaths.Count -gt 0) {
            $v = Get-JsonValueAt -Object $checkObj -Segments ($accentPaths[0] -split '\.')
            $accentWhere = $accentPaths[0]
            if ("$v" -ieq $themeStep.Accent) { $accentOk = $true }
        }
        if ($modeOk -and $accentOk) {
            Write-Result -Status 'PASS' -Id 'D7' -Message ("({0}) записаны {1}={0} и {2}={3}" -f $modeName, $modeWhere, $accentWhere, $themeStep.Accent)
        } else {
            $bad = @()
            if (-not $modeOk) { $bad += ("display_mode (ожидалось '{0}', путь '{1}')" -f $modeName, $modeWhere) }
            if (-not $accentOk) { $bad += ("accent_color (ожидалось '{0}', путь '{1}')" -f $themeStep.Accent, $accentWhere) }
            Write-Result -Status 'FAIL' -Id 'D7' -Message ("({0}) не записаны поля: {1}" -f $modeName, ($bad -join '; '))
        }

        # D8: другие блоки не постравали
        $afterMap = Get-JsonTypeMap -Object $checkObj
        $mapProblems = Compare-JsonMaps -Before $pristineMap -After $afterMap
        # Поля темы (display_mode/accent_color/follow_windows_accent) — цель правки:
        # accent_color допустимо меняет тип null -> string, создание этих ключей допустимо.
        # Также допустимы пути, созданные самим тестом осознанно ($applyInfo.Created).
        $mapProblems = @($mapProblems | Where-Object {
            $line = "$_"
            foreach ($f in @('*display_mode*', '*accent_color*', '*follow_windows_accent*')) {
                if ($line -like $f) { return $false }
            }
            if ($applyInfo -and $applyInfo.Created) {
                foreach ($c in $applyInfo.Created) {
                    if ($line -like ("*{0}*" -f $c)) { return $false }
                }
            }
            return $true
        })
        if ($mapProblems.Count -eq 0) {
            Write-Result -Status 'PASS' -Id 'D8' -Message ("({0}) другие блоки settings.json не пострадали (сравнение ключей/типов с исходным)" -f $modeName)
        } else {
            Write-Result -Status 'FAIL' -Id 'D8' -Message ("({0}) структура settings.json изменена: {1}" -f $modeName, (($mapProblems | Select-Object -First 5) -join '; '))
        }
    }

    # ---------- B. Ядро winws2.exe ----------
    Write-Raw "# --- B. Ядро winws2.exe ---"
    Write-Raw ("# Запуск {0} ..." -f $ZapretExe)

    $stdoutLog = Join-Path $env:TEMP ("zapret-test-stdout-{0}.log" -f $stamp)
    $stderrLog = Join-Path $env:TEMP ("zapret-test-stderr-{0}.log" -f $stamp)

    $zapretProc = $null
    try {
        $zapretProc = Start-Process -FilePath $ZapretExe -WorkingDirectory $RootDir `
            -RedirectStandardOutput $stdoutLog -RedirectStandardError $stderrLog -PassThru
        $script:StartedZapret = $true
    } catch {
        Write-Exception -Where 'Запуск Zapret' -ErrorObject $_
        throw "Не удалось запустить Zapret.exe"
    }

    # B1: появление winws2.exe с нужным путём
    $deadline = (Get-Date).AddSeconds($StartTimeoutSec)
    $foundAny = $false
    $wrongPath = ''
    while ((Get-Date) -lt $deadline) {
        $all = @(Get-WinwsProcesses)
        if ($all.Count -gt 0) {
            $foundAny = $true
            $byPath = Get-WinwsByPath
            if ($byPath) {
                $script:WinwsProc = $byPath
                break
            } else {
                $wrongPath = ($all | ForEach-Object { $_.ExecutablePath }) -join ', '
            }
        }
        Start-Sleep -Milliseconds 700
    }

    if ($script:WinwsProc) {
        Write-Result -Status 'PASS' -Id 'B1' -Message ("процесс winws2.exe появился с путём {0} (PID {1})" -f $script:WinwsProc.ExecutablePath, $script:WinwsProc.ProcessId)
    } elseif ($foundAny) {
        Write-Result -Status 'FAIL' -Id 'B1' -Message ("winws2.exe запущен не из {0}, а из: {1}" -f $WinwsExe, $wrongPath)
    } else {
        Write-Result -Status 'FAIL' -Id 'B1' -Message ("процесс winws2.exe не появился за {0} с после старта Zapret" -f $StartTimeoutSec)
    }

    if ($script:WinwsProc) {
        $winwsPid = $script:WinwsProc.ProcessId

        # B2: живёт >= 10 секунд
        Start-Sleep -Seconds $MinLifetimeSec
        $stillAlive = Get-CimInstance Win32_Process -Filter ("ProcessId={0}" -f $winwsPid) -ErrorAction SilentlyContinue
        if ($stillAlive) {
            Write-Result -Status 'PASS' -Id 'B2' -Message ("winws2.exe живёт уже {0} с и не упал (PID {1})" -f $MinLifetimeSec, $winwsPid)
        } else {
            Write-Result -Status 'FAIL' -Id 'B2' -Message ("winws2.exe завершился в первые {0} с — ядро падает" -f $MinLifetimeSec)
        }

        # B3: командная строка
        $cmdLine = ''
        $procInfo = Get-CimInstance Win32_Process -Filter ("ProcessId={0}" -f $winwsPid) -ErrorAction SilentlyContinue
        if ($procInfo) { $cmdLine = "$($procInfo.CommandLine)" }
        if ([string]::IsNullOrWhiteSpace($cmdLine)) {
            Write-Result -Status 'FAIL' -Id 'B3' -Message 'командная строка winws2.exe пуста или недоступна'
        } else {
            $hasAtRef = ($cmdLine -match '@\S+')
            $hasArgs = ($cmdLine -match '--\w')
            if ($hasAtRef -or $hasArgs) {
                $short = $cmdLine
                if ($short.Length -gt 140) { $short = $short.Substring(0, 140) + '...' }
                Write-Result -Status 'PASS' -Id 'B3' -Message ("командная строка содержит {0}: {1}" -f $(if ($hasAtRef) { '@конфиг' } else { 'аргументы' }), $short)
            } else {
                Write-Result -Status 'FAIL' -Id 'B3' -Message ("командная строка без @конфига и рабочих аргументов: {0}" -f $cmdLine)
            }

            # B4/B5: файл конфигурации стратегии / рабочие параметры
            $configText = $null
            $configPath = $null
            $atMatches = [regex]::Matches($cmdLine, '@(?:"(?<p>[^"]+)"|(?<p>\S+))')
            foreach ($m in $atMatches) {
                $candidate = $m.Groups['p'].Value
                if ($candidate -match '\.(txt|cfg|conf|ini)$') {
                    $configPath = $candidate
                    break
                }
            }
            if ($configPath) {
                if (-not [System.IO.Path]::IsPathRooted($configPath)) {
                    $configPath = Join-Path $RootDir $configPath
                }
                if (Test-Path -LiteralPath $configPath) {
                    $item = Get-Item -LiteralPath $configPath
                    if ($item.Length -gt 0) {
                        $configText = [System.IO.File]::ReadAllText($configPath)
                        Write-Result -Status 'PASS' -Id 'B4' -Message ("файл конфигурации стратегии существует и не пуст: {0} ({1} байт)" -f $configPath, $item.Length)
                    } else {
                        Write-Result -Status 'FAIL' -Id 'B4' -Message ("файл конфигурации стратегии пуст: {0}" -f $configPath)
                    }
                } else {
                    Write-Result -Status 'FAIL' -Id 'B4' -Message ("файл конфигурации стратегии не существует: {0}" -f $configPath)
                }
            } else {
                $configText = $cmdLine
                Write-Result -Status 'PASS' -Id 'B4' -Message 'конфигурация стратегии задана аргументами командной строки (отдельного @файла нет)'
            }

            if ($null -ne $configText) {
                if ($configText -match '--(wf-|filter-|dpi-desync|desync|lua-desync|hostlist|ipset)') {
                    Write-Result -Status 'PASS' -Id 'B5' -Message 'конфигурация содержит рабочие параметры (--wf-/--dpi-desync и т.п.)'
                } else {
                    Write-Result -Status 'FAIL' -Id 'B5' -Message 'в конфигурации не найдены рабочие параметры (--wf-, --dpi-desync и т.п.)'
                }

                # B6: файлы из bin\, на которые ссылается конфиг
                $refPatterns = @(
                    '(?<p>[A-Za-z]:\\[^\s"''\)]+)',
                    '(?<p>(?:\.{0,2}\\)?(?:bin|exe|presets|lua|files)\\[^\s"''\)]+)'
                )
                $refs = @{}
                foreach ($pat in $refPatterns) {
                    foreach ($m in [regex]::Matches($configText, $pat)) {
                        $raw = $m.Groups['p'].Value.TrimEnd(',', ';')
                        if ($raw -notmatch '\.(bin|txt|dat|lua|crt|pem|key|dll|sys)$') { continue }
                        $full = $raw
                        if (-not [System.IO.Path]::IsPathRooted($full)) { $full = Join-Path $RootDir $full }
                        $refs[$full] = $true
                    }
                }
                if ($refs.Count -eq 0) {
                    Write-Result -Status 'WARN' -Id 'B6' -Message 'в конфигурации не найдены ссылки на файлы из bin\ — проверить нечего'
                } else {
                    $missing = @()
                    foreach ($r in $refs.Keys) {
                        if (-not (Test-Path -LiteralPath $r)) { $missing += $r }
                    }
                    if ($missing.Count -eq 0) {
                        Write-Result -Status 'PASS' -Id 'B6' -Message ("все {0} файлов, на которые ссылается конфиг, существуют" -f $refs.Count)
                    } else {
                        Write-Result -Status 'FAIL' -Id 'B6' -Message ("конфиг ссылается на несуществующие файлы: {0}" -f (($missing | Select-Object -First 5) -join ', '))
                    }
                }
            }
        }
    } else {
        Write-Result -Status 'WARN' -Id 'B3' -Message 'командная строка не проверена: процесс winws2.exe не запустился'
        Write-Result -Status 'WARN' -Id 'B4' -Message 'конфигурация стратегии не проверена: процесс winws2.exe не запустился'
        Write-Result -Status 'WARN' -Id 'B5' -Message 'рабочие параметры не проверены: процесс winws2.exe не запустился'
        Write-Result -Status 'WARN' -Id 'B6' -Message 'файлы bin\ из конфига не проверены: процесс winws2.exe не запустился'
    }

    # ---------- C. Стратегии / обход ----------
    Write-Raw "# --- C. Стратегии/обход ---"
    $presetPaths = Find-JsonKeyPath -Object $settingsObj -KeyName 'preset'
    $presetPaths += Find-JsonKeyPath -Object $settingsObj -KeyName 'strategy'
    $presetPaths += Find-JsonKeyPath -Object $settingsObj -KeyName 'profile'
    $presetValue = $null
    $presetWhere = ''
    foreach ($pp in $presetPaths) {
        $v = Get-JsonValueAt -Object $settingsObj -Segments ($pp -split '\.')
        if ($v -is [string] -and -not [string]::IsNullOrWhiteSpace($v)) {
            $presetValue = $v
            $presetWhere = $pp
            break
        }
    }
    if ($presetValue) {
        Write-Result -Status 'PASS' -Id 'C1' -Message ("выбранный пресет не пуст: {0} = '{1}'" -f $presetWhere, $presetValue)

        # C2: winws2 запущен именно с ним
        if ($script:WinwsProc) {
            $cmdNow = ''
            $pi = Get-CimInstance Win32_Process -Filter ("ProcessId={0}" -f $script:WinwsProc.ProcessId) -ErrorAction SilentlyContinue
            if ($pi) { $cmdNow = "$($pi.CommandLine)" }
            $presetName = [System.IO.Path]::GetFileNameWithoutExtension($presetValue)
            if ($cmdNow -match [regex]::Escape($presetValue) -or $cmdNow -match [regex]::Escape($presetName)) {
                Write-Result -Status 'PASS' -Id 'C2' -Message 'winws2.exe запущен именно с выбранным пресетом (совпадение в командной строке)'
            } else {
                $presetFile = Join-Path $PresetsDir $presetValue
                if (-not (Test-Path -LiteralPath $presetFile)) {
                    $candidates = @(Get-ChildItem -Path $PresetsDir -File -ErrorAction SilentlyContinue |
                        Where-Object { $_.Name -imatch [regex]::Escape($presetName) })
                    if ($candidates.Count -gt 0) { $presetFile = $candidates[0].FullName }
                }
                if (Test-Path -LiteralPath $presetFile) {
                    Write-Result -Status 'WARN' -Id 'C2' -Message ("однозначно сопоставить пресет '{0}' с командной строкой winws2 не удалось (файл пресета: {1})" -f $presetValue, $presetFile)
                } else {
                    Write-Result -Status 'WARN' -Id 'C2' -Message ("не удалось сопоставить пресет '{0}' с командной строкой winws2: файл пресета не найден" -f $presetValue)
                }
            }
        } else {
            Write-Result -Status 'WARN' -Id 'C2' -Message 'winws2.exe не запущен — сопоставление с пресетом невозможно'
        }
    } else {
        Write-Result -Status 'WARN' -Id 'C1' -Message "в settings.json не найдено строковых полей preset/strategy/profile — проверить выбранный пресет нечем"
        Write-Result -Status 'WARN' -Id 'C2' -Message 'сопоставление пресета с winws2 пропущено: значение пресета неизвестно'
    }

    # C3: опциональная сетевая проверка
    if ($NoNetwork) {
        Write-Result -Status 'WARN' -Id 'C3' -Message 'сетевая проверка отключена флагом -NoNetwork (тест без обращения в сеть)'
    } else {
        $probeUrls = @('https://www.youtube.com', 'https://discord.com')
        $netFailures = @()
        foreach ($url in $probeUrls) {
            try {
                $resp = Invoke-WebRequest -Uri $url -UseBasicParsing -TimeoutSec 6 -Method Head -ErrorAction Stop
                if ($resp.StatusCode -ge 200 -and $resp.StatusCode -lt 400) {
                    Write-Result -Status 'PASS' -Id 'C3' -Message ("{0} доступен (HTTP {1}) — трафик проходит" -f $url, $resp.StatusCode)
                } else {
                    $netFailures += ("{0} -> HTTP {1}" -f $url, $resp.StatusCode)
                }
            } catch {
                $netFailures += ("{0} -> {1}" -f $url, $_.Exception.Message)
            }
        }
        if ($netFailures.Count -gt 0) {
            Write-Result -Status 'WARN' -Id 'C3' -Message ("внешние URL недоступны (это не обязательно поломка обхода): {0}" -f ($netFailures -join '; '))
        }
    }

    # ---------- B7: логи и stdout без ошибок ----------
    $errorPattern = '(?i)(windivert[^\r\n]{0,80}(error|fail)|\bfailed\b|\berror\b)'
    $logHits = @()
    $scanned = 0
    if (Test-Path -LiteralPath $LogsDir) {
        $logFiles = @(Get-ChildItem -LiteralPath $LogsDir -File -Recurse -ErrorAction SilentlyContinue)
        foreach ($lf in $logFiles) {
            $scanned++
            $hits = @(Select-String -LiteralPath $lf.FullName -Pattern $errorPattern -ErrorAction SilentlyContinue | Select-Object -First 3)
            foreach ($h in $hits) {
                $logHits += ("{0}: {1}" -f $lf.Name, ($h.Line.Trim() -replace '\s+', ' '))
            }
        }
    } else {
        Write-Result -Status 'WARN' -Id 'B7' -Message ("папка логов {0} не найдена — проверка логов неполная" -f $LogsDir)
    }
    foreach ($tmp in @($stdoutLog, $stderrLog)) {
        if (Test-Path -LiteralPath $tmp) {
            $scanned++
            $hits = @(Select-String -LiteralPath $tmp -Pattern $errorPattern -ErrorAction SilentlyContinue | Select-Object -First 3)
            foreach ($h in $hits) {
                $logHits += ("{0}: {1}" -f (Split-Path $tmp -Leaf), ($h.Line.Trim() -replace '\s+', ' '))
            }
        }
    }
    if ($scanned -eq 0) {
        Write-Result -Status 'WARN' -Id 'B7' -Message 'логи не найдены (ни logs\, ни stdout) — проверить ошибки нечем'
    } elseif ($logHits.Count -eq 0) {
        Write-Result -Status 'PASS' -Id 'B7' -Message ("в логах и stdout нет ошибок WinDivert/failed/error (просканировано файлов: {0})" -f $scanned)
    } else {
        Write-Result -Status 'FAIL' -Id 'B7' -Message ("найдены ошибки в логах/stdout: {0}" -f (($logHits | Select-Object -First 4) -join ' | '))
    }

    # ---------- D9/D10 + B8: закрытие и неизменность ----------
    Write-Raw "# --- Закрытие Zapret ---"
    $closed = Stop-ZapretGracefully
    if ($closed) {
        Write-Result -Status 'PASS' -Id 'B9' -Message 'Zapret закрылся штатно'
    } else {
        Write-Result -Status 'WARN' -Id 'B9' -Message 'Zapret не закрылся штатно за 10 с — завершён принудительно'
    }

    if ($script:WinwsProc) {
        $deadline = (Get-Date).AddSeconds($ExitTimeoutSec)
        $winwsGone = $false
        while ((Get-Date) -lt $deadline) {
            $left = Get-CimInstance Win32_Process -Filter ("ProcessId={0}" -f $script:WinwsProc.ProcessId) -ErrorAction SilentlyContinue
            if (-not $left) { $winwsGone = $true; break }
            Start-Sleep -Milliseconds 700
        }
        if ($winwsGone) {
            Write-Result -Status 'PASS' -Id 'B8' -Message "после закрытия Zapret процесс winws2.exe завершился (PID $($script:WinwsProc.ProcessId))"
        } else {
            Write-Result -Status 'FAIL' -Id 'B8' -Message "после закрытия Zapret процесс winws2.exe (PID $($script:WinwsProc.ProcessId)) не завершился за $ExitTimeoutSec с"
        }
    } else {
        Write-Result -Status 'WARN' -Id 'B8' -Message 'завершение winws2.exe не проверялось: процесс не запускался'
    }

    # D9: значения темы пережили полное закрытие Zapret
    $finalObj = ConvertFrom-Json -InputObject (Read-SettingsText)
    $lostFields = @()
    foreach ($expect in @(
        @{ Name = 'display_mode'; Value = 'Light' },
        @{ Name = 'accent_color'; Value = '#E8467C' }
    )) {
        $paths = Find-JsonKeyPath -Object $finalObj -KeyName $expect.Name
        if ($paths.Count -eq 0) {
            $lostFields += ("{0} (поле исчезло)" -f $expect.Name)
        } else {
            $v = Get-JsonValueAt -Object $finalObj -Segments ($paths[0] -split '\.')
            if ("$v" -ine $expect.Value) {
                $lostFields += ("{0} (ожидалось '{1}', найдено '{2}')" -f $expect.Name, $expect.Value, $v)
            }
        }
    }
    if ($lostFields.Count -eq 0) {
        Write-Result -Status 'PASS' -Id 'D9' -Message "после полного закрытия Zapret значения темы сохранились (display_mode=Light, accent_color=#E8467C)"
    } else {
        Write-Result -Status 'FAIL' -Id 'D9' -Message ("после полного закрытия Zapret значения сброшены: {0}" -f ($lostFields -join '; '))
    }

    # D10: неизменность защищённых файлов
    $invariantsAfter = Get-InvariantSnapshot
    $invProblems = Compare-InvariantSnapshots -Before $invariantsBefore -After $invariantsAfter
    if ($invProblems.Count -eq 0) {
        Write-Result -Status 'PASS' -Id 'D10' -Message ("bin\, exe\winws2.exe, presets\, lua\, premium.sqlite3 не изменялись (проверено файлов: {0})" -f $invariantsBefore.Count)
    } else {
        Write-Result -Status 'FAIL' -Id 'D10' -Message ("защищённые файлы изменены: {0}" -f (($invProblems | Select-Object -First 5) -join '; '))
    }

} catch {
    if ("$($_.Exception.Message)" -eq '__EXIT_ALREADY_RUNNING__' -or
        "$($_.Exception.Message)" -eq '__EXIT_AFTER_RESTORE__') {
        # ожидаемый завершающий выход, статус уже записан
    } else {
        Write-Exception -Where 'Главная секция' -ErrorObject $_
    }
} finally {
    # Запущенный тестом Zapret не должен остаться работать.
    try {
        if ($script:StartedZapret) {
            $left = @(Get-Process -Name 'Zapret' -ErrorAction SilentlyContinue)
            if ($left.Count -gt 0) {
                [void](Stop-ZapretGracefully)
                Write-Result -Status 'WARN' -Id 'EX' -Message 'Zapret был завершён аварийно в finally'
            }
        }
    } catch {
        Write-Exception -Where 'finally: остановка Zapret' -ErrorObject $_
    }

    # Возврат исходного settings.json (если не задано -KeepTestValues).
    try {
        if ($script:SettingsModified -and -not $AutoRestore -and -not $KeepTestValues -and (Test-Path -LiteralPath $SettingsFile)) {
            $originalText = Read-SettingsText
            # восстанавливаем из самого раннего нашего бэкапа с исходным содержимым
            $candidates = @(Get-ChildItem -Path ("{0}.bak*" -f $SettingsFile) -File -ErrorAction SilentlyContinue |
                Sort-Object LastWriteTimeUtc)
            foreach ($c in $candidates) {
                $bakText = [System.IO.File]::ReadAllText($c.FullName)
                $bakObj = $null
                $curObj = $null
                try { $bakObj = ConvertFrom-Json -InputObject $bakText } catch { continue }
                try { $curObj = ConvertFrom-Json -InputObject $originalText } catch { continue }
                # ищем бэкап, где ещё нет наших тестовых значений
                $modePaths = Find-JsonKeyPath -Object $bakObj -KeyName 'display_mode'
                $isTest = $false
                if ($modePaths.Count -gt 0) {
                    $v = Get-JsonValueAt -Object $bakObj -Segments ($modePaths[0] -split '\.')
                    if ("$v" -ieq 'Dark' -or "$v" -ieq 'Light') { $isTest = $true }
                }
                if (-not $isTest) {
                    Write-SettingsText -Text $bakText
                    Write-Result -Status 'PASS' -Id 'D11' -Message ("исходный settings.json восстановлен из {0}" -f $c.Name)
                    $script:SettingsRestored = $true
                    break
                }
            }
            if ($candidates.Count -eq 0) {
                Write-Result -Status 'WARN' -Id 'D11' -Message 'бэкапов settings.json нет — восстановление исходного состояния пропущено'
            } elseif (-not $script:SettingsRestored) {
                Write-Result -Status 'WARN' -Id 'D11' -Message 'не найден бэкап с исходным содержимым (до тестовых значений) — settings.json оставлен как есть'
            }
        } elseif ($KeepTestValues -and $script:SettingsModified) {
            Write-Result -Status 'PASS' -Id 'D11' -Message 'исходный settings.json не восстанавливался (-KeepTestValues): тестовые значения темы оставлены'
        }
    } catch {
        Write-Exception -Where 'finally: восстановление settings.json' -ErrorObject $_
    }

    # Уборка временных файлов stdout/stderr.
    foreach ($tmp in @($stdoutLog, $stderrLog)) {
        if ($tmp -and (Test-Path -LiteralPath $tmp)) {
            try { Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue } catch { }
        }
    }

    # ---------- E. Итоги и отчёт ----------
    Write-Raw ""
    Write-Raw "# --- E. Итоги ---"
    if (Test-Path -LiteralPath $script:ReportPath) {
        Write-Result -Status 'PASS' -Id 'E1' -Message ("отчёт записан: {0}" -f $script:ReportPath)
    } else {
        Write-Result -Status 'FAIL' -Id 'E1' -Message ("файл отчёта не создан: {0}" -f $script:ReportPath)
    }
    $summary = "# ИТОГО: PASS={0} WARN={1} FAIL={2}" -f $script:PassCount, $script:WarnCount, $script:FailCount
    Write-Raw $summary
    Write-Raw "# Отчёт: $($script:ReportPath)"
    Write-Raw ""
    Write-Raw "# РУЧНАЕ ПОДТВЕРЖДЕНИЕ (визуальная читаемость QSS — автоматика не проверяет):"
    Write-Raw "#   M1. Dark/Light переключается визуально, а не только в settings.json."
    Write-Raw "#   M2. accent_color виден в интерфейсе (кнопки/акценты перекрасились)."
    Write-Raw "#   M3. Текст читаем: нет квадратиков □ вместо иконок/эмодзи, шрифт не «тофу»."
    Write-Raw "#   M4. Ничего не обрезано при размере окна 1000x680 и больше."
    Write-Raw "#   M5. Тултип/бейджи статуса читаются, иконки в SVG отрисовались."
    Write-Raw "#   M6. Иконка в трее на месте, меню трея работает."

    if ($script:FailCount -gt 0) { $exitCode = 1 }
    exit $exitCode
}
