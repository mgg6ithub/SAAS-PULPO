import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../forms.dart';
import '../models.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets.dart';
import 'partes.dart';

// ── Preciario del plugin Partes de trabajo ──
// Categorías de operario; en cada una, el precio de las horas y las dietas y sus propios pluses (nombre y precio);
// y la categoría de cada operario (tablas `partes_categorias`, `partes_pluses`, `partes_precios` y
// `partes_operarios`). El Excel del mes multiplica lo acumulado por el precio. Cada precio guarda desde cuándo
// vale: un cambio no altera meses pasados. Los precios solo los ve el admin; los nombres de los pluses, también el
// técnico (los elige en su parte).

/// Conceptos fijos con precio: id (el de la base), nombre, unidad y la fila de la hoja del mes.
final conceptosPrecio = <(String, String, String, String)>[
  ('normales', 'Horas normales', '€/h', 'Normal'),
  ('extras', 'Horas extras', '€/h', 'H.EXTRAS'),
  ('nocturnidad', 'Nocturnidad', '€/h', 'Nocturnidad'),
  for (final (id, fila) in const [
    ('desayuno', 'Desayuno'),
    ('comida', 'Comida'),
    ('cena', 'Cena'),
    ('pernocta', 'Pernocta'),
  ])
    (id, dietasParte[id]!, '€/día', fila),
];

/// Filas de la hoja de los pluses fijos de antes (partes guardados antes de los pluses por categoría).
const _filasLegado = {
  'Plus Carga': 'carga',
  'Plus Cond.': 'conductor',
  'Plus Cond. TRAILER': 'conductor_trailer',
  'PLUS PORTUGAL': 'portugal',
  'PLUS LAVANDERIA': 'lavanderia',
  'P.22 DIAS FUERA': 'dias_fuera_22',
};

/// Un plus de categoría.
typedef PlusCategoria = ({String id, String categoria, String nombre, bool activo});

class Preciario {
  /// Categorías por id, con su nombre.
  final Map<String, String> categorias;

  /// Categoría de cada operario (por id de trabajador).
  final Map<String, String> operarios;
  final List<PlusCategoria> pluses;
  final List<({String categoria, String concepto, double? precio, DateTime desde})> precios;
  const Preciario(this.categorias, this.operarios, this.pluses, this.precios);

  /// Precio de un concepto en una categoría que vale en [dia]: el último puesto hasta ese día (null = no aplica).
  double? precio(String categoria, String concepto, DateTime dia) {
    ({String categoria, String concepto, double? precio, DateTime desde})? mejor;
    for (final p in precios) {
      if (p.categoria != categoria || p.concepto != concepto || p.desde.isAfter(dia)) continue;
      if (mejor == null || p.desde.isAfter(mejor.desde)) mejor = p;
    }
    return mejor?.precio;
  }

  /// Pluses activos de una categoría, en su orden.
  List<PlusCategoria> plusesDe(String categoria) => [
    for (final p in pluses)
      if (p.categoria == categoria && p.activo) p,
  ];

  /// Para la hoja del mes: precio de una fila (su nombre, o «plus:<id>») para un operario, con lo que valía al
  /// acabar el mes.
  double? Function(String trabajadorId, String fila) delMes(int anio, int mes) {
    final fin = DateTime(anio, mes + 1, 0);
    final porFila = {for (final (id, _, _, fila) in conceptosPrecio) fila: id, ..._filasLegado};
    return (trabajadorId, fila) {
      final cat = operarios[trabajadorId], concepto = fila.startsWith('plus:') ? fila : porFila[fila];
      return cat == null || concepto == null ? null : precio(cat, concepto, fin);
    };
  }

  /// Para la hoja del mes: los pluses de la categoría de un operario (id y nombre).
  List<(String, String)> plusesOperario(String trabajadorId) {
    final cat = operarios[trabajadorId];
    return cat == null ? const [] : [for (final p in plusesDe(cat)) (p.id, p.nombre)];
  }
}

SupabaseQueryBuilder _tabla(String t) => Supabase.instance.client.from(t);

Future<Preciario> cargarPreciario() async {
  final empresa = store.nube!.empresaId;
  final r = await Future.wait([
    _tabla('partes_categorias').select('id, nombre').eq('empresa_id', empresa).order('nombre'),
    _tabla('partes_operarios').select('trabajador_id, categoria_id').eq('empresa_id', empresa),
    _tabla('partes_pluses').select('id, categoria_id, nombre, activo').eq('empresa_id', empresa).order('orden'),
    _tabla('partes_precios').select('categoria_id, concepto, precio, desde').eq('empresa_id', empresa),
  ]);
  final pluses = [
    for (final x in r[2])
      (
        id: x['id'] as String,
        categoria: x['categoria_id'] as String,
        nombre: x['nombre'] as String,
        activo: x['activo'] as bool? ?? true,
      ),
  ];
  for (final p in pluses) {
    nombresPlus[p.id] = p.nombre;
  }
  return Preciario(
    {for (final x in r[0]) x['id'] as String: x['nombre'] as String},
    {
      for (final x in r[1])
        if (x['categoria_id'] != null) x['trabajador_id'] as String: x['categoria_id'] as String,
    },
    pluses,
    [
      for (final x in r[3])
        (
          categoria: x['categoria_id'] as String,
          concepto: x['concepto'] as String,
          precio: (x['precio'] as num?)?.toDouble(),
          desde: DateTime.parse(x['desde'] as String),
        ),
    ],
  );
}

// ── Pluses en el parte (técnico y admin) ──

/// Nombre de cada plus de categoría por id (los fijos de antes están en [plusesParte]).
final nombresPlus = <String, String>{};

String nombrePlus(String id) => plusesParte[id] ?? nombresPlus[id] ?? 'Plus';

/// Trae los nombres de todos los pluses de la empresa (también los quitados, que siguen en partes viejos).
Future<void> cargarNombresPluses() async {
  try {
    final filas = await _tabla('partes_pluses').select('id, nombre').eq('empresa_id', store.nube!.empresaId);
    for (final x in filas) {
      nombresPlus[x['id'] as String] = x['nombre'] as String;
    }
  } catch (e) {
    debugPrint('Pultec: no se pudieron leer los pluses: $e');
  }
}

/// Pluses que puede elegir un operario en su parte: los activos de su categoría (id → nombre). Null si no tiene
/// categoría o la suya no tiene pluses: entonces valen los fijos de siempre.
Future<Map<String, String>?> plusesDeOperario(String trabajadorId) async {
  try {
    final op = await _tabla('partes_operarios').select('categoria_id').eq('trabajador_id', trabajadorId).maybeSingle();
    final cat = op?['categoria_id'] as String?;
    if (cat == null) return null;
    final filas = await _tabla('partes_pluses').select('id, nombre').eq('categoria_id', cat).eq('activo', true).order('orden');
    if (filas.isEmpty) return null;
    final m = {for (final x in filas) x['id'] as String: x['nombre'] as String};
    nombresPlus.addAll(m);
    return m;
  } catch (e) {
    debugPrint('Pultec: no se pudieron leer los pluses del operario: $e');
    return null;
  }
}

/// «12,5» → 12.5; vacío = sin precio (no aplica); mal escrito = -1.
double? _leerPrecio(String s) {
  final t = s.trim().replaceAll(',', '.');
  if (t.isEmpty) return null;
  final x = double.tryParse(t);
  return x == null || x < 0 ? -1 : x;
}

String precioTexto(double? x) => x == null ? '' : x.toStringAsFixed(2).replaceAll(RegExp(r'\.00$'), '');

// ── Ventana del preciario (vista Partes → Preciario) ──

Future<void> abrirPreciario(BuildContext context) => abrirPanel(context, const _PreciarioForm());

/// Un plus en la ventana: el guardado ([id]) o uno nuevo, su nombre, su precio y si se ha quitado.
class _PlusEdit {
  final String? id;
  final TextEditingController nombre, precio;
  bool quitado = false;
  _PlusEdit(this.id, String nombre, String precio)
    : nombre = TextEditingController(text: nombre),
      precio = TextEditingController(text: precio);
}

class _PreciarioForm extends StatefulWidget {
  const _PreciarioForm();

  @override
  State<_PreciarioForm> createState() => _PreciarioFormState();
}

class _PreciarioFormState extends State<_PreciarioForm> {
  Preciario? actual;
  String? error;
  bool guardando = false;

  /// Categorías en la ventana (las nuevas con clave «nueva-N» hasta guardarlas): nombre, precios fijos y pluses.
  final claves = <String>[];
  final nombres = <String, TextEditingController>{};
  final precios = <String, Map<String, TextEditingController>>{};
  final pluses = <String, List<_PlusEdit>>{};
  final operarios = <String, String?>{};
  String? elegida;
  int _nuevas = 0;

  /// Operarios: 0 = los de la categoría elegida, 1 = todos.
  int verOperarios = 0;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  @override
  void dispose() {
    for (final c in [
      ...nombres.values,
      for (final m in precios.values) ...m.values,
      for (final l in pluses.values)
        for (final p in l) ...[p.nombre, p.precio],
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _cargar() async {
    try {
      final p = await cargarPreciario();
      if (!mounted) return;
      final dia = hoy();
      setState(() {
        actual = p;
        for (final MapEntry(key: id, value: nombre) in p.categorias.entries) {
          _poner(id, nombre, {for (final (c, _, _, _) in conceptosPrecio) c: p.precio(id, c, dia)});
          pluses[id] = [
            for (final x in p.plusesDe(id)) _plus(x.id, x.nombre, precioTexto(p.precio(id, 'plus:${x.id}', dia))),
          ];
        }
        operarios.addAll(p.operarios);
        elegida = claves.firstOrNull;
      });
    } catch (e) {
      debugPrint('Pultec: no se pudo leer el preciario: $e');
      if (mounted) setState(() => error = 'No se ha podido traer el preciario. Revisa la conexión.');
    }
  }

  _PlusEdit _plus(String? id, String nombre, String precio) {
    final p = _PlusEdit(id, nombre, precio);
    p.nombre.addListener(() => setState(() {}));
    return p;
  }

  void _poner(String clave, String nombre, Map<String, double?> valores) {
    claves.add(clave);
    // Al escribir el nombre se ve en las tarjetas y los selectores, y se sabe si se puede guardar.
    nombres[clave] = TextEditingController(text: nombre)..addListener(() => setState(() {}));
    precios[clave] = {
      for (final (c, _, _, _) in conceptosPrecio) c: TextEditingController(text: precioTexto(valores[c])),
    };
    pluses[clave] = [];
  }

  void _nueva() => setState(() {
    final clave = 'nueva-${_nuevas++}';
    _poner(clave, '', const {});
    pluses[clave]!.add(_plus(null, '', ''));
    elegida = clave;
  });

  String _nombre(String k) => nombres[k]!.text.trim().isEmpty ? 'Categoría sin nombre' : nombres[k]!.text.trim();

  int _cuantos(String k) => operarios.values.where((v) => v == k).length;

  List<_PlusEdit> _vivos(String k) => pluses[k]!.where((p) => !p.quitado).toList();

  bool get _nombresBien =>
      claves.every((k) => nombres[k]!.text.trim().isNotEmpty && _vivos(k).every((p) => p.nombre.text.trim().isNotEmpty));

  Future<void> _guardar() async {
    final p = actual;
    if (p == null || guardando) return;
    for (final k in claves) {
      final mal = precios[k]!.values.any((c) => _leerPrecio(c.text) == -1) ||
          _vivos(k).any((x) => _leerPrecio(x.precio.text) == -1);
      if (mal) {
        setState(() {
          elegida = k;
          error = 'Revisa los precios de «${_nombre(k)}»: un número, sin letras.';
        });
        return;
      }
    }
    setState(() {
      guardando = true;
      error = null;
    });
    final empresa = store.nube!.empresaId;
    final dia = hoy();
    final desde = dia.toIso8601String().substring(0, 10);
    try {
      final ids = <String, String>{};
      for (final k in claves) {
        final nueva = k.startsWith('nueva-');
        final nombre = nombres[k]!.text.trim();
        if (nueva) {
          final fila = await _tabla('partes_categorias').insert({'empresa_id': empresa, 'nombre': nombre}).select('id').single();
          ids[k] = fila['id'] as String;
        } else {
          ids[k] = k;
          if (p.categorias[k] != nombre) await _tabla('partes_categorias').update({'nombre': nombre}).eq('id', k);
        }
        final cat = ids[k]!;
        final cambios = <Map<String, dynamic>>[];
        void precio(String concepto, String texto) {
          final nuevo = _leerPrecio(texto);
          if (nueva ? nuevo != null : nuevo != p.precio(cat, concepto, dia)) {
            cambios.add({'empresa_id': empresa, 'categoria_id': cat, 'concepto': concepto, 'precio': nuevo, 'desde': desde});
          }
        }

        // Solo los precios que cambian, con la fecha de hoy: los meses anteriores siguen con los suyos.
        for (final (c, _, _, _) in conceptosPrecio) {
          precio(c, precios[k]![c]!.text);
        }
        for (final (orden, x) in pluses[k]!.indexed) {
          if (x.quitado) {
            // Se queda inactivo: los partes y Excel de antes lo siguen mostrando.
            if (x.id != null) await _tabla('partes_pluses').update({'activo': false}).eq('id', x.id!);
            continue;
          }
          var id = x.id;
          if (id == null) {
            final fila = await _tabla('partes_pluses')
                .insert({'empresa_id': empresa, 'categoria_id': cat, 'nombre': x.nombre.text.trim(), 'orden': orden})
                .select('id')
                .single();
            id = fila['id'] as String;
            final nuevo = _leerPrecio(x.precio.text);
            if (nuevo != null) {
              cambios.add({'empresa_id': empresa, 'categoria_id': cat, 'concepto': 'plus:$id', 'precio': nuevo, 'desde': desde});
            }
          } else {
            await _tabla('partes_pluses').update({'nombre': x.nombre.text.trim(), 'orden': orden}).eq('id', id);
            precio('plus:$id', x.precio.text);
          }
        }
        if (cambios.isNotEmpty) await _tabla('partes_precios').upsert(cambios, onConflict: 'categoria_id,concepto,desde');
      }
      final asignados = [
        for (final MapEntry(key: w, value: k) in operarios.entries)
          if (p.operarios[w] != (k == null ? null : ids[k] ?? k))
            {'trabajador_id': w, 'empresa_id': empresa, 'categoria_id': k == null ? null : ids[k] ?? k},
      ];
      if (asignados.isNotEmpty) await _tabla('partes_operarios').upsert(asignados, onConflict: 'trabajador_id');
      if (!mounted) return;
      Navigator.pop(context);
      avisoAbajo(context, 'Preciario guardado');
    } catch (e) {
      debugPrint('Pultec: no se pudo guardar el preciario: $e');
      if (mounted) {
        setState(() {
          guardando = false;
          error = 'No se ha podido guardar. Revisa que no haya dos categorías con el mismo nombre.';
        });
      }
    }
  }

  Widget _campoPrecio(TextEditingController c, String unidad, {String? titulo}) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (titulo != null) etiqueta(titulo),
        TextField(
          controller: c,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(hintText: 'No aplica', suffixText: unidad),
        ),
      ],
    ),
  );

  /// Los precios fijos de un grupo, de dos en dos.
  List<Widget> _precios(Iterable<(String, String, String, String)> grupo) {
    final l = grupo.toList();
    Widget uno(int i) => Expanded(child: _campoPrecio(precios[elegida]![l[i].$1]!, l[i].$3, titulo: l[i].$2));
    return [
      for (var i = 0; i < l.length; i += 2)
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [uno(i), const SizedBox(width: 12), if (i + 1 < l.length) uno(i + 1) else const Spacer()],
        ),
    ];
  }

  /// Un plus de la categoría: nombre, precio y quitar.
  Widget _filaPlus(_PlusEdit x, bool primero) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(
        child: Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (primero) etiqueta('Plus'),
              TextField(controller: x.nombre, decoration: const InputDecoration(hintText: 'Plus carga')),
            ],
          ),
        ),
      ),
      const SizedBox(width: 12),
      SizedBox(width: 150, child: _campoPrecio(x.precio, '€/día', titulo: primero ? 'Precio' : null)),
      Padding(
        padding: EdgeInsets.only(top: primero ? 25 : 4),
        child: IconButton(
          tooltip: 'Quitar plus',
          onPressed: () => setState(() => x.quitado = true),
          icon: Icon(Icons.close_rounded, size: 18, color: P.textoSuave),
        ),
      ),
    ],
  );

  /// Tarjeta de una categoría: nombre y cuántos operarios tiene; la elegida, en morado.
  Widget _tarjeta(String? k) {
    final sel = k != null && k == elegida;
    return InkWell(
      borderRadius: BorderRadius.circular(P.radio),
      mouseCursor: SystemMouseCursors.click,
      onTap: k == null ? _nueva : () => setState(() => elegida = k),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        width: 168,
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        decoration: BoxDecoration(
          color: sel ? P.moradoSuave : P.superficie,
          borderRadius: BorderRadius.circular(P.radio),
          border: Border.all(color: sel ? P.morado : P.borde, width: sel ? 1.5 : 1),
        ),
        child: k == null
            ? Row(
                children: [
                  Icon(Icons.add_rounded, size: 18, color: P.morado),
                  const SizedBox(width: 6),
                  Text('Nueva categoría', style: TextStyle(fontWeight: FontWeight.w600, color: P.morado)),
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(_nombre(k), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600)),
                  const SizedBox(height: 2),
                  Text(
                    '${_cuantos(k)} ${_cuantos(k) == 1 ? 'operario' : 'operarios'}, ${_vivos(k).length} '
                    '${_vivos(k).length == 1 ? 'plus' : 'pluses'}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12.5, color: P.textoSuave),
                  ),
                ],
              ),
      ),
    );
  }

  Widget _selector(String? valor, ValueChanged<String?> onChanged) => DropdownButtonFormField<String?>(
    initialValue: valor,
    isExpanded: true,
    items: [
      DropdownMenuItem(value: null, child: Text('Sin categoría', style: TextStyle(color: P.textoSuave))),
      for (final k in claves) DropdownMenuItem(value: k, child: Text(_nombre(k))),
    ],
    onChanged: onChanged,
  );

  @override
  Widget build(BuildContext context) {
    final k = elegida;
    final gente = store.trabajadores.where((w) => w.activo || operarios[w.id] != null).toList()
      ..sort((a, b) => a.nombreCompleto.toLowerCase().compareTo(b.nombreCompleto.toLowerCase()));
    final vistos = k == null || verOperarios == 1 ? gente : gente.where((w) => operarios[w.id] == k).toList();
    final vivos = k == null ? const <_PlusEdit>[] : _vivos(k);
    return VentanaFormulario(
      etiqueta: 'Partes de trabajo',
      titulo: 'Preciario',
      onGuardar: _guardar,
      puedeGuardar: actual != null && !guardando && _nombresBien,
      avisos: [if (error != null) (error!, () {})],
      campos: [
        Bloque(
          'Categorías',
          primero: true,
          descripcion: 'Cada categoría de operario tiene sus precios y sus pluses. Si cambias un precio, vale desde '
              'hoy: los Excel de meses anteriores no cambian.',
          [
            if (actual == null && error == null)
              const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()))
            else
              Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: Wrap(spacing: 8, runSpacing: 8, children: [for (final c in claves) _tarjeta(c), _tarjeta(null)]),
              ),
          ],
        ),
        if (k != null) ...[
          Bloque(_nombre(k), descripcion: 'Nombre de la categoría.', [campo('Nombre', nombres[k]!, hint: 'Oficial de primera')]),
          Bloque('Horas', descripcion: 'Precio de cada hora.', _precios(conceptosPrecio.take(3))),
          Bloque('Dietas', descripcion: 'Precio de cada dieta.', _precios(conceptosPrecio.skip(3))),
          Bloque(
            'Pluses',
            descripcion: 'Los que puede marcar en su parte un operario de esta categoría, con su precio por día.',
            [
              for (final (i, x) in vivos.indexed) _filaPlus(x, i == 0),
              Align(
                alignment: Alignment.centerLeft,
                child: Enlace('Nuevo plus', onTap: () => setState(() => pluses[k]!.add(_plus(null, '', '')))),
              ),
              const SizedBox(height: 12),
            ],
          ),
        ],
        if (claves.isNotEmpty)
          Bloque('Operarios', descripcion: 'El preciario y los pluses que tiene cada operario.', [
            if (k != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: Pestanas(
                  compactas: true,
                  opciones: ['${_nombre(k)} ${_cuantos(k)}', 'Todos ${gente.length}'],
                  seleccion: verOperarios,
                  onChanged: (i) => setState(() => verOperarios = i),
                ),
              ),
            if (vistos.isEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: Text('Ningún operario en esta categoría. Asígnalos desde «Todos».', style: TextStyle(color: P.textoSuave)),
              ),
            for (final w in vistos)
              Padding(
                key: ValueKey('op-${w.id}'),
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(
                  children: [
                    Expanded(child: Text(w.nombreCompleto, maxLines: 1, overflow: TextOverflow.ellipsis)),
                    const SizedBox(width: 12),
                    SizedBox(
                      width: 210,
                      child: KeyedSubtree(
                        key: ValueKey('cat-${w.id}-${operarios[w.id]}-${claves.length}'),
                        child: _selector(operarios[w.id], (v) => setState(() => operarios[w.id] = v)),
                      ),
                    ),
                  ],
                ),
              ),
          ]),
      ],
    );
  }
}
