param([switch]$Offline,[switch]$ProductionBundle,[string]$ApiUrl,[string]$InitScript,[string]$GoogleClientId=$env:GOOGLE_CLIENT_ID)
$ErrorActionPreference='Stop'
$root=Split-Path -Parent $PSScriptRoot
if($ProductionBundle -and $ApiUrl -notmatch '^https://[^/]+/api/v1/?$'){throw 'Specify the intended HTTPS API endpoint for a production bundle.'}
$defines=if($ProductionBundle){@("API_BASE_URL=$ApiUrl")}else{@('DARMALTON_EMULATOR_REVIEW=true','API_BASE_URL=http://127.0.0.1:8000/api/v1')}
if($GoogleClientId){
 $GoogleClientId=$GoogleClientId.Trim()
 if($GoogleClientId -notmatch '^[0-9]+-[A-Za-z0-9_-]+\.apps\.googleusercontent\.com$'){throw 'Supply a Google OAuth Web client ID.'}
 $defines+=@("GOOGLE_CLIENT_ID=$GoogleClientId")
}
$out=Join-Path $root 'tmp/stitch-delivery'
New-Item -ItemType Directory -Force $out |Out-Null
Push-Location (Join-Path $root 'mobile')
try{
 if($Offline){
    $encoded=($defines|ForEach-Object{[Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($_))}) -join ','
    $opt=@('--offline','--no-daemon','--max-workers=2','--console','plain','-Dorg.gradle.jvmargs=-Xmx3g -XX:MaxMetaspaceSize=1g -XX:ReservedCodeCacheSize=256m -Dfile.encoding=UTF-8','-Ptarget-platform=android-arm,android-arm64,android-x64','-Ptarget=lib/main.dart',"-Pdart-defines=$encoded",'-Ptree-shake-icons=true')
    if($InitScript){$opt+=@('-I',(Resolve-Path -LiteralPath $InitScript).Path)}
    $opt+=if($ProductionBundle){':app:bundleRelease'}else{':app:assembleRelease'}
    Push-Location android
    try{ & .\gradlew.bat @opt; if($LASTEXITCODE){throw "Gradle build failed ($LASTEXITCODE)"}}finally{Pop-Location}
 }else{
    $target=if($ProductionBundle){'appbundle'}else{'apk'}
    $opt=@('build',$target,'--release')+@($defines|ForEach-Object{"--dart-define=$_"}); & flutter @opt
    if($LASTEXITCODE){throw "Flutter build failed ($LASTEXITCODE)"}
 }
 if($ProductionBundle){Copy-Item -LiteralPath 'build/app/outputs/bundle/release/app-release.aab' -Destination (Join-Path $out 'Darmalton-release.aab') -Force}
 else {Copy-Item -LiteralPath 'build/app/outputs/apk/release/app-release.apk' -Destination (Join-Path $out 'Darmalton-emulator.apk') -Force}
}finally{Pop-Location}
