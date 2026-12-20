import { Hono } from "hono";
import type { AppEnv } from "../types";

// Public reference data only: no auth, no user input beyond the path, no personal data.
export const shelfLife = new Hono<AppEnv>();

type Row = {
  id: number; name: string; subtitle: string | null; category: string | null; keywords: string;
  pantry_min: number | null; pantry_max: number | null; pantry_opened_min: number | null; pantry_opened_max: number | null;
  fridge_min: number | null; fridge_max: number | null; fridge_opened_min: number | null; fridge_opened_max: number | null;
  freezer_min: number | null; freezer_max: number | null; tips: string | null; source: string; imported_at: number;
};

const range = (min: number | null, max: number | null) => min === null || max === null ? null : { min, max };

shelfLife.get("/shelf-life", async (c) => {
  const { results } = await c.env.DB.prepare("SELECT * FROM shelf_life ORDER BY id").all<Row>();
  const version = String(results.reduce((latest, row) => Math.max(latest, row.imported_at), 0));
  const etag = `"${version}-${results.length}"`;
  // Never let clients cache an empty table: a phone once replayed the pre-import answer for an hour.
  const headers = { ETag: etag, "Cache-Control": results.length ? "public, max-age=3600" : "no-store" };
  if (c.req.header("If-None-Match") === etag) return c.body(null, 304, headers);
  return c.json({
    version,
    source: {
      name: "USDA FSIS FoodKeeper",
      license: "CC0 1.0",
      url: "https://catalog.data.gov/dataset/fsis-foodkeeper-data",
      // FoodKeeper times assume a home fridge at or below 4 °C (40 °F) and freezer at -18 °C (0 °F).
      fridgeC: 4, freezerC: -18,
    },
    foods: results.map(row => ({
      id: row.id, name: row.name, subtitle: row.subtitle, category: row.category,
      keywords: row.keywords.split(",").filter(Boolean),
      pantry: range(row.pantry_min, row.pantry_max),
      pantryOpened: range(row.pantry_opened_min, row.pantry_opened_max),
      fridge: range(row.fridge_min, row.fridge_max),
      fridgeOpened: range(row.fridge_opened_min, row.fridge_opened_max),
      freezer: range(row.freezer_min, row.freezer_max),
      tips: row.tips,
    })),
  }, 200, headers);
});
