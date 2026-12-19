import { z } from "zod";
import type { inventory } from "./inventory";

export const portion = z.strictObject({
  index: z.int().min(0).max(149),
  name: z.string().min(1).max(100),
  unit: z.string().max(24),
  quantity: z.number().positive().max(1_000_000),
});

export function availableFood(stock: z.infer<typeof inventory>, today: string, allows?: (name: string) => boolean) {
  return stock.flatMap((item, index) => (item.expiry && item.expiry < today) || (allows && !allows(item.name)) ? [] : [{
    index, name: item.name, quantity: item.quantity ?? 1, unit: item.unit ?? "", expiry: item.expiry,
  }]);
}

const counts = new Set(["", "item", "items", "pc", "pcs", "piece", "pieces", "count", "each"]);

export function validPortions(available: ReturnType<typeof availableFood>, ingredients: z.infer<typeof portion>[], required: number[] = []) {
  const seen = new Set<number>();
  for (const { index, name, unit, quantity } of ingredients) {
    const item = available.find((food) => food.index === index);
    if (!item || seen.has(index) || item.name !== name || item.unit !== unit || quantity > item.quantity) return false;
    if (counts.has(unit.toLowerCase()) && Number.isInteger(item.quantity) && !Number.isInteger(quantity)) return false;
    seen.add(index);
  }
  return required.every((index) => seen.has(index));
}
