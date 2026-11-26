import 'package:flutter/widgets.dart';

import 'app_icons.dart';

/// Профайлын аватар болох амьтан: icon, дэвсгэр өнгө ба нэр (l10n түлхүүр).
class AvatarAnimal {
  const AvatarAnimal(this.icon, this.color, this.labelKey);

  final IconData icon;
  final Color color;
  final String labelKey;
}

/// Сонгох боломжтой амьтад. Хэрэглэгчийн `avatar` нь энэ жагсаалтын дугаар.
const List<AvatarAnimal> avatarAnimals = [
  AvatarAnimal(AppIcons.cat, Color(0xFF587B6B), 'avatar.cat'),
  AvatarAnimal(AppIcons.dog, Color(0xFFB07A55), 'avatar.dog'),
  AvatarAnimal(AppIcons.rabbit, Color(0xFFB5738A), 'avatar.rabbit'),
  AvatarAnimal(AppIcons.bird, Color(0xFF5E86B0), 'avatar.bird'),
  AvatarAnimal(AppIcons.fish, Color(0xFF3F8E9B), 'avatar.fish'),
  AvatarAnimal(AppIcons.butterfly, Color(0xFF8572B0), 'avatar.butterfly'),
  AvatarAnimal(AppIcons.horse, Color(0xFF8A6E52), 'avatar.horse'),
  AvatarAnimal(AppIcons.cow, Color(0xFF6F8190), 'avatar.cow'),
];

/// [index]-д тохирох амьтан (хуучин өгөгдөлд хүрээнээс гарсан дугаар байж болно).
AvatarAnimal avatarAnimal(int index) =>
    avatarAnimals[index.abs() % avatarAnimals.length];
