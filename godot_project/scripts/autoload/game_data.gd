extends Node
## 静态数据访问层（区域/NPC/物品/任务/贴图加载）

const TILE_SIZE := 48
const MAP_WIDTH := 96
const MAP_HEIGHT := 72

const FACTION_NAMES := {
	"none": "无门无派",
	"bagua": "八卦门",
	"flower": "花间派",
	"honglian": "红莲教",
	"naja": "那迦派",
	"taiji": "太极门",
	"xueshan": "雪山派",
	"xiaoyao": "逍遥派",
	"court": "朝廷",
	"beggar": "丐帮",
	"bandit": "山贼"
}

const FACTION_ALIASES := {
	"": "none",
	"无门无派": "none",
	"无": "none",
	"八卦门": "bagua",
	"花间派": "flower",
	"红莲教": "honglian",
	"那迦派": "naja",
	"太极门": "taiji",
	"雪山派": "xueshan",
	"逍遥派": "xiaoyao",
	"官府": "court",
	"朝廷": "court",
	"丐帮": "beggar",
	"山贼": "bandit"
}

const SECT_SKILL_NAMES := {
	"kf_tianjian": "天剑诀",
	"kf_qingyun": "青云诀",
	"kf_xuanming": "玄冥神掌",
	"kf_baihua": "百花缭乱",
	"kf_jingang": "金刚怒目",
	"kf_tianji": "天机推演"
}

const SECT_SKILLS := {
	"sect_tianjian": ["kf_tianjian"],
	"sect_qingyun": ["kf_qingyun"],
	"sect_xuanming": ["kf_xuanming"],
	"sect_baihua": ["kf_baihua"],
	"sect_jingang": ["kf_jingang"],
	"sect_tianji": ["kf_tianji"]
}

const SKILL_NAMES := {
	"kf_basic_bare": "基本拳脚",
	"kf_basic_sword": "基本剑法",
	"kf_basic_blade": "基本刀法",
	"kf_basic_club": "基本棍法",
	"kf_basic_dodge": "基本轻功",
	"kf_basic_force": "基本内功",
	"kf_basic_parry": "基本招架",
	"kf_literate": "读书识字",
	"kf_bagua_blade": "八卦刀",
	"kf_bagua_palm": "八卦掌",
	"kf_bazhen": "八阵图",
	"kf_hunyuan": "混元一气",
	"kf_youlong": "游龙步法",
	"kf_huafei": "花飞剑法",
	"kf_huatuan": "花团锦簇",
	"kf_liu": "流水剑法",
	"kf_meihua": "梅花步法",
	"kf_sanhua": "三花聚顶",
	"kf_taiji_sword": "太极剑法",
	"kf_taiji_fist": "太极拳",
	"kf_taiji_force": "太极功",
	"kf_wanliu": "万柳身法",
	"kf_xuanxu": "玄虚刀法",
	"kf_taxue": "踏雪无痕",
	"kf_xueshang": "雪上霜",
	"kf_xueshan_sword": "雪山剑法",
	"kf_xueying": "雪影爪",
	"kf_hexiang": "鹤翔术",
	"kf_jiaoyi": "嫁衣神功",
	"kf_pifeng": "披风刀法",
	"kf_taizu": "太祖长拳",
	"kf_tongji": "同击术",
	"kf_renshu": "忍术",
	"kf_wufa": "雾法",
	"kf_wuying": "无影步",
	"kf_yidao": "一刀流",
	"kf_xiaoyao_you": "逍遥游",
	"kf_beiming": "北冥神功",
	"kf_liuyang": "天山六阳掌",
	"kf_xiaowuxiang": "小无相功",
	"kf_lingbo": "凌波微步",
	"kf_tianjian": "天剑诀",
	"kf_qingyun": "青云诀",
	"kf_xuanming": "玄冥神掌",
	"kf_baihua": "百花缭乱",
	"kf_jingang": "金刚怒目",
	"kf_tianji": "天机推演"
}

const FACTION_SKILLS := {
	"bagua": ["kf_bagua_blade", "kf_bagua_palm", "kf_bazhen", "kf_hunyuan", "kf_youlong"],
	"flower": ["kf_huafei", "kf_huatuan", "kf_liu", "kf_meihua", "kf_sanhua"],
	"honglian": ["kf_hexiang", "kf_jiaoyi", "kf_pifeng", "kf_taizu", "kf_tongji"],
	"naja": ["kf_renshu", "kf_wufa", "kf_wuying", "kf_yidao"],
	"taiji": ["kf_taiji_sword", "kf_taiji_fist", "kf_taiji_force", "kf_wanliu", "kf_xuanxu"],
	"xueshan": ["kf_taxue", "kf_xueshang", "kf_xueshan_sword", "kf_xueying"],
	"xiaoyao": ["kf_xiaoyao_you", "kf_beiming", "kf_liuyang", "kf_xiaowuxiang", "kf_lingbo"]
}

const ATTACK_SKILLS := {
	"kf_basic_bare": true,
	"kf_basic_sword": true,
	"kf_basic_blade": true,
	"kf_basic_club": true,
	"kf_bagua_blade": true,
	"kf_bagua_palm": true,
	"kf_bazhen": true,
	"kf_huafei": true,
	"kf_huatuan": true,
	"kf_liu": true,
	"kf_taiji_sword": true,
	"kf_taiji_fist": true,
	"kf_xuanxu": true,
	"kf_xueshang": true,
	"kf_xueshan_sword": true,
	"kf_xueying": true,
	"kf_pifeng": true,
	"kf_taizu": true,
	"kf_tongji": true,
	"kf_renshu": true,
	"kf_wufa": true,
	"kf_yidao": true,
	"kf_liuyang": true,
	"kf_tianjian": true,
	"kf_qingyun": true,
	"kf_xuanming": true,
	"kf_baihua": true,
	"kf_jingang": true,
	"kf_tianji": true
}

const DIALOGUES := {
	"平阿四": ["客官住店还是打尖？平安镇消息，十有八九先到我这里。", "北边八卦门近日开山收徒，想拜师可以去看看。"],
	"阿青": ["豆腐刚出锅，白嫩得很。", "剑法不必争强，一口气顺了，招式自然顺。"],
	"老夫子": ["读书识字，是行走江湖的根。", "心浮则字乱，字乱则剑乱。"],
	"捕快": ["平安镇近来不太平，镇东常有流氓滋事。", "若要行侠，也要量力而为。"],
	"村长": ["少侠初到平安镇，先熟悉街市，再谈江湖。", "镇上的人各有难处，多问问总有线索。"],
	"道德和尚": ["善恶一念，拳脚无眼。", "你若心存侠义，贫僧可指点基本内功。"],
	"铁匠": ["刀剑要合手，太轻无力，太重碍身。", "出镇之前，最好备一件趁手兵刃。"],
	"大侠": ["江湖不是擂台，能救人才算本事。", "你若能平定镇东，再来找我试招。"],
		"苏梦瑶": ["我在洛阳等一个愿意听真相的人。", "苏家旧宅的大火不是意外，若你愿查，先去长安找陈天行。", "母亲留下的玉佩背面有半枚花纹，我怀疑它不是家徽，而是暗号。"],
		"陈天行": ["说书只是遮眼法，真正的故事藏在卷宗后面。", "苏家的火、暗影司的线、武林盟的沉默，这三件事不是巧合。", "如果有人盯上你，不要回头，先看路边茶盏有没有换过位置。"],
		"赵无极": ["洛阳城讲规矩，江湖人也不能例外。", "旧案若没有证据，贸然翻出来只会害人。", "武林盟不是铁板一块，有些卷宗我能给你看，有些只能等夜里。"],
		"玄机子": ["天机不可泄露，但阵眼可以指给有缘人。", "七派各守一角，若暗影司真动了手，先看谁的门规被破。", "密信上那一笔不像八卦门弟子写的，倒像有人故意学错。"],
		"花如玉": ["花会谢，人会变，只有旧疤不会自己消失。", "苏家的事，我知道一半，另一半在暗影司手里。", "你若闻到甜香，先闭气，再想谁想让你开口。"],
		"烈火": ["这世道若腐烂到根，便该烧出一条新路。", "别拿朝廷规矩压我，红莲教只认血债。", "暗影司若敢把手伸进红莲坛，我会让他们连影子都留不下。"],
		"蛇王": ["明处的刀最容易躲，暗处的眼最难防。", "你若追查暗影司，先学会分辨谁在看你。", "长安来的黑衣人换了三次靴底，说明他走的是水路，不是官道。"],
		"太极真人": ["事有阴阳，局有虚实。", "年轻人，查案也如推手，急进则露破绽。", "七派若要夜议，先要有人把最危险的那封信带上山。"],
		"冰魄": ["雪山不问俗世，但江湖寒意已经吹到山门。", "若你心不定，雪岭会先试你的胆。", "雪地不会说谎，脚印会告诉你来人是逃命，还是追杀。"],
		"逍遥子": ["人生得意须尽欢，可惜江湖总有人不让人尽欢。", "你若看不清局，不妨先离局远一点。", "暗线最怕旁观者，我站远些，反而看见他们藏得很近。"],
		"林婉清": ["花间派收徒先看心性，再看剑路。", "苏家旧事牵到花间，我不会只听江湖传言。", "若你要拜入花间，先学会收住锋芒。"],
		"张铁牛": ["拳架子不怕粗，怕的是脚下没根。", "洛阳武馆不问出身，只看你肯不肯挨练。", "想学拳脚，先把气沉稳。"],
		"李清风": ["终南山风冷，最适合让人把旧账想明白。", "朝堂文字能杀人，江湖刀剑也能救人。", "别急着问真相，先问自己敢不敢担。"],
		"王小二": ["洛阳街上没有白来的消息，只有便宜些的消息。", "少侠买点干粮吧，顺路我也能讲两句城中风声。"],
		"赵德": ["洛阳城讲法度，江湖人进城也一样。", "若你查的是旧案，就别在街面上拔刀。"],
		"李慕白": ["长安剑客多，我只信出鞘那一瞬。", "剑不是拿来吓人的，拿出来就要有交代。"],
		"王铁山": ["好铁要反复折打，好人也得经得住事。", "长安不缺兵刃，缺的是知道该何时收刀的人。"],
		"孙小妹": ["临安的花卖给游人，也卖给等消息的人。", "若你见到带血的花枝，记得别碰叶尖。"],
		"周不通": ["丐帮喝的是浊酒，听的却是最清楚的风声。", "你若想问路，先坐下来把这碗酒喝完。"],
		"吴连山": ["这条山路归我看着，官府和江湖都别想白走。", "少侠若真有胆，就别拿正义两个字吓人。"],
	"韦扬": ["八卦门重根基，刀掌步法缺一不可。", "入门先练游龙步，再谈八阵变化。"],
	"清照": ["花间武学讲究身法与气韵。", "心有杂念，花飞便失了灵动。"],
	"清虚道人": ["太极无胜负，只有虚实。", "来者若能守静，贫道自会指点。"],
	"白瑞德": ["雪山路寒，心不定者走不到山门。", "刀剑之外，最难修的是耐性。"],
	"流氓": ["看什么看？镇东这条路归我们管。"],
	"流氓头": ["敢管闲事，就留下买路钱。"],
	"采花大盗": ["你追不上我的轻功。"],
	"神秘人": ["你已经走到这里，就让我看看你的江湖分量。"]
}

const APPEARANCE_PRESETS := {
	"default": {
		"archetype": "townsperson",
		"build": "standard",
		"head": "oval",
		"hair": "topknot",
		"hat": "none",
		"outfit": "short_robe",
		"prop": "none",
		"motif": "none",
		"skin": [0.84, 0.68, 0.52],
		"primary": [0.54, 0.46, 0.34],
		"secondary": [0.24, 0.20, 0.16],
		"accent": [0.78, 0.62, 0.32]
	},
	"innkeeper": {
		"archetype": "innkeeper",
		"build": "round",
		"head": "round",
		"hair": "sideburns",
		"hat": "merchant_cap",
		"outfit": "merchant_robe",
		"prop": "abacus",
		"motif": "coin",
		"primary": [0.62, 0.36, 0.20],
		"secondary": [0.84, 0.68, 0.36],
		"accent": [0.96, 0.78, 0.34]
	},
	"waiter": {
		"archetype": "waiter",
		"build": "slim",
		"head": "round",
		"hair": "short",
		"hat": "cloth_cap",
		"outfit": "work_apron",
		"prop": "towel",
		"motif": "none",
		"primary": [0.44, 0.38, 0.28],
		"secondary": [0.86, 0.80, 0.64],
		"accent": [0.76, 0.58, 0.30]
	},
	"tofu_seller": {
		"archetype": "tofu_seller",
		"build": "graceful",
		"head": "soft",
		"hair": "long_tail",
		"hat": "none",
		"outfit": "plain_hanfu",
		"prop": "basket",
		"motif": "water",
		"primary": [0.78, 0.82, 0.72],
		"secondary": [0.45, 0.64, 0.58],
		"accent": [0.92, 0.88, 0.70]
	},
	"scholar": {
		"archetype": "scholar",
		"build": "thin",
		"head": "long",
		"hair": "beard",
		"hat": "scholar_hat",
		"outfit": "scholar_robe",
		"prop": "scroll",
		"motif": "book",
		"primary": [0.40, 0.48, 0.50],
		"secondary": [0.82, 0.78, 0.64],
		"accent": [0.62, 0.50, 0.28]
	},
	"constable": {
		"archetype": "constable",
		"build": "strong",
		"head": "square",
		"hair": "short",
		"hat": "constable_hat",
		"outfit": "official_uniform",
		"prop": "dao",
		"motif": "badge",
		"primary": [0.18, 0.28, 0.38],
		"secondary": [0.12, 0.12, 0.14],
		"accent": [0.78, 0.32, 0.22]
	},
	"elder": {
		"archetype": "elder",
		"build": "aged",
		"head": "aged",
		"hair": "white_beard",
		"hat": "soft_cap",
		"outfit": "elder_robe",
		"prop": "staff",
		"motif": "none",
		"primary": [0.45, 0.42, 0.30],
		"secondary": [0.70, 0.64, 0.48],
		"accent": [0.58, 0.48, 0.28]
	},
	"monk": {
		"archetype": "monk",
		"build": "solid",
		"head": "round",
		"hair": "bald",
		"hat": "monk_dots",
		"outfit": "monk_robe",
		"prop": "beads",
		"motif": "lotus",
		"primary": [0.72, 0.42, 0.20],
		"secondary": [0.52, 0.24, 0.12],
		"accent": [0.86, 0.70, 0.38]
	},
	"blacksmith": {
		"archetype": "blacksmith",
		"build": "broad",
		"head": "square",
		"hair": "headband",
		"hat": "headband",
		"outfit": "smith_apron",
		"prop": "hammer",
		"motif": "spark",
		"primary": [0.36, 0.28, 0.22],
		"secondary": [0.18, 0.16, 0.15],
		"accent": [0.84, 0.42, 0.18]
	},
	"wandering_hero": {
		"archetype": "wandering_hero",
		"build": "heroic",
		"head": "sharp",
		"hair": "high_topknot",
		"hat": "none",
		"outfit": "hero_robe",
		"prop": "sword",
		"motif": "wind",
		"primary": [0.28, 0.34, 0.42],
		"secondary": [0.12, 0.14, 0.18],
		"accent": [0.86, 0.72, 0.42]
	},
	"bagua_master": {
		"archetype": "bagua_master",
		"build": "master",
		"head": "square",
		"hair": "beard",
		"hat": "sect_crown",
		"outfit": "sect_robe",
		"prop": "blade",
		"motif": "bagua",
		"primary": [0.44, 0.43, 0.38],
		"secondary": [0.18, 0.17, 0.16],
		"accent": [0.82, 0.68, 0.38]
	},
	"flower_master": {
		"archetype": "flower_master",
		"build": "graceful",
		"head": "soft",
		"hair": "long_tail",
		"hat": "flower_pin",
		"outfit": "flowing_hanfu",
		"prop": "fan",
		"motif": "flower",
		"primary": [0.76, 0.40, 0.52],
		"secondary": [0.92, 0.72, 0.78],
		"accent": [0.98, 0.82, 0.48]
	},
	"taiji_master": {
		"archetype": "taiji_master",
		"build": "thin",
		"head": "long",
		"hair": "white_beard",
		"hat": "daoist_crown",
		"outfit": "daoist_robe",
		"prop": "whisk",
		"motif": "taiji",
		"primary": [0.78, 0.78, 0.72],
		"secondary": [0.20, 0.20, 0.20],
		"accent": [0.62, 0.68, 0.74]
	},
	"xueshan_master": {
		"archetype": "xueshan_master",
		"build": "strong",
		"head": "sharp",
		"hair": "hood",
		"hat": "snow_hood",
		"outfit": "fur_robe",
		"prop": "sword",
		"motif": "snow",
		"primary": [0.72, 0.82, 0.90],
		"secondary": [0.36, 0.46, 0.60],
		"accent": [0.94, 0.96, 0.98]
	},
	"town_trader": {
		"archetype": "town_trader",
		"build": "round",
		"head": "round",
		"hair": "sideburns",
		"hat": "merchant_cap",
		"outfit": "merchant_robe",
		"prop": "abacus",
		"motif": "coin",
		"primary": [0.48, 0.34, 0.24],
		"secondary": [0.68, 0.55, 0.34],
		"accent": [0.90, 0.70, 0.32]
	},
	"cook": {
		"archetype": "cook",
		"build": "strong",
		"head": "round",
		"hair": "short",
		"hat": "cloth_cap",
		"outfit": "work_apron",
		"prop": "club",
		"motif": "none",
		"primary": [0.54, 0.36, 0.24],
		"secondary": [0.88, 0.82, 0.64],
		"accent": [0.72, 0.44, 0.20]
	},
	"butcher": {
		"archetype": "butcher",
		"build": "broad",
		"head": "square",
		"hair": "headband",
		"hat": "headband",
		"outfit": "leather",
		"prop": "dao",
		"motif": "scar",
		"primary": [0.42, 0.22, 0.16],
		"secondary": [0.18, 0.14, 0.12],
		"accent": [0.82, 0.32, 0.20]
	},
	"flower_seller": {
		"archetype": "flower_seller",
		"build": "graceful",
		"head": "soft",
		"hair": "long_tail",
		"hat": "flower_pin",
		"outfit": "plain_hanfu",
		"prop": "basket",
		"motif": "flower",
		"primary": [0.72, 0.62, 0.70],
		"secondary": [0.45, 0.56, 0.48],
		"accent": [0.94, 0.68, 0.76]
	},
	"doctor": {
		"archetype": "doctor",
		"build": "thin",
		"head": "long",
		"hair": "beard",
		"hat": "scholar_hat",
		"outfit": "scholar_robe",
		"prop": "scroll",
		"motif": "lotus",
		"primary": [0.50, 0.58, 0.50],
		"secondary": [0.84, 0.80, 0.62],
		"accent": [0.58, 0.68, 0.42]
	},
	"poison_master": {
		"archetype": "poison_master",
		"build": "slim",
		"head": "sharp",
		"hair": "long_tail",
		"hat": "face_mask",
		"outfit": "night_suit",
		"prop": "dagger",
		"motif": "shadow",
		"primary": [0.10, 0.16, 0.12],
		"secondary": [0.18, 0.36, 0.22],
		"accent": [0.58, 0.82, 0.34]
	},
	"tailor": {
		"archetype": "tailor",
		"build": "slim",
		"head": "oval",
		"hair": "short",
		"hat": "soft_cap",
		"outfit": "work_apron",
		"prop": "scroll",
		"motif": "none",
		"primary": [0.50, 0.44, 0.58],
		"secondary": [0.76, 0.70, 0.62],
		"accent": [0.70, 0.58, 0.34]
	},
	"town_guard": {
		"archetype": "town_guard",
		"build": "strong",
		"head": "square",
		"hair": "short",
		"hat": "constable_hat",
		"outfit": "official_uniform",
		"prop": "dao",
		"motif": "badge",
		"primary": [0.16, 0.25, 0.33],
		"secondary": [0.10, 0.11, 0.13],
		"accent": [0.76, 0.30, 0.20]
	},
	"town_elder": {
		"archetype": "town_elder",
		"build": "aged",
		"head": "aged",
		"hair": "white_beard",
		"hat": "soft_cap",
		"outfit": "elder_robe",
		"prop": "staff",
		"motif": "none",
		"primary": [0.48, 0.43, 0.34],
		"secondary": [0.70, 0.62, 0.46],
		"accent": [0.60, 0.48, 0.28]
	},
	"noble": {
		"archetype": "noble",
		"build": "thin",
		"head": "long",
		"hair": "topknot",
		"hat": "scholar_hat",
		"outfit": "scholar_robe",
		"prop": "fan",
		"motif": "coin",
		"primary": [0.56, 0.46, 0.62],
		"secondary": [0.30, 0.26, 0.36],
		"accent": [0.88, 0.70, 0.34]
	},
	"child": {
		"archetype": "child",
		"build": "slim",
		"head": "round",
		"hair": "short",
		"hat": "cloth_cap",
		"outfit": "plain_hanfu",
		"prop": "none",
		"motif": "none",
		"primary": [0.58, 0.64, 0.52],
		"secondary": [0.32, 0.40, 0.32],
		"accent": [0.92, 0.68, 0.34]
	},
	"wanderer": {
		"archetype": "wanderer",
		"build": "standard",
		"head": "oval",
		"hair": "topknot",
		"hat": "none",
		"outfit": "plain_hanfu",
		"prop": "staff",
		"motif": "wind",
		"primary": [0.42, 0.46, 0.40],
		"secondary": [0.24, 0.26, 0.24],
		"accent": [0.72, 0.62, 0.38]
	},
	"swordsman_poet": {
		"archetype": "swordsman_poet",
		"build": "heroic",
		"head": "sharp",
		"hair": "high_topknot",
		"hat": "none",
		"outfit": "hero_robe",
		"prop": "sword",
		"motif": "wind",
		"primary": [0.42, 0.48, 0.62],
		"secondary": [0.12, 0.14, 0.18],
		"accent": [0.90, 0.78, 0.48]
	},
	"bagua_disciple": {
		"archetype": "bagua_disciple",
		"build": "strong",
		"head": "square",
		"hair": "topknot",
		"hat": "sect_crown",
		"outfit": "sect_robe",
		"prop": "blade",
		"motif": "bagua",
		"primary": [0.38, 0.37, 0.34],
		"secondary": [0.16, 0.15, 0.14],
		"accent": [0.76, 0.62, 0.34]
	},
	"flower_disciple": {
		"archetype": "flower_disciple",
		"build": "graceful",
		"head": "soft",
		"hair": "long_tail",
		"hat": "flower_pin",
		"outfit": "flowing_hanfu",
		"prop": "fan",
		"motif": "flower",
		"primary": [0.68, 0.42, 0.56],
		"secondary": [0.86, 0.66, 0.74],
		"accent": [0.96, 0.78, 0.46]
	},
	"honglian_master": {
		"archetype": "honglian_master",
		"build": "master",
		"head": "square",
		"hair": "high_topknot",
		"hat": "dark_crown",
		"outfit": "sect_robe",
		"prop": "great_blade",
		"motif": "lotus",
		"primary": [0.56, 0.08, 0.08],
		"secondary": [0.16, 0.08, 0.06],
		"accent": [0.96, 0.58, 0.24]
	},
	"honglian_disciple": {
		"archetype": "honglian_disciple",
		"build": "strong",
		"head": "rough",
		"hair": "headband",
		"hat": "headband",
		"outfit": "sect_robe",
		"prop": "club",
		"motif": "lotus",
		"primary": [0.52, 0.12, 0.10],
		"secondary": [0.22, 0.10, 0.08],
		"accent": [0.90, 0.50, 0.22]
	},
	"naja_master": {
		"archetype": "naja_master",
		"build": "slim",
		"head": "sharp",
		"hair": "masked",
		"hat": "face_mask",
		"outfit": "night_suit",
		"prop": "dagger",
		"motif": "shadow",
		"primary": [0.08, 0.10, 0.10],
		"secondary": [0.12, 0.26, 0.18],
		"accent": [0.50, 0.78, 0.42]
	},
	"naja_disciple": {
		"archetype": "naja_disciple",
		"build": "slim",
		"head": "sharp",
		"hair": "masked",
		"hat": "face_mask",
		"outfit": "night_suit",
		"prop": "dagger",
		"motif": "shadow",
		"primary": [0.10, 0.12, 0.12],
		"secondary": [0.16, 0.30, 0.20],
		"accent": [0.48, 0.68, 0.36]
	},
	"taiji_disciple": {
		"archetype": "taiji_disciple",
		"build": "thin",
		"head": "long",
		"hair": "topknot",
		"hat": "daoist_crown",
		"outfit": "daoist_robe",
		"prop": "whisk",
		"motif": "taiji",
		"primary": [0.70, 0.70, 0.66],
		"secondary": [0.18, 0.18, 0.18],
		"accent": [0.58, 0.64, 0.70]
	},
	"xueshan_disciple": {
		"archetype": "xueshan_disciple",
		"build": "strong",
		"head": "sharp",
		"hair": "hood",
		"hat": "snow_hood",
		"outfit": "fur_robe",
		"prop": "sword",
		"motif": "snow",
		"primary": [0.64, 0.76, 0.86],
		"secondary": [0.32, 0.44, 0.58],
		"accent": [0.92, 0.96, 1.0]
	},
	"thug": {
		"archetype": "thug",
		"build": "rough",
		"head": "square",
		"hair": "messy",
		"hat": "none",
		"outfit": "ragged",
		"prop": "club",
		"motif": "scar",
		"primary": [0.44, 0.18, 0.14],
		"secondary": [0.16, 0.12, 0.10],
		"accent": [0.72, 0.30, 0.18]
	},
	"bandit": {
		"archetype": "bandit",
		"build": "broad",
		"head": "rough",
		"hair": "messy",
		"hat": "bandit_wrap",
		"outfit": "leather",
		"prop": "dao",
		"motif": "scar",
		"primary": [0.36, 0.16, 0.12],
		"secondary": [0.12, 0.10, 0.08],
		"accent": [0.78, 0.26, 0.16]
	},
	"assassin": {
		"archetype": "assassin",
		"build": "slim",
		"head": "sharp",
		"hair": "masked",
		"hat": "face_mask",
		"outfit": "night_suit",
		"prop": "dagger",
		"motif": "shadow",
		"primary": [0.08, 0.08, 0.10],
		"secondary": [0.38, 0.08, 0.10],
		"accent": [0.82, 0.28, 0.22]
	},
	"boss": {
		"archetype": "boss",
		"build": "boss",
		"head": "sharp",
		"hair": "wild",
		"hat": "dark_crown",
		"outfit": "dark_armor",
		"prop": "great_blade",
		"motif": "dragon",
		"primary": [0.12, 0.10, 0.12],
		"secondary": [0.48, 0.08, 0.08],
		"accent": [0.95, 0.62, 0.24]
	}
}

const NPC_SPRITE_FALLBACK_BY_PRESET := {
	"default": "res://assets/characters/reference_map_sprites/wanderer_ref.png",
	"innkeeper": "res://assets/characters/reference_map_sprites/innkeeper_ref.png",
	"waiter": "res://assets/characters/reference_map_sprites/waiter_ref.png",
	"tofu_seller": "res://assets/characters/reference_map_sprites/tofu_seller_ref.png",
	"scholar": "res://assets/characters/reference_map_sprites/scholar_ref.png",
	"constable": "res://assets/characters/reference_map_sprites/constable_ref.png",
	"elder": "res://assets/characters/reference_map_sprites/elder_ref.png",
	"monk": "res://assets/characters/reference_map_sprites/monk_ref.png",
	"blacksmith": "res://assets/characters/reference_map_sprites/blacksmith_ref.png",
	"wandering_hero": "res://assets/characters/reference_map_sprites/xiaoyao_hero_ref.png",
	"bagua_master": "res://assets/characters/reference_map_sprites/bagua_grandmaster_ref.png",
	"flower_master": "res://assets/characters/reference_map_sprites/flower_master_ref.png",
	"taiji_master": "res://assets/characters/reference_map_sprites/taiji_master_ref.png",
	"xueshan_master": "res://assets/characters/reference_map_sprites/xueshan_master_ref.png",
	"town_trader": "res://assets/characters/reference_map_sprites/tofu_seller_ref.png",
	"cook": "res://assets/characters/reference_map_sprites/tofu_seller_ref.png",
	"butcher": "res://assets/characters/reference_map_sprites/bandit_axe_ref.png",
	"flower_seller": "res://assets/characters/reference_map_sprites/taiji_herb_ref.png",
	"doctor": "res://assets/characters/reference_map_sprites/scholar_ref.png",
	"poison_master": "res://assets/characters/reference_map_sprites/naja_lady_ref.png",
	"tailor": "res://assets/characters/reference_map_sprites/scholar_ref.png",
	"town_guard": "res://assets/characters/reference_map_sprites/constable_ref.png",
	"town_elder": "res://assets/characters/reference_map_sprites/elder_ref.png",
	"noble": "res://assets/characters/reference_map_sprites/scholar_ref.png",
	"child": "res://assets/characters/reference_map_sprites/taiji_herb_ref.png",
	"wanderer": "res://assets/characters/reference_map_sprites/wanderer_ref.png",
	"swordsman_poet": "res://assets/characters/reference_map_sprites/xiaoyao_hero_ref.png",
	"bagua_disciple": "res://assets/characters/reference_map_sprites/bagua_blade_ref.png",
	"flower_disciple": "res://assets/characters/reference_map_sprites/flower_swordswoman_ref.png",
	"honglian_master": "res://assets/characters/reference_map_sprites/honglian_master_ref.png",
	"honglian_disciple": "res://assets/characters/reference_map_sprites/honglian_staff_ref.png",
	"naja_master": "res://assets/characters/reference_map_sprites/naja_assassin_ref.png",
	"naja_disciple": "res://assets/characters/reference_map_sprites/naja_hat_ref.png",
	"taiji_disciple": "res://assets/characters/reference_map_sprites/taiji_disciple_ref.png",
	"xueshan_disciple": "res://assets/characters/reference_map_sprites/xueshan_blade_ref.png",
	"thug": "res://assets/characters/reference_map_sprites/bandit_ref.png",
	"bandit": "res://assets/characters/reference_map_sprites/bandit_ref.png",
	"assassin": "res://assets/characters/reference_map_sprites/assassin_ref.png",
	"boss": "res://assets/characters/reference_map_sprites/boss_ref.png"
}

const NPC_PORTRAIT_FALLBACK_BY_PRESET := {
	"default": "res://assets/characters/npc/portraits/portrait_016.png",
	"innkeeper": "res://assets/characters/npc/portraits/portrait_047.png",
	"waiter": "res://assets/characters/npc/portraits/portrait_035.png",
	"tofu_seller": "res://assets/characters/npc/portraits/portrait_001.png",
	"scholar": "res://assets/characters/npc/portraits/portrait_031.png",
	"constable": "res://assets/characters/npc/portraits/portrait_003.png",
	"elder": "res://assets/characters/npc/portraits/portrait_006.png",
	"monk": "res://assets/characters/npc/portraits/portrait_012.png",
	"blacksmith": "res://assets/characters/npc/portraits/portrait_200.png",
	"wandering_hero": "res://assets/characters/npc/portraits/portrait_007.png",
	"bagua_master": "res://assets/characters/npc/portraits/portrait_048.png",
	"flower_master": "res://assets/characters/npc/portraits_v2/hua_ruyu.png",
	"taiji_master": "res://assets/characters/npc/portraits_v2/taiji_zhenren.png",
	"xueshan_master": "res://assets/characters/npc/portraits_v2/bingpo.png",
	"town_trader": "res://assets/characters/npc/portraits/portrait_027.png",
	"cook": "res://assets/characters/npc/portraits/portrait_005.png",
	"butcher": "res://assets/characters/npc/portraits/portrait_034.png",
	"flower_seller": "res://assets/characters/npc/portraits/portrait_009.png",
	"doctor": "res://assets/characters/npc/portraits/portrait_026.png",
	"poison_master": "res://assets/characters/npc/portraits/portrait_019.png",
	"tailor": "res://assets/characters/npc/portraits/portrait_029.png",
	"town_guard": "res://assets/characters/npc/portraits/portrait_033.png",
	"town_elder": "res://assets/characters/npc/portraits/portrait_015.png",
	"noble": "res://assets/characters/npc/portraits/portrait_013.png",
	"child": "res://assets/characters/npc/portraits/portrait_002.png",
	"wanderer": "res://assets/characters/npc/portraits/portrait_017.png",
	"swordsman_poet": "res://assets/characters/npc/portraits/portrait_032.png",
	"bagua_disciple": "res://assets/characters/npc/portraits/portrait_043.png",
	"flower_disciple": "res://assets/characters/npc/portraits/portrait_053.png",
	"honglian_master": "res://assets/characters/npc/portraits_v2/liehuo.png",
	"honglian_disciple": "res://assets/characters/npc/portraits/portrait_075.png",
	"naja_master": "res://assets/characters/npc/portraits_v2/shewang.png",
	"naja_disciple": "res://assets/characters/npc/portraits/portrait_080.png",
	"taiji_disciple": "res://assets/characters/npc/portraits/portrait_096.png",
	"xueshan_disciple": "res://assets/characters/npc/portraits/portrait_108.png",
	"thug": "res://assets/characters/npc/portraits/portrait_021.png",
	"bandit": "res://assets/characters/npc/portraits/portrait_024.png",
	"assassin": "res://assets/characters/npc/portraits/portrait_004.png",
	"boss": "res://assets/characters/npc/portraits/portrait_120.png"
}

var npcs: Array = []
var items: Dictionary = {}
var quests: Dictionary = {}
var npc_sprite_assets: Dictionary = {}
var npc_portrait_assets: Dictionary = {}
var item_icon_assets: Dictionary = {}
var skill_icon_assets: Dictionary = {}
var scene_background_assets: Dictionary = {}
var stage_layer_assets: Dictionary = {}
var shop_interior_assets: Dictionary = {}
var combat_stage_assets: Dictionary = {}
var combat_actor_frames: Dictionary = {}
var region_shop_assets: Dictionary = {}
var region_point_assets: Dictionary = {}
var region_market_assets: Dictionary = {}
var texture_cache: Dictionary = {}
var regions: Dictionary = {}
var region_order: Array[String] = []
var story_chapters: Dictionary = {}
var story_chapter_order: Array[String] = []
# 运行时对话表：以 DIALOGUES 常量为兜底，再用 data/dialogues.json 覆盖（人工/Agent 扩写以 JSON 为准）
var dialogues: Dictionary = {}

const STAGE_LAYER_FALLBACK_BY_TYPE := {
	"city": "luoyang",
	"town": "qinghe",
	"sect": "flower_sect",
	"wild": "beiling_mtn"
}
const STAGE_LAYER_FALLBACK_BY_TERRAIN := {
	"water_city": "linan",
	"river_city": "linan",
	"water_town": "linan",
	"waterway": "linan",
	"canal": "linan",
	"river": "linan",
	"river_valley": "linan",
	"ford": "linan",
	"lake": "linan",
	"tide": "linan",
	"marsh": "linan",
	"weir": "linan",
	"bamboo": "bashu_bamboo",
	"forest": "bashu_bamboo",
	"flower_forest": "flower_sect",
	"garden": "flower_sect",
	"mountain": "beiling_mtn",
	"gorge": "beiling_mtn",
	"cliff": "beiling_mtn",
	"pass": "beiling_mtn",
	"valley": "beiling_mtn",
	"plateau": "beiling_mtn",
	"snow_sect": "beiling_mtn",
	"city": "luoyang",
	"plain_city": "luoyang",
	"starter_town": "qinghe",
	"town": "qinghe",
	"plain": "qinghe",
	"field": "qinghe",
	"mound": "qinghe",
	"bath": "qinghe",
	"spring": "qinghe",
	"sect": "flower_sect",
	"daoist_sect": "flower_sect",
	"shadow_sect": "flower_sect",
	"lake_palace": "linan"
}

func _ready() -> void:
	load_database()

func load_database() -> void:
	var npc_file := FileAccess.open("res://data/npcs.json", FileAccess.READ)
	if npc_file == null:
		npcs = _fallback_npcs()
	else:
		var parsed: Variant = JSON.parse_string(npc_file.get_as_text())
		if typeof(parsed) == TYPE_ARRAY:
			npcs = parsed
		else:
			npcs = _fallback_npcs()
	_load_items()
	_load_quests()
	_load_npc_sprite_assets()
	_load_npc_portrait_assets()
	_load_item_icon_assets()
	_load_skill_icon_assets()
	_load_scene_background_assets()
	_load_stage_layer_assets()
	_load_shop_interior_assets()
	_load_combat_stage_assets()
	_load_combat_actor_frames()
	_load_region_shop_assets()
	_load_region_point_assets()
	_load_region_market_assets()
	_load_regions()
	_load_story_chapters()
	_load_dialogues()

func _load_dialogues() -> void:
	dialogues = DIALOGUES.duplicate(true)
	var file := FileAccess.open("res://data/dialogues.json", FileAccess.READ)
	if file == null:
		return
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	for npc_name in parsed.keys():
		var lines: Variant = parsed[npc_name]
		if typeof(lines) == TYPE_ARRAY and not lines.is_empty():
			dialogues[str(npc_name)] = lines

func _load_items() -> void:
	items.clear()
	var file := FileAccess.open("res://data/items.json", FileAccess.READ)
	if file == null:
		return
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if typeof(parsed) == TYPE_ARRAY:
		for item in parsed:
			items[str(item.get("id", ""))] = item

func _load_quests() -> void:
	quests.clear()
	var file := FileAccess.open("res://data/quests.json", FileAccess.READ)
	if file == null:
		return
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if typeof(parsed) == TYPE_ARRAY:
		for quest in parsed:
			quests[str(quest.get("id", ""))] = quest

func _load_npc_sprite_assets() -> void:
	npc_sprite_assets.clear()
	var file := FileAccess.open("res://data/npc_sprite_assets.json", FileAccess.READ)
	if file == null:
		return
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	for npc_name in parsed.keys():
		npc_sprite_assets[str(npc_name)] = str(parsed[npc_name])

func _load_npc_portrait_assets() -> void:
	npc_portrait_assets.clear()
	_load_asset_mapping("res://data/npc_portrait_assets.json", npc_portrait_assets)

func _load_item_icon_assets() -> void:
	item_icon_assets.clear()
	_load_asset_mapping("res://data/item_icon_assets.json", item_icon_assets)

func _load_skill_icon_assets() -> void:
	skill_icon_assets.clear()
	_load_asset_mapping("res://data/skill_icon_assets.json", skill_icon_assets)

func _load_scene_background_assets() -> void:
	scene_background_assets.clear()
	_load_asset_mapping("res://data/scene_background_assets.json", scene_background_assets)

func _load_stage_layer_assets() -> void:
	stage_layer_assets.clear()
	var file := FileAccess.open("res://data/stage_layer_assets.json", FileAccess.READ)
	if file == null:
		return
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	for region_id in parsed.keys():
		var entry: Variant = parsed[region_id]
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var layers := {}
		for layer_name in entry.keys():
			layers[str(layer_name)] = str(entry[layer_name])
		stage_layer_assets[str(region_id)] = layers

func _load_shop_interior_assets() -> void:
	shop_interior_assets.clear()
	_load_asset_mapping("res://data/shop_interior_assets.json", shop_interior_assets)

func _load_combat_stage_assets() -> void:
	combat_stage_assets.clear()
	var file := FileAccess.open("res://data/combat_stage_assets.json", FileAccess.READ)
	if file == null:
		return
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	for region_id in parsed.keys():
		var entry: Variant = parsed[region_id]
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var layers := {}
		for layer_name in entry.keys():
			layers[str(layer_name)] = str(entry[layer_name])
		combat_stage_assets[str(region_id)] = layers

func _load_combat_actor_frames() -> void:
	combat_actor_frames.clear()
	var file := FileAccess.open("res://data/combat_actor_frames.json", FileAccess.READ)
	if file == null:
		return
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	for actor_key in parsed.keys():
		var entry: Variant = parsed[actor_key]
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var actions := {}
		for action_name in entry.keys():
			var frames: Variant = entry[action_name]
			if typeof(frames) != TYPE_ARRAY:
				continue
			var normalized: Array[String] = []
			for frame_path in frames:
				normalized.append(str(frame_path))
			actions[str(action_name)] = normalized
		combat_actor_frames[str(actor_key)] = actions

func _load_region_shop_assets() -> void:
	region_shop_assets.clear()
	var file := FileAccess.open("res://data/region_shops.json", FileAccess.READ)
	if file == null:
		return
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	for key in parsed.keys():
		var entry: Variant = parsed[key]
		if str(key) == "_defaults":
			if typeof(entry) == TYPE_DICTIONARY:
				var defaults := {}
				for region_type in entry.keys():
					defaults[str(region_type)] = _string_array(entry[region_type])
				region_shop_assets["_defaults"] = defaults
			continue
		region_shop_assets[str(key)] = _string_array(entry)

func _load_region_point_assets() -> void:
	region_point_assets.clear()
	var file := FileAccess.open("res://data/region_points.json", FileAccess.READ)
	if file == null:
		return
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	for region_id in parsed.keys():
		var entry: Variant = parsed[region_id]
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var normalized := {}
		for point_type in ["landmarks", "resources"]:
			normalized[point_type] = _dictionary_array(entry.get(point_type, []))
		region_point_assets[str(region_id)] = normalized

func _load_region_market_assets() -> void:
	region_market_assets.clear()
	var file := FileAccess.open("res://data/region_market_modifiers.json", FileAccess.READ)
	if file == null:
		return
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	for key in parsed.keys():
		var entry: Variant = parsed[key]
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		if str(key) == "_defaults":
			var defaults := {}
			for region_type in entry.keys():
				var default_entry: Variant = entry[region_type]
				if typeof(default_entry) == TYPE_DICTIONARY:
					defaults[str(region_type)] = _normalize_market_entry(default_entry as Dictionary)
			region_market_assets["_defaults"] = defaults
		else:
			region_market_assets[str(key)] = _normalize_market_entry(entry as Dictionary)

func _normalize_market_entry(entry: Dictionary) -> Dictionary:
	var normalized := {}
	if entry.has("label"):
		normalized["label"] = str(entry.get("label", ""))
	if entry.has("buy_factor"):
		normalized["buy_factor"] = float(entry.get("buy_factor", 1.0))
	if entry.has("sell_factor"):
		normalized["sell_factor"] = float(entry.get("sell_factor", 1.0))
	normalized["shop_factors"] = _float_dictionary(entry.get("shop_factors", {}))
	normalized["item_factors"] = _float_dictionary(entry.get("item_factors", {}))
	return normalized

func _float_dictionary(value) -> Dictionary:
	var result := {}
	if typeof(value) != TYPE_DICTIONARY:
		return result
	for key in value.keys():
		result[str(key)] = float(value[key])
	return result

func _dictionary_array(value) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if typeof(value) != TYPE_ARRAY:
		return result
	for item in value:
		if typeof(item) == TYPE_DICTIONARY:
			result.append((item as Dictionary).duplicate(true))
	return result

func _string_array(value) -> Array[String]:
	var result: Array[String] = []
	if typeof(value) != TYPE_ARRAY:
		return result
	for item in value:
		result.append(str(item))
	return result

func _load_asset_mapping(path: String, target: Dictionary) -> void:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	for key in parsed.keys():
		target[str(key)] = str(parsed[key])

func _load_regions() -> void:
	regions.clear()
	region_order.clear()
	var file := FileAccess.open("res://data/regions.json", FileAccess.READ)
	if file == null:
		return
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if typeof(parsed) != TYPE_ARRAY:
		return
	for region in parsed:
		if typeof(region) != TYPE_DICTIONARY:
			continue
		var region_id := str(region.get("id", ""))
		if region_id.is_empty():
			continue
		regions[region_id] = region
		region_order.append(region_id)

func get_npcs() -> Array:
	return npcs

func build_region_encounter_enemy(region: Dictionary) -> Dictionary:
	var region_id := str(region.get("id", "wild"))
	var danger := int(region.get("danger", 1))
	var terrain := str(region.get("terrain", ""))
	var candidates: Array = []

	# 根据地形和危险等级选择敌人
	if terrain.contains("snow") or terrain.contains("mountain") or terrain.contains("cliff") or terrain.contains("gorge") or terrain.contains("plateau"):
		candidates = ["土匪甲", "雪豹"] if danger <= 3 else ["土匪头目", "独角大盗", "魔化和尚"]
	elif terrain.contains("forest") or terrain.contains("bamboo") or terrain.contains("marsh"):
		candidates = ["流氓头", "采花大盗"] if danger <= 3 else ["黑衣大盗", "独角大盗"]
	elif terrain.contains("river") or terrain.contains("lake") or terrain.contains("water") or terrain.contains("ford") or terrain.contains("canal"):
		candidates = ["流氓", "流氓头"] if danger <= 2 else ["采花大盗", "黑衣大盗"]
	elif danger >= 5:
		candidates = ["独角大盗", "黑衣大盗", "魔化和尚"]
	elif danger >= 4:
		candidates = ["独角大盗", "黑衣大盗"]
	elif danger >= 3:
		candidates = ["流氓头", "采花大盗", "土匪头目"]
	else:
		candidates = ["流氓", "土匪甲"]

	var index: int = int(abs(hash(region_id)) % maxi(1, candidates.size()))
	var enemy: Dictionary = get_npc_by_name(candidates[index]).duplicate(true)
	if enemy.is_empty():
		enemy = get_npc_by_name("流氓").duplicate(true)
	if enemy.is_empty():
		return {}
	enemy["encounter"] = true
	enemy["source_region"] = region_id
	enemy["id"] = -100000 - abs(hash(region_id)) % 900000

	# 根据危险等级提升敌人属性
	if danger >= 4:
		if enemy.has("hp"): enemy["hp"] = int(enemy["hp"] * 1.3)
		if enemy.has("attack"): enemy["attack"] = int(enemy["attack"] * 1.25)
		if enemy.has("defense"): enemy["defense"] = int(enemy["defense"] * 1.2)
	elif danger >= 2:
		if enemy.has("hp"): enemy["hp"] = int(enemy["hp"] * 1.15)
		if enemy.has("attack"): enemy["attack"] = int(enemy["attack"] * 1.1)

	return enemy

func get_regions() -> Array:
	var result: Array = []
	for region_id in region_order:
		result.append(regions[region_id])
	return result

func get_region(region_id: String) -> Dictionary:
	return regions.get(region_id, {})

func get_neighbor_regions(region_id: String, max_count: int = 4) -> Array:
	var source: Dictionary = get_region(region_id)
	if source.is_empty():
		return []
	var scored: Array = []
	for candidate in get_regions():
		if typeof(candidate) != TYPE_DICTIONARY:
			continue
		var target: Dictionary = candidate
		if str(target.get("id", "")) == region_id:
			continue
		var score: float = _region_link_score(source, target)
		if score >= 999999.0:
			continue
		scored.append({
			"region": target,
			"score": score
		})
	scored.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a.get("score", 0.0)) < float(b.get("score", 0.0))
	)
	var result: Array = []
	for entry in scored:
		result.append(entry.get("region", {}))
		if result.size() >= max_count:
			break
	return result

func get_region_at_tile(tile: Vector2i) -> Dictionary:
	var best: Dictionary = {}
	var best_priority := -1
	var best_area := 999999
	for region_id in region_order:
		var region: Dictionary = regions[region_id]
		if not _region_contains_tile(region, tile):
			continue
		var priority := _region_priority(str(region.get("type", "wild")))
		var area := _region_area(region)
		if priority > best_priority or (priority == best_priority and area < best_area):
			best = region
			best_priority = priority
			best_area = area
	return best

func _region_contains_tile(region: Dictionary, tile: Vector2i) -> bool:
	var rect_data: Array = region.get("rect", [])
	if rect_data.size() < 4:
		return false
	var x := int(rect_data[0])
	var y := int(rect_data[1])
	var width := int(rect_data[2])
	var height := int(rect_data[3])
	return tile.x >= x and tile.y >= y and tile.x < x + width and tile.y < y + height

func _region_area(region: Dictionary) -> int:
	var rect_data: Array = region.get("rect", [])
	if rect_data.size() < 4:
		return 999999
	return max(1, int(rect_data[2]) * int(rect_data[3]))

func _region_link_score(source: Dictionary, target: Dictionary) -> float:
	var source_id := str(source.get("id", ""))
	var target_id := str(target.get("id", ""))
	var source_parent := str(source.get("parent", ""))
	var target_parent := str(target.get("parent", ""))
	var source_type := str(source.get("type", "wild"))
	var target_type := str(target.get("type", "wild"))
	var same_cluster := source_parent == target_parent and not source_parent.is_empty()
	var parent_link := source_parent == target_id or target_parent == source_id
	var city_spine := source_type == "city" and target_type == "city"
	if not same_cluster and not parent_link and not city_spine:
		return 999999.0
	var distance := _region_center(source).distance_to(_region_center(target))
	var type_weight := 0.0
	match target_type:
		"city":
			type_weight = 0.0
		"town":
			type_weight = 2.0
		"sect":
			type_weight = 3.5
		_:
			type_weight = 5.0
	if parent_link:
		type_weight -= 6.0
	if city_spine:
		type_weight += 24.0
	return maxf(0.0, distance + type_weight)

func _region_center(region: Dictionary) -> Vector2:
	var center_data: Array = region.get("center", [])
	if center_data.size() >= 2:
		return Vector2(float(center_data[0]), float(center_data[1]))
	var rect_data: Array = region.get("rect", [])
	if rect_data.size() >= 4:
		return Vector2(float(rect_data[0]) + float(rect_data[2]) * 0.5, float(rect_data[1]) + float(rect_data[3]) * 0.5)
	return Vector2.ZERO

func _region_priority(region_type: String) -> int:
	match region_type:
		"sect":
			return 50
		"city":
			return 45
		"town":
			return 40
		_:
			return 10

func get_item(item_id: String) -> Dictionary:
	return items.get(item_id, {})

func get_all_items() -> Dictionary:
	return items

func get_quest(quest_id: String) -> Dictionary:
	return quests.get(quest_id, {})

func get_available_quests() -> Array:
	var found: Array = []
	for quest_id in quests.keys():
		found.append(quests[quest_id])
	return found

func get_quests_for_npc(npc_name: String) -> Array:
	var found: Array = []
	for quest_id in quests.keys():
		var quest: Dictionary = quests[quest_id]
		if str(quest.get("giver", "")) == npc_name:
			found.append(quest)
	return found

func get_npc_sprite_path(npc_name: String) -> String:
	var direct_path := str(npc_sprite_assets.get(npc_name, ""))
	if not direct_path.is_empty():
		return direct_path
	var fallback := _fallback_npc_asset_path(npc_name, NPC_SPRITE_FALLBACK_BY_PRESET)
	if not fallback.is_empty():
		return fallback
	var keyword_path := _keyword_npc_sprite_path(npc_name)
	if not keyword_path.is_empty():
		return keyword_path
	# 非登记 NPC（野怪/临时敌人）也给出通用立绘，避免出现纯色色块
	return str(NPC_SPRITE_FALLBACK_BY_PRESET.get("default", ""))

## NPC 头像统一从「立绘头部」裁切。
## assets/characters/npc/portraits/portrait_*.png 是扁平卡通脸（192x192 大色块），
## 和世界里的水彩勾线立绘、以及 portraits_v2 的高精度写实头像都不是一套画风，
## 对话/战斗 HUD 里出现就是玩家说的「人物建模奇怪」。这里改成从同一张立绘裁头，
## 保证「街上长的样子」和「对话框里的样子」是同一张脸。
func get_npc_portrait_texture(npc_name: String) -> Texture2D:
	var sprite_path := get_npc_sprite_path(npc_name)
	var sprite := load_texture(sprite_path, true) if not sprite_path.is_empty() else null
	if sprite == null:
		var legacy := get_npc_portrait_path(npc_name)
		if legacy.is_empty():
			return null
		return load_texture(legacy, true)
	var w := float(sprite.get_width())
	var h := float(sprite.get_height())
	var atlas := AtlasTexture.new()
	atlas.atlas = sprite
	# 水彩立绘是大头比例：头部约在画布上方 40%，宽度约一半居中
	atlas.region = Rect2(w * 0.24, h * 0.02, w * 0.52, h * 0.44)
	return atlas

func get_npc_portrait_path(npc_name: String) -> String:
	var direct_path := str(npc_portrait_assets.get(npc_name, ""))
	if not direct_path.is_empty():
		return direct_path
	var fallback := _fallback_npc_asset_path(npc_name, NPC_PORTRAIT_FALLBACK_BY_PRESET)
	if not fallback.is_empty():
		return fallback
	return str(NPC_PORTRAIT_FALLBACK_BY_PRESET.get("default", ""))

## 未登记在 npcs.json 里的临时敌人（遭遇生成）按名字关键词选立绘，
## 否则会统一落到 default 兜底图，战斗里和玩家画风打架。
const NPC_SPRITE_BY_NAME_KEYWORD := {
	"山贼": "res://assets/characters/reference_map_sprites/bandit_ref.png",
	"土匪": "res://assets/characters/reference_map_sprites/bandit_ref.png",
	"盗匪": "res://assets/characters/reference_map_sprites/bandit_ref.png",
	"流氓": "res://assets/characters/reference_map_sprites/wanderer_ref.png",
	"杀手": "res://assets/characters/reference_map_sprites/assassin_ref.png",
	"刺客": "res://assets/characters/reference_map_sprites/assassin_ref.png",
}

func _keyword_npc_sprite_path(npc_name: String) -> String:
	for key in NPC_SPRITE_BY_NAME_KEYWORD.keys():
		if npc_name.find(str(key)) >= 0:
			return str(NPC_SPRITE_BY_NAME_KEYWORD[key])
	return ""

func _fallback_npc_asset_path(npc_name: String, mapping: Dictionary) -> String:
	var npc := get_npc_by_name(npc_name)
	if npc.is_empty():
		return ""
	var preset_key := _appearance_preset_key(npc)
	return str(mapping.get(preset_key, mapping.get("default", "")))

func get_item_icon_path(item_id: String) -> String:
	return str(item_icon_assets.get(item_id, ""))

func get_skill_icon_path(skill_id: String) -> String:
	return str(skill_icon_assets.get(skill_id, ""))

# 荒野秘境没有专属场景画时按地形借一张最接近的（宁可借景，也不要露出没有底图的空舞台）。
# 主线后段会走到魔教总坛 / 万兽山 / 画中仙境这些地方，之前它们一律没有背景。
const SCENE_BACKGROUND_FALLBACK_BY_TERRAIN := {
	"desert": "longxi_desert",
	"oasis": "longxi_desert",
	"volcanic": "huanghe_valley",
	"ice_cave": "western_plateau",
	"fortress": "tongguan_pass",
	"valley": "shennongjia",
	"mystic": "emei_sacred",
	"mountain": "huashan_cliff",
	"forest": "funiu_mtn",
	"jungle": "shennongjia",
	"cave": "daba_mtn",
	"plain": "dangyang_plain",
}

func get_scene_background_path(region_id: String) -> String:
	var direct := str(scene_background_assets.get(region_id, ""))
	if not direct.is_empty():
		return direct
	var region: Dictionary = get_region(region_id)
	var terrain := str(region.get("terrain", "")).to_lower()
	var borrowed_id := str(SCENE_BACKGROUND_FALLBACK_BY_TERRAIN.get(terrain, ""))
	if not borrowed_id.is_empty():
		return str(scene_background_assets.get(borrowed_id, ""))
	var region_type := str(region.get("type", "")).to_lower()
	if region_type == "sect":
		return str(scene_background_assets.get("taiji_sect", ""))
	return str(scene_background_assets.get("beiling_mtn", ""))

func get_stage_layer_assets(region_id: String) -> Dictionary:
	var source_id := get_stage_layer_source_region_id(region_id)
	var layers: Dictionary = stage_layer_assets.get(source_id, {})
	return layers.duplicate(true)

func get_stage_layer_path(region_id: String, layer_name: String) -> String:
	var source_id := get_stage_layer_source_region_id(region_id)
	var layers: Dictionary = stage_layer_assets.get(source_id, {})
	return str(layers.get(layer_name, ""))

func get_shop_interior_background_path(shop_id: String) -> String:
	return str(shop_interior_assets.get(shop_id, ""))

func get_stage_layer_source_region_id(region_id: String) -> String:
	if stage_layer_assets.has(region_id):
		return region_id
	var region: Dictionary = get_region(region_id)
	var terrain := str(region.get("terrain", "")).to_lower()
	if STAGE_LAYER_FALLBACK_BY_TERRAIN.has(terrain):
		return str(STAGE_LAYER_FALLBACK_BY_TERRAIN[terrain])
	var region_type := str(region.get("type", "wild")).to_lower()
	if STAGE_LAYER_FALLBACK_BY_TYPE.has(region_type):
		return str(STAGE_LAYER_FALLBACK_BY_TYPE[region_type])
	return "beiling_mtn"

func get_combat_stage_assets(region_id: String) -> Dictionary:
	var layers: Dictionary = combat_stage_assets.get(region_id, {})
	return layers.duplicate(true)

func get_combat_stage_layer_path(region_id: String, layer_name: String) -> String:
	var layers: Dictionary = combat_stage_assets.get(region_id, {})
	return str(layers.get(layer_name, ""))

func get_combat_actor_frames(actor_key: String) -> Dictionary:
	var actions: Dictionary = combat_actor_frames.get(actor_key, {})
	return actions.duplicate(true)

func get_region_shop_ids(region: Dictionary) -> Array[String]:
	var region_id := str(region.get("id", ""))
	var region_type := str(region.get("type", "wild"))
	var configured: Variant = region_shop_assets.get(region_id, [])
	if typeof(configured) != TYPE_ARRAY or configured.is_empty():
		var defaults: Dictionary = region_shop_assets.get("_defaults", {})
		configured = defaults.get(region_type, [])
	return _string_array(configured)

func get_region_market(region_id: String) -> Dictionary:
	var region: Dictionary = get_region(region_id)
	var region_type := str(region.get("type", "wild"))
	var defaults: Dictionary = region_market_assets.get("_defaults", {})
	var result := {}
	var default_entry: Variant = defaults.get(region_type, {})
	if typeof(default_entry) == TYPE_DICTIONARY:
		result = _merge_market_entries(result, default_entry as Dictionary)
	var region_entry: Variant = region_market_assets.get(region_id, {})
	if typeof(region_entry) == TYPE_DICTIONARY:
		result = _merge_market_entries(result, region_entry as Dictionary)
	return result

func _merge_market_entries(base: Dictionary, override: Dictionary) -> Dictionary:
	var result := base.duplicate(true)
	for key in ["label", "buy_factor", "sell_factor"]:
		if override.has(key):
			result[key] = override[key]
	for factor_key in ["shop_factors", "item_factors"]:
		var merged: Variant = result.get(factor_key, {})
		if typeof(merged) != TYPE_DICTIONARY:
			merged = {}
		merged = (merged as Dictionary).duplicate(true)
		var next_factors: Variant = override.get(factor_key, {})
		if typeof(next_factors) == TYPE_DICTIONARY:
			for next_key in next_factors.keys():
				merged[str(next_key)] = float(next_factors[next_key])
		result[factor_key] = merged
	return result

func get_region_points(region_id: String, point_type: String) -> Array[Dictionary]:
	var entry: Dictionary = region_point_assets.get(region_id, {})
	var points: Variant = entry.get(point_type, [])
	return _dictionary_array(points)

func get_combat_actor_frame_paths(actor_key: String, action_name: String) -> Array:
	var actions: Dictionary = combat_actor_frames.get(actor_key, {})
	var frames: Array = actions.get(action_name, [])
	return frames.duplicate()

func load_texture(path: String, use_mipmaps: bool = false) -> Texture2D:
	if path.is_empty():
		return null
	var cache_key := "%s#mipmap" % path if use_mipmaps else path
	if texture_cache.has(cache_key):
		return texture_cache[cache_key]
	if ResourceLoader.exists(path):
		var resource := ResourceLoader.load(path)
		if resource is Texture2D:
			texture_cache[cache_key] = resource
			return resource
	var image := Image.new()
	if image.load(path) != OK:
		return null
	if use_mipmaps and not image.has_mipmaps():
		image.generate_mipmaps()
	var texture := ImageTexture.create_from_image(image)
	texture_cache[cache_key] = texture
	return texture

func normalize_faction_id(faction_id: String) -> String:
	var key := faction_id.strip_edges()
	return str(FACTION_ALIASES.get(key, key))

func get_faction_skills(faction_id: String) -> Array:
	return FACTION_SKILLS.get(normalize_faction_id(faction_id), [])

func is_attack_skill(skill_id: String) -> bool:
	return bool(ATTACK_SKILLS.get(skill_id, false))

func get_skill_summary(skill_id: String) -> String:
	if skill_id == "kf_literate":
		return "江湖阅历与任务线索相关。"
	if is_attack_skill(skill_id):
		return "可在战斗中作为招式使用，等级越高伤害越稳定。"
	if skill_id.find("force") >= 0 or skill_id.find("hunyuan") >= 0 or skill_id.find("jiaoyi") >= 0 or skill_id.find("beiming") >= 0 or skill_id.find("xiaowuxiang") >= 0:
		return "内功心法，当前主要提升修炼与调息表现。"
	if skill_id.find("dodge") >= 0 or skill_id.find("youlong") >= 0 or skill_id.find("meihua") >= 0 or skill_id.find("wanliu") >= 0 or skill_id.find("taxue") >= 0 or skill_id.find("wuying") >= 0 or skill_id.find("lingbo") >= 0 or skill_id.find("xiaoyao_you") >= 0:
		return "身法轻功，当前主要用于战斗脱身与后续探索扩展。"
	return "门派武学，后续可扩展为独立招式效果。"

func get_npc_appearance(npc_data: Dictionary) -> Dictionary:
	var preset_key := _appearance_preset_key(npc_data)
	var preset: Dictionary = APPEARANCE_PRESETS.get(preset_key, APPEARANCE_PRESETS["default"]).duplicate(true)
	if npc_data.has("appearance") and typeof(npc_data["appearance"]) == TYPE_DICTIONARY:
		var override: Dictionary = npc_data["appearance"]
		for key in override.keys():
			preset[key] = override[key]
	return preset

func is_master_like_npc(npc_data: Dictionary) -> bool:
	var npc_type := str(npc_data.get("npc_type", "normal"))
	return bool(npc_data.get("is_master", false)) or ["master", "sect_leader", "sect_elder", "sword_master", "hermit"].has(npc_type)

func _appearance_preset_key(npc_data: Dictionary) -> String:
	var npc_name := str(npc_data.get("name", ""))
	match npc_name:
		"平阿四":
			return "innkeeper"
		"店小二":
			return "waiter"
		"阿青":
			return "tofu_seller"
		"老夫子":
			return "scholar"
		"捕快":
			return "constable"
		"村长":
			return "elder"
		"道德和尚":
			return "monk"
		"铁匠":
			return "blacksmith"
		"大侠":
			return "wandering_hero"
		"苏梦瑶":
			return "flower_disciple"
		"陈天行":
			return "wandering_hero"
		"赵无极":
			return "constable"
		"玄机子":
			return "bagua_master"
		"花如玉":
			return "flower_master"
		"林婉清":
			return "flower_master"
		"烈火":
			return "honglian_master"
		"蛇王":
			return "naja_master"
		"太极真人":
			return "taiji_master"
		"冰魄":
			return "xueshan_master"
		"逍遥子":
			return "wandering_hero"
		"张铁牛":
			return "wandering_hero"
		"李清风":
			return "swordsman_poet"
		"赵德":
			return "constable"
		"李慕白":
			return "swordsman_poet"
		"王铁山":
			return "blacksmith"
		"周不通":
			return "wanderer"
		"吴连山":
			return "bandit"
		"阎商", "葛朗台", "小商贩":
			return "town_trader"
		"王小二":
			return "town_trader"
		"厨师":
			return "cook"
		"屠夫":
			return "butcher"
		"卖花女", "孙小妹":
			return "flower_seller"
		"平一指":
			return "doctor"
		"何铁手":
			return "poison_master"
		"小裁缝", "何裁缝":
			return "tailor"
		"巡捕", "衙役":
			return "town_guard"
		"老婆婆", "妇人":
			return "town_elder"
		"公子哥":
			return "noble"
		"书童", "小童":
			return "child"
		"何喜", "过路人", "茅十七":
			return "wanderer"
		"李白":
			return "swordsman_poet"
		"韦扬":
			return "bagua_master"
		"清照":
			return "flower_master"
		"于红儒":
			return "honglian_master"
		"钟央":
			return "naja_master"
		"清虚道人":
			return "taiji_master"
		"白瑞德":
			return "xueshan_master"
		"流氓":
			return "thug"
		"流氓头":
			return "bandit"
		"独角大盗", "土匪甲", "土匪头目":
			return "bandit"
		"采花大盗":
			return "assassin"
		"黑衣大盗", "绣花女":
			return "assassin"
		"魔化和尚":
			return "boss"
		"雪豹":
			return "xueshan_disciple"
		"神秘人":
			return "boss"

	var faction_id := normalize_faction_id(str(npc_data.get("faction", "none")))
	if is_master_like_npc(npc_data):
		match faction_id:
			"bagua":
				return "bagua_master"
			"flower":
				return "flower_master"
			"honglian":
				return "honglian_master"
			"naja":
				return "naja_master"
			"taiji":
				return "taiji_master"
			"xueshan":
				return "xueshan_master"
			"xiaoyao":
				return "wandering_hero"
	match faction_id:
		"bagua":
			return "bagua_disciple"
		"flower":
			return "flower_disciple"
		"honglian":
			return "honglian_disciple"
		"naja":
			return "naja_disciple"
		"taiji":
			return "taiji_disciple"
		"xueshan":
			return "xueshan_disciple"
		"xiaoyao":
			return "wandering_hero"
		"court":
			return "town_guard"
		"beggar":
			return "wanderer"
		"bandit":
			return "bandit"
	var npc_type := str(npc_data.get("npc_type", "normal"))
	if npc_type == "enemy":
		return "bandit"
	if npc_type == "trader":
		return "town_trader"
	if npc_type == "guard":
		return "town_guard"
	return "default"

func get_faction_name(faction_id: String) -> String:
	var normalized := normalize_faction_id(faction_id)
	if FACTION_NAMES.has(normalized):
		return str(FACTION_NAMES[normalized])
	return faction_id.strip_edges() if not faction_id.strip_edges().is_empty() else FACTION_NAMES["none"]

func get_faction_color(faction_id: String) -> Color:
	match normalize_faction_id(faction_id):
		"bagua":
			return Color(0.55, 0.52, 0.45)
		"flower":
			return Color(0.86, 0.48, 0.58)
		"honglian":
			return Color(0.82, 0.22, 0.18)
		"naja":
			return Color(0.25, 0.39, 0.29)
		"taiji":
			return Color(0.82, 0.82, 0.78)
		"xueshan":
			return Color(0.62, 0.76, 0.92)
		"xiaoyao":
			return Color(0.50, 0.67, 0.55)
		"court":
			return Color(0.34, 0.48, 0.62)
		"beggar":
			return Color(0.62, 0.48, 0.30)
		"bandit":
			return Color(0.62, 0.28, 0.22)
		_:
			return Color(0.75, 0.65, 0.50)

func get_skill_name(skill_id: String) -> String:
	return str(SKILL_NAMES.get(skill_id, skill_id))

func get_dialogue_lines(npc_name: String) -> Array:
	if dialogues.has(npc_name):
		return dialogues[npc_name]
	var npc := get_npc_by_name(npc_name)
	if npc.is_empty():
		return ["江湖路远，少侠保重。"]
	var faction_id := normalize_faction_id(str(npc.get("faction", "none")))
	var npc_type := str(npc.get("npc_type", "normal"))
	if npc_type == "enemy":
		return ["此路不太平，想过去就凭本事。", "刀剑无眼，少侠可想好了？"]
	if is_master_like_npc(npc):
		return ["%s讲究根基，急不得。" % get_faction_name(faction_id), "若你心志坚定，可以先从入门功夫练起。"]
	if npc_type == "trader":
		return ["小店货色不多，但都是行走江湖用得上的东西。", "出门在外，银两和伤药都别省。"]
	if npc_type == "guard":
		return ["城中规矩不是摆设，江湖人进城也要收起刀锋。", "若有线索牵涉案情，可以来衙门递话。"]
	if faction_id == "court":
		return ["朝廷眼线不只在城门，也在茶铺和渡口。", "江湖事若闹到百姓头上，官府不会袖手。"]
	if faction_id == "beggar":
		return ["丐帮弟子走街串巷，知道的事比酒楼账房还多。", "一碗酒换一句实话，少侠可别亏待了消息。"]
	if faction_id == "bandit":
		return ["山路不是官道，想过就得懂规矩。", "别把我当寻常剪径贼看。"]
	if faction_id != "none":
		return ["我是%s门下弟子，平日负责守山与演武。" % get_faction_name(faction_id), "掌门在正殿，有缘自会指点你。"]
	return ["平安镇虽小，江湖风声却不小。", "多问多看，少侠会少吃些亏。"]

func get_npc_by_name(npc_name: String) -> Dictionary:
	for npc in npcs:
		if str(npc.get("name", "")) == npc_name:
			return npc
	return {}

func _load_story_chapters() -> void:
	story_chapters.clear()
	story_chapter_order.clear()
	var file := FileAccess.open("res://data/story_chapters.json", FileAccess.READ)
	if file == null:
		return
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if typeof(parsed) != TYPE_ARRAY:
		return
	for chapter in parsed:
		if typeof(chapter) != TYPE_DICTIONARY:
			continue
		var chapter_id := str(chapter.get("id", ""))
		if chapter_id.is_empty():
			continue
		story_chapters[chapter_id] = chapter
		story_chapter_order.append(chapter_id)

func get_story_chapter(chapter_id: String) -> Dictionary:
	return story_chapters.get(chapter_id, {})

func get_all_story_chapters() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for cid in story_chapter_order:
		result.append(story_chapters[cid].duplicate(true))
	return result

func get_story_chapter_count() -> int:
	return story_chapter_order.size()

func _fallback_npcs() -> Array:
	return [
		{"id": 47, "name": "平阿四", "npc_type": "trader", "faction": "none", "description": "平安客栈掌柜", "level": 5, "hp": 80, "max_hp": 80, "attack": 10, "defense": 5, "damage": 5, "money": 200, "exp_reward": 30, "pos_x": 22, "pos_y": 22, "has_quests": true},
		{"id": 31, "name": "老夫子", "npc_type": "master", "faction": "none", "description": "私塾先生", "level": 20, "hp": 200, "max_hp": 200, "attack": 5, "defense": 5, "damage": 2, "money": 0, "exp_reward": 100, "pos_x": 28, "pos_y": 19, "is_master": true, "teach_skills": ["kf_literate"]},
		{"id": 21, "name": "流氓", "npc_type": "enemy", "faction": "none", "description": "镇上的小混混", "level": 4, "hp": 60, "max_hp": 60, "attack": 8, "defense": 3, "damage": 5, "money": 30, "exp_reward": 15, "pos_x": 43, "pos_y": 26}
	]
