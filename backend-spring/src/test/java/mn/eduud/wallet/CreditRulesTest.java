package mn.eduud.wallet;

import static org.assertj.core.api.Assertions.assertThat;

import java.util.HashMap;
import java.util.Map;
import org.junit.jupiter.api.Test;

class CreditRulesTest {
  @Test
  void creditIsPaidTokensTimesRateExcludingWinner() {
    Map<String, Integer> paid = Map.of("W", 10, "A", 4, "B", 1);
    Map<String, Integer> credit = CreditRules.creditForAuction(paid, "W", 650);
    assertThat(credit).containsExactly(Map.entry("A", 2600), Map.entry("B", 650));
  }

  @Test
  void zeroPaidTokensGetNoCredit() {
    // Зөвхөн урамшууллын эрхээр оролцсон хэрэглэгч paid map-д 0 эсвэл огт байхгүй
    Map<String, Integer> paid = new HashMap<>();
    paid.put("A", 0);
    paid.put("B", 3);
    paid.put("C", null);
    assertThat(CreditRules.creditForAuction(paid, "W", 650)).containsExactly(Map.entry("B", 1950));
  }

  @Test
  void noWinnerEveryoneGetsCredit() {
    Map<String, Integer> paid = Map.of("A", 2, "B", 3);
    assertThat(CreditRules.creditForAuction(paid, null, 100)).containsExactly(Map.entry("A", 200), Map.entry("B", 300));
  }

  @Test
  void cancelledAuctionNullWinnerCreditsEveryPaidBidder() {
    Map<String, Integer> paid = Map.of("A", 1, "B", 7, "C", 0);
    assertThat(CreditRules.creditForAuction(paid, null, 650))
        .containsExactly(Map.entry("A", 650), Map.entry("B", 4550));
  }

  @Test
  void emptyOrDisabledRateGivesNothing() {
    assertThat(CreditRules.creditForAuction(Map.of(), "W", 650)).isEmpty();
    assertThat(CreditRules.creditForAuction(null, "W", 650)).isEmpty();
    assertThat(CreditRules.creditForAuction(Map.of("A", 5), "W", 0)).isEmpty();
    assertThat(CreditRules.creditForAuction(Map.of("W", 5), "W", 650)).isEmpty();
  }

  @Test
  void creditDoesNotOverflow() {
    assertThat(CreditRules.creditForAuction(Map.of("A", Integer.MAX_VALUE), "W", 650))
        .containsEntry("A", Integer.MAX_VALUE);
  }

  @Test
  void reserveIsMinOfCreditAndRemainingPrice() {
    assertThat(CreditRules.reserveAmount(5000, 20000, 0)).isEqualTo(5000);
    assertThat(CreditRules.reserveAmount(50000, 20000, 0)).isEqualTo(20000);
    assertThat(CreditRules.reserveAmount(50000, 20000, 15000)).isEqualTo(5000);
  }

  @Test
  void reserveIsZeroWhenAlreadyFullyCoveredOrNoCredit() {
    assertThat(CreditRules.reserveAmount(50000, 20000, 20000)).isZero();
    assertThat(CreditRules.reserveAmount(50000, 20000, 25000)).isZero();
    assertThat(CreditRules.reserveAmount(0, 20000, 0)).isZero();
    assertThat(CreditRules.reserveAmount(-5, 20000, 0)).isZero();
  }

  @Test
  void repeatedReserveDoesNotDoubleApply() {
    int applied = 0;
    int credit = 8000;
    int price = 20000;
    int x1 = CreditRules.reserveAmount(credit, price, applied);
    applied += x1;
    credit -= x1;
    int x2 = CreditRules.reserveAmount(credit, price, applied);
    assertThat(x1).isEqualTo(8000);
    assertThat(x2).isZero();
    assertThat(CreditRules.amountDue(price, applied)).isEqualTo(12000);
  }

  @Test
  void amountDueNeverNegative() {
    assertThat(CreditRules.amountDue(20000, 20000)).isZero();
    assertThat(CreditRules.amountDue(20000, 30000)).isZero();
    assertThat(CreditRules.amountDue(20000, 0)).isEqualTo(20000);
  }
}
