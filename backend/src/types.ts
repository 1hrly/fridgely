export type AppEnv = {
  Bindings: Env & { PREVIEW_ACCESS_CODE?: string; XAI_API_KEY?: string; XAI_VISION_MODEL?: string };
  Variables: { userId: string; generation?: string };
};

export const notImplemented = (feature: string) =>
  Response.json({ error: "not_implemented", feature }, { status: 501 });
