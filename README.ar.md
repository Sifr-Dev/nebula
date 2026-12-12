<div dir="rtl" align="right">

# Nebula

<p align="center"><img src="assets/brand/product.svg" alt="Nebula" width="64" height="64"></p>

[English](README.md) | **العربية**

**مُضاعِف طرفيات أصلي ومحرّك لوحات قابل للتحكّم البرمجي، مبني على Phantom.**

<p>
  <a href="https://github.com/Sifr-Dev/nebula/actions/workflows/ci.yml"><img alt="CI" src="https://github.com/Sifr-Dev/nebula/actions/workflows/ci.yml/badge.svg"></a>
  <img alt="Zig 0.17.1" src="https://img.shields.io/badge/ZIG-0.17.1-ffb86b?logo=zig&logoColor=white">
  <img alt="Tests: 37 passing" src="https://img.shields.io/badge/TESTS-37_PASSING-39c5cf">
  <img alt="License: MIT" src="https://img.shields.io/badge/LICENSE-MIT-2ea043">
</p>

## ما هو Nebula

يملك Nebula أجهزة الطرفية الزائفة (PTYs) على Linux، ويقدّمها عبر مقبس يونكس
خاص ببروتوكول JSON من سطر واحد لكل رسالة، مع إصدار معلن. يعمل المحرّك دون شاشة
أو مدير نوافذ. يستطيع العميل إنشاء لوحة، أو تقسيم لوحة قائمة، أو إرسال بايتات
إلى لوحة، أو تنفيذ أمر داخلها، أو التقاط نصها، أو تغيير حجمها، أو الالتصاق
بمخرجاتها، ثم إغلاقها.

يحتفظ المحرّك لكل لوحة بمُحلّل VT وشبكة خلايا و10,000 سطر من سجل التمرير.
وهو لا يرسم شيئًا: الرسم والإدخال والخطوط وتوزيع النوافذ كلها على العميل.

## لمن صُنع

- لمن يحتاج طرفيات حقيقية داخل السكربتات ومهام CI والمحرّرات والوكلاء، ويريدها
  خلف بروتوكول صغير بدل التقاط الشاشة.
- لمن يكتب طرفية ويريد فصل عمر اللوحات وملكية PTY عن عملية الواجهة.
- لمن يفحص برنامجًا يتصرف بشكل مختلف دون TTY.

Nebula ليس طرفية تجلس أمامها؛ لتلك الغاية استخدم Janus. Nebula هو المحرّك الذي
تدير منه اللوحات.

## أين تنتهي الحدود

| المشروع | يملك | لا يملك |
| --- | --- | --- |
| Phantom | إطار Zig: PTY، ومُحلّل VT، وشبكة الخلايا، وخادم الطرفية وJSON، إضافة إلى وحدات الواجهة والرسوميات التي تستخدمها التطبيقات. | سلوك المنتج، والمقابس، وسطر الأوامر، والإصدارات. هو حزمة وقت بناء وليس وقت تشغيل. |
| Janus | طرفية GPU: النافذة، والإدخال، والتخطيط، والخطوط، والرسم. | عمر اللوحات وملكية PTY حين يستخدم Nebula محرّكًا. |
| Nebula | PTYs، وعمر اللوحات، ومقبس التحكّم، وعقد JSON، وسطر الأوامر. | أي بكسل أو اختصار مفاتيح أو نافذة أو سياق GPU أو شجرة تخطيط. |

يُثبَّت Phantom في `build.zig.zon` عند الالتزام `b4aed7a` (Phantom 0.2.0)
ويُستهلك كحزمة وقت بناء:

```zig
.phantom = .{
    .url = "git+https://github.com/Sifr-Dev/Phantom#b4aed7ab9b54636d9949161b4ebf282c683f3b56",
    .hash = "phantom-0.2.0-MNCQvL0SEQD9v8JILz5IWac64DtM1yqI8VutznzQlhLZ",
},
```

يستورد `build.zig` وحدة `phantom-term` من تلك الحزمة ويصرّفها داخل ملف `nebula`
التنفيذي. لا شيء يثبّت Phantom أو يربطه أو يشغّله وقت التشغيل. ويعرض `ldd` على
الملف التنفيذي libc وlibm ومحمّل ELF فقط.

البروتوكول في `src/mux/protocol.zig` هو العقد بين الطرفية والمحرّك. يبني سطر
الأوامر كل طلب عبر تلك الوحدة، فيتحدث المحرّك وعميله المرجعي لهجة واحدة. وتقف
طرفية مثل Janus على الطرف الآخر: تملك النافذة والرسم، وتقود اللوحات عبر هذا
المقبس. ما زال رد `hello` يسمّي السلك `phantom-rex` بالإصدار 1، وما زال متغيّر
البيئة `PHANTOM_REX_SOCK`.

## البناء

المتطلبات: Zig 0.17.1، وLinux بدعم PTY، وgit وlsof. لا حاجة إلى نسخة Phantom
محلية أو تثبيت أو خدمة.

```sh
git clone https://github.com/Sifr-Dev/nebula.git nebula
cd nebula
zig build
```

يجلب الأمر حزمة Phantom المثبَّتة ويكتب `zig-out/bin/nebula`. وللبناء بإعداد
ReleaseSafe:

```sh
zig build dist -Doptimize=ReleaseSafe
```

يتحقق `zig build standalone` من أن الملف التنفيذي المبني لا يحمل مكتبة إطار
وقت التشغيل. لا يخرج بالرمز 0 إلا إذا أظهرت `ldd` و`readelf -d` وجدول الرموز
الديناميكية مكتبات النظام فقط، دون أي كائن من Phantom.

## البدء السريع

نُفِّذت هذه الأوامر على هذا الجهاز بهذا الترتيب. يجب أن يأتي `--socket` مباشرة
بعد الأمر الفرعي.

```sh
./zig-out/bin/nebula serve --socket /tmp/nebula.sock &
./zig-out/bin/nebula hello --socket /tmp/nebula.sock
./zig-out/bin/nebula spawn --socket /tmp/nebula.sock -- /bin/sh
./zig-out/bin/nebula run --socket /tmp/nebula.sock --wait 1 "printf 'nebula %s\n' ok"
./zig-out/bin/nebula capture --socket /tmp/nebula.sock 1
./zig-out/bin/nebula close --socket /tmp/nebula.sock 1
```

يجيب `hello` بهوية السلك:

```json
{
  "ok": true,
  "server": "phantom-rex",
  "version": 1
}
```

ويعيد `spawn` معرّف اللوحة:

```json
{
  "ok": true,
  "id": 1
}
```

يطبع `run --wait` الشاشة المرئية عند سكون المخرجات، وفيها المطالبة والأمر
ونتيجته. القشرة في اللوحة ما زالت حيّة، لذلك تكون `exit_code` مساوية لـ `-1`.
لا يعرض المحرّك حالة عملية اللوحة إلا حين تنتهي العملية نفسها.

أوقف المحرّك عند الانتهاء. يرسل هذا الأمر `SIGTERM`، فيقتل اللوحات ويغلق
العملاء ويزيل المقبس ويحرّر القفل:

```sh
kill -TERM "$(lsof -t /tmp/nebula.sock)"
```

يستطيع أي أمر من أوامر العميل أن يشغّل المحرّك تلقائيًا. هذا المسار الأقصر حين
لا تحتاج إلى مراقبة الخادم:

```sh
export PHANTOM_REX_SOCK=/tmp/nebula-auto.sock
./zig-out/bin/nebula spawn -- /bin/sh
./zig-out/bin/nebula ls
kill -TERM "$(lsof -t /tmp/nebula-auto.sock)"
```

دون `PHANTOM_REX_SOCK` يعيش المقبس عند
`$XDG_RUNTIME_DIR/phantom-rex.sock`. وإذا غاب المتغيّران معًا فالمسار الاحتياطي
`/run/user/1000/phantom-rex.sock`، وهو يفترض أن المعرّف 1000 هو معرّف المستخدم.

## سطح التحكّم

كل طلب كائن JSON واحد على سطر، وكل رد كائن JSON واحد على سطر. العمليات هي
`hello` و`ls` و`spawn` و`split` و`send` و`capture` و`run` و`resize` و`close`
و`attach` و`detach`. يحمل الرد `ok`، وعند الفشل يحمل `error`. يرسل `attach`
حدث attach واحدًا ثم يبثّ أحداث `output` و`exit` و`resize`. ويؤجّل
`run --wait` رده حتى تسكن اللوحة أو تنتهي أو تمضي 15 ثانية.

سطر الأوامر عميل مرجعي لهذا البروتوكول، وليس واجهة منفصلة. أي شيء يفتح مقبس
يونكس ويكتب سطر JSON يستطيع قيادة المحرّك. الحقول الكاملة للطلبات والردود في
[docs/architecture.md](docs/architecture.md).

## التحقق

```sh
zig build test --summary all            # 30 اختبارًا
zig build test-e2e --summary all        # اختبار واحد
zig build test-lifecycle --summary all  # 6 اختبارات
zig build -Doptimize=ReleaseSafe
zig build standalone
```

نُفِّذت هذه الأوامر على جهاز بمعالج AMD Ryzen 7 7435HS وكرت RTX 4060 Laptop،
ونظام Linux 7.3.6-zen1، وZig 0.17.1. خرجت كلها بالرمز 0. المجموع: 17 اختبارًا
للبروتوكول، و9 اختبارات وحدوية لدورة حياة المقبس، و4 اختبارات لسطر الأوامر،
واختبار e2e واحد على المحرّك الحقيقي، و6 اختبارات e2e لدورة حياة المقبس الحقيقي،
أي **37 اختبارًا ناجحًا**.

تبدأ مجموعة e2e الملف التنفيذي المُصرَّف على مقبس يونكس حقيقي، وتقود `spawn`
و`run` و`capture` و`resize` و`split` و`close` و`detach`. وتغطي مجموعة دورة
الحياة رفض اختطاف محرّك حيّ، والحفاظ على ملف عادي سمّاه `--socket`، والإيقاف
النظيف بـ `SIGTERM`، ووراثة البيئة في اللوحات التي تُنشأ تلقائيًا، واستعادة
مقبس راكد بعد `SIGKILL`، وإعادة التشغيل على المسار نفسه. لا تحتاج الاختبارات
إلى شاشة أو مدير تركيب أو GPU.

جرد الاختبارات والأعداد الدقيقة والمسارات غير المغطّاة في
[docs/verification.md](docs/verification.md).

## ما لا يفعله

- لا يفتح نافذة، ولا ينشئ سياق GPU، ولا يرسم نصًا، ولا يعالج الإدخال. Janus
  يفعل ذلك. Nebula يعيد نصًا وبايتات طرفية خامًا.
- لا يعمل على macOS أو BSD أو Windows. يستخدم استدعاءات Linux وPTYs محلية.
- لا يحفظ الجلسات. حين ينتهي المحرّك تموت لوحاته ويضيع سجل التمرير. `detach`
  يفصل عميلًا واحدًا، لا الجلسة.
- لا يتولّى تخطيط اللوحات على الشاشة. لا شجرة تقسيم ولا ترتيب تركيز ولا تبويبات
  ولا مساحات عمل. `split` ينشئ لوحة بحجم المصدر ويعيد `split_of`.
- لا يحمل `capture` الألوان أو السمات. النسخة النصية نص خالص مع حذف المسافات
  في نهاية الأسطر.
- لا يستخدم TCP أو SSH أو TLS. المقبس محلي بصلاحيات `0600`، والوصول إلى نظام
  الملفات هو الضابط الوحيد.
- لا يُوزَّع عبر مستودع حزم. ابنه من المصدر.
- لا يستخدم اسم المنتج على السلك. على العملاء توقّع `phantom-rex`
  و`PHANTOM_REX_SOCK` في الإصدار 1.

الحالات الحدّية خلف هذه العبارات، ومنها الذاكرة لكل لوحة وسلوك تغيير الحجم
وقواعد وسائط سطر الأوامر، في [docs/limits.md](docs/limits.md).

## التوثيق

- [docs/architecture.md](docs/architecture.md): نموذج العملية والجلسة، ونموذج
  اللوحة، والتخطيط، وسطح التحكّم البرمجي، ومسار GPU، واعتمادية Phantom.
- [docs/verification.md](docs/verification.md): الأوامر، وجرد الاختبارات، وما
  لا تغطيه.
- [docs/limits.md](docs/limits.md): حدود المنصة والاستمرارية والذاكرة
  والبروتوكول والأمان.
- [docs/ar/](docs/ar/): النسخ العربية للمستندات الثلاثة، صفحة لكل صفحة
  إنجليزية.

<p align="center"><picture><source media="(prefers-color-scheme: light)" srcset="assets/brand/lockup-horizontal-light.svg"><img src="assets/brand/lockup-horizontal-dark.svg" alt="Sifr" width="240"></picture><br><sub><a href="https://sifr.is-a.dev/p/nebula/">Nebula</a> · part of <a href="https://sifr.is-a.dev">Sifr</a> · <a href="assets/brand/README.md">Brand assets</a></sub></p>

## الترخيص

MIT. راجع [LICENSE](LICENSE).

حقوق النشر (c) 2026 Mohamed Salahy.

</div>
