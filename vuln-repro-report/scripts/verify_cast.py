#!/usr/bin/env python3
"""verify_cast.py — 机械校验 asciinema cast (v2) 是否包含关键证据字符串。

用法:
    python3 verify_cast.py <cast文件> -k "关键词1" -k "关键词2" ...

关键词表应当来自 PoC 各阶段的判读断言（攻击者身份、组件版本、
root 属主、uid=0、服务端日志行等）。退出码 = 未命中数量（>0 即校验未过）。

说明: 真实终端输出流中会混入 shell-integration 的 OSC 标记
（如 \\x1b]3008;...\\x1b\\\\）与 CSI 控制序列，它们会把一段连续文本
从中间切开，导致纯文本 grep 误报缺失。因此每个关键词做两级匹配：
先按原始帧匹配，未命中再剥离 OSC/CSI 后匹配；两级都未命中才算 MISS。
"""
import json
import re
import sys


def load_frames(path):
    """返回 (header, 原始输出文本, 时长秒)。非 'o' 事件跳过。"""
    outputs = []
    header = {}
    last_t = 0.0
    with open(path, encoding="utf-8", errors="replace") as f:
        first = f.readline()
        if first.strip():
            header = json.loads(first)
        for line in f:
            line = line.strip()
            if not line:
                continue
            try:
                t, ev, data = json.loads(line)
            except ValueError:
                continue
            last_t = max(last_t, t)
            if ev == "o":
                outputs.append(data)
    return header, "".join(outputs), last_t


def strip_escapes(s):
    s = re.sub(r"\x1b\][^\x07\x1b]*(\x07|\x1b\\)", "", s)   # OSC ... (BEL 或 ST)
    s = re.sub(r"\x1b\[[0-9;?]*[a-zA-Z]", "", s)            # CSI 序列
    return s.replace("\r\n", "\n").replace("\r", "")


def main():
    if len(sys.argv) < 3:
        print(__doc__)
        return 2
    cast = sys.argv[1]
    args = sys.argv[2:]
    kws = [args[i + 1] for i in range(len(args) - 1) if args[i] == "-k"]
    if not kws:
        print("no keywords given (use -k <keyword>)", file=sys.stderr)
        return 2

    header, raw, duration = load_frames(cast)
    clean = strip_escapes(raw)

    misses = 0
    for kw in kws:
        if kw in raw or kw in clean:
            print(f"OK   {kw}")
        else:
            print(f"MISS {kw}")
            misses += 1
    print(f"--- {cast}: duration={duration:.1f}s chars={len(clean)} "
          f"term={header.get('width')}x{header.get('height')}")
    print(f"--- {len(kws) - misses}/{len(kws)} keywords matched")
    return misses


if __name__ == "__main__":
    sys.exit(main())
