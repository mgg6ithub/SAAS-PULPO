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
import '../shell.dart' show AsaBarra;
import '../theme.dart';
import '../widgets.dart';

/// Un PDF por revisar: qué se ve arriba, cómo se llama el archivo, lo que se puede retocar y cómo se genera.
class RevisionPdf {
  final String titulo, archivo, nombreDescripcion, nombreCuerpo;
  final EdicionPdf edicion;
  final Future<Uint8List> Function(EdicionPdf) generar;
  final bool conMaterial;
  const RevisionPdf({
    required this.titulo,
    required this.archivo,
    required this.edicion,
    required this.generar,
    this.nombreDescripcion = 'Descripción',
    this.nombreCuerpo = 'Trabajo realizado',
    this.conMaterial = false,
  });
}

/// Antes de descargar un PDF: a la izquierda se ve tal cual saldrá; a la derecha se retocan sus textos y fotos.
/// Lo retocado solo cambia el PDF, no la orden ni la incidencia guardadas. Con [total] y [cargar], Anterior y
/// Siguiente pasan a los PDF de al lado (p. ej. el parte de la OT siguiente) sin cerrar la vista.
Future<void> revisarPdf(
  BuildContext context, {
  required String titulo,
  required String archivo,
  required EdicionPdf edicion,
  required Future<Uint8List> Function(EdicionPdf) generar,
  String nombreDescripcion = 'Descripción',
  String nombreCuerpo = 'Trabajo realizado',
  bool conMaterial = false,
  int indice = 0,
  int total = 1,
  Future<RevisionPdf?> Function(int)? cargar,
}) => showDialog(
  context: context,
  barrierColor: P.velo(),
  builder: (_) => _RevisarPdf(
    RevisionPdf(
      titulo: titulo,
      archivo: archivo,
      edicion: edicion,
      generar: generar,
      nombreDescripcion: nombreDescripcion,
      nombreCuerpo: nombreCuerpo,
      conMaterial: conMaterial,
    ),
    indice: indice,
    total: total,
    cargar: cargar,
  ),
);

class _RevisarPdf extends StatefulWidget {
  final RevisionPdf inicial;
  final int indice, total;
  final Future<RevisionPdf?> Function(int)? cargar;
  const _RevisarPdf(this.inicial, {required this.indice, required this.total, this.cargar});

  @override
  State<_RevisarPdf> createState() => _RevisarPdfState();
}

class _RevisarPdfState extends State<_RevisarPdf> {
  late RevisionPdf r = widget.inicial;
  late int indice = widget.indice;
  final titulo = TextEditingController(), descripcion = TextEditingController(), cuerpo = TextEditingController();
  final material = TextEditingController(), notas = TextEditingController();
  final _repintar = Repintar();
  bool descargando = false, leyendo = false, pasando = false;

  List<TextEditingController> get _campos => [titulo, descripcion, cuerpo, material, notas];

  @override
  void initState() {
    super.initState();
    _rellenar();
    for (final c in _campos) {
      c.addListener(_repintar.pedir);
    }
  }

  @override
  void dispose() {
    for (final c in _campos) {
      c.dispose();
    }
    _repintar.dispose();
    super.dispose();
  }

  void _rellenar() {
    final e = r.edicion;
    titulo.text = e.titulo;
    descripcion.text = e.descripcion;
    cuerpo.text = e.cuerpo;
    material.text = e.material;
    notas.text = e.notas;
  }

  void _volcar() => r.edicion
    ..titulo = titulo.text.trim()
    ..descripcion = descripcion.text.trim()
    ..cuerpo = cuerpo.text.trim()
    ..material = material.text.trim()
    ..notas = notas.text.trim();

  Future<Uint8List> _generar() {
    _volcar();
    return r.generar(r.edicion);
  }

  Future<void> _ir(int n) async {
    final cargar = widget.cargar;
    if (cargar == null || pasando || n < 0 || n >= widget.total) return;
    setState(() => pasando = true);
    RevisionPdf? siguiente;
    try {
      siguiente = await cargar(n);
    } catch (err) {
      debugPrint('Pultec: no se pudo abrir el PDF de al lado: $err');
    }
    if (!mounted) return;
    setState(() {
      pasando = false;
      if (siguiente != null) {
        r = siguiente;
        indice = n;
      }
    });
    if (siguiente == null) return avisoAbajo(context, 'No se ha podido abrir');
    _rellenar();
    _repintar.ya();
  }

  Future<void> _fotos() async {
    final res = await FilePicker.platform.pickFiles(type: FileType.image, allowMultiple: true, withData: true);
    if (res == null || !mounted) return;
    setState(() => leyendo = true);
    try {
      for (final f in res.files) {
        if (f.bytes != null) r.edicion.fotos.add(await comprimirFoto(f.bytes!));
      }
    } catch (_) {
      if (mounted) avisoAbajo(context, 'No se pudo leer la foto.');
    }
    if (!mounted) return;
    setState(() => leyendo = false);
    _repintar.ya();
  }

  void _quitarFoto(int n) {
    setState(() => r.edicion.fotos.removeAt(n));
    _repintar.ya();
  }

  Future<void> _descargar() async {
    if (descargando || leyendo) return;
    setState(() => descargando = true);
    try {
      await descargar(await _generar(), r.archivo, 'application/pdf');
      // Revisando varios, se queda abierta para seguir con el siguiente.
      if (mounted && widget.total <= 1) return Navigator.pop(context);
      if (mounted) avisoAbajo(context, 'PDF descargado');
    } catch (err) {
      debugPrint('Pultec: no se pudo crear el PDF: $err');
      if (mounted) avisoAbajo(context, 'No se pudo crear el PDF');
    }
    if (mounted) setState(() => descargando = false);
  }

  /// Foto con una X arriba a la derecha para quitarla del PDF.
  Widget _foto(int n) => SizedBox(
    width: 84,
    height: 84,
    child: Stack(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(P.radio),
          child: Image.memory(r.edicion.fotos[n], width: 84, height: 84, fit: BoxFit.cover),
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

  Widget _formulario() => VentanaFormulario(
    key: ValueKey(indice),
    incrustada: true,
    sinCabecera: true,
    sinPie: true,
    titulo: r.titulo,
    onGuardar: _descargar,
    campos: [
      Bloque('Encabezado', primero: true, [
        campo('Título', titulo),
        campo(r.nombreDescripcion, descripcion, lineas: 3),
      ]),
      Bloque(r.nombreCuerpo, [
        campo(r.nombreCuerpo, cuerpo, lineas: 4),
        if (r.conMaterial) campo('Material y repuestos', material, lineas: 2),
      ]),
      Bloque('Notas', descripcion: 'Se añaden al final del PDF.', [
        campo('Notas', notas, lineas: 3, hint: 'Opcional'),
      ]),
      Bloque('Fotos', [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (var n = 0; n < r.edicion.fotos.length; n++) _foto(n),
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
  Widget build(BuildContext context) => VisorPdf(
    titulo: r.titulo,
    subtitulo: r.archivo,
    archivo: r.archivo,
    generar: _generar,
    repintar: _repintar,
    indice: indice,
    total: widget.total,
    onIr: widget.cargar == null ? null : _ir,
    panel: _formulario(),
    principal: BotonPrimario(
      descargando ? 'Descargando…' : 'Descargar PDF',
      icono: Icons.download_rounded,
      conIcono: true,
      onPressed: _descargar,
    ),
  );
}

/// Avisa al [VisorPdf] de que rehaga la vista previa: [pedir] espera a que se deje de teclear; [ya], al momento.
class Repintar extends ChangeNotifier {
  Timer? _espera;
  bool inmediato = false;

  void pedir() {
    _espera?.cancel();
    _espera = Timer(const Duration(milliseconds: 450), () {
      inmediato = false;
      notifyListeners();
    });
  }

  void ya() {
    _espera?.cancel();
    inmediato = true;
    notifyListeners();
  }

  @override
  void dispose() {
    _espera?.cancel();
    super.dispose();
  }
}

/// Vista de un PDF a pantalla completa: arriba el título, Anterior y Siguiente (si hay varios), imprimir, pantalla
/// grande, [acciones], [principal] y cerrar; a la izquierda el PDF con páginas, zoom y ajuste; a la derecha [panel].
/// La usan la revisión de PDF de OT e incidencias y la revisión de partes de trabajo.
class VisorPdf extends StatefulWidget {
  final String titulo, subtitulo, archivo;
  final Future<Uint8List> Function() generar;
  final Listenable? repintar;
  final Widget? panel, principal;
  final List<Widget> acciones;

  /// Posición en la lista que se revisa y cuántos hay; con [onIr], Anterior y Siguiente.
  final int indice, total;
  final ValueChanged<int>? onIr;

  /// Al cerrar (por defecto, se cierra la ventana).
  final VoidCallback? onCerrar;
  const VisorPdf({
    super.key,
    required this.titulo,
    required this.subtitulo,
    required this.archivo,
    required this.generar,
    this.repintar,
    this.panel,
    this.principal,
    this.acciones = const [],
    this.indice = 0,
    this.total = 1,
    this.onIr,
    this.onCerrar,
  });

  @override
  State<VisorPdf> createState() => _VisorPdfState();
}

class _VisorPdfState extends State<VisorPdf> {
  List<Uint8List> paginas = [];

  /// Tamaño de cada página al 100 % (en píxeles lógicos).
  List<Size> tamanos = [];
  bool fallo = false, imprimiendo = false;

  /// Panel de la derecha; sin él, el PDF ocupa toda la pantalla.
  bool panel = true;

  /// 0 = tamaño real (100 %, de serie), 1 = al ancho del visor, 2 = página entera, null = zoom puesto a mano ([zoom]).
  int? ajuste = 0;
  int ultimoAjuste = 0;

  /// Ancho del panel de la derecha: se cambia arrastrando su borde (raya morada, como la barra lateral).
  final _anchoPanel = ValueNotifier(440.0);
  bool _arrastrando = false;
  double _x0 = 0, _ancho0 = 0;
  double zoom = 1;
  int _version = 0;
  static const _dpi = 144.0, _relleno = 24.0, _hueco = 16.0, _zoomMin = .25, _zoomMax = 4.0;
  final _scroll = ScrollController(), _lado = ScrollController();
  final _actual = ValueNotifier(0), _porcentaje = ValueNotifier(100);
  Size _visor = Size.zero;

  bool get _varios => widget.onIr != null && widget.total > 1;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_alDesplazar);
    widget.repintar?.addListener(_pintar);
    _pintar();
  }

  @override
  void didUpdateWidget(VisorPdf old) {
    super.didUpdateWidget(old);
    if (old.repintar != widget.repintar) {
      old.repintar?.removeListener(_pintar);
      widget.repintar?.addListener(_pintar);
    }
    // Otro PDF de la lista: se empieza por arriba.
    if (old.indice != widget.indice && _scroll.hasClients) _scroll.jumpTo(0);
  }

  @override
  void dispose() {
    widget.repintar?.removeListener(_pintar);
    _scroll.dispose();
    _lado.dispose();
    _actual.dispose();
    _porcentaje.dispose();
    _anchoPanel.dispose();
    super.dispose();
  }

  Future<void> _pintar() async {
    final v = ++_version;
    try {
      final bytes = await widget.generar();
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

  void _cerrar() => widget.onCerrar != null ? widget.onCerrar!() : Navigator.pop(context);

  void _ir(int n) {
    if (!_varios || n < 0 || n >= widget.total) return;
    widget.onIr!(n);
  }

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

  void _irPagina(int n) {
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
    if (ajuste == 0) return 1;
    if (tamanos.isEmpty || _visor.isEmpty || ajuste == null) return zoom;
    final t = tamanos.first;
    final e = ajuste == 1 ? (_visor.width - 2 * _relleno) / t.width : (_visor.height - 2 * _relleno) / t.height;
    return e.clamp(_zoomMin, _zoomMax);
  }

  /// Acerca o aleja de 10 en 10 % (desde un ajuste raro, al múltiplo de 10 siguiente: 95 → 100 o 90).
  void _zoom(int paso) => setState(() {
    final p = (_escala * 100).round();
    final n = paso > 0 ? (p ~/ 10 + 1) * 10 : ((p + 9) ~/ 10 - 1) * 10;
    zoom = (n / 100).clamp(_zoomMin, _zoomMax);
    ajuste = null;
  });

  void _ajustar(int a) => setState(() {
    ajuste = a;
    ultimoAjuste = a;
  });

  Future<void> _imprimir() async {
    if (imprimiendo) return;
    setState(() => imprimiendo = true);
    try {
      final bytes = await widget.generar();
      await Printing.layoutPdf(name: widget.archivo, onLayout: (_) async => bytes);
    } catch (err) {
      debugPrint('Pultec: no se pudo imprimir el PDF: $err');
      if (mounted) avisoAbajo(context, 'No se pudo imprimir el PDF');
    }
    if (mounted) setState(() => imprimiendo = false);
  }

  /// Barra de arriba: título a la izquierda; Anterior y Siguiente, imprimir, pantalla grande, las acciones, la
  /// principal y cerrar a la derecha.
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
                _varios ? '${widget.subtitulo}   ${widget.indice + 1} de ${widget.total}' : widget.subtitulo,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(color: P.textoSuave),
              ),
            ],
          ),
        ),
        const SizedBox(width: 12),
        if (_varios) ...[
          BotonAccion(
            'Anterior',
            icono: Icons.chevron_left_rounded,
            tooltip: 'Anterior (←)',
            onPressed: () => _ir(widget.indice - 1),
          ),
          const SizedBox(width: 8),
          BotonAccion(
            'Siguiente',
            icono: Icons.chevron_right_rounded,
            tooltip: 'Siguiente (→)',
            onPressed: () => _ir(widget.indice + 1),
          ),
          const SizedBox(width: 16),
        ],
        BotonAccion(
          imprimiendo ? 'Preparando…' : 'Imprimir',
          icono: Icons.print_outlined,
          tooltip: 'Imprimir (Ctrl P)',
          soloIcono: true,
          onPressed: _imprimir,
        ),
        if (widget.panel != null) ...[
          const SizedBox(width: 8),
          BotonAccion(
            panel ? 'Pantalla grande' : 'Editar',
            icono: panel ? Icons.open_in_full_rounded : Icons.edit_outlined,
            tooltip: panel ? 'Ver solo el PDF (F)' : 'Volver a editar (F)',
            soloIcono: true,
            onPressed: () => setState(() => panel = !panel),
          ),
        ],
        for (final a in widget.acciones) ...[const SizedBox(width: 8), a],
        if (widget.principal != null) ...[const SizedBox(width: 8), widget.principal!],
        const SizedBox(width: 8),
        IconButton(
          tooltip: 'Cerrar (Esc)',
          onPressed: _cerrar,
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
            onPressed: () => _irPagina(_actual.value - 1),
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
            onPressed: () => _irPagina(_actual.value + 1),
          ),
          const Spacer(),
          BotonAccion('Alejar (Ctrl −)', icono: Icons.remove_rounded, soloIcono: true, onPressed: () => _zoom(-1)),
          SizedBox(
            width: 64,
            child: ValueListenableBuilder(
              valueListenable: _porcentaje,
              builder: (_, p, _) => Text('$p %', textAlign: TextAlign.center, style: cifras),
            ),
          ),
          BotonAccion('Acercar (Ctrl +)', icono: Icons.add_rounded, soloIcono: true, onPressed: () => _zoom(1)),
          const SizedBox(width: 8),
          SizedBox(
            width: 250,
            child: Pestanas(
              compactas: true,
              opciones: const ['100 %', 'Ancho', 'Página'],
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
          // La barra de desplazamiento, separada del borde.
          child: ScrollbarTheme(
            data: ScrollbarTheme.of(context).copyWith(crossAxisMargin: 6, mainAxisMargin: 6),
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
        ),
      ],
    ),
  );

  /// Teclas sueltas (F, flechas) solo si no se está escribiendo en un campo.
  bool get _escribiendo => FocusManager.instance.primaryFocus?.context?.widget is EditableText;

  @override
  Widget build(BuildContext context) {
    final pantalla = MediaQuery.sizeOf(context);
    final ancho = pantalla.width > 980;
    final form = widget.panel;
    return Dialog.fullscreen(
      backgroundColor: P.superficie,
      child: CallbackShortcuts(
        bindings: {
          for (final control in [true, false]) ...{
            SingleActivator(LogicalKeyboardKey.equal, control: control, meta: !control): () => _zoom(1),
            SingleActivator(LogicalKeyboardKey.add, control: control, meta: !control): () => _zoom(1),
            SingleActivator(LogicalKeyboardKey.minus, control: control, meta: !control): () => _zoom(-1),
            SingleActivator(LogicalKeyboardKey.digit0, control: control, meta: !control): () => _ajustar(0),
            SingleActivator(LogicalKeyboardKey.keyP, control: control, meta: !control): _imprimir,
          },
        },
        child: Focus(
          autofocus: true,
          onKeyEvent: (_, k) {
            if (k is! KeyDownEvent || _escribiendo) return KeyEventResult.ignored;
            if (k.logicalKey == LogicalKeyboardKey.keyF && form != null) {
              setState(() => panel = !panel);
            } else if (k.logicalKey == LogicalKeyboardKey.arrowLeft && _varios) {
              _ir(widget.indice - 1);
            } else if (k.logicalKey == LogicalKeyboardKey.arrowRight && _varios) {
              _ir(widget.indice + 1);
            } else {
              return KeyEventResult.ignored;
            }
            return KeyEventResult.handled;
          },
          child: Column(
            children: [
              _barra(),
              Expanded(
                child: form == null
                    ? _vistaPrevia()
                    : ancho
                    ? ValueListenableBuilder(
                        valueListenable: _anchoPanel,
                        builder: (context, w, _) => Row(
                          children: [
                            Expanded(child: _vistaPrevia()),
                            // El panel se desliza hacia fuera en pantalla grande; su borde se arrastra.
                            AnimatedContainer(
                              duration: _arrastrando ? Duration.zero : const Duration(milliseconds: 260),
                              curve: Curves.easeOutCubic,
                              width: panel ? w : 0,
                              foregroundDecoration: BoxDecoration(
                                border: Border(left: BorderSide(color: P.borde)),
                              ),
                              child: Stack(
                                children: [
                                  Positioned.fill(
                                    child: ClipRect(
                                      child: OverflowBox(
                                        alignment: Alignment.centerLeft,
                                        minWidth: w,
                                        maxWidth: w,
                                        child: form,
                                      ),
                                    ),
                                  ),
                                  if (panel)
                                    Positioned(
                                      top: 0,
                                      bottom: 0,
                                      left: 0,
                                      width: 10,
                                      child: AsaBarra(
                                        derecha: true,
                                        onInicio: (x) {
                                          _arrastrando = true;
                                          _x0 = x;
                                          _ancho0 = w;
                                        },
                                        onMover: (x) =>
                                            _anchoPanel.value = (_ancho0 - (x - _x0)).clamp(340.0, pantalla.width * .6),
                                        onFin: () => _arrastrando = false,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ],
                        ),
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
