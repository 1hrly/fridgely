import entries from "../../../ios/Fridgely/IngredientCatalog.json";

export const catalog = entries;
const byName = new Map(entries.flatMap((entry) => entry.names.map((name) => [name.toLowerCase(), entry] as const)));
const units = new Map<string, [string, number]>([
  ["pcs", ["pcs", 1]], ["g", ["g", 1]], ["kg", ["g", 1000]], ["oz", ["g", 28.349523125]],
  ["lb", ["g", 453.59237]], ["ml", ["ml", 1]], ["l", ["ml", 1000]],
]);

export function measure(name: string, raw: string) {
  const key = name.trim().toLowerCase();
  let unit = raw.trim().toLowerCase();
  if (["", "item", "items", "pc", "piece", "pieces", "count", "each"].includes(unit)) unit = "pcs";
  if (unit === "cups") unit = "cup";
  if (unit === "bunches") unit = "bunch";
  if (unit === "tablespoon" || unit === "tablespoons") unit = "tbsp";
  const entry = byName.get(key);
  const [dimension, scale] = units.get(unit) ?? [unit, 1];
  if (entry) {
    const conversions: Record<string, number | undefined> = entry.conversions;
    const factor = Object.hasOwn(conversions, unit) ? conversions[unit] : dimension === entry.unit ? scale : undefined;
    if (factor) return { catalogId: entry.id, unit: entry.unit, factor, entry };
  }
  return { catalogId: `custom:${key}:${dimension}`, unit: units.has(unit) ? dimension : "pcs", factor: scale };
}

// Legacy clients expect a nutrition object. Never ask the model for totals.
export function nutrition(parts: { name: string; quantity: number; unit: string }[], servings = 1) {
  const values = { calories: 0, protein: 0, carbs: 0, fat: 0 };
  const keys = ["calories", "protein", "carbs", "fat"] as const;
  for (const part of parts) {
    const { entry, factor } = measure(part.name, part.unit);
    if (!entry) continue;
    const scale = part.quantity * factor * entry.gramsPerBase / 100 / servings;
    for (const key of keys) values[key] += entry.per100g[key] * scale;
  }
  for (const key of keys) values[key] = Math.round(values[key]);
  return values;
}
