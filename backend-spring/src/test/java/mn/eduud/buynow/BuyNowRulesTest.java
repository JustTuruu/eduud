package mn.eduud.buynow;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import java.time.Instant;
import mn.eduud.buynow.BuyNowRules.Tier;
import mn.eduud.buynow.BuyNowRules.Unavailable;
import mn.eduud.common.ApiException;
import org.junit.jupiter.api.Test;

class BuyNowRulesTest {
  private static final int V = 650;
  private static final Instant NOW = Instant.parse("2026-12-01T00:00:00Z");
  private static final Instant FUTURE = NOW.plusSeconds(3600);

  @Test
  void tierForFollowsThresholds() {
    assertThat(BuyNowRules.tierFor(0)).isNull();
    assertThat(BuyNowRules.tierFor(49)).isNull();
    assertThat(BuyNowRules.tierFor(50)).isEqualTo(new Tier(5, 50));
    assertThat(BuyNowRules.tierFor(149).pct()).isEqualTo(5);
    assertThat(BuyNowRules.tierFor(150).pct()).isEqualTo(10);
    assertThat(BuyNowRules.tierFor(299).pct()).isEqualTo(10);
    assertThat(BuyNowRules.tierFor(300).pct()).isEqualTo(15);
    assertThat(BuyNowRules.tierFor(499).pct()).isEqualTo(15);
    assertThat(BuyNowRules.tierFor(500).pct()).isEqualTo(20);
    assertThat(BuyNowRules.tierFor(100_000).pct()).isEqualTo(20);
  }

  @Test
  void nextTierIsFirstUnreachedOrNull() {
    assertThat(BuyNowRules.nextTier(0)).isEqualTo(new Tier(5, 50));
    assertThat(BuyNowRules.nextTier(50)).isEqualTo(new Tier(10, 150));
    assertThat(BuyNowRules.nextTier(499)).isEqualTo(new Tier(20, 500));
    assertThat(BuyNowRules.nextTier(500)).isNull();
  }

  @Test
  void discountIsPercentOfPriceWhenBelowCap() {
    // 1 000 000₮: 5% = 50 000 (cap 50·650 = 32 500 -> cap барина)
    assertThat(BuyNowRules.discount(1_000_000, new Tier(5, 50), V)).isEqualTo(32_500);
    // 200 000₮: 5% = 10 000 < 32 500
    assertThat(BuyNowRules.discount(200_000, new Tier(5, 50), V)).isEqualTo(10_000);
    // 10% бага үнэ: 300 000 -> 30 000 (cap 97 500)
    assertThat(BuyNowRules.discount(300_000, new Tier(10, 150), V)).isEqualTo(30_000);
  }

  @Test
  void discountIsCappedByThresholdTimesBidValue() {
    // 20% шат: cap = 500 · 650 = 325 000
    assertThat(BuyNowRules.discount(1_000_000, new Tier(20, 500), V)).isEqualTo(200_000);
    assertThat(BuyNowRules.discount(2_000_000, new Tier(20, 500), V)).isEqualTo(325_000);
    assertThat(BuyNowRules.discount(10_000_000, new Tier(20, 500), V)).isEqualTo(325_000);
  }

  @Test
  void discountFloorsAndHandlesNoTier() {
    assertThat(BuyNowRules.discount(999, new Tier(5, 50), V)).isEqualTo(49); // floor(49.95)
    assertThat(BuyNowRules.discount(1_000_000, null, V)).isZero();
    assertThat(BuyNowRules.discount(0, new Tier(5, 50), V)).isZero();
    assertThat(BuyNowRules.payable(1_000_000, new Tier(20, 500), V)).isEqualTo(800_000);
  }

  @Test
  void pointsAfterConsumesThresholdAndNeverGoesNegative() {
    assertThat(BuyNowRules.pointsAfter(200, new Tier(10, 150))).isEqualTo(50);
    assertThat(BuyNowRules.pointsAfter(150, new Tier(10, 150))).isZero();
    assertThat(BuyNowRules.pointsAfter(10, new Tier(10, 150))).isZero(); // доод хязгаар 0
    assertThat(BuyNowRules.pointsAfter(77, null)).isEqualTo(77);
  }

  @Test
  void chooseTierDefaultsToBestAndAllowsLower() {
    assertThat(BuyNowRules.chooseTier(320, null).pct()).isEqualTo(15);
    assertThat(BuyNowRules.chooseTier(320, 5).pct()).isEqualTo(5);
    assertThat(BuyNowRules.chooseTier(320, 15).pct()).isEqualTo(15);
    assertThat(BuyNowRules.chooseTier(10, null)).isNull();
    assertThat(BuyNowRules.chooseTier(900, 0)).isNull(); // хөнгөлөлтгүй
  }

  @Test
  void chooseTierRejectsUnaffordableOrUnknown() {
    assertThatThrownBy(() -> BuyNowRules.chooseTier(100, 10)).isInstanceOf(ApiException.class);
    assertThatThrownBy(() -> BuyNowRules.chooseTier(900, 7)).isInstanceOf(ApiException.class);
  }

  @Test
  void sellerPayoutIsEightyPercent() {
    assertThat(BuyNowRules.sellerPayout(1_000_000)).isEqualTo(800_000);
    assertThat(BuyNowRules.sellerPayout(999)).isEqualTo(799);
    // Хамгийн их хөнгөлөлтөд ч платформ зардалгүй: 20% хөнгөлөлт ≤ 20% хувь
    long price = 500_000;
    assertThat(price - BuyNowRules.discount(price, new Tier(20, 500), V)).isGreaterThanOrEqualTo(BuyNowRules.sellerPayout(price));
  }

  @Test
  void availabilityOnlyWhenScheduledAndPriceSetAndNotSeller() {
    assertThat(BuyNowRules.unavailable("scheduled", 100_000, "S", "U", FUTURE, NOW)).isNull();
    assertThat(BuyNowRules.unavailable("scheduled", null, "S", "U", FUTURE, NOW)).isEqualTo(Unavailable.NOT_SET);
    assertThat(BuyNowRules.unavailable("scheduled", 0, "S", "U", FUTURE, NOW)).isEqualTo(Unavailable.NOT_SET);
    assertThat(BuyNowRules.unavailable("live", 100_000, "S", "U", FUTURE, NOW)).isEqualTo(Unavailable.NOT_SCHEDULED);
    assertThat(BuyNowRules.unavailable("sold", 100_000, "S", "U", FUTURE, NOW)).isEqualTo(Unavailable.NOT_SCHEDULED);
    assertThat(BuyNowRules.unavailable("draft", 100_000, "S", "U", FUTURE, NOW)).isEqualTo(Unavailable.NOT_SCHEDULED);
    assertThat(BuyNowRules.unavailable("scheduled", 100_000, "S", "S", FUTURE, NOW)).isEqualTo(Unavailable.OWN_AUCTION);
    // legacy (эзэнгүй) дуудлагад эзний хориг хамаарахгүй
    assertThat(BuyNowRules.unavailable("scheduled", 100_000, null, "U", FUTURE, NOW)).isNull();
    // Эхлэх цаг болсон боловч scheduler хараахан live болгоогүй
    assertThat(BuyNowRules.unavailable("scheduled", 100_000, "S", "U", NOW, NOW)).isEqualTo(Unavailable.STARTED);
  }

  @Test
  void requireAvailableThrowsWithStatusCodes() {
    assertThatThrownBy(() -> BuyNowRules.requireAvailable("sold", 1, "S", "U", FUTURE, NOW))
        .isInstanceOfSatisfying(ApiException.class, e -> assertThat(e.status().value()).isEqualTo(409));
    assertThatThrownBy(() -> BuyNowRules.requireAvailable("scheduled", 1, "S", "S", FUTURE, NOW))
        .isInstanceOfSatisfying(ApiException.class, e -> assertThat(e.status().value()).isEqualTo(403));
    BuyNowRules.requireAvailable("scheduled", 1, "S", "U", FUTURE, NOW); // алдаагүй
  }

  @Test
  void statusAfterExpiryDependsOnStartTime() {
    assertThat(BuyNowRules.statusAfterExpiry(FUTURE, NOW)).isEqualTo("scheduled");
    assertThat(BuyNowRules.statusAfterExpiry(NOW, NOW)).isEqualTo("cancelled");
    assertThat(BuyNowRules.statusAfterExpiry(NOW.minusSeconds(1), NOW)).isEqualTo("cancelled");
  }

  @Test
  void validatePrice() {
    assertThat(BuyNowRules.validatePrice(null)).isNull();
    assertThat(BuyNowRules.validatePrice(500_000L)).isEqualTo(500_000);
    assertThatThrownBy(() -> BuyNowRules.validatePrice(0L)).isInstanceOf(ApiException.class);
    assertThatThrownBy(() -> BuyNowRules.validatePrice(-5L)).isInstanceOf(ApiException.class);
    assertThatThrownBy(() -> BuyNowRules.validatePrice(5_000_000_000L)).isInstanceOf(ApiException.class);
  }

  @Test
  void quotesMarkEligibility() {
    var q = BuyNowRules.quotes(1_000_000, 160, V);
    assertThat(q).hasSize(4);
    assertThat(q.get(0).eligible()).isTrue();
    assertThat(q.get(1).eligible()).isTrue();
    assertThat(q.get(2).eligible()).isFalse();
    assertThat(q.get(3).eligible()).isFalse();
    assertThat(q.get(1).payMnt()).isEqualTo(1_000_000 - 97_500);
  }

  @Test
  void pointsInfoGivesTierAndNext() {
    var info = BuyNowRules.pointsInfo(160);
    assertThat(info.get("spentPoints")).isEqualTo(160);
    assertThat(((java.util.Map<?, ?>) info.get("tier")).get("pct")).isEqualTo(10);
    assertThat(((java.util.Map<?, ?>) info.get("nextTier")).get("remaining")).isEqualTo(140);
    assertThat(BuyNowRules.pointsInfo(600).get("nextTier")).isNull();
    assertThat(BuyNowRules.pointsInfo(0).get("tier")).isNull();
  }
}
