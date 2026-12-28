export type AppEnv = {
  Bindings: Env & { PREVIEW_ACCESS_CODE?: string };
  Variables: { userId: string; generation?: string };
};

export const notImplemented = (feature: string) =>
  Response.json({ error: "not_implemented", feature }, { status: 501 });
