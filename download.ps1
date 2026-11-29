param(
    [string]$TranslateJsonDir  = ".",
    [string]$TranslateJsonName = "download.json",
    [string]$ZimJsonDir        = ".",
    [string]$ZimJsonName       = "download.json",
    [string]$StackJsonDir      = ".",
    [string]$StackJsonName     = "stack-exchange.json"
)

$ErrorActionPreference = 'Stop'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

function Resolve-ConfigPath {
    param([string]$Dir, [string]$FileName)
    $base = if ([string]::IsNullOrWhiteSpace($Dir) -or $Dir -eq '.') { $PSScriptRoot } else { $Dir }
    return (Join-Path $base $FileName)
}

function Resolve-OutputDir {
    param([string]$Dir, [string]$SubFolder)
    $base = if ([string]::IsNullOrWhiteSpace($Dir) -or $Dir -eq '.') { $PSScriptRoot } else { $Dir }
    return (Join-Path $base $SubFolder)
}

function Read-JsonUtf8 {
    param([string]$FilePath)
    $raw = [System.IO.File]::ReadAllText($FilePath, [System.Text.Encoding]::UTF8)
    return ($raw | ConvertFrom-Json)
}

function Download-And-Rename {
    param(
        [string]$Url,
        [string]$DestDir,
        [string]$RenameTo
    )

    if ([string]::IsNullOrWhiteSpace($Url)) { return }
    if (-not (Test-Path $DestDir)) {
        New-Item -ItemType Directory -Path $DestDir | Out-Null
    }

    $origName = [System.IO.Path]::GetFileName(([Uri]$Url).AbsolutePath)
    if ([string]::IsNullOrWhiteSpace($origName)) { $origName = 'download.bin' }

    $targetName = if ([string]::IsNullOrWhiteSpace($RenameTo)) { $origName } else { $RenameTo }
    $tempPath   = Join-Path $DestDir ($targetName + '.part')
    $finalPath  = Join-Path $DestDir $targetName

    if (Test-Path $finalPath) {
        Write-Host "[SKIPPED] Already exists: $finalPath" -ForegroundColor Yellow
        return
    }

    Write-Host '------------------------------------------------------------'
    Write-Host "[DOWNLOADING] $Url" -ForegroundColor Cyan
    Write-Host "[TARGET]      $finalPath"

    if (Get-Command curl.exe -ErrorAction SilentlyContinue) {
        & curl.exe -fL --retry 3 --retry-delay 5 -C - -o "$tempPath" "$Url"
        if ($LASTEXITCODE -ne 0) { throw "Download failed: $Url" }
    } else {
        Invoke-WebRequest -Uri $Url -OutFile $tempPath -UseBasicParsing
    }

    Move-Item -Path $tempPath -Destination $finalPath -Force
    Write-Host "[COMPLETED]   $finalPath" -ForegroundColor Green
}

function Parse-Selection {
    param(
        [string]$InputStr,
        [int]$MaxCount
    )

    $indices = @()
    if ($MaxCount -le 0 -or [string]::IsNullOrWhiteSpace($InputStr)) { return $indices }
    if ($InputStr.Trim() -match '^[Aa]$') { return 0..($MaxCount - 1) }

    $tokens = $InputStr -split '[,\s]+' | Where-Object { $_ -ne '' }
    foreach ($t in $tokens) {
        if ($t -match '^(\d+)-(\d+)$') {
            $s = [int]$matches[1]
            $e = [int]$matches[2]
            for ($n = $s; $n -le $e; $n++) {
                if ($n -ge 1 -and $n -le $MaxCount) { $indices += ($n - 1) }
            }
        } elseif ($t -match '^\d+$') {
            $n = [int]$t
            if ($n -ge 1 -and $n -le $MaxCount) { $indices += ($n - 1) }
        }
    }
    return ($indices | Select-Object -Unique)
}

function Invoke-StackExchange {
    $sePath = Resolve-ConfigPath $StackJsonDir $StackJsonName
    $outDir = Resolve-OutputDir  $StackJsonDir 'zim_files'

    if (-not (Test-Path $sePath)) {
        Write-Host "ERROR: Stack Exchange JSON not found at '$sePath'!" -ForegroundColor Red
        return
    }

    $json  = Read-JsonUtf8 $sePath
    $items = @()
    foreach ($prop in $json.PSObject.Properties) {
        $ren = $prop.Value.rename
        if ([string]::IsNullOrWhiteSpace($ren) -or $ren -eq '.zim') {
            $ren = $prop.Name + '.zim'
        }
        $items += [PSCustomObject]@{
            Key    = $prop.Name
            Size   = $prop.Value.size
            Url    = $prop.Value.url
            Rename = $ren
        }
    }

    if ($items.Count -eq 0) {
        Write-Host "No items found in '$sePath'." -ForegroundColor Yellow
        return
    }

    Write-Host ''
    Write-Host "=== STACK EXCHANGE ARCHIVES (Dir: $outDir | Sequential + Rename) ===" -ForegroundColor Magenta
    Write-Host '1) Download all Stack Exchange archives sequentially (~46 GB)'
    Write-Host '2) Select individual Stack Exchange archives'
    Write-Host '0) Cancel'

    $choice = Read-Host 'Choice'
    $selIndices = @()

    if ($choice -eq '1') {
        $selIndices = 0..($items.Count - 1)
    } elseif ($choice -eq '2') {
        for ($i = 0; $i -lt $items.Count; $i++) {
            $it = $items[$i]
            Write-Host ('{0,3}) {1,-38} ({2,8}) -> {3}' -f ($i + 1), $it.Key, $it.Size, $it.Rename)
        }
        $sub = Read-Host 'Select items (e.g. 1 5 10-15)'
        $selIndices = Parse-Selection $sub $items.Count
    } else {
        return
    }

    foreach ($idx in $selIndices) {
        $it = $items[$idx]
        Download-And-Rename -Url $it.Url -DestDir $outDir -RenameTo $it.Rename
    }
}

function Invoke-TranslateMenu {
    $trPath = Resolve-ConfigPath $TranslateJsonDir $TranslateJsonName
    $outDir = Resolve-OutputDir  $TranslateJsonDir 'translate'

    if (-not (Test-Path $trPath)) {
        Write-Host "ERROR: Translate JSON not found at '$trPath'!" -ForegroundColor Red
        return
    }

    $json  = Read-JsonUtf8 $trPath
    $items = @()
    foreach ($prop in $json.PSObject.Properties) {
        $items += [PSCustomObject]@{
            Code    = $prop.Name
            Lang    = $prop.Value.langname
            ToUrl   = $prop.Value.to_english_model
            FromUrl = $prop.Value.from_english_model
        }
    }

    if ($items.Count -eq 0) {
        Write-Host "No items found in '$trPath'." -ForegroundColor Yellow
        return
    }

    Write-Host ''
    Write-Host "=== TRANSLATION MODELS (Dir: $outDir | No rename) ===" -ForegroundColor Cyan
    for ($i = 0; $i -lt $items.Count; $i++) {
        $it = $items[$i]
        Write-Host ('{0,2}) {1,-4} - {2}' -f ($i + 1), $it.Code, $it.Lang)
    }
    Write-Host ' A) Download all'
    Write-Host ' 0) Back'

    $sel = Read-Host 'Select items (e.g. 1 3 5 or 1-4 or A)'
    if ($sel -eq '0') { return }

    $selIndices = Parse-Selection $sel $items.Count
    foreach ($idx in $selIndices) {
        $it = $items[$idx]
        Write-Host "`n>>> Language pack: $($it.Lang) ($($it.Code))" -ForegroundColor Yellow
        Download-And-Rename -Url $it.ToUrl   -DestDir $outDir -RenameTo ''
        Download-And-Rename -Url $it.FromUrl -DestDir $outDir -RenameTo ''
    }
}

function Invoke-ZimMenu {
    $zimPath = Resolve-ConfigPath $ZimJsonDir $ZimJsonName
    $outDir  = Resolve-OutputDir  $ZimJsonDir 'zim_files'

    if (-not (Test-Path $zimPath)) {
        Write-Host "ERROR: ZIM JSON not found at '$zimPath'!" -ForegroundColor Red
        return
    }

    $json  = Read-JsonUtf8 $zimPath
    $items = @()
    foreach ($prop in $json.PSObject.Properties) {
        $items += [PSCustomObject]@{
            Key    = $prop.Name
            Size   = $prop.Value.size
            Url    = $prop.Value.url
            Rename = $prop.Value.rename
        }
    }

    if ($items.Count -eq 0) {
        Write-Host "No items found in '$zimPath'." -ForegroundColor Yellow
        return
    }

    Write-Host ''
    Write-Host "=== ZIM ARCHIVES (Dir: $outDir | Sequential + Rename) ===" -ForegroundColor Cyan
    for ($i = 0; $i -lt $items.Count; $i++) {
        $it = $items[$i]
        if ($it.Key -eq 'stack-exchange' -or $it.Url -like '*stack-exchange.json*') {
            Write-Host ('{0,2}) {1,-20} ({2,8}) -> [Single option: stack-exchange.json]' -f ($i + 1), $it.Key, $it.Size)
        } else {
            Write-Host ('{0,2}) {1,-20} ({2,8}) -> {3}' -f ($i + 1), $it.Key, $it.Size, $it.Rename)
        }
    }
    Write-Host ' A) Download all'
    Write-Host ' 0) Back'

    $sel = Read-Host 'Select items (e.g. 2 3 9 or 1-5 or A)'
    if ($sel -eq '0') { return }

    $selIndices = Parse-Selection $sel $items.Count
    foreach ($idx in $selIndices) {
        $it = $items[$idx]
        if ($it.Key -eq 'stack-exchange' -or $it.Url -like '*stack-exchange.json*') {
            Invoke-StackExchange
        } else {
            Download-And-Rename -Url $it.Url -DestDir $outDir -RenameTo $it.Rename
        }
    }
}

while ($true) {
    $trShow  = Resolve-ConfigPath $TranslateJsonDir $TranslateJsonName
    $zimShow = Resolve-ConfigPath $ZimJsonDir       $ZimJsonName
    $seShow  = Resolve-ConfigPath $StackJsonDir     $StackJsonName

    Write-Host ''
    Write-Host '=========================================='
    Write-Host '      SELECTIVE FILE DOWNLOADER TOOL      '
    Write-Host '=========================================='
    Write-Host "1) Translation Models ($trShow -> $(Resolve-OutputDir $TranslateJsonDir 'translate'))"
    Write-Host "2) ZIM Archives ($zimShow -> $(Resolve-OutputDir $ZimJsonDir 'zim_files'))"
    Write-Host "3) Stack Exchange Archives ($seShow -> $(Resolve-OutputDir $StackJsonDir 'zim_files'))"
    Write-Host '0) Exit'
    Write-Host '=========================================='

    $main = Read-Host 'Select category'
    switch ($main) {
        '1' { Invoke-TranslateMenu }
        '2' { Invoke-ZimMenu }
        '3' { Invoke-StackExchange }
        '0' { exit 0 }
        default { Write-Host 'Invalid choice!' -ForegroundColor Red }
    }
}