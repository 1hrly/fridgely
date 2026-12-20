// Usage: node --experimental-strip-types scripts/import-foodkeeper.ts <foodkeeper.json> <out.sql>
// Then load it: npx wrangler d1 execute DB --remote --file <out.sql>  (use --local for wrangler dev)
import { readFileSync, writeFileSync } from "node:fs";
import { parseFoodKeeper, shelfLifeSql } from "../src/lib/foodkeeper.ts";

const [input, output] = process.argv.slice(2);
if (!input || !output) {
  console.error("Usage: import-foodkeeper.ts <foodkeeper.json> <out.sql>");
  process.exit(1);
}
const rows = parseFoodKeeper(JSON.parse(readFileSync(input, "utf8")));
const dated = rows.filter(row => row.fridge || row.pantry || row.freezer).length;
writeFileSync(output, shelfLifeSql(rows, "USDA FSIS FoodKeeper"));
console.log(`${rows.length} foods, ${dated} with at least one storage time -> ${output}`);
