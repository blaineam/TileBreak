// Adds the 8 non-English localizations to Tilebreak's pack IAPs in App Store Connect.
// Best-effort translations (no native review gate). Idempotent: existing locales are skipped.
//   node tools/asc/iap-localizations.mjs [--apply]     (run with cwd = _shared/rocket for its libs)
import { loadConfig, resolveKeyPath } from '/Users/blainemiller/Documents/mine/Personal/Apps/_shared/rocket/lib/config.mjs';
import { makeToken, asc, resolveApp } from '/Users/blainemiller/Documents/mine/Personal/Apps/_shared/rocket/lib/asc.mjs';
import { listProducts } from '/Users/blainemiller/Documents/mine/Personal/Apps/_shared/rocket/lib/iap-pricing.mjs';

const APPLY = process.argv.includes('--apply');
const L = ['zh-Hans', 'ja', 'de-DE', 'fr-FR', 'es-ES', 'ko', 'pt-BR', 'it'];
// id -> [ [name, description] per locale in L order ]
const T = {
  'com.blainemiller.Tilebreak.pack.zen': [
    ['禅意花园包', '六种宁静棋盘：锦鲤、宝塔、鸟居'], ['禅の庭パック', '穏やかな6つの盤面：錦鯉、五重塔、鳥居'],
    ['Zen-Garten-Paket', 'Sechs ruhige Brettformen: Koi, Pagode, Torii'], ['Pack Jardin zen', 'Six plateaux zen : koï, pagode, torii'],
    ['Pack Jardín zen', 'Seis tableros zen: koi, pagoda, torii'], ['젠 가든 팩', '차분한 보드 6종: 비단잉어, 탑, 도리이'],
    ['Pacote Jardim zen', 'Seis tabuleiros zen: koi, pagode, torii'], ['Pacchetto Giardino zen', 'Sei schemi zen: koi, pagoda, torii']],
  'com.blainemiller.Tilebreak.pack.ocean': [
    ['深海包', '六种棋盘：鲸鱼、水母、珊瑚礁'], ['深い海パック', '6つの盤面：クジラ、クラゲ、サンゴ礁'],
    ['Tiefsee-Paket', 'Sechs Brettformen: Wal, Qualle, Riff'], ['Pack Profondeurs marines', 'Six plateaux : baleine, méduse, récif'],
    ['Pack Océano profundo', 'Seis tableros: ballena, medusa, arrecife'], ['깊은 바다 팩', '보드 6종: 고래, 해파리, 산호초'],
    ['Pacote Oceano profundo', 'Seis tabuleiros: baleia, água-viva, recife'], ['Pacchetto Oceano profondo', 'Sei schemi: balena, medusa, barriera']],
  'com.blainemiller.Tilebreak.pack.cosmos': [
    ['宇宙包', '六种棋盘：火箭、土星、空间站'], ['宇宙パック', '6つの盤面：ロケット、土星、宇宙ステーション'],
    ['Kosmos-Paket', 'Sechs Brettformen: Rakete, Saturn, Station'], ['Pack Cosmos', 'Six plateaux : fusée, Saturne, station'],
    ['Pack Cosmos', 'Seis tableros: cohete, Saturno, estación'], ['우주 팩', '보드 6종: 로켓, 토성, 우주 정거장'],
    ['Pacote Cosmos', 'Seis tabuleiros: foguete, Saturno, estação'], ['Pacchetto Cosmo', 'Sei schemi: razzo, Saturno, stazione']],
  'com.blainemiller.Tilebreak.pack.forest': [
    ['魔法森林包', '六种棋盘：猫头鹰、蘑菇、参天橡树'], ['魔法の森パック', '6つの盤面：フクロウ、キノコ、大きなオーク'],
    ['Zauberwald-Paket', 'Sechs Brettformen: Eule, Pilz, Eiche'], ['Pack Forêt enchantée', 'Six plateaux : hibou, champignon, chêne'],
    ['Pack Bosque encantado', 'Seis tableros: búho, seta, gran roble'], ['마법의 숲 팩', '보드 6종: 올빼미, 버섯, 참나무'],
    ['Pacote Floresta encantada', 'Seis tabuleiros: coruja, cogumelo, carvalho'], ['Pacchetto Foresta incantata', 'Sei schemi: gufo, fungo, quercia']],
  'com.blainemiller.Tilebreak.pack.castle': [
    ['城堡与巨龙包', '六种棋盘：城堡、巨龙、宝剑'], ['城とドラゴンパック', '6つの盤面：城、ドラゴン、剣'],
    ['Burg-und-Drachen-Paket', 'Sechs Brettformen: Burg, Drache, Schwert'], ['Pack Château et dragons', 'Six plateaux : château, dragon, épée'],
    ['Pack Castillo y dragones', 'Seis tableros: castillo, dragón, espada'], ['성과 용 팩', '보드 6종: 성, 용, 검'],
    ['Pacote Castelo e dragões', 'Seis tabuleiros: castelo, dragão, espada'], ['Pacchetto Castello e draghi', 'Sei schemi: castello, drago, spada']],
  'com.blainemiller.Tilebreak.pack.neon': [
    ['东京霓虹包', '六种棋盘：天际线、拉面、十字路口'], ['東京ネオンパック', '6つの盤面：スカイライン、ラーメン、交差点'],
    ['Tokio-Neon-Paket', 'Sechs Brettformen: Skyline, Ramen, Kreuzung'], ['Pack Néons de Tokyo', 'Six plateaux : skyline, ramen, carrefour'],
    ['Pack Neón de Tokio', 'Seis tableros: skyline, ramen, cruce'], ['도쿄 네온 팩', '보드 6종: 스카이라인, 라멘, 교차로'],
    ['Pacote Neon de Tóquio', 'Seis tabuleiros: skyline, ramen, cruzamento'], ['Pacchetto Neon di Tokyo', 'Sei schemi: skyline, ramen, incrocio']],
  'com.blainemiller.Tilebreak.pack.desert': [
    ['沙漠绿洲包', '六种棋盘：沙丘、骆驼、绿洲小镇'],
    ['砂漠のオアシスパック', '6つの盤面：砂丘、ラクダ、オアシスの町'],
    ['Wüstenoase-Paket', 'Sechs Brettformen: Dünen, Kamel, Oase'],
    ['Pack Oasis du désert', 'Six plateaux : dunes, chameau, oasis'],
    ['Pack Oasis del desierto', 'Seis tableros: dunas, camello, oasis'],
    ['사막 오아시스 팩', '보드 6종: 모래 언덕, 낙타, 오아시스 마을'],
    ['Pacote Oásis do deserto', 'Seis tabuleiros: dunas, camelo, oásis'],
    ['Pacchetto Oasi nel deserto', 'Sei schemi: dune, cammello, oasi'],
  ],
  'com.blainemiller.Tilebreak.pack.arctic': [
    ['北极极光包', '六种棋盘：企鹅、北极熊、极光'],
    ['北極のオーロラパック', '6つの盤面：ペンギン、ホッキョクグマ、オーロラ'],
    ['Polarlicht-Paket', 'Sechs Brettformen: Pinguin, Eisbär, Iglu'],
    ['Pack Aurore arctique', 'Six plateaux : manchot, ours, igloo'],
    ['Pack Aurora ártica', 'Seis tableros: pingüino, oso polar, iglú'],
    ['북극 오로라 팩', '보드 6종: 펭귄, 북극곰, 이글루'],
    ['Pacote Aurora ártica', 'Seis tabuleiros: pinguim, urso, iglu'],
    ['Pacchetto Aurora artica', 'Sei schemi: pinguino, orso polare, igloo'],
  ],
  'com.blainemiller.Tilebreak.pack.carnival': [
    ['游乐园包', '六种棋盘：摩天轮、旋转木马、气球'],
    ['遊園地パック', '6つの盤面：観覧車、メリーゴーランド、風船'],
    ['Jahrmarkt-Paket', 'Sechs Brettformen: Riesenrad, Karussell'],
    ['Pack Fête foraine', 'Six plateaux : grande roue, manège'],
    ['Pack Feria', 'Seis tableros: noria, carrusel, globo'],
    ['놀이공원 팩', '보드 6종: 대관람차, 회전목마, 풍선'],
    ['Pacote Parque de diversões', 'Seis tabuleiros: roda-gigante, carrossel'],
    ['Pacchetto Luna park', 'Sei schemi: ruota panoramica, giostra'],
  ],
  'com.blainemiller.Tilebreak.pack.pirate': [
    ['海盗湾包', '六种棋盘：大帆船、宝箱、灯塔'],
    ['海賊の入り江パック', '6つの盤面：ガレオン船、宝箱、灯台'],
    ['Piratenbucht-Paket', 'Sechs Brettformen: Galeone, Truhe, Turm'],
    ['Pack Crique des pirates', 'Six plateaux : galion, coffre, phare'],
    ['Pack Cala pirata', 'Seis tableros: galeón, cofre, faro'],
    ['해적 만 팩', '보드 6종: 갤리온선, 보물 상자, 등대'],
    ['Pacote Enseada pirata', 'Seis tabuleiros: galeão, baú, farol'],
    ['Pacchetto Baia dei pirati', 'Sei schemi: galeone, forziere, faro'],
  ],
  'com.blainemiller.Tilebreak.pack.dino': [
    ['恐龙谷包', '六种棋盘：霸王龙、长颈龙、火山'],
    ['恐竜の谷パック', '6つの盤面：ティラノサウルス、首長竜、火山'],
    ['Tal-der-Dinosaurier-Paket', 'Sechs Brettformen: T-Rex, Ei, Vulkan'],
    ['Pack Vallée des dinosaures', 'Six plateaux : T-Rex, œuf, volcan'],
    ['Pack Valle de los dinosaurios', 'Seis tableros: T-Rex, huevo, volcán'],
    ['공룡 계곡 팩', '보드 6종: 티라노사우루스, 알, 화산'],
    ['Pacote Vale dos dinossauros', 'Seis tabuleiros: T-Rex, ovo, vulcão'],
    ['Pacchetto Valle dei dinosauri', 'Sei schemi: T-Rex, uovo, vulcano'],
  ],
  'com.blainemiller.Tilebreak.pack.pixel': [
    ['像素街机包', '六种棋盘：迷宫、爱心、头目战'],
    ['ピクセルアーケードパック', '6つの盤面：迷路、ハート、ボス戦'],
    ['Pixel-Arcade-Paket', 'Sechs Brettformen: Labyrinth, Herz, Boss'],
    ['Pack Arcade pixel', 'Six plateaux : labyrinthe, cœur, boss'],
    ['Pack Arcade de píxeles', 'Seis tableros: laberinto, corazón, jefe'],
    ['픽셀 아케이드 팩', '보드 6종: 미로, 하트, 보스전'],
    ['Pacote Fliperama pixel', 'Seis tabuleiros: labirinto, coração'],
    ['Pacchetto Arcade in pixel', 'Sei schemi: labirinto, cuore, boss'],
  ],
  'com.blainemiller.Tilebreak.collection': [
    ['完整合集', '所有布局包，包含本版本发布的全部'], ['コンプリートコレクション', 'このリリースのレイアウトパックをすべて収録'],
    ['Komplette Sammlung', 'Alle Layout-Pakete dieser Version'], ['Collection complète', 'Tous les packs de cette version'],
    ['Colección completa', 'Todos los packs de diseños de esta versión'], ['전체 컬렉션', '이번 버전의 모든 레이아웃 팩 포함'],
    ['Coleção Completa', 'Todos os pacotes de layouts desta versão'], ['Collezione completa', 'Tutti i pacchetti di questa versione']],
};

const cfg = await loadConfig();
const a = asc(await makeToken({ keyPath: resolveKeyPath(cfg), keyId: cfg.ascKeyId, issuerId: cfg.ascIssuerId }));
const rec = await resolveApp(a, cfg.apps.find((x) => x.name === 'Tilebreak').bundleId);
const prods = await listProducts(a, rec.id);
for (const [pid, rows] of Object.entries(T)) {
  const p = prods.find((x) => x.productId === pid);
  if (!p) { console.log('missing', pid); continue; }
  const have = new Set(((await a.get(`/v2/inAppPurchases/${p.id}/inAppPurchaseLocalizations?limit=50`)).data || []).map((l) => l.attributes.locale));
  rows.forEach(([name, desc], i) => {
    if (name.length > 30 || desc.length > 45) throw new Error(`too long: ${pid} ${L[i]} ${name.length}/${desc.length}`);
  });
  for (const [i, [name, description]] of rows.entries()) {
    if (have.has(L[i])) continue;
    console.log(`${APPLY ? 'add' : 'would add'} ${pid} ${L[i]}`);
    if (APPLY) await a.post('/v1/inAppPurchaseLocalizations', { data: { type: 'inAppPurchaseLocalizations', attributes: { name, description, locale: L[i] }, relationships: { inAppPurchaseV2: { data: { type: 'inAppPurchases', id: p.id } } } } });
  }
}
