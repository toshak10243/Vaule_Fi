import { describe, expect, it } from "vitest";
import { ADMIN_BRAND, ADMIN_NAV_ITEMS, getPublicApiLabel } from "./config";

describe("admin-web foundation config", () => {
  it("exposes ValuFi Admin brand identity without financial scope", () => {
    expect(ADMIN_BRAND.name).toBe("ValuFi Admin");
    const forbidden = ["transaction", "ledger", "balance", "bank", "receipt"];
    for (const item of ADMIN_NAV_ITEMS) {
      const lower = item.label.toLowerCase();
      for (const word of forbidden) {
        expect(lower).not.toContain(word);
      }
    }
  });

  it("includes only the foundation route as ready in P0.06", () => {
    const readyItems = ADMIN_NAV_ITEMS.filter(
      (item) => item.status === "ready",
    );
    expect(readyItems).toHaveLength(1);
    expect(readyItems[0]?.id).toBe("overview");
  });

  it("returns a non-sensitive environment label", () => {
    expect(getPublicApiLabel().length).toBeGreaterThan(0);
  });
});
