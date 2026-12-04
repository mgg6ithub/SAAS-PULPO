import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show Supabase;

import 'ajustes.dart';
import 'finanzas.dart';
import 'forms.dart';
import 'intro_pulpo.dart';
import 'marca.dart';
import 'models.dart';
import 'notificaciones.dart';
// import 'nube.dart' show entornoLocal; // para cuando vuelvan las Simulaciones
import 'industrial/activos.dart';
import 'industrial/estadisticas.dart';
import 'industrial/incidencias.dart';
import 'industrial/mantenimientos.dart' show abrirIncidenciaForm;
import 'industrial/uso_maquinas.dart' show UsoMaquinas, pedirUsoActivos, activosPorTurnos;
import 'screens/cliente_detalle.dart';
import 'screens/finanzas.dart';
import 'screens/clientes.dart';
import 'screens/ajustes_dialogo.dart';
import 'screens/mi_cuenta.dart';
import 'screens/planificacion.dart';
import 'screens/resumen.dart';
import 'screens/simulaciones.dart';
import 'screens/tarea_detalle.dart';
import 'screens/tareas.dart';
import 'screens/trabajador_detalle.dart';
import 'screens/trabajadores.dart';
import 'plugins/partes.dart' show cargarPlugins, partesActivos, pluginsActivos;
import 'plugins/partes_vista.dart';
import 'screens/vista_trabajador.dart';
import 'store.dart';
import 'theme.dart';
import 'widgets.dart';

/// Secciones de la barra lateral, en orden.
/// `incidencias` y `estadisticas` solo existen en Pultec.
/// `partes` es un plugin: sale bajo la raya de los plugins solo si la empresa lo tiene activo.
enum Seccion { inicio, planificacion, clientes, trabajadores, tareas, incidencias, usoActivos, estadisticas, partes, finanzas }

/// Barra lateral + página activa.
class Shell extends StatefulWidget {
  const Shell({super.key});

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  // ?s=1 abre directamente una sección (útil para enlaces y capturas).
  Seccion seccion = switch (Seccion.values[(int.tryParse(Uri.base.queryParameters['s'] ?? '') ?? 0).clamp(
    0,
    Seccion.values.length - (industrial ? 2 : 1),
  )]) {
    Seccion.incidencias || Seccion.usoActivos || Seccion.estadisticas || Seccion.partes when !industrial => Seccion.inicio,
    final s => s,
  };
  String? clienteId = Uri.base.queryParameters['c'];
  String? trabajadorId = Uri.base.queryParameters['t'];
  String? tareaId;

  /// Secciones ya abiertas: se quedan montadas (ocultas) para que volver a ellas sea instantáneo.
  final _visitadas = <Seccion>{};

  /// Entrada del pulpo (oficina y técnico): una vez por cada inicio de sesión, no al recargar la página.
  bool _intro = false;

  bool _estrenarEntrada() {
    final sesion = store.nube == null ? null : Supabase.instance.client.auth.currentSession;
    // Sin sesión (versión local y pruebas): una vez por navegador.
    if (sesion == null) return ajustes.estrenarEntrada('local', 'local');
    // El identificador de la sesión va en su token: no cambia al recargar ni al renovarlo, sí al volver a entrar.
    var id = sesion.user.lastSignInAt ?? '';
    try {
      final datos = utf8.decode(base64Url.decode(base64Url.normalize(sesion.accessToken.split('.')[1])));
      id = (jsonDecode(datos) as Map)['session_id'] as String? ?? id;
    } on Object catch (_) {
      // Token ilegible: vale la hora del último inicio de sesión.
    }
    return ajustes.estrenarEntrada(sesion.user.id, id);
  }

  @override
  void initState() {
    super.initState();
    _intro = _estrenarEntrada();
    introPulpoActiva.value = _intro;
    HardwareKeyboard.instance.addHandler(_tecla);
    pedirOrdenes.addListener(_irAOrdenes);
    pedirIncidencias.addListener(_irAIncidencias);
    pedirUsoActivos.addListener(_irAUso);
    if (industrial) cargarPlugins();
    pluginsActivos.addListener(_alCambiarPlugins);
    // ?nuevo=tarea|cliente|trabajador abre ese formulario al entrar (útil para capturas).
    final nuevo = Uri.base.queryParameters['nuevo'];
    if (nuevo != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        switch (nuevo) {
          case 'cliente':
            abrirClienteForm(context);
          case 'trabajador':
            abrirTrabajadorForm(context);
          default:
            abrirTareaForm(context, null, clienteId: store.clientes.firstOrNull?.id);
        }
      });
    }
  }

  void ir(Seccion s) => setState(() {
    // Primeros pasos: ver el itinerario cuenta solo si ya hay algún trabajo que ver en él.
    if (s == Seccion.planificacion && store.tareas.any((t) => !t.esPlantilla)) ajustes.marcarGuiaItinerario();
    seccion = s;
    clienteId = null;
    trabajadorId = null;
    tareaId = null;
  });

  /// «Ver OT» desde una incidencia: a Órdenes de trabajo (la OT queda marcada allí).
  void _irAOrdenes() {
    if (mounted) ir(Seccion.tareas);
  }

  /// Una incidencia desde otra vista (Estadísticas): a Incidencias (queda marcada allí).
  void _irAIncidencias() {
    if (mounted) ir(Seccion.incidencias);
  }

  /// «Uso de activos» desde el botón de Activos: a su sección.
  void _irAUso() {
    if (mounted) ir(Seccion.usoActivos);
  }

  @override
  void dispose() {
    pedirOrdenes.removeListener(_irAOrdenes);
    pedirIncidencias.removeListener(_irAIncidencias);
    pedirUsoActivos.removeListener(_irAUso);
    pluginsActivos.removeListener(_alCambiarPlugins);
    HardwareKeyboard.instance.removeHandler(_tecla);
    super.dispose();
  }

  /// Menú «Crear» de la barra lateral (la tecla T lo abre).
  final _crear = MenuController();

  /// Ventana abierta con la N: otra N la cierra.
  bool _abiertaConN = false;

  /// "N" crea algo nuevo según la sección en la que estés (como en Holded).
  Future<void> nuevo() async {
    _abiertaConN = true;
    final abierta = store.tarea(tareaId);
    await switch (seccion) {
      _ when abierta != null => abrirSubtrabajoRapido(context, abierta),
      // Pultec: lo mismo que el botón de la vista (activo, o mantenimiento/componente dentro de un activo).
      Seccion.clientes when industrial => (nuevoEnActivo ?? abrirActivoForm)(context),
      Seccion.clientes => abrirClienteForm(context),
      Seccion.trabajadores => abrirTrabajadorForm(context),
      Seccion.incidencias => abrirIncidenciaForm(context),
      Seccion.finanzas => abrirDocumento(context, Documento(vence: masDias(hoy(), 30))),
      _ => abrirTareaForm(context, null),
    };
    _abiertaConN = false;
  }

  /// Atajo N, escuchado en todo el teclado (no depende de dónde esté el foco, que tras un clic puede quedar
  /// fuera de esta vista). Se ignora al escribir en un campo y con Ctrl/Cmd/Alt. Abre la ventana de nuevo
  /// de la sección; si la abrió una N y sigue arriba (sin un menú o diálogo encima), la cierra.
  /// Las secciones de la barra lateral, en su orden: el atajo 1 va a la primera, el 2 a la segunda…
  /// Si se apaga el plugin de la vista abierta, se vuelve a Inicio.
  void _alCambiarPlugins() {
    if (!mounted) return;
    setState(() {
      if (seccion == Seccion.partes && !partesActivos) seccion = Seccion.inicio;
    });
  }

  List<Seccion> get _ordenMenu => [
    Seccion.inicio,
    Seccion.planificacion,
    Seccion.clientes,
    Seccion.tareas,
    if (industrial) Seccion.incidencias,
    Seccion.trabajadores,
    if (Marca.finanzas) Seccion.finanzas,
    if (industrial && partesActivos) Seccion.partes,
  ];

  /// Números 1-9: ir a esa sección de la barra lateral (sin diálogos encima ni al escribir).
  bool _teclaNumero(KeyEvent e, BuildContext? foco) {
    final n = int.tryParse(e.character ?? '');
    if (n == null || n < 1 || n > _ordenMenu.length) return false;
    final arriba = foco == null ? null : ModalRoute.of(foco);
    if (arriba != null && arriba != ModalRoute.of(context)) return false;
    ir(_ordenMenu[n - 1]);
    return true;
  }

  bool _tecla(KeyEvent e) {
    if (e is KeyDownEvent && mounted && rolTrabajador.value == null) {
      final teclado = HardwareKeyboard.instance;
      final foco = primaryFocus?.context;
      if (!teclado.isControlPressed && !teclado.isMetaPressed && !teclado.isAltPressed &&
          foco?.findAncestorStateOfType<EditableTextState>() == null && _teclaNumero(e, foco)) {
        return true;
      }
    }
    final esT = e.logicalKey == LogicalKeyboardKey.keyT;
    if (e is! KeyDownEvent || (e.logicalKey != LogicalKeyboardKey.keyN && !esT) || !mounted) return false;
    final teclado = HardwareKeyboard.instance;
    if (teclado.isControlPressed || teclado.isMetaPressed || teclado.isAltPressed) return false;
    final foco = primaryFocus?.context;
    if (foco?.findAncestorStateOfType<EditableTextState>() != null) return false;
    final arriba = foco == null ? null : ModalRoute.of(foco);
    final aqui = ModalRoute.of(context);
    // T abre (o cierra) el menú «Crear» de la barra lateral, en cualquier vista.
    if (esT) {
      if (_crear.isOpen) {
        _crear.close();
        return true;
      }
      if (arriba == null || arriba == aqui) {
        _crear.open();
        return true;
      }
      return false;
    }
    if (_abiertaConN && arriba != null && arriba != aqui && arriba.settings.name == rutaPanel) {
      Navigator.of(context).pop();
      return true;
    }
    if (arriba == null || arriba == aqui) {
      nuevo();
      return true;
    }
    return false;
  }

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      ValueListenableBuilder<String?>(
        valueListenable: rolTrabajador,
        // Vista de trabajador: otra app, sin barra lateral. Esta se queda con su estado al volver.
        builder: (context, rol, _) => rol != null ? const ShellTrabajador() : _administrador(context),
      ),
      if (_intro) IntroPulpo(onFin: () => setState(() => _intro = false)),
    ],
  );

  Widget _administrador(BuildContext context) {
    final ancho = MediaQuery.sizeOf(context).width;
    final compacta = ancho < 900;
    // Móvil: sin barra lateral; las secciones van en una barra abajo.
    final movil = ancho < 700;
    _visitadas.add(seccion);
    final enDetalle = clienteId != null || trabajadorId != null || tareaId != null;
    final pagina = Expanded(
      child: RepaintBoundary(
        child: ListenableBuilder(
          listenable: store,
          // Una capa por sección visitada; solo la activa se ve (con fundido de entrada) y recibe
          // eventos. La ficha de cliente o trabajador va encima, en su propia capa.
          builder: (context, _) => Stack(
            fit: StackFit.expand,
            children: [
              for (final s in Seccion.values)
                if (_visitadas.contains(s))
                  _Capa(
                    key: ValueKey(s),
                    activa: s == seccion && !enDetalle,
                    child: RepaintBoundary(child: _seccion(s)),
                  ),
              if (enDetalle)
                _Capa(
                  key: ValueKey('detalle-$clienteId-$trabajadorId-$tareaId'),
                  activa: true,
                  child: RepaintBoundary(child: _detalle()),
                ),
            ],
          ),
        ),
      ),
    );
    // Avisos en tiempo real (OT hechas, incidencias, lo que nadie tiene), abajo a la derecha.
    final avisos = Notificaciones(
      onTarea: (id) => setState(() => tareaId = id),
      onActivo: (id) => setState(() => clienteId = id),
      onSinTecnico: () {
        filtroFechaTrabajos.value = industrial ? 2 : 0;
        historicoTrabajos.value = false;
        ir(Seccion.tareas);
      },
    );
    return Focus(
      autofocus: true,
      child: Scaffold(
        backgroundColor: P.fondo,
        body: Stack(
          children: [
            Positioned.fill(child: _cuerpo(movil, compacta, pagina)),
            // Lo recién creado, en grande, y su vuelo hasta la campana.
            Positioned.fill(child: VueloCreado(derecha: movil ? 12 : 24, abajo: movil ? 84 : 24)),
            // Al guardar un cambio: «Cambios guardados», efímero, abajo del todo en el centro.
            Positioned(
              left: 16,
              right: 16,
              bottom: movil ? 76 : 16,
              child: const Center(child: AvisoGuardado()),
            ),
            // Tras borrar algo: qué se ha borrado y «Deshacer», abajo en el centro.
            Positioned(
              left: 16,
              right: 16,
              bottom: movil ? 84 : 24,
              child: const Center(child: AvisoDeshacer()),
            ),
            // Sube si hay un formulario abierto, para no tapar su Guardar.
            ValueListenableBuilder(
              valueListenable: formulariosAbiertos,
              builder: (_, n, child) => AnimatedPositioned(
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOutCubic,
                right: movil ? 12 : 24,
                bottom: (movil ? 84 : 24) + (n > 0 ? 64 : 0),
                child: child!,
              ),
              child: avisos,
            ),
          ],
        ),
      ),
    );
  }

  Widget _cuerpo(bool movil, bool compacta, Widget pagina) => movil
            ? Column(
                children: [
                  pagina,
                  ListenableBuilder(
                    listenable: store,
                    builder: (_, _) => _BarraInferior(seccion: seccion, onTap: ir, crear: _crear),
                  ),
                ],
              )
            // La barra va a la izquierda o, si se elige en Ajustes, a la derecha.
            : Row(
                textDirection: ajustes.barraDerecha ? TextDirection.rtl : TextDirection.ltr,
                children: [
                  ListenableBuilder(
                    listenable: Listenable.merge([store, ajustes.cambioBarra]),
                    builder: (_, _) => _Barra(seccion: seccion, compacta: compacta, onTap: ir, crear: _crear),
                  ),
                  // Vista mejorada: el contenido, en un panel redondeado que flota sobre el gris de la barra. Con la
                  // ventana estrecha (barra compacta, ya separada por su raya) va sin panel, a todo el espacio.
                  if (P.panelContenido && !compacta)
                    Expanded(
                      child: ColoredBox(
                        color: P.barra,
                        child: Padding(
                          padding: const EdgeInsetsDirectional.fromSTEB(0, 8, 8, 8),
                          child: DecoratedBox(
                            position: DecorationPosition.foreground,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(P.radio),
                              border: Border.all(color: P.bordeBarra),
                            ),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(P.radio),
                              child: ColoredBox(color: P.fondo, child: Row(children: [pagina])),
                            ),
                          ),
                        ),
                      ),
                    )
                  else
                    pagina,
                ],
              );

  Widget _detalle() => clienteId != null
      // Pultec: desde Inicio se abre la ficha del activo.
      ? industrial
            ? ActivoDetalle(activoId: clienteId!, onVolver: () => setState(() => clienteId = null))
            : ClienteDetalle(clienteId: clienteId!, onVolver: () => setState(() => clienteId = null))
      : tareaId != null
      ? TareaDetalle(
          tareaId: tareaId!,
          onVolver: () => setState(() => tareaId = null),
          onAbrir: (id) => setState(() => tareaId = id),
        )
      : TrabajadorDetalle(trabajadorId: trabajadorId!, onVolver: () => setState(() => trabajadorId = null));

  // Sin const: si no, el ListenableBuilder del store no las repinta al cambiar los datos.
  Widget _seccion(Seccion s) => switch (s) {
    Seccion.inicio => Resumen(
      onIr: ir,
      onTrabajador: (id) => setState(() => trabajadorId = id),
      onCliente: (id) => setState(() => clienteId = id),
      onTarea: (id) => setState(() => tareaId = id),
    ),
    // ignore: prefer_const_constructors
    Seccion.planificacion => Planificacion(),
    // Pultec: los clientes son activos (máquinas con su árbol de componentes).
    // ignore: prefer_const_constructors
    Seccion.clientes => industrial ? Activos() : Clientes(onAbrir: (id) => setState(() => clienteId = id)),
    Seccion.trabajadores => Trabajadores(onAbrir: (id) => setState(() => trabajadorId = id)),
    Seccion.tareas => TareasPagina(onAbrir: (id) => setState(() => tareaId = id)),
    // ignore: prefer_const_constructors
    Seccion.incidencias => IncidenciasPagina(),
    // ignore: prefer_const_constructors
    Seccion.usoActivos => UsoMaquinas(),
    // ignore: prefer_const_constructors
    Seccion.estadisticas => EstadisticasPultec(),
    Seccion.finanzas => const VistaFinanzas(),
    Seccion.partes => const PartesPagina(),
  };
}

/// Capa de una página. Activa: entra con fundido y leve zoom (tras su primer fotograma, para que se vea
/// aunque tarde en construirse). Inactiva: se desvanece rápido y queda montada pero oculta, sin
/// animaciones, foco ni toques.
class _Capa extends StatefulWidget {
  final bool activa;
  final Widget child;
  const _Capa({super.key, required this.activa, required this.child});

  @override
  State<_Capa> createState() => _CapaState();
}

class _CapaState extends State<_Capa> with SingleTickerProviderStateMixin {
  late final c = AnimationController(vsync: this, duration: const Duration(milliseconds: 280))
    ..addStatusListener((_) => setState(() {}));
  late final a = CurvedAnimation(parent: c, curve: Curves.easeOutCubic);
  late final escala = Tween(begin: .985, end: 1.0).animate(a);

  void _entrar() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (mounted && widget.activa) c.forward(from: 0);
  });

  @override
  void initState() {
    super.initState();
    if (widget.activa) _entrar();
  }

  @override
  void didUpdateWidget(_Capa old) {
    super.didUpdateWidget(old);
    if (widget.activa && !old.activa) _entrar();
    if (!widget.activa && old.activa) c.animateBack(0, duration: const Duration(milliseconds: 90));
  }

  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  /// Tamaño con el que se vio por última vez. Oculta, la capa lo conserva: así redimensionar la ventana
  /// o la barra no vuelve a maquetar las páginas que no se ven.
  Size? _tamano;

  @override
  Widget build(BuildContext context) {
    final capa = _capa();
    return LayoutBuilder(
      builder: (context, box) {
        if (widget.activa || _tamano == null) _tamano = box.biggest;
        return OverflowBox(
          alignment: Alignment.topLeft,
          minWidth: _tamano!.width,
          maxWidth: _tamano!.width,
          minHeight: _tamano!.height,
          maxHeight: _tamano!.height,
          child: capa,
        );
      },
    );
  }

  Widget _capa() => Offstage(
    offstage: !widget.activa && c.isDismissed,
    child: TickerMode(
      enabled: widget.activa,
      child: ExcludeFocus(
        excluding: !widget.activa,
        child: IgnorePointer(
          ignoring: !widget.activa,
          child: FadeTransition(
            opacity: a,
            child: ScaleTransition(scale: escala, child: widget.child),
          ),
        ),
      ),
    ),
  );
}

/// «Crear» arriba del menú, como en Jobber: al pulsarlo sale, a su derecha, una fila horizontal con el icono de cada
/// cosa que se puede dar de alta (cliente, trabajo, trabajador) desde cualquier sitio. Con la barra en solo
/// iconos, queda un botón con el plus.
class _BotonCrear extends StatefulWidget {
  final bool compacto;
  final MenuController menu;
  const _BotonCrear({required this.compacto, required this.menu});

  @override
  State<_BotonCrear> createState() => _BotonCrearState();
}

class _BotonCrearState extends State<_BotonCrear> {
  @override
  Widget build(BuildContext context) {
    // Se despliega hacia la derecha del plus; en ventanas estrechas, debajo.
    final alLado = MediaQuery.sizeOf(context).width >= 700;
    return MenuAnchor(
      controller: widget.menu,
      alignmentOffset: alLado ? const Offset(8, 0) : const Offset(0, 4),
      style: MenuStyle(
        alignment: alLado ? AlignmentDirectional.topEnd : null,
        backgroundColor: WidgetStatePropertyAll(P.superficie),
        padding: const WidgetStatePropertyAll(EdgeInsets.all(6)),
        shape: WidgetStatePropertyAll(RoundedRectangleBorder(borderRadius: BorderRadius.circular(P.radio))),
      ),
      menuChildren: [
        _FilaCrear(
          cerrar: widget.menu.close,
          opciones: [
            (Marca.iconoCliente, m('Cliente'), () => abrirClienteForm(context)),
            (Marca.iconoTrabajo, m('Trabajo'), () => abrirTareaForm(context, null)),
            // Pultec: la incidencia, en rojo, entre la orden de trabajo y el técnico.
            if (industrial) (Icons.report_outlined, 'Incidencia', () => abrirIncidenciaForm(context)),
            (Marca.iconoTrabajador, m('Trabajador'), () => abrirTrabajadorForm(context)),
          ],
        ),
      ],
      builder: (context, menu, _) => Tooltip(
        message: 'Crear',
        child: SizedBox(
          height: 40,
          child: widget.compacto
              ? IconButton.filled(
                  style: IconButton.styleFrom(
                    backgroundColor: P.crear,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(P.radioControl)),
                  ),
                  onPressed: () => menu.isOpen ? menu.close() : menu.open(),
                  icon: const Icon(Icons.add_rounded, size: 22, color: Colors.white),
                )
              : FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: P.crear),
                  onPressed: () => menu.isOpen ? menu.close() : menu.open(),
                  // FittedBox: mientras la barra se estrecha, el contenido encoge en vez de desbordar.
                  child: const FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.add_rounded, size: 20),
                        SizedBox(width: 6),
                        Text('Crear'),
                        SizedBox(width: 10),
                        _TeclaT(),
                      ],
                    ),
                  ),
                ),
        ),
      ),
    );
  }
}

/// La «T» pequeña del botón Crear (como la «N» de los botones de «Nuevo»).
class _TeclaT extends StatelessWidget {
  const _TeclaT();

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
    decoration: BoxDecoration(color: Colors.white.withValues(alpha: .2), borderRadius: BorderRadius.circular(4)),
    child: const Text('T', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
  );
}

/// Las opciones de «Crear» en fila. La elegida (la primera al abrir; después, la del ratón o las flechas) va en
/// morado y las demás en neutro; Intro la abre.
class _FilaCrear extends StatefulWidget {
  final VoidCallback cerrar;
  final List<(IconData, String, VoidCallback)> opciones;
  const _FilaCrear({required this.cerrar, required this.opciones});

  @override
  State<_FilaCrear> createState() => _FilaCrearState();
}

class _FilaCrearState extends State<_FilaCrear> {
  int elegida = 0;

  void _abrir(int i) {
    widget.cerrar();
    widget.opciones[i].$3();
  }

  // Teclado escuchado aquí directamente, sin depender del foco (el del menú también movía con las flechas
  // y las dos cosas a la vez hacían parpadear). Una pulsación = una opción; sin dar la vuelta en los extremos.
  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_tecla);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_tecla);
    super.dispose();
  }

  bool _tecla(KeyEvent e) {
    final k = e.logicalKey;
    final derecha = k == LogicalKeyboardKey.arrowRight || k == LogicalKeyboardKey.arrowDown;
    final izquierda = k == LogicalKeyboardKey.arrowLeft || k == LogicalKeyboardKey.arrowUp;
    final abrir = k == LogicalKeyboardKey.enter || k == LogicalKeyboardKey.numpadEnter || k == LogicalKeyboardKey.space;
    if (!derecha && !izquierda && !abrir) return false;
    if (e is KeyDownEvent) {
      if (abrir) {
        _abrir(elegida);
      } else {
        final nueva = (elegida + (derecha ? 1 : -1)).clamp(0, widget.opciones.length - 1);
        if (nueva != elegida) setState(() => elegida = nueva);
      }
    }
    return true;
  }

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      for (final (i, (icono, texto, _)) in widget.opciones.indexed) ...[
        // Separador corto entre opciones, sin llegar a los bordes.
        if (i > 0) Container(width: 1, height: 36, margin: const EdgeInsets.symmetric(horizontal: 6), color: P.borde),
        MouseRegion(
          // Solo al mover el ratón: con onEnter, el puntero quieto encima peleaba con las flechas y parpadeaba.
          onHover: (_) {
            if (elegida != i) setState(() => elegida = i);
          },
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => _abrir(i),
            child: Container(
              width: 96,
              height: 76,
              padding: const EdgeInsets.symmetric(horizontal: 6),
              // La sombra suave va solo en la elegida (ratón o flechas).
              decoration: BoxDecoration(
                color: i == elegida ? P.hover : Colors.transparent,
                borderRadius: BorderRadius.circular(P.radioControl),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  // La incidencia va siempre en rojo, como en la barra lateral.
                  Icon(icono, size: 24, color: icono == Icons.report_outlined ? P.rojo : i == elegida ? P.morado : P.texto),
                  const SizedBox(height: 6),
                  Text(
                    texto,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    style: TextStyle(
                      height: 1.15,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w500,
                      color: icono == Icons.report_outlined ? P.rojo : i == elegida ? P.morado : P.texto,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    ],
  );
}

/// Barra lateral clara. Se ensancha o estrecha arrastrando su borde derecho (hasta media pantalla);
/// por debajo de cierto ancho se queda en solo iconos. El botón de arriba la contrae o la expande.
/// Con más ancho, el texto crece un poco (con tope).
class _Barra extends StatefulWidget {
  final Seccion seccion;
  final bool compacta;
  final ValueChanged<Seccion> onTap;
  final MenuController crear;
  const _Barra({required this.seccion, required this.compacta, required this.onTap, required this.crear});

  @override
  State<_Barra> createState() => _BarraState();
}

class _BarraState extends State<_Barra> {
  /// Ancho mientras se arrastra (se guarda al soltar). Va en un ValueNotifier: arrastrar solo cambia el
  /// ancho del contenedor, no reconstruye la barra.
  final _arrastre = ValueNotifier<double?>(null);
  double _inicioX = 0, _inicioAncho = 0;

  /// En ventanas estrechas la barra arranca en solo iconos, pero "Expandir" la abre igualmente.
  bool _abiertaCompacta = false;

  void _alternar() =>
      widget.compacta ? setState(() => _abiertaCompacta = !_abiertaCompacta) : ajustes.alternarContraida();

  @override
  void dispose() {
    _arrastre.dispose();
    super.dispose();
  }

  /// Como mucho, un 25 % de la ventana.
  double get maximo => (MediaQuery.sizeOf(context).width * .25).clamp(Ajustes.anchoTextos + 40, 2000);

  /// Ancho objetivo. Al arrastrar sigue al ratón sin saltos; al soltar se ajusta (y se anima).
  double _ancho(double? arrastrando) {
    if (widget.compacta) return _abiertaCompacta ? Ajustes.anchoTextos + 40 : Ajustes.anchoIconos;
    if (arrastrando != null) return arrastrando;
    final a = ajustes.anchoBarra;
    return a <= Ajustes.anchoIconos ? Ajustes.anchoIconos : a.clamp(Ajustes.anchoTextos, maximo);
  }

  // El modo (solo iconos o con textos) y la escala salen del ancho REAL de cada fotograma,
  // así el paso entre uno y otro ocurre durante la animación y no de golpe.
  bool _iconos = false;
  double _escala = 1;
  bool get iconos => _iconos;
  double get escala => _escala;

  @override
  Widget build(BuildContext context) {
    final vencidas = store.tareas
        .where((t) => !t.esPlantilla && t.activa && t.proximo != null && diasHasta(t.proximo!) < 0)
        .length;
    // El contenido solo se reconstruye al pasar a solo iconos o al cambiar la escala del texto (en pasos
    // de 0,04); el resto del arrastre o de la animación solo recoloca.
    final contenido = SegunTamano(
      clave: _modo,
      builder: (context, box) {
        final modo = _modo(box);
        _iconos = modo.$1;
        _escala = modo.$2;
        return ClipRect(
          child: Container(
            // Con el contenido en panel, la barra no lleva borde: la separa el propio panel.
            decoration: BoxDecoration(
              color: P.barra,
              border: P.panelContenido && !widget.compacta
                  ? null
                  : ajustes.barraDerecha
                  ? Border(left: BorderSide(color: P.bordeBarra))
                  : Border(right: BorderSide(color: P.bordeBarra)),
            ),
            padding: EdgeInsets.fromLTRB(iconos ? 10 : 14, 18, iconos ? 10 : 14, 14),
            child: Material(
              // Para que el fondo al pasar el ratón se pinte encima del color de la barra.
              type: MaterialType.transparency,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Logo y nombre, como en la landing; a la derecha, contraer/expandir.
                  if (iconos) ...[
                    const Center(child: LogoBarra(size: 32)),
                    const SizedBox(height: 4),
                    _Icono(
                      ajustes.barraDerecha
                          ? Icons.keyboard_double_arrow_left_rounded
                          : Icons.keyboard_double_arrow_right_rounded,
                      'Expandir',
                      _alternar,
                    ),
                  ] else
                    Row(
                      children: [
                        const SizedBox(width: 2),
                        const LogoBarra(size: 32),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            Marca.nombre,
                            maxLines: 1,
                            overflow: TextOverflow.clip,
                            style: TextStyle(
                              fontFamily: P.titulos,
                              fontSize: 21 * escala,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -.6,
                              color: P.textoBarra,
                            ),
                          ),
                        ),
                        _Icono(
                          ajustes.barraDerecha
                              ? Icons.keyboard_double_arrow_right_rounded
                              : Icons.keyboard_double_arrow_left_rounded,
                          'Contraer',
                          _alternar,
                          pequeno: true,
                        ),
                      ],
                    ),
                  // Contraída: una línea separa el logo del menú. Expandida, solo aire.
                  if (iconos) ...[
                    const SizedBox(height: 8),
                    Divider(height: 1, color: P.bordeBarra),
                    const SizedBox(height: 10),
                  ] else
                    const SizedBox(height: 18),
                  // Selector de empresa encima de Crear: cambiar entre las empresas de la cuenta.
                  if (store.nube != null) ...[
                    SelectorEmpresa(compacto: iconos, escala: escala),
                    SizedBox(height: iconos ? 8 : 10),
                  ],
                  _BotonCrear(compacto: iconos, menu: widget.crear),
                  SizedBox(height: iconos ? 10 : 14),
                  _menu(vencidas),
                  const SizedBox(height: 14),
                  const Spacer(),
                  // De momento sin Simulaciones (solo existían en local).
                  // if (entornoLocal) ...[
                  //   _BotonDemo(
                  //     texto: 'Simulaciones',
                  //     icono: Icons.science_outlined,
                  //     color: P.mejorada ? P.teal : P.morado,
                  //     compacta: iconos,
                  //     escala: escala,
                  //     onTap: () => abrirSimulaciones(context),
                  //   ),
                  //   const SizedBox(height: 8),
                  // ],
                  Builder(
                    builder: (context) =>
                        _fila(Icons.settings_outlined, 'Ajustes generales', () => abrirAjustes(context)),
                  ),
                  const SizedBox(height: 8),
                  Divider(height: 1, color: P.bordeBarra),
                  const SizedBox(height: 8),
                  Builder(
                    builder: (context) =>
                        _fila(Marca.iconoTrabajador, m('Vista de trabajador'), () => abrirVistaTrabajador(context)),
                  ),
                  BotonUsuario(compacto: iconos, escala: escala),
                ],
              ),
            ),
          ),
        );
      },
    );
    return ValueListenableBuilder<double?>(
      valueListenable: _arrastre,
      builder: (context, arrastrando, child) => AnimatedContainer(
        duration: arrastrando == null ? const Duration(milliseconds: 260) : Duration.zero,
        curve: Curves.easeOutQuart,
        width: _ancho(arrastrando),
        child: child,
      ),
      child: Stack(
        children: [
          Positioned.fill(child: contenido),
          // Borde arrastrable.
          if (!widget.compacta)
            Positioned(
              top: 0,
              bottom: 0,
              left: ajustes.barraDerecha ? 0 : null,
              right: ajustes.barraDerecha ? null : 0,
              width: 10,
              child: AsaBarra(
                derecha: ajustes.barraDerecha,
                onInicio: (x) {
                  _inicioX = x;
                  _inicioAncho = _ancho(null);
                  _arrastre.value = _inicioAncho;
                },
                onMover: (x) => _arrastre.value = (_inicioAncho + (x - _inicioX) * (ajustes.barraDerecha ? -1 : 1))
                    .clamp(Ajustes.anchoIconos, maximo),
                onFin: () {
                  if (_arrastre.value != null) ajustes.ponerAnchoBarra(_arrastre.value!, max: maximo);
                  _arrastre.value = null;
                },
              ),
            ),
        ],
      ),
    );
  }

  /// Modo de la barra según su ancho real: (solo iconos, escala del texto). La escala va de 0,92 a 1,25
  /// al ensanchar, redondeada a pasos de 0,04 para no reconstruir en cada píxel.
  (bool, double) _modo(BoxConstraints box) {
    final iconos = box.maxWidth < 120;
    if (iconos) return (true, 1.0);
    final e = (.92 + (box.maxWidth - Ajustes.anchoTextos) / 700).clamp(.92, 1.25);
    return (false, (e * 25).round() / 25);
  }

  Widget _fila(IconData? icono, String texto, VoidCallback onTap, {Widget? lider}) => _ConEtiqueta(
    texto: texto,
    activa: iconos,
    child: InkWell(
      borderRadius: BorderRadius.circular(P.radioControl),
      mouseCursor: SystemMouseCursors.click,
      hoverColor: P.hoverBarra,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
        child: Row(
          mainAxisAlignment: iconos ? MainAxisAlignment.center : MainAxisAlignment.start,
          children: [
            lider ?? Icon(icono, size: 19 * escala, color: P.textoBarraSuave),
            if (!iconos) ...[
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  texto,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 14.5 * escala, color: P.textoBarra),
                ),
              ),
            ],
          ],
        ),
      ),
    ),
  );

  /// Alto de cada opción del menú y separación entre ellas.
  double get _altoItem => 40 * escala;
  static const _hueco = 4.0;

  /// Menú de secciones. La marca de la opción activa es un único fondo blanco que se desliza de una a otra
  /// (como en macOS), en vez de apagarse una y encenderse otra.
  ///
  /// Pultec: con algún activo por turnos, Activos es un grupo que se despliega (como en Holded o Cloudflare):
  /// debajo, sangrado y sin icono, «Uso de activos», unido a su cabeza por una raya neutra. Se abre y se cierra
  /// animado, y la marca se desliza a la vez (misma duración y curva).
  bool _activosAbierto = true;

  static const _anim = Duration(milliseconds: 260);
  static const _curva = Curves.easeOutCubic;

  /// Alto de una opción dentro de un grupo y hueco entre ellas.
  double get _altoSub => 34 * escala;
  static const _huecoSub = 2.0;

  /// Dónde va la raya del grupo: bajo el centro del icono de su cabeza.
  double get _xRaya => 12 + 10 * escala;

  /// Raya que separa las secciones de los plugins activos (como los plugins de Obsidian).
  static const _altoRayaPlugins = 17.0;

  Widget _menu(int vencidas) =>
      ValueListenableBuilder(valueListenable: pluginsActivos, builder: (_, _, _) => _menuCon(vencidas));

  Widget _menuCon(int vencidas) {
    final conUso = industrial && activosPorTurnos().isNotEmpty;
    // Estando en «Uso de activos», el grupo no se pliega.
    final abierto = conUso && (_activosAbierto || widget.seccion == Seccion.usoActivos);
    final items = [
      (Icons.home_outlined, 'Inicio', Seccion.inicio, 0),
      (Icons.calendar_month_outlined, (industrial ? 'Planificación' : 'Itinerario'), Seccion.planificacion, vencidas),
      (Marca.iconoCliente, m('Clientes'), Seccion.clientes, 0),
      // Solo iconos: sin grupo; «Uso de activos» va como una opción más, con su icono.
      if (conUso && iconos) (Icons.event_note_outlined, 'Uso de activos', Seccion.usoActivos, 0),
      (Marca.iconoTrabajo, m('Trabajos'), Seccion.tareas, 0),
      if (industrial) (Icons.report_outlined, 'Incidencias', Seccion.incidencias, 0),
      // Pultec: cuántas órdenes asignadas van atrasadas (como las vencidas de Planificación).
      (Marca.iconoTrabajador, m('Trabajadores'), Seccion.trabajadores, industrial ? otsAtrasadas().length : 0),
      if (industrial) (Icons.insights_outlined, 'Estadísticas', Seccion.estadisticas, 0),
      if (Marca.finanzas) (Icons.euro_rounded, 'Finanzas', Seccion.finanzas, 0),
    ];
    // Plugins activos de la empresa, debajo de la raya.
    final plugins = [if (industrial && partesActivos) (Icons.edit_note_rounded, 'Partes', Seccion.partes, 0)];
    final subs = [if (conUso && !iconos) (Icons.event_note_outlined, 'Uso de activos', Seccion.usoActivos)];
    final altoGrupo = subs.length * (_altoSub + _huecoSub) + _huecoSub;

    // Posición de la marca: la suma de lo que hay encima (el grupo, si está abierto, cuenta entero).
    double? top, left;
    var y = 0.0;
    for (final x in items) {
      if (x.$3 == widget.seccion) {
        top = y;
        left = 0;
      }
      y += _altoItem + _hueco;
      if (x.$3 == Seccion.clientes && subs.isNotEmpty) {
        for (final (j, sub) in subs.indexed) {
          if (sub.$3 == widget.seccion) {
            top = y + _huecoSub / 2 + j * (_altoSub + _huecoSub);
            left = _xRaya + 8;
          }
        }
        if (abierto) y += altoGrupo;
      }
    }
    if (plugins.isNotEmpty) y += _altoRayaPlugins;
    for (final x in plugins) {
      if (x.$3 == widget.seccion) {
        top = y;
        left = 0;
      }
      y += _altoItem + _hueco;
    }
    final enSub = subs.any((x) => x.$3 == widget.seccion);
    // Solo iconos: la marca de «Uso de activos» va sangrada, pasada su rama.
    final hijoIconos = iconos && widget.seccion == Seccion.usoActivos;

    return LayoutBuilder(
      builder: (context, c) => Stack(
      children: [
        AnimatedPositioned(
          duration: _anim,
          curve: _curva,
          top: top ?? 0,
          left: hijoIconos ? _sangriaHijo(c.maxWidth) : left ?? 0,
          right: 0,
          height: enSub ? _altoSub : _altoItem,
          // Sin ninguna opción elegida (p. ej. «Uso de activos» sin activos por turnos), sin marca.
          child: AnimatedOpacity(
            duration: _anim,
            opacity: top == null ? 0 : 1,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: P.seleccionBarra,
                borderRadius: BorderRadius.circular(P.radioControl),
                boxShadow: P.sombraSeleccionBarra,
              ),
            ),
          ),
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (icono, texto, s, aviso) in items) ...[
              _item(
                icono,
                texto,
                s,
                aviso: aviso,
                // Pultec: activos recién creados, en morado (no es un aviso, solo «hay algo nuevo»).
                nuevos: !industrial
                    ? 0
                    : switch (s) {
                        Seccion.clientes => store.activosNuevos,
                        Seccion.tareas => store.nuevosEntre(store.tareas.map((t) => t.id)),
                        Seccion.incidencias => store.nuevosEntre(store.incidencias.map((x) => x.id)),
                        Seccion.trabajadores => store.nuevosEntre(store.trabajadores.map((w) => w.id)),
                        _ => 0,
                      },
                desplegable: s == Seccion.clientes && subs.isNotEmpty ? abierto : null,
              ),
              if (s == Seccion.clientes && subs.isNotEmpty) _grupo(subs, abierto, altoGrupo),
            ],
            if (plugins.isNotEmpty) ...[
              Padding(
                padding: const EdgeInsets.symmetric(vertical: (_altoRayaPlugins - 1) / 2),
                child: Divider(height: 1, color: P.bordeBarra),
              ),
              for (final (icono, texto, s, aviso) in plugins) _item(icono, texto, s, aviso: aviso),
            ],
          ],
        ),
      ],
      ),
    );
  }

  /// Las opciones de un grupo: se despliegan (alto y opacidad) a la vez que se desliza la marca.
  Widget _grupo(List<(IconData, String, Seccion)> subs, bool abierto, double alto) => TweenAnimationBuilder<double>(
    tween: Tween(end: abierto ? 1 : 0),
    duration: _anim,
    curve: _curva,
    builder: (context, f, child) => SizedBox(
      height: alto * f,
      child: ClipRect(
        child: OverflowBox(
          alignment: Alignment.topCenter,
          minHeight: alto,
          maxHeight: alto,
          child: Opacity(opacity: f.clamp(0.0, 1.0), child: child),
        ),
      ),
    ),
    child: Stack(
      children: [
        // La raya neutra que une las opciones con su cabeza.
        Positioned(
          left: _xRaya - .5,
          top: 0,
          bottom: _huecoSub,
          width: 1,
          child: ColoredBox(color: P.bordeBarra),
        ),
        Padding(
          padding: const EdgeInsets.only(top: _huecoSub / 2),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [for (final (icono, texto, s) in subs) _sub(icono, texto, s)],
          ),
        ),
      ],
    ),
  );

  /// Una opción dentro de un grupo: sangrada, con su icono algo menor; su marca (y el hover) empiezan pasada
  /// la raya.
  Widget _sub(IconData icono, String texto, Seccion s) {
    final sel = s == widget.seccion;
    return Padding(
      padding: EdgeInsets.only(left: _xRaya + 8, bottom: _huecoSub),
      child: InkWell(
        borderRadius: BorderRadius.circular(P.radioControl),
        mouseCursor: SystemMouseCursors.click,
        splashFactory: NoSplash.splashFactory,
        highlightColor: Colors.transparent,
        hoverColor: P.hoverBarra,
        onTap: () => widget.onTap(s),
        child: Container(
          height: _altoSub,
          alignment: Alignment.centerLeft,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: Row(
            children: [
              TweenAnimationBuilder<Color?>(
                tween: ColorTween(end: sel ? P.iconoBarraElegido : P.textoBarraSuave),
                duration: const Duration(milliseconds: 200),
                builder: (_, c, _) => Icon(icono, size: 18 * escala, color: c),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: AnimatedDefaultTextStyle(
                  duration: const Duration(milliseconds: 200),
                  style: TextStyle(
                    fontFamily: P.titulos,
                    fontSize: 14 * escala,
                    fontWeight: sel ? FontWeight.w600 : FontWeight.w500,
                    color: sel ? P.textoBarraElegido : P.textoBarraSuave,
                  ),
                  child: Text(texto, maxLines: 1, overflow: TextOverflow.ellipsis),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Sangría de una opción de grupo con la barra plegada: su fondo (marca y hover) empieza pasada la rama.
  static double _sangriaHijo(double ancho) => ancho / 2 - 4;

  /// Opción de un grupo con la barra plegada (solo iconos): una rama neutra baja desde el icono de su cabeza y
  /// lleva a ella; su fondo y su icono (algo menor) van sangrados a la derecha de la rama.
  Widget _hijoIconos(IconData icono, String texto, Seccion s, bool sel) => Padding(
    padding: const EdgeInsets.only(bottom: _hueco),
    child: SizedBox(
      height: _altoItem,
      child: LayoutBuilder(
        builder: (context, c) {
          final l = _sangriaHijo(c.maxWidth);
          return Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned.fill(
                child: CustomPaint(painter: _Rama(color: P.bordeBarra, x: l - 5, fin: l, arriba: _hueco)),
              ),
              Positioned(
                left: l,
                right: 0,
                top: 0,
                bottom: 0,
                child: _ConEtiqueta(
                  texto: texto,
                  activa: true,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(P.radioControl),
                    mouseCursor: SystemMouseCursors.click,
                    splashFactory: NoSplash.splashFactory,
                    highlightColor: Colors.transparent,
                    hoverColor: P.hoverBarra,
                    onTap: () => widget.onTap(s),
                    child: Center(
                      child: TweenAnimationBuilder<Color?>(
                        tween: ColorTween(end: sel ? P.iconoBarraElegido : P.textoBarraSuave),
                        duration: const Duration(milliseconds: 200),
                        builder: (_, col, _) => Icon(icono, size: 17 * escala, color: col),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    ),
  );

  /// Flecha del grupo: plegar o desplegar sin cambiar de sección. Gira con la misma animación.
  Widget _flecha(bool abierto) => InkWell(
    borderRadius: BorderRadius.circular(6),
    mouseCursor: SystemMouseCursors.click,
    hoverColor: P.hoverBarra,
    onTap: () => setState(() => _activosAbierto = !abierto),
    child: Padding(
      padding: const EdgeInsets.all(4),
      child: AnimatedRotation(
        turns: abierto ? 0 : -.25,
        duration: _anim,
        curve: _curva,
        child: Icon(Icons.expand_more_rounded, size: 18 * escala, color: P.textoBarraSuave),
      ),
    ),
  );

  /// [desplegable]: cabeza de un grupo, con su flecha (true = abierto); null = opción normal.
  Widget _item(IconData icono, String texto, Seccion s, {int aviso = 0, int nuevos = 0, bool? desplegable}) {
    final sel = s == widget.seccion;
    // Solo iconos: «Uso de activos» cuelga de Activos con una rama, como en el grupo desplegado.
    if (iconos && s == Seccion.usoActivos) return _hijoIconos(icono, texto, s, sel);
    return Padding(
      padding: const EdgeInsets.only(bottom: _hueco),
      child: _ConEtiqueta(
        texto: aviso > 0
            ? '$texto · $aviso ${s == Seccion.trabajadores ? 'atrasadas' : 'vencidos'}'
            : nuevos > 0
            ? '$texto · $nuevos ${nuevos == 1 ? 'nuevo' : 'nuevos'}'
            : texto,
        activa: iconos,
        child: InkWell(
          borderRadius: BorderRadius.circular(P.radioControl),
          mouseCursor: SystemMouseCursors.click,
          // Sin onda ni destello al pulsar: solo se desliza el fondo.
          splashFactory: NoSplash.splashFactory,
          highlightColor: Colors.transparent,
          // Mismo color siempre: al pulsar, el fondo de la elegida (encima) lo tapa sin cambio brusco ni parpadeo.
          hoverColor: P.hoverBarra,
          onTap: () {
            // Ir a la cabeza de un grupo también lo despliega.
            if (desplegable == false) setState(() => _activosAbierto = true);
            widget.onTap(s);
          },
          child: Container(
            height: _altoItem,
            padding: EdgeInsets.symmetric(horizontal: iconos ? 8 : 12),
            child: Row(
              mainAxisAlignment: iconos ? MainAxisAlignment.center : MainAxisAlignment.start,
              children: [
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    TweenAnimationBuilder<Color?>(
                      // Incidencias, al elegirla, con su icono en rojo.
                      tween: ColorTween(
                        end: sel ? (s == Seccion.incidencias ? P.rojo : P.iconoBarraElegido) : P.textoBarraSuave,
                      ),
                      duration: const Duration(milliseconds: 200),
                      builder: (_, c, _) => Icon(icono, size: 20 * escala, color: c),
                    ),
                    // Solo iconos: el aviso queda como un punto rojo sobre el icono.
                    if (iconos && (aviso > 0 || nuevos > 0))
                      Positioned(
                        right: -3,
                        top: -2,
                        child: Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: aviso > 0 ? P.rojo : P.morado,
                            shape: BoxShape.circle,
                            border: Border.all(color: P.barra, width: 1.5),
                          ),
                        ),
                      ),
                  ],
                ),
                if (!iconos) ...[
                  const SizedBox(width: 12),
                  Expanded(
                    // Mismo grosor siempre (que el texto no "salte"); solo cambia el color, con transición.
                    child: AnimatedDefaultTextStyle(
                      duration: const Duration(milliseconds: 200),
                      style: TextStyle(
                        fontFamily: P.titulos,
                        fontSize: 15 * escala,
                        fontWeight: FontWeight.w600,
                        color: sel ? P.textoBarraElegido : P.textoBarra,
                      ),
                      child: Text(texto, maxLines: 1, overflow: TextOverflow.ellipsis),
                    ),
                  ),
                  if (desplegable != null) _flecha(desplegable),
                  if (aviso > 0)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
                      decoration: BoxDecoration(
                        color: P.rojo.withValues(alpha: .12),
                        borderRadius: BorderRadius.circular(99),
                      ),
                      child: Text(
                        '$aviso',
                        style: TextStyle(color: P.rojo, fontSize: 11.5 * escala, fontWeight: FontWeight.w700),
                      ),
                    )
                  else if (nuevos > 0)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
                      decoration: BoxDecoration(
                        color: P.morado.withValues(alpha: .12),
                        borderRadius: BorderRadius.circular(99),
                      ),
                      child: Text(
                        '$nuevos',
                        style: TextStyle(color: P.morado, fontSize: 11.5 * escala, fontWeight: FontWeight.w700),
                      ),
                    ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Barra de abajo en móvil: las secciones solo con icono (la activa sobre fondo morado suave), «Crear»
/// y «Más» (Simulaciones, vista de trabajador, empresas y tu cuenta).
class _BarraInferior extends StatelessWidget {
  final Seccion seccion;
  final ValueChanged<Seccion> onTap;
  final MenuController crear;
  const _BarraInferior({required this.seccion, required this.onTap, required this.crear});

  @override
  Widget build(BuildContext context) {
    final vencidas = store.tareas
        .where((t) => !t.esPlantilla && t.activa && t.proximo != null && diasHasta(t.proximo!) < 0)
        .length;
    final items = [
      (Icons.home_outlined, 'Inicio', Seccion.inicio, 0),
      (Icons.calendar_month_outlined, (industrial ? 'Planificación' : 'Itinerario'), Seccion.planificacion, vencidas),
      (Marca.iconoCliente, m('Clientes'), Seccion.clientes, 0),
      (Marca.iconoTrabajo, m('Trabajos'), Seccion.tareas, 0),
      if (industrial) (Icons.report_outlined, 'Incidencias', Seccion.incidencias, 0),
      // Pultec: cuántas órdenes asignadas van atrasadas (como las vencidas de Planificación).
      (Marca.iconoTrabajador, m('Trabajadores'), Seccion.trabajadores, industrial ? otsAtrasadas().length : 0),
      if (industrial) (Icons.insights_outlined, 'Estadísticas', Seccion.estadisticas, 0),
      if (Marca.finanzas) (Icons.euro_rounded, 'Finanzas', Seccion.finanzas, 0),
    ];
    return Container(
      decoration: BoxDecoration(
        color: P.barra,
        border: Border(top: BorderSide(color: P.borde)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
          child: Row(
            children: [
              for (final (icono, texto, s, aviso) in items)
                Expanded(
                  child: Tooltip(
                    message: aviso > 0 ? '$texto · $aviso vencidos' : texto,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(P.radioControl),
                      splashFactory: NoSplash.splashFactory,
                      onTap: () => onTap(s),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        height: 44,
                        margin: const EdgeInsets.symmetric(horizontal: 2),
                        decoration: BoxDecoration(
                          color: s == seccion ? P.moradoSuave : Colors.transparent,
                          borderRadius: BorderRadius.circular(P.radioControl),
                        ),
                        child: Center(
                          child: Stack(
                            clipBehavior: Clip.none,
                            children: [
                              Icon(icono, size: 22, color: s == seccion ? (s == Seccion.incidencias ? P.rojo : P.morado) : P.textoSuave),
                              if (aviso > 0)
                                Positioned(
                                  right: -3,
                                  top: -2,
                                  child: Container(
                                    width: 8,
                                    height: 8,
                                    decoration: BoxDecoration(
                                      color: P.rojo,
                                      shape: BoxShape.circle,
                                      border: Border.all(color: P.barra, width: 1.5),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              const SizedBox(width: 4),
              _BotonCrear(compacto: true, menu: crear),
              const SizedBox(width: 4),
              BotonMenu<int>(
                tooltip: 'Más',
                onSelected: (i) => switch (i) {
                  0 => abrirSimulaciones(context),
                  1 => abrirVistaTrabajador(context),
                  2 => abrirSelectorEmpresa(context),
                  _ => abrirMenuUsuario(context),
                },
                opciones: [
                  for (final (i, (icono, texto)) in [
                    (Icons.science_outlined, 'Simulaciones'),
                    (Marca.iconoTrabajador, m('Vista de trabajador')),
                    (Icons.unfold_more_rounded, 'Empresas'),
                    (Icons.person_outline_rounded, 'Tu cuenta y ajustes'),
                  ].indexed)
                    // De momento sin Simulaciones ni empresas: vista de técnico y la cuenta.
                    // if ((i != 2 || store.nube != null) && (i != 0 || entornoLocal))
                    if (i == 1 || i == 3)
                      (
                        i,
                        Row(
                          children: [
                            Icon(icono, size: 18, color: P.textoSuave),
                            const SizedBox(width: 10),
                            Text(texto),
                          ],
                        ),
                      ),
                ],
                child: SizedBox(
                  width: 44,
                  height: 44,
                  child: Icon(Icons.more_horiz_rounded, size: 22, color: P.textoSuave),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Borde arrastrable de la barra: raya morada al pasar el ratón o arrastrar. Lleva su propio estado,
/// así el hover no reconstruye la barra. Eventos de puntero directos: responde al primer píxel.
class AsaBarra extends StatefulWidget {
  final bool derecha;
  final ValueChanged<double> onInicio, onMover;
  final VoidCallback onFin;
  const AsaBarra({required this.derecha, required this.onInicio, required this.onMover, required this.onFin});

  @override
  State<AsaBarra> createState() => _AsaBarraState();
}

class _AsaBarraState extends State<AsaBarra> {
  bool encima = false, arrastrando = false;

  @override
  Widget build(BuildContext context) => MouseRegion(
    cursor: SystemMouseCursors.resizeColumn,
    onEnter: (_) => setState(() => encima = true),
    onExit: (_) => setState(() => encima = false),
    child: Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: (e) {
        setState(() => arrastrando = true);
        widget.onInicio(e.position.dx);
      },
      onPointerMove: (e) => widget.onMover(e.position.dx),
      onPointerUp: (_) {
        setState(() => arrastrando = false);
        widget.onFin();
      },
      onPointerCancel: (_) {
        setState(() => arrastrando = false);
        widget.onFin();
      },
      child: Align(
        alignment: widget.derecha ? Alignment.centerLeft : Alignment.centerRight,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          width: encima || arrastrando ? 3 : 0,
          color: P.morado,
        ),
      ),
    ),
  );
}

/// En modo solo iconos, al pasar el ratón sale una pestañita oscura a la derecha con el nombre.
class _ConEtiqueta extends StatefulWidget {
  final String texto;
  final bool activa;
  final Widget child;
  const _ConEtiqueta({required this.texto, required this.activa, required this.child});

  @override
  State<_ConEtiqueta> createState() => _ConEtiquetaState();
}

class _ConEtiquetaState extends State<_ConEtiqueta> {
  final portal = OverlayPortalController();
  final enlace = LayerLink();

  @override
  void didUpdateWidget(_ConEtiqueta old) {
    super.didUpdateWidget(old);
    if (!widget.activa && portal.isShowing) portal.hide();
  }

  @override
  Widget build(BuildContext context) => CompositedTransformTarget(
    link: enlace,
    child: OverlayPortal(
      controller: portal,
      overlayChildBuilder: (_) => Positioned(
        left: 0,
        top: 0,
        child: CompositedTransformFollower(
          link: enlace,
          targetAnchor: ajustes.barraDerecha ? Alignment.centerLeft : Alignment.centerRight,
          followerAnchor: ajustes.barraDerecha ? Alignment.centerRight : Alignment.centerLeft,
          offset: Offset(ajustes.barraDerecha ? -10 : 10, 0),
          child: IgnorePointer(
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: 1),
              duration: const Duration(milliseconds: 120),
              builder: (_, v, child) => Opacity(
                opacity: v,
                child: Transform.translate(offset: Offset(-4 * (1 - v), 0), child: child),
              ),
              child: Material(
                color: P.tinta,
                borderRadius: BorderRadius.circular(6),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                  child: Text(
                    widget.texto,
                    style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w600),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
      child: MouseRegion(
        onEnter: (_) => widget.activa ? portal.show() : null,
        onExit: (_) => portal.hide(),
        child: widget.child,
      ),
    ),
  );
}

/// Botón de icono de la barra, con su nombre en tooltip.
class _Icono extends StatelessWidget {
  final IconData icono;
  final String nombre;
  final VoidCallback onTap;
  final bool pequeno;
  const _Icono(this.icono, this.nombre, this.onTap, {this.pequeno = false});

  @override
  Widget build(BuildContext context) => _ConEtiqueta(
    texto: nombre,
    activa: !pequeno,
    child: Tooltip(
      message: pequeno ? nombre : '',
      child: InkWell(
        borderRadius: BorderRadius.circular(7),
        mouseCursor: SystemMouseCursors.click,
        hoverColor: P.hoverBarra,
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.all(pequeno ? 5 : 9),
          child: Icon(icono, size: 18, color: P.textoBarraSuave),
        ),
      ),
    ),
  );
}

/// Botón provisional de datos de ejemplo: una fila de texto discreta con su punto de color.
// ignore: unused_element (las Simulaciones están quitadas de momento)
class _BotonDemo extends StatelessWidget {
  final String texto;
  final IconData icono;
  final Color color;
  final bool compacta;
  final double escala;
  final VoidCallback onTap;
  const _BotonDemo({
    required this.texto,
    required this.icono,
    required this.color,
    required this.compacta,
    required this.escala,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) => _ConEtiqueta(
    texto: texto,
    activa: compacta,
    child: InkWell(
      borderRadius: BorderRadius.circular(P.radioControl),
      mouseCursor: SystemMouseCursors.click,
      hoverColor: P.hoverBarra,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        child: Row(
          mainAxisAlignment: compacta ? MainAxisAlignment.center : MainAxisAlignment.start,
          children: [
            if (compacta)
              Icon(icono, size: 17, color: color)
            else ...[
              Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  texto,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 13 * escala, fontWeight: FontWeight.w500, color: P.textoBarraSuave),
                ),
              ),
            ],
          ],
        ),
      ),
    ),
  );
}

/// Rama «└» de la barra plegada: baja en [x] desde encima del hueco ([arriba]) hasta la mitad y gira a la derecha
/// hasta [fin].
class _Rama extends CustomPainter {
  final Color color;
  final double x, fin, arriba;
  const _Rama({required this.color, required this.x, required this.fin, required this.arriba});

  @override
  void paint(Canvas canvas, Size size) {
    final y = size.height / 2;
    canvas.drawPath(
      Path()
        ..moveTo(x, -arriba)
        ..lineTo(x, y - 3)
        ..quadraticBezierTo(x, y, x + 3, y)
        ..lineTo(fin, y),
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );
  }

  @override
  bool shouldRepaint(_Rama old) => old.color != color || old.x != x || old.fin != fin || old.arriba != arriba;
}
