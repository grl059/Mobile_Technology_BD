import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../core/avatars.dart';

/// Профайлын амьтны аватар. Хөөрхөн амьтны нүүрийг кодоор (CustomPaint)
/// зурдаг тул зураг файл хэрэггүй, ямар ч хэмжээнд тод харагдана.
class AnimalAvatar extends StatelessWidget {
  const AnimalAvatar({required this.animal, this.size = 52, super.key});

  final AvatarAnimal animal;
  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(painter: _AnimalPainter(animal)),
    );
  }
}

/// Бүх дүрсийг 100x100 хэмжээний талбайд зураад, бодит хэмжээ рүү томруулна.
class _AnimalPainter extends CustomPainter {
  const _AnimalPainter(this.animal);

  final AvatarAnimal animal;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.shortestSide / 100);
    canvas.clipPath(Path()..addOval(const Rect.fromLTWH(0, 0, 100, 100)));
    canvas.drawCircle(const Offset(50, 50), 50, Paint()..color = animal.background);
    switch (animal) {
      case AvatarAnimal.cat:
        _cat(canvas);
      case AvatarAnimal.dog:
        _dog(canvas);
      case AvatarAnimal.rabbit:
        _rabbit(canvas);
      case AvatarAnimal.bird:
        _bird(canvas);
      case AvatarAnimal.fish:
        _fish(canvas);
      case AvatarAnimal.butterfly:
        _butterfly(canvas);
      case AvatarAnimal.horse:
        _horse(canvas);
      case AvatarAnimal.cow:
        _cow(canvas);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_AnimalPainter old) => old.animal != animal;

  static Paint _fill(int color) => Paint()..color = Color(color);

  static Paint _line(int color, double width) => Paint()
    ..color = Color(color)
    ..style = PaintingStyle.stroke
    ..strokeWidth = width
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;

  /// Төв нь (cx, cy), хагас тэнхлэг нь rx, ry байх зууван; [rotate] градусаар эргэнэ.
  static void _oval(
    Canvas c,
    double cx,
    double cy,
    double rx,
    double ry,
    Paint paint, {
    double rotate = 0,
  }) {
    if (rotate == 0) {
      c.drawOval(Rect.fromCenter(center: Offset(cx, cy), width: rx * 2, height: ry * 2), paint);
      return;
    }
    c.save();
    c.translate(cx, cy);
    c.rotate(rotate * math.pi / 180);
    c.drawOval(Rect.fromCenter(center: Offset.zero, width: rx * 2, height: ry * 2), paint);
    c.restore();
  }

  /// Муур
  static void _cat(Canvas c) {
    c.drawPath(Path()..moveTo(21, 46)..lineTo(24, 15)..quadraticBezierTo(25, 10.5, 29, 12.5)..lineTo(47, 29)..close(), _fill(0xFFF6A65E));
    c.drawPath(Path()..moveTo(79, 46)..lineTo(76, 15)..quadraticBezierTo(75, 10.5, 71, 12.5)..lineTo(53, 29)..close(), _fill(0xFFF6A65E));
    c.drawPath(Path()..moveTo(27, 37)..lineTo(28.5, 20)..quadraticBezierTo(29, 18, 31, 19.5)..lineTo(40, 29)..close(), _fill(0xFFFFB3C1));
    c.drawPath(Path()..moveTo(73, 37)..lineTo(71.5, 20)..quadraticBezierTo(71, 18, 69, 19.5)..lineTo(60, 29)..close(), _fill(0xFFFFB3C1));
    _oval(c, 50, 56, 31, 26, _fill(0xFFF6A65E));
    c.drawPath(Path()..moveTo(50, 31)..lineTo(50, 37.5), _line(0xFFE08436, 2.8));
    c.drawPath(Path()..moveTo(43.5, 32)..lineTo(44.5, 37), _line(0xFFE08436, 2.6));
    c.drawPath(Path()..moveTo(56.5, 32)..lineTo(55.5, 37), _line(0xFFE08436, 2.6));
    _oval(c, 50, 66.5, 12, 8.5, _fill(0xFFFFE6C9));
    _oval(c, 31.5, 62, 4.6, 2.9, _fill(0x80FF8FA3));
    _oval(c, 68.5, 62, 4.6, 2.9, _fill(0x80FF8FA3));
    _oval(c, 38.5, 54, 3.7, 4.5, _fill(0xFF3B2F4A));
    c.drawCircle(Offset(39.8, 52.29), 1.33, _fill(0xFFFFFFFF));
    _oval(c, 61.5, 54, 3.7, 4.5, _fill(0xFF3B2F4A));
    c.drawCircle(Offset(62.8, 52.29), 1.33, _fill(0xFFFFFFFF));
    c.drawPath(Path()..moveTo(46.8, 61.6)..quadraticBezierTo(50, 60.4, 53.2, 61.6)..quadraticBezierTo(51.2, 65, 50, 65)..quadraticBezierTo(48.8, 65, 46.8, 61.6)..close(), _fill(0xFFFF7F98));
    c.drawPath(Path()..moveTo(46.4, 65.2)..quadraticBezierTo(48.2, 67.8, 50, 65.2)..quadraticBezierTo(51.8, 67.8, 53.6, 65.2), _line(0xFF3B2F4A, 1.8));
    c.drawPath(Path()..moveTo(29, 64)..lineTo(18.5, 62), _line(0xFFC9874E, 1.4));
    c.drawPath(Path()..moveTo(29.5, 68)..lineTo(19.5, 70.5), _line(0xFFC9874E, 1.4));
    c.drawPath(Path()..moveTo(71, 64)..lineTo(81.5, 62), _line(0xFFC9874E, 1.4));
    c.drawPath(Path()..moveTo(70.5, 68)..lineTo(80.5, 70.5), _line(0xFFC9874E, 1.4));
  }

  /// Нохой
  static void _dog(Canvas c) {
    _oval(c, 50, 54, 27.5, 25.5, _fill(0xFFEBC79E));
    _oval(c, 61.5, 50.5, 8.5, 8, _fill(0xFFD19D68));
    _oval(c, 25.5, 50, 9, 18, _fill(0xFF8D5B3A), rotate: 18);
    _oval(c, 74.5, 50, 9, 18, _fill(0xFF8D5B3A), rotate: -18);
    _oval(c, 50, 65, 13.5, 10.5, _fill(0xFFFFF4E6));
    _oval(c, 32.5, 61, 4.6, 2.9, _fill(0x80FF8FA3));
    _oval(c, 67.5, 61, 4.6, 2.9, _fill(0x80FF8FA3));
    _oval(c, 39, 51.5, 3.7, 4.5, _fill(0xFF3B2F4A));
    c.drawCircle(Offset(40.3, 49.79), 1.33, _fill(0xFFFFFFFF));
    _oval(c, 61, 51.5, 3.7, 4.5, _fill(0xFF3B2F4A));
    c.drawCircle(Offset(62.3, 49.79), 1.33, _fill(0xFFFFFFFF));
    c.drawPath(Path()..moveTo(47.4, 68)..quadraticBezierTo(50, 77, 52.6, 68)..close(), _fill(0xFFFF7A93));
    _oval(c, 50, 60.3, 4.8, 3.5, _fill(0xFF3B2F4A));
    c.drawCircle(Offset(48.6, 59.3), 1.1, _fill(0xFFFFFFFF));
    c.drawPath(Path()..moveTo(50, 63.5)..lineTo(50, 66.2), _line(0xFF3B2F4A, 1.8));
    c.drawPath(Path()..moveTo(44.8, 65.6)..quadraticBezierTo(47.4, 69.4, 50, 66.2)..quadraticBezierTo(52.6, 69.4, 55.2, 65.6), _line(0xFF3B2F4A, 1.8));
  }

  /// Туулай
  static void _rabbit(Canvas c) {
    _oval(c, 38.5, 25, 8, 21, _fill(0xFFFFFFFF), rotate: -9);
    _oval(c, 38.5, 25, 8, 21, _line(0xFFEED8E2, 1.5), rotate: -9);
    _oval(c, 61.5, 25, 8, 21, _fill(0xFFFFFFFF), rotate: 9);
    _oval(c, 61.5, 25, 8, 21, _line(0xFFEED8E2, 1.5), rotate: 9);
    _oval(c, 38.5, 26.5, 4, 14.5, _fill(0xFFFFC2D3), rotate: -9);
    _oval(c, 61.5, 26.5, 4, 14.5, _fill(0xFFFFC2D3), rotate: 9);
    _oval(c, 50, 61, 28, 23.5, _fill(0xFFFFFFFF));
    _oval(c, 50, 61, 28, 23.5, _line(0xFFEED8E2, 1.5));
    _oval(c, 33.5, 66, 4.6, 2.9, _fill(0x80FF8FA3));
    _oval(c, 66.5, 66, 4.6, 2.9, _fill(0x80FF8FA3));
    _oval(c, 40, 57.5, 3.7, 4.5, _fill(0xFF3B2F4A));
    c.drawCircle(Offset(41.3, 55.79), 1.33, _fill(0xFFFFFFFF));
    _oval(c, 60, 57.5, 3.7, 4.5, _fill(0xFF3B2F4A));
    c.drawCircle(Offset(61.3, 55.79), 1.33, _fill(0xFFFFFFFF));
    _oval(c, 50, 63.8, 3.2, 2.3, _fill(0xFFFF8FA3));
    c.drawPath(Path()..moveTo(46.6, 66)..quadraticBezierTo(48.3, 68.4, 50, 66)..quadraticBezierTo(51.7, 68.4, 53.4, 66), _line(0xFF3B2F4A, 1.8));
  }

  /// Шувуу (дэгдээхий)
  static void _bird(Canvas c) {
    _oval(c, 25.5, 63, 7.5, 11.5, _fill(0xFFFFC93C), rotate: 28);
    _oval(c, 74.5, 63, 7.5, 11.5, _fill(0xFFFFC93C), rotate: -28);
    c.drawPath(Path()..moveTo(50, 32)..quadraticBezierTo(46.5, 23, 51.5, 19.5), _line(0xFFF2B200, 3.2));
    c.drawPath(Path()..moveTo(50.5, 32)..quadraticBezierTo(56, 25, 60.5, 26.5), _line(0xFFF2B200, 3.2));
    c.drawCircle(Offset(50, 56), 26.5, _fill(0xFFFFDA4C));
    _oval(c, 50, 67, 15, 10, _fill(0xFFFFE98C));
    _oval(c, 34.5, 60, 4.6, 2.9, _fill(0x80FF8FA3));
    _oval(c, 65.5, 60, 4.6, 2.9, _fill(0x80FF8FA3));
    _oval(c, 41, 51.5, 3.7, 4.5, _fill(0xFF3B2F4A));
    c.drawCircle(Offset(42.3, 49.79), 1.33, _fill(0xFFFFFFFF));
    _oval(c, 59, 51.5, 3.7, 4.5, _fill(0xFF3B2F4A));
    c.drawCircle(Offset(60.3, 49.79), 1.33, _fill(0xFFFFFFFF));
    c.drawPath(Path()..moveTo(45.2, 58.2)..lineTo(50, 55.2)..lineTo(54.8, 58.2)..lineTo(50, 63)..close(), _fill(0xFFFF9F43));
    c.drawPath(Path()..moveTo(45.6, 58.4)..lineTo(54.4, 58.4), _line(0xFFE07B1F, 1.2));
  }

  /// Загас
  static void _fish(Canvas c) {
    c.drawCircle(Offset(80, 30), 4.2, _fill(0xB0FFFFFF));
    c.drawCircle(Offset(80, 30), 4.2, _line(0xFFA9DCE9, 1.2));
    c.drawCircle(Offset(86.5, 19.5), 2.6, _fill(0xB0FFFFFF));
    c.drawCircle(Offset(86.5, 19.5), 2.6, _line(0xFFA9DCE9, 1.1));
    c.drawCircle(Offset(74, 19), 2, _fill(0xB0FFFFFF));
    c.drawCircle(Offset(74, 19), 2, _line(0xFFA9DCE9, 1));
    c.drawPath(Path()..moveTo(31, 56)..lineTo(13.5, 43)..quadraticBezierTo(10, 41.5, 10.8, 46)..lineTo(14.5, 56)..lineTo(10.8, 66)..quadraticBezierTo(10, 70.5, 13.5, 69)..close(), _fill(0xFFFF8A50));
    c.drawPath(Path()..moveTo(39, 39)..quadraticBezierTo(49, 25, 61, 37)..close(), _fill(0xFFFF8A50));
    c.drawPath(Path()..moveTo(46, 73)..quadraticBezierTo(51, 82, 57, 73.5)..close(), _fill(0xFFFF8A50));
    _oval(c, 52, 56, 27.5, 20.5, _fill(0xFFFFA46B));
    c.drawPath(Path()..moveTo(42, 46)..quadraticBezierTo(36.5, 56, 42, 66), _line(0xFFEE8445, 1.8));
    c.drawPath(Path()..moveTo(48.5, 51)..quadraticBezierTo(51, 54.3, 53.5, 51), _line(0xFFF08C52, 1.4));
    c.drawPath(Path()..moveTo(48.5, 59)..quadraticBezierTo(51, 62.3, 53.5, 59), _line(0xFFF08C52, 1.4));
    c.drawPath(Path()..moveTo(55, 55)..quadraticBezierTo(57.5, 58.3, 60, 55), _line(0xFFF08C52, 1.4));
    _oval(c, 66.5, 61.5, 4, 2.6, _fill(0x80FF8FA3));
    _oval(c, 65.5, 50.5, 4.3, 5.2, _fill(0xFF3B2F4A));
    c.drawCircle(Offset(67, 48.52), 1.55, _fill(0xFFFFFFFF));
    c.drawPath(Path()..moveTo(73.5, 58)..quadraticBezierTo(76, 60.6, 78.6, 57.6), _line(0xFF3B2F4A, 1.8));
  }

  /// Эрвээхэй
  static void _butterfly(Canvas c) {
    c.drawPath(Path()..moveTo(46.5, 37)..quadraticBezierTo(43, 24, 35, 21), _line(0xFF6A4C93, 1.8));
    c.drawPath(Path()..moveTo(53.5, 37)..quadraticBezierTo(57, 24, 65, 21), _line(0xFF6A4C93, 1.8));
    c.drawCircle(Offset(35, 21), 2.7, _fill(0xFF6A4C93));
    c.drawCircle(Offset(65, 21), 2.7, _fill(0xFF6A4C93));
    _oval(c, 30, 42, 17.5, 14, _fill(0xFFF7A1C0), rotate: -28);
    _oval(c, 70, 42, 17.5, 14, _fill(0xFFF7A1C0), rotate: 28);
    _oval(c, 34, 68, 12.5, 11, _fill(0xFFC9A0E6), rotate: 24);
    _oval(c, 66, 68, 12.5, 11, _fill(0xFFC9A0E6), rotate: -24);
    c.drawCircle(Offset(25.5, 39), 4.4, _fill(0xCCFFFFFF));
    c.drawCircle(Offset(74.5, 39), 4.4, _fill(0xCCFFFFFF));
    c.drawCircle(Offset(31.5, 70.5), 3.1, _fill(0xCCFFFFFF));
    c.drawCircle(Offset(68.5, 70.5), 3.1, _fill(0xCCFFFFFF));
    _oval(c, 50, 66, 5.5, 15, _fill(0xFF7E5CB0));
    c.drawCircle(Offset(50, 47), 14.5, _fill(0xFFC3A8EE));
    _oval(c, 41, 51.5, 3.2, 2, _fill(0x80FF8FA3));
    _oval(c, 59, 51.5, 3.2, 2, _fill(0x80FF8FA3));
    _oval(c, 45, 46, 2.7, 3.3, _fill(0xFF3B2F4A));
    c.drawCircle(Offset(45.95, 44.75), 0.97, _fill(0xFFFFFFFF));
    _oval(c, 55, 46, 2.7, 3.3, _fill(0xFF3B2F4A));
    c.drawCircle(Offset(55.95, 44.75), 0.97, _fill(0xFFFFFFFF));
    c.drawPath(Path()..moveTo(47.8, 51.5)..quadraticBezierTo(50, 54.02, 52.2, 51.5), _line(0xFF3B2F4A, 1.5));
  }

  /// Морь
  static void _horse(Canvas c) {
    c.drawPath(Path()..moveTo(32, 35)..lineTo(30.5, 15.5)..quadraticBezierTo(31.5, 12, 35, 14)..lineTo(44, 28)..close(), _fill(0xFFB97D50));
    c.drawPath(Path()..moveTo(68, 35)..lineTo(69.5, 15.5)..quadraticBezierTo(68.5, 12, 65, 14)..lineTo(56, 28)..close(), _fill(0xFFB97D50));
    c.drawPath(Path()..moveTo(34, 29)..lineTo(33.5, 19.5)..quadraticBezierTo(34, 18, 35.5, 19.5)..lineTo(40.5, 26.5)..close(), _fill(0xFF8A5A36));
    c.drawPath(Path()..moveTo(66, 29)..lineTo(66.5, 19.5)..quadraticBezierTo(66, 18, 64.5, 19.5)..lineTo(59.5, 26.5)..close(), _fill(0xFF8A5A36));
    _oval(c, 50, 52, 23.5, 26.5, _fill(0xFFB97D50));
    _oval(c, 50, 70.5, 18.5, 12.5, _fill(0xFFEDC9A2));
    c.drawPath(Path()..moveTo(37, 32)..quadraticBezierTo(41, 20, 50, 23.5)..quadraticBezierTo(59, 19, 63, 32)..quadraticBezierTo(57, 28, 54.5, 37.5)..quadraticBezierTo(51.5, 29.5, 47, 35.5)..quadraticBezierTo(45, 28.5, 37, 32)..close(), _fill(0xFF5B3A22));
    _oval(c, 34.5, 59, 4.6, 2.9, _fill(0x80FF8FA3));
    _oval(c, 65.5, 59, 4.6, 2.9, _fill(0x80FF8FA3));
    _oval(c, 40, 50, 3.7, 4.5, _fill(0xFF3B2F4A));
    c.drawCircle(Offset(41.3, 48.29), 1.33, _fill(0xFFFFFFFF));
    _oval(c, 60, 50, 3.7, 4.5, _fill(0xFF3B2F4A));
    c.drawCircle(Offset(61.3, 48.29), 1.33, _fill(0xFFFFFFFF));
    _oval(c, 43.5, 70, 2.3, 3.1, _fill(0xFF8A5A3A), rotate: 18);
    _oval(c, 56.5, 70, 2.3, 3.1, _fill(0xFF8A5A3A), rotate: -18);
    c.drawPath(Path()..moveTo(46, 76)..quadraticBezierTo(50, 79.08, 54, 76), _line(0xFF3B2F4A, 1.6));
  }

  /// Үхэр
  static void _cow(Canvas c) {
    c.drawPath(Path()..moveTo(34, 34)..quadraticBezierTo(25.5, 31, 26.5, 19.5)..quadraticBezierTo(32.5, 26, 40, 29)..close(), _fill(0xFFF4E2B8));
    c.drawPath(Path()..moveTo(34, 34)..quadraticBezierTo(25.5, 31, 26.5, 19.5)..quadraticBezierTo(32.5, 26, 40, 29)..close(), _line(0xFFE2C98F, 1.2));
    c.drawPath(Path()..moveTo(66, 34)..quadraticBezierTo(74.5, 31, 73.5, 19.5)..quadraticBezierTo(67.5, 26, 60, 29)..close(), _fill(0xFFF4E2B8));
    c.drawPath(Path()..moveTo(66, 34)..quadraticBezierTo(74.5, 31, 73.5, 19.5)..quadraticBezierTo(67.5, 26, 60, 29)..close(), _line(0xFFE2C98F, 1.2));
    _oval(c, 22.5, 46, 10.5, 6.2, _fill(0xFFFFFFFF), rotate: -22);
    _oval(c, 22.5, 46, 10.5, 6.2, _line(0xFFDDD5DF, 1.4), rotate: -22);
    _oval(c, 77.5, 46, 10.5, 6.2, _fill(0xFFFFFFFF), rotate: 22);
    _oval(c, 77.5, 46, 10.5, 6.2, _line(0xFFDDD5DF, 1.4), rotate: 22);
    _oval(c, 22.5, 46, 6.2, 3.2, _fill(0xFFFFC6D0), rotate: -22);
    _oval(c, 77.5, 46, 6.2, 3.2, _fill(0xFFFFC6D0), rotate: 22);
    _oval(c, 50, 54, 27, 25.5, _fill(0xFFFFFFFF));
    _oval(c, 50, 54, 27, 25.5, _line(0xFFDDD5DF, 1.5));
    _oval(c, 37, 40.5, 7.5, 5.5, _fill(0xFF4A3F55), rotate: -25);
    _oval(c, 66, 37.5, 5, 4, _fill(0xFF4A3F55), rotate: 20);
    _oval(c, 71.5, 58, 3.5, 5, _fill(0xFF4A3F55), rotate: 10);
    _oval(c, 50, 67.5, 17.5, 11.5, _fill(0xFFFFC6D0));
    _oval(c, 32.5, 58.5, 4.2, 2.6, _fill(0x80FF8FA3));
    _oval(c, 67.5, 58.5, 4.2, 2.6, _fill(0x80FF8FA3));
    _oval(c, 40, 52, 3.7, 4.5, _fill(0xFF3B2F4A));
    c.drawCircle(Offset(41.3, 50.29), 1.33, _fill(0xFFFFFFFF));
    _oval(c, 60, 52, 3.7, 4.5, _fill(0xFF3B2F4A));
    c.drawCircle(Offset(61.3, 50.29), 1.33, _fill(0xFFFFFFFF));
    _oval(c, 44, 67, 2.3, 3.1, _fill(0xFFE5889D));
    _oval(c, 56, 67, 2.3, 3.1, _fill(0xFFE5889D));
    c.drawPath(Path()..moveTo(46.6, 72.5)..quadraticBezierTo(50, 75.3, 53.4, 72.5), _line(0xFFC4677F, 1.5));
  }
}
