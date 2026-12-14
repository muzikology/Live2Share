import { z } from "zod";

/**
 * Normalises a phone number to E.164. South African formats (0821234567, 27821234567,
 * +27 82 123 4567) are accepted, as is any other international number written with a leading "+".
 * Returns null when the input is not a plausible number.
 */
export function normalisePhone(input: string): string | null {
  const compact = input.trim().replace(/[\s\-().]/g, "");
  if (!/^\+?\d+$/.test(compact)) return null;

  let digits: string;
  if (compact.startsWith("+")) digits = compact.slice(1);
  else if (compact.startsWith("00")) digits = compact.slice(2);
  else if (compact.startsWith("0")) digits = `27${compact.slice(1)}`;
  else if (compact.startsWith("27")) digits = compact;
  else return null; // a bare number with an unknown country code is ambiguous

  if (digits.startsWith("27") && digits.length !== 11) return null;
  if (digits.length < 8 || digits.length > 15 || digits.startsWith("0")) return null;
  return `+${digits}`;
}

/** Optional phone: blank or null clears the number, anything else must normalise. */
export const optionalPhoneSchema = z
  .union([z.string(), z.null()])
  .optional()
  .transform((value, ctx): string | null | undefined => {
    if (value === undefined) return undefined;
    if (value === null || value.trim() === "") return null;
    const normalised = normalisePhone(value);
    if (!normalised) {
      ctx.addIssue({ code: z.ZodIssueCode.custom, message: "Enter a valid phone number, for example 082 123 4567 or +27 82 123 4567" });
      return z.NEVER;
    }
    return normalised;
  });
