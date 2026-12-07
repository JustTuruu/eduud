// k6 load test: POST /auctions/{id}/bid  (BID_MODE=kafka | direct харьцуулалт)
//
// Орчны хувьсагч (run.sh дамжуулна):
//   BASE_URL     http://localhost:3100
//   AUCTION_IDS  таслалаар тусгаарласан auction id-ууд (seed-loadtest-ийн гаралт)
//   PROFILE      ramp (анхдагч) | hot | demo (monitoring/load.sh: 5->30->80->150->10 rps, ~4 мин)
//   BID_MODE     kafka | direct  (хүлээгдэх HTTP статус: 202 | 200)
//   RESULTS_DIR  summary JSON бичих хавтас
//   USERS        нэвтрүүлэх хэрэглэгчийн тоо (анхдагч 300), утас 90100000+i
//   PASSWORD     loadtest123 (SeedRunner.LOADTEST_PASSWORD)
//   SMOKE=1      10 секундын, 20 rps-ийн жижиг туршилт (harness шалгах)
//
// Ангилал:
//   accepted - 2xx (kafka: 202 PENDING, direct: 200)
//   rejected - 4xx домэйн татгалзал (400 ...) - алдаа биш
//   errors   - 5xx, сүлжээний алдаа, 401 гэх мэт санаандгүй статус
import http from 'k6/http';
import { check, fail } from 'k6';
import { Counter, Rate } from 'k6/metrics';

const BASE_URL = __ENV.BASE_URL || 'http://localhost:3100';
const PROFILE = __ENV.PROFILE || 'ramp';
const MODE = __ENV.BID_MODE || 'kafka';
const USERS = parseInt(__ENV.USERS || '300', 10);
const PASSWORD = __ENV.PASSWORD || 'loadtest123';
const RESULTS_DIR = __ENV.RESULTS_DIR || '.';
const SMOKE = __ENV.SMOKE === '1';
const LOGIN_CHUNK = parseInt(__ENV.LOGIN_CHUNK || '20', 10);
const AUCTION_IDS = (__ENV.AUCTION_IDS || '').split(',').filter((s) => s);
const EXPECTED_OK = MODE === 'direct' ? 200 : 202;

if (AUCTION_IDS.length === 0) fail('AUCTION_IDS хоосон байна');

// Хэрэглэгчийн тусгай метрикүүд
const accepted = new Counter('bid_accepted');
const rejected = new Counter('bid_rejected');
const errors = new Counter('bid_errors');
const errorRate = new Rate('bid_error_rate');

// 400/401/... нь k6-ийн http_req_failed-д алдаа болохгүй: 200/202/400 хүлээгдэх статус
http.setResponseCallback(http.expectedStatuses(200, 202, 400));

// ---------- Профайл (scenario) ----------
// ramp: 100 -> 300 -> 600 -> 1000 -> 1500 rps, шат бүр 30с, хооронд 5с өсөлт (нийт 170с)
const RAMP_LEVELS = [100, 300, 600, 1000, 1500];
const STAGE_SEC = 30;
const RAMP_SEC = 5;
function rampStages() {
  const st = [{ target: RAMP_LEVELS[0], duration: `${STAGE_SEC}s` }];
  for (let i = 1; i < RAMP_LEVELS.length; i++) {
    st.push({ target: RAMP_LEVELS[i], duration: `${RAMP_SEC}s` });
    st.push({ target: RAMP_LEVELS[i], duration: `${STAGE_SEC}s` });
  }
  return st;
}

function buildScenarios() {
  if (SMOKE) {
    return {
      bids: {
        executor: 'constant-arrival-rate',
        rate: 20, timeUnit: '1s', duration: '10s',
        preAllocatedVUs: 50, maxVUs: 100,
      },
    };
  }
  if (PROFILE === 'hot') {
    // Soft-close-ийн burst: НЭГ auction дээр 300 rps
    return {
      bids: {
        executor: 'constant-arrival-rate',
        rate: 300, timeUnit: '1s', duration: '30s',
        preAllocatedVUs: 400, maxVUs: 1500,
      },
    };
  }
  if (PROFILE === 'demo') {
    // Grafana-д үзүүлэх хөнгөн ачаалал: өсөлт -> тогтвортой -> оргил (spike) -> буурна
    return {
      bids: {
        executor: 'ramping-arrival-rate',
        startRate: 5, timeUnit: '1s',
        preAllocatedVUs: 50, maxVUs: 300,
        stages: [
          { target: 30, duration: '1m' },
          { target: 80, duration: '10s' },
          { target: 80, duration: '1m' },
          { target: 150, duration: '10s' },
          { target: 150, duration: '30s' },
          { target: 10, duration: '10s' },
          { target: 10, duration: '1m' },
        ],
      },
    };
  }
  return {
    bids: {
      executor: 'ramping-arrival-rate',
      startRate: RAMP_LEVELS[0], timeUnit: '1s',
      preAllocatedVUs: 400, maxVUs: 1500,
      stages: rampStages(),
    },
  };
}

// Шат бүрийн (stage tag) дэд метрик summary-д гарч ирэхийн тулд хоосон threshold (abort хийхгүй)
const thresholds = {};
for (let i = 1; i <= RAMP_LEVELS.length; i++) {
  thresholds[`http_req_duration{stage:s${i}}`] = ['max>=0'];
  thresholds[`bid_accepted{stage:s${i}}`] = ['count>=0'];
  thresholds[`bid_rejected{stage:s${i}}`] = ['count>=0'];
  thresholds[`bid_errors{stage:s${i}}`] = ['count>=0'];
}
thresholds['http_req_duration{name:bid}'] = ['max>=0']; // зөвхөн bid хүсэлт (login-гүй)

export const options = {
  scenarios: buildScenarios(),
  thresholds,
  // k6 өөрийн summary-г хэвлэхгүй, handleSummary-ээр өөрсдөө гаргана
  summaryTrendStats: ['avg', 'min', 'med', 'p(90)', 'p(95)', 'p(99)', 'max'],
  discardResponseBodies: true,
};

// ---------- setup: бүх хэрэглэгчийг нэг удаа нэвтрүүлнэ ----------
export function setup() {
  const tokens = [];
  const t0 = Date.now();
  for (let from = 0; from < USERS; from += LOGIN_CHUNK) {
    const reqs = [];
    for (let i = from; i < Math.min(from + LOGIN_CHUNK, USERS); i++) {
      reqs.push({
        method: 'POST',
        url: `${BASE_URL}/auth/login`,
        body: JSON.stringify({ phone: String(90100000 + i), password: PASSWORD }),
        params: {
          headers: { 'Content-Type': 'application/json' },
          responseType: 'text', // setup дотор body хэрэгтэй
          tags: { name: 'login' },
        },
      });
    }
    const res = http.batch(reqs);
    for (const r of res) {
      if (r.status !== 200) fail(`login амжилтгүй: ${r.status} ${r.body}`);
      tokens.push(JSON.parse(r.body).accessToken);
    }
  }
  console.log(`setup: ${tokens.length} хэрэглэгч нэвтэрлээ (${Date.now() - t0} мс)`);
  // startMs: setup дууссан агшин - шатны tag тооцоход
  return { tokens, startMs: Date.now() };
}

function stageOf(startMs) {
  if (SMOKE || PROFILE === 'hot' || PROFILE === 'demo') return 's1';
  const t = (Date.now() - startMs) / 1000;
  const idx = Math.min(RAMP_LEVELS.length - 1, Math.floor(t / (STAGE_SEC + RAMP_SEC)));
  return `s${idx + 1}`;
}

// ---------- iteration: нэг санал ----------
export default function (data) {
  const token = data.tokens[Math.floor(Math.random() * data.tokens.length)];
  // hot: бүгд эхний auction; ramp: санамсаргүй auction
  const auctionId =
    PROFILE === 'hot' && !SMOKE
      ? AUCTION_IDS[0]
      : AUCTION_IDS[Math.floor(Math.random() * AUCTION_IDS.length)];
  const stage = stageOf(data.startMs);

  const res = http.post(`${BASE_URL}/auctions/${auctionId}/bid`, '{}', {
    headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${token}` },
    tags: { name: 'bid', stage },
  });

  const s = res.status;
  const isOk = s === EXPECTED_OK;
  const isRejected = s === 400; // домэйн татгалзал (NO_TOKENS, NOT_LIVE ...)
  check(res, {
    [`status ${EXPECTED_OK} эсвэл 400 (татгалзал)`]: () => isOk || isRejected,
  }, { stage });

  if (isOk) accepted.add(1, { stage });
  else if (isRejected) rejected.add(1, { stage });
  else errors.add(1, { stage }); // 5xx, 0 (сүлжээ), 401, эсвэл горимд таарахгүй 2xx
  errorRate.add(!(isOk || isRejected), { stage });
}

// ---------- Тайлан ----------
function val(m, k) {
  return m && m.values && m.values[k] !== undefined ? m.values[k] : 0;
}
function ms(x) {
  return typeof x === 'number' ? x.toFixed(1) : '-';
}

export function handleSummary(data) {
  const m = data.metrics;
  const dur = m['http_req_duration{name:bid}'] || m.http_req_duration;
  const sent = val(m.http_reqs, 'count'); // login-ийг оруулсан тоо биш: setup-ийн хүсэлт тусдаа
  const out = {
    mode: MODE,
    profile: SMOKE ? 'smoke' : PROFILE,
    accepted: val(m.bid_accepted, 'count'),
    rejected: val(m.bid_rejected, 'count'),
    errors: val(m.bid_errors, 'count'),
    http_reqs_total: sent,
    http_rps_avg: val(m.http_reqs, 'rate'),
    latency_ms: {
      avg: val(dur, 'avg'), med: val(dur, 'med'),
      p90: val(dur, 'p(90)'), p95: val(dur, 'p(95)'), p99: val(dur, 'p(99)'), max: val(dur, 'max'),
    },
    dropped_iterations: val(m.dropped_iterations, 'count'),
    vus_max: val(m.vus_max, 'max'),
    stages: {},
  };
  for (let i = 1; i <= RAMP_LEVELS.length; i++) {
    const d = m[`http_req_duration{stage:s${i}}`];
    if (!d || (val(m[`bid_accepted{stage:s${i}}`], 'count') + val(m[`bid_rejected{stage:s${i}}`], 'count') + val(m[`bid_errors{stage:s${i}}`], 'count')) === 0) continue;
    out.stages[`s${i}`] = {
      accepted: val(m[`bid_accepted{stage:s${i}}`], 'count'),
      rejected: val(m[`bid_rejected{stage:s${i}}`], 'count'),
      errors: val(m[`bid_errors{stage:s${i}}`], 'count'),
      p50: val(d, 'med'), p95: val(d, 'p(95)'), p99: val(d, 'p(99)'), max: val(d, 'max'),
    };
  }

  let txt = `\n=== k6 дүн: mode=${out.mode} profile=${out.profile} ===\n`;
  txt += `  accepted=${out.accepted}  rejected=${out.rejected}  errors=${out.errors}  dropped=${out.dropped_iterations}  maxVUs=${out.vus_max}\n`;
  txt += `  http_req_duration (ms): avg=${ms(out.latency_ms.avg)} p50=${ms(out.latency_ms.med)} p95=${ms(out.latency_ms.p95)} p99=${ms(out.latency_ms.p99)} max=${ms(out.latency_ms.max)}\n`;
  txt += `  avg rps=${out.http_rps_avg.toFixed(1)}\n`;
  for (const [k, s] of Object.entries(out.stages)) {
    txt += `  ${k}: ok=${s.accepted} rej=${s.rejected} err=${s.errors} p50=${ms(s.p50)} p95=${ms(s.p95)} p99=${ms(s.p99)} max=${ms(s.max)}\n`;
  }
  return {
    stdout: txt,
    [`${RESULTS_DIR}/k6-counts.json`]: JSON.stringify(out, null, 2),
    [`${RESULTS_DIR}/k6-full-summary.json`]: JSON.stringify(data, null, 2),
  };
}
