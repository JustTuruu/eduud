#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
DORA 4 үзүүлэлтийг тооцоолох хэрэгсэл (Lab 14). Зөвхөн Python stdlib.

ТОДОРХОЙЛОЛТ (өөрчлөхөд хялбар байхаар энд нэг дор тайлбарлав)
-----------------------------------------------------------------
Deploy:
  * git  : main-ийн first-parent түүхийн commit бүр = 1 deploy
           (төсөлд тусдаа CD байхгүй: main руу push -> CI -> "deploy хийгдсэн" гэж үзнэ).
           Deploy цаг = committer date.
  * ci   : main дээрх push үйл явдалтай CI run бүр = 1 deploy (success/failure).
  * sample: багшийн CSV мөр бүр = 1 deploy.
Lead Time for Changes = deploy цаг - commit-ийн author date.
  Merge commit бол `git log A^1..A` дахь хамгийн эрт author date-ийг авна.
  Анхаар: шууд push үед энэ нь ойролцоогоор author->commit хугацаа болж, маш богино гарна.
Failure (change failure):
  * git  : ДАРААГИЙН commit-ийн сэдэв FIX_PATTERN-д таарвал (fix/hotfix/revert/засв/алдаа...)
           тухайн fix commit-ийн өмнөх хамгийн сүүлийн fix БИШ deploy-г "failed" гэж тооцно
           (heuristic). `Revert "X"` бол X сэдэвтэй өмнөх commit-ийг эхлээд хайна.
           Дараалсан олон fix нэг л failure-д хамаарна: эхний fix сэргээнэ, үлдсэн нь нэмэлт.
           Fix commit өөрөө deploy гэж тоологдоно, гэхдээ failed болохгүй.
  * ci   : conclusion == failure. Restore = failed run createdAt -> дараагийн
           success run-ийн updatedAt (main дээр). Сэргээгдээгүй бол restore тооцогдохгүй.
  * sample: failed баганаас.
Time to Restore = fix commit цаг - failed deploy цаг (git);
                  restored_time - incident_start (sample).
Ангилал: 2021 Accelerate State of DevOps (DORA) босго — доорх THRESHOLDS хүснэгтийг үз.
"""
import argparse
import csv
import json
import os
import re
import statistics
import subprocess
import sys
from datetime import datetime, timedelta, timezone

# ---------------------------------------------------------------------------
# Fix/revert commit таних загвар (өөрчлөхөд хялбар)
# ---------------------------------------------------------------------------
FIX_PATTERN = re.compile(
    r'^(fix|hotfix|revert)\b|^Revert "|засв|засав|засвар|алдаа',
    re.IGNORECASE | re.UNICODE,
)
REVERT_SUBJECT = re.compile(r'^Revert "(.+)"\s*$')

# ---------------------------------------------------------------------------
# Ангиллын босго — 2021 Accelerate State of DevOps report дээр тулгуурласан.
#   Deployment Frequency : Elite >=1/өдөр (on-demand), High >=1/7хоног,
#                          Medium >=1/сар (30 хоног), Low <1/сар
#   Lead Time (цаг)      : Elite <1ц, High <=168ц (1 долоо хоног),
#                          Medium <=4380ц (~6 сар), Low >6 сар
#                          (1ц–1өдөр завсрыг High-д, 1 долоо хоног–1 сарыг High/Medium
#                           зааг дээр High-д оруулсан: 2021 тайлан High=1 өдөр–1 долоо хоног,
#                           Medium=1 сар–6 сар гэдэг тул завсар үлдэнэ)
#   Change Failure Rate  : Elite <=15%, High <=30% (2021-д High/Medium ижил 16–30%
#                          тул "High" гэж ангилна), Medium <=45%, Low >45%
#   Time to Restore (цаг): Elite <1ц, High <24ц, Medium <168ц (1 долоо хоног),
#                          Low >=1 долоо хоног (1 долоо хоног–6 сарыг Low-д оруулав)
# ---------------------------------------------------------------------------
THRESHOLDS = {
    "df_per_day": [("Elite", 1.0), ("High", 1 / 7), ("Medium", 1 / 30)],   # >= босго
    "lead_h": [("Elite", 1), ("High", 168), ("Medium", 4380)],            # <= босго (Elite нь <)
    "cfr_pct": [("Elite", 15), ("High", 30), ("Medium", 45)],             # <= босго
    "restore_h": [("Elite", 1), ("High", 24), ("Medium", 168)],           # < босго
}
NA = "Мэдээлэлгүй"


def classify_df(per_day):
    for name, lim in THRESHOLDS["df_per_day"]:
        if per_day >= lim:
            return name
    return "Low"


def classify_lead(hours):
    if hours is None:
        return NA
    t = THRESHOLDS["lead_h"]
    if hours < t[0][1]:
        return "Elite"
    for name, lim in t[1:]:
        if hours <= lim:
            return name
    return "Low"


def classify_cfr(pct):
    if pct is None:
        return NA
    for name, lim in THRESHOLDS["cfr_pct"]:
        if pct <= lim:
            return name
    return "Low"


def classify_restore(hours):
    if hours is None:
        return NA
    for name, lim in THRESHOLDS["restore_h"]:
        if hours < lim:
            return name
    return "Low"


# ---------------------------------------------------------------------------
class Deploy:
    def __init__(self, sha, time, subject, lead_h=None, failed=False,
                 fixed_by="", restore_h=None):
        self.sha, self.time, self.subject = sha, time, subject
        self.lead_h, self.failed = lead_h, failed
        self.fixed_by, self.restore_h = fixed_by, restore_h


def parse_dt(s):
    s = s.strip()
    d = datetime.fromisoformat(s.replace("Z", "+00:00"))
    if d.tzinfo is None:
        d = d.replace(tzinfo=timezone.utc)
    return d


def hours(a, b):
    return (b - a).total_seconds() / 3600.0


def run(cmd, cwd=None):
    return subprocess.run(cmd, cwd=cwd, check=True, capture_output=True,
                          text=True, encoding="utf-8").stdout


def match_failures(deploys):
    """Хуучин->шинэ эрэмбэтэй deploy жагсаалтад fix commit-ээр failure тэмдэглэнэ."""
    last_ok = None
    for i, d in enumerate(deploys):
        if FIX_PATTERN.search(d.subject):
            target = None
            m = REVERT_SUBJECT.match(d.subject)
            if m:
                for p in reversed(deploys[:i]):
                    if p.subject.strip() == m.group(1).strip():
                        target = p
                        break
            if target is None:
                target = last_ok
            if target is not None and not target.failed:
                target.failed = True
                target.fixed_by = d.sha
                target.restore_h = hours(target.time, d.time)
            continue  # fix commit өөрөө failed болохгүй, last_ok-г шинэчлэхгүй
        last_ok = d


# ---------------------------------------------------------------------------
def git_author_date(repo, sha):
    """Commit-ийн (merge бол merge доторх хамгийн эрт) author date."""
    parents = run(["git", "log", "-1", "--format=%P", sha], repo).split()
    if len(parents) > 1:
        out = run(["git", "log", "--format=%aI", f"{sha}^1..{sha}"], repo).split()
        return min(parse_dt(x) for x in out)
    return parse_dt(run(["git", "log", "-1", "--format=%aI", sha], repo).strip())


def load_git(args):
    cmd = ["git", "log", "--first-parent", "--reverse", args.branch,
           "--format=%H%x1f%aI%x1f%cI%x1f%P%x1f%s"]
    if args.since:
        cmd.append(f"--since={args.since}")
    if args.until:
        cmd.append(f"--until={args.until}")
    deploys = []
    for line in run(cmd, args.repo).splitlines():
        sha, ad, cd, parents, subj = line.split("\x1f", 4)
        a, c = parse_dt(ad), parse_dt(cd)
        if len(parents.split()) > 1:
            a = git_author_date(args.repo, sha)
        deploys.append(Deploy(sha[:7], c, subj, max(0.0, hours(a, c))))
    match_failures(deploys)
    return deploys


def load_ci(args):
    if args.ci_json:
        with open(args.ci_json, encoding="utf-8") as f:
            runs = json.load(f)
    else:
        runs = json.loads(run([
            "gh", "run", "list", "--workflow", "CI", "--branch", args.branch,
            "--limit", "200", "--json",
            "databaseId,headSha,conclusion,createdAt,updatedAt,event,displayTitle",
        ], args.repo))
    runs = [r for r in runs if r.get("event") == "push"
            and r.get("conclusion") in ("success", "failure")]
    runs.sort(key=lambda r: r["createdAt"])
    deploys, upd = [], []
    for r in runs:
        t, u = parse_dt(r["createdAt"]), parse_dt(r["updatedAt"])
        if args.since and t < parse_dt(args.since):
            continue
        if args.until and t > parse_dt(args.until):
            continue
        try:
            lead = max(0.0, hours(git_author_date(args.repo, r["headSha"]), t))
        except Exception:
            lead = None
        d = Deploy(r["headSha"][:7], t, r.get("displayTitle", ""), lead,
                   failed=r["conclusion"] == "failure")
        deploys.append(d)
        upd.append(u)
    for i, d in enumerate(deploys):
        if d.failed:
            for j in range(i + 1, len(deploys)):
                if not deploys[j].failed:
                    d.fixed_by = deploys[j].sha
                    d.restore_h = hours(d.time, upd[j])
                    break
    return deploys


def load_sample(args):
    if not args.sample:
        sys.exit("--source sample үед --sample PATH шаардлагатай")
    deploys = []
    with open(args.sample, encoding="utf-8-sig", newline="") as f:
        for row in csv.DictReader(f):
            ct, dt = parse_dt(row["commit_time"]), parse_dt(row["deploy_time"])
            failed = row["failed"].strip().lower() in ("yes", "1", "true", "y", "тийм")
            d = Deploy(row["deploy_id"].strip(), dt, "", max(0.0, hours(ct, dt)), failed)
            if failed and row.get("restored_time", "").strip():
                start = parse_dt(row["incident_start"]) if row.get("incident_start", "").strip() else dt
                d.restore_h = hours(start, parse_dt(row["restored_time"]))
                d.fixed_by = "restored"
            deploys.append(d)
    deploys.sort(key=lambda d: d.time)
    return deploys


# ---------------------------------------------------------------------------
def compute(deploys, since=None, until=None):
    n = len(deploys)
    if n == 0:
        sys.exit("Deploy олдсонгүй")
    start = parse_dt(since) if since else deploys[0].time
    end = parse_dt(until) if until else deploys[-1].time
    days = max(1.0, (end - start).total_seconds() / 86400.0)
    per_day = n / days
    leads = [d.lead_h for d in deploys if d.lead_h is not None]
    rest = [d.restore_h for d in deploys if d.failed and d.restore_h is not None]
    failed = sum(1 for d in deploys if d.failed)
    cfr = failed / n * 100
    med = lambda x: statistics.median(x) if x else None
    avg = lambda x: statistics.mean(x) if x else None
    return {
        "n": n, "days": days, "per_day": per_day, "per_week": per_day * 7,
        "lead_med": med(leads), "lead_avg": avg(leads),
        "failed": failed, "cfr": cfr, "restored": len(rest),
        "rest_med": med(rest), "rest_avg": avg(rest),
        "start": start, "end": end,
    }


def fmt(v, nd=2):
    return NA if v is None else f"{v:.{nd}f}"


def summary_rows(m):
    return [
        ["Deployment Frequency", fmt(m["per_day"]), "deploy/өдөр", classify_df(m["per_day"]),
         f"7 хоногт {fmt(m['per_week'], 1)} deploy"],
        ["Lead Time for Changes (медиан)", fmt(m["lead_med"]), "цаг", classify_lead(m["lead_med"]),
         "Ангиллыг медианаар тодорхойлно"],
        ["Lead Time for Changes (дундаж)", fmt(m["lead_avg"]), "цаг", "", ""],
        ["Change Failure Rate", fmt(m["cfr"], 1), "%", classify_cfr(m["cfr"]),
         f"{m['failed']} / {m['n']} deploy амжилтгүй"],
        ["Time to Restore Service (медиан)", fmt(m["rest_med"]), "цаг", classify_restore(m["rest_med"]),
         f"{m['restored']} сэргээгдсэн failure"],
        ["Time to Restore Service (дундаж)", fmt(m["rest_avg"]), "цаг", "", ""],
        ["Нийт deploy", str(m["n"]), "ш", "", ""],
        ["Хугацаа", fmt(m["days"], 1), "хоног",
         "", f"{m['start'].date()} .. {m['end'].date()}"],
    ]


HEAD = ["Үзүүлэлт", "Утга", "Нэгж", "Ангилал", "Тайлбар"]


def write_csv(path, header, rows):
    with open(path, "w", encoding="utf-8-sig", newline="") as f:
        w = csv.writer(f)
        w.writerow(header)
        w.writerows(rows)


def md_table(header, rows):
    out = ["| " + " | ".join(header) + " |", "|" + "---|" * len(header)]
    out += ["| " + " | ".join(str(c) for c in r) + " |" for r in rows]
    return "\n".join(out)


def write_outputs(args, deploys, m):
    os.makedirs(args.out, exist_ok=True)
    rows = summary_rows(m)
    write_csv(os.path.join(args.out, "dora_summary.csv"), HEAD, rows)
    dh = ["sha", "time", "subject", "lead_time_h", "failed", "fixed_by", "restore_h"]
    drows = [[d.sha, d.time.isoformat(), d.subject, fmt(d.lead_h),
              "yes" if d.failed else "no", d.fixed_by, fmt(d.restore_h) if d.restore_h is not None else ""]
             for d in deploys]
    write_csv(os.path.join(args.out, "deployments.csv"), dh, drows)

    thr = [
        ["Deployment Frequency", ">= 1/өдөр", ">= 1/7хоног", ">= 1/сар", "< 1/сар"],
        ["Lead Time for Changes", "< 1 цаг", "<= 1 долоо хоног", "<= ~6 сар", "> 6 сар"],
        ["Change Failure Rate", "0–15%", "16–30%", "31–45%", "> 45%"],
        ["Time to Restore", "< 1 цаг", "< 1 өдөр", "< 1 долоо хоног", ">= 1 долоо хоног"],
    ]
    md = [
        "# DORA тайлан", "",
        f"- Эх сурвалж: `{args.source}`",
        f"- Салбар: `{args.branch}`" if args.source != "sample" else f"- Өгөгдөл: `{args.sample}`",
        f"- Хугацаа: {m['start'].date()} .. {m['end'].date()} ({m['days']:.1f} хоног)", "",
        "## Дүн", "", md_table(HEAD, rows), "",
        "## Ангиллын босго (2021 Accelerate State of DevOps)", "",
        md_table(["Үзүүлэлт", "Elite", "High", "Medium", "Low"], thr), "",
        "## Тодорхойлолт", "",
        "- Deploy: git горимд main-ийн first-parent commit бүр; ci горимд main дээрх push CI run бүр.",
        "- Lead time: deploy цаг - author date (merge бол merge доторх хамгийн эрт author date).",
        "- Failure: git горимд `fix|hotfix|revert|засв|засав|алдаа` сэдэвтэй дараагийн commit өмнөх deploy-г "
        "failed болгоно; ci горимд conclusion=failure.",
        "- Restore: git: fix commit цаг - failed deploy цаг; ci: failed run эхэлснээс дараагийн амжилттай run дуустал.",
        "- Хязгаарлалт: тусдаа CD байхгүй, fix таних нь heuristic, шууд push тул lead time богино.", "",
    ]
    with open(os.path.join(args.out, "dora_report.md"), "w", encoding="utf-8") as f:
        f.write("\n".join(md))
    try:
        import openpyxl
        wb = openpyxl.Workbook()
        ws = wb.active
        ws.title = "Summary"
        ws.append(HEAD)
        for r in rows:
            ws.append(r)
        ws2 = wb.create_sheet("Deployments")
        ws2.append(dh)
        for r in drows:
            ws2.append(r)
        wb.save(os.path.join(args.out, "dora.xlsx"))
    except ImportError:
        print("(openpyxl байхгүй тул .xlsx үүсгээгүй; CSV-г Excel/Sheets-ээр нээнэ үү)")


def main():
    p = argparse.ArgumentParser(description="DORA 4 үзүүлэлт тооцоолох")
    p.add_argument("--repo")
    p.add_argument("--branch", default="main")
    p.add_argument("--since")
    p.add_argument("--until")
    p.add_argument("--out", default="dora/out")
    p.add_argument("--source", choices=["git", "ci", "sample"], default="git")
    p.add_argument("--ci-json")
    p.add_argument("--sample")
    args = p.parse_args()
    if not args.repo:
        args.repo = run(["git", "rev-parse", "--show-toplevel"]).strip()
    loader = {"git": load_git, "ci": load_ci, "sample": load_sample}[args.source]
    deploys = loader(args)
    m = compute(deploys, args.since, args.until)
    write_outputs(args, deploys, m)
    print(f"DORA ({args.source}) — {m['start'].date()} .. {m['end'].date()}\n")
    print(md_table(HEAD, summary_rows(m)))
    print(f"\nГаралт: {args.out}/")


if __name__ == "__main__":
    main()
