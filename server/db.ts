import { drizzle } from "drizzle-orm/postgres-js";
import postgres from "postgres";
import * as schema from "@shared/schema";
import * as dotenv from "dotenv";

// Load environment variables first
dotenv.config();

// Prefer a single DATABASE_URL (how every hosting provider - Neon, Render, Railway,
// Heroku, etc. - supplies Postgres credentials, and what drizzle.config.ts/migrate.ts
// already require). Fall back to discrete DB_* vars for convenience in local dev only.
const connectionString = process.env.DATABASE_URL;

if (process.env.NODE_ENV !== "production") {
  console.log("DB Config:", connectionString
    ? { source: "DATABASE_URL" }
    : {
        host: process.env.DB_HOST,
        port: process.env.DB_PORT,
        database: process.env.DB_NAME,
        user: process.env.DB_USER,
        passwordSet: !!process.env.DB_PASSWORD,
      });
}

if (process.env.NODE_ENV === "production" && !connectionString) {
  throw new Error("DATABASE_URL must be set in production");
}

const client = connectionString
  ? postgres(connectionString)
  : postgres({
      host: process.env.DB_HOST || "localhost",
      port: parseInt(process.env.DB_PORT || "5432"),
      database: process.env.DB_NAME || "live2share",
      username: process.env.DB_USER || "postgres",
      password: process.env.DB_PASSWORD || "postgres",
    });
export const db = drizzle(client, { schema });
