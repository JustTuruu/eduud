package mn.eduud.requests;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import mn.eduud.common.ApiException;
import mn.eduud.requests.RevenueRules.Estimate;
import org.junit.jupiter.api.Test;

/** docs/business_model.md-ийн томьёо ба жишээнүүд (v = 650₮, s = 40%). */
class RevenueRulesTest {
  private static final int V = 650;

  @Test
  void bidShareIsSharePctOfBidValueTimesBids() {
    assertThat(RevenueRules.sellerBidShare(1, 40, V)).isEqualTo(260);
    assertThat(RevenueRules.sellerBidShare(3000, 40, V)).isEqualTo(780_000);
    assertThat(RevenueRules.sellerBidShare(0, 40, V)).isZero();
  }

  @Test
  void bidShareRoundsDownToWholeTugrik() {
    // 33% * 650 = 214.5₮/санал: 1 санал -> 214, 3 санал -> 643 (643.5 -> floor)
    assertThat(RevenueRules.sellerBidShare(1, 33, V)).isEqualTo(214);
    assertThat(RevenueRules.sellerBidShare(3, 33, V)).isEqualTo(643);
    assertThat(RevenueRules.sellerBidShare(2, 33, V)).isEqualTo(429);
  }

  @Test
  void bidShareNegativeBidsRejected() {
    assertThatThrownBy(() -> RevenueRules.sellerBidShare(-1, 40, V)).isInstanceOf(ApiException.class);
  }

  @Test
  void docExample_3000Bids_finalPrice6000_sellerGets786000() {
    assertThat(RevenueRules.sellerPayout(3000, 40, V, 6_000, 0)).isEqualTo(786_000);
    assertThat(RevenueRules.guaranteeTopup(3000, 40, V, 6_000, 0)).isZero();
  }

  @Test
  void docTable_otherRows() {
    assertThat(RevenueRules.sellerPayout(500, 40, V, 1_000, 0)).isEqualTo(131_000);
    assertThat(RevenueRules.sellerPayout(1500, 40, V, 3_000, 0)).isEqualTo(393_000);
    assertThat(RevenueRules.sellerPayout(5000, 40, V, 10_000, 0)).isEqualTo(1_310_000);
  }

  @Test
  void docShareSensitivity_N1500() {
    // 30% -> 295 500, 50% -> 490 500 (F = 3000)
    assertThat(RevenueRules.sellerPayout(1500, 30, V, 3_000, 0)).isEqualTo(295_500);
    assertThat(RevenueRules.sellerPayout(1500, 50, V, 3_000, 0)).isEqualTo(490_500);
  }

  @Test
  void winnerDidNotPay_finalPriceNotCollected_sellerStillGetsBidShare() {
    assertThat(RevenueRules.sellerPayout(3000, 40, V, 0, 0)).isEqualTo(780_000);
  }

  @Test
  void guaranteeRaisesPayoutWhenBidsAreFew() {
    // G = 700 000, 300 санал: s·v·N = 78 000 + F 600 -> баталгаа давамгайлна
    assertThat(RevenueRules.sellerPayout(300, 40, V, 600, 700_000)).isEqualTo(700_000);
    assertThat(RevenueRules.guaranteeTopup(300, 40, V, 600, 700_000)).isEqualTo(621_400);
  }

  @Test
  void guaranteeIgnoredWhenNaturalPayoutIsHigher() {
    assertThat(RevenueRules.sellerPayout(3000, 40, V, 6_000, 700_000)).isEqualTo(786_000);
    assertThat(RevenueRules.guaranteeTopup(3000, 40, V, 6_000, 700_000)).isZero();
  }

  @Test
  void noBids_payoutIsGuaranteeOnly() {
    assertThat(RevenueRules.sellerPayout(0, 40, V, 0, 0)).isZero();
    assertThat(RevenueRules.sellerPayout(0, 40, V, 0, 50_000)).isEqualTo(50_000);
    assertThat(RevenueRules.guaranteeTopup(0, 40, V, 0, 50_000)).isEqualTo(50_000);
  }

  @Test
  void payoutAtGuaranteeBoundary_noTopup() {
    // s·v·N + F = 786 000 = G
    assertThat(RevenueRules.sellerPayout(3000, 40, V, 6_000, 786_000)).isEqualTo(786_000);
    assertThat(RevenueRules.guaranteeTopup(3000, 40, V, 6_000, 786_000)).isZero();
  }

  @Test
  void platformNet_matchesFormula() {
    // (3000·650 + 6000) / 1.1 · 0.99 = 1 760 400 ; - 786 000 = 974 400
    assertThat(RevenueRules.platformNet(3000, V, 6_000, 786_000, 1, 10)).isEqualTo(974_400);
  }

  @Test
  void platformNet_zeroFeeAndVat_isGrossMinusPayout() {
    assertThat(RevenueRules.platformNet(1000, V, 2_000, 262_000, 0, 0)).isEqualTo(650_000 + 2_000 - 262_000);
  }

  @Test
  void platformNet_canBeNegativeWithGuarantee() {
    // G = 700 000 баталгаа, 300 төлбөртэй санал
    long payout = RevenueRules.sellerPayout(300, 40, V, 600, 700_000);
    long net = RevenueRules.platformNet(300, V, 600, payout, 1, 10);
    // (195 000 + 600) / 1.1 · 0.99 = 176 040 ; - 700 000 = -523 960
    assertThat(net).isEqualTo(-523_960);
  }

  @Test
  void platformNet_bonusBidsCostShareButBringNoRevenue() {
    // 1000 санал, үүнээс 200 урамшууллын: эзэнд 1000 санал, орлого зөвхөн 800-аас
    long payout = RevenueRules.sellerPayout(1000, 40, V, 0, 0);
    assertThat(payout).isEqualTo(260_000);
    long net = RevenueRules.platformNet(800, V, 0, payout, 0, 0);
    assertThat(net).isEqualTo(520_000 - 260_000);
  }

  @Test
  void platformNet_roundingIsHalfUpOnce() {
    // 1 санал: 650 / 1.1 · 0.99 = 585.0 ; бөөрөнхийлөлт нэг удаа
    assertThat(RevenueRules.platformNet(1, V, 0, 0, 1, 10)).isEqualTo(585);
    // 100₮ / 1.1 = 90.909 -> 91
    assertThat(RevenueRules.platformNet(0, V, 100, 0, 0, 10)).isEqualTo(91);
  }

  @Test
  void breakEven_docExample() {
    // 700 000 / (260 + 2) = 2671.76 -> 2672
    assertThat(RevenueRules.breakEvenBids(700_000, 40, V, 2)).isEqualTo(2672);
  }

  @Test
  void breakEven_exactDivisionNotRoundedUp() {
    // 262 000 / 262 = 1000 яг
    assertThat(RevenueRules.breakEvenBids(262_000, 40, V, 2)).isEqualTo(1000);
    assertThat(RevenueRules.breakEvenBids(262_001, 40, V, 2)).isEqualTo(1001);
  }

  @Test
  void breakEven_withTokensPerBid() {
    // N = 3: нэг саналд 40% · 650 · 3 = 780 + 2 = 782
    assertThat(RevenueRules.breakEvenBids(782_000, 40, V, 2, 3)).isEqualTo(1000);
    assertThat(RevenueRules.breakEvenBids(782_001, 40, V, 2, 3)).isEqualTo(1001);
    // N = 1 нь хуучин overload-той ижил
    assertThat(RevenueRules.breakEvenBids(700_000, 40, V, 2, 1)).isEqualTo(2672);
  }

  @Test
  void breakEven_nonPositiveTargetIsZero() {
    assertThat(RevenueRules.breakEvenBids(0, 40, V, 2)).isZero();
    assertThat(RevenueRules.breakEvenBids(-5, 40, V, 2)).isZero();
  }

  @Test
  void breakEven_reachesTargetAndPreviousDoesNot() {
    long target = 700_000;
    long n = RevenueRules.breakEvenBids(target, 40, V, 2);
    assertThat(RevenueRules.sellerBidShare(n, 40, V) + n * 2).isGreaterThanOrEqualTo(target);
    assertThat(RevenueRules.sellerBidShare(n - 1, 40, V) + (n - 1) * 2).isLessThan(target);
  }

  @Test
  void estimate_docExample_N3000_startPrice0_increment2() {
    Estimate e = RevenueRules.estimate(3000, 40, V, 0, 0, 2, 1, 10);
    assertThat(e.bids()).isEqualTo(3000);
    assertThat(e.finalPriceMnt()).isEqualTo(6_000);
    assertThat(e.sellerPayoutMnt()).isEqualTo(786_000);
    assertThat(e.platformNetMnt()).isEqualTo(974_400);
  }

  @Test
  void estimate_includesStartPriceInFinalPrice() {
    Estimate e = RevenueRules.estimate(500, 40, V, 0, 1_000, 2, 1, 10);
    assertThat(e.finalPriceMnt()).isEqualTo(2_000);
    assertThat(e.sellerPayoutMnt()).isEqualTo(130_000 + 2_000);
  }

  @Test
  void estimate_withGuarantee() {
    Estimate e = RevenueRules.estimate(100, 40, V, 100_000, 0, 2, 1, 10);
    assertThat(e.sellerPayoutMnt()).isEqualTo(100_000);
    assertThat(e.platformNetMnt()).isNegative();
  }

  @Test
  void estimate_tokensPerBidScalesRevenueNotPrice() {
    Estimate one = RevenueRules.estimate(1000, 40, V, 0, 0, 2, 1, 1, 10);
    Estimate three = RevenueRules.estimate(1000, 40, V, 0, 0, 2, 3, 1, 10);
    assertThat(three.finalPriceMnt()).isEqualTo(one.finalPriceMnt());
    assertThat(three.sellerPayoutMnt()).isEqualTo(RevenueRules.sellerBidShare(3000, 40, V) + three.finalPriceMnt());
    assertThat(three.sellerPayoutMnt()).isGreaterThan(one.sellerPayoutMnt());
  }

  @Test
  void sharePctValidated_20to60() {
    assertThat(RevenueRules.validateSharePct(20)).isEqualTo(20);
    assertThat(RevenueRules.validateSharePct(60)).isEqualTo(60);
    assertThatThrownBy(() -> RevenueRules.validateSharePct(19)).isInstanceOf(ApiException.class);
    assertThatThrownBy(() -> RevenueRules.validateSharePct(61)).isInstanceOf(ApiException.class);
    assertThatThrownBy(() -> RevenueRules.validateSharePct(null)).isInstanceOf(ApiException.class);
  }

  @Test
  void guaranteeValidated_nonNegative() {
    assertThat(RevenueRules.validateGuarantee(0L)).isZero();
    assertThat(RevenueRules.validateGuarantee(700_000L)).isEqualTo(700_000);
    assertThatThrownBy(() -> RevenueRules.validateGuarantee(-1L)).isInstanceOf(ApiException.class);
    assertThatThrownBy(() -> RevenueRules.validateGuarantee(null)).isInstanceOf(ApiException.class);
  }

  @Test
  void validationMessagesAreMongolian() {
    assertThatThrownBy(() -> RevenueRules.validateSharePct(5)).hasMessageContaining("хувь");
    assertThatThrownBy(() -> RevenueRules.validateGuarantee(-5L)).hasMessageContaining("Баталгаат");
  }
}
