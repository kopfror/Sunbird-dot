<div align="center">

<img src="docs/images/banner.jpg" alt="Sunbird: واجهة سطح مكتب لـ Arch Linux و Hyprland" width="100%" />

[English](README.md) &middot; **العربية**

</div>

<div dir="rtl">

<div align="center">

**عصفور الشمس الفلسطيني** &middot; *Sunbird*

سطح مكتب متكامل لنظام Arch Linux، مبني على Hyprland و Quickshell.
مثبّت خاص به، وواجهة واحدة، وألوان تتبع خلفيتك.

</div>

</div>

<div align="center">

[![License: GPL-3.0](https://img.shields.io/badge/license-GPL--3.0-f2b866?labelColor=0C132F&style=for-the-badge)](LICENSE)
[![Last commit](https://img.shields.io/github/last-commit/kopfror/Sunbird-dot?labelColor=0C132F&style=for-the-badge&color=91cef5)](https://github.com/kopfror/Sunbird-dot/commits/main)
[![Stars](https://img.shields.io/github/stars/kopfror/Sunbird-dot?labelColor=0C132F&style=for-the-badge&color=b9c3e8)](https://github.com/kopfror/Sunbird-dot/stargazers)

[![Arch Linux](https://img.shields.io/badge/Arch_Linux-0C132F?style=for-the-badge&logo=archlinux&logoColor=91cef5)](https://archlinux.org)
[![Hyprland](https://img.shields.io/badge/Hyprland-0C132F?style=for-the-badge&logo=hyprland&logoColor=91cef5)](https://hypr.land)
[![Quickshell](https://img.shields.io/badge/Quickshell-0C132F?style=for-the-badge&logo=qt&logoColor=91cef5)](https://quickshell.outfoxxed.me)

[![Download the ISO (1.7 GB)](https://img.shields.io/badge/Download_ISO-1.7_GB-f2b866?style=for-the-badge&logo=archlinux&logoColor=0C132F&labelColor=91cef5)](https://github.com/kopfror/Sunbird-dot/releases/download/v0.1.1/sunbird-0.1.1-x86_64.iso)

<kbd>[التثبيت](#التثبيت)</kbd> &middot; <kbd>[المميزات](#المميزات)</kbd> &middot; <kbd>[الاختصارات](#الاختصارات)</kbd> &middot; <kbd>[الجهاز](#متطلبات-الجهاز)</kbd> &middot; <kbd>[الشكر](#الشكر-والرخصة)</kbd>

</div>

<img src="docs/images/shots/desktop-night.jpg" alt="سطح مكتب Sunbird بخلفية Night المتحركة: عصفور الشمس مرسوم كمجموعة نجوم، والشريط بلون أزرق مطابق" width="100%" />

<table>
  <tr>
    <td width="33%"><img src="docs/images/shots/launcher.jpg" alt="مشغّل التطبيقات" width="100%" /><br /><sub><b>مشغّل التطبيقات</b> &middot; <kbd>Super</kbd> + <kbd>Space</kbd></sub></td>
    <td width="33%"><img src="docs/images/shots/dashboard.jpg" alt="لوحة المعلومات" width="100%" /><br /><sub><b>لوحة المعلومات</b> &middot; <kbd>Super</kbd> + <kbd>D</kbd></sub></td>
    <td width="33%"><img src="docs/images/shots/settings.jpg" alt="الإعدادات" width="100%" /><br /><sub><b>الإعدادات</b> &middot; <kbd>Super</kbd> + <kbd>I</kbd></sub></td>
  </tr>
  <tr>
    <td width="33%"><img src="docs/images/shots/overview.jpg" alt="عرض مساحات العمل" width="100%" /><br /><sub><b>مساحات العمل</b> &middot; <kbd>Super</kbd> + <kbd>Tab</kbd></sub></td>
    <td width="33%"><img src="docs/images/shots/desktop-keffiyeh.jpg" alt="سطح المكتب نفسه بخلفية الكوفية" width="100%" /><br /><sub><b>الكوفية</b> &middot; الألوان تتبع الخلفية</sub></td>
    <td width="33%"><img src="docs/images/shots/settings-keffiyeh.jpg" alt="الإعدادات بألوان الكوفية" width="100%" /><br /><sub><b>الإعدادات نفسها</b> بألوان جديدة</sub></td>
  </tr>
</table>

<div dir="rtl">

<div align="center"><sub>صور حقيقية. غيّر الخلفية فيأخذ سطح المكتب كله ألوانها.</sub></div>

## ما هو Sunbird

Sunbird سطح مكتب لمن يريد Hyprland جميلاً ويعمل مباشرة، دون قضاء الوقت في ملفات الإعداد.
الشريط ومشغّل التطبيقات ولوحة المعلومات والإشعارات وشاشة القفل والإعدادات كلها واجهة واحدة
بمظهر واحد، وهذا المظهر يأتي من خلفيتك: غيّر الخلفية فيتبعها سطح المكتب والطرفية وتطبيقاتك.

سُمّي على اسم عصفور الشمس الفلسطيني (*Cinnyris osea*) وصُمّم حوله، وهو طائر صغير يعيش في
أنحاء فلسطين. الخلفيات والألوان وقائمة الإقلاع وشاشة القفل كلها مصمّمة خصيصاً لـ Sunbird.

يأتي Sunbird بملف ISO خاص به مع مثبّت، أو بسكربت لنظام Arch مثبّت عندك مسبقاً.

## قريباً: Blue Line (بلو لاين)

مساعد Sunbird الذكي جاي قريباً. مش موجود بهالإصدار، وهاد شو بيجيب معه:

- **مساعد صغير جنب الماوس.** بتسأله بصوتك (بتحكي "Blue Line") أو بالكتابة، بالعربي أو الإنجليزي، وبيجاوبك بلغتك،
  وبصوت عالي إذا بدك.
- **بيعرف Sunbird.** الاختصارات والإعدادات والسجلات: بيفحص شو الخربان وبيصلّحه معك، ودايماً بيسألك قبل ما يغيّر إشي.
- **بيفرجيك كيف.** بيرسم على الشاشة ليشرح، وبيأشّر على الزر اللي بدك إياه، وبيفتحلك اللي بتطلبه.
- **إنت بتختار الذكاء.** على جهازك (Ollama)، أو اشتراك Claude، أو مفتاحك: OpenAI أو Gemini أو OpenRouter أو DeepSeek
  أو Groq أو Mistral أو xAI. والسمع على جهازك، أو أونلاين للأجهزة الخفيفة.
- **بيتعلّم.** بيتذكّر الأشياء المهمة إلك، وبيكتب كيف حلّ المشاكل، كملاحظات بتقرأها وبتعدّلها بـ Obsidian.
- **كل يوم.** ملخص الصباح (الطقس والصلاة ومهامك)، وتذكير بالصوت قبل كل صلاة.
- **اختياري.** بتنزّله بكبسة زر من الإعدادات، وبتشيله بنفس الطريقة.

## المميزات

- **ألوان من خلفيتك.** تُصنع ألوان Material 3 من الخلفية وتُطبّق في كل مكان: الشريط والقوائم والطرفية وتطبيقات GTK. أو اختر أحد ثيمات Sunbird الأربعة.
- **ستة أشكال للشريط.** شريط Sunbird على شكل حرف L، إضافة إلى Kairos و QS Bar و Python و Shima و Sumi. بدّل بينها متى شئت من الإعدادات دون إعادة تشغيل.
- **واجهة واحدة لكل شيء.** مشغّل التطبيقات، لوحة المعلومات، الإعدادات السريعة، مركز الإشعارات، سجل الحافظة، مبدّل النوافذ، وعرض مساحات العمل.
- **تطبيق الإعدادات.** الشاشات، الأشرطة، الألوان، الاختصارات، الطاقة وحماية البطارية، الإضاءة الليلية وغيرها، دون تعديل أي ملف.
- **خلفيات متحركة.** منتقي خلفيات فيه خلفيات ثابتة ومتحركة، وخلفية مختلفة لكل شاشة إن أردت.
- **لقطات الشاشة والنصوص والتسجيل.** واجهة واحدة (`ryoshot`) لالتقاط الشاشة والتعليق عليها ونسخ النص منها أو تسجيلها.
- **شاشة القفل والدخول.** `sunbird-dawn` على شاشة القفل وشاشة الدخول SDDM، بمظهر يطابق سطح المكتب.
- **مثبّت خاص.** مثبّت يرشدك خطوة بخطوة: الشبكة، لوحة المفاتيح، القرص، برامج تشغيل كرت الشاشة (NVIDIA و AMD و Intel)، المنطقة الزمنية، والحساب. ويدعم الإقلاع المزدوج عبر قائمة rEFInd بتصميم خاص.

## الخلفيات

</div>

<table>
  <tr>
    <td width="50%"><img src="docs/images/wall-night.jpg" alt="Night" width="100%" /><br /><sub><b>Night</b> &middot; متحركة</sub></td>
    <td width="50%"><img src="docs/images/wall-grove.jpg" alt="Grove" width="100%" /><br /><sub><b>Grove</b> &middot; متحركة</sub></td>
  </tr>
  <tr>
    <td><img src="docs/images/wall-glow.jpg" alt="Glow" width="100%" /><br /><sub><b>Glow</b> &middot; ثابتة (الافتراضية)</sub></td>
    <td><img src="docs/images/wall-keffiyeh.jpg" alt="الكوفية" width="100%" /><br /><sub><b>الكوفية</b> &middot; ثابتة</sub></td>
  </tr>
</table>

<div dir="rtl">

<div align="center"><sub>أربع خلفيات أصلية تأتي مع Sunbird.</sub></div>

## التثبيت

### من ملف ISO الخاص بـ Sunbird

1. [نزّل ملف ISO](https://github.com/kopfror/Sunbird-dot/releases/download/v0.1.1/sunbird-0.1.1-x86_64.iso) (‏1.7 GB، وكل الإصدارات ورموز التحقق في صفحة [Releases](https://github.com/kopfror/Sunbird-dot/releases)).
2. اكتبه على فلاشة USB بوضع الصورة (DD) باستخدام `dd` أو Rufus (وضع DD) أو balenaEtcher، ثم أقلع منها.
3. يفتح المثبّت وحده. اختر الشبكة ولوحة المفاتيح والقرص وبرامج التشغيل والمنطقة الزمنية والحساب، ثم انتظر حتى يخبرك أنه انتهى.
4. انزع الفلاشة وأعد التشغيل. ستجد كل شيء جاهزاً عند الدخول.

> [!NOTE]
> يحتاج ملف ISO إلى وضع **UEFI** مع **إيقاف Secure Boot**، ومساحة فارغة لا تقل عن **25 GB**، واتصال بالإنترنت.
> يمكن تثبيته بجانب Windows أو أي توزيعة Linux أخرى على القرص نفسه.

### على نظام Arch مثبّت عندك

</div>

```bash
git clone https://github.com/kopfror/Sunbird-dot.git ~/Sunbird-dot
cd ~/Sunbird-dot
scripts/install.sh
```

<div dir="rtl">

أضف `--dry-run` لترى ما سيفعله دون أي تغيير، أو `--yes` لتنفيذ كل الخطوات دون سؤال.

يثبّت السكربت الحزم التي يحتاجها Sunbird (من pacman و AUR)، ويبني منتقي الخلفيات `ryogami` من الكود المصدري،
ويربط الواجهة في `~/.config/quickshell/sunbird`، ويكتب إعدادات Hyprland و Sunbird الافتراضية، ويضبط
الأيقونات و GTK والتطبيقات الافتراضية وشاشة الدخول. بعدها سجّل الخروج واختر **Hyprland**.

> [!WARNING]
> يستبدل السكربت إعدادات Hyprland الحالية (مع حفظ نسخة احتياطية من `hyprland.lua` القديم أولاً).
> شغّله مع `--dry-run` أولاً إن كان لديك إعداد تهتم به.

### التحديث

افتح **الإعدادات > About**. زر التحديث بجانب *Sunbird Desktop* يصبح أبيض وعليه نقطة حمراء عندما تتوفر نسخة
أحدث من Sunbird على GitHub؛ اضغطه لتثبيت التحديث، وسيعيد Sunbird تحميل نفسه.

للتحديث يدوياً من الطرفية (يعمل أيضاً على النسخ المثبّتة قبل إضافة الزر):

</div>

```bash
curl -fsSL https://raw.githubusercontent.com/kopfror/Sunbird-dot/main/scripts/sunbird-update.sh | bash -s apply
```

<div dir="rtl">

احذف `-s apply` للفحص فقط دون تثبيت. الملفات التي غيّرتها بنفسك في مجلد Sunbird لا تُستبدل أبداً: يتوقف
التحديث ويخبرك بدلاً من ذلك.

## الاختصارات

<details>
<summary>عرض كل اختصارات لوحة المفاتيح</summary>

<br />

يمكن تغيير أي اختصار من **الإعدادات &lsaquo; Keybinds**.

| الاختصار | الوظيفة |
|---|---|
| `Super + Space` | مشغّل التطبيقات |
| `Super + Return` | الطرفية (`kitty`) |
| `Super + E` | مدير الملفات (`Nautilus`) |
| `Super + W` | منتقي الخلفيات |
| `Super + Shift + W` | خلفية عشوائية |
| `Super + I` | إعدادات Sunbird |
| `Super + D` | لوحة المعلومات والإشعارات |
| `Super + V` | سجل الحافظة |
| `Super + L` | قفل الشاشة |
| `Super + Escape` | قائمة الجلسة (قفل / خروج / إعادة تشغيل / إيقاف) |
| `Super + Shift + S` | لقطة شاشة، تعليق، نسخ نص وتسجيل الشاشة (`ryoshot`) |
| `Super + Alt + S` | لقطة سريعة لجزء من الشاشة |
| `Super + Q` | إغلاق النافذة |
| `Super + Shift + Q` | إنهاء التطبيق بالقوة |
| `Super + Shift + V` | جعل النافذة عائمة أو إرجاعها |
| `Super + G` | إضافة النافذة الحالية إلى مجموعة التبويبات (أو إنشاء مجموعة) |
| `Super + Shift + G` | جمع كل نوافذ مساحة العمل في مجموعة |
| `Super + S` | إخراج النافذة الحالية من مجموعتها |
| `Super + A` | فكّ كل المجموعات في مساحة العمل |
| `Super + Alt + Tab` / `Shift + Tab` | النافذة التالية / السابقة في المجموعة |
| `Alt + Tab` / `Shift + Tab` | مبدّل النوافذ |
| `Super + Tab` / `Shift + Tab` | عرض مساحات العمل |
| `Super + 1..0` | الانتقال إلى مساحة عمل (مع `Shift` لنقل النافذة) |
| `Super + R` | إعادة تحميل واجهة Sunbird |
| `Alt + Shift` | تبديل لغة لوحة المفاتيح (`us` / `ara`) |

</details>

الأهم للحفظ: <kbd>Super</kbd> + <kbd>Space</kbd> المشغّل &middot;
<kbd>Super</kbd> + <kbd>W</kbd> الخلفيات &middot; <kbd>Super</kbd> + <kbd>I</kbd> الإعدادات &middot;
<kbd>Super</kbd> + <kbd>D</kbd> لوحة المعلومات &middot; <kbd>Super</kbd> + <kbd>Return</kbd> الطرفية.

## متطلبات الجهاز

ملف ISO مخصّص لأجهزة **x86_64** بنظام 64 بت. يتحقق المثبّت مما يلي ويشرح ما يجب فعله إن نقص شيء:

- أن يكون الجهاز قد أقلع بوضع **UEFI** (وليس Legacy/CSM)؛
- أن يكون **Secure Boot متوقفاً** (قائمة الإقلاع rEFInd غير موقّعة)؛
- مساحة فارغة لا تقل عن **25 GB**؛
- **اتصال بالإنترنت** عبر الكابل أو Wi-Fi (المثبّت ينزّل النظام).

ويلزم أيضاً:

- **كرت شاشة بتعريف يعمل.** سطح المكتب يُرسم على كرت الشاشة. يتعرّف المثبّت على كرتك ويعرض التعريف المناسب: NVIDIA (مفتوح أو مغلق المصدر) أو AMD أو Intel.
- **الذاكرة:** يستهلك سطح مكتب Sunbird في وضع الراحة نحو 1 GB، لذا فإن 4 GB هي الحد الأدنى عملياً،
  و8 GB أو أكثر مريحة مع متصفح مفتوح. خيار الإقلاع "copy to RAM" من الفلاشة يحتاج وحده نحو 4 GB.

> [!NOTE]
> Sunbird مشروع جديد وجُرّب حتى الآن على جهاز واحد: لابتوب بمعالج Intel Core i5-12450HX
> وذاكرة 16 GB وكرت NVIDIA GeForce RTX 3050 (التعريف المغلق). إن عمل على جهازك أو لم يعمل،
> [افتح Issue](https://github.com/kopfror/Sunbird-dot/issues) واذكر مواصفات جهازك.

### لابتوبات NVIDIA: تعليق عند الاستيقاظ من النوم

بعض لابتوبات NVIDIA تعلّق أو تبقى شاشتها سوداء عندما تستيقظ من النوم (بعد إغلاق الغطاء مثلاً). السبب هو النوم
القديم "deep" (S3). السكربت `scripts/nvidia-sleep-fix.sh` ينقل الجهاز إلى النوم الحديث (s2idle، وهو ما يستخدمه
Windows على هذه اللابتوبات) ويفعّل دعم NVIDIA له (S0ix، وحفظ ذاكرة كرت الشاشة أثناء النوم). لا يُطبَّق من تلقاء
نفسه: شغّله فقط إن كان لابتوبك يعاني من هذه المشكلة.

</div>

```bash
scripts/nvidia-sleep-fix.sh status   # هل هو مطبّق؟ وأي نوم مستخدم؟
scripts/nvidia-sleep-fix.sh apply    # يطلب كلمة السر، ثم أعد تشغيل الجهاز
```

<div dir="rtl">

**جُرّب ويعمل على:** لابتوب تجربة Sunbird (Lenovo LOQ بمعالج Intel Core i5-12450HX وكرت RTX 3050 وتعريف NVIDIA
المفتوح 620). قبل الإصلاح كان يعلّق في كل مرة يستيقظ فيها، وبعده صار يستيقظ بشكل طبيعي. توقّف الشاشة بضع ثوانٍ بعد
الاستيقاظ مباشرة أمر طبيعي: الكرت يعيد ذاكرة الشاشة إلى مكانها.

**ارجع إلى النوم القديم إذا:**

- كانت البطارية تنزل بسرعة أثناء النوم (أكثر من نحو 3% في الساعة؛ جرّب ليلة كاملة دون شاحن)؛
- كان الجهاز لا يستيقظ، أو يستيقظ وحده، أو يسخن داخل الحقيبة؛
- كان اللابتوب قديماً (من قبل 2019 تقريباً): كثير منها لا يدعم النوم الحديث جيداً؛
- لم يكن فيه كرت NVIDIA، أو كان نومه يعمل جيداً من قبل (فلا شيء يحتاج إلى إصلاح).

**كيف ترجع:**

</div>

```bash
scripts/nvidia-sleep-fix.sh undo     # يطلب كلمة السر، ثم أعد تشغيل الجهاز
```

<div dir="rtl">

يدوياً، الأمر نفسه هو حذف الملفين اللذين أنشأهما الإصلاح وإعادة بناء صورة الإقلاع، ثم إعادة التشغيل:

</div>

```bash
sudo rm /etc/systemd/sleep.conf.d/70-sunbird-s2idle.conf /etc/modprobe.d/70-sunbird-nvidia-sleep.conf && sudo mkinitcpio -P
```

<div dir="rtl">

بعد إعادة التشغيل يُظهر الأمر `cat /sys/power/mem_sleep` النتيجة `s2idle [deep]` من جديد على لابتوب كان يستخدم deep
من قبل (النوم الذي بين القوسين هو المستخدم).

## الشكر والرخصة

يقوم Sunbird على عمل مشاريع مفتوحة المصدر كثيرة. أفكار الواجهة وأجزاء من كودها مأخوذة من
[Ryoku](https://github.com/ryoku-dev/ryoku) و [Caelestia shell](https://github.com/caelestia-dots/shell).
وأشكال الشريط تحتفظ بمصادرها: QS Bar من Quickshell Rise، و Shima من [iNiR](https://github.com/snowarch/inir)
لـ snowarch، و Python من Serpantinum، وشاشة القفل من qylock. الشكر الكامل والخطوط والأيقونات في
[`CREDITS.md`](CREDITS.md)، والكود المصدري وطريقة بناء `ryogami` في [`tools/ryogami/SOURCE.md`](tools/ryogami/SOURCE.md).

Sunbird مجاني ومفتوح المصدر، ومنشور بموجب رخصة [GNU GPL v3](LICENSE): لك أن تستخدمه وتشاركه
وتدرسه وتعدّله. حقوق النسخ (C) 2026 لـ kopfror والمساهمين في Sunbird.

إن شاركت Sunbird أو بنيت عليه، فاحتفظ بالذكر: وفق الشروط الإضافية في ملف [`NOTICE`](NOTICE)
(البند 7 من GPL v3)، يجب على النسخ والمشاريع المبنية على Sunbird الاحتفاظ بملف `NOTICE` وعرض الجملة
**"Based on Sunbird by kopfror (https://github.com/kopfror/Sunbird-dot)"** في ملف README الخاص بها
وفي أي شاشة "حول" أو شكر.

يبقى شكل الشريط Python (`modules/bar/styles/python/`، من Serpantinum) تحت رخصة GNU AGPL v3،
وتحتفظ الأجزاء المنقولة الأخرى برخصها، كما هو مفصّل في [`CREDITS.md`](CREDITS.md).

</div>
