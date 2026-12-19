#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""把要显示的中文/数字预渲染成点阵字模，输出 C 头文件 glyphs.h。
   内核里没有字体引擎，所有字都得在构建时烘成位图。"""
import io
import os
from PIL import Image, ImageDraw, ImageFont

FONT = "/usr/share/fonts/opentype/noto/NotoSansCJK-Regular.ttc"
if not os.path.exists(FONT):
    for cand in ("/usr/share/fonts/opentype/noto/NotoSansCJK-DemiLight.ttc",
                 "/usr/share/fonts/truetype/arphic/uming.ttc"):
        if os.path.exists(cand):
            FONT = cand
            break

CORPUS = (
    "0123456789:.*#- "
    "电话短信相机相册音乐浏览器地图设置备忘录时钟计算器文件"
    "无线网络蓝牙显示与亮度声音与触感电池关于本机"
    "中国移动中国联通余额不足提醒已连接返回主页最近搜索上滑解锁模块正在加载请稍候"
    "请输入号码删除通话记录联系人月日星期六星期日一二三四五"
    "连接状态存储空间通用隐私安全系统更新版本"
    "Android手机系统正在启动加载中请稍候"
    "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz"
    "骁龙天玑架构芯片平台核心适配高通联发科安卓苹果电脑三生态兼容"
)

SIZES = [(20, CORPUS), (34, CORPUS), (88, "0123456789:-")]


def corpus_from_source():
    """把 kernel.c 里所有字符串字面量里的汉字也烘进字模。
    以前字表是手写死的，新加一句中文界面就会出现“缺字只画出半个词”的怪现象。"""
    import re, os
    path = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "src", "kernel.c")
    try:
        txt = io.open(path, encoding="utf-8").read()
    except Exception:
        return CORPUS
    chars = set(CORPUS)
    for m in re.finditer(r'"((?:[^"\\]|\\.)*)"', txt):
        for ch in m.group(1):
            if ord(ch) >= 0x20 and ch != "\\":
                chars.add(ch)
    return "".join(sorted(chars))


def render(ch, size):
    f = ImageFont.truetype(FONT, size)
    # 先量尺寸
    box = f.getbbox(ch)
    w = max(1, box[2] - box[0])
    h = max(1, box[3] - box[1])
    img = Image.new("L", (w + 4, h + 4), 0)
    d = ImageDraw.Draw(img)
    d.text((2 - box[0], 2 - box[1]), ch, font=f, fill=255)
    adv = int(f.getlength(ch) + 0.5)
    data = img.tobytes()
    return w + 4, h + 4, adv, data


def cbytes(b):
    return ",".join(str(x) for x in b)


def main():
    out = ["// 自动生成，勿手改（tools/genfont.py）", "#ifndef GLYPHS_H", "#define GLYPHS_H", ""]
    out.append("typedef struct { unsigned int cp; int w, h, adv; const unsigned char *data; } Glyph;")
    out.append("")
    src_corpus = corpus_from_source()
    sizes = [(sz, (src_corpus if sz != 88 else c)) for sz, c in SIZES]
    for si, (size, corpus) in enumerate(sizes):
        chars = []
        seen = set()
        for ch in corpus:
            if ch not in seen:
                seen.add(ch)
                chars.append(ch)
        items = []
        for i, ch in enumerate(chars):
            w, h, adv, data = render(ch, size)
            name = "g%d_%d" % (size, i)
            out.append("static const unsigned char %s[%d] = {%s};" % (name, len(data), cbytes(data)))
            items.append((ord(ch), w, h, adv, name))
        out.append("static const Glyph F%d[%d] = {" % (size, len(items)))
        for cp, w, h, adv, name in items:
            out.append("  {%d,%d,%d,%d,%s}," % (cp, w, h, adv, name))
        out.append("};")
        out.append("static const int F%d_n = %d;" % (size, len(items)))
        out.append("")
    out.append("#endif")
    path = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "src", "glyphs.h")
    open(path, "w", encoding="utf-8").write("\n".join(out) + "\n")
    print("wrote", path, os.path.getsize(path), "bytes")


if __name__ == "__main__":
    main()
