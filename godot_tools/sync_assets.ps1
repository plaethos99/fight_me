# Copies the rigged fighters into the Godot project, re-exports the move data and re-imports assets.
# Run from anywhere:  powershell -File godot_tools\sync_assets.ps1
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$godot = 'C:\Users\Admin\Downloads\godot\Godot_v4.7.2-stable_win64_console.exe'
New-Item -ItemType Directory -Force "$root\godot\models" | Out-Null
Copy-Item "$root\models\godot\*.glb" "$root\godot\models\" -Force
node "$root\godot_tools\export_data.mjs" "$root\index.html" "$root\godot\data\fightme_data.json"
& $godot --headless --path "$root\godot" --import
