import fs from "fs";
import path from "path";
import { PutObjectCommand, S3Client } from "@aws-sdk/client-s3";

// Provider-independent object storage. Routes only depend on this interface, so moving from
// local disk to R2/S3 (or another provider) is a configuration change.
export interface ObjectStorage {
  /** Stores the object and returns the URL clients should use to read it. */
  put(key: string, body: Buffer, contentType: string, baseUrl: string): Promise<string>;
}

export const UPLOAD_DIR = path.resolve(process.env.UPLOAD_DIR || "uploads");

class LocalStorage implements ObjectStorage {
  constructor(private dir: string) {
    fs.mkdirSync(dir, { recursive: true });
  }

  async put(key: string, body: Buffer, _contentType: string, baseUrl: string) {
    await fs.promises.writeFile(path.join(this.dir, key), body, { flag: "wx" });
    return `${baseUrl}/uploads/${key}`;
  }
}

export interface S3Config {
  endpoint?: string;
  region: string;
  bucket: string;
  accessKeyId: string;
  secretAccessKey: string;
  publicBaseUrl: string;
  forcePathStyle?: boolean;
}

export class S3CompatibleStorage implements ObjectStorage {
  private client: S3Client;

  constructor(private config: S3Config) {
    this.client = new S3Client({
      region: config.region,
      endpoint: config.endpoint,
      forcePathStyle: config.forcePathStyle,
      credentials: { accessKeyId: config.accessKeyId, secretAccessKey: config.secretAccessKey },
    });
  }

  async put(key: string, body: Buffer, contentType: string) {
    await this.client.send(new PutObjectCommand({
      Bucket: this.config.bucket,
      Key: key,
      Body: body,
      ContentType: contentType,
      CacheControl: "public, max-age=31536000, immutable",
    }));
    return `${this.config.publicBaseUrl.replace(/\/+$/, "")}/${key}`;
  }
}

export function createStorage(env: NodeJS.ProcessEnv = process.env): ObjectStorage {
  const driver = (env.STORAGE_DRIVER || "local").toLowerCase();
  if (driver === "local") return new LocalStorage(UPLOAD_DIR);
  if (driver !== "s3") throw new Error(`Unknown STORAGE_DRIVER "${driver}" (use "local" or "s3")`);

  const required = ["S3_BUCKET", "S3_ACCESS_KEY_ID", "S3_SECRET_ACCESS_KEY", "S3_PUBLIC_BASE_URL"] as const;
  const missing = required.filter(name => !env[name]);
  if (missing.length) throw new Error(`STORAGE_DRIVER=s3 requires: ${missing.join(", ")}`);
  return new S3CompatibleStorage({
    endpoint: env.S3_ENDPOINT || undefined,
    region: env.S3_REGION || "auto",
    bucket: env.S3_BUCKET!,
    accessKeyId: env.S3_ACCESS_KEY_ID!,
    secretAccessKey: env.S3_SECRET_ACCESS_KEY!,
    publicBaseUrl: env.S3_PUBLIC_BASE_URL!,
    forcePathStyle: env.S3_FORCE_PATH_STYLE === "true",
  });
}
