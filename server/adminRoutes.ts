import { Router } from 'express';
import { authenticateToken, requireAdmin, type AuthRequest } from './auth';
import { db } from './db';
import { passwordResets } from '@shared/schema';
import { eq, desc } from 'drizzle-orm';

const router = Router();

// GET /api/admin/password-resets - list recent reset requests (admin only)
router.get('/password-resets', authenticateToken, requireAdmin, async (req: AuthRequest, res) => {
  try {
    const rows = await db.select().from(passwordResets).orderBy(desc(passwordResets.createdAt)).limit(100);
    res.json(rows);
  } catch (err) {
    console.error('Get password resets error', err);
    res.status(500).json({ message: 'Failed to fetch password reset records' });
  }
});

// POST /api/admin/password-resets/:id/revoke - mark token used
router.post('/password-resets/:id/revoke', authenticateToken, requireAdmin, async (req: AuthRequest, res) => {
  try {
    const id = parseInt(req.params.id);
    await db.update(passwordResets).set({ used: true }).where(eq(passwordResets.id, id));
    res.json({ message: 'Token revoked' });
  } catch (err) {
    console.error('Revoke reset token error', err);
    res.status(500).json({ message: 'Failed to revoke token' });
  }
});

export default router;
