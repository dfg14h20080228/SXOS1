package com.sxos1.check;

import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;
import android.os.Environment;

import java.io.File;
import java.io.FileOutputStream;

/**
 * SXOS1 开机兜底：不依赖 init.rc，App 自己把投放目录建出来。
 *
 * 为什么要有这个：
 *   刷进系统镜像后，sxos1.rc + firstboot.sh 会以 root 建目录、给权限。
 *   但 SELinux 策略在个别机型上可能拦住 init 写 /data/media，那一步就白做了。
 *   App 这边是用户态、走 MediaProvider，能独立做成同一件事 ——
 *   两条路互为备份，任意一条成功就够。
 */
public class BootSetup extends BroadcastReceiver {

    @Override
    public void onReceive(Context ctx, Intent intent) {
        String a = intent == null ? "" : intent.getAction();
        if (!Intent.ACTION_BOOT_COMPLETED.equals(a)
                && !"android.intent.action.QUICKBOOT_POWERON".equals(a)
                && !"android.intent.action.MY_PACKAGE_REPLACED".equals(a)) {
            return;
        }
        setup(ctx);
    }

    /** 返回 true 表示目录已就绪 */
    public static boolean setup(Context ctx) {
        File base = new File(Environment.getExternalStorageDirectory(), "SXOS1");
        File pc = new File(base, "PCSoftware");
        boolean ok = pc.isDirectory() || pc.mkdirs();
        if (!ok) return false;
        File tip = new File(pc, "放这里.txt");
        if (!tip.exists()) {
            try {
                FileOutputStream fo = new FileOutputStream(tip);
                fo.write(("把要装的 Windows 程序放这个文件夹：\n"
                        + "  · 绿色版：整个文件夹拷进来，Winlator 里双击 exe\n"
                        + "  · 安装版：.exe / .msi 拷进来，Winlator 里点开装\n"
                        + "Winlator 里路径是：/storage/emulated/0/SXOS1/PCSoftware\n"
                        + "注意：Winlator 要开「全盘访问」才看得到这个目录。\n").getBytes("UTF-8"));
                fo.close();
            } catch (Exception ignore) {
            }
        }
        return true;
    }
}
