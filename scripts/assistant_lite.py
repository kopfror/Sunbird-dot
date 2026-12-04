"""Light mode: a small model (a ~4-8B one on this computer) gets only the tools a
request needs, a short prompt, a short history and fewer steps. Shown all ~60
tools at once (~5,000 words every request) it gets slow and mixes them up.

Tools come in groups picked by the words of the request (English and Arabic, no
extra model call). A few everyday tools are always there, and `more_tools` lets
the model add a group it needs that the words missed, so nothing is out of
reach. Setting: assistant.lite "auto" (small models on this computer) | "on" | "off".
"""

import json
import os
import re
import urllib.request

HOME = os.path.expanduser("~")
CACHE = os.path.join(os.environ.get("XDG_CACHE_HOME") or os.path.join(HOME, ".cache"),
                     "sunbird", "assistant", "model-sizes.json")

SMALL_B = 14          # models up to this many billion parameters count as small
HISTORY = 12          # messages of the chat sent each time (the full mode: 40)
ROUNDS = 8            # tool rounds per request (the full mode: 20)

ALWAYS = {"open_app", "open_path", "web_search", "memory", "set_reminder", "list_reminders",
          "system_status"}

# group: (what it is for (shown to the model in more_tools), tools, words that pick it)
# Words are matched on normalised text (see _norm): Arabic without diacritics,
# أ/إ/آ -> ا, ة -> ه, ى -> ي.
GROUPS = {
    "controls": ("volume, mic, brightness, Bluetooth, Wi-Fi, media play/pause, night light, do not disturb, "
                 "power profile, sound output",
                 ["volume", "mic", "brightness", "bluetooth", "wifi", "media", "night_light", "do_not_disturb",
                  "power_profile", "screen_off", "audio_output"],
                 r"volume|sound|loud|quiet|mute|mic|brightness|bright|dim|bluetooth|wi-?fi|internet|network|"
                 r"night ?light|do not disturb|dnd|battery|power ?(saver|profile|mode)|headphone|speaker|"
                 r"pause|resume|next|previous|skip|"
                 r"صوت|وطي|اكتم|كتم|مايك|ميكروفون|سطوع|اضاءه|\b(ال)?ضو\b|بلوتوث|واي ?فاي|\b(ال)?نت\b|انترنت|شبكه|"
                 r"ليلي|ازعاج|بطاريه|سماع|سبيكر|مكبر|\bوقف\b|\bكمل\b|التالي|السابق"),
    "windows": ("windows and workspaces: list, focus, close, move, fullscreen, float; screenshots; look at the screen",
                ["list_windows", "window", "switch_workspace", "screenshot", "look_at_screen"],
                r"window|workspace|desktop|fullscreen|full screen|float|screen|screenshot|focus|"
                r"نافذه|نوافذ|شباك|شبابيك|مساحه|سطح المكتب|شاشه|لقطه|سكرين|\bكبر\b|\bصغر\b|\bسكر\b"),
    "files": ("files and folders: list, read, write, edit, move, trash, find by name; archives (zip); pictures (convert, resize)",
              ["list_files", "read_file", "write_file", "edit_file", "make_folder", "move_path", "trash_path",
               "find_files", "archive", "image"],
              r"file|folder|director|download|zip|rar|7z|tar|archive|extract|compress|picture|image|photo|"
              r"png|jpe?g|webp|convert|resize|rename|move|delete|trash|"
              r"ملف|مجلد|فولدر|تنزيلات|ضغط|اضغط|\bفك\b|صوره|\bصور\b|\bحول\b|\bحجم\b|\bسمي\b|انقل|احذف|امسح"),
    "notes": ("the notes vault: search, read, write, add to, link notes",
              ["search_notes", "read_note", "write_note", "append_to_note", "link_notes", "list_notes"],
              r"note|vault|obsidian|journal|ملاحظ|نوت|مذكر|دفتر"),
    "documents": ("the user's documents and lectures (PDF, Word): search and read pages",
                  ["search_documents", "read_document_page", "index_documents"],
                  r"pdf|document|lecture|book|docx|word file|slides|chapter|"
                  r"محاضر|كتاب|مستند|دوسيه|سلايد|فصل|درس|مادة"),
    "web": ("read a web page or link", ["read_web_page"],
            r"https?://|www\.|link|url|page|site|article|news|رابط|لينك|موقع|صفحه|مقال|اخبار|خبر"),
    "system": ("Sunbird itself: play media (YouTube), open shell panels, settings, bar style, wallpaper; "
               "lock, sleep, restart, shut down, log out",
               ["play_media", "shell_panel", "set_setting", "set_bar_style", "set_wallpaper", "power"],
               r"play|youtube|recit|podcast|nasheed|lesson|wallpaper|background|bar|setting|theme|colou?r|"
               r"panel|dashboard|launcher|lock|shut ?down|power off|restart|reboot|sleep|suspend|log ?out|"
               r"\bشغل\b|شغلي|يوتيوب|تلاوه|قران|سوره|بودكاست|نشيد|خلفيه|\b(ال)?بار\b|اعداد|ثيم|\b(ال)?لون\b|لوحه|"
               r"قفل|اقفل|طفي|اطفي|ريستارت|اعاده تشغيل|\b(ال)?نوم\b|\bنام\b|خروج"),
    "tasks": ("scheduled tasks (every day at a time, or once) and cancelling reminders",
              ["schedule_task", "list_tasks", "cancel_task", "cancel_reminder"],
              r"every (day|morning|night)|daily|schedule|task|remind|cancel|"
              r"كل يوم|كل صباح|يوميا|مهمه|مهام|ذكرني|تذكير|الغي|لغي"),
    "prayer": ("prayer times and the Hijri date", ["prayer_times"],
               r"pray|salah|adhan|azan|fajr|dhuhr|asr|maghrib|isha|hijri|"
               r"صلا|اذان|فجر|ظهر|عصر|مغرب|عشا|هجري"),
    "apps": ("find and install apps", ["find_app_package", "install_app"],
             r"install|package|app store|\bنزل\b|نزلي|\bثبت\b|تثبيت|برنامج|تطبيق"),
    "clipboard": ("the clipboard: read, history, copy", ["clipboard"],
                  r"clipboard|copied|copy|paste|حافظه|نسخ|منسوخ|الصق"),
    "chats": ("search earlier chats", ["search_chats"],
              r"we (talked|said|discussed)|last time|earlier chat|حكينا|حكيت|قلتلك|المره الماضيه|محادثه"),
    "draw": ("draw on the screen while you talk: cards (timeline, list, table, flow, map, maths, photo) and marks",
             ["draw", "see_photo"],
             r"draw|diagram|chart|graph|timeline|flow ?chart|map of|explain|show me|teach|walk me|step by step|quiz|"
             r"ارسم|رسم|مخطط|جدول زمني|خريطه|اشرح|وضح|وريني|علمني|خطوه خطوه|اختبرني"),
    "jobs": ("background jobs: start a long task in the background, see jobs and their results",
             ["start_job", "list_jobs", "job_result"],
             r"background|\bjobs?\b|research|in depth|report|بالخلفيه|خلفيه|تقرير|بعمق|ابحاث|بحث كامل|"
             r"خلص الشغل|النتيجه"),
    "commands": ("run a terminal command (asks first)", ["run_command"],
                 r"command|terminal|shell|script|run |execute|ترمنال|تيرمنال|\b(ال)?امر\b|نفذ"),
}

MORE_TOOLS = "more_tools"


def _norm(s):
    s = str(s or "").lower()
    s = re.sub(r"[ً-ْـ]", "", s)          # diacritics, tatweel
    return s.translate(str.maketrans({"أ": "ا", "إ": "ا", "آ": "ا", "ة": "ه", "ى": "ي"}))


def _config():
    try:
        with open(os.path.join(os.environ.get("XDG_CONFIG_HOME") or os.path.join(HOME, ".config"),
                               "sunbird", "config.json")) as f:
            return json.load(f).get("assistant") or {}
    except (OSError, ValueError):
        return {}


def model_billions(model, url):
    """Parameters of an Ollama model in billions (cached), or None."""
    try:
        with open(CACHE) as f:
            cache = json.load(f)
    except (OSError, ValueError):
        cache = {}
    if model in cache:
        return cache[model]
    size = None
    try:
        req = urllib.request.Request(url.rstrip("/") + "/api/show", data=json.dumps({"model": model}).encode(),
                                     headers={"Content-Type": "application/json"}, method="POST")
        with urllib.request.urlopen(req, timeout=10) as r:
            ps = (json.load(r).get("details") or {}).get("parameter_size", "")
        m = re.match(r"([\d.]+)\s*([BM])", ps.upper())
        if m:
            size = float(m.group(1)) / (1000 if m.group(2) == "M" else 1)
    except Exception:
        return None
    cache[model] = size
    os.makedirs(os.path.dirname(CACHE), exist_ok=True)
    with open(CACHE, "w") as f:
        json.dump(cache, f)
    return size


def is_lite(req, url):
    mode = str(_config().get("lite") or "auto")
    if mode == "on":
        return True
    if mode == "off" or req.get("provider", "ollama") != "ollama":
        return False
    b = model_billions(req.get("model", ""), url)
    return b is not None and b <= SMALL_B


def groups_for(text):
    t = _norm(text)
    return [g for g, (_, _, words) in GROUPS.items() if re.search(words, t)]


def pick(text, all_names):
    """Tool names for this request: the everyday ones, the groups its words
    point to, and every tool from a tool server whose name it mentions."""
    names = set(ALWAYS)
    for g in groups_for(text):
        names.update(GROUPS[g][1])
    t = _norm(text)
    for n in all_names:
        if n.startswith("mcp_"):
            server = n.split("_")[1]
            if server and server in t:
                names.add(n)
    return {n for n in names if n in all_names}


def more_tools_schema(have):
    left = {g: d for g, (d, tools, _) in GROUPS.items() if not set(tools) <= have}
    if not left:
        return None
    desc = ("Get more tools. Call this whenever none of your tools can do what the user asked. Groups: "
            + "; ".join(f"{g} = {d}" for g, d in left.items()) + ". Call it, then use the new tools.")
    return (MORE_TOOLS, desc, {"type": "object", "properties": {
        "group": {"type": "string", "enum": list(left)}}, "required": ["group"]})


def system_note():
    return ("Keep answers short and clear. Use a tool only when it is needed, one step at a time, and never say "
            "something is done unless a tool result shows it. You are shown only a few tools right now; many more "
            "exist (clipboard, windows, files, notes, settings, apps, media…). If the user asks for something none "
            "of your tools does, NEVER say you cannot: first call more_tools with the right group, then use the new "
            "tool.")
