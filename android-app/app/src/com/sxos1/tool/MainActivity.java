package com.sxos1.tool;

import android.app.Activity;
import android.app.AlertDialog;
import android.app.Notification;
import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.app.PendingIntent;
import android.content.BroadcastReceiver;
import android.content.ClipData;
import android.content.ClipboardManager;
import android.content.Context;
import android.content.DialogInterface;
import android.content.Intent;
import android.content.ContentValues;
import android.content.pm.PackageInstaller;
import android.provider.MediaStore;
import android.provider.Settings;
import android.content.pm.PackageManager;
import android.graphics.Typeface;
import android.graphics.drawable.GradientDrawable;
import android.net.Uri;
import android.os.Build;
import android.os.Bundle;
import android.os.Environment;
import android.os.Handler;
import android.os.Looper;
import android.view.Gravity;
import android.view.View;
import android.view.ViewGroup;
import android.view.animation.AlphaAnimation;
import android.view.animation.Animation;
import android.widget.Button;
import android.widget.FrameLayout;
import android.widget.ImageView;
import android.widget.LinearLayout;
import android.widget.ProgressBar;
import android.widget.ScrollView;
import android.widget.TextView;
import android.widget.Toast;

import java.io.File;
import java.io.FileInputStream;
import java.io.FileOutputStream;
import java.io.OutputStream;

public class MainActivity extends Activity {

    static final int BG = 0xFF0A0A0F, CARD = 0xFF15151C, LINE = 0xFF2A2A36;
    static final int GOLD = 0xFFE8B653, TXT = 0xFFEDEDF0, GRAY = 0xFF8A8A96;
    static final int GREEN = 0xFF32D74B, ORANGE = 0xFFFF9F0A, RED = 0xFFFF453A;

    final Handler ui = new Handler(Looper.getMainLooper());
    FrameLayout root;
    LinearLayout content;
    LinearLayout resultBox;
    TextView badge;
    boolean autoRan = false;
    String lastReport = "";
    TextView card2Out;
    ProgressBar card2Bar;
    Button card2Btn;
    String iUrl = Installer.MODULE_URL_LITE;
    /** 更新卡片上常驻的「立即更新」按钮（默认隐藏，检测到新版才显示） */
    Button updateBtn;
    /** 检测到的新版包地址 */
    String updateUrl = "";
    String iUrl2 = Installer.MODULE_URL_LITE_BACKUP;
    String iName = "SXOS1-精简版.zip";
    long iMin = 6L * 1024 * 1024;
    static final int REQ_SAVE = 1001;
    static final int MY_CODE = 15;
    static final String MY_NAME = "1.13.0";
    static final String CH_ID = "dl";

    @Override
    protected void onCreate(Bundle b) {
        super.onCreate(b);
        root = new FrameLayout(this);
        root.setBackgroundColor(BG);
        setContentView(root);
        try {
            getWindow().setStatusBarColor(BG);
            getWindow().setNavigationBarColor(BG);
        } catch (Throwable ignore) {}
        installCrashHandler();

        content = new LinearLayout(this);
        content.setOrientation(LinearLayout.VERTICAL);
        content.setPadding(dp(18), dp(26), dp(18), dp(36));

        ScrollView sv = new ScrollView(this);
        sv.setFillViewport(true);
        sv.addView(content, new ViewGroup.LayoutParams(-1, -1));
        root.addView(sv, new FrameLayout.LayoutParams(-1, -1));

        if (Build.VERSION.SDK_INT >= 33) {
            try { requestPermissions(new String[]{"android.permission.POST_NOTIFICATIONS"}, 22); } catch (Throwable ignore) {}
        }

        if (getSharedPreferences("sxos1", 0).getBoolean("seen", false)) {
            buildHome();
        } else {
            showSplash();
        }
    }

    // ---------------- 开机画面 ----------------
    void showSplash() {
        final FrameLayout splash = new FrameLayout(this);
        splash.setBackgroundColor(0xFF000000);

        LinearLayout box = new LinearLayout(this);
        box.setOrientation(LinearLayout.VERTICAL);
        box.setGravity(Gravity.CENTER);

        ImageView iv = new ImageView(this);
        iv.setImageResource(R.drawable.dragon);
        box.addView(iv, new LinearLayout.LayoutParams(dp(210), dp(210)));

        TextView name = new TextView(this);
        name.setText("SXOS1");
        name.setTextColor(GOLD);
        name.setTextSize(34);
        name.setTypeface(Typeface.DEFAULT_BOLD);
        name.setLetterSpacing(0.12f);
        name.setGravity(Gravity.CENTER);
        LinearLayout.LayoutParams np = new LinearLayout.LayoutParams(-2, -2);
        np.topMargin = dp(16);
        box.addView(name, np);

        TextView sub = new TextView(this);
        sub.setText("正在启动");
        sub.setTextColor(0xFF9A8A60);
        sub.setTextSize(13);
        sub.setGravity(Gravity.CENTER);
        LinearLayout.LayoutParams sp = new LinearLayout.LayoutParams(-2, -2);
        sp.topMargin = dp(6);
        box.addView(sub, sp);

        ProgressBar pb = new ProgressBar(this, null, android.R.attr.progressBarStyleHorizontal);
        pb.setMax(100);
        LinearLayout.LayoutParams pp = new LinearLayout.LayoutParams(dp(160), dp(3));
        pp.topMargin = dp(18);
        box.addView(pb, pp);

        FrameLayout.LayoutParams bp = new FrameLayout.LayoutParams(-2, -2);
        bp.gravity = Gravity.CENTER;
        splash.addView(box, bp);
        root.addView(splash, new FrameLayout.LayoutParams(-1, -1));

        AlphaAnimation a = new AlphaAnimation(0f, 1f);
        a.setDuration(900);
        box.startAnimation(a);

        final int[] steps = {18, 41, 63, 82, 100};
        for (int i = 0; i < steps.length; i++) {
            final int v = steps[i];
            ui.postDelayed(new Runnable() {
                public void run() { pb.setProgress(v); }
            }, 340 * (i + 1));
        }

        ui.postDelayed(new Runnable() {
            public void run() {
                getSharedPreferences("sxos1", 0).edit().putBoolean("seen", true).apply();
                buildHome();
                AlphaAnimation out = new AlphaAnimation(1f, 0f);
                out.setDuration(400);
                out.setAnimationListener(new Animation.AnimationListener() {
                    public void onAnimationStart(Animation an) {}
                    public void onAnimationRepeat(Animation an) {}
                    public void onAnimationEnd(Animation an) { root.removeView(splash); }
                });
                splash.startAnimation(out);
            }
        }, 2000);
    }

    // ---------------- 主页 ----------------
    void buildHome() {
        content.removeAllViews();

        LinearLayout head = new LinearLayout(this);
        head.setOrientation(LinearLayout.HORIZONTAL);
        head.setGravity(Gravity.CENTER_VERTICAL);
        ImageView logo = new ImageView(this);
        logo.setImageResource(R.drawable.dragon);
        LinearLayout.LayoutParams llp = new LinearLayout.LayoutParams(dp(40), dp(40));
        llp.rightMargin = dp(10);
        head.addView(logo, llp);
        content.addView(head);

        TextView title = new TextView(this);
        title.setText("SXOS1 安装助手");
        title.setTextColor(GOLD);
        title.setTextSize(26);
        title.setTypeface(Typeface.DEFAULT_BOLD);
        head.addView(title);

        TextView sub = new TextView(this);
        sub.setText("骁龙 / 天玑 · 安卓 + Win 双生态 · 全部在手机上完成");
        sub.setTextColor(GRAY);
        sub.setTextSize(12.5f);
        LinearLayout.LayoutParams sp = new LinearLayout.LayoutParams(-1, -2);
        sp.topMargin = dp(5);
        sp.bottomMargin = dp(10);
        content.addView(sub, sp);

        badge = new TextView(this);
        badge.setText("正在读取本机信息…");
        badge.setTextSize(12);
        badge.setTextColor(GRAY);
        badge.setPadding(dp(10), dp(6), dp(10), dp(6));
        badge.setBackground(pill(0xFF1B1B22, 0xFF3A3A48));
        LinearLayout.LayoutParams bl = new LinearLayout.LayoutParams(-2, -2);
        bl.bottomMargin = dp(16);
        content.addView(badge, bl);

        // 卡片一：检测
        LinearLayout c1 = card("① 检测本机能不能装", "查全部关键指标，全程只读，不会改动手机任何东西");
        resultBox = new LinearLayout(this);
        resultBox.setOrientation(LinearLayout.VERTICAL);
        final Button b1 = button("开始检测", GOLD, 0xFF231A00);
        b1.setOnClickListener(new View.OnClickListener() {
            public void onClick(View v) {
                b1.setEnabled(false);
                b1.setText("检测中…");
                new Thread(new Runnable() {
                    public void run() {
                        final Checker.Result r = Checker.check();
                        ui.post(new Runnable() {
                            public void run() {
                                b1.setEnabled(true);
                                b1.setText("重新检测");
                                renderResult(r);
                            }
                        });
                    }
                }).start();
            }
        });
        c1.addView(b1, btnLp());
        c1.addView(resultBox);
        content.addView(c1, cardLp());

        // 卡片二：安装
        LinearLayout c2 = card("② 一键安装 SXOS1 系统层", "两个版本可选：精简 8 MB（金龙 + 改名）/ 完整 158 MB（多一个 Winlator）。都需要已 root");
        final TextView c2out = bodyText("");
        card2Out = c2out;
        final ProgressBar bar = new ProgressBar(this, null, android.R.attr.progressBarStyleHorizontal);
        bar.setMax(100);
        bar.setVisibility(View.GONE);
        card2Bar = bar;
        LinearLayout.LayoutParams blp = new LinearLayout.LayoutParams(-1, dp(4));
        blp.topMargin = dp(10);
        c2.addView(bar, blp);

        final Button b2 = button("装精简版（8 MB，金龙 + 改名）", 0xFF2C6BFF, 0xFFFFFFFF);
        b2.setOnClickListener(new View.OnClickListener() {
            public void onClick(View v) {
                iUrl = Installer.MODULE_URL_LITE; iUrl2 = Installer.MODULE_URL_LITE_BACKUP; iName = "SXOS1-精简版.zip"; iMin = 6L * 1024 * 1024;
                startInstall(b2, c2out, bar);
            }
        });
        card2Btn = b2;
        c2.addView(b2, btnLp());

        final Button b2b = button("装完整版（158 MB，含 Winlator）", 0xFF1E2A44, 0xFF9EC1FF);
        b2b.setOnClickListener(new View.OnClickListener() {
            public void onClick(View v) {
                iUrl = Installer.MODULE_URL; iUrl2 = Installer.MODULE_URL_BACKUP; iName = "SXOS1-完整版.zip"; iMin = 100L * 1024 * 1024;
                startInstall(b2b, c2out, bar);
            }
        });
        c2.addView(b2b, btnLp());

        final Button b3 = button("装 / 打开 Winlator（跑 Windows 软件）", 0xFF1E2A44, 0xFF9EC1FF);
        b3.setOnClickListener(new View.OnClickListener() {
            public void onClick(View v) { openOrInstallWinlator(b3, c2out); }
        });
        c2.addView(b3, btnLp());
        c2.addView(c2out);
        content.addView(c2, cardLp());

        // 卡片三：还原
        LinearLayout c3 = card("③ 不想要了？一键还原", "卸载 SXOS1 系统层，Magisk 挂载的会全部撤销，系统回到原样");
        final TextView c3out = bodyText("");
        final Button b4 = button("卸载 SXOS1 系统层", 0xFF2A1A1C, 0xFFFF8A94);
        b4.setOnClickListener(new View.OnClickListener() {
            public void onClick(View v) { confirmRestore(b4, c3out); }
        });
        c3.addView(b4, btnLp());
        c3.addView(c3out);
        content.addView(c3, cardLp());

        // 卡片：检查更新
        LinearLayout cU = card("检查更新", "当前 v" + MY_NAME + " · 直接读线上最新版，发现新版可在这里下载安装");
        final TextView cUout = bodyText("");
        final Button bU = button("检查更新", 0xFF22222C, 0xFFCCCCD4);
        bU.setOnClickListener(new View.OnClickListener() {
            public void onClick(View v) { doCheckUpdate(bU, cUout); }
        });
        cU.addView(bU, btnLp());
        cU.addView(cUout);
        updateBtn = button("立即更新", 0xFF2C6BFF, 0xFFFFFFFF);
        updateBtn.setVisibility(View.GONE);
        updateBtn.setOnClickListener(new View.OnClickListener() {
            public void onClick(View v) {
                if (updateUrl.length() > 5) downloadAndInstall(updateUrl, cUout);
            }
        });
        cU.addView(updateBtn, btnLp());
        content.addView(cU, cardLp());

        // 卡片：离线一体包（APK 里自带安卓系统层 + 电脑系统，断网也能装）
        LinearLayout cAll = card("一体包：一个系统，安卓软件 + 电脑软件都能用",
                "完整系统层（158 MB，含 Windows 兼容层 Winlator）和电脑系统镜像 1.5 MB 都打进这个 APK 了，断网也能装。"
                        + "刷完重启：安卓软件照常装；Windows 的 exe/msi 打开 Winlator 装；电脑系统还能导出到 PC 原生跑。");
        final TextView cAllout = bodyText("内置清单：\n"
                + "· 完整系统层 v2.3（158 MB，含 Winlator，需 root / Magisk）\n"
                + "· 电脑系统 SXOS1.iso（1.5 MB，QEMU / VMware / U 盘都能引导）\n"
                + "· 手机跑电脑系统脚本 run-sxos1.sh（3 KB，Termux 里一条命令）");
        cAll.addView(cAllout);
        final ProgressBar barAll = new ProgressBar(this, null, android.R.attr.progressBarStyleHorizontal);
        barAll.setMax(100);
        barAll.setVisibility(View.GONE);
        LinearLayout.LayoutParams alp = new LinearLayout.LayoutParams(-1, dp(4));
        alp.topMargin = dp(10);
        cAll.addView(barAll, alp);

        final Button bAll = button("一键刷入完整系统（不联网，158 MB 已内置）", 0xFF2C6BFF, 0xFFFFFFFF);
        bAll.setOnClickListener(new View.OnClickListener() {
            public void onClick(View v) { startOfflineInstall(bAll, cAllout, barAll); }
        });
        cAll.addView(bAll, btnLp());

        final Button bIso = button("导出电脑系统 SXOS1.iso 到手机", 0xFF1E2A44, 0xFF9EC1FF);
        bIso.setOnClickListener(new View.OnClickListener() {
            public void onClick(View v) { exportAsset(Installer.ASSET_ISO, "SXOS1.iso", bIso, cAllout); }
        });
        cAll.addView(bIso, btnLp());

        final Button bSh = button("导出手机跑电脑系统脚本", 0xFF1E2A44, 0xFF9EC1FF);
        bSh.setOnClickListener(new View.OnClickListener() {
            public void onClick(View v) { exportAsset(Installer.ASSET_PHONE_PC, "run-sxos1.sh", bSh, cAllout); }
        });
        cAll.addView(bSh, btnLp());
        content.addView(cAll, cardLp());

        // 卡片：手机上跑电脑系统（Termux + QEMU，不用刷机、不用 root）
        LinearLayout cT = card("手机上跑电脑系统（不用刷机、不用 root）",
                "装 Termux → 跑一个脚本 → 手机里启动 SXOS1 电脑系统，锁屏、桌面、计算器、时钟、相册、设置全都能点。"
                        + "手机没有 KVM，靠纯软件模拟，能跑但不如电脑快；系统空闲会休眠，不烤手机。");
        final TextView cTout = bodyText("做法：\n"
                + "1. 装 Termux（要 GitHub 版，应用商店那个装不了 qemu）\n"
                + "2. 下载下面的脚本包，解压出 run-sxos1.sh 放到手机存储\n"
                + "3. Termux 里执行：cp /sdcard/SXOS1/run-sxos1.sh ~/ && bash ~/run-sxos1.sh\n"
                + "脚本会自动装 QEMU、下镜像、开机，第一次约 1~3 分钟。");
        cT.addView(cTout);
        Button bT1 = button("下载手机跑电脑版脚本（3 KB）", 0xFF2C6BFF, 0xFFFFFFFF);
        bT1.setOnClickListener(new View.OnClickListener() {
            public void onClick(View v) { open(Installer.PHONE_PC_URL); }
        });
        cT.addView(bT1, btnLp());
        Button bT2 = button("下载 Termux（GitHub 版）", 0xFF22222C, 0xFFCCCCD4);
        bT2.setOnClickListener(new View.OnClickListener() {
            public void onClick(View v) { open(Installer.TERMUX_URL); }
        });
        cT.addView(bT2, btnLp());
        content.addView(cT, cardLp());

        // 卡片：能装什么软件（把三条路说清楚，避免混在一起）
        LinearLayout cS = card("刷完之后能装什么、怎么装",
                "三条路分开走，别混：APK 归安卓，Windows 程序归 Winlator，电脑系统归 Termux+QEMU。");
        TextView tS = bodyText("· 安卓 APK：随便装。系统自带的「文件」点 APK 就能装；模块已经把安装在线校验关掉，装得更快。\n"
                + "· Windows 软件（exe/msi）：走 Winlator。系统层完整版已预装，点上面「装 / 打开 Winlator」。装 msi 用 wine msiexec /i，参数按 docs/Winlator性能设置.md 调。\n"
                + "· SXOS1 电脑系统：走 Termux+QEMU，点上面那张卡片。\n"
                + "· 电脑上本地跑：下 SXOS1.iso，QEMU/VMware 直接引导，或写 U 盘启动。");
        cS.addView(tS);
        content.addView(cS, cardLp());

        // 卡片：电脑版镜像（电脑上能真跑的那套）
        LinearLayout cP = card("电脑版 SXOS1（能装到 PC / 虚拟机）",
                "自己写的 x86 系统，不依赖安卓：QEMU/VMware 直接引导，也能写 U 盘在 x86 电脑上启动；手机上用上面那张卡片的 Termux 也能跑。"
                        + "注意：它跑不了 APK，也跑不了 Windows 程序——那两个分别走安卓本体和 Winlator。");
        Button bP = button("下载电脑版镜像 SXOS1.iso（1.5 MB）", 0xFF22222C, 0xFFCCCCD4);
        bP.setOnClickListener(new View.OnClickListener() {
            public void onClick(View v) { open(Installer.ISO_URL); }
        });
        cP.addView(bP, btnLp());
        content.addView(cP, cardLp());

        // 卡片：完整系统镜像（换掉安卓本体，真正「一套系统两套生态」）
        LinearLayout cFull = card("完整系统镜像（换掉安卓本体，刷完就是新系统）",
                "这是真正的「整套系统」：Android 12 arm64 系统镜像，已经把 SXOS1 品牌、金龙开机、v2.3 调优、"
                        + "Winlator（150 MB）和电脑系统 SXOS1.iso 全部做进去了。用电脑 fastboot 刷进手机，不是装在手机上的一层壳。");
        final TextView cFullout = bodyText("刷之前先对照（缺一条都别刷）：\n"
                + "· CPU 是 ARM64（骁龙/天玑/麒麟 64 位）\n"
                + "· 原厂 Android 9 以上且支持 Treble\n"
                + "· Bootloader 已解锁（小米要等 168 小时）\n"
                + "· 数据已备份 —— 刷机会清空 data\n\n"
                + "代价说清楚：没有 Google 服务；相机/指纹可能不全好用；想回原厂要重刷官方固件。");
        cFull.addView(cFullout);
        Button bFull = button("下载完整系统镜像（解压后 3 GB）", 0xFF2C6BFF, 0xFFFFFFFF);
        bFull.setOnClickListener(new View.OnClickListener() {
            public void onClick(View v) { open(Installer.SYSTEM_IMG_URL); }
        });
        cFull.addView(bFull, btnLp());
        Button bFullDoc = button("看刷机步骤（电脑 fastboot）", 0xFF22222C, 0xFFCCCCD4);
        bFullDoc.setOnClickListener(new View.OnClickListener() {
            public void onClick(View v) { open("https://github.com/dfg14h20080228/SXOS1/blob/main/sxos1-complete/刷机说明.md"); }
        });
        cFull.addView(bFullDoc, btnLp());
        content.addView(cFull, cardLp());

        // 卡片四：没 root
        LinearLayout c4 = card("手机没 root？两条路", "");
        TextView t4 = bodyText("· 想零风险：先装上面 158 MB 系统层，需要 Magisk root。\n"
                + "· 不想 root：用电脑的「完整一键刷机包」，一条命令刷完整底座，不用 root。\n"
                + "· 苹果手机做不了，iOS 不支持装第三方系统，这是苹果的硬限制。");
        c4.addView(t4);
        Button b5 = button("下载电脑完整刷机包（1.04 GB）", 0xFF22222C, 0xFFCCCCD4);
        b5.setOnClickListener(new View.OnClickListener() {
            public void onClick(View v) { open(Installer.PKG_URL); }
        });
        c4.addView(b5, btnLp());
        content.addView(c4, cardLp());

        TextView foot = new TextView(this);
        foot.setText("版本 " + MY_NAME + " · 杨凌同城水电维修 专用\n只读检测，不改系统分区；模块可随时卸载还原");
        foot.setTextColor(0xFF55555E);
        foot.setTextSize(11);
        foot.setLineSpacing(dp(3), 1f);
        LinearLayout.LayoutParams fp = new LinearLayout.LayoutParams(-1, -2);
        fp.topMargin = dp(12);
        content.addView(foot, fp);

        if (!autoRan) {
            autoRan = true;
            ui.postDelayed(new Runnable() {
                public void run() { autoDetect(); }
            }, 260);
        }
    }

    /** 打开 App 自动静默检测（不查 root，避免弹授权框） */
    void autoDetect() {
        new Thread(new Runnable() {
            public void run() {
                final Checker.Result r = Checker.check(false);
                ui.post(new Runnable() {
                    public void run() { renderResult(r); }
                });
            }
        }).start();
    }

    // ---------------- 检测结果 ----------------
    void renderResult(Checker.Result r) {
        resultBox.removeAllViews();

        StringBuilder sb = new StringBuilder();
        sb.append("【SXOS1 机型检测报告】\n");
        for (Checker.Row row : r.rows) sb.append(row.label).append("：").append(row.value).append("\n");
        sb.append("\n结论：").append(r.verdictTitle).append("\n").append(r.verdictBody);
        lastReport = sb.toString();

        if (badge != null) {
            String t = r.score == 2 ? "✓ 可刷完整系统" : (r.score == 1 ? "△ 建议只装 158MB 系统层" : "✗ 不适合本系统");
            int fg = r.score == 2 ? GREEN : (r.score == 1 ? ORANGE : RED);
            badge.setText(t);
            badge.setTextColor(fg);
        }

        StringBuilder only = new StringBuilder();
        for (Checker.Row row : r.rows) only.append(row.label).append("：").append(row.value).append("\n");

        TextView body = new TextView(this);
        body.setText(only.toString());
        body.setTextColor(TXT);
        body.setTextSize(13);
        body.setLineSpacing(dp(5), 1f);
        LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(-1, -2);
        lp.topMargin = dp(12);
        resultBox.addView(body, lp);

        TextView v = new TextView(this);
        v.setText(r.verdictTitle + "\n\n" + r.verdictBody);
        v.setTextSize(13.5f);
        v.setLineSpacing(dp(4), 1f);
        v.setPadding(dp(14), dp(13), dp(14), dp(13));
        Grading gd = new Grading(r.score);
        v.setBackground(gd.shape);
        v.setTextColor(gd.text);
        LinearLayout.LayoutParams vl = new LinearLayout.LayoutParams(-1, -2);
        vl.topMargin = dp(12);
        resultBox.addView(v, vl);

        LinearLayout row = new LinearLayout(this);
        row.setOrientation(LinearLayout.HORIZONTAL);
        Button copy = button("复制报告", 0xFF22222C, 0xFFCCCCD4);
        copy.setOnClickListener(new View.OnClickListener() {
            public void onClick(View view) {
                ClipboardManager cm = (ClipboardManager) getSystemService(Context.CLIPBOARD_SERVICE);
                cm.setPrimaryClip(ClipData.newPlainText("SXOS1检测报告", lastReport));
                toast("报告已复制，粘贴发我就行");
            }
        });
        Button save = button("存成文件", 0xFF22222C, 0xFFCCCCD4);
        save.setOnClickListener(new View.OnClickListener() {
            public void onClick(View view) { saveReport(); }
        });
        Button share = button("分享", 0xFF22222C, 0xFFCCCCD4);
        share.setOnClickListener(new View.OnClickListener() {
            public void onClick(View view) {
                Intent i = new Intent(Intent.ACTION_SEND);
                i.setType("text/plain");
                i.putExtra(Intent.EXTRA_TEXT, lastReport);
                try { startActivity(Intent.createChooser(i, "分享检测报告")); } catch (Throwable ignore) {}
            }
        });
        LinearLayout.LayoutParams half = new LinearLayout.LayoutParams(0, -2, 1f);
        LinearLayout.LayoutParams half2 = new LinearLayout.LayoutParams(0, -2, 1f);
        LinearLayout.LayoutParams half3 = new LinearLayout.LayoutParams(0, -2, 1f);
        half2.leftMargin = dp(8);
        half3.leftMargin = dp(8);
        row.addView(copy, half);
        row.addView(save, half2);
        row.addView(share, half3);
        LinearLayout.LayoutParams rl = new LinearLayout.LayoutParams(-1, -2);
        rl.topMargin = dp(10);
        resultBox.addView(row, rl);

        if (r.score >= 1) {
            Button quick = button(r.score == 2 ? "先试精简版（8 MB，零风险）" : "直接装精简版（8 MB）", 0xFF2C6BFF, 0xFFFFFFFF);
            quick.setOnClickListener(new View.OnClickListener() {
                public void onClick(View v) {
                    iUrl = Installer.MODULE_URL_LITE; iUrl2 = Installer.MODULE_URL_LITE_BACKUP; iName = "SXOS1-精简版.zip"; iMin = 6L * 1024 * 1024;
                    if (card2Btn != null) startInstall(card2Btn, card2Out, card2Bar);
                }
            });
            LinearLayout.LayoutParams ql = new LinearLayout.LayoutParams(-1, -2);
            ql.topMargin = dp(10);
            resultBox.addView(quick, ql);
        }
    }

    void saveReport() {
        try {
            Intent i = new Intent(Intent.ACTION_CREATE_DOCUMENT);
            i.addCategory(Intent.CATEGORY_OPENABLE);
            i.setType("text/plain");
            i.putExtra(Intent.EXTRA_TITLE, "SXOS1检测报告.txt");
            startActivityForResult(i, REQ_SAVE);
        } catch (Throwable t) {
            toast("这台手机不支持选位置保存");
        }
    }

    @Override
    protected void onActivityResult(int req, int res, Intent data) {
        super.onActivityResult(req, res, data);
        if (req == REQ_SAVE && res == RESULT_OK && data != null && data.getData() != null) {
            OutputStream os = null;
            try {
                os = getContentResolver().openOutputStream(data.getData());
                os.write(lastReport.getBytes("UTF-8"));
                os.flush();
                toast("报告已保存");
            } catch (Throwable t) {
                toast("保存失败：" + t.getMessage());
            } finally {
                try { if (os != null) os.close(); } catch (Throwable ignore) {}
            }
        }
    }

    GradientDrawable pill(int fill, int stroke) {
        GradientDrawable g = new GradientDrawable();
        g.setColor(fill);
        g.setCornerRadius(dp(30));
        g.setStroke(2, stroke);
        return g;
    }

    static class Grading {
        GradientDrawable shape = new GradientDrawable();
        int text;
        Grading(int score) {
            int fill, stroke;
            if (score == 2) { fill = 0xFF10231A; stroke = 0xFF2F7A4D; text = 0xFF7BE3A8; }
            else if (score == 1) { fill = 0xFF241C0C; stroke = 0xFF7A5A20; text = 0xFFF0C86A; }
            else { fill = 0xFF2A1114; stroke = 0xFF7A2F35; text = 0xFFFF8A94; }
            shape.setColor(fill);
            shape.setCornerRadius(dp0(24));
            shape.setStroke(2, stroke);
        }
        static float dp0(float v) { return v; }
    }

    // ---------------- 一键安装 ----------------
    /** 离线安装：系统层直接从 APK 内置资产解出来，不走网络 */
    void startOfflineInstall(final Button btn, final TextView out, final ProgressBar bar) {
        btn.setEnabled(false);
        btn.setText("安装中…");
        bar.setVisibility(View.VISIBLE);
        bar.setProgress(0);
        out.setVisibility(View.VISIBLE);
        out.setTextColor(GRAY);
        out.setText("检查 root 权限…");

        new Thread(new Runnable() {
            public void run() {
                if (!Installer.isArm64()) {
                    ui.post(new Runnable() {
                        public void run() {
                            out.setTextColor(RED);
                            out.setText("✗ 已拦截：这台手机不是 ARM64 架构。\nSXOS1 系统层只支持 ARM64（骁龙/天玑），装了也起不来。");
                            resetInstallButton(btn, "一键刷入完整系统（不联网）", out, bar);
                            bar.setVisibility(View.GONE);
                        }
                    });
                    return;
                }
                if (!Checker.hasRoot()) {
                    ui.post(new Runnable() {
                        public void run() {
                            out.setTextColor(ORANGE);
                            out.setText("✗ 这台手机没有 root，装不了系统层。\n\n两条路：\n"
                                    + "1）先装 Magisk 给手机 root\n"
                                    + "2）不用 root 也能玩电脑系统：点下面「导出电脑系统」+「导出脚本」，用 Termux 跑");
                            resetInstallButton(btn, "一键刷入完整系统（不联网）", out, bar);
                            bar.setVisibility(View.GONE);
                        }
                    });
                    return;
                }
                try {
                    final File dest = Installer.targetFile(MainActivity.this, "SXOS1-精简版.zip");
                    ui.post(new Runnable() {
                        public void run() { out.setText("✓ 已 root\n正在从安装包里解出系统层（不联网）…"); }
                    });
                    Installer.copyAsset(MainActivity.this, Installer.ASSET_MODULE, dest, new Installer.Progress() {
                        public void onProgress(final int pct, final long done, final long total) {
                            ui.post(new Runnable() {
                                public void run() {
                                    if (pct >= 0) bar.setProgress(pct);
                                    out.setText("解出完整系统 " + (done / 1048576) + " / " + (total / 1048576) + " MB");
                                }
                            });
                        }
                        public void onLog(String msg) {}
                    });
                    ui.post(new Runnable() {
                        public void run() { out.setText("解出完成，正在安装到系统…"); }
                    });
                    final String result = Installer.installModule(dest);
                    final boolean ok = Installer.moduleInstalled();
                    ui.post(new Runnable() {
                        public void run() {
                            out.setTextColor(ok ? GREEN : ORANGE);
                            out.setText((ok ? "✓ 安装完成！\n" : "安装返回：\n") + result.trim()
                                    + "\n\n" + (ok ? "重启手机：金龙开机 + SXOS1 品牌 + v2.3 调优，安卓软件照装；\nWindows 软件打开 Winlator，把 exe 放进 /sdcard/SXOS1/Windows软件 就能装。"
                                    : "可能在手机上弹了 root 授权框，点「允许」再试一次。"));
                            bar.setVisibility(View.GONE);
                            resetInstallButton(btn, "重新安装", out, bar);
                            if (ok) addRebootButton(out);
                            buildHomeTail();
                        }
                    });
                } catch (final Exception e) {
                    ui.post(new Runnable() {
                        public void run() {
                            out.setTextColor(RED);
                            out.setText("✗ 安装失败：" + e.getMessage());
                            bar.setVisibility(View.GONE);
                            resetInstallButton(btn, "一键刷入完整系统（不联网）", out, bar);
                        }
                    });
                }
            }
        }).start();
    }

    /** 把内置资产导出到手机，方便 Termux / 电脑取用（优先公共目录 /sdcard/SXOS1） */
    void exportAsset(final String asset, final String outName, final Button btn, final TextView out) {
        btn.setEnabled(false);
        out.setVisibility(View.VISIBLE);
        out.setText("正在导出 " + outName + " …");
        new Thread(new Runnable() {
            public void run() {
                try {
                    File dir = new File(MainActivity.this.getExternalFilesDir(null), "SXOS1");
                    File f = Installer.copyAsset(MainActivity.this, asset, new File(dir, outName), null);
                    Object[] r = Installer.runSu("mkdir -p /sdcard/SXOS1 2>/dev/null; cp -f '" + f.getAbsolutePath()
                            + "' /sdcard/SXOS1/" + outName + " 2>/dev/null && echo OK");
                    final boolean pub = String.valueOf(r[1]).contains("OK");
                    ui.post(new Runnable() {
                        public void run() {
                            out.setTextColor(GREEN);
                            out.setText("✓ 已导出 " + outName + "\n" + f.getAbsolutePath()
                                    + (pub ? "\n公共目录：/sdcard/SXOS1/" + outName : "\n（没 root，公共目录跳过；上面路径用「文件」App 也能找到）"));
                            btn.setEnabled(true);
                            btn.setText("再导出一次");
                        }
                    });
                } catch (final Exception e) {
                    ui.post(new Runnable() {
                        public void run() {
                            out.setTextColor(RED);
                            out.setText("✗ 导出失败：" + e.getMessage());
                            btn.setEnabled(true);
                        }
                    });
                }
            }
        }).start();
    }

    void startInstall(final Button btn, final TextView out, final ProgressBar bar) {
        btn.setEnabled(false);
        btn.setText("安装中…（点这里取消）");
        btn.setOnClickListener(new View.OnClickListener() {
            public void onClick(View v) {
                Installer.cancelled = true;
                toast("正在取消…");
            }
        });
        bar.setVisibility(View.VISIBLE);
        bar.setProgress(0);
        out.setVisibility(View.VISIBLE);
        out.setTextColor(GRAY);
        out.setText("检查 root 权限…");

        new Thread(new Runnable() {
            public void run() {
                if (!Installer.isArm64()) {
                    ui.post(new Runnable() {
                        public void run() {
                            out.setTextColor(RED);
                            out.setText("✗ 已拦截：这台手机不是 ARM64 架构。\nSXOS1 系统层只支持 ARM64（骁龙/天玑），装了也起不来，为防变砖不给你装。");
                            resetInstallButton(btn, "一键安装（需 root）", out, bar);
                            bar.setVisibility(View.GONE);
                        }
                    });
                    return;
                }
                final boolean root = Checker.hasRoot();
                if (!root) {
                    ui.post(new Runnable() {
                        public void run() {
                            out.setTextColor(ORANGE);
                            out.setText("✗ 这台手机没有 root，装不了系统层。\n\n"
                                    + "两种办法：\n"
                                    + "1）先装 Magisk 给手机 root（会清数据，建议找人弄）\n"
                                    + "2）用电脑的完整一键刷机包，不需要 root");
                            resetInstallButton(btn, "一键安装（需 root）", out, bar);
                            bar.setVisibility(View.GONE);
                        }
                    });
                    return;
                }
                final boolean magisk = Installer.hasMagisk();
                ui.post(new Runnable() {
                    public void run() {
                        out.setText("✓ 已 root" + (magisk ? "，Magisk 正常" : "（未检测到 magisk 命令，仍尝试安装）") + "\n准备下载系统模块…");
                    }
                });
                if (!Installer.netOk(MainActivity.this)) {
                    ui.post(new Runnable() {
                        public void run() {
                            out.setTextColor(RED);
                            out.setText("✗ 手机现在没有网络。\n连上 WiFi 或打开移动数据，再点一次即可（已下载的部分会接着下）。");
                            resetInstallButton(btn, "一键安装（需 root）", out, bar);
                            bar.setVisibility(View.GONE);
                        }
                    });
                    return;
                }
                final File dest = Installer.targetFile(MainActivity.this, iName);
                long need = iMin + 40L * 1024 * 1024;          // 包大小 + 解压/安装余量
                long free = Installer.freeMb(MainActivity.this.getExternalFilesDir("dl"));
                if (free >= 0 && free * 1024 * 1024 < need) {
                    final long ff = free;
                    ui.post(new Runnable() {
                        public void run() {
                            out.setTextColor(ORANGE);
                            out.setText("⚠ 手机存储不太够：当前可用约 " + ff + " MB，这次至少要留 300 MB（下载包 + 安装临时空间）。\n清一点空间再试。");
                            resetInstallButton(btn, "一键安装（需 root）", out, bar);
                            bar.setVisibility(View.GONE);
                        }
                    });
                    return;
                }
                try {
                    if (dest.exists() && Installer.isZipComplete(dest) && dest.length() > iMin) {
                        ui.post(new Runnable() { public void run() { out.setText("已有完整模块，直接安装…"); } });
                    } else {
                        Installer.cancelled = false;
                        final long t0 = System.currentTimeMillis();
                        final long d0 = dest.exists() ? dest.length() : 0;
                        Installer.downloadFallback(iUrl, iUrl2, dest, new Installer.Progress() {
                            public void onProgress(final int pct, final long done, final long total) {
                                final long el = Math.max(1, System.currentTimeMillis() - t0);
                                final long speed = (done - d0) * 1000L / el;      // 字节/秒
                                ui.post(new Runnable() {
                                    public void run() {
                                        String sp = speed > 0 ? String.format(" · %.1f MB/s", speed / 1048576.0) : "";
                                        String left = "";
                                        if (pct >= 0 && speed > 65536) {
                                            long sec = (total - done) / speed;
                                            left = sec >= 60 ? " · 剩 " + (sec / 60) + " 分 " + (sec % 60) + " 秒"
                                                    : " · 剩 " + sec + " 秒";
                                        }
                                        if (pct >= 0) {
                                            bar.setProgress(pct);
                                            out.setText("下载 " + iName + " " + pct + "%   （" + (done / 1048576) + " / " + (total / 1048576) + " MB）"
                                                    + sp + left + "\n断网会自动续传，不用重下");
                                            notifyProgress(pct, iName);
                                        } else {
                                            out.setText("下载系统模块 " + (done / 1048576) + " MB" + sp + "\n断网会自动续传，不用重下");
                                        }
                                    }
                                });
                            }
                            public void onLog(String msg) {}
                        });
                        if (!Installer.isZipComplete(dest)) throw new Exception("下载的文件不完整");
                    }
                    ui.post(new Runnable() {
                        public void run() { out.setText("下载完成，正在安装到系统…"); }
                    });
                    final String result = Installer.installModule(dest);
                    final boolean ok = Installer.moduleInstalled();
                    ui.post(new Runnable() {
                        public void run() {
                            out.setTextColor(ok ? GREEN : ORANGE);
                            out.setText((ok ? "✓ 安装完成！\n" : "安装返回：\n") + result.trim()
                                    + "\n\n" + (ok ? "重启手机就能看到金龙开机画面和 SXOS1 系统。不想要了就点下面「③ 一键还原」。"
                                    : "可能在手机上弹出了 root 授权框，点「允许」后重试。"));
                            bar.setVisibility(View.GONE);
                            clearProgress();
                            resetInstallButton(btn, "重新安装", out, bar);
                            if (ok) addRebootButton(out);
                            buildHomeTail();
                        }
                    });
                } catch (final Exception e) {
                    final boolean cancel = Installer.cancelled;
                    ui.post(new Runnable() {
                        public void run() {
                            out.setTextColor(cancel ? GRAY : RED);
                            out.setText(cancel ? "已取消。已下载的部分会保留，下次接着下。"
                                    : "✗ 下载失败：" + e.getMessage() + "\n换个网络再点一次，会从断点续传。");
                            bar.setVisibility(View.GONE);
                            clearProgress();
                            resetInstallButton(btn, "一键安装（需 root）", out, bar);
                        }
                    });
                }
            }
        }).start();
    }

    void notifyProgress(int pct, String name) {
        try {
            NotificationManager nm = (NotificationManager) getSystemService(NOTIFICATION_SERVICE);
            String ch = CH_ID;
            if (Build.VERSION.SDK_INT >= 26) {
                NotificationChannel c = new NotificationChannel(ch, "下载", NotificationManager.IMPORTANCE_LOW);
                nm.createNotificationChannel(c);
            }
            Notification.Builder b = Build.VERSION.SDK_INT >= 26
                    ? new Notification.Builder(this, ch) : new Notification.Builder(this);
            b.setSmallIcon(android.R.drawable.stat_sys_download);
            b.setContentTitle("SXOS1 正在下载 " + name);
            if (pct >= 0) { b.setProgress(100, pct, false); b.setContentText(pct + "%（切到别的界面也会继续下）"); }
            else { b.setProgress(0, 0, true); b.setContentText("下载中…"); }
            b.setOngoing(true);
            b.setAutoCancel(false);
            nm.notify(7, b.build());
        } catch (Throwable ignore) {}
    }

    void clearProgress() {
        try {
            ((NotificationManager) getSystemService(NOTIFICATION_SERVICE)).cancel(7);
        } catch (Throwable ignore) {}
    }

    void resetInstallButton(final Button btn, final String text, final TextView out, final ProgressBar bar) {
        btn.setEnabled(true);
        btn.setText(text);
        btn.setOnClickListener(new View.OnClickListener() {
            public void onClick(View v) { startInstall(btn, out, bar); }
        });
    }

    void buildHomeTail() {}

    /** 崩溃时把堆栈写到 Android/data/com.sxos1.tool/files/log/crash.txt，方便发给我排查 */
    void installCrashHandler() {
        final Thread.UncaughtExceptionHandler prev = Thread.getDefaultUncaughtExceptionHandler();
        Thread.setDefaultUncaughtExceptionHandler(new Thread.UncaughtExceptionHandler() {
            public void uncaughtException(Thread t, Throwable e) {
                try {
                    File dir = new File(getExternalFilesDir(null), "log");
                    if (!dir.exists()) dir.mkdirs();
                    File f = new File(dir, "crash.txt");
                    FileOutputStream fos = new FileOutputStream(f, true);
                    String head = "\n===== " + new java.text.SimpleDateFormat("yyyy-MM-dd HH:mm:ss",
                            java.util.Locale.CHINA).format(new java.util.Date()) + " (v" + MY_NAME + ") =====\n";
                    fos.write(head.getBytes("UTF-8"));
                    java.io.PrintWriter pw = new java.io.PrintWriter(new java.io.OutputStreamWriter(fos, "UTF-8"));
                    e.printStackTrace(pw);
                    pw.flush();
                    fos.close();
                } catch (Throwable ignore) {}
                if (prev != null) prev.uncaughtException(t, e);
            }
        });
    }

    void askReboot(String title, String msg) {
        final AlertDialog d = new AlertDialog.Builder(MainActivity.this)
                .setTitle(title)
                .setMessage(msg)
                .setNegativeButton("稍后自己重启", null)
                .setPositiveButton("立即重启", new DialogInterface.OnClickListener() {
                    public void onClick(DialogInterface dd, int w) { Installer.reboot(); }
                })
                .create();
        d.show();
    }

    void addRebootButton(TextView out) {
        ViewGroup parent = (ViewGroup) out.getParent();
        Button r = button("立即重启生效", 0xFF2F7A4D, 0xFFD6FFE4);
        r.setOnClickListener(new View.OnClickListener() {
            public void onClick(View v) {
                new AlertDialog.Builder(MainActivity.this)
                        .setTitle("现在重启手机？")
                        .setMessage("重启后才会生效。请先保存手上正在做的事。")
                        .setNegativeButton("稍后自己重启", null)
                        .setPositiveButton("立即重启", new DialogInterface.OnClickListener() {
                            public void onClick(DialogInterface d, int w) { Installer.reboot(); }
                        })
                        .show();
            }
        });
        parent.addView(r, btnLp());
    }

    // ---------------- 还原 ----------------
    void confirmRestore(final Button btn, final TextView out) {
        new AlertDialog.Builder(this)
                .setTitle("卸载 SXOS1 系统层？")
                .setMessage("会删除 Magisk 里的 SXOS1 模块（金龙开机、品牌名、Winlator 入口）。系统分区本来就没改，卸载后手机完全回到原样，数据不受影响。")
                .setNegativeButton("取消", null)
                .setPositiveButton("卸载并重启", new DialogInterface.OnClickListener() {
                    public void onClick(DialogInterface d, int w) { doRestore(out); }
                })
                .show();
    }

    void doRestore(final TextView out) {
        out.setVisibility(View.VISIBLE);
        out.setTextColor(GRAY);
        out.setText("正在卸载…");
        new Thread(new Runnable() {
            public void run() {
                Object[] r = Installer.removeModule();
                final boolean gone = !Installer.moduleInstalled();
                final String msg = (String) r[1];
                ui.post(new Runnable() {
                    public void run() {
                        out.setTextColor(gone ? GREEN : ORANGE);
                        out.setText(gone ? "✓ 已标记卸载，重启后 SXOS1 系统层就消失，手机回到原样。"
                                : ("卸载返回：" + msg.trim() + "\n可能需要在手机上允许 root 后重试。"));
                        if (gone) askReboot("现在重启让卸载生效？", "重启后金龙开机、SXOS1 品牌、Winlator 入口全部消失，安卓回到原厂状态。");
                    }
                });
            }
        }).start();
    }

    // ---------------- 检查更新 ----------------
    void doCheckUpdate(final Button btn, final TextView out) {
        btn.setEnabled(false);
        btn.setText("检查中…");
        out.setVisibility(View.VISIBLE);
        out.setTextColor(GRAY);
        out.setText("正在连更新源…");
        new Thread(new Runnable() {
            public void run() {
                try {
                    Installer.UpdateInfo info;
                    try {
                        info = Installer.checkUpdate();
                    } catch (Exception e1) {
                        ui.post(new Runnable() {
                            public void run() { out.setText("主更新源没通，正在试 GitHub 备用源…"); }
                        });
                        info = Installer.checkUpdateGitHub();
                    }
                    final Installer.UpdateInfo u = info;
                    ui.post(new Runnable() {
                        public void run() {
                            btn.setEnabled(true);
                            btn.setText("再检查一次");
                            if (u.code > MY_CODE && u.url.length() > 5) {
                                updateUrl = u.url;
                                out.setTextColor(GREEN);
                                out.setText("发现新版本 v" + u.name + (u.size.length() > 0 ? "（" + u.size + "）" : "")
                                        + "\n" + u.note + "\n\n点下面的蓝色按钮开始下载安装。");
                                if (updateBtn != null) {
                                    updateBtn.setText("立即更新到 v" + u.name + (u.size.length() > 0 ? "（" + u.size + "）" : ""));
                                    updateBtn.setVisibility(View.VISIBLE);
                                    updateBtn.setEnabled(true);
                                }
                            } else if (u.code == 0) {
                                if (updateBtn != null) updateBtn.setVisibility(View.GONE);
                                out.setTextColor(ORANGE);
                                out.setText("更新源信息不完整，稍后再试。");
                            } else {
                                if (updateBtn != null) updateBtn.setVisibility(View.GONE);
                                out.setTextColor(GREEN);
                                out.setText("已是最新版（线上 v" + u.name + "）");
                            }
                        }
                    });
                } catch (final Exception e) {
                    ui.post(new Runnable() {
                        public void run() {
                            btn.setEnabled(true);
                            btn.setText("重试");
                            if (updateBtn != null) updateBtn.setVisibility(View.GONE);
                            out.setTextColor(ORANGE);
                            out.setText("没连上更新源（" + e.getMessage() + "）\n检查网络后再点一次，或看豆包里我发的最新链接。");
                        }
                    });
                }
            }
        }).start();
    }

    void downloadAndInstall(final String url, final TextView out) {
        if (updateBtn != null) { updateBtn.setEnabled(false); updateBtn.setText("正在下载…"); }
        out.setTextColor(GRAY);
        out.setText("开始下载新版…");
        new Thread(new Runnable() {
            public void run() {
                try {
                    File f = Installer.targetFile(MainActivity.this, "SXOS1新版.apk");
                    if (f.exists()) f.delete();
                    Installer.downloadResume(url, f, new Installer.Progress() {
                        public void onProgress(final int pct, final long done, final long total) {
                            ui.post(new Runnable() {
                                public void run() {
                                    out.setText(pct >= 0 ? "下载新版 " + pct + "%" : "下载新版 " + (done / 1048576) + " MB");
                                }
                            });
                        }
                        public void onLog(String msg) {}
                    });
                    final String bad = Installer.verifyApk(MainActivity.this, f, MY_CODE);
                    if (bad.length() > 0) {
                        try { f.delete(); } catch (Throwable ignore) {}
                        throw new Exception(bad);
                    }
                    ui.post(new Runnable() {
                        public void run() {
                            out.setText("下载完成并校验通过，弹出安装界面…");
                            installApk(f);
                        }
                    });
                } catch (final Exception e) {
                    ui.post(new Runnable() {
                        public void run() {
                            out.setTextColor(RED);
                            out.setText("下载失败：" + e.getMessage() + "\n再点一次蓝色按钮重试。");
                            if (updateBtn != null) { updateBtn.setEnabled(true); updateBtn.setText("重试下载新版"); }
                        }
                    });
                }
            }
        }).start();
    }

    // ---------------- Winlator ----------------
    void openOrInstallWinlator(final Button btn, final TextView out) {
        Intent launch = getPackageManager().getLaunchIntentForPackage("com.winlator");
        if (launch != null) {
            startActivity(launch);
            return;
        }
        btn.setEnabled(false);
        out.setVisibility(View.VISIBLE);
        out.setTextColor(GRAY);
        out.setText("下载 Winlator（约 150 MB）…");
        new Thread(new Runnable() {
            public void run() {
                File f = Installer.targetFile(MainActivity.this, "Winlator.apk");
                try {
                    if (!(f.exists() && f.length() > 50 * 1024 * 1024)) {
                        Installer.downloadResume(Installer.WINLATOR_URL, f, new Installer.Progress() {
                            public void onProgress(final int pct, final long done, final long total) {
                                ui.post(new Runnable() {
                                    public void run() {
                                        if (pct >= 0) out.setText("下载 Winlator " + pct + "%");
                                        else out.setText("下载 Winlator " + (done / 1048576) + " MB");
                                    }
                                });
                            }
                            public void onLog(String msg) {}
                        });
                    }
                    ui.post(new Runnable() {
                        public void run() {
                            out.setText("下载完成，弹出系统安装界面…");
                            installApk(f);
                            btn.setEnabled(true);
                        }
                    });
                } catch (final Exception e) {
                    ui.post(new Runnable() {
                        public void run() {
                            out.setTextColor(RED);
                            out.setText("✗ 下载失败：" + e.getMessage());
                            btn.setEnabled(true);
                        }
                    });
                }
            }
        }).start();
    }

    /** 有没有「安装未知应用」权限 */
    boolean canInstallApk() {
        try {
            if (Build.VERSION.SDK_INT >= 26) return getPackageManager().canRequestPackageInstalls();
        } catch (Throwable ignore) {}
        return true;
    }

    void gotoInstallPerm() {
        try {
            Intent i = new Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                    Uri.parse("package:" + getPackageName()));
            startActivity(i);
        } catch (Throwable t) {
            try { startActivity(new Intent(Settings.ACTION_SECURITY_SETTINGS)); } catch (Throwable ignore) {}
        }
    }

    void installApk(File f) {
        if (!canInstallApk()) {
            toast("请先允许「安装未知应用」，回来后重试");
            gotoInstallPerm();
            return;
        }
        try {
            PackageInstaller pi = getPackageManager().getPackageInstaller();
            PackageInstaller.SessionParams p = new PackageInstaller.SessionParams(
                    PackageInstaller.SessionParams.MODE_FULL_INSTALL);
            int id = pi.createSession(p);
            PackageInstaller.Session session = pi.openSession(id);
            FileInputStream in = new FileInputStream(f);
            OutputStream os = session.openWrite("base.apk", 0, f.length());
            byte[] buf = new byte[65536];
            int n;
            while ((n = in.read(buf)) > 0) os.write(buf, 0, n);
            os.flush();
            session.fsync(os);
            os.close();
            in.close();

            Intent i = new Intent(this, InstallReceiver.class).setPackage(getPackageName());
            // 关键修复：S 及以上必须用 MUTABLE，否则系统塞不进确认安装的 Intent，界面永远不弹
            int flags = PendingIntent.FLAG_UPDATE_CURRENT;
            if (Build.VERSION.SDK_INT >= 31) flags |= PendingIntent.FLAG_MUTABLE;
            else if (Build.VERSION.SDK_INT >= 23) flags |= PendingIntent.FLAG_IMMUTABLE;
            PendingIntent pit = PendingIntent.getBroadcast(this, id, i, flags);
            session.commit(pit.getIntentSender());
            toast("正在调起安装界面…");
        } catch (Throwable t) {
            fallbackInstall(f);
        }
    }

    /** 备用路：复制到「下载」目录，用系统方式打开，走标准安装器 */
    void fallbackInstall(File src) {
        try {
            Uri uri;
            if (Build.VERSION.SDK_INT >= 29) {
                ContentValues cv = new ContentValues();
                cv.put(MediaStore.MediaColumns.DISPLAY_NAME, "SXOS1安装包.apk");
                cv.put(MediaStore.MediaColumns.MIME_TYPE, "application/vnd.android.package-archive");
                cv.put(MediaStore.MediaColumns.RELATIVE_PATH, Environment.DIRECTORY_DOWNLOADS);
                uri = getContentResolver().insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, cv);
                OutputStream os = getContentResolver().openOutputStream(uri);
                FileInputStream in = new FileInputStream(src);
                byte[] buf = new byte[65536];
                int n;
                while ((n = in.read(buf)) > 0) os.write(buf, 0, n);
                os.close();
                in.close();
            } else {
                File dl = Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOWNLOADS);
                if (!dl.exists()) dl.mkdirs();
                File out = new File(dl, "SXOS1安装包.apk");
                FileInputStream in = new FileInputStream(src);
                FileOutputStream os = new FileOutputStream(out);
                byte[] buf = new byte[65536];
                int n;
                while ((n = in.read(buf)) > 0) os.write(buf, 0, n);
                os.close();
                in.close();
                toast("已存到 下载/SXOS1安装包.apk，请手动点开安装");
                return;
            }
            Intent i = new Intent(Intent.ACTION_VIEW);
            i.setDataAndType(uri, "application/vnd.android.package-archive");
            i.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION | Intent.FLAG_ACTIVITY_NEW_TASK);
            startActivity(i);
        } catch (Throwable t) {
            toast("安装器没起来，文件在：Android/data/com.sxos1.tool/files/dl/");
        }
    }

    public static class InstallReceiver extends BroadcastReceiver {
        @Override public void onReceive(Context c, Intent i) {
            int st = i.getIntExtra(PackageInstaller.EXTRA_STATUS, -1);
            if (st == PackageInstaller.STATUS_PENDING_USER_ACTION) {
                Intent conf = (Intent) i.getParcelableExtra(Intent.EXTRA_INTENT);
                if (conf != null) {
                    conf.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
                    c.startActivity(conf);
                } else {
                    Toast.makeText(c, "系统没给安装界面，请允许「安装未知应用」后重试", Toast.LENGTH_LONG).show();
                }
            } else if (st == PackageInstaller.STATUS_FAILURE
                    || st == PackageInstaller.STATUS_FAILURE_ABORTED
                    || st == PackageInstaller.STATUS_FAILURE_BLOCKED
                    || st == PackageInstaller.STATUS_FAILURE_CONFLICT
                    || st == PackageInstaller.STATUS_FAILURE_INVALID
                    || st == PackageInstaller.STATUS_FAILURE_INCOMPATIBLE
                    || st == PackageInstaller.STATUS_FAILURE_STORAGE) {
                Toast.makeText(c, "安装被系统拦下，请检查「安装未知应用」权限", Toast.LENGTH_LONG).show();
            }
        }
    }

    // ---------------- UI 工具 ----------------
    LinearLayout card(String title, String sub) {
        LinearLayout l = new LinearLayout(this);
        l.setOrientation(LinearLayout.VERTICAL);
        l.setPadding(dp(16), dp(16), dp(16), dp(16));
        GradientDrawable g = new GradientDrawable();
        g.setColor(CARD);
        g.setCornerRadius(dp(18));
        g.setStroke(2, LINE);
        l.setBackground(g);

        TextView t = new TextView(this);
        t.setText(title);
        t.setTextColor(TXT);
        t.setTextSize(16);
        t.setTypeface(Typeface.DEFAULT_BOLD);
        l.addView(t);

        if (sub != null && sub.length() > 0) {
            TextView s = new TextView(this);
            s.setText(sub);
            s.setTextColor(GRAY);
            s.setTextSize(12);
            s.setLineSpacing(dp(3), 1f);
            LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(-1, -2);
            lp.topMargin = dp(5);
            l.addView(s, lp);
        }
        return l;
    }

    LinearLayout.LayoutParams cardLp() {
        LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(-1, -2);
        lp.bottomMargin = dp(14);
        return lp;
    }

    TextView bodyText(String s) {
        TextView t = new TextView(this);
        t.setText(s);
        t.setTextColor(TXT);
        t.setTextSize(13);
        t.setLineSpacing(dp(5), 1f);
        LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(-1, -2);
        lp.topMargin = dp(12);
        t.setLayoutParams(lp);
        if (s.length() == 0) t.setVisibility(View.GONE);
        return t;
    }

    Button button(String text, int bg, int fg) {
        Button b = new Button(this);
        b.setText(text);
        b.setTextSize(14);
        b.setTextColor(fg);
        b.setAllCaps(false);
        b.setTypeface(Typeface.DEFAULT_BOLD);
        b.setPadding(dp(10), dp(12), dp(10), dp(12));
        GradientDrawable g = new GradientDrawable();
        g.setColor(bg);
        g.setCornerRadius(dp(14));
        g.setStroke(2, 0x22FFFFFF);
        b.setBackground(g);
        b.setMinHeight(dp(46));
        return b;
    }

    LinearLayout.LayoutParams btnLp() {
        LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(-1, -2);
        lp.topMargin = dp(12);
        return lp;
    }

    void toast(String s) {
        Toast.makeText(this, s, Toast.LENGTH_SHORT).show();
    }

    void open(String url) {
        try {
            startActivity(new Intent(Intent.ACTION_VIEW, Uri.parse(url)));
        } catch (Throwable ignore) {}
    }

    int dp(float v) {
        return (int) (v * getResources().getDisplayMetrics().density + 0.5f);
    }
}
