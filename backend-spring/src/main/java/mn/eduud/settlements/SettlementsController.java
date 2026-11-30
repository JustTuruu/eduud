package mn.eduud.settlements;

import java.util.List;
import java.util.Map;
import java.util.UUID;
import mn.eduud.common.auth.AuthAnnotations.Roles;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

/** Админ: барааны эзэнд олгох дүнгийн жагсаалт, шилжүүлгийг гараар баталгаажуулах. */
@Roles("admin")
@RestController
public class SettlementsController {
  private final SettlementService settlements;

  public SettlementsController(SettlementService settlements) {
    this.settlements = settlements;
  }

  public record MarkPaidDto(String note) {}

  @GetMapping("/admin/settlements")
  public List<Map<String, Object>> list(@RequestParam(required = false) String status) {
    return settlements.list(status);
  }

  @PostMapping("/admin/settlements/{auctionId}/mark-paid")
  public Map<String, Object> markPaid(@PathVariable UUID auctionId, @RequestBody(required = false) MarkPaidDto dto) {
    return settlements.markPaid(auctionId.toString(), dto == null ? null : dto.note());
  }
}
