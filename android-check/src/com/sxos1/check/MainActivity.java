package com.sxos1.check;

import android.app.Activity;
import android.content.ClipData;
import android.content.ClipboardManager;
import android.content.Context;
import android.content.Intent;
import android.graphics.Color;
import android.graphics.Typeface;
import android.net.Uri;
import android.os.Build;
import android.os.Bundle;
import android.os.Environment;
import android.os.StatFs;
import android.provider.Settings;
import android.util.TypedValue;
import android.view.Display;
import android.view.View;
import android.widget.Button;
import android.widget.LinearLayout;
import android.widget.ScrollView;
import android.widget.TextView;
import android.widget.Toast;

import java.io.BufferedReader;
import java.io.File;
import java.io.FileOutputStream;
import java.io.InputStream;
import java.io.InputStreamReader;
import java.net.HttpURLConnection;
import java.net.URL;

/**
 * SXOS1 助手：一屏两件事
 *   上面：体检 —— 系统层到底对不对
 *   下面：部署 —— 不刷机也能把「跑 Windows 软件」装好
 * 只读系统属性 + 下载一个 apk，不要 root、不上报任何数据。
 */
public class MainActivity extends Activity {

    private static final String WINLATOR_URL =
            "https://github.com/dfg14h20080228/SXOS1/releases/latest/download/Winlator-11.3.apk";

    private LinearLayout list;
    private TextView status;
    private final StringBuilder report = new StringBuilder("===== SXOS1 体检 =====\n");
    private int fail = 0;

    @Override
    protected void onCreate(Bundle b) {
        super.onCreate(b);

        ScrollView sv = new ScrollView(this);
        LinearLayout root = new LinearLayout(this);
        root.setOrientation(LinearLayout.VERTICAL);
        int pad = dp(16);
        root.setPadding(pad, pad, pad, pad);
        sv.addView(root);

        TextView title = new TextView(this);
        title.setText("SXOS1 助手");
        title.setTextSize(24);
        title.setTypeface(Typeface.DEFAULT_BOLD);
        root.addView(title);

        TextView sub = new TextView(this);
        sub.setText("彩色部分是体检：红灯=哪一步没生效。\n按钮部分不用刷机，直接把这台手机变成能跑 Windows 软件的机器。");
        sub.setTextSize(13);
        sub.setTextColor(Color.parseColor("#666666"));
        sub.setPadding(0, dp(6), 0, dp(12));
        root.addView(sub);

        list = new LinearLayout(this);
        list.setOrientation(LinearLayout.VERTICAL);
        root.addView(list);

        TextView h2 = new TextView(this);
        h2.setText("不刷机部署（先走这条）");
        h2.setTextSize(17);
        h2.setTypeface(Typeface.DEFAULT_BOLD);
        h2.setPadding(0, dp(18), 0, dp(6));
        root.addView(h2);

        Button oneKey = new Button(this);
        oneKey.setText("★ 一键部署（建目录 + 写说明 + 跳到权限页）");
        oneKey.setOnClickListener(new View.OnClickListener() {
            public void onClick(View v) {
                boolean ok = BootSetup.setup(MainActivity.this);
                status.setText(ok
                        ? "目录已就绪：/sdcard/SXOS1/PCSoftware\n接着把 Winlator 的全盘访问开起来（下面第①步）。"
                        : "建不了目录 —— 缺少存储权限，先开权限（会跳到设置页）。");
                openAllFilesSettings();
            }
        });
        root.addView(oneKey);

        Button perm = new Button(this);
        perm.setText("① 给全盘访问权限（建目录要用）");
        perm.setOnClickListener(new View.OnClickListener() {
            public void onClick(View v) {
                openAllFilesSettings();
            }
        });
        root.addView(perm);

        Button mk = new Button(this);
        mk.setText("② 建 PCSoftware 投放目录");
        mk.setOnClickListener(new View.OnClickListener() {
            public void onClick(View v) {
                makeDir();
            }
        });
        root.addView(mk);

        Button dl = new Button(this);
        dl.setText("③ 下载并安装 Winlator（约 157 MB，走 WiFi）");
        dl.setOnClickListener(new View.OnClickListener() {
            public void onClick(View v) {
                downloadWinlator();
            }
        });
        root.addView(dl);

        Button font = new Button(this);
        font.setText("⑤ 修中文方块（把中文字体放进 SXOS1/Fonts）");
        font.setOnClickListener(new View.OnClickListener() {
            public void onClick(View v) {
                String r = installCjkFont();
                status.setText(r);
                if (r.startsWith("字体已就绪")) {
                    toast("接着在容器里把字体拷到 C:\\windows\\Fonts，再双击 修中文.reg");
                }
            }
        });
        root.addView(font);

        Button open = new Button(this);
        open.setText("④ 打开 Winlator");
        open.setOnClickListener(new View.OnClickListener() {
            public void onClick(View v) {
                Intent i = getPackageManager().getLaunchIntentForPackage("com.winlator");
                if (i == null) {
                    toast("还没装上，先点第③步");
                } else {
                    startActivity(i);
                }
            }
        });
        root.addView(open);

        status = new TextView(this);
        status.setTextSize(13);
        status.setTextColor(Color.parseColor("#1565C0"));
        status.setPadding(0, dp(8), 0, dp(8));
        root.addView(status);

        Button copy = new Button(this);
        copy.setText("复制体检报告（发给我看）");
        copy.setPadding(0, dp(16), 0, 0);
        copy.setOnClickListener(new View.OnClickListener() {
            public void onClick(View v) {
                ClipboardManager cm = (ClipboardManager) getSystemService(Context.CLIPBOARD_SERVICE);
                cm.setPrimaryClip(ClipData.newPlainText("SXOS1", report.toString()));
                toast("已复制，粘贴发给我");
            }
        });
        root.addView(copy);

        setContentView(sv);

        new Thread(new Runnable() {
            public void run() {
                runChecks();
            }
        }).start();
    }


    // ══════════ 中文字体（Wine 里没中文字体会全是方块） ══════════

    /** 返回给用户看的一句话 */
    private String installCjkFont() {
        File dir = new File(Environment.getExternalStorageDirectory(), "SXOS1/Fonts");
        if (!dir.isDirectory() && !dir.mkdirs()) {
            return "放不进去 —— 先点「★ 一键部署」开全盘访问，再回来点这个。";
        }
        int okCount = 0;
        okCount += copyAsset("NotoSansSC-Regular.ttf", new File(dir, "NotoSansSC-Regular.ttf"));
        okCount += copyAsset("FixChinese.reg", new File(dir, "FixChinese.reg"));
        okCount += copyAsset("FixChinese.reg", new File(dir, "修中文.reg"));
        okCount += copyAsset("Fix-Chinese.bat", new File(dir, "Fix-Chinese.bat"));
        okCount += copyAsset("Test-Win.bat", new File(dir, "Test-Win.bat"));
        if (okCount == 0) return "资源拷贝失败，重装一次助手再试。";
        return "已放好 5 个文件：" + dir.getAbsolutePath()
                + "\n在 Winlator 里：打开这个 Fonts 文件夹 → 双击 Fix-Chinese.bat。"
                + "\n就一步，它自己装字体 + 改映射。然后完全退出容器再进。"
                + "\n想先测能不能跑 Windows 程序：双击 Test-Win.bat，弹出记事本就算过关。";
    }

    private int copyAsset(String name, File dst) {
        try {
            if (dst.exists() && dst.length() > 1024) return 1;
            InputStream in = getAssets().open(name);
            FileOutputStream out = new FileOutputStream(dst);
            byte[] buf = new byte[8192];
            int n;
            while ((n = in.read(buf)) > 0) out.write(buf, 0, n);
            out.close();
            in.close();
            return 1;
        } catch (Exception e) {
            return 0;
        }
    }

    // ══════════ 部署动作 ══════════

    private void openAllFilesSettings() {
        if (Build.VERSION.SDK_INT >= 30) {
            try {
                startActivity(new Intent(Settings.ACTION_MANAGE_APP_ALL_FILES_ACCESS_PERMISSION,
                        Uri.parse("package:" + getPackageName())));
                status.setText("在打开的页面选「允许管理所有文件」，回来点第②步。");
                return;
            } catch (Exception ignore) {
                try {
                    startActivity(new Intent(Settings.ACTION_MANAGE_ALL_FILES_ACCESS_PERMISSION));
                    return;
                } catch (Exception ignore2) {
                }
            }
        }
        if (Build.VERSION.SDK_INT >= 23) {
            requestPermissions(new String[]{
                    "android.permission.WRITE_EXTERNAL_STORAGE",
                    "android.permission.READ_EXTERNAL_STORAGE"}, 1);
        }
        status.setText("老系统在弹窗里点允许即可。");
    }

    private boolean hasAllFiles() {
        if (Build.VERSION.SDK_INT >= 30) {
            return Environment.isExternalStorageManager();
        }
        return true;
    }

    private void makeDir() {
        File pc = new File(Environment.getExternalStorageDirectory(), "SXOS1/PCSoftware");
        boolean ok = pc.isDirectory() || pc.mkdirs();
        if (!ok) {
            status.setText(hasAllFiles()
                    ? "建不了：" + pc.getAbsolutePath()
                    : "建不了：先点第①步给全盘访问权限。");
            return;
        }
        try {
            FileOutputStream fo = new FileOutputStream(new File(pc, "放这里.txt"));
            fo.write(("把要用 Windows 打开的软件放这个文件夹：\n"
                    + "  · 绿色版：整个文件夹拖进来，在 Winlator 里双击 exe\n"
                    + "  · 安装版：.exe / .msi 拖进来，在 Winlator 里点开安装\n"
                    + "推荐先试：Notepad++、7-Zip、Foxit、老版 Office、各类小工具\n").getBytes("UTF-8"));
            fo.close();
        } catch (Exception ignore) {
        }
        status.setText("建好了：/sdcard/SXOS1/PCSoftware（用数据线把 exe 拷进去）");
    }

    private void downloadWinlator() {
        final File out = ApkProvider.fileOf(this);
        if (out.exists() && out.length() > 150L * 1024 * 1024) {
            installApk(out);
            return;
        }
        status.setText("开始下载（157 MB，别退出本页）…");
        new Thread(new Runnable() {
            public void run() {
                HttpURLConnection c = null;
                try {
                    c = (HttpURLConnection) new URL(WINLATOR_URL).openConnection();
                    c.setConnectTimeout(20000);
                    c.setReadTimeout(60000);
                    c.setInstanceFollowRedirects(true);
                    c.connect();
                    long total = c.getContentLength();
                    InputStream in = c.getInputStream();
                    FileOutputStream fo = new FileOutputStream(out);
                    byte[] buf = new byte[64 * 1024];
                    long done = 0;
                    int last = -10;
                    int n;
                    while ((n = in.read(buf)) > 0) {
                        fo.write(buf, 0, n);
                        done += n;
                        if (total > 0) {
                            int pct = (int) (done * 100 / total);
                            if (pct - last >= 5) {
                                last = pct;
                                setStatus("下载中 " + pct + "%（" + (done / 1048576) + "/"
                                        + (total / 1048576) + " MB）");
                            }
                        }
                    }
                    fo.close();
                    in.close();
                    if (out.length() < 100L * 1024 * 1024) {
                        setStatus("下载不完整（" + out.length() + " 字节）：点③重试，或让电脑把 apk 传过来装");
                        return;
                    }
                    setStatus("下载完成，正在拉起安装…");
                    runOnUiThread(new Runnable() {
                        public void run() {
                            installApk(out);
                        }
                    });
                } catch (Exception e) {
                    setStatus("下载失败：" + e.getClass().getSimpleName()
                            + "。网络不通就用电脑把 Winlator apk 传到手机，手动装。");
                } finally {
                    if (c != null) c.disconnect();
                }
            }
        }).start();
    }

    private void installApk(File f) {
        try {
            Intent i = new Intent(Intent.ACTION_VIEW);
            i.setDataAndType(ApkProvider.uriFor(this), "application/vnd.android.package-archive");
            i.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION | Intent.FLAG_ACTIVITY_NEW_TASK);
            startActivity(i);
            status.setText("系统安装界面出来了 → 点「安装」→ 装完回来点第④步。");
        } catch (Exception e) {
            status.setText("拉起安装失败：" + e.getMessage()
                    + "\n去「设置 → 应用 → 特殊权限 → 安装未知应用」放行本应用后重试。");
        }
    }

    private void setStatus(final String s) {
        runOnUiThread(new Runnable() {
            public void run() {
                if (status != null) status.setText(s);
            }
        });
    }

    private void toast(String s) {
        Toast.makeText(this, s, Toast.LENGTH_SHORT).show();
    }

    // ══════════ 体检 ══════════

    private void runChecks() {
        String id = getprop("ro.build.display.id");
        final boolean branded = id != null && id.contains("SXOS1");
        if (branded) {
            add(true, "系统标识", id);
        } else {
            add(true, "系统标识", id + "（原厂系统·没刷机，走下面的部署按钮即可）");
        }

        add(true, "机型 / 安卓", getprop("ro.product.model") + " · Android "
                + getprop("ro.build.version.release") + " (SDK " + getprop("ro.build.version.sdk") + ")");
        add(true, "指令集", getprop("ro.product.cpu.abilist"));

        boolean wl;
        try {
            getPackageManager().getPackageInfo("com.winlator", 0);
            wl = true;
        } catch (Exception e) {
            wl = false;
        }
        add(wl, "Winlator 已安装", wl ? "在（点第④步打开）" : "没有 —— 点第③步装");

        if (branded) {
            File libDir = new File("/system/app/Winlator/lib/arm64");
            String[] sos = libDir.list();
            int n = sos == null ? 0 : sos.length;
            add(n >= 35, "Winlator 原生库", n + " 个（应为 35）");
        } else {
            add(true, "Winlator 原生库", "原厂系统装的是普通应用，不需要预置库");
        }

        File pcDir = new File(Environment.getExternalStorageDirectory(), "SXOS1/PCSoftware");
        add(pcDir.isDirectory(), "投放目录", pcDir.isDirectory() ? "/sdcard/SXOS1/PCSoftware 在" : "没建 —— 点第②步");

        String se = exec("getenforce");
        add(true, "SELinux", se == null ? "读不到" : se);

        Display d = getWindowManager().getDefaultDisplay();
        float hz = d.getRefreshRate();
        add(hz >= 55, "屏幕刷新率", String.format("%.1f Hz", hz));

        StatFs st = new StatFs(Environment.getDataDirectory().getPath());
        long freeGb = st.getAvailableBytes() / (1024L * 1024L * 1024L);
        add(freeGb > 5, "可用空间", freeGb + " GB（Winlator 容器+软件建议留 10 GB 以上）");

        add(appExists("com.google.android.packageinstaller") || appExists("com.android.packageinstaller"),
                "APK 安装器", "PackageInstaller 在");
        add(appExists("com.android.documentsui"), "文件管理器", "DocumentsUI 在");
        add(appExists("com.android.settings"), "设置", "Settings 在");

        final int f = fail;
        runOnUiThread(new Runnable() {
            public void run() {
                TextView t = new TextView(MainActivity.this);
                t.setText(f == 0 ? "体检全部通过 ✓" : (f + " 项要处理（看上面红字）"));
                t.setTextSize(16);
                t.setTypeface(Typeface.DEFAULT_BOLD);
                t.setTextColor(f == 0 ? Color.parseColor("#1B7F3B") : Color.parseColor("#C62828"));
                t.setPadding(0, dp(12), 0, 0);
                list.addView(t);
            }
        });
    }

    private boolean appExists(String pkg) {
        try {
            getPackageManager().getPackageInfo(pkg, 0);
            return true;
        } catch (Exception e) {
            return false;
        }
    }

    private void add(boolean okFlag, final String name, final String value) {
        if (!okFlag) fail++;
        final String line = (okFlag ? "✓ " : "✗ ") + name + "：" + value;
        report.append(line).append('\n');
        runOnUiThread(new Runnable() {
            public void run() {
                TextView t = new TextView(MainActivity.this);
                t.setText(line);
                t.setTextSize(14);
                t.setTextColor(okFlag ? Color.parseColor("#1B7F3B") : Color.parseColor("#C62828"));
                t.setPadding(0, dp(4), 0, dp(4));
                list.addView(t);
            }
        });
    }

    private String getprop(String key) {
        String v = exec("getprop " + key);
        return v == null ? "" : v.trim();
    }

    private String exec(String cmd) {
        try {
            Process p = Runtime.getRuntime().exec(cmd);
            BufferedReader r = new BufferedReader(new InputStreamReader(p.getInputStream()));
            String s = r.readLine();
            r.close();
            return s;
        } catch (Exception e) {
            return null;
        }
    }

    private int dp(int v) {
        return (int) TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_DIP, v, getResources().getDisplayMetrics());
    }
}
