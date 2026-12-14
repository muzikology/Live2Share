import type { Request, Response, NextFunction } from "express";

// Use with router.param("id", positiveIntParam) to reject non-numeric ids with 400
// before a handler runs, instead of passing NaN to the database.
export function positiveIntParam(req: Request, res: Response, next: NextFunction, value: string) {
  if (!/^\d+$/.test(value) || Number(value) < 1 || !Number.isSafeInteger(Number(value))) {
    return res.status(400).json({ message: "Invalid id" });
  }
  next();
}
