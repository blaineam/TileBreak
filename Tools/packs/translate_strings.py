#!/usr/bin/env python3
"""Adds the layout-pack strings (sheet copy, 6 pack names, 36 layout names) to
Localizable.xcstrings in the nine shipped languages. Best-effort translations,
no native review gate (owner decision 2026-12-12). Idempotent."""
import json, os
P = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "Tilebreak", "Resources", "Localizable.xcstrings")
L = ["zh-Hans", "ja", "de", "fr", "es", "ko", "pt-BR", "it"]
T = {
"Terms of Use": ["使用条款","利用規約","Nutzungsbedingungen","Conditions d'utilisation","Términos de uso","이용 약관","Termos de Uso","Termini di utilizzo"],
"Privacy Policy": ["隐私政策","プライバシーポリシー","Datenschutzerklärung","Politique de confidentialité","Política de privacidad","개인정보 처리방침","Política de Privacidade","Informativa sulla privacy"],
"Includes every pack we add later, at no extra cost.": ["包含我们日后新增的每一个包，无需额外付费。","今後追加されるすべてのパックも、追加料金なしで含まれます。","Enthält jedes Paket, das wir später hinzufügen, ohne Aufpreis.","Inclut chaque pack ajouté plus tard, sans frais supplémentaires.","Incluye todos los packs que añadamos en el futuro, sin coste extra.","앞으로 추가되는 모든 팩이 추가 비용 없이 포함됩니다.","Inclui todos os pacotes que adicionarmos depois, sem custo extra.","Include ogni pacchetto che aggiungeremo in futuro, senza costi extra."],
"Get it all for %@": ["以 %@ 全部获取","%@ ですべて手に入れる","Alles für %@","Tout avoir pour %@","Consíguelo todo por %@","%@에 모두 받기","Leve tudo por %@","Prendi tutto a %@"],
"Save %@": ["节省 %@","%@ おトク","Spare %@","Économisez %@","Ahorra %@","%@ 절약","Economize %@","Risparmia %@"],
"All %lld packs · %lld layouts": ["全部 %lld 个包 · %lld 种布局","全 %lld パック · %lld レイアウト","Alle %lld Pakete · %lld Layouts","Les %lld packs · %lld dispositions","Los %lld packs · %lld diseños","팩 %lld개 전체 · 레이아웃 %lld개","Todos os %lld pacotes · %lld layouts","Tutti i %lld pacchetti · %lld layout"],
"%lld layouts": ["%lld 种布局","%lld レイアウト","%lld Layouts","%lld dispositions","%lld diseños","레이아웃 %lld개","%lld layouts","%lld layout"],
"Hear it": ["试听","聴いてみる","Anhören","Écouter","Escuchar","들어보기","Ouvir","Ascolta"],
"Stop": ["停止","停止","Stopp","Arrêter","Detener","정지","Parar","Ferma"],
"Preview": ["预览","プレビュー","Vorschau","Aperçu","Vista previa","미리보기","Prévia","Anteprima"],
"Unlocked": ["已解锁","アンロック済み","Freigeschaltet","Débloqué","Desbloqueado","잠금 해제됨","Desbloqueado","Sbloccato"],
"Use this theme": ["使用此主题","このテーマを使う","Dieses Design nutzen","Utiliser ce thème","Usar este tema","이 테마 사용","Usar este tema","Usa questo tema"],
"Take this one free": ["免费领取这个","これを無料で受け取る","Dieses gratis nehmen","Prendre celui-ci gratuitement","Llevarme este gratis","이것을 무료로 받기","Levar este de graça","Prendi questo gratis"],
"Each pack also adds a matching table theme and music.": ["每个包还附带匹配的桌面主题和音乐。","各パックには、合わせたテーブルテーマと音楽も付いています。","Jedes Paket bringt außerdem ein passendes Tisch-Design und Musik mit.","Chaque pack ajoute aussi un thème de table et une musique assortis.","Cada pack también añade un tema de mesa y música a juego.","각 팩에는 어울리는 테이블 테마와 음악도 포함됩니다.","Cada pacote também inclui um tema de mesa e música combinando.","Ogni pacchetto aggiunge anche un tema del tavolo e una musica abbinati."],
"Layout Packs": ["布局包","レイアウトパック","Layout-Pakete","Packs de dispositions","Packs de diseños","레이아웃 팩","Pacotes de layouts","Pacchetti di schemi"],
"Themed board shapes. Everything already in Tilebreak stays included.": ["主题棋盘形状。Tilebreak 中已有的所有内容都保持包含在内。","テーマ別の盤面の形。Tilebreakにすでにあるものはすべてそのまま含まれます。","Thematische Brettformen. Alles, was schon in Tilebreak steckt, bleibt enthalten.","Des formes de plateau thématiques. Tout ce qui est déjà dans Tilebreak reste inclus.","Formas de tablero temáticas. Todo lo que ya incluye Tilebreak sigue incluido.","테마별 보드 모양. Tilebreak에 이미 있는 모든 것은 그대로 포함됩니다.","Formatos de tabuleiro temáticos. Tudo o que já está no Tilebreak continua incluído.","Forme di tavola a tema. Tutto ciò che è già in Tilebreak resta incluso."],
"Choose your free pack: pick any one below and it is yours.": ["选择你的免费包：从下方任选一个，它就归你了。","無料パックを選ぼう：下から好きなものを1つ選ぶと、あなたのものになります。","Wähle dein Gratis-Paket: Such dir unten eines aus, und es gehört dir.","Choisissez votre pack gratuit : prenez celui que vous voulez ci-dessous, il est à vous.","Elige tu pack gratis: escoge cualquiera de los de abajo y es tuyo.","무료 팩을 고르세요: 아래에서 하나를 선택하면 그 팩은 당신의 것입니다.","Escolha seu pacote grátis: pegue qualquer um abaixo e ele é seu.","Scegli il tuo pacchetto gratuito: prendine uno qualsiasi qui sotto ed è tuo."],
"Complete Collection is unlocked": ["完整合集已解锁","コンプリートコレクションは解除済みです","Die komplette Sammlung ist freigeschaltet","La collection complète est débloquée","La colección completa está desbloqueada","전체 컬렉션이 잠금 해제되었습니다","A Coleção Completa está desbloqueada","La collezione completa è sbloccata"],
"Complete Collection for %@": ["完整合集 %@","コンプリートコレクション %@","Komplette Sammlung für %@","Collection complète pour %@","Colección completa por %@","전체 컬렉션 %@","Coleção Completa por %@","Collezione completa a %@"],
"Complete Collection": ["完整合集","コンプリートコレクション","Komplette Sammlung","Collection complète","Colección completa","전체 컬렉션","Coleção Completa","Collezione completa"],
"Free": ["免费","無料","Gratis","Gratuit","Gratis","무료","Grátis","Gratis"],
"One-time purchases, yours on every device signed in to your Apple Account. No subscription is needed.": ["一次性购买，在登录你的 Apple 账户的所有设备上都可使用。无需订阅。","買い切りで、Apple Accountでサインインしているすべてのデバイスで使えます。サブスクリプションは不要です。","Einmalkäufe, auf jedem Gerät nutzbar, das mit deinem Apple-Account angemeldet ist. Kein Abo nötig.","Achats uniques, disponibles sur tous les appareils connectés à votre compte Apple. Aucun abonnement requis.","Compras únicas, tuyas en todos los dispositivos con la sesión de tu cuenta de Apple. No hace falta suscripción.","한 번만 구입하면 Apple 계정으로 로그인한 모든 기기에서 사용할 수 있습니다. 구독은 필요하지 않습니다.","Compras únicas, suas em todos os dispositivos conectados à sua conta Apple. Nenhuma assinatura é necessária.","Acquisti singoli, tuoi su ogni dispositivo con l'accesso al tuo account Apple. Non serve alcun abbonamento."],
"Layout packs are completely optional. Tilebreak is one of more than 24 apps maintained by one person in his spare time, and they don't earn enough to live on. Your support funds new features and the fixes each new device and software update requires. Every mode, rule and leaderboard works without them.": [
 "布局包完全是可选的。Tilebreak 是由一个人利用业余时间维护的 24 多款应用之一，这些应用的收入不足以维持生计。你的支持将用于开发新功能，以及适配每一款新设备和系统更新所需的修复。没有它们，所有模式、规则和排行榜照常可用。",
 "レイアウトパックは完全に任意です。Tilebreakは、1人が余暇に保守している24以上のアプリのひとつで、生活を支えるほどの収益はありません。いただいた支援は、新機能や、新しいデバイスやソフトウェアアップデートのたびに必要になる修正に使われます。パックがなくても、すべてのモード、ルール、リーダーボードを利用できます。",
 "Layout-Pakete sind völlig optional. Tilebreak ist eine von mehr als 24 Apps, die eine einzelne Person in ihrer Freizeit pflegt, und sie werfen nicht genug ab, um davon zu leben. Deine Unterstützung finanziert neue Funktionen und die Korrekturen, die jedes neue Gerät und jedes Software-Update erfordert. Alle Modi, Regeln und Bestenlisten funktionieren auch ohne sie.",
 "Les packs de dispositions sont entièrement facultatifs. Tilebreak est l'une des plus de 24 apps entretenues par une seule personne sur son temps libre, et elles ne rapportent pas assez pour en vivre. Votre soutien finance de nouvelles fonctionnalités et les correctifs que demandent chaque nouvel appareil et chaque mise à jour logicielle. Tous les modes, règles et classements fonctionnent sans eux.",
 "Los packs de diseños son totalmente opcionales. Tilebreak es una de las más de 24 apps que mantiene una sola persona en su tiempo libre, y no generan lo suficiente para vivir. Tu apoyo financia nuevas funciones y las correcciones que exige cada dispositivo nuevo y cada actualización de software. Todos los modos, reglas y clasificaciones funcionan sin ellos.",
 "레이아웃 팩은 전적으로 선택 사항입니다. Tilebreak는 한 사람이 여가 시간에 관리하는 24개 이상의 앱 중 하나이며, 생계를 유지할 만큼의 수익은 나지 않습니다. 여러분의 후원은 새로운 기능과, 새 기기와 소프트웨어 업데이트마다 필요한 수정에 쓰입니다. 팩이 없어도 모든 모드, 규칙, 리더보드를 이용할 수 있습니다.",
 "Os pacotes de layouts são totalmente opcionais. O Tilebreak é um de mais de 24 apps mantidos por uma única pessoa em seu tempo livre, e eles não rendem o suficiente para viver. Seu apoio financia novos recursos e as correções que cada novo dispositivo e atualização de software exigem. Todos os modos, regras e rankings funcionam sem eles.",
 "I pacchetti di schemi sono del tutto facoltativi. Tilebreak è una delle oltre 24 app mantenute da una sola persona nel tempo libero, e non rendono abbastanza per viverci. Il tuo sostegno finanzia nuove funzioni e le correzioni richieste da ogni nuovo dispositivo e aggiornamento software. Tutte le modalità, le regole e le classifiche funzionano anche senza.",
],
# pack names
"Zen Garden": ["禅意花园","禅の庭","Zen-Garten","Jardin zen","Jardín zen","젠 가든","Jardim zen","Giardino zen"],
"Ocean Deep": ["深海","深い海","Tiefsee","Profondeurs marines","Océano profundo","깊은 바다","Oceano profundo","Oceano profondo"],
"Cosmos": ["宇宙","宇宙","Kosmos","Cosmos","Cosmos","우주","Cosmos","Cosmo"],
"Enchanted Forest": ["魔法森林","魔法の森","Zauberwald","Forêt enchantée","Bosque encantado","마법의 숲","Floresta encantada","Foresta incantata"],
"Castle and Dragons": ["城堡与巨龙","城とドラゴン","Burg und Drachen","Château et dragons","Castillo y dragones","성과 용","Castelo e dragões","Castello e draghi"],
"Tokyo Neon": ["东京霓虹","東京ネオン","Tokio Neon","Néons de Tokyo","Neón de Tokio","도쿄 네온","Neon de Tóquio","Neon di Tokyo"],
# layout names
"Koi": ["锦鲤","錦鯉","Koi","Koï","Koi","비단잉어","Carpa koi","Koi"],
"Lotus": ["莲花","蓮の花","Lotus","Lotus","Loto","연꽃","Lótus","Loto"],
"Stone Lantern": ["石灯笼","石灯籠","Steinlaterne","Lanterne de pierre","Linterna de piedra","석등","Lanterna de pedra","Lanterna di pietra"],
"Pagoda": ["宝塔","五重塔","Pagode","Pagode","Pagoda","탑","Pagode","Pagoda"],
"Rock Garden": ["枯山水","石庭","Steingarten","Jardin de rocaille","Jardín de rocas","암석 정원","Jardim de pedras","Giardino di rocce"],
"Torii Path": ["鸟居参道","鳥居の参道","Torii-Pfad","Chemin des torii","Camino de torii","도리이 길","Caminho dos torii","Sentiero dei torii"],
"Jellyfish": ["水母","クラゲ","Qualle","Méduse","Medusa","해파리","Água-viva","Medusa"],
"Seahorse": ["海马","タツノオトシゴ","Seepferdchen","Hippocampe","Caballito de mar","해마","Cavalo-marinho","Cavalluccio marino"],
"Anchor": ["船锚","錨","Anker","Ancre","Ancla","닻","Âncora","Ancora"],
"Whale": ["鲸鱼","クジラ","Wal","Baleine","Ballena","고래","Baleia","Balena"],
"Shipwreck": ["沉船","難破船","Schiffswrack","Épave","Naufragio","난파선","Naufrágio","Relitto"],
"Coral Reef": ["珊瑚礁","サンゴ礁","Korallenriff","Récif corallien","Arrecife de coral","산호초","Recife de coral","Barriera corallina"],
"Rocket": ["火箭","ロケット","Rakete","Fusée","Cohete","로켓","Foguete","Razzo"],
"Saturn": ["土星","土星","Saturn","Saturne","Saturno","토성","Saturno","Saturno"],
"Comet": ["彗星","彗星","Komet","Comète","Cometa","혜성","Cometa","Cometa"],
"Space Station": ["空间站","宇宙ステーション","Raumstation","Station spatiale","Estación espacial","우주 정거장","Estação espacial","Stazione spaziale"],
"Galaxy Spiral": ["旋涡星系","渦巻銀河","Spiralgalaxie","Galaxie spirale","Galaxia espiral","나선 은하","Galáxia espiral","Galassia a spirale"],
"Moon Base": ["月球基地","月面基地","Mondbasis","Base lunaire","Base lunar","달 기지","Base lunar","Base lunare"],
"Mushroom": ["蘑菇","キノコ","Pilz","Champignon","Seta","버섯","Cogumelo","Fungo"],
"Owl": ["猫头鹰","フクロウ","Eule","Hibou","Búho","올빼미","Coruja","Gufo"],
"Acorn": ["橡果","どんぐり","Eichel","Gland","Bellota","도토리","Bolota","Ghianda"],
"Great Oak": ["参天橡树","大きなオーク","Große Eiche","Grand chêne","Gran roble","거대한 참나무","Grande carvalho","Grande quercia"],
"Fairy Ring": ["仙女环","フェアリーリング","Hexenring","Rond de fées","Círculo de hadas","요정의 고리","Círculo de fadas","Cerchio delle fate"],
"Deer Glade": ["鹿林空地","鹿の森の空き地","Hirschlichtung","Clairière des cerfs","Claro de los ciervos","사슴 숲 공터","Clareira dos cervos","Radura dei cervi"],
"Shield": ["盾牌","盾","Schild","Bouclier","Escudo","방패","Escudo","Scudo"],
"Sword": ["宝剑","剣","Schwert","Épée","Espada","검","Espada","Spada"],
"Royal Crown": ["王冠","王冠","Königskrone","Couronne royale","Corona real","왕관","Coroa real","Corona reale"],
"Castle": ["城堡","城","Burg","Château","Castillo","성","Castelo","Castello"],
"Dragon": ["巨龙","ドラゴン","Drache","Dragon","Dragón","용","Dragão","Drago"],
"Drawbridge": ["吊桥","跳ね橋","Zugbrücke","Pont-levis","Puente levadizo","도개교","Ponte levadiça","Ponte levatoio"],
"Vending Machine": ["自动贩卖机","自動販売機","Verkaufsautomat","Distributeur automatique","Máquina expendedora","자판기","Máquina de venda","Distributore automatico"],
"Cat Sign": ["招财猫招牌","猫の看板","Katzenschild","Enseigne chat","Cartel del gato","고양이 간판","Placa do gato","Insegna del gatto"],
"Ramen Bowl": ["拉面碗","ラーメン丼","Ramen-Schüssel","Bol de ramen","Bol de ramen","라멘 그릇","Tigela de ramen","Ciotola di ramen"],
"Skyline": ["天际线","スカイライン","Skyline","Silhouette urbaine","Horizonte urbano","스카이라인","Horizonte urbano","Skyline"],
"Shibuya Crossing": ["涩谷十字路口","渋谷スクランブル交差点","Shibuya-Kreuzung","Carrefour de Shibuya","Cruce de Shibuya","시부야 교차로","Cruzamento de Shibuya","Incrocio di Shibuya"],
"Neon Tower": ["霓虹塔","ネオンタワー","Neonturm","Tour néon","Torre de neón","네온 타워","Torre de neon","Torre al neon"],
}
d = json.load(open(P))
for k, tr in T.items():
    assert len(tr) == 8, k
    loc = {"en": {"stringUnit": {"state": "translated", "value": k}}}
    for lang, v in zip(L, tr):
        loc[lang] = {"stringUnit": {"state": "translated", "value": v}}
    d["strings"][k] = {"localizations": loc}
d["strings"] = dict(sorted(d["strings"].items()))
json.dump(d, open(P, "w"), ensure_ascii=False, indent=2)
print(len(T), "strings written")
