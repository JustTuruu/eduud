package mn.eduud.wallet;

import java.util.Map;
import java.util.TreeMap;

/**
 * Худалдан авалтын кредитийн цэвэр дүрэм — DB-ээс хараат бус.
 *
 * <p>Кредит: дуудлагад хожигдсон оролцогч зарцуулсан ТӨЛБӨРТЭЙ эрхийнхээ тоо × CREDIT_PER_TOKEN_MNT.
 * Хугацаа дуусахгүй, бэлэн мөнгө болгон гаргах/шилжүүлэх боломжгүй, зөвхөн дараа хожсон
 * захиалгын төлбөрөөс хасагдана. Урамшууллын (үнэгүй) эрх кредит өгөхгүй.
 */
public final class CreditRules {
  private CreditRules() {}

  /**
   * Хэрэглэгч бүрийн ТӨЛБӨРТЭЙ эрхийн зарцуулалтаас олгох кредит (₮). Ялагчийг хасна;
   * 0 эрхтэй/0₮ болсон хэрэглэгчийг оруулахгүй. Үр дүн нь user id-аар эрэмбэлэгдсэн
   * (wallet-уудыг тогтмол дарааллаар түгжихэд хэрэгтэй).
   *
   * @param paidTokensByUser хэрэглэгч -> тухайн дуудлагад зарцуулсан төлбөртэй эрх
   * @param winnerId ялагч (байхгүй бол null — бүх оролцогч кредит авна)
   * @param perTokenMnt нэг эрхэд ногдох кредит (₮)
   */
  public static Map<String, Integer> creditForAuction(
      Map<String, Integer> paidTokensByUser, String winnerId, int perTokenMnt) {
    Map<String, Integer> out = new TreeMap<>();
    if (paidTokensByUser == null || perTokenMnt <= 0) return out;
    for (Map.Entry<String, Integer> e : paidTokensByUser.entrySet()) {
      if (e.getKey() == null || e.getKey().equals(winnerId)) continue;
      int tokens = e.getValue() == null ? 0 : e.getValue();
      if (tokens <= 0) continue;
      long credit = (long) tokens * perTokenMnt;
      out.put(e.getKey(), (int) Math.min(credit, Integer.MAX_VALUE));
    }
    return out;
  }

  /**
   * Захиалгад шинээр нөөцлөх кредит: min(эзэмшиж буй кредит, эцсийн үнэ - аль хэдийн хасагдсан).
   * Хэзээ ч сөрөг болохгүй.
   */
  public static int reserveAmount(int creditMnt, int finalPrice, int alreadyApplied) {
    int remaining = Math.max(0, finalPrice - Math.max(0, alreadyApplied));
    return Math.max(0, Math.min(Math.max(0, creditMnt), remaining));
  }

  /** Төлөх дүн = эцсийн үнэ - хасагдсан кредит (0-ээс бага болохгүй). */
  public static int amountDue(int finalPrice, int creditApplied) {
    return Math.max(0, finalPrice - Math.max(0, creditApplied));
  }
}
