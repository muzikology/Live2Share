/**
 * Provider-independent SMS seam. No SMS provider is installed or configured: phone verification is
 * deferred (see docs/PHONE_VERIFICATION_DESIGN.md). A future Clickatell or BulkSMS adapter implements
 * `SmsProvider` and is returned from `getSmsProvider()`; nothing else in the app needs to change.
 */
export interface SmsProvider {
  readonly name: string;
  /** `to` is an E.164 number from `normalisePhone`. Throw on failure. */
  send(to: string, message: string, idempotencyKey: string): Promise<{ messageId?: string }>;
}

/** Returns null while SMS is disabled, so callers must handle "no SMS" explicitly. */
export function getSmsProvider(env: NodeJS.ProcessEnv = process.env): SmsProvider | null {
  const name = (env.SMS_PROVIDER || "none").toLowerCase();
  if (name === "none") return null;
  throw new Error(`SMS_PROVIDER="${name}" is not available: no SMS provider is installed. Use "none".`);
}
