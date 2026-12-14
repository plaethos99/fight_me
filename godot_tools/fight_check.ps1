# Runs 40 s CPU-vs-CPU fights for several matchups, with foot locking on and off, and prints how far each
# fight got (round, wins, health) plus smoothness (spikes over 400 m/s^2, feet 99th percentile).
$g = 'C:\Users\Admin\Downloads\godot\Godot_v4.7.2-stable_win64_console.exe'
$proj = Split-Path $PSScriptRoot -Parent | Join-Path -ChildPath 'godot'
$pairs = @(@('mma','mma'), @('boxing','kungfu'), @('wrestling','tkd'), @('bjj','kalari'), @('karate','capoeira'))
foreach ($pair in $pairs) {
    foreach ($ik in @('', '--no-ik')) {
        $a = @('--headless', '--quit-after', '3000', '--path', $proj, '--', '--motion-test', '40', '--p1', $pair[0], '--p2', $pair[1])
        if ($ik) { $a += @($ik, '1') }
        $o = & $g @a 2>&1 | Out-String
        $err = $o -split "`n" | Select-String -Pattern 'SCRIPT ERROR' | Select-Object -First 1
        if ($err) { "ERROR $($pair -join ' vs '): $err"; continue }
        $line = $o -split "`n" | Where-Object { $_ -like 'MOTION_TEST*' }
        $j = ($line -replace '^MOTION_TEST ', '') | ConvertFrom-Json
        "{0,-20} ik={1,-3} round {2} wins {3} hp {4,-7} spikes {5,3}  feet p99 {6}/{7}" -f ($pair -join ' vs '), $(if ($ik) { 'off' } else { 'on' }), $j.round, ($j.wins -join '-'), ($j.hp -join '/'), $j.spikes_over_400, $j.parts.lf.p99, $j.parts.rf.p99
    }
}
