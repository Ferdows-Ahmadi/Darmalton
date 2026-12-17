param([string]$Device="emulator-5582",[int]$Port=8147,[switch]$PrepareJourney)
$ErrorActionPreference="Stop"
$root=Split-Path -Parent $PSScriptRoot
if($Device -notmatch '^emulator-\d+$' -or ((& adb -s $Device shell getprop ro.kernel.qemu) -join '').Trim() -ne "1"){throw "Choose a running Android emulator. Physical devices are excluded."}
$python=Join-Path $root '.venv/Scripts/python.exe'
& $python (Join-Path $root 'scripts/prepare_emulator_review.py')
if($LASTEXITCODE){throw "Review database setup failed"}
if($PrepareJourney){
    & $python (Join-Path $root 'scripts/prepare_emulator_journey.py')
    if($LASTEXITCODE){throw "Synthetic review journey setup failed"}
}
$env:DJANGO_SETTINGS_MODULE="pharmacy.emulator_settings"
$env:DJANGO_USE_SQLITE="true"
$env:DARMALTON_ACCOUNT_LINK_URL="http://localhost:$Port/account/action"
$env:DJANGO_EMAIL_BACKEND="django.core.mail.backends.filebased.EmailBackend"
$env:DJANGO_EMAIL_FILE_PATH=Join-Path $root 'tmp/stitch-review/mail'
& adb -s $Device reverse tcp:8000 "tcp:$Port"
if($LASTEXITCODE){throw "Emulator API forwarding failed"}
& adb -s $Device reverse "tcp:$Port" "tcp:$Port"
if($LASTEXITCODE){throw "Emulator email-link forwarding failed"}
Write-Host "Emulator $Device uses the review API at 127.0.0.1:$Port. Ctrl+C stops the server."
& $python (Join-Path $root 'backend/manage.py') runserver "127.0.0.1:$Port" --noreload
