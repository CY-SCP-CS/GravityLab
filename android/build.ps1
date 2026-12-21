# PowerShell 7。仅依赖本机 JDK 17 与 SDK 35，不下载依赖。
param(
    [string]$Sdk=$env:ANDROID_HOME,
    [string]$Jdk=$env:JAVA_HOME,
    [string]$Frame='',
    [string]$Build="$PSScriptRoot/build",
    [switch]$TestOnly
)
$ErrorActionPreference='Stop'
if (!$Jdk) { throw 'Set JAVA_HOME or pass -Jdk.' }
if (!$Sdk -and !$TestOnly) { throw 'Set ANDROID_HOME or pass -Sdk.' }
if (!$Frame) {
    $Frame="$PSScriptRoot/../results/telemetry.hex"
    if (!(Test-Path -LiteralPath $Frame)) { $Frame="$PSScriptRoot/../sim/fixtures/telemetry.hex" }
}
$bt="$Sdk/build-tools/35.0.0"
$api="$Sdk/platforms/android-35/android.jar"
$java="$Jdk/bin/java.exe"
function Confirm-LabResult {
    if ($LASTEXITCODE -ne 0) {throw "Android build failed ($LASTEXITCODE)"}
}
$Build=[IO.Path]::GetFullPath($Build)
$Frame=[IO.Path]::GetFullPath($Frame)
$run=Join-Path $Build ([guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Force "$run/tests","$run/classes","$run/dex" | Out-Null
Push-Location $PSScriptRoot
try {
    & "$Jdk/bin/javac.exe" -encoding UTF-8 -d "$run/tests" src/Board.java src/Tilt.java src/MazeMaps.java test/SelfTest.java
    Confirm-LabResult
    & $java -cp "$run/tests" cn.gravitylab.step.SelfTest $Frame
    Confirm-LabResult
    if ($TestOnly) {return}
    $files=(Get-ChildItem src -Filter '*.java').FullName
    & "$Jdk/bin/javac.exe" -encoding UTF-8 -source 8 -target 8 -bootclasspath $api -d "$run/classes" $files
    Confirm-LabResult
    & "$Jdk/bin/jar.exe" cf "$run/lab.jar" -C "$run/classes" .
    Confirm-LabResult
    & $java -cp "$bt/lib/d8.jar" com.android.tools.r8.D8 --lib $api --min-api 26 --output "$run/dex" "$run/lab.jar"
    Confirm-LabResult
    # aapt 在 Windows 上读取含中文的 SDK 路径会失败。
    Copy-Item -LiteralPath $api -Destination "$run/platform.jar"
    & "$bt/aapt.exe" package -f -M AndroidManifest.xml -S res -I "$run/platform.jar" -F "$run/base.apk"
    Confirm-LabResult
    & "$Jdk/bin/jar.exe" uf "$run/base.apk" -C "$run/dex" classes.dex
    Confirm-LabResult
    & "$bt/zipalign.exe" -f -p 4 "$run/base.apk" "$run/aligned.apk"
    Confirm-LabResult
    $key="$Build/gravitylab-debug.jks"
    if (!(Test-Path -LiteralPath $key)) {
        & "$Jdk/bin/keytool.exe" -genkeypair -storetype JKS -keystore $key -storepass android -keypass android -alias androiddebugkey -dname CN=GravityLabDebug -keyalg RSA -keysize 2048 -validity 10000
        Confirm-LabResult
    }
    $apk="$Build/GravityLab.apk"
    & $java -jar "$bt/lib/apksigner.jar" sign --ks $key --ks-pass pass:android --key-pass pass:android --out $apk "$run/aligned.apk"
    Confirm-LabResult
    & $java -jar "$bt/lib/apksigner.jar" verify --verbose $apk
    Confirm-LabResult
    & "$bt/aapt.exe" dump badging $apk | Select-String 'package:|SdkVersion|sdkVersion|launchable-activity'
    Confirm-LabResult
    Write-Output $apk
} finally { Pop-Location }
