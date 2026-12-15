// SPDX-License-Identifier: GPL-3.0-or-later
.pragma library

var emojiCategories = [
    {
        id: "smileys",
        icon: "😀",
        label: "Yüzler",
        items: [
            { ch: "😀", k: "gülümse mutlu smile happy" },
            { ch: "😃", k: "gülüş sevinç grin happy" },
            { ch: "😄", k: "kahkaha smile laugh" },
            { ch: "😁", k: "sırıtış diş grin" },
            { ch: "😆", k: "gülmek haha xd laugh" },
            { ch: "😅", k: "ter gülüş sweat nervous" },
            { ch: "🤣", k: "yerlere yatmak rofl lol haha" },
            { ch: "😂", k: "gözyaşı gülmek lol joy tears" },
            { ch: "🙂", k: "hafif gülümse slight smile" },
            { ch: "🙃", k: "ters yüz upside down" },
            { ch: "😉", k: "göz kırp wink" },
            { ch: "😊", k: "utangaç tatlı blush smile" },
            { ch: "😇", k: "melek halo angel" },
            { ch: "🥰", k: "aşık kalpli love hearts" },
            { ch: "😍", k: "kalp göz heart eyes love" },
            { ch: "🤩", k: "yıldız göz star struck wow" },
            { ch: "😘", k: "öpücük kiss love" },
            { ch: "😋", k: "lezzetli yum delicious" },
            { ch: "😜", k: "dil çıkar şaka wink tongue" },
            { ch: "🤪", k: "çılgın zany crazy" },
            { ch: "😎", k: "havalı güneş gözlüğü cool sunglasses" },
            { ch: "🤓", k: "inek gözlük nerd geek" },
            { ch: "🧐", k: "tek gözlük incele monocle" },
            { ch: "🤔", k: "düşün think hmm" },
            { ch: "🤨", k: "şüpheli eyebrow raised" },
            { ch: "😐", k: "ifadesiz nötr neutral" },
            { ch: "😑", k: "bıkkın expressionless" },
            { ch: "😶", k: "sessiz no mouth" },
            { ch: "🙄", k: "göz devir eye roll" },
            { ch: "😏", k: "imâlı sırıtış smirk" },
            { ch: "😒", k: "memnuniyetsiz unamused" },
            { ch: "😌", k: "rahatlamış relieved" },
            { ch: "😔", k: "üzgün dalgın pensive sad" },
            { ch: "😴", k: "uyku zzz sleep" },
            { ch: "🤯", k: "beyin patlama mind blown" },
            { ch: "🥳", k: "parti kutlama party celebrate" },
            { ch: "🥺", k: "yalvaran puppy eyes please" },
            { ch: "😢", k: "ağla üzgün cry sad" },
            { ch: "😭", k: "hüngür ağla sob cry" },
            { ch: "😤", k: "sinirli hmph angry" },
            { ch: "😡", k: "kızgın öfke rage angry" },
            { ch: "🤬", k: "küfür sinir curse angry" },
            { ch: "😱", k: "şok korku scream shock" },
            { ch: "😳", k: "şaşkın utanç flushed" },
            { ch: "🥵", k: "sıcak ter hot" },
            { ch: "🥶", k: "soğuk donmuş cold freezing" },
            { ch: "💀", k: "kurukafa öldüm skull dead" },
            { ch: "🤡", k: "palyaço clown" },
            { ch: "👻", k: "hayalet ghost boo" },
            { ch: "👽", k: "uzaylı alien" },
            { ch: "🤖", k: "robot ai bot" }
        ]
    },
    {
        id: "gestures",
        icon: "👍",
        label: "Jest",
        items: [
            { ch: "👍", k: "beğen tamam thumbs up ok" },
            { ch: "👎", k: "beğenme thumbs down" },
            { ch: "👌", k: "harika ok perfect" },
            { ch: "🤌", k: "şef öpücüğü pinched fingers" },
            { ch: "✌️", k: "zafer barış peace victory" },
            { ch: "🤞", k: "şans dile fingers crossed" },
            { ch: "🤟", k: "seni seviyorum love you" },
            { ch: "🤘", k: "rock metal" },
            { ch: "👋", k: "el salla merhaba wave hi bye" },
            { ch: "👏", k: "alkış tebrik clap bravo" },
            { ch: "🙌", k: "yaşasın raise hands" },
            { ch: "🤝", k: "el sıkış anlaşma handshake" },
            { ch: "🙏", k: "lütfen teşekkür dua pray please thanks" },
            { ch: "💪", k: "güçlü kas muscle strong" },
            { ch: "🫡", k: "selam asker salute" },
            { ch: "🫶", k: "kalp el heart hands" },
            { ch: "👀", k: "gözler bak eyes look" },
            { ch: "🧠", k: "beyin zeka brain" }
        ]
    },
    {
        id: "hearts",
        icon: "❤️",
        label: "Kalp & Efekt",
        items: [
            { ch: "❤️", k: "kırmızı kalp aşk red heart love" },
            { ch: "🧡", k: "turuncu kalp orange heart" },
            { ch: "💛", k: "sarı kalp yellow heart" },
            { ch: "💚", k: "yeşil kalp green heart" },
            { ch: "💙", k: "mavi kalp blue heart" },
            { ch: "💜", k: "mor kalp purple heart" },
            { ch: "🖤", k: "siyah kalp black heart" },
            { ch: "🤍", k: "beyaz kalp white heart" },
            { ch: "💔", k: "kırık kalp broken heart" },
            { ch: "❤️‍🔥", k: "yanan kalp fire heart" },
            { ch: "💯", k: "yüzde yüz tam 100" },
            { ch: "🔥", k: "ateş alev efsane fire lit" },
            { ch: "⚡", k: "şimşek hız lightning bolt" },
            { ch: "✨", k: "parıltı yıldız sparkles" },
            { ch: "🎉", k: "konfeti parti kutlama party" },
            { ch: "🏆", k: "kupa şampiyon trophy win" },
            { ch: "🚀", k: "roket fırlat rocket launch" },
            { ch: "💎", k: "elmas gem diamond" }
        ]
    },
    {
        id: "nature",
        icon: "🐱",
        label: "Doğa",
        items: [
            { ch: "🐶", k: "köpek dog" },
            { ch: "🐱", k: "kedi cat" },
            { ch: "🦊", k: "tilki fox" },
            { ch: "🦁", k: "aslan lion" },
            { ch: "🐼", k: "panda" },
            { ch: "🐸", k: "kurbağa frog" },
            { ch: "🐧", k: "penguen linux penguin" },
            { ch: "🦅", k: "kartal beşiktaş eagle" },
            { ch: "🦋", k: "kelebek butterfly" },
            { ch: "🌸", k: "çiçek bahar blossom" },
            { ch: "🌹", k: "gül rose" },
            { ch: "🌲", k: "çam ağacı tree" },
            { ch: "☀️", k: "güneş sun" },
            { ch: "🌙", k: "ay gece moon" },
            { ch: "⭐", k: "yıldız star" },
            { ch: "🌈", k: "gökkuşağı rainbow" },
            { ch: "☕", k: "kahve çay coffee" },
            { ch: "🍕", k: "pizza yemek" },
            { ch: "🍔", k: "hamburger" },
            { ch: "🍿", k: "patlamış mısır film popcorn" }
        ]
    },
    {
        id: "tech",
        icon: "💻",
        label: "Nesne & Kod",
        items: [
            { ch: "💻", k: "bilgisayar laptop code" },
            { ch: "🖥️", k: "masaüstü ekran desktop" },
            { ch: "⌨️", k: "klavye keyboard" },
            { ch: "🎮", k: "oyun kolu game controller" },
            { ch: "🎧", k: "kulaklık müzik headphones" },
            { ch: "📱", k: "telefon phone" },
            { ch: "🔋", k: "pil batarya battery" },
            { ch: "🔒", k: "kilit güvenlik lock" },
            { ch: "🔑", k: "anahtar key" },
            { ch: "🛠️", k: "tamir ayar tools" },
            { ch: "📌", k: "iğne sabitle pin" },
            { ch: "📝", k: "not yaz memo note" },
            { ch: "📁", k: "klasör folder" },
            { ch: "🐛", k: "böcek hata bug" },
            { ch: "✅", k: "onay tik ok check" },
            { ch: "❌", k: "hata çarpı cross no" },
            { ch: "⚠️", k: "uyarı dikkat warning" },
            { ch: "🇹🇷", k: "türkiye bayrak turkey tr" }
        ]
    }
];

var kaomojiCategories = [
    {
        id: "happy",
        label: "Mutlu",
        items: [
            { ch: "(◕‿◕)", k: "mutlu gülümse happy cute" },
            { ch: "(*^▽^*)", k: "sevinçli happy joy" },
            { ch: "(ﾉ◕ヮ◕)ﾉ*:･ﾟ✧", k: "kutlama sihir sparkle" },
            { ch: "(づ｡◕‿‿◕｡)づ", k: "sarıl hug" },
            { ch: "＼(＾O＾)／", k: "yaşasın hooray" },
            { ch: "(☆▽☆)", k: "hayran yıldız star" },
            { ch: "(｡♥‿♥｡)", k: "aşık kalp love" },
            { ch: "ʕ•ᴥ•ʔ", k: "ayı sevimli bear cute" }
        ]
    },
    {
        id: "classic",
        label: "Klasik & Jest",
        items: [
            { ch: "¯\\_(ツ)_/¯", k: "omuz silk bilmem shrug" },
            { ch: "(⌐■_■)", k: "havalı gözlük cool deal" },
            { ch: "(☞ﾟヮﾟ)☞", k: "işaret sen aynsın point" },
            { ch: "(¬‿¬)", k: "imâlı smirk" },
            { ch: "(°▽°)/", k: "selam el salla wave" },
            { ch: "(•_•) ( •_•)>⌐■-■ (⌐■_■)", k: "csi cool sunglasses" },
            { ch: "d=(´▽｀)=b", k: "beğendim thumbs up" },
            { ch: "(b ᵔ▽ᵔ)b", k: "süper good" }
        ]
    },
    {
        id: "sad",
        label: "Üzgün & Şaşkın",
        items: [
            { ch: "(ಥ﹏ಥ)", k: "ağla üzgün cry sad" },
            { ch: "(╥_╥)", k: "gözyaşı cry" },
            { ch: "(；′⌒`)", k: "üzgün sad" },
            { ch: "(⊙_⊙;)", k: "şaşkın şok shock" },
            { ch: "(o_O)", k: "ne şaşkın what" },
            { ch: "(・・ )?", k: "soru merak question" },
            { ch: "(－‸ლ)", k: "yüzünü kapat facepalm" },
            { ch: "(:3[▓▓]", k: "yatak uyku sleep" }
        ]
    },
    {
        id: "angry",
        label: "Kızgın & Masa",
        items: [
            { ch: "(╯°□°)╯︵ ┻━┻", k: "masa devir sinir table flip" },
            { ch: "┬─┬ノ( º _ ºノ)", k: "masa düzelt calm" },
            { ch: "ಠ_ಠ", k: "dik bakış disapprove" },
            { ch: "(ง'̀-'́)ง", k: "dövüş mücadele fight" },
            { ch: "(╬ಠ益ಠ)", k: "çok kızgın rage" },
            { ch: "(-_-メ)", k: "bıkkın sinir annoyed" },
            { ch: "(>_<)", k: "sıkıntı ah ouch" },
            { ch: "ლ(ಠ益ಠლ)", k: "neden why" }
        ]
    }
];

var symbolCategories = [
    {
        id: "arrows",
        label: "Oklar & İşaret",
        items: [
            { ch: "→", k: "sağ ok right arrow" },
            { ch: "←", k: "sol ok left arrow" },
            { ch: "↑", k: "yukarı ok up arrow" },
            { ch: "↓", k: "aşağı ok down arrow" },
            { ch: "↔", k: "çift ok both" },
            { ch: "↗", k: "kuzeydoğu dış bağlantı" },
            { ch: "⇄", k: "değiştir swap" },
            { ch: "✓", k: "tik onay check" },
            { ch: "✕", k: "çarpı iptal close" },
            { ch: "★", k: "yıldız dolu star" },
            { ch: "☆", k: "yıldız boş star" },
            { ch: "•", k: "madde bullet" },
            { ch: "·", k: "orta nokta middot" },
            { ch: "♥", k: "kalp heart" },
            { ch: "♪", k: "müzik nota music" },
            { ch: "♫", k: "müzik notalar music" }
        ]
    },
    {
        id: "math",
        label: "Matematik & Para",
        items: [
            { ch: "₺", k: "türk lirası tl para" },
            { ch: "€", k: "euro avro" },
            { ch: "$", k: "dolar usd" },
            { ch: "£", k: "sterlin pound" },
            { ch: "₿", k: "bitcoin btc" },
            { ch: "°", k: "derece sıcaklık degree" },
            { ch: "±", k: "artı eksi plus minus" },
            { ch: "×", k: "çarpı multiply" },
            { ch: "÷", k: "bölü divide" },
            { ch: "≈", k: "yaklaşık approx" },
            { ch: "≠", k: "eşit değil not equal" },
            { ch: "≤", k: "küçük eşit" },
            { ch: "≥", k: "büyük eşit" },
            { ch: "∞", k: "sonsuz infinity" },
            { ch: "√", k: "karekök sqrt" },
            { ch: "π", k: "pi" },
            { ch: "Ω", k: "ohm omega" },
            { ch: "Δ", k: "delta" },
            { ch: "©", k: "telif copyright" },
            { ch: "®", k: "tescilli registered" },
            { ch: "™", k: "marka trademark" },
            { ch: "§", k: "madde section" }
        ]
    }
];

var stickerItems = [
    { id: "gg", emoji: "🏆", title: "GG!", accent: "#f0c36d", bg: "#26f0c36d", k: "gg oyun kazandık win trophy" },
    { id: "fire", emoji: "🔥", title: "EFSANE", accent: "#ff9f0a", bg: "#28ff9f0a", k: "ateş efsane fire lit" },
    { id: "love", emoji: "❤️", title: "SEVİYOM", accent: "#ff453a", bg: "#28ff453a", k: "kalp aşk love" },
    { id: "ok", emoji: "👌", title: "TAMAMDIR", accent: "#30d158", bg: "#2630d158", k: "ok tamam süper" },
    { id: "lol", emoji: "🤣", title: "HAHAHA", accent: "#ffd60a", bg: "#26ffd60a", k: "lol haha komik" },
    { id: "cool", emoji: "😎", title: "HAVALI", accent: "#64d2ff", bg: "#2664d2ff", k: "cool havalı" },
    { id: "clap", emoji: "👏", title: "BRAVO", accent: "#30d158", bg: "#2630d158", k: "alkış bravo tebrik" },
    { id: "cry", emoji: "😭", title: "AĞLADIM", accent: "#5e5ce6", bg: "#285e5ce6", k: "ağla üzgün cry" },
    { id: "rocket", emoji: "🚀", title: "UÇUŞA GEÇ", accent: "#64d2ff", bg: "#2664d2ff", k: "roket hızlı rocket" },
    { id: "coffee", emoji: "☕", title: "KAHVE MOLASI", accent: "#d4a373", bg: "#28d4a373", k: "kahve mola coffee" },
    { id: "skull", emoji: "💀", title: "BİTTİM", accent: "#e5e5ea", bg: "#24ffffff", k: "kurukafa öldüm skull" },
    { id: "eyes", emoji: "👀", title: "BAKIYORUM", accent: "#f0c36d", bg: "#26f0c36d", k: "gözler look sus" }
];

var gifItems = [
    { id: "party", emoji: "🎉", title: "KUTLAMA", anim: "bounce", accent: "#f0c36d", k: "parti kutlama party confetti" },
    { id: "heart", emoji: "💖", title: "KALP", anim: "pulse", accent: "#ff453a", k: "kalp aşk love pulse" },
    { id: "fire", emoji: "🔥", title: "YANIYOR", anim: "pulse", accent: "#ff9f0a", k: "ateş fire hot" },
    { id: "lol", emoji: "😂", title: "KAHKAHA", anim: "wobble", accent: "#ffd60a", k: "lol gülüş haha" },
    { id: "wave", emoji: "👋", title: "SELAM", anim: "wobble", accent: "#64d2ff", k: "selam merhaba wave hi" },
    { id: "clap", emoji: "👏", title: "ALKIŞ", anim: "bounce", accent: "#30d158", k: "alkış bravo clap" },
    { id: "think", emoji: "🤔", title: "DÜŞÜN", anim: "wobble", accent: "#a8b3cf", k: "düşün hmm think" },
    { id: "rocket", emoji: "🚀", title: "ROKET", anim: "bounce", accent: "#5e5ce6", k: "roket launch fast" },
    { id: "star", emoji: "⭐", title: "YILDIZ", anim: "spin", accent: "#f0c36d", k: "yıldız star shine" },
    { id: "100", emoji: "💯", title: "MÜKEMMEL", anim: "pulse", accent: "#ff453a", k: "100 perfect tam" }
];
