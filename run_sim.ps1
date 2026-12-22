param([string]$ToolDir = 'D:/FPGA/questa_fse/win64')
$ErrorActionPreference='Stop'
Push-Location $PSScriptRoot
try {
    New-Item -ItemType Directory -Force -Path results | Out-Null
    if (!(Test-Path results/work)) {
        & "$ToolDir/vlib.exe" results/work
        if ($LASTEXITCODE -ne 0) { throw "vlib failed" }
    }
    $files=(Get-ChildItem rtl,sim -Recurse -Filter *.v).FullName
    & "$ToolDir/vlog.exe" -work results/work $files > results/vlog.log
    if ($LASTEXITCODE -ne 0) { throw "See results/vlog.log" }
    foreach ($name in @('tb_trials','tb_hud','tb_sandbox','tb_rope','tb_datapaths','tb_extra','tb_maze','tb_phone','tb_ui','tb_inputs','tb_accel','tb_b','tb_c','tb_board')) {
        & "$ToolDir/vsim.exe" -c -L lpm_ver -lib results/work $name -wlf "results/$name.wlf" -l "results/$name.log" -do 'run -all; quit -f'
        $log = Get-Content -Raw "results/$name.log"
        if ($LASTEXITCODE -ne 0 -or $log -notmatch 'PASS ' -or $log -match 'FAIL') {
            throw "See results/$name.log"
        }
    }
} finally { Pop-Location }

