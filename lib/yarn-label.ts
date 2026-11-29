// Shared label types + pure helpers. Safe to import from client components.

import type { WeightCategory } from "@/lib/mock";

export type YarnLabel = {
  brand: string | null;
  product_line: string | null;
  fiber: string | null;
  weight_category: string | null;
  yardage: number | null;
  meters: number | null;
  skein_weight_grams: number | null;
  colorway: string | null;
  dye_lot: string | null;
  needle_size: string | null;
  swatch_hex: string | null;
};

export type RavelryYarn = {
  id: number;
  name: string; // product line, e.g. "Rios"
  company: string; // e.g. "Malabrigo Yarn"
  permalink: string;
  url: string;
  weight: WeightCategory | null;
  weightName: string | null; // Ravelry's own label, e.g. "Super Bulky"
  yardage: number | null;
  grams: number | null;
  fiber: string | null; // "100% Superwash Merino" style
  discontinued: boolean;
};

export type RavelryMatch = {
  yarn: RavelryYarn | null;
  matchedBy: "auto" | "ai" | "none";
  candidates: RavelryYarn[];
  // Which label fields were replaced with Ravelry values.
  overrides: (keyof YarnLabel)[];
};

// Apply canonical values from a Ravelry yarn onto the label. Colorway, dye
// lot, swatch and needle size always stay from the band.
export function applyRavelry(
  label: YarnLabel,
  y: RavelryYarn
): { label: YarnLabel; overrides: (keyof YarnLabel)[] } {
  const out: YarnLabel = { ...label };
  const overrides: (keyof YarnLabel)[] = [];
  const set = <K extends keyof YarnLabel>(k: K, v: YarnLabel[K]) => {
    if (v == null || v === "") return;
    if (out[k] !== v) overrides.push(k);
    out[k] = v;
  };

  set("brand", y.company);
  set("product_line", y.name);
  set("weight_category", y.weight);
  set("fiber", y.fiber);
  set("yardage", y.yardage);
  if (y.yardage != null) set("meters", Math.round(y.yardage * 0.9144));
  set("skein_weight_grams", y.grams);
  return { label: out, overrides };
}

// Numeric label fields are stored as integers; the model happily returns 99.7.
export function roundLabel<T extends Partial<YarnLabel>>(label: T): T {
  const out = { ...label };
  for (const k of ["yardage", "meters", "skein_weight_grams"] as const) {
    if (k in out) {
      const v = out[k];
      (out as Record<string, unknown>)[k] =
        v == null || v === ("" as unknown) || !Number.isFinite(Number(v)) ? null : Math.round(Number(v));
    }
  }
  return out;
}

const TEXT_FIELDS = [
  "brand",
  "product_line",
  "fiber",
  "weight_category",
  "colorway",
  "dye_lot",
  "needle_size",
  "swatch_hex",
] as const;
const NUMBER_FIELDS = ["yardage", "meters", "skein_weight_grams"] as const;

// Validates a label sent by a client (e.g. one the iOS app read on-device).
// Unknown keys are dropped, text is trimmed and capped, numbers must be finite
// and non-negative. Returns null if the input isn't an object or has no brand
// or product line to search Ravelry with.
export function parseClientLabel(input: unknown): YarnLabel | null {
  if (!input || typeof input !== "object" || Array.isArray(input)) return null;
  const src = input as Record<string, unknown>;
  const out = {} as YarnLabel;
  for (const k of TEXT_FIELDS) {
    const v = src[k];
    out[k] = typeof v === "string" && v.trim() ? v.trim().slice(0, 200) : null;
  }
  for (const k of NUMBER_FIELDS) {
    const n = Number(src[k]);
    out[k] = src[k] != null && src[k] !== "" && Number.isFinite(n) && n >= 0 ? Math.round(n) : null;
  }
  return out.brand || out.product_line ? out : null;
}
