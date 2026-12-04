"""Model routing: a request goes straight to the teammate the user chose for its
kind of job (Settings > Blue Line > Team > "Use for"), decided by its words:
no extra model call, so it costs nothing and adds no delay. A wrong guess is
cheap: a heavy job on the chat model is how it always worked.

The kinds and the English word lists are ported from Roamies' route.mjs by Ken
Kai (https://github.com/KenKaiii/Roamies, AGPL-3.0); this file is therefore
also offered under the AGPL-3.0. Arabic words and the "writing"/"reasoning"
kinds are Sunbird's.
"""

import re

# In the order they are checked: the first kind with a teammate wins.
KINDS = [
    ("screen", "Using the screen"),
    ("code", "Coding and commands"),
    ("web", "Web research"),
    ("reasoning", "Maths and logic"),
    ("writing", "Writing and translating"),
]

PATTERNS = {
    "screen": [
        r"\b(click|double.?click|right.?click|scroll|drag)\b",
        r"\b(type|enter|paste|fill)\b[^.?!]{0,30}\b(into|in the|on the|in this|on this)\b",
        r"\b(on|in|at) my (screen|desktop|computer)\b|\blook at (this|my|the) (window|screen|page|tab)\b",
        r"اضغط على|كبس على|شو على الشاشه|شوف الشاشه|شو قدامي",
    ],
    "code": [
        r"\b(write|create|make|build|edit|fix|debug|refactor|rewrite|implement|add|change|update)\b[^.?!]{0,50}"
        r"\b(code|script|function|program|app|website|web ?page|bug|class|component|tests?|endpoint|api|feature|"
        r"repo|module|query|css|html|sql|regex|config)\b",
        r"\b(run|execute)\s+(?:the\s+|my\s+|this\s+|a\s+)?(?:\w+\s+)?(?:command|script|tests?|build|code|program)\b",
        r"\b(stack ?trace|traceback|syntax error|compile error|segfault|npm|pnpm|yarn|pip|cargo|git|docker|python|"
        r"typescript|javascript|rust|golang|json|yaml|dockerfile|makefile|bash|qml|ssh|curl|chmod)\b",
        r"كود|برمج|سكربت|سكريبت|دالة|خطا برمجي|ايرور|error|بايثون|جافا",
    ],
    "web": [
        r"\b(search the (web|internet)|search online|look (it|this|that) up|google (it|this|that|for)|"
        r"browse the web|find out online)\b",
        r"\b(latest|current|today'?s|recent|newest)\b[^.?!]{0,30}\b(news|price|prices|version|release|score|"
        r"scores|update|updates)\b",
        r"\b(research|compare)\b[^.?!]{0,60}\b(online|web|prices?|reviews?|options|sources|articles?|products?)\b",
        r"ابحث (عن|على|في) (النت|الانترنت|جوجل)|دور (على|ع) النت|اخر (الاخبار|اخبار)|سعر|اسعار|قارن",
    ],
    "reasoning": [
        r"\b(prove|solve|equation|integral|derivative|probability|logic puzzle|riddle|calculate|step by step)\b",
        r"اثبت|حل (المساله|المعادله|السؤال)|معادله|تكامل|مشتقه|احتمال|احسب|لغز|خطوه خطوه",
    ],
    "writing": [
        r"\b(write|draft|rewrite|proofread|polish|translate)\b[^.?!]{0,40}\b(email|letter|essay|post|article|"
        r"story|poem|speech|cv|resume|cover letter|message|report|summary)\b",
        r"\btranslate\b",
        r"اكتب(لي)? (ايميل|رساله|مقال|موضوع|تقرير|قصه|قصيده|خطاب|سيره)|ترجم|صحح (لي )?(الكتابه|النص|الاملاء)|صيغ",
    ],
}


def _norm(s):
    s = str(s or "").lower()
    s = re.sub(r"[ً-ْـ]", "", s)
    return s.translate(str.maketrans({"أ": "ا", "إ": "ا", "آ": "ا", "ة": "ه", "ى": "ي"}))


_COMPILED = None


def kinds_of(text):
    global _COMPILED
    if _COMPILED is None:     # the Arabic in the patterns is normalised the same way as the text
        _COMPILED = {k: [re.compile(_norm(p)) for p in ps] for k, ps in PATTERNS.items()}
    t = _norm(text)
    return [k for k, _ in KINDS if any(p.search(t) for p in _COMPILED[k])]


def pick(text, members, chat_model):
    """(member, kind) for the first kind of this request that has a teammate
    set to it, or (None, None). members: [{provider, model, use: [kinds]}]."""
    for kind in kinds_of(text):
        for m in members:
            if kind in (m.get("use") or []) and m.get("model") != chat_model:
                return m, kind
    return None, None
