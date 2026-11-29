import { describe, expect, it } from "vitest";
import { parseClientLabel } from "@/lib/yarn-label";

describe("parseClientLabel", () => {
  it("keeps known fields, trims text and rounds numbers", () => {
    const label = parseClientLabel({
      brand: "  Malabrigo ",
      product_line: "Rios",
      yardage: "210.4",
      meters: 192,
      skein_weight_grams: 99.6,
      colorway: "",
      extra: "dropped",
    });
    expect(label).toEqual({
      brand: "Malabrigo",
      product_line: "Rios",
      fiber: null,
      weight_category: null,
      colorway: null,
      dye_lot: null,
      needle_size: null,
      swatch_hex: null,
      yardage: 210,
      meters: 192,
      skein_weight_grams: 100,
    });
    expect(label).not.toHaveProperty("extra");
  });

  it("rejects bad numbers instead of storing them", () => {
    const label = parseClientLabel({ brand: "Cascade", yardage: "lots", meters: -5, skein_weight_grams: Infinity });
    expect(label?.yardage).toBeNull();
    expect(label?.meters).toBeNull();
    expect(label?.skein_weight_grams).toBeNull();
  });

  it("caps very long text", () => {
    expect(parseClientLabel({ brand: "x".repeat(500) })?.brand).toHaveLength(200);
  });

  it("needs a brand or product line to search with", () => {
    expect(parseClientLabel({ colorway: "Sage" })).toBeNull();
    expect(parseClientLabel(null)).toBeNull();
    expect(parseClientLabel([{ brand: "x" }])).toBeNull();
    expect(parseClientLabel("Malabrigo")).toBeNull();
  });
});
