import { requireEnv } from "../functions/_shared/supabase.ts";

Deno.test("environment rejects dirty values without disclosing them", () => {
  const name = "SHOPFLOW_TEST_SECRET";
  const original = Deno.env.get(name);
  const originalError = console.error;
  const logs: string[] = [];
  console.error = (...args: unknown[]) => { logs.push(args.join(" ")); };
  try {
    for (const value of [" secret", "secret ", "secret\n", "sec\tret", "sec\u007fret", "sec\u0085ret", "\u00a0secret"]) {
      Deno.env.set(name, value);
      let message = "";
      try { requireEnv(name); } catch (error) { message = (error as Error).message; }
      if (message !== `Invalid environment variable: ${name}`) throw new Error("Dirty environment accepted or unsafe diagnostic");
    }
    Deno.env.set(name, "valid-secret");
    if (requireEnv(name) !== "valid-secret") throw new Error("Valid secret changed");
    if (logs.some((line) => line !== `Invalid environment variable: ${name}`)) throw new Error("Unsafe log");
  } finally {
    console.error = originalError;
    if (original === undefined) Deno.env.delete(name); else Deno.env.set(name, original);
  }
});
