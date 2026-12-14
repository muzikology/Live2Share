import { Server as SocketServer, type Socket } from "socket.io";
import { Server as HTTPServer } from "http";
import jwt from "jsonwebtoken";
import { db } from "./db";
import { notifyNewEnquiry } from "./notifications";
import { messages, users } from "@shared/schema";
import { eq, and } from "drizzle-orm";
import { z } from "zod";
import { JWT_SECRET } from "./auth";
import { canMessage } from "./messagingPolicy";
import { isBlockedEitherWay } from "./moderationRoutes";

const sendMessageSchema = z.object({
  receiverId: z.number().int().positive(),
  content: z.string().trim().min(1).max(5000),
  accommodationId: z.number().int().positive().optional(),
});

interface AuthenticatedSocket extends Socket {
  userId?: number;
  userType?: string;
}

export function setupWebSocket(server: HTTPServer) {
  const io = new SocketServer(server, {
    cors: {
      origin: process.env.ALLOWED_ORIGINS?.split(",") || "*",
      credentials: true,
    },
  });

  // Authentication middleware
  io.use(async (socket: any, next) => {
    const token = socket.handshake.auth.token;
    
    if (!token) {
      return next(new Error("Authentication required"));
    }

    let decoded: { userId: number; userType: string };
    try {
      decoded = jwt.verify(token, JWT_SECRET) as { userId: number; userType: string };
    } catch (error) {
      return next(new Error("Invalid token"));
    }

    try {
      const [user] = await db.select({ isSuspended: users.isSuspended }).from(users).where(eq(users.id, decoded.userId)).limit(1);
      if (!user || user.isSuspended) return next(new Error("Invalid token"));
    } catch (error) {
      return next(new Error("Authentication failed"));
    }
    socket.userId = decoded.userId;
    socket.userType = decoded.userType;
    next();
  });

  // Track online users
  const onlineUsers = new Map<number, string>(); // userId -> socketId

  io.on("connection", (socket: AuthenticatedSocket) => {
    console.log(`User ${socket.userId} connected`);
    
    // Register user as online. Presence is not broadcast to other users (privacy).
    if (socket.userId) {
      onlineUsers.set(socket.userId, socket.id);
    }

    // Join user's personal room
    socket.join(`user_${socket.userId}`);

    // Handle sending messages (same rules as POST /api/messages)
    socket.on("send_message", async (raw: unknown) => {
      try {
        const parsed = sendMessageSchema.safeParse(raw);
        if (!parsed.success) {
          return socket.emit("message_error", { error: "Invalid message" });
        }
        const data = parsed.data;

        const permission = await canMessage(socket.userId!, data.receiverId);
        if (!permission.allowed) {
          return socket.emit("message_error", { error: permission.message });
        }

        const [newMessage] = await db.insert(messages).values({
          senderId: socket.userId!,
          receiverId: data.receiverId,
          content: data.content,
          accommodationId: data.accommodationId || null,
          isRead: false,
          createdAt: new Date(),
        }).returning();

        notifyNewEnquiry(socket.userId!, data.receiverId);

        // Send to receiver if online
        const receiverSocketId = onlineUsers.get(data.receiverId);
        if (receiverSocketId) {
          io.to(receiverSocketId).emit("new_message", newMessage);
        }

        // Confirm to sender
        socket.emit("message_sent", newMessage);
      } catch (error) {
        console.error("WebSocket send message error:", error);
        socket.emit("message_error", { error: "Failed to send message" });
      }
    });

    // Typing indicators are never delivered across a block.
    const relayTyping = async (data: { receiverId?: number }, isTyping: boolean) => {
      const receiverId = Number(data?.receiverId);
      if (!Number.isInteger(receiverId) || receiverId <= 0 || receiverId === socket.userId) return;
      const receiverSocketId = onlineUsers.get(receiverId);
      if (!receiverSocketId) return;
      if (await isBlockedEitherWay(socket.userId!, receiverId)) return;
      io.to(receiverSocketId).emit("user_typing", { userId: socket.userId, isTyping });
    };

    socket.on("typing_start", (data: { receiverId: number }) => {
      relayTyping(data, true).catch(() => undefined);
    });

    socket.on("typing_stop", (data: { receiverId: number }) => {
      relayTyping(data, false).catch(() => undefined);
    });

    // Handle message read receipt
    socket.on("mark_read", async (data: { messageId: number }) => {
      try {
        const [updatedMessage] = await db.update(messages)
          .set({ isRead: true })
          .where(and(eq(messages.id, data.messageId), eq(messages.receiverId, socket.userId!)))
          .returning();

        if (updatedMessage) {
          // Notify sender
          const senderSocketId = onlineUsers.get(updatedMessage.senderId);
          if (senderSocketId) {
            io.to(senderSocketId).emit("message_read", {
              messageId: data.messageId,
              readBy: socket.userId,
            });
          }
        }
      } catch (error) {
        console.error("WebSocket mark read error:", error);
      }
    });

    // Handle disconnection
    socket.on("disconnect", () => {
      console.log(`User ${socket.userId} disconnected`);
      
      if (socket.userId) {
        onlineUsers.delete(socket.userId);
      }
    });
  });

  return io;
}
