// Updates the Complete Collection IAP descriptions (all 9 locales) to say it includes every future pack.
// Owner decision 2026-12-13. Dry run unless --apply. Description limit is 45 characters.
//   node Tools/asc/iap-collection-copy.mjs [--apply]
import { loadConfig, resolveKeyPath } from '/Users/blainemiller/Documents/mine/Personal/Apps/_shared/rocket/lib/config.mjs';
import { makeToken, asc, resolveApp } from '/Users/blainemiller/Documents/mine/Personal/Apps/_shared/rocket/lib/asc.mjs';
import { listProducts } from '/Users/blainemiller/Documents/mine/Personal/Apps/_shared/rocket/lib/iap-pricing.mjs';

const APPLY = process.argv.includes('--apply');
const D = {
  'en-US': 'Every pack, including all future ones',
  'zh-Hans': '所有包，含未来新增的每一个',
  'ja': '今後追加分を含むすべてのパック',
  'de-DE': 'Alle Pakete, auch künftige',
  'fr-FR': 'Tous les packs, même futurs',
  'es-ES': 'Todos los packs, incluso futuros',
  'ko': '앞으로 나올 팩까지 모두 포함',
  'pt-BR': 'Todos os pacotes, até os futuros',
  'it': 'Tutti i pacchetti, anche futuri',
};
for (const [l, d] of Object.entries(D)) if (d.length > 45) throw new Error(`too long ${l} ${d.length}`);
const cfg = await loadConfig();
const a = asc(await makeToken({ keyPath: resolveKeyPath(cfg), keyId: cfg.ascKeyId, issuerId: cfg.ascIssuerId }));
const rec = await resolveApp(a, cfg.apps.find((x) => x.name === 'Tilebreak').bundleId);
const p = (await listProducts(a, rec.id)).find((x) => x.productId === 'com.blainemiller.Tilebreak.collection');
if (!p) throw new Error('collection IAP not found');
const locs = (await a.get(`/v2/inAppPurchases/${p.id}/inAppPurchaseLocalizations?limit=50`)).data || [];
for (const [locale, description] of Object.entries(D)) {
  const l = locs.find((x) => x.attributes.locale === locale);
  if (!l) { console.log('missing locale', locale); continue; }
  console.log(`${APPLY ? 'update' : 'would update'} ${locale}: ${description}`);
  if (APPLY) await a.patch(`/v1/inAppPurchaseLocalizations/${l.id}`, { data: { type: 'inAppPurchaseLocalizations', id: l.id, attributes: { description } } });
}
