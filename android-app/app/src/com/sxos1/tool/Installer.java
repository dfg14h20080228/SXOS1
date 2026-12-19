package com.sxos1.tool;

import android.content.Context;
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

    public static final String MODULE_URL = "https://aka.doubaocdn.com/s/5ZVFLN90wa";
    public static final String MODULE_URL_LITE = "https://aka.doubaocdn.com/s/vswMlHGNYV";
    /** 固定更新源（豆包应用页，链接不变，后台可改内容） */
    public static final String UPDATE_URL = "https://4mjk1jfnym62a.doubao.link/app/app_17m9hkv3e0t/";
    public static final String WINLATOR_URL = "https://gh-proxy.com/https://github.com/brunodev85/winlator/releases/download/v11.3.0/Winlator_11.3.apk";
    public static final String PKG_URL = "https://aka.doubaocdn.com/s/1PctytHPg4";
    public static final String MODULE_ID = "sxos1system";

    /** 下载取消标记 */
    public static volatile boolean cancelled = false;

    /** 执行 su 命令，返回 {成功?, 输出} */
    public static Object[] runSu(String cmd) {
        Process p = null;
        BufferedReader br = null, eb = null;
        try {
            p = Runtime.getRuntime().exec(new String[]{"su", "-c", cmd});
            StringBuilder sb = new StringBuilder();
            br = new BufferedReader(new InputStreamReader(p.getInputStream()));
            String line;
            while ((line = br.readLine()) != null) sb.append(line).append("\n");
            eb = new BufferedReader(new InputStreamReader(p.getErrorStream()));
            while ((line = eb.readLine()) != null) sb.append(line).append("\n");
            p.waitFor();
            return new Object[]{Boolean.TRUE, sb.toString()};
        } catch (Throwable t) {
            return new Object[]{Boolean.FALSE, String.valueOf(t.getMessage())};
        } finally {
            try { if (br != null) br.close(); } catch (Throwable ignore) {}
            try { if (eb != null) eb.close(); } catch (Throwable ignore) {}
            try { if (p != null) p.destroy(); } catch (Throwable ignore) {}
        }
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

    public static boolean hasMagisk() {
        Object[] r = runSu("command -v magisk || ls /data/adb/magisk/magisk");
        return ((Boolean) r[0]) && ((String) r[1]).length() > 3 && !((String) r[1]).contains("not found");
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
        long existing = dest.exists() ? dest.length() : 0;
        HttpURLConnection c = (HttpURLConnection) new URL(urlStr).openConnection();
        c.setConnectTimeout(20000);
        c.setReadTimeout(60000);
        c.setInstanceFollowRedirects(true);
        c.setRequestProperty("User-Agent", "Mozilla/5.0 (Linux; Android 13) SXOS1Tool/1.3");
        if (existing > 0) c.setRequestProperty("Range", "bytes=" + existing + "-");

        int code = c.getResponseCode();
        long total;
        if (code == 206) {
            total = existing + c.getContentLength();
        } else if (code == 200) {
            existing = 0;                  // 服务器不支持续传，从头来
            total = c.getContentLength();
        } else {
            throw new Exception("HTTP " + code);
        }

        InputStream in = c.getInputStream();
        RandomAccessFile raf = new RandomAccessFile(dest, "rw");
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
        if (total > 0 && dest.length() < total - 1024 * 512) throw new Exception("没下完（" + dest.length() + "/" + total + "）");
    }

    /** 老接口保留 */
    public static boolean download(String urlStr, File dest, Progress cb) throws Exception {
        downloadResume(urlStr, dest, cb);
        return dest.length() > 1024;
    }

    public static String installModule(File zip) {
        String path = zip.getAbsolutePath();
        Object[] r = runSu("magisk --install-module '" + path + "' 2>&1");
        String out = (String) r[1];
        if (!((Boolean) r[0]) || out.length() == 0 || out.contains("not found")) {
            Object[] r2 = runSu("cp '" + path + "' /data/local/tmp/sxos1.zip && magisk --install-module /data/local/tmp/sxos1.zip 2>&1");
            String o2 = (String) r2[1];
            if (o2.length() > 0) return o2;
            return out.length() == 0 ? "命令无输出（可能未授权 root）" : out;
        }
        return out;
    }

    /** 卸载：标记 remove，Magisk 下次启动移出模块 */
    public static Object[] removeModule() {
        String cmd = "if [ -d /data/adb/modules/" + MODULE_ID + " ]; then touch /data/adb/modules/" + MODULE_ID + "/remove && echo MARKED; "
                + "elif [ -d /data/adb/modules_update/" + MODULE_ID + " ]; then rm -rf /data/adb/modules_update/" + MODULE_ID + " && echo REMOVED; "
                + "else echo NOT_FOUND; fi";
        Object[] r = runSu(cmd);
        if (((String) r[1]).contains("MARKED") || ((String) r[1]).contains("REMOVED")) {
            // 标记成功后直接重启让它生效
            runSu("reboot");
        }
        return r;
    }

    public static String reboot() {
        Object[] r = runSu("reboot");
        return (String) r[1];
    }
}
