import path from "node:path";
import { cloudflareTest, readD1Migrations } from "@cloudflare/vitest-plugin";
import { defineConfig } from "vitest/config";

export default defineConfig(async () => {
  const migrations = await readD1Migrations(path.join(import.meta.dirname, "migrations"));
  return {
    plugins: [
      cloudflareTest({
        wrangler: { configPath: "./wrangler.jsonc" },
        miniflare: {
          bindings: { SENTRY_DSN: "", TEST_MIGRATIONS: migrations, JWT_SECRET: "test-secret", PREVIEW_ACCESS_CODE: "a".repeat(64), MISTRAL_API_KEY: "mock-only", XAI_API_KEY: "" },
        },
      }),
    ],
    test: { setupFiles: ["./test/apply-migrations.ts"] },
  };
});
