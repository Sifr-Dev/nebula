<div dir="rtl" align="right">

# Nebula

**مُضاعِف طرفيات أصلي ومحرّك لوحات قابل للبرمجة، مبني على Phantom.**

<img src="assets/negative-mark.svg" alt="Negative" width="64" height="64">

[English](README.md) | **العربية**

<p>
  <a href="https://github.com/Sifr-Dev/nebula/actions/workflows/ci.yml"><img alt="CI" src="https://github.com/Sifr-Dev/nebula/actions/workflows/ci.yml/badge.svg"></a>
  <img alt="Zig 0.17.1" src="https://img.shields.io/badge/ZIG-0.17.1-ffb86b?logo=zig&logoColor=white">
  <img alt="Tests: 37 passing" src="https://img.shields.io/badge/TESTS-37_PASSING-39c5cf">
  <img alt="License: MIT" src="https://img.shields.io/badge/LICENSE-MIT-2ea043">
</p>

> **اعتمادية الإطار:** Phantom (`Sifr-Dev/Phantom`)، يُستهلك كحزمة وقت بناء
> مثبَّتة في `build.zig.zon` عند الالتزام `cfc3684` (Phantom 0.2.0). تُدمج وحدات
> الإطار في الملف التنفيذي؛ لا شيء يثبّت Phantom أو يربطه أو يشغّله وقت التشغيل.
> اسم المنتج ومعرّف المستودع لم يتغيّرا.

## ما هو

Nebula يملك PTYs، ويخدم بروتوكول تحكّم JSON-lines عبر مقبس Unix خاص، ويدعم إنشاء
اللوحات وتقسيمها وتنفيذها والتقاطها وتغيير حجمها وربطها وإغلاقها. وهو منتج منفصل
عن Janus: Janus هو الطرفية الأصلية للرسوميات التي تُبقي اللوحات داخل العملية؛
أما Nebula فهو المحرّك الذي يمكنك قيادته من السكربتات ومن عملاء آخرين.

تنفيذ الخادم الحالي هو وحدة `term.server` من Phantom، مُدمجة في ملف `nebula`
التنفيذي. قد ينقل قرار منتج مستقبلي ذلك الكود إلى هذا المستودع مع الحفاظ على عقد
الأسلاك بالإصدار الأول.

## القدرات الحالية

- **بروتوكول JSON-lines مُصدَّر بإصدار** — `src/mux/protocol.zig`؛ ترميز الطلبات
  وتحليل الردود مغطّى بـ `nebula-protocol-tests` (17 اختبارًا) داخل
  `zig build test`.
- **محرّك لوحات فوق مقبس Unix** — تشغيل، تقسيم، إرسال، تشغيل/انتظار، التقاط،
  تغيير الحجم، سرد، إغلاق، وربط؛ `tests/e2e_test.zig` يُشغّل الملف التنفيذي
  الحقيقي ويقودها كلها (`MUX_E2E_SPAWN_OK`، `MUX_E2E_CAPTURE_OK`،
  `MUX_E2E_ATTACH_STREAM_OK`).
- **دورة حياة مقبس آمنة** — `src/lifecycle/socket.zig` يرفض مستمعًا حيًّا، ويستعيد
  مقبسًا ميتًا، ويرفض الملفات العادية والمجلدات والروابط الرمزية وFIFOs، ويحمل
  `flock` استشاريًا حتى لا يتسابق محرّكان.
  `nebula-socket-lifecycle-tests` (9 اختبارات) مع `tests/lifecycle_test.zig`
  (6 اختبارات) يغطّيان الرفض والاستعادة وإعادة التشغيل النظيفة فوق مقابس حقيقية.
- **واجهة سطر الأوامر** — `src/main.zig`: `serve`، `ls`، `spawn`، `split`،
  `send`، `capture`، `run`، `resize`، `close`، `attach`، `hello`، `detach`؛
  و`tests/cli_test.zig` (4 اختبارات) يقود الملف التنفيذي المبني.
- **ملف تنفيذي مستقل** — `zig build dist` يثبّت `zig-out/bin/nebula` مع الإطار
  مُدمجًا؛ لا حاجة إلى وقت تشغيل Phantom منفصل.
- **إيقاف رشيق** — `SIGTERM` و`SIGINT` و`SIGHUP` تقتل اللوحات، وتغلق العملاء،
  وتزيل ربط المقبس حتى لا يترك محرّك متوقف مسارًا يبدو حيًّا
  (`tests/lifecycle_test.zig`).

## البدء السريع

```sh
git clone https://github.com/Sifr-Dev/nebula.git nebula
cd nebula
zig build                       # fetches Phantom from the pin in build.zig.zon
zig build dist -Doptimize=ReleaseSafe

./zig-out/bin/nebula serve --socket /tmp/nebula.sock &
./zig-out/bin/nebula spawn -- /bin/sh
./zig-out/bin/nebula ls
./zig-out/bin/nebula capture 1
./zig-out/bin/nebula close 1
```

المتطلبات: Zig 0.17.1، ونظام شبيه بـ Unix يدعم PTYs. لا تحتاج الاختبارات إلى شاشة
أو مدير تركيبات أو GPU. ولا حاجة إلى نسخة Phantom محلية أو تثبيت: `zig build`
يجلب الحزمة المثبَّتة.

## اعتمادية Phantom

Phantom حزمة Zig لوقت البناء، لا نسخة شقيقة ولا وقت تشغيل. يثبّت `build.zig.zon`
الالتزام الصادر:

```zig
.phantom = .{
    .url = "git+https://github.com/Sifr-Dev/Phantom#cfc3684d99c967220ff4cf9d0cdb9874833bc878",
    .hash = "phantom-0.2.0-MNCQvL0SEQC4TRxD0xep3cPDqch8lXQxxq7cygW6dH9G",
},
```

صيغة `git+https` مقصودة: النسخة المحلية تضع `build.zig.zon` في جذر الحزمة، بينما
تنزيل GitHub بصيغة `archive/<sha>.tar.gz` يلفّ كل شيء في مجلد `Phantom-<sha>/`،
وهو ما يعتبره Zig حزمة بلا بيان (manifest).

يستهلك `build.zig` الاعتمادية عبر رسم الحزم:

```zig
const phantom = b.dependency("phantom", .{ .target = target, .optimize = optimize });
const term = phantom.module("phantom-term"); // also: "phantom", "phantom-audio"
```

يستورد Nebula وحدة `phantom-term` لمحرّك اللوحات `term.server`. تُدمج الوحدة في
`nebula`؛ ويُظهر `ldd` libc وlibm ومحمّل ELF فقط (`zig build standalone` يفرض
ذلك).

للتطوير المحلي مقابل نسخة Phantom غير المُحزَّمة، تجاوز الاعتمادية مؤقتًا — ولا
تُثبّته في المستودع:

```sh
zig fetch --save=phantom ../Phantom
zig build && zig build test
git checkout build.zig.zon      # restore the pinned release dependency
```

## التحقق

شُغِّل على هذا الجهاز (Ryzen 7 7435HS، RTX 4060 Laptop، Linux، Zig 0.17.1):

```sh
zig build
zig build test --summary all
zig build test-e2e --summary all
zig build test-lifecycle --summary all
zig build -Doptimize=ReleaseSafe
zig build standalone            # ldd/NEEDED proof: system libraries only
```

المرصود: كل الأوامر تخرج بالرمز 0. إجمالي الاختبارات: **37 اختبارًا ناجحًا** —
البروتوكول 17، دورة حياة المقبس الوحدوية 9، سطر الأوامر 4، المحرّك الحقيقي e2e 1،
دورة حياة المقبس الحقيقية e2e 6. تُشغّل مجموعة e2e الملف التنفيذي المُصرَّف
الفِعلي ومقبس Unix حقيقيًا.

## البنية

```text
src/main.zig              CLI: serve, ls, spawn, split, send, capture, run, resize,
                          close, attach, hello, detach; auto-spawns the server
src/mux/protocol.zig      version-1 request/reply encoding and parsing
src/lifecycle/socket.zig  socket path classification, flock, refusal/reclaim rules
tests/cli_test.zig        drives the built executable
tests/e2e_test.zig        real engine over a real socket
tests/lifecycle_test.zig  refusal, reclaim, SIGTERM shutdown and restart
```

خادم اللوحات نفسه هو `term.server` من إطار Phantom؛ أما واجهة سطر الأوامر وعقد
الأسلاك فهما كود هذا المستودع.

## دورة حياة مقبس التحكّم

المقبس سطح تحكّم: أي شيء يستطيع الاتصال به يستطيع قيادة اللوحات. لذلك يتخذ `serve`
قرارًا صريحًا عند بدء التشغيل بدلًا من إزالة ربط أي شيء عند المسار المُهيَّأ.

| ما يوجد عند المسار | ما يفعله `serve` |
| --- | --- |
| لا شيء | يربط ويخدم. |
| مقبس بلا مستمع خلفه | يزيل ربط المقبس الميت، ثم يربط. |
| مقبس بمستمع حيّ | **يرفض**؛ لا يُختطَف محرّك قيد التشغيل أبدًا. |
| ملف عادي، مجلد، رابط رمزي، FIFO أو جهاز | **يرفض**؛ لا يحذف مسارًا لم ينشئه. |

رموز الخروج: `3` مسار مقبس غير آمن، `4` العنوان مستخدم بالفعل، `5` تعذّر أخذ قفل
العمر، `2` خطأ استخدام عام.

## القيود

- تنفيذ الخادم يأتي من `term.server` في Phantom؛ ولم يُنقل بعد إلى هذا المستودع.
- يحتفظ `src/main.zig` داخليًا بنقطة الدخول القديمة `rex` مع إنتاج ملف `nebula`
  تنفيذي؛ وواجهة سطر الأوامر ليست بعد سطح منتج مستقرًا بالكامل.
- هوية الأسلاك هي `phantom-rex` و`PHANTOM_REX_SOCK`؛ والعملاء المبنيون على الهوية
  السابقة يحتاجون ترحيلًا بإصدار.
- لا نقل عبر Windows أو TCP بعيد؛ مقابس Unix وPTYs محلية فقط.
- لا اختبار آلي لرسم محتوى اللوحات (المحرّك موجَّه للنص/الالتقاط).

## خطة العمل (غير مُنفَّذة)

- نقل تنفيذ خادم اللوحات من Phantom إلى Nebula خلف عقد البروتوكول نفسه.
- ترحيل مُصدَّر بإصدار لواجهة سطر الأوامر والهوية من أسماء `rex` القديمة.
- إصدار بروتوكول مستقر وموثّق ومكتبة عميل.
- نقل بعيد واستمرارية للجلسات.

## الترخيص

MIT — راجع `LICENSE`.

[النسخة الإنجليزية](README.md)

</div>
