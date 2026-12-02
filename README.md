# Mindful — мэдрэмж тэмдэглэгч апп

Өдөр тутмын мэдрэмжээ хэдхэн товшилтоор тэмдэглэж, хуанли болон статистикаар
хэв маягаа харах Flutter мобайл апп. F.ITM309 Мобайл технологи хичээлийн бие даалт.

**Баг:** А.Гэрэл (B241940001) · Б.Мөнхзаяа (B241940022) · Г.Өлзийнаран (B241940069)
**Удирдагч багш:** Н.Ганхуяг

## Боломжууд

- **Нэвтрэлт:** Firebase Authentication-аар бүртгүүлэх, нэвтрэх, нууц үгээ и-мэйлээр сэргээх, солих
- **Мэдрэмж тэмдэглэх:** 5 мэдрэмж + тэмдэглэл + шошго; өмнөх өдрийг нөхөж бичих, засах, устгах (өдөрт нэг тэмдэглэл)
- **Хуанли:** сар бүрийн өдрүүд мэдрэмжийн нүүрээр, доор нь тэмдэглэлүүд
- **Статистик:** 7 хоног / сар / жил, шугаман график, дугуй диаграмм, дүгнэлт, дараалсан өдөр (streak)
- **Урамшуулал:** 12 тэмдэг (badge), 30 өдрийн сорилт, 5 найз дүр
- **Амьсгалын зөвлөмж:** гунигтай эсвэл ууртай гэж тэмдэглэхэд текстэн зөвлөмж гарна (4-6, 4-4-4-4)
- **Профайл:** 8 амьтан аватар; 3 сэдэв (Гэрэлтэй, Бараан, Ягаан); Монгол / English
- Апп доторх мэдэгдэл, тусламж, санал хүсэлт, үйлчилгээний нөхцөл, нууцлалын бодлого

## Өгөгдөл хадгалалт

| Юу | Хаана | Төрөл |
|---|---|---|
| Бүртгэл, мэдрэмжийн тэмдэглэл | `mindful.db` — `accounts`, `entries` хүснэгт | SQLite (sqflite), төхөөрөмж дээр |
| Тэмдэглэлийн нөөц, синк | `users/{uid}/entries/{yyyy-MM-dd}` | **Cloud Firestore (NoSQL)** |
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
  core/      (8)          өнгө, сэдэв, 364 текст × 2 хэл, огноо, аватар
  models/    (7)          MoodEntry, UserAccount, Challenge, Companion…
  state/     (8)          AppState (ChangeNotifier) + AppScope, AppDb (SQLite),
                          CloudStore (Firestore), AuthBackend (Firebase Auth)
  pages/     (17)         дэлгэц ба доод цонхнууд
  widgets/   (11)         карт, график, MoodFace, AnimalAvatar…
test/                     25 unit + 4 widget тест (Firebase, SQLite-ийн оронд fake)
firestore.rules           Firestore-ийн аюулгүй байдлын дүрэм
```

Дэлгэцүүд өгөгдөлд шууд хандахгүй: бүх өөрчлөлт `AppState`-ээр дамжина.
`AuthBackend`, `CloudStore`, `LocalStore` интерфэйсүүдийн ачаар тестэд Firebase,
SQLite-ийг санах ойн хувилбараар сольдог.

## Ажиллуулах

```bash
flutter pub get
flutter run            # Android утас эсвэл emulator (sqflite веб дээр ажиллахгүй)
flutter test           # 25 unit + 4 widget тест
```

### Firebase тохиргоо (нэг удаа)

1. `flutterfire configure --project=mindful-b241940022` (`lib/firebase_options.dart` үүснэ)
2. Firebase Console → **Authentication** → Sign-in method → **Email/Password**-ийг идэвхжүүлэх
3. Firebase Console → **Firestore Database** → **Create database** (production mode)
4. Firestore → **Rules** таб дээр `firestore.rules` файлын агуулгыг хуулж, **Publish** дарах

Firestore идэвхжээгүй эсвэл интернэтгүй үед апп зөвхөн SQLite-аар ажилласаар байна.
