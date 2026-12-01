import 'dart:async';
import 'dart:math';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:printing/printing.dart';

import '../forms.dart';
import '../informes.dart';
import '../plataforma_io.dart' if (dart.library.js_interop) '../plataforma_web.dart';
import '../theme.dart';
import '../widgets.dart';

/// Antes de descargar un PDF: a la izquierda se ve tal cual saldrá; a la derecha se retocan sus textos y fotos.
/// Lo retocado solo cambia el PDF, no la orden ni la incidencia guardadas.
Future<void> revisarPdf(
  BuildContext context, {
  required String titulo,
  required String archivo,
  required EdicionPdf edicion,
  required Future<Uint8List> Function(EdicionPdf) generar,
  String nombreDescripcion = 'Descripción',
  String nombreCuerpo = 'Trabajo realizado',
  bool conMaterial = false,
}) => showDialog(
  context: context,
  barrierColor: P.velo(),
  builder: (_) => _RevisarPdf(
    titulo: titulo,
    archivo: archivo,
    e: edicion,
    generar: generar,
    nombreDescripcion: nombreDescripcion,
    nombreCuerpo: nombreCuerpo,
    conMaterial: conMaterial,
  ),
);

class _RevisarPdf extends StatefulWidget {
  final String titulo, archivo, nombreDescripcion, nombreCuerpo;
  final EdicionPdf e;
  final Future<Uint8List> Function(EdicionPdf) generar;
  final bool conMaterial;
  const _RevisarPdf({
    required this.titulo,
    required this.archivo,
    required this.e,
    required this.generar,
    required this.nombreDescripcion,
    required this.nombreCuerpo,
    required this.conMaterial,
  });

  @override
  State<_RevisarPdf> createState() => _RevisarPdfState();
}

class _RevisarPdfState extends State<_RevisarPdf> {
  late final titulo = TextEditingController(text: widget.e.titulo);
  late final descripcion = TextEditingController(text: widget.e.descripcion);
  late final cuerpo = TextEditingController(text: widget.e.cuerpo);
  late final material = TextEditingController(text: widget.e.material);
  late final notas = TextEditingController(text: widget.e.notas);
  List<Uint8List> paginas = [];

  /// Tamaño de cada página al 100 % (en píxeles lógicos).
  List<Size> tamanos = [];
  bool descargando = false, leyendo = false, fallo = false, imprimiendo = false;

  /// Panel de retoques a la derecha; sin él, el PDF ocupa toda la pantalla.
  bool panel = true;

  /// 0 = al ancho del visor, 1 = página entera, null = zoom puesto a mano ([zoom]).
  int? ajuste = 0;
  int ultimoAjuste = 0;
  double zoom = 1;
  static const _dpi = 144.0, _relleno = 24.0, _hueco = 16.0, _zoomMin = .25, _zoomMax = 4.0;
  final _scroll = ScrollController(), _lado = ScrollController();
  final _actual = ValueNotifier(0), _porcentaje = ValueNotifier(100);
  Size _visor = Size.zero;
  Timer? _espera;
  int _version = 0;

  @override
  void initState() {
    super.initState();
    for (final c in [titulo, descripcion, cuerpo, material, notas]) {
      c.addListener(_cambio);
    }
    _scroll.addListener(_alDesplazar);
    _pintar();
  }

  @override
  void dispose() {
    _espera?.cancel();
    _scroll.dispose();
    _lado.dispose();
    _actual.dispose();
    _porcentaje.dispose();
    for (final c in [titulo, descripcion, cuerpo, material, notas]) {
      c.dispose();
    }
    super.dispose();
  }

  /// Al escribir, la vista previa se rehace cuando se deja de teclear un momento.
  void _cambio() {
    _espera?.cancel();
    _espera = Timer(const Duration(milliseconds: 450), _pintar);
  }

  void _volcar() => widget.e
    ..titulo = titulo.text.trim()
    ..descripcion = descripcion.text.trim()
    ..cuerpo = cuerpo.text.trim()
    ..material = material.text.trim()
    ..notas = notas.text.trim();

  Future<void> _pintar() async {
    final v = ++_version;
    _volcar();
    try {
      final bytes = await widget.generar(widget.e);
      final pags = <Uint8List>[];
      final tams = <Size>[];
      await for (final p in Printing.raster(bytes, dpi: _dpi)) {
        pags.add(await p.toPng());
        tams.add(Size(p.width * 96 / _dpi, p.height * 96 / _dpi));
      }
      if (mounted && v == _version) {
        setState(() {
          paginas = pags;
          tamanos = tams;
          fallo = false;
        });
      }
    } catch (err) {
      debugPrint('Pultec: no se pudo pintar la vista previa del PDF: $err');
      if (mounted && v == _version) setState(() => fallo = true);
    }
  }

  Future<void> _fotos() async {
    final r = await FilePicker.platform.pickFiles(type: FileType.image, allowMultiple: true, withData: true);
    if (r == null || !mounted) return;
    setState(() => leyendo = true);
    try {
      for (final f in r.files) {
        if (f.bytes != null) widget.e.fotos.add(await comprimirFoto(f.bytes!));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(duration: Duration(seconds: 6), content: Text('No se pudo leer la foto.')));
      }
    }
    if (!mounted) return;
    setState(() => leyendo = false);
    _pintar();
  }

  void _quitarFoto(int n) {
    setState(() => widget.e.fotos.removeAt(n));
    _pintar();
  }

  Future<void> _descargar() async {
    if (descargando || leyendo) return;
    setState(() => descargando = true);
    _volcar();
    try {
      await descargar(await widget.generar(widget.e), widget.archivo, 'application/pdf');
      if (mounted) Navigator.pop(context);
    } catch (err) {
      debugPrint('Pultec: no se pudo crear el PDF: $err');
      if (mounted) {
        setState(() => descargando = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            duration: const Duration(seconds: 6),
            behavior: SnackBarBehavior.floating,
            width: 360,
            content: Text('No se pudo crear el PDF'),
          ),
        );
      }
    }
  }

  /// Foto con una X arriba a la derecha para quitarla del PDF.
  Widget _foto(int n) => SizedBox(
    width: 84,
    height: 84,
    child: Stack(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(P.radio),
          child: Image.memory(widget.e.fotos[n], width: 84, height: 84, fit: BoxFit.cover),
        ),
        Positioned(
          top: 4,
          right: 4,
          child: Tooltip(
            message: 'Quitar del PDF',
            child: Material(
              color: Colors.black54,
              shape: const CircleBorder(),
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: () => _quitarFoto(n),
                child: const Padding(
                  padding: EdgeInsets.all(3),
                  child: Icon(Icons.close_rounded, size: 15, color: Colors.white),
                ),
              ),
            ),
          ),
        ),
      ],
    ),
  );

  /// Al desplazar, el contador de páginas sigue a la que ocupa el tercio de arriba del visor.
  void _alDesplazar() {
    if (tamanos.isEmpty) return;
    final e = _escala;
    final linea = _scroll.offset + _visor.height / 3;
    var y = _relleno;
    var n = 0;
    for (; n < tamanos.length - 1; n++) {
      y += tamanos[n].height * e + _hueco;
      if (y > linea) break;
    }
    _actual.value = n;
  }

  void _irA(int n) {
    if (!_scroll.hasClients || n < 0 || n >= tamanos.length) return;
    final e = _escala;
    var y = 0.0;
    for (var i = 0; i < n; i++) {
      y += tamanos[i].height * e + _hueco;
    }
    _scroll.animateTo(
      min(y, _scroll.position.maxScrollExtent),
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
    );
  }

  /// Escala de la vista previa: ajustada al ancho o a la página entera del visor, o la que se haya puesto a mano.
  double get _escala {
    if (tamanos.isEmpty || _visor.isEmpty || ajuste == null) return zoom;
    final t = tamanos.first;
    final e = ajuste == 0 ? (_visor.width - 2 * _relleno) / t.width : (_visor.height - 2 * _relleno) / t.height;
    return e.clamp(_zoomMin, _zoomMax);
  }

  void _zoom(double factor) => setState(() {
    zoom = (_escala * factor).clamp(_zoomMin, _zoomMax);
    ajuste = null;
  });

  void _ajustar(int a) => setState(() {
    ajuste = a;
    ultimoAjuste = a;
  });

  Future<void> _imprimir() async {
    if (imprimiendo || leyendo) return;
    setState(() => imprimiendo = true);
    _volcar();
    try {
      final bytes = await widget.generar(widget.e);
      await Printing.layoutPdf(name: widget.archivo, onLayout: (_) async => bytes);
    } catch (err) {
      debugPrint('Pultec: no se pudo imprimir el PDF: $err');
      if (mounted) avisoAbajo(context, 'No se pudo imprimir el PDF');
    }
    if (mounted) setState(() => imprimiendo = false);
  }

  /// Barra de arriba: título y archivo a la izquierda; imprimir, pantalla grande, descargar y cerrar a la derecha.
  Widget _barra() => Container(
    height: 64,
    padding: const EdgeInsets.symmetric(horizontal: 18),
    decoration: BoxDecoration(
      color: P.superficie,
      border: Border(bottom: BorderSide(color: P.borde)),
    ),
    child: Row(
      children: [
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.titulo,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
              ),
              Text(
                widget.archivo,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(color: P.textoSuave),
              ),
            ],
          ),
        ),
        const SizedBox(width: 12),
        BotonAccion(
          imprimiendo ? 'Preparando…' : 'Imprimir',
          icono: Icons.print_outlined,
          tooltip: 'Imprimir (Ctrl P)',
          onPressed: _imprimir,
        ),
        const SizedBox(width: 8),
        BotonAccion(
          panel ? 'Pantalla grande' : 'Editar',
          icono: panel ? Icons.open_in_full_rounded : Icons.edit_outlined,
          tooltip: panel ? 'Ver solo el PDF (F)' : 'Retocar textos y fotos (F)',
          onPressed: () => setState(() => panel = !panel),
        ),
        const SizedBox(width: 8),
        BotonPrimario(
          descargando ? 'Descargando…' : 'Descargar PDF',
          icono: Icons.download_rounded,
          conIcono: true,
          onPressed: _descargar,
        ),
        const SizedBox(width: 8),
        IconButton(
          tooltip: 'Cerrar (Esc)',
          onPressed: () => Navigator.pop(context),
          icon: Icon(CupertinoIcons.xmark, size: 19, color: P.textoSuave),
        ),
      ],
    ),
  );

  /// Herramientas del visor: páginas a la izquierda, zoom y ajuste a la derecha.
  Widget _herramientas() {
    final cifras = TextStyle(color: P.textoSuave, fontFeatures: const [FontFeature.tabularFigures()]);
    return Padding(
      padding: margenPagina.copyWith(bottom: 0),
      child: Row(
        children: [
          BotonAccion(
            'Página anterior',
            icono: Icons.chevron_left_rounded,
            soloIcono: true,
            onPressed: () => _irA(_actual.value - 1),
          ),
          SizedBox(
            width: 64,
            child: ValueListenableBuilder(
              valueListenable: _actual,
              builder: (_, n, _) => Text(
                '${paginas.isEmpty ? 0 : n + 1} / ${paginas.length}',
                textAlign: TextAlign.center,
                style: cifras,
              ),
            ),
          ),
          BotonAccion(
            'Página siguiente',
            icono: Icons.chevron_right_rounded,
            soloIcono: true,
            onPressed: () => _irA(_actual.value + 1),
          ),
          const Spacer(),
          BotonAccion('Alejar (Ctrl −)', icono: Icons.remove_rounded, soloIcono: true, onPressed: () => _zoom(1 / 1.2)),
          SizedBox(
            width: 64,
            child: ValueListenableBuilder(
              valueListenable: _porcentaje,
              builder: (_, p, _) => Text('$p %', textAlign: TextAlign.center, style: cifras),
            ),
          ),
          BotonAccion('Acercar (Ctrl +)', icono: Icons.add_rounded, soloIcono: true, onPressed: () => _zoom(1.2)),
          const SizedBox(width: 8),
          SizedBox(
            width: 180,
            child: Pestanas(
              compactas: true,
              opciones: const ['Ancho', 'Página'],
              seleccion: ajuste ?? ultimoAjuste,
              onChanged: _ajustar,
            ),
          ),
        ],
      ),
    );
  }

  Widget _vistaPrevia() => ColoredBox(
    color: P.fondo,
    child: Column(
      children: [
        _herramientas(),
        Expanded(
          child: LayoutBuilder(
            builder: (context, c) {
              _visor = c.biggest;
              if (paginas.isEmpty) {
                return Center(
                  child: fallo
                      ? Text('No se pudo mostrar la vista previa', style: TextStyle(color: P.textoSuave))
                      : const CircularProgressIndicator(),
                );
              }
              final e = _escala;
              final p = (e * 100).round();
              if (p != _porcentaje.value) {
                WidgetsBinding.instance.addPostFrameCallback((_) => _porcentaje.value = p);
              }
              final lista = ListView.builder(
                controller: _scroll,
                padding: const EdgeInsets.all(_relleno),
                itemCount: paginas.length,
                itemBuilder: (_, n) => Padding(
                  padding: EdgeInsets.only(bottom: n < paginas.length - 1 ? _hueco : 0),
                  child: Center(
                    child: Container(
                      width: tamanos[n].width * e,
                      height: tamanos[n].height * e,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        border: Border.all(color: P.borde),
                      ),
                      child: Image.memory(
                        paginas[n],
                        fit: BoxFit.fill,
                        gaplessPlayback: true,
                        filterQuality: FilterQuality.medium,
                      ),
                    ),
                  ),
                ),
              );
              final total = tamanos.map((t) => t.width * e).reduce(max) + 2 * _relleno;
              final vertical = Scrollbar(controller: _scroll, child: lista);
              if (total <= c.maxWidth) return vertical;
              // Más ancha que el visor: también se desplaza a los lados.
              return Scrollbar(
                controller: _lado,
                child: SingleChildScrollView(
                  controller: _lado,
                  scrollDirection: Axis.horizontal,
                  child: SizedBox(width: total, height: c.maxHeight, child: vertical),
                ),
              );
            },
          ),
        ),
      ],
    ),
  );

  Widget _formulario() => VentanaFormulario(
    incrustada: true,
    sinCabecera: true,
    sinPie: true,
    titulo: widget.titulo,
    onGuardar: _descargar,
    campos: [
      Bloque('Encabezado', primero: true, [
        campo('Título', titulo),
        campo(widget.nombreDescripcion, descripcion, lineas: 3),
      ]),
      Bloque(widget.nombreCuerpo, [
        campo(widget.nombreCuerpo, cuerpo, lineas: 4),
        if (widget.conMaterial) campo('Material y repuestos', material, lineas: 2),
      ]),
      Bloque('Notas', descripcion: 'Se añaden al final del PDF.', [campo('Notas', notas, lineas: 3, hint: 'Opcional')]),
      Bloque('Fotos', [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (var n = 0; n < widget.e.fotos.length; n++) _foto(n),
            BotonAccion(
              leyendo ? 'Leyendo…' : 'Añadir fotos',
              icono: Icons.add_a_photo_outlined,
              onPressed: () {
                if (!leyendo && !descargando) _fotos();
              },
            ),
          ],
        ),
      ]),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final pantalla = MediaQuery.sizeOf(context);
    final ancho = pantalla.width > 980;
    final form = _formulario();
    return Dialog.fullscreen(
      backgroundColor: P.superficie,
      child: CallbackShortcuts(
        bindings: {
          for (final control in [true, false]) ...{
            SingleActivator(LogicalKeyboardKey.equal, control: control, meta: !control): () => _zoom(1.2),
            SingleActivator(LogicalKeyboardKey.add, control: control, meta: !control): () => _zoom(1.2),
            SingleActivator(LogicalKeyboardKey.minus, control: control, meta: !control): () => _zoom(1 / 1.2),
            SingleActivator(LogicalKeyboardKey.digit0, control: control, meta: !control): () => _ajustar(0),
            SingleActivator(LogicalKeyboardKey.keyP, control: control, meta: !control): _imprimir,
          },
        },
        child: Focus(
          autofocus: true,
          onKeyEvent: (_, k) {
            // F alterna la pantalla grande, salvo escribiendo en un campo.
            if (k is KeyDownEvent &&
                k.logicalKey == LogicalKeyboardKey.keyF &&
                FocusManager.instance.primaryFocus?.context?.widget is! EditableText) {
              setState(() => panel = !panel);
              return KeyEventResult.handled;
            }
            return KeyEventResult.ignored;
          },
          child: Column(
            children: [
              _barra(),
              Expanded(
                child: ancho
                    ? Row(
                        children: [
                          Expanded(child: _vistaPrevia()),
                          // El panel de retoques se desliza hacia fuera en pantalla grande.
                          AnimatedContainer(
                            duration: const Duration(milliseconds: 260),
                            curve: Curves.easeOutCubic,
                            width: panel ? 440 : 0,
                            foregroundDecoration: BoxDecoration(
                              border: Border(left: BorderSide(color: P.borde)),
                            ),
                            child: ClipRect(
                              child: OverflowBox(
                                alignment: Alignment.centerLeft,
                                minWidth: 440,
                                maxWidth: 440,
                                child: form,
                              ),
                            ),
                          ),
                        ],
                      )
                    : Column(
                        children: [
                          Expanded(child: _vistaPrevia()),
                          if (panel) SizedBox(height: pantalla.height * .45, child: form),
                        ],
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
