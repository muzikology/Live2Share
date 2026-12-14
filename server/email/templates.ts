const BRAND = { primary: "#146C5A", accent: "#E98A4B", surface: "#F7F5F0", ink: "#17342E" };

export interface RenderedEmail {
  subject: string;
  text: string;
  html: string;
}

export function escapeHtml(value: string): string {
  return value
    .replace(/&/g, "&amp;")
    .replace(/</g, "&lt;")
    .replace(/>/g, "&gt;")
    .replace(/"/g, "&quot;")
    .replace(/'/g, "&#39;");
}

interface Layout {
  heading: string;
  paragraphs: string[];
  button?: { label: string; url: string };
  code?: string;
  footerNote?: string;
  unsubscribeUrl?: string;
}

function layout(l: Layout): { html: string; text: string } {
  const paragraphs = l.paragraphs.map((p) => `<p style="margin:0 0 16px;line-height:1.5">${escapeHtml(p)}</p>`).join("");
  const code = l.code
    ? `<p style="font-size:28px;font-weight:bold;letter-spacing:6px;margin:8px 0 20px;color:${BRAND.primary}">${escapeHtml(l.code)}</p>`
    : "";
  const button = l.button
    ? `<p style="margin:8px 0 20px"><a href="${escapeHtml(l.button.url)}" style="background:${BRAND.primary};color:#ffffff;text-decoration:none;padding:12px 22px;border-radius:8px;display:inline-block">${escapeHtml(l.button.label)}</a></p>` +
      `<p style="margin:0 0 16px;font-size:12px;color:#5b6b66">If the button does not work, copy this link: ${escapeHtml(l.button.url)}</p>`
    : "";
  const footerParts = [l.footerNote, l.unsubscribeUrl ? `Unsubscribe: ${l.unsubscribeUrl}` : undefined].filter(Boolean) as string[];
  const footerHtml = footerParts
    .map((part) =>
      part.startsWith("Unsubscribe: ")
        ? `<a href="${escapeHtml(l.unsubscribeUrl!)}" style="color:#5b6b66">Unsubscribe</a>`
        : escapeHtml(part),
    )
    .join(" &middot; ");

  const html = `<!doctype html><html><body style="margin:0;background:${BRAND.surface};font-family:Arial,Helvetica,sans-serif;color:${BRAND.ink}">
<table role="presentation" width="100%" cellpadding="0" cellspacing="0"><tr><td align="center" style="padding:24px 12px">
<table role="presentation" width="560" cellpadding="0" cellspacing="0" style="max-width:560px;background:#ffffff;border-radius:12px;overflow:hidden">
<tr><td style="background:${BRAND.primary};padding:18px 24px;color:#ffffff;font-size:20px;font-weight:bold">Live2Share</td></tr>
<tr><td style="padding:24px"><h1 style="font-size:20px;margin:0 0 16px">${escapeHtml(l.heading)}</h1>${paragraphs}${code}${button}</td></tr>
<tr><td style="padding:16px 24px;background:${BRAND.surface};font-size:12px;color:#5b6b66">Live2Share &middot; Rooms, homes and roommates in South Africa${footerHtml ? `<br>${footerHtml}` : ""}</td></tr>
</table></td></tr></table></body></html>`;

  const text = [
    l.heading,
    "",
    ...l.paragraphs,
    ...(l.code ? ["", l.code] : []),
    ...(l.button ? ["", `${l.button.label}: ${l.button.url}`] : []),
    "",
    "--",
    "Live2Share",
    ...footerParts,
  ].join("\n");

  return { html, text };
}

function build(subject: string, l: Layout): RenderedEmail {
  const { html, text } = layout(l);
  return { subject, html, text };
}

const ACTIVITY_NOTE = "You get this because email notifications are on in your Live2Share profile.";
const SECURITY_NOTE = "This is a security message about your Live2Share account.";

export interface TemplateMap {
  verifyEmail: { code: string; minutes: number };
  passwordReset: { resetUrl: string; minutes: number };
  passwordChanged: { firstName: string };
  roommateRequest: { firstName: string; fromName: string; appUrl: string };
  roommateAccepted: { firstName: string; withName: string; appUrl: string };
  newEnquiry: { firstName: string; fromName: string; appUrl: string };
  applicationReceived: { firstName: string; applicantName: string; listingTitle: string; appUrl: string };
  applicationStatus: { firstName: string; listingTitle: string; status: string; appUrl: string };
  viewingRequestConfirmation: { firstName: string; listingTitle: string; when: string; appUrl: string };
  marketing: { firstName: string; subject: string; body: string; ctaLabel?: string; ctaUrl?: string };
}

export type TemplateName = keyof TemplateMap;

type Renderers = { [K in TemplateName]: (data: TemplateMap[K], extra: { unsubscribeUrl?: string }) => RenderedEmail };

const statusText: Record<string, string> = {
  APPROVED: "approved",
  REJECTED: "not successful this time",
  CANCELLED: "cancelled",
  PENDING: "pending review",
};

export const templates: Renderers = {
  verifyEmail: (d) =>
    build("Verify your Live2Share email address", {
      heading: "Verify your email",
      paragraphs: [`Enter this code in the app to verify your email address. It expires in ${d.minutes} minutes.`],
      code: d.code,
      footerNote: "If you did not create a Live2Share account you can ignore this email.",
    }),

  passwordReset: (d) =>
    build("Reset your Live2Share password", {
      heading: "Reset your password",
      paragraphs: [`We received a request to reset your password. The link works once and expires in ${d.minutes} minutes.`],
      button: { label: "Choose a new password", url: d.resetUrl },
      footerNote: "If you did not ask for this, you can ignore this email; your password stays the same.",
    }),

  passwordChanged: (d) =>
    build("Your Live2Share password was changed", {
      heading: "Password changed",
      paragraphs: [
        `Hi ${d.firstName}, the password on your Live2Share account was just changed.`,
        "If this was not you, reset your password straight away and contact us.",
      ],
      footerNote: SECURITY_NOTE,
    }),

  roommateRequest: (d) =>
    build(`${d.fromName} sent you a roommate request`, {
      heading: "New roommate request",
      paragraphs: [`Hi ${d.firstName}, ${d.fromName} would like to connect as a roommate. Review their profile in the app.`],
      button: { label: "View request", url: d.appUrl },
      footerNote: ACTIVITY_NOTE,
    }),

  roommateAccepted: (d) =>
    build(`${d.withName} accepted your roommate request`, {
      heading: "Roommate request accepted",
      paragraphs: [`Hi ${d.firstName}, ${d.withName} accepted your request. You can now message each other.`],
      button: { label: "Open Live2Share", url: d.appUrl },
      footerNote: ACTIVITY_NOTE,
    }),

  newEnquiry: (d) =>
    build(`New enquiry from ${d.fromName}`, {
      heading: "You have a new enquiry",
      paragraphs: [`Hi ${d.firstName}, ${d.fromName} sent you a message about your listing.`],
      button: { label: "Read message", url: d.appUrl },
      footerNote: ACTIVITY_NOTE,
    }),

  applicationReceived: (d) =>
    build(`New application for ${d.listingTitle}`, {
      heading: "New application",
      paragraphs: [`Hi ${d.firstName}, ${d.applicantName} applied for "${d.listingTitle}". Review it in your dashboard.`],
      button: { label: "Review application", url: d.appUrl },
      footerNote: ACTIVITY_NOTE,
    }),

  applicationStatus: (d) =>
    build(`Your application for ${d.listingTitle} was updated`, {
      heading: "Application update",
      paragraphs: [`Hi ${d.firstName}, your application for "${d.listingTitle}" is now ${statusText[d.status] ?? d.status.toLowerCase()}.`],
      button: { label: "View application", url: d.appUrl },
      footerNote: ACTIVITY_NOTE,
    }),

  viewingRequestConfirmation: (d) =>
    build(`Viewing request for ${d.listingTitle}`, {
      heading: "Viewing request received",
      paragraphs: [`Hi ${d.firstName}, we passed on your viewing request for "${d.listingTitle}" (${d.when}). The owner will confirm with you.`],
      button: { label: "View listing", url: d.appUrl },
      footerNote: ACTIVITY_NOTE,
    }),

  marketing: (d, extra) =>
    build(d.subject, {
      heading: d.subject,
      paragraphs: [`Hi ${d.firstName},`, d.body],
      button: d.ctaUrl ? { label: d.ctaLabel ?? "Open Live2Share", url: d.ctaUrl } : undefined,
      footerNote: "You are receiving this because you opted in to Live2Share updates.",
      unsubscribeUrl: extra.unsubscribeUrl,
    }),
};
