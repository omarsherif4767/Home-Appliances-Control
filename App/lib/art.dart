import 'package:material_ui/material_ui.dart';

/// The 3D pictures in assets/3d (Fluent Emoji by Microsoft, MIT License,
/// see assets/3d/LICENSE.txt).
class Art {
  static const bell = 'assets/3d/bell_3d.png';
  static const door = 'assets/3d/door_3d.png';
  static const plug = 'assets/3d/electric_plug_3d.png';
  static const fire = 'assets/3d/fire_3d.png';
  static const bolt = 'assets/3d/high_voltage_3d.png';
  static const house = 'assets/3d/house_3d.png';
  static const bulb = 'assets/3d/light_bulb_3d.png';
  static const phone = 'assets/3d/mobile_phone_3d.png';
  static const thermometer = 'assets/3d/thermometer_3d.png';
  static const vibration = 'assets/3d/vibration_mode_3d.png';

  static const all = [
    bell, door, plug, fire, bolt, house, bulb, phone, thermometer, vibration,
  ];
}

/// Turns a colour picture grey (for appliances that are off).
const _grey = ColorFilter.matrix(<double>[
  0.2126, 0.7152, 0.0722, 0, 0, //
  0.2126, 0.7152, 0.0722, 0, 0, //
  0.2126, 0.7152, 0.0722, 0, 0, //
  0, 0, 0, 1, 0, //
]);

/// One 3D picture, square. [dim] makes it grey and faded.
class ArtImage extends StatelessWidget {
  const ArtImage(this.asset, {super.key, this.size = 64, this.dim = false});

  final String asset;
  final double size;
  final bool dim;

  @override
  Widget build(BuildContext context) {
    Widget image = Image.asset(
      asset,
      width: size,
      height: size,
      // The pictures are 256 px; big ones are enlarged smoothly.
      filterQuality: size > 90 ? FilterQuality.high : FilterQuality.medium,
      excludeFromSemantics: true,
      gaplessPlayback: true,
    );
    if (dim) {
      image = Opacity(
        opacity: 0.5,
        child: ColorFiltered(colorFilter: _grey, child: image),
      );
    }
    return image;
  }
}

/// The 3D door. When [open], it swings open around its left edge and shows
/// a dark doorway behind it.
class DoorArt extends StatelessWidget {
  const DoorArt({super.key, required this.open, this.size = 56});

  final bool open;
  final double size;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(end: open ? 1 : 0),
      duration: const Duration(milliseconds: 700),
      curve: Curves.easeOutBack,
      child: ArtImage(Art.door, size: size),
      builder: (context, swing, door) => SizedBox(
        width: size,
        height: size,
        child: Stack(
          children: [
            // In the picture the door fills x 25-75 % and y 6-94 %.
            Positioned(
              left: size * 0.25,
              top: size * 0.06,
              width: size * 0.5,
              height: size * 0.88,
              child: Opacity(
                opacity: swing.clamp(0.0, 1.0),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: const Color(0xFF2B2250),
                    borderRadius: BorderRadius.circular(size * 0.06),
                  ),
                ),
              ),
            ),
            Transform(
              // The hinge is the door's left edge (x = 25 % of the picture).
              alignment: const Alignment(-0.5, 0),
              transform: Matrix4.identity()
                ..setEntry(3, 2, 0.004) // perspective
                ..rotateY(-1.05 * swing),
              child: door,
            ),
          ],
        ),
      ),
    );
  }
}
