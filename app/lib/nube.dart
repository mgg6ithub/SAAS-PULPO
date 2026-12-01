import 'dart:async';
import 'dart:convert';
import 'dart:ui' show Color;

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'columnas.dart';
import 'en_vivo.dart';
import 'industrial/activo.dart';
import 'industrial/incidencia.dart';
import 'industrial/plan.dart';
import 'informes.dart';
import 'marca.dart';
import 'models.dart';
import 'store.dart';
import 'theme.dart' show P, TipoInfo, competencias, iconosTipo, tipos;

/// Supabase a la que se conecta la app. Sin `--dart-define` es producción (lo que compila `tool/build_pages.sh`);
/// en desarrollo `tool/vivo.py` pasa la Supabase local (`supabase start`) y producción no se toca.
const supabaseUrl = String.fromEnvironment('SUPABASE_URL', defaultValue: 'https://gvasthxiqckmekwvhtrg.supabase.co');

/// Desarrollo contra la Supabase local (o su pasarela): solo aquí salen las Simulaciones (en producción, no).
final entornoLocal = supabaseUrl.contains('localhost') || supabaseUrl.contains('127.0.0.1');

/// Clave publicable: está pensada para ir dentro de la app. La secreta (`service_role`) nunca.
const supabasePublicable = String.fromEnvironment(
  'SUPABASE_PUBLICABLE',
  defaultValue: 'sb_publishable_jGH8ZqhOiUZOttnNh8AOSg_BHvqppBQ',
);

/// Web pública de Pultec (la landing). En desarrollo `tool/vivo.py` pasa la local (localhost:8001).
const landingUrl = String.fromEnvironment('LANDING_URL', defaultValue: 'https://pultec.io/');

/// El enlace de invitación ya se usó, caducó o no existe.
class InvitacionNoValida implements Exception {
  const InvitacionNoValida();
}

/// La cuenta es de la otra marca (residencial o industrial): no puede entrar en esta app.
class CuentaDeOtraMarca implements Exception {
  const CuentaDeOtraMarca();
}

/// Pultec (IPT-013): la cuenta no trae invitación ni es de ninguna empresa industrial.
class SinInvitacion implements Exception {
  const SinInvitacion();
}

/// La empresa se quedaría sin administrador (quitar o degradar al último, o borrar su cuenta).
/// La empresa ya tiene Premium: en vez de pagar otra vez, se abre la gestión del plan.
class YaPremium implements Exception {}

/// Plan de una empresa, tal como lo ha dejado Stripe (tabla `suscripciones`).
class PlanEmpresa {
  /// Premium vigente: activo, en prueba o con un cobro fallido que Stripe aún reintenta.
  final bool premium;
  final String? estado, periodo;

  /// Fin del periodo pagado: próxima renovación o, si se ha cancelado, último día de Premium.
  final DateTime? fin;
  final bool cancelaAlFinal;

  /// Ya es cliente de Stripe (tiene tarjeta o facturas): puede abrir el portal.
  final bool conCliente;

  const PlanEmpresa({
    this.premium = false,
    this.estado,
    this.periodo,
    this.fin,
    this.cancelaAlFinal = false,
    this.conCliente = false,
  });

  bool get pagoPendiente => premium && estado == 'past_due';

  factory PlanEmpresa.desde(Map<String, dynamic>? r) {
    if (r == null) return const PlanEmpresa();
    final estado = r['estado'] as String?;
    return PlanEmpresa(
      premium: r['plan'] == 'premium' && const ['active', 'trialing', 'past_due'].contains(estado),
      estado: estado,
      periodo: r['periodo'] as String?,
      fin: DateTime.tryParse(r['fin_periodo'] as String? ?? '')?.toLocal(),
      cancelaAlFinal: r['cancela_al_final'] == true,
      conCliente: r['stripe_customer_id'] != null,
    );
  }
}

class UltimoAdministrador implements Exception {
  const UltimoAdministrador();
}

/// Una cuenta con acceso a la empresa.
typedef Acceso = ({String usuarioId, String correo, String nombre, String rol, String? trabajadorId});

/// Una empresa de la cuenta, para el selector de empresas: [icono] es una clave de `iconosTipo`.
/// Automatización de la empresa: cuando pasa [evento] (`incidencia` u `ot_vencida`), un
/// correo a [correo].
typedef AvisoCorreo = ({String id, String evento, String correo, bool activa});
typedef EmpresaDeCuenta = ({String id, String nombre, String rol, String icono, Color color});

/// Invitación sin usar y sin caducar.
typedef InvitacionPendiente = ({String id, String codigo, String rol, String? trabajadorId, DateTime caduca});

/// Datos que el [Store] tenía cargados y que se guardan en Supabase.
typedef _Filas = Map<String, Map<String, Map<String, dynamic>>>;

/// Conexión con Supabase para una cuenta y una empresa: lee todo al entrar y, después, guarda solo lo que cambia.
class Nube {
  Nube._(
    this.empresaId, {
    required this.nueva,
    this.nombre = '',
    this.tipo = '',
    this.rol = 'admin',
    this.trabajadorId,
  });

  final String empresaId;

  /// Nombre de la empresa, para enseñarlo en Mi cuenta (se cambia en el sitio desde Inicio).
  String nombre;

  /// A qué se dedica (clave de [tiposEmpresa]): una empresa nueva arranca solo con sus plantillas.
  final String tipo;

  /// Tipos de empresa al crearla → tipo de las plantillas con las que arranca (null = todas).
  static const tiposEmpresa = <String, String?>{
    'Ascensores': 'Ascensor',
    'Calderas': 'Caldera',
    'Jardinería': 'Jardinería',
    'Limpieza': 'Limpieza',
    'Varios': null,
  };

  bool get esAdmin => rol == 'admin';

  /// `admin` (todo) o `trabajador` (solo sus trabajos, el resto lo recorta la base de datos).
  final String rol;

  /// Ficha del trabajador (solo con rol `trabajador`).
  final String? trabajadorId;

  bool get esTrabajador => rol == 'trabajador';

  /// La empresa se acaba de crear: el [Store] la rellena con las plantillas iniciales.
  final bool nueva;

  /// Último fallo al guardar (null = todo guardado). Se vuelve a intentar solo.
  static final error = ValueNotifier<String?>(null);

  static SupabaseClient get _db => Supabase.instance.client;

  static Future<void> iniciar() => Supabase.initialize(url: supabaseUrl, publishableKey: supabasePublicable);

  /// Código del enlace de invitación (`?invitacion=…`), pendiente de aceptar.
  static String? invitacion;

  /// Guarda el código del enlace (o recupera el último guardado), por si hay que confirmar el correo
  /// y volver a entrar antes de aceptarlo.
  static Future<void> recordarInvitacion(String? delEnlace) async {
    final prefs = await SharedPreferences.getInstance();
    if (delEnlace != null && delEnlace.isNotEmpty) await prefs.setString('pulpo_invitacion', delEnlace);
    invitacion = prefs.getString('pulpo_invitacion');
  }

  /// A qué empresa y con qué rol une la invitación pendiente (null si ya no vale). Se puede ver sin sesión.
  static Future<({String empresa, String rol, String? trabajador})?> verInvitacion() async {
    final r = await _db.rpc('ver_invitacion', params: {'p_codigo': invitacion}) as List;
    if (r.isEmpty) return null;
    final i = r.first as Map;
    return (empresa: i['empresa'] as String, rol: i['rol'] as String, trabajador: i['trabajador'] as String?);
  }

  /// Viene de «Probar gratis» / «Empezar con Premium» de la landing (`?registro=1`): abre en «Crea tu cuenta».
  static bool registro = false;

  /// Plan elegido en la landing (`?plan=premium&periodo=anual`), para el paso de pago. Se guarda en el navegador
  /// porque el enlace de confirmar el correo vuelve a la app sin esos parámetros.
  static String? plan, periodo;

  static Future<void> recordarPlan(Map<String, String> enlace) async {
    final prefs = await SharedPreferences.getInstance();
    registro = enlace['registro'] == '1';
    if (enlace['plan'] case final p? when p.isNotEmpty) {
      await prefs.setString('pultec_plan', p);
      await prefs.setString('pultec_periodo', enlace['periodo'] == 'anual' ? 'anual' : 'mensual');
    }
    plan = prefs.getString('pultec_plan');
    periodo = prefs.getString('pultec_periodo');
  }

  /// El plan de la landing ya se ha usado (se ha abierto el pago o no tocaba): no se vuelve a ofrecer solo.
  static Future<void> olvidarPlan() async {
    plan = periodo = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('pultec_plan');
    await prefs.remove('pultec_periodo');
  }

  static Future<void> _olvidarInvitacion() async {
    invitacion = null;
    await (await SharedPreferences.getInstance()).remove('pulpo_invitacion');
  }

  /// Cambia cada vez que hay que volver a abrir la empresa (se ha cambiado, creado o borrado una).
  static final reabrir = ValueNotifier<int>(0);

  /// Empresa recién creada desde la cuenta: al abrirla arranca con sus plantillas.
  static String? _recienCreada;

  /// Entra en la empresa de la cuenta (primero acepta la invitación, si trae una): la de la invitación, la última
  /// elegida o, si no, una donde sea administradora. Si no tiene ninguna, la base le crea una y la hace
  /// administradora. Todo eso lo decide la función `entrar` de una en una por cuenta: varias pestañas comparten
  /// la sesión y, si no, una aceptaba la invitación mientras otra creaba una empresa propia.
  static Future<Nube> abrir() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload(); // otra pestaña puede haber guardado o gastado el código
    invitacion ??= prefs.getString('pulpo_invitacion');
    final Map r;
    try {
      final datos = {'p_codigo': invitacion, if (industrial) 'p_marca': _marca};
      r = (await _db.rpc('entrar', params: datos) as List).single as Map;
    } on PostgrestException catch (e) {
      if (e.code == 'P0001') {
        await _olvidarInvitacion();
        throw const InvitacionNoValida();
      }
      if (e.code == 'P0002') {
        await _db.auth.signOut(scope: SignOutScope.local);
        throw const CuentaDeOtraMarca();
      }
      if (e.code == 'P0003') {
        await _db.auth.signOut(scope: SignOutScope.local);
        throw const SinInvitacion();
      }
      rethrow;
    }
    if (invitacion != null) await _olvidarInvitacion();
    if (r['empresa'] != null) await prefs.setString('pulpo_empresa', r['empresa'] as String);
    if (r['creada'] == true) {
      _recienCreada = r['empresa'] as String;
      creadaAlEntrar = true;
    }
    await _abierta?._enVivo?.parar();
    final ms = await _db
        .from('miembros')
        .select('empresa_id, rol, trabajador_id, empresas!inner(marca)')
        .eq('usuario_id', _db.auth.currentUser!.id)
        .eq('empresas.marca', _marca);
    final elegida = prefs.getString('pulpo_empresa');
    final m = ms.firstWhere(
      (x) => x['empresa_id'] == elegida,
      orElse: () => ms.firstWhere((x) => x['rol'] == 'admin', orElse: () => ms.first),
    );
    final id = m['empresa_id'] as String;
    final e = await _db.from('empresas').select('nombre, tipo').eq('id', id).single();
    final nueva = id == _recienCreada;
    _recienCreada = null;
    return _abierta = Nube._(
      id,
      nueva: nueva,
      nombre: e['nombre'] as String,
      tipo: e['tipo'] as String,
      rol: m['rol'] as String,
      trabajadorId: m['trabajador_id'] as String?,
    );
  }

  /// La cuenta no tenía empresa ni invitación y se le acaba de crear una (se avisa al entrar).
  static bool creadaAlEntrar = false;

  /// Crea una invitación de un solo uso (7 días) y devuelve su código. Las fichas pendientes de guardar
  /// se esperan antes, porque la invitación apunta a una.
  Future<String> crearInvitacion({required String rol, String? trabajadorId}) async {
    await _cola;
    final r = await _db
        .from('invitaciones')
        .insert({'empresa_id': empresaId, 'rol': rol, if (trabajadorId != null) 'trabajador_id': _u(trabajadorId)})
        .select('codigo')
        .single();
    return r['codigo'] as String;
  }

  /// Últimos emails de las automatizaciones de un trabajo: a quién, cómo fue y cuándo.
  Future<List<Map<String, dynamic>>> envios(String trabajoId) => _db
      .from('envios_automatizacion')
      .select('destinatario, asunto, estado, error, enviado_en, created_at')
      .eq('trabajo_id', _u(trabajoId))
      .order('created_at', ascending: false)
      .limit(30);

  /// Técnico: apunta la lectura del contador de un activo (no puede editar activos con la sincronización).
  Future<void> apuntarContador(String activoId, double horas) async {
    await _cola;
    await _db.rpc('apuntar_contador', params: {'p_activo': _u(activoId), 'p_horas': horas});
  }

  /// Técnico: guarda su foto y su teléfono (el resto de su ficha solo lo cambia la oficina).
  Future<void> guardarMiPerfil(String foto, String telefono) async {
    await _cola;
    await _db.rpc('guardar_mi_perfil', params: {'p_empresa': empresaId, 'p_foto': foto, 'p_telefono': telefono});
  }

  /// Activos en los que trabaja el técnico: van con su cuenta (los ve igual en cualquier dispositivo).
  Future<void> guardarActivosElegidos(String trabajadorId, List<String> activos) async {
    await _cola;
    await _db.rpc('guardar_activos_elegidos', params: {'p_trabajador': _u(trabajadorId), 'p_activos': activos});
  }

  /// Guarda la checklist de una OT al marcar un paso (el técnico asignado o la oficina).
  Future<void> marcarChecklist(String trabajoId, List<PasoChecklist> pasos) => _db.rpc(
    'marcar_checklist',
    params: {
      'p_trabajo': _u(trabajoId),
      'p_checklist': [for (final p in pasos) p.toJson()],
    },
  );

  /// Asigna la OT libre al técnico y la inicia bajo bloqueo en el servidor.
  Future<void> empezarOt(String trabajoId) async {
    await _cola;
    await _db.rpc('tomar_ot', params: {'p_trabajo': _u(trabajoId)});
    await _recargar();
  }

  /// Pausa o reanuda una OT en curso; el servidor lleva la cuenta del tiempo pausado.
  Future<void> pausarOt(String trabajoId, bool pausar) async {
    await _cola;
    await _db.rpc('pausar_ot', params: {'p_trabajo': _u(trabajoId), 'p_pausar': pausar});
    await _recargar();
  }

  /// Las fotos se suben primero; el servidor registra la incidencia abierta y avisa al responsable, sin crear OT.
  Future<void> crearIncidencia(Incidencia i, String categoria, List<Uint8List> fotos) async {
    await _cola;
    final rutas = <String>[];
    try {
      for (var n = 0; n < fotos.length; n++) {
        final ruta = '$empresaId/incidencias/${i.id}/$n.jpg';
        await _db.storage
            .from(_bucket)
            .uploadBinary(ruta, fotos[n], fileOptions: const FileOptions(contentType: 'image/jpeg'));
        rutas.add(ruta);
      }
      await _db.rpc(
        'crear_incidencia',
        params: {
          'p_id': i.id,
          'p_activo': _u(i.activoId),
          'p_descripcion': i.descripcion,
          'p_gravedad': i.gravedad.index,
          'p_categoria': categoria,
          'p_fotos': rutas,
          'p_tecnico': i.tecnicoId == null ? null : _u(i.tecnicoId!),
          'p_origen': i.origenTrabajoId == null ? null : _u(i.origenTrabajoId!),
        },
      );
    } catch (_) {
      // Una caída de red puede llegar después del commit: conservar las fotos en ese caso.
      if (rutas.isNotEmpty) {
        try {
          final creada = await _db.from('incidencias').select('id').eq('id', i.id).maybeSingle();
          if (creada == null) await _db.storage.from(_bucket).remove(rutas);
        } catch (_) {
          /* Se conservan para no borrar fotos de una incidencia ya creada. */
        }
      }
      rethrow;
    }
    // Sin esperar a la recarga: la ventana se cierra en cuanto la base la ha guardado.
    unawaited(_recargar());
  }

  /// Corrige una incidencia aún abierta: sube las fotos nuevas, guarda y borra del almacenamiento las quitadas.
  Future<void> editarIncidencia(Incidencia i, List<String> conservadas, List<Uint8List> nuevas) async {
    await _cola;
    final rutas = <String>[];
    final marca = DateTime.now().millisecondsSinceEpoch;
    for (var n = 0; n < nuevas.length; n++) {
      final ruta = '$empresaId/incidencias/${i.id}/$marca-$n.jpg';
      await _db.storage
          .from(_bucket)
          .uploadBinary(ruta, nuevas[n], fileOptions: const FileOptions(contentType: 'image/jpeg'));
      rutas.add(ruta);
    }
    await _db.rpc(
      'editar_incidencia',
      params: {
        'p_id': i.id,
        'p_activo': _u(i.activoId),
        'p_descripcion': i.descripcion,
        'p_gravedad': i.gravedad.index,
        'p_origen': i.origenTrabajoId == null ? null : _u(i.origenTrabajoId!),
        'p_fotos': [...conservadas, ...rutas],
      },
    );
    final quitadas = i.fotos.where((f) => !conservadas.contains(f)).toList();
    if (quitadas.isNotEmpty) {
      try {
        await _db.storage.from(_bucket).remove(quitadas);
      } catch (_) {
        /* Si no se pueden borrar, quedan sin usar: la incidencia ya no las enseña. */
      }
    }
    unawaited(_recargar());
  }

  // ── Informes y fotos ──

  static const _bucket = 'fotos';

  /// La foto ya está en Storage (ruta del bucket) y no en base64. El base64 nunca lleva puntos.
  static bool esRutaFoto(String foto) => foto.endsWith('.png') || foto.endsWith('.jpg');

  static final _fotos = <String, Future<Uint8List>>{};

  /// Bytes de una foto del bucket (se descargan una sola vez).
  Future<Uint8List> foto(String ruta) =>
      _fotos[ruta] ??= _db.storage.from(_bucket).download(ruta).catchError((Object e) {
        _fotos.remove(ruta);
        throw e;
      });

  Future<List<Informe>> informes(String trabajoId) async {
    final r = await _db
        .from('informes')
        .select('id, trabajador_id, resultado, notas, material, minutos, valor, fotos, firma, firmante, created_at')
        .eq('trabajo_id', _u(trabajoId))
        .order('created_at', ascending: false);
    return [
      for (final x in r)
        Informe(
          id: x['id'],
          trabajoId: trabajoId,
          trabajadorId: x['trabajador_id'],
          resultado: x['resultado'],
          notas: x['notas'],
          material: x['material'],
          minutos: x['minutos'],
          valor: (x['valor'] as num?)?.toDouble(),
          fotos: List<String>.from(x['fotos'] as List),
          firma: x['firma'],
          firmante: x['firmante'],
          cuando: DateTime.parse(x['created_at'] as String).toLocal(),
        ),
    ];
  }

  /// Valores medidos en los partes de estas OT (las de un mantenimiento), del más antiguo al más reciente.
  Future<List<(DateTime, double, String)>> mediciones(List<String> trabajoIds) async {
    if (trabajoIds.isEmpty) return [];
    final r = await _db
        .from('informes')
        .select('valor, created_at, trabajo_id')
        .inFilter('trabajo_id', [for (final id in trabajoIds) _u(id)])
        .not('valor', 'is', null)
        .order('created_at');
    return [
      for (final x in r)
        (
          DateTime.parse(x['created_at'] as String).toLocal(),
          (x['valor'] as num).toDouble(),
          x['trabajo_id'] as String,
        ),
    ];
  }

  Future<List<Informe>> historialTecnico(String tecnicoId) async {
    final filas = <Map<String, dynamic>>[];
    while (true) {
      final lote = await _db
          .from('informes')
          .select()
          .eq('empresa_id', empresaId)
          .eq('trabajador_id', _u(tecnicoId))
          .order('created_at', ascending: false)
          .order('id')
          .range(filas.length, filas.length + 499);
      filas.addAll(lote);
      if (lote.length < 500) break;
    }
    return [
      for (final x in filas)
        Informe(
          id: x['id'],
          trabajoId: x['trabajo_id'],
          trabajadorId: x['trabajador_id'],
          resultado: x['resultado'],
          notas: x['notas'],
          material: x['material'],
          minutos: x['minutos'],
          valor: (x['valor'] as num?)?.toDouble(),
          fotos: List<String>.from(x['fotos'] as List),
          firma: x['firma'],
          firmante: x['firmante'],
          cuando: DateTime.parse(x['created_at'] as String).toLocal(),
        ),
    ];
  }

  /// Sube las fotos (JPEG) y la firma (PNG) a `<empresa>/informes/<informe>/` y guarda el informe. Espera
  /// antes a que el trabajo esté guardado, porque el informe apunta a él.
  /// [paso] avisa de cuánto va (archivos subidos y el parte). Con la red colgada no se espera para siempre: salta
  /// [TimeoutException] y el parte se queda en el dispositivo para subirlo luego.
  Future<Informe> crearInforme(
    Informe i,
    List<Uint8List> fotos,
    Uint8List? firma, {
    String? id,
    void Function(int hechos, int total)? paso,
  }) async {
    await _cola.timeout(const Duration(seconds: 20));
    id ??= store.nuevoId();
    final total = fotos.length + (firma == null ? 0 : 1) + 1;
    var hechos = 0;
    paso?.call(hechos, total);
    Future<String> subir(String nombre, Uint8List bytes, String tipo) async {
      final ruta = '$empresaId/informes/$id/$nombre';
      try {
        await _db.storage
            .from(_bucket)
            .uploadBinary(ruta, bytes, fileOptions: FileOptions(contentType: tipo))
            .timeout(const Duration(seconds: 60));
      } on StorageException catch (e) {
        // Ya subida en un intento anterior que se cortó (sin conexión): vale la que hay.
        if (e.statusCode != '409' && !e.message.contains('already exists')) rethrow;
      }
      _fotos[ruta] = Future.value(bytes);
      paso?.call(++hechos, total);
      return ruta;
    }

    // Todas a la vez: tarda lo que la más lenta, no la suma.
    final subidas = await Future.wait([
      for (var n = 0; n < fotos.length; n++) subir('$n.jpg', fotos[n], 'image/jpeg'),
      if (firma != null) subir('firma.png', firma, 'image/png'),
    ]);
    final rutas = subidas.sublist(0, fotos.length);
    final rutaFirma = firma == null ? null : subidas.last;
    final x = await _db
        .from('informes')
        .upsert(
          {
            'id': id,
            'empresa_id': empresaId,
            'trabajo_id': _u(i.trabajoId),
            'trabajador_id': i.trabajadorId == null ? null : _u(i.trabajadorId!),
            'resultado': i.resultado,
            'notas': i.notas,
            'material': i.material,
            'minutos': i.minutos,
            if (i.valor != null) 'valor': i.valor,
            // La hora en que se hizo el parte (sin conexión puede subirse más tarde).
            'created_at': i.cuando.toUtc().toIso8601String(),
            'fotos': rutas,
            'firma': rutaFirma,
            'firmante': i.firmante,
          },
          onConflict: 'id',
          ignoreDuplicates: true,
        )
        .select('created_at')
        .timeout(const Duration(seconds: 30));
    paso?.call(total, total);
    return i.guardado(
      id: id,
      fotos: rutas,
      firma: rutaFirma,
      cuando: x.isEmpty ? i.cuando : DateTime.parse(x.first['created_at'] as String).toLocal(),
    );
  }

  /// Manda al cliente el PDF del parte (función `enviar-parte`); la función no lo repite si ya se mandó.
  Future<void> enviarParte(String informeId, Uint8List pdf) =>
      _db.functions.invoke('enviar-parte', body: {'informe_id': informeId, 'pdf': base64Encode(pdf)});

  // ── Automatizaciones de la empresa (Ajustes generales) ──
  // Reglas «cuando pase X, manda un correo a Y». Los disparadores de la base meten el correo en la cola.

  Future<List<AvisoCorreo>> avisosCorreo() async {
    final r = await _db
        .from('avisos_correo')
        .select('id, evento, correo, activa')
        .eq('empresa_id', empresaId)
        .order('created_at');
    return [
      for (final x in r)
        (
          id: x['id'] as String,
          evento: x['evento'] as String,
          correo: x['correo'] as String,
          activa: x['activa'] as bool,
        ),
    ];
  }

  Future<void> crearAvisoCorreo(String evento, String correo) => _db.from('avisos_correo').insert({
    'empresa_id': empresaId,
    'evento': evento,
    'correo': correo.trim().toLowerCase(),
  });

  Future<void> activarAvisoCorreo(String id, bool activa) =>
      _db.from('avisos_correo').update({'activa': activa}).eq('id', id);

  Future<void> borrarAvisoCorreo(String id) => _db.from('avisos_correo').delete().eq('id', id);

  // ── Plugins (Ajustes generales → Plugins) ──

  /// Plugins activos de la empresa (los lee cualquiera de la empresa; solo el admin los cambia).
  Future<Set<String>> pluginsActivos() async {
    final r = await _db.from('plugins_empresa').select('plugin').eq('empresa_id', empresaId).eq('activo', true);
    return {for (final x in r) x['plugin'] as String};
  }

  Future<void> activarPlugin(String plugin, bool activo) => _db
      .from('plugins_empresa')
      .upsert({'empresa_id': empresaId, 'plugin': plugin, 'activo': activo}, onConflict: 'empresa_id,plugin');

  /// Partes de trabajo entre dos fechas (incluidas). El técnico solo recibe los suyos (RLS).
  Future<List<Map<String, dynamic>>> partesTrabajo(DateTime desde, DateTime hasta, {String? trabajadorId}) async {
    var q = _db
        .from('partes_trabajo')
        .select()
        .eq('empresa_id', empresaId)
        .gte('fecha', _diaIso(desde))
        .lte('fecha', _diaIso(hasta));
    if (trabajadorId != null) q = q.eq('trabajador_id', _u(trabajadorId));
    return List<Map<String, dynamic>>.from(await q.order('fecha'));
  }

  /// Guarda el parte de un operario y día (si ya había uno ese día, lo sustituye).
  Future<void> guardarParte(Map<String, dynamic> fila) => _db.from('partes_trabajo').upsert(
    {...fila, 'empresa_id': empresaId, 'trabajador_id': _u(fila['trabajador_id'] as String)}..remove('id'),
    onConflict: 'trabajador_id,fecha',
  );

  /// La oficina revisa un parte: guarda lo corregido ([fila]), el estado, la nota para el técnico y, si corrigió algo,
  /// qué datos ([cambios]) para avisarle.
  Future<void> revisarParte(
    String id, {
    required Map<String, dynamic> fila,
    required String estado,
    required String nota,
    required List<String> cambios,
  }) {
    final ahora = DateTime.now().toUtc().toIso8601String();
    return _db
        .from('partes_trabajo')
        .update({
          ...fila..remove('trabajador_id'),
          'estado': estado,
          'nota_revision': nota,
          if (estado != 'pendiente') 'revisado_at': ahora,
          if (cambios.isNotEmpty) ...{'cambios': cambios, 'cambiado_at': ahora},
        })
        .eq('id', id);
  }

  Future<void> borrarParte(String trabajadorId, DateTime dia) => _db
      .from('partes_trabajo')
      .delete()
      .eq('trabajador_id', _u(trabajadorId))
      .eq('fecha', _diaIso(dia));

  static String _diaIso(DateTime d) => d.toIso8601String().substring(0, 10);

  // ── Plan y pago (Stripe) ──
  // El plan es de la empresa. La app solo lo lee: lo escriben las funciones con lo que diga Stripe.

  /// Plan de la empresa (sin fila o sin suscripción viva = Básico).
  Future<PlanEmpresa> planEmpresa() async {
    final r = await _db.from('suscripciones').select().eq('empresa_id', empresaId).maybeSingle();
    return PlanEmpresa.desde(r);
  }

  /// Enlace a la página de pago de Stripe para pasar a Premium. Lanza [YaPremium] si ya paga.
  Future<String> urlPago(String periodo) async {
    try {
      final r = await _db.functions.invoke(
        'crear-pago',
        body: {'empresa_id': empresaId, 'periodo': periodo, 'volver': _aqui()},
      );
      return (r.data as Map)['url'] as String;
    } on FunctionException catch (e) {
      if (e.status == 409) throw YaPremium();
      rethrow;
    }
  }

  /// Enlace al portal de Stripe: tarjeta, mensual/anual, facturas y cancelar.
  Future<String> urlPortal() async {
    // Vuelve con ?pago=portal: la app sincroniza el plan (p. ej. si ha cancelado o cambiado a anual).
    final volver = Uri.parse(_aqui()).replace(queryParameters: {'pago': 'portal'}).toString();
    final r = await _db.functions.invoke('portal-pago', body: {'empresa_id': empresaId, 'volver': volver});
    return (r.data as Map)['url'] as String;
  }

  /// Pide al servidor que copie el estado actual de Stripe (al volver del pago o del portal). ¿Queda en Premium?
  Future<bool> sincronizarPago() async {
    final r = await _db.functions.invoke('sincronizar-pago', body: {'empresa_id': empresaId});
    return (r.data as Map)['plan'] == 'premium';
  }

  // ── Documentos de los equipos ──

  static const _bucketDocumentos = 'documentos';

  /// Tipos que admite el bucket `documentos`.
  static const extensionesDocumento = ['pdf', 'png', 'jpg', 'jpeg', 'webp'];

  /// Sube un documento (certificado, libro de mantenimiento, foto) a `<empresa>/equipos/<equipo>/<nombre>`
  /// y devuelve su ruta. Con el mismo nombre, lo sustituye.
  Future<String> subirDocumentoEquipo(String equipoId, String nombre, Uint8List bytes) async {
    final ruta = '$empresaId/equipos/$equipoId/$nombre';
    final tipo = switch (nombre.split('.').last.toLowerCase()) {
      'pdf' => 'application/pdf',
      'png' => 'image/png',
      'webp' => 'image/webp',
      _ => 'image/jpeg',
    };
    await _db.storage
        .from(_bucketDocumentos)
        .uploadBinary(ruta, bytes, fileOptions: FileOptions(contentType: tipo, upsert: true));
    return ruta;
  }

  Future<Uint8List> documentoEquipo(String ruta) => _db.storage.from(_bucketDocumentos).download(ruta);

  Future<void> borrarDocumentoEquipo(String ruta) => _db.storage.from(_bucketDocumentos).remove([ruta]);

  // ── Presupuestos y facturas proforma ──

  Future<List<Map<String, dynamic>>> documentos() => _todo('documentos');

  /// Crea (sin id) o actualiza un documento y devuelve la fila guardada: al crearlo, la base le pone el número.
  Future<Map<String, dynamic>> guardarDocumento(Map<String, dynamic> fila) async {
    await _cola;
    final f = {
      ...fila,
      'empresa_id': empresaId,
      if (fila['cliente_id'] != null) 'cliente_id': _u(fila['cliente_id'] as String),
    };
    return f['id'] == null
        ? await _db.from('documentos').insert(f..remove('id')).select().single()
        : await _db.from('documentos').update(f).eq('id', f['id']).select().single();
  }

  Future<void> borrarDocumento(String id) => _db.from('documentos').delete().eq('id', id);

  /// Sube a Storage la foto en base64 de una fila de `clientes` o `trabajadores` y devuelve la fila con la
  /// ruta. El nombre sale del contenido, así que reintentar no duplica.
  Future<Map<String, dynamic>> _conFotoSubida(String tabla, Map<String, dynamic> f) async {
    final foto = f['foto'] as String;
    if (foto.isEmpty || esRutaFoto(foto)) return f;
    final bytes = base64Decode(foto);
    final ruta = '$empresaId/$tabla/${md5.convert(bytes)}.png';
    await _db.storage
        .from(_bucket)
        .uploadBinary(ruta, bytes, fileOptions: const FileOptions(contentType: 'image/png', upsert: true));
    _fotos[ruta] = Future.value(bytes);
    return {...f, 'foto': ruta};
  }

  /// Enlace que se manda a quien se invita: abre la app con el código puesto.
  static String enlace(String codigo) =>
      Uri.base.removeFragment().replace(queryParameters: {'invitacion': codigo}).toString();

  /// La última empresa abierta, para no cerrar la sesión con cambios sin guardar.
  static Nube? _abierta;

  static Future<void> cerrarSesion({bool enTodos = false}) async {
    await _abierta?._cola;
    await columnasTablas.guardado;
    await _abierta?._enVivo?.parar();
    await _db.auth.signOut(scope: enTodos ? SignOutScope.global : SignOutScope.local);
  }

  // ── Cuenta ──

  static String? get correo => _db.auth.currentUser?.email;

  /// Correo nuevo a la espera de confirmar (null si no hay un cambio en marcha).
  static String? get correoPendiente {
    final n = _db.auth.currentUser?.newEmail;
    return n == null || n.isEmpty ? null : n;
  }

  /// Vuelve a leer la cuenta de Supabase: la sesión guarda el usuario de cuando se entró, y el correo
  /// cambiado (confirmado en otra pestaña) no se ve hasta renovarla.
  static Future<void> refrescarCuenta() async {
    await _db.auth.refreshSession();
  }

  /// Nombre y foto de la cuenta (vacío si aún no los ha puesto).
  static Future<({String nombre, String? foto})> perfil() async {
    final r = await _db.from('perfiles').select('nombre, foto').eq('usuario_id', _db.auth.currentUser!.id);
    return r.isEmpty
        ? (nombre: '', foto: null)
        : (nombre: r.first['nombre'] as String, foto: r.first['foto'] as String?);
  }

  /// El perfil ya existe: lo crea la base al crear la cuenta (trigger `copiar_correo`).
  static Future<void> guardarPerfil({required String nombre, String? foto}) =>
      _db.from('perfiles').update({'nombre': nombre, 'foto': foto}).eq('usuario_id', _db.auth.currentUser!.id);

  /// Las columnas de las tablas tal como las dejó la cuenta (ver [ColumnasTablas]).
  static Future<Map<String, dynamic>?> leerColumnas(String usuario) async {
    final r = await _db.from('perfiles').select('columnas').eq('usuario_id', usuario);
    return r.isEmpty ? null : Map<String, dynamic>.from(r.first['columnas'] as Map);
  }

  static Future<void> guardarColumnas(String usuario, Map<String, dynamic> columnas) =>
      _db.from('perfiles').update({'columnas': columnas}).eq('usuario_id', usuario);

  static Future<void> cambiarClave(String nueva) => _db.auth.updateUser(UserAttributes(password: nueva));

  /// Supabase manda un enlace al correo nuevo; el cambio vale al pulsarlo.
  static Future<void> cambiarCorreo(String nuevo) =>
      _db.auth.updateUser(UserAttributes(email: nuevo), emailRedirectTo: _aqui());

  /// Manda el correo de «olvidé mi contraseña»; el enlace vuelve a la app para poner una nueva.
  static Future<void> recuperarClave(String correo) => _db.auth.resetPasswordForEmail(correo, redirectTo: _aqui());

  /// Crea la cuenta; el enlace del correo de confirmación vuelve a esta misma dirección de la app. El código de
  /// la invitación va en la cuenta, para que valga aunque se confirme el correo en otra pestaña.
  static Future<AuthResponse> crearCuenta(String correo, String clave) => _db.auth.signUp(
    email: correo,
    password: clave,
    emailRedirectTo: _aqui(),
    data: invitacion == null ? null : {'invitacion': invitacion},
  );

  /// Último correo con el que se entró o se creó la cuenta en este navegador, para no reescribirlo.
  static Future<String?> correoRecordado() async => (await SharedPreferences.getInstance()).getString('pulpo_correo');

  static Future<void> recordarCorreo(String correo) async =>
      (await SharedPreferences.getInstance()).setString('pulpo_correo', correo);

  /// Entra con Google (DEV-012): sale a Google y vuelve a esta misma dirección con la sesión puesta. Si ya hay
  /// una cuenta con ese correo, Supabase enlaza las dos (Google verifica el correo).
  static Future<void> entrarConGoogle() => _db.auth.signInWithOAuth(OAuthProvider.google, redirectTo: _aqui());

  /// Vuelve a mandar el correo de confirmar la cuenta.
  static Future<void> reenviarConfirmacion(String correo) =>
      _db.auth.resend(type: OtpType.signup, email: correo, emailRedirectTo: _aqui());

  static String _aqui() => Uri.base.removeFragment().replace(queryParameters: {}).toString();

  /// Borra la cuenta y las empresas donde es el único miembro (función `borrar-cuenta`), y cierra la sesión.
  static Future<void> borrarCuenta() async {
    await _abierta?._cola;
    try {
      await _db.functions.invoke('borrar-cuenta');
    } on FunctionException catch (e) {
      if (e.status == 409) throw const UltimoAdministrador();
      rethrow;
    }
    await _db.auth.signOut(scope: SignOutScope.local);
  }

  // ── Empresas ──

  /// Cada app solo ve y crea empresas de su marca (`empresas.marca`).
  static const _marca = industrial ? 'industrial' : 'residencial';

  /// Empresas de la cuenta con su rol, icono y color, por nombre.
  static Future<List<EmpresaDeCuenta>> empresas() async {
    final ms = await _db
        .from('miembros')
        .select('empresa_id, rol, empresas!inner(nombre, tipo, icono, color, marca)')
        .eq('usuario_id', _db.auth.currentUser!.id)
        .eq('empresas.marca', _marca);
    return [
      for (final m in ms)
        (
          id: m['empresa_id'] as String,
          nombre: (m['empresas'] as Map)['nombre'] as String,
          rol: m['rol'] as String,
          icono: iconoEmpresa(
            (m['empresas'] as Map)['icono'] as String? ?? '',
            (m['empresas'] as Map)['tipo'] as String?,
          ),
          color: colorEmpresa((m['empresas'] as Map)['color'] as int? ?? 0),
        ),
    ]..sort((a, b) => a.nombre.toLowerCase().compareTo(b.nombre.toLowerCase()));
  }

  /// Clave de [iconosTipo] de una empresa: la elegida o, si no eligió, la de su tipo.
  static String iconoEmpresa(String icono, String? tipo) => iconosTipo.containsKey(icono)
      ? icono
      : switch (tipo) {
          'Ascensores' => 'ascensor',
          'Calderas' => 'caldera',
          'Jardinería' => 'jardin',
          'Limpieza' => 'limpieza',
          _ => 'otro',
        };

  /// Color de una empresa: el elegido o, si no eligió (0), el morado de Pulcón.
  static Color colorEmpresa(int argb) => argb == 0 ? P.morado : Color(argb);

  /// Cambia a otra empresa de la cuenta (se recuerda para la próxima vez).
  static Future<void> entrarEn(String empresaId) async {
    await _abierta?._cola;
    await (await SharedPreferences.getInstance()).setString('pulpo_empresa', empresaId);
    reabrir.value++;
  }

  /// Crea otra empresa, la hace administradora y entra en ella.
  static Future<void> crearEmpresa(String nombre, String tipo) async {
    final e = await _db
        .from('empresas')
        .insert({'nombre': nombre, 'tipo': tipo, if (industrial) 'marca': _marca})
        .select('id')
        .single();
    final id = e['id'] as String;
    await _db.from('miembros').insert({'usuario_id': _db.auth.currentUser!.id, 'empresa_id': id, 'rol': 'admin'});
    _recienCreada = id;
    await entrarEn(id);
  }

  /// Nombre, tipo, CIF, dirección, teléfono, logo, icono y color de una empresa de la cuenta.
  static Future<Map<String, dynamic>> datosEmpresa(String id) =>
      _db.from('empresas').select('nombre, tipo, cif, direccion, telefono, logo, icono, color').eq('id', id).single();

  /// Cambia el nombre de la empresa abierta sin volver a abrirla (se escribe en el título de Inicio).
  Future<void> renombrar(String nuevo) async {
    nombre = nuevo;
    await _db.from('empresas').update({'nombre': nuevo}).eq('id', empresaId);
  }

  static Future<void> guardarEmpresa(String id, Map<String, dynamic> datos) async {
    await _db.from('empresas').update(datos).eq('id', id);
    reabrir.value++; // el nombre, el icono y el color salen en el selector de empresas
  }

  // ── Accesos (solo administradores) ──

  /// Quién tiene cuenta en la empresa: primero los administradores, luego por nombre o correo.
  Future<List<Acceso>> accesos() async {
    final ms = await _db.from('miembros').select('usuario_id, rol, trabajador_id').eq('empresa_id', empresaId);
    final ids = [for (final m in ms) m['usuario_id'] as String];
    final ps = {
      for (final p in await _db.from('perfiles').select('usuario_id, correo, nombre').inFilter('usuario_id', ids))
        p['usuario_id'] as String: p,
    };
    return [
      for (final m in ms)
        (
          usuarioId: m['usuario_id'] as String,
          correo: ps[m['usuario_id']]?['correo'] as String? ?? '',
          nombre: ps[m['usuario_id']]?['nombre'] as String? ?? '',
          rol: m['rol'] as String,
          trabajadorId: m['trabajador_id'] as String?,
        ),
    ]..sort((a, b) {
      if (a.rol != b.rol) return a.rol == 'admin' ? -1 : 1;
      return (a.nombre.isEmpty ? a.correo : a.nombre).toLowerCase().compareTo(
        (b.nombre.isEmpty ? b.correo : b.nombre).toLowerCase(),
      );
    });
  }

  /// Cambia el rol de una cuenta (un trabajador va siempre ligado a su ficha).
  Future<void> cambiarRol(String usuarioId, String rol, {String? trabajadorId}) => _protegido(
    _db
        .from('miembros')
        .update({'rol': rol, 'trabajador_id': trabajadorId == null ? null : _u(trabajadorId)})
        .eq('empresa_id', empresaId)
        .eq('usuario_id', usuarioId),
  );

  Future<void> quitarAcceso(String usuarioId) =>
      _protegido(_db.from('miembros').delete().eq('empresa_id', empresaId).eq('usuario_id', usuarioId));

  /// La base no deja quitar ni degradar al último administrador (trigger `proteger_ultimo_admin`).
  static Future<void> _protegido(Future<void> f) async {
    try {
      await f;
    } on PostgrestException catch (e) {
      if (e.hint == 'ultimo_admin') throw const UltimoAdministrador();
      rethrow;
    }
  }

  Future<List<InvitacionPendiente>> invitacionesPendientes() async {
    final r = await _db
        .from('invitaciones')
        .select('id, codigo, rol, trabajador_id, caduca_en')
        .eq('empresa_id', empresaId)
        .isFilter('usada_por', null)
        .gt('caduca_en', DateTime.now().toUtc().toIso8601String())
        .order('created_at');
    return [
      for (final x in r)
        (
          id: x['id'] as String,
          codigo: x['codigo'] as String,
          rol: x['rol'] as String,
          trabajadorId: x['trabajador_id'] as String?,
          caduca: DateTime.parse(x['caduca_en'] as String).toLocal(),
        ),
    ];
  }

  /// La ficha [fichaId] del [Store] es la que la base llama [idBase] (las simulaciones usan ids cortos).
  bool esFicha(String fichaId, String? idBase) => idBase != null && _u(fichaId) == idBase;

  Future<void> anularInvitacion(String id) => _db.from('invitaciones').delete().eq('id', id);

  /// Borra la empresa abierta con todo lo suyo y pasa a otra (o a una nueva si no queda ninguna).
  Future<void> borrarEmpresa() async {
    await _cola;
    await _db.from('empresas').delete().eq('id', empresaId);
    await (await SharedPreferences.getInstance()).remove('pulpo_empresa');
    reabrir.value++;
  }

  // ── Leer ──

  Future<List<Map<String, dynamic>>> _todo(String tabla) async {
    final out = <Map<String, dynamic>>[];
    for (var i = 0; ; i += 1000) {
      final r = await _db.from(tabla).select().eq('empresa_id', empresaId).order('created_at').range(i, i + 999);
      out.addAll(r);
      if (r.length < 1000) return out;
    }
  }

  Future<DatosNube> cargar() async {
    final r = await Future.wait([
      _todo('clientes'),
      _todo('trabajadores'),
      _todo('etiquetas'),
      _todo('trabajos'),
      _db.from('trabajo_trabajadores').select('trabajo_id, trabajador_id').eq('empresa_id', empresaId),
      _db.from('trabajo_historial').select('trabajo_id, dia').eq('empresa_id', empresaId),
      _todo('automatizaciones'),
      _todo('tipos_trabajo'),
      _todo('competencias'),
      _todo('equipos'),
      _todo('vencimientos'),
      // El trabajador no ve precios: la base le devuelve la lista vacía.
      _db.from('trabajo_precios').select('trabajo_id, precio, iva').eq('empresa_id', empresaId),
      // Pultec: en Pultec no se piden (no hay activos).
      if (industrial) _todo('activos'),
      if (industrial) _todo('planes_mantenimiento'),
      if (industrial) _todo('incidencias'),
      if (industrial) _todo('grupos'),
      if (industrial) _todo('festivos'),
    ]);
    final precioDe = {for (final x in r[11]) x['trabajo_id'] as String: x};
    final trabajadoresDe = <String, List<String>>{};
    for (final x in r[4]) {
      (trabajadoresDe[x['trabajo_id']] ??= []).add(x['trabajador_id'] as String);
    }
    final historialDe = <String, List<DateTime>>{};
    for (final x in r[5]) {
      (historialDe[x['trabajo_id']] ??= []).add(DateTime.parse(x['dia'] as String));
    }
    final automatizacionesDe = <String, List<Automatizacion>>{};
    for (final x in r[6]) {
      (automatizacionesDe[x['trabajo_id']] ??= []).add(_automatizacion(x));
    }
    final tareas = <Tarea>[], subtareas = <Tarea>[];
    for (final x in r[3]) {
      final id = x['id'] as String;
      final t = _tarea(x, trabajadoresDe[id] ?? [], (historialDe[id] ?? [])..sort(), automatizacionesDe[id] ?? []);
      final p = precioDe[id];
      if (p != null) {
        t
          ..precio = (p['precio'] as num).toDouble()
          ..iva = (p['iva'] as num).toDouble();
      }
      (t.padreId == null ? tareas : subtareas).add(t);
    }
    return DatosNube(
      clientes: [for (final x in r[0]) _cliente(x)],
      trabajadores: [for (final x in r[1]) _trabajador(x)],
      etiquetas: [
        for (final x in r[2]) EtiquetaTrabajo(id: x['id'], nombre: x['nombre'], color: (x['color'] as num).toInt()),
      ],
      tareas: tareas,
      subtareas: subtareas,
      tipos: [
        for (final x in [...r[7]]..sort((a, b) => (a['orden'] as int).compareTo(b['orden'] as int)))
          TipoInfo(
            x['id'],
            x['nombre'],
            x['clave'],
            Color((x['color'] as num).toInt()),
            x['competencia'],
            x['retraso_min'],
          ),
      ],
      competencias: [
        for (final x in [...r[8]]..sort((a, b) => (a['orden'] as int).compareTo(b['orden'] as int)))
          x['nombre'] as String,
      ],
      equipos: [
        for (final x in r[9])
          Equipo(
            id: x['id'],
            clienteId: x['cliente_id'],
            tipo: x['tipo'],
            nombre: x['nombre'],
            marca: x['marca'],
            modelo: x['modelo'],
            numeroSerie: x['numero_serie'],
            ubicacion: x['ubicacion'],
            notas: x['notas'],
            instalacion: _fecha(x['instalacion']),
            estado: EstadoMaquina.values[x['estado'] as int],
            documentos: List<String>.from(x['documentos'] as List),
          ),
      ],
      vencimientos: [
        for (final x in r[10])
          Vencimiento(
            id: x['id'],
            equipoId: x['equipo_id'],
            nombre: x['nombre'],
            vence: DateTime.parse(x['vence'] as String),
            avisarDias: x['avisar_dias'],
          ),
      ],
      activos: [
        if (industrial)
          for (final x in r[12]) _activo(x),
      ],
      planes: [
        if (industrial)
          for (final x in r[13]) _plan(x),
      ],
      incidencias: [
        if (industrial)
          for (final x in r[14]) _incidencia(x),
      ],
      grupos: [
        if (industrial)
          for (final x in r[15]) GrupoTecnicos(id: x['id'], nombre: x['nombre'], area: x['area'] ?? ''),
      ],
      festivos: [
        if (industrial)
          for (final x in r[16])
            Festivo(id: x['id'], fecha: DateTime.parse(x['fecha'] as String), nombre: x['nombre'] ?? ''),
      ],
    );
  }

  /// Borra de la base TODO lo de la empresa (también lo que el [Store] no conozca) y no deja nada pendiente.
  /// Después el [Store] vuelve a su estado inicial.
  Future<void> vaciar() async {
    await _cola;
    for (final t in [
      'documentos',
      'trabajos',
      if (industrial) 'activos',
      'equipos',
      'clientes',
      'trabajadores',
      'etiquetas',
      'tipos_trabajo',
      'competencias',
    ]) {
      await _db.from(t).delete().eq('empresa_id', empresaId);
    }
    _enviado.clear();
    error.value = null;
  }

  // ── Guardar ──

  /// Lo último que ya está en la base, por tabla y clave (la fila en JSON, para comparar).
  final Map<String, Map<String, String>> _enviado = {};
  Future<void> _cola = Future.value();

  /// Termina cuando todo lo pendiente ya está guardado.
  Future<void> get guardado => _cola;
  Timer? _reintento;
  Store? _store;

  /// Empieza a vigilar el [Store]. Con [vacio] no da nada por guardado y lo sube todo.
  void vincular(Store s, {bool vacio = false}) {
    _store = s;
    _enviado.clear();
    (_enVivo ??= EnVivo(empresaId, _alCambiar)).empezar();
    if (!vacio) {
      _filas(s).forEach(
        (t, filas) => _enviado[t] = {
          for (final e in filas.entries)
            // Fotos antiguas en base64: se dejan sin guardar para que se suban a Storage.
            if (esTrabajador || !_fotoEnBase64(e.value)) e.key: jsonEncode(e.value),
        },
      );
      if (!esTrabajador) sincronizar();
    }
  }

  static bool _fotoEnBase64(Map<String, dynamic> f) {
    final foto = f['foto'];
    return foto is String && foto.isNotEmpty && !esRutaFoto(foto);
  }

  static const _orden = [
    'clientes',
    // Antes que los técnicos, que apuntan a su grupo.
    if (industrial) 'grupos',
    if (industrial) 'festivos',
    'trabajadores',
    'etiquetas',
    'tipos_trabajo',
    'competencias',
    'equipos',
    'vencimientos',
    if (industrial) 'activos',
    if (industrial) 'planes_mantenimiento',
    'trabajos',
    'trabajo_precios',
    'trabajo_trabajadores',
    'trabajo_historial',
    'automatizaciones',
    if (industrial) 'incidencias',
  ];

  /// Compara el [Store] con lo ya guardado y manda solo la diferencia, en orden y sin solaparse.
  void sincronizar() {
    final s = _store;
    if (s == null) return;
    final ahora = _filas(s);
    final subir = <String, List<Map<String, dynamic>>>{};
    final borrar = <String, List<String>>{};
    for (final t in _orden) {
      final viejo = _enviado[t] ?? {};
      final nuevo = ahora[t]!;
      final cambiadas = [
        for (final e in nuevo.entries)
          if (viejo[e.key] != jsonEncode(e.value)) e.value,
      ];
      final quitadas = [
        for (final k in viejo.keys)
          if (!nuevo.containsKey(k)) k,
      ];
      if (cambiadas.isNotEmpty) subir[t] = cambiadas;
      if (quitadas.isNotEmpty) borrar[t] = quitadas;
    }
    if (subir.isEmpty && borrar.isEmpty) return;
    final envio = ++_envios;
    _reintento?.cancel();
    // Se apunta en el dispositivo antes de mandarlo: si se cierra la app sin conexión, se sube al volver.
    _apuntarPendiente(subir, borrar);
    _cola = _cola.then((_) async {
      if (error.value != null) subiendo.value = 'Subiendo cambios…';
      try {
        await _subir(subir, borrar);
        _enviado
          ..clear()
          ..addAll({
            for (final t in _orden) t: {for (final e in ahora[t]!.entries) e.key: jsonEncode(e.value)},
          });
        if (envio == _envios) await _apuntarPendiente(const {}, const {});
        error.value = null;
      } catch (e) {
        debugPrint('Pultec: no se pudo guardar en Supabase: $e');
        error.value = sinConexion(e)
            ? 'Sin conexión. Los cambios se guardan aquí y se subirán al volver.'
            : 'No se pudo guardar. Se reintentará solo.';
        _reintento = Timer(const Duration(seconds: 10), sincronizar);
      } finally {
        subiendo.value = null;
      }
    });
  }

  /// Manda a la base las filas cambiadas y borra las quitadas, en orden.
  Future<void> _subir(Map<String, List<Map<String, dynamic>>> subir, Map<String, List<String>> borrar) async {
    for (final t in _orden) {
      var filas = subir[t];
      if (filas == null) continue;
      if (esTrabajador) {
        // Solo puede cambiar sus trabajos (estado y fechas) y marcarlos como hechos.
        if (t == 'trabajos') {
          for (final f in filas) {
            await _db.from(t).update(f).eq('id', f['id']);
          }
        } else if (t == 'trabajo_historial') {
          await _db.from(t).upsert(filas, onConflict: _clave[t]!, ignoreDuplicates: true);
        }
        continue;
      }
      if (t == 'clientes' || t == 'trabajadores') {
        filas = [for (final f in filas) await _conFotoSubida(t, f)];
      }
      for (var i = 0; i < filas.length; i += 200) {
        await _db
            .from(t)
            .upsert(filas.sublist(i, i + 200 > filas.length ? filas.length : i + 200), onConflict: _clave[t]!);
      }
    }
    for (final t in _orden.reversed) {
      if (esTrabajador && t != 'trabajo_historial') continue;
      for (final k in borrar[t] ?? const <String>[]) {
        await _borrar(t, k);
      }
    }
  }

  // ── Sin conexión ──

  /// «Subiendo cambios…» mientras se sube lo que antes no se pudo guardar (null = nada).
  static final subiendo = ValueNotifier<String?>(null);

  /// El fallo es de red (sin cobertura o el servidor no responde), no de la base.
  static bool sinConexion(Object e) =>
      e is TimeoutException ||
      e is AuthRetryableFetchException ||
      e is RealtimeSubscribeException ||
      RegExp(r'SocketException|ClientException|Failed to fetch|Connection|XMLHttpRequest').hasMatch('$e');

  String get _clavePendiente => 'pulpo_pendiente_$empresaId';

  Future<void> _apuntarPendiente(
    Map<String, List<Map<String, dynamic>>> subir,
    Map<String, List<String>> borrar,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    if (subir.isEmpty && borrar.isEmpty) {
      await prefs.remove(_clavePendiente);
    } else {
      await prefs.setString(_clavePendiente, jsonEncode({'subir': subir, 'borrar': borrar}));
    }
  }

  /// Sube lo que quedó sin guardar en este dispositivo la última vez (sin conexión). Si sigue sin haber
  /// conexión, falla y no se abre la empresa.
  Future<void> subirPendiente() async {
    final prefs = await SharedPreferences.getInstance();
    final j = prefs.getString(_clavePendiente);
    if (j == null) return;
    final p = jsonDecode(j) as Map<String, dynamic>;
    await _subir(
      {
        for (final e in (p['subir'] as Map<String, dynamic>).entries)
          e.key: [for (final f in e.value as List) Map<String, dynamic>.from(f as Map)],
      },
      {for (final e in (p['borrar'] as Map<String, dynamic>).entries) e.key: List<String>.from(e.value as List)},
    );
    await prefs.remove(_clavePendiente);
  }

  // ── En vivo ──

  /// Tablas que otra persona acaba de cambiar (informes y documentos se vuelven a pedir al verlo).
  static final cambiado = ValueNotifier<Set<String>>({});

  /// Otra persona cambió algo que también se estaba cambiando aquí: se queda lo de aquí.
  static final choque = ValueNotifier<String?>(null);

  EnVivo? _enVivo;
  bool _recargando = false, _otraVez = false;

  /// Veces que se ha puesto algo en la cola de guardar: si cambia mientras se lee, la lectura no vale.
  int _envios = 0;

  void _alCambiar(Set<String> tablas) {
    cambiado.value = tablas;
    if (tablas.any(_orden.contains)) _recargar();
  }

  /// Vuelve a leer la empresa y la pone en el [Store]. Lo propio que aún no se ha subido no se pisa: se sube
  /// primero y se vuelve a leer después. Los ecos de lo que se guardó aquí no cambian nada.
  Future<void> _recargar() async {
    if (_recargando) {
      _otraVez = true;
      return;
    }
    _recargando = true;
    try {
      do {
        _otraVez = false;
        await _cola;
        final envios = _envios;
        final s = _store;
        if (s == null) return;
        final d = await cargar();
        if (envios != _envios || _store != s) {
          _otraVez = true;
          continue;
        }
        final remoto = _filas(Store()..ponerDeLaNube(d));
        final aqui = _filas(s);
        final visto = _comoClaves(_enviado), base = _comoClaves(remoto), local = _comoClaves(aqui);
        if (mapEquals(visto, base)) {
          // Solo ha cambiado una checklist (no va en las filas que se sincronizan): se pone tal cual.
          s.ponerChecklists(d.tareas);
          continue;
        }
        final pendientes = [
          for (final k in {...visto.keys, ...local.keys})
            if (visto[k] != local[k]) k,
        ];
        if (pendientes.isNotEmpty) {
          if (choques(visto, base, pendientes).isNotEmpty) {
            choque.value = 'Otra persona ha cambiado lo mismo que tú: se ha quedado tu versión.';
            Timer(const Duration(seconds: 6), () => choque.value = null);
          }
          sincronizar();
          _otraVez = true;
          continue;
        }
        s.ponerDeLaNube(d);
        _enviado
          ..clear()
          ..addAll({
            for (final t in _orden) t: {for (final e in remoto[t]!.entries) e.key: jsonEncode(e.value)},
          });
      } while (_otraVez);
    } catch (e) {
      debugPrint('Pultec: no se pudo leer en vivo: $e');
    } finally {
      _recargando = false;
    }
  }

  /// Filas por `tabla|clave`, en JSON.
  static Map<String, String> _comoClaves(Map<String, Map<String, Object?>> filas) => {
    for (final t in filas.entries)
      for (final f in t.value.entries) '${t.key}|${f.key}': f.value is String ? f.value as String : jsonEncode(f.value),
  };

  static const _clave = {
    'clientes': 'id',
    'grupos': 'id',
    'festivos': 'id',
    'trabajadores': 'id',
    'etiquetas': 'id',
    'tipos_trabajo': 'id',
    'competencias': 'id',
    'equipos': 'id',
    'vencimientos': 'id',
    'activos': 'id',
    'planes_mantenimiento': 'id',
    'incidencias': 'id',
    'trabajos': 'id',
    'trabajo_precios': 'trabajo_id',
    'trabajo_trabajadores': 'trabajo_id,trabajador_id',
    'trabajo_historial': 'trabajo_id,dia',
    'automatizaciones': 'id',
  };

  Future<void> _borrar(String tabla, String clave) {
    final q = _db.from(tabla).delete().eq('empresa_id', empresaId);
    switch (tabla) {
      case 'trabajo_trabajadores':
        final p = clave.split('|');
        return q.eq('trabajo_id', p[0]).eq('trabajador_id', p[1]);
      case 'trabajo_historial':
        final p = clave.split('|');
        return q.eq('trabajo_id', p[0]).eq('dia', p[1]);
      case 'trabajo_precios':
        return q.eq('trabajo_id', clave);
      default:
        return q.eq('id', clave);
    }
  }

  static final _esUuid = RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$');

  /// Las simulaciones usan ids como `c1` o `d5`: aquí se convierten en un uuid fijo de esta empresa
  /// (las claves de la base son globales, así que dos empresas no pueden compartir `c1`).
  String _u(String id) {
    if (_esUuid.hasMatch(id)) return id;
    final h = md5.convert(utf8.encode('$empresaId:$id')).toString();
    return '${h.substring(0, 8)}-${h.substring(8, 12)}-4${h.substring(13, 16)}-8${h.substring(17, 20)}-${h.substring(20)}';
  }

  /// Todo el [Store] como filas de las tablas. Lo que apunta a algo que ya no existe se queda sin enlace.
  _Filas _filas(Store s) {
    final e = empresaId;
    final clientes = {for (final c in s.clientes) c.id};
    final trabajadores = {for (final w in s.trabajadores) w.id};
    final trabajos = [...s.tareas, ...s.subtareas];
    final ids = {for (final t in trabajos) t.id};
    final equipos = {for (final x in s.equipos) x.id};
    final activos = {for (final x in s.activos) x.id};
    final grupos = {for (final g in s.grupos) g.id};
    final r = <String, Map<String, Map<String, dynamic>>>{for (final t in _orden) t: {}};
    if (industrial) {
      for (final g in s.grupos) {
        r['grupos']![_u(g.id)] = {'id': _u(g.id), 'empresa_id': e, 'nombre': g.nombre, 'area': g.area};
      }
      for (final f in s.festivos) {
        r['festivos']![_u(f.id)] = {'id': _u(f.id), 'empresa_id': e, 'fecha': _dia(f.fecha), 'nombre': f.nombre};
      }
    }
    if (industrial) {
      // Padres antes que hijos: se suben por tandas y un componente no puede llegar antes que su activo.
      final porNivel = <Activo>[];
      for (var nivel = s.activos.where((a) => !activos.contains(a.padreId)).toList(); nivel.isNotEmpty;) {
        porNivel.addAll(nivel);
        final ids = {for (final a in nivel) a.id};
        nivel = s.activos.where((a) => ids.contains(a.padreId)).toList();
      }
      for (final a in porNivel) {
        r['activos']![_u(a.id)] = {
          'id': _u(a.id),
          'empresa_id': e,
          'padre_id': activos.contains(a.padreId) ? _u(a.padreId!) : null,
          'tag': a.tag,
          'nombre': a.nombre,
          'fabricante': a.fabricante,
          'modelo': a.modelo,
          'numero_serie': a.numeroSerie,
          'division': a.division,
          'repuestos': a.repuestos,
          'notas': a.notas,
          'descripcion': a.descripcion,
          'horas': a.horas,
          'mantenimiento_modo': a.frecuencia.index,
          'mantenimiento_cada_horas': a.cadaHoras,
          'mantenimiento_cada_meses': a.cadaMeses,
          'mantenimiento_fecha': a.fechaMantenimiento?.toIso8601String().substring(0, 10),
          'mantenimiento_ultimo': a.ultimoMantenimiento?.toIso8601String().substring(0, 10),
          'mantenimiento_ultimo_horas': a.horasUltimoMantenimiento,
          'uso_horas': a.horasUso,
          'uso_semanal': a.usoSemanal,
          'uso_planificado': a.usoPlanificado,
          // Solo si lo tiene: así no falla el guardado mientras la base no tenga la columna (migración
          // 20261120190000_contador_propio).
          if (a.contadorPropio) 'contador_propio': true,
          'horas_turno': a.horasTurno,
          'turnos': a.turnos,
          'patron': a.patron,
          'lectura_fecha': a.fechaLectura.toIso8601String().substring(0, 10),
          if (a.desvio != null) 'desvio': a.desvio,
          'mantenimiento_tipo': a.tipo.index,
          'icono': a.icono,
          'activo': a.activo,
          'checklist': a.checklist,
        };
      }
      for (final p in s.planes.where((p) => activos.contains(p.activoId))) {
        r['planes_mantenimiento']![_u(p.id)] = {
          'id': _u(p.id),
          'empresa_id': e,
          'activo_id': _u(p.activoId),
          'nombre': p.nombre,
          'descripcion': p.descripcion,
          'aviso_dias': p.avisoDias,
          'aviso_correos': p.avisoCorreos,
          'preparar': p.preparar,
          'subcontratado': p.subcontratado,
          'empresa_externa': p.empresaExterna,
          'tipo_mantenimiento': 0,
          'prioridad': p.prioridad.index,
          'color': p.color,
          'cada_dias': p.cadaDias,
          'cada_horas': p.cadaHoras,
          'categoria': p.categoria,
          'repuestos': p.repuestos,
          'procedimiento': p.procedimiento,
          'duracion_min': p.duracionMin,
          'ultimo': _dia(p.ultimo),
          'ultimo_horas': p.ultimoHoras,
          'proximo': _dia(p.proximo),
          'activa': p.activa,
          'grupo_id': grupos.contains(p.grupoId) ? _u(p.grupoId!) : null,
          'trabajador_id': trabajadores.contains(p.trabajadorId) ? _u(p.trabajadorId!) : null,
          'medicion_nombre': p.medicionNombre,
          'medicion_unidad': p.medicionUnidad,
          'medicion_min': p.medicionMin,
          'medicion_max': p.medicionMax,
          'checklist': p.checklist,
        };
      }
    }
    for (final c in s.clientes) {
      r['clientes']![_u(c.id)] = {
        'id': _u(c.id),
        'empresa_id': e,
        'nombre': c.nombre,
        'cif': c.cif,
        'direccion': c.direccion,
        'ciudad': c.ciudad,
        'cp': c.cp,
        'provincia': c.provincia,
        'telefono': c.telefono,
        'email': c.email,
        'contacto': c.contacto,
        'telefono_contacto': c.telefonoContacto,
        'notas': c.notas,
        'foto': c.foto,
        'activa': c.activa,
        'fecha_alta': c.fechaAlta.toUtc().toIso8601String(),
        'color': c.color,
        'lat': c.lat,
        'lng': c.lng,
      };
    }
    for (final w in s.trabajadores) {
      r['trabajadores']![_u(w.id)] = {
        'id': _u(w.id),
        'empresa_id': e,
        'nombre': w.nombre,
        'apellidos': w.apellidos,
        'telefono': w.telefono,
        'email': w.email,
        'info': w.info,
        'titulos': w.titulos,
        'foto': w.foto,
        'competencias': w.competencias,
        'activo': w.activo,
        'estado_hoy': w.estadoHoy.index,
        'salida': w.salida,
        'salida_lat': w.salidaLat,
        'salida_lng': w.salidaLng,
        'color': w.color,
        if (industrial)
          'grupo_ids': [
            for (final g in w.grupoIds)
              if (grupos.contains(g)) _u(g),
          ],
      };
    }
    for (final x in s.etiquetas) {
      r['etiquetas']![_u(x.id)] = {'id': _u(x.id), 'empresa_id': e, 'nombre': x.nombre, 'color': x.color};
    }
    for (final (i, x) in tipos.indexed) {
      r['tipos_trabajo']![_u(x.id)] = {
        'id': _u(x.id),
        'empresa_id': e,
        'nombre': x.nombre,
        'clave': x.clave,
        'color': x.color.toARGB32(),
        'competencia': x.competencia,
        'retraso_min': x.retrasoMin,
        'orden': i,
      };
    }
    for (final x in s.equipos.where((x) => clientes.contains(x.clienteId))) {
      r['equipos']![_u(x.id)] = {
        'id': _u(x.id),
        'empresa_id': e,
        'cliente_id': _u(x.clienteId),
        'tipo': x.tipo,
        'nombre': x.nombre,
        'marca': x.marca,
        'modelo': x.modelo,
        'numero_serie': x.numeroSerie,
        'ubicacion': x.ubicacion,
        'notas': x.notas,
        'instalacion': _dia(x.instalacion),
        'estado': x.estado.index,
        'documentos': x.documentos,
      };
    }
    for (final x in s.vencimientos.where((x) => equipos.contains(x.equipoId))) {
      r['vencimientos']![_u(x.id)] = {
        'id': _u(x.id),
        'empresa_id': e,
        'equipo_id': _u(x.equipoId),
        'nombre': x.nombre,
        'vence': _dia(x.vence),
        'avisar_dias': x.avisarDias,
      };
    }
    // Una fila por competencia; su id sale del nombre (renombrar = quitar una y poner otra).
    for (final (i, n) in competencias.indexed) {
      final id = _u('competencia:$n');
      r['competencias']![id] = {'id': id, 'empresa_id': e, 'nombre': n, 'orden': i};
    }
    for (final t in trabajos) {
      r['trabajos']![_u(t.id)] = {
        'id': _u(t.id),
        'empresa_id': e,
        'cliente_id': clientes.contains(t.clienteId) ? _u(t.clienteId!) : null,
        'equipo_id': equipos.contains(t.equipoId) ? _u(t.equipoId!) : null,
        'tipo_mantenimiento': t.tipoMantenimiento?.index,
        if (industrial) 'activo_id': activos.contains(t.activoId) ? _u(t.activoId!) : null,
        // Solo si los hay: los rellena la base (OT automáticas, al cerrar) y no hay que pisarlos con null.
        if (industrial && t.planId != null) 'plan_id': _u(t.planId!),
        if (industrial) 'grupo_id': grupos.contains(t.grupoId) ? _u(t.grupoId!) : null,
        if (industrial && t.ejecutadoPor != null) 'ejecutado_por': _u(t.ejecutadoPor!),
        // El resultado lo pone el parte (en la base); aquí solo se manda si ya se sabe, para no pisarlo.
        if (industrial && t.resultado != null) 'resultado': t.resultado,
        if (industrial) 'resultado_resuelto': t.resultadoResuelto,
        'plantilla': t.plantilla,
        'color': t.color,
        'plantilla_id': ids.contains(t.plantillaId) ? _u(t.plantillaId!) : null,
        'padre_id': ids.contains(t.padreId) ? _u(t.padreId!) : null,
        'nombre': t.nombre,
        'tipo': t.tipo,
        'marca': t.marca,
        'modelo': t.modelo,
        'numero_serie': t.numeroSerie,
        'ubicacion': t.ubicacion,
        'notas': t.notas,
        if (industrial) 'descripcion': t.descripcion,
        if (industrial) 'repuestos': t.repuestos,
        if (industrial) 'procedimiento': t.procedimiento,
        'instalacion': _dia(t.instalacion),
        'ultimo': _dia(t.ultimo),
        'proximo': _dia(t.proximo),
        'solicitud': _dia(t.solicitud),
        'inicio_min': t.inicioMin,
        'fijado': t.fijado,
        'ventana_desde_min': t.ventanaDesdeMin,
        'ventana_hasta_min': t.ventanaHastaMin,
        'duracion_min': t.duracionMin,
        'estado_maquina': t.estadoMaquina.index,
        'estado': t.estado.index,
        'criticidad': t.criticidad.index,
        'periodicidad': t.periodicidad.index,
        'activa': t.activa,
        'competencias': t.competencias,
      };
      if (t.precio > 0) {
        r['trabajo_precios']![_u(t.id)] = {'trabajo_id': _u(t.id), 'empresa_id': e, 'precio': t.precio, 'iva': t.iva};
      }
      for (final w in t.trabajadorIds.where(trabajadores.contains)) {
        r['trabajo_trabajadores']!['${_u(t.id)}|${_u(w)}'] = {
          'trabajo_id': _u(t.id),
          'trabajador_id': _u(w),
          'empresa_id': e,
        };
      }
      for (final d in t.historial.map(_dia).toSet()) {
        r['trabajo_historial']!['${_u(t.id)}|$d'] = {'trabajo_id': _u(t.id), 'dia': d, 'empresa_id': e};
      }
      for (final a in t.automatizaciones) {
        r['automatizaciones']![_u(a.id)] = {
          'id': _u(a.id),
          'empresa_id': e,
          'trabajo_id': _u(t.id),
          'nombre': a.nombre,
          'asunto': a.asunto,
          'cuerpo': a.cuerpo,
          'activa': a.activa,
          'a_trabajadores': a.aTrabajadores,
          'a_cliente': a.aCliente,
          'disparador': a.disparador.index,
          'cantidad': a.cantidad,
          'en_horas': a.enHoras,
          'extras': a.extras,
        };
      }
    }
    // Quien la creó lo pone la base; la fecha va de la app (se conserva). Las fotos, de momento, solo se leen.
    for (final x in s.incidencias.where((x) => activos.contains(x.activoId))) {
      r['incidencias']![_u(x.id)] = {
        'id': _u(x.id),
        'empresa_id': e,
        'activo_id': _u(x.activoId),
        'trabajo_id': ids.contains(x.trabajoId) ? _u(x.trabajoId!) : null,
        'tecnico_id': x.tecnicoId == null ? null : _u(x.tecnicoId!),
        'origen_trabajo_id': x.origenTrabajoId == null ? null : _u(x.origenTrabajoId!),
        'descripcion': x.descripcion,
        'gravedad': x.gravedad.index,
        'estado': x.estado.index,
        'created_at': x.creada.toUtc().toIso8601String(),
        if (x.cerradaEl != null) 'cerrada_el': x.cerradaEl!.toUtc().toIso8601String(),
        'plan_id': s.planes.any((p) => p.id == x.planId && activos.contains(p.activoId)) ? _u(x.planId!) : null,
      };
    }
    return r;
  }
}

/// Lo que se lee de la base al entrar.
class DatosNube {
  final List<Cliente> clientes;
  final List<Trabajador> trabajadores;
  final List<EtiquetaTrabajo> etiquetas;
  final List<Tarea> tareas, subtareas;

  /// Vacíos = la empresa aún no los ha guardado: se usan los de partida.
  final List<TipoInfo> tipos;
  final List<String> competencias;
  final List<Equipo> equipos;
  final List<Vencimiento> vencimientos;
  final List<Activo> activos;
  final List<PlanMantenimiento> planes;
  final List<Incidencia> incidencias;
  final List<GrupoTecnicos> grupos;
  final List<Festivo> festivos;
  const DatosNube({
    required this.clientes,
    required this.trabajadores,
    required this.etiquetas,
    required this.tareas,
    required this.subtareas,
    this.tipos = const [],
    this.competencias = const [],
    this.equipos = const [],
    this.vencimientos = const [],
    this.activos = const [],
    this.planes = const [],
    this.incidencias = const [],
    this.grupos = const [],
    this.festivos = const [],
  });
}

/// Día de calendario como lo espera una columna `date`.
String? _dia(DateTime? d) => d == null
    ? null
    : '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

DateTime? _fecha(dynamic v) => v == null ? null : DateTime.parse(v as String);

Cliente _cliente(Map x) => Cliente(
  id: x['id'],
  nombre: x['nombre'],
  cif: x['cif'],
  direccion: x['direccion'],
  ciudad: x['ciudad'],
  cp: x['cp'],
  provincia: x['provincia'],
  telefono: x['telefono'],
  email: x['email'],
  contacto: x['contacto'],
  telefonoContacto: x['telefono_contacto'],
  notas: x['notas'],
  foto: x['foto'],
  activa: x['activa'],
  fechaAlta: DateTime.parse(x['fecha_alta'] as String).toLocal(),
  color: (x['color'] as num).toInt(),
  lat: (x['lat'] as num?)?.toDouble(),
  lng: (x['lng'] as num?)?.toDouble(),
);

Trabajador _trabajador(Map x) => Trabajador(
  id: x['id'],
  nombre: x['nombre'],
  apellidos: x['apellidos'],
  telefono: x['telefono'],
  email: x['email'],
  info: x['info'],
  titulos: x['titulos'],
  foto: x['foto'],
  competencias: List<String>.from(x['competencias'] as List),
  activo: x['activo'],
  estadoHoy: EstadoHoy.values[x['estado_hoy'] as int],
  salida: x['salida'] as String? ?? '',
  salidaLat: (x['salida_lat'] as num?)?.toDouble(),
  salidaLng: (x['salida_lng'] as num?)?.toDouble(),
  color: (x['color'] as num).toInt(),
  // Antes, un solo grupo (`grupo_id`).
  grupoIds: List<String>.from(x['grupo_ids'] as List? ?? [?x['grupo_id'] as String?]),
  // Solo se lee: lo guarda el técnico con `guardarActivosElegidos` (la sincronización no lo pisa).
  activosElegidos: List<String>.from(x['activos_elegidos'] as List? ?? []),
);

Activo _activo(Map x) => Activo(
  icono: x['icono'] as String? ?? 'brazo',
  id: x['id'],
  padreId: x['padre_id'],
  tag: x['tag'],
  nombre: x['nombre'],
  fabricante: x['fabricante'],
  modelo: x['modelo'],
  numeroSerie: x['numero_serie'],
  division: x['division'],
  repuestos: x['repuestos'],
  notas: x['notas'],
  descripcion: x['descripcion'] as String? ?? '',
  horas: (x['horas'] as num).toDouble(),
  activo: x['activo'],
  frecuencia: FrecuenciaActivo.values[(x['mantenimiento_modo'] as num?)?.toInt() ?? 0],
  cadaHoras: (x['mantenimiento_cada_horas'] as num?)?.toDouble(),
  cadaMeses: (x['mantenimiento_cada_meses'] as num?)?.toInt(),
  fechaMantenimiento: DateTime.tryParse(x['mantenimiento_fecha'] as String? ?? ''),
  ultimoMantenimiento: DateTime.tryParse(x['mantenimiento_ultimo'] as String? ?? ''),
  horasUltimoMantenimiento: (x['mantenimiento_ultimo_horas'] as num?)?.toDouble() ?? 0,
  horasUso: (x['uso_horas'] as num?)?.toDouble() ?? 0,
  usoSemanal: x['uso_semanal'] as bool? ?? false,
  usoPlanificado: x['uso_planificado'] as bool? ?? false,
  contadorPropio: x['contador_propio'] as bool? ?? false,
  horasTurno: (x['horas_turno'] as num?)?.toDouble() ?? 8,
  turnos: {for (final e in ((x['turnos'] as Map?) ?? {}).entries) e.key as String: (e.value as num).toInt()},
  patron: [for (final v in (x['patron'] as List?) ?? []) (v as num).toInt()],
  fechaLectura: DateTime.tryParse(x['lectura_fecha'] as String? ?? ''),
  desvio: (x['desvio'] as num?)?.toDouble(),
  tipo: TipoMantenimiento.values[(x['mantenimiento_tipo'] as num?)?.toInt() ?? 0],
  checklist: List<String>.from(x['checklist'] as List? ?? []),
);

PlanMantenimiento _plan(Map x) => PlanMantenimiento(
  grupoId: x['grupo_id'] as String?,
  trabajadorId: x['trabajador_id'] as String?,
  medicionNombre: x['medicion_nombre'] as String? ?? '',
  medicionUnidad: x['medicion_unidad'] as String? ?? '',
  medicionMin: (x['medicion_min'] as num?)?.toDouble(),
  medicionMax: (x['medicion_max'] as num?)?.toDouble(),
  checklist: List<String>.from(x['checklist'] as List? ?? []),
  color: (x['color'] as num?)?.toInt(),
  id: x['id'],
  activoId: x['activo_id'],
  nombre: x['nombre'],
  descripcion: x['descripcion'] ?? '',
  avisoDias: x['aviso_dias'],
  avisoCorreos: x['aviso_correos'] ?? '',
  preparar: x['preparar'] ?? '',
  subcontratado: x['subcontratado'] ?? false,
  empresaExterna: x['empresa_externa'] ?? '',
  prioridad: PrioridadMantenimiento.values[(x['prioridad'] ?? x['tipo_mantenimiento'] ?? 0) as int],
  cadaDias: x['cada_dias'],
  cadaHoras: x['cada_horas'],
  categoria: x['categoria'],
  repuestos: x['repuestos'],
  procedimiento: x['procedimiento'],
  duracionMin: x['duracion_min'],
  ultimo: _fecha(x['ultimo']),
  ultimoHoras: (x['ultimo_horas'] as num?)?.toDouble(),
  proximo: _fecha(x['proximo']),
  activa: x['activa'],
);

Incidencia _incidencia(Map x) => Incidencia(
  id: x['id'],
  activoId: x['activo_id'],
  trabajoId: x['trabajo_id'],
  tecnicoId: x['tecnico_id'],
  origenTrabajoId: x['origen_trabajo_id'],
  creadaPor: x['creada_por'],
  planId: x['plan_id'],
  cerradaEl: x['cerrada_el'] == null ? null : DateTime.parse(x['cerrada_el'] as String).toLocal(),
  editadaEl: x['editada_el'] == null ? null : DateTime.parse(x['editada_el'] as String).toLocal(),
  descripcion: x['descripcion'],
  gravedad: Gravedad.values[x['gravedad'] as int],
  estado: EstadoIncidencia.values[x['estado'] as int],
  fotos: List<String>.from(x['fotos'] as List),
  creada: DateTime.parse(x['created_at'] as String).toLocal(),
);

Automatizacion _automatizacion(Map x) => Automatizacion(
  id: x['id'],
  nombre: x['nombre'],
  asunto: x['asunto'],
  cuerpo: x['cuerpo'],
  activa: x['activa'],
  aTrabajadores: x['a_trabajadores'],
  aCliente: x['a_cliente'],
  disparador: Disparador.values[x['disparador'] as int],
  cantidad: x['cantidad'],
  enHoras: x['en_horas'],
  extras: List<String>.from(x['extras'] as List),
);

Tarea _tarea(Map x, List<String> trabajadorIds, List<DateTime> historial, List<Automatizacion> automatizaciones) =>
    Tarea(
      id: x['id'],
      clienteId: x['cliente_id'],
      equipoId: x['equipo_id'],
      activoId: x['activo_id'],
      planId: x['plan_id'],
      grupoId: x['grupo_id'] as String?,
      ejecutadoPor: x['ejecutado_por'],
      completadaEl: DateTime.tryParse(x['completada_el'] as String? ?? '')?.toLocal(),
      completadaPor: x['completada_por'] as String?,
      resultado: (x['resultado'] as num?)?.toInt(),
      resultadoResuelto: x['resultado_resuelto'] as bool? ?? false,
      tipoMantenimiento: x['tipo_mantenimiento'] == null
          ? null
          : TipoMantenimiento.values[x['tipo_mantenimiento'] as int],
      plantilla: x['plantilla'],
      color: (x['color'] as num?)?.toInt(),
      plantillaId: x['plantilla_id'],
      nombre: x['nombre'],
      tipo: x['tipo'],
      marca: x['marca'],
      modelo: x['modelo'],
      numeroSerie: x['numero_serie'],
      ubicacion: x['ubicacion'],
      notas: x['notas'],
      descripcion: x['descripcion'] as String? ?? '',
      repuestos: x['repuestos'] as String? ?? '',
      procedimiento: x['procedimiento'] as String? ?? '',
      instalacion: _fecha(x['instalacion']),
      ultimo: _fecha(x['ultimo']),
      proximo: _fecha(x['proximo']),
      solicitud: _fecha(x['solicitud']),
      inicioMin: x['inicio_min'],
      fijado: x['fijado'] as bool? ?? false,
      ventanaDesdeMin: x['ventana_desde_min'],
      ventanaHastaMin: x['ventana_hasta_min'],
      duracionMin: x['duracion_min'],
      estadoMaquina: EstadoMaquina.values[x['estado_maquina'] as int],
      estado: EstadoTrabajo.values[x['estado'] as int],
      criticidad: Criticidad.values[x['criticidad'] as int],
      periodicidad: Periodicidad.values[x['periodicidad'] as int],
      activa: x['activa'],
      competencias: List<String>.from(x['competencias'] as List),
      trabajadorIds: trabajadorIds,
      padreId: x['padre_id'],
      historial: historial,
      automatizaciones: automatizaciones,
      checklist: [for (final p in (x['checklist'] as List?) ?? []) PasoChecklist.fromJson(p as Map)],
      iniciadaEn: DateTime.tryParse(x['iniciada_en'] as String? ?? '')?.toLocal(),
      pausadaDesde: DateTime.tryParse(x['pausada_desde'] as String? ?? '')?.toLocal(),
      segundosPausa: x['segundos_pausa'] as int? ?? 0,
      pausas: x['pausas'] as int? ?? 0,
    );
