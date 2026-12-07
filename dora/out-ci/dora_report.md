# DORA тайлан

- Эх сурвалж: `ci`
- Салбар: `main`
- Хугацаа: 2026-11-16 .. 2026-12-01 (14.7 хоног)

## Дүн

| Үзүүлэлт | Утга | Нэгж | Ангилал | Тайлбар |
|---|---|---|---|---|
| Deployment Frequency | 0.68 | deploy/өдөр | High | 7 хоногт 4.8 deploy |
| Lead Time for Changes (медиан) | 0.05 | цаг | Elite | Ангиллыг медианаар тодорхойлно |
| Lead Time for Changes (дундаж) | 0.45 | цаг |  |  |
| Change Failure Rate | 90.0 | % | Low | 9 / 10 deploy амжилтгүй |
| Time to Restore Service (медиан) | Мэдээлэлгүй | цаг | Мэдээлэлгүй | 0 сэргээгдсэн failure |
| Time to Restore Service (дундаж) | Мэдээлэлгүй | цаг |  |  |
| Нийт deploy | 10 | ш |  |  |
| Хугацаа | 14.7 | хоног |  | 2026-11-16 .. 2026-12-01 |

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
