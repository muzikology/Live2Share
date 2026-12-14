import nodemailer from "nodemailer";
import { sendMailGraph } from "../microsoftMailer";

export type EmailCategory = "transactional" | "marketing";

export interface OutboundEmail {
  from: string;
  to: string;
  replyTo?: string;
  subject: string;
  text: string;
  html: string;
  headers?: Record<string, string>;
  tags?: Record<string, string>;
  idempotencyKey: string;
}

export interface SendResult {
  messageId?: string;
}

/** A thrown error with `retryable` set means a later attempt may succeed (network, 5xx, 429). */
export class EmailSendError extends Error {
  constructor(message: string, public readonly retryable: boolean) {
    super(message);
  }
}

export interface EmailProvider {
  readonly name: string;
  send(email: OutboundEmail): Promise<SendResult>;
}

/** Development default: nothing leaves the machine. */
export class ConsoleProvider implements EmailProvider {
  readonly name = "console";

  constructor(private readonly showBody = process.env.NODE_ENV !== "production") {}

  async send(email: OutboundEmail): Promise<SendResult> {
    console.log(`[email:console] to=${email.to} subject="${email.subject}"`);
    if (this.showBody) console.log(email.text);
    return { messageId: `console-${email.idempotencyKey}` };
  }
}

export class ResendProvider implements EmailProvider {
  readonly name = "resend";

  constructor(
    private readonly apiKey: string,
    private readonly fetchImpl: typeof fetch = fetch,
    private readonly baseUrl = "https://api.resend.com",
  ) {}

  async send(email: OutboundEmail): Promise<SendResult> {
    let response: Response;
    try {
      response = await this.fetchImpl(`${this.baseUrl}/emails`, {
        method: "POST",
        headers: {
          Authorization: `Bearer ${this.apiKey}`,
          "Content-Type": "application/json",
          "Idempotency-Key": email.idempotencyKey,
        },
        body: JSON.stringify({
          from: email.from,
          to: [email.to],
          subject: email.subject,
          html: email.html,
          text: email.text,
          reply_to: email.replyTo,
          headers: email.headers,
          tags: Object.keys(email.tags ?? {}).map((name) => ({ name, value: email.tags![name] })),
        }),
        signal: AbortSignal.timeout(10_000),
      });
    } catch (error) {
      throw new EmailSendError(`Resend request failed: ${(error as Error).message}`, true);
    }

    if (!response.ok) {
      const detail = (await response.text().catch(() => "")).slice(0, 300);
      const retryable = response.status === 429 || response.status >= 500;
      throw new EmailSendError(`Resend responded ${response.status}: ${detail}`, retryable);
    }
    const body = (await response.json().catch(() => ({}))) as { id?: string };
    return { messageId: body.id };
  }
}

/** Kept so existing SMTP deployments keep working. */
export class SmtpProvider implements EmailProvider {
  readonly name = "smtp";
  private readonly transporter = nodemailer.createTransport({
    host: process.env.SMTP_HOST,
    port: Number(process.env.SMTP_PORT),
    secure: process.env.SMTP_SECURE === "true",
    auth: process.env.SMTP_USER ? { user: process.env.SMTP_USER, pass: process.env.SMTP_PASS } : undefined,
  });

  async send(email: OutboundEmail): Promise<SendResult> {
    try {
      const info = await this.transporter.sendMail({
        from: email.from,
        to: email.to,
        replyTo: email.replyTo,
        subject: email.subject,
        text: email.text,
        html: email.html,
        headers: email.headers,
      });
      return { messageId: info.messageId };
    } catch (error) {
      throw new EmailSendError(`SMTP send failed: ${(error as Error).message}`, true);
    }
  }
}

/** Kept so existing Microsoft Graph deployments keep working (plain text only). */
export class GraphProvider implements EmailProvider {
  readonly name = "graph";

  async send(email: OutboundEmail): Promise<SendResult> {
    try {
      await sendMailGraph(email.to, email.subject, email.text);
      return {};
    } catch (error) {
      throw new EmailSendError(`Graph send failed: ${(error as Error).message}`, true);
    }
  }
}

type Env = Record<string, string | undefined>;

/**
 * EMAIL_PROVIDER = console | resend | smtp | graph. When unset, existing SMTP or Graph settings
 * are honoured and otherwise nothing is sent (console).
 */
export function createEmailProvider(env: Env = process.env, fetchImpl: typeof fetch = fetch): EmailProvider {
  const name = (env.EMAIL_PROVIDER || "").toLowerCase();
  const legacy = env.SMTP_HOST && env.SMTP_PORT ? "smtp" : env.MS_CLIENT_ID && env.MS_SENDER_EMAIL ? "graph" : "console";

  switch (name || legacy) {
    case "console":
      return new ConsoleProvider();
    case "resend":
      if (!env.RESEND_API_KEY) throw new Error("EMAIL_PROVIDER=resend requires RESEND_API_KEY");
      if (!env.EMAIL_FROM) throw new Error("EMAIL_PROVIDER=resend requires EMAIL_FROM on a verified domain");
      return new ResendProvider(env.RESEND_API_KEY, fetchImpl);
    case "smtp":
      if (!env.SMTP_HOST || !env.SMTP_PORT) throw new Error("EMAIL_PROVIDER=smtp requires SMTP_HOST and SMTP_PORT");
      return new SmtpProvider();
    case "graph":
      return new GraphProvider();
    default:
      throw new Error(`Unknown EMAIL_PROVIDER "${name}". Use console, resend, smtp or graph.`);
  }
}
