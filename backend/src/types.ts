export type AppEnv = {
  Bindings: Env;
  Variables: { userId: string };
};

export const notImplemented = (feature: string) =>
  Response.json({ error: "not_implemented", feature }, { status: 501 });
