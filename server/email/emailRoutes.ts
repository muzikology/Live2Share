import { Router } from "express";
import { z } from "zod";
import { eq } from "drizzle-orm";
import { db } from "../db";
import { users } from "@shared/schema";
import { authenticateToken, type AuthRequest } from "../auth";
import { verifyUnsubscribeToken } from "./service";

const router = Router();

async function unsubscribe(token: unknown): Promise<boolean> {
  if (typeof token !== "string") return false;
  const userId = verifyUnsubscribeToken(token);
  if (!userId) return false;
  await db.update(users).set({ marketingOptIn: false, updatedAt: new Date() }).where(eq(users.id, userId));
  return true;
}

const page = (message: string) =>
  `<!doctype html><html><head><meta name="viewport" content="width=device-width,initial-scale=1"><title>Live2Share</title></head>` +
  `<body style="font-family:Arial,sans-serif;max-width:480px;margin:48px auto;padding:0 16px;color:#17342E"><h2>Live2Share</h2><p>${message}</p></body></html>`;

// Link in the email footer.
router.get("/unsubscribe", async (req, res) => {
  const ok = await unsubscribe(req.query.token);
  res.status(ok ? 200 : 400).type("html").send(
    page(ok ? "You are unsubscribed from Live2Share promotional emails. Account and security emails still apply." : "This unsubscribe link is invalid."),
  );
});

// RFC 8058 one-click unsubscribe used by mail clients.
router.post("/unsubscribe", async (req, res) => {
  const ok = await unsubscribe(req.query.token);
  res.status(ok ? 200 : 400).json({ unsubscribed: ok });
});

router.get("/preferences", authenticateToken, async (req: AuthRequest, res) => {
  const [user] = await db.select().from(users).where(eq(users.id, req.userId!)).limit(1);
  if (!user) return res.status(404).json({ message: "User not found" });
  res.json({
    emailNotificationsEnabled: user.emailNotificationsEnabled,
    marketingOptIn: user.marketingOptIn,
    marketingConsentAt: user.marketingConsentAt,
  });
});

const preferencesSchema = z.object({
  emailNotificationsEnabled: z.boolean().optional(),
  marketingOptIn: z.boolean().optional(),
});

router.put("/preferences", authenticateToken, async (req: AuthRequest, res) => {
  const parsed = preferencesSchema.safeParse(req.body);
  if (!parsed.success || Object.keys(parsed.data).length === 0) {
    return res.status(400).json({ message: "Provide emailNotificationsEnabled and/or marketingOptIn as booleans" });
  }
  const { emailNotificationsEnabled, marketingOptIn } = parsed.data;
  const [user] = await db
    .update(users)
    .set({
      ...(emailNotificationsEnabled !== undefined ? { emailNotificationsEnabled } : {}),
      ...(marketingOptIn !== undefined
        ? { marketingOptIn, marketingConsentAt: marketingOptIn ? new Date() : null }
        : {}),
      updatedAt: new Date(),
    })
    .where(eq(users.id, req.userId!))
    .returning();
  res.json({
    emailNotificationsEnabled: user.emailNotificationsEnabled,
    marketingOptIn: user.marketingOptIn,
    marketingConsentAt: user.marketingConsentAt,
  });
});

export default router;
