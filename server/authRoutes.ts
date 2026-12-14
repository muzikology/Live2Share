import { Router } from "express";
import bcrypt from "bcrypt";
import nodemailer, { type Transporter } from "nodemailer";
import rateLimit from "express-rate-limit";
import { z } from "zod";
import { db } from "./db";
import { users, type InsertUser } from "@shared/schema";
import { eq, or, and, gt } from "drizzle-orm";
import { generateToken, authenticateToken, type AuthRequest } from "./auth";
import jwt from "jsonwebtoken";
import { sendMailGraph } from "./microsoftMailer";
import crypto from "crypto";
import { passwordResets, emailVerifications } from "@shared/schema";

const router = Router();

// Validation schemas
const registerSchema = z.object({
  username: z.string().min(3).max(50),
  email: z.string().email(),
  password: z.string().min(8),
  firstName: z.string().min(1),
  lastName: z.string().min(1),
  phone: z.string().optional().nullable(),
  userType: z.enum(["tenant", "landlord"]),
  university: z.string().optional().nullable(),
  studyField: z.string().optional().nullable(),
  yearOfStudy: z.number().optional().nullable(),
});

const loginSchema = z.object({
  identifier: z.string(), // username or email
  password: z.string(),
});

// POST /api/auth/register
router.post("/register", async (req, res) => {
  try {
    const data = registerSchema.parse(req.body);
    
    // Check if user already exists
    const existingUser = await db.query.users.findFirst({
      where: or(
        eq(users.username, data.username),
        eq(users.email, data.email)
      ),
    });

    if (existingUser) {
      return res.status(400).json({ 
        message: existingUser.username === data.username 
          ? "Username already taken" 
          : "Email already registered" 
      });
    }

    // Hash password
    const passwordHash = await bcrypt.hash(data.password, 10);

    // Create user
    const [newUser] = await db.insert(users).values({
      ...data,
      password: passwordHash,
      cleanlinessLevel: null,
      noiseLevel: null,
      createdAt: new Date(),
      updatedAt: new Date(),
    }).returning();

    // Generate token
    const token = generateToken(newUser.id, newUser.userType);

    // Return user without password, ensuring proper types
    const { password, ...userWithoutPassword } = newUser;
    
    const userResponse = {
      id: parseInt(String(userWithoutPassword.id)),
      username: userWithoutPassword.username,
      email: userWithoutPassword.email,
      firstName: userWithoutPassword.firstName,
      lastName: userWithoutPassword.lastName,
      phone: userWithoutPassword.phone || null,
      userType: userWithoutPassword.userType,
      university: userWithoutPassword.university || null,
      studyField: userWithoutPassword.studyField || null,
      yearOfStudy: userWithoutPassword.yearOfStudy ? parseInt(String(userWithoutPassword.yearOfStudy)) : null,
      profileImage: userWithoutPassword.profileImage || null,
      bio: userWithoutPassword.bio || null,
      isVerified: Boolean(userWithoutPassword.isVerified),
      isEmailVerified: Boolean(userWithoutPassword.isEmailVerified),
      isPhoneVerified: Boolean(userWithoutPassword.isPhoneVerified),
      createdAt: userWithoutPassword.createdAt.toISOString(),
      updatedAt: userWithoutPassword.updatedAt.toISOString(),
    };
    
    // Best-effort: send the first verification code. Registration must not fail if email delivery fails.
    try {
      await sendVerificationCode(newUser.id, newUser.email);
    } catch (verificationError) {
      console.error("Failed to send initial verification email:", verificationError);
    }

    res.status(201).json({
      user: userResponse,
      token,
    });
  } catch (error) {
    if (error instanceof z.ZodError) {
      return res.status(400).json({ 
        message: "Validation error", 
        errors: error.errors 
      });
    }
    console.error("Registration error:", error);
    res.status(500).json({ message: "Registration failed" });
  }
});

// POST /api/auth/login
router.post("/login", async (req, res) => {
  try {
    const { identifier, password } = loginSchema.parse(req.body);
    
    // Find user by username or email
    const user = await db.query.users.findFirst({
      where: or(
        eq(users.username, identifier),
        eq(users.email, identifier)
      ),
    });

    if (!user) {
      return res.status(401).json({ message: "Invalid credentials" });
    }

    // Verify password
    const isValid = await bcrypt.compare(password, user.password);
    if (!isValid) {
      return res.status(401).json({ message: "Invalid credentials" });
    }
    if (user.isSuspended) {
      return res.status(403).json({ message: "Your account has been suspended" });
    }
    const token = generateToken(user.id, user.userType);

    // Return user without password, ensuring proper types
    const { password: _, ...userWithoutPassword } = user;
    
    const userResponse = {
      id: parseInt(String(userWithoutPassword.id)),
      username: userWithoutPassword.username,
      email: userWithoutPassword.email,
      firstName: userWithoutPassword.firstName,
      lastName: userWithoutPassword.lastName,
      phone: userWithoutPassword.phone || null,
      userType: userWithoutPassword.userType,
      university: userWithoutPassword.university || null,
      studyField: userWithoutPassword.studyField || null,
      yearOfStudy: userWithoutPassword.yearOfStudy ? parseInt(String(userWithoutPassword.yearOfStudy)) : null,
      profileImage: userWithoutPassword.profileImage || null,
      bio: userWithoutPassword.bio || null,
      isVerified: Boolean(userWithoutPassword.isVerified),
      isEmailVerified: Boolean(userWithoutPassword.isEmailVerified),
      isPhoneVerified: Boolean(userWithoutPassword.isPhoneVerified),
      createdAt: userWithoutPassword.createdAt.toISOString(),
      updatedAt: userWithoutPassword.updatedAt.toISOString(),
    };
    
    
    res.json({
      user: userResponse,
      token,
    });
  } catch (error) {
    if (error instanceof z.ZodError) {
      return res.status(400).json({ 
        message: "Validation error", 
        errors: error.errors 
      });
    }
    console.error("Login error:", error);
    res.status(500).json({ message: "Login failed" });
  }
});

// GET /api/auth/me - Get current user
router.get("/me", authenticateToken, async (req: AuthRequest, res) => {
  try {
    const user = await db.query.users.findFirst({
      where: eq(users.id, req.userId!),
    });

    if (!user) {
      return res.status(404).json({ message: "User not found" });
    }

    const { password, ...userWithoutPassword } = user;
    
    const userResponse = {
      id: parseInt(String(userWithoutPassword.id)),
      username: userWithoutPassword.username,
      email: userWithoutPassword.email,
      firstName: userWithoutPassword.firstName,
      lastName: userWithoutPassword.lastName,
      phone: userWithoutPassword.phone || null,
      userType: userWithoutPassword.userType,
      university: userWithoutPassword.university || null,
      studyField: userWithoutPassword.studyField || null,
      yearOfStudy: userWithoutPassword.yearOfStudy ? parseInt(String(userWithoutPassword.yearOfStudy)) : null,
      profileImage: userWithoutPassword.profileImage || null,
      bio: userWithoutPassword.bio || null,
      lifestyle: userWithoutPassword.lifestyle,
      hobbies: userWithoutPassword.hobbies,
      preferences: userWithoutPassword.preferences,
      sleepSchedule: userWithoutPassword.sleepSchedule,
      cleanlinessLevel: userWithoutPassword.cleanlinessLevel,
      noiseLevel: userWithoutPassword.noiseLevel,
      isVerified: Boolean(userWithoutPassword.isVerified),
      isEmailVerified: Boolean(userWithoutPassword.isEmailVerified),
      isPhoneVerified: Boolean(userWithoutPassword.isPhoneVerified),
      createdAt: userWithoutPassword.createdAt.toISOString(),
      updatedAt: userWithoutPassword.updatedAt.toISOString(),
    };
    
    res.json(userResponse);
  } catch (error) {
    console.error("Get current user error:", error);
    res.status(500).json({ message: "Failed to get user" });
  }
});

// POST /api/auth/verify-email - handled further below once mail delivery helpers are configured

// Create mail transporter if SMTP configured
let mailTransporter: Transporter | null = null;
if (process.env.SMTP_HOST && process.env.SMTP_PORT) {
  mailTransporter = nodemailer.createTransport({
    host: process.env.SMTP_HOST,
    port: Number(process.env.SMTP_PORT),
    secure: process.env.SMTP_SECURE === 'true',
    auth: process.env.SMTP_USER ? {
      user: process.env.SMTP_USER,
      pass: process.env.SMTP_PASS,
    } : undefined,
  });
}

// Rate limiter for password reset endpoints
const passwordResetLimiter = rateLimit({
  windowMs: 15 * 60 * 1000, // 15 minutes
  max: 5, // limit to 5 requests per window per IP
  message: "Too many password reset attempts from this IP, please try again later.",
});

// Rate limiter for email verification endpoints
const verificationLimiter = rateLimit({
  windowMs: 15 * 60 * 1000, // 15 minutes
  max: 5, // limit to 5 requests per window per IP
  message: "Too many verification attempts from this IP, please try again later.",
});

// Sends a 6-digit email verification code to the given user via SMTP, falling back to
// Microsoft Graph, and finally a dev-only console log. Mirrors the forgot-password flow.
async function sendVerificationCode(userId: number, email: string): Promise<string | undefined> {
  const code = crypto.randomInt(100000, 1000000).toString();
  const codeHash = crypto.createHash('sha256').update(code).digest('hex');
  const expiresAt = new Date(Date.now() + 15 * 60 * 1000); // 15 minutes

  await db.insert(emailVerifications).values({
    userId,
    codeHash,
    expiresAt,
    used: false,
    createdAt: new Date(),
  });

  const subject = 'Verify your Live2Share email address';
  const text = `Your Live2Share email verification code is: ${code}\n\nThis code expires in 15 minutes.`;
  const html = `<p>Your Live2Share email verification code is:</p><p style="font-size:24px;font-weight:bold;letter-spacing:4px;">${code}</p><p>This code expires in 15 minutes.</p>`;

  try {
    if (mailTransporter) {
      const from = process.env.FROM_EMAIL || `no-reply@${process.env.SMTP_HOST}`;
      await mailTransporter.sendMail({ from, to: email, subject, text, html });
      console.log(`Sent verification email to ${email}`);
      return process.env.NODE_ENV !== 'production' ? code : undefined;
    }
  } catch (err) {
    console.error('Failed to send verification email via SMTP', err);
  }

  if (process.env.MS_CLIENT_ID && process.env.MS_CLIENT_SECRET && process.env.MS_TENANT_ID && process.env.MS_SENDER_EMAIL) {
    try {
      await sendMailGraph(email, subject, text);
      console.log(`Sent verification email to ${email} via Microsoft Graph`);
      return process.env.NODE_ENV !== 'production' ? code : undefined;
    } catch (graphErr) {
      console.error('Failed to send verification email via Microsoft Graph:', graphErr);
    }
  }

  console.log(`Email verification code for ${email}: ${code}`);
  return process.env.NODE_ENV !== 'production' ? code : undefined;
}

// POST /api/auth/send-verification-email
router.post("/send-verification-email", verificationLimiter, authenticateToken, async (req: AuthRequest, res) => {
  try {
    const user = await db.query.users.findFirst({ where: eq(users.id, req.userId!) });
    if (!user) return res.status(404).json({ message: "User not found" });

    if (user.isEmailVerified) {
      return res.json({ message: "Email is already verified" });
    }

    const devCode = await sendVerificationCode(user.id, user.email);
    const response: { message: string; code?: string } = {
      message: "Verification code sent to your email",
    };
    if (devCode) response.code = devCode;
    res.json(response);
  } catch (error) {
    console.error("Send verification email error:", error);
    res.status(500).json({ message: "Failed to send verification email" });
  }
});

// POST /api/auth/verify-email
router.post("/verify-email", verificationLimiter, authenticateToken, async (req: AuthRequest, res) => {
  try {
    const { code } = req.body as { code?: string };
    if (!code) return res.status(400).json({ message: "Verification code is required" });

    const codeHash = crypto.createHash('sha256').update(code).digest('hex');

    const [verificationRow] = await db.select().from(emailVerifications)
      .where(and(
        eq(emailVerifications.userId, req.userId!),
        eq(emailVerifications.codeHash, codeHash),
        eq(emailVerifications.used, false),
        gt(emailVerifications.expiresAt, new Date())
      ))
      .limit(1);

    if (!verificationRow) {
      return res.status(400).json({ message: "Invalid or expired verification code" });
    }

    await db.update(users)
      .set({ isEmailVerified: true, updatedAt: new Date() })
      .where(eq(users.id, req.userId!));

    await db.update(emailVerifications)
      .set({ used: true })
      .where(eq(emailVerifications.id, verificationRow.id));

    res.json({ message: "Email verified successfully" });
  } catch (error) {
    console.error("Email verification error:", error);
    res.status(500).json({ message: "Verification failed" });
  }
});

// POST /api/auth/forgot-password
router.post("/forgot-password", passwordResetLimiter, async (req, res) => {
  try {
    const { email } = req.body as { email?: string };
    if (!email) return res.status(400).json({ message: "Email is required" });

    const user = await db.query.users.findFirst({ where: eq(users.email, email) });
    if (!user) {
      // Don't reveal whether the email exists
      return res.json({ message: "If an account exists, password reset instructions have been sent" });
    }

    // Generate a random token and store a hash in the DB (valid 1 hour)
    const token = crypto.randomBytes(32).toString('hex');
    const tokenHash = crypto.createHash('sha256').update(token).digest('hex');
    const expiresAt = new Date(Date.now() + 60 * 60 * 1000); // 1 hour

    // store token hash
    await db.insert(passwordResets).values({
      userId: Number(user.id),
      tokenHash,
      expiresAt,
      used: false,
      createdAt: new Date(),
    });

    const frontendUrl = process.env.FRONTEND_URL || 'http://localhost:3000';
    const resetLink = `${frontendUrl}/reset-password?token=${encodeURIComponent(token)}`;

    try {
      if (mailTransporter) {
        const from = process.env.FROM_EMAIL || `no-reply@${process.env.SMTP_HOST}`;
        await mailTransporter.sendMail({
          from,
          to: email,
          subject: 'Live2Share password reset',
          text: `You requested a password reset. Use the link below to reset your password (valid for 1 hour):\n\n${resetLink}`,
          html: `<p>You requested a password reset. Use the link below to reset your password (valid for 1 hour):</p><p><a href="${resetLink}">${resetLink}</a></p>`,
        });
        console.log(`Sent password reset email to ${email}`);
        return res.json({ message: "If an account exists, password reset instructions have been sent" });
      }
    } catch (err) {
      console.error('Failed to send reset email via SMTP', err);
      // continue to try other delivery mechanisms
    }

    // If SMTP wasn't configured or failed, try Microsoft Graph (app-only) if configured
    if (process.env.MS_CLIENT_ID && process.env.MS_CLIENT_SECRET && process.env.MS_TENANT_ID && process.env.MS_SENDER_EMAIL) {
      try {
        await sendMailGraph(email, 'Live2Share password reset', `You requested a password reset. Use the link below to reset your password (valid for 1 hour):\n\n${resetLink}`);
        console.log(`Sent password reset email to ${email} via Microsoft Graph`);
        return res.json({ message: "If an account exists, password reset instructions have been sent" });
      } catch (graphErr) {
        console.error('Failed to send reset email via Microsoft Graph:', graphErr);
        // fall through to fallback
      }
    }

    // Fallback for development: print token to console and return it only when not in production
    console.log(`Password reset token for ${email}: ${token}`);
    if (process.env.NODE_ENV !== 'production') {
      // In non-production (dev/CI) environments return the token to simplify testing
      return res.json({ message: "If an account exists, password reset instructions have been sent", token });
    }

    // In production, do not return tokens in responses even if email sending fails
    return res.json({ message: "If an account exists, password reset instructions have been sent" });
  } catch (error) {
    console.error("Forgot password error:", error);
    res.status(500).json({ message: "Failed to process password reset" });
  }
});

// POST /api/auth/reset-password
router.post("/reset-password", passwordResetLimiter, async (req, res) => {
  try {
    const { token, newPassword } = req.body as { token?: string; newPassword?: string };
    if (!token || !newPassword) return res.status(400).json({ message: "Token and new password are required" });

    const tokenHash = crypto.createHash('sha256').update(token).digest('hex');

    // find a matching token that is not used and not expired
    const [resetRow] = await db.select().from(passwordResets)
      .where(and(eq(passwordResets.tokenHash, tokenHash), eq(passwordResets.used, false), gt(passwordResets.expiresAt, new Date())))
      .limit(1);

    if (!resetRow) {
      return res.status(400).json({ message: "Invalid or expired token" });
    }

    const userId = Number(resetRow.userId);
    const [user] = await db.select().from(users).where(eq(users.id, userId)).limit(1);
    if (!user) return res.status(404).json({ message: "User not found" });

    const passwordHash = await bcrypt.hash(newPassword, 10);
    await db.update(users).set({ password: passwordHash, updatedAt: new Date() }).where(eq(users.id, userId));

    // mark token used
    await db.update(passwordResets).set({ used: true }).where(eq(passwordResets.id, resetRow.id));

    res.json({ message: "Password updated successfully" });
  } catch (error) {
    console.error("Reset password error:", error);
    res.status(500).json({ message: "Failed to reset password" });
  }
});

export default router;
