#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
Convert-WorkBuddyJsonlToSession.py
================================
WorkBuddy 会话 JSONL -> 会话存档 原文 Markdown 存档转换器。

版本：1.11（2026-11-17：H 退出 Logan；SessionRoot 必须显式指向库外会话归档；
拒绝写入 H-会话层。2026-09-22：frontmatter 统一为 session-archive/1.0 Schema，与 Codex 转换器、
模板/会话存档.md、scripts/validate-session-frontmatter.py 三方对齐；废止 q10- 前缀与
type: AI会话存档，统一 type: session_archive）

对齐 Logan 标准：
  - A2055-会话管理标准 §2.3b（MUST-A10b/c/d）
  - SK118-会话管理-Skill 模块A4（WorkBuddy 来源适配）

机制（与 Codex 同构）：
  1. JSONL 原始备份先行：源 <thread_id>.jsonl 原样复制到 会话存档 对应日期目录（按会话起始日期）。
  2. 1:1 MD：一个 JSONL 只生成一份 MD，与原始 JSONL 同目录存放。
  3. 增量去重：cursor（last_byte_offset + content_hash）记录进度；同文件再次存档幂等，
     追加写入的新回合会被重新生成捕获，不会遗漏、不会重复。
  4. HTML 预览副本（按需，非默认）：与 MD 同名的自包含浅色主题 .html（无外部依赖），
     供 WorkBuddy 会话内预览面板查看——该面板仅渲染 HTML，不渲染 Markdown（见 A2055 MUST-A18）。
     默认只产出 MD（canonical）；仅当传入 -Html 时额外生成 .html，用于需要预览展示的场景。

信封映射（WorkBuddy 与 Codex 不同之处）：
  - 正文事件：type=="message" 且 role in (user, assistant)
  - 正文块：content 列表中 type in (input_text -> 用户, output_text -> 助手) 的 text
  - 时间戳：timestamp 为【毫秒】Unix 时间戳，必须先 //1000 再转 Asia/Shanghai
  - 无 turn_id：按事件原始顺序输出（不合并）
  - 系统注入：用户 text 内嵌 <system-reminder ...>...</system-reminder>，必须剥离
  - 技术块排除：reasoning / function_call / function_call_result / file-history-snapshot / ai-title 不进正文
  - 来源标记：WorkBuddy 信封无 originator 字段，转换器在 frontmatter 补 originator: WorkBuddy
  - frontmatter Schema：统一 session-archive/1.0（字段定义唯一来源＝模板/会话存档.md §0；
    校验器＝scripts/validate-session-frontmatter.py）

用法：
  python Convert-WorkBuddyJsonlToSession.py -ThreadId <uuid> [-WBHome ...] [-Workspace d-知识库-logan]
        [-SessionRoot ...] [-Keyword <关键词>] [-Incomplete] [-DryRun]

  -ThreadId    : WorkBuddy 会话 thread_id（即 JSONL 文件名去扩展名）
  -JsonlPath   : 直接指定源 JSONL（二选一）
  -WBHome      : WorkBuddy 根目录，默认 %USERPROFILE%/.workbuddy
  -Workspace   : 工作区编码目录名，默认 d-知识库-logan
  -SessionRoot     : 必填；Logan 库外会话归档根目录，不得指向 H-会话层
  -Keyword     : MD 文件名关键词（不传则由首条用户消息推导）
  -Incomplete  : 标记当前会话未结束（archive_complete: false）
  -DryRun      : 只读分析，不写任何文件（用于验证）
  -Html        : 额外生成同名自包含浅色主题 .html 预览副本（默认不生成，仅按需用于 WorkBuddy 预览面板等场景）

注意：本脚本只做转换，不触发"存档"双阶段事务；正式存档仍由主人"存档"指令经 SK118 调度。
"""

import argparse
import hashlib
import json
import os
import re
import shutil
import sys
from datetime import datetime, timezone, timedelta

BJ = timezone(timedelta(hours=8))  # Asia/Shanghai

# 脚本版本（写入 frontmatter 的 extractor 字段，用于解释同一 JSONL 在不同解析器版本下的产物差异）
SCRIPT_VERSION = "1.11"

# 技术块类型（不进入正文）
TECH_TYPES = {
    "reasoning",
    "function_call",
    "function_call_result",
    "file-history-snapshot",
    "ai-title",
}

SYSTEM_REMINDER_RE = re.compile(r"<system-reminder[^>]*>.*?</system-reminder>", re.S)

ILLEGAL_WIN = re.compile(r'[\\/:*?"<>|\r\n\t]+')


def sanitize_keyword(s: str, max_len: int = 16) -> str:
    s = (s or "").strip()
    s = ILLEGAL_WIN.sub("-", s)
    s = re.sub(r"\s+", "-", s)
    if not s:
        return "未命名"
    return s[:max_len].strip("-")


def extract_user_text(text: str) -> str:
    """用户消息：优先取 <user_query> 真实输入（WorkBuddy 把人类输入包在其中），
    再剥离外层 <system-reminder> 环境注入。避免把用户首轮真实输入误删。"""
    q = re.findall(r"<user_query[^>]*>(.*?)</user_query>", text, re.S)
    if q:
        inner = "\n".join(x.strip() for x in q if x.strip())
        if inner:
            return inner
    return SYSTEM_REMINDER_RE.sub("", text).strip()


def load_jsonl_messages(path: str):
    """读取 WorkBuddy JSONL，返回 (messages, tech_counts, tool_count)。

    messages: list of (role, dt_or_None, text)
    """
    messages = []
    tech_counts = {}
    tool_count = 0
    with open(path, "r", encoding="utf-8", errors="ignore") as f:
        for line in f:
            line = line.rstrip("\n")
            if not line.strip():
                continue
            try:
                o = json.loads(line)
            except Exception:
                continue
            t = o.get("type")
            ts = o.get("timestamp")
            dt = None
            if ts:
                try:
                    dt = datetime.fromtimestamp(int(ts) // 1000, BJ)
                except Exception:
                    dt = None
            if t == "message" and o.get("role") in ("user", "assistant"):
                role = o.get("role")
                c = o.get("content")
                text = ""
                if isinstance(c, str):
                    text = c
                elif isinstance(c, list):
                    for blk in c:
                        if isinstance(blk, dict) and blk.get("type") in (
                            "input_text",
                            "output_text",
                        ):
                            text += blk.get("text", "")
                if role == "user":
                    text = extract_user_text(text)
                else:
                    text = SYSTEM_REMINDER_RE.sub("", text).strip()
                if text:
                    messages.append((role, dt, text))
            else:
                if t in TECH_TYPES:
                    tech_counts[t] = tech_counts.get(t, 0) + 1
                    if t in ("function_call", "function_call_result"):
                        tool_count += 1
    return messages, tech_counts, tool_count


def build_body(messages):
    """按北京时间日期分节，生成可读对话正文。"""
    lines = []
    cur_date = None
    for role, dt, text in messages:
        if dt is None:
            date_str = "未知日期"
            time_str = "??:??:??"
        else:
            date_str = dt.strftime("%Y-%m-%d")
            time_str = dt.strftime("%H:%M:%S")
        if date_str != cur_date:
            lines.append(f"\n### {date_str}\n")
            cur_date = date_str
        who = "主人" if role == "user" else "湖哥的workbuddy"
        lines.append(f"#### [{time_str}] {who}\n")
        lines.append(text + "\n")
    return "\n".join(lines).strip() + "\n"


# ---------- HTML 预览副本（自包含浅色主题，无外部依赖，供 WorkBuddy 会话内预览面板查看） ----------

HTML_CSS = """
:root { color-scheme: light; }
* { box-sizing: border-box; }
body { margin: 0; padding: 24px; background: #ffffff; color: #1f2328;
       font-family: -apple-system, "Segoe UI", "Microsoft YaHei", Roboto, Helvetica, Arial, sans-serif;
       line-height: 1.6; font-size: 15px; }
.container { max-width: 920px; margin: 0 auto; }
.meta { background: #f6f8fa; border: 1px solid #d0d7de; border-radius: 8px;
        padding: 14px 18px; margin-bottom: 20px; }
.meta h1 { font-size: 18px; margin: 0 0 8px; color: #1f2328; }
.meta p { margin: 4px 0; font-size: 13px; color: #57606a; }
.meta b { color: #1f2328; }
.conv h3 { font-size: 16px; border-bottom: 1px solid #d0d7de; padding-bottom: 4px; margin-top: 28px; color: #1f2328; }
.msg { border-left: 3px solid #d0d7de; padding: 6px 14px; margin: 10px 0; background: #fafbfc; border-radius: 0 6px 6px 0; }
.msg.user { border-left-color: #0969da; }
.msg.assistant { border-left-color: #8250df; }
.msg .who { font-weight: 600; font-size: 13px; color: #1f2328; }
.msg .when { font-size: 12px; color: #57606a; margin-left: 8px; }
.msg .text { margin-top: 6px; white-space: pre-wrap; word-wrap: break-word; }
code { background: #eff1f3; border-radius: 4px; padding: 1px 5px; font-family: "SFMono-Regular", Consolas, "Liberation Mono", monospace; font-size: 13px; color: #cf222e; }
pre { background: #f6f8fa; border: 1px solid #d0d7de; border-radius: 6px; padding: 12px; overflow: auto; }
pre code { background: none; padding: 0; color: #1f2328; }
strong { color: #1f2328; }
em { color: #1f2328; }
"""


def _esc(s: str) -> str:
    return s.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;")


def _inline(s: str) -> str:
    s = re.sub(r"`([^`]+)`", r"<code>\1</code>", s)
    s = re.sub(r"\*\*([^*]+)\*\*", r"<strong>\1</strong>", s)
    s = re.sub(r"(?<!\*)\*([^*]+)\*(?!\*)", r"<em>\1</em>", s)
    return s


def build_html(messages, meta: dict) -> str:
    """生成自包含浅色主题 HTML 预览副本（与 .md 同名 .html）。"""
    parts = [
        "<!DOCTYPE html>", '<html lang="zh-CN">', "<head>",
        '<meta charset="utf-8">',
        '<meta name="viewport" content="width=device-width, initial-scale=1.0">',
        f"<title>{_esc(str(meta.get('title', '会话存档预览')))}</title>",
        "<style>" + HTML_CSS + "</style>", "</head>",
        '<body><div class="container">',
    ]
    parts.append('<div class="meta">')
    parts.append("<h1>会话存档预览</h1>")
    parts.append(f"<p><b>thread_id:</b> {_esc(str(meta.get('thread_id', '')))}</p>")
    parts.append(f"<p><b>来源:</b> {_esc(str(meta.get('originator', 'WorkBuddy')))} &nbsp; <b>归档日期:</b> {_esc(str(meta.get('archive_date', '')))}</p>")
    parts.append(f"<p><b>消息数:</b> {_esc(str(meta.get('message_count', '')))}（主人 {_esc(str(meta.get('user_count', '')))} / 助手 {_esc(str(meta.get('assistant_count', '')))}） &nbsp; <b>工具调用:</b> {_esc(str(meta.get('tool_call_count', '')))}</p>")
    parts.append("</div>")
    parts.append('<div class="conv">')
    cur_date = None
    for role, dt, text in messages:
        date_str = dt.strftime("%Y-%m-%d") if dt else "未知日期"
        time_str = dt.strftime("%H:%M:%S") if dt else "??:??:??"
        if date_str != cur_date:
            parts.append(f"<h3>{_esc(date_str)}</h3>")
            cur_date = date_str
        who = "主人" if role == "user" else "湖哥的workbuddy"
        cls = "user" if role == "user" else "assistant"
        parts.append(f'<div class="msg {cls}">')
        parts.append(f'<span class="who">{_esc(who)}</span><span class="when">[{_esc(time_str)}]</span>')
        parts.append(f'<div class="text">{_inline(_esc(text))}</div>')
        parts.append("</div>")
    parts.append("</div></div></body></html>")
    return "\n".join(parts)


def derive_keyword(messages):
    for role, dt, text in messages:
        if role == "user":
            # 取首句前若干字
            first_line = text.split("\n", 1)[0].strip()
            return sanitize_keyword(first_line[:16])
    return "未命名"


def load_cursor(cursor_path):
    if os.path.exists(cursor_path):
        try:
            with open(cursor_path, "r", encoding="utf-8") as f:
                return json.load(f)
        except Exception:
            return None
    return None


def save_cursor(cursor_path, data):
    os.makedirs(os.path.dirname(cursor_path), exist_ok=True)
    with open(cursor_path, "w", encoding="utf-8") as f:
        json.dump(data, f, ensure_ascii=False, indent=2)


def sha256_file(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(65536), b""):
            h.update(chunk)
    return h.hexdigest()


def main():
    ap = argparse.ArgumentParser(description="WorkBuddy JSONL -> 会话存档 转换器")
    ap.add_argument("-ThreadId", default=None)
    ap.add_argument("-JsonlPath", default=None)
    ap.add_argument("-WBHome", default=os.environ.get("USERPROFILE", "C:/Users/zhang") + "/.workbuddy")
    ap.add_argument("-Workspace", default="d-知识库-logan")
    ap.add_argument("-SessionRoot", required=True)
    ap.add_argument("-Keyword", default=None)
    ap.add_argument("-Incomplete", action="store_true")
    ap.add_argument("-DryRun", action="store_true")
    ap.add_argument("-Html", action="store_true", help="额外生成同名自包含浅色主题 .html 预览副本（默认不生成）")
    args = ap.parse_args()

    if re.search(r'(^|[\\/])H-会话层([\\/]|$)', args.SessionRoot):
        print("ERROR: H-会话层 is retired; -SessionRoot must point outside Logan", file=sys.stderr)
        sys.exit(2)

    # 定位源 JSONL
    if args.JsonlPath:
        src = args.JsonlPath
    elif args.ThreadId:
        src = os.path.join(args.WBHome, "projects", args.Workspace, args.ThreadId + ".jsonl")
    else:
        print("ERROR: 必须提供 -ThreadId 或 -JsonlPath", file=sys.stderr)
        sys.exit(2)

    if not os.path.exists(src):
        print(f"ERROR: 源 JSONL 不存在: {src}", file=sys.stderr)
        sys.exit(2)

    thread_id = args.ThreadId or os.path.splitext(os.path.basename(src))[0]
    size = os.path.getsize(src)
    content_hash = sha256_file(src)

    messages, tech_counts, tool_count = load_jsonl_messages(src)
    if not messages:
        print(f"WARN: {src} 无可抽取的正文消息（可能全为技术块），不生成 MD。", file=sys.stderr)
        # 仍备份原始 JSONL
    else:
        first_dt = next((dt for _, dt, _ in messages if dt), None)
        last_dt = next((dt for _, dt, _ in reversed(messages) if dt), None)
        date_dir = (first_dt or datetime.now(BJ)).strftime("%Y-%m-%d")

    # cursor
    cursor_dir = os.path.join(args.SessionRoot, "cursor-data")
    cursor_path = os.path.join(cursor_dir, f"{thread_id}.json")
    cursor = load_cursor(cursor_path)
    md_rel = cursor.get("md_path") if cursor else None

    # 幂等判定：尺寸与哈希均未变且 MD 已存在 -> 跳过
    if (
        cursor
        and cursor.get("last_byte_offset") == size
        and cursor.get("content_hash") == content_hash
        and md_rel
        and os.path.exists(os.path.join(args.SessionRoot, md_rel))
    ):
        print(f"[幂等] {thread_id} 无新增内容，跳过（last_byte_offset={size}）。")
        return

    keyword = args.Keyword or (derive_keyword(messages) if messages else "未命名")
    frozen_kw = cursor.get("keyword") if cursor else None
    if frozen_kw:
        keyword = frozen_kw  # 增量归档复用冻结名称（A2055 MUST-A08-4）

    keyword = re.sub(r"[\[\]@]+", "-", (keyword or "").strip()).strip("-") or "未命名"

    md_name = f"logan-workbuddy-{thread_id}-{keyword}.md"
    if messages:
        target_dir = os.path.join(args.SessionRoot, date_dir)
        md_path = os.path.join(target_dir, md_name)
        backup_jsonl = os.path.join(target_dir, os.path.basename(src))
    else:
        # 无正文也备份原始文件
        target_dir = os.path.join(args.SessionRoot, (first_dt or datetime.now(BJ)).strftime("%Y-%m-%d"))
        md_path = None
        backup_jsonl = os.path.join(target_dir, os.path.basename(src))

    if args.DryRun:
        print("== DRY-RUN（不写盘）==")
        print(f"源: {src}")
        print(f"thread_id: {thread_id}")
        print(f"大小: {size} B  hash: {content_hash[:12]}")
        print(f"日期目录: {target_dir}")
        print(f"MD 目标: {md_path}")
        print(f"JSONL 备份: {backup_jsonl}")
        print(f"正文消息: {len(messages)}  技术块: {tech_counts}  工具调用: {tool_count}")
        if messages:
            print(f"时间跨度: {messages[0][1]} -> {messages[-1][1]}")
            print(f"推导关键词: {keyword}")
            if args.Html:
                print(f"HTML预览: {os.path.splitext(md_path)[0] + '.html'}（同名自包含浅色主题，供会话内预览；需 -Html 启用）")
        return

    # 写盘
    os.makedirs(target_dir, exist_ok=True)

    # 1) 原始 JSONL 备份先行
    shutil.copy2(src, backup_jsonl)

    # 2) 子代理 JSONL 仅备份（不生成 MD）
    sub_dir = os.path.join(os.path.dirname(src), thread_id, "subagents")
    if os.path.isdir(sub_dir):
        for fn in os.listdir(sub_dir):
            if fn.endswith(".jsonl"):
                shutil.copy2(os.path.join(sub_dir, fn), os.path.join(target_dir, fn))

    # 3) 生成 MD
    if md_path:
        user_n = sum(1 for r, _, _ in messages if r == "user")
        asst_n = sum(1 for r, _, _ in messages if r == "assistant")
        archive_complete = "false" if args.Incomplete else "true"
        now_bj = datetime.now(BJ)
        now_min = now_bj.strftime("%Y-%m-%d %H:%M")
        now_sec = now_bj.strftime("%Y-%m-%d %H:%M:%S")
        front = [
            "---",
            f'title: "logan-workbuddy-{thread_id}-{keyword}"',
            f'id: "session-{date_dir}-{thread_id}"',
            "type: session_archive",
            "status: current",
            'version: "1.00"',
            f'created: "{now_min}"',
            f'updated: "{now_min}"',
            "creator: 湖哥的workbuddy",
            "commander: 主人",
            'parent_standard: "BZ134-会话管理标准"',
            'schema_version: "session-archive/1.0"',
            f'extractor: "Convert-WorkBuddyJsonlToSession.py v{SCRIPT_VERSION}"',
            'source: "workbuddy-jsonl"',
            'format: "WorkBuddy"',
            f"session_id: \"{thread_id}\"",
            f"source_thread_id: \"{thread_id}\"",
            'source_confidence: "verified-main-thread"',
            'originator: "WorkBuddy"',
            'ai_tool: "WorkBuddy"',
            f"source_jsonl_path: \"{backup_jsonl.replace(chr(92), '/')}\"",
            'message_timezone: "Asia/Shanghai"',
            f"archive_date: \"{date_dir}\"",
            f"message_count: {len(messages)}",
            f'archive_generated_at: "{now_sec}"',
            f"last_byte_offset: {size}",
            f"content_hash: \"{content_hash}\"",
            f"archive_complete: {archive_complete}",
            'scope: "external-session-archive"',
            f"user_count: {user_n}",
            f"assistant_count: {asst_n}",
            f"tool_call_count: {tool_count}",
            "---",
            "",
        ]
        body = build_body(messages)
        with open(md_path, "w", encoding="utf-8-sig") as f:  # utf-8-sig = BOM
            f.write("\n".join(front) + "\n" + body)

        # 3.1) 同名自包含浅色主题 HTML 预览副本（按需：-Html 启用；默认不生成，MD 为 canonical）
        if args.Html:
            html_path = os.path.splitext(md_path)[0] + ".html"
            meta = {
                "title": f"logan-workbuddy-{thread_id}-{keyword}",
                "thread_id": thread_id,
                "originator": "WorkBuddy",
                "archive_date": date_dir,
                "message_count": len(messages),
                "user_count": user_n,
                "assistant_count": asst_n,
                "tool_call_count": tool_count,
            }
            with open(html_path, "w", encoding="utf-8") as f:
                f.write(build_html(messages, meta))

    # 4) 更新 cursor
    rel_md = os.path.relpath(md_path, args.SessionRoot).replace("\\", "/") if md_path else None
    save_cursor(
        cursor_path,
        {
            "thread_id": thread_id,
            "source_jsonl_path": src,
            "last_byte_offset": size,
            "content_hash": content_hash,
            "keyword": keyword,
            "md_path": rel_md,
            "archive_date": date_dir,
            "updated_at": datetime.now(BJ).strftime("%Y-%m-%d %H:%M:%S"),
        },
    )

    print(f"[完成] thread_id={thread_id}")
    print(f"  MD: {md_path}")
    print(f"  备份: {backup_jsonl}")
    if md_path and args.Html:
        print(f"  HTML预览: {os.path.splitext(md_path)[0]}.html")
    print(f"  正文消息: {len(messages)} (主人 {user_n} / 助手 {asst_n})  工具调用: {tool_count}")


if __name__ == "__main__":
    main()
