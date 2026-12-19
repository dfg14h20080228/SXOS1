package com.sxos1.check;

import android.app.Activity;
import android.content.ClipData;
import android.content.ClipboardManager;
import android.content.Context;
import android.content.Intent;
import android.graphics.Color;
import android.graphics.Typeface;
import android.os.Build;
import android.os.Bundle;
import android.os.Environment;
import android.os.StatFs;
import android.util.TypedValue;
import android.view.Display;
import android.view.Gravity;
import android.view.View;
import android.widget.Button;
import android.widget.LinearLayout;
import android.widget.ScrollView;
import android.widget.TextView;
import android.widget.Toast;

import java.io.BufferedReader;
import java.io.File;
import java.io.InputStreamReader;

/**
 * SXOS1 体检：刷完机点一下就知道系统层对不对。
 * 不联网、不改系统、不要 root，只读属性、数文件、看目录。
 */
public class MainActivity extends Activity {

    private LinearLayout list;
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
        title.setText("SXOS1 体检");
        title.setTextSize(24);
        title.setTypeface(Typeface.DEFAULT_BOLD);
        root.addView(title);

        TextView sub = new TextView(this);
        sub.setText("刷完机点一下，全绿就说明系统层没问题。红了把这段复制发回来。");
        sub.setTextSize(13);
        sub.setTextColor(Color.parseColor("#666666"));
        sub.setPadding(0, dp(6), 0, dp(12));
        root.addView(sub);

        list = new LinearLayout(this);
        list.setOrientation(LinearLayout.VERTICAL);
        root.addView(list);

        LinearLayout btns = new LinearLayout(this);
        btns.setOrientation(LinearLayout.HORIZONTAL);
        btns.setPadding(0, dp(16), 0, 0);
        root.addView(btns);

        Button copy = new Button(this);
        copy.setText("复制报告");
        copy.setOnClickListener(new View.OnClickListener() {
            public void onClick(View v) {
                ClipboardManager cm = (ClipboardManager) getSystemService(Context.CLIPBOARD_SERVICE);
                cm.setPrimaryClip(ClipData.newPlainText("SXOS1", report.toString()));
                Toast.makeText(MainActivity.this, "已复制，粘贴发给我", Toast.LENGTH_SHORT).show();
            }
        });
        btns.addView(copy);

        Button wl = new Button(this);
        wl.setText("打开 Winlator");
        wl.setOnClickListener(new View.OnClickListener() {
            public void onClick(View v) {
                Intent i = getPackageManager().getLaunchIntentForPackage("com.winlator");
                if (i == null) {
                    Toast.makeText(MainActivity.this, "Winlator 没装上", Toast.LENGTH_SHORT).show();
                } else {
                    startActivity(i);
                }
            }
        });
        btns.addView(wl);

        setContentView(sv);

        new Thread(new Runnable() {
            public void run() {
                runChecks();
            }
        }).start();
    }

    private void runChecks() {
        // 1 系统标识
        String id = getprop("ro.build.display.id");
        boolean branded = id != null && id.contains("SXOS1");
        add(branded, "系统标识", branded ? id : (id == null ? "读不到" : id + "（不是 SXOS1，可能没刷进去）"));
        add(true, "机型 / 安卓", getprop("ro.product.model") + " · Android "
                + getprop("ro.build.version.release") + " (SDK " + getprop("ro.build.version.sdk") + ")");
        add(true, "指令集", getprop("ro.product.cpu.abilist"));

        // 2 Winlator 应用
        boolean wlInstalled;
        try {
            getPackageManager().getPackageInfo("com.winlator", 0);
            wlInstalled = true;
        } catch (Exception e) {
            wlInstalled = false;
        }
        add(wlInstalled, "Winlator 已安装", wlInstalled ? "com.winlator 在" : "应用列表里没有，预装失败");

        // 3 原生库（最关键：没有这 35 个 so，Winlator 一点就崩）
        File libDir = new File("/system/app/Winlator/lib/arm64");
        String[] sos = libDir.list();
        int n = sos == null ? 0 : sos.length;
        add(n >= 35, "Winlator 原生库", n + " 个（应为 35）" + (n < 35 ? " —— 这就是一开就崩的原因" : ""));

        // 4 投放目录
        boolean pcDir = new File(Environment.getExternalStorageDirectory(), "SXOS1/PCSoftware").isDirectory();
        add(pcDir, "电脑软件投放目录", pcDir ? "/sdcard/SXOS1/PCSoftware 在" : "没建出来，开机脚本没跑");

        // 5 存储权限（预授权有没有生效）
        int granted = checkSelfPermission("android.permission.READ_EXTERNAL_STORAGE");
        add(granted == 0, "存储权限", granted == 0 ? "已授予（可以直接读 PCSoftware）" : "没给，去设置里手动开");

        // 6 SELinux
        String se = exec("getenforce");
        add(true, "SELinux", se == null ? "读不到" : se);

        // 7 刷新率
        Display d = getWindowManager().getDefaultDisplay();
        float hz = d.getRefreshRate();
        add(hz >= 55, "屏幕刷新率", String.format("%.1f Hz", hz) + (hz < 55 ? "（偏低，可能是省电模式）" : ""));

        // 8 空间
        StatFs st = new StatFs(Environment.getDataDirectory().getPath());
        long free = st.getAvailableBytes() / (1024L * 1024L * 1024L);
        add(free > 1, "可用空间", free + " GB");

        // 9 关键系统应用
        add(appExists("com.android.packageinstaller") || appExists("com.google.android.packageinstaller"),
                "APK 安装器", "PackageInstaller 在（能装 apk）");
        add(appExists("com.android.documentsui"), "文件管理器", "DocumentsUI 在（能点开 apk）");
        add(appExists("com.android.settings"), "设置", "Settings 在");

        report.append("\n结论：").append(fail == 0 ? "全部通过" : (fail + " 项不通过"));
        final String tail = report.toString();
        runOnUiThread(new Runnable() {
            public void run() {
                TextView t = new TextView(MainActivity.this);
                t.setText(fail == 0 ? "全部通过 ✓" : (fail + " 项不通过 ✗"));
                t.setTextSize(18);
                t.setTypeface(Typeface.DEFAULT_BOLD);
                t.setTextColor(fail == 0 ? Color.parseColor("#1B7F3B") : Color.parseColor("#C62828"));
                t.setPadding(0, dp(14), 0, 0);
                list.addView(t);
                report.setLength(0);
                report.append(tail);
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
                t.setPadding(0, dp(5), 0, dp(5));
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
