import 'package:flutter/widgets.dart';

/// Профайлын аватар болох амьтад ба тэдгээрийн зөөлөн дэвсгэр өнгө.
/// Хэрэглэгчийн `avatar` талбарт энэ жагсаалтын дугаар хадгалагддаг тул
/// дарааллыг нь өөрчилж болохгүй (шинэ амьтныг төгсгөлд нь нэмнэ).
/// Зургийг нь `widgets/animal_avatar.dart` зурна.
enum AvatarAnimal {
  cat(Color(0xFFFFE9D6)), // Муур
  dog(Color(0xFFDDEBFB)), // Нохой
  rabbit(Color(0xFFFDE1EA)), // Туулай
  bird(Color(0xFFE1F3E5)), // Шувуу (дэгдээхий)
  fish(Color(0xFFDCF1F7)), // Загас
  butterfly(Color(0xFFEEE5FB)), // Эрвээхэй
  horse(Color(0xFFFFF1D3)), // Морь
  cow(Color(0xFFE4F4E2)); // Үхэр

  const AvatarAnimal(this.background);

  final Color background;

  /// Нэрийн l10n түлхүүр, жишээ нь `avatar.cat`.
  String get labelKey => 'avatar.$name';
}

/// Сонгох боломжтой бүх амьтад.
const List<AvatarAnimal> avatarAnimals = AvatarAnimal.values;

/// [index]-д тохирох амьтан (хуучин өгөгдөлд хүрээнээс гарсан дугаар байж болно).
AvatarAnimal avatarAnimal(int index) =>
    avatarAnimals[index.abs() % avatarAnimals.length];
