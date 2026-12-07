# DORA metrics — E-Duud (Lab 14)

## DORA гэж юу вэ
DevOps Research and Assessment (DORA) нь програм хангамж хүргэлтийн гүйцэтгэлийг хэмжих 4 үзүүлэлт санал болгодог:

| Үзүүлэлт | Томьёо |
|---|---|
| Deployment Frequency (DF) | нийт deploy / хугацаа (хоногоор) |
| Lead Time for Changes (LT) | deploy цаг − commit-ийн author date (медиан, дундаж) |
| Change Failure Rate (CFR) | амжилтгүй deploy / нийт deploy × 100% |
| Time to Restore Service (TTR) | сэргээсэн цаг − failed deploy цаг (медиан, дундаж) |

## Энэ репод яаж тодорхойлсон бэ
Төсөлд тусдаа CD (production deploy) байхгүй: `main` руу push хийхэд CI ажиллана. Иймд "main-д орсон = deploy хийгдсэн" гэж үзнэ.

**`--source git` (үндсэн)**
- Deploy = `main`-ийн first-parent түүхийн commit бүр; цаг = committer date.
- Lead time = committer date − author date; merge commit бол `git log A^1..A` дахь хамгийн эрт author date.
- Failure: commit-ийн сэдэв `FIX_PATTERN`-д таарвал (`fix|hotfix|revert`, `Revert "..."`, `засв`, `засав`, `засвар`, `алдаа`) тэр fix commit-ийн ӨМНӨХ хамгийн сүүлийн fix биш deploy-г "failed" гэж тооцно. `Revert "X"` бол X сэдэвтэй commit-ийг эхэлж хайна.
- Дараалсан олон fix нэг failure-д хамаарна: эхний fix сэргээнэ.
- TTR = fix commit цаг − failed deploy цаг.

**`--source ci`**
- Deploy = `main` дээрх push үйл явдалтай CI run (`gh run list --workflow CI --branch main`), failure = `conclusion == failure`.
- Restore = failed run-ийн `createdAt` → дараагийн амжилттай run-ийн `updatedAt`. Дараа нь амжилттай run байхгүй бол сэргээгдээгүй гэж үзэж TTR-д оруулахгүй.
- Lead time-г git-ээс (headSha → author date) авна. Хуучин JSON ашиглах бол `--ci-json PATH`.

**`--source sample`**
- Багшийн CSV-г шууд ашиглана: `deploy_id, commit_time, deploy_time, failed(yes/no|1/0), incident_start, restored_time`.
- LT = deploy_time − commit_time; TTR = restored_time − incident_start (хоосон бол deploy_time).

## Хязгаарлалт
- Тусдаа production deploy/CD байхгүй; "deploy" нь main-д орсон commit.
- Шууд push тул author date ≈ commit date, Lead time ойролцоогоор 0 гарна (код review/PR хугацаа хэмжигдэхгүй).
- Fix таних нь heuristic: commit сэдвийн үг, "өмнөх commit эвдэрсэн" гэсэн таамаглал. Жишээ нь "засвар" үгтэй ямар ч commit fix гэж тоологдоно.
- CI-д зөвхөн сүүлийн 10 run байна (CI 2026-11-16-аас эхэлсэн), өгөгдөл бага.
- Оюутны жижиг багийн төсөл тул статистикийн хувьд найдвартай биш; тоог чиг хандлагыг харахад ашиглана.

## Ангиллын босго
2021 Accelerate State of DevOps report дээр тулгуурлав. Тайлан дахь давхцал/завсрыг дараах байдлаар шийдсэн:

| Үзүүлэлт | Elite | High | Medium | Low |
|---|---|---|---|---|
| Deployment Frequency | ≥ 1/өдөр | ≥ 1/7 хоног | ≥ 1/сар | < 1/сар |
| Lead Time (медиан) | < 1 цаг | ≤ 1 долоо хоног | ≤ ~6 сар | > 6 сар |
| Change Failure Rate | 0–15% | 16–30% | 31–45% | > 45% |
| Time to Restore (медиан) | < 1 цаг | < 1 өдөр | < 1 долоо хоног | ≥ 1 долоо хоног |

Шийдсэн зүйлс: (1) 2021 тайланд CFR-ийн High ба Medium хоёулаа 16–30% тул 16–30%-ийг "High", 31–45%-ийг "Medium", > 45%-ийг "Low" гэсэн. (2) Lead time-ийн 1 цаг–1 өдрийн завсрыг High-д оруулсан. (3) TTR-ийн 1 долоо хоног–6 сарыг Low-д оруулсан. Босго нь `dora.py` дахь `THRESHOLDS` хүснэгтэд байгаа тул хялбар өөрчилнө.

## Ажиллуулах
```bash
python3 dora/dora.py                                   # git (үндсэн) -> dora/out
python3 dora/dora.py --source ci --out dora/out-ci     # GitHub Actions (gh шаардлагатай)
python3 dora/dora.py --source sample --sample dora/sample_deployments.csv --out dora/out-sample
python3 dora/dora.py --since 2026-11-01 --until 2026-12-01
python3 -m unittest dora/test_dora.py                  # тест
```
Гаралт: `dora_summary.csv` (үндсэн хүснэгт), `deployments.csv`, `dora_report.md`, ба `openpyxl` суусан бол `dora.xlsx`.

**Excel**: CSV-г `utf-8-sig` кодчилолтой тул Excel-д шууд нээхэд кирилл зөв харагдана.
**Google Sheets**: File → Import → Upload → `dora_summary.csv` → "Replace spreadsheet" (эсвэл "Insert new sheet").

## Үр дүн
Хэмжсэн огноо: 2026-12-07. Нийт 71 commit.

**Git (2026-10-20 .. 2026-12-06, 47.1 хоног)** — `dora/out/dora_summary.csv`

| Үзүүлэлт | Утга | Ангилал |
|---|---|---|
| Deployment Frequency | 1.51 deploy/өдөр (7 хоногт ~10.5) | Elite |
| Lead Time (медиан / дундаж) | 0.00 ц / 0.00 ц | Elite (шууд push тул хиймэл) |
| Change Failure Rate | 12.7% (9/71) | Elite |
| Time to Restore (медиан / дундаж) | 0.29 ц / 20.69 ц | Elite (медиан) |

**CI (2026-11-16 .. 2026-12-01, 10 run)** — `dora/out-ci/dora_summary.csv`

| Үзүүлэлт | Утга | Ангилал |
|---|---|---|
| Deployment Frequency | 0.68 deploy/өдөр | High |
| Lead Time (медиан / дундаж) | 0.05 ц / 0.45 ц | Elite |
| Change Failure Rate | 90% (9/10 CI run failure) | Low |
| Time to Restore | сэргээгдсэн run байхгүй (main дээрх сүүлийн амжилттай run нь 2026-11-16) | Мэдээлэлгүй |

**Sample (`dora/sample_deployments.csv`, 12 мөр)**: DF 0.58/өдөр (High), LT медиан 20.3 ц (High), CFR 25% (High), TTR медиан 2.6 ц (High).

Тайлбар: git-ийн CFR (12.7%) нь commit сэдвийн heuristic дээр суурилсан тул CI-ийн бодит failure (90%)-аас хавьгүй өөдрөг. Main дээрх CI ихэнхдээ улаан байсан ч код үргэлжлүүлэн push хийгдсэн нь гол сайжруулах зүйл (retrospective-ийг үз: `docs/labs/lab14-retrospective.md`).
