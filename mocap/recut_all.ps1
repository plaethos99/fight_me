# Re-cuts every captured move from its source tracking with the current converter, then rebuilds
# godot/data/mocap_moves.json. Run after any change to landmarks_to_game.py.
$py = "C:\Users\Admin\Downloads\3d\tools\pose-env\Scripts\python.exe"
$m = $PSScriptRoot
$L = "$m\landmarks_to_game.py"
function Run([string]$a) { & cmd /c "`"$py`" -I $a 2>&1" | Select-String 'CUT_OK|LOOP_OK|JUMP_OK|Error|Traceback' | ForEach-Object { ($_.Line -split ',')[0] } }
Run "`"$L`" loop `"$m\5596568\clean_nolabels.json`" `"$m\moves\mc_idle.json`" mc_idle 17.73 20.0 1 0"
Run "`"$L`" cut `"$m\5802387\clean_pose.json`" `"$m\moves\mc_round.json`" mc_round leg l 9.73 --pre 0.5 --post 0.6 --hold-guard 0.75 --guard-from `"$m\moves\mc_idle.json`""
Run "`"$L`" cut `"$m\5596532\clean_nolabels.json`" `"$m\moves\mc_jab.json`" mc_jab arm l 26.8 --pre 0.3 --post 0.4 --aim l --return-guard --guard-from `"$m\moves\mc_idle.json`""
Run "`"$L`" cut `"$m\5596532\clean_nolabels.json`" `"$m\moves\mc_cross.json`" mc_cross arm r 3.5 --pre 0.35 --post 0.45 --aim r --return-guard --guard-from `"$m\moves\mc_idle.json`""
Run "`"$L`" cut `"$m\14120332\clean_nolabels.json`" `"$m\moves\mc_hk_a.json`" mc_hk_a leg l 7.66 --pre 0.5 --post 0.6 --level"
Run "`"$L`" cut `"$m\14120332\clean_nolabels.json`" `"$m\moves\mc_hk_b.json`" mc_hk_b leg l 12.28 --pre 0.5 --post 0.6 --level"
python -I "$m\add_jump.py" "$m\moves\mc_hk_a.json" "$m\moves\mc_tornado.json" mc_tornado (7.43 - 7.174) (7.84 - 7.174)
python -I "$m\add_jump.py" "$m\moves\mc_hk_b.json" "$m\moves\mc_tornado_b.json" mc_tornado_b (12.02 - 11.845) (12.40 - 11.845)
python -I "$m\build_moves.py" "$m\moves.json" "$m\..\godot\data\fightme_data.json" "$m\..\godot\data\mocap_moves.json" | Select-String 'BUILD_OK'
