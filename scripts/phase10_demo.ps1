# Local operator entry point. All host provisioning and account material stays outside Git.
[CmdletBinding()]
param(
    [Parameter(Mandatory, Position=0)]
    [ValidateSet('Start','Health','Stop','Reset','Exercise','Connect','Install','OpenCustomer','OpenCourier','Accounts')]
    [string]$Action
)
$ErrorActionPreference = 'Stop'
$root = Join-Path $env:LOCALAPPDATA 'DarmaltonPhase10'
$qa = Join-Path $env:LOCALAPPDATA 'DarmaltonCampaignQA'
$python = Join-Path $qa 'runtime\Scripts\python.exe'
$ctl = Join-Path $HOME 'Futsal-V16-Work\.tools\pgsql\bin\pg_ctl.exe'
$env:PYTHONUTF8 = '1'
if (!(Test-Path -LiteralPath "$root\known.sha256") -or !(Test-Path -LiteralPath $python)) {
    throw 'The private workstation environment is missing. Do not substitute a live configuration.'
}
function Invoke-DemoTool([string]$Tool, [string[]]$Options = @()) {
    & $python -X utf8 "$root\$Tool.py" @Options
    if ($LASTEXITCODE -ne 0) { throw "The local $Tool check failed." }
}
function Start-DemoListener([string]$Tool, [string]$Marker) {
    if (!(Test-Path -LiteralPath "$root\$Marker-running")) {
        $service = Start-Process -FilePath $python -WindowStyle Hidden -WorkingDirectory $root -PassThru -ArgumentList @('-X','utf8',"$Tool.py") -RedirectStandardError "$root\$Tool.err" -RedirectStandardOutput "$root\$Tool.out"
        for ($i=0; $i -lt 90; $i++) {
            if ($service.HasExited) { throw "$Tool stopped. Review its private diagnostic on this workstation." }
            if (Test-Path -LiteralPath "$root\$Marker-running") { return }
            Start-Sleep -Milliseconds 500
        }
        throw "Timed out starting $Tool"
    }
}
function Test-DemoHealth {
    foreach ($tag in @('demo','web')) {
        if (!(Test-Path -LiteralPath "$root\$tag-running")) { throw "Start the $tag listener first." }
    }
    Invoke-DemoTool health
    foreach ($target in @('http://127.0.0.1:19655/api/v1/health/','http://127.0.0.1:19656/staff/login')) {
        & curl.exe --noproxy '*' --fail --silent --max-time 15 --retry 5 --retry-connrefused --output NUL $target
        if ($LASTEXITCODE -ne 0) { throw "Cannot reach $target" }
    }
    Write-Output 'Local staff sign-in ready at http://127.0.0.1:19656/staff/login'
}
function Connect-DemoPhone {
    Invoke-DemoTool phone @('mobile','focus')
    $existing = @(adb -d reverse --list | Where-Object { $_ -match ' tcp:19453 ' })
    if ($existing.Count -eq 0) {
        & adb -d reverse --no-rebind tcp:19453 tcp:19453
        if ($LASTEXITCODE -ne 0) { throw 'USB tunnel unavailable.' }
        Set-Content -LiteralPath "$root\owned-usb" -Value (adb -d get-serialno)
    } elseif ($existing[0] -notmatch ' tcp:19453 tcp:19453$') { throw 'USB port in use.' }
}
switch ($Action) {
    Start {
        & $ctl status -D "$qa\data" | Out-Null
        if ($LASTEXITCODE -eq 3) {
            & $ctl start -D "$qa\data" -o '-p 19454 -h 127.0.0.1' -l "$root\source-pg.log" -w
        }
        if ($LASTEXITCODE -ne 0) { throw 'Check local PostgreSQL status first.' }
        Start-DemoListener runtime demo
        Start-DemoListener webhost web
        Test-DemoHealth
    }
    Health { Test-DemoHealth }
    Stop {
        foreach ($tag in @('web','demo')) {
            if (Test-Path -LiteralPath "$root\$tag-running") {
                New-Item -Path "$root\finish-$tag" -ItemType File -Force | Out-Null
                for ($i=0; $i -lt 90 -and (Test-Path -LiteralPath "$root\finish-$tag"); $i++) {
                    Start-Sleep -Milliseconds 500
                }
                if (Test-Path -LiteralPath "$root\finish-$tag") { throw "Check the $tag process before proceeding." }
            }
        }
        if ((Test-Path -LiteralPath "$root\owned-usb") -and (Get-Command adb -ErrorAction SilentlyContinue)) {
            $attached = @(& adb devices | Where-Object { $_ -match '\sdevice$' } | ForEach-Object { ($_ -split '\s')[0] })
            $serial = Get-Content -LiteralPath "$root\owned-usb"
            if ($serial -in $attached -and (adb -s $serial reverse --list | Select-String ' tcp:19453 tcp:19453$')) {
                & adb -s $serial reverse --remove tcp:19453
                if ($LASTEXITCODE -eq 0) { Remove-Item -LiteralPath "$root\owned-usb" }
            }
        }
        Write-Output 'Demo stopped. Shared local PostgreSQL remains available.'
    }
    Reset {
        if (Test-Path -LiteralPath "$root\web-running") { throw 'Use Stop before Reset.' }
        Invoke-DemoTool scenario @('reset')
    }
    Exercise { Test-DemoHealth; Invoke-DemoTool exercise }
    Accounts { Invoke-DemoTool access }
    Connect { Test-DemoHealth; Connect-DemoPhone }
    Install {
        Test-DemoHealth
        Connect-DemoPhone
        $env:JAVA_HOME = 'C:\Program Files\Microsoft\jdk-21.0.11.10-hotspot'
        foreach ($kind in @('mobile','courier')) {
            Invoke-DemoTool phone @($kind,'install')
        }
    }
    OpenCustomer { Connect-DemoPhone; Invoke-DemoTool phone @('mobile','open') }
    OpenCourier { Connect-DemoPhone; Invoke-DemoTool phone @('courier','open') }
}
