import { Request, Response, NextFunction } from "express";
import jwt from "jsonwebtoken";
import { eq } from "drizzle-orm";
import { db } from "./db";
import { users } from "@shared/schema";

function resolveJwtSecret(): string {
  const secret = process.env.JWT_SECRET;
  if (process.env.NODE_ENV === "production") {
    if (!secret || secret.length < 32) {
      throw new Error(
        "JWT_SECRET must be set to a strong value (at least 32 characters) in production",
      );
    }
    return secret;
  }
  // Development/test fallback only - never used when NODE_ENV=production.
  return secret || "dev-only-insecure-secret-change-before-production";
}

export const JWT_SECRET = resolveJwtSecret();

export interface AuthRequest extends Request {
  userId?: number;
  userType?: string;
}

export const authenticateToken = async (req: AuthRequest, res: Response, next: NextFunction) => {
  const authHeader = req.headers["authorization"];
  const token = authHeader && authHeader.split(" ")[1]; // Bearer TOKEN

  if (!token) {
    return res.status(401).json({ message: "Authentication required" });
  }

  let decoded: { userId: number; userType: string };
  try {
    decoded = jwt.verify(token, JWT_SECRET) as { userId: number; userType: string };
  } catch (error) {
    return res.status(401).json({ message: "Invalid or expired token" });
  }

  try {
    // Suspension takes effect immediately rather than when the 7-day token expires.
    const [user] = await db
      .select({ isSuspended: users.isSuspended })
      .from(users)
      .where(eq(users.id, decoded.userId))
      .limit(1);
    if (!user) return res.status(401).json({ message: "Invalid or expired token" });
    if (user.isSuspended) return res.status(403).json({ message: "Your account has been suspended" });
  } catch (error) {
    return next(error);
  }

  req.userId = decoded.userId;
  req.userType = decoded.userType;
  next();
};

export const optionalAuth = (req: AuthRequest, res: Response, next: NextFunction) => {
  const authHeader = req.headers["authorization"];
  const token = authHeader && authHeader.split(" ")[1];

  if (token) {
    try {
      const decoded = jwt.verify(token, JWT_SECRET) as { userId: number; userType: string };
      req.userId = decoded.userId;
      req.userType = decoded.userType;
    } catch (error) {
      // Token is invalid, but we continue without auth
    }
  }
  next();
};

export const requireLandlord = (req: AuthRequest, res: Response, next: NextFunction) => {
  const allowedRoles = ["landlord", "agent", "admin"];
  if (!allowedRoles.includes(req.userType || "")) {
    return res.status(403).json({ message: "This action requires landlord or agent privileges" });
  }
  next();
};

export const requireAdmin = (req: AuthRequest, res: Response, next: NextFunction) => {
  const allowedRoles = ["admin"];
  if (!allowedRoles.includes(req.userType || "")) {
    return res.status(403).json({ message: "This action requires admin privileges" });
  }
  next();
};

export const requireTenant = (req: AuthRequest, res: Response, next: NextFunction) => {
  const allowedRoles = ["tenant", "student", "both", "admin"];
  if (!allowedRoles.includes(req.userType || "")) {
    return res.status(403).json({ message: "This action requires tenant privileges" });
  }
  next();
};

export const generateToken = (userId: number, userType: string): string => {
  return jwt.sign({ userId, userType }, JWT_SECRET, { expiresIn: "7d" });
};
