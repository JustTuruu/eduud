# DORA тайлан

- Эх сурвалж: `sample`
- Өгөгдөл: `dora/sample_deployments.csv`
- Хугацаа: 2026-11-02 .. 2026-11-23 (20.8 хоног)

## Дүн

| Үзүүлэлт | Утга | Нэгж | Ангилал | Тайлбар |
|---|---|---|---|---|
| Deployment Frequency | 0.58 | deploy/өдөр | High | 7 хоногт 4.0 deploy |
| Lead Time for Changes (медиан) | 20.29 | цаг | High | Ангиллыг медианаар тодорхойлно |
| Lead Time for Changes (дундаж) | 22.10 | цаг |  |  |
| Change Failure Rate | 25.0 | % | High | 3 / 12 deploy амжилтгүй |
| Time to Restore Service (медиан) | 2.58 | цаг | High | 3 сэргээгдсэн failure |
| Time to Restore Service (дундаж) | 3.83 | цаг |  |  |
| Нийт deploy | 12 | ш |  |  |
| Хугацаа | 20.8 | хоног |  | 2026-11-02 .. 2026-11-23 |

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
