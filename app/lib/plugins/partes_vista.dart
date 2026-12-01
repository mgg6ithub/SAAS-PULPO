import 'package:flutter/material.dart';

import '../forms.dart';
import '../informes.dart' show partePdf;
import '../models.dart';
import '../screens/vista_previa_pdf.dart' show Repintar, VisorPdf;
import '../store.dart';
import '../theme.dart';
import '../widgets.dart';
import 'hoja_partes.dart';
import 'partes.dart';
import 'preciario.dart' show abrirPreciario;

/// Vista del plugin Partes de trabajo (barra lateral, debajo de la raya de los plugins): los partes que mandan los
/// técnicos, mes a mes. Al tocar uno se abre su revisión, que pasa de uno a otro para validarlos o rechazarlos.
class PartesPagina extends StatefulWidget {
  const PartesPagina({super.key});

  @override
  State<PartesPagina> createState() => _PartesPaginaState();
}

class _PartesPaginaState extends State<PartesPagina> {
  DateTime mes = DateTime(DateTime.now().year, DateTime.now().month);

  /// 0 pendientes, 1 validados, 2 rechazados, 3 todos.
  int filtro = 0;
  String q = '';
  List<ParteTrabajo> partes = [];
  bool cargando = true, fallo = false;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    setState(() {
      cargando = true;
      fallo = false;
    });
    try {
      final filas = await store.nube!.partesTrabajo(mes, DateTime(mes.year, mes.month + 1, 0));
      if (!mounted) return;
      setState(() {
        partes = [for (final f in filas) ParteTrabajo.fromFila(f)];
        cargando = false;
      });
    } catch (e) {
      debugPrint('Pultec: no se pudieron leer los partes: $e');
      if (mounted) {
        setState(() {
          cargando = false;
          fallo = true;
        });
      }
    }
  }

  void _mover(int n) {
    mes = DateTime(mes.year, mes.month + n);
    _cargar();
  }

  String _nombre(ParteTrabajo p) => store.trabajador(p.trabajadorId)?.nombreCompleto ?? 'Operario';

  List<ParteTrabajo> get _lista {
    final t = q.toLowerCase();
    return partes.where((p) {
      if (filtro < 3 && p.estado.index != filtro) return false;
      return '${_nombre(p)} ${p.proyectos} ${p.vehiculo}'.toLowerCase().contains(t);
    }).toList()..sort((a, b) {
      // Lo más reciente arriba; el mismo día, por operario.
      final f = b.fecha.compareTo(a.fecha);
      return f != 0 ? f : _nombre(a).toLowerCase().compareTo(_nombre(b).toLowerCase());
    });
  }

  Future<void> _revisar(List<ParteTrabajo> lista, int i) async {
    await revisarPartes(context, lista, i);
    if (mounted) _cargar();
  }

  Future<void> _nuevo() async {
    await abrirParte(context);
    if (mounted) _cargar();
  }

  @override
  Widget build(BuildContext context) {
    final lista = _lista;
    int cuantos(EstadoParte e) => partes.where((p) => p.estado == e).length;
    return Padding(
      padding: margenPagina,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          BarraVista(
            izquierda: [
              const TituloVista('Partes de trabajo'),
              Pestanas(
                opciones: [
                  for (final e in EstadoParte.values)
                    '${e == EstadoParte.pendiente ? 'Pendientes' : '${e.etiqueta}s'} ${cuantos(e)}',
                  'Todos',
                ],
                colores: [for (final e in EstadoParte.values) e.color, null],
                seleccion: filtro,
                onChanged: (i) => setState(() => filtro = i),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  BotonAccion(
                    'Mes anterior',
                    icono: Icons.chevron_left_rounded,
                    soloIcono: true,
                    onPressed: () => _mover(-1),
                  ),
                  SizedBox(
                    width: 132,
                    child: Text(
                      '${nombresMes[mes.month - 1]} ${mes.year}',
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                  BotonAccion(
                    'Mes siguiente',
                    icono: Icons.chevron_right_rounded,
                    soloIcono: true,
                    onPressed: () => _mover(1),
                  ),
                ],
              ),
            ],
            derecha: [Buscador(hint: 'Buscar operario o proyecto…', onChanged: (v) => setState(() => q = v))],
            principal: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                BotonAccion(
                  'Preciario',
                  icono: Icons.euro_rounded,
                  tooltip: 'Categorías de operario y precio de horas, dietas y pluses',
                  onPressed: () => abrirPreciario(context),
                ),
                const SizedBox(width: 8),
                BotonAccion(
                  'Excel del mes',
                  icono: Icons.table_view_outlined,
                  tooltip: 'Ver y descargar el Excel del mes',
                  onPressed: () => abrirVistaPreviaPartes(context, mes: mes),
                ),
                const SizedBox(width: 8),
                BotonPrimario('Nuevo parte', conIcono: true, tecla: 'N', onPressed: _nuevo),
              ],
            ),
          ),
          const SizedBox(height: huecoVista),
          Expanded(
            child: cargando && partes.isEmpty
                ? const Center(child: CircularProgressIndicator())
                : fallo
                ? Vacio(
                    icono: Icons.cloud_off_outlined,
                    titulo: 'No se han podido traer los partes',
                    texto: 'Revisa la conexión.',
                    accion: BotonAccion('Reintentar', onPressed: _cargar),
                  )
                : lista.isEmpty
                ? Vacio(
                    icono: Icons.edit_note_rounded,
                    titulo: const [
                      'Sin partes pendientes',
                      'Sin partes validados',
                      'Sin partes rechazados',
                      'Sin partes',
                    ][filtro],
                    texto: 'Los partes que rellenen los técnicos aparecen aquí para revisarlos.',
                  )
                : _TablaPartes(lista, onTap: (i) => _revisar(lista, i), nombre: _nombre),
          ),
        ],
      ),
    );
  }
}

class _TablaPartes extends StatelessWidget {
  final List<ParteTrabajo> lista;
  final ValueChanged<int> onTap;
  final String Function(ParteTrabajo) nombre;
  const _TablaPartes(this.lista, {required this.onTap, required this.nombre});

  @override
  Widget build(BuildContext context) => SegunTamano(
    clave: (box) => (box.maxWidth > 980, box.maxWidth > 640),
    builder: (context, box) {
      final ancho = box.maxWidth > 980, medio = box.maxWidth > 640;
      return Tabla(
        id: 'partes',
        menuColumnas: medio,
        columnas: [
          const Col('Operario', flex: 3, fija: true),
          const Col('Fecha', ancho: 140),
          if (ancho) const Col('Proyectos', flex: 3),
          if (medio) const Col('Horas', ancho: 120),
          if (ancho) const Col('Vehículo', ancho: 130),
          if (medio) const Col('Estado', ancho: 150),
        ],
        filas: lista.length,
        celdas: (i) {
          final p = lista[i];
          final w = store.trabajador(p.trabajadorId);
          final horas = p.normales + p.extras;
          return [
            Row(
              children: [
                if (w != null) ...[
                  Avatar(inicialesDe(w.nombreCompleto), colorPaleta(w.color), size: 22),
                  const SizedBox(width: 10),
                ],
                Expanded(child: celdaTexto(nombre(p), negrita: true)),
              ],
            ),
            celdaTexto(fecha(p.fecha), suave: true),
            if (ancho) celdaTexto(p.descanso ? 'Descanso' : p.proyectos, suave: true),
            if (medio) celdaTexto(p.descanso ? '-' : '${horasTexto(horas)} h', suave: true),
            if (ancho) celdaTexto(p.vehiculo, suave: true),
            if (medio)
              Align(alignment: Alignment.centerLeft, child: Pill(p.estado.etiqueta, p.estado.color, punto: true)),
          ];
        },
        onTap: onTap,
        pie: pieTabla(lista.length, lista.length == 1 ? 'parte' : 'partes'),
      );
    },
  );
}

/// Revisión de partes a pantalla completa: el parte en PDF a la izquierda y, a la derecha, sus datos para corregirlos
/// y una nota para el técnico. Validar o Rechazar guarda y pasa al siguiente; Anterior y Siguiente (o las flechas)
/// se mueven por la lista guardando antes lo corregido. Al técnico le llega qué se le ha cambiado.
Future<void> revisarPartes(BuildContext context, List<ParteTrabajo> lista, int indice) =>
    showDialog(context: context, barrierColor: P.velo(), builder: (_) => _RevisarPartes(lista, indice));

class _RevisarPartes extends StatefulWidget {
  final List<ParteTrabajo> lista;
  final int indice;
  const _RevisarPartes(this.lista, this.indice);

  @override
  State<_RevisarPartes> createState() => _RevisarPartesState();
}

class _RevisarPartesState extends State<_RevisarPartes> {
  late int indice = widget.indice;
  late ParteTrabajo p, original;
  final nota = TextEditingController();
  final _repintar = Repintar();
  bool guardando = false;

  @override
  void initState() {
    super.initState();
    _abrir(indice);
    nota.addListener(_repintar.pedir);
  }

  @override
  void dispose() {
    nota.dispose();
    _repintar.dispose();
    super.dispose();
  }

  void _abrir(int n) {
    indice = n;
    original = widget.lista[n];
    p = original.copia()
      ..revisadoAt = original.revisadoAt
      ..cambiadoAt = original.cambiadoAt;
    nota.text = original.notaRevision;
  }

  String get _nombre => store.trabajador(p.trabajadorId)?.nombreCompleto ?? 'Operario';

  bool get _tocado => cambiosParte(original, p).isNotEmpty || nota.text.trim() != original.notaRevision;

  /// Guarda lo corregido con [estado] (por defecto, el que tenía). Devuelve si ha ido bien.
  Future<bool> _guardar([EstadoParte? estado]) async {
    final id = p.id;
    if (id == null) return false;
    final e = estado ?? p.estado;
    final cambios = cambiosParte(original, p);
    setState(() => guardando = true);
    try {
      await store.nube!.revisarParte(id, fila: p.toFila(), estado: e.name, nota: nota.text.trim(), cambios: cambios);
      p
        ..estado = e
        ..notaRevision = nota.text.trim();
      if (cambios.isNotEmpty) p.cambios = cambios;
      widget.lista[indice] = p;
      original = p.copia();
      if (mounted) setState(() => guardando = false);
      return true;
    } catch (err) {
      debugPrint('Pultec: no se pudo guardar la revisión del parte: $err');
      if (mounted) {
        setState(() => guardando = false);
        avisoAbajo(context, 'No se ha podido guardar. Inténtalo de nuevo.');
      }
      return false;
    }
  }

  Future<void> _ir(int n) async {
    if (guardando || n < 0 || n >= widget.lista.length) return;
    if (_tocado && !await _guardar()) return;
    if (!mounted) return;
    setState(() => _abrir(n));
    _repintar.ya();
  }

  /// Valida o rechaza y pasa al siguiente (al acabar la lista, se queda en el último).
  Future<void> _decidir(EstadoParte e) async {
    if (guardando) return;
    if (e == EstadoParte.rechazado && nota.text.trim().isEmpty) {
      return avisoAbajo(context, 'Escribe en la nota qué tiene que corregir el técnico');
    }
    if (!await _guardar(e) || !mounted) return;
    avisoAbajo(context, 'Parte de $_nombre ${e == EstadoParte.validado ? 'validado' : 'rechazado'}');
    if (indice < widget.lista.length - 1) {
      setState(() => _abrir(indice + 1));
    } else {
      setState(() {});
    }
    _repintar.ya();
  }

  Future<void> _cerrar() async {
    if (_tocado && !await _guardar()) return;
    if (mounted) Navigator.pop(context);
  }

  /// Los datos del parte para corregirlos; primero, un bloque con su estado y la nota para el técnico.
  Widget _panel() => FormularioParte(
    key: ValueKey(p.id),
    parte: p,
    dia: p.fecha,
    trabajadorId: p.trabajadorId,
    onCambio: _repintar.pedir,
    revision: Bloque(
      'Revisión',
      primero: true,
      descripcion: p.cambios.isEmpty ? null : 'Corregido: ${p.cambios.join(', ').toLowerCase()}.',
      [
        Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: Align(alignment: Alignment.centerLeft, child: Pill(p.estado.etiqueta, p.estado.color, punto: true)),
        ),
        campo('Nota para el técnico', nota, lineas: 2, hint: 'Obligatoria al rechazar'),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: false,
    onPopInvokedWithResult: (hecho, _) {
      if (!hecho) _cerrar();
    },
    child: VisorPdf(
      titulo: 'Parte de $_nombre',
      subtitulo: fecha(p.fecha),
      archivo: 'Parte $_nombre ${fecha(p.fecha)}.pdf',
      generar: () => partePdf(p..notaRevision = nota.text.trim()),
      repintar: _repintar,
      indice: indice,
      total: widget.lista.length,
      onIr: _ir,
      onCerrar: _cerrar,
      panel: _panel(),
      acciones: [
        BotonAccion(
          'Rechazar',
          icono: Icons.close_rounded,
          tooltip: 'Rechazar y pasar al siguiente',
          color: p.estado == EstadoParte.rechazado ? P.rojo : null,
          onPressed: () => _decidir(EstadoParte.rechazado),
        ),
      ],
      // Ya validado: deja de ser el botón verde y dice que lo está.
      principal: p.estado == EstadoParte.validado
          ? BotonAccion(
              'Validado',
              icono: Icons.check_rounded,
              tooltip: 'Este parte ya está validado',
              onPressed: () => _decidir(EstadoParte.validado),
            )
          : BotonPrimario(
              guardando ? 'Guardando…' : 'Validar',
              icono: Icons.check_rounded,
              conIcono: true,
              color: P.verde,
              onPressed: () => _decidir(EstadoParte.validado),
            ),
    ),
  );
}

/// Portal del técnico, pestaña «Partes de trabajo» (solo con el plugin activo): todos sus partes con su estado,
/// la nota de la oficina y qué le ha corregido. Al tocar uno se abre para verlo o corregirlo.
class MisPartes extends StatefulWidget {
  final Trabajador w;

  /// En el móvil, las pestañas del portal (Órdenes, Incidencias…) en lugar del título.
  final Widget? pestanas;
  const MisPartes(this.w, {super.key, this.pestanas});

  @override
  State<MisPartes> createState() => _MisPartesState();
}

class _MisPartesState extends State<MisPartes> {
  List<ParteTrabajo> partes = [];
  bool cargando = true, fallo = false;

  @override
  void initState() {
    super.initState();
    _cargar();
    misPartes.addListener(_cargar);
  }

  @override
  void dispose() {
    misPartes.removeListener(_cargar);
    super.dispose();
  }

  Future<void> _cargar() async {
    try {
      final filas = await store.nube!.partesTrabajo(DateTime(2000), hoy(), trabajadorId: widget.w.id);
      if (!mounted) return;
      setState(() {
        partes = [for (final f in filas) ParteTrabajo.fromFila(f)]..sort((a, b) => b.fecha.compareTo(a.fecha));
        cargando = false;
        fallo = false;
      });
    } catch (e) {
      debugPrint('Pultec: no se pudieron leer tus partes: $e');
      if (mounted) {
        setState(() {
          cargando = false;
          fallo = true;
        });
      }
    }
  }

  Future<void> _abrir([DateTime? dia]) async {
    await abrirParte(context, trabajadorId: widget.w.id, dia: dia);
    if (mounted) _cargar();
  }

  /// Lo que dijo o cambió la oficina, en una línea.
  String _revision(ParteTrabajo p) => [
    if (p.cambios.isNotEmpty) 'Corregido: ${p.cambios.join(', ').toLowerCase()}',
    if (p.notaRevision.isNotEmpty) p.notaRevision,
  ].join('. ');

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      BarraVista(
        izquierda: [widget.pestanas ?? const TituloVista('Partes de trabajo')],
        derecha: const [],
        principal: BotonPrimario('Parte de hoy', icono: Icons.edit_note_rounded, conIcono: true, onPressed: _abrir),
      ),
      const SizedBox(height: huecoVista),
      Expanded(
        child: cargando
            ? const Center(child: CircularProgressIndicator())
            : fallo
            ? Vacio(
                icono: Icons.cloud_off_outlined,
                titulo: 'No se han podido traer tus partes',
                texto: 'Revisa la conexión.',
                accion: BotonAccion('Reintentar', onPressed: _cargar),
              )
            : partes.isEmpty
            ? Vacio(
                icono: Icons.edit_note_rounded,
                titulo: 'Aún no has mandado partes',
                texto: 'Rellena el parte de cada día: aquí verás si la oficina lo valida o te corrige algo.',
              )
            : SegunTamano(
                clave: (box) => (box.maxWidth > 980, box.maxWidth > 640),
                builder: (context, box) {
                  final ancho = box.maxWidth > 980, medio = box.maxWidth > 640;
                  return Tabla(
                    columnas: [
                      const Col('Fecha', flex: 2, fija: true),
                      if (ancho) const Col('Proyectos', flex: 3),
                      if (medio) const Col('Horas', ancho: 100),
                      const Col('Estado', ancho: 140),
                      if (medio) const Col('Oficina', flex: 4),
                    ],
                    filas: partes.length,
                    celdas: (i) {
                      final p = partes[i];
                      return [
                        celdaTexto(fecha(p.fecha), negrita: true),
                        if (ancho) celdaTexto(p.descanso ? 'Descanso' : p.proyectos, suave: true),
                        if (medio) celdaTexto(p.descanso ? '-' : '${horasTexto(p.normales + p.extras)} h', suave: true),
                        Align(alignment: Alignment.centerLeft, child: Pill(p.estado.etiqueta, p.estado.color, punto: true)),
                        if (medio) celdaTexto(_revision(p), suave: true),
                      ];
                    },
                    onTap: (i) => _abrir(partes[i].fecha),
                    pie: pieTabla(partes.length, partes.length == 1 ? 'parte' : 'partes'),
                  );
                },
              ),
      ),
    ],
  );
}
