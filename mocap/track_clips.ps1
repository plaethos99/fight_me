# Tracks the boxing clips with the 3d project's MediaPipe tracker and cleaner.
# Output: mocap/<clip id>/source_pose.json and clean_pose.json
$root = "C:\Users\Admin\Downloads\3d"
$py = "$root\tools\pose-env\Scripts\python.exe"
$model = "$root\tools\pose-model\pose_landmarker_heavy.task"
$s = "$root\tests\joyce\scripts"
$clips = "$root\clips\pexels-rene-boxing"
foreach ($id in '5802387', '5596532', '5596568') {
    $out = "$PSScriptRoot\$id"
    New-Item -ItemType Directory -Force $out | Out-Null
    $sw = [Diagnostics.Stopwatch]::StartNew()
    & cmd /c "`"$py`" -I `"$s\track_video.py`" `"$model`" `"$clips\$id-hd_1920_1080_30fps.mp4`" `"$out\source_pose.json`" 60 2>nul" | Select-String 'TRACK_OK|Could not'
    & cmd /c "`"$py`" -I `"$s\clean_tracking.py`" `"$out\source_pose.json`" `"$out\clean_pose.json`" 2>nul" | Select-String 'CLEAN_REPORT|CLEAN_OK'
    "$id done in $([int]$sw.Elapsed.TotalSeconds) s"
}
