// Attaches an App Review screenshot to every Tilebreak purchase and subscription that has none, then reads them back
// (file <product id>.png in <dir>: the paywall shots SuiteScreenTests takes). Dry run unless --apply.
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
const prods = await listProducts(a, rec.id);
for (const p of prods) {
  const sub = p.kind === 'sub';
  const png = path.join(dir, `${p.productId}.png`);
  const current = () => a.get(sub ? `/v1/subscriptions/${p.id}/appStoreReviewScreenshot` : `/v2/inAppPurchases/${p.id}/appStoreReviewScreenshot`).catch(() => null);
  if ((await current())?.data) { console.log(`${p.productId}: already has one (${p.state})`); continue; }
  if (!fs.existsSync(png)) { console.log(`${p.productId}: NO SCREENSHOT and no file`); continue; }
  const bytes = fs.readFileSync(png);
  if (!APPLY) { console.log(`${p.productId}: would attach (${bytes.length} bytes)`); continue; }
  const type = sub ? 'subscriptionAppStoreReviewScreenshots' : 'inAppPurchaseAppStoreReviewScreenshots';
  const relationships = sub ? { subscription: { data: { type: 'subscriptions', id: p.id } } }
    : { inAppPurchaseV2: { data: { type: 'inAppPurchases', id: p.id } } };
  const r = (await a.post(`/v1/${type}`, { data: { type, attributes: { fileName: `${p.productId}.png`, fileSize: bytes.length }, relationships } })).data;
  for (const op of r.attributes.uploadOperations) {
    const res = await fetch(op.url, { method: op.method, headers: Object.fromEntries(op.requestHeaders.map((h) => [h.name, h.value])), body: bytes.subarray(op.offset, op.offset + op.length) });
    if (!res.ok) throw new Error(`upload ${p.productId}: ${res.status}`);
  }
  await a.patch(`/v1/${type}/${r.id}`, { data: { type, id: r.id, attributes: { uploaded: true, sourceFileChecksum: createHash('md5').update(bytes).digest('hex') } } });
  const back = (await current())?.data?.attributes;
  console.log(`${p.productId}: attached, read back ${back?.assetDeliveryState?.state} ${back?.fileSize} bytes`);
}
