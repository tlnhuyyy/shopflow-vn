export function requireEnv(name: string): string {
  const value = Deno.env.get(name);
  if (!value || value !== value.trim() || /[\u0000-\u001f\u007f-\u009f]/u.test(value)) {
    // Chỉ ghi tên biến cấu hình bị lỗi. Các hàm gọi trả thông báo chung.
    const message = `Invalid environment variable: ${name}`;
    console.error(message);
    throw new Error(message);
  }
  return value;
}

export function supabaseRequest(
  path: string,
  apiKey: string,
  token: string = apiKey,
  body?: Record<string, unknown>,
): Promise<Response> {
  return fetch(new URL(path, requireEnv("SUPABASE_URL")), {
    method: body ? "POST" : "GET",
    headers: {
      apikey: apiKey,
      Authorization: `Bearer ${token}`,
      "Content-Type": "application/json",
    },
    body: body ? JSON.stringify(body) : undefined,
    redirect: "error",
  });
}
