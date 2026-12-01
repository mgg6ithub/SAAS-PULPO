import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../forms.dart';
import '../models.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets.dart';
import 'partes.dart';

// ── Preciario del plugin Partes de trabajo ──
// Categorías de operario, el precio de cada concepto en cada una y la categoría de cada operario (tablas
// `partes_categorias`, `partes_precios` y `partes_operarios`, solo del admin). El Excel del mes multiplica lo
// acumulado de cada concepto por su precio. Cada precio guarda desde cuándo vale: un cambio no altera meses pasados.

/// Conceptos con precio: id (el de la base), nombre, unidad y la fila de la hoja del mes a la que corresponde.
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
  for (final (id, fila) in const [
    ('carga', 'Plus Carga'),
    ('conductor', 'Plus Cond.'),
    ('conductor_trailer', 'Plus Cond. TRAILER'),
    ('portugal', 'PLUS PORTUGAL'),
    ('lavanderia', 'PLUS LAVANDERIA'),
    ('dias_fuera_22', 'P.22 DIAS FUERA'),
  ])
    (id, plusesParte[id]!, '€/día', fila),
];

class Preciario {
  /// Categorías por id, con su nombre.
  final Map<String, String> categorias;

  /// Categoría de cada operario (por id de trabajador).
  final Map<String, String> operarios;
  final List<({String categoria, String concepto, double? precio, DateTime desde})> precios;
  const Preciario(this.categorias, this.operarios, this.precios);

  /// Precio de un concepto en una categoría que vale en [dia]: el último puesto hasta ese día (null = no aplica).
  double? precio(String categoria, String concepto, DateTime dia) {
    ({String categoria, String concepto, double? precio, DateTime desde})? mejor;
    for (final p in precios) {
      if (p.categoria != categoria || p.concepto != concepto || p.desde.isAfter(dia)) continue;
      if (mejor == null || p.desde.isAfter(mejor.desde)) mejor = p;
    }
    return mejor?.precio;
  }

  /// Para la hoja del mes: precio de una fila (por su nombre) para un operario, con lo que valía al acabar el mes.
  double? Function(String trabajadorId, String fila) delMes(int anio, int mes) {
    final fin = DateTime(anio, mes + 1, 0);
    final porFila = {for (final (id, _, _, fila) in conceptosPrecio) fila: id};
    return (trabajadorId, fila) {
      final cat = operarios[trabajadorId], concepto = porFila[fila];
      return cat == null || concepto == null ? null : precio(cat, concepto, fin);
    };
  }
}

SupabaseQueryBuilder _tabla(String t) => Supabase.instance.client.from(t);

Future<Preciario> cargarPreciario() async {
  final empresa = store.nube!.empresaId;
  final r = await Future.wait([
    _tabla('partes_categorias').select('id, nombre').eq('empresa_id', empresa).order('nombre'),
    _tabla('partes_operarios').select('trabajador_id, categoria_id').eq('empresa_id', empresa),
    _tabla('partes_precios').select('categoria_id, concepto, precio, desde').eq('empresa_id', empresa),
  ]);
  return Preciario(
    {for (final x in r[0]) x['id'] as String: x['nombre'] as String},
    {
      for (final x in r[1])
        if (x['categoria_id'] != null) x['trabajador_id'] as String: x['categoria_id'] as String,
    },
    [
      for (final x in r[2])
        (
          categoria: x['categoria_id'] as String,
          concepto: x['concepto'] as String,
          precio: (x['precio'] as num?)?.toDouble(),
          desde: DateTime.parse(x['desde'] as String),
        ),
    ],
  );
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

class _PreciarioForm extends StatefulWidget {
  const _PreciarioForm();

  @override
  State<_PreciarioForm> createState() => _PreciarioFormState();
}

class _PreciarioFormState extends State<_PreciarioForm> {
  Preciario? actual;
  String? error;
  bool guardando = false;

  /// Categorías en la ventana (las nuevas con clave «nueva-N» hasta guardarlas), su nombre y sus precios.
  final claves = <String>[];
  final nombres = <String, TextEditingController>{};
  final precios = <String, Map<String, TextEditingController>>{};
  final operarios = <String, String?>{};
  String? elegida;
  int _nuevas = 0;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  @override
  void dispose() {
    for (final c in [...nombres.values, for (final m in precios.values) ...m.values]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _cargar() async {
    try {
      final p = await cargarPreciario();
      if (!mounted) return;
      final hoyMismo = hoy();
      setState(() {
        actual = p;
        for (final MapEntry(key: id, value: nombre) in p.categorias.entries) {
          _poner(id, nombre, {for (final (c, _, _, _) in conceptosPrecio) c: p.precio(id, c, hoyMismo)});
        }
        operarios.addAll(p.operarios);
        elegida = claves.firstOrNull;
      });
    } catch (e) {
      debugPrint('Pultec: no se pudo leer el preciario: $e');
      if (mounted) setState(() => error = 'No se ha podido traer el preciario. Revisa la conexión.');
    }
  }

  void _poner(String clave, String nombre, Map<String, double?> valores) {
    claves.add(clave);
    // Al escribir el nombre se ve en los selectores y se sabe si se puede guardar.
    nombres[clave] = TextEditingController(text: nombre)..addListener(() => setState(() {}));
    precios[clave] = {
      for (final (c, _, _, _) in conceptosPrecio) c: TextEditingController(text: precioTexto(valores[c])),
    };
  }

  void _nueva() => setState(() {
    final clave = 'nueva-${_nuevas++}';
    _poner(clave, '', const {});
    elegida = clave;
  });

  bool get _nombresBien => claves.every((k) => nombres[k]!.text.trim().isNotEmpty);

  Future<void> _guardar() async {
    final p = actual;
    if (p == null || guardando) return;
    for (final k in claves) {
      if (precios[k]!.values.any((c) => _leerPrecio(c.text) == -1)) {
        setState(() {
          elegida = k;
          error = 'Revisa los precios de «${nombres[k]!.text.trim()}»: un número, sin letras.';
        });
        return;
      }
    }
    setState(() {
      guardando = true;
      error = null;
    });
    final empresa = store.nube!.empresaId;
    final dia = hoy().toIso8601String().substring(0, 10);
    try {
      final ids = <String, String>{};
      for (final k in claves) {
        final nombre = nombres[k]!.text.trim();
        if (k.startsWith('nueva-')) {
          final fila = await _tabla('partes_categorias').insert({'empresa_id': empresa, 'nombre': nombre}).select('id').single();
          ids[k] = fila['id'] as String;
        } else {
          ids[k] = k;
          if (p.categorias[k] != nombre) await _tabla('partes_categorias').update({'nombre': nombre}).eq('id', k);
        }
        // Solo los precios que cambian, con la fecha de hoy: los meses anteriores siguen con los suyos.
        final cambios = [
          for (final (c, _, _, _) in conceptosPrecio)
            if (_leerPrecio(precios[k]![c]!.text) case final nuevo
                when k.startsWith('nueva-') ? nuevo != null : nuevo != p.precio(k, c, hoy()))
              {'empresa_id': empresa, 'categoria_id': ids[k], 'concepto': c, 'precio': nuevo, 'desde': dia},
        ];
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

  Widget _precio(String concepto, String nombre, String unidad) => Expanded(
    child: Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          etiqueta(nombre),
          TextField(
            controller: precios[elegida]![concepto],
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(hintText: 'No aplica', suffixText: unidad),
          ),
        ],
      ),
    ),
  );

  /// Los precios de un grupo, de dos en dos.
  List<Widget> _precios(Iterable<(String, String, String, String)> grupo) {
    final l = grupo.toList();
    return [
      for (var i = 0; i < l.length; i += 2)
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _precio(l[i].$1, l[i].$2, l[i].$3),
            const SizedBox(width: 12),
            if (i + 1 < l.length) _precio(l[i + 1].$1, l[i + 1].$2, l[i + 1].$3) else const Spacer(),
          ],
        ),
    ];
  }

  Widget _selector(String? valor, ValueChanged<String?> onChanged, {String vacio = 'Sin categoría'}) =>
      DropdownButtonFormField<String?>(
        initialValue: valor,
        isExpanded: true,
        items: [
          DropdownMenuItem(value: null, child: Text(vacio, style: TextStyle(color: P.textoSuave))),
          for (final k in claves)
            DropdownMenuItem(
              value: k,
              child: Text(nombres[k]!.text.trim().isEmpty ? 'Categoría sin nombre' : nombres[k]!.text.trim()),
            ),
        ],
        onChanged: onChanged,
      );

  @override
  Widget build(BuildContext context) {
    final k = elegida;
    final gente = store.trabajadores.where((w) => w.activo || operarios[w.id] != null).toList()
      ..sort((a, b) => a.nombreCompleto.toLowerCase().compareTo(b.nombreCompleto.toLowerCase()));
    return VentanaFormulario(
      etiqueta: 'Partes de trabajo',
      titulo: 'Preciario',
      onGuardar: _guardar,
      puedeGuardar: actual != null && !guardando && _nombresBien,
      avisos: [if (error != null) (error!, () {})],
      campos: [
        Bloque(
          'Categoría',
          primero: true,
          descripcion: 'Cada categoría de operario tiene su precio para cada concepto. Si cambias un precio, vale '
              'desde hoy: los Excel de meses anteriores no cambian.',
          [
            if (actual == null && error == null)
              const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()))
            else ...[
              if (claves.isNotEmpty) ...[
                etiqueta('Categoría que editas'),
                KeyedSubtree(
                  key: ValueKey('categoria-$k'),
                  child: _selector(k, (v) => setState(() => elegida = v), vacio: 'Elige una categoría'),
                ),
                const SizedBox(height: 16),
              ],
              if (k != null) campo('Nombre', nombres[k]!, hint: 'Oficial de primera'),
              Align(alignment: Alignment.centerLeft, child: Enlace('Nueva categoría', onTap: _nueva)),
              const SizedBox(height: 12),
            ],
          ],
        ),
        if (k != null) ...[
          Bloque('Horas', descripcion: 'Precio de cada hora.', _precios(conceptosPrecio.take(3))),
          Bloque('Dietas', descripcion: 'Precio de cada dieta.', _precios(conceptosPrecio.skip(3).take(4))),
          Bloque(
            'Pluses',
            descripcion: 'Precio por día con el plus. Vacío: no corresponde a esta categoría.',
            _precios(conceptosPrecio.skip(7)),
          ),
        ],
        if (claves.isNotEmpty)
          Bloque('Operarios', descripcion: 'El preciario que se aplica a cada operario en el Excel.', [
            for (final w in gente)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(
                  children: [
                    Expanded(child: Text(w.nombreCompleto, maxLines: 1, overflow: TextOverflow.ellipsis)),
                    const SizedBox(width: 12),
                    SizedBox(
                      width: 210,
                      child: _selector(operarios[w.id], (v) => setState(() => operarios[w.id] = v)),
                    ),
                  ],
                ),
              ),
          ]),
      ],
    );
  }
}
