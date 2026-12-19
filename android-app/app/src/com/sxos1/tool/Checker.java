package com.sxos1.tool;

import android.os.Build;

import java.io.BufferedReader;
import java.io.File;
import java.io.FileReader;
import java.lang.reflect.Method;
import java.util.ArrayList;
import java.util.List;

/** 机型适配检测：全部只读，不改动任何东西 */
public class Checker {

    public static class Row {
        public final String label, value;
        public final boolean good;   // true=通过 / false=注意 / null 表示中性
        public final int state;      // 0=中性 1=通过 2=警告 3=不合格
        public Row(String label, String value, int state) {
            this.label = label; this.value = value; this.state = state; this.good = state != 3;
        }
    }

    public static class Result {
        public List<Row> rows = new ArrayList<Row>();
        public String verdictTitle = "";
        public String verdictBody = "";
        public int score = 0;   // 0 不可行 1 只能系统层 2 可刷
    }

    /** 读系统属性 */
    public static String prop(String key) {
        try {
            Class<?> c = Class.forName("android.os.SystemProperties");
            Method m = c.getMethod("get", String.class);
            Object v = m.invoke(null, key);
            return v == null ? "" : v.toString();
        } catch (Throwable t) {
            return "";
        }
    }

    public static boolean hasRoot() {
        Object[] r = Installer.runSu("id");
        return ((Boolean) r[0]) && ((String) r[1]).contains("uid=0");
    }

    static long memTotalMB() {
        BufferedReader br = null;
        try {
            br = new BufferedReader(new FileReader("/proc/meminfo"));
            String line;
            while ((line = br.readLine()) != null) {
                if (line.startsWith("MemTotal:")) {
                    String[] p = line.trim().split("\\s+");
                    return Long.parseLong(p[1]) / 1024L;
                }
            }
        } catch (Throwable ignore) {
        } finally {
            try { if (br != null) br.close(); } catch (Throwable ignore) {}
        }
        return 0;
    }

    public static Result check() { return check(true); }

    /** withRoot=false 时不调用 su（避免一开 App 就弹授权框） */
    public static Result check(boolean withRoot) {
        Result r = new Result();
        String brand = Build.MANUFACTURER == null ? "" : Build.MANUFACTURER;
        String model = Build.MODEL == null ? "" : Build.MODEL;

        r.rows.add(new Row("手机型号", cap(brand) + " " + model, 0));

        String abi = Build.SUPPORTED_ABIS != null && Build.SUPPORTED_ABIS.length > 0 ? Build.SUPPORTED_ABIS[0] : "";
        boolean arm64 = false;
        for (String a : Build.SUPPORTED_ABIS) if ("arm64-v8a".equals(a)) arm64 = true;
        r.rows.add(new Row("处理器架构", abi + (arm64 ? "（ARM64 ✓ 骁龙/天玑）" : "（非 ARM64）"), arm64 ? 1 : 3));

        r.rows.add(new Row("安卓版本", Build.VERSION.RELEASE + "    API " + Build.VERSION.SDK_INT, 0));

        String firstApi = prop("ro.product.first_api_level");
        if (firstApi == null || firstApi.length() == 0) firstApi = prop("ro.board.first_api_level");
        r.rows.add(new Row("出厂 API 等级", firstApi.length() == 0 ? "未知" : firstApi, 0));

        String vendorApi = prop("ro.vendor.build.version.sdk");
        r.rows.add(new Row("厂商底层 API", vendorApi.length() == 0 ? "读取不到" : vendorApi, 0));

        String cpu = prop("ro.board.platform");
        String hw = prop("ro.hardware");
        if (cpu.length() == 0) cpu = hw;
        String cpuShow;
        if (cpu.length() == 0) {
            cpuShow = "读取不到（看架构那行即可）";
        } else {
            String cn = chipName(cpu.length() == 0 ? hw : cpu);
            cpuShow = cn.length() > 0 ? cpu + "（" + cn + "）" : cpu;
        }
        r.rows.add(new Row("芯片平台", cpuShow, 0));

        // SoC 官方型号（安卓 12 起系统会直接给）
        String socModel = prop("ro.soc.model");
        String socMfr = prop("ro.soc.manufacturer");
        if (socModel.length() == 0 && Build.VERSION.SDK_INT >= 31) {
            try { socModel = Build.SOC_MODEL == null ? "" : Build.SOC_MODEL; } catch (Throwable ignore) {}
            try { socMfr = Build.SOC_MANUFACTURER == null ? "" : Build.SOC_MANUFACTURER; } catch (Throwable ignore) {}
        }
        r.rows.add(new Row("SoC 官方型号", socModel.length() == 0 ? "系统未提供（看上面芯片平台）"
                : (socMfr.length() > 0 ? socMfr + " " + socModel : socModel), 0));

        // 核心数 + 最高主频
        int cores = Runtime.getRuntime().availableProcessors();
        double maxGhz = maxFreqGhz();
        String coreShow = cores + " 核" + (maxGhz > 0 ? String.format(" · 最高 %.2f GHz", maxGhz) : "");
        r.rows.add(new Row("CPU 核心/主频", coreShow, cores >= 8 ? 1 : (cores >= 6 ? 2 : 2)));

        String treble = prop("ro.treble.enabled");
        boolean isTreble = "true".equalsIgnoreCase(treble);
        r.rows.add(new Row("Treble 支持", isTreble ? "支持 ✓（可刷通用系统底座）" : "不支持（只能装 158MB 系统层）", isTreble ? 1 : 2));

        String slot = prop("ro.boot.slot_suffix");
        boolean ab = slot != null && slot.length() > 0;
        r.rows.add(new Row("分区方案", ab ? ("A/B 双分区 " + slot + " ✓") : "A-only 单分区", ab ? 1 : 2));

        String locked = prop("ro.boot.flash.locked");
        String vboot = prop("ro.boot.verifiedbootstate");
        boolean unlocked = "0".equals(locked) || "orange".equals(vboot);
        r.rows.add(new Row("Bootloader", unlocked ? "已解锁 ✓" : ("锁定中（" + (vboot.length() == 0 ? "?" : vboot) + "）"), unlocked ? 1 : 2));

        long mem = memTotalMB();
        String memShow = mem > 0
                ? (mem / 1024) + "." + ((mem % 1024) * 10 / 1024) + " GB" + (mem >= 6000 ? "（够跑 Winlator ✓）" : (mem >= 3000 ? "（够装系统层，跑 Win 偏紧）" : "（偏小）"))
                : "读取不到";
        r.rows.add(new Row("运行内存", memShow, mem >= 3000 ? 1 : (mem >= 2000 ? 2 : 3)));

        boolean root = withRoot && hasRoot();
        r.rows.add(new Row("Root / Magisk",
                withRoot ? (root ? "已 root ✓（可一键安装系统层）" : "未 root（系统层需先 root）")
                         : "待确认（点「重新检测」时检查，会弹授权）",
                withRoot ? (root ? 1 : 2) : 0));

        // 存储空间
        long freeGB = freeStorageGB();
        r.rows.add(new Row("可用存储", freeGB >= 0 ? freeGB + " GB" + (freeGB >= 3 ? "（够装 ✓）" : "（至少留 3 GB）") : "读取不到",
                freeGB >= 3 ? 1 : 2));

        // 内核版本
        String kern = System.getProperty("os.version");
        r.rows.add(new Row("内核版本", kern == null || kern.length() == 0 ? "未知" : kern, 0));

        int sdk = Build.VERSION.SDK_INT;

        if (!arm64) {
            r.verdictTitle = "✗ 不适合本系统";
            r.verdictBody = "这台手机不是 ARM64 架构，SXOS1 的 Windows 兼容层跑不起来，建议换一台近几年的安卓机。";
            r.score = 0;
        } else if (isTreble && ab && unlocked && sdk >= 29 && mem >= 3000) {
            r.verdictTitle = "✓ 可以刷完整系统（走底座）";
            r.verdictBody = "条件齐全：ARM64、支持 Treble、A/B 双分区、bootloader 已解锁、安卓 11 以上、内存够。\n"
                    + "可以装完整 GSI 底座 + SXOS1 系统层，开机就是金龙 + SXOS1 品牌 + Winlator。\n"
                    + "注意：刷底座会清空手机数据，先备份。";
            r.score = 2;
        } else {
            r.verdictTitle = "△ 建议只装系统层（158 MB 零风险）";
            r.verdictBody = "这台机有 " + (isTreble ? "" : "不满足 Treble ") + (ab ? "" : "单分区 ") + (unlocked ? "" : "BL 未解锁 ")
                    + (sdk >= 29 ? "" : "安卓版本偏低 ") + (mem >= 3000 ? "" : "内存偏小 ") + "\n"
                    + "别硬刷底座，容易刷废。直接装 158 MB 系统层：金龙开机画面、SXOS1 品牌名、内置 Winlator 一样都有，"
                    + "安卓系统还是原来的，卸载模块即还原。";
            r.score = 1;
        }
        return r;
    }

    /** 平台代号翻译成人能认的型号 */
    static String chipName(String code) {
        if (code == null) return "";
        String c = code.toLowerCase();
        // 高通骁龙
        if (c.startsWith("sm8750")) return "骁龙 8 Elite";
        if (c.startsWith("sm8650")) return "骁龙 8 Gen3";
        if (c.startsWith("sm8550")) return "骁龙 8 Gen2";
        if (c.startsWith("sm8475")) return "骁龙 8+ Gen1";
        if (c.startsWith("sm8450")) return "骁龙 8 Gen1";
        if (c.startsWith("sm8350")) return "骁龙 888";
        if (c.startsWith("sm8250")) return "骁龙 865";
        if (c.startsWith("sm8150")) return "骁龙 855";
        if (c.startsWith("sm7475") || c.startsWith("sm7450")) return "骁龙 7 系";
        if (c.startsWith("sm7350")) return "骁龙 7 Gen1";
        if (c.startsWith("sm7325")) return "骁龙 778G";
        if (c.startsWith("sm7250")) return "骁龙 765G";
        if (c.startsWith("sm7150")) return "骁龙 730";
        if (c.startsWith("sm7125")) return "骁龙 720G";
        if (c.startsWith("sm6375")) return "骁龙 695";
        if (c.startsWith("sm6225")) return "骁龙 680";
        if (c.startsWith("sm6115")) return "骁龙 662/665";
        if (c.startsWith("sm4350")) return "骁龙 480";
        if (c.startsWith("sdm845")) return "骁龙 845";
        if (c.startsWith("sdm710")) return "骁龙 710";
        if (c.startsWith("sdm660")) return "骁龙 660";
        if (c.startsWith("msm8998")) return "骁龙 835";
        // 联发科天玑 / Helio
        if (c.startsWith("mt6989")) return "天玑 9400";
        if (c.startsWith("mt6985")) return "天玑 9200";
        if (c.startsWith("mt6983")) return "天玑 9000";
        if (c.startsWith("mt6897")) return "天玑 8300";
        if (c.startsWith("mt6895")) return "天玑 8100";
        if (c.startsWith("mt6893")) return "天玑 1200";
        if (c.startsWith("mt6877")) return "天玑 900";
        if (c.startsWith("mt6835")) return "天玑 7025";
        if (c.startsWith("mt6833")) return "天玑 700";
        if (c.startsWith("mt6789")) return "天玑 1080";
        if (c.startsWith("mt6769")) return "Helio G85";
        if (c.startsWith("mt6768")) return "Helio G80/G85";
        if (c.startsWith("mt6765")) return "Helio P35/G35";
        // 麒麟 / 猎户座
        if (c.startsWith("kirin9000")) return "麒麟 9000";
        if (c.startsWith("kirin990")) return "麒麟 990";
        if (c.startsWith("kirin985")) return "麒麟 985";
        if (c.startsWith("kirin810")) return "麒麟 810";
        if (c.startsWith("exynos2200")) return "Exynos 2200";
        if (c.startsWith("exynos2100")) return "Exynos 2100";
        if (c.startsWith("exynos990")) return "Exynos 990";
        return "";
    }

    /** 可用存储 GB，读不到 -1 */
    static long freeStorageGB() {
        try {
            File f = new File("/data");
            long gb = f.getUsableSpace() / (1024L * 1024L * 1024L);
            return gb;
        } catch (Throwable t) {
            return -1;
        }
    }

    /** 各核最高主频取最大值，单位 GHz；读不到返回 0 */
    static double maxFreqGhz() {
        long best = 0;
        for (int i = 0; i < 16; i++) {
            BufferedReader br = null;
            try {
                br = new BufferedReader(new FileReader("/sys/devices/system/cpu/cpu" + i + "/cpufreq/cpuinfo_max_freq"));
                String s = br.readLine();
                if (s != null) {
                    long v = Long.parseLong(s.trim());
                    if (v > best) best = v;
                }
            } catch (Throwable ignore) {
                if (i > 0) break;
            } finally {
                try { if (br != null) br.close(); } catch (Throwable ignore) {}
            }
        }
        return best > 0 ? best / 1000000.0 : 0;
    }

    static String cap(String s) {
        if (s == null || s.length() == 0) return "";
        return Character.toUpperCase(s.charAt(0)) + s.substring(1);
    }
}
