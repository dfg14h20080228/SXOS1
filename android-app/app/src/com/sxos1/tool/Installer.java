package com.sxos1.tool;

import android.content.Context;
import android.os.Build;
import android.os.Environment;

import java.io.BufferedReader;
import java.io.File;
import java.io.FileOutputStream;
import java.io.InputStream;
import java.io.InputStreamReader;
import java.io.RandomAccessFile;
import java.net.HttpURLConnection;
import java.net.URL;

import org.json.JSONObject;

/** 安装执行：root 检测、模块下载（断点续传）、magisk 装/卸模块 */
public class Installer {

    /** 完整版（158 MB，含 Winlator）：GitHub 官方发布为主源，短链为备用源 */
    public static final String MODULE_URL = "https://github.com/dfg14h20080228/SXOS1/releases/latest/download/SXOS1-full-module.zip";
    public static final String MODULE_URL_BACKUP = "https://aka.doubaocdn.com/s/5ZVFLN90wa";
    /** 精简版（8 MB，只有金龙开机 + 品牌名） */
    public static final String MODULE_URL_LITE = "https://github.com/dfg14h20080228/SXOS1/releases/latest/download/SXOS1-lite-module.zip";
    public static final String MODULE_URL_LITE_BACKUP = "https://aka.doubaocdn.com/s/vswMlHGNYV";
    /** 固定更新源（豆包应用页，链接不变，后台可改内容） */
    public static final String UPDATE_URL = "https://4mjk1jfnym62a.doubao.link/app/app_17m9hkv3e0t/";
    public static final String WINLATOR_URL = "https://github.com/brunodev85/winlator/releases/download/v11.3.0/Winlator_11.3.apk";
    public static final String WINLATOR_URL_BACKUP = "https://gh-proxy.com/https://github.com/brunodev85/winlator/releases/download/v11.3.0/Winlator_11.3.apk";
    /** 更新检查备用源：GitHub 最新发布（主源页面挂掉时用） */
    public static final String GITHUB_API_LATEST = "https://api.github.com/repos/dfg14h20080228/SXOS1/releases/latest";
    /** 电脑版镜像（x86 内核 ISO），跟着最新发布走 */
    public static final String ISO_URL = "https://github.com/dfg14h20080228/SXOS1/releases/latest/download/SXOS1.iso";
    // 手机跑电脑版（Termux + QEMU 启动 SXOS1.iso，不用 root）
    public static final String PHONE_PC_URL = "https://github.com/dfg14h20080228/SXOS1/releases/latest/download/SXOS1-phone-pc.zip";
    public static final String TERMUX_URL = "https://github.com/termux/termux-app/releases/latest";
    /** 完整系统镜像（Android 12 arm64 GSI，内置 Winlator + 电脑系统 ISO） */
    public static final String SYSTEM_IMG_URL = "https://github.com/dfg14h20080228/SXOS1/releases/latest/download/SXOS1-system-arm64.img.xz";
    public static final String PKG_URL = "https://aka.doubaocdn.com/s/1PctytHPg4";
    public static final String MODULE_ID = "sxos1system";

    /** 内置资产：APK 自己带着系统层和电脑系统，断网也能装 */
    public static final String ASSET_MODULE = "SXOS1-full-module.zip";
    public static final String ASSET_ISO = "SXOS1.iso";
    public static final String ASSET_PHONE_PC = "run-sxos1.sh";

    /** 下载取消标记 */
    public static volatile boolean cancelled = false;

    /** su 命令超时：授权框一直不点是常见情况，不能无限挂着 */
    private static final int SU_TIMEOUT_MS = 25000;
    /** 装模块/刷写类命令给更长时间 */
    private static final int SU_LONG_TIMEOUT_MS = 180000;

    /** 执行 su 命令，返回 {成功?, 输出}；stderr 合并进输出，带超时保护 */
    public static Object[] runSu(String cmd) {
        return runSu(cmd, SU_TIMEOUT_MS);
    }

    public static Object[] runSu(String cmd, int timeoutMs) {
        Process p = null;
        final StringBuilder sb = new StringBuilder();
        Thread reader = null;
        try {
            p = Runtime.getRuntime().exec(new String[]{"su", "-c", cmd});
            p.getOutputStream().close();          // 不占 stdin，避免 su 等输入卡死
            final Process fp = p;
            reader = new Thread(new Runnable() {
                public void run() {
                    BufferedReader br = null;
                    try {
                        br = new BufferedReader(new InputStreamReader(fp.getInputStream()));
                        String line;
                        while ((line = br.readLine()) != null) sb.append(line).append("\n");
                    } catch (Throwable ignore) {
                    } finally {
                        try { if (br != null) br.close(); } catch (Throwable ignore) {}
                    }
                }
            });
            reader.setDaemon(true);
            reader.start();

            boolean exited = false;
            long end = System.currentTimeMillis() + timeoutMs;
            while (true) {
                try {
                    p.exitValue();
                    exited = true;
                    break;
                } catch (IllegalThreadStateException e) {
                    if (System.currentTimeMillis() > end) break;
                    try { Thread.sleep(50); } catch (Throwable ignore) {}
                }
            }
            if (!exited) {
                try { p.destroy(); } catch (Throwable ignore) {}
                return new Object[]{Boolean.FALSE, "su 超时（" + (timeoutMs / 1000) + "s）：可能没在手机上点允许 root\n" + sb.toString()};
            }
            try { reader.join(1500); } catch (Throwable ignore) {}
            return new Object[]{Boolean.TRUE, sb.toString()};
        } catch (Throwable t) {
            return new Object[]{Boolean.FALSE, String.valueOf(t.getMessage())};
        } finally {
            try { if (p != null) p.destroy(); } catch (Throwable ignore) {}
        }
    }


    /** 内置资产大小（字节），不存在返回 -1 */
    public static long assetSize(Context ctx, String name) {
        InputStream in = null;
        try {
            in = ctx.getAssets().open(name);
            return in.available();
        } catch (Throwable t) {
            return -1;
        } finally {
            try { if (in != null) in.close(); } catch (Throwable ignore) {}
        }
    }

    /** 把 APK 内置的资产解到目标文件（不联网），返回解出的文件 */
    public static File copyAsset(Context ctx, String name, File dest, Progress cb) throws Exception {
        File parent = dest.getParentFile();
        if (parent != null && !parent.exists()) parent.mkdirs();
        long total = assetSize(ctx, name);
        InputStream in = null;
        FileOutputStream fo = null;
        try {
            in = ctx.getAssets().open(name);
            fo = new FileOutputStream(dest);
            byte[] buf = new byte[65536];
            long done = 0;
            int n;
            while ((n = in.read(buf)) > 0) {
                fo.write(buf, 0, n);
                done += n;
                if (cb != null) cb.onProgress(total > 0 ? (int) (done * 100 / total) : -1, done, total);
            }
            fo.flush();
        } finally {
            try { if (fo != null) fo.close(); } catch (Throwable ignore) {}
            try { if (in != null) in.close(); } catch (Throwable ignore) {}
        }
        if (dest.length() < 1024) throw new Exception("解出的文件过小，安装包可能不完整");
        return dest;
    }

    public static class UpdateInfo {
        public int code;
        public String name = "", url = "", note = "", size = "";
    }

    public static String httpGet(String urlStr) throws Exception {
        HttpURLConnection c = (HttpURLConnection) new URL(urlStr).openConnection();
        c.setConnectTimeout(15000);
        c.setReadTimeout(20000);
        c.setInstanceFollowRedirects(true);
        c.setRequestProperty("User-Agent", "Mozilla/5.0 (Linux; Android 13) SXOS1Tool/1.5");
        BufferedReader br = null;
        try {
            br = new BufferedReader(new InputStreamReader(c.getInputStream(), "UTF-8"));
            StringBuilder sb = new StringBuilder();
            String line;
            while ((line = br.readLine()) != null) sb.append(line).append("\n");
            return sb.toString();
        } finally {
            try { if (br != null) br.close(); } catch (Throwable ignore) {}
            try { c.disconnect(); } catch (Throwable ignore) {}
        }
    }

    /** 读取线上最新版本信息 */
    public static UpdateInfo checkUpdate() throws Exception {
        String html = httpGet(UPDATE_URL);
        int i = html.indexOf("SXOS1_VER:");
        if (i < 0) throw new Exception("更新源里没找到版本标记");
        int st = html.indexOf("{", i);
        int en = html.indexOf("}", st);
        if (st < 0 || en < 0) throw new Exception("更新源格式异常");
        JSONObject o = new JSONObject(html.substring(st, en + 1));
        UpdateInfo u = new UpdateInfo();
        u.code = o.optInt("code", 0);
        u.name = o.optString("name", "");
        u.url = o.optString("url", "");
        u.note = o.optString("note", "");
        u.size = o.optString("size", "");
        return u;
    }

    /** 有网吗（不区分 WiFi/移动数据） */
    public static boolean netOk(Context ctx) {
        try {
            android.net.ConnectivityManager cm =
                    (android.net.ConnectivityManager) ctx.getSystemService(Context.CONNECTIVITY_SERVICE);
            if (cm == null) return true;
            android.net.NetworkInfo ni = cm.getActiveNetworkInfo();
            return ni != null && ni.isConnected();
        } catch (Throwable t) {
            return true;                       // 读不到就别拦人
        }
    }

    /** 目录所在分区剩余空间（MB） */
    public static long freeMb(File dir) {
        try {
            while (dir != null && !dir.exists()) dir = dir.getParentFile();
            return dir == null ? -1 : dir.getUsableSpace() / (1024L * 1024L);
        } catch (Throwable t) {
            return -1;
        }
    }

    /** 校验下载下来的 APK：必须是本 App 的包，且版本号比当前高 */
    public static String verifyApk(Context ctx, File apk, int myCode) {
        try {
            android.content.pm.PackageInfo pi = ctx.getPackageManager()
                    .getPackageArchiveInfo(apk.getAbsolutePath(), 0);
            if (pi == null) return "文件不是有效的 APK（可能下到的是网页或半截包）";
            if (!ctx.getPackageName().equals(pi.packageName)) return "包名不对（" + pi.packageName + "），不是 SXOS1 安装助手";
            if (pi.versionCode <= myCode) return "版本号没变（v" + pi.versionName + "），可能还是旧包";
            return "";
        } catch (Throwable t) {
            return "APK 解析失败：" + t.getMessage();
        }
    }

    /** 备用更新源：读 GitHub 最新发布的 tag */
    public static UpdateInfo checkUpdateGitHub() throws Exception {
        String json = httpGet(GITHUB_API_LATEST);
        JSONObject o = new JSONObject(json);
        String tag = o.optString("tag_name", "").trim();
        if (tag.length() == 0) throw new Exception("GitHub 没返回版本号");
        String name = tag.startsWith("v") ? tag.substring(1) : tag;
        String code = name.replace(".", "");
        if (code.length() > 4) code = code.substring(0, 4);
        UpdateInfo u = new UpdateInfo();
        try { u.code = Integer.parseInt(code); } catch (Throwable t) { u.code = 0; }
        u.name = name;
        String assets = o.optString("assets_url", "");
        u.url = "https://github.com/dfg14h20080228/SXOS1/releases/download/" + tag + "/SXOS1.apk";
        u.note = "（备用源 GitHub）" + (assets.length() > 0 ? "从官方发布下载" : "");
        u.size = "";
        return u;
    }

    public static boolean hasMagisk() {
        Object[] r = runSu("if command -v magisk >/dev/null 2>&1; then echo OK; "
                + "elif [ -x /data/adb/magisk/magisk ]; then echo OK; "
                + "elif [ -d /data/adb/modules ]; then echo HALF; "
                + "else echo NO; fi");
        String out = (String) r[1];
        if (out == null) return false;
        return out.contains("OK") || out.contains("HALF");
    }

    /** magisk 可执行文件路径，找不到返回空串 */
    public static String magiskBin() {
        Object[] r = runSu("if command -v magisk >/dev/null 2>&1; then command -v magisk; "
                + "elif [ -x /data/adb/magisk/magisk ]; then echo /data/adb/magisk/magisk; "
                + "elif [ -x /debug_ramdisk/magisk ]; then echo /debug_ramdisk/magisk; fi");
        String out = (String) r[1];
        if (out == null) return "";
        for (String line : out.split("\n")) {
            String s = line.trim();
            if (s.startsWith("/")) return s;
        }
        return "";
    }

    /** 是否 ARM64（装模块前的防砖检查） */
    public static boolean isArm64() {
        if (Build.SUPPORTED_ABIS == null) return false;
        for (String a : Build.SUPPORTED_ABIS) if ("arm64-v8a".equals(a)) return true;
        return false;
    }

    /** 已装模块的版本信息，没装返回空串 */
    public static String installedVersion() {
        Object[] r = runSu("cat /data/adb/modules/" + MODULE_ID + "/module.prop 2>/dev/null | grep -E '^(name|version)=' ");
        String out = (String) r[1];
        if (out == null || out.trim().length() == 0) return "";
        String name = "", ver = "";
        for (String line : out.split("\n")) {
            if (line.startsWith("name=")) name = line.substring(5).trim();
            if (line.startsWith("version=")) ver = line.substring(8).trim();
        }
        if (name.length() == 0 && ver.length() == 0) return "";
        return (name.length() > 0 ? name : MODULE_ID) + (ver.length() > 0 ? " " + ver : "");
    }

    /** 模块是否已装（查 /data/adb/modules 与 modules_update） */
    public static boolean moduleInstalled() {
        Object[] r = runSu("ls -d /data/adb/modules/" + MODULE_ID + " /data/adb/modules_update/" + MODULE_ID + " 2>/dev/null");
        return ((String) r[1]).contains(MODULE_ID);
    }

    public interface Progress {
        void onProgress(int percent, long done, long total);
        void onLog(String msg);
    }

    public static File targetFile(Context ctx, String name) {
        File dir = ctx.getExternalFilesDir("dl");
        if (dir == null) dir = new File(Environment.getExternalStorageDirectory(), "SXOS1");
        if (!dir.exists()) dir.mkdirs();
        return new File(dir, name);
    }

    /** 判断是不是完整的 zip（PK 头） */
    public static boolean isZip(File f) {
        if (f == null || !f.exists() || f.length() < 1024) return false;
        RandomAccessFile raf = null;
        try {
            raf = new RandomAccessFile(f, "r");
            byte[] h = new byte[4];
            raf.readFully(h);
            return h[0] == 'P' && h[1] == 'K' && (h[2] == 3 || h[2] == 5 || h[2] == 7);
        } catch (Throwable t) {
            return false;
        } finally {
            try { if (raf != null) raf.close(); } catch (Throwable ignore) {}
        }
    }

    /** 断点续传下载 */
    public static void downloadResume(String urlStr, File dest, Progress cb) throws Exception {
        long existing = (dest.exists() ? dest.length() : 0);
        HttpURLConnection c = (HttpURLConnection) new URL(urlStr).openConnection();
        c.setConnectTimeout(20000);
        c.setReadTimeout(60000);
        c.setInstanceFollowRedirects(true);
        c.setRequestProperty("User-Agent", "Mozilla/5.0 (Linux; Android 13) SXOS1Tool/1.8");
        c.setRequestProperty("Accept-Encoding", "identity");
        if (existing > 0) c.setRequestProperty("Range", "bytes=" + existing + "-");

        int code = c.getResponseCode();
        long total;
        if (code == 206) {
            long rangeTotal = parseContentRangeTotal(c.getHeaderField("Content-Range"));
            long len = c.getContentLength();
            total = rangeTotal > 0 ? rangeTotal : existing + len;
        } else if (code == 200) {
            existing = 0;                  // 服务器不支持续传，从头来
            total = c.getContentLength();
        } else {
            try { c.disconnect(); } catch (Throwable ignore) {}
            throw new Exception("HTTP " + code);
        }

        InputStream in = c.getInputStream();
        if (in == null) throw new Exception("没有响应内容");
        RandomAccessFile raf = new RandomAccessFile(dest, "rw");
        if (existing == 0) raf.setLength(0);   // 从头下时先清掉旧文件尾部，避免残留脏数据
        raf.seek(existing);
        byte[] buf = new byte[65536];
        long done = existing;
        int n, last = -2;
        try {
            while ((n = in.read(buf)) > 0) {
                if (cancelled) throw new Exception("已取消");
                raf.write(buf, 0, n);
                done += n;
                int pct = total > 0 ? (int) (done * 100 / total) : -1;
                if (pct != last) { last = pct; if (cb != null) cb.onProgress(pct, done, total); }
            }
        } finally {
            try { in.close(); } catch (Throwable ignore) {}
            try { raf.close(); } catch (Throwable ignore) {}
            try { c.disconnect(); } catch (Throwable ignore) {}
        }
        if (total > 0 && done != total) {
            throw new Exception("没下完（" + done + "/" + total + "），重试会从断点继续");
        }
        if (total <= 0 && done < 1024 * 512) throw new Exception("下载内容异常（" + done + " 字节）");
    }

    /** 从 Content-Range: bytes 100-999/1000 里取总长 */
    static long parseContentRangeTotal(String v) {
        if (v == null) return -1;
        int slash = v.lastIndexOf('/');
        if (slash < 0) return -1;
        try {
            return Long.parseLong(v.substring(slash + 1).trim());
        } catch (Throwable t) {
            return -1;
        }
    }

    /** 是否完整的 zip：头尾都要对（尾部 EOCD 才能证明没被截断） */
    public static boolean isZipComplete(File f) {
        if (!isZip(f)) return false;
        RandomAccessFile raf = null;
        try {
            long len = f.length();
            int tail = (int) Math.min(len, 66000);
            byte[] b = new byte[tail];
            raf = new RandomAccessFile(f, "r");
            raf.seek(len - tail);
            raf.readFully(b);
            for (int i = tail - 22; i >= 0; i--) {
                if (b[i] == 'P' && b[i + 1] == 'K' && b[i + 2] == 5 && b[i + 3] == 6) return true;
            }
            return false;
        } catch (Throwable t) {
            return false;
        } finally {
            try { if (raf != null) raf.close(); } catch (Throwable ignore) {}
        }
    }

    /** 主源失败自动切备用源（GitHub 打不开时走短链） */
    public static void downloadFallback(String primary, String backup, File dest, Progress cb) throws Exception {
        try {
            downloadResume(primary, dest, cb);
        } catch (Exception e) {
            if (cancelled) throw e;
            if (backup == null || backup.length() == 0) throw e;
            if (cb != null) cb.onLog("主源没通（" + e.getMessage() + "），自动切备用源");
            cancelled = false;
            downloadResume(backup, dest, cb);
        }
    }

    /** 老接口保留 */
    public static boolean download(String urlStr, File dest, Progress cb) throws Exception {
        downloadResume(urlStr, dest, cb);
        return dest.length() > 1024;
    }

    public static String installModule(File zip) {
        String path = zip.getAbsolutePath();
        String bin = magiskBin();
        String cmd1 = (bin.length() > 0 ? bin : "magisk") + " --install-module '" + path + "' 2>&1";
        Object[] r = runSu(cmd1, SU_LONG_TIMEOUT_MS);
        String out = (String) r[1];
        if (moduleInstalled()) return out.length() == 0 ? "OK" : out;
        // 兜底：先拷到 /data/local/tmp 再装（app 私有目录 magisk 有时读不到）
        Object[] r2 = runSu("cp '" + path + "' /data/local/tmp/sxos1.zip && "
                + (bin.length() > 0 ? bin : "magisk") + " --install-module /data/local/tmp/sxos1.zip 2>&1", SU_LONG_TIMEOUT_MS);
        String o2 = (String) r2[1];
        if (o2 != null && o2.length() > 0) return o2;
        return out.length() == 0 ? "命令无输出（可能未授权 root）" : out;
    }

    /** 卸载：标记 remove，Magisk 下次启动移出模块 */
    public static Object[] removeModule() {
        String cmd = "if [ -d /data/adb/modules/" + MODULE_ID + " ]; then touch /data/adb/modules/" + MODULE_ID + "/remove && echo MARKED; "
                + "elif [ -d /data/adb/modules_update/" + MODULE_ID + " ]; then rm -rf /data/adb/modules_update/" + MODULE_ID + " && echo REMOVED; "
                + "else echo NOT_FOUND; fi";
        return runSu(cmd);
    }

    public static String reboot() {
        Object[] r = runSu("reboot");
        return (String) r[1];
    }
}
