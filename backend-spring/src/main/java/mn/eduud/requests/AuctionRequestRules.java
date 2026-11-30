package mn.eduud.requests;

import java.time.Instant;
import java.util.List;
import java.util.Set;
import mn.eduud.common.ApiException;

/** Дуудлага худалдааны хүсэлтийн цэвэр дүрэм (DB-ээс хараат бус): шалгалт, төлөв шилжилт. */
public final class AuctionRequestRules {
  public static final int TITLE_MIN = 3;
  public static final int TITLE_MAX = 120;
  public static final int DESCRIPTION_MIN = 10;
  public static final int DESCRIPTION_MAX = 4000;
  public static final int OTHER_MAX = 1000;
  public static final long START_PRICE_MAX = 1_000_000_000L;

  public static final List<String> DECISION_STATUSES = List.of("reviewing", "approved", "rejected", "info_requested");
  public static final List<String> ALL_STATUSES =
      List.of(
          "draft",
          "pending",
          "reviewing",
          "info_requested",
          "approved",
          "rejected",
          "cancelled",
          "awaiting_confirmation",
          "confirmed",
          "declined");

  private static final Set<String> EDITABLE = Set.of("draft", "info_requested");
  private static final Set<String> CANCELLABLE = Set.of("draft", "pending", "info_requested");
  private static final Set<String> DECIDABLE = Set.of("pending", "reviewing", "info_requested");

  private AuctionRequestRules() {}

  /** Хоосон зайг тайрч, хоосон бол null буцаана. */
  public static String clean(String value) {
    if (value == null) {
      return null;
    }
    String t = value.trim();
    return t.isEmpty() ? null : t;
  }

  /** Гарчгийг шалгаж тайрсан утгыг буцаана. */
  public static String validateTitle(String title) {
    String t = clean(title);
    if (t == null || t.length() < TITLE_MIN || t.length() > TITLE_MAX) {
      throw ApiException.badRequest("Гарчиг " + TITLE_MIN + "-" + TITLE_MAX + " тэмдэгт байх ёстой.");
    }
    return t;
  }

  public static String validateDescription(String description) {
    String t = clean(description);
    if (t == null || t.length() < DESCRIPTION_MIN || t.length() > DESCRIPTION_MAX) {
      throw ApiException.badRequest(
          "Тайлбар " + DESCRIPTION_MIN + "-" + DESCRIPTION_MAX + " тэмдэгт байх ёстой.");
    }
    return t;
  }

  public static Integer validateStartPrice(Long startPrice) {
    if (startPrice == null) {
      return null;
    }
    if (startPrice < 0 || startPrice > START_PRICE_MAX) {
      throw ApiException.badRequest("Эхлэх үнэ 0-ээс " + START_PRICE_MAX + "₮ хооронд байх ёстой.");
    }
    return startPrice.intValue();
  }

  /** Заавал биш тэмдэгт талбар: тайрч, урт хэтэрвэл алдаа. */
  public static String validateOptional(String value, String label) {
    String t = clean(value);
    if (t != null && t.length() > OTHER_MAX) {
      throw ApiException.badRequest(label + " " + OTHER_MAX + " тэмдэгтээс хэтэрч болохгүй.");
    }
    return t;
  }

  public static String initialStatus(Boolean draft) {
    return Boolean.TRUE.equals(draft) ? "draft" : "pending";
  }

  public static boolean canEdit(String status) {
    return EDITABLE.contains(status);
  }

  public static boolean canCancel(String status) {
    return CANCELLABLE.contains(status);
  }

  public static boolean canDecide(String currentStatus) {
    return DECIDABLE.contains(currentStatus);
  }

  /** Дуудлага худалдаа үүсгэх боломжтой эсэх: зөвхөн зөвшөөрөгдсөн (approved) хүсэлт. */
  public static boolean canCreateAuction(String status) {
    return "approved".equals(status);
  }

  /** Засварлаж илгээхэд шинэ төлөв: submit бол pending, үгүй бол хэвээр. */
  public static String statusAfterEdit(String current, boolean submit) {
    return submit ? "pending" : current;
  }

  // ---------- Барааны эзний зөвшөөрөл (SD-08 «Хүсэлт илгээгчийн зөвшөөрөл») ----------

  public static final int OWNER_NOTE_MAX = 500;

  /** Админ нөхцөлийг эзэнд илгээж болох эсэх: зөвхөн approved (засвар хүссэний дараа ч approved-д буцна). */
  public static boolean canSendTerms(String status) {
    return "approved".equals(status);
  }

  /** Эзэн нөхцөлийг зөвшөөрч болох эсэх: awaiting_confirmation ба хугацаа дуусаагүй. */
  public static boolean canAcceptTerms(String status, Instant deadline, Instant now) {
    return "awaiting_confirmation".equals(status) && !isTermsExpired(deadline, now);
  }

  /** Эзэн татгалзах боломжтой эсэх: зөвхөн хариу хүлээж буй төлөвт. */
  public static boolean canDeclineTerms(String status) {
    return "awaiting_confirmation".equals(status);
  }

  /** Эзэн засвар хүсэх боломжтой эсэх: зөвхөн хариу хүлээж буй төлөвт. */
  public static boolean canReviseTerms(String status) {
    return "awaiting_confirmation".equals(status);
  }

  /** Хариу өгөх хугацаа дууссан эсэх (deadline байхгүй бол дуусаагүй гэж үзнэ). */
  public static boolean isTermsExpired(Instant deadline, Instant now) {
    return deadline != null && !now.isBefore(deadline);
  }

  /** Дуудлагыг нийтлэх боломжтой эсэх: хүсэлт заавал confirmed. (Хүсэлтгүй legacy дуудлагад хамаарахгүй.) */
  public static boolean canPublishAuction(String requestStatus) {
    return "confirmed".equals(requestStatus);
  }

  /** Эзний хариуг хүлээж байх үед админ draft дуудлагыг засахыг хориглоно. */
  public static boolean canAdminEditAuction(String requestStatus) {
    return !"awaiting_confirmation".equals(requestStatus);
  }

  /** Зөвшөөрсөн нөхцөл өөрчлөгдвөл (confirmed) хүсэлт approved болж, нөхцөлийг дахин илгээх ёстой. */
  public static boolean resetsConfirmation(String requestStatus, boolean termsChanged) {
    return termsChanged && "confirmed".equals(requestStatus);
  }

  /** Эзний татгалзах шалтгаан (заавал биш) / засварын тэмдэглэл: тайрч, уртыг шалгана. */
  public static String validateOwnerNote(String note, boolean required) {
    String n = clean(note);
    if (n == null && required) {
      throw ApiException.badRequest("Тэмдэглэл бичнэ үү.");
    }
    if (n != null && n.length() > OWNER_NOTE_MAX) {
      throw ApiException.badRequest("Тэмдэглэл " + OWNER_NOTE_MAX + " тэмдэгтээс хэтэрч болохгүй.");
    }
    return n;
  }

  /** Админы шийдвэрийн шалгалт: төлөв зөвшөөрөгдсөн эсэх, татгалзах / мэдээлэл шаардах үед тэмдэглэл заавал. */
  public static String validateDecision(String status, String note) {
    if (status == null || !DECISION_STATUSES.contains(status)) {
      throw ApiException.badRequest("Шийдвэрийн төлөв буруу байна.");
    }
    String n = validateOptional(note, "Тэмдэглэл");
    if (("rejected".equals(status) || "info_requested".equals(status)) && n == null) {
      throw ApiException.badRequest("Татгалзах эсвэл нэмэлт мэдээлэл шаардахад тэмдэглэл заавал бичнэ.");
    }
    return n;
  }
}
