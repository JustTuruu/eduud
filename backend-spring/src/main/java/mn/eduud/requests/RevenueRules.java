package mn.eduud.requests;

import mn.eduud.common.ApiException;

/**
 * Орлогын загварын цэвэр тооцоо (DB-ээс хараат бус), docs/business_model.md-тэй уялдана.
 *
 * <p>Бүх дүн бүхэл ₮. Бөөрөнхийлөлт:
 * <ul>
 *   <li>Барааны эзний саналын хувь = {@code floor(s · v · N / 100)} — платформ эзэнд илүү төлөхгүй
 *       (v = 650, s = 40 үед 260₮/санал тул яг бүхэл).</li>
 *   <li>Платформын цэвэр орлого: НӨАТ, шимтгэлийн хасалтыг бодитоор {@link Math#round(double)}
 *       (хагас нь дээш)-оор нэг удаа бөөрөнхийлж, дараа нь бүхэл эзний дүнг хасна.</li>
 *   <li>Саналын тоо N* = дээш бөөрөнхийлсөн (ceil) — зорилтод хүрэхэд хангалттай хамгийн бага тоо.</li>
 * </ul>
 */
public final class RevenueRules {
  public static final int SHARE_PCT_MIN = 20;
  public static final int SHARE_PCT_MAX = 60;

  private RevenueRules() {}

  /** Эзний хувь s нь 20-60% хооронд эсэхийг шалгана. */
  public static int validateSharePct(Integer sharePct) {
    if (sharePct == null || sharePct < SHARE_PCT_MIN || sharePct > SHARE_PCT_MAX) {
      throw ApiException.badRequest(
          "Барааны эзний хувь " + SHARE_PCT_MIN + "-" + SHARE_PCT_MAX + "% хооронд байх ёстой.");
    }
    return sharePct;
  }

  /** Баталгаат доод дүн G >= 0. */
  public static long validateGuarantee(Long guaranteeMnt) {
    if (guaranteeMnt == null || guaranteeMnt < 0) {
      throw ApiException.badRequest("Баталгаат дүн 0-ээс бага байж болохгүй.");
    }
    return guaranteeMnt;
  }

  /** Саналын хувь: floor(s · v · N / 100). N нь урамшууллын саналыг оролцуулсан БҮХ санал. */
  public static long sellerBidShare(long totalBids, int sharePct, int bidValueMnt) {
    requireNonNegative(totalBids, "Саналын тоо");
    return Math.floorDiv(sharePct * (long) bidValueMnt * totalBids, 100L);
  }

  /**
   * Барааны эзэнд олгох дүн: {@code max(G, s·v·N + F_цуглуулсан)}.
   * F_цуглуулсан нь ялагч бодитоор төлсөн үед л эцсийн үнэ, үгүй бол 0.
   */
  public static long sellerPayout(
      long totalBids, int sharePct, int bidValueMnt, long finalPriceCollected, long guaranteeMnt) {
    long natural = sellerBidShare(totalBids, sharePct, bidValueMnt) + Math.max(0, finalPriceCollected);
    return Math.max(guaranteeMnt, natural);
  }

  /** Баталгааг хангахын тулд платформоос нэмж төлөх дүн = payout - (s·v·N + F), үгүй бол 0. */
  public static long guaranteeTopup(
      long totalBids, int sharePct, int bidValueMnt, long finalPriceCollected, long guaranteeMnt) {
    long natural = sellerBidShare(totalBids, sharePct, bidValueMnt) + Math.max(0, finalPriceCollected);
    return Math.max(0, guaranteeMnt - natural);
  }

  /**
   * Платформын цэвэр орлогын ТААМАГЛАЛ (консерватив):
   * {@code (төлбөртэй_санал · v + F_цуглуулсан) / (1 + НӨАТ%) · (1 − шимтгэл%) − эзний_дүн}.
   * Төлбөртэй санал бүрийг v-ээр үнэлнэ (бодит нэгж үнэ v-ээс өндөр байж болно), мөн кредит,
   * урамшууллын зардал, бараа өөрийн өртгийг оруулаагүй тул бодит нягтлан бодох бүртгэл БИШ.
   * Үр дүн сөрөг байж болно (баталгаа / цөөн санал).
   */
  public static long platformNet(
      long paidBids,
      int bidValueMnt,
      long finalPriceCollected,
      long sellerPayoutMnt,
      double paymentFeePct,
      double vatPct) {
    requireNonNegative(paidBids, "Төлбөртэй саналын тоо");
    double gross = paidBids * (double) bidValueMnt + Math.max(0, finalPriceCollected);
    double net = gross / (1.0 + vatPct / 100.0) * (1.0 - paymentFeePct / 100.0);
    return Math.round(net) - sellerPayoutMnt;
  }

  /** Нэг санал = 1 эрх гэж үзсэн break-even (tokensPerBid = 1). */
  public static long breakEvenBids(long targetMnt, int sharePct, int bidValueMnt, int incrementMnt) {
    return breakEvenBids(targetMnt, sharePct, bidValueMnt, incrementMnt, 1);
  }

  /**
   * Зорилтот дүнд (target) хүрэхэд шаардлагатай саналын тоо:
   * {@code N* = ceil(target / (s/100·v·tokensPerBid + increment))}. Нэг санал tokensPerBid эрх зарцуулдаг тул
   * эзний хувь эрхийн тоогоор үржигдэнэ. Бүхэл тоон арифметик (нарийвчлал алдахгүй).
   */
  public static long breakEvenBids(
      long targetMnt, int sharePct, int bidValueMnt, int incrementMnt, int tokensPerBid) {
    if (targetMnt <= 0) return 0;
    long perBidHundredths =
        sharePct * (long) bidValueMnt * Math.max(1, tokensPerBid) + 100L * Math.max(0, incrementMnt);
    if (perBidHundredths <= 0) {
      throw ApiException.badRequest("Нэг саналын дүн 0 байна, тооцоолох боломжгүй.");
    }
    return Math.floorDiv(targetMnt * 100L + perBidHundredths - 1, perBidHundredths);
  }

  /** Таамагласан N-д тохирох эцсийн үнэ, эзний дүн, платформын цэвэр орлого. */
  public record Estimate(long bids, long finalPriceMnt, long sellerPayoutMnt, long platformNetMnt) {}

  /** Нэг санал = 1 эрх гэж үзсэн таамаглал (tokensPerBid = 1). */
  public static Estimate estimate(
      long totalBids,
      int sharePct,
      int bidValueMnt,
      long guaranteeMnt,
      long startPrice,
      int incrementMnt,
      double paymentFeePct,
      double vatPct) {
    return estimate(totalBids, sharePct, bidValueMnt, guaranteeMnt, startPrice, incrementMnt, 1, paymentFeePct, vatPct);
  }

  /**
   * Таамаглал (нөхцөлийн дэлгэц): N санал ирвэл эцсийн үнэ ≈ startPrice + N·increment гэж үзэж,
   * бүх санал төлбөртэй, ялагч эцсийн үнийг бүтнээр төлнө гэж тооцно. Орлого нь саналын тоо биш
   * ЭРХИЙН тоогоор (N · tokensPerBid) бодогдоно; үнэ саналаар өснө.
   */
  public static Estimate estimate(
      long totalBids,
      int sharePct,
      int bidValueMnt,
      long guaranteeMnt,
      long startPrice,
      int incrementMnt,
      int tokensPerBid,
      double paymentFeePct,
      double vatPct) {
    long finalPrice = startPrice + totalBids * Math.max(0, incrementMnt);
    long tokens = totalBids * Math.max(1, tokensPerBid);
    long payout = sellerPayout(tokens, sharePct, bidValueMnt, finalPrice, guaranteeMnt);
    long net = platformNet(tokens, bidValueMnt, finalPrice, payout, paymentFeePct, vatPct);
    return new Estimate(totalBids, finalPrice, payout, net);
  }

  private static void requireNonNegative(long v, String label) {
    if (v < 0) throw ApiException.badRequest(label + " сөрөг байж болохгүй.");
  }
}
