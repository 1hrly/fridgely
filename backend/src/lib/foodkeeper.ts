// Converts the USDA FSIS FoodKeeper export (CC0, catalog.data.gov "fsis-foodkeeper-data")
// into hour ranges. Dependency-free so scripts/import-foodkeeper.ts can run it under Node.
// FoodKeeper rows are arrays of single-key objects: [{ "ID": 1 }, { "Name": "Butter" }, ...].

export type Range = { min: number; max: number } | null;
export type ShelfLifeRow = {
  id: number; name: string; subtitle: string | null; category: string | null; keywords: string[];
  pantry: Range; pantryOpened: Range; fridge: Range; fridgeOpened: Range; freezer: Range;
  tips: string | null;
};

const HOURS: Record<string, number> = { hour: 1, day: 24, week: 168, month: 730.5, year: 8766 };
const REQUIRED = ["ID", "Name", "Keywords", "Refrigerate_Min", "Refrigerate_Max", "Refrigerate_Metric"];

type Cells = Record<string, unknown>;
type Sheet = { name: string; data: Record<string, unknown>[][] };

function cells(row: Record<string, unknown>[]): Cells {
  return Object.assign({}, ...row);
}

function text(value: unknown) {
  return typeof value === "string" && value.trim() ? value.trim() : null;
}

function hours(value: unknown, metric: unknown) {
  const number = typeof value === "number" ? value : typeof value === "string" ? Number(value) : NaN;
  const unit = typeof metric === "string" ? metric.trim().toLowerCase().replace(/s$/, "") : "";
  // "Indefinitely", "When ripe" and "Package use-by date" are advice, not durations.
  return Number.isFinite(number) && number > 0 && HOURS[unit] ? number * HOURS[unit] : null;
}

// Prefer the column for storage after purchase, then the date-of-purchase (DOP_) variant.
function range(row: Cells, ...prefixes: string[]): Range {
  for (const prefix of prefixes) {
    const min = hours(row[`${prefix}_Min`], row[`${prefix}_Metric`]);
    const max = hours(row[`${prefix}_Max`], row[`${prefix}_Metric`]);
    if (min !== null || max !== null) {
      const low = min ?? max!, high = max ?? min!;
      return { min: Math.min(low, high), max: Math.max(low, high) };
    }
  }
  return null;
}

export function parseFoodKeeper(json: unknown): ShelfLifeRow[] {
  const sheets = (json as { sheets?: Sheet[] })?.sheets;
  const product = sheets?.find(sheet => sheet.name === "Product");
  if (!product?.data?.length) throw new Error("FoodKeeper export has no Product sheet");
  const first = cells(product.data[0]);
  const missing = REQUIRED.filter(key => !(key in first));
  if (missing.length) throw new Error(`FoodKeeper Product sheet is missing ${missing.join(", ")}`);

  const categories = new Map<unknown, string>();
  for (const raw of sheets?.find(sheet => sheet.name === "Category")?.data ?? []) {
    const row = cells(raw);
    const label = [text(row.Category_Name), text(row.Subcategory_Name)].filter(Boolean).join(" / ");
    if (label) categories.set(row.ID, label);
  }

  return product.data.flatMap(raw => {
    const row = cells(raw);
    const id = Number(row.ID), name = text(row.Name);
    if (!Number.isInteger(id) || !name) return [];
    const subtitle = text(row.Name_subtitle);
    const keywords = [...new Set([name, ...(text(row.Keywords) ?? "").split(",")]
      .map(word => word.trim().toLowerCase()).filter(Boolean))];
    // Freezer tips read oddly next to fridge times ("Freeze damage will appear."), so keep fridge and pantry tips.
    const tips = [row.Refrigerate_tips, row.Pantry_tips].map(text).filter(Boolean).join(" ") || null;
    return [{
      id, name, subtitle, category: categories.get(row.Category_ID) ?? null, keywords,
      pantry: range(row, "Pantry", "DOP_Pantry"),
      pantryOpened: range(row, "Pantry_After_Opening"),
      fridge: range(row, "Refrigerate", "DOP_Refrigerate"),
      fridgeOpened: range(row, "Refrigerate_After_Opening"),
      freezer: range(row, "Freeze", "DOP_Freeze"),
      tips,
    }];
  });
}

const sql = (value: string | number | null) =>
  value === null ? "NULL" : typeof value === "number" ? String(value) : `'${value.replaceAll("'", "''")}'`;

export function shelfLifeSql(rows: ShelfLifeRow[], source: string) {
  const columns = "id, name, subtitle, category, keywords, pantry_min, pantry_max, pantry_opened_min, pantry_opened_max, "
    + "fridge_min, fridge_max, fridge_opened_min, fridge_opened_max, freezer_min, freezer_max, tips, source";
  const values = rows.map(row => `(${[
    row.id, row.name, row.subtitle, row.category, row.keywords.join(","),
    row.pantry?.min ?? null, row.pantry?.max ?? null, row.pantryOpened?.min ?? null, row.pantryOpened?.max ?? null,
    row.fridge?.min ?? null, row.fridge?.max ?? null, row.fridgeOpened?.min ?? null, row.fridgeOpened?.max ?? null,
    row.freezer?.min ?? null, row.freezer?.max ?? null, row.tips, source,
  ].map(sql).join(", ")})`);
  return ["DELETE FROM shelf_life;", ...values.map(v => `INSERT INTO shelf_life (${columns}) VALUES ${v};`)].join("\n") + "\n";
}
