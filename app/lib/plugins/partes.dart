import 'dart:async';

import 'package:flutter/material.dart';

import '../forms.dart';
import '../models.dart';
import '../notificaciones.dart' show Aviso;
import 'preciario.dart' show nombrePlus, plusesDeOperario;
import '../store.dart';
import '../theme.dart';
import '../widgets.dart';

// ── Plugins ──
// Funciones extra que el admin activa por empresa en Ajustes generales → Plugins (tabla `plugins_empresa`).

/// Plugins que existen: id (el de la base), nombre y qué hace.
const pluginsDisponibles = <(String, String, String)>[
  (
    'partes_trabajo',
    'Partes de trabajo',
    'Cada técnico rellena el parte de su día (proyecto, horas, dietas, pluses y vehículo). Tú los revisas uno a uno '
        'en la vista Partes de la barra lateral, los corriges y los validas, y descargas el mes en Excel.',
  ),
];

/// Plugins activos de la empresa. Se cargan al entrar ([cargarPlugins]) y cambian al tocarlos en Ajustes.
final pluginsActivos = ValueNotifier<Set<String>>({});

Future<void> cargarPlugins() async {
  final n = store.nube;
  if (n == null) return;
  try {
    pluginsActivos.value = await n.pluginsActivos();
    cargarMisPartes();
  } catch (e) {
    debugPrint('Pultec: no se pudieron leer los plugins: $e');
  }
}

/// Partes del técnico con sesión de las dos últimas semanas, para avisarle de lo que la oficina ha revisado o
/// corregido ([avisosPartes]). Se refrescan cada pocos minutos mientras la app está abierta.
final misPartes = ValueNotifier<List<ParteTrabajo>>([]);
Timer? _refrescoPartes;

Future<void> cargarMisPartes() async {
  final n = store.nube, w = n?.trabajadorId;
  if (n == null || w == null || !partesActivos) return;
  _refrescoPartes ??= Timer.periodic(const Duration(minutes: 3), (_) => cargarMisPartes());
  try {
    final filas = await n.partesTrabajo(masDias(hoy(), -14), hoy(), trabajadorId: w);
    misPartes.value = [for (final f in filas) ParteTrabajo.fromFila(f)];
  } catch (e) {
    debugPrint('Pultec: no se pudieron leer tus partes: $e');
  }
}

/// Avisos del técnico sobre sus partes: validado, rechazado (con la nota) o corregido por la oficina (qué datos).
/// Al pulsarlos se abre el parte.
List<Aviso> avisosPartes(BuildContext Function() contexto) => [
  for (final p in misPartes.value)
    if (p.id != null && (p.estado != EstadoParte.pendiente || p.cambiadoAt != null))
      Aviso(
        id: 'parte-${p.id}-${p.estado.name}-${(p.cambiadoAt ?? p.revisadoAt)?.millisecondsSinceEpoch}',
        titulo: switch (p.estado) {
          EstadoParte.rechazado => 'La oficina ha rechazado tu parte del ${fecha(p.fecha)}',
          EstadoParte.validado when p.cambios.isNotEmpty =>
            'La oficina ha corregido y validado tu parte del ${fecha(p.fecha)}',
          EstadoParte.validado => 'La oficina ha validado tu parte del ${fecha(p.fecha)}',
          EstadoParte.pendiente => 'La oficina ha corregido tu parte del ${fecha(p.fecha)}',
        },
        detalle: [
          if (p.cambios.isNotEmpty) 'Cambiado: ${p.cambios.join(', ').toLowerCase()}',
          if (p.notaRevision.isNotEmpty) p.notaRevision,
        ].join('. '),
        color: p.estado == EstadoParte.pendiente ? P.morado : p.estado.color,
        urgente: p.estado == EstadoParte.rechazado,
        cuando: p.cambiadoAt ?? p.revisadoAt ?? p.actualizado ?? p.fecha,
        alPulsar: () => abrirParte(contexto(), trabajadorId: p.trabajadorId, dia: p.fecha),
      ),
];

Future<void> activarPlugin(String id, bool activo) async {
  await store.nube!.activarPlugin(id, activo);
  pluginsActivos.value = {...pluginsActivos.value..remove(id), if (activo) id};
}

bool get partesActivos => pluginsActivos.value.contains('partes_trabajo');

// ── Parte de trabajo ──

/// Pluses del parte: id (el de la base) y su nombre en el formulario y en el Excel.
const plusesParte = <String, String>{
  'carga': 'Plus carga',
  'conductor': 'Plus conductor',
  'conductor_trailer': 'Plus conductor tráiler',
  'portugal': 'Plus Portugal',
  'lavanderia': 'Plus lavandería',
  'dias_fuera_22': 'P. 22 días fuera',
};

const dietasParte = <String, String>{'desayuno': 'Desayuno', 'comida': 'Comida', 'cena': 'Cena', 'pernocta': 'Pernocta'};

/// Horas de la jornada normal: lo que pase de aquí cuenta como extra.
const jornadaParte = 8.0;

/// Una línea del parte: en qué proyecto, de qué hora a qué hora (minutos desde las 00:00) y qué se hizo.
class LineaParte {
  String proyecto, trabajo;
  int? inicio, fin;
  LineaParte({this.proyecto = '', this.trabajo = '', this.inicio, this.fin});

  /// Horas de la línea (si acaba pasada la medianoche, cuenta hasta el día siguiente).
  double get horas {
    if (inicio == null || fin == null) return 0;
    final m = fin! >= inicio! ? fin! - inicio! : fin! + 1440 - inicio!;
    return m / 60;
  }

  Map<String, dynamic> toJson() => {
    'proyecto': proyecto.trim(),
    'inicio': inicio == null ? null : hhmm(inicio!),
    'fin': fin == null ? null : hhmm(fin!),
    'trabajo': trabajo.trim(),
  };

  static int? _minutos(Object? x) {
    final p = (x as String? ?? '').split(':');
    if (p.length != 2) return null;
    final h = int.tryParse(p[0]), m = int.tryParse(p[1]);
    return h == null || m == null ? null : h * 60 + m;
  }

  factory LineaParte.fromJson(Map x) => LineaParte(
    proyecto: x['proyecto'] as String? ?? '',
    trabajo: x['trabajo'] as String? ?? '',
    inicio: _minutos(x['inicio']),
    fin: _minutos(x['fin']),
  );
}

/// En qué punto está un parte: lo ha mandado el técnico (pendiente) o la oficina lo ha dado por bueno o rechazado.
enum EstadoParte {
  pendiente('Pendiente', P.ambar),
  validado('Validado', P.verde),
  rechazado('Rechazado', P.rojo);

  final String etiqueta;
  final Color color;
  const EstadoParte(this.etiqueta, this.color);
}

/// El parte de un operario en un día (tabla `partes_trabajo`).
class ParteTrabajo {
  String? id;
  String trabajadorId;
  DateTime fecha;
  bool descanso;
  List<LineaParte> lineas;
  double normales, extras, nocturnidad;
  Set<String> dietas, pluses;
  String vehiculo, observaciones;

  /// Revisión de la oficina: estado, nota para el técnico, qué datos corrigió y cuándo.
  EstadoParte estado;
  String notaRevision;
  List<String> cambios;
  DateTime? revisadoAt, cambiadoAt, actualizado;

  ParteTrabajo({
    this.id,
    this.estado = EstadoParte.pendiente,
    this.notaRevision = '',
    this.cambios = const [],
    this.revisadoAt,
    this.cambiadoAt,
    this.actualizado,
    required this.trabajadorId,
    required this.fecha,
    this.descanso = false,
    List<LineaParte>? lineas,
    this.normales = 0,
    this.extras = 0,
    this.nocturnidad = 0,
    Set<String>? dietas,
    Set<String>? pluses,
    this.vehiculo = '',
    this.observaciones = '',
  }) : lineas = lineas ?? [LineaParte()],
       dietas = dietas ?? {},
       pluses = pluses ?? {};

  double get horasLineas => lineas.fold(0.0, (a, l) => a + l.horas);

  /// Proyectos del día, sin repetir, como van en la fila «Proyecto» del Excel.
  String get proyectos => {for (final l in lineas) if (l.proyecto.trim().isNotEmpty) l.proyecto.trim()}.join(' / ');

  Map<String, dynamic> toFila() => {
    'trabajador_id': trabajadorId,
    'fecha': fecha.toIso8601String().substring(0, 10),
    'descanso': descanso,
    'lineas': [
      for (final l in lineas)
        if (l.proyecto.trim().isNotEmpty || l.trabajo.trim().isNotEmpty || l.inicio != null) l.toJson(),
    ],
    'horas_normales': descanso ? 0 : normales,
    'horas_extras': descanso ? 0 : extras,
    'nocturnidad': descanso ? 0 : nocturnidad,
    for (final d in dietasParte.keys) d: !descanso && dietas.contains(d),
    'pluses': descanso ? <String>[] : pluses.toList(),
    'vehiculo': vehiculo.trim(),
    'observaciones': observaciones.trim(),
  };

  /// Copia para comparar lo que había con lo que se ha corregido ([cambiosParte]).
  ParteTrabajo copia() => ParteTrabajo.fromFila({
    ...toFila(),
    'id': id,
    'estado': estado.name,
    'nota_revision': notaRevision,
    'cambios': cambios,
  });

  factory ParteTrabajo.fromFila(Map x) => ParteTrabajo(
    id: x['id'] as String?,
    estado: EstadoParte.values.asNameMap()[x['estado']] ?? EstadoParte.pendiente,
    notaRevision: x['nota_revision'] as String? ?? '',
    cambios: [...(x['cambios'] as List? ?? const []).cast<String>()],
    revisadoAt: DateTime.tryParse(x['revisado_at'] as String? ?? '')?.toLocal(),
    cambiadoAt: DateTime.tryParse(x['cambiado_at'] as String? ?? '')?.toLocal(),
    actualizado: DateTime.tryParse(x['updated_at'] as String? ?? '')?.toLocal(),
    trabajadorId: x['trabajador_id'] as String,
    fecha: DateTime.parse(x['fecha'] as String),
    descanso: x['descanso'] as bool? ?? false,
    lineas: [for (final l in (x['lineas'] as List? ?? const [])) LineaParte.fromJson(l as Map)],
    normales: (x['horas_normales'] as num? ?? 0).toDouble(),
    extras: (x['horas_extras'] as num? ?? 0).toDouble(),
    nocturnidad: (x['nocturnidad'] as num? ?? 0).toDouble(),
    dietas: {for (final d in dietasParte.keys) if (x[d] == true) d},
    pluses: {...(x['pluses'] as List? ?? const []).cast<String>()},
    vehiculo: x['vehiculo'] as String? ?? '',
    observaciones: x['observaciones'] as String? ?? '',
  );
}

/// Datos que cambian entre [antes] y [ahora], con su nombre para el aviso al técnico («Horas extras», «Dietas»…).
List<String> cambiosParte(ParteTrabajo antes, ParteTrabajo ahora) {
  final a = antes.toFila(), b = ahora.toFila();
  String j(Object? x) => x is List ? x.map((e) => '$e').join('|') : '$x';
  return [
    for (final (claves, nombre) in [
      (['descanso'], 'Día de descanso'),
      (['lineas'], 'Trabajo realizado'),
      (['horas_normales'], 'Horas normales'),
      (['horas_extras'], 'Horas extras'),
      (['nocturnidad'], 'Nocturnidad'),
      (dietasParte.keys.toList(), 'Dietas'),
      (['pluses'], 'Pluses'),
      (['vehiculo'], 'Vehículo'),
      (['observaciones'], 'Observaciones'),
    ])
      if (claves.any((k) => j(a[k]) != j(b[k]))) nombre,
  ];
}

/// «8», «8.5»: sin decimales de sobra, con punto (Excel lo lee como número).
String horasTexto(double h) => h == h.roundToDouble() ? '${h.round()}' : h.toStringAsFixed(2).replaceAll(RegExp(r'0$'), '');

double? _leerHoras(String s) {
  final t = s.trim().replaceAll(',', '.');
  if (t.isEmpty) return 0;
  final h = double.tryParse(t);
  return h == null || h < 0 || h > 24 ? null : h;
}

// ── Formulario del parte ──

/// Abre el parte de un día: el del técnico con sesión o, para el admin, el del operario que elija.
Future<void> abrirParte(BuildContext context, {String? trabajadorId, DateTime? dia}) =>
    abrirPanel(context, FormularioParte(trabajadorId: trabajadorId, dia: dia ?? hoy()));

class FormularioParte extends StatefulWidget {
  final String? trabajadorId;
  final DateTime dia;

  /// Revisión de la oficina: el parte ya cargado, sin cabecera ni Guardar; cada cambio se escribe en [parte] y
  /// avisa con [onCambio] (quien lo revisa decide cuándo guardarlo).
  final ParteTrabajo? parte;
  final VoidCallback? onCambio;

  /// Bloque que va primero en la revisión (estado y nota para el técnico), con el mismo margen que los demás.
  final Widget? revision;
  const FormularioParte({super.key, this.trabajadorId, required this.dia, this.parte, this.onCambio, this.revision});

  bool get incrustada => parte != null;

  @override
  State<FormularioParte> createState() => _FormularioParteState();
}

class _FormularioParteState extends State<FormularioParte> {
  late String? operario = widget.trabajadorId ?? store.nube?.trabajadorId;
  late DateTime dia = widget.dia;
  ParteTrabajo? parte;
  bool cargando = true, guardando = false;
  String? error;

  final proyectos = <TextEditingController>[], trabajos = <TextEditingController>[];
  final normales = TextEditingController(), extras = TextEditingController(), nocturnidad = TextEditingController();
  final vehiculo = TextEditingController(), observaciones = TextEditingController();

  /// Normales y extras salen solas de las horas de las líneas hasta que se escriben a mano.
  bool horasAMano = false;

  /// Pluses de la categoría del operario (id → nombre); null = los fijos de siempre ([plusesParte]).
  Map<String, String>? plusesCategoria;
  String? _plusesDe;

  /// Trae los pluses de la categoría del operario (una vez por operario).
  Future<void> _cargarPluses() async {
    final w = operario;
    if (w == null || w == _plusesDe) return;
    _plusesDe = w;
    final m = await plusesDeOperario(w);
    if (mounted && _plusesDe == w) super.setState(() => plusesCategoria = m);
  }

  /// Los pluses que se pueden marcar, más los que ya tenga el parte aunque ya no estén en su categoría.
  Map<String, String> _opcionesPluses(ParteTrabajo p) => {
    ...(plusesCategoria ?? plusesParte),
    for (final id in p.pluses) id: nombrePlus(id),
  };

  bool get _esAdmin => store.nube?.esAdmin ?? false;

  @override
  void initState() {
    super.initState();
    if (widget.incrustada) {
      _cargarPluses();
      _poner(widget.parte!);
      for (final c in [normales, extras, nocturnidad, vehiculo, observaciones]) {
        c.addListener(_volcar);
      }
    } else {
      _cargar();
    }
  }

  /// En la revisión, cualquier cambio (interruptores, dietas, líneas…) se escribe en el parte al momento.
  @override
  void setState(VoidCallback fn) {
    super.setState(fn);
    if (widget.incrustada && parte != null) _volcar();
  }

  /// Escribe lo del formulario en el parte (las horas mal escritas se quedan como estaban) y avisa.
  void _volcar() {
    final p = parte;
    if (p == null) return;
    for (final (i, l) in p.lineas.indexed) {
      if (i < proyectos.length) {
        l
          ..proyecto = proyectos[i].text
          ..trabajo = trabajos[i].text;
      }
    }
    p
      ..normales = _leerHoras(normales.text) ?? p.normales
      ..extras = _leerHoras(extras.text) ?? p.extras
      ..nocturnidad = _leerHoras(nocturnidad.text) ?? p.nocturnidad
      ..vehiculo = vehiculo.text
      ..observaciones = observaciones.text;
    widget.onCambio?.call();
  }

  TextEditingController _controlador(String texto) {
    final c = TextEditingController(text: texto);
    if (widget.incrustada) c.addListener(_volcar);
    return c;
  }

  @override
  void dispose() {
    for (final c in [...proyectos, ...trabajos, normales, extras, nocturnidad, vehiculo, observaciones]) {
      c.dispose();
    }
    super.dispose();
  }

  /// Trae el parte de ese operario y día, si ya lo había; si no, uno nuevo.
  Future<void> _cargar() async {
    _cargarPluses();
    final w = operario;
    setState(() {
      cargando = true;
      error = null;
    });
    ParteTrabajo p;
    try {
      final filas = w == null ? const [] : await store.nube!.partesTrabajo(dia, dia, trabajadorId: w);
      p = filas.isEmpty ? ParteTrabajo(trabajadorId: w ?? '', fecha: dia) : ParteTrabajo.fromFila(filas.first);
    } catch (e) {
      debugPrint('Pultec: no se pudo leer el parte: $e');
      p = ParteTrabajo(trabajadorId: w ?? '', fecha: dia);
      error = 'No se ha podido traer el parte guardado. Revisa la conexión.';
    }
    if (!mounted) return;
    _poner(p);
  }

  /// Pone el parte en el formulario.
  void _poner(ParteTrabajo p) {
    for (final c in [...proyectos, ...trabajos]) {
      c.dispose();
    }
    proyectos
      ..clear()
      ..addAll(p.lineas.map((l) => _controlador(l.proyecto)));
    trabajos
      ..clear()
      ..addAll(p.lineas.map((l) => _controlador(l.trabajo)));
    normales.text = p.normales == 0 ? '' : horasTexto(p.normales);
    extras.text = p.extras == 0 ? '' : horasTexto(p.extras);
    nocturnidad.text = p.nocturnidad == 0 ? '' : horasTexto(p.nocturnidad);
    vehiculo.text = p.vehiculo;
    observaciones.text = p.observaciones;
    horasAMano = p.normales + p.extras > 0 && (p.normales + p.extras - p.horasLineas).abs() > .01;
    parte = p;
    cargando = false;
    // En la revisión llega ya hecho (desde initState): no hay que avisar de nada.
    if (!widget.incrustada) super.setState(() {});
  }

  /// Reparte las horas de las líneas entre normales (hasta la jornada) y extras.
  void _recalcular() {
    if (horasAMano || parte == null) return;
    final total = parte!.horasLineas;
    final n = total > jornadaParte ? jornadaParte : total;
    normales.text = n == 0 ? '' : horasTexto(n);
    extras.text = total > jornadaParte ? horasTexto(total - jornadaParte) : '';
  }

  void _anadirLinea() => setState(() {
    final anterior = parte!.lineas.isEmpty ? null : parte!.lineas.last;
    // La siguiente empieza donde acabó la anterior y en el mismo proyecto: lo normal es seguir.
    parte!.lineas.add(LineaParte(proyecto: anterior?.proyecto ?? '', inicio: anterior?.fin));
    proyectos.add(_controlador(anterior?.proyecto ?? ''));
    trabajos.add(_controlador(''));
  });

  void _quitarLinea(int i) => setState(() {
    parte!.lineas.removeAt(i);
    proyectos.removeAt(i).dispose();
    trabajos.removeAt(i).dispose();
    _recalcular();
  });

  /// Solo al desarrollar («Rellenar» abajo a la izquierda): un día como el del parte de papel, para probar.
  void _rellenar() {
    final p = parte;
    if (p == null) return;
    setState(() {
      operario ??= store.trabajadores.where((w) => w.activo).firstOrNull?.id;
      p
        ..descanso = false
        ..lineas = [
          LineaParte(proyecto: 'DIPRES-00237', inicio: 8 * 60, fin: 13 * 60, trabajo: 'Trabajos 605 - C3'),
          LineaParte(proyecto: 'DIPRES-00237', inicio: 14 * 60 + 30, fin: 20 * 60 + 30, trabajo: 'Trabajos 605 - C3'),
        ]
        ..dietas = {'comida', 'cena'}
        ..pluses = {'lavanderia'};
      for (final c in [...proyectos, ...trabajos]) {
        c.dispose();
      }
      proyectos
        ..clear()
        ..addAll(p.lineas.map((l) => TextEditingController(text: l.proyecto)));
      trabajos
        ..clear()
        ..addAll(p.lineas.map((l) => TextEditingController(text: l.trabajo)));
      horasAMano = false;
      _recalcular();
      nocturnidad.text = '';
      vehiculo.text = '9848 NGS';
      observaciones.text = 'Plus lavandería (todos)';
    });
  }

  Future<void> _guardar() async {
    final p = parte;
    if (p == null || guardando) return;
    if (operario == null) return setState(() => error = 'Elige de quién es el parte.');
    final n = _leerHoras(normales.text), e = _leerHoras(extras.text), x = _leerHoras(nocturnidad.text);
    if (n == null || e == null || x == null) return setState(() => error = 'Revisa las horas: un número entre 0 y 24.');
    for (final (i, l) in p.lineas.indexed) {
      l
        ..proyecto = proyectos[i].text
        ..trabajo = trabajos[i].text;
    }
    p
      ..trabajadorId = operario!
      ..fecha = dia
      ..normales = n
      ..extras = e
      ..nocturnidad = x
      ..vehiculo = vehiculo.text
      ..observaciones = observaciones.text;
    setState(() {
      guardando = true;
      error = null;
    });
    try {
      await store.nube!.guardarParte(p.toFila());
      cargarMisPartes();
      if (!mounted) return;
      Navigator.pop(context);
      avisoAbajo(context, 'Parte del ${fecha(dia)} guardado');
    } catch (err) {
      debugPrint('Pultec: no se pudo guardar el parte: $err');
      if (mounted) {
        setState(() {
          guardando = false;
          error = 'No se ha podido guardar. Inténtalo de nuevo.';
        });
      }
    }
  }

  Widget _opciones(Map<String, String> opciones, Set<String> elegidas) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (final MapEntry(key: id, value: nombre) in opciones.entries)
          InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: () => setState(() => elegidas.contains(id) ? elegidas.remove(id) : elegidas.add(id)),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              decoration: BoxDecoration(
                color: elegidas.contains(id) ? P.morado : P.superficie,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: elegidas.contains(id) ? P.morado : P.borde),
              ),
              child: Text(
                nombre,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: elegidas.contains(id) ? Colors.white : P.texto,
                ),
              ),
            ),
          ),
      ],
    ),
  );

  Widget _linea(int i, LineaParte l) => Container(
    margin: const EdgeInsets.only(bottom: 12),
    padding: const EdgeInsets.fromLTRB(14, 14, 8, 0),
    decoration: BoxDecoration(
      color: P.superficie,
      borderRadius: BorderRadius.circular(P.radio),
      border: Border.all(color: P.borde),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: campo('Proyecto', proyectos[i], hint: 'DIPRES-00237')),
            if (parte!.lineas.length > 1)
              IconButton(
                tooltip: 'Quitar línea',
                onPressed: () => _quitarLinea(i),
                icon: Icon(Icons.close_rounded, size: 18, color: P.textoSuave),
              ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.only(right: 6),
          child: dos(
            CampoHora('Empieza', l.inicio, (m) => setState(() {
              l.inicio = m;
              _recalcular();
            })),
            CampoHora('Acaba', l.fin, (m) => setState(() {
              l.fin = m;
              _recalcular();
            })),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(right: 6),
          child: campo('Trabajo realizado', trabajos[i], hint: 'Trabajos 605 - C3', lineas: 2),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final p = parte;
    final operarios = store.trabajadores.where((w) => w.activo || w.id == operario).toList()
      ..sort((a, b) => a.nombreCompleto.toLowerCase().compareTo(b.nombreCompleto.toLowerCase()));
    final nombre = store.trabajadores.where((w) => w.id == operario).firstOrNull?.nombreCompleto;
    final incrustada = widget.incrustada;
    // Validado por la oficina: el técnico solo lo ve, sin Guardar ni nada que lo cambie.
    final fijo = !incrustada && !_esAdmin && p?.estado == EstadoParte.validado;
    return VentanaFormulario(
      soloLectura: fijo,
      etiqueta: 'Parte de trabajo',
      titulo: fecha(dia),
      subtitulo: nombre,
      incrustada: incrustada,
      sinCabecera: incrustada,
      sinPie: incrustada,
      onGuardar: _guardar,
      onRellenar: incrustada ? null : _rellenar,
      puedeGuardar: p != null && !guardando && operario != null,
      avisos: [if (error != null) (error!, () {})],
      campos: [
        // El técnico ve en qué quedó su parte: la nota de la oficina y lo que le corrigió.
        if (!incrustada && p != null && p.id != null && (p.estado != EstadoParte.pendiente || p.cambios.isNotEmpty))
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Consejo(
              [
                switch (p.estado) {
                  EstadoParte.validado => 'La oficina ha validado este parte.',
                  EstadoParte.rechazado => 'La oficina ha rechazado este parte: corrígelo y guárdalo de nuevo.',
                  EstadoParte.pendiente => 'Pendiente de revisar por la oficina.',
                },
                if (p.notaRevision.isNotEmpty) p.notaRevision,
                if (p.cambios.isNotEmpty) 'Te ha corregido: ${p.cambios.join(', ').toLowerCase()}.',
              ].join(' '),
              clave: 'parte-${p.id}-${p.revisadoAt ?? p.cambiadoAt}',
            ),
          ),
        ?widget.revision,
        Bloque(
          'Día',
          primero: widget.revision == null,
          descripcion: incrustada ? null : 'Un parte por persona y día. Si ya lo rellenaste, lo cambias.',
          [
          if (_esAdmin && !incrustada) ...[
            etiqueta('Operario'),
            DropdownButtonFormField<String>(
              initialValue: operario,
              hint: const Text('Elige un operario'),
              items: [for (final w in operarios) DropdownMenuItem(value: w.id, child: Text(w.nombreCompleto))],
              onChanged: (v) {
                operario = v;
                _cargar();
              },
            ),
            const SizedBox(height: 16),
          ],
          if (!incrustada)
            CampoFecha('Fecha', dia, (d) {
              dia = d;
              _cargar();
            }, hasta: hoy()),
          if (p != null)
            FilaInterruptor(
              titulo: 'Día de descanso',
              texto: 'En el Excel sale «DES» ese día.',
              valor: p.descanso,
              onChanged: (v) => setState(() => p.descanso = v),
            ),
        ]),
        if (cargando)
          const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()))
        else if (p != null && !p.descanso) ...[
          Bloque('Trabajo realizado', descripcion: 'Una línea por proyecto o tramo del día.', [
            for (final (i, l) in p.lineas.indexed) _linea(i, l),
            Align(alignment: Alignment.centerLeft, child: Enlace('Añadir línea', onTap: _anadirLinea)),
            const SizedBox(height: 12),
          ]),
          Bloque(
            'Horas',
            descripcion: 'Salen solas de las líneas: hasta ${horasTexto(jornadaParte)} h normales y el resto extras. '
                'Puedes cambiarlas.',
            [
              dos(
                _campoHoras('Normales', normales),
                _campoHoras('Extras', extras),
              ),
              _campoHoras('Nocturnidad', nocturnidad),
            ],
          ),
          Bloque('Dietas', descripcion: 'Las comidas y la noche fuera que corresponden a este día.', [
            _opciones(dietasParte, p.dietas),
          ]),
          Bloque('Pluses', [_opciones(_opcionesPluses(p), p.pluses)]),
          Bloque('Vehículo y observaciones', [
            campo('Matrícula del vehículo', vehiculo, hint: '9848 NGS'),
            campo('Observaciones', observaciones, lineas: 3),
          ]),
        ],
      ],
    );
  }

  Widget _campoHoras(String label, TextEditingController c) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        etiqueta(label),
        TextField(
          controller: c,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(hintText: '0', suffixText: 'h'),
          onChanged: (_) => horasAMano = true,
        ),
      ],
    ),
  );
}
