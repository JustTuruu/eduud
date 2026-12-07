# DORA тайлан

- Эх сурвалж: `git`
- Салбар: `main`
- Хугацаа: 2026-10-20 .. 2026-12-06 (47.1 хоног)

## Дүн

| Үзүүлэлт | Утга | Нэгж | Ангилал | Тайлбар |
|---|---|---|---|---|
| Deployment Frequency | 1.51 | deploy/өдөр | Elite | 7 хоногт 10.5 deploy |
| Lead Time for Changes (медиан) | 0.00 | цаг | Elite | Ангиллыг медианаар тодорхойлно |
| Lead Time for Changes (дундаж) | 0.00 | цаг |  |  |
| Change Failure Rate | 12.7 | % | Elite | 9 / 71 deploy амжилтгүй |
| Time to Restore Service (медиан) | 0.29 | цаг | Elite | 9 сэргээгдсэн failure |
| Time to Restore Service (дундаж) | 20.69 | цаг |  |  |
| Нийт deploy | 71 | ш |  |  |
| Хугацаа | 47.1 | хоног |  | 2026-10-20 .. 2026-12-06 |

## Ангиллын босго (2021 Accelerate State of DevOps)

| Үзүүлэлт | Elite | High | Medium | Low |
|---|---|---|---|---|
| Deployment Frequency | >= 1/өдөр | >= 1/7хоног | >= 1/сар | < 1/сар |
| Lead Time for Changes | < 1 цаг | <= 1 долоо хоног | <= ~6 сар | > 6 сар |
| Change Failure Rate | 0–15% | 16–30% | 31–45% | > 45% |
| Time to Restore | < 1 цаг | < 1 өдөр | < 1 долоо хоног | >= 1 долоо хоног |

## Тодорхойлолт

- Deploy: git горимд main-ийн first-parent commit бүр; ci горимд main дээрх push CI run бүр.
- Lead time: deploy цаг - author date (merge бол merge доторх хамгийн эрт author date).
- Failure: git горимд `fix|hotfix|revert|засв|засав|алдаа` сэдэвтэй дараагийн commit өмнөх deploy-г failed болгоно; ci горимд conclusion=failure.
- Restore: git: fix commit цаг - failed deploy цаг; ci: failed run эхэлснээс дараагийн амжилттай run дуустал.
- Хязгаарлалт: тусдаа CD байхгүй, fix таних нь heuristic, шууд push тул lead time богино.
