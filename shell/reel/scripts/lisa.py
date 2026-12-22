#!/usr/bin/env python3
"""Chat helper for the Lisa panel (LisaPanel.qml).

Reads one JSON request on stdin:
    {"model": "...", "messages": [{"role": "user"|"assistant"|"tool", "content": "...", "tool": "..."}]}
and prints JSON lines on stdout while it works:
    {"t": "token", "v": "..."}                        streamed answer text
    {"t": "tool", "tool": "read_file", "arg": "~/x"}  the model is using a tool
    {"t": "tool_result", "tool": "...", "ok": true, "summary": "120 lines"}
    {"t": "msg", "msg": {...}}                        a finished message for the history
    {"t": "done"} | {"t": "error", "v": "..."}

The model (Gemma 3 has no native tool calling in Ollama) asks for a tool by
writing a ```tool block containing JSON. This script runs the tool and feeds the
result back as the next turn. File access is read-only, limited to the home
folder, with secrets (keys, passwords, browser data) blocked.
"""

import datetime
import json
import os
import re
import subprocess
import sys
import urllib.error
import urllib.request

OLLAMA = os.environ.get("OLLAMA_HOST", "http://127.0.0.1:11434")
if not OLLAMA.startswith("http"):
    OLLAMA = "http://" + OLLAMA
HOME = os.path.realpath(os.path.expanduser("~"))
NUM_CTX = 16384
MAX_TOOL_CALLS = 8          # per user message
# Ollama runs this model on the CPU, where reading long tool results is slow
# (~200 lines took 100+ s), so results are kept short.
MAX_RESULT = 5000           # characters of tool output given to the model
MAX_HISTORY = 40000         # characters of conversation before old tool results are dropped
MARK = "```tool"

# Never readable, relative to home (folders cover everything inside them).
DENY_PATHS = [
    ".ssh", ".gnupg", ".pki", ".password-store", ".local/share/keyrings",
    ".mozilla", ".config/mozilla", ".config/chromium", ".config/google-chrome",
    ".config/BraveSoftware", ".config/vivaldi", ".config/legcord", ".config/discord",
    ".config/gh", ".docker", ".claude", ".claude.json", ".netrc", ".git-credentials",
    ".config/serpantinum/booru-keys.conf", ".wine/drive_c/users",
    # shell history can contain pasted passwords and keys
    ".zsh_history", ".zhistory", ".bash_history", ".python_history", ".node_repl_history",
]
DENY_NAMES = re.compile(
    r"^(id_[a-z0-9]+(\.pub)?|.*\.(pem|key|kdbx|p12|pfx|gpg|asc)|\.env(\..*)?|credentials.*|.*secret.*|.*\.keystore)$",
    re.I)
# Skipped when searching (huge or not useful).
SKIP_DIRS = [".cache", "node_modules", ".git", ".local/share/Steam", ".steam", ".wine", ".var",
             ".npm", ".cargo", ".nuget", ".dotnet", "go/pkg", ".ollama", ".pkg-cache", "paru", "yay",
             ".local/share/Trash"]


def emit(**kw):
    sys.stdout.write(json.dumps(kw) + "\n")
    sys.stdout.flush()


# ---- file tools ----------------------------------------------------------------

class ToolError(Exception):
    pass


def short(p):
    return "~" + p[len(HOME):] if p == HOME or p.startswith(HOME + "/") else p


def denied(real):
    rel = os.path.relpath(real, HOME)
    if any(rel == d or rel.startswith(d + "/") for d in DENY_PATHS):
        return True
    return any(DENY_NAMES.match(part) for part in rel.split("/"))


def resolve(path):
    p = os.path.expanduser(str(path or "~").strip() or "~")
    if not os.path.isabs(p):
        p = os.path.join(HOME, p)
    real = os.path.realpath(p)
    if real != HOME and not real.startswith(HOME + "/"):
        raise ToolError("only files inside " + HOME + " can be read")
    if denied(real):
        raise ToolError("that path is private (keys, passwords or browser data) and can't be read")
    if not os.path.exists(real):
        raise ToolError(short(real) + " does not exist." + did_you_mean(os.path.basename(real)))
    return real


def did_you_mean(name):
    """Small models often guess the folder wrong; offer real files with that name."""
    if not name:
        return ""
    try:
        r = subprocess.run(["fd", "--hidden", "--fixed-strings", "--max-results", "40", "--absolute-path",
                            *sum((["--exclude", d] for d in SKIP_DIRS + DENY_PATHS), []), name, HOME],
                           capture_output=True, text=True, timeout=10)
    except Exception:
        return ""
    hits = [short(h.rstrip("/")) for h in r.stdout.split() if not denied(os.path.realpath(h))][:5]
    return (" Did you mean: " + ", ".join(hits) + " ?") if hits else ""


def human(n):
    for unit in ("B", "KB", "MB", "GB"):
        if n < 1024 or unit == "GB":
            return f"{n:.0f} {unit}" if unit == "B" else f"{n:.1f} {unit}"
        n /= 1024


def list_dir(path="~", hidden=False, **_):
    real = resolve(path)
    if not os.path.isdir(real):
        raise ToolError(short(real) + " is a file; use read_file")
    entries, n_hidden = [], 0
    show_hidden = str(hidden).lower() in ("true", "1", "yes")
    for e in os.scandir(real):
        full = os.path.join(real, e.name)
        if denied(full):
            continue
        if e.name.startswith(".") and not show_hidden:
            n_hidden += 1
            continue
        try:
            is_dir = e.is_dir()
            st = e.stat()
        except OSError:
            continue
        entries.append((not is_dir, e.name.lower(), e.name, is_dir, st))
    dirs = sorted((e for e in entries if e[3]), key=lambda e: e[1])
    files = sorted((e for e in entries if not e[3]), key=lambda e: -e[4].st_mtime)   # newest first
    lines = [f"{e[2]}/" for e in dirs[:20]]
    for e in files[:20]:
        when = datetime.datetime.fromtimestamp(e[4].st_mtime).strftime("%Y-%m-%d")
        lines.append(f"{e[2]}  ({human(e[4].st_size)}, {when})")
    head = f"{short(real)}: {len(entries)} entries ({len(dirs)} folders, {len(files)} files)"
    if len(dirs) > 20 or len(files) > 20:
        head += "; showing up to 20 folders and the 20 newest files. Use find_files to look for others."
    if n_hidden:
        lines.append(f"({n_hidden} hidden dot-entries not shown; add \"hidden\": true to see them)")
    return head + "\n" + "\n".join(lines), f"{len(entries)} entries"


def read_file(path="", start=1, **_):
    real = resolve(path)
    if os.path.isdir(real):
        raise ToolError(short(real) + " is a folder; use list_dir")
    try:
        start = max(1, int(start or 1))
    except (TypeError, ValueError):
        start = 1
    if real.lower().endswith(".pdf"):
        r = subprocess.run(["pdftotext", "-layout", "-l", "30", real, "-"],
                           capture_output=True, text=True, timeout=30)
        if r.returncode != 0:
            raise ToolError("could not read the PDF")
        text = r.stdout
    else:
        with open(real, "rb") as f:
            raw = f.read(4 * 1024 * 1024)
        if b"\0" in raw[:8192]:
            kind = subprocess.run(["file", "-b", real], capture_output=True, text=True).stdout.strip()
            raise ToolError(f"{short(real)} is a binary file ({kind}), not text")
        text = raw.decode("utf-8", errors="replace")
    lines = text.splitlines()
    total = len(lines)
    out, size, end = [], 0, start - 1
    for i in range(start - 1, min(total, start - 1 + 150)):
        line = lines[i][:500]
        if size + len(line) > MAX_RESULT:
            break
        out.append(line)
        size += len(line) + 1
        end = i + 1
    head = f"{short(real)} (lines {start}-{end} of {total})"
    more = f"\n[more below: read_file with \"start\": {end + 1}]" if end < total else ""
    return head + "\n" + "\n".join(out) + more, f"{end - start + 1} lines"


def run_search(cmd):
    try:
        r = subprocess.run(cmd, capture_output=True, text=True, timeout=25, cwd=HOME)
    except subprocess.TimeoutExpired:
        raise ToolError("search took too long; try a smaller folder")
    return [l for l in r.stdout.splitlines() if l.strip()]


def find_files(query="", path="~", **_):
    query = str(query or "").strip()
    if not query:
        raise ToolError("find_files needs a \"query\"")
    real = resolve(path)
    cmd = ["fd", "--hidden", "--ignore-case", "--max-results", "300", "--absolute-path"]
    for d in SKIP_DIRS + DENY_PATHS:
        cmd += ["--exclude", d]
    if any(c in query for c in "*?["):
        cmd += ["--glob", query, real]
    else:
        cmd += ["--fixed-strings", query, real]
    hits = [h for h in run_search(cmd) if not denied(os.path.realpath(h))][:30]
    if not hits:
        return f"no files with \"{query}\" in the name under {short(real)}", "nothing found"
    return "\n".join(short(h) for h in hits), f"{len(hits)} found"


def search_text(query="", path="~", **_):
    query = str(query or "").strip()
    if not query:
        raise ToolError("search_text needs a \"query\"")
    real = resolve(path)
    cmd = ["rg", "--ignore-case", "--fixed-strings", "--line-number", "--with-filename",
           "--max-count", "3", "--max-filesize", "2M", "--max-columns", "240",
           "--max-columns-preview", "--no-messages"]
    for d in SKIP_DIRS + DENY_PATHS:
        cmd += ["--glob", "!" + d]
    cmd += ["--", query, real]
    hits = []
    for h in run_search(cmd):
        f = h.split(":", 1)[0]
        if not denied(os.path.realpath(f)):
            hits.append(h.replace(HOME, "~", 1))
        if len(hits) >= 30:
            break
    if not hits:
        return f"no lines containing \"{query}\" under {short(real)}", "nothing found"
    return "\n".join(hits)[:MAX_RESULT], f"{len(hits)} matches"


TOOLS = {"list_dir": list_dir, "read_file": read_file, "find_files": find_files, "search_text": search_text}


def run_tool(call):
    name = call.get("tool") or call.get("name") or ""
    args = call.get("args") if isinstance(call.get("args"), dict) else call
    fn = TOOLS.get(name)
    if not fn:
        return name or "?", False, f"error: unknown tool \"{name}\". Tools: {', '.join(TOOLS)}", "unknown tool"
    kwargs = {k: v for k, v in args.items() if k in ("path", "start", "query", "hidden")}
    try:
        text, summary = fn(**kwargs)
        return name, True, text, summary
    except ToolError as e:
        return (name, False, "error: " + str(e) + "\nFix the tool call and try again, or tell the user what went wrong.",
                str(e).split(" Did you mean")[0])
    except Exception as e:  # keep the chat alive whatever happens
        return name, False, f"error: {type(e).__name__}: {e}", "failed"


DEFAULT_MODEL = "openbmb/minicpm5:fp16"


# ---- prompt ------------------------------------------------------------------------

def system_prompt():
    today = datetime.date.today().strftime("%A, %d %B %Y")
    if not FILE_TOOLS:
        return (f"You are a local assistant on the user's Linux desktop. Today is {today}.\n"
                "You can't see the user's files right now. If they ask about their files, tell them to start the message with /file. "
                "Be brief; use Markdown.")
    return f"""You are a local assistant on the user's Linux desktop. Today is {today}. Home folder: ~ ({HOME}).
You can read the user's files with tools (read-only):
list_dir {{"tool": "list_dir", "path": "~/Documents"}}
read_file {{"tool": "read_file", "path": "~/notes.txt", "start": 1}}
find_files (name contains text, or a glob) {{"tool": "find_files", "query": "resume", "path": "~"}}
search_text (text inside files) {{"tool": "search_text", "query": "invoice", "path": "~"}}
To use one, write only a tool block, then stop:
```tool
{{"tool": "list_dir", "path": "~"}}
```
The result comes back in <tool_result>. Use one tool at a time, then answer.
Only mention files that appear in a tool result. You cannot change files. Be brief; use Markdown."""


TOOL_SCHEMAS = [
    {"type": "function", "function": {"name": "list_dir", "description": "List the files and folders in a folder.",
        "parameters": {"type": "object", "properties": {
            "path": {"type": "string", "description": "Folder, e.g. ~/Pictures"}}, "required": ["path"]}}},
    {"type": "function", "function": {"name": "read_file", "description": "Read a text or PDF file, 200 lines at a time.",
        "parameters": {"type": "object", "properties": {
            "path": {"type": "string", "description": "File, e.g. ~/notes.txt"},
            "start": {"type": "integer", "description": "First line to read (default 1)"}}, "required": ["path"]}}},
    {"type": "function", "function": {"name": "find_files", "description": "Find files whose name contains some text or matches a glob.",
        "parameters": {"type": "object", "properties": {
            "query": {"type": "string", "description": "Part of the name, or a glob like *.pdf"},
            "path": {"type": "string", "description": "Folder to search (default ~)"}}, "required": ["query"]}}},
    {"type": "function", "function": {"name": "search_text", "description": "Search for text inside files.",
        "parameters": {"type": "object", "properties": {
            "query": {"type": "string", "description": "Text to look for"},
            "path": {"type": "string", "description": "Folder to search (default ~)"}}, "required": ["query"]}}},
]


def system_prompt_native():
    today = datetime.date.today().strftime("%A, %d %B %Y")
    if not FILE_TOOLS:
        return (f"You are a local assistant on the user's Linux desktop. Today is {today}.\n"
                "You can't see the user's files right now. If they ask about their files, tell them to start the message with /file. "
                "Be brief; use Markdown.")
    return (f"You are a local assistant on the user's Linux desktop. Today is {today}. Home folder: ~ ({HOME}).\n"
            "The user wants you to look in their files and folders on this computer. Use the read-only tools to "
            "find the answer. Only mention files that appear in a tool result. "
            "You cannot change files. Don't describe what you are about to do or what you did; "
            "call the tool, then answer the user directly. Be brief; use Markdown.")


def chat_messages(messages):
    """Panel history -> Ollama /api/chat messages. Assistant turns that used a
    tool are stored as text ending in a ```tool block; turn that back into a
    native tool call."""
    out = [{"role": "system", "content": system_prompt_native()}]
    for m in messages:
        role, content = m.get("role"), m.get("content", "")
        if role == "assistant" and MARK in content:
            text, block = content.split(MARK, 1)
            try:
                call = parse_call(block)
                name = call.pop("tool", None) or call.pop("name", "?")
                out.append({"role": "assistant", "content": text.strip(),
                            "tool_calls": [{"function": {"name": name, "arguments": call}}]})
                continue
            except (ValueError, json.JSONDecodeError):
                pass
        if role == "tool":
            out.append({"role": "tool", "tool_name": m.get("tool", ""), "content": content})
        else:
            out.append({"role": role, "content": content})
    return out


# MiniCPM5 leaks its reasoning into the reply ("I need to list...") when
# thinking is off. With it on, the reasoning arrives in a separate field that
# is not shown, at about 3 s per turn. Only used for /file messages, the
# only ones with tools. Set to False for speed over polish.
NATIVE_THINK = True


def generate_native(model, messages):
    """Stream one turn through /api/chat with native tools.
    Returns (visible_text, tool_block or None) like generate()."""
    body = json.dumps({"model": model, "messages": chat_messages(messages), "tools": TOOL_SCHEMAS if FILE_TOOLS else [],
                       "stream": True, "think": NATIVE_THINK and FILE_TOOLS, "keep_alive": "20m", "options": options()}).encode()
    req = urllib.request.Request(OLLAMA + "/api/chat", data=body, headers={"Content-Type": "application/json"})
    resp = urllib.request.urlopen(req, timeout=300)
    visible, calls = [], []
    try:
        for line in resp:
            if not line.strip():
                continue
            chunk = json.loads(line)
            if chunk.get("error"):
                raise RuntimeError(chunk["error"])
            msg = chunk.get("message", {})
            if msg.get("content"):
                visible.append(msg["content"]); emit(t="token", v=msg["content"])
            calls += msg.get("tool_calls") or []
            if chunk.get("done"):
                break
    finally:
        resp.close()
    if not calls:
        return "".join(visible), None
    fn = calls[0].get("function", {})
    args = fn.get("arguments") or {}
    if isinstance(args, str):
        try: args = json.loads(args)
        except json.JSONDecodeError: args = {}
    return "".join(visible), json.dumps(dict({"tool": fn.get("name", "?")}, **args))


def render(messages):
    msgs = list(messages)
    # Keep the prompt inside the context window: drop old tool results first.
    total = sum(len(m.get("content", "")) for m in msgs)
    for m in msgs[:-6]:
        if total <= MAX_HISTORY:
            break
        if m.get("role") == "tool" and len(m.get("content", "")) > 200:
            total -= len(m["content"])
            m["content"] = "[earlier tool result removed to save space]"
    return render_gemma(msgs) if is_gemma(CURRENT_MODEL) else render_chatml(msgs)


def is_gemma(model):
    return "gemma" in (model or "").lower()


def tool_wrap(m):
    return f"<tool_result tool=\"{m.get('tool', '')}\">\n{m.get('content', '')}\n</tool_result>"


def render_gemma(msgs):
    # Gemma has no system role: the instructions go in the first user turn.
    out, first = [], True
    for m in msgs:
        role, content = m.get("role"), m.get("content", "")
        if role == "assistant":
            out.append(f"<start_of_turn>model\n{content}<end_of_turn>\n")
            continue
        if role == "tool":
            content = tool_wrap(m)
        if first:
            content = system_prompt() + "\n\n" + content
            first = False
        out.append(f"<start_of_turn>user\n{content}<end_of_turn>\n")
    out.append("<start_of_turn>model\n")
    return "".join(out)


def render_chatml(msgs):
    # ChatML (MiniCPM, Qwen, ...). The empty <think></think> after the
    # assistant tag switches thinking off, as the model's template does for
    # enable_thinking=false.
    out = [f"<|im_start|>system\n{system_prompt()}<|im_end|>\n"]
    for m in msgs:
        role, content = m.get("role"), m.get("content", "")
        if role == "assistant":
            out.append(f"<|im_start|>assistant\n{content}<|im_end|>\n")
        else:
            out.append(f"<|im_start|>user\n{tool_wrap(m) if role == 'tool' else content}<|im_end|>\n")
    out.append("<|im_start|>assistant\n<think>\n\n</think>\n\n")
    return "".join(out)


# ---- generation --------------------------------------------------------------------

def options():
    if is_gemma(CURRENT_MODEL):
        return {"num_ctx": NUM_CTX, "temperature": 0.7, "top_p": 0.95, "stop": ["<end_of_turn>"]}
    return {"num_ctx": NUM_CTX, "temperature": 0.7, "top_p": 0.8, "stop": ["<|im_end|>", "<|endoftext|>"]}


CURRENT_MODEL = DEFAULT_MODEL
# Tools are only offered when the user's message starts with /file (the panel
# strips it and sends files: true). Without tools the model just answers.
FILE_TOOLS = False


def warm(model):
    """Load the model and pre-process the system prompt. Ollama keeps that work
    cached, so the first real question only pays for the new text."""
    if not is_gemma(model):
        body = json.dumps({"model": model, "messages": chat_messages([{"role": "user", "content": "hi"}])[:1],
                           "stream": False, "think": False, "keep_alive": "20m",
                           "options": dict(options(), num_predict=1)}).encode()
        req = urllib.request.Request(OLLAMA + "/api/chat", data=body, headers={"Content-Type": "application/json"})
        try:
            urllib.request.urlopen(req, timeout=180).read()
            emit(t="done")
        except Exception as e:
            emit(t="error", v=f"Can't reach Ollama at {OLLAMA}: {e}")
        return
    # Same prefix render() produces, so Ollama can reuse the cached work.
    prompt = ("<start_of_turn>user\n" + system_prompt() + "\n\n") if is_gemma(model) \
        else f"<|im_start|>system\n{system_prompt()}<|im_end|>\n"
    body = json.dumps({"model": model, "prompt": prompt, "raw": True, "stream": False, "think": False,
                       "keep_alive": "20m", "options": dict(options(), num_predict=1)}).encode()
    req = urllib.request.Request(OLLAMA + "/api/generate", data=body, headers={"Content-Type": "application/json"})
    try:
        urllib.request.urlopen(req, timeout=180).read()
        emit(t="done")
    except Exception as e:
        emit(t="error", v=f"Can't reach Ollama at {OLLAMA}: {e}")


def generate(model, prompt):
    """Stream one model turn. Returns (visible_text, tool_block or None)."""
    body = json.dumps({
        # think: False keeps reasoning models from writing a thinking phase
        # (Gemma 3 has none; this matters if the model is switched).
        "model": model, "prompt": prompt, "raw": True, "stream": True, "keep_alive": "20m", "think": False,
        "options": options(),
    }).encode()
    req = urllib.request.Request(OLLAMA + "/api/generate", data=body,
                                 headers={"Content-Type": "application/json"})
    resp = urllib.request.urlopen(req, timeout=300)
    visible, pending, tool, in_tool = [], "", "", False
    try:
        for line in resp:
            if not line.strip():
                continue
            chunk = json.loads(line)
            if chunk.get("error"):
                raise RuntimeError(chunk["error"])
            piece = chunk.get("response", "")
            if in_tool:
                tool += piece
                if "\n" in tool and "```" in tool.split("\n", 1)[1]:
                    break               # tool block complete: stop generating
            else:
                text = pending + piece
                if MARK in text:
                    before, tool = text.split(MARK, 1)
                    if before:
                        visible.append(before); emit(t="token", v=before)
                    in_tool, pending = True, ""
                    continue
                # Hold back a tail that might be the start of the tool marker.
                keep = 0
                for k in range(min(len(MARK) - 1, len(text)), 0, -1):
                    if MARK.startswith(text[-k:]):
                        keep = k
                        break
                out, pending = (text[:-keep], text[-keep:]) if keep else (text, "")
                if out:
                    visible.append(out); emit(t="token", v=out)
            if chunk.get("done"):
                break
    finally:
        resp.close()                    # closing the stream makes Ollama stop
    if pending and not in_tool:
        visible.append(pending); emit(t="token", v=pending)
    if not in_tool:
        return "".join(visible), None
    block = tool.split("```", 1)[0] if "\n" in tool else tool
    return "".join(visible), block.strip()


def parse_call(block):
    a, b = block.find("{"), block.rfind("}")
    if a < 0 or b <= a:
        raise ValueError("no JSON object")
    call = json.loads(block[a:b + 1])
    if not isinstance(call, dict):
        raise ValueError("not an object")
    return call


def tool_label(call):
    if not isinstance(call, dict):
        return ""
    return str(call.get("query") or call.get("path") or "~")


def main():
    global CURRENT_MODEL, FILE_TOOLS
    if "--warm" in sys.argv:
        model = sys.argv[sys.argv.index("--warm") + 1] if len(sys.argv) > sys.argv.index("--warm") + 1 else ""
        CURRENT_MODEL = model or DEFAULT_MODEL
        warm(CURRENT_MODEL)
        return
    try:
        req = json.loads(sys.stdin.read() or "{}")
    except json.JSONDecodeError:
        emit(t="error", v="bad request from the panel"); return
    model = req.get("model") or DEFAULT_MODEL
    CURRENT_MODEL = model
    FILE_TOOLS = bool(req.get("files"))
    messages = [m for m in req.get("messages", []) if m.get("content") is not None]
    if not messages:
        emit(t="error", v="nothing to send"); return
    try:
        for _ in range(MAX_TOOL_CALLS + 1):
            text, block = generate(model, render(messages)) if is_gemma(model) else generate_native(model, messages)
            if block is not None and not FILE_TOOLS:
                text, block = text + MARK + "\n" + block + "\n```", None
            if block is None:
                msg = {"role": "assistant", "content": text.strip()}
                messages.append(msg); emit(t="msg", msg=msg)
                break
            raw_call = f"{MARK}\n{block}\n```"
            msg = {"role": "assistant", "content": (text + raw_call).strip()}
            messages.append(msg); emit(t="msg", msg=msg)
            try:
                call = parse_call(block)
            except (ValueError, json.JSONDecodeError) as e:
                call, name, ok = {}, "?", False
                result, summary = f"error: the tool block was not valid JSON ({e})", "bad tool call"
                emit(t="tool", tool="?", arg="")
            else:
                emit(t="tool", tool=call.get("tool") or call.get("name") or "?", arg=tool_label(call))
                name, ok, result, summary = run_tool(call)
            emit(t="tool_result", tool=name, ok=ok, summary=summary)
            tmsg = {"role": "tool", "tool": name, "content": result[:MAX_RESULT]}
            messages.append(tmsg); emit(t="msg", msg=tmsg)
        else:
            emit(t="token", v="\n\n_(stopped after too many tool calls)_")
        emit(t="done")
    except urllib.error.HTTPError as e:
        detail = e.read().decode(errors="replace")
        try:
            detail = json.loads(detail).get("error", detail)
        except Exception:
            pass
        emit(t="error", v=f"Ollama: {detail}")
    except (urllib.error.URLError, ConnectionError) as e:
        emit(t="error", v=f"Can't reach Ollama at {OLLAMA} (is `ollama serve` running?) {e}")
    except Exception as e:
        emit(t="error", v=f"{type(e).__name__}: {e}")


if __name__ == "__main__":
    main()
