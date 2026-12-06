package mn.eduud.auctions;

import java.time.Instant;
import java.util.List;
import java.util.Map;
import mn.eduud.auctions.AuctionRounds.Round;

/**
 * Auction-ы цэвэр логик — DB-ээс хараат бус (NestJS-ийн auction.logic.ts-ийн хуулбар).
 */
public final class AuctionLogic {
  private AuctionLogic() {}

  /** Санал боловсруулах үеийн auction-ы төлөв. Багц дотор санах ойд шинэчлэгдэнэ. */
  public static final class Snapshot {
    public String status;
    public Instant startsAt;
    public Instant endsAt;
    public int currentPrice;
    public int increment;
    public int softCloseSec;
    /** Нэг саналд зарцуулах эрхийн тоо (>= 1). */
    public int bidTokenCost = 1;
    public int extendSec;
    public Instant hardCloseAt;
    public String lastBidderId;
    public int bidCount;
    /** Барааны эзэн (дуудлагыг үүсгэсэн хүсэлтийн эзэн); legacy дуудлагад null. */
    public String sellerId;
    /** Раундын хуваарь; null бол soft-close дүрэм. */
    public List<Round> rounds;
  }

  public enum Rejection {
    NOT_LIVE("Дуудлага худалдаа идэвхгүй байна."),
    NOT_STARTED("Дуудлага худалдаа хараахан эхлээгүй байна."),
    ALREADY_ENDED("Дуудлага худалдаа дууссан байна."),
    NO_TOKENS("Эрх хүрэлцэхгүй байна. Дансаа цэнэглэнэ үү."),
    OWN_AUCTION("Өөрийн бараанд санал өгөх боломжгүй"),
    NOT_FOUND("Дуудлага худалдаа олдсонгүй");

    public final String message;

    Rejection(String message) {
      this.message = message;
    }
  }

  /** Санал хүлээж авах боломжтой эсэхийг шалгана. null = зөвшөөрнө. */
  public static Rejection validateBid(Snapshot a, String userId, Instant now) {
    if (!"live".equals(a.status)) return Rejection.NOT_LIVE;
    if (now.isBefore(a.startsAt)) return Rejection.NOT_STARTED;
    if (!now.isBefore(a.endsAt)) return Rejection.ALREADY_ENDED;
    // Барааны эзэн өөрийн дуудлагад санал өгөхгүй (хуурамч санал / shill bidding-ээс сэргийлнэ)
    if (a.sellerId != null && a.sellerId.equals(userId)) return Rejection.OWN_AUCTION;
    // Тэргүүлж буй хэрэглэгч дахин санал илгээж болно (дуудлагад заасан тооны эрх зарцуулна).
    return null;
  }

  /** Үнийн алхам зөвшөөрөгдөх эсэх: null (auction-ы increment) эсвэл 1..5. */
  public static boolean validStep(Integer step) {
    return step == null || (step >= 1 && step <= 5);
  }

  /** Шинэ үнэ = одоогийн үнэ + (сонгосон алхам, байхгүй бол auction-ы increment). */
  public static int nextPrice(int currentPrice, int increment, Integer step) {
    return currentPrice + (step != null ? step : increment);
  }

  /**
   * Soft-close сунгалт: дуусахад softCloseSec-ээс бага хугацаа үлдсэн үед санал ирвэл
   * `now + extendSec` хүртэл сунгана (одоогийн endsAt-ээс богиносгохгүй,
   * hardCloseAt-ээс хэтрүүлэхгүй).
   */
  public static Instant computeNewEndsAt(Snapshot a, Instant now) {
    if (a.rounds != null && !a.rounds.isEmpty()) {
      // Раундтай: тоолуур одоогийн раундын хугацаагаар шинээр эхэлнэ (өмнөхөөс эрт байж болно)
      Round r = AuctionRounds.roundAt(a.rounds, now);
      Instant next = now.plusSeconds(r.durationSec());
      if (a.hardCloseAt != null && next.isAfter(a.hardCloseAt)) next = a.hardCloseAt;
      return next;
    }
    long msLeft = a.endsAt.toEpochMilli() - now.toEpochMilli();
    if (msLeft > a.softCloseSec * 1000L) return a.endsAt;
    Instant extended = now.plusSeconds(a.extendSec);
    if (extended.isBefore(a.endsAt)) extended = a.endsAt;
    if (a.hardCloseAt != null && extended.isAfter(a.hardCloseAt)) extended = a.hardCloseAt;
    return extended;
  }

  /** Санал илгээхэд хангалттай эрх байгаа эсэх: төлбөртэй эрх + урамшууллын эрхийн нийлбэр >= саналын үнэ. */
  public static boolean hasTokens(int balance, int bonusTokens, int cost) {
    return balance + bonusTokens >= cost;
  }

  /** Саналын эрхийн хуваарилалт: bonus = урамшууллын эрх, paid = төлбөртэй эрх. */
  public record TokenSplit(int bonus, int paid) {}

  /** Урамшууллын эрхийг түрүүлж (cost хүртэл) зарцуулж, үлдсэнийг төлбөртэй эрхээс хасна. */
  public static TokenSplit splitCost(int bonusTokens, int cost) {
    int bonus = Math.min(Math.max(bonusTokens, 0), cost);
    return new TokenSplit(bonus, cost - bonus);
  }

  static Snapshot fromRow(Map<String, Object> r) {
    Snapshot s = new Snapshot();
    s.status = (String) r.get("status");
    s.startsAt = (Instant) r.get("startsAt");
    s.endsAt = (Instant) r.get("endsAt");
    s.currentPrice = intOf(r.get("currentPrice"));
    s.increment = intOf(r.get("increment"));
    s.softCloseSec = intOf(r.get("softCloseSec"));
    s.bidTokenCost = Math.max(1, intOf(r.get("bidTokenCost")));
    s.extendSec = intOf(r.get("extendSec"));
    s.hardCloseAt = (Instant) r.get("hardCloseAt");
    s.lastBidderId = (String) r.get("lastBidderId");
    s.bidCount = intOf(r.get("bidCount"));
    s.sellerId = (String) r.get("sellerId");
    s.rounds = AuctionRounds.parse((String) r.get("rounds"));
    return s;
  }

  private static int intOf(Object o) {
    return o == null ? 0 : ((Number) o).intValue();
  }
}
