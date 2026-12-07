# Lab 14 — DORA metrics ба Sprint Retrospective

> Ноорог. `<!-- TODO: багаараа засаж бөглөнө -->` тэмдэглэгээтэй хэсгийг баг өөрөө засна.

## 1. Хурлын мэдээлэл

| Талбар | Утга |
|---|---|
| Sprint хугацаа | 2026-10-20 .. 2026-12-06 (Lab 1–13) |
| Баг | `<!-- TODO: гишүүдийн нэр -->` |
| Facilitator | `<!-- TODO -->` |
| Огноо | `<!-- TODO -->` |
| Формат | Сайн болсон / Сайжруулах / Өөрчлөх (3 асуулт) |

## 2. DORA-аас харагдсан зүйлс

Бүрэн тайлан: [`dora/out/dora_report.md`](../../dora/out/dora_report.md), CI: [`dora/out-ci/dora_report.md`](../../dora/out-ci/dora_report.md), аргачлал: [`dora/README.md`](../../dora/README.md).

| Үзүүлэлт | Git (71 deploy) | Ангилал | CI (10 run) | Ангилал |
|---|---|---|---|---|
| Deployment Frequency | 1.51/өдөр | Elite | 0.68/өдөр | High |
| Lead Time (медиан) | 0.00 ц | Elite* | 0.05 ц | Elite* |
| Change Failure Rate | 12.7% | Elite | 90% | Low |
| Time to Restore (медиан) | 0.29 ц | Elite | сэргээгдсэнгүй | - |

\* Шууд push тул хиймэл; PR/review байхгүйн үр дүн.

Дүгнэлт: git-ийн heuristic CFR сайн харагдаж байгаа ч CI-ийн бодит дүн (main дээрх 10 run-ийн 9 нь failure, амжилттай нь зөвхөн 2026-11-16-ны анхных) эсрэгээр. Өөрөөр хэлбэл хурдтай хүргэж байгаа боловч чанарын хаалт (CI green) мөрдөгдөөгүй.

## 3. Retrospective

### 3.1 Юу сайн болсон бэ?
<!-- TODO: багаараа засаж бөглөнө -->
- Kafka bid pipeline болон k6 ачааллын туршилтын харнесс (kafka vs direct) хийж, үр дүнг баримтжуулсан.
- CI (GitHub Actions) ба PMD/lint, OSV dependency scan, Dependabot нэмсэн (Lab 10–11).
- Өдөрт ~1.5 commit — жижиг алхмаар тогтмол хүргэсэн.
- Unit test (AAA, Mockito) нэмж, idempotent төлбөрийн логик шалгасан.

### 3.2 Юуг сайжруулах вэ?
<!-- TODO: багаараа засаж бөглөнө -->
- main дээрх CI 10 run-ийн 9 нь улаан байхад push үргэлжилсэн.
- UI-ийн `fix`/засварын commit олон (12 орчим fix-тэй commit, ихэнх нь дизайн/UI) — шалгалтгүй шууд main-д орсон.
- PR/code review байхгүй, шууд push хийсэн тул Lead time хэмжигдэхгүй.
- Тусдаа CD/release байхгүй: "deploy" гэж юу болохыг commit-оор л тодорхойлсон.
- Commit-ийн сэдэв нэг загварт байхгүй (fix-ийг автоматаар таних боломж хязгаарлагдмал).

### 3.3 Дараагийн удаа юуг өөрчлөх вэ?
<!-- TODO: багаараа засаж бөглөнө -->
- Push хийхээс өмнө локалд тест/lint ажиллуулдаг болох.
- Main-д шууд push хийхгүй, PR + CI green шаардлагатай болгох.
- Conventional Commits (`feat:`, `fix:`) мөрдөж fix-ийг найдвартай хянах.
- k6 smoke шалгалтыг CI-д оруулах.

## 4. Action items

| № | Алхам | Хариуцагч | Хугацаа | Хэмжүүр (DORA) |
|---|---|---|---|---|
| 1 | `main`-д branch protection + PR заавал, CI green байж merge хийх | `<!-- TODO -->` | `<!-- TODO -->` | CFR (CI failure хувь 90% -> <15%) |
| 2 | Conventional Commits (`feat:`/`fix:`) мөрдөж `dora.py`-д fix-ийг бодитоор таниулах | `<!-- TODO -->` | `<!-- TODO -->` | CFR, TTR-ийн нарийвчлал |
| 3 | Жижиг, нэг зорилготой commit/PR (өдөрт 1+ merge) | `<!-- TODO -->` | `<!-- TODO -->` | DF, Lead Time (PR-аар бодитоор хэмжигдэнэ) |
| 4 | Tag-тай release-тэй энгийн CD pipeline нэмж, production deploy-г тодорхой болгох | `<!-- TODO -->` | `<!-- TODO -->` | DF, TTR (rollback хурд) |
| 5 | k6 smoke шалгалтыг CI-д ажиллуулах | `<!-- TODO -->` | `<!-- TODO -->` | CFR |

Дараагийн sprint-ийн төгсгөлд `python3 dora/dora.py` дахин ажиллуулж өөрчлөлтийг харьцуулна.
