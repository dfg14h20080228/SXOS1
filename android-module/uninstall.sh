#!/system/bin/sh
# 卸载时把动画缩放恢复成系统默认，避免用户以为手机"变快了但不对劲"
settings put global window_animation_scale 1.0
settings put global transition_animation_scale 1.0
settings put global animator_duration_scale 1.0
rm -f /data/local/tmp/sxos1_tuning.log /data/local/tmp/.sxos1_first_boot_done
