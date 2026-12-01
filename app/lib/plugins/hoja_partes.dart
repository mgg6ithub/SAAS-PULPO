import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';

import '../models.dart';
import '../plataforma_io.dart' if (dart.library.js_interop) '../plataforma_web.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets.dart';
import 'partes.dart';
import 'preciario.dart';

// ── Hoja del mes del plugin Partes de trabajo ──
// Igual que la hoja que la empresa llevaba a mano: por cada operario, dos filas de cabecera (día de la semana y
// número de día), su nombre en la columna OPERARIOS, los conceptos en TEXTO y un día por columna; fines de semana en
// gris, «DES» en verde y a la derecha el resumen del mes (Hr.N, Hr.Ex…). La vista previa y el Excel salen de la misma
// [HojaPartes], así se descarga exactamente lo que se ve.

const nombresMes = [
  'Enero', 'Febrero', 'Marzo', 'Abril', 'Mayo', 'Junio',
  'Julio', 'Agosto', 'Septiembre', 'Octubre', 'Noviembre', 'Diciembre',
];
const _diasSemana = ['LUN', 'MAR', 'MIER', 'JUEV', 'VIER', 'SAB', 'DOM'];

/// Concepto de una fila: nombre en TEXTO, nombre en el resumen de la derecha (vacío = sin total) y su valor en un parte.
typedef _Concepto = (String, String, String Function(ParteTrabajo));

/// Filas de los pluses fijos de antes y su id.
const _pluses = {
  'Plus Carga': 'carga',
  'Plus Cond.': 'conductor',
  'Plus Cond. TRAILER': 'conductor_trailer',
  'PLUS PORTUGAL': 'portugal',
  'PLUS LAVANDERIA': 'lavanderia',
  'P.22 DIAS FUERA': 'dias_fuera_22',
};

final _conceptos = <_Concepto>[
  ('Proyecto', '', (p) => p.descanso ? 'DES' : p.proyectos),
  ('Normal', 'Hr.N', (p) => p.descanso ? 'DES' : (p.normales == 0 ? '' : horasTexto(p.normales))),
  ('H.EXTRAS', 'Hr.Ex', (p) => p.extras == 0 ? '' : horasTexto(p.extras)),
  ('Nocturnidad', 'Nocturnidad', (p) => p.nocturnidad == 0 ? '' : horasTexto(p.nocturnidad)),
  ('Desayuno', 'Desayuno', (p) => p.dietas.contains('desayuno') ? '1' : ''),
  ('Comida', 'Comida', (p) => p.dietas.contains('comida') ? '1' : ''),
  ('Cena', 'Cena', (p) => p.dietas.contains('cena') ? '1' : ''),
  ('Pernocta', 'Pernocta', (p) => p.dietas.contains('pernocta') ? '1' : ''),
  ('Plus Carga', 'Plus Carga', (p) => p.pluses.contains('carga') ? '1' : ''),
  ('Plus Cond.', 'Plus Cond.', (p) => p.pluses.contains('conductor') ? '1' : ''),
  ('Plus Cond. TRAILER', 'Plus Cond. TRAILER', (p) => p.pluses.contains('conductor_trailer') ? '1' : ''),
  ('PLUS PORTUGAL', 'PLUS PORTUGAL', (p) => p.pluses.contains('portugal') ? '1' : ''),
  ('PLUS LAVANDERIA', 'PLUS LAVANDERIA', (p) => p.pluses.contains('lavanderia') ? '1' : ''),
  ('P.22 DIAS FUERA', 'P.22 DIAS FUERA', (p) => p.pluses.contains('dias_fuera_22') ? '1' : ''),
  ('VEHICULO', '', (p) => p.vehiculo),
];

/// Un operario en la hoja: su nombre y, por concepto, la celda de cada día, el total del mes y, con preciario, el
/// precio y el importe (total × precio).
class BloqueOperario {
  final String nombre;
  final List<({String concepto, String resumen, List<String> dias, String total, String precio, String importe})> filas;
  const BloqueOperario(this.nombre, this.filas);
}

class HojaPartes {
  final int anio, mes;
  final List<BloqueOperario> bloques;

  /// Cada línea trabajada, para la segunda hoja («Partes»).
  final List<List<String>> lineas;

  /// Con preciario: columnas PRECIO e IMPORTE y, al final de cada operario, el total en euros.
  final bool conImportes;
  const HojaPartes(this.anio, this.mes, this.bloques, this.lineas, {this.conImportes = false});

  int get dias => DateTime(anio, mes + 1, 0).day;
  String get titulo => '${nombresMes[mes - 1]} $anio';
  String diaSemana(int d) => _diasSemana[DateTime(anio, mes, d).weekday - 1];
  bool finde(int d) => DateTime(anio, mes, d).weekday >= DateTime.saturday;
}

/// La hoja, sin red: los operarios activos y cualquiera con partes ese mes, por nombre. Con [precio] (el del
/// preciario: operario y fila → €), cada fila lleva su precio y su importe, y cada operario su total en euros.
/// Con [plusesDe] (los pluses de la categoría de cada operario: id y nombre), una fila por cada uno, antes del
/// vehículo; entonces los pluses fijos de antes solo salen si ese operario tiene alguno ese mes.
HojaPartes hojaPartes(
  int anio,
  int mes,
  List<ParteTrabajo> partes,
  List<Trabajador> trabajadores, {
  double? Function(String trabajadorId, String fila)? precio,
  List<(String, String)> Function(String trabajadorId)? plusesDe,
  String Function(String id)? nombrePlus,
}) {
  final dias = DateTime(anio, mes + 1, 0).day;
  final porOperario = <String, Map<int, ParteTrabajo>>{};
  for (final p in partes) {
    (porOperario[p.trabajadorId] ??= {})[p.fecha.day] = p;
  }
  final operarios = [
    for (final w in trabajadores)
      if (w.activo || porOperario.containsKey(w.id)) w,
  ]..sort((a, b) => a.nombreCompleto.toLowerCase().compareTo(b.nombreCompleto.toLowerCase()));
  final nombreDe = {for (final w in trabajadores) w.id: w.nombreCompleto};

  final bloques = [
    for (final w in operarios)
      () {
        var euros = 0.0;
        // Pluses de su categoría, más los que tenga en sus partes y ya no estén (quitados o de otra categoría).
        final suyos = plusesDe?.call(w.id) ?? const <(String, String)>[];
        final usados = {
          for (final p in porOperario[w.id]?.values ?? const <ParteTrabajo>[])
            for (final x in p.pluses)
              if (!plusesParte.containsKey(x)) x,
        };
        final propios = [
          ...suyos,
          for (final id in usados)
            if (!suyos.any((x) => x.$1 == id)) (id, nombrePlus?.call(id) ?? 'Plus'),
        ];
        final legado = {
          for (final p in porOperario[w.id]?.values ?? const <ParteTrabajo>[]) ...p.pluses.where(plusesParte.containsKey),
        };
        final conceptos = <(String, String, String Function(ParteTrabajo), String)>[
          for (final (i, (concepto, resumen, valor)) in _conceptos.indexed)
            if (i < _conceptos.length - 1 &&
                (propios.isEmpty || !_pluses.containsKey(concepto) || legado.contains(_pluses[concepto])))
              (concepto, resumen, valor, concepto),
          for (final (id, nombre) in propios)
            (nombre.toUpperCase(), nombre.toUpperCase(), (ParteTrabajo p) => p.pluses.contains(id) ? '1' : '', 'plus:$id'),
          (_conceptos.last.$1, _conceptos.last.$2, _conceptos.last.$3, _conceptos.last.$1),
        ];
        final filas = [
          for (final (concepto, resumen, valor, clave) in conceptos)
            () {
              final celdas = [
                for (var d = 1; d <= dias; d++) porOperario[w.id]?[d] == null ? '' : valor(porOperario[w.id]![d]!),
              ];
              final total = celdas.fold(0.0, (a, x) => a + (double.tryParse(x) ?? 0));
              final p = resumen.isEmpty ? null : precio?.call(w.id, clave);
              if (p != null) euros += total * p;
              return (
                concepto: concepto,
                resumen: resumen,
                dias: celdas,
                total: resumen.isEmpty || total == 0 ? '' : horasTexto(total),
                precio: p == null ? '' : p.toStringAsFixed(2),
                importe: p == null || total == 0 ? '' : (total * p).toStringAsFixed(2),
              );
            }(),
        ];
        return BloqueOperario(
          [w.nombreCompleto.toUpperCase(), if (w.titulos.trim().isNotEmpty) w.titulos.trim().toUpperCase()].join('\n'),
          [
            ...filas,
            if (precio != null)
              (
                concepto: 'TOTAL €',
                resumen: '',
                dias: List.filled(dias, ''),
                total: '',
                precio: '',
                importe: euros.toStringAsFixed(2),
              ),
          ],
        );
      }(),
  ];

  final lineas = <List<String>>[
    for (final p in [...partes]..sort((a, b) => a.fecha.compareTo(b.fecha)))
      if (p.descanso)
        [fecha(p.fecha), nombreDe[p.trabajadorId] ?? '', 'DES', '', '', '', 'Descanso', p.observaciones]
      else
        for (final l in p.lineas)
          [
            fecha(p.fecha),
            nombreDe[p.trabajadorId] ?? '',
            l.proyecto,
            l.inicio == null ? '' : hhmm(l.inicio!),
            l.fin == null ? '' : hhmm(l.fin!),
            l.horas == 0 ? '' : horasTexto(l.horas),
            l.trabajo,
            p.observaciones,
          ],
  ];
  return HojaPartes(anio, mes, bloques, lineas, conImportes: precio != null);
}

// ── Colores de la hoja (los mismos en la vista previa y en el Excel) ──

const _cCabecera = Color(0xFFD9E1F2), _cFinde = Color(0xFFD9D9D9), _cFindeCabecera = Color(0xFFBFBFBF);
const _cDescanso = Color(0xFF92D050), _cNombre = Color(0xFFDDEBF7), _cTotal = Color(0xFFFFF2CC);
const _cLinea = Color(0xFF9E9E9E), _cTinta = Color(0xFF1F1F1F);

String _argb(Color c) => c.toARGB32().toRadixString(16).toUpperCase().padLeft(8, '0');

// ── Excel ──

/// Estilos de celda del .xlsx (índices de cellXfs).
const _xNormal = 1, _xCabecera = 2, _xFindeCabecera = 3, _xFinde = 4, _xDescanso = 5, _xNombre = 6,
    _xConcepto = 7, _xTotal = 8, _xResumen = 9;

final _cifra = RegExp(r'^(0|[1-9]\d*)(\.\d+)?$');

String _esc(String x) => const HtmlEscape(HtmlEscapeMode.element).convert(x).replaceAll('"', '&quot;');

String _col(int i) {
  var n = i + 1, s = '';
  while (n > 0) {
    final r = (n - 1) % 26;
    s = String.fromCharCode(65 + r) + s;
    n = (n - 1) ~/ 26;
  }
  return s;
}

String _celda(int fila, int col, String x, int estilo) {
  final ref = '${_col(col)}${fila + 1}';
  if (x.isEmpty) return '<c r="$ref" s="$estilo"/>';
  if (_cifra.hasMatch(x)) return '<c r="$ref" s="$estilo"><v>$x</v></c>';
  return '<c r="$ref" s="$estilo" t="inlineStr"><is><t xml:space="preserve">${_esc(x)}</t></is></c>';
}

String _hojaMes(HojaPartes h) {
  final dias = h.dias, cTotal = dias + 2, cResumen = dias + 3, cPrecio = dias + 4, cImporte = dias + 5;
  // Con preciario, detrás del total: PRECIO e IMPORTE.
  String importes(int f, String precio, String importe, int estilo) =>
      h.conImportes ? '${_celda(f, cPrecio, precio, estilo)}${_celda(f, cImporte, importe, estilo)}' : '';
  final filas = StringBuffer(), uniones = <String>[];
  var f = 0;
  for (final (n, b) in h.bloques.indexed) {
    if (n > 0) f++; // una fila en blanco entre operarios
    // Cabecera: OPERARIOS · TEXTO · día de la semana… / número de día.
    filas.write('<row r="${f + 1}">${_celda(f, 0, 'OPERARIOS', _xCabecera)}${_celda(f, 1, 'TEXTO', _xCabecera)}');
    for (var d = 1; d <= dias; d++) {
      filas.write(_celda(f, d + 1, h.diaSemana(d), h.finde(d) ? _xFindeCabecera : _xCabecera));
    }
    filas.write('${_celda(f, cTotal, '', _xCabecera)}${_celda(f, cResumen, 'TOTAL', _xCabecera)}');
    filas.write('${importes(f, 'PRECIO €', 'IMPORTE €', _xCabecera)}</row>');
    f++;
    filas.write('<row r="${f + 1}">${_celda(f, 0, '', _xCabecera)}${_celda(f, 1, '', _xCabecera)}');
    for (var d = 1; d <= dias; d++) {
      filas.write(_celda(f, d + 1, '$d', h.finde(d) ? _xFindeCabecera : _xCabecera));
    }
    filas.write('${_celda(f, cTotal, '', _xCabecera)}${_celda(f, cResumen, '', _xCabecera)}');
    filas.write('${importes(f, '', '', _xCabecera)}</row>');
    uniones.add('A${f}:A${f + 1}');
    f++;
    final primera = f;
    for (final x in b.filas) {
      filas.write('<row r="${f + 1}">${_celda(f, 0, f == primera ? b.nombre : '', _xNombre)}');
      filas.write(_celda(f, 1, x.concepto, _xConcepto));
      for (var d = 1; d <= dias; d++) {
        final v = x.dias[d - 1];
        filas.write(_celda(f, d + 1, v, v == 'DES' ? _xDescanso : (h.finde(d) ? _xFinde : _xNormal)));
      }
      filas.write(_celda(f, cTotal, x.resumen, _xResumen));
      filas.write(_celda(f, cResumen, x.total, _xTotal));
      filas.write('${importes(f, x.precio, x.importe, x.concepto == 'TOTAL €' ? _xTotal : _xResumen)}</row>');
      f++;
    }
    uniones.add('A${primera + 1}:A$f');
  }
  final cols = StringBuffer('<cols><col min="1" max="1" width="24" customWidth="1"/>'
      '<col min="2" max="2" width="19" customWidth="1"/>'
      '<col min="3" max="${dias + 2}" width="6.5" customWidth="1"/>'
      '<col min="${cTotal + 1}" max="${cTotal + 1}" width="17" customWidth="1"/>'
      '<col min="${cResumen + 1}" max="${cResumen + 1}" width="8" customWidth="1"/>'
      '${h.conImportes ? '<col min="${cPrecio + 1}" max="${cImporte + 1}" width="11" customWidth="1"/>' : ''}</cols>');
  return '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
      '<sheetViews><sheetView workbookViewId="0" zoomScale="90"><pane xSplit="2" topLeftCell="C1" activePane="topRight" '
      'state="frozen"/></sheetView></sheetViews>'
      '<sheetFormatPr defaultRowHeight="14"/>$cols<sheetData>$filas</sheetData>'
      '${uniones.isEmpty ? '' : '<mergeCells count="${uniones.length}">${uniones.map((u) => '<mergeCell ref="$u"/>').join()}</mergeCells>'}'
      '</worksheet>';
}

String _hojaLineas(List<List<String>> lineas) {
  const cabecera = ['Fecha', 'Operario', 'Proyecto', 'Empieza', 'Acaba', 'Horas', 'Trabajo realizado', 'Observaciones'];
  const anchos = [12, 26, 18, 9, 9, 8, 40, 40];
  final b = StringBuffer('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
      '<sheetViews><sheetView workbookViewId="0"><pane ySplit="1" topLeftCell="A2" activePane="bottomLeft" '
      'state="frozen"/></sheetView></sheetViews><cols>');
  for (final (i, w) in anchos.indexed) {
    b.write('<col min="${i + 1}" max="${i + 1}" width="$w" customWidth="1"/>');
  }
  b.write('</cols><sheetData><row r="1">');
  for (final (c, x) in cabecera.indexed) {
    b.write(_celda(0, c, x, _xCabecera));
  }
  b.write('</row>');
  for (final (r, fila) in lineas.indexed) {
    b.write('<row r="${r + 2}">');
    for (final (c, x) in fila.indexed) {
      b.write(_celda(r + 1, c, x, c == 2 && x == 'DES' ? _xDescanso : _xConcepto));
    }
    b.write('</row>');
  }
  return (b..write('</sheetData></worksheet>')).toString();
}

/// El .xlsx: la hoja del mes y, detrás, la de cada línea trabajada.
Uint8List xlsxPartes(HojaPartes h) {
  final a = Archive();
  void poner(String ruta, String texto) => a.addFile(ArchiveFile.bytes(ruta, utf8.encode(texto)));
  const xml = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>';
  final hojas = [(h.titulo, _hojaMes(h)), ('Partes', _hojaLineas(h.lineas))];
  poner(
    '[Content_Types].xml',
    '$xml<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
        '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
        '<Default Extension="xml" ContentType="application/xml"/>'
        '<Override PartName="/xl/workbook.xml" '
        'ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>'
        '<Override PartName="/xl/styles.xml" '
        'ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>'
        '${[for (var i = 1; i <= hojas.length; i++) '<Override PartName="/xl/worksheets/sheet$i.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>'].join()}'
        '</Types>',
  );
  poner(
    '_rels/.rels',
    '$xml<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '<Relationship Id="rId1" '
        'Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" '
        'Target="xl/workbook.xml"/></Relationships>',
  );
  poner(
    'xl/workbook.xml',
    '$xml<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" '
        'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"><sheets>'
        '${[for (final (i, (n, _)) in hojas.indexed) '<sheet name="${_esc(n)}" sheetId="${i + 1}" r:id="rId${i + 1}"/>'].join()}'
        '</sheets></workbook>',
  );
  poner(
    'xl/_rels/workbook.xml.rels',
    '$xml<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '${[for (var i = 1; i <= hojas.length; i++) '<Relationship Id="rId$i" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet$i.xml"/>'].join()}'
        '<Relationship Id="rId${hojas.length + 1}" '
        'Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/>'
        '</Relationships>',
  );
  String relleno(Color c) => '<fill><patternFill patternType="solid"><fgColor rgb="${_argb(c)}"/></patternFill></fill>';
  const centro = '<alignment horizontal="center" vertical="center"/>';
  poner(
    'xl/styles.xml',
    '$xml<styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
        '<fonts count="2"><font><sz val="9"/><name val="Calibri"/></font>'
        '<font><b/><sz val="9"/><name val="Calibri"/></font></fonts>'
        '<fills count="8"><fill><patternFill patternType="none"/></fill><fill><patternFill patternType="gray125"/></fill>'
        '${relleno(_cCabecera)}${relleno(_cFindeCabecera)}${relleno(_cFinde)}${relleno(_cDescanso)}'
        '${relleno(_cNombre)}${relleno(_cTotal)}</fills>'
        '<borders count="2"><border/><border>'
        '${['left', 'right', 'top', 'bottom'].map((l) => '<$l style="thin"><color rgb="${_argb(_cLinea)}"/></$l>').join()}'
        '</border></borders>'
        '<cellStyleXfs count="1"><xf/></cellStyleXfs>'
        '<cellXfs count="10"><xf/>'
        '<xf borderId="1" applyBorder="1" applyAlignment="1">$centro</xf>' // 1 normal
        '<xf fontId="1" fillId="2" borderId="1" applyFont="1" applyFill="1" applyBorder="1" applyAlignment="1">$centro</xf>' // 2 cabecera
        '<xf fontId="1" fillId="3" borderId="1" applyFont="1" applyFill="1" applyBorder="1" applyAlignment="1">$centro</xf>' // 3 finde cabecera
        '<xf fillId="4" borderId="1" applyFill="1" applyBorder="1" applyAlignment="1">$centro</xf>' // 4 finde
        '<xf fontId="1" fillId="5" borderId="1" applyFont="1" applyFill="1" applyBorder="1" applyAlignment="1">$centro</xf>' // 5 DES
        '<xf fontId="1" fillId="6" borderId="1" applyFont="1" applyFill="1" applyBorder="1" applyAlignment="1">'
        '<alignment horizontal="center" vertical="center" wrapText="1"/></xf>' // 6 nombre
        '<xf borderId="1" applyBorder="1" applyAlignment="1"><alignment vertical="center"/></xf>' // 7 concepto
        '<xf fontId="1" fillId="7" borderId="1" applyFont="1" applyFill="1" applyBorder="1" applyAlignment="1">$centro</xf>' // 8 total
        '<xf fontId="1" borderId="1" applyFont="1" applyBorder="1" applyAlignment="1"><alignment horizontal="right" vertical="center"/></xf>' // 9 resumen
        '</cellXfs></styleSheet>',
  );
  for (final (i, (_, x)) in hojas.indexed) {
    poner('xl/worksheets/sheet${i + 1}.xml', x);
  }
  return ZipEncoder().encodeBytes(a);
}

// ── Vista previa ──

/// Excel del mes a pantalla completa, como la descarga de un PDF: arriba el mes y «Descargar Excel»; debajo la hoja
/// tal como saldrá en el Excel. Solo entran los partes validados por la oficina.
Future<void> abrirVistaPreviaPartes(BuildContext context, {DateTime? mes}) => showDialog(
  context: context,
  barrierColor: P.velo(),
  builder: (_) => _VistaPrevia(mes ?? DateTime(DateTime.now().year, DateTime.now().month)),
);

class _VistaPrevia extends StatefulWidget {
  final DateTime mes;
  const _VistaPrevia(this.mes);

  @override
  State<_VistaPrevia> createState() => _VistaPreviaState();
}

class _VistaPreviaState extends State<_VistaPrevia> {
  late DateTime mes = widget.mes;

  /// Partes validados del mes.
  List<ParteTrabajo>? partes;
  bool error = false, descargando = false;
  final _h = ScrollController(), _v = ScrollController();

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  @override
  void dispose() {
    _h.dispose();
    _v.dispose();
    super.dispose();
  }

  Future<void> _cargar() async {
    setState(() {
      partes = null;
      error = false;
    });
    try {
      final desde = DateTime(mes.year, mes.month), hasta = DateTime(mes.year, mes.month + 1, 0);
      final filas = await store.nube!.partesTrabajo(desde, hasta);
      final precios = await cargarPreciario();
      if (mounted) {
        setState(() => preciario = precios);
        setState(() => partes = [
          for (final f in filas)
            if (ParteTrabajo.fromFila(f) case final p when p.estado == EstadoParte.validado) p,
        ]);
      }
    } catch (e) {
      debugPrint('Pultec: no se pudo leer los partes del mes: $e');
      if (mounted) setState(() => error = true);
    }
  }

  void _mover(int n) {
    mes = DateTime(mes.year, mes.month + n);
    _cargar();
  }

  /// Preciario de la empresa: sin categorías, la hoja sale sin precios.
  Preciario? preciario;

  HojaPartes? get _hoja => partes == null
      ? null
      : hojaPartes(
          mes.year,
          mes.month,
          partes!,
          store.trabajadores,
          precio: preciario == null || preciario!.categorias.isEmpty ? null : preciario!.delMes(mes.year, mes.month),
          plusesDe: preciario?.plusesOperario,
          nombrePlus: nombrePlus,
        );

  Future<void> _descargar(HojaPartes? h) async {
    if (h == null || descargando) return;
    setState(() => descargando = true);
    try {
      await descargar(
        xlsxPartes(h),
        'Partes ${h.titulo.toLowerCase()}.xlsx',
        'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
      );
    } catch (e) {
      debugPrint('Pultec: no se pudo descargar el Excel de partes: $e');
      if (mounted) avisoAbajo(context, 'No se ha podido descargar. Inténtalo de nuevo.');
    }
    if (mounted) setState(() => descargando = false);
  }

  Widget _barra(HojaPartes? h) {
    final n = partes?.length ?? 0;
    return Container(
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
                  'Excel de partes de trabajo',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
                ),
                Text(
                  h == null ? 'Cargando…' : '$n ${n == 1 ? 'parte validado' : 'partes validados'}',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(color: P.textoSuave),
                ),
              ],
            ),
          ),
          BotonAccion('Mes anterior', icono: Icons.chevron_left_rounded, soloIcono: true, onPressed: () => _mover(-1)),
          SizedBox(
            width: 140,
            child: Text(
              '${nombresMes[mes.month - 1]} ${mes.year}',
              textAlign: TextAlign.center,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
          BotonAccion('Mes siguiente', icono: Icons.chevron_right_rounded, soloIcono: true, onPressed: () => _mover(1)),
          const SizedBox(width: 16),
          BotonPrimario(
            descargando ? 'Preparando…' : 'Descargar Excel',
            icono: Icons.download_rounded,
            conIcono: true,
            onPressed: () => _descargar(h),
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
  }

  @override
  Widget build(BuildContext context) {
    final h = _hoja;
    return Dialog.fullscreen(
      backgroundColor: P.fondo,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _barra(h),
          Expanded(
            child: Padding(
              padding: margenPagina,
              child: error
                  ? Center(
                      child: Text('No se han podido traer los partes. Revisa la conexión.', style: TextStyle(color: P.textoSuave)),
                    )
                  : h == null
                  ? const Center(child: CircularProgressIndicator())
                  : h.bloques.isEmpty
                  ? Vacio(
                      icono: Icons.table_view_outlined,
                      titulo: 'La hoja sale vacía',
                      texto: 'Aún no hay operarios.',
                    )
                  : DecoratedBox(
                      // La hoja va sobre blanco, como en Excel, también con el tema oscuro.
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(P.radio),
                        border: Border.all(color: P.borde),
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(P.radio),
                        child: ScrollbarTheme(
                          data: ScrollbarTheme.of(context).copyWith(crossAxisMargin: 6, mainAxisMargin: 6),
                          child: Scrollbar(
                            controller: _v,
                            child: SingleChildScrollView(
                              controller: _v,
                              padding: const EdgeInsets.all(16),
                              child: Scrollbar(
                                controller: _h,
                                notificationPredicate: (n) => n.depth == 0,
                                child: SingleChildScrollView(
                                  controller: _h,
                                  scrollDirection: Axis.horizontal,
                                  child: _Hoja(h),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

/// La hoja dibujada como en Excel: mismas columnas, colores y bordes.
class _Hoja extends StatelessWidget {
  final HojaPartes h;
  const _Hoja(this.h);

  static const _alto = 20.0, _anchoNombre = 150.0, _anchoTexto = 118.0, _anchoDia = 38.0;
  static const _anchoResumen = 104.0, _anchoTotal = 50.0, _anchoEuros = 72.0;

  Widget _c(String x, double ancho, Color? fondo, {bool negrita = false, Alignment al = Alignment.center, double? alto}) =>
      Container(
        width: ancho,
        height: alto ?? _alto,
        alignment: al,
        padding: const EdgeInsets.symmetric(horizontal: 3),
        decoration: BoxDecoration(
          color: fondo,
          border: Border.all(color: _cLinea, width: .5),
        ),
        child: Text(
          x,
          maxLines: alto == null ? 1 : 6,
          overflow: TextOverflow.clip,
          textAlign: al == Alignment.center ? TextAlign.center : TextAlign.start,
          style: TextStyle(fontSize: 10.5, height: 1.15, color: _cTinta, fontWeight: negrita ? FontWeight.w700 : FontWeight.w400),
        ),
      );

  Widget _bloque(BloqueOperario b) {
    final dias = h.dias;
    Widget cabecera(String a, String t, String Function(int) dia, String r) => Row(
      children: [
        _c(a, _anchoNombre, _cCabecera, negrita: true),
        _c(t, _anchoTexto, _cCabecera, negrita: true),
        for (var d = 1; d <= dias; d++) _c(dia(d), _anchoDia, h.finde(d) ? _cFindeCabecera : _cCabecera, negrita: true),
        _c('', _anchoResumen, _cCabecera),
        _c(r, _anchoTotal, _cCabecera, negrita: true),
        if (h.conImportes) ...[
          _c(r.isEmpty ? '' : 'PRECIO €', _anchoEuros, _cCabecera, negrita: true),
          _c(r.isEmpty ? '' : 'IMPORTE €', _anchoEuros, _cCabecera, negrita: true),
        ],
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        cabecera('OPERARIOS', 'TEXTO', h.diaSemana, 'TOTAL'),
        cabecera('', '', (d) => '$d', ''),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _c(b.nombre, _anchoNombre, _cNombre, negrita: true, alto: _alto * b.filas.length),
            Column(
              children: [
                for (final x in b.filas)
                  Row(
                    children: [
                      _c(x.concepto, _anchoTexto, null, al: Alignment.centerLeft),
                      for (var d = 1; d <= dias; d++)
                        _c(
                          x.dias[d - 1],
                          _anchoDia,
                          x.dias[d - 1] == 'DES' ? _cDescanso : (h.finde(d) ? _cFinde : null),
                          negrita: x.dias[d - 1] == 'DES',
                        ),
                      _c(x.resumen, _anchoResumen, null, negrita: true, al: Alignment.centerRight),
                      _c(x.total, _anchoTotal, _cTotal, negrita: true),
                      if (h.conImportes) ...[
                        _c(x.precio, _anchoEuros, null, al: Alignment.centerRight),
                        _c(x.importe, _anchoEuros, x.concepto == 'TOTAL €' ? _cTotal : null, negrita: true, al: Alignment.centerRight),
                      ],
                    ],
                  ),
              ],
            ),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      for (final (i, b) in h.bloques.indexed) ...[if (i > 0) const SizedBox(height: _alto), _bloque(b)],
    ],
  );
}
