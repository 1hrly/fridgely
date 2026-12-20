import { z } from "zod";
import { groceryKey, lookalike } from "./grocery";
import { measure } from "./catalog";

const name = z.string().trim().min(1).max(100);
const unit = z.string().trim().max(24);
const quantity = z.number().min(0).max(1_000_000);
const item = z.object({
  name, category: z.string().max(60).nullish(), quantity: quantity.positive().nullish(),
  unit: unit.nullish(), expiry: z.iso.date().nullish(),
});
export const inventory = z.array(item).max(150);
export const plan = z.strictObject({
  message: z.string().trim().min(1).max(800),
  checkinHour: z.int().min(-1).max(23),
  actions: z.array(z.strictObject({
    operation: z.enum(["add", "use", "toss", "set", "date"]),
    target: z.int().min(-1).max(149),
    name, quantity, unit,
    category: z.enum(["Produce", "Dairy", "Meat & fish", "Leftovers", "Drinks", "Other"]),
    expiry: z.union([z.iso.date(), z.literal("")]),
  })).max(20),
});

const fraction = z.number().min(0).max(1);
const bounds = z.strictObject({ left: fraction, top: fraction, right: fraction, bottom: fraction })
  .refine((box) => box.left < box.right && box.top < box.bottom);
export const locatedScan = plan.extend({
  actions: z.array(plan.shape.actions.element.extend({ bounds: bounds.nullable() })).max(20),
});
export const scoredScan = locatedScan.extend({
  actions: z.array(locatedScan.shape.actions.element.extend({ visualRipenessScore: fraction.nullable() })).max(20),
});

type Item = z.infer<typeof item>;
const normalized = (s: string) => s.trim().toLowerCase();

// "today" comes from the phone. Do calendar arithmetic on date-only values, not the Worker's time zone.
export function expiryHint(message: string, today: string) {
  const phrases = [...message.matchAll(/\b(?:expires?|expiring|expiry|best before|use by)\s+(?:on\s+)?(today|tomorrow|in \d{1,3} days?|(?:next |this )?(?:monday|tuesday|wednesday|thursday|friday|saturday|sunday))\b/gi)];
  if (phrases.length !== 1) return;
  const phrase = phrases[0][1].toLowerCase();
  const date = new Date(`${today}T00:00:00Z`);
  const day = ["sun", "mon", "tue", "wed", "thu", "fri", "sat"].indexOf(phrase.split(" ").at(-1)!.slice(0, 3));
  const days = day >= 0 ? (day - date.getUTCDay() + 7) % 7 || 7
    : phrase === "today" ? 0 : phrase === "tomorrow" ? 1 : Number(phrase.split(" ")[1]);
  date.setUTCDate(date.getUTCDate() + days);
  return date.toISOString().slice(0, 10);
}

// Resolve references only against this request. Never let the model address a database row.
export function applyPlan(original: Item[], proposed: z.infer<typeof plan | typeof locatedScan | typeof scoredScan>, scan: boolean, hint?: string, includeActivity = false) {
  if (scan && proposed.checkinHour !== -1) return null;
  const rows: (Item | null)[] = [...original];
  const locations = new Map<number, z.infer<typeof bounds>>();
  const scores = new Map<number, number>();
  const activity = new Map<number, { kind: string; quantity: number }[]>();
  // A scan reports what it recognized but skipped, and flags new names that may be stock under another name.
  const stocked: number[] = [];
  const similar = new Map<number, number>();
  const singleDate = hint && proposed.actions.filter((a) => a.expiry).length === 1;
  for (const action of proposed.actions) {
    const { operation, target, name, unit, category } = action;
    let quantity = action.quantity;
    const expiry = singleDate && action.expiry ? hint : action.expiry;
    if (scan && (operation !== "add" || target !== -1)) return null;
    if (target >= original.length) return null;
    const key = scan ? groceryKey : normalized;
    const matches = rows.flatMap((row, i) => row && key(row.name) === key(name) ? [i] : []);
    // A photo is evidence of presence, not a purchase. Never increment on a repeat scan.
    if (scan && matches.length) {
      if (matches[0] < original.length && !stocked.includes(matches[0])) stocked.push(matches[0]);
      continue;
    }
    if (matches.length > 1 || (target !== -1 && target !== matches[0])) return null;
    const index = matches[0];
    const current = rows[index];
    if (!current) {
      if (operation !== "add" || quantity <= 0) return null;
      // Associate the box only after duplicate groceries have been skipped.
      if (scan && "bounds" in action && action.bounds) locations.set(rows.length, action.bounds);
      if (scan && category === "Produce" && "visualRipenessScore" in action && action.visualRipenessScore !== null) {
        scores.set(rows.length, action.visualRipenessScore);
      }
      if (scan) {
        const produce = category === "Produce";
        const twin = original.findIndex(row => lookalike(row.name, name, produce && (!row.category || row.category === "Produce")));
        if (twin !== -1) similar.set(rows.length, twin);
      }
      activity.set(rows.length, [{ kind: operation, quantity }]);
      rows.push({ name, category, quantity, unit: unit || null, expiry: expiry || null });
      continue;
    }
    const old = current.quantity ?? 1;
    if (operation === "date") {
      rows[index] = { ...current, expiry: expiry || null };
      continue;
    }
    if (unit && normalized(unit) !== normalized(current.unit ?? "")) {
      const from = measure(name, unit), to = measure(current.name, current.unit ?? "");
      if (from.catalogId !== to.catalogId) return null;
      quantity = quantity * from.factor / to.factor;
    }
    if (operation === "add" && current.expiry && expiry && current.expiry !== expiry) return null;
    if ((operation === "set" || operation === "add") && quantity === 0) return null;
    const next = operation === "set" ? quantity : operation === "add" ? old + quantity : old - (quantity || old);
    const remaining = Number(next.toFixed(6));
    if (remaining < 0 || remaining > 1_000_000) return null;
    if (operation !== "set") {
      activity.set(index, [...activity.get(index) ?? [], { kind: operation, quantity: quantity || old }]);
    }
    const updatedExpiry = operation === "use" || operation === "toss" ? current.expiry : expiry || current.expiry;
    rows[index] = remaining ? { ...current, quantity: remaining, expiry: updatedExpiry } : null;
  }
  const changes = rows.flatMap((row, i) => {
    if (row === original[i] || (!row && i >= original.length)) return [];
    return [{
      index: i < original.length ? i : -1, item: row,
      ...(includeActivity && { activity: activity.get(i) ?? [] }),
      ...(locations.has(i) && { bounds: locations.get(i) }),
      ...(scores.has(i) && { visualRipenessScore: scores.get(i) }),
      ...(similar.has(i) && { possibleMatch: similar.get(i) }),
    }];
  });
  return {
    message: scan && !changes.length
      ? stocked.length ? "Everything recognized is already on your list." : "No new groceries detected."
      : proposed.message,
    checkinHour: proposed.checkinHour === -1 ? null : proposed.checkinHour,
    changes,
    ...(stocked.length && { alreadyStocked: stocked.map(index => ({ index })) }),
  };
}
