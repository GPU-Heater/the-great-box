@echo off
setlocal EnableDelayedExpansion
chcp 65001 >nul

:: ==============================================================================
:: CONFIGURATION: Set the directory path where each JSON file is located.
:: Downloads will be saved inside that same JSON file's directory
:: (.\translate for translation models, .\zim_files for ZIM/StackExchange files).
:: ==============================================================================
set "TRANSLATE_JSON_DIR=."
set "TRANSLATE_JSON_NAME=download.json"

set "ZIM_JSON_DIR=."
set "ZIM_JSON_NAME=download.json"

set "STACK_JSON_DIR=."
set "STACK_JSON_NAME=stack-exchange.json"

powershell -NoProfile -ExecutionPolicy Bypass -Command ^
"$ErrorActionPreference = 'Stop'; ^
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12; ^
$trJsonDir = $env:TRANSLATE_JSON_DIR; ^
$trJsonName = $env:TRANSLATE_JSON_NAME; ^
$zimJsonDir = $env:ZIM_JSON_DIR; ^
$zimJsonName = $env:ZIM_JSON_NAME; ^
$seJsonDir = $env:STACK_JSON_DIR; ^
$seJsonName = $env:STACK_JSON_NAME; ^
^
function Download-And-Rename($Url, $DestDir, $RenameTo) { ^
    if (-not (Test-Path $DestDir)) { New-Item -ItemType Directory -Path $DestDir | Out-Null }; ^
    $origName = [System.IO.Path]::GetFileName($Url); ^
    $targetName = if ([string]::IsNullOrWhiteSpace($RenameTo)) { $origName } else { $RenameTo }; ^
    $tempPath = Join-Path $DestDir ($origName + '.part'); ^
    $finalPath = Join-Path $DestDir $targetName; ^
    if (Test-Path $finalPath) { ^
        Write-Host \"[SKIPPED] Already exists: $finalPath\" -ForegroundColor Yellow; ^
        return ^
    }; ^
    Write-Host '------------------------------------------------------------'; ^
    Write-Host \"[DOWNLOADING] $Url\" -ForegroundColor Cyan; ^
    Write-Host \"[TARGET]      $finalPath\"; ^
    if (Get-Command curl.exe -ErrorAction SilentlyContinue) { ^
        & curl.exe -fL --retry 3 --retry-delay 5 -C - -o \"$tempPath\" \"$Url\"; ^
        if ($LASTEXITCODE -ne 0) { throw \"Download failed: $Url\" } ^
    } else { ^
        Invoke-WebRequest -Uri $Url -OutFile $tempPath -UseBasicParsing ^
    }; ^
    Move-Item -Path $tempPath -Destination $finalPath -Force; ^
    Write-Host \"[COMPLETED]   $finalPath\" -ForegroundColor Green ^
}; ^
^
function Parse-Selection($InputStr, $MaxCount) { ^
    $indices = @(); ^
    if ($InputStr -match '^[Aa]$') { return 0..($MaxCount - 1) }; ^
    $tokens = $InputStr -split '[,\\s]+' | Where-Object { $_ -ne '' }; ^
    foreach ($t in $tokens) { ^
        if ($t -match '^(\\d+)-(\\d+)$') { ^
            $s = [int]$matches[1]; $e = [int]$matches[2]; ^
            for ($n = $s; $n -le $e; $n++) { ^
                if ($n -ge 1 -and $n -le $MaxCount) { $indices += ($n - 1) } ^
            } ^
        } elseif ($t -match '^\\d+$') { ^
            $n = [int]$t; ^
            if ($n -ge 1 -and $n -le $MaxCount) { $indices += ($n - 1) } ^
        } ^
    }; ^
    return $indices ^
}; ^
^
function Invoke-StackExchange { ^
    $sePath = Join-Path $seJsonDir $seJsonName; ^
    $outDir = Join-Path $seJsonDir 'zim_files'; ^
    if (-not (Test-Path $sePath)) { Write-Host \"ERROR: Stack Exchange JSON not found at '$sePath'!\" -ForegroundColor Red; return }; ^
    $json = Get-Content $sePath -Raw -Encoding UTF8 | ConvertFrom-Json; ^
    $items = @(); ^
    foreach ($prop in $json.PSObject.Properties) { ^
        $ren = $prop.Value.rename; ^
        if ($ren -eq '.zim') { $ren = $prop.Name + '.zim' }; ^
        $items += [PSCustomObject]@{ Key=$prop.Name; Size=$prop.Value.size; Url=$prop.Value.url; Rename=$ren } ^
    }; ^
    Write-Host ''; ^
    Write-Host \"=== STACK EXCHANGE ARCHIVES (Dir: $outDir | Sequential + Rename) ===\" -ForegroundColor Magenta; ^
    Write-Host '1) Download all Stack Exchange archives sequentially (~46 GB)'; ^
    Write-Host '2) Select individual Stack Exchange archives'; ^
    Write-Host '0) Cancel'; ^
    $choice = Read-Host 'Choice'; ^
    $selIndices = @(); ^
    if ($choice -eq '1') { ^
        $selIndices = 0..($items.Count - 1) ^
    } elseif ($choice -eq '2') { ^
        for ($i = 0; $i -lt $items.Count; $i++) { ^
            $it = $items[$i]; ^
            Write-Host ('{0,3}) {1,-38} ({2,8}) -> {3}' -f ($i+1), $it.Key, $it.Size, $it.Rename) ^
        }; ^
        $sub = Read-Host 'Select items (e.g. 1 5 10-15)'; ^
        $selIndices = Parse-Selection $sub $items.Count ^
    } else { return }; ^
    foreach ($idx in $selIndices) { ^
        $it = $items[$idx]; ^
        Download-And-Rename $it.Url $outDir $it.Rename ^
    } ^
}; ^
^
function Invoke-TranslateMenu { ^
    $trPath = Join-Path $trJsonDir $trJsonName; ^
    $outDir = Join-Path $trJsonDir 'translate'; ^
    if (-not (Test-Path $trPath)) { Write-Host \"ERROR: Translate JSON not found at '$trPath'!\" -ForegroundColor Red; return }; ^
    $json = Get-Content $trPath -Raw -Encoding UTF8 | ConvertFrom-Json; ^
    $items = @(); ^
    foreach ($prop in $json.PSObject.Properties) { ^
        $items += [PSCustomObject]@{ Code=$prop.Name; Lang=$prop.Value.langname; ToUrl=$prop.Value.to_english_model; FromUrl=$prop.Value.from_english_model } ^
    }; ^
    Write-Host ''; ^
    Write-Host \"=== TRANSLATION MODELS (Dir: $outDir | No rename) ===\" -ForegroundColor Cyan; ^
    for ($i = 0; $i -lt $items.Count; $i++) { ^
        $it = $items[$i]; ^
        Write-Host ('{0,2}) {1,-4} - {2}' -f ($i+1), $it.Code, $it.Lang) ^
    }; ^
    Write-Host ' A) Download all'; ^
    Write-Host ' 0) Back'; ^
    $sel = Read-Host 'Select items (e.g. 1 3 5 or 1-4 or A)'; ^
    if ($sel -eq '0') { return }; ^
    $selIndices = Parse-Selection $sel $items.Count; ^
    foreach ($idx in $selIndices) { ^
        $it = $items[$idx]; ^
        Write-Host \"`n>>> Language pack: $($it.Lang) ($($it.Code))\" -ForegroundColor Yellow; ^
        Download-And-Rename $it.ToUrl $outDir ''; ^
        Download-And-Rename $it.FromUrl $outDir '' ^
    } ^
}; ^
^
function Invoke-ZimMenu { ^
    $zimPath = Join-Path $zimJsonDir $zimJsonName; ^
    $outDir = Join-Path $zimJsonDir 'zim_files'; ^
    if (-not (Test-Path $zimPath)) { Write-Host \"ERROR: ZIM JSON not found at '$zimPath'!\" -ForegroundColor Red; return }; ^
    $json = Get-Content $zimPath -Raw -Encoding UTF8 | ConvertFrom-Json; ^
    $items = @(); ^
    foreach ($prop in $json.PSObject.Properties) { ^
        $items += [PSCustomObject]@{ Key=$prop.Name; Size=$prop.Value.size; Url=$prop.Value.url; Rename=$prop.Value.rename } ^
    }; ^
    Write-Host ''; ^
    Write-Host \"=== ZIM ARCHIVES (Dir: $outDir | Sequential + Rename) ===\" -ForegroundColor Cyan; ^
    for ($i = 0; $i -lt $items.Count; $i++) { ^
        $it = $items[$i]; ^
        if ($it.Key -eq 'stack-exchange' -or $it.Url -like '*stack-exchange.json*') { ^
            Write-Host ('{0,2}) {1,-20} ({2,8}) -> [Single option: stack-exchange.json]' -f ($i+1), $it.Key, $it.Size) ^
        } else { ^
            Write-Host ('{0,2}) {1,-20} ({2,8}) -> {3}' -f ($i+1), $it.Key, $it.Size, $it.Rename) ^
        } ^
    }; ^
    Write-Host ' A) Download all'; ^
    Write-Host ' 0) Back'; ^
    $sel = Read-Host 'Select items (e.g. 2 3 9 or 1-5 or A)'; ^
    if ($sel -eq '0') { return }; ^
    $selIndices = Parse-Selection $sel $items.Count; ^
    foreach ($idx in $selIndices) { ^
        $it = $items[$idx]; ^
        if ($it.Key -eq 'stack-exchange' -or $it.Url -like '*stack-exchange.json*') { ^
            Invoke-StackExchange ^
        } else { ^
            Download-And-Rename $it.Url $outDir $it.Rename ^
        } ^
    } ^
}; ^
^
while ($true) { ^
    Write-Host ''; ^
    Write-Host '=========================================='; ^
    Write-Host '      SELECTIVE FILE DOWNLOADER TOOL      '; ^
    Write-Host '=========================================='; ^
    Write-Host \"1) Translation Models ($trJsonDir\$trJsonName -> $trJsonDir\translate)\"; ^
    Write-Host \"2) ZIM Archives ($zimJsonDir\$zimJsonName -> $zimJsonDir\zim_files)\"; ^
    Write-Host \"3) Stack Exchange Archives ($seJsonDir\$seJsonName -> $seJsonDir\zim_files)\"; ^
    Write-Host '0) Exit'; ^
    Write-Host '=========================================='; ^
    $main = Read-Host 'Select category'; ^
    switch ($main) { ^
        '1' { Invoke-TranslateMenu } ^
        '2' { Invoke-ZimMenu } ^
        '3' { Invoke-StackExchange } ^
        '0' { exit 0 } ^
        default { Write-Host 'Invalid choice!' -ForegroundColor Red } ^
    } ^
}"
pause