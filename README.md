# Mindful — мэдрэмж тэмдэглэгч апп

Өдөр тутмын мэдрэмжээ хэдхэн товшилтоор тэмдэглэж, хуанли болон статистикаар
хэв маягаа харж, хэцүү үедээ AI-аас Монгол хэлээр дэмжлэг авах Flutter мобайл апп. F.ITM309 Мобайл технологи хичээлийн бие даалт.

**Баг:** А.Гэрэл (B241940001) · Б.Мөнхзаяа (B241940022) · Г.Өлзийнаран (B241940069)
**Удирдагч багш:** Н.Ганхуяг

## Боломжууд

- **Нэвтрэлт:** Firebase Authentication-аар бүртгүүлэх, нэвтрэх, нууц үгээ и-мэйлээр сэргээх, солих
- **Мэдрэмж тэмдэглэх:** 5 мэдрэмж + тэмдэглэл + шошго; өмнөх өдрийг нөхөж бичих, засах, устгах (өдөрт нэг тэмдэглэл)
- **Хуанли:** сар бүрийн өдрүүд мэдрэмжийн нүүрээр, доор нь тэмдэглэлүүд
- **Статистик:** 7 хоног / сар / жил, шугаман график, дугуй диаграмм, дүгнэлт, дараалсан өдөр (streak)
- **Урамшуулал:** 12 тэмдэг (badge), 30 өдрийн сорилт, 5 найз дүр
- **AI-ийн хариу:** гунигтай эсвэл ууртай гэж тэмдэглэхэд AI чат нээгдэж, бичсэн тэмдэглэлд тань шууд хариулна (AI асаалттай үед)
- **Профайл:** 8 амьтан аватар; 3 сэдэв (Гэрэлтэй, Бараан, Ягаан); Монгол / English
- Апп доторх мэдэгдэл, тусламж, санал хүсэлт, үйлчилгээний нөхцөл, нууцлалын бодлого

## Өгөгдөл хадгалалт

| Юу | Хаана | Төрөл |
|---|---|---|
| Бүртгэл, мэдрэмжийн тэмдэглэл | `mindful.db` — `accounts`, `entries` хүснэгт | SQLite (sqflite), төхөөрөмж дээр |
| Тэмдэглэлийн нөөц, синк | `users/{uid}/entries/{yyyy-MM-dd}` | **Cloud Firestore (NoSQL)** |
| AI чатын түүх | `users/{uid}/chat/{autoId}` = `{role, text, createdAt}` | **Cloud Firestore (NoSQL)** |
| Тохиргоо, тэмдэг, сорилт, сесс | `shared_preferences` | Түлхүүр-утга |
| Нууц үг | Firebase Authentication | Апп дотор хадгалагдахгүй |

Апп нь эхлээд SQLite-д бичээд, дараа нь Firestore руу илгээнэ, тиймээс интернэтгүй
үед ч ажиллана. Нэвтрэх бүрт, апп нээгдэх үед `AppState.syncWithCloud()` хоёр талын
тэмдэглэлийг нэгтгэнэ (нэг өдөр хоёуланд байвал `updated` хугацаа нь шинэ нь үлдэнэ).
Ингэснээр өөр утсаар нэвтрэхэд тэмдэглэл сэргэнэ.

## Бүтэц

```
lib/
  main.dart, app.dart     эхлэл: Firebase, сэдэв, хэл, _RootGate
  core/      (8)          өнгө, сэдэв, 400 текст × 2 хэл, огноо, аватар
  models/    (7)          MoodEntry, UserAccount, Challenge, Companion…
  state/     (11)         AppState (ChangeNotifier) + AppScope, AppDb (SQLite),
                          CloudStore (Firestore), AuthBackend (Firebase Auth),
                          AiService (Claude), GeminiAiService, VoiceService (ElevenLabs),
                          AiChatController, тэмдэг, статистик
  pages/     (17)         дэлгэц ба доод цонхнууд
  widgets/   (12)         карт, график, MoodFace, AnimalAvatar…
test/                     81 unit + 9 widget тест (Firebase, SQLite, AI-ийн оронд fake)
firestore.rules           Firestore-ийн аюулгүй байдлын дүрэм
poster/                   A3 постер (Figma скрипт) ба AI чатын дэлгэцийн зураг
presentation/             Илтгэлийн слайд ба дэлгэцийн зургууд
```

Дэлгэцүүд өгөгдөлд шууд хандахгүй: бүх өөрчлөлт `AppState`-ээр дамжина.
`AuthBackend`, `CloudStore`, `LocalStore`, `AiService` интерфэйсүүдийн ачаар тестэд Firebase,
SQLite-ийг санах ойн хувилбараар сольдог.

## AI туслах

Мэдрэмж тэмдэглэж хадгалмагц апп Claude (Anthropic) эсвэл Gemini (Google)-ээс таны тэмдэглэл, шошго,
сүүлийн 7 хоногийн бүртгэлд тулгуурласан 2-4 өгүүлбэрийн дулаан санал авч, нүүр
хуудсанд «AI ЗӨВЛӨГӨӨ» карт болгон харуулна (алдаатай үед дахин оролдох товчтой).
Саналууд төхөөрөмж дээр кэшлэгдэнэ. Тохиргоо дахь «AI туслах» унтраалтаар
унтраана. Түлхүүргүй үед AI-ийн хэсэг нуугдаж, апп ердийнхөөрөө ажиллана.

### Чат ба дуут яриа

Нүүр хуудсан дахь «AI-тай чатлах» картаас Claude эсвэл Gemini-тай чатлана. Гунигтай эсвэл
ууртай мэдрэмж хадгалахад чат тэр тэмдэглэлээр автоматаар нээгдэнэ. Чатын түүх Cloud
Firestore-д хадгалагдаж, дахин нээхэд сэргэнэ (доорх «Firebase тохиргоо»-г үзнэ үү);
AI-д сүүлийн 7 бүртгэл, нэр өгөгдөнө. ElevenLabs түлхүүр тохируулсан бол микрофон ба чанга яригчийн товч
гарч, дуугаар ярьж (Scribe `scribe_v3`, хэл `mon`/`eng`) хариуг дуугаар
сонсож болно (TTS `eleven_v4_turbo`, Монгол хэлийг зөвхөн v4/v3 загвар дэмждэг).
Бичлэг ихдээ 60 секунд. Түлхүүргүй бол зөвхөн бичгээр чатлана.

> Монгол хэлний дуу → бичвэрийн нарийвчлал дунд зэрэг тул танигдсан бичвэр
> заримдаа алдаатай байж болно.

| dart-define | Тайлбар | Анхдагч |
| --- | --- | --- |
| `AI_PROVIDER` | `auto` / `gemini` / `claude` (`auto`: Gemini түлхүүр байвал Gemini, үгүй бол Claude) | `auto` |
| `GEMINI_API_KEY` | Google Gemini түлхүүр (үнэгүй) | (хоосон) |
| `GEMINI_MODEL` | Gemini үндсэн загвар (дүүрсэн/квот хэтэрсэн үед `gemini-3.6-flash`, дараа нь `gemini-3.5-flash` руу автоматаар шилжинэ) | `gemini-3.8-flash` |
| `ANTHROPIC_API_KEY` | Claude түлхүүр | (хоосон: AI нуугдана) |
| `ELEVENLABS_API_KEY` | ElevenLabs түлхүүр | (хоосон: дуу нуугдана) |
| `ELEVENLABS_VOICE_ID` | Дууны voice id | `JBFqnCBsd6RMkjVDRZzb` |
| `ELEVENLABS_TTS_MODEL` | TTS загвар | `eleven_v4_turbo` |
| `ELEVENLABS_STT_MODEL` | STT загвар | `scribe_v3` |

Зөвшөөрөл: Android `RECORD_AUDIO`, `INTERNET` (`AndroidManifest.xml`), iOS
`NSMicrophoneUsageDescription` (`Info.plist`), macOS `audio-input` ба
`network.client` (`*.entitlements`). Микрофоны зөвшөөрлийг апп эхний ярианд асууна.

**Үнэгүй Gemini түлхүүр:** [aistudio.google.com](https://aistudio.google.com)-д Google
акаунтаар нэвтэрч «Get API key» дарна. Түлхүүрийг `keys.json` (git-д орохгүй) файлд хадгална:

```json
{ "GEMINI_API_KEY": "AIza...", "AI_PROVIDER": "gemini", "GEMINI_MODEL": "gemini-3.8-flash" }
```

```bash
flutter run --dart-define-from-file=keys.json
# эсвэл: --dart-define=GEMINI_API_KEY=AIza...
flutter run --dart-define=ANTHROPIC_API_KEY=sk-ant-...
# сонголтоор: --dart-define=ANTHROPIC_MODEL=claude-opus-5-5
# (дуут чатад) --dart-define=ELEVENLABS_API_KEY=... --dart-define=ELEVENLABS_VOICE_ID=...
```

> **Анхааруулга:** `--dart-define`-аар өгсөн түлхүүр APK дотор шууд шигтгэгдэх тул
> задалж авах боломжтой. Үүнийг зөвхөн хөгжүүлэлт, сургалтын зорилгоор ашиглана.
> Бодит хэрэглээнд Anthropic/Google/ElevenLabs руу Firebase Cloud Function (proxy)-оор
> дамжуулж, түлхүүрийг серверт хадгална.

AI-д зөвхөн тэмдэглэлийн мэдрэмж, бичвэр, шошго илгээгдэнэ (Нууцлалын бодлого, 8-р хэсэг).
Gemini-ийн үнэгүй хувилбарт Google илгээсэн өгөгдлийг бүтээгдэхүүнээ сайжруулахад ашиглаж болно.

## Ажиллуулах

```bash
flutter pub get
flutter run            # Android утас эсвэл emulator (sqflite веб дээр ажиллахгүй)
flutter test           # 90 тест (81 unit + 9 widget)
```

### Firebase тохиргоо (нэг удаа)

1. `flutterfire configure --project=mindful-b241940022` (`lib/firebase_options.dart` үүснэ)
2. Firebase Console → **Authentication** → Sign-in method → **Email/Password**-ийг идэвхжүүлэх
3. Firebase Console → **Firestore Database** → **Create database** (production mode)
4. Аюулгүй байдлын дүрмийг байршуулах (`firebase.json` нь `firestore.rules`-ийг заадаг):
   ```bash
   firebase deploy --only firestore:rules --project mindful-b241940022
   ```
   эсвэл Firestore → **Rules** таб дээр `firestore.rules`-ийн агуулгыг хуулж **Publish** дарна.

Firestore идэвхжээгүй эсвэл интернэтгүй үед апп зөвхөн SQLite-аар ажилласаар байна.

AI чатын мессеж бүр `users/{uid}/chat`-д зөвхөн текстээр хадгалагдаж, чат нээгдэхэд сүүлийн 50 мессеж
сэргэнэ (AI руу хүсэлт бүрт сүүлийн 20-ыг л илгээнэ). Чат хуудасны хогийн савны товч болон
Тохиргоо → «Өгөгдлөө устгах» түүхийг устгана. `firestore.rules`-ийн чатын дүрэм нь зөвхөн
`role`, `text`, `createdAt` талбартай, 20 000 тэмдэгтээс ихгүй мессежийг зөвшөөрнө.
