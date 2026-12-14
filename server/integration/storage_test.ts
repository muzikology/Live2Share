// Verifies the S3-compatible storage driver against an in-process fake S3 endpoint (no network or credentials).
// Run with: npm run test:integration:storage

import assert from "node:assert/strict";
import http from "node:http";
import type { AddressInfo } from "node:net";
import { createStorage, S3CompatibleStorage } from "../storage";

async function run() {
  const received: { method?: string; url?: string; type?: string; auth?: string; body: Buffer }[] = [];
  const server = http.createServer((req, res) => {
    const chunks: Buffer[] = [];
    req.on("data", c => chunks.push(c));
    req.on("end", () => {
      received.push({
        method: req.method, url: req.url, type: req.headers["content-type"],
        auth: req.headers.authorization, body: Buffer.concat(chunks),
      });
      res.writeHead(200, { ETag: '"fake"' }).end();
    });
  });
  await new Promise<void>(resolve => server.listen(0, "127.0.0.1", resolve));
  const { port } = server.address() as AddressInfo;

  try {
    const storage = new S3CompatibleStorage({
      endpoint: `http://127.0.0.1:${port}`, region: "auto", bucket: "listing-images",
      accessKeyId: "test-key", secretAccessKey: "test-secret",
      publicBaseUrl: "https://cdn.example.com/", forcePathStyle: true,
    });
    const url = await storage.put("abc.png", Buffer.from("image-bytes"), "image/png");
    assert.equal(url, "https://cdn.example.com/abc.png");
    assert.equal(received.length, 1);
    assert.equal(received[0].method, "PUT");
    assert.equal(received[0].url?.split("?")[0], "/listing-images/abc.png");
    assert.equal(received[0].type, "image/png");
    assert.match(received[0].auth ?? "", /^AWS4-HMAC-SHA256 .*Credential=test-key\//);
    assert.ok(received[0].body.toString().includes("image-bytes"));
  } finally {
    server.close();
  }

  assert.throws(() => createStorage({ STORAGE_DRIVER: "s3" } as NodeJS.ProcessEnv), /S3_BUCKET/);
  assert.throws(() => createStorage({ STORAGE_DRIVER: "ftp" } as NodeJS.ProcessEnv), /Unknown STORAGE_DRIVER/);
  assert.ok(createStorage({ STORAGE_DRIVER: "s3", S3_BUCKET: "b", S3_ACCESS_KEY_ID: "k",
    S3_SECRET_ACCESS_KEY: "s", S3_PUBLIC_BASE_URL: "https://x" } as NodeJS.ProcessEnv));

  console.log("Storage integration test passed");
}

run().catch(error => {
  console.error(error);
  process.exit(1);
});
