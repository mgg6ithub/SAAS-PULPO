import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';

import 'theme.dart';

/// Mientras sale la entrada del pulpo: el logo de la barra se oculta (el pulpo vuela a su sitio) y la presentación
/// de Inicio espera. La pone a true el Shell al montarse (cada vez que se entra en la app).
final introPulpoActiva = ValueNotifier<bool>(false);

/// El logo de la barra lateral: destino del vuelo.
final logoBarraKey = GlobalKey();

/// Logo de la barra, oculto mientras el pulpo de la entrada vuela hacia él.
class LogoBarra extends StatelessWidget {
  final double size;
  const LogoBarra({super.key, this.size = 32});

  @override
  Widget build(BuildContext context) => KeyedSubtree(
    key: logoBarraKey,
    child: ValueListenableBuilder(
      valueListenable: introPulpoActiva,
      builder: (_, activa, child) => Opacity(opacity: activa ? 0 : 1, child: child),
      child: LogoPultec(size: size),
    ),
  );
}

/// Entrada al entrar en la app: todo en blanco, el pulpo (icono mejorado) cae grande en el centro, saca los tentáculos,
/// parpadea y vuela al logo de la barra mientras el blanco se desvanece. Hasta el vuelo es un vídeo hecho con
/// HyperFrames (`Logo/animacion-app/`, uno por color de fondo); el vuelo, el mismo icono en imagen fija. Un clic, una
/// tecla o la rueda la saltan; con «reducir movimiento» no sale.
class IntroPulpo extends StatefulWidget {
  final VoidCallback onFin;
  const IntroPulpo({super.key, required this.onFin});

  @override
  State<IntroPulpo> createState() => _IntroPulpoState();
}

/// Vídeo de la entrada con el fondo de la superficie actual (claro, oscuro o el oscuro de la vista sin mejorar).
String _videoEntrada() => switch (P.superficie.toARGB32()) {
  0xFF1A1922 => 'assets/videos/entrada-oscuro.mp4',
  0xFFFFFFFF => 'assets/videos/entrada-claro.mp4',
  _ => 'assets/videos/entrada-oscuro-gris.mp4',
};

class _IntroPulpoState extends State<IntroPulpo> with SingleTickerProviderStateMixin {
  static const _vuelo = 2050.0, _total = 2810.0;
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 2810));
  late final _video = VideoPlayerController.asset(_videoEntrada());
  Rect? _destino;
  bool _fin = false, _listo = false;

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_tecla);
    _c.addListener(() {
      if (_destino == null && _c.value * _total >= _vuelo) _destino = _medirDestino();
    });
    // Arranca cuando el vídeo está listo; si no carga en 3 s, se salta la entrada.
    _video.setVolume(0);
    _video.initialize().timeout(const Duration(seconds: 3)).then((_) {
      if (_fin || !mounted) return;
      setState(() => _listo = true);
      _video.play();
      _c.forward().whenComplete(_terminar);
    }, onError: (_) => _terminar());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) WidgetsBinding.instance.addPostFrameCallback((_) => _terminar());
  }

  bool _tecla(KeyEvent _) {
    _terminar();
    return false;
  }

  /// Dónde está el logo de la barra, en las coordenadas de esta capa (null si no hay barra, p. ej. en móvil).
  Rect? _medirDestino() {
    final logo = logoBarraKey.currentContext?.findRenderObject() as RenderBox?;
    final capa = context.findRenderObject() as RenderBox?;
    if (logo == null || capa == null || !logo.attached) return null;
    return capa.globalToLocal(logo.localToGlobal(Offset.zero)) & logo.size;
  }

  void _terminar() {
    if (_fin) return;
    _fin = true;
    HardwareKeyboard.instance.removeHandler(_tecla);
    introPulpoActiva.value = false;
    widget.onFin();
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_tecla);
    _c.dispose();
    _video.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: (_) => _terminar(),
    onPointerSignal: (_) => _terminar(),
    behavior: HitTestBehavior.opaque,
    child: MouseRegion(
      cursor: SystemMouseCursors.click,
      child: LayoutBuilder(
        builder: (context, caja) => AnimatedBuilder(animation: _c, builder: (context, _) => _pintar(caja.biggest)),
      ),
    ),
  );

  Widget _pintar(Size size) {
    final t = _c.value * _total; // ms

    // Fondo: se desvanece durante el vuelo.
    final fondo = P.superficie;
    final alfa = 1 - _salida.transform(_tramo(t, 2300, 500));

    // El vídeo y la imagen llevan el mismo encuadre que assets/pultec.png.
    final ancho = min(260.0, size.width * .52);
    final centro = size.center(Offset.zero);

    // Vuelo al logo de la barra.
    var tx = 0.0, ty = 0.0, s = 1.0;
    if (t >= _vuelo) {
      final d = _destino ?? const Rect.fromLTWH(24, 20, 34, 34);
      final dx = d.center.dx - centro.dx, dy = d.center.dy - centro.dy;
      final v = _fotogramas([
        [0, 0, 0, 1],
        [.2, dx * .15, dy * .05 - 20, 1.05],
        [1, dx, dy, d.width / ancho],
      ], _viaje.transform(_tramo(t, _vuelo, 750)));
      tx = v[0];
      ty = v[1];
      s = v[2];
    }

    return Stack(
      children: [
        Positioned.fill(child: ColoredBox(color: fondo.withValues(alpha: fondo.a * alfa))),
        if (_listo)
          Positioned.fromRect(
            rect: Rect.fromCenter(center: centro, width: ancho, height: ancho),
            child: Transform.translate(
              offset: Offset(tx, ty),
              child: Transform.scale(
                scale: s,
                child: t < _vuelo ? VideoPlayer(_video) : LogoPultec(size: ancho),
              ),
            ),
          ),
      ],
    );
  }
}

const _salida = Cubic(0, 0, .58, 1);
const _viaje = Cubic(.65, 0, .25, 1);

double _tramo(double t, double a, double dur) => ((t - a) / dur).clamp(0.0, 1.0);
double _lerp(double a, double b, double p) => a + (b - a) * p;

/// Interpola fotogramas [(offset, valores…)] en p (ya suavizado), lineal entre ellos.
List<double> _fotogramas(List<List<double>> kf, double p) {
  for (var i = 1; i < kf.length; i++) {
    if (p <= kf[i][0] || i == kf.length - 1) {
      final a = kf[i - 1], b = kf[i];
      final q = ((p - a[0]) / (b[0] - a[0])).clamp(0.0, 1.0);
      return [for (var j = 1; j < a.length; j++) _lerp(a[j], b[j], q)];
    }
  }
  return kf.last.sublist(1);
}
