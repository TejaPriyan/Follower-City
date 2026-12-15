#!/usr/bin/env python3
"""Cross-file consistency and documentation parity checks for Follower City.

Covers backlog P1-8 and P1-9:
  1. Constants and regexes shared across SQL, website JS, and Roblox Lua stay aligned.
  2. Every Output message listed in docs/testing-and-troubleshooting-guide.md
     under "What the Output messages mean" matches an actual message in
     3-roblox-game/scripts/*.lua.
"""
import glob
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)

CHECKS = []


def check(label, ok, detail=""):
    CHECKS.append((label, bool(ok), detail))
    if not ok:
        print("FAIL:", label, ("- " + detail if detail else ""))


def read(rel_path):
    path = os.path.join(ROOT, rel_path.replace("/", os.sep))
    with open(path, "r", encoding="utf-8") as f:
        return f.read()


def check_constants():
    sql_tables = read("1-database/01-tables.sql")
    sql_sec = read("1-database/02-security.sql")
    sql_ver = read("1-database/04-city-version.sql")
    js_app = read("2-admin-website/app.js")
    lua_cfg = read("3-roblox-game/scripts/2-Config.lua")
    lua_supa = read("3-roblox-game/scripts/4-SupabaseClient.lua")
    lua_hb = read("3-roblox-game/scripts/6-HouseBuilder.lua")
    lua_sync = read("3-roblox-game/scripts/7-FollowerSync.lua")
    lua_dist = read("3-roblox-game/scripts/11-Districts.lua")
    lua_board = read("3-roblox-game/scripts/14-FollowerBoard.lua")

    # 1. Instagram handle pattern & length
    m_sql_ig = re.search(r"display_name\s*~\s*'\^([^$]+)\$'", sql_tables)
    m_js_ig = re.search(r"const\s+IG_RE\s*=\s*/\^([^$]+)\$/;", js_app)
    m_lua_ig_len = re.search(r"#name\s*<\s*(\d+)\s+or\s+#name\s*>\s*(\d+)", lua_sync)
    m_lua_ig_pat = re.search(r'string\.match\(name,\s*"([^"]+)"\)', lua_sync)
    m_board_max = re.search(r"local\s+MAX_NAME\s*=\s*(\d+)", lua_board)

    check("SQL defines display_name regex", bool(m_sql_ig))
    check("JS defines IG_RE regex", bool(m_js_ig))
    if m_sql_ig and m_js_ig:
        check(
            "SQL and JS Instagram regex match",
            m_sql_ig.group(1) == m_js_ig.group(1),
            f"SQL={m_sql_ig.group(1)} JS={m_js_ig.group(1)}",
        )
    check(
        "Lua FollowerSync Instagram length matches 1..30",
        bool(m_lua_ig_len) and m_lua_ig_len.group(1) == "1" and m_lua_ig_len.group(2) == "30",
        m_lua_ig_len.group(0) if m_lua_ig_len else "missing",
    )
    check(
        "Lua FollowerSync Instagram character class matches ^[a-z0-9%._]+$",
        bool(m_lua_ig_pat) and m_lua_ig_pat.group(1) == "^[a-z0-9%._]+$",
        m_lua_ig_pat.group(1) if m_lua_ig_pat else "missing",
    )
    check(
        "Lua FollowerBoard MAX_NAME equals 30",
        bool(m_board_max) and m_board_max.group(1) == "30",
        m_board_max.group(1) if m_board_max else "missing",
    )

    # 2. Roblox username pattern & length
    m_sql_rbx = re.search(r"roblox_username\s*~\s*'\^([^$]+)\$'", sql_tables)
    m_js_rbx = re.search(r"const\s+ROBLOX_RE\s*=\s*/\^([^$]+)\$/;", js_app)
    m_lua_rbx_len = re.search(r"#robloxName\s*<\s*(\d+)\s+or\s+#robloxName\s*>\s*(\d+)", lua_sync)
    m_lua_rbx_pat = re.search(r'string\.match\(robloxName,\s*"([^"]+)"\)', lua_sync)

    check("SQL defines roblox_username regex", bool(m_sql_rbx))
    check("JS defines ROBLOX_RE regex", bool(m_js_rbx))
    if m_sql_rbx and m_js_rbx:
        check(
            "SQL and JS Roblox username regex match",
            m_sql_rbx.group(1) == m_js_rbx.group(1),
            f"SQL={m_sql_rbx.group(1)} JS={m_js_rbx.group(1)}",
        )
    check(
        "Lua FollowerSync Roblox username length matches 3..20",
        bool(m_lua_rbx_len) and m_lua_rbx_len.group(1) == "3" and m_lua_rbx_len.group(2) == "20",
        m_lua_rbx_len.group(0) if m_lua_rbx_len else "missing",
    )
    check(
        "Lua FollowerSync Roblox character class matches ^[A-Za-z0-9_]+$",
        bool(m_lua_rbx_pat) and m_lua_rbx_pat.group(1) == "^[A-Za-z0-9_]+$",
        m_lua_rbx_pat.group(1) if m_lua_rbx_pat else "missing",
    )

    # 3. House styles (1..N and exact names)
    m_sql_styles = re.search(r"house_style\s+between\s+1\s+and\s+(\d+)", sql_tables)
    m_js_styles_block = re.search(r"const\s+HOUSE_STYLES\s*=\s*\[([^\]]+)\];", js_app, re.S)
    m_lua_style_count = re.search(r"HouseBuilder\.STYLE_COUNT\s*=\s*(\d+)", lua_hb)
    m_lua_style_names = re.search(r"HouseBuilder\.STYLE_NAMES\s*=\s*\{([^\}]+)\}", lua_hb)

    js_styles = []
    if m_js_styles_block:
        js_styles = [(int(i), n) for i, n in re.findall(r'id:\s*(\d+),\s*name:\s*"([^"]+)"', m_js_styles_block.group(1))]
    lua_names = []
    if m_lua_style_names:
        lua_names = re.findall(r'"([^"]+)"', m_lua_style_names.group(1))

    sql_style_max = int(m_sql_styles.group(1)) if m_sql_styles else -1
    lua_style_count = int(m_lua_style_count.group(1)) if m_lua_style_count else -1

    check(
        "House style counts match across SQL, JS, and Lua",
        sql_style_max == len(js_styles) == lua_style_count == len(lua_names) and sql_style_max > 0,
        f"sql={sql_style_max} js={len(js_styles)} lua_count={lua_style_count} lua_names={len(lua_names)}",
    )
    check(
        "House style IDs are sequential 1..N in JS",
        [i for i, _ in js_styles] == list(range(1, len(js_styles) + 1)),
        str(js_styles),
    )
    check(
        "House style names match exactly between JS and Lua",
        [n for _, n in js_styles] == lua_names,
        f"js={js_styles} lua={lua_names}",
    )

    # 4. Milestones across JS, Config, and Districts
    m_js_milestones = re.search(r"const\s+MILESTONES\s*=\s*\[([^\]]+)\];", js_app, re.S)
    m_lua_defs = re.search(r"local\s+DEFS\s*=\s*\{(.*?)\n\}", lua_dist, re.S)
    js_ms = []
    if m_js_milestones:
        js_ms = [(int(at), name) for at, name in re.findall(r'at:\s*(\d+),\s*name:\s*"([^"]+)"', m_js_milestones.group(1))]
    lua_defs = []
    if m_lua_defs:
        lua_defs = [
            (name, key, int(default))
            for name, key, default in re.findall(
                r'name\s*=\s*"([^"]+)",\s*key\s*=\s*"([^"]+)",\s*default\s*=\s*(\d+)',
                m_lua_defs.group(1),
            )
        ]

    check(
        "Milestones count and order match JS vs Lua Districts",
        len(js_ms) == len(lua_defs) and len(js_ms) > 0,
        f"js={js_ms} lua={lua_defs}",
    )
    for (at, js_name), (lua_name, cfg_key, default) in zip(js_ms, lua_defs):
        m_cfg = re.search(rf"Config\.{re.escape(cfg_key)}\s*=\s*(\d+)", lua_cfg)
        cfg_val = int(m_cfg.group(1)) if m_cfg else None
        check(
            f"Milestone {lua_name} matches across JS, Districts, and Config.{cfg_key}",
            at == default == cfg_val and js_name.lower().startswith(lua_name.lower()),
            f"js=({at}, {js_name}) lua=({default}, {lua_name}) config={cfg_val}",
        )

    # 5. Public columns & city version fingerprint
    m_view_cols = re.search(
        r"create or replace view public\.public_followers.*?select\s+(.*?)\s+from public\.followers",
        sql_sec,
        re.S,
    )
    m_lua_cols = re.search(r'local\s+COLUMNS\s*=\s*"([^"]+)"', lua_supa)
    view_cols = [c.strip() for c in m_view_cols.group(1).split(",")] if m_view_cols else []
    lua_cols = [c.strip() for c in m_lua_cols.group(1).split(",")] if m_lua_cols else []
    check(
        "SupabaseClient COLUMNS matches public_followers view columns",
        bool(view_cols) and view_cols == lua_cols,
        f"view={view_cols} lua={lua_cols}",
    )

    m_ver_md5 = re.search(r"md5\((.*?)\)\s+as\s+version", sql_ver, re.S)
    md5_body = m_ver_md5.group(1) if m_ver_md5 else ""
    missing_fp = [c for c in view_cols if not re.search(rf"\b{re.escape(c)}\b", md5_body)]
    check(
        "04-city-version.sql fingerprint includes every public_followers column",
        bool(md5_body) and not missing_fp,
        f"missing={missing_fp}",
    )

    # 6. Secret-key refusal in both clients
    check(
        "JS refuses sb_secret_ and service_role keys",
        "sb_secret_" in js_app and "service_role" in js_app,
    )
    check(
        "Lua refuses sb_secret_ and service_role keys",
        "sb_secret_" in lua_supa and "service_role" in lua_supa,
    )


def strip_lua_comments(src):
    src = re.sub(r"--\[\[.*?\]\]", "", src, flags=re.S)
    lines = []
    for line in src.splitlines():
        out = []
        in_q = None
        i = 0
        while i < len(line):
            ch = line[i]
            if in_q:
                out.append(ch)
                if ch == "\\" and i + 1 < len(line):
                    i += 1
                    out.append(line[i])
                elif ch == in_q:
                    in_q = None
            else:
                if ch in ('"', "'"):
                    in_q = ch
                    out.append(ch)
                elif line[i:i + 2] == "--":
                    break
                else:
                    out.append(ch)
            i += 1
        lines.append("".join(out))
    return "\n".join(lines)


def extract_lua_message_templates():
    """Extract string and concatenated format templates from all 16 Lua scripts."""
    templates = []
    scripts_dir = os.path.join(ROOT, "3-roblox-game", "scripts")
    for path in sorted(glob.glob(os.path.join(scripts_dir, "*.lua"))):
        code = strip_lua_comments(open(path, "r", encoding="utf-8").read())
        flat = re.sub(r"\s+", " ", code)
        toks = []

        def repl_str(m):
            val = m.group(1) if m.group(1) is not None else m.group(2)
            toks.append(val)
            return f"__STR_{len(toks)-1}__"

        tokenized = re.sub(r'"((?:\\.|[^"\\])*)"|\'((?:\\.|[^\'\\])*)\'', repl_str, flat)

        # Collapse adjacent string literals and simple `.. expr ..` segments into one template.
        for _ in range(8):
            nxt = re.sub(
                r"__STR_(\d+)__\s*\.\.\s*__STR_(\d+)__",
                lambda m: (toks.append(toks[int(m.group(1))] + toks[int(m.group(2))]), f"__STR_{len(toks)-1}__")[1],
                tokenized,
            )
            nxt = re.sub(
                r"__STR_(\d+)__\s*\.\.\s*([A-Za-z0-9_.:()%]+(?:\([^()]*\))?)\s*\.\.\s*__STR_(\d+)__",
                lambda m: (toks.append(toks[int(m.group(1))] + "%s" + toks[int(m.group(3))]), f"__STR_{len(toks)-1}__")[1],
                nxt,
            )
            nxt = re.sub(
                r"__STR_(\d+)__\s*\.\.\s*([A-Za-z0-9_.:()%]+(?:\([^()]*\))?)",
                lambda m: (toks.append(toks[int(m.group(1))] + "%s"), f"__STR_{len(toks)-1}__")[1],
                nxt,
            )
            if nxt == tokenized:
                break
            tokenized = nxt

        fname = os.path.basename(path)
        for s in toks:
            if len(s) >= 8:
                templates.append((fname, s))

    return templates


def template_to_regex(tmpl):
    parts = re.split(r"(%[sdf])", tmpl)
    out = []
    for p in parts:
        if p == "%s":
            out.append(r".*?")
        elif p == "%d":
            out.append(r"\d[\d,]*")
        else:
            out.append(re.escape(p))
    return "".join(out)


def check_guide_messages():
    guide = read("docs/testing-and-troubleshooting-guide.md")
    templates = extract_lua_message_templates()
    compiled = [(fname, tmpl, re.compile(template_to_regex(tmpl))) for fname, tmpl in templates]

    m_normal = re.search(r"### Normal lines\s*\n\n\|.*?\n\|.*?\n(.*?)\n\n### Warnings", guide, re.S)
    m_warn = re.search(r"### Warnings and what to do\s*\n\n\|.*?\n\|.*?\n(.*?)\n\n## Problems", guide, re.S)

    check("Troubleshooting guide has Normal lines table", bool(m_normal))
    check("Troubleshooting guide has Warnings table", bool(m_warn))

    if m_normal:
        rows = [line for line in m_normal.group(1).splitlines() if line.startswith("|")]
        check("Normal lines table is non-empty", len(rows) >= 10, f"count={len(rows)}")
        for line in rows:
            col1 = line.split("|")[1].strip()
            examples = re.findall(r"`([^`]+)`", col1)
            check(f"Guide normal row has backticked example: {col1}", bool(examples))
            for ex in examples:
                matched = any(regex.fullmatch(ex) for _, _, regex in compiled)
                check(f"Normal Output line matches Lua script: `{ex}`", matched)

    sample_sets = [
        {"%s": "example", "%d": "7"},
        {"%s": "followers", "%d": "401"},
        {"%s": "401", "%d": "401"},
        {"%s": "503", "%d": "503"},
        {"%s": "50000", "%d": "50000"},
        {"%s": "Beach", "%d": "100"},
        {"%s": "network timeout", "%d": "503"},
        {"%s": "Client", "%d": "600"},
        {"%s": "123", "%d": "123"},
    ]

    if m_warn:
        rows = [line for line in m_warn.group(1).splitlines() if line.startswith("|")]
        check("Warnings table is non-empty", len(rows) >= 20, f"count={len(rows)}")
        for line in rows:
            col1 = line.split("|")[1].strip()
            col1_norm = col1.replace("` or `403)`", " or 403)`")
            examples = re.findall(r"`([^`]+)`", col1_norm)
            check(f"Guide warning row has backticked example: {col1}", bool(examples))
            for ex in examples:
                if " or 403)" in ex:
                    ex = ex.replace("401 or 403)", "401)")
                parts = re.split(r"(\.\.\.|5xx|@name)", ex)
                ex_re_parts = []
                for p in parts:
                    if p == "...":
                        ex_re_parts.append(r".*?")
                    elif p == "5xx":
                        ex_re_parts.append(r"5\d\d")
                    elif p == "@name":
                        ex_re_parts.append(r"@\S+")
                    else:
                        ex_re_parts.append(re.escape(p))
                ex_re = re.compile("".join(ex_re_parts))

                matched = False
                for _, tmpl, _ in compiled:
                    for subs in sample_sets:
                        rendered = tmpl.replace("%s", subs["%s"]).replace("%d", subs["%d"])
                        if ex_re.search(rendered):
                            matched = True
                            break
                    if not matched:
                        nums = iter(["5000", "3000", "3000"])
                        rendered_num = re.sub(r"%d", lambda _: next(nums, "7"), tmpl)
                        if ex_re.search(rendered_num):
                            matched = True
                    if matched:
                        break
                check(f"Warning Output snippet matches Lua script: `{ex}`", matched)


def main():
    check_constants()
    check_guide_messages()
    passed = sum(1 for _, ok, _ in CHECKS if ok)
    failed = sum(1 for _, ok, _ in CHECKS if not ok)
    print(f"Consistency summary: {passed} checks passed, {failed} failed")
    return 0 if failed == 0 else 1


if __name__ == "__main__":
    sys.exit(main())
