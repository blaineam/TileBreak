// Attaches an App Review screenshot to each Tilebreak pack IAP + the Complete Collection (file <slug>.png in <dir>). Dry run unless --apply.
//   node Tools/asc/iap-review-shots.mjs <dir> [--apply]
import fs from 'node:fs';
import path from 'node:path';
import { createHash } from 'node:crypto';
import { loadConfig, resolveKeyPath } from '/Users/blainemiller/Documents/mine/Personal/Apps/_shared/rocket/lib/config.mjs';
import { makeToken, asc, resolveApp } from '/Users/blainemiller/Documents/mine/Personal/Apps/_shared/rocket/lib/asc.mjs';
import { listProducts } from '/Users/blainemiller/Documents/mine/Personal/Apps/_shared/rocket/lib/iap-pricing.mjs';
const dir = process.argv[2]; const APPLY = process.argv.includes('--apply');
const cfg = await loadConfig();
const a = asc(await makeToken({ keyPath: resolveKeyPath(cfg), keyId: cfg.ascKeyId, issuerId: cfg.ascIssuerId }));
const rec = await resolveApp(a, cfg.apps.find((x) => x.name === 'Tilebreak').bundleId);
const prods = (await listProducts(a, rec.id)).filter((p) => /\.(pack\.[a-z]+|collection)$/.test(p.productId));
for (const p of prods) {
  const slug = p.productId.endsWith('collection') ? 'collection' : p.productId.split('.').pop();
  const png = path.join(dir, `${slug}.png`);
  const ex = await a.get(`/v2/inAppPurchases/${p.id}/appStoreReviewScreenshot`).catch(() => null);
  if (ex?.data) { console.log(`${p.productId}: already has one`); continue; }
  const bytes = fs.readFileSync(png);
  if (!APPLY) { console.log(`${p.productId}: would attach ${slug}.png (${bytes.length} bytes)`); continue; }
  const r = (await a.post('/v1/inAppPurchaseAppStoreReviewScreenshots', { data: { type: 'inAppPurchaseAppStoreReviewScreenshots',
    attributes: { fileName: `${slug}.png`, fileSize: bytes.length }, relationships: { inAppPurchaseV2: { data: { type: 'inAppPurchases', id: p.id } } } } })).data;
  for (const op of r.attributes.uploadOperations) {
    const res = await fetch(op.url, { method: op.method, headers: Object.fromEntries(op.requestHeaders.map((h) => [h.name, h.value])), body: bytes.subarray(op.offset, op.offset + op.length) });
    if (!res.ok) throw new Error(`upload ${p.productId}: ${res.status}`);
  }
  await a.patch(`/v1/inAppPurchaseAppStoreReviewScreenshots/${r.id}`, { data: { type: 'inAppPurchaseAppStoreReviewScreenshots', id: r.id, attributes: { uploaded: true, sourceFileChecksum: createHash('md5').update(bytes).digest('hex') } } });
  console.log(`${p.productId}: attached`);
}
