package mn.eduud.buynow;

import java.time.Instant;
import java.util.ArrayList;
import java.util.List;
import mn.eduud.common.ApiException;

/**
 * «Шууд авах» (Buy it now)-ын цэвэр дүрэм — DB-ээс хараат бус.
 *
 * <p>Оноо (spent_points) нь бүх төлбөртэй саналын тоо; кредитээс (₮) тусдаа. Оноогоор шат тогтоно:
 * 50+ → 5%, 150+ → 10%, 300+ → 15%, 500+ → 20%. Шатыг сонгоход тухайн шатны босго оноо ХАСАГДАНА.
 * Хөнгөлөлт = min(шат% · үнэ, босго · v), v = нэг саналын үнэлгээ (BID_VALUE_MNT).
 * Барааны эзэнд олгох дүн = үнэ × 80% (хамгийн их хөнгөлөлтийг платформ даана).
 */
public final class BuyNowRules {
  /** Хамгийн дээд хөнгөлөлтийн хувь = барааны эзэнд олгохгүй хувь. */
  public static final int MAX_DISCOUNT_PCT = 20;
  /** Барааны эзэнд олгох хувь. */
  public static final int SELLER_PAYOUT_PCT = 100 - MAX_DISCOUNT_PCT;
  /** Шууд авах үнийн дээд хязгаар (₮) — INTEGER хэтрэлтээс сэргийлнэ. */
  public static final int PRICE_MAX = 1_000_000_000;

  /** Хөнгөлөлтийн шат: хувь ба шаардагдах (мөн хасагдах) оноо. */
  public record Tier(int pct, int threshold) {}

  private static final List<Tier> TIERS =
      List.of(new Tier(5, 50), new Tier(10, 150), new Tier(15, 300), new Tier(20, 500));

  /** Боломжгүй байх шалтгаан (null = боломжтой). */
  public enum Unavailable {
    NOT_SET("Энэ дуудлагад шууд авах үнэ тавиагүй."),
    NOT_SCHEDULED("Шууд авах нь зөвхөн эхлээгүй дуудлагад боломжтой."),
    STARTED("Дуудлага эхэлсэн тул шууд авах боломжгүй."),
    OWN_AUCTION("Өөрийн барааг шууд авах боломжгүй.");

    public final String message;

    Unavailable(String message) {
      this.message = message;
    }
  }

  private BuyNowRules() {}

  public static List<Tier> tiers() {
    return TIERS;
  }

  /** Оноогоор авч болох хамгийн өндөр шат (байхгүй бол null). */
  public static Tier tierFor(int points) {
    Tier best = null;
    for (Tier t : TIERS) if (points >= t.threshold()) best = t;
    return best;
  }

  /** Дараагийн (хүрээгүй) шат; хамгийн дээд шатанд хүрсэн бол null. */
  public static Tier nextTier(int points) {
    for (Tier t : TIERS) if (points < t.threshold()) return t;
    return null;
  }

  /** Хөнгөлөлт = min(pct% · үнэ (floor), босго · v). Шат null бол 0. */
  public static long discount(long price, Tier tier, int bidValueMnt) {
    if (tier == null || price <= 0) return 0;
    long byPct = Math.floorDiv(price * tier.pct(), 100L);
    long cap = (long) tier.threshold() * Math.max(0, bidValueMnt);
    return Math.max(0, Math.min(byPct, cap));
  }

  /** Төлөх дүн = үнэ - хөнгөлөлт. */
  public static long payable(long price, Tier tier, int bidValueMnt) {
    return price - discount(price, tier, bidValueMnt);
  }

  /** Шат ашигласны дараах оноо: үлдэгдэл - босго, 0-ээс доош буухгүй. Шат null бол өөрчлөгдөхгүй. */
  public static int pointsAfter(int points, Tier tier) {
    if (tier == null) return Math.max(0, points);
    return Math.max(0, points - tier.threshold());
  }

  /**
   * Хэрэглэгчийн сонголтоор шат тодорхойлно. requestedPct = null → хамгийн сайн шат (байхгүй бол null);
   * 0 → хөнгөлөлтгүй; бусад → тухайн шат байх ба оноо хүрэх ёстой (үгүй бол 400).
   */
  public static Tier chooseTier(int points, Integer requestedPct) {
    if (requestedPct == null) return tierFor(points);
    if (requestedPct == 0) return null;
    for (Tier t : TIERS) {
      if (t.pct() == requestedPct) {
        if (points < t.threshold()) {
          throw ApiException.badRequest("Оноо хүрэлцэхгүй байна (" + t.threshold() + " оноо шаардлагатай).");
        }
        return t;
      }
    }
    throw ApiException.badRequest("Хөнгөлөлтийн шат буруу байна.");
  }

  /** Барааны эзэнд олгох дүн = үнэ × 80% (floor). */
  public static long sellerPayout(long price) {
    return Math.floorDiv(price * SELLER_PAYOUT_PCT, 100L);
  }

  /**
   * Шууд авч болох эсэх. Зөвхөн {@code scheduled} төлөвт, үнэ тавигдсан, эхлэх цаг болоогүй,
   * худалдан авагч өөрийн барааны эзэн биш үед null (боломжтой), үгүй бол шалтгаан.
   */
  public static Unavailable unavailable(
      String status, Integer buyNowPrice, String sellerId, String userId, Instant startsAt, Instant now) {
    if (buyNowPrice == null || buyNowPrice <= 0) return Unavailable.NOT_SET;
    if (!"scheduled".equals(status)) return Unavailable.NOT_SCHEDULED;
    if (startsAt == null || !startsAt.isAfter(now)) return Unavailable.STARTED;
    if (sellerId != null && sellerId.equals(userId)) return Unavailable.OWN_AUCTION;
    return null;
  }

  /** {@link #unavailable}-ийг 409 алдаа болгоно. */
  public static void requireAvailable(
      String status, Integer buyNowPrice, String sellerId, String userId, Instant startsAt, Instant now) {
    Unavailable u = unavailable(status, buyNowPrice, sellerId, userId, startsAt, now);
    if (u == null) return;
    if (u == Unavailable.OWN_AUCTION) throw ApiException.forbidden(u.message);
    throw ApiException.conflict(u.message);
  }

  /** Төлөгдөөгүй захиалга дуусахад дуудлага буцах төлөв: эхлэх цаг болоогүй бол scheduled, үгүй бол cancelled. */
  public static String statusAfterExpiry(Instant startsAt, Instant now) {
    return startsAt != null && startsAt.isAfter(now) ? "scheduled" : "cancelled";
  }

  /** Админ/эзний тавьсан үнийг шалгана (null = байхгүй). */
  public static Integer validatePrice(Long price) {
    if (price == null) return null;
    if (price <= 0 || price > PRICE_MAX) {
      throw ApiException.badRequest("Шууд авах үнэ 1-ээс " + PRICE_MAX + "₮ хооронд байх ёстой.");
    }
    return price.intValue();
  }

  /** Шат бүрийн тооцоо (UI-д шат бүрээр харуулна). */
  public record TierQuote(int pct, int threshold, long discountMnt, long payMnt, boolean eligible) {}

  public static List<TierQuote> quotes(long price, int points, int bidValueMnt) {
    List<TierQuote> out = new ArrayList<>();
    for (Tier t : TIERS) {
      out.add(
          new TierQuote(
              t.pct(), t.threshold(), discount(price, t, bidValueMnt), payable(price, t, bidValueMnt), points >= t.threshold()));
    }
    return out;
  }

  /**
   * Хэрэглэгчийн оноо: {spentPoints, tier: {pct, threshold}|null, nextTier: {pct, threshold, remaining}|null}.
   * /wallet, /me болон socket wallet_updated-д ашиглагдана.
   */
  public static java.util.Map<String, Object> pointsInfo(int points) {
    java.util.Map<String, Object> m = new java.util.LinkedHashMap<>();
    m.put("spentPoints", points);
    Tier cur = tierFor(points);
    m.put("tier", cur == null ? null : tierMap(cur, null));
    Tier next = nextTier(points);
    m.put("nextTier", next == null ? null : tierMap(next, next.threshold() - points));
    return m;
  }

  private static java.util.Map<String, Object> tierMap(Tier t, Integer remaining) {
    java.util.Map<String, Object> m = new java.util.LinkedHashMap<>();
    m.put("pct", t.pct());
    m.put("threshold", t.threshold());
    if (remaining != null) m.put("remaining", remaining);
    return m;
  }
}
