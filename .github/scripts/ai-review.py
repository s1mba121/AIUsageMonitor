#!/usr/bin/env python3
"""AI code review через DeepSeek. Только стандартная библиотека; код проекта не выполняется."""
import base64, fnmatch, json, os, re, secrets, subprocess, sys, time
import urllib.error, urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
OUT = Path("ai-review-report")
MARKER = "<!-- ai-code-review -->"
SEVERITIES = ["critical", "high", "medium", "low"]
MAX_FILE_BYTES = 200_000

EXCLUDE = [
    # секреты
    ".env", ".env.*", "*.pem", "*.key", "*.p12", "*.pfx", "*.jks", "*.keystore",
    "id_rsa*", "id_ed25519*", "credentials*.json", "secrets.*", ".npmrc", ".pypirc",
    "*.tfstate*", "*.tfvars",
    # lock-файлы
    "*.lock", "*-lock.json", "*-lock.yaml", "go.sum",
    # сгенерированное
    "*.min.js", "*.min.css", "*.map", "*.snap", "*.pb.go", "*_pb2.py",
    "*.generated.*", "*.g.dart", "*.designer.cs",
]
EXCLUDE_DIRS = {"node_modules", "vendor", "dist", "build", "coverage", "target",
                ".next", "__pycache__", "ai-review-report"}
SECRET_RE = re.compile(
    r"-----BEGIN [A-Z ]*PRIVATE KEY-----.*?(?:-----END [A-Z ]*PRIVATE KEY-----|\Z)"
    r"|\bsk-[A-Za-z0-9_-]{20,}|\bgh[pousr]_[A-Za-z0-9]{30,}|\bgithub_pat_\w{30,}"
    r"|\bAKIA[0-9A-Z]{16}\b", re.S)


def git(*args, env=None):
    return subprocess.run(["git", *args], check=True, capture_output=True, env=env).stdout


def excluded(path):
    parts = path.split("/")
    name = parts[-1].lower()
    return bool(EXCLUDE_DIRS & set(parts[:-1])) or any(fnmatch.fnmatch(name, p) for p in EXCLUDE)


def estimate_tokens(text):
    return len(text.encode("utf-8")) // 3 + 1  # оценка с запасом


def http_json(method, url, token, body=None, timeout=60):
    req = urllib.request.Request(
        url, method=method, data=None if body is None else json.dumps(body).encode(),
        headers={"Authorization": f"Bearer {token}", "Content-Type": "application/json",
                 "User-Agent": "ai-code-review"})
    with urllib.request.urlopen(req, timeout=timeout) as resp:
        return json.load(resp)


def github(method, path, body=None):
    api = os.environ.get("GITHUB_API_URL", "https://api.github.com")
    repo = os.environ["GITHUB_REPOSITORY"]
    return http_json(method, f"{api}/repos/{repo}{path}", os.environ["GITHUB_TOKEN"], body)


def pr_refs(number):
    pr = github("GET", f"/pulls/{number}")
    head_repo = (pr["head"]["repo"] or {}).get("full_name")
    if head_repo != os.environ["GITHUB_REPOSITORY"]:
        sys.exit("PR из форка не анализируется.")
    base, head = pr["base"]["sha"], pr["head"]["sha"]
    auth = base64.b64encode(f"x-access-token:{os.environ['GITHUB_TOKEN']}".encode()).decode()
    # токен передаётся через env, чтобы не попасть в аргументы процесса и .git/config
    env = dict(os.environ, GIT_CONFIG_COUNT="1", GIT_CONFIG_KEY_0="http.extraheader",
               GIT_CONFIG_VALUE_0=f"AUTHORIZATION: basic {auth}")
    git("fetch", "--no-tags", "origin", base, head, env=env)
    return base, head


def collect_diff(base, head):
    names = git("diff", "--name-only", "--no-renames", "-z", f"{base}...{head}")
    for path in filter(None, names.decode("utf-8", "replace").split("\0")):
        if excluded(path):
            yield path, None, "исключён правилами"
            continue
        raw = git("--literal-pathspecs", "diff", "--no-ext-diff", "--no-textconv",
                  "--no-renames", "--unified=10", f"{base}...{head}", "--", path)
        text = raw.decode("utf-8", "replace")
        if "\nBinary files " in text:
            yield path, None, "бинарный"
        elif len(raw) > MAX_FILE_BYTES:
            yield path, None, "слишком большой"
        else:
            yield path, text, None


def collect_full():
    entries = []
    for item in filter(None, git("ls-tree", "-r", "-l", "-z", "HEAD").split(b"\0")):
        meta, path = item.split(b"\t", 1)
        mode, kind, sha, size = meta.split()
        if kind == b"blob" and mode != b"120000":  # без симлинков и сабмодулей
            entries.append((path.decode("utf-8", "replace"), sha.decode(), int(size)))
    # сначала код, потом тесты и документация
    entries.sort(key=lambda e: (e[0].endswith((".md", ".txt", ".svg", ".csv")),
                                "test" in e[0].lower(), e[0]))
    for path, sha, size in entries:
        if excluded(path):
            yield path, None, "исключён правилами"
        elif size > MAX_FILE_BYTES:
            yield path, None, "слишком большой"
        else:
            raw = git("cat-file", "blob", sha)
            if b"\0" in raw:
                yield path, None, "бинарный"
                continue
            lines = raw.decode("utf-8", "replace").splitlines()
            yield path, "\n".join(f"{i}: {line}" for i, line in enumerate(lines, 1)), None


def build_input(items, budget):
    chunks, included, skipped, used = [], [], [], 0
    for path, text, reason in items:
        if text is not None:
            chunk = f"### FILE: {json.dumps(path, ensure_ascii=False)}\n{SECRET_RE.sub('[REDACTED]', text)}\n"
            cost = estimate_tokens(chunk)
            if used + cost <= budget:
                chunks.append(chunk)
                included.append(path)
                used += cost
                continue
            reason = "не поместился в лимит токенов"
        skipped.append({"file": path, "reason": reason})
    return "".join(chunks), included, skipped


def call_model(system, user):
    body = {
        "model": os.environ.get("DEEPSEEK_MODEL", "deepseek-flash"),
        "messages": [{"role": "system", "content": system}, {"role": "user", "content": user}],
        "thinking": {"type": "enabled"},
        "reasoning_effort": os.environ.get("REASONING_EFFORT", "high"),
        "max_tokens": int(os.environ.get("MAX_OUTPUT_TOKENS", "16000")),
        "response_format": {"type": "json_object"},
        "stream": False,
    }
    for attempt in range(3):
        try:
            return http_json("POST", "https://api.deepseek.com/chat/completions",
                             os.environ["DEEPSEEK_API_KEY"], body, timeout=600)
        except urllib.error.HTTPError as e:
            if e.code not in (429, 500, 502, 503) or attempt == 2:
                sys.exit(f"DeepSeek API: HTTP {e.code}: {e.read().decode(errors='replace')[:500]}")
            time.sleep(15 * (attempt + 1))


def safe(value):
    """Ответ модели недоверенный: без упоминаний, HTML, картинок и кликабельных URL."""
    text = str(value).replace("<", "&lt;").replace("![", "[").replace("](", "] (")
    return text.replace("@", "@\u200b").replace("://", ":\u200b//").replace("www.", "www\u200b.")


def normalize(data, complete):
    score = max(0, min(100, int(data["score"])))
    findings = []
    for f in data.get("findings", []):
        sev = str(f.get("severity", "")).lower()
        findings.append({**f, "severity": sev if sev in SEVERITIES else "medium"})
    findings.sort(key=lambda f: SEVERITIES.index(f["severity"]))
    blockers = any(f["severity"] in ("critical", "high") for f in findings)
    # решение принимает скрипт по фиксированным правилам, а не модель
    verdict = "not_ready" if blockers or score < 80 else "ready" if complete else "incomplete"
    return {"score": score, "verdict": verdict, "release_ready": verdict == "ready",
            "summary": data.get("summary", ""), "findings": findings}


def markdown(r):
    verdict = {"ready": "✅ Готово к релизу", "not_ready": "❌ Не готово к релизу",
               "incomplete": "⚠️ Замечаний-блокеров нет, но проверено не всё"}[r["verdict"]]
    u = r["usage"]
    lines = [MARKER, "## 🤖 AI Code Review", "",
             f"**Оценка: {r['score']}/100** · {verdict}", "",
             f"Режим: `{r['mode']}` · commit `{r['commit'][:8]}` · файлов проверено: {len(r['reviewed'])}",
             "", safe(r["summary"]), ""]
    for f in r["findings"]:
        lines += [f"### [{f['severity'].upper()}] {safe(f.get('title', ''))}",
                  f"`{str(f.get('file', '?')).replace('`', '')}`:{safe(f.get('line', '?'))}", "",
                  safe(f.get("description", "")), "",
                  f"**Что сделать:** {safe(f.get('suggestion', ''))}", ""]
    if r["skipped"]:
        lines += ["<details><summary>Не проверено: %d</summary>" % len(r["skipped"]), ""]
        lines += [f"- {safe(s['file'])}: {s['reason']}" for s in r["skipped"][:100]]
        lines += ["", "</details>", ""]
    lines += [f"Токены: вход {u.get('prompt_tokens', '?')}, выход {u.get('completion_tokens', '?')}, "
              f"всего {u.get('total_tokens', '?')}. Оценка ИИ носит рекомендательный характер."]
    return "\n".join(lines) + "\n"


def publish_comment(number, body):
    if len(body) > 65000:
        body = body[:64000] + "\n\n… полный отчёт в Artifacts."
    for page in range(1, 11):
        comments = github("GET", f"/issues/{number}/comments?per_page=100&page={page}")
        for c in comments:
            if c["user"]["login"] == "github-actions[bot]" and c["body"].startswith(MARKER):
                return github("PATCH", f"/issues/comments/{c['id']}", {"body": body})
        if len(comments) < 100:
            break
    return github("POST", f"/issues/{number}/comments", {"body": body})


def main():
    mode = os.environ.get("REVIEW_MODE", "pr")
    number = os.environ.get("PR_NUMBER", "").strip()
    if not os.environ.get("DEEPSEEK_API_KEY"):
        sys.exit("Не задан секрет DEEPSEEK_API_KEY.")
    if mode == "pr":
        if not number.isdigit():
            sys.exit("Для режима pr укажите номер PR.")
        base, commit = pr_refs(number)
        items = collect_diff(base, commit)
    else:
        commit = git("rev-parse", "HEAD").decode().strip()
        items = collect_full()

    language = os.environ.get("REVIEW_LANGUAGE", "Russian")
    system = (ROOT / "prompts/code-review.md").read_text("utf-8").replace("{language}", language)
    budget = int(os.environ.get("MAX_INPUT_TOKENS", "100000")) - estimate_tokens(system) - 500
    content, included, skipped = build_input(items, budget)
    if not included:
        print("Нечего анализировать: все изменения исключены или не помещаются в лимит.")
        for s in skipped:
            print(f"  {s['file']!r}: {s['reason']}")
        return

    nonce = secrets.token_hex(8)
    response = call_model(system, f"Mode: {mode}\n<<<DATA {nonce}>>>\n{content}<<<END {nonce}>>>")
    usage = response.get("usage", {})
    OUT.mkdir(exist_ok=True)
    (OUT / "usage.json").write_text(json.dumps(usage, indent=2))

    choice = response["choices"][0]
    answer = choice["message"].get("content") or ""
    # "Неполным" считаем пропуск из-за размера, но не намеренные исключения
    complete = all(s["reason"] in ("исключён правилами", "бинарный") for s in skipped)
    try:
        if choice.get("finish_reason") != "stop":
            raise ValueError(f"finish_reason={choice.get('finish_reason')}, увеличьте MAX_OUTPUT_TOKENS")
        result = normalize(json.loads(answer), complete)
    except (ValueError, KeyError, TypeError, AttributeError) as e:
        (OUT / "raw-response.txt").write_text(answer, "utf-8")
        sys.exit(f"Не удалось разобрать ответ модели: {e}. Токены: {usage}")

    result.update(mode=mode, commit=commit, reviewed=included, skipped=skipped, usage=usage,
                  model=response.get("model"))
    report = markdown(result)
    (OUT / "review.json").write_text(json.dumps(result, ensure_ascii=False, indent=2), "utf-8")
    (OUT / "review.md").write_text(report, "utf-8")
    if os.environ.get("GITHUB_STEP_SUMMARY"):
        with open(os.environ["GITHUB_STEP_SUMMARY"], "a", encoding="utf-8") as fh:
            fh.write(report)
    if mode == "pr":
        publish_comment(number, report)
    print(f"Оценка {result['score']}/100, verdict={result['verdict']}, usage={usage}")


if __name__ == "__main__":
    main()
