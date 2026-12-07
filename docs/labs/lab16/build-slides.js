// E-Duud — Лаб 16 хамгаалалтын слайд (pptxgenjs, structured deck)
const path = require("path");
const fs = require("fs");
const pptxgen = require("pptxgenjs");
const React = require("react");
const ReactDOMServer = require("react-dom/server");
const sharp = require("sharp");
const lu = require("react-icons/lu");
const { applyTheme } = require(
  "/Users/justturuu/Library/Application Support/Claude/local-agent-mode-sessions/skills-plugin/20687979-4046-4c7e-b1cc-ff02a8548c31/9ee300c3-a417-456a-8b20-5dd1ef8be9f4/skills/pptx/scripts/apply_theme.js"
);

const OUT = process.argv[2] || "eduud-lab16.pptx";
const DASH = "/Users/justturuu/Documents/diploma/duud/docs/labs/lab13/dashboard.jpg";

const HEX = {
  ink: "0E1512", white: "FFFFFF", night: "0B0F0E", canvas: "F4F6F5",
  jade: "087A51", mint: "3DDC97", gold: "E9C46A", red: "C42834",
  slate: "5B6B65", deep: "1D2522", line: "DCE3E0", gray: "B9C4C0",
};
const THEME = {
  name: "E-Duud Jade",
  headFontFace: "Arial",
  bodyFontFace: "Arial",
  colors: {
    dk1: HEX.ink, lt1: HEX.white, dk2: HEX.night, lt2: HEX.canvas,
    accent1: HEX.jade, accent2: HEX.mint, accent3: HEX.gold, accent4: HEX.red,
    accent5: HEX.slate, accent6: HEX.deep, hlink: HEX.jade, folHlink: HEX.slate,
  },
};

async function icon(Comp, color = "FFFFFF", size = 256) {
  const svg = ReactDOMServer.renderToStaticMarkup(
    React.createElement(Comp, { color: "#" + color, size: String(size) })
  );
  const buf = await sharp(Buffer.from(svg)).png().toBuffer();
  return "image/png;base64," + buf.toString("base64");
}

(async () => {
  const pres = new pptxgen();
  pres.layout = "LAYOUT_16x9"; // 10 x 5.625
  pres.theme = { headFontFace: THEME.headFontFace, bodyFontFace: THEME.bodyFontFace };
  pres.title = "E-Duud — Бие даалт 2 хамгаалалт";
  pres.subject = "Лаб 16: демо танилцуулга";
  const C = pres.SchemeColor;

  // ---------- Layouts ----------
  pres.defineSlideMaster({
    title: "TITLE_DARK",
    background: { color: C.text2 },
    objects: [
      { placeholder: { options: { name: "kicker", type: "body", x: 0.6, y: 1.35, w: 8.8, h: 0.4,
          fontSize: 13, bold: true, color: C.accent2, charSpacing: 3, margin: 0 }, text: "" } },
      { placeholder: { options: { name: "title", type: "title", x: 0.6, y: 1.8, w: 8.8, h: 1.2,
          fontSize: 54, bold: true, color: C.background1, margin: 0, valign: "top", align: "left" }, text: "" } },
      { placeholder: { options: { name: "body", type: "body", x: 0.6, y: 3.05, w: 7.4, h: 0.9,
          fontSize: 20, color: C.background2, margin: 0, valign: "top" }, text: "" } },
    ],
  });
  pres.defineSlideMaster({
    title: "CONTENT",
    background: { color: C.background1 },
    margin: [0.5, 0.5, 0.5, 0.5],
    slideNumber: { x: 9.1, y: 5.2, w: 0.4, h: 0.25, fontSize: 10, color: C.accent5, align: "right" },
    objects: [
      { text: { text: "E-Duud", options: { x: 0.5, y: 5.2, w: 2, h: 0.25, fontSize: 10, bold: true,
          color: C.accent5, margin: 0 } } },
      { placeholder: { options: { name: "kicker", type: "body", x: 0.5, y: 0.35, w: 9, h: 0.3,
          fontSize: 11, bold: true, color: C.accent1, charSpacing: 2, margin: 0 }, text: "" } },
      { placeholder: { options: { name: "title", type: "title", x: 0.5, y: 0.62, w: 9, h: 0.7,
          fontSize: 30, bold: true, color: C.text1, margin: 0, valign: "top", align: "left" }, text: "" } },
    ],
  });

  const shadow = () => ({ type: "outer", color: "0E1512", opacity: 0.08, blur: 8, offset: 2, angle: 90 });
  const card = (s, x, y, w, h, name, fill = C.background2) =>
    s.addShape(pres.shapes.ROUNDED_RECTANGLE, { x, y, w, h, rectRadius: 0.12,
      fill: { color: fill }, line: { type: "none" }, objectName: name });
  const dot = async (s, x, y, d, Ic, name, fill = C.accent1, ic = "FFFFFF") => {
    s.addShape(pres.shapes.OVAL, { x, y, w: d, h: d, fill: { color: fill }, line: { type: "none" },
      objectName: name + " circle" });
    const p = d * 0.25;
    s.addImage({ data: await icon(Ic, ic), x: x + p, y: y + p, w: d - 2 * p, h: d - 2 * p,
      objectName: name + " icon" });
  };
  const txt = (s, text, o) => s.addText(text, Object.assign({ isTextBox: true, margin: 0, valign: "top",
    fontSize: 14, color: C.text1 }, o));

  // ========== 1. Нүүр ==========
  pres.addSection({ title: "Танилцуулга" });
  let s = pres.addSlide({ masterName: "TITLE_DARK", sectionTitle: "Танилцуулга" });
  s.addText("БИЕ ДААЛТ 2 · ХАМГААЛАЛТ", { placeholder: "kicker" });
  s.addText("E-Duud", { placeholder: "title" });
  s.addText("Kafka queue дээр суурилсан penny-auction платформ", { placeholder: "body" });
  // Баруун доор: 3 жижиг шошго
  const tags = ["Flutter", "Spring Boot", "Kafka", "PostgreSQL"];
  let tx = 0.6;
  for (const t of tags) {
    const w = 0.22 + t.length * 0.105;
    s.addShape(pres.shapes.ROUNDED_RECTANGLE, { x: tx, y: 4.45, w, h: 0.38, rectRadius: 0.19,
      fill: { color: C.accent6 }, line: { color: C.accent1, width: 1 }, objectName: "tag " + t });
    s.addText(t, { isTextBox: true, x: tx, y: 4.45, w, h: 0.38, align: "center", valign: "middle",
      fontSize: 12, color: C.accent2, margin: 0, objectName: "tag text " + t });
    tx += w + 0.15;
  }
  s.addNotes("Сайн байцгаана уу. Бид E-Duud — penny-auction платформоо танилцуулна. Гол техникийн шийдэл нь саналыг Kafka queue-ээр боловсруулах. 5–7 минутад: асуудал, архитектур, үр дүн, CI/CD демо, AI ашиглалт, сурсан зүйл.");

  // ========== 2. Асуудал ==========
  s = pres.addSlide({ masterName: "CONTENT", sectionTitle: "Танилцуулга" });
  s.addText("01 · АСУУДАЛ", { placeholder: "kicker" });
  s.addText("Сүүлийн секундэд бүгд зэрэг санал өгдөг", { placeholder: "title" });
  txt(s, "Penny-auction: санал бүр 1 эрх зарцуулж үнийг өсгөн, хугацааг сунгана. Хамгийн сүүлд санал өгсөн хүн ялна.",
    { x: 0.5, y: 1.45, w: 9, h: 0.6, fontSize: 15, color: C.accent5 });
  const probs = [
    [lu.LuCircleSlash, "Санал алдагдах", "Ачаалал өсөхөд хүлээн авсан санал DB-д бичигдэхгүй үлдэх эрсдэл"],
    [lu.LuArrowUpDown, "Дараалал зөрөх", "Хоёр хүн нэг үнээр ялах, үнэ буурах зэрэг зөрчил"],
    [lu.LuTimer, "Удаашрах", "Нэг дуудлагын мөрийг олон хүсэлт зэрэг түгжиж, хариу удаашрах"],
  ];
  for (let i = 0; i < 3; i++) {
    const x = 0.5 + i * 3.07;
    card(s, x, 2.3, 2.86, 2.55, "problem card " + (i + 1));
    await dot(s, x + 0.3, 2.6, 0.62, probs[i][0], "problem " + (i + 1), C.accent4);
    txt(s, probs[i][1], { x: x + 0.3, y: 3.4, w: 2.3, h: 0.4, fontSize: 18, bold: true });
    txt(s, probs[i][2], { x: x + 0.3, y: 3.85, w: 2.3, h: 0.9, fontSize: 13, color: C.accent5 });
  }
  s.addNotes("Penny-auction-д санал бүр үнийг бага зэрэг өсгөж, хугацааг сунгадаг. Тиймээс дуудлагын сүүлийн секундэд олон хүн зэрэг санал өгдөг. Энэ үед санал алдагдах, дараалал зөрөх, DB-ийн түгжээгээр хариу удаашрах эрсдэлтэй.");

  // ========== 3. Архитектур ==========
  s = pres.addSlide({ masterName: "CONTENT", sectionTitle: "Танилцуулга" });
  s.addText("02 · ШИЙДЭЛ", { placeholder: "kicker" });
  s.addText("Саналыг Kafka queue-ээр дараалуулна", { placeholder: "title" });
  const nodes = [
    [lu.LuSmartphone, "Flutter апп", "iOS · Android · Web"],
    [lu.LuServer, "Spring Boot", "API · 202 PENDING"],
    [lu.LuLayers, "Kafka", "key = auctionId\n12 partition"],
    [lu.LuCpu, "BidProcessor", "batch, түгжээ id-аар"],
    [lu.LuDatabase, "PostgreSQL", "Flyway migration"],
  ];
  const nw = 1.6, gap = 0.25, ny = 1.75;
  for (let i = 0; i < nodes.length; i++) {
    const x = 0.5 + i * (nw + gap) + 0.075;
    const hl = i === 2;
    card(s, x, ny, nw, 1.9, "node " + nodes[i][1], hl ? C.text2 : C.background2);
    await dot(s, x + nw / 2 - 0.28, ny + 0.25, 0.56, nodes[i][0], "node " + i, hl ? C.accent2 : C.accent1, hl ? HEX.night : "FFFFFF");
    txt(s, nodes[i][1], { x: x + 0.08, y: ny + 0.95, w: nw - 0.16, h: 0.35, align: "center", fontSize: 14,
      bold: true, color: hl ? C.background1 : C.text1 });
    txt(s, nodes[i][2], { x: x + 0.08, y: ny + 1.3, w: nw - 0.16, h: 0.55, align: "center", fontSize: 11,
      color: hl ? C.accent2 : C.accent5 });
    if (i < nodes.length - 1) {
      s.addImage({ data: await icon(lu.LuChevronRight, HEX.slate), x: x + nw + 0.015, y: ny + 0.83, w: 0.22, h: 0.22,
        objectName: "arrow " + i });
    }
  }
  // Socket.IO буцах урсгал
  card(s, 0.575, 3.95, 8.85, 0.95, "realtime band", C.background2);
  await dot(s, 0.8, 4.12, 0.6, lu.LuRadio, "socket", C.accent1);
  txt(s, [
    { text: "Socket.IO (3001)  ", options: { bold: true } },
    { text: "үр дүнг бодит хугацаанд буцаана: bid_placed, wallet_updated, bid_rejected. Давхар message-ийг bid_requests хүснэгт (PK = bidId) алгасна." },
  ], { x: 1.6, y: 4.08, w: 7.6, h: 0.7, fontSize: 13, valign: "middle" });
  s.addNotes("Апп саналыг REST-ээр илгээнэ. API түгжээгүй урьдчилсан шалгалт хийгээд Kafka руу key = auctionId-тай илгээж, шууд 202 буцаана. Нэг дуудлагын санал үргэлж нэг partition-д ордог тул дарааллаараа боловсруулагдана. BidProcessor багцаар DB-д бичиж, үр дүнг Socket.IO-оор түгээнэ. Idempotency: bid_requests хүснэгт. Харьцуулах суурь нь BID_MODE=direct — Kafka-гүй шууд DB транзакц.");

  // ========== 4. Үр дүн ==========
  pres.addSection({ title: "Үр дүн" });
  s = pres.addSlide({ masterName: "CONTENT", sectionTitle: "Үр дүн" });
  s.addText("03 · ҮР ДҮН", { placeholder: "kicker" });
  s.addText("1500 санал/сек-д хариу тогтвортой хэвээр", { placeholder: "title" });
  s.addChart(pres.charts.BAR, [
    { name: "Kafka", labels: ["p50", "p95", "p99"], values: [4.4, 11.1, 49.3] },
    { name: "Direct", labels: ["p50", "p95", "p99"], values: [58.2, 333.5, 487.2] },
  ], {
    x: 0.5, y: 1.45, w: 5.6, h: 3.55, barDir: "col", barGapWidthPct: 60,
    chartColors: [HEX.jade, HEX.gray],
    showTitle: true, title: "HTTP хариуны хугацаа, мс (k6, 1500 санал/сек)", titleFontSize: 12,
    titleColor: HEX.ink, titleFontFace: "+mn-lt",
    showValue: true, dataLabelPosition: "outEnd", dataLabelFontSize: 10, dataLabelColor: HEX.ink,
    dataLabelFontFace: "+mn-lt", dataLabelFormatCode: "0",
    catAxisLabelColor: HEX.slate, valAxisLabelColor: HEX.slate, catAxisLabelFontFace: "+mn-lt",
    valAxisLabelFontFace: "+mn-lt", catAxisLabelFontSize: 11, valAxisLabelFontSize: 10,
    valGridLine: { color: HEX.line, size: 0.5 }, catGridLine: { style: "none" },
    showLegend: true, legendPos: "t", legendFontSize: 11, legendFontFace: "+mn-lt", legendColor: HEX.ink,
    objectName: "latency chart",
  });
  const stats = [["≈30×", "бага p95 хоцролт", C.accent1], ["0", "алдагдсан санал", C.accent1], ["118K+", "санал / туршилт", C.accent1]];
  for (let i = 0; i < 3; i++) {
    const y = 1.45 + i * 1.22;
    card(s, 6.4, y, 3.1, 1.08, "stat card " + i);
    txt(s, stats[i][0], { x: 6.65, y: y + 0.14, w: 2.7, h: 0.55, fontSize: 32, bold: true, color: stats[i][2] });
    txt(s, stats[i][1], { x: 6.65, y: y + 0.66, w: 2.7, h: 0.3, fontSize: 13, color: C.accent5 });
  }
  s.addNotes("k6-аар шатлан өсөх ачаалал өгсөн. 1500 санал/сек-д direct горимын p95 333 мс, p99 487 мс болж огцом өссөн — мөрийн түгжээ ба холболтын сангийн хүлээлт. Kafka горимд p95 11 мс, p99 49 мс хэвээр — ойролцоогоор 30 дахин бага. Хоёр горимд ч санал алдагдаагүй, дараалал зөрчигдөөгүй (analyze.sql-ийн 8 шалгуур бүгд 0). Сул тал: бага ачаалалд Kafka хэдэн мс удаан.");

  // ========== 5. CI/CD + демо ==========
  pres.addSection({ title: "CI/CD ба демо" });
  s = pres.addSlide({ masterName: "CONTENT", sectionTitle: "CI/CD ба демо" });
  s.addText("04 · CI/CD", { placeholder: "kicker" });
  s.addText("Push бүрт 4 шалгалт автоматаар явна", { placeholder: "title" });
  const jobs = [
    [lu.LuFlaskConical, "Backend", "PMD + 127 unit test"],
    [lu.LuShieldCheck, "SonarQube Cloud", "чанар, coverage"],
    [lu.LuSmartphone, "Flutter", "analyze + widget test"],
    [lu.LuPackageSearch, "OSV scan", "dependency CVE"],
  ];
  for (let i = 0; i < 4; i++) {
    const x = 0.5 + i * 2.3;
    card(s, x, 1.5, 2.1, 1.65, "job " + i);
    await dot(s, x + 0.25, 1.75, 0.5, jobs[i][0], "job " + i);
    txt(s, jobs[i][1], { x: x + 0.25, y: 2.42, w: 1.75, h: 0.3, fontSize: 14, bold: true });
    txt(s, jobs[i][2], { x: x + 0.25, y: 2.74, w: 1.75, h: 0.3, fontSize: 11, color: C.accent5 });
  }
  // Демо дараалал
  txt(s, "АМЬД ДЕМО", { x: 0.5, y: 3.55, w: 3, h: 0.3, fontSize: 11, bold: true, color: C.accent1, charSpacing: 2 });
  const steps = [["1", "Дүрмийг эвдэх", "validStep 1–5 → 1–6"], ["2", "Push + PR", "branch demo/lab16"],
    ["3", "CI улаан", "тест алдааг барина"], ["4", "Засаад push", "CI ногоон ✓"]];
  for (let i = 0; i < 4; i++) {
    const x = 0.5 + i * 2.3;
    const last = i === 3;
    s.addShape(pres.shapes.OVAL, { x, y: 4.0, w: 0.42, h: 0.42, fill: { color: last ? C.accent1 : C.text2 },
      line: { type: "none" }, objectName: "step dot " + i });
    s.addText(steps[i][0], { isTextBox: true, x, y: 4.0, w: 0.42, h: 0.42, align: "center", valign: "middle",
      fontSize: 13, bold: true, color: C.background1, margin: 0, objectName: "step num " + i });
    txt(s, steps[i][1], { x: x + 0.55, y: 3.96, w: 1.6, h: 0.28, fontSize: 13, bold: true });
    txt(s, steps[i][2], { x: x + 0.55, y: 4.25, w: 1.6, h: 0.5, fontSize: 11, color: C.accent5 });
  }
  s.addNotes("Push бүрт GitHub Actions 4 job ажиллуулна: Backend (PMD + 127 unit test), SonarQube Cloud, Flutter analyze + test, OSV dependency scan. Демо: demo/lab16 branch дээр AuctionLogic.validStep-ийн хязгаарыг 5-аас 6 болгоод push + PR → AuctionLogicTest унаж CI улаан болно → git revert хийж push → CI ногоон. Нөөц: урьдчилан авсан screenshot.");

  // ========== 6. Хяналт ба чанар ==========
  s = pres.addSlide({ masterName: "CONTENT", sectionTitle: "CI/CD ба демо" });
  s.addText("05 · ХЯНАЛТ", { placeholder: "kicker" });
  s.addText("Хэмжиж, бодит хугацаанд харна", { placeholder: "title" });
  s.addImage({ path: DASH, x: 0.5, y: 1.45, w: 5.4, h: 3.375, rounding: false, objectName: "grafana dashboard",
    altText: "Grafana самбар: k6 ачааллын үед санал/сек, хариуны хугацаа" });
  txt(s, "Grafana · k6 demo ачаалал: 13 449 санал, алдаа 0", { x: 0.5, y: 4.9, w: 5.4, h: 0.25, fontSize: 10, color: C.accent5 });
  const mon = [
    [lu.LuActivity, "Prometheus + Grafana", "Санал/сек, p95 хугацаа, идэвхтэй дуудлага; 3 alert дүрэм"],
    [lu.LuShieldCheck, "SonarQube Cloud", "5 819 мөр код, coverage 16.1% — нэмэх төлөвлөгөөтэй"],
    [lu.LuGauge, "DORA", "Хүргэлт Elite, харин CI failure rate 90% → засах"],
  ];
  for (let i = 0; i < 3; i++) {
    const y = 1.45 + i * 1.17;
    await dot(s, 6.2, y + 0.05, 0.5, mon[i][0], "mon " + i);
    txt(s, mon[i][1], { x: 6.85, y, w: 2.65, h: 0.3, fontSize: 14, bold: true });
    txt(s, mon[i][2], { x: 6.85, y: y + 0.32, w: 2.65, h: 0.75, fontSize: 12, color: C.accent5 });
  }
  s.addNotes("Backend Micrometer-ээр метрик гаргаж, Prometheus 5 секунд тутам татна, Grafana самбарт харуулна. Санал удаашрах, алдаа өсөх, backend унах гэсэн 3 alert. SonarQube Cloud кодын чанар, coverage-ийг push бүрт шалгана. DORA: хүргэлтийн давтамж Elite боловч CI-ийн бодит failure rate өндөр байсан — үүнийг PR + branch protection-оор засна.");

  // ========== 7. AI ашиглалт ==========
  pres.addSection({ title: "Дүгнэлт" });
  s = pres.addSlide({ masterName: "CONTENT", sectionTitle: "Дүгнэлт" });
  s.addText("06 · AI АШИГЛАЛТ", { placeholder: "kicker" });
  s.addText("AI бичнэ, AI шалгана, тест баталгаажуулна", { placeholder: "title" });
  const ai = [
    [lu.LuPenLine, "Sonnet бичнэ", "Код бичих ажлыг тодорхой prompt-оор даалгана"],
    [lu.LuSearchCheck, "Opus review хийнэ", "Логик, edge case, хэв маяг, монгол мессеж"],
    [lu.LuFlaskConical, "Тест → commit", "Тест унавал commit хийхгүй; түүх CLAUDE_HISTORY.md-д"],
  ];
  for (let i = 0; i < 3; i++) {
    const y = 1.5 + i * 1.12;
    await dot(s, 0.5, y, 0.58, ai[i][0], "ai " + i);
    txt(s, ai[i][1], { x: 1.3, y: y - 0.02, w: 3.6, h: 0.32, fontSize: 16, bold: true });
    txt(s, ai[i][2], { x: 1.3, y: y + 0.32, w: 3.6, h: 0.55, fontSize: 12, color: C.accent5 });
  }
  card(s, 5.3, 1.5, 4.2, 3.35, "ai lesson card", C.text2);
  txt(s, "ЖИШЭЭ: DORA", { x: 5.6, y: 1.75, w: 3.6, h: 0.3, fontSize: 11, bold: true, color: C.accent2, charSpacing: 2 });
  txt(s, "Commit-ийн нэрээр тооцсон CFR", { x: 5.6, y: 2.15, w: 3.6, h: 0.3, fontSize: 13, color: C.background2 });
  txt(s, "12.7% · Elite", { x: 5.6, y: 2.45, w: 3.6, h: 0.55, fontSize: 28, bold: true, color: C.background1 });
  txt(s, "CI-ийн бодит өгөгдлөөр", { x: 5.6, y: 3.1, w: 3.6, h: 0.3, fontSize: 13, color: C.background2 });
  txt(s, "90% · Low", { x: 5.6, y: 3.4, w: 3.6, h: 0.55, fontSize: 28, bold: true, color: C.accent3 });
  txt(s, "AI-ийн heuristic дүнг бодит өгөгдлөөр шалгах ёстой.", { x: 5.6, y: 4.1, w: 3.6, h: 0.5, fontSize: 12,
    italic: true, color: C.accent2 });
  s.addNotes("Claude Code-ийг CLAUDE.md-ийн дүрмээр ашигласан: Sonnet код бичнэ, Opus review хийнэ — өөр загвар тул нэг нь нөгөөгийн алдааг олдог. Өөрчлөлт бүрийн дараа тест, тест унавал commit хийхгүй; prompt бүр commit болж түүх нь ил тод. Жишээ: DORA-г commit-ийн нэрээр тооцоход Elite гарсан ч CI-ийн бодит өгөгдлөөр 10 run-ийн 9 нь унасан. AI-ийн гаргасан дүнг шууд итгэхгүй, бодит өгөгдлөөр шалгадаг болсон.");

  // ========== 8. Сурсан зүйл / Асуулт ==========
  s = pres.addSlide({ masterName: "TITLE_DARK", sectionTitle: "Дүгнэлт" });
  txt(s, "07 · СУРСАН ЗҮЙЛ", { x: 0.6, y: 0.55, w: 8.8, h: 0.35, fontSize: 13, bold: true, color: C.accent2, charSpacing: 3 });
  const learn = [
    ["Queue нь оргилыг шингээнэ", "гэхдээ бага ачаалалд хэдэн мс нэмнэ — хэмжиж байж шийднэ"],
    ["Хэмжихгүй бол сайжрахгүй", "k6, Prometheus/Grafana, SonarQube, DORA"],
    ["CI ногоон байх нь сахилга бат", "дараагийн алхам: PR + branch protection"],
    ["AI хурд өгнө", "review, тест, ил тод тэмдэглэл зайлшгүй"],
  ];
  for (let i = 0; i < 4; i++) {
    const col = i % 2, row = Math.floor(i / 2);
    const x = 0.6 + col * 4.45, y = 1.1 + row * 1.15;
    s.addText(String(i + 1).padStart(2, "0"), { isTextBox: true, x, y, w: 0.6, h: 0.45, fontSize: 22, bold: true,
      color: C.accent2, margin: 0, valign: "top", objectName: "learn num " + i });
    s.addText(learn[i][0], { isTextBox: true, x: x + 0.65, y, w: 3.55, h: 0.35, fontSize: 16, bold: true,
      color: C.background1, margin: 0, valign: "top", objectName: "learn head " + i });
    s.addText(learn[i][1], { isTextBox: true, x: x + 0.65, y: y + 0.38, w: 3.55, h: 0.6, fontSize: 12,
      color: C.background2, margin: 0, valign: "top", objectName: "learn body " + i });
  }
  s.addText("Асуулт?", { isTextBox: true, x: 0.6, y: 3.55, w: 8.8, h: 1.0, fontSize: 54, bold: true,
    color: C.background1, margin: 0, valign: "top", objectName: "questions" });
  s.addText("github.com/JustTuruu/eduud", { isTextBox: true, x: 0.6, y: 4.6, w: 8.8, h: 0.35, fontSize: 14,
    color: C.accent2, margin: 0, objectName: "repo link" });
  s.addNotes("Сурсан зүйл: (1) message queue оргилыг шингээдэг ч бага ачаалалд хоцролт нэмнэ — trade-off-ыг хэмжиж шийднэ; (2) хэмжихгүй бол сайжруулж чадахгүй; (3) CI ногоон байх нь сахилга бат — бид улаан CI-тэй push хийсээр байсан; (4) AI хурд өгдөг ч review, тест зайлшгүй. Бэлэн хариулт: яагаад Kafka; AI хэрхэн; санал алдагдахгүйг яаж баталсан — docs/labs/lab16-demo.md.");

  await pres.writeFile({ fileName: OUT });
  await applyTheme(OUT, THEME);
  console.log("wrote", OUT);
})().catch((e) => { console.error(e); process.exit(1); });
